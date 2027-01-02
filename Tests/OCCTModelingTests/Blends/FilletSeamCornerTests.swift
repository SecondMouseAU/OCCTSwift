import Foundation
import OCCTSwift
import Testing

// A post united with a sphere and filleted at its root. Where the sphere's seam passes through a
// corner of the post, or cuts a side of it near a corner, OCCT 8.0.2 builds the wrong solid and
// reports it valid (#3749, #3755). Carried patches 0119 and 0120 (ledger rows F0119 and F0120)
// correct both; a kernel without them still does it. Measured in `Scripts/repro/3749/`, and here
// by linking the files the two patches change over the pinned kernel, where the branches below
// that describe a kernel without the fixes turned red with the values the others assert.
@Suite("a fillet corner at the seam of a sphere")
struct FilletSeamCornerTests {
    private static let sphereRadius = 20.0

    /// The volume a fillet of radius 2 adds at the root of `outline` extruded through a sphere of
    /// radius 20, or nil when the fillet is refused.
    private static func added(_ outline: [SIMD2<Double>]) -> Double? {
        guard let wire = Wire.polygon(outline),
            let post = Shape.extrude(profile: wire, direction: SIMD3(0, 0, 1), length: 35),
            let solid = Shape.sphere(radius: sphereRadius)?.union(post),
            let before = solid.volume
        else {
            Issue.record("the post on the sphere was not built")
            return nil
        }
        let roots = solid.edges().filter { edge in
            guard let range = edge.parameterBounds else { return false }
            return (0...4).allSatisfy { i in
                let u = range.first + (range.last - range.first) * Double(i) / 4
                guard let p = edge.point(at: u) else { return false }
                let distance = (p.x * p.x + p.y * p.y + p.z * p.z).squareRoot()
                return abs(distance - sphereRadius) < 1e-6 && p.z > 1
            }
        }
        guard let after = solid.filleted(edges: roots, radius: 2)?.volume else { return nil }
        return after - before
    }

    /// A square of side 10 about the sphere's axis.
    ///
    /// Unturned, the seam (the half-plane y = 0, x > 0) passes through the middle of a side;
    /// turned an eighth, through a corner.
    private static func square(turn: Double) -> [SIMD2<Double>] {
        (0..<4).map { i in
            let a = Double(2 * i + 1) * .pi / 4 + turn
            return SIMD2(5 * 2.0.squareRoot() * cos(a), 5 * 2.0.squareRoot() * sin(a))
        }
    }

    /// The four mitred torus fillets add 17.468179 (`mitred` in the probe).
    private static let exact = 17.468179

    @Test("with the seam through a side, the fillet is the mitred tori")
    func seamThroughASide() {
        let added = Self.added(Self.square(turn: 0))
        #expect(added != nil)
        // 17.464829 on every kernel measured.
        if let added { #expect(abs(added - Self.exact) < 0.01, "added \(added)") }
    }

    @Test("with the seam through a corner, the corner is the mitre the others get")
    func seamThroughACorner() {
        let added = Self.added(Self.square(turn: .pi / 4))
        #expect(added != nil)
        guard let added else { return }
        if Kernel.hasFix("F0119") == true && Kernel.hasFix("F0120") == true {
            // 17.464696 with both, measured by linking the patched files over kernel 8.0.2.
            #expect(abs(added - Self.exact) < 0.01, "added \(added)")
        } else {
            // 16.972797 on a kernel without them, 2.8 % short. One that stops being short turns
            // this red, which is the signal to assert the exact volume on it.
            #expect(added < Self.exact - 0.2 && added > 16, "added \(added)")
        }
    }

    @Test("with the seam cutting a side near a corner, the sphere is kept")
    func seamCutsASideNearACorner() {
        // The 9 by 11 post of the report: one corner at radius 7, turned 13 degrees off the seam.
        func direction(_ degrees: Double) -> SIMD2<Double> {
            SIMD2(cos(degrees * .pi / 180), sin(degrees * .pi / 180))
        }
        let corner = SIMD2<Double>(7, 0)
        let side1 = direction(100) * 9
        let side2 = direction(190) * 11
        let turn = 13.0 * .pi / 180
        let outline = [corner, corner + side1, corner + side1 + side2, corner + side2].map {
            SIMD2($0.x * cos(turn) - $0.y * sin(turn), $0.x * sin(turn) + $0.y * cos(turn))
        }
        let added = Self.added(outline)
        if Kernel.hasFix("F0119") == true {
            // 18.427390 with the fix, measured the same way.
            #expect(added != nil)
            if let added { #expect(abs(added - 18.427) < 0.01, "added \(added)") }
        } else if let added {
            // -31850.717699 on a kernel without it: most of the sphere is gone. A bridge that
            // refuses that result answers nil here, which is the other branch this accepts.
            #expect(added < -30000, "added \(added)")
        }
    }
}
