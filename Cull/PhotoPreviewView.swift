import SwiftUI
import Photos

/// Full-screen view of one photo. Pinch or double-tap to zoom.
///
/// When `isMarkedForDeletion` is given (from the review screen) a button at
/// the bottom lets the user switch the photo between Delete and Keep.
struct PhotoPreviewView: View {
    let asset: PHAsset
    var isMarkedForDeletion: Binding<Bool>? = nil

    @Environment(\.dismiss) private var dismiss

    @State private var image: UIImage?
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var lastPan: CGSize = .zero

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .offset(pan)
                    .gesture(zoomGesture.simultaneously(with: panGesture))
                    .onTapGesture(count: 2) {
                        withAnimation(.spring(response: 0.3)) {
                            if scale > 1 {
                                resetZoom()
                            } else {
                                scale = 2.5
                                lastScale = 2.5
                            }
                        }
                    }
                    .accessibilityLabel(asset.accessibilityDescription)
                    .accessibilityAddTraits(.isImage)
                    .ignoresSafeArea()
            } else {
                ProgressView()
                    .tint(.white)
                    .controlSize(.large)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.5), in: Circle())
            }
            .padding()
            .accessibilityLabel("Close")
        }
        .overlay(alignment: .bottom) {
            if let isMarkedForDeletion {
                Button {
                    isMarkedForDeletion.wrappedValue.toggle()
                } label: {
                    Label(
                        isMarkedForDeletion.wrappedValue ? "Marked for deletion — tap to keep" : "Keeping — tap to delete",
                        systemImage: isMarkedForDeletion.wrappedValue ? "trash.fill" : "heart.fill"
                    )
                    .font(.headline)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .frame(minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(isMarkedForDeletion.wrappedValue ? Color.cullOrange : Color.cullTeal)
                .padding(.bottom, 24)
                .sensoryFeedback(.selection, trigger: isMarkedForDeletion.wrappedValue)
            }
        }
        .statusBarHidden()
        .task(id: asset.localIdentifier) {
            let options = PHImageRequestOptions()
            options.deliveryMode = .opportunistic
            options.isNetworkAccessAllowed = true

            PhotoLoader.manager.requestImage(
                for: asset,
                targetSize: PHImageManagerMaximumSize,
                contentMode: .aspectFit,
                options: options
            ) { result, info in
                let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                guard let result else { return }
                DispatchQueue.main.async {
                    if image == nil || !degraded {
                        image = result
                    }
                }
            }
        }
    }

    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = min(max(lastScale * value.magnification, 1), 6)
            }
            .onEnded { _ in
                lastScale = scale
                if scale <= 1 {
                    withAnimation(.spring(response: 0.3)) { resetZoom() }
                }
            }
    }

    private var panGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard scale > 1 else { return }
                pan = CGSize(
                    width: lastPan.width + value.translation.width,
                    height: lastPan.height + value.translation.height
                )
            }
            .onEnded { value in
                if scale > 1 {
                    lastPan = pan
                } else if value.translation.height > 120 {
                    // Pull down to close when not zoomed in.
                    dismiss()
                }
            }
    }

    private func resetZoom() {
        scale = 1
        lastScale = 1
        pan = .zero
        lastPan = .zero
    }
}
