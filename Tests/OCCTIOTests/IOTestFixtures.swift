// IOTestFixtures.swift
// Shared fixtures for OCCTIOTests.
// No @Suite or @Test: only factory functions.

import Foundation
import OCCTSwift
import Testing

extension SIMD3 where Scalar == Double {
    var normalized: SIMD3<Double> {
        let len = sqrt(x * x + y * y + z * z)
        guard len > 0 else { return self }
        return SIMD3(x / len, y / len, z / len)
    }
}

// MARK: - #3021: OCCT's own output, captured and serialized across this module's suites

/// Serializes ``Messenger/capturingDefaultOutput(_:)`` across every suite in `OCCTIOTests`.
///
/// `Message::DefaultMessenger()` is one process-wide static, so a second capture while one is in
/// force is refused and reports `nil`. Swift Testing runs SUITES in parallel, and `.serialized`
/// orders a suite's own tests while saying nothing about another suite's, so two capturing suites
/// would make one another's captured text a coin flip. This lock is the smallest thing that turns a
/// captured text into an assertion rather than a race, and it belongs here rather than in the
/// library because the contention is this runner's and not a consumer's.
///
/// `NSLock` is already the reason this whole target is excluded from the wasm run (`Package.swift`'s
/// `wasmUnportableTestTargets`), so it costs nothing new here. The wasm side of #3021 is measured by
/// `Scripts/repro/2175/spike`, which is single-threaded and asserts on OCCT's output directly.
private let occtOutputCaptureLock = NSLock()

/// Run `body` with OCCT's own default-messenger output captured, waiting first for any other suite
/// in this module to finish its own capture.
///
/// NOT reentrant, because `NSLock` is not: a test that wants to exercise the library's own refusal to
/// nest calls ``Messenger/capturingDefaultOutput(_:)`` directly for the inner scope.
///
/// - Parameter body: the work whose OCCT output to collect.
/// - Returns: `body`'s value and the captured text. The text stays optional on purpose: `nil` means
///   no capture ran and `""` means one ran and OCCT said nothing, and a test that cannot tell those
///   apart would read silence it never observed.
func capturingOCCTOutput<T>(_ body: () throws -> T) rethrows -> (value: T, output: String?) {
    occtOutputCaptureLock.lock()
    defer { occtOutputCaptureLock.unlock() }
    return try Messenger.capturingDefaultOutput(body)
}

/// Run `body` holding this module's capture lock without starting a capture.
///
/// For a test that drives the bridge's begin/end pair itself: ending a capture it did not start
/// would otherwise tear down another suite's.
///
/// - Parameter body: the work to run with no other suite capturing.
/// - Returns: `body`'s value.
func withoutConcurrentOCCTCapture<T>(_ body: () throws -> T) rethrows -> T {
    occtOutputCaptureLock.lock()
    defer { occtOutputCaptureLock.unlock() }
    return try body()
}

/// A deterministically invalid `Shape`: a bowtie (self-intersecting) polygon face.
///
/// Same construction as `BREPTests.writeBREPAllowInvalid`, reused here for the export-guard
/// regression tests added for #1226.
func invalidBowtieShape() throws -> Shape {
    let bowtie = try #require(
        Wire.polygon(
            [SIMD2(0, 0), SIMD2(1, 1), SIMD2(1, 0), SIMD2(0, 1)], closed: true))
    return try #require(Shape.face(from: bowtie))
}

// MARK: - #1281: robust-import cancellation fixtures

/// A compound of `count` 10x10x10 boxes laid out in a row along X, `count * 30` apart.
///
/// Reimplemented independently across the robust-import cancellation suites (#300/#302/#525)
/// with only the loop count differing: `MultibodyRobustImportTests.tenBoxes()` (N=10),
/// `CancellationReportingTests.igesRobustTransferPhaseCancellationIsCancelled` (N=50), and
/// `RobustImportProgressTests.igesRobustHealCancellation` (N=400) (#1281).
func boxRow(count: Int) -> Shape? {
    let boxes = (0..<count).compactMap { i in
        Shape.box(width: 10, height: 10, depth: 10)?
            .translated(by: SIMD3(Double(i) * 30, 0, 0))
    }
    guard boxes.count == count else { return nil }
    return Shape.compound(boxes)
}

/// A convex `sides`-sided regular polygon of the given `radius`, extruded `height` along +Z.
///
/// Reimplemented independently across the robust-import cancellation suites (#300/#525):
/// `CancellationReportingTests.prismSTEP(named:)` and
/// `RobustImportProgressTests.stepRobustRepairCancellation` built the byte-identical
/// 1200-sided, r=1000, h=50 prism, differing only in whether the result was written to a named
/// STEP file (#1281).
func ngonPrism(sides: Int, radius: Double, height: Double) -> Shape? {
    let points = (0..<sides).map { i -> SIMD2<Double> in
        let a = 2 * Double.pi * Double(i) / Double(sides)
        return SIMD2(radius * cos(a), radius * sin(a))
    }
    guard let profile = Wire.polygon(points) else { return nil }
    return Shape.extrude(profile: profile, direction: SIMD3(0, 0, 1), length: height)
}

// MARK: - #1282: shared ImportProgress recorder

/// Records every `ImportProgress` callback, and lets a test control what `shouldCancel()` answers.
///
/// `MeshAndExportProgressTests.Recorder` and `ImportProgressTests.ProgressRecorder` reimplemented
/// this identically under two names, differing only in that `Recorder` exposed just
/// `eventCount: Int`, a strict subset of what this type exposes (`events.count` covers it) (#1282).
final class ProgressRecorder: ImportProgress, @unchecked Sendable {
    private let lock = NSLock()
    private var _events: [(fraction: Double, step: String)] = []
    private var _cancel: Bool = false

    var events: [(fraction: Double, step: String)] {
        lock.lock()
        defer { lock.unlock() }
        return _events
    }

    func setCancel(_ value: Bool) {
        lock.lock()
        _cancel = value
        lock.unlock()
    }

    func progress(fraction: Double, step: String) {
        lock.lock()
        _events.append((fraction, step))
        lock.unlock()
    }

    func shouldCancel() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return _cancel
    }
}

// MARK: - #795: exporter drawing-collection consolidation golden output
//
// PDFExporter.primitiveOps()/collectFromDrawing()/collectProjectedEdges() and
// SVGExporter's own copies scored 1.00 containment against each other (#784 duplication
// rescan); DXFExporter shared collectProjectedEdges too and separately reimplemented
// DrawingDispatch.swift's own formatTolerance/TolerancedLabel byte-for-byte, plus its whole
// dimension + annotation dispatch. These are public export FORMATS -- a byte changed here is a
// consumer-visible break, not a refactor detail (see #795). The golden bytes below were
// captured from the pre-consolidation implementation (one independent copy of the
// collection/dispatch pipeline per writer) and must stay byte-for-byte identical once all
// three route through DrawingDispatch.swift's shared `DrawingPrimitiveSink` protocol.
//
// The fixture drawing exercises every `DrawingAnnotation` case (centreline, centermark,
// textLabel, hatch, cuttingPlaneLine, and two balloons -- one with a leader, one without) and
// every `DrawingTolerance` case on a linear dimension, plus one each of
// radial/diameter/angular/ordinate -- the exact surface formatTolerance/emitAnnotation/
// emitDimension cover. All edges come from a plain box's straight sides, so the fixture's
// geometry is immune to any HLR-deflection nondeterminism a curved edge would introduce.

func makeGolden795Drawing() throws -> Drawing {
    let box = try #require(Shape.box(width: 40, height: 25, depth: 15))
    // The projection the goldens were captured in. It was `frontView` then; #3641 gave that
    // other axes, and these bytes pin the writers, not the standard views.
    let drawing = try #require(Drawing.project(box, direction: SIMD3(0, 1, 0)))

    drawing.addCentreLine(from: SIMD2(-5, 12.5), to: SIMD2(45, 12.5))
    drawing.addCentermark(centre: SIMD2(20, 12.5), extent: 6)
    drawing.addTextLabel("PART-001", at: SIMD2(0, -10), height: 4, rotation: 0)
    drawing.addHatch(
        boundary: [SIMD2(0, 0), SIMD2(10, 0), SIMD2(10, 10), SIMD2(0, 10)],
        angle: 0, spacing: 5.0)
    _ = drawing.addCuttingPlaneLine(
        label: "A",
        cuttingPlaneOrigin: SIMD3(20, 12.5, 0),
        cuttingPlaneNormal: SIMD3(1, 0, 0),
        sectionViewDirection: SIMD3(0, 1, 0),
        viewDirection: SIMD3(0, 0, 1),
        traceLength: 30)
    drawing.addBalloon(itemNumber: 1, at: SIMD2(45, 20), leaderTo: SIMD2(40, 15))
    drawing.addBalloon(itemNumber: 2, at: SIMD2(-8, 5))

    drawing.append(
        .linear(
            .init(
                from: SIMD2(0, 0), to: SIMD2(40, 0), offset: -8,
                tolerance: .none)))
    drawing.append(
        .linear(
            .init(
                from: SIMD2(0, 0), to: SIMD2(40, 0), offset: -14,
                tolerance: .symmetric(0.05))))
    drawing.append(
        .linear(
            .init(
                from: SIMD2(0, 0), to: SIMD2(40, 0), offset: -20,
                tolerance: .bilateral(plus: 0.10, minus: 0.05))))
    drawing.append(
        .linear(
            .init(
                from: SIMD2(0, 0), to: SIMD2(40, 0), offset: -26,
                tolerance: .unilateral(0.10))))
    drawing.append(
        .linear(
            .init(
                from: SIMD2(0, 0), to: SIMD2(40, 0), offset: -32,
                tolerance: .unilateral(-0.10))))
    drawing.append(
        .linear(
            .init(
                from: SIMD2(0, 0), to: SIMD2(40, 0), offset: -38,
                tolerance: .fitClass("H7"))))
    drawing.append(
        .linear(
            .init(
                from: SIMD2(0, 0), to: SIMD2(40, 0), offset: -44,
                tolerance: .limits(lower: 19.95, upper: 20.05))))
    drawing.append(
        .radial(
            .init(
                centre: SIMD2(20, 12.5), radius: 8, leaderAngle: .pi / 6,
                tolerance: .symmetric(0.02))))
    drawing.append(
        .diameter(
            .init(
                centre: SIMD2(20, 12.5), radius: 5, leaderAngle: .pi / 3,
                tolerance: .none)))
    drawing.append(
        .angular(
            .init(
                vertex: SIMD2(0, 0), ray1: SIMD2(40, 0), ray2: SIMD2(0, 25),
                arcRadius: 15, tolerance: .bilateral(plus: 0.5, minus: 0.5))))
    drawing.append(
        .ordinate(
            .init(
                origin: SIMD2(0, 0),
                features: [
                    .init(position: SIMD2(40, 0)),
                    .init(position: SIMD2(0, 25)),
                    .init(position: SIMD2(40, 25)),
                ],
                tolerance: .none)))
    return drawing
}

let golden795SVG = #"""
    <?xml version="1.0" encoding="UTF-8"?>
    <svg xmlns="http://www.w3.org/2000/svg" version="1.1" viewBox="-20.0000 -49.0000 75.0000 93.5000" width="75.0000mm" height="93.5000mm">
    <g transform="translate(0,-4.5000) scale(1,-1)">
    <g id="VISIBLE" stroke="black" stroke-width="0.5000" fill="none">
    <line x1="-7.5000" y1="-20.0000" x2="7.5000" y2="-20.0000"/>
    <line x1="-7.5000" y1="20.0000" x2="7.5000" y2="20.0000"/>
    <line x1="-7.5000" y1="-20.0000" x2="-7.5000" y2="20.0000"/>
    <line x1="7.5000" y1="-20.0000" x2="7.5000" y2="20.0000"/>
    </g>
    <g id="HIDDEN" stroke="black" stroke-width="0.2500" fill="none" stroke-dasharray="3,2">
    <line x1="-7.5000" y1="-20.0000" x2="7.5000" y2="-20.0000"/>
    <line x1="-7.5000" y1="20.0000" x2="7.5000" y2="20.0000"/>
    <line x1="-7.5000" y1="-20.0000" x2="-7.5000" y2="20.0000"/>
    <line x1="7.5000" y1="-20.0000" x2="7.5000" y2="20.0000"/>
    </g>
    <g id="CENTER" stroke="black" stroke-width="0.2500" fill="none" stroke-dasharray="8,2,2,2">
    <line x1="-5.0000" y1="12.5000" x2="45.0000" y2="12.5000"/>
    <line x1="17.0000" y1="12.5000" x2="23.0000" y2="12.5000"/>
    <line x1="20.0000" y1="9.5000" x2="20.0000" y2="15.5000"/>
    <line x1="20.0000" y1="27.5000" x2="20.0000" y2="21.5000"/>
    <line x1="20.0000" y1="3.5000" x2="20.0000" y2="-2.5000"/>
    <line x1="20.0000" y1="21.5000" x2="20.0000" y2="3.5000"/>
    </g>
    <g id="DIMENSION" stroke="black" stroke-width="0.2500" fill="none">
    <line x1="41.4645" y1="16.4645" x2="40.0000" y2="15.0000"/>
    <line x1="0.0000" y1="0.0000" x2="0.0000" y2="-8.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="-8.0000"/>
    <line x1="0.0000" y1="-8.0000" x2="40.0000" y2="-8.0000"/>
    <line x1="0.0000" y1="0.0000" x2="0.0000" y2="-14.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="-14.0000"/>
    <line x1="0.0000" y1="-14.0000" x2="40.0000" y2="-14.0000"/>
    <line x1="0.0000" y1="0.0000" x2="0.0000" y2="-20.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="-20.0000"/>
    <line x1="0.0000" y1="-20.0000" x2="40.0000" y2="-20.0000"/>
    <line x1="0.0000" y1="0.0000" x2="0.0000" y2="-26.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="-26.0000"/>
    <line x1="0.0000" y1="-26.0000" x2="40.0000" y2="-26.0000"/>
    <line x1="0.0000" y1="0.0000" x2="0.0000" y2="-32.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="-32.0000"/>
    <line x1="0.0000" y1="-32.0000" x2="40.0000" y2="-32.0000"/>
    <line x1="0.0000" y1="0.0000" x2="0.0000" y2="-38.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="-38.0000"/>
    <line x1="0.0000" y1="-38.0000" x2="40.0000" y2="-38.0000"/>
    <line x1="0.0000" y1="0.0000" x2="0.0000" y2="-44.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="-44.0000"/>
    <line x1="0.0000" y1="-44.0000" x2="40.0000" y2="-44.0000"/>
    <line x1="26.9282" y1="16.5000" x2="35.5885" y2="21.5000"/>
    <line x1="17.5000" y1="8.1699" x2="22.5000" y2="16.8301"/>
    <line x1="-3.0000" y1="0.0000" x2="3.0000" y2="0.0000"/>
    <line x1="0.0000" y1="-3.0000" x2="0.0000" y2="3.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="0.0000"/>
    <line x1="40.0000" y1="-2.0000" x2="40.0000" y2="2.0000"/>
    <line x1="0.0000" y1="25.0000" x2="0.0000" y2="25.0000"/>
    <line x1="-2.0000" y1="25.0000" x2="2.0000" y2="25.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="25.0000"/>
    <line x1="40.0000" y1="-2.0000" x2="40.0000" y2="2.0000"/>
    <line x1="0.0000" y1="25.0000" x2="40.0000" y2="25.0000"/>
    <line x1="-2.0000" y1="25.0000" x2="2.0000" y2="25.0000"/>
    <circle cx="45.0000" cy="20.0000" r="5.0000"/>
    <circle cx="-8.0000" cy="5.0000" r="5.0000"/>
    <circle cx="20.0000" cy="12.5000" r="8.0000"/>
    <path d="M 15.0000 0.0000 A 15.0000 15.0000 0 0 1 0.0000 15.0000"/>
    </g>
    <g id="HATCH" stroke="black" stroke-width="0.1800" fill="none">
    <line x1="-0.0000" y1="5.0000" x2="10.0000" y2="5.0000"/>
    <line x1="-0.0000" y1="10.0000" x2="10.0000" y2="10.0000"/>
    </g>
    <g id="TEXT" stroke="black" stroke-width="0.2500" fill="none">
    <line x1="20.0000" y1="27.5000" x2="20.0000" y2="35.5000"/>
    <line x1="20.0000" y1="35.5000" x2="18.5000" y2="32.3000"/>
    <line x1="20.0000" y1="35.5000" x2="21.5000" y2="32.3000"/>
    <line x1="20.0000" y1="-2.5000" x2="20.0000" y2="5.5000"/>
    <line x1="20.0000" y1="5.5000" x2="18.5000" y2="2.3000"/>
    <line x1="20.0000" y1="5.5000" x2="21.5000" y2="2.3000"/>
    <text x="0.0000" y="-10.0000" font-family="Helvetica" font-size="4.0000" transform="matrix(1,0,0,-1,0,0) translate(0.0000,10.0000) rotate(-0.0000) translate(-0.0000,-10.0000)" fill="black" stroke="none">PART-001</text>
    <text x="20.0000" y="39.5000" font-family="Helvetica" font-size="5.0000" transform="matrix(1,0,0,-1,0,0) translate(20.0000,-39.5000) rotate(-0.0000) translate(-20.0000,39.5000)" fill="black" stroke="none">A</text>
    <text x="20.0000" y="9.5000" font-family="Helvetica" font-size="5.0000" transform="matrix(1,0,0,-1,0,0) translate(20.0000,-9.5000) rotate(-0.0000) translate(-20.0000,9.5000)" fill="black" stroke="none">A</text>
    <text x="45.0000" y="20.0000" font-family="Helvetica" font-size="4.5000" transform="matrix(1,0,0,-1,0,0) translate(45.0000,-20.0000) rotate(-0.0000) translate(-45.0000,20.0000)" fill="black" stroke="none">1</text>
    <text x="-8.0000" y="5.0000" font-family="Helvetica" font-size="4.5000" transform="matrix(1,0,0,-1,0,0) translate(-8.0000,-5.0000) rotate(-0.0000) translate(8.0000,5.0000)" fill="black" stroke="none">2</text>
    <text x="20.0000" y="-6.0000" font-family="Helvetica" font-size="3.5000" transform="matrix(1,0,0,-1,0,0) translate(20.0000,6.0000) rotate(-0.0000) translate(-20.0000,-6.0000)" fill="black" stroke="none">40.00</text>
    <text x="20.0000" y="-12.0000" font-family="Helvetica" font-size="3.5000" transform="matrix(1,0,0,-1,0,0) translate(20.0000,12.0000) rotate(-0.0000) translate(-20.0000,-12.0000)" fill="black" stroke="none">40.00 ±0.050</text>
    <text x="20.0000" y="-18.0000" font-family="Helvetica" font-size="3.5000" transform="matrix(1,0,0,-1,0,0) translate(20.0000,18.0000) rotate(-0.0000) translate(-20.0000,-18.0000)" fill="black" stroke="none">40.00</text>
    <text x="20.0000" y="-16.0000" font-family="Helvetica" font-size="1.9250" transform="matrix(1,0,0,-1,0,0) translate(20.0000,16.0000) rotate(-0.0000) translate(-20.0000,-16.0000)" fill="black" stroke="none">+0.100</text>
    <text x="20.0000" y="-20.0000" font-family="Helvetica" font-size="1.9250" transform="matrix(1,0,0,-1,0,0) translate(20.0000,20.0000) rotate(-0.0000) translate(-20.0000,-20.0000)" fill="black" stroke="none">-0.050</text>
    <text x="20.0000" y="-24.0000" font-family="Helvetica" font-size="3.5000" transform="matrix(1,0,0,-1,0,0) translate(20.0000,24.0000) rotate(-0.0000) translate(-20.0000,-24.0000)" fill="black" stroke="none">40.00</text>
    <text x="20.0000" y="-22.0000" font-family="Helvetica" font-size="1.9250" transform="matrix(1,0,0,-1,0,0) translate(20.0000,22.0000) rotate(-0.0000) translate(-20.0000,-22.0000)" fill="black" stroke="none">+0.100</text>
    <text x="20.0000" y="-26.0000" font-family="Helvetica" font-size="1.9250" transform="matrix(1,0,0,-1,0,0) translate(20.0000,26.0000) rotate(-0.0000) translate(-20.0000,-26.0000)" fill="black" stroke="none">0</text>
    <text x="20.0000" y="-30.0000" font-family="Helvetica" font-size="3.5000" transform="matrix(1,0,0,-1,0,0) translate(20.0000,30.0000) rotate(-0.0000) translate(-20.0000,-30.0000)" fill="black" stroke="none">40.00</text>
    <text x="20.0000" y="-28.0000" font-family="Helvetica" font-size="1.9250" transform="matrix(1,0,0,-1,0,0) translate(20.0000,28.0000) rotate(-0.0000) translate(-20.0000,-28.0000)" fill="black" stroke="none">0</text>
    <text x="20.0000" y="-32.0000" font-family="Helvetica" font-size="1.9250" transform="matrix(1,0,0,-1,0,0) translate(20.0000,32.0000) rotate(-0.0000) translate(-20.0000,-32.0000)" fill="black" stroke="none">-0.100</text>
    <text x="20.0000" y="-36.0000" font-family="Helvetica" font-size="3.5000" transform="matrix(1,0,0,-1,0,0) translate(20.0000,36.0000) rotate(-0.0000) translate(-20.0000,-36.0000)" fill="black" stroke="none">40.00 H7</text>
    <text x="20.0000" y="-42.0000" font-family="Helvetica" font-size="3.5000" transform="matrix(1,0,0,-1,0,0) translate(20.0000,42.0000) rotate(-0.0000) translate(-20.0000,-42.0000)" fill="black" stroke="none">40.00</text>
    <text x="20.0000" y="-40.0000" font-family="Helvetica" font-size="1.9250" transform="matrix(1,0,0,-1,0,0) translate(20.0000,40.0000) rotate(-0.0000) translate(-20.0000,-40.0000)" fill="black" stroke="none">20.050</text>
    <text x="20.0000" y="-44.0000" font-family="Helvetica" font-size="1.9250" transform="matrix(1,0,0,-1,0,0) translate(20.0000,44.0000) rotate(-0.0000) translate(-20.0000,-44.0000)" fill="black" stroke="none">19.950</text>
    <text x="35.5885" y="21.5000" font-family="Helvetica" font-size="3.5000" transform="matrix(1,0,0,-1,0,0) translate(35.5885,-21.5000) rotate(-0.0000) translate(-35.5885,21.5000)" fill="black" stroke="none">R8.00 ±0.020</text>
    <text x="25.0000" y="21.1603" font-family="Helvetica" font-size="3.5000" transform="matrix(1,0,0,-1,0,0) translate(25.0000,-21.1603) rotate(-0.0000) translate(-25.0000,21.1603)" fill="black" stroke="none">⌀10.00</text>
    <text x="12.7279" y="12.7279" font-family="Helvetica" font-size="3.5000" transform="matrix(1,0,0,-1,0,0) translate(12.7279,-12.7279) rotate(-0.0000) translate(-12.7279,12.7279)" fill="black" stroke="none">90.0°</text>
    <text x="14.1421" y="14.1421" font-family="Helvetica" font-size="1.9250" transform="matrix(1,0,0,-1,0,0) translate(14.1421,-14.1421) rotate(-0.0000) translate(-14.1421,14.1421)" fill="black" stroke="none">+0.500</text>
    <text x="11.3137" y="11.3137" font-family="Helvetica" font-size="1.9250" transform="matrix(1,0,0,-1,0,0) translate(11.3137,-11.3137) rotate(-0.0000) translate(-11.3137,11.3137)" fill="black" stroke="none">-0.500</text>
    <text x="40.0000" y="-5.0000" font-family="Helvetica" font-size="3.5000" transform="matrix(1,0,0,-1,0,0) translate(40.0000,5.0000) rotate(-90.0000) translate(-40.0000,-5.0000)" fill="black" stroke="none">40.00</text>
    <text x="-5.0000" y="25.0000" font-family="Helvetica" font-size="3.5000" transform="matrix(1,0,0,-1,0,0) translate(-5.0000,-25.0000) rotate(-0.0000) translate(5.0000,25.0000)" fill="black" stroke="none">25.00</text>
    <text x="40.0000" y="-5.0000" font-family="Helvetica" font-size="3.5000" transform="matrix(1,0,0,-1,0,0) translate(40.0000,5.0000) rotate(-90.0000) translate(-40.0000,-5.0000)" fill="black" stroke="none">40.00</text>
    <text x="-5.0000" y="25.0000" font-family="Helvetica" font-size="3.5000" transform="matrix(1,0,0,-1,0,0) translate(-5.0000,-25.0000) rotate(-0.0000) translate(5.0000,25.0000)" fill="black" stroke="none">25.00</text>
    </g>
    </g>
    </svg>

    """#
let golden795DXF = #"""
    0
    SECTION
    2
    HEADER
    9
    $ACADVER
    1
    AC1009
    9
    $INSUNITS
    70
    4
    0
    ENDSEC
    0
    SECTION
    2
    TABLES
    0
    TABLE
    2
    LTYPE
    70
    3
    0
    LTYPE
    2
    CONTINUOUS
    70
    0
    3
    Solid line
    72
    65
    73
    0
    40
    0.000000
    0
    LTYPE
    2
    DASHED
    70
    0
    3
    Dashed ____ ____ ____
    72
    65
    73
    2
    40
    7.500000
    49
    5.000000
    49
    -2.500000
    0
    LTYPE
    2
    CHAIN
    70
    0
    3
    Chain ____ _ ____ _
    72
    65
    73
    4
    40
    15.000000
    49
    10.000000
    49
    -2.500000
    49
    0.000000
    49
    -2.500000
    0
    ENDTAB
    0
    TABLE
    2
    LAYER
    70
    11
    0
    LAYER
    2
    0
    70
    0
    62
    7
    6
    CONTINUOUS
    0
    LAYER
    2
    VISIBLE
    70
    0
    62
    7
    6
    CONTINUOUS
    0
    LAYER
    2
    HIDDEN
    70
    0
    62
    8
    6
    DASHED
    0
    LAYER
    2
    OUTLINE
    70
    0
    62
    7
    6
    CONTINUOUS
    0
    LAYER
    2
    CENTER
    70
    0
    62
    1
    6
    CHAIN
    0
    LAYER
    2
    DIMENSION
    70
    0
    62
    5
    6
    CONTINUOUS
    0
    LAYER
    2
    TEXT
    70
    0
    62
    3
    6
    CONTINUOUS
    0
    LAYER
    2
    HATCH
    70
    0
    62
    9
    6
    CONTINUOUS
    0
    LAYER
    2
    SECTION
    70
    0
    62
    7
    6
    CONTINUOUS
    0
    LAYER
    2
    BORDER
    70
    0
    62
    7
    6
    CONTINUOUS
    0
    LAYER
    2
    TITLE
    70
    0
    62
    7
    6
    CONTINUOUS
    0
    ENDTAB
    0
    TABLE
    2
    STYLE
    70
    1
    0
    STYLE
    2
    STANDARD
    70
    0
    40
    0.000000
    41
    1.000000
    50
    0.000000
    71
    0
    42
    2.500000
    3
    txt
    4

    0
    ENDTAB
    0
    ENDSEC
    0
    SECTION
    2
    BLOCKS
    0
    ENDSEC
    0
    SECTION
    2
    ENTITIES
    0
    LINE
    8
    VISIBLE
    10
    -7.500000
    20
    -20.000000
    30
    0.000000
    11
    7.500000
    21
    -20.000000
    31
    0.000000
    0
    LINE
    8
    VISIBLE
    10
    -7.500000
    20
    20.000000
    30
    0.000000
    11
    7.500000
    21
    20.000000
    31
    0.000000
    0
    LINE
    8
    VISIBLE
    10
    -7.500000
    20
    -20.000000
    30
    0.000000
    11
    -7.500000
    21
    20.000000
    31
    0.000000
    0
    LINE
    8
    VISIBLE
    10
    7.500000
    20
    -20.000000
    30
    0.000000
    11
    7.500000
    21
    20.000000
    31
    0.000000
    0
    LINE
    8
    HIDDEN
    10
    -7.500000
    20
    -20.000000
    30
    0.000000
    11
    7.500000
    21
    -20.000000
    31
    0.000000
    0
    LINE
    8
    HIDDEN
    10
    -7.500000
    20
    20.000000
    30
    0.000000
    11
    7.500000
    21
    20.000000
    31
    0.000000
    0
    LINE
    8
    HIDDEN
    10
    -7.500000
    20
    -20.000000
    30
    0.000000
    11
    -7.500000
    21
    20.000000
    31
    0.000000
    0
    LINE
    8
    HIDDEN
    10
    7.500000
    20
    -20.000000
    30
    0.000000
    11
    7.500000
    21
    20.000000
    31
    0.000000
    0
    LINE
    8
    CENTER
    10
    -5.000000
    20
    12.500000
    30
    0.000000
    11
    45.000000
    21
    12.500000
    31
    0.000000
    0
    LINE
    8
    CENTER
    10
    17.000000
    20
    12.500000
    30
    0.000000
    11
    23.000000
    21
    12.500000
    31
    0.000000
    0
    LINE
    8
    CENTER
    10
    20.000000
    20
    9.500000
    30
    0.000000
    11
    20.000000
    21
    15.500000
    31
    0.000000
    0
    LINE
    8
    HATCH
    10
    -0.000000
    20
    5.000000
    30
    0.000000
    11
    10.000000
    21
    5.000000
    31
    0.000000
    0
    LINE
    8
    HATCH
    10
    -0.000000
    20
    10.000000
    30
    0.000000
    11
    10.000000
    21
    10.000000
    31
    0.000000
    0
    LINE
    8
    CENTER
    10
    20.000000
    20
    27.500000
    30
    0.000000
    11
    20.000000
    21
    21.500000
    31
    0.000000
    0
    LINE
    8
    CENTER
    10
    20.000000
    20
    3.500000
    30
    0.000000
    11
    20.000000
    21
    -2.500000
    31
    0.000000
    0
    LINE
    8
    CENTER
    10
    20.000000
    20
    21.500000
    30
    0.000000
    11
    20.000000
    21
    3.500000
    31
    0.000000
    0
    LINE
    8
    TEXT
    10
    20.000000
    20
    27.500000
    30
    0.000000
    11
    20.000000
    21
    35.500000
    31
    0.000000
    0
    LINE
    8
    TEXT
    10
    20.000000
    20
    35.500000
    30
    0.000000
    11
    18.500000
    21
    32.300000
    31
    0.000000
    0
    LINE
    8
    TEXT
    10
    20.000000
    20
    35.500000
    30
    0.000000
    11
    21.500000
    21
    32.300000
    31
    0.000000
    0
    LINE
    8
    TEXT
    10
    20.000000
    20
    -2.500000
    30
    0.000000
    11
    20.000000
    21
    5.500000
    31
    0.000000
    0
    LINE
    8
    TEXT
    10
    20.000000
    20
    5.500000
    30
    0.000000
    11
    18.500000
    21
    2.300000
    31
    0.000000
    0
    LINE
    8
    TEXT
    10
    20.000000
    20
    5.500000
    30
    0.000000
    11
    21.500000
    21
    2.300000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    41.464466
    20
    16.464466
    30
    0.000000
    11
    40.000000
    21
    15.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    0.000000
    30
    0.000000
    11
    0.000000
    21
    -8.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    40.000000
    20
    0.000000
    30
    0.000000
    11
    40.000000
    21
    -8.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    -8.000000
    30
    0.000000
    11
    40.000000
    21
    -8.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    0.000000
    30
    0.000000
    11
    0.000000
    21
    -14.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    40.000000
    20
    0.000000
    30
    0.000000
    11
    40.000000
    21
    -14.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    -14.000000
    30
    0.000000
    11
    40.000000
    21
    -14.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    0.000000
    30
    0.000000
    11
    0.000000
    21
    -20.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    40.000000
    20
    0.000000
    30
    0.000000
    11
    40.000000
    21
    -20.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    -20.000000
    30
    0.000000
    11
    40.000000
    21
    -20.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    0.000000
    30
    0.000000
    11
    0.000000
    21
    -26.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    40.000000
    20
    0.000000
    30
    0.000000
    11
    40.000000
    21
    -26.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    -26.000000
    30
    0.000000
    11
    40.000000
    21
    -26.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    0.000000
    30
    0.000000
    11
    0.000000
    21
    -32.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    40.000000
    20
    0.000000
    30
    0.000000
    11
    40.000000
    21
    -32.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    -32.000000
    30
    0.000000
    11
    40.000000
    21
    -32.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    0.000000
    30
    0.000000
    11
    0.000000
    21
    -38.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    40.000000
    20
    0.000000
    30
    0.000000
    11
    40.000000
    21
    -38.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    -38.000000
    30
    0.000000
    11
    40.000000
    21
    -38.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    0.000000
    30
    0.000000
    11
    0.000000
    21
    -44.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    40.000000
    20
    0.000000
    30
    0.000000
    11
    40.000000
    21
    -44.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    -44.000000
    30
    0.000000
    11
    40.000000
    21
    -44.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    26.928203
    20
    16.500000
    30
    0.000000
    11
    35.588457
    21
    21.500000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    17.500000
    20
    8.169873
    30
    0.000000
    11
    22.500000
    21
    16.830127
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    -3.000000
    20
    0.000000
    30
    0.000000
    11
    3.000000
    21
    0.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    -3.000000
    30
    0.000000
    11
    0.000000
    21
    3.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    40.000000
    20
    0.000000
    30
    0.000000
    11
    40.000000
    21
    0.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    40.000000
    20
    -2.000000
    30
    0.000000
    11
    40.000000
    21
    2.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    25.000000
    30
    0.000000
    11
    0.000000
    21
    25.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    -2.000000
    20
    25.000000
    30
    0.000000
    11
    2.000000
    21
    25.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    40.000000
    20
    0.000000
    30
    0.000000
    11
    40.000000
    21
    25.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    40.000000
    20
    -2.000000
    30
    0.000000
    11
    40.000000
    21
    2.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    0.000000
    20
    25.000000
    30
    0.000000
    11
    40.000000
    21
    25.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    -2.000000
    20
    25.000000
    30
    0.000000
    11
    2.000000
    21
    25.000000
    31
    0.000000
    0
    CIRCLE
    8
    DIMENSION
    10
    45.000000
    20
    20.000000
    30
    0.000000
    40
    5.000000
    0
    CIRCLE
    8
    DIMENSION
    10
    -8.000000
    20
    5.000000
    30
    0.000000
    40
    5.000000
    0
    CIRCLE
    8
    DIMENSION
    10
    20.000000
    20
    12.500000
    30
    0.000000
    40
    8.000000
    0
    ARC
    8
    DIMENSION
    10
    0.000000
    20
    0.000000
    30
    0.000000
    40
    15.000000
    50
    0.000000
    51
    90.000000
    0
    TEXT
    8
    TEXT
    10
    0.000000
    20
    -10.000000
    30
    0.000000
    40
    4.000000
    1
    PART-001
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    39.500000
    30
    0.000000
    40
    5.000000
    1
    A
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    9.500000
    30
    0.000000
    40
    5.000000
    1
    A
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    45.000000
    20
    20.000000
    30
    0.000000
    40
    4.500000
    1
    1
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    -8.000000
    20
    5.000000
    30
    0.000000
    40
    4.500000
    1
    2
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    -6.000000
    30
    0.000000
    40
    3.500000
    1
    40.00
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    -12.000000
    30
    0.000000
    40
    3.500000
    1
    40.00 ±0.050
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    -18.000000
    30
    0.000000
    40
    3.500000
    1
    40.00
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    -16.000000
    30
    0.000000
    40
    1.925000
    1
    +0.100
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    -20.000000
    30
    0.000000
    40
    1.925000
    1
    -0.050
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    -24.000000
    30
    0.000000
    40
    3.500000
    1
    40.00
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    -22.000000
    30
    0.000000
    40
    1.925000
    1
    +0.100
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    -26.000000
    30
    0.000000
    40
    1.925000
    1
    0
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    -30.000000
    30
    0.000000
    40
    3.500000
    1
    40.00
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    -28.000000
    30
    0.000000
    40
    1.925000
    1
    0
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    -32.000000
    30
    0.000000
    40
    1.925000
    1
    -0.100
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    -36.000000
    30
    0.000000
    40
    3.500000
    1
    40.00 H7
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    -42.000000
    30
    0.000000
    40
    3.500000
    1
    40.00
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    -40.000000
    30
    0.000000
    40
    1.925000
    1
    20.050
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    20.000000
    20
    -44.000000
    30
    0.000000
    40
    1.925000
    1
    19.950
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    35.588457
    20
    21.500000
    30
    0.000000
    40
    3.500000
    1
    R8.00 ±0.020
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    25.000000
    20
    21.160254
    30
    0.000000
    40
    3.500000
    1
    ⌀10.00
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    12.727922
    20
    12.727922
    30
    0.000000
    40
    3.500000
    1
    90.0°
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    14.142136
    20
    14.142136
    30
    0.000000
    40
    1.925000
    1
    +0.500
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    11.313708
    20
    11.313708
    30
    0.000000
    40
    1.925000
    1
    -0.500
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    40.000000
    20
    -5.000000
    30
    0.000000
    40
    3.500000
    1
    40.00
    50
    90.000000
    0
    TEXT
    8
    TEXT
    10
    -5.000000
    20
    25.000000
    30
    0.000000
    40
    3.500000
    1
    25.00
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    40.000000
    20
    -5.000000
    30
    0.000000
    40
    3.500000
    1
    40.00
    50
    90.000000
    0
    TEXT
    8
    TEXT
    10
    -5.000000
    20
    25.000000
    30
    0.000000
    40
    3.500000
    1
    25.00
    50
    0.000000
    0
    ENDSEC
    0
    EOF

    """#

let golden795PDFBase64 = """
    JVBERi0xLjQKJeLjz9MKMSAwIG9iago8PCAvVHlwZSAvQ2F0YWxvZyAvUGFnZXMgMiAwIFIgPj4KZW5kb2JqCjIgMCBvYmoKPDwg
    L1R5cGUgL1BhZ2VzIC9LaWRzIFszIDAgUl0gL0NvdW50IDEgPj4KZW5kb2JqCjMgMCBvYmoKPDwgL1R5cGUgL1BhZ2UgL1BhcmVu
    dCAyIDAgUiAvTWVkaWFCb3ggWzAgMCA4NDEuMDAwMCA1OTUuMDAwMF0gL0NvbnRlbnRzIDQgMCBSIC9SZXNvdXJjZXMgPDwgL0Zv
    bnQgPDwgL0YxIDUgMCBSIC9GMiA2IDAgUiA+PiA+PiA+PgplbmRvYmoKNCAwIG9iago8PCAvTGVuZ3RoIDUzMDUgPj4Kc3RyZWFt
    CnEKMi44MzQ2NDU2NjkzIDAgMCAyLjgzNDY0NTY2OTMgMCAwIGNtCjAgMCAwIFJHCjAuNTAwMCB3CltdIDAgZAotNy41MDAwIC0y
    MC4wMDAwIG0gNy41MDAwIC0yMC4wMDAwIGwgUwotNy41MDAwIDIwLjAwMDAgbSA3LjUwMDAgMjAuMDAwMCBsIFMKLTcuNTAwMCAt
    MjAuMDAwMCBtIC03LjUwMDAgMjAuMDAwMCBsIFMKNy41MDAwIC0yMC4wMDAwIG0gNy41MDAwIDIwLjAwMDAgbCBTCjAuMjUwMCB3
    ClszIDJdIDAgZAotNy41MDAwIC0yMC4wMDAwIG0gNy41MDAwIC0yMC4wMDAwIGwgUwotNy41MDAwIDIwLjAwMDAgbSA3LjUwMDAg
    MjAuMDAwMCBsIFMKLTcuNTAwMCAtMjAuMDAwMCBtIC03LjUwMDAgMjAuMDAwMCBsIFMKNy41MDAwIC0yMC4wMDAwIG0gNy41MDAw
    IDIwLjAwMDAgbCBTCjAuMjUwMCB3Cls4IDIgMiAyXSAwIGQKLTUuMDAwMCAxMi41MDAwIG0gNDUuMDAwMCAxMi41MDAwIGwgUwox
    Ny4wMDAwIDEyLjUwMDAgbSAyMy4wMDAwIDEyLjUwMDAgbCBTCjIwLjAwMDAgOS41MDAwIG0gMjAuMDAwMCAxNS41MDAwIGwgUwoy
    MC4wMDAwIDI3LjUwMDAgbSAyMC4wMDAwIDIxLjUwMDAgbCBTCjIwLjAwMDAgMy41MDAwIG0gMjAuMDAwMCAtMi41MDAwIGwgUwoy
    MC4wMDAwIDIxLjUwMDAgbSAyMC4wMDAwIDMuNTAwMCBsIFMKMC4yNTAwIHcKW10gMCBkCjQxLjQ2NDUgMTYuNDY0NSBtIDQwLjAw
    MDAgMTUuMDAwMCBsIFMKMC4wMDAwIDAuMDAwMCBtIDAuMDAwMCAtOC4wMDAwIGwgUwo0MC4wMDAwIDAuMDAwMCBtIDQwLjAwMDAg
    LTguMDAwMCBsIFMKMC4wMDAwIC04LjAwMDAgbSA0MC4wMDAwIC04LjAwMDAgbCBTCjAuMDAwMCAwLjAwMDAgbSAwLjAwMDAgLTE0
    LjAwMDAgbCBTCjQwLjAwMDAgMC4wMDAwIG0gNDAuMDAwMCAtMTQuMDAwMCBsIFMKMC4wMDAwIC0xNC4wMDAwIG0gNDAuMDAwMCAt
    MTQuMDAwMCBsIFMKMC4wMDAwIDAuMDAwMCBtIDAuMDAwMCAtMjAuMDAwMCBsIFMKNDAuMDAwMCAwLjAwMDAgbSA0MC4wMDAwIC0y
    MC4wMDAwIGwgUwowLjAwMDAgLTIwLjAwMDAgbSA0MC4wMDAwIC0yMC4wMDAwIGwgUwowLjAwMDAgMC4wMDAwIG0gMC4wMDAwIC0y
    Ni4wMDAwIGwgUwo0MC4wMDAwIDAuMDAwMCBtIDQwLjAwMDAgLTI2LjAwMDAgbCBTCjAuMDAwMCAtMjYuMDAwMCBtIDQwLjAwMDAg
    LTI2LjAwMDAgbCBTCjAuMDAwMCAwLjAwMDAgbSAwLjAwMDAgLTMyLjAwMDAgbCBTCjQwLjAwMDAgMC4wMDAwIG0gNDAuMDAwMCAt
    MzIuMDAwMCBsIFMKMC4wMDAwIC0zMi4wMDAwIG0gNDAuMDAwMCAtMzIuMDAwMCBsIFMKMC4wMDAwIDAuMDAwMCBtIDAuMDAwMCAt
    MzguMDAwMCBsIFMKNDAuMDAwMCAwLjAwMDAgbSA0MC4wMDAwIC0zOC4wMDAwIGwgUwowLjAwMDAgLTM4LjAwMDAgbSA0MC4wMDAw
    IC0zOC4wMDAwIGwgUwowLjAwMDAgMC4wMDAwIG0gMC4wMDAwIC00NC4wMDAwIGwgUwo0MC4wMDAwIDAuMDAwMCBtIDQwLjAwMDAg
    LTQ0LjAwMDAgbCBTCjAuMDAwMCAtNDQuMDAwMCBtIDQwLjAwMDAgLTQ0LjAwMDAgbCBTCjI2LjkyODIgMTYuNTAwMCBtIDM1LjU4
    ODUgMjEuNTAwMCBsIFMKMTcuNTAwMCA4LjE2OTkgbSAyMi41MDAwIDE2LjgzMDEgbCBTCi0zLjAwMDAgMC4wMDAwIG0gMy4wMDAw
    IDAuMDAwMCBsIFMKMC4wMDAwIC0zLjAwMDAgbSAwLjAwMDAgMy4wMDAwIGwgUwo0MC4wMDAwIDAuMDAwMCBtIDQwLjAwMDAgMC4w
    MDAwIGwgUwo0MC4wMDAwIC0yLjAwMDAgbSA0MC4wMDAwIDIuMDAwMCBsIFMKMC4wMDAwIDI1LjAwMDAgbSAwLjAwMDAgMjUuMDAw
    MCBsIFMKLTIuMDAwMCAyNS4wMDAwIG0gMi4wMDAwIDI1LjAwMDAgbCBTCjQwLjAwMDAgMC4wMDAwIG0gNDAuMDAwMCAyNS4wMDAw
    IGwgUwo0MC4wMDAwIC0yLjAwMDAgbSA0MC4wMDAwIDIuMDAwMCBsIFMKMC4wMDAwIDI1LjAwMDAgbSA0MC4wMDAwIDI1LjAwMDAg
    bCBTCi0yLjAwMDAgMjUuMDAwMCBtIDIuMDAwMCAyNS4wMDAwIGwgUwo1MC4wMDAwIDIwLjAwMDAgbQo1MC4wMDAwIDIyLjc2MTQg
    NDcuNzYxNCAyNS4wMDAwIDQ1LjAwMDAgMjUuMDAwMCBjCjQyLjIzODYgMjUuMDAwMCA0MC4wMDAwIDIyLjc2MTQgNDAuMDAwMCAy
    MC4wMDAwIGMKNDAuMDAwMCAxNy4yMzg2IDQyLjIzODYgMTUuMDAwMCA0NS4wMDAwIDE1LjAwMDAgYwo0Ny43NjE0IDE1LjAwMDAg
    NTAuMDAwMCAxNy4yMzg2IDUwLjAwMDAgMjAuMDAwMCBjCmggUwotMy4wMDAwIDUuMDAwMCBtCi0zLjAwMDAgNy43NjE0IC01LjIz
    ODYgMTAuMDAwMCAtOC4wMDAwIDEwLjAwMDAgYwotMTAuNzYxNCAxMC4wMDAwIC0xMy4wMDAwIDcuNzYxNCAtMTMuMDAwMCA1LjAw
    MDAgYwotMTMuMDAwMCAyLjIzODYgLTEwLjc2MTQgMC4wMDAwIC04LjAwMDAgMC4wMDAwIGMKLTUuMjM4NiAwLjAwMDAgLTMuMDAw
    MCAyLjIzODYgLTMuMDAwMCA1LjAwMDAgYwpoIFMKMjguMDAwMCAxMi41MDAwIG0KMjguMDAwMCAxNi45MTgzIDI0LjQxODMgMjAu
    NTAwMCAyMC4wMDAwIDIwLjUwMDAgYwoxNS41ODE3IDIwLjUwMDAgMTIuMDAwMCAxNi45MTgzIDEyLjAwMDAgMTIuNTAwMCBjCjEy
    LjAwMDAgOC4wODE3IDE1LjU4MTcgNC41MDAwIDIwLjAwMDAgNC41MDAwIGMKMjQuNDE4MyA0LjUwMDAgMjguMDAwMCA4LjA4MTcg
    MjguMDAwMCAxMi41MDAwIGMKaCBTCjE1LjAwMDAgMC4wMDAwIG0KMTUuMDAwMCA4LjI4NDMgOC4yODQzIDE1LjAwMDAgMC4wMDAw
    IDE1LjAwMDAgYwpTCjAuMTgwMCB3CltdIDAgZAotMC4wMDAwIDUuMDAwMCBtIDEwLjAwMDAgNS4wMDAwIGwgUwotMC4wMDAwIDEw
    LjAwMDAgbSAxMC4wMDAwIDEwLjAwMDAgbCBTCjAuMjUwMCB3CltdIDAgZAoyMC4wMDAwIDI3LjUwMDAgbSAyMC4wMDAwIDM1LjUw
    MDAgbCBTCjIwLjAwMDAgMzUuNTAwMCBtIDE4LjUwMDAgMzIuMzAwMCBsIFMKMjAuMDAwMCAzNS41MDAwIG0gMjEuNTAwMCAzMi4z
    MDAwIGwgUwoyMC4wMDAwIC0yLjUwMDAgbSAyMC4wMDAwIDUuNTAwMCBsIFMKMjAuMDAwMCA1LjUwMDAgbSAxOC41MDAwIDIuMzAw
    MCBsIFMKMjAuMDAwMCA1LjUwMDAgbSAyMS41MDAwIDIuMzAwMCBsIFMKQlQKL0YxIDQuMDAwMCBUZgoxLjAwMDAgMC4wMDAwIC0w
    LjAwMDAgMS4wMDAwIDAuMDAwMCAtMTAuMDAwMCBUbQooUEFSVC0wMDEpIFRqCkVUCkJUCi9GMSA1LjAwMDAgVGYKMS4wMDAwIDAu
    MDAwMCAtMC4wMDAwIDEuMDAwMCAyMC4wMDAwIDM5LjUwMDAgVG0KKEEpIFRqCkVUCkJUCi9GMSA1LjAwMDAgVGYKMS4wMDAwIDAu
    MDAwMCAtMC4wMDAwIDEuMDAwMCAyMC4wMDAwIDkuNTAwMCBUbQooQSkgVGoKRVQKQlQKL0YxIDQuNTAwMCBUZgoxLjAwMDAgMC4w
    MDAwIC0wLjAwMDAgMS4wMDAwIDQ1LjAwMDAgMjAuMDAwMCBUbQooMSkgVGoKRVQKQlQKL0YxIDQuNTAwMCBUZgoxLjAwMDAgMC4w
    MDAwIC0wLjAwMDAgMS4wMDAwIC04LjAwMDAgNS4wMDAwIFRtCigyKSBUagpFVApCVAovRjEgMy41MDAwIFRmCjEuMDAwMCAwLjAw
    MDAgLTAuMDAwMCAxLjAwMDAgMjAuMDAwMCAtNi4wMDAwIFRtCig0MC4wMCkgVGoKRVQKQlQKL0YxIDMuNTAwMCBUZgoxLjAwMDAg
    MC4wMDAwIC0wLjAwMDAgMS4wMDAwIDIwLjAwMDAgLTEyLjAwMDAgVG0KKDQwLjAwIFwyNjEwLjA1MCkgVGoKRVQKQlQKL0YxIDMu
    NTAwMCBUZgoxLjAwMDAgMC4wMDAwIC0wLjAwMDAgMS4wMDAwIDIwLjAwMDAgLTE4LjAwMDAgVG0KKDQwLjAwKSBUagpFVApCVAov
    RjEgMS45MjUwIFRmCjEuMDAwMCAwLjAwMDAgLTAuMDAwMCAxLjAwMDAgMjAuMDAwMCAtMTYuMDAwMCBUbQooKzAuMTAwKSBUagpF
    VApCVAovRjEgMS45MjUwIFRmCjEuMDAwMCAwLjAwMDAgLTAuMDAwMCAxLjAwMDAgMjAuMDAwMCAtMjAuMDAwMCBUbQooLTAuMDUw
    KSBUagpFVApCVAovRjEgMy41MDAwIFRmCjEuMDAwMCAwLjAwMDAgLTAuMDAwMCAxLjAwMDAgMjAuMDAwMCAtMjQuMDAwMCBUbQoo
    NDAuMDApIFRqCkVUCkJUCi9GMSAxLjkyNTAgVGYKMS4wMDAwIDAuMDAwMCAtMC4wMDAwIDEuMDAwMCAyMC4wMDAwIC0yMi4wMDAw
    IFRtCigrMC4xMDApIFRqCkVUCkJUCi9GMSAxLjkyNTAgVGYKMS4wMDAwIDAuMDAwMCAtMC4wMDAwIDEuMDAwMCAyMC4wMDAwIC0y
    Ni4wMDAwIFRtCigwKSBUagpFVApCVAovRjEgMy41MDAwIFRmCjEuMDAwMCAwLjAwMDAgLTAuMDAwMCAxLjAwMDAgMjAuMDAwMCAt
    MzAuMDAwMCBUbQooNDAuMDApIFRqCkVUCkJUCi9GMSAxLjkyNTAgVGYKMS4wMDAwIDAuMDAwMCAtMC4wMDAwIDEuMDAwMCAyMC4w
    MDAwIC0yOC4wMDAwIFRtCigwKSBUagpFVApCVAovRjEgMS45MjUwIFRmCjEuMDAwMCAwLjAwMDAgLTAuMDAwMCAxLjAwMDAgMjAu
    MDAwMCAtMzIuMDAwMCBUbQooLTAuMTAwKSBUagpFVApCVAovRjEgMy41MDAwIFRmCjEuMDAwMCAwLjAwMDAgLTAuMDAwMCAxLjAw
    MDAgMjAuMDAwMCAtMzYuMDAwMCBUbQooNDAuMDAgSDcpIFRqCkVUCkJUCi9GMSAzLjUwMDAgVGYKMS4wMDAwIDAuMDAwMCAtMC4w
    MDAwIDEuMDAwMCAyMC4wMDAwIC00Mi4wMDAwIFRtCig0MC4wMCkgVGoKRVQKQlQKL0YxIDEuOTI1MCBUZgoxLjAwMDAgMC4wMDAw
    IC0wLjAwMDAgMS4wMDAwIDIwLjAwMDAgLTQwLjAwMDAgVG0KKDIwLjA1MCkgVGoKRVQKQlQKL0YxIDEuOTI1MCBUZgoxLjAwMDAg
    MC4wMDAwIC0wLjAwMDAgMS4wMDAwIDIwLjAwMDAgLTQ0LjAwMDAgVG0KKDE5Ljk1MCkgVGoKRVQKQlQKL0YxIDMuNTAwMCBUZgox
    LjAwMDAgMC4wMDAwIC0wLjAwMDAgMS4wMDAwIDM1LjU4ODUgMjEuNTAwMCBUbQooUjguMDAgXDI2MTAuMDIwKSBUagpFVApCVAov
    RjIgMy41MDAwIFRmCjEuMDAwMCAwLjAwMDAgLTAuMDAwMCAxLjAwMDAgMjUuMDAwMCAyMS4xNjAzIFRtCihBKSBUagovRjEgMy41
    MDAwIFRmCigxMC4wMCkgVGoKRVQKQlQKL0YxIDMuNTAwMCBUZgoxLjAwMDAgMC4wMDAwIC0wLjAwMDAgMS4wMDAwIDEyLjcyNzkg
    MTIuNzI3OSBUbQooOTAuMFwyNjApIFRqCkVUCkJUCi9GMSAxLjkyNTAgVGYKMS4wMDAwIDAuMDAwMCAtMC4wMDAwIDEuMDAwMCAx
    NC4xNDIxIDE0LjE0MjEgVG0KKCswLjUwMCkgVGoKRVQKQlQKL0YxIDEuOTI1MCBUZgoxLjAwMDAgMC4wMDAwIC0wLjAwMDAgMS4w
    MDAwIDExLjMxMzcgMTEuMzEzNyBUbQooLTAuNTAwKSBUagpFVApCVAovRjEgMy41MDAwIFRmCjAuMDAwMCAxLjAwMDAgLTEuMDAw
    MCAwLjAwMDAgNDAuMDAwMCAtNS4wMDAwIFRtCig0MC4wMCkgVGoKRVQKQlQKL0YxIDMuNTAwMCBUZgoxLjAwMDAgMC4wMDAwIC0w
    LjAwMDAgMS4wMDAwIC01LjAwMDAgMjUuMDAwMCBUbQooMjUuMDApIFRqCkVUCkJUCi9GMSAzLjUwMDAgVGYKMC4wMDAwIDEuMDAw
    MCAtMS4wMDAwIDAuMDAwMCA0MC4wMDAwIC01LjAwMDAgVG0KKDQwLjAwKSBUagpFVApCVAovRjEgMy41MDAwIFRmCjEuMDAwMCAw
    LjAwMDAgLTAuMDAwMCAxLjAwMDAgLTUuMDAwMCAyNS4wMDAwIFRtCigyNS4wMCkgVGoKRVQKUQoKZW5kc3RyZWFtCmVuZG9iago1
    IDAgb2JqCjw8IC9UeXBlIC9Gb250IC9TdWJ0eXBlIC9UeXBlMSAvQmFzZUZvbnQgL0hlbHZldGljYSAvRW5jb2RpbmcgL1dpbkFu
    c2lFbmNvZGluZyA+PgplbmRvYmoKNiAwIG9iago8PCAvVHlwZSAvRm9udCAvU3VidHlwZSAvVHlwZTMgL0ZvbnRCQm94IFswIC0y
    MDAgMTAwMCA4MDBdIC9Gb250TWF0cml4IFswLjAwMSAwIDAgMC4wMDEgMCAwXSAvQ2hhclByb2NzIDw8IC9nMCA4IDAgUiAvZzEg
    OSAwIFIgL2cyIDEwIDAgUiAvZzMgMTEgMCBSIC9nNCAxMiAwIFIgL2c1IDEzIDAgUiAvZzYgMTQgMCBSIC9nNyAxNSAwIFIgL2c4
    IDE2IDAgUiAvZzkgMTcgMCBSIC9nMTAgMTggMCBSIC9nMTEgMTkgMCBSID4+IC9FbmNvZGluZyA8PCAvVHlwZSAvRW5jb2Rpbmcg
    L0RpZmZlcmVuY2VzIFs2NSAvZzAgL2cxIC9nMiAvZzMgL2c0IC9nNSAvZzYgL2c3IC9nOCAvZzkgL2cxMCAvZzExXSA+PiAvRmly
    c3RDaGFyIDY1IC9MYXN0Q2hhciA3NiAvV2lkdGhzIFs3ODAgODQwIDg0MCA4MDAgODAwIDgwMCA4NDAgODQwIDg0MCA3NjAgODQw
    IDg0MF0gL1Jlc291cmNlcyA8PCA+PiAvVG9Vbmljb2RlIDcgMCBSID4+CmVuZG9iago3IDAgb2JqCjw8IC9MZW5ndGggNDY0ID4+
    CnN0cmVhbQovQ0lESW5pdCAvUHJvY1NldCBmaW5kcmVzb3VyY2UgYmVnaW4KMTIgZGljdCBiZWdpbgpiZWdpbmNtYXAKL0NJRFN5
    c3RlbUluZm8gPDwgL1JlZ2lzdHJ5IChBZG9iZSkgL09yZGVyaW5nIChVQ1MpIC9TdXBwbGVtZW50IDAgPj4gZGVmCi9DTWFwTmFt
    ZSAvQWRvYmUtSWRlbnRpdHktVUNTIGRlZgovQ01hcFR5cGUgMiBkZWYKMSBiZWdpbmNvZGVzcGFjZXJhbmdlCjwwMD4gPEZGPgpl
    bmRjb2Rlc3BhY2VyYW5nZQoxMiBiZWdpbmJmY2hhcgo8NDE+IDwyMzAwPgo8NDI+IDwyMzEyPgo8NDM+IDwyMzEzPgo8NDQ+IDwy
    MkE1Pgo8NDU+IDwyMjI1Pgo8NDY+IDwyMjIwPgo8NDc+IDwyMzE2Pgo8NDg+IDwyMjk5Pgo8NDk+IDwyNUNFPgo8NEE+IDwyMTk3
    Pgo8NEI+IDwyNEMyPgo8NEM+IDwyNEMxPgplbmRiZmNoYXIKZW5kY21hcApDTWFwTmFtZSBjdXJyZW50ZGljdCAvQ01hcCBkZWZp
    bmVyZXNvdXJjZSBwb3AKZW5kCmVuZAplbmRzdHJlYW0KZW5kb2JqCjggMCBvYmoKPDwgL0xlbmd0aCAzMTEgPj4Kc3RyZWFtCjc4
    MCAwIDAgLTIwMCAxMDAwIDgwMCBkMQo2MCB3CjEgSgoxIGoKW10gMCBkCjY4MC4wMDAwIDM1MC4wMDAwIG0KNjgwLjAwMDAgNTEw
    LjE2MjYgNTUwLjE2MjYgNjQwLjAwMDAgMzkwLjAwMDAgNjQwLjAwMDAgYwoyMjkuODM3NCA2NDAuMDAwMCAxMDAuMDAwMCA1MTAu
    MTYyNiAxMDAuMDAwMCAzNTAuMDAwMCBjCjEwMC4wMDAwIDE4OS44Mzc0IDIyOS44Mzc0IDYwLjAwMDAgMzkwLjAwMDAgNjAuMDAw
    MCBjCjU1MC4xNjI2IDYwLjAwMDAgNjgwLjAwMDAgMTg5LjgzNzQgNjgwLjAwMDAgMzUwLjAwMDAgYwpoIFMKNjAgLTIwIG0KNzIw
    IDcyMCBsClMKCmVuZHN0cmVhbQplbmRvYmoKOSAwIG9iago8PCAvTGVuZ3RoIDE3NyA+PgpzdHJlYW0KODQwIDAgMCAtMjAwIDEw
    MDAgODAwIGQxCjYwIHcKMSBKCjEgagpbXSAwIGQKNzYwLjAwMDAgMTUwLjAwMDAgbQo3NjAuMDAwMCAzMzcuNzc2OCA2MDcuNzc2
    OCA0OTAuMDAwMCA0MjAuMDAwMCA0OTAuMDAwMCBjCjIzMi4yMjMyIDQ5MC4wMDAwIDgwLjAwMDAgMzM3Ljc3NjggODAuMDAwMCAx
    NTAuMDAwMCBjClMKCmVuZHN0cmVhbQplbmRvYmoKMTAgMCBvYmoKPDwgL0xlbmd0aCAxOTggPj4Kc3RyZWFtCjg0MCAwIDAgLTIw
    MCAxMDAwIDgwMCBkMQo2MCB3CjEgSgoxIGoKW10gMCBkCjc2MC4wMDAwIDE1MC4wMDAwIG0KNzYwLjAwMDAgMzM3Ljc3NjggNjA3
    Ljc3NjggNDkwLjAwMDAgNDIwLjAwMDAgNDkwLjAwMDAgYwoyMzIuMjIzMiA0OTAuMDAwMCA4MC4wMDAwIDMzNy43NzY4IDgwLjAw
    MDAgMTUwLjAwMDAgYwpTCjgwIDE1MCBtCjc2MCAxNTAgbApTCgplbmRzdHJlYW0KZW5kb2JqCjExIDAgb2JqCjw8IC9MZW5ndGgg
    ODUgPj4Kc3RyZWFtCjgwMCAwIDAgLTIwMCAxMDAwIDgwMCBkMQo2MCB3CjEgSgoxIGoKW10gMCBkCjgwIDQwIG0KNzIwIDQwIGwK
    Uwo0MDAgNDAgbQo0MDAgNjgwIGwKUwoKZW5kc3RyZWFtCmVuZG9iagoxMiAwIG9iago8PCAvTGVuZ3RoIDg3ID4+CnN0cmVhbQo4
    MDAgMCAwIC0yMDAgMTAwMCA4MDAgZDEKNjAgdwoxIEoKMSBqCltdIDAgZAoxNTAgMjAgbQo0MDAgNzAwIGwKUwo0MDAgMjAgbQo2
    NTAgNzAwIGwKUwoKZW5kc3RyZWFtCmVuZG9iagoxMyAwIG9iago8PCAvTGVuZ3RoIDc0ID4+CnN0cmVhbQo4MDAgMCAwIC0yMDAg
    MTAwMCA4MDAgZDEKNjAgdwoxIEoKMSBqCltdIDAgZAo3MjAgNjAgbQo4MCA2MCBsCjYwMCA2MDAgbApTCgplbmRzdHJlYW0KZW5k
    b2JqCjE0IDAgb2JqCjw8IC9MZW5ndGggMzM2ID4+CnN0cmVhbQo4NDAgMCAwIC0yMDAgMTAwMCA4MDAgZDEKNjAgdwoxIEoKMSBq
    CltdIDAgZAo2NDAuMDAwMCAzNTAuMDAwMCBtCjY0MC4wMDAwIDQ3MS41MDI2IDU0MS41MDI2IDU3MC4wMDAwIDQyMC4wMDAwIDU3
    MC4wMDAwIGMKMjk4LjQ5NzQgNTcwLjAwMDAgMjAwLjAwMDAgNDcxLjUwMjYgMjAwLjAwMDAgMzUwLjAwMDAgYwoyMDAuMDAwMCAy
    MjguNDk3NCAyOTguNDk3NCAxMzAuMDAwMCA0MjAuMDAwMCAxMzAuMDAwMCBjCjU0MS41MDI2IDEzMC4wMDAwIDY0MC4wMDAwIDIy
    OC40OTc0IDY0MC4wMDAwIDM1MC4wMDAwIGMKaCBTCjQwIDM1MCBtCjgwMCAzNTAgbApTCjQyMCAtMzAgbQo0MjAgNzMwIGwKUwoK
    ZW5kc3RyZWFtCmVuZG9iagoxNSAwIG9iago8PCAvTGVuZ3RoIDUzNSA+PgpzdHJlYW0KODQwIDAgMCAtMjAwIDEwMDAgODAwIGQx
    CjYwIHcKMSBKCjEgagpbXSAwIGQKNzYwLjAwMDAgMzUwLjAwMDAgbQo3NjAuMDAwMCA1MzcuNzc2OCA2MDcuNzc2OCA2OTAuMDAw
    MCA0MjAuMDAwMCA2OTAuMDAwMCBjCjIzMi4yMjMyIDY5MC4wMDAwIDgwLjAwMDAgNTM3Ljc3NjggODAuMDAwMCAzNTAuMDAwMCBj
    CjgwLjAwMDAgMTYyLjIyMzIgMjMyLjIyMzIgMTAuMDAwMCA0MjAuMDAwMCAxMC4wMDAwIGMKNjA3Ljc3NjggMTAuMDAwMCA3NjAu
    MDAwMCAxNjIuMjIzMiA3NjAuMDAwMCAzNTAuMDAwMCBjCmggUwo0NTAuMDAwMCAzNTAuMDAwMCBtCjQ1MC4wMDAwIDM2Ni41Njg1
    IDQzNi41Njg1IDM4MC4wMDAwIDQyMC4wMDAwIDM4MC4wMDAwIGMKNDAzLjQzMTUgMzgwLjAwMDAgMzkwLjAwMDAgMzY2LjU2ODUg
    MzkwLjAwMDAgMzUwLjAwMDAgYwozOTAuMDAwMCAzMzMuNDMxNSA0MDMuNDMxNSAzMjAuMDAwMCA0MjAuMDAwMCAzMjAuMDAwMCBj
    CjQzNi41Njg1IDMyMC4wMDAwIDQ1MC4wMDAwIDMzMy40MzE1IDQ1MC4wMDAwIDM1MC4wMDAwIGMKaCBTCgplbmRzdHJlYW0KZW5k
    b2JqCjE2IDAgb2JqCjw8IC9MZW5ndGggNTM1ID4+CnN0cmVhbQo4NDAgMCAwIC0yMDAgMTAwMCA4MDAgZDEKNjAgdwoxIEoKMSBq
    CltdIDAgZAo3NjAuMDAwMCAzNTAuMDAwMCBtCjc2MC4wMDAwIDUzNy43NzY4IDYwNy43NzY4IDY5MC4wMDAwIDQyMC4wMDAwIDY5
    MC4wMDAwIGMKMjMyLjIyMzIgNjkwLjAwMDAgODAuMDAwMCA1MzcuNzc2OCA4MC4wMDAwIDM1MC4wMDAwIGMKODAuMDAwMCAxNjIu
    MjIzMiAyMzIuMjIzMiAxMC4wMDAwIDQyMC4wMDAwIDEwLjAwMDAgYwo2MDcuNzc2OCAxMC4wMDAwIDc2MC4wMDAwIDE2Mi4yMjMy
    IDc2MC4wMDAwIDM1MC4wMDAwIGMKaCBTCjU5MC4wMDAwIDM1MC4wMDAwIG0KNTkwLjAwMDAgNDQzLjg4ODQgNTEzLjg4ODQgNTIw
    LjAwMDAgNDIwLjAwMDAgNTIwLjAwMDAgYwozMjYuMTExNiA1MjAuMDAwMCAyNTAuMDAwMCA0NDMuODg4NCAyNTAuMDAwMCAzNTAu
    MDAwMCBjCjI1MC4wMDAwIDI1Ni4xMTE2IDMyNi4xMTE2IDE4MC4wMDAwIDQyMC4wMDAwIDE4MC4wMDAwIGMKNTEzLjg4ODQgMTgw
    LjAwMDAgNTkwLjAwMDAgMjU2LjExMTYgNTkwLjAwMDAgMzUwLjAwMDAgYwpoIFMKCmVuZHN0cmVhbQplbmRvYmoKMTcgMCBvYmoK
    PDwgL0xlbmd0aCA5NyA+PgpzdHJlYW0KNzYwIDAgMCAtMjAwIDEwMDAgODAwIGQxCjYwIHcKMSBKCjEgagpbXSAwIGQKODAgNjAg
    bQo2NDAgNjIwIGwKUwozOTAgNTYwIG0KNjQwIDYyMCBsCjU4MCAzNzAgbApTCgplbmRzdHJlYW0KZW5kb2JqCjE4IDAgb2JqCjw8
    IC9MZW5ndGggMzM5ID4+CnN0cmVhbQo4NDAgMCAwIC0yMDAgMTAwMCA4MDAgZDEKNjAgdwoxIEoKMSBqCltdIDAgZAo3NjAuMDAw
    MCAzNTAuMDAwMCBtCjc2MC4wMDAwIDUzNy43NzY4IDYwNy43NzY4IDY5MC4wMDAwIDQyMC4wMDAwIDY5MC4wMDAwIGMKMjMyLjIy
    MzIgNjkwLjAwMDAgODAuMDAwMCA1MzcuNzc2OCA4MC4wMDAwIDM1MC4wMDAwIGMKODAuMDAwMCAxNjIuMjIzMiAyMzIuMjIzMiAx
    MC4wMDAwIDQyMC4wMDAwIDEwLjAwMDAgYwo2MDcuNzc2OCAxMC4wMDAwIDc2MC4wMDAwIDE2Mi4yMjMyIDc2MC4wMDAwIDM1MC4w
    MDAwIGMKaCBTCjI3MCAxOTAgbQoyNzAgNTEwIGwKNDIwIDMxMCBsCjU3MCA1MTAgbAo1NzAgMTkwIGwKUwoKZW5kc3RyZWFtCmVu
    ZG9iagoxOSAwIG9iago8PCAvTGVuZ3RoIDMxOSA+PgpzdHJlYW0KODQwIDAgMCAtMjAwIDEwMDAgODAwIGQxCjYwIHcKMSBKCjEg
    agpbXSAwIGQKNzYwLjAwMDAgMzUwLjAwMDAgbQo3NjAuMDAwMCA1MzcuNzc2OCA2MDcuNzc2OCA2OTAuMDAwMCA0MjAuMDAwMCA2
    OTAuMDAwMCBjCjIzMi4yMjMyIDY5MC4wMDAwIDgwLjAwMDAgNTM3Ljc3NjggODAuMDAwMCAzNTAuMDAwMCBjCjgwLjAwMDAgMTYy
    LjIyMzIgMjMyLjIyMzIgMTAuMDAwMCA0MjAuMDAwMCAxMC4wMDAwIGMKNjA3Ljc3NjggMTAuMDAwMCA3NjAuMDAwMCAxNjIuMjIz
    MiA3NjAuMDAwMCAzNTAuMDAwMCBjCmggUwozMjAgNTEwIG0KMzIwIDE5MCBsCjU0MCAxOTAgbApTCgplbmRzdHJlYW0KZW5kb2Jq
    CnhyZWYKMCAyMAowMDAwMDAwMDAwIDY1NTM1IGYgCjAwMDAwMDAwMTUgMDAwMDAgbiAKMDAwMDAwMDA2NCAwMDAwMCBuIAowMDAw
    MDAwMTIxIDAwMDAwIG4gCjAwMDAwMDAyNjcgMDAwMDAgbiAKMDAwMDAwNTYyNCAwMDAwMCBuIAowMDAwMDA1NzIxIDAwMDAwIG4g
    CjAwMDAwMDYyMDAgMDAwMDAgbiAKMDAwMDAwNjcxNSAwMDAwMCBuIAowMDAwMDA3MDc3IDAwMDAwIG4gCjAwMDAwMDczMDUgMDAw
    MDAgbiAKMDAwMDAwNzU1NSAwMDAwMCBuIAowMDAwMDA3NjkxIDAwMDAwIG4gCjAwMDAwMDc4MjkgMDAwMDAgbiAKMDAwMDAwNzk1
    NCAwMDAwMCBuIAowMDAwMDA4MzQyIDAwMDAwIG4gCjAwMDAwMDg5MjkgMDAwMDAgbiAKMDAwMDAwOTUxNiAwMDAwMCBuIAowMDAw
    MDA5NjY0IDAwMDAwIG4gCjAwMDAwMTAwNTUgMDAwMDAgbiAKdHJhaWxlcgo8PCAvU2l6ZSAyMCAvUm9vdCAxIDAgUiA+PgpzdGFy
    dHhyZWYKMTA0MjYKJSVFT0YK
    """
