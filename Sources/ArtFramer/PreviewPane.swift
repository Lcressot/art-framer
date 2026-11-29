import FramerCore
import SwiftUI

struct PreviewPane: View {
    @Environment(FramerModel.self) private var model
    @State private var isDropTarget = false

    var body: some View {
        @Bindable var model = model
        let _ = model.language  // re-render when the interface language changes
        VStack(spacing: 0) {
            ZStack {
                Color(nsColor: .underPageBackgroundColor)
                if let preview = model.preview {
                    ZoomableImageView(image: preview, zoom: $model.zoom)
                } else if model.isLoading {
                    ProgressView()
                } else {
                    placeholder
                }
                if isDropTarget {
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.accentColor, lineWidth: 3)
                        .padding(8)
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first else { return false }
                model.open(url)
                return true
            } isTargeted: {
                isDropTarget = $0
            }

            Divider()
            footer
        }
    }

    private var placeholder: some View {
        VStack(spacing: 10) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 48))
                .foregroundStyle(.tertiary)
            Text(tr("Drop an image here or open one with ⌘O", "Glissez une image ici ou ouvrez-la avec ⌘O"))
                .foregroundStyle(.secondary)
            Button(tr("Open Image…", "Ouvrir une image…")) { model.chooseImage() }
        }
    }

    /// Integer formatted for the interface language.
    private func n(_ value: Int) -> String { value.formatted(.number.locale(model.language.locale)) }

    private var footer: some View {
        @Bindable var model = model
        return HStack(spacing: 12) {
            if let source = model.source, let layout = model.layout {
                Text(tr("Source \(n(source.fullWidth)) × \(n(source.fullHeight)) px → output \(n(layout.canvas.width)) × \(n(layout.canvas.height)) px",
                         "Source \(n(source.fullWidth)) × \(n(source.fullHeight)) px → sortie \(n(layout.canvas.width)) × \(n(layout.canvas.height)) px"))
                    .monospacedDigit()
            }
            if model.isExporting {
                ProgressView().controlSize(.small)
            }
            if let status = model.statusMessage {
                Text(status).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Button { model.zoomOut() } label: { Image(systemName: "minus.magnifyingglass") }
                .buttonStyle(.borderless)
                .help(tr("Zoom out (⌘−)", "Zoom arrière (⌘−)"))
            Slider(value: $model.zoom, in: ZoomableImageView.zoomRange)
                .frame(width: 120)
                .controlSize(.small)
            Button { model.zoomIn() } label: { Image(systemName: "plus.magnifyingglass") }
                .buttonStyle(.borderless)
                .help(tr("Zoom in (⌘+)", "Zoom avant (⌘+)"))
            Button(tr("Fit", "Ajuster")) { model.zoomToFit() }
                .disabled(abs(model.zoom - 1) < 0.001)
                .help(tr("Fit to window (⌘0)", "Ajuster à la fenêtre (⌘0)"))
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}
