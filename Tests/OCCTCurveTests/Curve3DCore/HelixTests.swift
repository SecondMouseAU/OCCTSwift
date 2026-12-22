import Foundation
import Testing

@testable import OCCTSwift

// MARK: - v0.28.0 New Features

// Pinned to HelixBRep_BuilderHelix on the same parameters, read back through
// BRepAdaptor_CompCurve (Scripts/repro/766-curve-helix/transcript.txt). The earlier versions
// checked only `!= nil`, and helixSweep force-unwrapped inside #expect, so a helix of the wrong
// radius, pitch or turn count passed (#766). The rise is checked as |dz| because the kernel's
// counterclockwise helix descends along its axis (see the finding in the PR).
@Suite("Helix Curves")
struct HelixTests {
    private static func check(_ helix: Wire?, radius: Double, rise: Double, length: Double) {
        guard let helix, let a = helix.point(at: 0), let b = helix.point(at: 1) else {
            Issue.record("helix not built")
            return
        }
        #expect(abs(vectorLength(SIMD2(a.x, a.y)) - radius) < 1e-9)
        #expect(abs(abs(b.z - a.z) - rise) < 1e-9)
        #expect(abs((helix.length ?? 0) - length) < 1e-6)
    }

    @Test("Create basic helix")
    func basicHelix() {
        Self.check(
            Wire.helix(radius: 5, pitch: 2, turns: 3), radius: 5, rise: 6,
            length: 94.438520381886207)
    }

    @Test("Helix with custom origin and axis")
    func helixCustomAxis() {
        guard
            let helix = Wire.helix(
                origin: SIMD3(10, 20, 30),
                axis: SIMD3(0, 0, 1),
                radius: 10,
                pitch: 5,
                turns: 2
            ),
            let a = helix.point(at: 0), let b = helix.point(at: 1)
        else {
            Issue.record("helix not built")
            return
        }
        #expect(vectorDistance(a, SIMD3(0, 20, 30)) < 1e-9)
        #expect(abs(abs(b.z - a.z) - 10) < 1e-9)
        #expect(abs((helix.length ?? 0) - 126.06094379666393) < 1e-6)
    }

    @Test("Helix clockwise vs counter-clockwise")
    func helixDirection() {
        guard let ccw = Wire.helix(radius: 5, pitch: 2, turns: 1, clockwise: false),
            let cw = Wire.helix(radius: 5, pitch: 2, turns: 1, clockwise: true),
            let a = ccw.point(at: 0), let b = cw.point(at: 0),
            let ae = ccw.point(at: 1), let be = cw.point(at: 1)
        else {
            Issue.record("helices not built")
            return
        }
        // The two senses start on opposite sides and climb in opposite axis directions.
        #expect(vectorDistance(a, SIMD3(-5, 0, 0)) < 1e-9)
        #expect(vectorDistance(b, SIMD3(5, 0, 0)) < 1e-9)
        #expect(abs(ae.z - (-2)) < 1e-9)
        #expect(abs(be.z - 2) < 1e-9)
    }

    @Test("Invalid helix parameters return nil")
    func invalidHelix() {
        #expect(Wire.helix(radius: 0, pitch: 2, turns: 1) == nil)
        #expect(Wire.helix(radius: 5, pitch: 0, turns: 1) == nil)
        #expect(Wire.helix(radius: 5, pitch: 2, turns: 0) == nil)
        #expect(Wire.helix(radius: -1, pitch: 2, turns: 1) == nil)
    }

    @Test("Helix can be used as sweep path")
    func helixSweep() {
        guard let helix = Wire.helix(radius: 10, pitch: 5, turns: 3),
            let profile = Wire.circle(radius: 0.5)
        else {
            Issue.record("helix or profile not built")
            return
        }
        #expect(abs((helix.length ?? 0) - 189.09141569499593) < 1e-6)
        guard let spring = Shape.sweep(profile: profile, along: helix) else {
            Issue.record("sweep failed")
            return
        }
        #expect(spring.isValid)
    }

    @Test("Create tapered helix")
    func taperedHelix() {
        guard
            let helix = Wire.helixTapered(
                startRadius: 10,
                endRadius: 3,
                pitch: 4,
                turns: 4
            ),
            let a = helix.point(at: 0), let b = helix.point(at: 1)
        else {
            Issue.record("tapered helix not built")
            return
        }
        #expect(abs(vectorLength(SIMD2(a.x, a.y)) - 10) < 1e-9)
        #expect(abs(vectorLength(SIMD2(b.x, b.y)) - 3) < 1e-9)
        #expect(abs(abs(b.z - a.z) - 16) < 1e-9)
    }

    @Test("Invalid tapered helix returns nil")
    func invalidTaperedHelix() {
        #expect(Wire.helixTapered(startRadius: 0, endRadius: 5, pitch: 2, turns: 1) == nil)
        #expect(Wire.helixTapered(startRadius: 5, endRadius: 0, pitch: 2, turns: 1) == nil)
    }

    @Test("Helix with fractional turns")
    func fractionalTurns() {
        Self.check(
            Wire.helix(radius: 5, pitch: 10, turns: 0.5), radius: 5, rise: 5,
            length: 16.484533267150862)
    }

    @Test("Helix with many turns")
    func manyTurns() {
        Self.check(
            Wire.helix(radius: 5, pitch: 1, turns: 20), radius: 5, rise: 20,
            length: 628.63641255844379)
    }
}

// MARK: - Helix hand: leftHanded

/// `Wire.helix` and `Wire.helixTapered` take `leftHanded` (regression for #3618).
///
/// Before it there was no way to ask for a left-handed helix: `clockwise` only reverses the axis the
/// builder works on, so both of its settings are right-handed. The hand comes from the placement
/// that `HelixBRep_BuilderHelix` is given (`gp_Ax3::Direct()` becomes `HelixGeom_HelixCurve`'s
/// clockwise flag), and `leftHanded` flips that placement without moving its axis or its X
/// direction.
///
/// The cases are walked inside each test rather than passed as `@Test(arguments:)`: an element that
/// pairs a reference-counted member with a builtin vector of 32 bytes or more corrupts the Swift
/// task allocator (swiftlang/swift#91639). Do not turn the loops into arguments.
@Suite("Helix hand and leftHanded")
struct HelixHandTests {
    /// One helix configuration, buildable for any `clockwise` and `leftHanded`.
    private struct Config {
        let name: String
        let origin: SIMD3<Double>
        let axis: SIMD3<Double>
        /// Axial advance per turn.
        let pitch: Double
        /// Passes `leftHanded` explicitly.
        let build: (_ clockwise: Bool, _ leftHanded: Bool) -> Wire?
        /// Leaves `leftHanded` out, the way every call site written before it existed does.
        let buildOmitting: (_ clockwise: Bool) -> Wire?
    }

    private static var configs: [Config] {
        [
            Config(
                name: "oneTurn", origin: .zero, axis: SIMD3(0, 0, 1), pitch: 2,
                build: { Wire.helix(radius: 5, pitch: 2, turns: 1, clockwise: $0, leftHanded: $1) },
                buildOmitting: { Wire.helix(radius: 5, pitch: 2, turns: 1, clockwise: $0) }),
            Config(
                name: "threeTurns", origin: .zero, axis: SIMD3(0, 0, 1), pitch: 2,
                build: { Wire.helix(radius: 5, pitch: 2, turns: 3, clockwise: $0, leftHanded: $1) },
                buildOmitting: { Wire.helix(radius: 5, pitch: 2, turns: 3, clockwise: $0) }),
            Config(
                name: "customAxis", origin: SIMD3(10, 20, 30), axis: SIMD3(1, 1, 0), pitch: 3,
                build: {
                    Wire.helix(
                        origin: SIMD3(10, 20, 30), axis: SIMD3(1, 1, 0), radius: 4, pitch: 3,
                        turns: 2.5, clockwise: $0, leftHanded: $1)
                },
                buildOmitting: {
                    Wire.helix(
                        origin: SIMD3(10, 20, 30), axis: SIMD3(1, 1, 0), radius: 4, pitch: 3,
                        turns: 2.5, clockwise: $0)
                }),
            Config(
                name: "tapered", origin: .zero, axis: SIMD3(0, 0, 1), pitch: 4,
                build: {
                    Wire.helixTapered(
                        startRadius: 10, endRadius: 3, pitch: 4, turns: 4, clockwise: $0,
                        leftHanded: $1)
                },
                buildOmitting: {
                    Wire.helixTapered(
                        startRadius: 10, endRadius: 3, pitch: 4, turns: 4, clockwise: $0)
                }),
            Config(
                name: "taperedCustomAxis", origin: SIMD3(-3, 2, 1), axis: SIMD3(0, 1, 1),
                pitch: 1.5,
                build: {
                    Wire.helixTapered(
                        origin: SIMD3(-3, 2, 1), axis: SIMD3(0, 1, 1), startRadius: 2,
                        endRadius: 6, pitch: 1.5, turns: 3, clockwise: $0, leftHanded: $1)
                },
                buildOmitting: {
                    Wire.helixTapered(
                        origin: SIMD3(-3, 2, 1), axis: SIMD3(0, 1, 1), startRadius: 2,
                        endRadius: 6, pitch: 1.5, turns: 3, clockwise: $0)
                }),
        ]
    }

    /// Measures the hand of a helix wire from its first edge's curve.
    ///
    /// Returns the turn about `axis` (right-hand rule, so counter-clockwise seen from the tip of
    /// the axis) and the height gained along it over the first quarter of the edge's parameter
    /// range. One edge is one turn, so that quarter is a quarter turn. A right-handed helix turns
    /// and rises in the same sense, a left-handed one in opposite senses.
    private static func sense(of wire: Wire, origin: SIMD3<Double>, axis: SIMD3<Double>)
        -> (angle: Double, rise: Double)?
    {
        guard let curve = wire.edges().first?.curve3D else { return nil }
        let range = curve.domain
        let start = curve.point(at: range.lowerBound)
        let quarter = curve.point(
            at: range.lowerBound + 0.25 * (range.upperBound - range.lowerBound))
        let a = normalizedVector(axis)
        func radial(_ p: SIMD3<Double>) -> SIMD3<Double> {
            let r = p - origin
            return r - dotProduct(r, a) * a
        }
        let u = normalizedVector(radial(start))
        let v = crossProduct(a, u)
        let r1 = radial(quarter)
        return (atan2(dotProduct(r1, v), dotProduct(r1, u)), dotProduct(quarter - start, a))
    }

    @Test("Both clockwise settings are right-handed: the turn and the rise share a sense")
    func clockwiseDoesNotChooseTheHand() {
        for config in Self.configs {
            for clockwise in [false, true] {
                let label = "\(config.name) clockwise: \(clockwise)"
                guard let wire = config.build(clockwise, false),
                    let sense = Self.sense(of: wire, origin: config.origin, axis: config.axis)
                else {
                    Issue.record("\(label): not built")
                    continue
                }
                #expect(sense.angle * sense.rise > 0, "\(label) is right-handed")
                #expect(abs(abs(sense.angle) - .pi / 2) < 1e-3, "\(label) quarter turn")
                #expect(abs(abs(sense.rise) - config.pitch / 4) < 1e-6, "\(label) quarter pitch")
                // What clockwise does choose: the way the helix runs along the axis.
                #expect(clockwise ? sense.rise > 0 : sense.rise < 0, "\(label) direction")
            }
        }
    }

    @Test("leftHanded turns against the rise, for both clockwise settings, tapered or not")
    func leftHandedWindsTheOtherWay() {
        for config in Self.configs {
            for clockwise in [false, true] {
                let label = "\(config.name) clockwise: \(clockwise)"
                guard let wire = config.build(clockwise, true),
                    let sense = Self.sense(of: wire, origin: config.origin, axis: config.axis)
                else {
                    Issue.record("\(label): not built")
                    continue
                }
                #expect(sense.angle * sense.rise < 0, "\(label) is left-handed")
                #expect(abs(abs(sense.angle) - .pi / 2) < 1e-3, "\(label) quarter turn")
                #expect(abs(abs(sense.rise) - config.pitch / 4) < 1e-6, "\(label) quarter pitch")
                #expect(clockwise ? sense.rise > 0 : sense.rise < 0, "\(label) direction")
            }
        }
    }

    @Test("A left-handed helix is the mirror image of the right-handed one, same length")
    func leftHandedIsTheMirrorImage() {
        for config in Self.configs {
            for clockwise in [false, true] {
                let label = "\(config.name) clockwise: \(clockwise)"
                guard let right = config.build(clockwise, false),
                    let left = config.build(clockwise, true),
                    let rightStart = right.point(at: 0), let leftStart = left.point(at: 0)
                else {
                    Issue.record("\(label): not built")
                    continue
                }
                #expect(left.edges().count == right.edges().count, "\(label) edge count")
                #expect(
                    abs((left.length ?? 0) - (right.length ?? 0)) < 1e-9, "\(label) length")
                #expect(vectorDistance(leftStart, rightStart) < 1e-9, "\(label) start point")

                // The plane that holds the axis and the start point.
                let a = normalizedVector(config.axis)
                let toStart = rightStart - config.origin
                let normal = normalizedVector(
                    crossProduct(a, toStart - dotProduct(toStart, a) * a))
                for t in [0.0, 0.25, 0.5, 0.75, 1.0] {
                    guard let p = right.point(at: t), let q = left.point(at: t) else {
                        Issue.record("\(label): no point at \(t)")
                        continue
                    }
                    let mirrored = p - 2 * dotProduct(p - config.origin, normal) * normal
                    #expect(vectorDistance(mirrored, q) < 1e-9, "\(label) mirrored at \(t)")
                }
            }
        }
    }

    @Test("A spring swept along a left-handed spine is a valid solid of the same volume")
    func leftHandedSpineSweeps() {
        // A spring and the point of its own spine a quarter of the way along.
        func spring(leftHanded: Bool) -> (shape: Shape, spinePoint: SIMD3<Double>)? {
            guard let spine = Wire.helix(radius: 10, pitch: 4, turns: 5, leftHanded: leftHanded),
                let curve = spine.edges().first?.curve3D, let spinePoint = spine.point(at: 0.25)
            else { return nil }
            // As the cookbook spring: the profile sits at the measured start, normal along the
            // measured tangent, never at a computed one.
            let (origin, tangent) = curve.d1(at: curve.domain.lowerBound)
            guard let profile = Wire.circle(origin: origin, normal: tangent, radius: 1.5),
                let shape = Shape.pipeShell(
                    spine: spine, profile: profile, mode: .frenet, solid: true)
            else { return nil }
            return (shape, spinePoint)
        }
        guard let right = spring(leftHanded: false), let left = spring(leftHanded: true),
            let rightVolume = right.shape.volume, let leftVolume = left.shape.volume
        else {
            Issue.record("springs not built")
            return
        }
        #expect(right.shape.isValid)
        #expect(left.shape.isValid)
        #expect(abs(leftVolume - rightVolume) / rightVolume < 1e-3)
        // Each spine runs through its own spring and, being wound the other way, not the other's.
        // A quarter of the way along five turns is 90 degrees past a half turn, where the other
        // hand's spine at the same angle is half a pitch (2) away along the axis, and the tube
        // radius is 1.5. (At a whole number of half turns the two spines coincide.)
        #expect(left.shape.classify(point: left.spinePoint) == .inside)
        #expect(right.shape.classify(point: right.spinePoint) == .inside)
        #expect(right.shape.classify(point: left.spinePoint) == .outside)
        #expect(left.shape.classify(point: right.spinePoint) == .outside)
    }

    /// What one helix looked like before `leftHanded` existed, measured on the unmodified build.
    private struct Golden {
        let edgeCount: Int
        let length: Double
        let startTangent: SIMD3<Double>
        /// `(parameter, point)` read from the wire.
        let points: [(Double, SIMD3<Double>)]
    }

    private static var golden: [String: Golden] {
        [
            "oneTurn clockwise: false": Golden(
                edgeCount: 1, length: 31.479506793962063,
                startTangent: SIMD3(2.374814162159426e-14, 5.000000000000028, -0.31830988618379313),
                points: [
                    (0.0, SIMD3(-5.0, 0.0, 0.0)),
                    (0.25, SIMD3(0.0, 4.999934145346208, -0.5000000000000002)),
                    (0.5, SIMD3(5.000000000000001, -6.137385269145833e-15, -0.9999999999999998)),
                    (0.75, SIMD3(8.881784197001252e-16, -4.999934145346207, -1.5000000000000004)),
                    (1.0, SIMD3(-5.0, -1.7763568394002505e-15, -2.0)),
                ]),
            "threeTurns clockwise: false": Golden(
                edgeCount: 3, length: 94.4385203818862,
                startTangent: SIMD3(2.374814162159426e-14, 5.000000000000028, -0.31830988618379313),
                points: [
                    (0.0, SIMD3(-5.0, 0.0, 0.0)),
                    (0.25, SIMD3(8.881784197001252e-16, -4.999934145346207, -1.5000000000000004)),
                    (0.5, SIMD3(5.000000000000001, -6.137385269145833e-15, -3.0)),
                    (0.75, SIMD3(0.0, 4.999934145346208, -4.5)),
                    (1.0, SIMD3(-5.0, -1.7763568394002505e-15, -6.0)),
                ]),
            "customAxis clockwise: false": Golden(
                edgeCount: 3, length: 63.27785862395839,
                startTangent: SIMD3(-0.33761861855889885, -0.3376186185589424, -4.000000000000008),
                points: [
                    (0.0, SIMD3(7.17157287525381, 22.82842712474619, 30.0)),
                    (0.25, SIMD3(8.409009742330268, 18.409009742330266, 33.999947316276966)),
                    (0.5, SIMD3(9.646446609406723, 13.989592359914347, 30.000000000000004)),
                    (0.75, SIMD3(3.492191190462144, 17.492197349409377, 27.17153062128627)),
                    (1.0, SIMD3(7.525126265847083, 11.868272016354705, 29.999999999999996)),
                ]),
            "tapered clockwise: false": Golden(
                edgeCount: 4, length: 164.40120079758572,
                startTangent: SIMD3(0.27852115041082137, 10.000000000000114, -0.6366197723675776),
                points: [
                    (0.0, SIMD3(-10.000000000000002, 0.0, 0.0)),
                    (0.25, SIMD3(-8.25, -8.881784197001252e-16, -4.0)),
                    (0.5, SIMD3(-6.5, -3.552713678800501e-15, -8.0)),
                    (0.75, SIMD3(-4.749999999999997, -2.4701201092571064e-15, -12.000000000000002)),
                    (1.0, SIMD3(-2.999999999999999, -3.1086244689504383e-15, -16.0)),
                ]),
            "taperedCustomAxis clockwise: false": Golden(
                edgeCount: 3, length: 75.66161371894434,
                startTangent: SIMD3(-2.000000000000003, -0.3188620286389723, -0.01875658991994641),
                points: [
                    (0.0, SIMD3(-3.0000000000000004, 0.5857864376269046, 2.414213562373095)),
                    (0.25, SIMD3(-3.951279227543125e-05, 1.2044893426466885, 0.20452039968357894)),
                    (0.5, SIMD3(-2.9999999999999964, 3.237436867076458, -3.41941738241593)),
                    (0.75, SIMD3(-7.999999631190124, -0.38648527706886027, -1.3864854959403368)),
                    (1.0, SIMD3(-2.999999999999996, -5.4246212024587495, 2.0606601717798214)),
                ]),
            "oneTurn clockwise: true": Golden(
                edgeCount: 1, length: 31.479506793962063,
                startTangent: SIMD3(-2.374814162159426e-14, 5.000000000000028, 0.31830988618379313),
                points: [
                    (0.0, SIMD3(5.0, 0.0, 0.0)),
                    (0.25, SIMD3(0.0, 4.999934145346208, 0.5000000000000002)),
                    (0.5, SIMD3(-5.000000000000001, -6.137385269145833e-15, 0.9999999999999998)),
                    (0.75, SIMD3(-8.881784197001252e-16, -4.999934145346207, 1.5000000000000004)),
                    (1.0, SIMD3(5.0, -1.7763568394002505e-15, 2.0)),
                ]),
            "threeTurns clockwise: true": Golden(
                edgeCount: 3, length: 94.4385203818862,
                startTangent: SIMD3(-2.374814162159426e-14, 5.000000000000028, 0.31830988618379313),
                points: [
                    (0.0, SIMD3(5.0, 0.0, 0.0)),
                    (0.25, SIMD3(-8.881784197001252e-16, -4.999934145346207, 1.5000000000000004)),
                    (0.5, SIMD3(-5.000000000000001, -6.137385269145833e-15, 3.0)),
                    (0.75, SIMD3(0.0, 4.999934145346208, 4.5)),
                    (1.0, SIMD3(5.0, -1.7763568394002505e-15, 6.0)),
                ]),
            "customAxis clockwise: true": Golden(
                edgeCount: 3, length: 63.27785862395839,
                startTangent: SIMD3(0.33761861855889885, 0.3376186185589424, -4.000000000000008),
                points: [
                    (0.0, SIMD3(12.82842712474619, 17.17157287525381, 30.0)),
                    (0.25, SIMD3(11.590990257669732, 21.59099025766973, 33.999947316276966)),
                    (0.5, SIMD3(10.353553390593277, 26.010407640085653, 30.000000000000004)),
                    (0.75, SIMD3(16.507808809537856, 22.507802650590623, 27.17153062128627)),
                    (1.0, SIMD3(12.474873734152917, 28.131727983645295, 29.999999999999996)),
                ]),
            "tapered clockwise: true": Golden(
                edgeCount: 4, length: 164.40120079758572,
                startTangent: SIMD3(-0.27852115041082137, 10.000000000000114, 0.6366197723675776),
                points: [
                    (0.0, SIMD3(10.000000000000002, 0.0, 0.0)),
                    (0.25, SIMD3(8.25, -8.881784197001252e-16, 4.0)),
                    (0.5, SIMD3(6.5, -3.552713678800501e-15, 8.0)),
                    (0.75, SIMD3(4.749999999999997, -2.4701201092571064e-15, 12.000000000000002)),
                    (1.0, SIMD3(2.999999999999999, -3.1086244689504383e-15, 16.0)),
                ]),
            "taperedCustomAxis clockwise: true": Golden(
                edgeCount: 3, length: 75.66161371894434,
                startTangent: SIMD3(-2.000000000000003, 0.31886202863897123, 0.01875658991994641),
                points: [
                    (0.0, SIMD3(-3.0000000000000004, 3.414213562373095, -0.41421356237309503)),
                    (0.25, SIMD3(-3.951279227543125e-05, 2.7955106573533115, 1.7954796003164204)),
                    (0.5, SIMD3(-2.9999999999999964, 0.7625631329235418, 5.419417382415929)),
                    (0.75, SIMD3(-7.999999631190124, 4.386485277068859, 3.3864854959403363)),
                    (1.0, SIMD3(-2.999999999999996, 9.424621202458749, -0.06066017177982064)),
                ]),
        ]
    }

    @Test("A call that omits leftHanded, or passes false, returns the wire it returned before")
    func existingCallsAreUnchanged() {
        for config in Self.configs {
            for clockwise in [false, true] {
                let label = "\(config.name) clockwise: \(clockwise)"
                guard let expected = Self.golden[label] else {
                    Issue.record("\(label): no recorded wire")
                    continue
                }
                let wires: [(String, Wire?)] = [
                    ("omitted", config.buildOmitting(clockwise)),
                    ("explicit false", config.build(clockwise, false)),
                ]
                for (how, built) in wires {
                    guard let wire = built, let curve = wire.edges().first?.curve3D else {
                        Issue.record("\(label) \(how): not built")
                        continue
                    }
                    #expect(wire.edges().count == expected.edgeCount, "\(label) \(how) edges")
                    #expect(
                        abs((wire.length ?? 0) - expected.length) < 1e-6, "\(label) \(how) length")
                    for (t, point) in expected.points {
                        guard let actual = wire.point(at: t) else {
                            Issue.record("\(label) \(how): no point at \(t)")
                            continue
                        }
                        #expect(
                            vectorDistance(actual, point) < 1e-6, "\(label) \(how) point at \(t)")
                    }
                    let tangent = curve.d1(at: curve.domain.lowerBound).tangent
                    #expect(
                        vectorDistance(tangent, expected.startTangent) < 1e-6,
                        "\(label) \(how) start tangent")
                }
            }
        }
    }
}
