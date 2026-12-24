// #3725: the circle swept along a helix and cut by two planes, written out for faces.mm.
// Paste into a test or an executable that imports OCCTSwift.
import Foundation
import OCCTSwift
import simd

func dump(radius: Double, pitch: Double, turns: Double, to url: URL) throws {
    let r = 0.5
    let path = Wire.helix(radius: radius, pitch: pitch, turns: turns, clockwise: true)!
    let curve = path.edges().first!.curve3D!
    let (origin, tangent) = curve.d1(at: curve.domain.lowerBound)
    let section = Wire.circle(origin: origin, normal: simd_normalize(tangent), radius: r)!
    let swept = Shape.pipeShell(spine: path, profile: section, mode: .frenet, solid: true)!
    let blank = Shape.cylinder(
        at: .zero, bottomZ: origin.z, radius: radius + 4 * r,
        height: pitch * turns)!
    let cut = swept.intersection(blank)!
    let expected =
        Double.pi * r * r * turns * hypot(2 * .pi * radius, pitch)
        - 4 * radius * r * r * r / (3 * pitch / (2 * .pi))
    print(cut.volume ?? .nan, expected)
    try Exporter.writeBREP(shape: cut, to: url)
}
// dump(radius: 100, pitch: 1.5, turns: 2.3, to: URL(fileURLWithPath: "sweep.brep"))
