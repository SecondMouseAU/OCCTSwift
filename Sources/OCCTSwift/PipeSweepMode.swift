import OCCTBridge
import OCCTPlatform

/// Sweep mode for advanced pipe creation.
public enum PipeSweepMode: Sendable {
    /// Standard Frenet trihedron - profile orientation follows spine curvature
    case frenet
    /// Corrected Frenet - avoids twisting at inflection points
    case correctedFrenet
    /// Fixed binormal direction - profile maintains constant orientation
    case fixed(binormal: SIMD3<Double>)
    /// Auxiliary spine - twist controlled by secondary curve
    ///
    /// The sweep is `nil` when OCCT reports it done with a surface more than a hundred times
    /// outside the sweep's `1e-4` tolerance. A closed auxiliary spine around a closed spine can do
    /// that: OCCT then aims the section at the far side of the auxiliary spine for a short stretch
    /// after the spine's start, and the faces fold back on themselves (#3684). Where the auxiliary
    /// spine starts relative to the spine decides it.
    case auxiliary(spine: Wire)
}

/// Transition mode for pipe shell at spine discontinuities (corners).
public enum PipeTransitionMode: Int32, Sendable {
    /// Transformed — smooth transition (default)
    case transformed = 0
    /// Right corner — sharp right-angle transitions
    case rightCorner = 1
    /// Round corner — filleted transitions
    case roundCorner = 2
}
