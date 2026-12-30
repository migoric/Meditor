import AppKit
import SwiftUI

/// 预览缩放的键盘别名：⌘= 与 ⌘+ 同义，而一个菜单项只能绑定一个键。
///
/// 菜单项（`MEditorApp` 的「显示 › 放大 / 缩小 / 实际大小」）负责可见性与点击，
/// 本地监视器补上等价按法并在主线程同步消费事件（返回 nil），避免与菜单快捷键
/// 各触发一次。仅拦截 ⌘ / ⌘⇧ 组合，其余按键原样放行。
@MainActor
struct PreviewZoomKeyMonitor: NSViewRepresentable {
    let state: AppState

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.install(state: state)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.remove()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor
    final class Coordinator {
        private var monitor: Any?

        func install(state: AppState) {
            remove()
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                // 本地监视器在主线程事件分发中同步触发，且必须同步返回（消费/放行）。
                MainActor.assumeIsolated {
                    guard let command = Self.command(for: event, state: state) else { return event }
                    Self.perform(command, on: state)
                    return nil
                }
            }
        }

        func remove() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        /// 非缩放快捷键 / 无预览时返回 nil（放行，交回系统与菜单）。
        static func command(for event: NSEvent, state: AppState) -> PreviewZoom.KeyCommand? {
            guard state.canAdjustPreviewZoom,
                  let characters = event.charactersIgnoringModifiers else { return nil }
            let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
            return PreviewZoom.keyCommand(
                characters: characters,
                command: flags.contains(.command),
                shift: flags.contains(.shift),
                option: flags.contains(.option),
                control: flags.contains(.control)
            )
        }

        static func perform(_ command: PreviewZoom.KeyCommand, on state: AppState) {
            switch command {
            case .zoomIn: state.zoomPreviewIn()
            case .zoomOut: state.zoomPreviewOut()
            case .reset: state.resetPreviewZoom()
            }
        }
    }
}
