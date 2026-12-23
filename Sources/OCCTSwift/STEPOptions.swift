import OCCTBridge
import OCCTPlatform

/// STEP representation type for controlling how shapes are written.
public enum StepModelType: Int32, Sendable {
    /// Write shape as-is (automatic selection)
    case asIs = 0
    /// Write as manifold solid B-rep
    case manifoldSolidBrep = 1
    /// Write as B-rep with voids
    case brepWithVoids = 2
    /// Write as faceted B-rep
    case facetedBrep = 3
    /// Write as faceted B-rep and B-rep with voids
    case facetedBrepAndBrepWithVoids = 4
    /// Write as shell-based surface model
    case shellBasedSurfaceModel = 5
    /// Write as geometric curve set
    case geometricCurveSet = 6
}

/// Mode flags for STEPCAFControl_Reader controlling which data to import from STEP files.
public struct STEPReaderModes: Sendable {
    /// Import color information (default: true).
    public var color: Bool
    /// Import name/label information (default: true).
    public var name: Bool
    /// Import layer information (default: true).
    public var layer: Bool
    /// Import validation properties (default: true).
    public var props: Bool
    /// Import GD&T data (default: false).
    public var gdt: Bool
    /// Import material data (default: true).
    public var material: Bool

    public init(
        color: Bool = true, name: Bool = true, layer: Bool = true,
        props: Bool = true, gdt: Bool = false, material: Bool = true
    ) {
        self.color = color
        self.name = name
        self.layer = layer
        self.props = props
        self.gdt = gdt
        self.material = material
    }
}

/// Mode flags for STEPCAFControl_Writer controlling which data to export to STEP files.
public struct STEPWriterModes: Sendable {
    /// Export color information (default: true).
    public var color: Bool
    /// Export name/label information (default: true).
    public var name: Bool
    /// Export layer information (default: true).
    public var layer: Bool
    /// Export dimension/tolerance data (default: false).
    public var dimTol: Bool
    /// Export material data (default: true).
    public var material: Bool
    /// Export the named values set on a label (default: true, OCCT's own default).
    ///
    /// The strings, integers and reals set with ``AssemblyNode/setNamedString(_:value:)``,
    /// ``AssemblyNode/setNamedInteger(_:value:)`` and ``AssemblyNode/setNamedReal(_:value:)`` are
    /// written as user defined attributes of the label's product, and reading the file back
    /// restores them.
    ///
    /// ```swift
    /// let document = Document.create()!
    /// let box = Shape.box(width: 1, height: 2, depth: 3)!
    /// let label = document.addShape(box, makeAssembly: false)
    /// let part = document.node(at: label)!
    /// part.setNamedString("Thread", value: "M6x1")
    ///
    /// let url = FileManager.default.temporaryDirectory.appendingPathComponent("part.step")
    /// document.writeSTEP(to: url)  // the value is written
    /// document.writeSTEP(to: url, modes: STEPWriterModes(metadata: false))  // it is left out
    /// ```
    public var metadata: Bool

    public init(
        color: Bool = true, name: Bool = true, layer: Bool = true,
        dimTol: Bool = false, material: Bool = true, metadata: Bool = true
    ) {
        self.color = color
        self.name = name
        self.layer = layer
        self.dimTol = dimTol
        self.material = material
        self.metadata = metadata
    }
}
