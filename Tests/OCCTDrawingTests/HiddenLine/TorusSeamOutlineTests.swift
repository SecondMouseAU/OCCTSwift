import Foundation
import OCCTSwift
import Testing

// OCCT's exact HLR gives the outline under a torus's seam meridian as hidden when that meridian
// lies on the silhouette (#3639). Carried patch 0083 (ledger row F0083) fixes it, and a kernel
// without the patch, the vanilla one among them, still has the limit, which `Drawing.project`
// documents, so the first test expects what the linked kernel holds. The torus has radii 30 and 8
// and is seen along -Y, where the view's y axis is model X, so the +X outline reaches y = 38.
@Suite("torus outline on its seam")
struct TorusSeamOutlineTests {
    private static let direction = SIMD3<Double>(0, -1, 0)

    /// The farthest the visible edges reach in the view's +y.
    private static func reach(_ drawing: Drawing?) -> Double? {
        drawing?.visibleEdges?.bounds?.max.y
    }

    @Test("exact projection with the seam on the silhouette draws what the kernel can")
    func seamOnSilhouetteOutline() {
        let torus = Shape.torus(majorRadius: 30, minorRadius: 8)
        let drawing = torus.flatMap { Drawing.project($0, direction: Self.direction) }
        let visible = Self.reach(drawing)
        let hidden = drawing?.hiddenEdges?.bounds
        #expect(visible != nil)
        #expect(hidden != nil)
        guard let visible, let hidden else { return }
        if Kernel.hasFix("F0083") == true {
            #expect(abs(visible - 38) < 0.01)
            // 30.015 measured on the kernel built with the fix: the hidden edges stop where the
            // tube's outline starts, give or take the split point on the seam.
            #expect(abs(hidden.max.y - 30) < 0.05)
        } else {
            // The outer half of the outline, out to 38, is among the hidden edges.
            #expect(visible < 31)
            #expect(abs(hidden.max.y - 38) < 0.01)
        }
    }

    @Test("turning the solid so its seam leaves the silhouette gives the whole outline")
    func turnedSolidKeepsOutline() {
        let torus = Shape.torus(majorRadius: 30, minorRadius: 8)?
            .rotated(axis: SIMD3(0, 0, 1), angle: .pi / 6)
        let reach = torus.flatMap { Self.reach(Drawing.project($0, direction: Self.direction)) }
        #expect(reach != nil)
        if let reach { #expect(abs(reach - 38) < 0.01) }
    }

    @Test("the polygonal projection gives the whole outline with the seam on the silhouette")
    func fastProjectionKeepsOutline() {
        let torus = Shape.torus(majorRadius: 30, minorRadius: 8)
        let reach = torus.flatMap {
            Self.reach(Drawing.projectFast($0, direction: Self.direction, deflection: 0.01))
        }
        #expect(reach != nil)
        if let reach { #expect(abs(reach - 38) < 0.05) }
    }
}
