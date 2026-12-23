import OCCTSwift
import Testing

/// Meshing a blank stores a triangulation on it, and OCCT's default box grows by the deflection.
///
/// `threadedShaft` reads the blank's axial extent from a box, so it has to ask for one that the
/// triangulation does not enter.
@Suite("Threading a blank that has been meshed")
struct MeshedBlankThreadTests {

    @Test("threadedShaft builds the same thread from a meshed blank as from a fresh one")
    func meshedBlankThreadsAsFresh() throws {
        let spec = try #require(ThreadSpec.parse("M10"))
        for deflection in [0.02, 0.5] {
            let blank = try #require(Shape.cylinder(radius: 5, height: 6))
            let fresh = try #require(
                blank.threadedShaft(
                    axisOrigin: .zero, axisDirection: SIMD3(0, 0, 1), spec: spec, length: 6))
            _ = try #require(blank.mesh(linearDeflection: deflection))
            let meshed = try #require(
                blank.threadedShaft(
                    axisOrigin: .zero, axisDirection: SIMD3(0, 0, 1), spec: spec, length: 6))

            #expect(meshed.faces().count == fresh.faces().count, "deflection \(deflection)")
            let freshVolume = try #require(fresh.volume)
            let meshedVolume = try #require(meshed.volume)
            #expect(
                abs(meshedVolume - freshVolume) < 1e-6 * freshVolume, "deflection \(deflection)")
        }
    }
}
