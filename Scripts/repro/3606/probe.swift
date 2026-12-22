// #3606 probe: what the sliver-arc refusal and the two documentation notes rest on.
// Run with run.sh; output in transcript.txt, taken before the fix.
// 1. An angle-based arc with endAngle below startAngle is the rest of the circle.
// 2. A sliver arc is a correct curve; the edge OCCT makes of it is the whole curve.
// 3. Shape.isValid accepts faces enclosing no area between coincident edges.
import Foundation
import OCCTSwift

let z = SIMD3<Double>(0, 0, 1)

print("--- 1. r=5, 90 deg to 0 (the clockwise quarter would be 7.853981633974)")
print(
    "Wire.arc", Wire.arc(center: .zero, radius: 5, startAngle: .pi / 2, endAngle: 0)!.length!)
print(
    "Curve2D.arcOfCircle",
    Curve2D.arcOfCircle(center: .zero, radius: 5, startAngle: .pi / 2, endAngle: 0)!.length!)

print("--- 2. r=1000, from 1 rad: curve length, then the length of the edge built from it")
for sweep in [2e-9, 9e-10, 5e-10, 1.01e-10, 5e-11] {
    let c = Curve2D.arcOfCircle(center: .zero, radius: 1000, startAngle: 1, endAngle: 1 + sweep)!
    let e = Curve3D.arcOfEllipse(
        center: .zero, normal: z, majorRadius: 1000, minorRadius: 600,
        startAngle: 1, endAngle: 1 + sweep)!
    let angle = Wire.arc(center: .zero, radius: 1000, startAngle: 1, endAngle: 1 + sweep)
    print(
        "sweep", sweep, "curve", c.length!,
        "fromCurve2D", Wire.fromCurve2D(c).map { "\($0.length!)" } ?? "nil",
        "Wire.arc", angle.map { "\($0.length!)" } ?? "nil",
        "edgeFromCurve(ellipse)",
        Shape.edgeFromCurve(e).map { "\($0.edges()[0].length)" } ?? "nil")
}

print("--- 3. faces enclosing no area between coincident edges")
let a = SIMD3<Double>(0, 0, 0)
let b = SIMD3<Double>(10, 0, 0)
let m = SIMD3<Double>(5, 5, 0)
let lines = Wire.join([Wire.line(from: a, to: b)!, Wire.line(from: b, to: a)!])!
let sameWay = Wire.join([Wire.line(from: a, to: b)!, Wire.line(from: a, to: b)!])!
let arcs = Wire.join([
    Wire.arc(start: a, midpoint: m, end: b)!, Wire.arc(start: b, midpoint: m, end: a)!,
])!
let around = Wire.polygon([SIMD2(-5, -5), SIMD2(15, -5), SIMD2(15, 15), SIMD2(-5, 15)])!
let cases: [(String, Wire, [Wire])] = [
    ("two lines, opposite ways", lines, []), ("two lines, same way", sameWay, []),
    ("two arcs", arcs, []), ("two lines as a hole", around, [lines]),
    ("two arcs as a hole", around, [arcs]),
]
for (name, outer, holes) in cases {
    let f = Shape.face(outer: outer, holes: holes)!
    print(
        name, "isValid", f.isValid, "area", f.surfaceArea!, "isSelfIntersecting",
        f.isSelfIntersecting()!, "isValidForBoolean", f.isValidForBoolean)
}
