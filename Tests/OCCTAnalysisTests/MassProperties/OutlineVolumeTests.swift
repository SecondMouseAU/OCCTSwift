import Foundation
import OCCTSwift
import Testing

/// Mass properties of solids whose faces span many knot intervals of a BSpline curve.
///
/// `BRepGProp::VolumeProperties` gives a plane, a cylinder, an extrusion or a surface of
/// revolution 8 to 61 Gauss points however many spans its boundary or basis curve has. The
/// expected values are closed forms, or a fine sum over the profile.
@Suite("Mass properties over many-span BSpline outlines")
struct OutlineVolumeTests {

    private static let radius = 10.0
    private static let height = 5.0

    /// The prism over `r(t) = 10 (1 + a cos(k t))`, interpolated as one periodic BSpline edge.
    private static func flowerPrism(lobes k: Int, amplitude a: Double) -> Shape? {
        let count = max(200, 20 * k)
        let points = (0..<count).map { i -> SIMD3<Double> in
            let t = 2 * Double.pi * Double(i) / Double(count)
            let r = radius * (1 + a * cos(Double(k) * t))
            return SIMD3(r * cos(t), r * sin(t), 0)
        }
        guard
            let wire = Wire.interpolate(through: points, closed: true, tolerance: 1e-9),
            let face = Shape.face(from: wire)
        else { return nil }
        return face.extruded(by: SIMD3(0, 0, height))
    }

    @Test("volume, centre and axial inertia of a many-lobed prism match the closed form")
    func manyLobedPrism() throws {
        for (k, a) in [(12, 0.05), (12, 0.2), (30, 0.2), (60, 0.05), (60, 0.2)] {
            let prism = try #require(Self.flowerPrism(lobes: k, amplitude: a))
            let area = Double.pi * Self.radius * Self.radius * (1 + a * a / 2)
            let volume = area * Self.height
            let polar =
                Double.pi / 2 * pow(Self.radius, 4) * (1 + 3 * a * a + 3.0 / 8 * pow(a, 4))
                * Self.height

            let measured = try #require(prism.volume)
            #expect(abs(measured - volume) < 5e-4 * volume, "k \(k) a \(a): \(measured)")

            let inertia = try #require(prism.volumeInertia)
            #expect(abs(inertia.volume - volume) < 5e-4 * volume, "k \(k) a \(a)")
            #expect(
                vectorDistance(inertia.centerOfMass, SIMD3(0, 0, Self.height / 2)) < 1e-2,
                "k \(k) a \(a): \(inertia.centerOfMass)")
            #expect(
                abs(inertia.inertiaTensor[8] - polar) < 1e-3 * polar,
                "k \(k) a \(a): \(inertia.inertiaTensor[8]) expected \(polar)")
        }
    }

    // The side faces of a revolution carry the BSpline as their meridian, so no boundary curve
    // of the lateral face has the spans: this is the surface criterion on its own.
    @Test("volume of a revolved many-span meridian matches the sum over the profile")
    func wavyRevolution() throws {
        for k in [6, 12] {
            let count = 6 * k
            let points = (0...count).map { i -> SIMD3<Double> in
                let z = 20 * Double(i) / Double(count)
                return SIMD3(10 + cos(Double(k) * z / 2), 0, z)
            }
            let meridian = try #require(Wire.interpolate(through: points, tolerance: 1e-9))
            let bottom = try #require(Wire.line(from: SIMD3(0, 0, 0), to: points[0]))
            let top = try #require(Wire.line(from: points[count], to: SIMD3(0, 0, 20)))
            let axis = try #require(Wire.line(from: SIMD3(0, 0, 20), to: SIMD3(0, 0, 0)))
            let profile = try #require(Wire.join([bottom, meridian, top, axis]))
            let face = try #require(Shape.face(from: profile))
            let solid = try #require(
                face.revolved(axisOrigin: .zero, axisDirection: SIMD3(0, 0, 1)))

            // pi * integral of r^2 dz along the interpolated meridian itself.
            let edge = try #require(Shape.fromWire(meridian)?.edges().first)
            let range = try #require(edge.parameterBounds)
            let steps = 20000
            let step = (range.last - range.first) / Double(steps)
            var volume = 0.0
            var previous = try #require(edge.point(at: range.first))
            for i in 1...steps {
                let next = try #require(edge.point(at: range.first + step * Double(i)))
                let r = (previous.x + next.x) / 2
                volume += Double.pi * r * r * (next.z - previous.z)
                previous = next
            }

            let measured = try #require(solid.volume)
            #expect(abs(measured - volume) < 5e-4 * volume, "k \(k): \(measured) vs \(volume)")
        }
    }

    /// The length of the outline: a chord sum fine enough that its error is under 1e-7 of it.
    private static func length(of edge: Edge) -> Double? {
        guard let range = edge.parameterBounds else { return nil }
        let steps = 200000
        let step = (range.last - range.first) / Double(steps)
        guard var previous = edge.point(at: range.first) else { return nil }
        var length = 0.0
        for i in 1...steps {
            guard let next = edge.point(at: range.first + step * Double(i)) else { return nil }
            length += vectorDistance(previous, next)
            previous = next
        }
        return length
    }

    // The side is an extrusion of the BSpline and the caps are planes bounded by it, so both
    // ways the default rule is outrun are in one shape.
    @Test("surface area of a many-lobed prism matches the caps plus the side")
    func manyLobedPrismArea() throws {
        for (k, a) in [(3, 0.2), (12, 0.2), (30, 0.2), (60, 0.05), (60, 0.2)] {
            let prism = try #require(Self.flowerPrism(lobes: k, amplitude: a))
            let cap = Double.pi * Self.radius * Self.radius * (1 + a * a / 2)
            let outline = try #require(
                prism.edges().max { $0.length < $1.length }.flatMap(Self.length(of:)))
            let area = 2 * cap + Self.height * outline

            let measured = try #require(prism.surfaceArea)
            #expect(abs(measured - area) < 5e-4 * area, "k \(k) a \(a): \(measured) vs \(area)")

            let inertia = try #require(prism.surfaceInertia)
            #expect(abs(inertia.area - area) < 5e-4 * area, "k \(k) a \(a): \(inertia.area)")
            #expect(
                vectorDistance(inertia.centerOfMass, SIMD3(0, 0, Self.height / 2)) < 1e-2,
                "k \(k) a \(a): \(inertia.centerOfMass)")

            let perFace = prism.faces().map { $0.area() }.sorted()
            try #require(perFace.count == 3)
            #expect(abs(perFace.reduce(0, +) - area) < 5e-4 * area, "k \(k) a \(a): \(perFace)")
            for face in perFace {
                #expect(face > 0, "k \(k) a \(a): \(perFace)")
            }
        }
    }

    @Test("surface area of a revolved many-span meridian matches the sum over the profile")
    func wavyRevolutionArea() throws {
        for k in [6, 12, 24] {
            let count = 6 * k
            let points = (0...count).map { i -> SIMD3<Double> in
                let z = 20 * Double(i) / Double(count)
                return SIMD3(10 + cos(Double(k) * z / 2), 0, z)
            }
            let meridian = try #require(Wire.interpolate(through: points, tolerance: 1e-9))
            let bottom = try #require(Wire.line(from: SIMD3(0, 0, 0), to: points[0]))
            let top = try #require(Wire.line(from: points[count], to: SIMD3(0, 0, 20)))
            let axis = try #require(Wire.line(from: SIMD3(0, 0, 20), to: SIMD3(0, 0, 0)))
            let profile = try #require(Wire.join([bottom, meridian, top, axis]))
            let face = try #require(Shape.face(from: profile))
            let solid = try #require(
                face.revolved(axisOrigin: .zero, axisDirection: SIMD3(0, 0, 1)))

            // 2 pi * integral of r ds along the meridian, plus the two discs.
            let edge = try #require(Shape.fromWire(meridian)?.edges().first)
            let range = try #require(edge.parameterBounds)
            let steps = 20000
            let step = (range.last - range.first) / Double(steps)
            var area = Double.pi * (points[0].x * points[0].x + points[count].x * points[count].x)
            var previous = try #require(edge.point(at: range.first))
            for i in 1...steps {
                let next = try #require(edge.point(at: range.first + step * Double(i)))
                area += Double.pi * (previous.x + next.x) * vectorDistance(previous, next)
                previous = next
            }

            let measured = try #require(solid.surfaceArea)
            #expect(abs(measured - area) < 5e-4 * area, "k \(k): \(measured) vs \(area)")
        }
    }
}
