import SwiftUI

/// Cull Pro: choose which photos to swipe through.
struct FilterView: View {
    let onApply: (PhotoFilter) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var draft: PhotoFilter
    @State private var dateMode: DateMode
    @State private var selectedYear: Int?
    @State private var customStart: Date
    @State private var customEnd: Date

    @State private var years: [Int] = []
    @State private var matchCount: Int?

    private enum DateMode: String, CaseIterable, Identifiable {
        case anyTime = "Any time"
        case year = "Year"
        case custom = "Custom"
        var id: String { rawValue }
    }

    init(current: PhotoFilter, onApply: @escaping (PhotoFilter) -> Void) {
        self.onApply = onApply
        _draft = State(initialValue: current)

        let monthAgo = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
        switch current.date {
        case .anyTime:
            _dateMode = State(initialValue: .anyTime)
            _selectedYear = State(initialValue: nil)
            _customStart = State(initialValue: monthAgo)
            _customEnd = State(initialValue: .now)
        case .year(let year):
            _dateMode = State(initialValue: .year)
            _selectedYear = State(initialValue: year)
            _customStart = State(initialValue: monthAgo)
            _customEnd = State(initialValue: .now)
        case .custom(let start, let end):
            _dateMode = State(initialValue: .custom)
            _selectedYear = State(initialValue: nil)
            _customStart = State(initialValue: start)
            _customEnd = State(initialValue: end)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    whenSection
                    typeSection
                    favoritesSection
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) {
                applyBar
            }
            .background(Color.cullDarkBackground.ignoresSafeArea())
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Reset") {
                        withAnimation(.snappy) {
                            dateMode = .anyTime
                            selectedYear = nil
                            draft = .none
                        }
                    }
                    .disabled(!draft.isActive)
                }
            }
        }
        .tint(Color.cullSeafoam)
        .task {
            years = await Task.detached { PhotoFilter.availableYears() }.value
            if dateMode == .year, selectedYear == nil {
                selectedYear = years.first
            }
        }
        .task(id: draft) {
            matchCount = nil
            let filter = draft
            // Small pause so rapid taps don't each trigger a count.
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            let count = await Task.detached { filter.fetchAssets().count }.value
            if !Task.isCancelled { matchCount = count }
        }
        .onChange(of: dateMode) { _, _ in syncDate() }
        .onChange(of: selectedYear) { _, _ in syncDate() }
        .onChange(of: customStart) { _, _ in syncDate() }
        .onChange(of: customEnd) { _, _ in syncDate() }
    }

    // MARK: - When

    private var whenSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("When")

            Picker("When", selection: $dateMode) {
                ForEach(DateMode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            switch dateMode {
            case .anyTime:
                EmptyView()
            case .year:
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(years, id: \.self) { year in
                            Chip(title: String(year), isSelected: selectedYear == year) {
                                selectedYear = year
                            }
                        }
                    }
                }
            case .custom:
                VStack(spacing: 4) {
                    DatePicker("From", selection: $customStart, in: ...Date.now, displayedComponents: .date)
                    DatePicker("To", selection: $customEnd, in: ...Date.now, displayedComponents: .date)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.cullDarkSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    // MARK: - Type

    private var typeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                sectionTitle("Type")
                Spacer()
                Text(draft.types.isEmpty ? "All types" : "Any of these")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(PhotoType.allCases) { type in
                    TypeTile(type: type, isSelected: draft.types.contains(type)) {
                        withAnimation(.snappy) {
                            if draft.types.contains(type) {
                                draft.types.remove(type)
                            } else {
                                draft.types.insert(type)
                            }
                        }
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: draft.types)
    }

    // MARK: - Favorites

    private var favoritesSection: some View {
        Toggle(isOn: $draft.skipFavorites) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Skip favorites").font(.headline)
                Text("Leave out photos you've hearted in Photos.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .tint(Color.cullOrange)
        .padding(14)
        .background(Color.cullDarkSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Apply

    private var applyBar: some View {
        Button {
            onApply(draft)
            dismiss()
        } label: {
            Group {
                if let matchCount {
                    Text(matchCount == 0
                         ? "No matching photos"
                         : "Show \(matchCount.formatted()) photo\(matchCount == 1 ? "" : "s")")
                } else {
                    ProgressView().tint(.white)
                }
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color.cullOrange)
        .disabled(matchCount == nil || matchCount == 0)
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(.regularMaterial)
    }

    // MARK: - Helpers

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(.title3, design: .rounded, weight: .bold))
            .foregroundStyle(Color.cullSand)
            .accessibilityAddTraits(.isHeader)
    }

    private func syncDate() {
        switch dateMode {
        case .anyTime:
            draft.date = .anyTime
        case .year:
            if selectedYear == nil { selectedYear = years.first }
            draft.date = selectedYear.map { .year($0) } ?? .anyTime
        case .custom:
            draft.date = .custom(start: customStart, end: customEnd)
        }
    }
}

// MARK: - Pieces

private struct Chip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .padding(.horizontal, 16)
                .frame(minHeight: 40)
                .foregroundStyle(isSelected ? Color.white : Color.cullSand)
                .background(
                    Capsule().fill(isSelected ? Color.cullOrange : Color.cullDarkSurface)
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct TypeTile: View {
    let type: PhotoType
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: type.systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 22)
                Text(type.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Color.cullOrange : .secondary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 52)
            .foregroundStyle(Color.cullSand)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.cullDarkSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isSelected ? Color.cullOrange : .clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
