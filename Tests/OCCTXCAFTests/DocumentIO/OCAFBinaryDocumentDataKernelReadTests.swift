import Foundation
import Testing

@testable import OCCTSwift

#if canImport(Darwin)
    import Darwin
#endif

// `.timeLimit` is not applied on WASI. The runner's single-threaded timer reports "Time limit was
// exceeded" for a body that finished in milliseconds, on every test that carries the trait and on
// none that does not (measured here: each load takes under 10 ms and the test still fails after
// exactly its limit). A hang on wasm is caught by the suite's wall-clock cap in
// `Scripts/run-wasm-tests.sh`. `Issue3100BuilderHangTests` records the same finding.
#if os(WASI)
    private let hangLimit: ConditionTrait = .enabled(if: true)
    private let longHangLimit: ConditionTrait = .enabled(if: true)
#else
    private let hangLimit: TimeLimitTrait = .timeLimit(.minutes(1))
    private let longHangLimit: TimeLimitTrait = .timeLimit(.minutes(2))
#endif

// #3489 (follow-up to #3486): four hazards in the document data of a binary OCAF file, past the
// storage sections the bridge walks, that only a kernel change can bound. Carried patches
// `0070` to `0072` fix three of them, and `0078` the fourth: label nesting.
//
//  - `0071`: the array and list attribute drivers allocate `last - first + 1` elements before they
//    check the record holds them. A record of a few dozen bytes asked for 1 to 17 GiB. On a 32-bit
//    wasm module that is the failure #3477 describes: the allocation fails and every later
//    allocation in the process fails with it. The drivers now compare the span against the bytes
//    left in the record, by division, so the count times the element size is never formed.
//  - `0070`: `BinObjMgt_Persistent::GetLabel` tested `tagCount * 4` for room, and a count of 2^29 or
//    more overflows that product to a value that passes, so the loop that follows ran 2^29 times or
//    more past the data. The shared size comparison now cannot overflow.
//  - `0072`: five `BinTools` set readers read the name of their table into a `char[255]` with an
//    unbounded `>>`. The shape section of a file is reached through any TOC entry named
//    `SHAPE_SECTION_POS`, at any offset, and a 4 KB token terminated the process.
//  - `0078`: `BinLDrivers_DocumentRetrievalDriver::ReadSubTree` recurses once per nested label, and
//    a file chooses its own depth: 20000 levels (a 320 KB file) overflowed the stack of a thread
//    with 8 MB, and 1000 overflow a 512 KB worker, which is what a Swift test runs on. The reader
//    now refuses a label nested more than 512 deep.
//
// The files are built here rather than shipped: `Blob` writes the layout
// `Scripts/repro/3489/ocaf.py` documents, which that script's `selftest` checks against a document
// the kernel itself saved. `recordedSpanLoads` is the control: a list and a byte array the builder
// wrote are read back with their values, so a builder that made files nothing reads could not pass
// for a fix.
//
// `v4.0.0-kernel.8` is the first asset to hold `0070` to `0072` and `0078`. All four classes below
// hang or kill the test process on a kernel without them.
//
// The nesting bound is a constant, 512 levels, and stack depth is a property of the thread: a
// thread with a stack under about 400 KB can still overflow below it. OCCT has no depth guard to
// follow. The first bound tried, 4096, passed on an 8 MB stack and killed this test's process.
//
// Not covered either: how much a refused record allocated for the drivers that free what they
// allocated before they fail (`NamedData`, `DimTol`, `NoteBinData`, `GraphNode`, `Scope`,
// `VisMaterial`). Nothing remains to measure once the call returns. `Scripts/repro/3489` logs the
// allocation itself, under the #3477 interposer, and shows each of those at 0 bytes with the patch.
@Suite("Binary OCAF document data is bounded by the file", .serialized)
struct OCAFBinaryDocumentDataKernelReadTests {

    // MARK: - The file builder

    /// Little endian pieces of a `BinOcaf` file, storage version 12.
    private enum Blob {
        static func int(_ value: Int) -> [UInt8] {
            var v = Int32(truncatingIfNeeded: value).littleEndian
            return withUnsafeBytes(of: &v) { Array($0) }
        }

        static func uint64(_ value: Int) -> [UInt8] {
            var v = UInt64(value).littleEndian
            return withUnsafeBytes(of: &v) { Array($0) }
        }

        static func ints(_ values: Int...) -> [UInt8] { values.flatMap { int($0) } }

        /// A length (in units) then the bytes: the storage layer's string.
        static func string(_ text: String, utf16: Bool = false) -> [UInt8] {
            if utf16 {
                let units = Array(text.utf16)
                return int(units.count) + units.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] }
            }
            return int(text.utf8.count) + Array(text.utf8)
        }

        /// The info section: object count, five strings, the application strings, the user-info lines.
        static func info(types: [String]) -> [UInt8] {
            var out = int(1)
            for text in ["12", "10/18/2026", "", "1"] { out += string(text) }
            out += string("", utf16: true) + string("") + string("", utf16: true)
            let lines =
                [
                    "FILE_FORMAT: BinOcaf", "REFERENCE_COUNTER: 0", "MODIFICATION_COUNTER: 1",
                    "START_TYPES",
                ] + types + ["END_TYPES"]
            out += int(lines.count)
            for line in lines { out += string(line) }
            return out
        }

        /// One table-of-contents entry; the name is padded to a multiple of four like `WriteTOC`.
        static func toc(_ name: String = ":", values: (Int, Int, Int) = (0, 0, 0)) -> [UInt8] {
            var padded = Array(name.utf8)
            padded += [UInt8](repeating: 0, count: (4 - padded.count % 4) % 4)
            return int(padded.count) + padded + uint64(values.0) + uint64(values.1)
                + uint64(values.2)
        }

        static func record(type: Int, id: Int = 1, payload: [UInt8]) -> [UInt8] {
            int(type) + int(id) + int(payload.count) + payload
        }

        /// A label: its size (itself included), the records, the end of attributes, the children.
        static func label(records: [[UInt8]] = [], children: [(tag: Int, label: [UInt8])] = [])
            -> [UInt8]
        {
            var body = records.flatMap { $0 } + int(-1)
            for child in children { body += int(child.tag) + child.label }
            body += int(-2)
            return uint64(8 + body.count) + body
        }

        /// The whole file: header, info, an empty comment section, then `data` from `edata`.
        static func file(types: [String], data: [UInt8]) -> [UInt8] {
            let info = info(types: types)
            let endOfInfo = 7 + 13 * 4 + info.count
            let afterComment = endOfInfo + 4
            let header = [
                0x0403_0201, 7, endOfInfo, endOfInfo, afterComment, -1, -1, -1, -1, -1, -1, -1,
                afterComment,
            ]
            return Array("BINFILE".utf8) + header.flatMap { int($0) } + info + int(0) + data
        }
    }

    private static let types = [
        "TDataStd_Integer", "TDF_Reference", "TDataStd_IntegerArray", "TDataStd_RealArray",
        "TDataStd_ExtStringArray", "TDataStd_ByteArray", "TDataStd_BooleanArray",
        "TDataStd_ReferenceArray", "TDataStd_IntegerList", "TDataStd_RealList",
        "TDataStd_BooleanList",
        // The shape section is read through this attribute's driver, which the driver table holds
        // only for a type the file names.
        "TNaming_NamedShape",
    ]

    /// The 1-based type number a record uses.
    private static func typeNumber(_ name: String) -> Int {
        guard let index = types.firstIndex(of: name) else { fatalError("no type \(name)") }
        return index + 1
    }

    /// A document with `records` on one label: TOC end marker, root tag, the label tree.
    private static func document(records: [[UInt8]]) -> [UInt8] {
        let root = Blob.label(children: [(1, Blob.label(records: records))])
        return Blob.file(types: types, data: Blob.toc() + Blob.int(0) + root)
    }

    private static func document(kind: String, payload: [UInt8]) -> [UInt8] {
        document(records: [Blob.record(type: typeNumber(kind), payload: payload)])
    }

    /// A document whose only TOC entries name a shape section holding `section`.
    private static func document(shapeSection section: [UInt8]) -> [UInt8] {
        func build(_ offset: Int) -> [UInt8] {
            Blob.file(
                types: types,
                data: Blob.toc("SHAPE_SECTION_POS:", values: (offset, section.count, 0))
                    + Blob.toc() + Blob.int(0)
                    + Blob.label(
                        children: [
                            (1, Blob.label(records: [Blob.record(type: 1, payload: Blob.int(7))]))
                        ]))
        }
        return build(build(0).count) + section
    }

    private func path(_ name: String) -> String {
        NSTemporaryDirectory() + "ocafdata_\(UUID().uuidString)_\(name)"
    }

    private func write(_ bytes: [UInt8]) throws -> String {
        let p = path("case.cbf")
        try #require(FileManager.default.createFile(atPath: p, contents: Data(bytes)), "write \(p)")
        return p
    }

    private func load(_ bytes: [UInt8]) throws -> (document: Document?, status: ReaderStatus) {
        let p = try write(bytes)
        defer { try? FileManager.default.removeItem(atPath: p) }
        return Document.loadOCAFSkippingPreOpenGuard(from: p)
    }

    #if canImport(Darwin)
        /// Counts the bytes the calling thread asks the allocator for, and no other thread's.
        ///
        /// The span test used to read `malloc_zone_statistics` before and after a load. That
        /// figure is the whole process: a suite running beside this one that held a few hundred
        /// megabytes across the load put them in the delta, and the test failed on a kernel with
        /// nothing wrong (two full runs in ten on a loaded machine).
        ///
        /// libmalloc calls the function `malloc_logger` points at on every `malloc`, `calloc`,
        /// `realloc` and `free`, on the thread that made the call, with the size requested. The
        /// logger here adds the size to a slot in thread-specific storage, and only a thread
        /// that is measuring has one, so what another thread allocates never reaches the count.
        /// It also counts what a load allocates and frees before it returns, which the heap
        /// statistics could not see.
        ///
        /// The logger must not allocate: it runs inside the allocator. It reads and writes
        /// thread-specific storage and nothing else, and the count is the slot's own pointer
        /// value, offset by one so a count of zero is not a null slot.
        private enum ThreadAllocationMeter {
            typealias Logger = @convention(c) (UInt32, UInt, UInt, UInt, UInt, UInt32) -> Void

            private static let key: pthread_key_t = {
                var key = pthread_key_t()
                pthread_key_create(&key, nil)
                return key
            }()

            /// libmalloc's `malloc_logger`, found by name: the symbol is exported and not declared
            /// in the SDK headers. `RTLD_DEFAULT` is -2.
            nonisolated(unsafe) private static let slot: UnsafeMutablePointer<Logger?>? = dlsym(
                UnsafeMutableRawPointer(bitPattern: -2), "malloc_logger")?
                .assumingMemoryBound(to: Logger?.self)

            /// A sanitizer runtime interposes `malloc` itself, so libmalloc's entry points and
            /// their logger are never reached and the meter would read zero for any load.
            static let isAvailable: Bool = {
                let process = UnsafeMutableRawPointer(bitPattern: -2)
                let sanitized =
                    dlsym(process, "__asan_init") != nil || dlsym(process, "__tsan_init") != nil
                return slot != nil && !sanitized
            }()

            /// A logger that was installed before this one (Malloc Stack Logging), still called.
            ///
            /// Read once, before this one is published.
            private static let previous: Logger? = slot?.pointee

            // `stack_logging_type_alloc` is 2 and `stack_logging_type_dealloc` 4. A `realloc` is
            // both, and carries its new size in the third argument where `malloc` and `calloc`
            // carry theirs in the second.
            private static let logger: Logger = { type, zone, second, third, result, skip in
                previous?(type, zone, second, third, result, skip)
                guard type & 2 != 0, let count = pthread_getspecific(key) else { return }
                let size = type & 4 != 0 ? third : second
                pthread_setspecific(
                    key, UnsafeRawPointer(bitPattern: UInt(bitPattern: count) &+ size))
            }

            /// Publishes the logger, once, and leaves it in place for the life of the process.
            ///
            /// It is never taken out again, deliberately. Every thread of the process reads
            /// `malloc_logger` on every allocation, with no lock, so putting the old value back
            /// races a thread that has tested the pointer and not yet called through it. The
            /// first version of this meter restored it after each measurement, and the whole
            /// test process died in CI at exactly that moment, between the end of one measuring
            /// test and the start of the next. Left in place, the logger costs a thread that is
            /// not measuring one thread-specific read per allocation.
            ///
            /// Everything the logger reads is initialised before the pointer is stored.
            private static let installed: Bool = {
                guard let slot else { return false }
                _ = key
                _ = previous
                slot.pointee = logger
                return true
            }()

            /// Runs `body` and returns its result with the bytes this thread requested in it.
            ///
            /// `body` must not suspend: a task that resumes on another thread leaves its count
            /// behind.
            static func measure<T>(_ body: () throws -> T) rethrows -> (value: T, bytes: Int) {
                _ = installed
                let outer = pthread_getspecific(key)
                pthread_setspecific(key, UnsafeRawPointer(bitPattern: 1))
                defer { pthread_setspecific(key, outer) }
                let value = try body()
                let count = pthread_getspecific(key)
                return (value, Int(UInt(bitPattern: count)) - 1)
            }
        }
    #endif

    // MARK: - Declared spans (patch 0071)

    /// One array or list attribute whose record declares a span far larger than it holds.
    ///
    /// `retained` is the size, in bytes, an unpatched kernel leaves allocated in the loaded
    /// document: the attribute keeps the array it allocated, or the list nodes it appended. It
    /// requests at least that much, and a temporary array besides in the cases that use one.
    private struct SpanCase: Sendable {
        let kind: String
        let span: Int
        let retained: Int
    }

    /// What the load of a refused record may request from the allocator: far below the 128 MiB
    /// or more every unpatched case requests, and far above the 3 MiB a load of one of these
    /// files was measured to request (the same figure for every case, to within 40 bytes).
    private static let requestLimit = 64 << 20

    private static let spanCases: [SpanCase] = [
        SpanCase(
            kind: "TDataStd_IntegerArray", span: 1 << 26, retained: (1 << 26) * 4),
        SpanCase(
            kind: "TDataStd_RealArray", span: 1 << 25, retained: (1 << 25) * 8),
        SpanCase(
            kind: "TDataStd_ByteArray", span: 1 << 27, retained: 1 << 27),
        SpanCase(
            kind: "TDataStd_ExtStringArray", span: 1 << 24, retained: (1 << 24) * 16),
        SpanCase(
            kind: "TDataStd_ReferenceArray", span: 1 << 25, retained: (1 << 25) * 8),
        SpanCase(
            kind: "TDataStd_BooleanArray", span: 1 << 30, retained: 1 << 27),
        SpanCase(
            kind: "TDataStd_IntegerList", span: 1 << 23, retained: (1 << 23) * 16),
        SpanCase(
            kind: "TDataStd_RealList", span: 1 << 23, retained: (1 << 23) * 16),
        SpanCase(
            kind: "TDataStd_BooleanList", span: 1 << 23, retained: (1 << 23) * 16),
    ]

    @Test(
        "A declared array or list span the record cannot hold is refused before it is allocated",
        longHangLimit)
    func declaredSpanIsBoundedByTheRecord() throws {
        for c in Self.spanCases {
            let bytes = Self.document(kind: c.kind, payload: Blob.ints(1, c.span))
            let result: (document: Document?, status: ReaderStatus)
            #if canImport(Darwin)
                if ThreadAllocationMeter.isAvailable {
                    // What this thread requested during the load, so a suite allocating beside
                    // this one is not in the figure. An unpatched kernel requests `retained`
                    // bytes or more.
                    let measured = try ThreadAllocationMeter.measure { try load(bytes) }
                    result = measured.value
                    #expect(
                        measured.bytes < Self.requestLimit,
                        "\(c.kind) span \(c.span): the load requested \(measured.bytes) bytes (unpatched: \(c.retained) or more)"
                    )
                } else {
                    // No byte figure in a sanitizer build: the allocator never reaches the
                    // meter, so the bound goes unasserted here and only the load and its status
                    // are checked. The run says so itself, since the meter's control test below
                    // is reported as skipped on the same condition.
                    result = try load(bytes)
                }
            #else
                result = try load(bytes)
            #endif
            #expect(
                result.document != nil, "\(c.kind): the file still loads (the attribute is skipped)"
            )
            #expect(result.status == .ok, "\(c.kind): got \(result.status)")
            withExtendedLifetime(result.document) {}
        }
    }

    #if canImport(Darwin)
        /// A thread that allocates and frees a mebibyte at a time until told to stop.
        private final class AllocatingNeighbour: @unchecked Sendable {
            private let lock = NSLock()
            private var count = 0
            private var stopping = false
            private var finished = false

            var rounds: Int { lock.withLock { count } }

            func start() {
                Thread.detachNewThread { [self] in
                    while !lock.withLock({ stopping }) {
                        free(malloc(1 << 20))
                        lock.withLock { count += 1 }
                    }
                    lock.withLock { finished = true }
                }
            }

            func stop() {
                lock.withLock { stopping = true }
                while !lock.withLock({ finished }) { usleep(1000) }
            }
        }

        /// The control for the measurement the span test rests on.
        ///
        /// The neighbour requests 64 MiB or more while this thread requests exactly 10 MiB. A
        /// meter that read the process, as the heap statistics did, reports both; one that is
        /// not reached by the allocator reports none.
        @Test(
            "The allocation meter counts what this thread requests and not what another does",
            .enabled(if: ThreadAllocationMeter.isAvailable))
        func meterCountsTheCallingThreadOnly() {
            let neighbour = AllocatingNeighbour()
            neighbour.start()
            defer { neighbour.stop() }
            let mebibyte = 1 << 20
            let measured = ThreadAllocationMeter.measure { () -> Int in
                let before = neighbour.rounds
                let first = malloc(3 * mebibyte)
                let second = calloc(2, mebibyte)
                let third = realloc(first, 5 * mebibyte)
                while neighbour.rounds < before + 64 { usleep(1000) }
                free(second)
                free(third)
                return neighbour.rounds - before
            }
            #expect(measured.value >= 64, "the neighbour allocated during the measurement")
            #expect(measured.bytes >= 10 * mebibyte, "counted \(measured.bytes) bytes")
            #expect(
                measured.bytes < 10 * mebibyte + (64 << 10),
                "counted \(measured.bytes) bytes, so another thread's are in it")
        }
    #endif

    @Test(
        "A span the record does hold loads, so the bound is not a refusal of every array")
    func recordedSpanLoads() throws {
        // The list and the byte array are read back through the document; the rest load. Tag 0 is
        // the document's Main label (`getLabelForTag`), 0:1, which is the child with tag 1 of the
        // root that `document(records:)` writes the records on.
        let list = try load(
            Self.document(kind: "TDataStd_IntegerList", payload: Blob.ints(1, 2, 5, 6)))
        let listed = try #require(list.document)
        #expect(list.status == .ok)
        #expect(listed.integerList(tag: 0) == [5, 6])

        let bytes = try load(
            Self.document(
                kind: "TDataStd_ByteArray", payload: Blob.ints(1, 4) + Array("abcd".utf8) + [0]))
        let bytesDoc = try #require(bytes.document)
        #expect(bytes.status == .ok)
        #expect(bytesDoc.byteArray(tag: 0) == Array("abcd".utf8))

        let others: [(kind: String, payload: [UInt8])] = [
            ("TDataStd_IntegerArray", Blob.ints(1, 3, 10, 20, 30) + [0]),
            ("TDataStd_RealArray", Blob.ints(1, 1) + [UInt8](repeating: 0, count: 8) + [0]),
            ("TDataStd_BooleanArray", Blob.ints(1, 11) + [0x24, 0x00]),
        ]
        for v in others {
            let (doc, status) = try load(Self.document(kind: v.kind, payload: v.payload))
            #expect(doc != nil && status == .ok, "\(v.kind): got \(status)")
        }
    }

    #if arch(wasm32)
        @Test(
            "A span no 32-bit address space can hold does not poison the allocator")
        func spanPastTheAddressSpace() throws {
            for kind in [
                "TDataStd_IntegerArray", "TDataStd_RealArray", "TDataStd_ByteArray",
                "TDataStd_ExtStringArray", "TDataStd_ReferenceArray", "TDataStd_BooleanArray",
            ] {
                let (doc, status) = try load(
                    Self.document(kind: kind, payload: Blob.ints(1, Int(Int32.max))))
                #expect(doc != nil && status == .ok, "\(kind): got \(status)")
                // The failure #3477 describes: a refused allocation leaves every later one failing.
                #expect(Shape.box(width: 1, height: 1, depth: 1) != nil, "\(kind): allocator")
            }
        }
    #endif

    // MARK: - Tag counts (patch 0070)

    @Test(
        "A label with a tag count the record cannot hold returns",
        hangLimit)
    func tagCountIsBoundedByTheRecord() throws {
        // `count * 4` wraps from 2^29: to Int32.min, to 0 at 2^30, and to -4 at Int32.max. Each
        // passed the old test for room, and the loop then ran `count` times past the data.
        let reference = Self.typeNumber("TDF_Reference")
        for count in [1 << 20, 1 << 28, 1 << 29, 1 << 30, Int(Int32.max), -1] {
            let bytes = Self.document(records: [
                Blob.record(type: reference, payload: Blob.ints(count))
            ])
            let (doc, status) = try load(bytes)
            #expect(doc != nil && status == .ok, "tag count \(count): got \(status)")
        }
        // Control: no tags, and a tag list that is there in full.
        for payload in [Blob.ints(0), Blob.ints(2, 1, 1)] {
            let (doc, status) = try load(
                Self.document(records: [Blob.record(type: reference, payload: payload)]))
            #expect(doc != nil && status == .ok, "tag list \(payload.count) bytes: got \(status)")
        }
    }

    // MARK: - Label nesting (patch 0078)

    /// `depth` labels nested one inside the next, the innermost holding `innermost`.
    ///
    /// Built level by level, not through `Blob.label`, which copies the child at every level and
    /// is quadratic. Each level is its size (itself included), the end of attributes, a child with
    /// tag 1, the child, and the end of children.
    private static func nestedLabels(depth: Int, innermost: [UInt8]) -> [UInt8] {
        var sizes: [Int] = []
        var size = innermost.count
        for _ in 0..<depth {
            size += 8 + 4 + 4 + 4
            sizes.append(size)
        }
        var out: [UInt8] = []
        out.reserveCapacity(size)
        for s in sizes.reversed() { out += Blob.uint64(s) + Blob.int(-1) + Blob.int(1) }
        out += innermost
        for _ in 0..<depth { out += Blob.int(-2) }
        return out
    }

    private static func document(nestedTo depth: Int) -> [UInt8] {
        let leaf = Blob.label(records: [
            Blob.record(type: typeNumber("TDataStd_Integer"), payload: Blob.ints(7))
        ])
        let root =
            Blob.uint64(0) + Blob.int(-1) + Blob.int(1)
            + nestedLabels(depth: depth, innermost: leaf) + Blob.int(-2)
        // The root's size field counts everything after it, itself included.
        var sized = root
        sized.replaceSubrange(0..<8, with: Blob.uint64(root.count))
        return Blob.file(types: types, data: Blob.toc() + Blob.int(0) + sized)
    }

    @Test(
        "A document nested far past any real one is refused, not read until the stack is gone",
        hangLimit)
    func labelNestingIsBounded() throws {
        // 20000 levels is a 320 KB file and overflowed the 8 MB stack of the thread that read it.
        for depth in [600, 5000, 20000] {
            let (_, status) = try load(Self.document(nestedTo: depth))
            #expect(status == .unrecognizedFileFormat, "nested \(depth) deep: got \(status)")
        }
        // Control: shallower than the bound, still loads.
        for depth in [1, 100, 400] {
            let (doc, status) = try load(Self.document(nestedTo: depth))
            #expect(doc != nil && status == .ok, "nested \(depth) deep: got \(status)")
        }
    }

    // MARK: - Table names (patch 0072)

    private static let shapeHeader = Array(
        "SHAPE_SECTION\nOpen CASCADE Topology V4, (c) Open Cascade\n".utf8)

    /// The tables a shape section holds, in the order the reader takes them, each empty.
    private static let shapeTables: [(name: String, text: String)] = [
        ("Locations", "Locations 0\n"), ("Curve2ds", "Curve2ds 0\n"), ("Curves", "Curves 0\n"),
        ("Polygon3D", "Polygon3D 0\n"), ("PolygonOnTriangulations", "PolygonOnTriangulations 0\n"),
        ("Surfaces", "Surfaces 0\n"), ("Triangulations", "Triangulations 0\n\n"),
        ("TShapes", ""),
    ]

    @Test(
        "A table name longer than the reader's buffer is refused, not written past it",
        hangLimit)
    func tableNameTokenIsBoundedByTheBuffer() throws {
        // Five of the eight tables read their own name into a 255 byte buffer: the ones named here.
        for name in ["Locations", "Curve2ds", "Curves", "Surfaces", "TShapes"] {
            let at = try #require(Self.shapeTables.firstIndex { $0.name == name })
            let before = Self.shapeTables[..<at].flatMap { Array($0.text.utf8) }
            for size in [4096, 1 << 16] {
                let section = Self.shapeHeader + before + [UInt8](repeating: 0x41, count: size)
                let (doc, status) = try load(Self.document(shapeSection: section))
                #expect(doc != nil, "\(size) byte token as the name of \(name): \(status)")
            }
        }
    }

    @Test(
        "A megabyte table name returns",
        hangLimit)
    func megabyteTableName() throws {
        let section = Self.shapeHeader + [UInt8](repeating: 0x41, count: 1 << 20)
        let (doc, status) = try load(Self.document(shapeSection: section))
        #expect(doc != nil, "got \(status)")
    }
}
