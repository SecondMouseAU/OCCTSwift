import Testing

@testable import OCCTSwift

// The faceted cutter is the last candidate of the cut path, so a wall-clock bound on its booleans
// turns a cut that would have finished into nil on a loaded machine (#3687): the external knuckle
// cut took 37 to 55 s where it passed and ran into the 120 s bound where it did not. A bound that
// has already passed stands in for the loaded machine, so this does not depend on load.
@Suite("A thread cut's answer does not depend on how long its last boolean takes")
struct ThreadCutTimeBoundTests {

    @Test(
        "the faceted cut is not time bounded",
        arguments: [
            // One start and faceted only.
            (form: ThreadForm.knuckle, starts: 1),
            // Two starts, so the cutters are also unioned.
            (form: ThreadForm.trapezoidal, starts: 2),
            // The analytic candidate runs out of time and the faceted cut takes over.
            (form: ThreadForm.iso68, starts: 1),
        ])
    func facetedCutIsUnbounded(_ testCase: (form: ThreadForm, starts: Int)) {
        guard let shank = Shape.cylinder(radius: 6, height: 10), let blank = shank.volume else {
            Issue.record("shank")
            return
        }
        let spec = ThreadSpec(form: testCase.form, nominalDiameter: 12, pitch: 2.0)
        let threaded = shank.applyThreadCut(
            axisOrigin: .zero, axisDirection: SIMD3(0, 0, 1), spec: spec, length: 4,
            starts: testCase.starts, runout: .none, apexSign: -1,
            helixRadius: spec.nominalDiameter / 2, candidateTimeout: 1e-9)
        guard let threaded, let volume = threaded.volume else {
            Issue.record("\(testCase.form), \(testCase.starts) start(s): nil")
            return
        }
        #expect(volume < blank * 0.999)
        #expect(volume > blank * 0.3)
    }
}
