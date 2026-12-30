import CoreGraphics
import Foundation

/// 预览缩放档位与坐标换算（纯逻辑，便于单测）。
///
/// 缩放是叠加在预览基础字号之上的会话级倍率（不写 UserDefaults）：
/// 100% 时页面与未缩放一致；档位显式列举而非固定加减，和浏览器缩放手感一致。
enum PreviewZoom {
    static let steps: [CGFloat] = [0.5, 0.67, 0.75, 0.8, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]

    /// 默认档位（100%）在 `steps` 中的下标。
    static let defaultIndex = 5

    static var defaultZoom: CGFloat { steps[clampedIndex(defaultIndex)] }

    /// 键盘快捷键对应的缩放动作。
    enum KeyCommand: Equatable {
        case zoomIn
        case zoomOut
        case reset
    }

    /// 把按键映射为缩放动作（纯判据，便于单测）：⌘= / ⌘+ 放大，⌘− 缩小，⌘0 复位。
    ///
    /// `characters` 取 `NSEvent.charactersIgnoringModifiers`（已忽略 Shift）：
    /// ⌘⇧= 与 ⌘= 都得到 `"="`，所以一个分支同时覆盖两种习惯按法。
    static func keyCommand(characters: String, command: Bool, shift: Bool,
                           option: Bool, control: Bool) -> KeyCommand? {
        guard command, !option, !control else { return nil }
        switch characters {
        case "=", "+":
            return .zoomIn
        case "-" where !shift:
            return .zoomOut
        case "0" where !shift:
            return .reset
        default:
            return nil
        }
    }

    /// 下标 → 倍率（越界夹到端点）。
    static func zoom(at index: Int) -> CGFloat {
        steps[clampedIndex(index)]
    }

    /// 把任意下标夹到合法档位范围。
    static func clampedIndex(_ index: Int) -> Int {
        min(max(index, 0), steps.count - 1)
    }

    /// 按档位步进（`delta` 为 +1 放大 / -1 缩小），越过端点时停在端点。
    static func stepIndex(from index: Int, delta: Int) -> Int {
        clampedIndex(clampedIndex(index) + delta)
    }

    /// 百分比文案：`0.67` → `67%`。
    static func percentText(for zoom: CGFloat) -> String {
        "\(Int((zoom * 100).rounded()))%"
    }

    /// DOM 选区矩形（CSS px）→ 视图坐标（pt）。
    ///
    /// `pageZoom` 让 CSS 视口按倍率变窄重排（正文重新折行），而 JS 的
    /// `getBoundingClientRect()` 仍返回 CSS px——1 CSS px 对应 `zoom` pt，
    /// 所以选区浮条定位前必须按倍率换算。
    static func viewRect(fromCSSRect rect: CGRect, zoom: CGFloat) -> CGRect {
        CGRect(x: rect.minX * zoom, y: rect.minY * zoom,
               width: rect.width * zoom, height: rect.height * zoom)
    }
}
