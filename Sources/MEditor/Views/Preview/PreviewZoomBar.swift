import SwiftUI

/// 预览底部悬浮缩放条：− / 百分比（点击重置为 100%）/ +。
/// Markdown 与 HTML 预览共用；倍率来自 `AppState.previewZoom`（会话级）。
@MainActor
struct PreviewZoomBar: View {
    let theme: PreviewTheme
    @Environment(AppState.self) private var state
    @State private var hovered: String?

    private var percentText: String {
        PreviewZoom.percentText(for: state.previewZoom)
    }

    var body: some View {
        HStack(spacing: 0) {
            iconButton(id: "out", icon: "minus",
                       help: L("preview.zoomOut"),
                       disabled: !state.canZoomPreviewOut) {
                state.zoomPreviewOut()
            }

            Button {
                state.resetPreviewZoom()
            } label: {
                Text(percentText)
                    .font(DS.Font.mono(11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(foreground(for: "reset"))
                    .frame(minWidth: 42)
                    .padding(.vertical, 4)
                    .background(highlight(for: "reset"))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .fixedSize()
            .help(L("preview.zoomReset"))
            .accessibilityLabel(L("preview.zoomReset"))
            .accessibilityValue(percentText)
            .accessibilityIdentifier("previewZoom.reset")
            .onHover { hovered = $0 ? "reset" : nil }

            iconButton(id: "in", icon: "plus",
                       help: L("preview.zoomIn"),
                       disabled: !state.canZoomPreviewIn) {
                state.zoomPreviewIn()
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
        .dsElevation(.floatingBar)
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                .strokeBorder(Color.primary.opacity(theme.isDark ? 0.12 : 0.07),
                              lineWidth: DS.Stroke.hairline)
        )
        .animation(DS.Motion.micro, value: hovered)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("previewZoom.bar")
    }

    private func iconButton(id: String, icon: String, help: String,
                            disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .symbolRenderingMode(.hierarchical)
                .font(DS.Font.label(11, weight: .semibold))
                .foregroundStyle(foreground(for: id, disabled: disabled))
                .frame(width: 22, height: 22)
                .background(highlight(for: id))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .disabled(disabled)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityIdentifier("previewZoom.\(id)")
        .onHover { hovered = $0 ? id : nil }
    }

    private func foreground(for id: String, disabled: Bool = false) -> Color {
        if disabled { return Color.primary.opacity(0.22) }
        return Color.primary.opacity(hovered == id ? 0.85 : 0.55)
    }

    private func highlight(for id: String) -> some View {
        RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
            .fill(hovered == id ? Color.primary.opacity(0.07) : Color.clear)
    }
}
