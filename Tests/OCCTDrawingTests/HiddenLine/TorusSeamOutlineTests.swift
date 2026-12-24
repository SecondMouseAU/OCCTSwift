import Foundation
import OCCTSwift
import Testing
import simd

// OCCT's exact HLR gives the outline under a torus's seam meridian as hidden when that meridian
// lies on the silhouette (#3639). Not fixed: these pin the limit, which `Drawing.project`
// documents, and the two ways round it. The torus has radii 30 and 8 and is seen along -Y, where
// the view's y axis is model X, so the +X outline reaches y = 38.
@Suite("torus outline on its seam")
struct TorusSeamOutlineTests {
    private static let direction = SIMD3<Double>(0, -1, 0)

    /// The farthest the visible edges reach in the view's +y.
    private static func reach(_ drawing: Drawing?) -> Double? {
        drawing?.visibleEdges?.bounds?.max.y
    }

    @Test("exact projection loses the outer outline where the seam lies on the silhouette")
    func seamOnSilhouetteLosesOutline() {
        let torus = Shape.torus(majorRadius: 30, minorRadius: 8)
        let reach = torus.flatMap { Self.reach(Drawing.project($0, direction: Self.direction)) }
        #expect(reach != nil)
        // 30 on kernel 8.0.2. A kernel that draws the outline turns this red: retire the note.
        if let reach { #expect(reach < 31) }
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
