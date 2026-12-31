import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Opens the Files app picker for .ipa files without copying them into the app.
/// The returned URLs are security-scoped URLs to the original files.
struct DocumentPicker: UIViewControllerRepresentable {
    let onPick: ([URL]) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let ipaType = UTType(filenameExtension: "ipa") ?? UTType.data
        // .data is included so that .ipa files can always be selected, even if
        // iOS does not know the "ipa" type on this device.
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [ipaType, .data], asCopy: false)
        picker.allowsMultipleSelection = true
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([URL]) -> Void

        init(onPick: @escaping ([URL]) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls)
        }
    }
}
