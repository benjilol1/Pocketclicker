import SwiftUI
import WebKit
import AVFoundation

final class PocketSchemeHandler: NSObject, WKURLSchemeHandler {
    private let fm = FileManager.default

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(NSError(domain: "PocketScheme", code: 400))
            return
        }
        let rawPath = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let fileURL = resolveLocalFile(relativePath: rawPath)

        guard let targetURL = fileURL, let data = try? Data(contentsOf: targetURL) else {
            let notFound = HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: ["Access-Control-Allow-Origin": "*"])!
            urlSchemeTask.didReceive(notFound)
            urlSchemeTask.didFinish()
            return
        }

        let mime = mimeType(for: targetURL.pathExtension.lowercased())
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
            "Content-Type": mime,
            "Content-Length": "\(data.count)",
            "Access-Control-Allow-Origin": "*",
            "Cache-Control": "no-cache"
        ])!
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}

    private func resolveLocalFile(relativePath: String) -> URL? {
        if relativePath.hasPrefix("characters/") {
            let sub = String(relativePath.dropFirst("characters/".count))
            let imported = CompanionStore.shared.importedCharactersURL.appendingPathComponent(sub)
            if fm.fileExists(atPath: imported.path) { return imported }
            if let bundled = CompanionStore.shared.bundledCharactersURL?.appendingPathComponent(sub),
               fm.fileExists(atPath: bundled.path) { return bundled }
            return nil
        }
        if let engineRoot = Bundle.main.url(forResource: "WebEngine", withExtension: nil) {
            let candidate = engineRoot.appendingPathComponent(relativePath)
            if fm.fileExists(atPath: candidate.path) { return candidate }
        }
        return nil
    }

    private func mimeType(for ext: String) -> String {
        switch ext {
        case "html", "htm": return "text/html; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "js", "mjs": return "application/javascript; charset=utf-8"
        case "json": return "application/json; charset=utf-8"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "webp": return "image/webp"
        case "gif": return "image/gif"
        case "svg": return "image/svg+xml"
        case "mp3": return "audio/mpeg"
        case "wav": return "audio/wav"
        case "m4a": return "audio/mp4"
        case "ogg": return "audio/ogg"
        case "woff2": return "font/woff2"
        case "ttf": return "font/ttf"
        default: return "application/octet-stream"
        }
    }
}

final class WebStageBridge: NSObject, WKScriptMessageHandler {
    weak var webView: WKWebView?
    var onMessage: (([String: Any]) -> Void)?

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "pocketSync", let dict = message.body as? [String: Any] else { return }
        onMessage?(dict)
    }

    private func jsEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\n", with: " ")
    }

    func setMode(_ mode: String) {
        webView?.evaluateJavaScript("window.__setMode && window.__setMode('\(mode)');", completionHandler: nil)
    }

    func setBackdrop(_ backdrop: StageBackdrop) {
        webView?.evaluateJavaScript("window.__setBackdrop && window.__setBackdrop('\(backdrop.rawValue)');", completionHandler: nil)
    }

    func setScale(_ sizePx: Double) {
        webView?.evaluateJavaScript("window.__setScale && window.__setScale(\(Int(sizePx)));", completionHandler: nil)
    }

    func resetLayout() {
        webView?.evaluateJavaScript("window.__resetLayout && window.__resetLayout();", completionHandler: nil)
    }

    func startBanter() {
        webView?.evaluateJavaScript("window.__startBanter && window.__startBanter();", completionHandler: nil)
    }

    func giveProp(_ propId: String) {
        webView?.evaluateJavaScript("window.__giveProp && window.__giveProp('\(propId)');", completionHandler: nil)
    }

    func talkCategory(_ categoryKey: String) {
        webView?.evaluateJavaScript("window.__talkCategory && window.__talkCategory('\(categoryKey)');", completionHandler: nil)
    }

    func talkFreeText(_ text: String) {
        let escaped = jsEscape(text)
        webView?.evaluateJavaScript("window.__talkFreeText && window.__talkFreeText('\(escaped)');", completionHandler: nil)
    }

    func setBeatBpm(_ bpm: Int) {
        webView?.evaluateJavaScript("window.__setBeatBpm && window.__setBeatBpm(\(bpm));", completionHandler: nil)
    }

    func reloadPair(leftId: String, rightId: String) {
        webView?.evaluateJavaScript("window.__reloadPair && window.__reloadPair('\(leftId)', '\(rightId)');", completionHandler: nil)
    }
}

struct WebStageView: UIViewRepresentable {
    let bridge: WebStageBridge
    let leftId: String
    let rightId: String
    let backdrop: StageBackdrop

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(PocketSchemeHandler(), forURLScheme: "pocketclicker")
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.add(bridge, name: "pocketSync")

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        bridge.webView = webView

        if let url = URL(string: "pocketclicker://app/stage.html?left=\(leftId)&right=\(rightId)&bg=\(backdrop.rawValue)") {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
