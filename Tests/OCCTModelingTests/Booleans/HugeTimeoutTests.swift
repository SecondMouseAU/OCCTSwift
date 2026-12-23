import Testing

@testable import OCCTSwift

// The bridge's watchdog turned a timeout into a `steady_clock` deadline held in 64 bit
// nanoseconds, so a finite bound past about 9.2e9 s wrapped into the past and the operation was
// over before it started. Such a bound is now no bound.
@Suite("Huge finite timeout")
struct HugeTimeoutTests {
    private static let bounds: [Double] = [
        30, 1e9, 9e9, 1e10, 1e19, .greatestFiniteMagnitude, .infinity,
    ]

    private func box() throws -> Shape {
        try #require(Shape.box(width: 10, height: 10, depth: 10))
    }

    @Test("the self-intersection checks answer under any large bound")
    func selfIntersection() throws {
        let box = try box()
        for bound in Self.bounds {
            #expect(box.isSelfIntersecting(timeout: bound) == false, "timeout \(bound)")
            #expect(box.isSelfIntersecting(hardTimeout: bound) == false, "hardTimeout \(bound)")
        }
    }

    @Test("the booleans build under any large bound")
    func booleans() throws {
        let a = try box()
        let b = try #require(
            Shape.box(origin: SIMD3(0, 0, 0), width: 10, height: 10, depth: 10))
        for bound in Self.bounds {
            let union = try #require(a.union(b, timeout: bound), "union, \(bound)")
            let common = try #require(a.intersection(b, timeout: bound), "intersection, \(bound)")
            let cut = a.subtracting(b, timeout: bound)
            #expect(union.volume != nil, "\(bound)")
            #expect(common.volume != nil, "\(bound)")
            #expect(cut != nil, "subtraction, \(bound)")
        }
    }
}
