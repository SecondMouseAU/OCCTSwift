import Foundation
import Testing

@testable import OCCTSwift

// Reproduces the table in #3625 through the public API, and writes every hole to BREP (no
// triangles) so probe.mm can measure the very same shapes with no Swift in the loop. Not part of
// any target: copy it into Tests/OCCTThreadTests/ (it uses that target's SIMDTestHelpers) and run
//   swift test --filter ZZ3625Dump
// then read the lines that start with DUMP. dumpDir must end in "/".
private let dumpDir =
    FileManager.default.temporaryDirectory.appendingPathComponent("OCCTSwift_3625_breps").path + "/"

private let up = SIMD3<Double>(0, 0, 1)

private func out(_ s: String) { print("DUMP " + s) }

// The issue's own tessellated volume: sum of signed tetrahedra over the mesh. `Mesh.vertices` and
// `Mesh.indices` rebuild their arrays on every access, so they are read once here; the issue's
// script subscripts them inside the loop, which is quadratic in the triangle count.
private func tessellatedVolume(_ shape: Shape) -> Double {
    let mesh = shape.mesh(linearDeflection: 0.01, angularDeflection: 0.1)!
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

@Suite("ZZ3625 dump") struct ZZ3625Dump {
    @Test func dump() throws {
        try FileManager.default.createDirectory(
            atPath: dumpDir, withIntermediateDirectories: true)
        // (label, designation, left-handed, starts)
        // The two rows of the issue's table. probe.mm rebuilds these and three more with no Swift.
        let cases: [(String, String, Bool, Int)] = [
            ("M30", "M30", false, 1), ("M10L", "M10", true, 1),
        ]
        for (label, designation, left, starts) in cases {
            let parsed = ThreadSpec.parse(designation)!
            let spec = ThreadSpec(
                form: parsed.form, nominalDiameter: parsed.nominalDiameter, pitch: parsed.pitch,
                leftHanded: left)
            let depth = 2 * spec.nominalDiameter
            let block = Shape.cylinder(radius: spec.nominalDiameter, height: depth)!
            let bore = Shape.cylinder(radius: spec.minorDiameter / 2, height: depth + 2)!
                .translated(by: SIMD3(0, 0, -1))!
            let hole = block.subtracting(bore)!
                .threadedHole(
                    axisOrigin: .zero, axisDirection: up, spec: spec, depth: depth, starts: starts)!
            try hole.writeBREP(
                to: URL(fileURLWithPath: dumpDir + label + ".brep"), withTriangles: false,
                allowInvalid: true)
            let vol = hole.volume!
            let t0 = Date()
            let tess = tessellatedVolume(hole)
            out(
                "\(label) tessellated volume took \(String(format: "%.1f", Date().timeIntervalSince(t0))) s"
            )
            out(
                "\(label) valid=\(hole.isValid) faces=\(hole.subShapes(ofType: .face).count) "
                    + "volume=\(String(format: "%.2f", vol)) tessellated=\(String(format: "%.2f", tess)) "
                    + "volumeVsTessellated=\(String(format: "%+.3f", 100 * (vol - tess) / tess))%")
        }
    }
}
