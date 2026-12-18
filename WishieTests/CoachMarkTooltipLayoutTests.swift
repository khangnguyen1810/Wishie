import Testing
import CoreGraphics
@testable import Wishie

struct CoachMarkTooltipLayoutTests {
    struct Case: Sendable {
        let midX: CGFloat
        let width: CGFloat
        let expected: CGFloat?
    }

    @Test(arguments: [
        Case(midX: 500, width: 1000, expected: 320),   // centred under the target
        Case(midX: 40, width: 800, expected: 20),      // clamped to the left margin
        Case(midX: 790, width: 800, expected: 420),    // clamped to width - 380
        Case(midX: 300, width: 599, expected: nil),    // narrow keeps today's layout
        Case(midX: 300, width: 390, expected: nil),
        Case(midX: 300, width: 600, expected: 120)     // threshold is inclusive
    ])
    func tooltipLeadingX(_ testCase: Case) {
        let result = CoachMarkOverlayView.tooltipLeadingX(
            targetMidX: testCase.midX,
            containerWidth: testCase.width
        )
        #expect(result == testCase.expected)
    }
}
