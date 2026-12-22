import Foundation
import Testing

@testable import OCCTSwift

// A coordinate array shorter than the decoder indexes must be a thrown `DecodingError`, not an
// out-of-range trap, which ends the whole test process.
@Suite("FeatureReconstructor JSON coordinate array lengths")
struct FeatureReconstructorJSONArrayLengthTests {
    private static let shortVectors = ["[0, 0]", "[0]", "[]"]
    private static let shortPoints = ["[0]", "[]"]
    private static let square = ["[0, 0]", "[5, 0]", "[5, 5]", "[0, 5]"]

    private static func hole(
        point: String = "[0, 0, 0]", direction: String = "[0, 0, 1]"
    ) -> String {
        #"{"kind": "hole", "id": "h", "axis_point": \#(point), "#
            + #""axis_direction": \#(direction), "diameter": 8, "depth": 60}"#
    }

    private static func revolve(
        points: [String] = square, origin: String = "[0, 0, 0]", direction: String = "[0, 0, 1]"
    ) -> String {
        #"{"kind": "revolve", "id": "r", "profile_points_2d": [\#(points.joined(separator: ","))], "#
            + #""axis_origin": \#(origin), "axis_direction": \#(direction)}"#
    }

    private static func extrude(
        points: [String] = square, origin: String = "[0, 0, 0]", normal: String = "[0, 0, 1]"
    ) -> String {
        #"{"kind": "extrude", "id": "e", "profile_points_2d": [\#(points.joined(separator: ","))], "#
            + #""plane_origin": \#(origin), "plane_normal": \#(normal), "length": 60}"#
    }

    private static func run(_ features: [String]) throws -> FeatureReconstructor.BuildResult {
        let json = #"{"features": [\#(features.joined(separator: ","))]}"#
        return try FeatureReconstructor.buildJSON(Data(json.utf8))
    }

    private func expectRefusal(
        of feature: String, key: String, message: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        do {
            _ = try Self.run([feature])
            Issue.record("buildJSON accepted \(feature)", sourceLocation: sourceLocation)
        } catch DecodingError.dataCorrupted(let context) {
            #expect(context.codingPath.last?.stringValue == key, sourceLocation: sourceLocation)
            #expect(context.debugDescription == message, sourceLocation: sourceLocation)
        } catch {
            Issue.record("expected dataCorrupted, got \(error)", sourceLocation: sourceLocation)
        }
    }

    private func expectVectorRefusals(
        key: String, sourceLocation: SourceLocation = #_sourceLocation,
        feature: (String) -> String
    ) {
        for (array, count) in zip(Self.shortVectors, [2, 1, 0]) {
            expectRefusal(
                of: feature(array), key: key, message: "\(key) needs 3 numbers, got \(count)",
                sourceLocation: sourceLocation)
        }
    }

    private func expectPointRefusals(
        sourceLocation: SourceLocation = #_sourceLocation, feature: ([String]) -> String
    ) {
        for index in Self.square.indices {
            for (array, count) in zip(Self.shortPoints, [1, 0]) {
                var points = Self.square
                points[index] = array
                expectRefusal(
                    of: feature(points), key: "profile_points_2d",
                    message: "profile_points_2d[\(index)] needs 2 numbers, got \(count)",
                    sourceLocation: sourceLocation)
            }
        }
    }

    @Test("A short hole axis_point is refused")
    func holeAxisPoint() {
        expectVectorRefusals(key: "axis_point") { Self.hole(point: $0) }
    }

    @Test("A short hole axis_direction is refused")
    func holeAxisDirection() {
        expectVectorRefusals(key: "axis_direction") { Self.hole(direction: $0) }
    }

    @Test("A short revolve axis_origin is refused")
    func revolveAxisOrigin() {
        expectVectorRefusals(key: "axis_origin") { Self.revolve(origin: $0) }
    }

    @Test("A short revolve axis_direction is refused")
    func revolveAxisDirection() {
        expectVectorRefusals(key: "axis_direction") { Self.revolve(direction: $0) }
    }

    @Test("A short extrude plane_origin is refused")
    func extrudePlaneOrigin() {
        expectVectorRefusals(key: "plane_origin") { Self.extrude(origin: $0) }
    }

    @Test("A short extrude plane_normal is refused")
    func extrudePlaneNormal() {
        expectVectorRefusals(key: "plane_normal") { Self.extrude(normal: $0) }
    }

    @Test("A short point anywhere in a revolve profile is refused")
    func revolveProfilePoint() {
        expectPointRefusals { Self.revolve(points: $0) }
    }

    @Test("A short point anywhere in an extrude profile is refused")
    func extrudeProfilePoint() {
        expectPointRefusals { Self.extrude(points: $0) }
    }

    @Test("Numbers past the third of a vector, or the second of a point, are ignored")
    func extraNumbersAreIgnored() throws {
        let longSquare = ["[0, 0, 9]", "[5, 0, 9]", "[5, 5, 9]", "[0, 5, 9, 9]"]
        let origin = "[0, 0, 0, 9]"
        let axis = "[0, 0, 1, 9]"
        let pairs = [
            (
                [Self.revolve(), Self.hole()],
                [
                    Self.revolve(points: longSquare, origin: origin, direction: axis),
                    Self.hole(point: origin, direction: axis),
                ]
            ),
            (
                [Self.extrude()],
                [Self.extrude(points: longSquare, origin: origin, normal: axis)]
            ),
        ]
        for (exactFeatures, longFeatures) in pairs {
            let exact = try Self.run(exactFeatures)
            let long = try Self.run(longFeatures)
            #expect(long.fulfilled == exact.fulfilled)
            #expect(long.fulfilled.count == longFeatures.count)
            #expect(long.skipped.isEmpty)
            let exactShape = try #require(exact.shape)
            let longShape = try #require(long.shape)
            let exactVolume = try #require(exactShape.volume)
            let longVolume = try #require(longShape.volume)
            #expect(abs(longVolume - exactVolume) < exactVolume * 1e-9)
            let exactBounds = try #require(exactShape.bounds)
            let longBounds = try #require(longShape.bounds)
            #expect(longBounds.min == exactBounds.min)
            #expect(longBounds.max == exactBounds.max)
        }
    }
}
