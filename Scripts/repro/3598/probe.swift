// #3598 probe: what the exact sketch profile rests on. Run with run.sh; output in transcript.txt.
// 1. An angle-based OCCT arc with start > end is the rest of the circle, not a clockwise arc.
// 2. The same clockwise arc built on the plane seen from behind is one exact circle edge.
// 3. Three-point and framed arcs both keep their length at small sweeps.
// 4. A face from one wire takes its normal from the way the wire runs.
// 5. BRepCheck_Analyzer (Shape.isValid) refuses every listed arrangement that is not a face.
// 6. Below Precision::PConfusion, Geom2d_TrimmedCurve reads two angles as one: a whole circle.
// 7. Shape.isValid accepts some loops that enclose nothing, so the profile measures area itself.
import Foundation
import OCCTSwift

let z = SIMD3<Double>(0, 0, 1)
let x = SIMD3<Double>(1, 0, 0)

func v(_ s: Shape?) -> String {
    guard let s else { return "nil" }
    let vol = s.volume.map { String(format: "%.12f", $0) } ?? "nil"
    return "vol=\(vol) valid=\(s.isValid) faces=\(s.faces().count)"
}

// 1. Direction: a clockwise arc (start > end) through the angle-based factories.
print("--- 1. clockwise quarter arc r=5 from 90 deg to 0 (expected length 7.853981633974)")
let cwWire = Wire.arc(center: .zero, radius: 5, startAngle: .pi / 2, endAngle: 0)
print("Wire.arc length", cwWire?.length ?? -1)
let c2 = Curve2D.arcOfCircle(center: .zero, radius: 5, startAngle: .pi / 2, endAngle: 0)!
let cwWire2 = Wire.fromCurve2D(c2, origin: .zero, normal: z, xAxis: x)
print("fromCurve2D(Curve2D.arcOfCircle) length", cwWire2?.length ?? -1)

// 2. Flipped frame: build the clockwise arc in traversal direction.
print("--- 2. flipped frame (normal -z, angles negated)")
let c3 = Curve2D.arcOfCircle(center: .zero, radius: 5, startAngle: -.pi / 2, endAngle: 0)!
let cw3 = Wire.fromCurve2D(c3, origin: .zero, normal: -z, xAxis: x)!
for e in cw3.edges() {
    print("type", e.curveType, "length", e.length, "ends", e.endpoints)
}
print(
    "ordered points first/last", cw3.orderedEdgePoints(at: 0)!.first!,
    cw3.orderedEdgePoints(at: 0)!.last!)

// 3. Three-point arc accuracy at small sweeps.
print("--- 3. three-point arc, r=5, small sweeps: length error")
for sweep in [1.0, 1e-2, 1e-4, 1e-6] {
    let p = { (a: Double) in SIMD3<Double>(5 * cos(a), 5 * sin(a), 0) }
    let three = Wire.arc(start: p(0.3), midpoint: p(0.3 + sweep / 2), end: p(0.3 + sweep))
    let frame = Wire.fromCurve2D(
        Curve2D.arcOfCircle(center: .zero, radius: 5, startAngle: 0.3, endAngle: 0.3 + sweep)!,
        origin: .zero, normal: z, xAxis: x)
    print(
        "sweep", sweep, "three-point", three?.length.map { $0 - 5 * sweep } ?? .nan,
        "frame", frame?.length.map { $0 - 5 * sweep } ?? .nan)
}

// 4. Face normal and prism volume sign for CCW and CW outer loops.
print("--- 4. outer winding vs face normal")
func square(_ s: Double, _ o: SIMD2<Double>, ccw: Bool) -> Wire {
    var p = [o, o + SIMD2(s, 0), o + SIMD2(s, s), o + SIMD2(0, s)]
    if !ccw { p.reverse() }
    return Wire.polygon(p)!
}
for ccw in [true, false] {
    let f = Shape.face(outer: square(10, .zero, ccw: ccw), holes: [])!
    print(
        "ccw=\(ccw) normal", f.faces()[0].normal ?? .zero, "prism",
        v(f.extruded(by: SIMD3(0, 0, 2))))
}

// 5. Which bad arrangements does BRepCheck refuse?
print("--- 5. validity of bad arrangements")
let outer = square(20, .zero, ccw: true)
func circle(_ cx: Double, _ cy: Double, _ r: Double) -> Wire {
    Wire.circle(origin: SIMD3(cx, cy, 0), radius: r)!
}
let cases: [(String, Wire, [Wire])] = [
    ("good hole", outer, [circle(10, 10, 3)]),
    ("two good holes", outer, [circle(5, 5, 2), circle(14, 14, 2)]),
    ("hole outside", outer, [circle(40, 10, 3)]),
    ("hole crossing outer", outer, [circle(20, 10, 3)]),
    ("hole tangent to outer inside", outer, [circle(17, 10, 3)]),
    ("hole tangent to outer outside", outer, [circle(23, 10, 3)]),
    ("nested holes", outer, [circle(10, 10, 6), circle(10, 10, 2)]),
    ("overlapping holes", outer, [circle(8, 10, 3), circle(12, 10, 3)]),
    ("tangent holes", outer, [circle(7, 10, 3), circle(13, 10, 3)]),
    ("identical holes", outer, [circle(10, 10, 3), circle(10, 10, 3)]),
    ("hole equal to outer", outer, [square(20, .zero, ccw: true)]),
    ("hole sharing an edge", outer, [square(5, SIMD2(0, 5), ccw: true)]),
    ("bowtie", Wire.polygon([SIMD2(0, 0), SIMD2(10, 10), SIMD2(10, 0), SIMD2(0, 10)])!, []),
    (
        "unequal bowtie", Wire.polygon([SIMD2(0, 0), SIMD2(10, 10), SIMD2(10, 0), SIMD2(0, 4)])!,
        []
    ),
    (
        "self-touching at a vertex",
        Wire.polygon([
            SIMD2(0, 0), SIMD2(10, 0), SIMD2(5, 5), SIMD2(10, 10), SIMD2(0, 10), SIMD2(5, 5),
        ])!, []
    ),
    ("folded back", Wire.polygon([SIMD2(0, 0), SIMD2(10, 0), SIMD2(5, 0)])!, []),
]
for (name, o, holes) in cases {
    let f = Shape.face(outer: o, holes: holes)
    print(name, "->", f.map { "valid=\($0.isValid)" } ?? "nil")
}

print("--- 6. tiny sweeps through Curve2D.arcOfCircle, r = 1000: built length vs r*sweep")
for sweep in [2e-9, 5e-10] {
    let c = Curve2D.arcOfCircle(center: .zero, radius: 1000, startAngle: 1, endAngle: 1 + sweep)
    let w = c.flatMap { Wire.fromCurve2D($0, origin: .zero, normal: z, xAxis: x) }
    print(sweep, "asked", 1000 * sweep, "built", w?.length ?? -1)
}

print("--- 7. loops that enclose nothing")
let a = SIMD3<Double>(0, 0, 0)
let b = SIMD3<Double>(10, 0, 0)
let twoLines = Wire.join([Wire.line(from: a, to: b)!, Wire.line(from: b, to: a)!])!
let twoArcs = Wire.join([
    Wire.arc(start: a, midpoint: SIMD3(5, 5, 0), end: b)!,
    Wire.arc(start: b, midpoint: SIMD3(5, 5, 0), end: a)!,
])!
let around = Wire.polygon([SIMD2(-5, -5), SIMD2(15, -5), SIMD2(15, 15), SIMD2(-5, 15)])!
for (name, o, holes) in [
    ("two lines over each other", twoLines, []), ("two arcs over each other", twoArcs, []),
    ("two lines as a hole", around, [twoLines]), ("two arcs as a hole", around, [twoArcs]),
] {
    let f = Shape.face(outer: o, holes: holes)
    print(name, "->", f.map { "valid=\($0.isValid) area=\($0.faces()[0].area())" } ?? "nil")
}
