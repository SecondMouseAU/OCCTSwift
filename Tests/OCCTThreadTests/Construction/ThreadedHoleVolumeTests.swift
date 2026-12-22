import Foundation
import Testing

@testable import OCCTSwift

/// A tapped hole's `Shape.volume` agrees with the volume its own triangulation encloses.
///
/// It read up to 2.2% off where the thread was the analytic helicoid.
///
/// The analytic cutter is three BSpline faces of 320 to 400 knot spans each, which the boolean keeps
/// as the thread surface. `BRepGProp::VolumeProperties` integrates a face with one Gauss rule over
/// its whole parameter range; its own formula asks for 2560 points on a face like the M10 one below
/// and is clamped to 61. The face integrals then do not add up to a closed surface's volume: the
/// same faces summed about the axis instead of about the shell's vertex mean give a different total.
/// The size of the error is not monotone in the length of the thread (+2.2% on the M10 below,
/// -1.6% on the M30), so no single case stands for the rest, and the suite holds one of each sign.
///
/// The reference is the volume of the shape's own triangulation. It involves no quadrature, so it
/// shares nothing with the integral `volume` reads. A triangulation sits a little under the true
/// volume (chord error, and edge tolerances of about 0.1 mm on the M10 hole), so the tolerance is
/// 0.5% where the defect was 2.2%.
@Suite("Shape.volume of a threaded hole whose thread is a long BSpline helicoid")
struct ThreadedHoleVolumeTests {

    /// Sum of signed tetrahedra over the triangulation, the issue's own measure. `Mesh.vertices` and
    /// `Mesh.indices` rebuild their arrays on every access, so each is read once.
    private func tessellatedVolume(_ shape: Shape) -> Double? {
        guard let mesh = shape.mesh(linearDeflection: 0.01, angularDeflection: 0.1) else {
            return nil
        }
        let vertices = mesh.vertices
        let indices = mesh.indices
        var volume = 0.0
        for k in stride(from: 0, to: indices.count, by: 3) {
            let a = SIMD3<Double>(vertices[Int(indices[k])])
            let b = SIMD3<Double>(vertices[Int(indices[k + 1])])
            let c = SIMD3<Double>(vertices[Int(indices[k + 2])])
            volume += dotProduct(a, crossProduct(b, c)) / 6
        }
        return volume
    }

    /// A bored block, tapped to `designation` over its whole depth (twice the nominal diameter).
    private func tappedHole(_ designation: String, leftHanded: Bool) -> Shape? {
        guard let parsed = ThreadSpec.parse(designation) else { return nil }
        let spec = ThreadSpec(
            form: parsed.form, nominalDiameter: parsed.nominalDiameter, pitch: parsed.pitch,
            leftHanded: leftHanded)
        let depth = 2 * spec.nominalDiameter
        guard
            let block = Shape.cylinder(radius: spec.nominalDiameter, height: depth),
            let bore = Shape.cylinder(radius: spec.minorDiameter / 2, height: depth + 2)?
                .translated(by: SIMD3(0, 0, -1)),
            let blank = block.subtracting(bore)
        else { return nil }
        return blank.threadedHole(
            axisOrigin: .zero, axisDirection: SIMD3(0, 0, 1), spec: spec, depth: depth)
    }

    /// Fails loudly if a change to the thread builder stops producing the BSpline thread surface
    /// this suite is about, rather than passing without exercising it.
    private func expectBSplineThreadFaces(_ hole: Shape) {
        let bsplineFaces = hole.faces().filter { $0.surfaceType == .bsplineSurface }
        #expect(
            bsplineFaces.count >= 2,
            "the hole no longer has the analytic helicoid's BSpline faces, so this test proves nothing"
        )
    }

    @Test("An M10 left-handed hole (13 turns) reads the volume its triangulation encloses")
    func leftHandedM10() {
        guard let hole = tappedHole("M10", leftHanded: true) else {
            Issue.record("no M10 hole")
            return
        }
        expectBSplineThreadFaces(hole)
        guard let volume = hole.volume, let triangulated = tessellatedVolume(hole) else {
            Issue.record("no volume")
            return
        }
        #expect(abs(volume - triangulated) / triangulated < 0.005)
    }

    @Test("An M30 hole (17 turns) reads the volume its triangulation encloses")
    func rightHandedM30() {
        guard let hole = tappedHole("M30", leftHanded: false) else {
            Issue.record("no M30 hole")
            return
        }
        expectBSplineThreadFaces(hole)
        guard let volume = hole.volume, let triangulated = tessellatedVolume(hole) else {
            Issue.record("no volume")
            return
        }
        #expect(abs(volume - triangulated) / triangulated < 0.005)
    }
}
