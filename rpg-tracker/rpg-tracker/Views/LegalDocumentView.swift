import SwiftUI
import WebKit
#if canImport(UIKit)
import UIKit
#endif

struct LegalDocumentRef: Identifiable {
    let id = UUID()
    let name: String
    let title: String
}

struct LegalDocumentView: View {
    let documentName: String

    nonisolated static func shouldOpenExternally(_ url: URL) -> Bool {
        guard !url.isFileURL else { return false }
        let scheme = url.scheme?.lowercased()
        return scheme == "mailto" || scheme == "http" || scheme == "https"
    }

    var body: some View {
        Group {
            if let url = Bundle.main.url(forResource: documentName, withExtension: "html", subdirectory: "Legal")
                ?? Bundle.main.url(forResource: documentName, withExtension: "html") {
                LegalWebView(url: url)
            } else {
                ContentUnavailableView(
                    "Document unavailable",
                    systemImage: "doc.text",
                    description: Text("Add \(documentName).html under Legal/ in the app bundle.")
                )
            }
        }
    }
}

private struct LegalWebView: UIViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            if url.isFileURL || url.scheme?.lowercased() == "about" {
                decisionHandler(.allow)
                return
            }
            if LegalDocumentView.shouldOpenExternally(url) {
                #if canImport(UIKit)
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
                #endif
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.cancel)
        }
    }
}
