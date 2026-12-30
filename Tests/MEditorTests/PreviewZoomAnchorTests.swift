import XCTest
import WebKit
@testable import MEditor

/// 缩放锚点：`pageZoom` 改变会让正文重新折行，缩放后必须把读者正在看的那一块
/// 放回视口里原来的高度（`PreviewZoomAnchor`）。
///
/// 真 WKWebView 测试分两层：
///   1. `restoreJS` 确实能按采集到的路径找到元素并滚回保存的视口偏移（先人为滚偏，
///      排除「WebKit 自己保住了位置」的幸运通过）；
///   2. Markdown 的 `#content` 容器与 HTML 的 `body` 两种根都走同一套脚本。
@MainActor
final class PreviewZoomAnchorTests: XCTestCase {

    override class func tearDown() {
        PreviewTestPage.tearDown()
        super.tearDown()
    }

    // MARK: - 脚本拼装

    func test_restoreJS_embedsAnchorAsEscapedLiteral() {
        let anchor = #"{"path":[1,0],"offset":-12.5}"#
        let js = PreviewZoomAnchor.restoreJS(anchorJSON: anchor)
        XCTAssertTrue(js.contains(JSBridge.encode(anchor)), "锚点必须以 JSON 转义后的字面量嵌入")
        XCTAssertTrue(js.contains("JSON.parse"), "还原脚本应当解析锚点而不是直接拼进 DOM 访问表达式")
    }

    // MARK: - 真 WKWebView：HTML 预览（body 根）

    func test_htmlBody_restoreReturnsAnchoredElementToSameOffset() async throws {
        let webView = try await Self.makeHTMLBodyWebView()
        try await Self.exerciseZoomRestore(webView: webView, label: "HTML body")
    }

    // MARK: - 真 WKWebView：Markdown 预览（#content 根）

    func test_markdownContent_restoreReturnsAnchoredElementToSameOffset() async throws {
        let (webView, _) = try await PreviewTestPage.makeWebView()
        var markdown = ""
        for i in 1...80 {
            markdown += "## 第 \(i) 节\n\n这一节有若干段正文，用来把预览页面撑得足够长。\n\n"
        }
        _ = try await PreviewTestPage.render(markdown, in: webView)
        try await Self.exerciseZoomRestore(webView: webView, label: "Markdown #content")
    }

    // MARK: - 共用流程

    /// 1. 滚动到页面中部；2. 采集锚点；3. 放大到 150%（触发重排）；
    /// 4. 人为滚偏 240pt（确保不是靠 WebKit 自己保住位置）；5. 还原并核对元素回到采集时的视口高度。
    private static func exerciseZoomRestore(webView: WKWebView, label: String) async throws {
        _ = try await PreviewTestPage.eval(
            "window.scrollTo(0, Math.min(900, Math.max(0, document.documentElement.scrollHeight - window.innerHeight - 1))); 1",
            webView
        )
        try await Task.sleep(nanoseconds: 200_000_000)

        guard let anchorJSON = try await PreviewTestPage.eval(PreviewZoomAnchor.captureJS, webView),
              let anchor = parseAnchor(anchorJSON) else {
            return XCTFail("[\(label)] 采集锚点失败：页面应当有内容且参考点落在块元素上")
        }
        let savedTop = try await Self.anchoredElementTop(anchorJSON, webView)
        XCTAssertEqual(savedTop, anchor.offset, accuracy: 0.5, "[\(label)] 采集的 offset 应等于该元素当前视口高度")

        // 放大（真实缩放路径：CSS 视口变窄、正文重新折行）
        let widthBefore = try await PreviewTestPage.eval("window.innerWidth", webView)
        webView.pageZoom = 1.5
        try await Task.sleep(nanoseconds: 400_000_000)
        let widthAfter = try await PreviewTestPage.eval("window.innerWidth", webView)
        XCTAssertLessThan(Double(widthAfter ?? "0") ?? 0, (Double(widthBefore ?? "0") ?? 0) * 0.9,
                          "[\(label)] pageZoom 放大后 CSS 视口应随倍率变窄（正文折行，锚点还原才有意义）")

        // 人为滚偏，排除 WebKit 自理的可能
        _ = try await PreviewTestPage.eval("window.scrollBy(0, -240); 1", webView)
        try await Task.sleep(nanoseconds: 150_000_000)
        let driftedTop = try await Self.anchoredElementTop(anchorJSON, webView)
        XCTAssertGreaterThan(abs(driftedTop - anchor.offset), 100,
                             "[\(label)] 人为滚偏后元素不应还在原位（否则测试没区分能力）")

        // 还原（脚本含一次 rAF 二次校正）
        _ = try await PreviewTestPage.eval(PreviewZoomAnchor.restoreJS(anchorJSON: anchorJSON) + "\n; 1;", webView)
        try await Task.sleep(nanoseconds: 300_000_000)

        let restoredTop = try await Self.anchoredElementTop(anchorJSON, webView)
        XCTAssertEqual(restoredTop, anchor.offset, accuracy: 2.0,
                       "[\(label)] 缩放还原后锚定元素应回到采集时的视口高度（实际 \(restoredTop)，期望 \(anchor.offset)）")
    }

    // MARK: - 夹具

    private struct Anchor: Decodable {
        let path: [Int]
        let offset: Double
    }

    private static func parseAnchor(_ json: String) -> Anchor? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(Anchor.self, from: data)
    }

    /// 在页面里按锚点路径找到同一元素，返回它的 `getBoundingClientRect().top`。
    private static func anchoredElementTop(_ anchorJSON: String, _ webView: WKWebView) async throws -> Double {
        let literal = try PreviewTestPage.jsStringLiteral(anchorJSON)
        let js = """
        (function() {
          var anchor = JSON.parse(\(literal));
          var el = document.getElementById('content') || document.body;
          for (var i = 0; i < anchor.path.length; i++) { el = el.children[anchor.path[i]]; }
          return el ? el.getBoundingClientRect().top : NaN;
        })()
        """
        guard let raw = try await PreviewTestPage.eval(js, webView), let value = Double(raw), !value.isNaN else {
            throw XCTSkip("拿不到锚定元素的 rect")
        }
        return value
    }

    /// 用预览测试夹具的已知可用页面，把 body 换成 80 段纯 HTML（无 `#content`），
    /// 覆盖 HTML 预览的「body 为锚点容器」路径。
    private static func makeHTMLBodyWebView() async throws -> WKWebView {
        let (webView, _) = try await PreviewTestPage.makeWebView()
        _ = try await PreviewTestPage.eval(
            """
            (function() {
              document.body.innerHTML = '';
              for (var i = 1; i <= 80; i++) {
                var p = document.createElement('p');
                p.textContent = 'HTML 正文第 ' + i + ' 段，内容足够长以触发折行并撑开页面高度。';
                document.body.appendChild(p);
              }
              return 1;
            })()
            """,
            webView
        )
        return webView
    }
}
