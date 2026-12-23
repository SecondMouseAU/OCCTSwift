import OCCTBridge
import OCCTPlatform

/// Export shapes to various file formats.
///
/// ## Thread safety
///
/// `writeSTEP` and `writeIGES` are **already serialized inside the bridge** against
/// each other and against `Shape.load(from:)` / `Document.loadSTEP`, because OCCT
/// routes every data-exchange operation through process-global state. Calling them
/// concurrently is safe and gains nothing: they take a process-wide lock for the
/// whole call. Wrapping them in `OCCTSerial.withLock` is harmless but redundant.
///
/// The mesh and BREP writers carry no such lock, so the usual advice applies to
/// them: give each thread its own `Shape.deepCopy()`. See `OCCTSerialQueue.swift`
/// and docs/thread-safety.md.
///
/// ## Supported Formats
///
/// - **STL**: Standard Tessellation Language - for 3D printing
/// - **STEP**: Standard for Exchange of Product Data - for CAD interoperability
///
/// ## STL Export
///
/// ```swift
/// let shape = Shape.box(width: 10, height: 5, depth: 3)!
/// try Exporter.writeSTL(
///     shape: shape,
///     to: URL(fileURLWithPath: "box.stl"),
///     deflection: 0.05
/// )
/// ```
///
/// ## STEP Export
///
/// ```swift
/// try Exporter.writeSTEP(
///     shape: trackAssembly,
///     to: URL(fileURLWithPath: "track.step"),
///     name: "TrackSection"
/// )
/// ```
public enum Exporter {

    // MARK: - STL Export

    /// Export errors.
    public enum ExportError: Error, LocalizedError {
        case exportFailed(String)
        case invalidPath
        case invalidShape
        /// The export was cancelled cooperatively via `ImportProgress.shouldCancel()`.
        case cancelled
        /// OCCT's writer refused the transfer or the write, and this is the reason it gave
        /// (#1644).
        ///
        /// Thrown instead of ``exportFailed(_:)`` by the STEP writers, so a caller can tell a
        /// write-permission failure from a shape OCCT could not transfer. A function that runs
        /// both a transfer and a write reports the status of the step that failed. `status` is
        /// ``IOStatus/notReached`` when neither step ran.
        ///
        /// ```swift
        /// catch Exporter.ExportError.writeFailed(let path, .fail) { /* the write itself failed */ }
        /// ```
        case writeFailed(path: String, status: IOStatus)

        public var errorDescription: String? {
            switch self {
            case .exportFailed(let message):
                return "Export failed: \(message)"
            case .invalidPath:
                return "Invalid file path"
            case .invalidShape:
                return "Shape is invalid or empty"
            case .cancelled:
                return "Export cancelled"
            case .writeFailed(let path, let status):
                return "Export to \(path) failed: \(status)"
            }
        }
    }

    /// Enforce the validity precondition every `Shape`-taking writer in this file shares.
    ///
    /// The shape must be a topologically valid `TopoDS_Shape`, and the destination path must be
    /// non-empty. Centralizing the two-line check stops a new overload from silently dropping it
    /// the way eight of fifteen did (#1226). `writeBREP(allowInvalid:)` is the one deliberate
    /// exception and does not call this, since BREP is OCCT's lossless native format and does not
    /// require a valid shape to serialize.
    private static func validateExportInputs(shape: Shape, url: URL) throws {
        guard shape.isValid else {
            throw ExportError.invalidShape
        }
        guard !url.path.isEmpty else {
            throw ExportError.invalidPath
        }
    }

    /// Write via a UUID-named temporary file, read the result back, then remove it.
    ///
    /// OCCT's writers take a file path, not an in-memory buffer, so every `*Data` convenience
    /// (`stlData`, `stepData`, `igesData`, `brepData`) needs this same "write to a temp file, read
    /// it back as `Data`, clean up" round trip. Centralizing it stops a new `*Data` overload from
    /// reimplementing the same five statements with its own extension and write call (#1230).
    ///
    /// - Parameters:
    ///   - ext: File extension for the temp file, no leading dot (e.g. `"stl"`).
    ///   - write: Writes the shape to the given temp URL. Any error propagates; the temp file is
    ///     always removed afterward regardless of whether `write` succeeds.
    /// - Returns: The written file's contents.
    /// - Throws: Whatever `write` throws, or a file-system error if the temp file cannot be read
    ///   back after `write` succeeds.
    private static func dataViaTempFile(
        extension ext: String, write: (URL) throws -> Void
    ) throws -> Data {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(ext)

        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        try write(tempURL)
        return try Data(contentsOf: tempURL)
    }

    /// Export a shape to STL format for 3D printing.
    ///
    /// - Parameters:
    ///   - shape: The shape to export
    ///   - url: Destination file URL (should end in .stl)
    ///   - deflection: Tessellation quality - smaller = finer mesh (default: 0.1)
    ///     A value below `1e-7`, a negative one, or NaN is refused (#2879).
    ///   - ascii: If true, write ASCII STL; if false, write binary (default: false)
    ///
    /// - Throws: `ExportError` if export fails
    ///
    /// ## Deflection Guidelines
    ///
    /// | Use Case | Deflection | Notes |
    /// |----------|------------|-------|
    /// | Preview | 0.5 | Fast, low detail |
    /// | FDM printing | 0.1 | Good for 0.2mm layers |
    /// | High detail FDM | 0.05 | For 0.1mm layers |
    /// | SLA printing | 0.02 | High detail |
    ///
    /// ## Example
    ///
    /// ```swift
    /// let rail = Shape.sweep(profile: railProfile, along: trackPath)
    ///
    /// // For 3D printing
    /// try Exporter.writeSTL(
    ///     shape: rail,
    ///     to: documentsURL.appendingPathComponent("rail.stl"),
    ///     deflection: 0.05
    /// )
    /// ```
    public static func writeSTL(
        shape: Shape,
        to url: URL,
        deflection: Double = 0.1,
        ascii: Bool = false
    ) throws {
        try validateExportInputs(shape: shape, url: url)

        let path = url.path
        let success = OCCTExportSTLWithMode(shape.handle, path, deflection, ascii)
        if !success {
            throw ExportError.exportFailed("STL export to \(url.lastPathComponent) failed")
        }
    }

    /// Export a shape to STL and return the data.
    ///
    /// - Parameters:
    ///   - shape: The shape to export
    ///   - deflection: Tessellation quality
    ///     A value below `1e-7`, a negative one, or NaN is refused (#2879).
    ///
    /// - Returns: STL file data
    /// - Throws: `ExportError` if export fails
    ///
    /// Useful for sharing without writing to disk:
    ///
    /// ```swift
    /// let data = try Exporter.stlData(shape: myShape)
    /// // Share via AirDrop, email, etc.
    /// ```
    public static func stlData(
        shape: Shape,
        deflection: Double = 0.1
    ) throws -> Data {
        try dataViaTempFile(extension: "stl") { tempURL in
            try writeSTL(shape: shape, to: tempURL, deflection: deflection)
        }
    }

    // MARK: - STEP Export

    /// Export a shape to STEP format for CAD interoperability.
    ///
    /// STEP (Standard for the Exchange of Product Data) is the industry
    /// standard format for exchanging CAD data between different software.
    ///
    /// - Parameters:
    ///   - shape: The shape to export
    ///   - url: Destination file URL (should end in .step or .stp)
    ///   - name: Optional product name. It is written as the `PRODUCT` entity's id and name
    ///     exactly as given; without it OCCT writes its own translator name with a number.
    ///
    /// - Throws: `ExportError` if export fails
    ///
    /// ## Use Cases
    ///
    /// - Import into Fusion 360, SolidWorks, FreeCAD
    /// - CNC machining workflows
    /// - Archiving exact geometry (not tessellated)
    ///
    /// ## Example
    ///
    /// ```swift
    /// let turnout = buildTurnoutAssembly()
    ///
    /// try Exporter.writeSTEP(
    ///     shape: turnout,
    ///     to: projectURL.appendingPathComponent("turnout_8.step"),
    ///     name: "Number8Turnout"
    /// )
    /// ```
    ///
    /// ## Notes
    ///
    /// - STEP preserves exact B-Rep geometry (not tessellated)
    /// - File sizes are typically larger than STL
    /// - Includes topological information (faces, edges, vertices)
    /// - OCCT prints a `Statistics on Transfer (Write)` block to standard output on every STEP
    ///   write, as `Message_Info` messages through its default messenger. It is the host's to
    ///   silence, and ``Messenger/setDefaultTraceLevel(_:)`` does it without losing any warning
    ///   or failure.
    public static func writeSTEP(
        shape: Shape,
        to url: URL,
        name: String? = nil
    ) throws {
        try validateExportInputs(shape: shape, url: url)

        let path = url.path
        var status = OCCTReturnStatusNotReached
        let success: Bool
        if let name = name {
            success = OCCTExportSTEPWithName(shape.handle, path, name, &status)
        } else {
            success = OCCTExportSTEP(shape.handle, path, &status)
        }

        if !success {
            throw ExportError.writeFailed(path: path, status: IOStatus(status))
        }
    }

    /// Export a shape to STEP with progress + cancellation.
    ///
    /// - Throws: `ExportError.cancelled` if cancelled cooperatively, `ExportError.exportFailed`
    ///   on other failure, `ExportError.invalidShape` / `.invalidPath` on bad inputs.
    public static func writeSTEP(
        shape: Shape,
        to url: URL,
        progress: ImportProgress?
    ) throws {
        try writeWithProgress(
            shape: shape,
            to: url,
            progress: progress,
            formatName: "STEP",
            bridgeCall: { handle, path, ctx, cancelled, status in
                OCCTExportSTEPProgress(handle, path, ctx, &cancelled, &status)
            }
        )
    }

    /// Export a shape to IGES with progress + cancellation.
    public static func writeIGES(
        shape: Shape,
        to url: URL,
        progress: ImportProgress?
    ) throws {
        try writeWithProgress(
            shape: shape,
            to: url,
            progress: progress,
            formatName: "IGES",
            // IGES's writer produces no IFSelect_ReturnStatus, so this leaves `status` at
            // OCCTReturnStatusNotReached and writeWithProgress falls back to `.exportFailed`.
            bridgeCall: { handle, path, ctx, cancelled, _ in
                OCCTExportIGESProgress(handle, path, ctx, &cancelled)
            }
        )
    }

    /// Shared dispatch for progress-enabled exporters.
    ///
    /// Validates inputs, invokes the OCCT bridge with an optional `ImportProgress` callback,
    /// then translates the `cancelled` flag and `Bool` result into the standard three
    /// `ExportError` cases. The two public overloads (`writeSTEP` / `writeIGES` with progress)
    /// only differ in the bridge symbol and the format name embedded in the failure message.
    private static func writeWithProgress(
        shape: Shape,
        to url: URL,
        progress: ImportProgress?,
        formatName: String,
        bridgeCall: (
            OCCTShapeRef, String, UnsafePointer<OCCTImportProgress>?, inout Bool,
            inout OCCTReturnStatus
        ) -> Bool
    ) throws {
        try validateExportInputs(shape: shape, url: url)
        let path = url.path

        var cancelled: Bool = false
        var status = OCCTReturnStatusNotReached
        let success: Bool = withImportProgress(progress) { ctx in
            bridgeCall(shape.handle, path, ctx, &cancelled, &status)
        }
        if cancelled { throw ExportError.cancelled }
        if !success {
            // A format whose writer produces no IFSelect_ReturnStatus (IGES here) leaves status
            // at notReached, and keeps the format-naming message it always had (#1644).
            if status == OCCTReturnStatusNotReached {
                throw ExportError.exportFailed(
                    "\(formatName) export to \(url.lastPathComponent) failed")
            }
            throw ExportError.writeFailed(path: path, status: IOStatus(status))
        }
    }

    /// Export a shape to STEP and return the data.
    ///
    /// - Parameters:
    ///   - shape: The shape to export
    ///   - name: Optional name for the shape
    ///
    /// - Returns: STEP file data
    /// - Throws: `ExportError` if export fails
    public static func stepData(
        shape: Shape,
        name: String? = nil
    ) throws -> Data {
        try dataViaTempFile(extension: "step") { tempURL in
            try writeSTEP(shape: shape, to: tempURL, name: name)
        }
    }

    // MARK: - IGES Export (v0.10.0)

    /// Export a shape to IGES format.
    ///
    /// IGES (Initial Graphics Exchange Specification) is a legacy CAD format
    /// still commonly used in manufacturing and older CAD systems.
    ///
    /// - Parameters:
    ///   - shape: The shape to export
    ///   - url: Destination file URL (should end in .igs or .iges)
    ///
    /// - Throws: `ExportError` if export fails
    ///
    /// A shape carrying a face with no surface throws `ExportError.invalidShape`, on this overload and
    /// on every other IGES one. `IGESControl_Writer::AddShape` runs a shape processor first, and the
    /// one operation it enables, `DirectFaces`, dereferences each face's surface handle with no null
    /// test, which took the process down rather than failing (#2777). Such a face is not
    /// constructible through this API but a `.brep` file carries one exactly. STEP export is
    /// unaffected: OCCT's STEP writer screens the same face itself.
    ///
    /// ## Use Cases
    ///
    /// - Legacy CAD system compatibility
    /// - CNC machines with IGES-only post processors
    /// - Exchanging data with older software
    public static func writeIGES(
        shape: Shape,
        to url: URL
    ) throws {
        try validateExportInputs(shape: shape, url: url)

        let path = url.path
        let success = OCCTExportIGES(shape.handle, path)
        if !success {
            throw ExportError.exportFailed("IGES export to \(url.lastPathComponent) failed")
        }
    }

    /// Export a shape to IGES and return the data.
    public static func igesData(shape: Shape) throws -> Data {
        try dataViaTempFile(extension: "igs") { tempURL in
            try writeIGES(shape: shape, to: tempURL)
        }
    }

    // MARK: - IGES Export Expansion (v0.59.0)

    /// Export a shape to IGES with a specific unit.
    ///
    /// - Parameters:
    ///   - shape: The shape to export
    ///   - url: Destination file URL
    ///   - unit: Unit string ("MM", "IN", "M", "FT", etc.)
    /// - Throws: `ExportError` if export fails
    public static func writeIGES(shape: Shape, to url: URL, unit: String) throws {
        try validateExportInputs(shape: shape, url: url)
        let path = url.path
        if !OCCTExportIGESWithUnit(shape.handle, path, unit) {
            throw ExportError.exportFailed("IGES export with unit \(unit) failed")
        }
    }

    /// Export a shape to IGES in BRep mode (exact geometry, not tessellated faces).
    ///
    /// - Throws: `ExportError` if export fails
    public static func writeIGESBRep(shape: Shape, to url: URL) throws {
        try validateExportInputs(shape: shape, url: url)
        let path = url.path
        if !OCCTExportIGESBRepMode(shape.handle, path) {
            throw ExportError.exportFailed("IGES BRep export failed")
        }
    }

    /// Export multiple shapes to a single IGES file.
    ///
    /// Every shape must be valid, matching the single-shape `writeIGES` overloads: this function
    /// used to rely on the bridge's own per-shape `BRepCheck_Analyzer` check, which silently
    /// dropped an invalid shape from the file rather than rejecting the call (#1226). Filtering
    /// out bad geometry client-side, rather than failing fast, is not a contract this file uses
    /// anywhere else, so an invalid shape here now throws `.invalidShape` before anything is
    /// written, the same as every other overload.
    ///
    /// - Throws: `ExportError` if export fails
    public static func writeIGES(shapes: [Shape], to url: URL) throws {
        guard shapes.allSatisfy({ $0.isValid }) else {
            throw ExportError.invalidShape
        }
        let path = url.path
        guard !path.isEmpty else { throw ExportError.invalidPath }
        var handles: [OCCTShapeRef?] = shapes.map { $0.handle }
        defer { withExtendedLifetime(shapes) {} }
        let success = handles.withUnsafeMutableBufferPointer { buffer in
            OCCTExportIGESMultiShape(buffer.baseAddress, Int32(buffer.count), path)
        }
        if !success {
            throw ExportError.exportFailed("IGES multi-shape export failed")
        }
    }

    // MARK: - PLY Export Expansion (v0.59.0)

    /// Export a shape to PLY with control over normals, colors, and texture coordinates.
    ///
    /// - Throws: `ExportError` if export fails
    public static func writePLY(
        shape: Shape, to url: URL, deflection: Double,
        normals: Bool = true, colors: Bool = false, texCoords: Bool = false
    ) throws {
        try validateExportInputs(shape: shape, url: url)
        let path = url.path
        if !OCCTExportPLYWithOptions(shape.handle, path, deflection, normals, colors, texCoords) {
            throw ExportError.exportFailed("PLY export with options failed")
        }
    }

    // MARK: - BREP Export (v0.10.0)

    /// Export a shape to OCCT's native BREP format.
    ///
    /// BREP is OCCT's native format for exact B-Rep geometry. Benefits:
    /// - Preserves full precision of the geometry
    /// - Fast read/write (no format conversion)
    /// - Includes all topological information
    /// - Can optionally include triangulation data
    ///
    /// - Parameters:
    ///   - shape: The shape to export
    ///   - url: Destination file URL (should end in .brep)
    ///   - withTriangles: Include triangulation data (default: true)
    ///   - withNormals: Include normals with triangulation (default: false)
    ///   - allowInvalid: When `true`, skip the `shape.isValid` pre-check and
    ///     serialize the shape as-is. BREP is OCCT's lossless native format and
    ///     `BRepTools::Write` does not require a topologically valid shape, so an
    ///     in-progress reconstruction (a compound of loose analytic faces, possibly
    ///     with a few invalid faces) can be persisted and later loaded for
    ///     measurement / diagnostics. Defaults to `false` (the validity gate,
    ///     matching the other exporters).
    ///
    /// - Throws: `ExportError` if export fails
    ///
    /// ```swift
    /// let box = Shape.box(width: 10, height: 20, depth: 30)!
    /// try Exporter.writeBREP(shape: box, to: URL(fileURLWithPath: "/tmp/box.brep"))
    ///
    /// // Persist an in-progress reconstruction that has not been healed yet.
    /// try Exporter.writeBREP(shape: partialCompound,
    ///                        to: URL(fileURLWithPath: "/tmp/wip.brep"),
    ///                        allowInvalid: true)
    /// ```
    ///
    /// ## Use Cases
    ///
    /// - Fast caching of intermediate geometry results
    /// - Debugging geometry issues
    /// - Archiving exact geometry for later processing
    public static func writeBREP(
        shape: Shape,
        to url: URL,
        withTriangles: Bool = true,
        withNormals: Bool = false,
        allowInvalid: Bool = false
    ) throws {
        guard allowInvalid || shape.isValid else {
            throw ExportError.invalidShape
        }

        let path = url.path
        guard !path.isEmpty else {
            throw ExportError.invalidPath
        }

        let success = OCCTExportBREPWithTriangles(shape.handle, path, withTriangles, withNormals)
        if !success {
            throw ExportError.exportFailed("BREP export to \(url.lastPathComponent) failed")
        }
    }

    /// Export a shape to BREP and return the data.
    public static func brepData(
        shape: Shape,
        withTriangles: Bool = true,
        withNormals: Bool = false
    ) throws -> Data {
        try dataViaTempFile(extension: "brep") { tempURL in
            try writeBREP(
                shape: shape, to: tempURL, withTriangles: withTriangles, withNormals: withNormals)
        }
    }

    // MARK: - OBJ Export (v0.17.0)

    /// Export a shape to OBJ format.
    ///
    /// OBJ (Wavefront) is a widely supported mesh format for 3D visualization
    /// and modeling applications.
    ///
    /// - Parameters:
    ///   - shape: The shape to export
    ///   - url: Destination file URL (should end in .obj)
    ///   - deflection: Tessellation quality - smaller = finer mesh (default: 0.1)
    ///     A value below `1e-7`, a negative one, or NaN is refused (#2879).
    ///
    /// - Throws: `ExportError` if export fails
    public static func writeOBJ(
        shape: Shape,
        to url: URL,
        deflection: Double = 0.1
    ) throws {
        try validateExportInputs(shape: shape, url: url)

        let path = url.path
        let success = OCCTExportOBJ(shape.handle, path, deflection)
        if !success {
            throw ExportError.exportFailed("OBJ export to \(url.lastPathComponent) failed")
        }
    }

    // MARK: - PLY Export (v0.17.0)

    /// Export a shape to PLY format (Stanford Polygon Format).
    ///
    /// PLY is a simple mesh format commonly used for 3D scanning data
    /// and point cloud applications.
    ///
    /// - Parameters:
    ///   - shape: The shape to export
    ///   - url: Destination file URL (should end in .ply)
    ///   - deflection: Tessellation quality - smaller = finer mesh (default: 0.1)
    ///     A value below `1e-7`, a negative one, or NaN is refused (#2879).
    ///
    /// - Throws: `ExportError` if export fails
    public static func writePLY(
        shape: Shape,
        to url: URL,
        deflection: Double = 0.1
    ) throws {
        try validateExportInputs(shape: shape, url: url)

        let path = url.path
        let success = OCCTExportPLY(shape.handle, path, deflection)
        if !success {
            throw ExportError.exportFailed("PLY export to \(url.lastPathComponent) failed")
        }
    }

    // MARK: - STEP Export with Model Type (v0.58.0)

    /// Export a shape to STEP with a specific model type.
    ///
    /// - Parameters:
    ///   - shape: The shape to export
    ///   - url: Destination file URL
    ///   - modelType: STEP representation type
    /// - Throws: `ExportError` if export fails
    public static func writeSTEP(shape: Shape, to url: URL, modelType: StepModelType) throws {
        try validateExportInputs(shape: shape, url: url)
        let path = url.path
        var status = OCCTReturnStatusNotReached
        if !OCCTExportSTEPWithMode(shape.handle, path, modelType.rawValue, &status) {
            throw ExportError.writeFailed(path: path, status: IOStatus(status))
        }
    }

    /// Export a shape to STEP with a specific model type and tolerance.
    ///
    /// - Parameters:
    ///   - shape: The shape to export
    ///   - url: Destination file URL
    ///   - modelType: STEP representation type
    ///   - tolerance: Geometric tolerance for the transfer
    /// - Throws: `ExportError` if export fails
    public static func writeSTEP(
        shape: Shape, to url: URL, modelType: StepModelType, tolerance: Double
    ) throws {
        try validateExportInputs(shape: shape, url: url)
        let path = url.path
        var status = OCCTReturnStatusNotReached
        if !OCCTExportSTEPWithModeAndTolerance(
            shape.handle, path, modelType.rawValue, tolerance, &status)
        {
            throw ExportError.writeFailed(path: path, status: IOStatus(status))
        }
    }

    /// Export a shape to STEP with duplicate entity cleanup.
    ///
    /// This merges duplicate geometric entities during export, reducing file size.
    ///
    /// - Parameters:
    ///   - shape: The shape to export
    ///   - url: Destination file URL
    ///   - modelType: STEP representation type (default: .asIs)
    /// - Throws: `ExportError` if export fails
    public static func writeSTEPCleanDuplicates(
        shape: Shape, to url: URL, modelType: StepModelType = .asIs
    ) throws {
        try validateExportInputs(shape: shape, url: url)
        let path = url.path
        var status = OCCTReturnStatusNotReached
        if !OCCTExportSTEPCleanDuplicates(shape.handle, path, modelType.rawValue, &status) {
            throw ExportError.writeFailed(path: path, status: IOStatus(status))
        }
    }

    // MARK: - Instanced Assembly STEP Export (#173)

    /// Write an XCAF `Document` as a **product-structured STEP assembly**.
    ///
    /// Unlike `writeSTEP(shape:to:)`, which flattens geometry, this preserves the document's
    /// assembly tree: each unique part label is written once as a STEP product
    /// (`PRODUCT` / `PRODUCT_DEFINITION`) and is referenced by its located component
    /// occurrences (`NEXT_ASSEMBLY_USAGE_OCCURRENCE` + each component's `TopLoc_Location`).
    /// File size therefore scales with the number of *unique parts*, not total placements —
    /// a part placed N times stores one `MANIFOLD_SOLID_BREP`, not N copies — and the file
    /// opens as an editable assembly in standard CAD viewers. Component names and colors set
    /// on the document are written too.
    ///
    /// Build the assembly with `Document.addShape(_:makeAssembly:)` for the part prototypes
    /// and `Document.addComponent(assemblyLabelId:shapeLabelId:matrix:)` for each full-rigid
    /// (rotation + translation) placement, then call this. The output uses the AP214 schema,
    /// matching the rest of the STEP writers.
    ///
    /// - Parameters:
    ///   - document: The XCAF document holding the assembly tree.
    ///   - url: Destination file URL.
    /// - Throws: `ExportError.invalidPath` for an empty path, `ExportError.exportFailed`
    ///   if the STEP transfer/write fails.
    public static func writeSTEPAssembly(_ document: Document, to url: URL) throws {
        guard !url.path.isEmpty else { throw ExportError.invalidPath }
        if !document.writeSTEP(to: url) {
            throw ExportError.exportFailed(
                "STEP assembly export to \(url.lastPathComponent) failed")
        }
    }

    // MARK: - STEP Optimization (v0.28.0)

    /// Optimize a STEP file by merging duplicate geometric entities.
    ///
    /// Reads a STEP file, deduplicates shared geometry (surfaces, curves, etc.),
    /// and writes the optimized result. This can significantly reduce file size
    /// for models with repeated geometry.
    ///
    /// The deduplication runs on the STEP entity graph, not on transferred shapes:
    /// `StepTidy_DuplicateCleaner` is given the reader's own `XSControl_WorkSession`
    /// (`STEPControl_Reader::WS()`) before `TransferRoots`. That is why this takes a file path
    /// rather than a ``Shape``, and why it can only be applied to STEP that already exists.
    ///
    /// ```swift
    /// try Exporter.optimizeSTEP(
    ///     input: URL(fileURLWithPath: "/tmp/large.step"),
    ///     output: URL(fileURLWithPath: "/tmp/large_opt.step")
    /// )
    /// ```
    ///
    /// - Parameters:
    ///   - input: URL of the input STEP file
    ///   - output: URL for the optimized output STEP file
    /// - Throws: `ExportError` if optimization fails
    public static func optimizeSTEP(input: URL, output: URL) throws {
        let inPath = input.path
        let outPath = output.path
        guard !inPath.isEmpty, !outPath.isEmpty else {
            throw ExportError.invalidPath
        }
        var status = OCCTReturnStatusNotReached
        if !OCCTStepTidyOptimize(inPath, outPath, &status) {
            throw ExportError.writeFailed(path: outPath, status: IOStatus(status))
        }
    }
}

// MARK: - Convenience Extensions

extension Shape {
    /// Export this shape to STL format.
    ///
    /// Convenience method equivalent to `Exporter.writeSTL(shape: self, ...)`.
    ///
    /// - Parameters:
    ///   - url: Destination file URL
    ///   - deflection: Tessellation quality (default: 0.1)
    ///     A value below `1e-7`, a negative one, or NaN is refused (#2879).
    /// - Throws: `Exporter.ExportError` if export fails
    public func writeSTL(to url: URL, deflection: Double = 0.1) throws {
        try Exporter.writeSTL(shape: self, to: url, deflection: deflection)
    }

    /// Export this shape to STEP format.
    ///
    /// Convenience method equivalent to `Exporter.writeSTEP(shape: self, ...)`.
    ///
    /// - Parameters:
    ///   - url: Destination file URL
    ///   - name: Optional name for the shape
    /// - Throws: `Exporter.ExportError` if export fails
    public func writeSTEP(to url: URL, name: String? = nil) throws {
        try Exporter.writeSTEP(shape: self, to: url, name: name)
    }

    // MARK: - STEP Export with Model Type (v0.58.0)

    /// Export this shape to STEP with a specific model type.
    ///
    /// - Throws: `Exporter.ExportError` if export fails
    public func writeSTEP(to url: URL, modelType: StepModelType) throws {
        try Exporter.writeSTEP(shape: self, to: url, modelType: modelType)
    }

    /// Export this shape to STEP with a specific model type and tolerance.
    ///
    /// - Throws: `Exporter.ExportError` if export fails
    public func writeSTEP(to url: URL, modelType: StepModelType, tolerance: Double) throws {
        try Exporter.writeSTEP(shape: self, to: url, modelType: modelType, tolerance: tolerance)
    }

    /// Export this shape to STEP with duplicate entity cleanup.
    ///
    /// - Throws: `Exporter.ExportError` if export fails
    public func writeSTEPCleanDuplicates(to url: URL, modelType: StepModelType = .asIs) throws {
        try Exporter.writeSTEPCleanDuplicates(shape: self, to: url, modelType: modelType)
    }

    /// Get STL data for this shape.
    ///
    /// - Parameter deflection: Tessellation quality (default: 0.1)
    ///     A value below `1e-7`, a negative one, or NaN is refused (#2879).
    /// - Returns: STL file data
    /// - Throws: `Exporter.ExportError` if export fails
    public func stlData(deflection: Double = 0.1) throws -> Data {
        try Exporter.stlData(shape: self, deflection: deflection)
    }

    /// Get STEP data for this shape.
    ///
    /// - Parameter name: Optional name for the shape
    /// - Returns: STEP file data
    /// - Throws: `Exporter.ExportError` if export fails
    public func stepData(name: String? = nil) throws -> Data {
        try Exporter.stepData(shape: self, name: name)
    }

    // MARK: - IGES Export (v0.10.0)

    /// Export this shape to IGES format.
    ///
    /// - Parameter url: Destination file URL
    /// - Throws: `Exporter.ExportError` if export fails
    public func writeIGES(to url: URL) throws {
        try Exporter.writeIGES(shape: self, to: url)
    }

    /// Get IGES data for this shape.
    ///
    /// - Returns: IGES file data
    /// - Throws: `Exporter.ExportError` if export fails
    public func igesData() throws -> Data {
        try Exporter.igesData(shape: self)
    }

    // MARK: - IGES Export Expansion (v0.59.0)

    /// Export this shape to IGES with a specific unit.
    ///
    /// - Throws: `Exporter.ExportError` if export fails
    public func writeIGES(to url: URL, unit: String) throws {
        try Exporter.writeIGES(shape: self, to: url, unit: unit)
    }

    /// Export this shape to IGES in BRep mode.
    ///
    /// - Throws: `Exporter.ExportError` if export fails
    public func writeIGESBRep(to url: URL) throws {
        try Exporter.writeIGESBRep(shape: self, to: url)
    }

    // MARK: - PLY Export Expansion (v0.59.0)

    /// Export this shape to PLY with options.
    ///
    /// - Throws: `Exporter.ExportError` if export fails
    public func writePLY(
        to url: URL, deflection: Double,
        normals: Bool = true, colors: Bool = false, texCoords: Bool = false
    ) throws {
        try Exporter.writePLY(
            shape: self, to: url, deflection: deflection,
            normals: normals, colors: colors, texCoords: texCoords)
    }

    // MARK: - BREP Export (v0.10.0)

    /// Export this shape to OCCT's native BREP format.
    ///
    /// - Parameters:
    ///   - url: Destination file URL
    ///   - withTriangles: Include triangulation data (default: true)
    ///   - withNormals: Include normals with triangulation (default: false)
    ///   - allowInvalid: Skip the `isValid` pre-check and serialize as-is
    ///     (default: false). See ``Exporter/writeBREP(shape:to:withTriangles:withNormals:allowInvalid:)``.
    ///
    /// ```swift
    /// let box = Shape.box(width: 10, height: 20, depth: 30)!
    /// try box.writeBREP(to: URL(fileURLWithPath: "/tmp/box.brep"))
    /// ```
    /// - Throws: `Exporter.ExportError` if export fails
    public func writeBREP(
        to url: URL, withTriangles: Bool = true, withNormals: Bool = false,
        allowInvalid: Bool = false
    ) throws {
        try Exporter.writeBREP(
            shape: self, to: url, withTriangles: withTriangles,
            withNormals: withNormals, allowInvalid: allowInvalid)
    }

    /// Get BREP data for this shape.
    ///
    /// - Parameters:
    ///   - withTriangles: Include triangulation data (default: true)
    ///   - withNormals: Include normals with triangulation (default: false)
    /// - Returns: BREP file data
    /// - Throws: `Exporter.ExportError` if export fails
    public func brepData(withTriangles: Bool = true, withNormals: Bool = false) throws -> Data {
        try Exporter.brepData(shape: self, withTriangles: withTriangles, withNormals: withNormals)
    }

    // MARK: - OBJ Export (v0.17.0)

    /// Export this shape to OBJ format.
    ///
    /// - Parameters:
    ///   - url: Destination file URL
    ///   - deflection: Tessellation quality (default: 0.1)
    ///     A value below `1e-7`, a negative one, or NaN is refused (#2879).
    /// - Throws: `Exporter.ExportError` if export fails
    public func writeOBJ(to url: URL, deflection: Double = 0.1) throws {
        try Exporter.writeOBJ(shape: self, to: url, deflection: deflection)
    }

    // MARK: - PLY Export (v0.17.0)

    /// Export this shape to PLY format.
    ///
    /// - Parameters:
    ///   - url: Destination file URL
    ///   - deflection: Tessellation quality (default: 0.1)
    ///     A value below `1e-7`, a negative one, or NaN is refused (#2879).
    /// - Throws: `Exporter.ExportError` if export fails
    public func writePLY(to url: URL, deflection: Double = 0.1) throws {
        try Exporter.writePLY(shape: self, to: url, deflection: deflection)
    }
}

extension Exporter {
    /// Export a shape to GLTF or GLB format.
    /// - Parameters:
    ///   - shape: Shape to export (will be meshed internally).
    ///   - url: Output file URL (.gltf or .glb).
    ///   - binary: If true, writes binary GLB. If false, writes text GLTF.
    ///   - deflection: Mesh deflection tolerance.
    ///     A value below `1e-7`, a negative one, or NaN is refused (#2879).
    /// - Throws: `ExportError` if export fails
    public static func writeGLTF(
        shape: Shape, to url: URL, binary: Bool = true, deflection: Double = 0.1
    ) throws {
        try Exporter.validateExportInputs(shape: shape, url: url)

        let ok = OCCTExportGLTF(shape.handle, url.path, binary, deflection)
        if !ok {
            throw Exporter.ExportError.exportFailed(
                "GLTF export to \(url.lastPathComponent) failed")
        }
    }
}
