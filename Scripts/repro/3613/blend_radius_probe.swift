// #3613 probe: what each blend entry point does with a negative, zero, NaN or infinite radius or
// distance. Copy into Tests/OCCTModelingTests/ to run it, and see README.md.
import Foundation
import Testing
import simd

@testable import OCCTSwift

@Suite struct ZZProbe {
    @Test func probe() throws {
        guard let name = ProcessInfo.processInfo.environment["PROBE"] else { return }
        let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
        let edges = box.edges()
        let e = edges[0]
        let face = try #require(e.adjacentFaces(in: box)?.first)
        func s(_ x: Shape?) -> String {
            guard let x else { return "nil" }
            return "SHAPE vol=\(x.volume ?? -999) valid=\(x.isValid) faces=\(x.faces().count)"
        }
        let vals: [Double] =
            ProcessInfo.processInfo.environment["PROBE_CONTROL"] != nil
            ? [1] : [-1, 0, .nan, .infinity]
        let rect = try #require(Wire.rectangle(width: 10, height: 10))
        let f = try #require(Shape.face(from: rect))
        let w1 = try #require(Wire.line(from: SIMD3(0, 0, 0), to: SIMD3(10, 0, 0)))
        let w2 = try #require(Wire.line(from: SIMD3(10, 0, 0), to: SIMD3(10, 10, 0)))
        let e1 = w1.edges()[0]
        let e2 = w2.edges()[0]
        let s1 = try #require(Shape.fromEdge(e1))
        let s2 = try #require(Shape.fromEdge(e2))
        let box2 = try #require(Shape.box(width: 4, height: 4, depth: 20))
        for v in vals {
            func out(_ t: String) {
                print("PROBE \(name) v=\(v) \(t)")
                fflush(stdout)
            }
            switch name {
            case "add":
                let b = FilletBuilder(shape: box)!
                let ok = b.addEdge(e, radius: v)
                out("ret=\(ok) n=\(b.contourCount) r=\(b.radius(contour: 1)) build=\(s(b.build()))")
            case "addEvo":
                for (a, c) in [(v, v), (v, 2.0), (2.0, v)] {
                    let b = FilletBuilder(shape: box)!
                    let ok = b.addEdge(e, radius1: a, radius2: c)
                    out("(\(a),\(c)) ret=\(ok) build=\(s(b.build()))")
                }
            case "mixed":
                let b = FilletBuilder(shape: box)!
                let ok1 = b.addEdge(edges[0], radius: 2)
                let ok2 = b.addEdge(edges[2], radius: v)
                out("ret=\(ok1),\(ok2) n=\(b.contourCount) build=\(s(b.build()))")
            case "setEdge":
                let b = FilletBuilder(shape: box)!
                b.addEdge(e, radius: 2)
                let ok = b.setRadius(v, contour: 1, edge: e)
                out("ret=\(ok) r=\(b.radius(contour: 1)) build=\(s(b.build()))")
            case "setVertex":
                let b = FilletBuilder(shape: box)!
                b.addEdge(e, radius: 2)
                let ok = b.setRadius(v, contour: 1, vertex: b.firstVertex(contour: 1)!)
                out("ret=\(ok) build=\(s(b.build()))")
            case "setTwo":
                for (a, c) in [(v, v), (v, 2.0), (2.0, v)] {
                    let b = FilletBuilder(shape: box)!
                    b.addEdge(e, radius: 2)
                    let ok = b.setTwoRadii(a, c, contour: 1, edgeInContour: 1)
                    out("(\(a),\(c)) ret=\(ok) build=\(s(b.build()))")
                }
            case "setLaw":
                for (a, c) in [(v, v), (v, 2.0), (2.0, v)] {
                    let b = FilletBuilder(shape: box)!
                    b.addEdge(e, radius1: 1, radius2: 2)
                    b.simulate(contour: 1)
                    guard let bnd = b.getBounds(contour: 1, edge: e) else {
                        out("nobounds")
                        continue
                    }
                    guard
                        let law = LawFunction.linear(
                            from: a, to: c, parameterRange: bnd.first...bnd.last)
                    else {
                        out("(\(a),\(c)) law=nil")
                        continue
                    }
                    let ok = b.setLaw(contour: 1, edge: e, law: law)
                    out("(\(a),\(c)) ret=\(ok) build=\(s(b.build()))")
                }
            case "filletAll": out(s(box.filleted(radius: v)))
            case "filletEdges": out(s(box.filleted(edges: [e], radius: v)))
            case "filletLinear":
                out(s(box.filleted(edges: [e], startRadius: v, endRadius: v)))
                out("(v,2) " + s(box.filleted(edges: [e], startRadius: v, endRadius: 2)))
            case "variable":
                out(s(box.filletedVariable(edgeIndex: 0, radiusProfile: [(0, v), (1, v)])))
                out(
                    "(v,2) "
                        + s(box.filletedVariable(edgeIndex: 0, radiusProfile: [(0, v), (1, 2)])))
            case "blended": out(s(box.blendedEdges([(0, v)])))
            case "history": out(s(box.filletedWithFullHistory(radius: v, edges: [0])?.result))
            case "historyVar":
                out(s(box.filletedWithFullHistory(edge: 0, startRadius: v, endRadius: v)?.result))
                out(
                    "(v,2) "
                        + s(
                            box.filletedWithFullHistory(edge: 0, startRadius: v, endRadius: 2)?
                                .result))
            case "fuseBlend": out(s(box.fusedAndBlended(with: box2, radius: v)))
            case "cutBlend": out(s(box.cutAndBlended(with: box2, radius: v)))
            case "evolving":
                out(
                    s(
                        box.filletEvolving([
                            EvolvingFilletEdge(edge: e, radiusPoints: [(0, v), (1, v)])
                        ])))
                out(
                    "(v,2) "
                        + s(
                            box.filletEvolving([
                                EvolvingFilletEdge(edge: e, radiusPoints: [(0, v), (1, 2)])
                            ])))
            case "surf":
                let r = box.filletSurfaces(edges: [Shape.fromEdge(e)!], radius: v)
                out(r.map { "status=\($0.status) n=\($0.surfaces.count)" } ?? "nil")
            case "bitgte": out(s(box.biTgteBlend(edgeIndices: [0], radius: v)))
            case "wire1":
                out(
                    rect.filleted2D(vertexIndex: 0, radius: v).map {
                        "WIRE edges=\($0.edges().count) len=\($0.length ?? -1)"
                    } ?? "nil")
            case "wireAll":
                out(
                    rect.filletedAll2D(radius: v).map {
                        "WIRE edges=\($0.edges().count) len=\($0.length ?? -1)"
                    } ?? "nil")
            case "face2d": out(s(f.fillet2D(vertexIndices: [0], radii: [v])))
            case "ana": out(s(Shape.anaFillet(edge1: s1, edge2: s2, radius: v)?.fillet))
            case "algo": out(s(Shape.filletAlgo(edge1: s1, edge2: s2, radius: v)?.fillet))
            case "add2d": out(s(f.addFillet2d(vertexIndex: 0, radius: v)))
            case "modify2d":
                let g = f.addFillet2d(vertexIndex: 0, radius: 2)!
                for i in 0..<g.edges().count {
                    let r = g.modifyFillet2d(originalFace: f, filletEdgeIndex: i, newRadius: v)
                    if r != nil { out("edge \(i) \(s(r))") }
                }
                out("done")
            case "api2d":
                out(
                    s(
                        Shape.fillet2dEdges(
                            edge1: s1, edge2: s2, planeNormal: SIMD3(0, 0, 1), radius: v,
                            nearPoint: SIMD3(9, 1, 0))?.filletEdge))
            // chamfers
            case "chAdd":
                let b = ChamferBuilder(shape: box)!
                let ok = b.addEdge(e, distance: v)
                out("ret=\(ok) n=\(b.contourCount) build=\(s(b.build()))")
            case "chTwo":
                for (a, c) in [(v, v), (v, 2.0), (2.0, v)] {
                    let b = ChamferBuilder(shape: box)!
                    let ok = b.addEdge(e, face: face, distance1: a, distance2: c)
                    out("(\(a),\(c)) ret=\(ok) n=\(b.contourCount) build=\(s(b.build()))")
                }
            case "chDA":
                for (a, c) in [(v, 0.5), (2.0, v)] {
                    let b = ChamferBuilder(shape: box)!
                    let ok = b.addEdge(e, face: face, distance: a, angle: c)
                    out("(\(a),\(c)) ret=\(ok) n=\(b.contourCount) build=\(s(b.build()))")
                }
            case "chSet":
                let b = ChamferBuilder(shape: box)!
                b.addEdge(e, distance: 1)
                let ok = b.setDistance(v, contour: 1, face: face)
                out(
                    "ret=\(ok) d=\(String(describing: b.getDistance(contour: 1))) build=\(s(b.build()))"
                )
            case "chSets":
                for (a, c) in [(v, v), (v, 2.0), (2.0, v)] {
                    let b = ChamferBuilder(shape: box)!
                    b.addEdge(e, distance: 1)
                    let ok = b.setDistances(a, c, contour: 1, face: face)
                    out("(\(a),\(c)) ret=\(ok) build=\(s(b.build()))")
                }
            case "chSetDA":
                for (a, c) in [(v, 0.5), (2.0, v)] {
                    let b = ChamferBuilder(shape: box)!
                    b.addEdge(e, distance: 1)
                    let ok = b.setDistAngle(distance: a, angle: c, contour: 1, face: face)
                    out("(\(a),\(c)) ret=\(ok) build=\(s(b.build()))")
                }
            case "chAll": out(s(box.chamfered(distance: v)))
            case "chTD":
                out(s(box.chamferedTwoDistances([(0, 0, v, v)])))
                out("(v,2) " + s(box.chamferedTwoDistances([(0, 0, v, 2)])))
            case "chDistA":
                out(s(box.chamferedDistAngle([(0, 0, v, 45)])))
                out("(2,v) " + s(box.chamferedDistAngle([(0, 0, 2, v)])))
            case "chHist": out(s(box.chamferedWithFullHistory(distance: v, edges: [0])?.result))
            case "wireCh":
                out(
                    rect.chamfered2D(vertexIndex: 0, distance1: v, distance2: v).map {
                        "WIRE edges=\($0.edges().count) len=\($0.length ?? -1)"
                    } ?? "nil")
                out(
                    rect.chamferedAll2D(distance: v).map {
                        "WIREall edges=\($0.edges().count) len=\($0.length ?? -1)"
                    } ?? "nil")
            case "faceCh": out(s(f.chamfer2D(edgePairs: [(0, 1)], distances: [v])))
            case "add2dCh":
                out(s(f.addChamfer2d(edge1Index: 0, edge2Index: 1, d1: v, d2: v)))
                out(
                    "angle "
                        + s(
                            f.addChamfer2dAngle(
                                edgeIndex: 0, vertexIndex: 0, distance: v, angle: 0.5)))
            case "api2dCh":
                out(s(Shape.chamfer2dEdges(edge1: s1, edge2: s2, d1: v, d2: v)?.chamferEdge))
            case "mixFace2d": out(s(f.fillet2D(vertexIndices: [0, 1], radii: [1, v])))
            case "mixFaceCh": out(s(f.chamfer2D(edgePairs: [(0, 1), (2, 3)], distances: [1, v])))
            case "mixChTD":
                out(s(box.chamferedTwoDistances([(0, 0, 1, 1), (2, 0, v, v)])))
                out("face1 " + s(box.chamferedTwoDistances([(0, 0, 1, 1), (2, 1, v, v)])))
                out("face4 " + s(box.chamferedTwoDistances([(0, 0, 1, 1), (2, 4, v, v)])))
            case "mixDistA":
                out(s(box.chamferedDistAngle([(0, 0, 1, 45), (2, 0, v, 45)])))
                out("face4 " + s(box.chamferedDistAngle([(0, 0, 1, 45), (2, 4, v, 45)])))
            case "mixEvolve":
                out(
                    s(
                        box.filletEvolving([
                            EvolvingFilletEdge(edge: e, radiusPoints: [(0, 1), (1, 1)]),
                            EvolvingFilletEdge(edge: edges[2], radiusPoints: [(0, v), (1, v)]),
                        ])))
            case "bitgteNeg":
                for set in [[0], [0, 1], [3]] {
                    out("\(set) " + s(box.biTgteBlend(edgeIndices: set, radius: -1)))
                }
            default: out("unknown")
            }
        }
    }
}
