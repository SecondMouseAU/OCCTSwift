import OCCTSwift
import Testing

/// A thread cut is judged by its volume, so a result with no volume to read cannot be accepted.
///
/// A blank that is loose faces encloses nothing, so whatever the boolean cuts out of it has a nil
/// `volume` too.
@Suite("Thread cut on a blank with no volume")
struct UnreadableVolumeThreadCutTests {

    @Test("threadedHole refuses a result whose volume cannot be read")
    func looseFaceBlankIsRefused() throws {
        let spec = try #require(ThreadSpec.parse("M10"))
        let block = try #require(Shape.cylinder(radius: 10, height: 12))
        let bore = try #require(
            Shape.cylinder(radius: spec.minorDiameter / 2, height: 14)?
                .translated(by: SIMD3(0, 0, -1)))
        let body = try #require(block.subtracting(bore))
        let loose = try #require(Shape.compound(body.faces().compactMap { Shape.fromFace($0) }))
        #expect(loose.volume == nil, "the blank has to have no volume for this to test anything")

        let tapped = loose.threadedHole(
            axisOrigin: .zero, axisDirection: SIMD3(0, 0, 1), spec: spec, depth: 9)
        #expect(tapped == nil)
    }
}
