import SwiftUI
import Photos

struct ContentView: View {

    private enum LoadState {
        case loading
        case noAccess
        case empty
        case ready
    }

    @State private var loadState: LoadState = .loading
    @State private var photos: AssetDeck = .empty
    @State private var currentIndex = 0

    /// One entry per photo the user has gone past, in order. Drives Undo.
    @State private var history: [Decision] = []

    /// Photos waiting in the review screen. Shared with ReviewView through a
    /// binding so changes made there (e.g. switching a photo back to Keep)
    /// are never lost when the sheet closes.
    @State private var markedForDeletion: [PHAsset] = []

    /// Photos actually removed from the library this session.
    @State private var deletedIDs: Set<String> = []
    @State private var deletedBytes: Int64 = 0
    @State private var markedBytes: Int64 = 0

    @State private var showingReview = false
    @State private var previewAsset: IdentifiedAsset?
    @State private var requestedSwipe: SwipeDirection?
    /// True while the top photo is being dragged or flying off, so the
    /// next photo underneath is shown only then.
    @State private var topIsMoving = false
    @State private var decisionCount = 0
    @State private var undoCount = 0

    @State private var toast: ToastMessage?

    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @AppStorage("hasSeenDeletionToast") private var hasSeenDeletionToast = false
    @State private var showingOnboarding = false

    // Cull Pro
    @State private var store = SubscriptionStore()
    @State private var filter = PhotoFilter.none
    @State private var showingPaywall = false
    @State private var showingFilters = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    private let contentMargin: CGFloat = 16

    // MARK: - Derived counts

    private var keptCount: Int { history.filter { $0 == .keep }.count }

    private var isFinished: Bool { currentIndex >= photos.count }

    private var canUndo: Bool {
        guard currentIndex > 0, currentIndex <= photos.count else { return false }
        // Can't bring back a photo that has already been deleted.
        return !deletedIDs.contains(photos[currentIndex - 1].localIdentifier)
    }

    private var tealAccent: Color {
        // Plain teal is too dark to read on the dark background.
        colorScheme == .dark ? .cullSeafoam : .cullTeal
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            (colorScheme == .dark ? Color.cullDarkBackground : Color.cullBackground)
                .ignoresSafeArea()

            switch loadState {
            case .loading:
                loadingDeck
            case .ready where !isFinished:
                deck
            default:
                VStack(spacing: 0) {
                    header

                    switch loadState {
                    case .noAccess:
                        noAccessView
                    case .empty:
                        if filter.isActive {
                            noFilterMatchesView
                        } else {
                            messageView(
                                systemImage: "photo.on.rectangle",
                                title: "No photos yet",
                                message: "When you have photos in your library, you'll be able to sort them here."
                            )
                        }
                    default:
                        finishedView
                    }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let toast {
                ToastView(message: toast) {
                    undo()
                }
                .padding(.horizontal, contentMargin)
                .padding(.bottom, 130)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(toast.id)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: toast?.id)
        .task(id: toast?.id) {
            guard toast != nil else { return }
            try? await Task.sleep(for: .seconds(3.5))
            if !Task.isCancelled {
                toast = nil
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: decisionCount)
        .sensoryFeedback(.impact(weight: .medium), trigger: undoCount)
        .sheet(isPresented: $showingReview) {
            ReviewView(markedForDeletion: $markedForDeletion) { deleted, bytes in
                deletedIDs.formUnion(deleted.map(\.localIdentifier))
                deletedBytes += bytes
                toast = ToastMessage(
                    text: "Deleted \(deleted.count) photo\(deleted.count == 1 ? "" : "s"). Recoverable from Recently Deleted for 30 days.",
                    canUndo: false
                )
            }
        }
        .fullScreenCover(item: $previewAsset) { item in
            PhotoPreviewView(asset: item.asset, store: store)
        }
        .sheet(isPresented: $showingPaywall) {
            PaywallView(store: store) {
                showingFilters = true
            }
        }
        .sheet(isPresented: $showingFilters) {
            FilterView(current: filter) { newFilter in
                apply(newFilter)
            }
        }
        .onChange(of: store.isPro) { _, isPro in
            // Subscription ended: go back to the whole library.
            if !isPro && filter.isActive {
                apply(.none)
            }
        }
        .sheet(isPresented: $showingOnboarding, onDismiss: finishOnboarding) {
            // Closes with "Get started" or by swiping the sheet down.
            OnboardingView(isFirstLaunch: !hasSeenOnboarding) {
                showingOnboarding = false
            }
        }
        .task {
            if hasSeenOnboarding {
                await loadPhotos()
            } else {
                showingOnboarding = true
            }
        }
        .task(id: markedForDeletion.map(\.localIdentifier)) {
            markedBytes = await PhotoLoader.estimatedBytes(of: markedForDeletion)
        }
        .onChange(of: currentIndex) { _, _ in
            prefetchUpcoming()
        }
        .onChange(of: scenePhase) { _, phase in
            // Coming back from Settings after granting access.
            if phase == .active && loadState == .noAccess {
                Task { await loadPhotos() }
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                CulletteWordmark()
                    .accessibilityAddTraits(.isHeader)

                Spacer()

                filterButton

                Button {
                    showingOnboarding = true
                } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: 22))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 4)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("How Cullette works")

                reviewButton
            }

            if filter.isActive && loadState == .ready && !isFinished {
                activeFilterChip
            }
        }
        .padding(.horizontal, contentMargin)
        .padding(.top, 12)
        .padding(.bottom, 12)
    }

    /// Opens the filters for Cull Pro subscribers, or the Cull Pro screen
    /// for everyone else. The sparkle marks it as a Pro feature.
    private var filterButton: some View {
        Button {
            openFilters()
        } label: {
            Image(systemName: filter.isActive
                  ? "line.3.horizontal.decrease.circle.fill"
                  : "line.3.horizontal.decrease.circle")
                .font(.system(size: 22))
                .foregroundStyle(filter.isActive ? Color.cullOrange : .white)
                .shadow(color: .black.opacity(0.35), radius: 4)
                .frame(width: 44, height: 44)
                .overlay(alignment: .topTrailing) {
                    if !store.isPro {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color.cullYellow)
                            .shadow(color: .black.opacity(0.5), radius: 2)
                            .offset(x: -2, y: 6)
                    }
                }
        }
        .accessibilityLabel(store.isPro ? "Filters" : "Filters, Cullette Pro feature")
        .accessibilityValue(filter.isActive ? filter.summary : "")
    }

    /// Shows what the deck is filtered to. Tap to change, × to clear.
    private var activeFilterChip: some View {
        HStack(spacing: 6) {
            Button {
                showingFilters = true
            } label: {
                Label(filter.summary, systemImage: "line.3.horizontal.decrease")
                    .lineLimit(1)
            }
            .accessibilityHint("Change filters")

            Button {
                apply(.none)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Clear filters")
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.white)
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .frame(minHeight: 32)
        .background(.ultraThinMaterial, in: Capsule())
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var reviewButton: some View {
        Button {
            showingReview = true
        } label: {
            ZStack(alignment: .topTrailing) {
                Image("CullLogoSimple")
                    .resizable()
                    .renderingMode(.template)
                    .scaledToFit()
                    .foregroundStyle(.white)
                    .frame(height: 30)
                    .frame(width: 44, height: 44)
                    .shadow(color: .black.opacity(0.35), radius: 4)
                    .opacity(markedForDeletion.isEmpty ? 0.5 : 1)

                if !markedForDeletion.isEmpty {
                    Text("\(markedForDeletion.count)")
                        .font(.system(size: 11, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(Capsule().fill(Color.cullOrange))
                        .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
                        .offset(x: 6, y: -2)
                        .contentTransition(.numericText())
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(markedForDeletion.isEmpty)
        .accessibilityLabel(
            markedForDeletion.isEmpty
                ? "Review. No photos marked for deletion."
                : "Review \(markedForDeletion.count) photo\(markedForDeletion.count == 1 ? "" : "s") marked for deletion"
        )
        .animation(.snappy, value: markedForDeletion.count)
    }

    // MARK: - Deck

    /// Full-screen photo with the header and buttons floating on top.
    ///
    /// Two cards are stacked: the current photo, and the next one waiting
    /// underneath. Each keeps its identity as it moves from bottom to top,
    /// so the next photo is already loaded the moment it's revealed.
    private var deck: some View {
        let current = photos[currentIndex].localIdentifier
        let upcoming = Array(photos[currentIndex..<min(currentIndex + 2, photos.count)])

        return ZStack {
            // Same black as behind the photos, so nothing changes shade
            // when a photo is swiped away.
            Color.cullPhotoStage
                .ignoresSafeArea()

            ForEach(upcoming.reversed(), id: \.localIdentifier) { asset in
                let isTop = asset.localIdentifier == current

                PhotoView(
                    asset: asset,
                    isTop: isTop,
                    requestedSwipe: $requestedSwipe,
                    onSwipe: { handleSwipe($0) },
                    onTap: { previewAsset = IdentifiedAsset(asset: asset) },
                    onSkip: { record(.skip) },
                    onMovingChange: { moving in
                        if isTop { topIsMoving = moving }
                    }
                )
                .opacity(isTop || topIsMoving ? 1 : 0)
                .zIndex(isTop ? 1 : 0)
                .transition(.identity)
                .ignoresSafeArea()
            }

            // Fixed fades so the header and buttons read over any photo.
            // They don't move with the photo.
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [.black.opacity(0.55), .black.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 180)

                Spacer()

                LinearGradient(
                    colors: [.black.opacity(0), .black.opacity(0.6)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 220)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .zIndex(2)

            VStack(spacing: 0) {
                header
                Spacer()
                actionBar
            }
            .zIndex(3)
        }
    }

    /// Placeholder shown while the library loads.
    private var loadingDeck: some View {
        ZStack {
            SkeletonCard(cornerRadius: 0)
                .ignoresSafeArea()
                .overlay {
                    Text("Loading your photos…")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                        .offset(y: 40)
                }

            VStack(spacing: 0) {
                header
                Spacer()
                actionBar
                    .disabled(true)
            }
        }
    }

    private var actionBar: some View {
        HStack(spacing: 28) {
            ActionButton(
                systemImage: "xmark",
                accessibilityLabel: "Mark for deletion",
                color: .white,
                size: 64
            ) {
                requestedSwipe = .left
            }

            ActionButton(
                systemImage: "arrow.uturn.backward",
                accessibilityLabel: "Undo last decision",
                color: .white,
                size: 46
            ) {
                undo()
            }
            .disabled(!canUndo)
            .opacity(canUndo ? 1 : 0.35)

            ActionButton(
                systemImage: "heart.fill",
                accessibilityLabel: "Keep photo",
                color: .cullOrange,
                size: 64
            ) {
                requestedSwipe = .right
            }
        }
        .padding(.bottom, 12)
    }

    // MARK: - Finished

    private var finishedView: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(tealAccent)
                    .padding(.top, 24)
                    .accessibilityHidden(true)

                VStack(spacing: 6) {
                    Text("You did it!")
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .foregroundStyle(colorScheme == .dark ? Color.cullSand : Color.cullTeal)

                    Text(filter.isActive
                         ? "You've gone through all \(photos.count) photos in \(filter.summary)."
                         : "You've gone through all \(photos.count) photos.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                // Session summary
                VStack(spacing: 0) {
                    summaryRow(systemImage: "heart.fill", color: .cullOrange, title: "Kept", value: "\(keptCount)")
                    Divider()
                    summaryRow(systemImage: "trash.fill", color: tealAccent, title: "Marked for deletion", value: "\(markedForDeletion.count)")
                    if !deletedIDs.isEmpty {
                        Divider()
                        summaryRow(systemImage: "checkmark.circle", color: tealAccent, title: "Deleted", value: "\(deletedIDs.count)")
                        Divider()
                        summaryRow(systemImage: "internaldrive", color: tealAccent, title: "Space freed", value: PhotoLoader.formattedBytes(deletedBytes))
                    }
                }
                .padding(.horizontal, 16)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(colorScheme == .dark ? Color.cullDarkSurface : Color.cullSand.opacity(0.7))
                )

                if !markedForDeletion.isEmpty {
                    VStack(spacing: 8) {
                        Button {
                            showingReview = true
                        } label: {
                            Text("Review \(markedForDeletion.count) photo\(markedForDeletion.count == 1 ? "" : "s")")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 50)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.cullOrange)

                        if markedBytes > 0 {
                            Text("Could free up about \(PhotoLoader.formattedBytes(markedBytes))")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if filter.isActive {
                    VStack(spacing: 10) {
                        Button {
                            showingFilters = true
                        } label: {
                            Label("Apply new filters", systemImage: "line.3.horizontal.decrease.circle")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 50)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.cullTeal)

                        Button {
                            apply(.none)
                        } label: {
                            Text("Clear filters and see all photos")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .tint(tealAccent)
                    }
                } else {
                    Button {
                        openFilters()
                    } label: {
                        Label("Filter by year or type", systemImage: "sparkles")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.cullTeal)
                }

                HStack(spacing: 12) {
                    if canUndo {
                        Button {
                            undo()
                        } label: {
                            Label("Undo last", systemImage: "arrow.uturn.backward")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                        .tint(tealAccent)
                    }

                    Button {
                        Task { await loadPhotos() }
                    } label: {
                        Label("Shuffle again", systemImage: "shuffle")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .tint(tealAccent)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    private func summaryRow(systemImage: String, color: Color, title: String, value: String) -> some View {
        HStack {
            Label {
                Text(title)
            } icon: {
                Image(systemName: systemImage).foregroundStyle(color)
            }
            Spacer()
            Text(value)
                .font(.body.weight(.semibold))
                .monospacedDigit()
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Empty / No access

    private var noAccessView: some View {
        VStack(spacing: 16) {
            messageView(
                systemImage: "lock.circle",
                title: "Cullette needs access to your photos",
                message: "Allow access in Settings so you can sort through your library. Nothing is deleted without your confirmation."
            )
            .frame(maxHeight: nil)

            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            } label: {
                Text("Open Settings")
                    .font(.headline)
                    .frame(minWidth: 200, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.cullTeal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Filters are on but nothing (left) matches.
    private var noFilterMatchesView: some View {
        VStack(spacing: 16) {
            messageView(
                systemImage: "line.3.horizontal.decrease.circle",
                title: "No photos left here",
                message: "Nothing else matches \(filter.summary). Try different filters."
            )
            .frame(maxHeight: nil)

            Button {
                showingFilters = true
            } label: {
                Text("Apply new filters")
                    .font(.headline)
                    .frame(minWidth: 220, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.cullTeal)

            Button("Clear filters") {
                apply(.none)
            }
            .tint(tealAccent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func messageView(systemImage: String, title: String, message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 48))
                .foregroundStyle(tealAccent)
                .accessibilityHidden(true)
            Text(title)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
            Text(message)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Filters

    private func openFilters() {
        if store.isPro {
            showingFilters = true
        } else {
            showingPaywall = true
        }
    }

    private func apply(_ newFilter: PhotoFilter) {
        filter = newFilter
        toast = nil
        Task { await loadPhotos() }
    }

    // MARK: - Onboarding

    private func finishOnboarding() {
        hasSeenOnboarding = true
        // First launch: ask for photo access only after the user knows
        // what Cull does, not on top of the intro.
        if loadState == .loading {
            Task { await loadPhotos() }
        }
    }

    // MARK: - Decisions

    private func handleSwipe(_ direction: SwipeDirection) {
        record(direction == .left ? .delete : .keep)
    }

    private func record(_ decision: Decision) {
        guard currentIndex < photos.count else { return }

        let asset = photos[currentIndex]

        if decision == .delete {
            markedForDeletion.append(asset)
            // Only explain this once; after that the Undo button is enough.
            if !hasSeenDeletionToast {
                hasSeenDeletionToast = true
                toast = ToastMessage(text: "Marked for deletion", canUndo: true)
            }
        } else if toast?.canUndo == true {
            toast = nil
        }

        history.append(decision)
        decisionCount += 1

        topIsMoving = false
        currentIndex += 1
    }

    private func undo() {
        guard canUndo, let last = history.popLast() else { return }

        let index = currentIndex - 1
        let asset = photos[index]

        if last == .delete {
            markedForDeletion.removeAll { $0.localIdentifier == asset.localIdentifier }
        }

        toast = nil
        undoCount += 1

        topIsMoving = false
        currentIndex = index
    }

    private func prefetchUpcoming() {
        guard currentIndex < photos.count else { return }
        let end = min(currentIndex + 4, photos.count)
        PhotoLoader.prefetch(Array(photos[currentIndex..<end]))
    }

    // MARK: - Load Photos

    private func loadPhotos() async {
        #if DEBUG
        let started = Date()
        func lap(_ label: String) {
            print("⏱ \(label): \(String(format: "%.2f", Date().timeIntervalSince(started)))s")
        }
        #endif
        var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)

        if status == .notDetermined {
            status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        }

        // `.limited` used to fall through here and leave the app on an
        // endless spinner. Limited access works fine with the photos the
        // user chose to share.
        guard status == .authorized || status == .limited else {
            loadState = .noAccess
            return
        }
        #if DEBUG
        lap("Access granted")
        #endif

        let activeFilter = store.isPro ? filter : .none
        // Leave out anything still waiting in review (and, for type filters,
        // anything deleted this session) so it isn't shown twice.
        let marked = markedForDeletion
        let deleted = deletedIDs
        photos = await Task.detached(priority: .userInitiated) {
            // A random first photo is picked before the rest of the deck is
            // built, and its image starts loading immediately.
            let deck = activeFilter.makeDeck(excluding: marked, excludingIDs: deleted) { first in
                #if DEBUG
                print("⏱ First photo picked: \(String(format: "%.2f", Date().timeIntervalSince(started)))s")
                #endif
                PhotoLoader.warmUp([first])
            }
            // Then the next few, all in the background. Doing this first
            // touch of the library on the main thread froze the loading
            // animation for seconds.
            PhotoLoader.warmUp(Array(deck.dropFirst().prefix(3)))
            return deck
        }.value
        #if DEBUG
        lap("Deck of \(photos.count) photos ready")
        #endif
        currentIndex = 0
        history = []
        loadState = photos.isEmpty && markedForDeletion.isEmpty ? .empty : .ready
        prefetchUpcoming()
    }
}

// MARK: - Action Button

private struct ActionButton: View {
    let systemImage: String
    let accessibilityLabel: String
    let color: Color
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.36, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: size, height: size)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.12), lineWidth: 1))
                .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
                .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(accessibilityLabel)
    }
}

private struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Toast

struct ToastMessage: Equatable {
    let id = UUID()
    let text: String
    let canUndo: Bool
}

private struct ToastView: View {
    let message: ToastMessage
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(message.text)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            if message.canUndo {
                Button("Undo", action: onUndo)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.cullYellow)
                    .frame(minWidth: 44, minHeight: 44)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(minHeight: 52)
        .background(Color.cullDarkOuter.opacity(0.95), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
        .accessibilityElement(children: .contain)
    }
}

#Preview {
    ContentView()
}
