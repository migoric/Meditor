import Foundation

/// 预览缩放时的阅读锚点。
///
/// `WKWebView.pageZoom` 是浏览器式缩放：CSS 视口宽度随倍率变化，正文会重新折行，
/// 单靠 `scrollY` 保持不住读者正在看的位置。这里在缩放前记录视口顶部参考点处的
/// DOM 元素（以「从容器到该元素的子节点下标路径」表示，缩放不改 DOM，路径稳定）
/// 及其相对视口的偏移；缩放后把同一元素放回同一视口高度。
///
/// 同一段脚本对 Markdown 预览（容器 `#content`）与 HTML 预览（容器 `body`）通用。
/// 还原是幂等的：紧跟一次 rAF 再校一次，兜住图片 / 字体 / 懒渲染图表的异步重排。
enum PreviewZoomAnchor {

    /// 采集锚点，返回 JSON 字符串 `{ path: [Int], offset: Number }`；无内容时返回 null。
    static let captureJS = """
    (function() {
      var root = document.getElementById('content') || document.body;
      if (!root || !root.children || root.children.length === 0) return null;
      var refY = Math.max(1, Math.min(window.innerHeight - 1, 48));
      var refX = Math.max(1, Math.min(window.innerWidth - 1, Math.round(window.innerWidth / 2)));
      var hit = document.elementFromPoint(refX, Math.round(refY));
      var path = [];
      var node = hit;
      while (node && node !== root) {
        var parent = node.parentElement;
        if (!parent) { node = null; break; }
        var idx = Array.prototype.indexOf.call(parent.children, node);
        if (idx < 0) { node = null; break; }
        path.unshift(idx);
        node = parent;
      }
      if (node !== root || path.length === 0) {
        // 参考点落在容器留白或根元素上：退回第一个底边低于参考线的顶层块
        path = [];
        for (var i = 0; i < root.children.length; i++) {
          if (root.children[i].getBoundingClientRect().bottom > refY) {
            path = [i];
            break;
          }
        }
      }
      if (path.length === 0) return null;
      var anchor = root;
      for (var j = 0; j < path.length; j++) {
        anchor = anchor && anchor.children ? anchor.children[path[j]] : null;
      }
      if (!anchor) return null;
      return JSON.stringify({ path: path, offset: anchor.getBoundingClientRect().top });
    })()
    """

    /// 还原锚点：`anchorJSON` 为 `captureJS` 的返回值，作为 JS 字符串字面量嵌入
    /// （经 `JSBridge.encode` 转义，锚点内容不可注入脚本）。
    static func restoreJS(anchorJSON: String) -> String {
        """
        (function() {
          var raw = \(JSBridge.encode(anchorJSON));
          var anchor;
          try { anchor = JSON.parse(raw); } catch (e) { return; }
          if (!anchor || !anchor.path) return;
          function apply() {
            var root = document.getElementById('content') || document.body;
            if (!root) return;
            var el = root;
            for (var i = 0; i < anchor.path.length; i++) {
              if (!el || !el.children) return;
              el = el.children[anchor.path[i]];
            }
            if (!el) return;
            var delta = el.getBoundingClientRect().top - anchor.offset;
            if (Math.abs(delta) > 0.5) {
              window.scrollTo({ top: Math.max(0, window.scrollY + delta), behavior: 'instant' });
            }
          }
          apply();
          if (window.requestAnimationFrame) {
            window.requestAnimationFrame(function() { window.requestAnimationFrame(apply); });
          }
        })();
        """
    }
}
