import Testing

@testable import OCCTSwift

@Suite("Sheet.standardLayout view placement, ISO 5456-2")
struct StandardLayoutPlacementTests {
    @Test("The measured eye direction of a projection is the direction it was built with")
    func eyeDirectionMeasured() {
        let directions: [SIMD3<Double>] = [
            SIMD3(1, 0, 0), SIMD3(-1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, -1, 0),
            SIMD3(0, 0, 1), SIMD3(0.48, 0.6, 0.64),
        ]
        for direction in directions {
            guard
                let eye = standardViewEyeDirection({ Drawing.project($0, direction: direction) })
            else {
                Issue.record("no eye direction for \(direction)")
                continue
            }
            #expect(abs(eye.x - direction.x) < 1e-6, "\(direction)")
            #expect(abs(eye.y - direction.y) < 1e-6, "\(direction)")
            #expect(abs(eye.z - direction.z) < 1e-6, "\(direction)")
        }
    }

    // Clauses 5.1 and 5.2: the view from the right goes left of the front view in first angle
    // and right of it in third angle; the view from above goes below, and above.
    @Test("Cells for both methods and both kinds of side view")
    func cells() {
        for angle in [ProjectionAngle.first, ProjectionAngle.third] {
            for fromRight in [true, false] {
                let slots = standardViewSlots(projection: angle, sideIsViewFromRight: fromRight)
                let onRight = (angle == .third) == fromRight
                #expect((slots.side.0 > slots.front.0) == onRight)
                // Row 0 is the upper row.
                #expect((slots.top.1 < slots.front.1) == (angle == .third))
                #expect(slots.side.1 == slots.front.1)
                #expect(slots.top.0 == slots.front.0)
                #expect(slots.iso == (slots.side.0, slots.top.1))
            }
        }
        // A viewer at -Y has +X to the right; one at +Y has it to the left.
        #expect(isViewFromRight(side: SIMD3(1, 0, 0), front: SIMD3(0, -1, 0)))
        #expect(!isViewFromRight(side: SIMD3(1, 0, 0), front: SIMD3(0, 1, 0)))
    }

    @Test(
        "The laid out side view is on the side its direction relative to the front view requires",
        arguments: [ProjectionAngle.first, ProjectionAngle.third])
    func layout(angle: ProjectionAngle) {
        let sheet = Sheet(size: .a3, projection: angle)
        guard let box = Shape.box(width: 40, height: 30, depth: 20),
            let layout = sheet.standardLayout(of: box),
            let frontEye = standardViewEyeDirection({ Drawing.frontView(of: $0) }),
            let sideEye = standardViewEyeDirection({ Drawing.sideView(of: $0) })
        else {
            Issue.record("setup nil")
            return
        }
        func landed(_ view: StandardLayout.PlacedView) -> SIMD2<Double>? {
            guard let b = view.drawing.bounds(includeAnnotations: false) else { return nil }
            return view.offset + view.scale * ((b.min + b.max) / 2)
        }
        guard let front = landed(layout.front), let side = landed(layout.side),
            let top = landed(layout.top), let iso = layout.iso.flatMap(landed)
        else {
            Issue.record("placed view has no bounds")
            return
        }
        let viewersRight = SIMD3(-frontEye.y, frontEye.x, 0)
        let fromRight = (sideEye * viewersRight).sum() > 0
        #expect(abs((sideEye * viewersRight).sum()) > 0.99)
        #expect((side.x > front.x) == ((angle == .third) == fromRight))
        #expect((top.y > front.y) == (angle == .third))
        #expect(abs(side.y - front.y) < 1e-9)
        #expect(abs(top.x - front.x) < 1e-9)
        #expect(abs(iso.x - side.x) < 1e-9)
        #expect(abs(iso.y - top.y) < 1e-9)
    }
}
