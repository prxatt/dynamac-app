import AppKit
import SwiftUI

/// Modal "Convert Image" dialog. `run()` returns the chosen options, or nil if cancelled.
@MainActor
enum ConvertImageDialog {
    static func run() -> ImageConversionOptions? {
        var result: ImageConversionOptions?
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 10),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Convert Image"
        window.isReleasedWhenClosed = false
        let view = ConvertImageForm(
            onConvert: { options in
                result = options
                NSApp.stopModal(withCode: .OK)
            },
            onCancel: { NSApp.stopModal(withCode: .cancel) })
        let hosting = NSHostingView(rootView: view)
        window.contentView = hosting
        window.setContentSize(hosting.fittingSize)
        window.center()
        let response = NSApp.runModal(for: window)
        window.orderOut(nil)
        ShelfWindowFocus.restore()
        return response == .OK ? result : nil
    }
}

private struct ConvertImageForm: View {
    let onConvert: (ImageConversionOptions) -> Void
    let onCancel: () -> Void

    @State private var options = ImageConversionOptions()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Form {
                Picker("Format", selection: $options.format) {
                    ForEach(ImageOutputFormat.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker("Image Size", selection: $options.size) {
                    ForEach(ImageSizePreset.allCases) { Text($0.rawValue).tag($0) }
                }
                if options.size == .custom {
                    TextField("Longest side (pixels)", value: $options.customDimension, format: .number)
                }
                Toggle("Preserve Metadata", isOn: $options.preserveMetadata)
                if options.format.supportsQuality {
                    LabeledContent("Compression") {
                        Slider(value: $options.quality, in: 0...1)
                            .accessibilityLabel("Compression")
                            .accessibilityValue(Text(options.quality, format: .percent.precision(.fractionLength(0))))
                    }
                }
            }
            .formStyle(.columns)

            HStack {
                Spacer()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
                Button("Convert") { onConvert(options) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 340)
    }
}
