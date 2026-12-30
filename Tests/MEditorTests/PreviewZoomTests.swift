import XCTest
@testable import MEditor

final class PreviewZoomTests: XCTestCase {

    func test_default_isOneHundredPercent() {
        XCTAssertEqual(PreviewZoom.defaultZoom, 1.0)
        XCTAssertEqual(PreviewZoom.steps[PreviewZoom.defaultIndex], 1.0)
        XCTAssertEqual(PreviewZoom.percentText(for: PreviewZoom.defaultZoom), "100%")
    }

    func test_steps_strictlyIncreasingWithinBounds() {
        let steps = PreviewZoom.steps
        XCTAssertGreaterThan(steps.count, 1)
        XCTAssertGreaterThanOrEqual(steps.first ?? 0, 0.5)
        XCTAssertLessThanOrEqual(steps.last ?? 0, 3.0)
        for index in 1..<steps.count {
            XCTAssertGreaterThan(steps[index], steps[index - 1], "档位必须严格递增")
        }
    }

    func test_stepIndex_movesOneStepAtATime() {
        let zoomIn = PreviewZoom.stepIndex(from: PreviewZoom.defaultIndex, delta: 1)
        let zoomOut = PreviewZoom.stepIndex(from: PreviewZoom.defaultIndex, delta: -1)
        XCTAssertEqual(PreviewZoom.steps[zoomIn], 1.1)
        XCTAssertEqual(PreviewZoom.steps[zoomOut], 0.9)
    }

    func test_stepIndex_clampsAtBothEnds() {
        let last = PreviewZoom.steps.count - 1
        XCTAssertEqual(PreviewZoom.stepIndex(from: last, delta: 1), last)
        XCTAssertEqual(PreviewZoom.stepIndex(from: 0, delta: -1), 0)
        XCTAssertEqual(PreviewZoom.stepIndex(from: -5, delta: 0), 0)
        XCTAssertEqual(PreviewZoom.stepIndex(from: last + 5, delta: 0), last)
    }

    func test_percentText_roundsToWholePercent() {
        XCTAssertEqual(PreviewZoom.percentText(for: 0.67), "67%")
        XCTAssertEqual(PreviewZoom.percentText(for: 1.25), "125%")
        XCTAssertEqual(PreviewZoom.percentText(for: 3.0), "300%")
    }

    func test_viewRect_scalesCSSPixelsByZoom() {
        let css = CGRect(x: 10, y: 20, width: 100, height: 40)
        XCTAssertEqual(PreviewZoom.viewRect(fromCSSRect: css, zoom: 1.5),
                       CGRect(x: 15, y: 30, width: 150, height: 60))
        XCTAssertEqual(PreviewZoom.viewRect(fromCSSRect: css, zoom: 1), css)
    }

    // MARK: - 快捷键映射

    func test_keyCommand_zoomInAcceptsBothEqualsAndPlus() {
        // ⌘= 与 ⌘⇧=（charactersIgnoringModifiers 都是 "="）都算放大
        XCTAssertEqual(PreviewZoom.keyCommand(characters: "=", command: true, shift: false,
                                              option: false, control: false), .zoomIn)
        XCTAssertEqual(PreviewZoom.keyCommand(characters: "=", command: true, shift: true,
                                              option: false, control: false), .zoomIn)
        XCTAssertEqual(PreviewZoom.keyCommand(characters: "+", command: true, shift: false,
                                              option: false, control: false), .zoomIn)
    }

    func test_keyCommand_zoomOutAndResetOnlyWithoutShift() {
        XCTAssertEqual(PreviewZoom.keyCommand(characters: "-", command: true, shift: false,
                                              option: false, control: false), .zoomOut)
        XCTAssertEqual(PreviewZoom.keyCommand(characters: "0", command: true, shift: false,
                                              option: false, control: false), .reset)
        XCTAssertNil(PreviewZoom.keyCommand(characters: "_", command: true, shift: true,
                                            option: false, control: false))
        XCTAssertNil(PreviewZoom.keyCommand(characters: "0", command: true, shift: true,
                                            option: false, control: false))
    }

    func test_keyCommand_requiresCommandWithoutOtherModifiers() {
        XCTAssertNil(PreviewZoom.keyCommand(characters: "=", command: false, shift: false,
                                            option: false, control: false))
        XCTAssertNil(PreviewZoom.keyCommand(characters: "=", command: true, shift: false,
                                            option: true, control: false))
        XCTAssertNil(PreviewZoom.keyCommand(characters: "=", command: true, shift: false,
                                            option: false, control: true))
        XCTAssertNil(PreviewZoom.keyCommand(characters: "x", command: true, shift: false,
                                            option: false, control: false))
    }

    // MARK: - AppState 会话级步进

    @MainActor
    func test_appState_zoomStepsAndResets() {
        let state = AppState()
        XCTAssertEqual(state.previewZoom, 1.0)
        state.zoomPreviewIn()
        XCTAssertEqual(state.previewZoom, 1.1)
        state.zoomPreviewOut()
        state.zoomPreviewOut()
        XCTAssertEqual(state.previewZoom, 0.9)
        state.resetPreviewZoom()
        XCTAssertEqual(state.previewZoom, 1.0)
    }

    @MainActor
    func test_appState_zoomClampsAtBounds() {
        let state = AppState()
        for _ in 0..<(PreviewZoom.steps.count + 5) { state.zoomPreviewIn() }
        XCTAssertEqual(state.previewZoom, PreviewZoom.steps.last)
        XCTAssertFalse(state.canZoomPreviewIn)
        for _ in 0..<(PreviewZoom.steps.count + 5) { state.zoomPreviewOut() }
        XCTAssertEqual(state.previewZoom, PreviewZoom.steps.first)
        XCTAssertFalse(state.canZoomPreviewOut)
    }
}
