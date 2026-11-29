import AppKit
import SwiftUI

/// Zoomable preview, based on the native magnification of `NSScrollView`:
/// trackpad pinch (centered under the fingers), two-finger double tap,
/// two-finger or mouse-wheel scrolling. The image stays centered when it is
/// smaller than the visible area.
///
/// `zoom` is relative to fit: 1 = whole image visible.
struct ZoomableImageView: NSViewRepresentable {
    static let zoomRange: ClosedRange<Double> = 1...8

    let image: CGImage
    @Binding var zoom: Double

    func makeCoordinator() -> Coordinator { Coordinator(zoom: $zoom) }

    func makeNSView(context: Context) -> PreviewScrollView {
        let view = PreviewScrollView()
        view.onUserZoom = { [coordinator = context.coordinator] newZoom in
            coordinator.zoom.wrappedValue = newZoom
        }
        return view
    }

    func updateNSView(_ view: PreviewScrollView, context: Context) {
        context.coordinator.zoom = $zoom
        view.setImage(image)
        view.apply(zoom: zoom)
    }

    @MainActor
    final class Coordinator {
        var zoom: Binding<Double>
        init(zoom: Binding<Double>) { self.zoom = zoom }
    }
}

final class PreviewScrollView: NSScrollView {
    /// Called when the user changes the zoom (pinch, double tap).
    var onUserZoom: ((Double) -> Void)?

    private let imageView = NSImageView()
    private let margin: CGFloat = 24
    private var fitMagnification: CGFloat = 1
    /// Current relative zoom (1 = fit).
    private var zoom: Double = 1
    private var isApplyingZoom = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        contentView = CenteringClipView()
        contentView.drawsBackground = false
        contentView.postsBoundsChangedNotifications = true
        drawsBackground = false
        hasHorizontalScroller = true
        hasVerticalScroller = true
        autohidesScrollers = true
        allowsMagnification = true
        imageView.imageScaling = .scaleAxesIndependently
        imageView.imageFrameStyle = .none
        imageView.isEditable = false
        imageView.unregisterDraggedTypes()  // let drag and drop through to SwiftUI
        documentView = imageView

        NotificationCenter.default.addObserver(
            self, selector: #selector(boundsDidChange),
            name: NSView.boundsDidChangeNotification, object: contentView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) non pris en charge") }

    func setImage(_ cgImage: CGImage) {
        let size = NSSize(width: cgImage.width, height: cgImage.height)
        imageView.image = NSImage(cgImage: cgImage, size: size)
        if imageView.frame.size != size {
            imageView.setFrameSize(size)
            refit()
        }
    }

    /// Zoom requested by the app (slider, menu): centered on the middle of the visible area.
    func apply(zoom newZoom: Double) {
        let clamped = min(ZoomableImageView.zoomRange.upperBound, max(ZoomableImageView.zoomRange.lowerBound, newZoom))
        guard abs(clamped - zoom) > 0.001 else { return }
        zoom = clamped
        let visible = contentView.documentVisibleRect
        withApplyingZoom {
            setMagnification(fitMagnification * CGFloat(clamped), centeredAt: NSPoint(x: visible.midX, y: visible.midY))
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        refit()
    }

    /// Recomputes the "fit" magnification and keeps the relative zoom.
    private func refit() {
        let doc = imageView.frame.size
        guard doc.width > 0, doc.height > 0, frame.width > 0, frame.height > 0 else { return }
        fitMagnification = max(0.001, min((frame.width - 2 * margin) / doc.width,
                                          (frame.height - 2 * margin) / doc.height))
        withApplyingZoom {
            minMagnification = fitMagnification * CGFloat(ZoomableImageView.zoomRange.lowerBound)
            maxMagnification = fitMagnification * CGFloat(ZoomableImageView.zoomRange.upperBound)
            magnification = fitMagnification * CGFloat(zoom)
        }
    }

    private func withApplyingZoom(_ body: () -> Void) {
        isApplyingZoom = true
        body()
        isApplyingZoom = false
    }

    /// Magnification change coming from the user (pinch…).
    @objc private func boundsDidChange(_ notification: Notification) {
        guard !isApplyingZoom else { return }
        let newZoom = Double(magnification / fitMagnification)
        guard abs(newZoom - zoom) > 0.001 else { return }
        zoom = newZoom
        // Outside of the current SwiftUI view update.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.onUserZoom?(self.zoom)
        }
    }
}

/// Keeps the document centered when it is smaller than the visible area.
final class CenteringClipView: NSClipView {
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var rect = super.constrainBoundsRect(proposedBounds)
        guard let doc = documentView else { return rect }
        if rect.width > doc.frame.width { rect.origin.x = (doc.frame.width - rect.width) / 2 }
        if rect.height > doc.frame.height { rect.origin.y = (doc.frame.height - rect.height) / 2 }
        return rect
    }
}
