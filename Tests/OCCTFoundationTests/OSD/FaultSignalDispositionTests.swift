import Foundation
import Testing

@testable import OCCTSwift

// Signals and `Process`: the bridge's handler is Apple-only, and neither wasm nor iOS can spawn.
#if os(macOS)
    import Darwin

    /// #3584: a fault in code that has nothing to do with OCCT, after a call that installed OCCT's
    /// signal handlers.
    ///
    /// OCCT's handler called `exit(1)` for a fault with no `OCC_CATCH_SIGNALS` block on its thread,
    /// so the system wrote no crash report. The bridge now hands such a fault to the action the
    /// process had before. It does the same for SIGINT, SIGHUP and SIGQUIT, which OCCT's handlers
    /// also took: Ctrl-C ended nothing, and the other two ended the process with status 1. Each case
    /// ends a process, so the parent re-runs this test runner, with the same executable and
    /// arguments minus any `--filter` or `--skip`, once per case.
    ///
    /// A fault inside one of OCCT's blocks is not covered here, since no public call raises one on
    /// purpose; `Scripts/repro/3584/` measures it with the other cases.
    @Suite("A fault outside OCCT once OCCT's signal handlers are installed")
    struct FaultSignalDispositionTests {

        private static let caseKey = "OCCTSWIFT_FAULT_SIGNAL_CASE"
        private static let childCase = ProcessInfo.processInfo.environment[caseKey]
        private static let faultAddress = 0x10

        /// The signal of a child case that is not a fault, with what the child does about it.
        ///
        /// "default:2" or "handler:2": SIGINT, SIGHUP or SIGQUIT, with the action the child gives it
        /// before its first bridge call. Nil for the fault cases.
        private static let notFaultCase: (kind: String, number: Int32)? = {
            guard let childCase else { return nil }
            let parts = childCase.split(separator: ":")
            guard parts.count == 2, let number = Int32(parts[1]) else { return nil }
            return (String(parts[0]), number)
        }()

        private enum End: Equatable {
            case exit(Int32)
            case signal(Int32)
        }

        private static func handler(of signal: Int32) -> Int {
            var action = sigaction()
            sigaction(signal, nil, &action)
            return unsafeBitCast(action.__sigaction_u.__sa_handler, to: Int.self)
        }

        /// The child: makes a call that installs the handlers, then raises the signal of its case.
        ///
        /// Reaching the end exits 0, which no parent expects.
        @Test(.enabled(if: FaultSignalDispositionTests.childCase != nil))
        func childFaults() throws {
            if let (kind, number) = Self.notFaultCase {
                // Whatever the parent passed down, the action before the first bridge call is
                // this one, and the signal can be delivered.
                if kind == "handler" {
                    signal(number) { _ in _exit(42) }
                } else {
                    signal(number, SIG_DFL)
                }
                var unblock = sigset_t()
                sigemptyset(&unblock)
                sigaddset(&unblock, number)
                pthread_sigmask(SIG_UNBLOCK, &unblock, nil)
            }
            if Self.childCase == "host-handler" {
                // The host's own handler, in place before the bridge's first call. Exit 42 also
                // shows that it got the original fault: a signal sent again has no address.
                var action = sigaction()
                action.sa_flags = SA_SIGINFO
                action.__sigaction_u.__sa_sigaction = { _, info, _ in
                    let expected = UnsafeMutableRawPointer(bitPattern: 0x10)
                    _exit(info?.pointee.si_addr == expected ? 42 : 44)
                }
                sigaction(SIGSEGV, &action, nil)
            }

            let before = Self.handler(of: SIGSYS)
            let box = try #require(Shape.box(width: 10, height: 10, depth: 10))
            let volume = try #require(box.volume)  // installs OCCT's handlers
            #expect(abs(volume - 1000) < 1e-6)
            // Without them every case below would end as expected for the wrong reason.
            if Self.handler(of: SIGSYS) == before { _exit(45) }

            if let (_, number) = Self.notFaultCase {
                raise(number)
                sleep(5)  // on a dispatch thread the signal can reach another thread first
            } else if Self.childCase == "raise" {
                raise(SIGSEGV)
                sleep(5)
            } else {
                UnsafeMutablePointer<Int>(bitPattern: Self.faultAddress)?.pointee = 1
            }
        }

        private static func run(_ childCase: String) throws -> End {
            var arguments: [String] = []
            var skipNext = false
            for argument in CommandLine.arguments.dropFirst() {
                if skipNext {
                    skipNext = false
                } else if argument == "--filter" || argument == "--skip" {
                    skipNext = true
                } else {
                    arguments.append(argument)
                }
            }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
            process.arguments = arguments + ["--filter", "FaultSignalDispositionTests"]
            var environment = ProcessInfo.processInfo.environment
            environment[caseKey] = childCase
            environment["SWIFT_BACKTRACE"] = "enable=no"
            process.environment = environment
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            return process.terminationReason == .exit
                ? .exit(process.terminationStatus) : .signal(process.terminationStatus)
        }

        // Not under `Scripts/tsan-stress.sh swift`, which sets `TSAN_OPTIONS`: a ThreadSanitizer
        // build re-executed without `DYLD_INSERT_LIBRARIES` aborts in every child.
        private static let canSpawn =
            childCase == nil && ProcessInfo.processInfo.environment["TSAN_OPTIONS"] == nil

        @Test(.enabled(if: FaultSignalDispositionTests.canSpawn))
        func aFaultInTheHostsCodeEndsTheProcessBySIGSEGV() throws {
            let end = try Self.run("store")
            #expect(end == .signal(SIGSEGV))
        }

        @Test(.enabled(if: FaultSignalDispositionTests.canSpawn))
        func aRaisedSignalIsNotLost() throws {
            let end = try Self.run("raise")
            #expect(end == .signal(SIGSEGV))
        }

        @Test(.enabled(if: FaultSignalDispositionTests.canSpawn))
        func aHandlerTheHostInstalledReceivesTheFault() throws {
            let end = try Self.run("host-handler")
            #expect(end == .exit(42))
        }

        /// Not faults, and not the bridge's to take: a bridge call used to turn Ctrl-C into nothing
        /// and the other two into exit status 1.
        @Test(
            .enabled(if: FaultSignalDispositionTests.canSpawn),
            arguments: [SIGINT, SIGHUP, SIGQUIT])
        func aSignalThatIsNotAFaultKeepsItsDefaultAction(number: Int32) throws {
            let end = try Self.run("default:\(number)")
            #expect(end == .signal(number), "\(String(cString: strsignal(number)))")
        }

        @Test(
            .enabled(if: FaultSignalDispositionTests.canSpawn),
            arguments: [SIGINT, SIGHUP, SIGQUIT])
        func aHandlerTheHostInstalledForASignalThatIsNotAFaultRuns(number: Int32) throws {
            let end = try Self.run("handler:\(number)")
            #expect(end == .exit(42), "\(String(cString: strsignal(number)))")
        }
    }
#endif
