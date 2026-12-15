// StressLocOpeFinderNullGeometryGuardTests.swift
//
// #3594: `edgesInFace(at:)` and `commonEdges(with:)` on a shape holding an edge with no 3D curve, or
// a face with no surface.
//
// `LocOpe_FindEdgesInFace::Set` and `LocOpe_FindEdges::Set` read `BRep_Tool::Curve` of every edge
// they visit and dereference it without testing it. A degenerated edge, the apex of a cone or the
// pole of a sphere, has no 3D curve, so any solid with a pointed cone or a polar sphere patch took
// the process down with it. `LocOpe_FindEdgesInFace::Set` does the same with the face's surface.
// Both are signals, so the caller could not catch either.
//
// Reproduced on OCCT alone in `Scripts/repro/3594-finder-null-geometry/`. A failure here is a dead
// test process, not a failed expectation.

import Foundation
import Testing

@testable import OCCTSwift

/// Regression for #3594.
@Suite("Stress: LocOpe edge finders null geometry guard")
struct StressLocOpeFinderNullGeometryGuardTests {

    static func pointedCone() throws -> Shape {
        try #require(Shape.cone(bottomRadius: 5, topRadius: 0, height: 10))
    }

    /// Indices, into `edges()`, of the edges that have length.
    ///
    /// The apex and pole edges do not.
    static func solidEdgeIndices(of shape: Shape) -> Set<Int> {
        Set(shape.edges().filter { $0.length > 1e-9 }.map(\.index))
    }

    @Test("the fixture still means its name: the cone carries an edge with no length")
    func coneStillCarriesADegeneratedEdge() throws {
        let cone = try Self.pointedCone()
        #expect(cone.edges().count == 3)
        #expect(Self.solidEdgeIndices(of: cone).count == 2)
    }

    @Test("edgesInFace on the base of a pointed cone finds the base circle")
    func coneBaseFace() throws {
        let cone = try Self.pointedCone()
        let base = try #require(cone.faces().first { $0.isPlanar })

        let found = cone.edgesInFace(at: base.index)

        #expect(found.count == 1)
        if let circle = found.first {
            #expect(cone.edge(at: circle.index)?.isCircle == true)
        }
        // Only planes and cylinders are examined, so the conical face answers empty.
        let side = try #require(cone.faces().first { !$0.isPlanar })
        #expect(cone.edgesInFace(at: side.index).isEmpty)
    }

    @Test("edgesInFace on the disc of a hemisphere finds the equator")
    func hemisphereDisc() throws {
        let dome = try #require(
            Shape.sphere(
                at: .zero, direction: SIMD3(0, 0, 1), radius: 5, angle1: 0, angle2: .pi / 2))
        let disc = try #require(dome.faces().first { $0.isPlanar })

        let found = dome.edgesInFace(at: disc.index)

        #expect(found.count == 1)
        if let equator = found.first {
            #expect(dome.edge(at: equator.index)?.isCircle == true)
        }
    }

    @Test("edgesInFace on a cylindrical face skips a sphere's pole edges elsewhere in the shape")
    func cylindricalFaceBesideASphere() throws {
        let cylinder = try #require(Shape.cylinder(radius: 5, height: 10))
        let sphere = try #require(Shape.sphere(center: SIMD3(30, 0, 0), radius: 5))
        let both = try #require(Shape.compound([cylinder, sphere]))
        let side = try #require(both.faces().first { $0.surfaceType == .cylinder })

        let found = both.edgesInFace(at: side.index)

        // Two circles and the seam, the same three the cylinder alone has.
        #expect(Set(found.map(\.index)) == Self.solidEdgeIndices(of: cylinder))
        #expect(found.count == 3)
    }

    @Test("edgesInFace still reports an edge with no 3D curve that bounds the face")
    func degeneratedEdgeBoundingTheFace() throws {
        // A triangle with a degenerated fourth edge at one corner, built by the #3594 repro.
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/degenerated-edge-on-planar-face.brep")
        let face = try Shape.loadBREP(from: url)
        #expect(Self.solidEdgeIndices(of: face).count == 3)

        #expect(face.edgesInFace(at: 0).count == 4)
    }

    @Test("commonEdges of a pointed cone with itself finds the circle and the seam")
    func coneCommonEdgesWithItself() throws {
        let cone = try Self.pointedCone()

        let found = cone.commonEdges(with: cone)

        #expect(Set(found.map(\.index)) == Self.solidEdgeIndices(of: cone))
    }

    @Test("commonEdges survives a degenerated edge on either side")
    func coneCommonEdgesWithABox() throws {
        let cone = try Self.pointedCone()
        let box = try #require(Shape.box(width: 2, height: 2, depth: 2))

        #expect(cone.commonEdges(with: box).isEmpty)
        #expect(box.commonEdges(with: cone).isEmpty)
    }

    @Test("edgesInFace on a face with no surface answers empty")
    func faceWithoutASurface() throws {
        let shape = try StressAnalyzerSurfacelessFaceGuardTests.fixture()

        #expect(shape.edgesInFace(at: 0).isEmpty)
    }
}
