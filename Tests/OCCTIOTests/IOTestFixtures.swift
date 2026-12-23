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

// `golden795DXF` was taken again from the writer for #3663: four dimension texts went from UTF-8
// to R12's `%%p`, `%%c` and `%%d`, and nothing else in it changed.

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
    <svg xmlns="http://www.w3.org/2000/svg" version="1.1" viewBox="-20.0000 -50.2753 75.0000 94.7753" width="75.0000mm" height="94.7753mm">
    <g transform="translate(0,-5.7753) scale(1,-1)">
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
    <polygon points="0.0000,-8.0000 6.0000,-9.2753 6.0000,-6.7247" fill="black" stroke="none"/>
    <polygon points="40.0000,-8.0000 34.0000,-6.7247 34.0000,-9.2753" fill="black" stroke="none"/>
    <polygon points="0.0000,-14.0000 6.0000,-15.2753 6.0000,-12.7247" fill="black" stroke="none"/>
    <polygon points="40.0000,-14.0000 34.0000,-12.7247 34.0000,-15.2753" fill="black" stroke="none"/>
    <polygon points="0.0000,-20.0000 6.0000,-21.2753 6.0000,-18.7247" fill="black" stroke="none"/>
    <polygon points="40.0000,-20.0000 34.0000,-18.7247 34.0000,-21.2753" fill="black" stroke="none"/>
    <polygon points="0.0000,-26.0000 6.0000,-27.2753 6.0000,-24.7247" fill="black" stroke="none"/>
    <polygon points="40.0000,-26.0000 34.0000,-24.7247 34.0000,-27.2753" fill="black" stroke="none"/>
    <polygon points="0.0000,-32.0000 6.0000,-33.2753 6.0000,-30.7247" fill="black" stroke="none"/>
    <polygon points="40.0000,-32.0000 34.0000,-30.7247 34.0000,-33.2753" fill="black" stroke="none"/>
    <polygon points="0.0000,-38.0000 6.0000,-39.2753 6.0000,-36.7247" fill="black" stroke="none"/>
    <polygon points="40.0000,-38.0000 34.0000,-36.7247 34.0000,-39.2753" fill="black" stroke="none"/>
    <polygon points="0.0000,-44.0000 6.0000,-45.2753 6.0000,-42.7247" fill="black" stroke="none"/>
    <polygon points="40.0000,-44.0000 34.0000,-42.7247 34.0000,-45.2753" fill="black" stroke="none"/>
    <polygon points="26.9282,16.5000 32.7620,18.3955 31.4867,20.6045" fill="black" stroke="none"/>
    <polygon points="17.5000,8.1699 13.3955,3.6114 15.6045,2.3361" fill="black" stroke="none"/>
    <polygon points="22.5000,16.8301 26.6045,21.3886 24.3955,22.6639" fill="black" stroke="none"/>
    <polygon points="15.0000,0.0000 13.7247,-6.0000 16.2753,-6.0000" fill="black" stroke="none"/>
    <polygon points="0.0000,15.0000 -6.0000,16.2753 -6.0000,13.7247" fill="black" stroke="none"/>
    <line x1="41.4645" y1="16.4645" x2="40.0000" y2="15.0000"/>
    <line x1="0.0000" y1="0.0000" x2="0.0000" y2="-8.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="-8.0000"/>
    <line x1="6.0000" y1="-8.0000" x2="34.0000" y2="-8.0000"/>
    <line x1="0.0000" y1="0.0000" x2="0.0000" y2="-14.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="-14.0000"/>
    <line x1="6.0000" y1="-14.0000" x2="34.0000" y2="-14.0000"/>
    <line x1="0.0000" y1="0.0000" x2="0.0000" y2="-20.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="-20.0000"/>
    <line x1="6.0000" y1="-20.0000" x2="34.0000" y2="-20.0000"/>
    <line x1="0.0000" y1="0.0000" x2="0.0000" y2="-26.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="-26.0000"/>
    <line x1="6.0000" y1="-26.0000" x2="34.0000" y2="-26.0000"/>
    <line x1="0.0000" y1="0.0000" x2="0.0000" y2="-32.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="-32.0000"/>
    <line x1="6.0000" y1="-32.0000" x2="34.0000" y2="-32.0000"/>
    <line x1="0.0000" y1="0.0000" x2="0.0000" y2="-38.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="-38.0000"/>
    <line x1="6.0000" y1="-38.0000" x2="34.0000" y2="-38.0000"/>
    <line x1="0.0000" y1="0.0000" x2="0.0000" y2="-44.0000"/>
    <line x1="40.0000" y1="0.0000" x2="40.0000" y2="-44.0000"/>
    <line x1="6.0000" y1="-44.0000" x2="34.0000" y2="-44.0000"/>
    <line x1="26.9282" y1="16.5000" x2="35.5885" y2="21.5000"/>
    <line x1="17.5000" y1="8.1699" x2="22.5000" y2="16.8301"/>
    <line x1="14.5000" y1="2.9737" x2="11.5000" y2="-2.2224"/>
    <line x1="25.5000" y1="22.0263" x2="28.5000" y2="27.2224"/>
    <line x1="15.0000" y1="-6.0000" x2="15.0000" y2="-12.0000"/>
    <line x1="-6.0000" y1="15.0000" x2="-12.0000" y2="15.0000"/>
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
    <text x="29.0000" y="28.0885" font-family="Helvetica" font-size="3.5000" transform="matrix(1,0,0,-1,0,0) translate(29.0000,-28.0885) rotate(-0.0000) translate(-29.0000,28.0885)" fill="black" stroke="none">⌀10.00</text>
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
    6.000000
    20
    -8.000000
    30
    0.000000
    11
    34.000000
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
    6.000000
    20
    -14.000000
    30
    0.000000
    11
    34.000000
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
    6.000000
    20
    -20.000000
    30
    0.000000
    11
    34.000000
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
    6.000000
    20
    -26.000000
    30
    0.000000
    11
    34.000000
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
    6.000000
    20
    -32.000000
    30
    0.000000
    11
    34.000000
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
    6.000000
    20
    -38.000000
    30
    0.000000
    11
    34.000000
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
    6.000000
    20
    -44.000000
    30
    0.000000
    11
    34.000000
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
    14.500000
    20
    2.973721
    30
    0.000000
    11
    11.500000
    21
    -2.222432
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    25.500000
    20
    22.026279
    30
    0.000000
    11
    28.500000
    21
    27.222432
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    15.000000
    20
    -6.000000
    30
    0.000000
    11
    15.000000
    21
    -12.000000
    31
    0.000000
    0
    LINE
    8
    DIMENSION
    10
    -6.000000
    20
    15.000000
    30
    0.000000
    11
    -12.000000
    21
    15.000000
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
    SOLID
    8
    DIMENSION
    10
    6.000000
    20
    -6.724661
    30
    0.000000
    11
    0.000000
    21
    -8.000000
    31
    0.000000
    12
    6.000000
    22
    -9.275339
    32
    0.000000
    13
    6.000000
    23
    -9.275339
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    34.000000
    20
    -9.275339
    30
    0.000000
    11
    40.000000
    21
    -8.000000
    31
    0.000000
    12
    34.000000
    22
    -6.724661
    32
    0.000000
    13
    34.000000
    23
    -6.724661
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    6.000000
    20
    -12.724661
    30
    0.000000
    11
    0.000000
    21
    -14.000000
    31
    0.000000
    12
    6.000000
    22
    -15.275339
    32
    0.000000
    13
    6.000000
    23
    -15.275339
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    34.000000
    20
    -15.275339
    30
    0.000000
    11
    40.000000
    21
    -14.000000
    31
    0.000000
    12
    34.000000
    22
    -12.724661
    32
    0.000000
    13
    34.000000
    23
    -12.724661
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    6.000000
    20
    -18.724661
    30
    0.000000
    11
    0.000000
    21
    -20.000000
    31
    0.000000
    12
    6.000000
    22
    -21.275339
    32
    0.000000
    13
    6.000000
    23
    -21.275339
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    34.000000
    20
    -21.275339
    30
    0.000000
    11
    40.000000
    21
    -20.000000
    31
    0.000000
    12
    34.000000
    22
    -18.724661
    32
    0.000000
    13
    34.000000
    23
    -18.724661
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    6.000000
    20
    -24.724661
    30
    0.000000
    11
    0.000000
    21
    -26.000000
    31
    0.000000
    12
    6.000000
    22
    -27.275339
    32
    0.000000
    13
    6.000000
    23
    -27.275339
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    34.000000
    20
    -27.275339
    30
    0.000000
    11
    40.000000
    21
    -26.000000
    31
    0.000000
    12
    34.000000
    22
    -24.724661
    32
    0.000000
    13
    34.000000
    23
    -24.724661
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    6.000000
    20
    -30.724661
    30
    0.000000
    11
    0.000000
    21
    -32.000000
    31
    0.000000
    12
    6.000000
    22
    -33.275339
    32
    0.000000
    13
    6.000000
    23
    -33.275339
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    34.000000
    20
    -33.275339
    30
    0.000000
    11
    40.000000
    21
    -32.000000
    31
    0.000000
    12
    34.000000
    22
    -30.724661
    32
    0.000000
    13
    34.000000
    23
    -30.724661
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    6.000000
    20
    -36.724661
    30
    0.000000
    11
    0.000000
    21
    -38.000000
    31
    0.000000
    12
    6.000000
    22
    -39.275339
    32
    0.000000
    13
    6.000000
    23
    -39.275339
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    34.000000
    20
    -39.275339
    30
    0.000000
    11
    40.000000
    21
    -38.000000
    31
    0.000000
    12
    34.000000
    22
    -36.724661
    32
    0.000000
    13
    34.000000
    23
    -36.724661
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    6.000000
    20
    -42.724661
    30
    0.000000
    11
    0.000000
    21
    -44.000000
    31
    0.000000
    12
    6.000000
    22
    -45.275339
    32
    0.000000
    13
    6.000000
    23
    -45.275339
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    34.000000
    20
    -45.275339
    30
    0.000000
    11
    40.000000
    21
    -44.000000
    31
    0.000000
    12
    34.000000
    22
    -42.724661
    32
    0.000000
    13
    34.000000
    23
    -42.724661
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    31.486686
    20
    20.604476
    30
    0.000000
    11
    26.928203
    21
    16.500000
    31
    0.000000
    12
    32.762025
    22
    18.395524
    32
    0.000000
    13
    32.762025
    23
    18.395524
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    15.604476
    20
    2.336051
    30
    0.000000
    11
    17.500000
    21
    8.169873
    31
    0.000000
    12
    13.395524
    22
    3.611390
    32
    0.000000
    13
    13.395524
    23
    3.611390
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    24.395524
    20
    22.663949
    30
    0.000000
    11
    22.500000
    21
    16.830127
    31
    0.000000
    12
    26.604476
    22
    21.388610
    32
    0.000000
    13
    26.604476
    23
    21.388610
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    16.275339
    20
    -6.000000
    30
    0.000000
    11
    15.000000
    21
    0.000000
    31
    0.000000
    12
    13.724661
    22
    -6.000000
    32
    0.000000
    13
    13.724661
    23
    -6.000000
    33
    0.000000
    0
    SOLID
    8
    DIMENSION
    10
    -6.000000
    20
    13.724661
    30
    0.000000
    11
    0.000000
    21
    15.000000
    31
    0.000000
    12
    -6.000000
    22
    16.275339
    32
    0.000000
    13
    -6.000000
    23
    16.275339
    33
    0.000000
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
    40.00 %%p0.050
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
    R8.00 %%p0.020
    50
    0.000000
    0
    TEXT
    8
    TEXT
    10
    29.000000
    20
    28.088457
    30
    0.000000
    40
    3.500000
    1
    %%c10.00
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
    90.0%%d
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
    bnQgPDwgL0YxIDUgMCBSIC9GMiA2IDAgUiA+PiA+PiA+PgplbmRvYmoKNCAwIG9iago8PCAvTGVuZ3RoIDY1NzAgPj4Kc3RyZWFt
    CnEKMi44MzQ2NDU2NjkzIDAgMCAyLjgzNDY0NTY2OTMgMCAwIGNtCjAgMCAwIFJHCjAuNTAwMCB3CltdIDAgZAotNy41MDAwIC0y
    MC4wMDAwIG0gNy41MDAwIC0yMC4wMDAwIGwgUwotNy41MDAwIDIwLjAwMDAgbSA3LjUwMDAgMjAuMDAwMCBsIFMKLTcuNTAwMCAt
    MjAuMDAwMCBtIC03LjUwMDAgMjAuMDAwMCBsIFMKNy41MDAwIC0yMC4wMDAwIG0gNy41MDAwIDIwLjAwMDAgbCBTCjAuMjUwMCB3
    ClszIDJdIDAgZAotNy41MDAwIC0yMC4wMDAwIG0gNy41MDAwIC0yMC4wMDAwIGwgUwotNy41MDAwIDIwLjAwMDAgbSA3LjUwMDAg
    MjAuMDAwMCBsIFMKLTcuNTAwMCAtMjAuMDAwMCBtIC03LjUwMDAgMjAuMDAwMCBsIFMKNy41MDAwIC0yMC4wMDAwIG0gNy41MDAw
    IDIwLjAwMDAgbCBTCjAuMjUwMCB3Cls4IDIgMiAyXSAwIGQKLTUuMDAwMCAxMi41MDAwIG0gNDUuMDAwMCAxMi41MDAwIGwgUwox
    Ny4wMDAwIDEyLjUwMDAgbSAyMy4wMDAwIDEyLjUwMDAgbCBTCjIwLjAwMDAgOS41MDAwIG0gMjAuMDAwMCAxNS41MDAwIGwgUwoy
    MC4wMDAwIDI3LjUwMDAgbSAyMC4wMDAwIDIxLjUwMDAgbCBTCjIwLjAwMDAgMy41MDAwIG0gMjAuMDAwMCAtMi41MDAwIGwgUwoy
    MC4wMDAwIDIxLjUwMDAgbSAyMC4wMDAwIDMuNTAwMCBsIFMKMC4yNTAwIHcKW10gMCBkCjAuMDAwMCAtOC4wMDAwIG0KNi4wMDAw
    IC05LjI3NTMgbAo2LjAwMDAgLTYuNzI0NyBsCmggZgo0MC4wMDAwIC04LjAwMDAgbQozNC4wMDAwIC02LjcyNDcgbAozNC4wMDAw
    IC05LjI3NTMgbApoIGYKMC4wMDAwIC0xNC4wMDAwIG0KNi4wMDAwIC0xNS4yNzUzIGwKNi4wMDAwIC0xMi43MjQ3IGwKaCBmCjQw
    LjAwMDAgLTE0LjAwMDAgbQozNC4wMDAwIC0xMi43MjQ3IGwKMzQuMDAwMCAtMTUuMjc1MyBsCmggZgowLjAwMDAgLTIwLjAwMDAg
    bQo2LjAwMDAgLTIxLjI3NTMgbAo2LjAwMDAgLTE4LjcyNDcgbApoIGYKNDAuMDAwMCAtMjAuMDAwMCBtCjM0LjAwMDAgLTE4Ljcy
    NDcgbAozNC4wMDAwIC0yMS4yNzUzIGwKaCBmCjAuMDAwMCAtMjYuMDAwMCBtCjYuMDAwMCAtMjcuMjc1MyBsCjYuMDAwMCAtMjQu
    NzI0NyBsCmggZgo0MC4wMDAwIC0yNi4wMDAwIG0KMzQuMDAwMCAtMjQuNzI0NyBsCjM0LjAwMDAgLTI3LjI3NTMgbApoIGYKMC4w
    MDAwIC0zMi4wMDAwIG0KNi4wMDAwIC0zMy4yNzUzIGwKNi4wMDAwIC0zMC43MjQ3IGwKaCBmCjQwLjAwMDAgLTMyLjAwMDAgbQoz
    NC4wMDAwIC0zMC43MjQ3IGwKMzQuMDAwMCAtMzMuMjc1MyBsCmggZgowLjAwMDAgLTM4LjAwMDAgbQo2LjAwMDAgLTM5LjI3NTMg
    bAo2LjAwMDAgLTM2LjcyNDcgbApoIGYKNDAuMDAwMCAtMzguMDAwMCBtCjM0LjAwMDAgLTM2LjcyNDcgbAozNC4wMDAwIC0zOS4y
    NzUzIGwKaCBmCjAuMDAwMCAtNDQuMDAwMCBtCjYuMDAwMCAtNDUuMjc1MyBsCjYuMDAwMCAtNDIuNzI0NyBsCmggZgo0MC4wMDAw
    IC00NC4wMDAwIG0KMzQuMDAwMCAtNDIuNzI0NyBsCjM0LjAwMDAgLTQ1LjI3NTMgbApoIGYKMjYuOTI4MiAxNi41MDAwIG0KMzIu
    NzYyMCAxOC4zOTU1IGwKMzEuNDg2NyAyMC42MDQ1IGwKaCBmCjE3LjUwMDAgOC4xNjk5IG0KMTMuMzk1NSAzLjYxMTQgbAoxNS42
    MDQ1IDIuMzM2MSBsCmggZgoyMi41MDAwIDE2LjgzMDEgbQoyNi42MDQ1IDIxLjM4ODYgbAoyNC4zOTU1IDIyLjY2MzkgbApoIGYK
    MTUuMDAwMCAwLjAwMDAgbQoxMy43MjQ3IC02LjAwMDAgbAoxNi4yNzUzIC02LjAwMDAgbApoIGYKMC4wMDAwIDE1LjAwMDAgbQot
    Ni4wMDAwIDE2LjI3NTMgbAotNi4wMDAwIDEzLjcyNDcgbApoIGYKNDEuNDY0NSAxNi40NjQ1IG0gNDAuMDAwMCAxNS4wMDAwIGwg
    UwowLjAwMDAgMC4wMDAwIG0gMC4wMDAwIC04LjAwMDAgbCBTCjQwLjAwMDAgMC4wMDAwIG0gNDAuMDAwMCAtOC4wMDAwIGwgUwo2
    LjAwMDAgLTguMDAwMCBtIDM0LjAwMDAgLTguMDAwMCBsIFMKMC4wMDAwIDAuMDAwMCBtIDAuMDAwMCAtMTQuMDAwMCBsIFMKNDAu
    MDAwMCAwLjAwMDAgbSA0MC4wMDAwIC0xNC4wMDAwIGwgUwo2LjAwMDAgLTE0LjAwMDAgbSAzNC4wMDAwIC0xNC4wMDAwIGwgUwow
    LjAwMDAgMC4wMDAwIG0gMC4wMDAwIC0yMC4wMDAwIGwgUwo0MC4wMDAwIDAuMDAwMCBtIDQwLjAwMDAgLTIwLjAwMDAgbCBTCjYu
    MDAwMCAtMjAuMDAwMCBtIDM0LjAwMDAgLTIwLjAwMDAgbCBTCjAuMDAwMCAwLjAwMDAgbSAwLjAwMDAgLTI2LjAwMDAgbCBTCjQw
    LjAwMDAgMC4wMDAwIG0gNDAuMDAwMCAtMjYuMDAwMCBsIFMKNi4wMDAwIC0yNi4wMDAwIG0gMzQuMDAwMCAtMjYuMDAwMCBsIFMK
    MC4wMDAwIDAuMDAwMCBtIDAuMDAwMCAtMzIuMDAwMCBsIFMKNDAuMDAwMCAwLjAwMDAgbSA0MC4wMDAwIC0zMi4wMDAwIGwgUwo2
    LjAwMDAgLTMyLjAwMDAgbSAzNC4wMDAwIC0zMi4wMDAwIGwgUwowLjAwMDAgMC4wMDAwIG0gMC4wMDAwIC0zOC4wMDAwIGwgUwo0
    MC4wMDAwIDAuMDAwMCBtIDQwLjAwMDAgLTM4LjAwMDAgbCBTCjYuMDAwMCAtMzguMDAwMCBtIDM0LjAwMDAgLTM4LjAwMDAgbCBT
    CjAuMDAwMCAwLjAwMDAgbSAwLjAwMDAgLTQ0LjAwMDAgbCBTCjQwLjAwMDAgMC4wMDAwIG0gNDAuMDAwMCAtNDQuMDAwMCBsIFMK
    Ni4wMDAwIC00NC4wMDAwIG0gMzQuMDAwMCAtNDQuMDAwMCBsIFMKMjYuOTI4MiAxNi41MDAwIG0gMzUuNTg4NSAyMS41MDAwIGwg
    UwoxNy41MDAwIDguMTY5OSBtIDIyLjUwMDAgMTYuODMwMSBsIFMKMTQuNTAwMCAyLjk3MzcgbSAxMS41MDAwIC0yLjIyMjQgbCBT
    CjI1LjUwMDAgMjIuMDI2MyBtIDI4LjUwMDAgMjcuMjIyNCBsIFMKMTUuMDAwMCAtNi4wMDAwIG0gMTUuMDAwMCAtMTIuMDAwMCBs
    IFMKLTYuMDAwMCAxNS4wMDAwIG0gLTEyLjAwMDAgMTUuMDAwMCBsIFMKLTMuMDAwMCAwLjAwMDAgbSAzLjAwMDAgMC4wMDAwIGwg
    UwowLjAwMDAgLTMuMDAwMCBtIDAuMDAwMCAzLjAwMDAgbCBTCjQwLjAwMDAgMC4wMDAwIG0gNDAuMDAwMCAwLjAwMDAgbCBTCjQw
    LjAwMDAgLTIuMDAwMCBtIDQwLjAwMDAgMi4wMDAwIGwgUwowLjAwMDAgMjUuMDAwMCBtIDAuMDAwMCAyNS4wMDAwIGwgUwotMi4w
    MDAwIDI1LjAwMDAgbSAyLjAwMDAgMjUuMDAwMCBsIFMKNDAuMDAwMCAwLjAwMDAgbSA0MC4wMDAwIDI1LjAwMDAgbCBTCjQwLjAw
    MDAgLTIuMDAwMCBtIDQwLjAwMDAgMi4wMDAwIGwgUwowLjAwMDAgMjUuMDAwMCBtIDQwLjAwMDAgMjUuMDAwMCBsIFMKLTIuMDAw
    MCAyNS4wMDAwIG0gMi4wMDAwIDI1LjAwMDAgbCBTCjUwLjAwMDAgMjAuMDAwMCBtCjUwLjAwMDAgMjIuNzYxNCA0Ny43NjE0IDI1
    LjAwMDAgNDUuMDAwMCAyNS4wMDAwIGMKNDIuMjM4NiAyNS4wMDAwIDQwLjAwMDAgMjIuNzYxNCA0MC4wMDAwIDIwLjAwMDAgYwo0
    MC4wMDAwIDE3LjIzODYgNDIuMjM4NiAxNS4wMDAwIDQ1LjAwMDAgMTUuMDAwMCBjCjQ3Ljc2MTQgMTUuMDAwMCA1MC4wMDAwIDE3
    LjIzODYgNTAuMDAwMCAyMC4wMDAwIGMKaCBTCi0zLjAwMDAgNS4wMDAwIG0KLTMuMDAwMCA3Ljc2MTQgLTUuMjM4NiAxMC4wMDAw
    IC04LjAwMDAgMTAuMDAwMCBjCi0xMC43NjE0IDEwLjAwMDAgLTEzLjAwMDAgNy43NjE0IC0xMy4wMDAwIDUuMDAwMCBjCi0xMy4w
    MDAwIDIuMjM4NiAtMTAuNzYxNCAwLjAwMDAgLTguMDAwMCAwLjAwMDAgYwotNS4yMzg2IDAuMDAwMCAtMy4wMDAwIDIuMjM4NiAt
    My4wMDAwIDUuMDAwMCBjCmggUwoyOC4wMDAwIDEyLjUwMDAgbQoyOC4wMDAwIDE2LjkxODMgMjQuNDE4MyAyMC41MDAwIDIwLjAw
    MDAgMjAuNTAwMCBjCjE1LjU4MTcgMjAuNTAwMCAxMi4wMDAwIDE2LjkxODMgMTIuMDAwMCAxMi41MDAwIGMKMTIuMDAwMCA4LjA4
    MTcgMTUuNTgxNyA0LjUwMDAgMjAuMDAwMCA0LjUwMDAgYwoyNC40MTgzIDQuNTAwMCAyOC4wMDAwIDguMDgxNyAyOC4wMDAwIDEy
    LjUwMDAgYwpoIFMKMTUuMDAwMCAwLjAwMDAgbQoxNS4wMDAwIDguMjg0MyA4LjI4NDMgMTUuMDAwMCAwLjAwMDAgMTUuMDAwMCBj
    ClMKMC4xODAwIHcKW10gMCBkCi0wLjAwMDAgNS4wMDAwIG0gMTAuMDAwMCA1LjAwMDAgbCBTCi0wLjAwMDAgMTAuMDAwMCBtIDEw
    LjAwMDAgMTAuMDAwMCBsIFMKMC4yNTAwIHcKW10gMCBkCjIwLjAwMDAgMjcuNTAwMCBtIDIwLjAwMDAgMzUuNTAwMCBsIFMKMjAu
    MDAwMCAzNS41MDAwIG0gMTguNTAwMCAzMi4zMDAwIGwgUwoyMC4wMDAwIDM1LjUwMDAgbSAyMS41MDAwIDMyLjMwMDAgbCBTCjIw
    LjAwMDAgLTIuNTAwMCBtIDIwLjAwMDAgNS41MDAwIGwgUwoyMC4wMDAwIDUuNTAwMCBtIDE4LjUwMDAgMi4zMDAwIGwgUwoyMC4w
    MDAwIDUuNTAwMCBtIDIxLjUwMDAgMi4zMDAwIGwgUwpCVAovRjEgNC4wMDAwIFRmCjEuMDAwMCAwLjAwMDAgLTAuMDAwMCAxLjAw
    MDAgMC4wMDAwIC0xMC4wMDAwIFRtCihQQVJULTAwMSkgVGoKRVQKQlQKL0YxIDUuMDAwMCBUZgoxLjAwMDAgMC4wMDAwIC0wLjAw
    MDAgMS4wMDAwIDIwLjAwMDAgMzkuNTAwMCBUbQooQSkgVGoKRVQKQlQKL0YxIDUuMDAwMCBUZgoxLjAwMDAgMC4wMDAwIC0wLjAw
    MDAgMS4wMDAwIDIwLjAwMDAgOS41MDAwIFRtCihBKSBUagpFVApCVAovRjEgNC41MDAwIFRmCjEuMDAwMCAwLjAwMDAgLTAuMDAw
    MCAxLjAwMDAgNDUuMDAwMCAyMC4wMDAwIFRtCigxKSBUagpFVApCVAovRjEgNC41MDAwIFRmCjEuMDAwMCAwLjAwMDAgLTAuMDAw
    MCAxLjAwMDAgLTguMDAwMCA1LjAwMDAgVG0KKDIpIFRqCkVUCkJUCi9GMSAzLjUwMDAgVGYKMS4wMDAwIDAuMDAwMCAtMC4wMDAw
    IDEuMDAwMCAyMC4wMDAwIC02LjAwMDAgVG0KKDQwLjAwKSBUagpFVApCVAovRjEgMy41MDAwIFRmCjEuMDAwMCAwLjAwMDAgLTAu
    MDAwMCAxLjAwMDAgMjAuMDAwMCAtMTIuMDAwMCBUbQooNDAuMDAgXDI2MTAuMDUwKSBUagpFVApCVAovRjEgMy41MDAwIFRmCjEu
    MDAwMCAwLjAwMDAgLTAuMDAwMCAxLjAwMDAgMjAuMDAwMCAtMTguMDAwMCBUbQooNDAuMDApIFRqCkVUCkJUCi9GMSAxLjkyNTAg
    VGYKMS4wMDAwIDAuMDAwMCAtMC4wMDAwIDEuMDAwMCAyMC4wMDAwIC0xNi4wMDAwIFRtCigrMC4xMDApIFRqCkVUCkJUCi9GMSAx
    LjkyNTAgVGYKMS4wMDAwIDAuMDAwMCAtMC4wMDAwIDEuMDAwMCAyMC4wMDAwIC0yMC4wMDAwIFRtCigtMC4wNTApIFRqCkVUCkJU
    Ci9GMSAzLjUwMDAgVGYKMS4wMDAwIDAuMDAwMCAtMC4wMDAwIDEuMDAwMCAyMC4wMDAwIC0yNC4wMDAwIFRtCig0MC4wMCkgVGoK
    RVQKQlQKL0YxIDEuOTI1MCBUZgoxLjAwMDAgMC4wMDAwIC0wLjAwMDAgMS4wMDAwIDIwLjAwMDAgLTIyLjAwMDAgVG0KKCswLjEw
    MCkgVGoKRVQKQlQKL0YxIDEuOTI1MCBUZgoxLjAwMDAgMC4wMDAwIC0wLjAwMDAgMS4wMDAwIDIwLjAwMDAgLTI2LjAwMDAgVG0K
    KDApIFRqCkVUCkJUCi9GMSAzLjUwMDAgVGYKMS4wMDAwIDAuMDAwMCAtMC4wMDAwIDEuMDAwMCAyMC4wMDAwIC0zMC4wMDAwIFRt
    Cig0MC4wMCkgVGoKRVQKQlQKL0YxIDEuOTI1MCBUZgoxLjAwMDAgMC4wMDAwIC0wLjAwMDAgMS4wMDAwIDIwLjAwMDAgLTI4LjAw
    MDAgVG0KKDApIFRqCkVUCkJUCi9GMSAxLjkyNTAgVGYKMS4wMDAwIDAuMDAwMCAtMC4wMDAwIDEuMDAwMCAyMC4wMDAwIC0zMi4w
    MDAwIFRtCigtMC4xMDApIFRqCkVUCkJUCi9GMSAzLjUwMDAgVGYKMS4wMDAwIDAuMDAwMCAtMC4wMDAwIDEuMDAwMCAyMC4wMDAw
    IC0zNi4wMDAwIFRtCig0MC4wMCBINykgVGoKRVQKQlQKL0YxIDMuNTAwMCBUZgoxLjAwMDAgMC4wMDAwIC0wLjAwMDAgMS4wMDAw
    IDIwLjAwMDAgLTQyLjAwMDAgVG0KKDQwLjAwKSBUagpFVApCVAovRjEgMS45MjUwIFRmCjEuMDAwMCAwLjAwMDAgLTAuMDAwMCAx
    LjAwMDAgMjAuMDAwMCAtNDAuMDAwMCBUbQooMjAuMDUwKSBUagpFVApCVAovRjEgMS45MjUwIFRmCjEuMDAwMCAwLjAwMDAgLTAu
    MDAwMCAxLjAwMDAgMjAuMDAwMCAtNDQuMDAwMCBUbQooMTkuOTUwKSBUagpFVApCVAovRjEgMy41MDAwIFRmCjEuMDAwMCAwLjAw
    MDAgLTAuMDAwMCAxLjAwMDAgMzUuNTg4NSAyMS41MDAwIFRtCihSOC4wMCBcMjYxMC4wMjApIFRqCkVUCkJUCi9GMiAzLjUwMDAg
    VGYKMS4wMDAwIDAuMDAwMCAtMC4wMDAwIDEuMDAwMCAyOS4wMDAwIDI4LjA4ODUgVG0KKEEpIFRqCi9GMSAzLjUwMDAgVGYKKDEw
    LjAwKSBUagpFVApCVAovRjEgMy41MDAwIFRmCjEuMDAwMCAwLjAwMDAgLTAuMDAwMCAxLjAwMDAgMTIuNzI3OSAxMi43Mjc5IFRt
    Cig5MC4wXDI2MCkgVGoKRVQKQlQKL0YxIDEuOTI1MCBUZgoxLjAwMDAgMC4wMDAwIC0wLjAwMDAgMS4wMDAwIDE0LjE0MjEgMTQu
    MTQyMSBUbQooKzAuNTAwKSBUagpFVApCVAovRjEgMS45MjUwIFRmCjEuMDAwMCAwLjAwMDAgLTAuMDAwMCAxLjAwMDAgMTEuMzEz
    NyAxMS4zMTM3IFRtCigtMC41MDApIFRqCkVUCkJUCi9GMSAzLjUwMDAgVGYKMC4wMDAwIDEuMDAwMCAtMS4wMDAwIDAuMDAwMCA0
    MC4wMDAwIC01LjAwMDAgVG0KKDQwLjAwKSBUagpFVApCVAovRjEgMy41MDAwIFRmCjEuMDAwMCAwLjAwMDAgLTAuMDAwMCAxLjAw
    MDAgLTUuMDAwMCAyNS4wMDAwIFRtCigyNS4wMCkgVGoKRVQKQlQKL0YxIDMuNTAwMCBUZgowLjAwMDAgMS4wMDAwIC0xLjAwMDAg
    MC4wMDAwIDQwLjAwMDAgLTUuMDAwMCBUbQooNDAuMDApIFRqCkVUCkJUCi9GMSAzLjUwMDAgVGYKMS4wMDAwIDAuMDAwMCAtMC4w
    MDAwIDEuMDAwMCAtNS4wMDAwIDI1LjAwMDAgVG0KKDI1LjAwKSBUagpFVApRCgplbmRzdHJlYW0KZW5kb2JqCjUgMCBvYmoKPDwg
    L1R5cGUgL0ZvbnQgL1N1YnR5cGUgL1R5cGUxIC9CYXNlRm9udCAvSGVsdmV0aWNhIC9FbmNvZGluZyAvV2luQW5zaUVuY29kaW5n
    ID4+CmVuZG9iago2IDAgb2JqCjw8IC9UeXBlIC9Gb250IC9TdWJ0eXBlIC9UeXBlMyAvRm9udEJCb3ggWzAgLTIwMCAxMDAwIDgw
    MF0gL0ZvbnRNYXRyaXggWzAuMDAxIDAgMCAwLjAwMSAwIDBdIC9DaGFyUHJvY3MgPDwgL2cwIDggMCBSIC9nMSA5IDAgUiAvZzIg
    MTAgMCBSIC9nMyAxMSAwIFIgL2c0IDEyIDAgUiAvZzUgMTMgMCBSIC9nNiAxNCAwIFIgL2c3IDE1IDAgUiAvZzggMTYgMCBSIC9n
    OSAxNyAwIFIgL2cxMCAxOCAwIFIgL2cxMSAxOSAwIFIgPj4gL0VuY29kaW5nIDw8IC9UeXBlIC9FbmNvZGluZyAvRGlmZmVyZW5j
    ZXMgWzY1IC9nMCAvZzEgL2cyIC9nMyAvZzQgL2c1IC9nNiAvZzcgL2c4IC9nOSAvZzEwIC9nMTFdID4+IC9GaXJzdENoYXIgNjUg
    L0xhc3RDaGFyIDc2IC9XaWR0aHMgWzc4MCA4NDAgODQwIDgwMCA4MDAgODAwIDg0MCA4NDAgODQwIDc2MCA4NDAgODQwXSAvUmVz
    b3VyY2VzIDw8ID4+IC9Ub1VuaWNvZGUgNyAwIFIgPj4KZW5kb2JqCjcgMCBvYmoKPDwgL0xlbmd0aCA0NjQgPj4Kc3RyZWFtCi9D
    SURJbml0IC9Qcm9jU2V0IGZpbmRyZXNvdXJjZSBiZWdpbgoxMiBkaWN0IGJlZ2luCmJlZ2luY21hcAovQ0lEU3lzdGVtSW5mbyA8
    PCAvUmVnaXN0cnkgKEFkb2JlKSAvT3JkZXJpbmcgKFVDUykgL1N1cHBsZW1lbnQgMCA+PiBkZWYKL0NNYXBOYW1lIC9BZG9iZS1J
    ZGVudGl0eS1VQ1MgZGVmCi9DTWFwVHlwZSAyIGRlZgoxIGJlZ2luY29kZXNwYWNlcmFuZ2UKPDAwPiA8RkY+CmVuZGNvZGVzcGFj
    ZXJhbmdlCjEyIGJlZ2luYmZjaGFyCjw0MT4gPDIzMDA+Cjw0Mj4gPDIzMTI+Cjw0Mz4gPDIzMTM+Cjw0ND4gPDIyQTU+Cjw0NT4g
    PDIyMjU+Cjw0Nj4gPDIyMjA+Cjw0Nz4gPDIzMTY+Cjw0OD4gPDIyOTk+Cjw0OT4gPDI1Q0U+Cjw0QT4gPDIxOTc+Cjw0Qj4gPDI0
    QzI+Cjw0Qz4gPDI0QzE+CmVuZGJmY2hhcgplbmRjbWFwCkNNYXBOYW1lIGN1cnJlbnRkaWN0IC9DTWFwIGRlZmluZXJlc291cmNl
    IHBvcAplbmQKZW5kCmVuZHN0cmVhbQplbmRvYmoKOCAwIG9iago8PCAvTGVuZ3RoIDMxMSA+PgpzdHJlYW0KNzgwIDAgMCAtMjAw
    IDEwMDAgODAwIGQxCjYwIHcKMSBKCjEgagpbXSAwIGQKNjgwLjAwMDAgMzUwLjAwMDAgbQo2ODAuMDAwMCA1MTAuMTYyNiA1NTAu
    MTYyNiA2NDAuMDAwMCAzOTAuMDAwMCA2NDAuMDAwMCBjCjIyOS44Mzc0IDY0MC4wMDAwIDEwMC4wMDAwIDUxMC4xNjI2IDEwMC4w
    MDAwIDM1MC4wMDAwIGMKMTAwLjAwMDAgMTg5LjgzNzQgMjI5LjgzNzQgNjAuMDAwMCAzOTAuMDAwMCA2MC4wMDAwIGMKNTUwLjE2
    MjYgNjAuMDAwMCA2ODAuMDAwMCAxODkuODM3NCA2ODAuMDAwMCAzNTAuMDAwMCBjCmggUwo2MCAtMjAgbQo3MjAgNzIwIGwKUwoK
    ZW5kc3RyZWFtCmVuZG9iago5IDAgb2JqCjw8IC9MZW5ndGggMTc3ID4+CnN0cmVhbQo4NDAgMCAwIC0yMDAgMTAwMCA4MDAgZDEK
    NjAgdwoxIEoKMSBqCltdIDAgZAo3NjAuMDAwMCAxNTAuMDAwMCBtCjc2MC4wMDAwIDMzNy43NzY4IDYwNy43NzY4IDQ5MC4wMDAw
    IDQyMC4wMDAwIDQ5MC4wMDAwIGMKMjMyLjIyMzIgNDkwLjAwMDAgODAuMDAwMCAzMzcuNzc2OCA4MC4wMDAwIDE1MC4wMDAwIGMK
    UwoKZW5kc3RyZWFtCmVuZG9iagoxMCAwIG9iago8PCAvTGVuZ3RoIDE5OCA+PgpzdHJlYW0KODQwIDAgMCAtMjAwIDEwMDAgODAw
    IGQxCjYwIHcKMSBKCjEgagpbXSAwIGQKNzYwLjAwMDAgMTUwLjAwMDAgbQo3NjAuMDAwMCAzMzcuNzc2OCA2MDcuNzc2OCA0OTAu
    MDAwMCA0MjAuMDAwMCA0OTAuMDAwMCBjCjIzMi4yMjMyIDQ5MC4wMDAwIDgwLjAwMDAgMzM3Ljc3NjggODAuMDAwMCAxNTAuMDAw
    MCBjClMKODAgMTUwIG0KNzYwIDE1MCBsClMKCmVuZHN0cmVhbQplbmRvYmoKMTEgMCBvYmoKPDwgL0xlbmd0aCA4NSA+PgpzdHJl
    YW0KODAwIDAgMCAtMjAwIDEwMDAgODAwIGQxCjYwIHcKMSBKCjEgagpbXSAwIGQKODAgNDAgbQo3MjAgNDAgbApTCjQwMCA0MCBt
    CjQwMCA2ODAgbApTCgplbmRzdHJlYW0KZW5kb2JqCjEyIDAgb2JqCjw8IC9MZW5ndGggODcgPj4Kc3RyZWFtCjgwMCAwIDAgLTIw
    MCAxMDAwIDgwMCBkMQo2MCB3CjEgSgoxIGoKW10gMCBkCjE1MCAyMCBtCjQwMCA3MDAgbApTCjQwMCAyMCBtCjY1MCA3MDAgbApT
    CgplbmRzdHJlYW0KZW5kb2JqCjEzIDAgb2JqCjw8IC9MZW5ndGggNzQgPj4Kc3RyZWFtCjgwMCAwIDAgLTIwMCAxMDAwIDgwMCBk
    MQo2MCB3CjEgSgoxIGoKW10gMCBkCjcyMCA2MCBtCjgwIDYwIGwKNjAwIDYwMCBsClMKCmVuZHN0cmVhbQplbmRvYmoKMTQgMCBv
    YmoKPDwgL0xlbmd0aCAzMzYgPj4Kc3RyZWFtCjg0MCAwIDAgLTIwMCAxMDAwIDgwMCBkMQo2MCB3CjEgSgoxIGoKW10gMCBkCjY0
    MC4wMDAwIDM1MC4wMDAwIG0KNjQwLjAwMDAgNDcxLjUwMjYgNTQxLjUwMjYgNTcwLjAwMDAgNDIwLjAwMDAgNTcwLjAwMDAgYwoy
    OTguNDk3NCA1NzAuMDAwMCAyMDAuMDAwMCA0NzEuNTAyNiAyMDAuMDAwMCAzNTAuMDAwMCBjCjIwMC4wMDAwIDIyOC40OTc0IDI5
    OC40OTc0IDEzMC4wMDAwIDQyMC4wMDAwIDEzMC4wMDAwIGMKNTQxLjUwMjYgMTMwLjAwMDAgNjQwLjAwMDAgMjI4LjQ5NzQgNjQw
    LjAwMDAgMzUwLjAwMDAgYwpoIFMKNDAgMzUwIG0KODAwIDM1MCBsClMKNDIwIC0zMCBtCjQyMCA3MzAgbApTCgplbmRzdHJlYW0K
    ZW5kb2JqCjE1IDAgb2JqCjw8IC9MZW5ndGggNTM1ID4+CnN0cmVhbQo4NDAgMCAwIC0yMDAgMTAwMCA4MDAgZDEKNjAgdwoxIEoK
    MSBqCltdIDAgZAo3NjAuMDAwMCAzNTAuMDAwMCBtCjc2MC4wMDAwIDUzNy43NzY4IDYwNy43NzY4IDY5MC4wMDAwIDQyMC4wMDAw
    IDY5MC4wMDAwIGMKMjMyLjIyMzIgNjkwLjAwMDAgODAuMDAwMCA1MzcuNzc2OCA4MC4wMDAwIDM1MC4wMDAwIGMKODAuMDAwMCAx
    NjIuMjIzMiAyMzIuMjIzMiAxMC4wMDAwIDQyMC4wMDAwIDEwLjAwMDAgYwo2MDcuNzc2OCAxMC4wMDAwIDc2MC4wMDAwIDE2Mi4y
    MjMyIDc2MC4wMDAwIDM1MC4wMDAwIGMKaCBTCjQ1MC4wMDAwIDM1MC4wMDAwIG0KNDUwLjAwMDAgMzY2LjU2ODUgNDM2LjU2ODUg
    MzgwLjAwMDAgNDIwLjAwMDAgMzgwLjAwMDAgYwo0MDMuNDMxNSAzODAuMDAwMCAzOTAuMDAwMCAzNjYuNTY4NSAzOTAuMDAwMCAz
    NTAuMDAwMCBjCjM5MC4wMDAwIDMzMy40MzE1IDQwMy40MzE1IDMyMC4wMDAwIDQyMC4wMDAwIDMyMC4wMDAwIGMKNDM2LjU2ODUg
    MzIwLjAwMDAgNDUwLjAwMDAgMzMzLjQzMTUgNDUwLjAwMDAgMzUwLjAwMDAgYwpoIFMKCmVuZHN0cmVhbQplbmRvYmoKMTYgMCBv
    YmoKPDwgL0xlbmd0aCA1MzUgPj4Kc3RyZWFtCjg0MCAwIDAgLTIwMCAxMDAwIDgwMCBkMQo2MCB3CjEgSgoxIGoKW10gMCBkCjc2
    MC4wMDAwIDM1MC4wMDAwIG0KNzYwLjAwMDAgNTM3Ljc3NjggNjA3Ljc3NjggNjkwLjAwMDAgNDIwLjAwMDAgNjkwLjAwMDAgYwoy
    MzIuMjIzMiA2OTAuMDAwMCA4MC4wMDAwIDUzNy43NzY4IDgwLjAwMDAgMzUwLjAwMDAgYwo4MC4wMDAwIDE2Mi4yMjMyIDIzMi4y
    MjMyIDEwLjAwMDAgNDIwLjAwMDAgMTAuMDAwMCBjCjYwNy43NzY4IDEwLjAwMDAgNzYwLjAwMDAgMTYyLjIyMzIgNzYwLjAwMDAg
    MzUwLjAwMDAgYwpoIFMKNTkwLjAwMDAgMzUwLjAwMDAgbQo1OTAuMDAwMCA0NDMuODg4NCA1MTMuODg4NCA1MjAuMDAwMCA0MjAu
    MDAwMCA1MjAuMDAwMCBjCjMyNi4xMTE2IDUyMC4wMDAwIDI1MC4wMDAwIDQ0My44ODg0IDI1MC4wMDAwIDM1MC4wMDAwIGMKMjUw
    LjAwMDAgMjU2LjExMTYgMzI2LjExMTYgMTgwLjAwMDAgNDIwLjAwMDAgMTgwLjAwMDAgYwo1MTMuODg4NCAxODAuMDAwMCA1OTAu
    MDAwMCAyNTYuMTExNiA1OTAuMDAwMCAzNTAuMDAwMCBjCmggUwoKZW5kc3RyZWFtCmVuZG9iagoxNyAwIG9iago8PCAvTGVuZ3Ro
    IDk3ID4+CnN0cmVhbQo3NjAgMCAwIC0yMDAgMTAwMCA4MDAgZDEKNjAgdwoxIEoKMSBqCltdIDAgZAo4MCA2MCBtCjY0MCA2MjAg
    bApTCjM5MCA1NjAgbQo2NDAgNjIwIGwKNTgwIDM3MCBsClMKCmVuZHN0cmVhbQplbmRvYmoKMTggMCBvYmoKPDwgL0xlbmd0aCAz
    MzkgPj4Kc3RyZWFtCjg0MCAwIDAgLTIwMCAxMDAwIDgwMCBkMQo2MCB3CjEgSgoxIGoKW10gMCBkCjc2MC4wMDAwIDM1MC4wMDAw
    IG0KNzYwLjAwMDAgNTM3Ljc3NjggNjA3Ljc3NjggNjkwLjAwMDAgNDIwLjAwMDAgNjkwLjAwMDAgYwoyMzIuMjIzMiA2OTAuMDAw
    MCA4MC4wMDAwIDUzNy43NzY4IDgwLjAwMDAgMzUwLjAwMDAgYwo4MC4wMDAwIDE2Mi4yMjMyIDIzMi4yMjMyIDEwLjAwMDAgNDIw
    LjAwMDAgMTAuMDAwMCBjCjYwNy43NzY4IDEwLjAwMDAgNzYwLjAwMDAgMTYyLjIyMzIgNzYwLjAwMDAgMzUwLjAwMDAgYwpoIFMK
    MjcwIDE5MCBtCjI3MCA1MTAgbAo0MjAgMzEwIGwKNTcwIDUxMCBsCjU3MCAxOTAgbApTCgplbmRzdHJlYW0KZW5kb2JqCjE5IDAg
    b2JqCjw8IC9MZW5ndGggMzE5ID4+CnN0cmVhbQo4NDAgMCAwIC0yMDAgMTAwMCA4MDAgZDEKNjAgdwoxIEoKMSBqCltdIDAgZAo3
    NjAuMDAwMCAzNTAuMDAwMCBtCjc2MC4wMDAwIDUzNy43NzY4IDYwNy43NzY4IDY5MC4wMDAwIDQyMC4wMDAwIDY5MC4wMDAwIGMK
    MjMyLjIyMzIgNjkwLjAwMDAgODAuMDAwMCA1MzcuNzc2OCA4MC4wMDAwIDM1MC4wMDAwIGMKODAuMDAwMCAxNjIuMjIzMiAyMzIu
    MjIzMiAxMC4wMDAwIDQyMC4wMDAwIDEwLjAwMDAgYwo2MDcuNzc2OCAxMC4wMDAwIDc2MC4wMDAwIDE2Mi4yMjMyIDc2MC4wMDAw
    IDM1MC4wMDAwIGMKaCBTCjMyMCA1MTAgbQozMjAgMTkwIGwKNTQwIDE5MCBsClMKCmVuZHN0cmVhbQplbmRvYmoKeHJlZgowIDIw
    CjAwMDAwMDAwMDAgNjU1MzUgZiAKMDAwMDAwMDAxNSAwMDAwMCBuIAowMDAwMDAwMDY0IDAwMDAwIG4gCjAwMDAwMDAxMjEgMDAw
    MDAgbiAKMDAwMDAwMDI2NyAwMDAwMCBuIAowMDAwMDA2ODg5IDAwMDAwIG4gCjAwMDAwMDY5ODYgMDAwMDAgbiAKMDAwMDAwNzQ2
    NSAwMDAwMCBuIAowMDAwMDA3OTgwIDAwMDAwIG4gCjAwMDAwMDgzNDIgMDAwMDAgbiAKMDAwMDAwODU3MCAwMDAwMCBuIAowMDAw
    MDA4ODIwIDAwMDAwIG4gCjAwMDAwMDg5NTYgMDAwMDAgbiAKMDAwMDAwOTA5NCAwMDAwMCBuIAowMDAwMDA5MjE5IDAwMDAwIG4g
    CjAwMDAwMDk2MDcgMDAwMDAgbiAKMDAwMDAxMDE5NCAwMDAwMCBuIAowMDAwMDEwNzgxIDAwMDAwIG4gCjAwMDAwMTA5MjkgMDAw
    MDAgbiAKMDAwMDAxMTMyMCAwMDAwMCBuIAp0cmFpbGVyCjw8IC9TaXplIDIwIC9Sb290IDEgMCBSID4+CnN0YXJ0eHJlZgoxMTY5
    MQolJUVPRgo=
    """
