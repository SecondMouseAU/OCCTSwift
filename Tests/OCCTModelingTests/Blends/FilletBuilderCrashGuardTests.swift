import Testing

@testable import OCCTSwift

/// #3367: two ways to reach an uncatchable SIGSEGV through the public `FilletBuilder`.
///
/// A contour whose radius list was cleared by `resetContour(_:)` made `Build()` fault (the #520
/// family, reached through the builder instead of `filletEvolving`), and a zero or negative
/// `tApp3d` made it fault as well (measured: 0 and -1 crash, 1e-15 and up build). `Simulate()`
/// faults on such a contour too (#3590). Only a contour with no radius at all does: one radius
/// anywhere on it is enough for both (#3604).
@Suite("FilletBuilder crash guards")
struct FilletBuilderCrashGuardTests {

    @Test("build after resetContour is refused, and a fresh radius makes it build again")
    func buildAfterResetContourIsRefused() throws {
        let box = try #require(Shape.box(width: 20, height: 20, depth: 20))
        let fb = try #require(FilletBuilder(shape: box))
        let edge = try #require(box.edges().first)
        #expect(fb.addEdge(edge, radius: 2.0))
        fb.resetContour(1)
        #expect(fb.contourCount == 1)
        #expect(fb.build() == nil)

        // Control: the same builder with a radius given again builds.
        #expect(fb.setRadius(2.0, contour: 1, edge: edge))
        if let built = fb.build() {
            #expect(built.isValid)
        } else {
            Issue.record("a contour with a radius returned nil")
        }
    }

    // Without the guard the `simulate` call ends the process with a segmentation fault (#3590).
    @Test("simulate after resetContour runs nothing, and a fresh radius makes it simulate again")
    func simulateAfterResetContourIsRefused() throws {
        let box = try #require(Shape.box(width: 20, height: 20, depth: 20))
        let fb = try #require(FilletBuilder(shape: box))
        let edge = try #require(box.edges().first)
        #expect(fb.addEdge(edge, radius: 2.0))
        fb.resetContour(1)
        fb.simulate(contour: 1)
        #expect(fb.simulatedSurfaceCount(contour: 1) == 0)
        #expect(fb.computedSurfaceCount(contour: 1) == 0)

        // Control: the same builder with a radius given again simulates.
        #expect(fb.setRadius(2.0, contour: 1, edge: edge))
        fb.simulate(contour: 1)
        #expect(fb.simulatedSurfaceCount(contour: 1) == 1)

        // A refused call is not a run: the count stays the one the last run left.
        fb.resetContour(1)
        fb.simulate(contour: 1)
        #expect(fb.simulatedSurfaceCount(contour: 1) == 1)
    }

    @Test("resetting one contour leaves the other simulating")
    func simulateKeptContourAfterResetContour() throws {
        let box = try #require(Shape.box(width: 20, height: 20, depth: 20))
        let fb = try #require(FilletBuilder(shape: box))
        let edges = box.edges()
        #expect(fb.addEdge(edges[0], radius: 2.0))
        #expect(fb.addEdge(edges[6], radius: 2.0))
        #expect(fb.contourCount == 2)
        fb.resetContour(2)
        fb.simulate(contour: 2)
        #expect(fb.simulatedSurfaceCount(contour: 2) == 0)
        fb.simulate(contour: 1)
        #expect(fb.simulatedSurfaceCount(contour: 1) == 1)
    }

    // One radius anywhere on a contour is enough for OCCT to simulate it.
    @Test("simulate runs a contour that holds a radius on only part of it")
    func simulateWithPartialRadius() throws {
        let box = try #require(Shape.box(width: 20, height: 20, depth: 20))
        let upright = box.edges().filter {
            let ends = $0.endpoints
            return abs(ends.start.x - ends.end.x) < 1e-9 && abs(ends.start.y - ends.end.y) < 1e-9
        }
        #expect(upright.count == 4)
        let rounded = try #require(box.filleted(edges: upright, radius: 4.0))
        let top = try #require(rounded.edges().map { $0.endpoints.start.z }.max())
        let rim = try #require(
            rounded.edges().first {
                abs($0.endpoints.start.z - top) < 1e-6 && abs($0.endpoints.end.z - top) < 1e-6
            })

        // Adding one edge of a tangent chain takes the whole chain and gives that edge the radius.
        let chain = try #require(FilletBuilder(shape: rounded))
        #expect(chain.addEdge(rim, radius: 1.0))
        #expect(chain.edgeCount(contour: 1) == 8)
        chain.simulate(contour: 1)
        #expect(chain.simulatedSurfaceCount(contour: 1) == 8)

        // The same chain cleared, then given a radius on one edge again.
        chain.resetContour(1)
        chain.reset()
        chain.simulate(contour: 1)
        #expect(chain.simulatedSurfaceCount(contour: 1) == 0)
        #expect(chain.setRadius(1.0, contour: 1, edge: rim))
        chain.simulate(contour: 1)
        #expect(chain.simulatedSurfaceCount(contour: 1) == 8)

        // A cleared contour given a radius at one vertex.
        let single = try #require(FilletBuilder(shape: box))
        #expect(single.addEdge(try #require(box.edges().first), radius: 2.0))
        single.resetContour(1)
        let vertex = try #require(single.firstVertex(contour: 1))
        #expect(single.setRadius(2.0, contour: 1, vertex: vertex))
        single.simulate(contour: 1)
        #expect(single.simulatedSurfaceCount(contour: 1) == 1)
    }

    @Test("simulate runs a variable-radius contour, and refuses it once cleared")
    func simulateVariableRadius() throws {
        let box = try #require(Shape.box(width: 20, height: 20, depth: 20))
        let fb = try #require(FilletBuilder(shape: box))
        #expect(fb.addEdge(try #require(box.edges().first), radius1: 1.0, radius2: 3.0))
        fb.simulate(contour: 1)
        #expect(fb.simulatedSurfaceCount(contour: 1) == 1)
        fb.resetContour(1)
        fb.reset()
        fb.simulate(contour: 1)
        #expect(fb.simulatedSurfaceCount(contour: 1) == 0)
    }

    @Test("A variable-radius contour still builds")
    func variableRadiusStillBuilds() throws {
        let box = try #require(Shape.box(width: 20, height: 20, depth: 20))
        let fb = try #require(FilletBuilder(shape: box))
        let edge = try #require(box.edges().first)
        #expect(fb.addEdge(edge, radius1: 1.0, radius2: 3.0))
        if let built = fb.build() {
            #expect(built.isValid)
        } else {
            Issue.record("an evolving-radius contour returned nil")
        }
    }

    // Each value is tried on a fresh builder. Every one is left unapplied, so the build that
    // follows runs on the default tolerances and succeeds.
    @Test("setParams ignores a non-positive or non-finite tolerance instead of crashing build")
    func setParamsRefusesBadTolerances() throws {
        let bad: [Double] = [0, -1, .nan, .infinity, -.infinity]
        for slot in 0..<6 {
            for value in bad {
                var p: [Double] = [1e-4, 1e-3, 1e-5, 1e-4, 1e-5, 1e-3]
                p[slot] = value
                let box = try #require(Shape.box(width: 20, height: 20, depth: 20))
                let fb = try #require(FilletBuilder(shape: box))
                let edge = try #require(box.edges().first)
                fb.setParams(
                    tang: p[0], tesp: p[1], t2d: p[2], tApp3d: p[3], tApp2d: p[4], fleche: p[5])
                #expect(fb.addEdge(edge, radius: 2.0))
                if let built = fb.build() {
                    #expect(built.isValid, "slot \(slot) value \(value)")
                } else {
                    Issue.record("slot \(slot) value \(value) returned nil")
                }
            }
        }
        // Previous tolerances stay in force: valid values are set, a bad call follows, and the
        // build matches one that only ever saw the valid values.
        func built(withBadCall: Bool) throws -> Double {
            let box = try #require(Shape.box(width: 20, height: 20, depth: 20))
            let fb = try #require(FilletBuilder(shape: box))
            fb.setParams(
                tang: 1e-3, tesp: 1e-3, t2d: 1e-4, tApp3d: 1e-3, tApp2d: 1e-4, fleche: 1e-2)
            if withBadCall {
                fb.setParams(
                    tang: 1e-3, tesp: 1e-3, t2d: 1e-4, tApp3d: 0, tApp2d: 1e-4, fleche: 1e-2)
            }
            #expect(fb.addEdge(try #require(box.edges().first), radius: 2.0))
            let result = try #require(fb.build())
            return result.volume ?? -1
        }
        #expect(abs(try built(withBadCall: true) - built(withBadCall: false)) < 1e-9)

        // All-zero, the exact call from the report.
        let box = try #require(Shape.box(width: 20, height: 20, depth: 20))
        let fb = try #require(FilletBuilder(shape: box))
        fb.setParams(tang: 0, tesp: 0, t2d: 0, tApp3d: 0, tApp2d: 0, fleche: 0)
        #expect(fb.addEdge(try #require(box.edges().first), radius: 2.0))
        #expect(fb.build() != nil)
    }
}
