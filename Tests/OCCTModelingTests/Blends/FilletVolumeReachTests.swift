import Foundation
import Testing

@testable import OCCTSwift

/// A fillet changes its solid only next to the edges it blends, so the volume it adds or removes
/// is bounded by the tube those edges sweep at the distance the blend reaches from them.
///
/// On `kernel-8.0.2-c4` a post united with a sphere and filleted at its root comes back done and
/// `BRepCheck`-valid with most of the sphere missing when the sphere's seam passes near a corner of
/// the post (#3755): 31850 of 33510 gone, where the fillet adds about 18. The bridge refuses such a
/// result, so every entry point answers nil for it. The same bound refuses a second result of the
/// kernel's: a cube with a void that touches its faces, filleted into a cube with no void.
///
/// The tests below hold on a kernel that builds the fillet correctly as well (carried patches
/// `0119` and `0120` do for the post on a sphere, and not for the void): each accepts nil or the right solid, and never the damaged one. Measured
/// in `Scripts/repro/3755/`.
@Suite("A fillet that loses the body is refused")
struct FilletVolumeReachTests {

    private static let sphereRadius = 20.0

    /// A 9 by 11 parallelogram post with one corner at radius 7, turned about the sphere's axis,
    /// united with a sphere of radius 20. `theta` sets the direction of the post's sides; `turn`
    /// moves the corner off the sphere's seam, which lies in the half-plane y = 0, x > 0.
    private func postOnSphere(theta: Double, turn: Double) throws -> (ball: Shape, post: Shape) {
        func direction(_ degrees: Double) -> SIMD2<Double> {
            SIMD2(cos(degrees * .pi / 180), sin(degrees * .pi / 180))
        }
        let corner = SIMD2<Double>(7, 0)
        let side1 = direction(180 - theta) * 9
        let side2 = direction(270 - theta) * 11
        let angle = turn * .pi / 180
        let outline = [corner, corner + side1, corner + side1 + side2, corner + side2].map {
            SIMD2($0.x * cos(angle) - $0.y * sin(angle), $0.x * sin(angle) + $0.y * cos(angle))
        }
        let wire = try #require(Wire.polygon(outline))
        let post = try #require(Shape.extrude(profile: wire, direction: SIMD3(0, 0, 1), length: 35))
        let ball = try #require(Shape.sphere(radius: Self.sphereRadius))
        return (ball, post)
    }

    /// The edges where the post leaves the sphere: every sampled point on the sphere, above z = 1.
    private func rootEdges(of solid: Shape) -> [Edge] {
        solid.edges().filter { edge in
            guard let range = edge.parameterBounds else { return false }
            return (0...4).allSatisfy { i in
                let u = range.first + (range.last - range.first) * Double(i) / 4
                guard let p = edge.point(at: u) else { return false }
                let distance = (p.x * p.x + p.y * p.y + p.z * p.z).squareRoot()
                return abs(distance - Self.sphereRadius) < 1e-6 && p.z > 1
            }
        }
    }

    /// Accepts a refusal or the right solid.
    ///
    /// The fillet of radius 2 adds 17.6 to 19.1 to each post, measured with the seam turned away
    /// from every corner (`Scripts/repro/3755/results-pinned.txt`). The damaged result is about
    /// -31850.
    private func expectSound(_ result: Shape?, on solid: Shape, _ what: String) throws {
        guard let result else { return }  // refused: the contract on a kernel that cannot build it
        let before = try #require(solid.volume)
        let after = try #require(result.volume)
        #expect(result.isValid, "\(what)")
        #expect(
            after - before > 15 && after - before < 21,
            "\(what): the fillet adds about 18, this result changed the volume by \(after - before)"
        )
    }

    // MARK: - The seam near a corner of the post

    @Test("a post on a sphere whose side the seam cuts is nil or sound, through every entry point")
    func seamCutsASideNearACorner() throws {
        // Two placements the pinned kernel damages: the reported one, and a neighbour.
        for (theta, turn) in [(80.0, 13.0), (45.0, 5.0)] {
            let (ball, post) = try postOnSphere(theta: theta, turn: turn)
            let solid = try #require(ball.union(post))
            let roots = rootEdges(of: solid)
            try #require(
                roots.count == 5, "theta \(theta) turn \(turn): the seam cuts one side in two")
            let what = "theta \(theta) turn \(turn)"

            try expectSound(solid.filleted(edges: roots, radius: 2), on: solid, "\(what), filleted")
            try expectSound(
                solid.filletedWithReport(edges: roots, radius: 2)?.shape, on: solid,
                "\(what), filletedWithReport")
            try expectSound(
                solid.filleted(edges: roots, startRadius: 2, endRadius: 2), on: solid,
                "\(what), linear radius")
            try expectSound(
                solid.blendedEdges(roots.map { (edgeIndex: $0.index, radius: 2.0) }), on: solid,
                "\(what), blendedEdges")
            try expectSound(
                solid.filletedWithFullHistory(radius: 2, edges: roots.map(\.index))?.result,
                on: solid, "\(what), filletedWithFullHistory")

            let builder = try #require(FilletBuilder(shape: solid))
            for edge in roots { builder.addEdge(edge, radius: 2) }
            try expectSound(builder.build(), on: solid, "\(what), FilletBuilder")

            try expectSound(
                ball.fusedAndBlended(with: post, radius: 2), on: solid, "\(what), fusedAndBlended")
        }
    }

    // MARK: - A void that touches the faces

    /// A cube less its inscribed sphere is a cube with a void that touches its six faces.
    ///
    /// The kernel's fillet of one edge is done and valid and has no void: 523.06 more than it was
    /// given, where rounding the edge removes 0.54. With the void a tenth clear of the faces the
    /// same fillet is sound, and is not refused.
    @Test("a fillet that fills a void is nil or sound; the same void clear of the faces is kept")
    func voidTouchingTheFaces() throws {
        let cube = try #require(Shape.box(width: 10, height: 10, depth: 10))
        for (radius, refusedOnTheKernelMeasured) in [(5.0, true), (4.9, false)] {
            let ball = try #require(Shape.sphere(radius: radius))
            let hollow = try #require(cube.subtracting(ball))
            let straight = hollow.edges().filter { $0.isLine }
            try #require(straight.count == 12)
            let before = try #require(hollow.volume)
            let one = hollow.filleted(edges: [straight[0]], radius: 0.5)
            let all = hollow.filleted(radius: 0.5)
            if !refusedOnTheKernelMeasured {
                #expect(one != nil && all != nil, "void of radius \(radius)")
            }
            // (1 - π/4) · 0.25 · 10 = 0.5365 an edge; 6.2707 for the twelve and their corners.
            if let one {
                let removed = before - (try #require(one.volume))
                #expect(abs(removed - 0.5365) < 1e-3, "void of radius \(radius): \(removed)")
            }
            if let all {
                let removed = before - (try #require(all.volume))
                #expect(abs(removed - 6.2707) < 1e-3, "void of radius \(radius): \(removed)")
            }
        }
    }

    // MARK: - Sound fillets of the same kind are not refused

    @Test("the same post with the seam away from its corners is filleted")
    func seamAwayFromTheCorners() throws {
        let (ball, post) = try postOnSphere(theta: 60, turn: 13)
        let solid = try #require(ball.union(post))
        let roots = rootEdges(of: solid)
        let result = try #require(solid.filleted(edges: roots, radius: 2))
        let added = try #require(result.volume) - (try #require(solid.volume))
        #expect(result.isValid)
        // 17.684125 from the probe.
        #expect(abs(added - 17.684) < 0.01, "added \(added)")
    }

    /// The two sound fillets that reach farthest for their radius.
    ///
    /// The contact lines of a fillet between two faces 15 degrees apart are 7.6 radii from the
    /// edge, and a fillet as wide as its face removes between a sixth and a fifth of the body. Neither is refused.
    @Test("a sharp wedge and a fillet as wide as its face are not refused")
    func farReachingSoundFillets() throws {
        let sharp = 15.0 * .pi / 180
        let outline = try #require(
            Wire.polygon([SIMD2(0, 0), SIMD2(40, 0), SIMD2(40 * cos(sharp), 40 * sin(sharp))]))
        let wedge = try #require(
            Shape.extrude(profile: outline, direction: SIMD3(0, 0, 1), length: 25))
        let apex = wedge.edges().filter { edge in
            guard let b = edge.bounds else { return false }
            // A bounding box is wider than its shape by the shape's tolerance.
            return abs(b.min.x) < 1e-3 && abs(b.max.x) < 1e-3 && abs(b.min.y) < 1e-3
                && abs(b.max.y) < 1e-3
        }
        try #require(apex.count == 1)
        let rounded = try #require(wedge.filleted(edges: apex, radius: 1))
        let removed = (try #require(wedge.volume)) - (try #require(rounded.volume))
        // 25 * (cot(7.5 deg) - (pi - 15 deg) / 2) = 153.90
        #expect(abs(removed - 153.90) < 0.01, "removed \(removed)")

        let box = try #require(Shape.box(width: 10, height: 20, depth: 30))
        let round = try #require(box.filleted(radius: 4.99))
        let lost = (try #require(box.volume)) - (try #require(round.volume))
        #expect(lost > 1000 && lost < 1200, "lost \(lost)")
    }
}
