// Simulator fixture that shares a PDF through the system activity controller.
import SwiftUI
import UIKit

struct SharePDF: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let file = Bundle.main.url(forResource: "renungan", withExtension: "pdf")!
        return UIActivityViewController(activityItems: [file], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

@main
struct Sender: App {
    @State private var sharing = false
    var body: some Scene {
        WindowGroup {
            Button("Share PDF") { sharing = true }
                .sheet(isPresented: $sharing) { SharePDF() }
        }
    }
}
