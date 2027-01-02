import Foundation
import Testing

@testable import OCCTSwift

// Not built for WASI: the defect needs a second thread printing through OCCT while this one
// captures, and a single-threaded process has none.
#if !os(WASI)

    /// A capture on one thread while another thread's OCCT work prints.
    ///
    /// `Message_Messenger::Send` walks the default messenger's printer list with no lock, on
    /// whichever thread is printing. A capture used to clear that list, attach its own printer and
    /// at the end remove and destroy it, so an export flushing its statistics on another thread
    /// walked freed nodes and called a destroyed printer. Measured on the build before the fix, in
    /// the loop below: the process died with SIGSEGV inside `Message_Messenger::Send`, under
    /// `XSControl_TransferWriter::TransferWriteShape`, in 21 of 22 runs. A fault there cannot be
    /// caught, so "the test returns" is the regression signal, as it is for the damaged-file
    /// suites.
    ///
    /// A full run also reported a valid export failing with `IFSelect_RetFail` while a capturing
    /// suite ran beside it, in 9 of 28 runs of this test bundle. That is the same fault, caught:
    /// where OCCT's signal handler turns it into an exception, the transfer catches it, prints
    /// `TransferWriteShape, EXCEPTION : SIGSEGV` (into the capture, which is why nobody saw it)
    /// and reports the export as failed with nothing transferred.
    ///
    /// The bridge now leaves the messenger's list alone after the image loads: one relay printer
    /// stays attached, and a capture changes what the relay does with a message, under a mutex the
    /// relay takes for every message.
    ///
    /// Every capture goes through the module's lock (`capturingOCCTOutput`), because the library
    /// refuses to nest and the capturing suites beside this one assert on their own text.
    @Suite("A capture of OCCT's output is safe beside another thread's export")
    struct ConcurrentDefaultMessengerCaptureTests {

        /// A thread that captures, and releases, until told to stop.
        private final class CapturingNeighbour: @unchecked Sendable {
            private let lock = NSLock()
            private var count = 0
            private var refused = 0
            private var stopping = false
            private var finished = false

            var captures: Int { lock.withLock { count } }
            var refusals: Int { lock.withLock { refused } }

            func start() {
                Thread.detachNewThread { [self] in
                    while !lock.withLock({ stopping }) {
                        let (_, output) = capturingOCCTOutput { usleep(50) }
                        lock.withLock {
                            count += 1
                            if output == nil { refused += 1 }
                        }
                    }
                    lock.withLock { finished = true }
                }
            }

            func stop() {
                lock.withLock { stopping = true }
                while !lock.withLock({ finished }) { usleep(1000) }
            }
        }

        @Test("STEP exports succeed, every one, while another thread captures without pause")
        func exportsSurviveAConcurrentCapture() throws {
            let box = try #require(Shape.box(width: 5, height: 5, depth: 5))
            let printersBefore = withoutConcurrentOCCTCapture { Messenger.defaultPrinterCount }

            let neighbour = CapturingNeighbour()
            neighbour.start()
            var failures: [String] = []
            var wrongPayloads = 0
            let exports = 300
            for _ in 0..<exports {
                do {
                    let data = try Exporter.stepData(shape: box)
                    if data.count < 5000 { wrongPayloads += 1 }
                } catch {
                    failures.append("\(error)")
                }
            }
            neighbour.stop()

            #expect(
                failures.isEmpty,
                "\(failures.count) of \(exports) exports failed; the first: \(failures.first ?? "")"
            )
            #expect(wrongPayloads == 0, "\(wrongPayloads) of \(exports) exports were cut short")
            // Without this the loop above proves nothing: a neighbour that never captured leaves
            // the exports alone whatever the bridge does.
            #expect(
                neighbour.captures >= exports,
                "the neighbour captured \(neighbour.captures) times during \(exports) exports")
            #expect(neighbour.refusals == 0, "\(neighbour.refusals) captures were refused")
            #expect(
                withoutConcurrentOCCTCapture { Messenger.defaultPrinterCount } == printersBefore,
                "the printers a message reaches are the ones there before the captures")
        }
    }

#endif
