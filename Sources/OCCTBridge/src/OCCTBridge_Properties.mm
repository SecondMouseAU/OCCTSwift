//
//  OCCTBridge_Properties.mm
//  OCCTSwift
//
//  Extracted from OCCTBridge.mm, issue #99.
//
//  v0.18 properties + projection + proximity cluster:
//
//  - Face surface properties (area, mean / Gaussian / principal
//    curvatures, surface type, primary axis, UV bounds, eval at UV,
//    normal at UV)
//  - Edge 3D curve properties (curve type, parameter bounds, point /
//    tangent / normal / curvature / torsion / center of curvature,
//    project point onto edge)
//  - Point projection (onto curves and surfaces)
//  - Shape proximity (BRepExtrema_ShapeProximity overlap detection)
//  - Surface intersection (face / face section curves via
//    BRepAlgoAPI_Section)
//
//  Public C surface unchanged. No symbol changes, pure file move.
//

#import "../include/OCCTBridge.h"
#import "OCCTBridge_Internal.h"

// === Area-specific OCCT headers ===

#include <Standard_ErrorHandler.hxx> // OCC_CATCH_SIGNALS (#175)
#include <BRep_Tool.hxx>
#include <BRepAdaptor_Curve.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_NurbsConvert.hxx>
#include <Geom_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepAlgoAPI_Section.hxx>
#include <BRepExtrema_OverlapTool.hxx>
#include <BRepExtrema_ShapeProximity.hxx>
#include <Adaptor3d_Curve.hxx>
#include <BRepGProp.hxx>
#include <BRepGProp_Domain.hxx>
#include <BRepGProp_Face.hxx>
#include <BRepGProp_MeshCinert.hxx>
#include <BRepGProp_MeshProps.hxx>
#include <BRepGProp_Cinert.hxx>
#include <BRepGProp_Sinert.hxx>
#include <BRepGProp_Vinert.hxx>
#include <BRepGProp_VinertGK.hxx>
#include <BRepLProp_CLProps.hxx>
#include <BRepLProp_SLProps.hxx>
#include <BRepMesh_IncrementalMesh.hxx>
#include <BRepTools.hxx>

#include <Geom_Curve.hxx>
#include <Geom_Surface.hxx>
#include <Geom_SurfaceOfLinearExtrusion.hxx>
#include <Geom_SurfaceOfRevolution.hxx>
#include <GeomAbs_CurveType.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <GeomAPI_ProjectPointOnCurve.hxx>
#include <GeomAPI_ProjectPointOnSurf.hxx>
#include <GeomLProp_CLProps.hxx>
#include <GeomLProp_SLProps.hxx>

#include <gp_Ax1.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>
#include <gp_Sphere.hxx>
#include <gp_Vec.hxx>
#include <gp_XYZ.hxx>
#include <GProp_GProps.hxx>
#include <GProp_PrincipalProps.hxx>
#include <BRepAdaptor_CompCurve.hxx>
#include <GCPnts_AbscissaPoint.hxx>

#include <math.hxx>
#include <TopAbs.hxx>
#include <TopExp_Explorer.hxx>
#include <TopLoc_Location.hxx>
#include <TopoDS.hxx>
#include <TopTools_ListOfShape.hxx>

// MARK: - Mass properties (#605 / #609)
//
// The contract each of these implements is documented on the declarations in
// OCCTBridge_Internal.h. In short: OCCT expects the caller to test Mass(), and to pass OnlyClosed
// when it wants the volume integral to refuse an open surface rather than estimate one. Neither
// happened anywhere in the bridge before #605/#609.

// === #3625: a BSpline face the default quadrature cannot resolve ===
//
// BRepGProp::VolumeProperties(S, props, OnlyClosed) integrates each face with ONE Gauss rule over
// the face's whole parameter range. BRepGProp_Gauss::Compute asks BRepGProp_Face for
// UIntegrationOrder and VIntegrationOrder, which for a BSpline surface is 2 * max(4, (degree + 1) *
// (knot spans)), and then clamps the request to math::GaussPointsMax(), 61 points. It never splits
// at the knots. A face of hundreds of spans gets 61 points where OCCT's own formula asked for
// thousands, and the sum is wrong wherever the integrand oscillates across the face.
//
// The face that does it is the thread surface a boolean leaves behind. The analytic cutter of
// OCCTShapeBuildThreadCutter is three BSpline faces of 320 to 400 spans each, which a threadedHole
// keeps trimmed. Measured on the pinned kernel with no Swift in the loop
// (Scripts/repro/3625/probe.mm): the formula asks 2560 to 3200 points of those faces and gets 61,
// and the volume reads -1.65% (M30) and +2.16% (M10 left-handed) against the per-span integral,
// which a triangulation, a Gauss-Kronrod integral and an independent prediction from the thread's
// own profile all agree with. On the M10 solid the three BSpline faces account for the whole 99.5
// cubic units between the two rules and every other face differs by less than 0.012. The sum also
// depends on the point the face integrals are taken about, which a closed surface's volume must
// not: the same faces summed about the axis give 4931.4 and about a point 5000 units away give
// 132959.9, where the per-span sum stays at 4931.6 to 4931.7.
//
// The error is not monotone in size. Against the per-span integral, on one cross-section wound
// through more turns each time: -0.03% at 6 times the cap, -0.13% at 13 times, -1.1% at 21 times,
// +0.9% at 31 times, +2.0% at 42 times.
//
// The remedy is OCCT's own: the Eps overload of BRepGProp_Vinert::Perform splits a face at its knot
// spans. XDEDRAW_Props.cxx computes every XDE volume and centroid with it at Eps = 0.001
// (V8_0_2 lines 243, 707 and 851), and this uses a tighter Eps than that for a reason measured on a
// pipe-shell face: at 0.001 and above BRepGProp_Gauss makes one pass over the spans and checks
// nothing (isVerifyComputation is false), and that pass read 435.41 where the converged volume is
// 435.70 on one sweep, and 176.42 where it is 177.11 on another (-0.39%, against +0.13% for the
// default rule). Below 0.001 each span's error is estimated against a higher-order rule and the
// span is split until it is under Eps: 1e-4 and every smaller value returned the same volume to
// 5e-5 on every shape measured, and a Gauss-Kronrod integral agrees with it.
//
// It is applied to the faces whose request was clamped, and to no others, rather than to the whole
// shape, because it is the wrong rule for a face with no knots to split at: a prism over a 3-petal
// BSpline outline reads -0.001% under the default rule and +3.7% under Eps = 1e-3, and an
// extrusion's volume is wrong under either (Scripts/repro/3625/flower.mm, #3628). A shape with no
// clamped BSpline face takes OCCT's own call, so its result is unchanged to the last bit.
//
// #3628: A SECOND SET OF FACES THE DEFAULT RULE CANNOT RESOLVE. A plane, a cylinder, an extrusion
// or a surface of revolution gets 8 or 18 points from its surface type, and a boundary pcurve gets
// min(its order, 61) points over the whole edge, whatever the number of spans in the curve behind
// them. A prism over one periodic BSpline edge read -5% to -183% off, and both its side (an
// extrusion, 18 points across the basis) and its caps (61 points along the outline) were wrong;
// a cylinder with a wavy boundary and a revolved wavy meridian read the same way
// (Scripts/repro/3628/). The Eps overload does not help the side or the revolution:
// BRepGProp_Face's UKnots has no case for them, so nothing is split, and it reads -415% to +28% on
// the flower sides. OCCT's Gauss-Kronrod integral, which is what DRAW's vpropsgk runs
// (BRepTest_GPropCommands.cxx), splits an extrusion at its basis knots with
// BRepGProp_Face(IsUseSpan = true) and subdivides until the error estimate is met, and agreed with
// the closed forms to 0.01% on every one of them. So a face that asks for more than the cap,
// through its boundary pcurves or through the BSpline curve a swept surface is built on, and is not
// already a clamped BSpline surface, has its mass compared with the accurate rule of
// occtAccurateFaceVolume (the Eps overload on a plane, Gauss-Kronrod otherwise, #3725), and takes
// that value where the two differ by more than 1e-5 of it. Asking for more than the cap does not
// mean the default is wrong: a box fused with a sphere has approximated pcurves of order 216 and
// the default reads it to 6e-9, so its volume stays what OCCT's own call returns. The mass takes
// milliseconds; the centre and inertia that go with a Kronrod value take about 0.2 s a face, given
// the reference point occtClosedShellVolumeProperties chooses, and 0.5 to 0.6 s on a thread solid.
// Not covered: an offset surface, or a swept surface over a curve that is itself offset or trimmed
// from something the adaptor does not report as a BSpline; a boundary BSpline of 7 spans or fewer
// at degree 3. surfaceArea has its own rule, occtSurfaceProperties below (#3671).
//
// Cost, process CPU time on the thread solids above: 0.03 to 0.06 s for the default rule, 1.0 to
// 1.8 s for this one. On a pipe-shell sweep of four BSpline faces it is the cheaper of the two,
// 0.003 to 0.011 s against 0.02 to 0.04 s, since the default rule spends 61 points on every face.
namespace
{
// Any Eps below 1 selects the per-span rule, and any below 0.001 the verified one.
constexpr double kSpanAwareEps = 1e-4;

// True when BRepGProp_Face asks for more Gauss points along a parameter of this face's BSpline or
// Bezier surface than math::GaussPointsMax() can give, so that the default rule is truncated on it.
// Only those two surface types can exceed the cap: every other type's request is a constant.
bool occtVolumeRuleIsClamped(const TopoDS_Face& face)
{
  TopLoc_Location            location;
  const Handle(Geom_Surface) surface = BRep_Tool::Surface(face, location);
  if (surface.IsNull())
    return false;
  const GeomAbs_SurfaceType type = BRepAdaptor_Surface(face, false).GetType();
  if (type != GeomAbs_BSplineSurface && type != GeomAbs_BezierSurface)
    return false;
  BRepGProp_Face brepFace;
  brepFace.Load(face);
  const int cap = math::GaussPointsMax();
  return brepFace.UIntegrationOrder() > cap || brepFace.VIntegrationOrder() > cap;
}

// Relative error Gauss-Kronrod is asked to reach on a face, and how far the default rule may be
// from it before its value is taken.
constexpr double kKronrodEps  = 1e-6;
constexpr double kDefaultKept = 1e-5;

// True when a face that is not a clamped BSpline surface still asks for more Gauss points than
// math::GaussPointsMax(): along a boundary pcurve, or along the BSpline curve an extrusion or a
// surface of revolution is swept from, which the default rule does not look at at all (#3628).
bool occtVolumeRuleNeedsKronrod(const TopoDS_Face& face)
{
  TopLoc_Location location;
  if (BRep_Tool::Surface(face, location).IsNull() || occtVolumeRuleIsClamped(face))
    return false;
  const int                 cap = math::GaussPointsMax();
  const BRepAdaptor_Surface surface(face, false);
  const GeomAbs_SurfaceType type = surface.GetType();
  if (type == GeomAbs_SurfaceOfExtrusion || type == GeomAbs_SurfaceOfRevolution)
  {
    const Handle(Adaptor3d_Curve) basis = surface.BasisCurve();
    // The order BRepGProp_Face would ask of a BSpline surface with this curve's spans.
    if (basis->GetType() == GeomAbs_BSplineCurve
        && 2 * std::max(4, (basis->Degree() + 1) * (basis->NbKnots() - 1)) > cap)
      return true;
  }
  BRepGProp_Face brepFace;
  brepFace.Load(face);
  for (TopExp_Explorer edges(face, TopAbs_EDGE); edges.More(); edges.Next())
  {
    if (brepFace.Load(TopoDS::Edge(edges.Current())) && brepFace.IntegrationOrder() > cap)
      return true;
  }
  return false;
}

// `face`'s contribution about `apex` by the default rule.
BRepGProp_Vinert occtDefaultFaceVolume(const TopoDS_Face& face, const gp_Pnt& apex)
{
  BRepGProp_Face brepFace;
  brepFace.Load(face);
  BRepGProp_Vinert props;
  props.SetLocation(apex);
  if (face.NbChildren() == 0)
    props.Perform(brepFace);
  else
  {
    BRepGProp_Domain domain(face);
    props.Perform(brepFace, domain);
  }
  return props;
}

// `face`'s contribution about `apex` by Gauss-Kronrod, split at the knot spans. `moments` asks for
// the centre and inertia as well as the mass. False on BRepGProp_VinertGK's own failure.
bool occtKronrodFaceVolume(const TopoDS_Face&  face,
                           const gp_Pnt&       apex,
                           const bool          moments,
                           BRepGProp_VinertGK& props)
{
  BRepGProp_Face spanFace(/*IsUseSpan*/ true);
  spanFace.Load(face);
  props.SetLocation(apex);
  if (face.NbChildren() == 0)
    return props.Perform(spanFace, kKronrodEps, moments, moments) >= 0.0;
  BRepGProp_Domain domain(face);
  return props.Perform(spanFace, domain, kKronrodEps, moments, moments) >= 0.0;
}

// `face`'s contribution about `apex` by the accurate rule for a face that asks for more than the
// cap through a curve: the knot-split Eps overload on a plane, Gauss-Kronrod otherwise. A plane has
// no surface knots, so splitting at the pcurve knots is all there is to resolve, and the Eps value
// is the same at 1e-4 and 1e-7. Gauss-Kronrod stops short there: asked for 1e-6 on an end cap of a
// helical sweep it stopped with an error of 6e-5 of the face, which was 5e-4 of the solid (#3725).
// An extrusion or a revolution is the other way round: the Eps overload splits nothing along the
// swept curve. False on either integrator's own failure.
bool occtAccurateFaceVolume(const TopoDS_Face& face,
                            const gp_Pnt&      apex,
                            const bool         moments,
                            GProp_GProps&      props)
{
  if (BRepAdaptor_Surface(face, false).GetType() == GeomAbs_Plane)
  {
    BRepGProp_Face brepFace;
    brepFace.Load(face);
    BRepGProp_Domain domain(face);
    BRepGProp_Vinert split;
    split.SetLocation(apex);
    split.Perform(brepFace, domain, kSpanAwareEps);
    props = split;
    return true;
  }
  BRepGProp_VinertGK kronrod;
  if (!occtKronrodFaceVolume(face, apex, moments, kronrod))
    return false;
  props = kronrod;
  return true;
}

// True when the default rule's volume for this face is further than kDefaultKept from the accurate
// one. The mass alone takes milliseconds.
bool occtDefaultFaceVolumeIsOff(const TopoDS_Face& face, const gp_Pnt& apex)
{
  GProp_GProps accurate;
  return occtAccurateFaceVolume(face, apex, /*moments*/ false, accurate)
         && std::abs(accurate.Mass() - occtDefaultFaceVolume(face, apex).Mass())
              > kDefaultKept * std::abs(accurate.Mass());
}

bool occtShapeHasUnresolvedVolumeFace(const TopoDS_Shape& shape)
{
  for (TopExp_Explorer faces(shape, TopAbs_FACE); faces.More(); faces.Next())
  {
    const TopoDS_Face& face = TopoDS::Face(faces.Current());
    if (occtVolumeRuleIsClamped(face) || occtVolumeRuleNeedsKronrod(face))
      return true;
  }
  return false;
}

// The sum BRepGProp::VolumeProperties(S, props, /*OnlyClosed*/ true) forms (volumeProperties and
// volumePropertiesFaces in BRepGProp.cxx at V8_0_2): one framework seeded at the shape's location,
// every closed shell integrated about its own reference point, the mean of its vertices, over its
// FORWARD and REVERSED faces. The one difference is which rule integrates a clamped face.
//
// Returns false, leaving `props` to be recomputed by OCCT's own call, when the shape holds
// something OCCT handles in a way this does not copy: a face with no surface (OCCT falls back to
// its triangulation) or a shell with no vertex (OCCT takes a triangulation node as the reference
// point).
bool occtClosedShellVolumeProperties(const TopoDS_Shape& shape, GProp_GProps& props)
{
  gp_Pnt origin(0.0, 0.0, 0.0);
  origin.Transform(shape.Location());
  props = GProp_GProps(origin);

  for (TopExp_Explorer shells(shape, TopAbs_SHELL); shells.More(); shells.Next())
  {
    const TopoDS_Shape& shell = shells.Current();
    if (!BRep_Tool::IsClosed(shell))
      continue;

    gp_XYZ  sum(0.0, 0.0, 0.0);
    Bnd_Box corners;
    int     count = 0;
    for (TopExp_Explorer vertices(shell, TopAbs_VERTEX); vertices.More(); vertices.Next(), ++count)
    {
      const gp_Pnt point = BRep_Tool::Pnt(TopoDS::Vertex(vertices.Current()));
      sum += point.XYZ();
      corners.Add(point);
    }
    if (count == 0)
      return false;
    gp_Pnt reference(sum / count);

    // BRepGProp_VinertGK asks a relative error of every moment about the reference point, and a
    // moment that is zero by symmetry never meets it: one revolved face took minutes. So when a
    // face of this shell is to take the accurate value, the whole shell is integrated about a point
    // off every axis and plane of symmetry it is likely to have. A shell's sum does not depend on
    // which point that is, only on every face using the same one.
    const double      size = std::max(1.0, std::sqrt(corners.SquareExtent()));
    const gp_Pnt      offAxis(reference.XYZ() + gp_XYZ(0.3713, 0.4127, 0.5291) * size);
    std::vector<bool> takesAccurate;
    bool              anyAccurate = false;
    for (TopExp_Explorer faces(shell, TopAbs_FACE); faces.More(); faces.Next())
    {
      const TopoDS_Face& face = TopoDS::Face(faces.Current());
      TopLoc_Location    location;
      if (BRep_Tool::Surface(face, location).IsNull())
        return false;
      const bool takes =
        occtVolumeRuleNeedsKronrod(face) && occtDefaultFaceVolumeIsOff(face, offAxis);
      takesAccurate.push_back(takes);
      anyAccurate = anyAccurate || takes;
    }
    if (anyAccurate)
      reference = offAxis;

    std::size_t index = 0;
    for (TopExp_Explorer faces(shell, TopAbs_FACE); faces.More(); faces.Next(), ++index)
    {
      const TopoDS_Face&       face        = TopoDS::Face(faces.Current());
      const TopAbs_Orientation orientation = face.Orientation();
      if (orientation != TopAbs_FORWARD && orientation != TopAbs_REVERSED)
        continue;

      BRepGProp_Face brepFace;
      brepFace.Load(face);
      const bool       naturalRestriction = (face.NbChildren() == 0);
      BRepGProp_Domain domain;
      if (!naturalRestriction)
        domain.Init(face);

      if (takesAccurate[index])
      {
        GProp_GProps accurate;
        if (occtAccurateFaceVolume(face, reference, /*moments*/ true, accurate))
          props.Add(accurate);
        else
          props.Add(occtDefaultFaceVolume(face, reference));
        continue;
      }

      BRepGProp_Vinert faceProps;
      faceProps.SetLocation(reference);
      if (occtVolumeRuleIsClamped(face))
      {
        if (naturalRestriction)
          faceProps.Perform(brepFace, kSpanAwareEps);
        else
          faceProps.Perform(brepFace, domain, kSpanAwareEps);
      }
      else if (naturalRestriction)
        faceProps.Perform(brepFace);
      else
        faceProps.Perform(brepFace, domain);
      props.Add(faceProps);
    }
  }
  return true;
}

// === #3671: the area of the same faces ===
//
// BRepGProp::SurfaceProperties(S, props) gives each face one Gauss rule under the same 61-point
// cap, so a prism over a many-lobed outline read -88% (Scripts/repro/3671/). OCCT has no
// Gauss-Kronrod surface integral, but it has the Eps overload of BRepGProp_Sinert::Perform, which
// splits a face at its surface's knots and at its boundary pcurves' knots; XDEDRAW_Props.cxx
// computes every XDE area with it. It splits nothing along the basis curve of an extrusion or a
// surface of revolution (BRepGProp_Face::UKnots has no case for them; -12% on the k=60 side as
// built), so such a face is first converted with BRepBuilderAPI_NurbsConvert, which is exact and
// gives it those knots. Per face on the pinned kernel: planar caps +0.003% and the converted side
// +0.0002% at k=60. A face the detectors below do not flag keeps the default rule, and a shape
// holding no flagged face takes OCCT's own call unchanged.

// How far the default area rule may be from the knot-split one (at kSpanAwareEps) before the split
// value is taken. Ten times kDefaultKept: the split integral is itself up to 3e-5 off (a filled
// face read 1.4e-5 high at 1e-4 where the default rule was right), and the defect is 4e-4 and up.
constexpr double kAreaKept = 1e-4;

// True when `face` is swept from a BSpline curve of more spans than the Gauss cap covers.
bool occtSweptBasisOutrunsRule(const TopoDS_Face& face)
{
  const BRepAdaptor_Surface surface(face, false);
  const GeomAbs_SurfaceType type = surface.GetType();
  if (type != GeomAbs_SurfaceOfExtrusion && type != GeomAbs_SurfaceOfRevolution)
    return false;
  const Handle(Adaptor3d_Curve) basis = surface.BasisCurve();
  // The order BRepGProp_Face would ask of a BSpline surface with this curve's spans.
  return basis->GetType() == GeomAbs_BSplineCurve
         && 2 * std::max(4, (basis->Degree() + 1) * (basis->NbKnots() - 1))
              > math::GaussPointsMax();
}

bool occtAreaRuleIsOutrun(const TopoDS_Face& face)
{
  TopLoc_Location location;
  return !BRep_Tool::Surface(face, location).IsNull()
         && (occtVolumeRuleIsClamped(face) || occtVolumeRuleNeedsKronrod(face));
}

// `face`'s area framework about `apex`: the default rule when `eps` is 1 or more, else the Eps one.
BRepGProp_Sinert occtFaceArea(const TopoDS_Face& face, const gp_Pnt& apex, const double eps)
{
  BRepGProp_Face brepFace;
  brepFace.Load(face);
  BRepGProp_Sinert props;
  props.SetLocation(apex);
  BRepGProp_Domain domain;
  if (face.NbChildren() != 0)
    domain.Init(face);
  if (eps < 1.0)
    props.Perform(brepFace, domain, eps);
  else if (face.NbChildren() == 0)
    props.Perform(brepFace);
  else
    props.Perform(brepFace, domain);
  return props;
}

// A flagged face's area framework: the knot-split integral where it moves the area by more than
// kAreaKept, the default rule otherwise.
BRepGProp_Sinert occtResolvedFaceArea(const TopoDS_Face& face, const gp_Pnt& apex, double eps)
{
  TopoDS_Face split = face;
  if (occtSweptBasisOutrunsRule(face))
  {
    BRepBuilderAPI_NurbsConvert convert(face);
    if (convert.IsDone() && convert.Shape().ShapeType() == TopAbs_FACE)
      split = TopoDS::Face(convert.Shape());
  }
  const BRepGProp_Sinert accurate = occtFaceArea(split, apex, eps);
  const BRepGProp_Sinert plain    = occtFaceArea(face, apex, 1.0);
  return std::abs(accurate.Mass() - plain.Mass()) > kAreaKept * std::abs(accurate.Mass()) ? accurate
                                                                                          : plain;
}
} // namespace

// The sum BRepGProp::SurfaceProperties(S, props) forms (surfaceProperties in BRepGProp.cxx at
// V8_0_2), with a face the default rule cannot resolve integrated by occtResolvedFaceArea. A shape
// with no such face, or with a face that has no surface (OCCT takes its triangulation), takes
// OCCT's own call.
void occtSurfaceProperties(const TopoDS_Shape& shape, GProp_GProps& props)
{
  bool outrun = false;
  for (TopExp_Explorer faces(shape, TopAbs_FACE); faces.More(); faces.Next())
  {
    TopLoc_Location location;
    if (BRep_Tool::Surface(TopoDS::Face(faces.Current()), location).IsNull())
    {
      outrun = false;
      break;
    }
    outrun = outrun || occtAreaRuleIsOutrun(TopoDS::Face(faces.Current()));
  }
  if (!outrun)
  {
    BRepGProp::SurfaceProperties(shape, props);
    return;
  }

  gp_Pnt origin(0.0, 0.0, 0.0);
  origin.Transform(shape.Location());
  props = GProp_GProps(origin);

  gp_XYZ sum(0.0, 0.0, 0.0);
  int    count = 0;
  for (TopExp_Explorer vertices(shape, TopAbs_VERTEX); vertices.More(); vertices.Next(), ++count)
    sum += BRep_Tool::Pnt(TopoDS::Vertex(vertices.Current())).XYZ();
  const gp_Pnt reference(count > 0 ? sum / count : sum);

  for (TopExp_Explorer faces(shape, TopAbs_FACE); faces.More(); faces.Next())
  {
    const TopoDS_Face& face = TopoDS::Face(faces.Current());
    props.Add(occtAreaRuleIsOutrun(face) ? occtResolvedFaceArea(face, reference, kSpanAwareEps)
                                         : occtFaceArea(face, reference, 1.0));
  }
}

bool occtVolumeMassProperties(const TopoDS_Shape& shape, GProp_GProps& props)
{
  if (!occtShapeHasUnresolvedVolumeFace(shape) || !occtClosedShellVolumeProperties(shape, props))
    BRepGProp::VolumeProperties(shape, props, /*OnlyClosed*/ true);
  return props.Mass() != 0.0;
}

bool occtSurfaceMassProperties(const TopoDS_Shape& shape, GProp_GProps& props)
{
  occtSurfaceProperties(shape, props);
  return props.Mass() != 0.0;
}

// One edge's contribution to a linear framework, measured to the precision occtAdaptorArcLength
// measures a length to. BRepGProp_Cinert applies one fixed Gauss rule per GeomAbs_CN interval, so
// a full elliptical edge (one interval) read 1.485% long and its centroid sat 0.165 off the
// centre of a 10 x 1 ellipse (#3074). OCCT's own integrator stays the quadrature: the edge is cut
// into N equal parameter spans, each span is measured by BRepGProp::LinearProperties and added
// to the framework, and N doubles until the summed length agrees with the adaptive arc length.
// Length converges at the rate the centroid and the inertia do, since the same Gauss points feed
// all three, so the length is the oracle. Lines and circles agree at N = 1 and are unchanged.
static void occtAddEdgeLinearProperties(const TopoDS_Edge& edge, GProp_GProps& props)
{
  // TopExp_Explorer never yields a null edge; the guard is for a caller that is not an explorer,
  // since BRep_Tool::Degenerated dereferences the TShape (okf/policies/null-handle-guards.md).
  if (edge.IsNull() || BRep_Tool::Degenerated(edge))
    return;

  double             first = 0.0, last = 0.0;
  Handle(Geom_Curve) curve =
    BRep_Tool::IsGeometric(edge) ? BRep_Tool::Curve(edge, first, last) : Handle(Geom_Curve)();
  if (curve.IsNull() || !(last > first))
  {
    // No 3D curve to cut (a polygon, or a curve on a surface only): BRepGProp measures it as
    // it always did.
    GProp_GProps whole;
    BRepGProp::LinearProperties(edge, whole);
    props.Add(whole);
    return;
  }

  BRepAdaptor_Curve adaptor(edge);
  const double      target =
    occtAdaptorArcLength(adaptor, adaptor.FirstParameter(), adaptor.LastParameter());

  // THE CAP. N stops at 1024 spans, and the 1024-span sum is used whether or not it met the 1e-12
  // test. Measured (Scripts/repro/3074/probe_convergence.mm, against a 4M-point Simpson integral):
  // a full 10 x 1 ellipse needs 32 spans, a 1000 x 1 ellipse 512, a degree-25 BSpline of 60
  // alternating poles 64, and interpolated BSplines through 50 to 1000 points 1. The cap is only
  // reached by a degree-25 BSpline with 200 to 800 poles alternating at amplitude 100, which stops
  // at 1024 spans with the length 1.7e-4 and 8.6e-4 (relative) off the integral, and there the
  // oracle is the worse number: occtAdaptorArcLength itself reads 2.8e-3 and 8.0e-3 off, which is
  // what Edge.length returns for the same edge, so the loop never meets a test against it. The span
  // sum is still the best answer available and is never worse than the target, so it is kept; there
  // is no exception to record, and the diagnostics channel (occtRecordCaughtException) reclassifies
  // one in flight.
  constexpr int kMaxPieces = 1024;
  GProp_GProps  best;
  int           bestPieces = 0;
  for (int pieces = 1; pieces <= kMaxPieces; pieces *= 2)
  {
    GProp_GProps summed(gp_Pnt(0, 0, 0));
    bool         built = true;
    for (int i = 0; i < pieces && built; ++i)
    {
      const double lo = first + (last - first) * i / pieces;
      const double hi = (i + 1 == pieces) ? last : first + (last - first) * (i + 1) / pieces;
      // Edge() raises StdFail_NotDone on a builder that is not done (BRepBuilderAPI_MakeEdge.hxx),
      // which the caller's catch would turn into a refused call. Measured: none of the spans built
      // here is refused (a 1e-16 span, a span past a trimmed curve's own range and a range of
      // several periods all build); only a zero-width span on a trimmed curve is refused, which
      // equal splits of last > first reach only when the range is below the parameter's own ulp. If
      // it ever happens, keep the last level that built, or the single rule of old when there is
      // none.
      BRepBuilderAPI_MakeEdge maker(curve, lo, hi);
      if (!maker.IsDone())
      {
        built = false;
        break;
      }
      GProp_GProps piece;
      BRepGProp::LinearProperties(maker.Edge(), piece);
      summed.Add(piece);
    }
    if (!built)
      break;
    best       = summed;
    bestPieces = pieces;
    if (std::abs(summed.Mass() - target) <= 1e-12 * std::max(target, 1.0))
      break;
  }
  if (bestPieces == 0)
    BRepGProp::LinearProperties(edge, best);
  props.Add(best);
}

bool occtLinearMassProperties(const TopoDS_Shape& shape, GProp_GProps& props)
{
  // The framework BRepGProp::LinearProperties makes: referenced at the shape's location origin,
  // one contribution per edge occurrence (SkipShared = false), so an edge shared by two faces
  // counts twice, exactly as before.
  gp_Pnt origin(0, 0, 0);
  origin.Transform(shape.Location());
  props = GProp_GProps(origin);
  for (TopExp_Explorer ex(shape, TopAbs_EDGE); ex.More(); ex.Next())
    occtAddEdgeLinearProperties(TopoDS::Edge(ex.Current()), props);
  return props.Mass() != 0.0;
}

// MARK: - Face Surface Properties (v0.18.0)

bool OCCTFaceGetUVBounds(OCCTFaceRef face, double* uMin, double* uMax, double* vMin, double* vMax)
{
  if (!face || !uMin || !uMax || !vMin || !vMax)
    return false;

  try
  {
    BRepTools::UVBounds(face->face, *uMin, *uMax, *vMin, *vMax);
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFaceEvaluateAtUV(OCCTFaceRef face, double u, double v, double* px, double* py, double* pz)
{
  if (!occtShapeIsPresent(face) || !px || !py || !pz)
    return false;

  try
  {
    Handle(Geom_Surface) surface = BRep_Tool::Surface(face->face);
    if (surface.IsNull())
      return false;

    gp_Pnt pnt;
    surface->D0(u, v, pnt);
    *px = pnt.X();
    *py = pnt.Y();
    *pz = pnt.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFaceGetNormalAtUV(OCCTFaceRef face, double u, double v, double* nx, double* ny, double* nz)
{
  if (!occtShapeIsPresent(face) || !nx || !ny || !nz)
    return false;

  try
  {
    Handle(Geom_Surface) surface = BRep_Tool::Surface(face->face);
    if (surface.IsNull())
      return false;

    GeomLProp_SLProps props = occtSurfaceLocalProps(surface, u, v, 1);
    if (!props.IsNormalDefined())
      return false;

    gp_Dir normal = props.Normal();
    // Reverse if face orientation is reversed
    if (face->face.Orientation() == TopAbs_REVERSED)
    {
      normal.Reverse();
    }
    *nx = normal.X();
    *ny = normal.Y();
    *nz = normal.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFaceGetGaussianCurvature(OCCTFaceRef face, double u, double v, double* curvature)
{
  if (!occtShapeIsPresent(face) || !curvature)
    return false;

  try
  {
    Handle(Geom_Surface) surface = BRep_Tool::Surface(face->face);
    if (surface.IsNull())
      return false;

    GeomLProp_SLProps props = occtSurfaceLocalProps(surface, u, v, 2);
    if (!props.IsCurvatureDefined())
      return false;

    *curvature = props.GaussianCurvature();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFaceGetMeanCurvature(OCCTFaceRef face, double u, double v, double* curvature)
{
  if (!occtShapeIsPresent(face) || !curvature)
    return false;

  try
  {
    Handle(Geom_Surface) surface = BRep_Tool::Surface(face->face);
    if (surface.IsNull())
      return false;

    GeomLProp_SLProps props = occtSurfaceLocalProps(surface, u, v, 2);
    if (!props.IsCurvatureDefined())
      return false;

    *curvature = props.MeanCurvature();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFaceGetPrincipalCurvatures(OCCTFaceRef face,
                                    double      u,
                                    double      v,
                                    double*     k1,
                                    double*     k2,
                                    double*     d1x,
                                    double*     d1y,
                                    double*     d1z,
                                    double*     d2x,
                                    double*     d2y,
                                    double*     d2z)
{
  if (!occtShapeIsPresent(face) || !k1 || !k2 || !d1x || !d1y || !d1z || !d2x || !d2y || !d2z)
    return false;

  try
  {
    Handle(Geom_Surface) surface = BRep_Tool::Surface(face->face);
    if (surface.IsNull())
      return false;

    GeomLProp_SLProps props = occtSurfaceLocalProps(surface, u, v, 2);
    if (!props.IsCurvatureDefined())
      return false;

    *k1 = props.MinCurvature();
    *k2 = props.MaxCurvature();

    // GeomLProp_SLProps::CurvatureDirections(gp_Dir& MaxD, gp_Dir& MinD) takes the MAXIMUM
    // direction first and the MINIMUM second (GeomLProp_SLProps.hxx). k1/d1 above are paired as
    // the MINIMUM curvature, so minD (not maxD) is what belongs in d1 (#1437); the correct
    // pairing already exists next door as OCCTSurfaceLocalCurvatureDirections in
    // OCCTBridge_Surface_Surfaces.mm.
    gp_Dir maxD, minD;
    props.CurvatureDirections(maxD, minD);
    *d1x = minD.X();
    *d1y = minD.Y();
    *d1z = minD.Z();
    *d2x = maxD.X();
    *d2y = maxD.Y();
    *d2z = maxD.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

int32_t OCCTFaceGetSurfaceType(OCCTFaceRef face)
{
  if (!face)
    return 10; // Other

  try
  {
    BRepAdaptor_Surface adaptor(face->face);
    switch (adaptor.GetType())
    {
      case GeomAbs_Plane:
        return 0;
      case GeomAbs_Cylinder:
        return 1;
      case GeomAbs_Cone:
        return 2;
      case GeomAbs_Sphere:
        return 3;
      case GeomAbs_Torus:
        return 4;
      case GeomAbs_BezierSurface:
        return 5;
      case GeomAbs_BSplineSurface:
        return 6;
      case GeomAbs_SurfaceOfRevolution:
        return 7;
      case GeomAbs_SurfaceOfExtrusion:
        return 8;
      case GeomAbs_OffsetSurface:
        return 9;
      default:
        return 10;
    }
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 10;
  }
}

double OCCTFaceGetArea(OCCTFaceRef face, double tolerance)
{
  if (!face)
    return -1.0;

  try
  {
    if (occtShapeIsPresent(face) && occtAreaRuleIsOutrun(face->face))
      return occtResolvedFaceArea(face->face, gp_Pnt(), std::min(tolerance, kSpanAwareEps)).Mass();
    GProp_GProps props;
    BRepGProp::SurfaceProperties(face->face, props, tolerance);
    return props.Mass();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1.0;
  }
}

bool OCCTFaceGetPrimaryAxis(OCCTFaceRef face,
                            double*     ox,
                            double*     oy,
                            double*     oz,
                            double*     dx,
                            double*     dy,
                            double*     dz,
                            int32_t*    outKind)
{
  *ox      = 0;
  *oy      = 0;
  *oz      = 0;
  *dx      = 0;
  *dy      = 0;
  *dz      = 1;
  *outKind = 0;
  if (!occtShapeIsPresent(face))
    return false;
  try
  {
    BRepAdaptor_Surface adaptor(face->face);
    gp_Ax1              axis;
    int                 kind = 0;
    switch (adaptor.GetType())
    {
      case GeomAbs_Cylinder: {
        axis = adaptor.Cylinder().Axis();
        kind = 1;
        break;
      }
      case GeomAbs_Cone: {
        axis = adaptor.Cone().Axis();
        kind = 2;
        break;
      }
      case GeomAbs_Sphere: {
        gp_Sphere s = adaptor.Sphere();
        axis        = gp_Ax1(s.Location(), s.Position().Direction());
        kind        = 3;
        break;
      }
      case GeomAbs_Torus: {
        axis = adaptor.Torus().Axis();
        kind = 4;
        break;
      }
      case GeomAbs_SurfaceOfRevolution: {
        Handle(Geom_Surface)             surf = BRep_Tool::Surface(face->face);
        Handle(Geom_SurfaceOfRevolution) rev  = Handle(Geom_SurfaceOfRevolution)::DownCast(surf);
        if (rev.IsNull())
          return false;
        axis = rev->Axis();
        kind = 5;
        break;
      }
      case GeomAbs_SurfaceOfExtrusion: {
        Handle(Geom_Surface)                  surf = BRep_Tool::Surface(face->face);
        Handle(Geom_SurfaceOfLinearExtrusion) ext =
          Handle(Geom_SurfaceOfLinearExtrusion)::DownCast(surf);
        if (ext.IsNull())
          return false;
        gp_Dir dir = ext->Direction();
        // Extrusion has no canonical origin, use basis curve start.
        Handle(Geom_Curve) basis = ext->BasisCurve();
        gp_Pnt             origin(0, 0, 0);
        if (!basis.IsNull())
        {
          origin = basis->Value(basis->FirstParameter());
        }
        axis = gp_Ax1(origin, dir);
        kind = 6;
        break;
      }
      default:
        return false;
    }
    const gp_Pnt& p = axis.Location();
    const gp_Dir& d = axis.Direction();
    *ox             = p.X();
    *oy             = p.Y();
    *oz             = p.Z();
    *dx             = d.X();
    *dy             = d.Y();
    *dz             = d.Z();
    *outKind        = kind;
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

// MARK: - Edge 3D Curve Properties (v0.18.0)

bool OCCTEdgeGetParameterBounds(OCCTEdgeRef edge, double* first, double* last)
{
  if (!occtShapeIsPresent(edge) || !first || !last)
    return false;

  try
  {
    Standard_Real      f, l;
    Handle(Geom_Curve) curve = BRep_Tool::Curve(edge->edge, f, l);
    if (curve.IsNull())
      return false;

    *first = f;
    *last  = l;
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTEdgeGetCurvature3D(OCCTEdgeRef edge, double param, double* curvature)
{
  if (!occtShapeIsPresent(edge) || !curvature)
    return false;

  try
  {
    Standard_Real      f, l;
    Handle(Geom_Curve) curve = BRep_Tool::Curve(edge->edge, f, l);
    if (curve.IsNull())
      return false;

    GeomLProp_CLProps props = occtCurveLocalProps(curve, param, 2);
    if (!props.IsTangentDefined())
      return false;

    *curvature = props.Curvature();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTEdgeGetTangent3D(OCCTEdgeRef edge, double param, double* tx, double* ty, double* tz)
{
  if (!occtShapeIsPresent(edge) || !tx || !ty || !tz)
    return false;

  try
  {
    Standard_Real      f, l;
    Handle(Geom_Curve) curve = BRep_Tool::Curve(edge->edge, f, l);
    if (curve.IsNull())
      return false;

    GeomLProp_CLProps props = occtCurveLocalProps(curve, param, 1);
    if (!props.IsTangentDefined())
      return false;

    gp_Dir dir;
    props.Tangent(dir);
    *tx = dir.X();
    *ty = dir.Y();
    *tz = dir.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTEdgeGetNormal3D(OCCTEdgeRef edge, double param, double* nx, double* ny, double* nz)
{
  if (!occtShapeIsPresent(edge) || !nx || !ny || !nz)
    return false;

  try
  {
    Standard_Real      f, l;
    Handle(Geom_Curve) curve = BRep_Tool::Curve(edge->edge, f, l);
    if (curve.IsNull())
      return false;

    GeomLProp_CLProps props = occtCurveLocalProps(curve, param, 2);
    if (!props.IsTangentDefined())
      return false;

    gp_Dir dir;
    props.Normal(dir);
    *nx = dir.X();
    *ny = dir.Y();
    *nz = dir.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTEdgeGetCenterOfCurvature3D(OCCTEdgeRef edge,
                                    double      param,
                                    double*     cx,
                                    double*     cy,
                                    double*     cz)
{
  if (!occtShapeIsPresent(edge) || !cx || !cy || !cz)
    return false;

  try
  {
    Standard_Real      f, l;
    Handle(Geom_Curve) curve = BRep_Tool::Curve(edge->edge, f, l);
    if (curve.IsNull())
      return false;

    GeomLProp_CLProps props = occtCurveLocalProps(curve, param, 2);
    if (!props.IsTangentDefined())
      return false;

    // Also rejects a cusp's RealLast() curvature, which the previous magnitude-only test let
    // through into a (nan, inf, nan) centre reported as success (#494).
    if (!occtCurveCurvatureIsInvertible(props.Curvature()))
      return false;

    gp_Pnt center;
    props.CentreOfCurvature(center);
    *cx = center.X();
    *cy = center.Y();
    *cz = center.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTEdgeGetTorsion(OCCTEdgeRef edge, double param, double* torsion)
{
  if (!occtShapeIsPresent(edge) || !torsion)
    return false;

  try
  {
    Standard_Real      f, l;
    Handle(Geom_Curve) curve = BRep_Tool::Curve(edge->edge, f, l);
    if (curve.IsNull())
      return false;

    // Need 3rd derivative for torsion
    gp_Pnt pnt;
    gp_Vec d1, d2, d3;
    curve->D3(param, pnt, d1, d2, d3);

    // Torsion = (d1 x d2) . d3 / |d1 x d2|^2
    gp_Vec cross     = d1.Crossed(d2);
    double crossMag2 = cross.SquareMagnitude();
    if (crossMag2 < Precision::Confusion())
    {
      *torsion = 0.0;
      return true;
    }
    *torsion = cross.Dot(d3) / crossMag2;
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTEdgeGetPointAtParam(OCCTEdgeRef edge, double param, double* px, double* py, double* pz)
{
  if (!occtShapeIsPresent(edge) || !px || !py || !pz)
    return false;

  try
  {
    Standard_Real      f, l;
    Handle(Geom_Curve) curve = BRep_Tool::Curve(edge->edge, f, l);
    if (curve.IsNull())
      return false;

    gp_Pnt pnt;
    curve->D0(param, pnt);
    *px = pnt.X();
    *py = pnt.Y();
    *pz = pnt.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

int32_t OCCTEdgeGetCurveType(OCCTEdgeRef edge)
{
  if (!occtShapeIsPresent(edge))
    return 8; // Other

  try
  {
    BRepAdaptor_Curve adaptor(edge->edge);
    switch (adaptor.GetType())
    {
      case GeomAbs_Line:
        return 0;
      case GeomAbs_Circle:
        return 1;
      case GeomAbs_Ellipse:
        return 2;
      case GeomAbs_Hyperbola:
        return 3;
      case GeomAbs_Parabola:
        return 4;
      case GeomAbs_BezierCurve:
        return 5;
      case GeomAbs_BSplineCurve:
        return 6;
      case GeomAbs_OffsetCurve:
        return 7;
      default:
        return 8;
    }
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 8;
  }
}

// MARK: - Point Projection (v0.18.0)

OCCTSurfaceProjectionResult OCCTFaceProjectPoint(OCCTFaceRef face, double px, double py, double pz)
{
  OCCTSurfaceProjectionResult result = {};
  result.isValid                     = false;
  if (!occtShapeIsPresent(face))
    return result;

  try
  {
    Handle(Geom_Surface) surface = BRep_Tool::Surface(face->face);
    if (surface.IsNull())
      return result;

    double uMin, uMax, vMin, vMax;
    BRepTools::UVBounds(face->face, uMin, uMax, vMin, vMax);

    GeomAPI_ProjectPointOnSurf
      proj(gp_Pnt(px, py, pz), surface, uMin, uMax, vMin, vMax, Precision::Confusion());
    if (proj.NbPoints() == 0)
      return result;

    gp_Pnt nearest = proj.NearestPoint();
    result.px      = nearest.X();
    result.py      = nearest.Y();
    result.pz      = nearest.Z();
    proj.LowerDistanceParameters(result.u, result.v);
    result.distance = proj.LowerDistance();
    result.isValid  = true;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return result;
  }
}

int32_t OCCTFaceProjectPointAll(OCCTFaceRef                  face,
                                double                       px,
                                double                       py,
                                double                       pz,
                                OCCTSurfaceProjectionResult* results,
                                int32_t                      maxResults)
{
  if (!occtShapeIsPresent(face) || !results || maxResults <= 0)
    return 0;

  try
  {
    Handle(Geom_Surface) surface = BRep_Tool::Surface(face->face);
    if (surface.IsNull())
      return 0;

    double uMin, uMax, vMin, vMax;
    BRepTools::UVBounds(face->face, uMin, uMax, vMin, vMax);

    GeomAPI_ProjectPointOnSurf
      proj(gp_Pnt(px, py, pz), surface, uMin, uMax, vMin, vMax, Precision::Confusion());

    int32_t count = std::min((int32_t)proj.NbPoints(), maxResults);
    for (int32_t i = 0; i < count; i++)
    {
      gp_Pnt pnt    = proj.Point(i + 1);
      results[i].px = pnt.X();
      results[i].py = pnt.Y();
      results[i].pz = pnt.Z();
      proj.Parameters(i + 1, results[i].u, results[i].v);
      results[i].distance = proj.Distance(i + 1);
      results[i].isValid  = true;
    }
    return count;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

// Shares OCCTCurve3DProjectPoint's nearest-point-on-a-range implementation since #539. The defect
// here was the other half of that one: a bare GeomAPI_ProjectPointOnCurve honours the edge's range
// but reports extrema rather than minima, so it answered 11 for the point (0, -6, 0) against a
// half-circle edge whose nearest point is 7.81 away, and declined to answer at all (isValid
// false, surfacing as nil) whenever the nearest point was an end rather than a perpendicular
// foot, which is every point beyond the end of a straight edge. isValid now means what the header
// says it means: false only for an edge with no 3D curve to project onto.
OCCTCurveProjectionResult OCCTEdgeProjectPoint(OCCTEdgeRef edge, double px, double py, double pz)
{
  OCCTCurveProjectionResult result = {};
  result.isValid                   = false;
  if (!occtShapeIsPresent(edge))
    return result;

  try
  {
    Standard_Real      first, last;
    Handle(Geom_Curve) curve = BRep_Tool::Curve(edge->edge, first, last);
    if (curve.IsNull())
      return result;

    gp_Pnt nearest;
    if (!occtNearestPointOnCurveRange(curve,
                                      gp_Pnt(px, py, pz),
                                      first,
                                      last,
                                      Precision::Confusion(),
                                      &nearest,
                                      &result.parameter,
                                      &result.distance))
    {
      return result;
    }
    result.px      = nearest.X();
    result.py      = nearest.Y();
    result.pz      = nearest.Z();
    result.isValid = true;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return result;
  }
}

// MARK: - Shape Proximity (v0.18.0)

// #1550: proximityFaces' indices address the same enumeration face(at:) does.
//
// BRepExtrema_ShapeProximity::initSubShapes fills myShapeList1/myShapeList2 with a bare
// TopExp_Explorer(shape, TopAbs_FACE) walk, one entry per FACE OCCURRENCE, not one per distinct
// face. Shape.faces()/Shape.face(at:) read the deduplicated TopTools_IndexedMapOfShape
// occtMapSubShapes builds instead (#541), so on a shape with a genuinely shared face occurrence
// (e.g. a split/Boolean result whose two solids share the cut face) the raw
// OverlapSubShapes1()/2() indices can, from the first shared occurrence onward, name a different
// face than face(at:) does at that same index. GetSubShape1/GetSubShape2 hand back the actual
// TopoDS_Shape each raw index resolved to; remapping that through the same deduplicated map
// face(at:) reads is what makes proximityFaces' indices directly usable there, matching every
// other index-returning entry point in this bridge.
int32_t OCCTShapeProximity(OCCTShapeRef           shape1,
                           OCCTShapeRef           shape2,
                           double                 tolerance,
                           OCCTFaceProximityPair* outPairs,
                           int32_t                maxPairs,
                           double                 deflection)
{
  if (!shape1 || !shape2 || !outPairs || maxPairs <= 0)
    return 0;

  // #2879: see occtValidMeshDeflection (OCCTBridge_Internal.h) for the bound and whose call site
  // it comes from. The refusal is the `0` pairs this function already reports when the proximity
  // algorithm does not finish.
  if (!occtValidMeshDeflection(deflection))
    return 0;

  try
  {
    // BRepExtrema_ShapeProximity requires triangulated shapes
    BRepMesh_IncrementalMesh mesh1(shape1->shape, deflection);
    BRepMesh_IncrementalMesh mesh2(shape2->shape, deflection);

    BRepExtrema_ShapeProximity prox(shape1->shape, shape2->shape, (Standard_Real)tolerance);
    prox.Perform();

    if (!prox.IsDone())
      return 0;

    // #1550: one map per shape, built once for the whole batch, both in the deduplicated
    // enumeration face(at:) reads.
    TopTools_IndexedMapOfShape faceMap1;
    TopTools_IndexedMapOfShape faceMap2;
    occtMapSubShapes(shape1->shape, TopAbs_FACE, faceMap1);
    occtMapSubShapes(shape2->shape, TopAbs_FACE, faceMap2);

    // Get overlapping face indices
    const auto& overlaps1 = prox.OverlapSubShapes1();
    int32_t     count     = 0;

    for (NCollection_DataMap<int, TColStd_PackedMapOfInteger>::Iterator it(overlaps1);
         it.More() && count < maxPairs;
         it.Next())
    {
      int32_t                           face1Idx = (int32_t)it.Key();
      const TColStd_PackedMapOfInteger& face2Set = it.Value();
      // #1550: raw indices into BRepExtrema_ShapeProximity's own occurrence-walk lists, remapped
      // to the deduplicated enumeration before they leave the bridge. A miss (-1) would mean the
      // two walks had diverged; skip rather than hand back an index naming the wrong face.
      int32_t mapped1 = occtMappedIndexOf(faceMap1, prox.GetSubShape1(face1Idx));
      if (mapped1 < 0)
        continue;
      for (TColStd_PackedMapOfInteger::Iterator it2(face2Set); it2.More() && count < maxPairs;
           it2.Next())
      {
        int32_t face2Idx = (int32_t)it2.Key();
        int32_t mapped2  = occtMappedIndexOf(faceMap2, prox.GetSubShape2(face2Idx));
        if (mapped2 < 0)
          continue;
        outPairs[count].face1Index = mapped1;
        outPairs[count].face2Index = mapped2;
        count++;
      }
    }
    return count;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

#include <BOPAlgo_CheckerSI.hxx>
#include <BOPAlgo_Alerts.hxx>
#include <BOPDS_DS.hxx>
#include <BOPDS_Pair.hxx>

bool OCCTShapeSelfIntersects(OCCTShapeRef shape)
{
  // BOPAlgo_CheckerSI::Perform dereferences a null TopoDS_Shape. Measured against the pinned
  // kernel, that is a SIGSEGV in a standalone process, for a default-constructed shape and for the
  // Nullify()d copy Shape.nullified hands back alike. Removing this guard takes the test binary
  // down on 12 of 15 runs, and on the other 3 returns HasErrors() instead, a wrong answer rather
  // than a fault. A signal would not reach the catch below, so refuse the shape here.
  if (!occtShapeIsPresent(shape))
    return false;

  try
  {
    BOPAlgo_CheckerSI    checker;
    TopTools_ListOfShape shapes;
    shapes.Append(shape->shape);
    checker.SetArguments(shapes);
    checker.Perform();

    // HasErrors() is BOPAlgo_Options' "did this algorithm fail" flag, not "did it find an
    // interference"; returning it as the answer was #1088. The result lives in
    // BOPDS_DS::Interferences(), walked below as BOPAlgo_ArgumentAnalyzer::TestSelfInterferences
    // walks it.
    //
    // The error test comes first, and it is what makes the map safe to read. Perform() reaches
    // PostTreat(), which is what leaves the map holding only genuine interferences, exactly when
    // HasErrors() is false; its one other error-free exit is a user break, and this function
    // installs no Message_ProgressIndicator, so that exit is unreachable and HasErrors() == false
    // means the run completed. Giving this call a timeout would break that: an interrupted run
    // leaves the pave filler's raw pairs in the map, and a clean box then reports three of them.
    if (checker.HasErrors())
      return false;

    const BOPDS_DS* ds = checker.PDS();
    if (!ds)
      return false;

    NCollection_Map<BOPDS_Pair>::Iterator it(ds->Interferences());
    for (; it.More(); it.Next())
    {
      int n1 = 0, n2 = 0;
      it.Value().Indices(n1, n2);
      // A pair involving a shape the pave filler created is not an interference of the input.
      if (ds->IsNewShape(n1) || ds->IsNewShape(n2))
        continue;
      return true;
    }
    return false;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTShapeInertiaProperties(OCCTShapeRef shape, OCCTInertiaProperties* outProps)
{
  if (!shape || !outProps)
    return false;
  try
  {
    GProp_GProps props;
    if (!occtVolumeMassProperties(shape->shape, props))
      return false;

    outProps->volume  = props.Mass();
    gp_Pnt cm         = props.CentreOfMass();
    outProps->centerX = cm.X();
    outProps->centerY = cm.Y();
    outProps->centerZ = cm.Z();

    gp_Mat mat           = props.MatrixOfInertia();
    outProps->inertia[0] = mat(1, 1);
    outProps->inertia[1] = mat(1, 2);
    outProps->inertia[2] = mat(1, 3);
    outProps->inertia[3] = mat(2, 1);
    outProps->inertia[4] = mat(2, 2);
    outProps->inertia[5] = mat(2, 3);
    outProps->inertia[6] = mat(3, 1);
    outProps->inertia[7] = mat(3, 2);
    outProps->inertia[8] = mat(3, 3);

    GProp_PrincipalProps pp = props.PrincipalProperties();
    double               Ix, Iy, Iz;
    pp.Moments(Ix, Iy, Iz);
    outProps->principalIx = Ix;
    outProps->principalIy = Iy;
    outProps->principalIz = Iz;

    gp_Vec v1                  = pp.FirstAxisOfInertia();
    gp_Vec v2                  = pp.SecondAxisOfInertia();
    gp_Vec v3                  = pp.ThirdAxisOfInertia();
    outProps->principalAxes[0] = v1.X();
    outProps->principalAxes[1] = v1.Y();
    outProps->principalAxes[2] = v1.Z();
    outProps->principalAxes[3] = v2.X();
    outProps->principalAxes[4] = v2.Y();
    outProps->principalAxes[5] = v2.Z();
    outProps->principalAxes[6] = v3.X();
    outProps->principalAxes[7] = v3.Y();
    outProps->principalAxes[8] = v3.Z();

    outProps->hasSymmetryAxis  = pp.HasSymmetryAxis();
    outProps->hasSymmetryPoint = pp.HasSymmetryPoint();

    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTShapeSurfaceInertiaProperties(OCCTShapeRef shape, OCCTInertiaProperties* outProps)
{
  if (!shape || !outProps)
    return false;
  try
  {
    GProp_GProps props;
    if (!occtSurfaceMassProperties(shape->shape, props))
      return false;

    outProps->volume  = props.Mass(); // Surface area in this context
    gp_Pnt cm         = props.CentreOfMass();
    outProps->centerX = cm.X();
    outProps->centerY = cm.Y();
    outProps->centerZ = cm.Z();

    gp_Mat mat           = props.MatrixOfInertia();
    outProps->inertia[0] = mat(1, 1);
    outProps->inertia[1] = mat(1, 2);
    outProps->inertia[2] = mat(1, 3);
    outProps->inertia[3] = mat(2, 1);
    outProps->inertia[4] = mat(2, 2);
    outProps->inertia[5] = mat(2, 3);
    outProps->inertia[6] = mat(3, 1);
    outProps->inertia[7] = mat(3, 2);
    outProps->inertia[8] = mat(3, 3);

    GProp_PrincipalProps pp = props.PrincipalProperties();
    double               Ix, Iy, Iz;
    pp.Moments(Ix, Iy, Iz);
    outProps->principalIx = Ix;
    outProps->principalIy = Iy;
    outProps->principalIz = Iz;

    gp_Vec v1                  = pp.FirstAxisOfInertia();
    gp_Vec v2                  = pp.SecondAxisOfInertia();
    gp_Vec v3                  = pp.ThirdAxisOfInertia();
    outProps->principalAxes[0] = v1.X();
    outProps->principalAxes[1] = v1.Y();
    outProps->principalAxes[2] = v1.Z();
    outProps->principalAxes[3] = v2.X();
    outProps->principalAxes[4] = v2.Y();
    outProps->principalAxes[5] = v2.Z();
    outProps->principalAxes[6] = v3.X();
    outProps->principalAxes[7] = v3.Y();
    outProps->principalAxes[8] = v3.Z();

    outProps->hasSymmetryAxis  = pp.HasSymmetryAxis();
    outProps->hasSymmetryPoint = pp.HasSymmetryPoint();

    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

// MARK: - Wire / Curve Properties (v0.9.0)

OCCTCurveInfo OCCTWireGetCurveInfo(OCCTWireRef wire)
{
  OCCTCurveInfo result = {};
  result.isValid       = false;
  if (!wire)
    return result;

  try
  {
    BRepAdaptor_CompCurve curve(wire->wire);

    // Get length: the same subdivided measurement OCCTWireGetLength makes, so the two
    // spellings of a wire's length cannot disagree on an elliptical edge. #603.
    result.length = occtAdaptorArcLength(curve, curve.FirstParameter(), curve.LastParameter());

    // Get closed/periodic status
    result.isClosed   = curve.IsClosed();
    result.isPeriodic = curve.IsPeriodic();

    // Get start point
    Standard_Real first   = curve.FirstParameter();
    Standard_Real last    = curve.LastParameter();
    gp_Pnt        startPt = curve.Value(first);
    gp_Pnt        endPt   = curve.Value(last);

    result.startX = startPt.X();
    result.startY = startPt.Y();
    result.startZ = startPt.Z();
    result.endX   = endPt.X();
    result.endY   = endPt.Y();
    result.endZ   = endPt.Z();

    result.isValid = true;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return result;
  }
}

double OCCTWireGetLength(OCCTWireRef wire)
{
  if (!wire)
    return -1.0;

  try
  {
    BRepAdaptor_CompCurve curve(wire->wire);
    // A BRepAdaptor_CompCurve reports one GeomAbs_CN interval per edge span, so a wire made of
    // lines and circles was already exact, but one elliptical edge in it measured 1.485%
    // long, because that edge's span still got a single quadrature. #603.
    return occtAdaptorArcLength(curve, curve.FirstParameter(), curve.LastParameter());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1.0;
  }
}

bool OCCTWireGetPointAt(OCCTWireRef wire, double param, double* x, double* y, double* z)
{
  if (!wire || !x || !y || !z)
    return false;

  try
  {
    BRepAdaptor_CompCurve curve(wire->wire);
    Standard_Real         first = curve.FirstParameter();
    Standard_Real         last  = curve.LastParameter();

    // Map normalized parameter [0,1] to actual parameter range
    Standard_Real actualParam = first + param * (last - first);

    gp_Pnt pt = curve.Value(actualParam);
    *x        = pt.X();
    *y        = pt.Y();
    *z        = pt.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTWireGetTangentAt(OCCTWireRef wire, double param, double* tx, double* ty, double* tz)
{
  if (!wire || !tx || !ty || !tz)
    return false;

  try
  {
    BRepAdaptor_CompCurve curve(wire->wire);
    Standard_Real         first = curve.FirstParameter();
    Standard_Real         last  = curve.LastParameter();

    // Map normalized parameter [0,1] to actual parameter range
    Standard_Real actualParam = first + param * (last - first);

    gp_Pnt pt;
    gp_Vec tangent;
    curve.D1(actualParam, pt, tangent);

    // Normalize the tangent
    if (tangent.Magnitude() > 1e-10)
    {
      tangent.Normalize();
    }

    *tx = tangent.X();
    *ty = tangent.Y();
    *tz = tangent.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

// #595: the -1.0 error sentinel became a bool, and the degenerate branch below stopped answering 0.
// This one already reached Swift as an optional, but only through -1.0, the null-derivative case
// returned 0.0, a straight wire's real curvature, so the optional never fired for the case that
// actually has no answer.
bool OCCTWireGetCurvatureAt(OCCTWireRef wire, double param, double* curvature)
{
  *curvature = 0.0;
  if (!wire)
    return false;

  try
  {
    BRepAdaptor_CompCurve curve(wire->wire);
    Standard_Real         first = curve.FirstParameter();
    Standard_Real         last  = curve.LastParameter();

    // Map normalized parameter [0,1] to actual parameter range
    Standard_Real actualParam = first + param * (last - first);

    // Get first and second derivatives
    gp_Pnt pt;
    gp_Vec d1, d2;
    curve.D2(actualParam, pt, d1, d2);

    // Curvature formula: κ = |d1 × d2| / |d1|³
    gp_Vec cross = d1.Crossed(d2);
    double d1Mag = d1.Magnitude();
    // A null first derivative is a cusp: the formula divides by it, and unlike
    // GeomLProp_CLProps this hand-rolled path has no RealLast() sentinel to report instead.
    // Nothing is the answer here, not zero.
    if (d1Mag < 1e-10)
      return false;

    *curvature = cross.Magnitude() / (d1Mag * d1Mag * d1Mag);
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

OCCTCurvePoint OCCTWireGetCurvePointAt(OCCTWireRef wire, double param)
{
  OCCTCurvePoint result = {};
  result.isValid        = false;
  result.hasNormal      = false;
  if (!wire)
    return result;

  try
  {
    BRepAdaptor_CompCurve curve(wire->wire);
    Standard_Real         first = curve.FirstParameter();
    Standard_Real         last  = curve.LastParameter();

    // Map normalized parameter [0,1] to actual parameter range
    Standard_Real actualParam = first + param * (last - first);

    // Get position and derivatives
    gp_Pnt pt;
    gp_Vec d1, d2;
    curve.D2(actualParam, pt, d1, d2);

    result.posX = pt.X();
    result.posY = pt.Y();
    result.posZ = pt.Z();

    // Normalize tangent (d1)
    double d1Mag = d1.Magnitude();
    if (d1Mag > 1e-10)
    {
      gp_Vec tangent = d1.Divided(d1Mag);
      result.tanX    = tangent.X();
      result.tanY    = tangent.Y();
      result.tanZ    = tangent.Z();

      // Compute curvature: κ = |d1 × d2| / |d1|³
      gp_Vec cross     = d1.Crossed(d2);
      result.curvature = cross.Magnitude() / (d1Mag * d1Mag * d1Mag);

      // Compute principal normal if curvature is non-zero
      // Normal = (d1 × d2) × d1, normalized, pointing toward center of curvature
      if (result.curvature > 1e-10)
      {
        // Principal normal is perpendicular to tangent, in the osculating plane
        // N = (T' - (T' · T)T) / |T' - (T' · T)T|
        // For arc-length parameterization, T' is already perpendicular to T
        // For general parameterization, we use: N = d2 - (d2 · T)T, normalized
        gp_Vec T(result.tanX, result.tanY, result.tanZ);
        double d2DotT    = d2.Dot(T);
        gp_Vec normalDir = d2 - T.Multiplied(d2DotT);
        double normalMag = normalDir.Magnitude();
        if (normalMag > 1e-10)
        {
          normalDir.Divide(normalMag);
          result.normX     = normalDir.X();
          result.normY     = normalDir.Y();
          result.normZ     = normalDir.Z();
          result.hasNormal = true;
        }
      }
    }
    else
    {
      result.tanX = result.tanY = result.tanZ = 0.0;
      result.curvature                        = 0.0;
    }

    result.isValid = true;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return result;
  }
}

// MARK: - BRepGProp_Face (v0.45)
bool OCCTFaceGetNaturalBounds(OCCTFaceRef face,
                              double*     uMin,
                              double*     uMax,
                              double*     vMin,
                              double*     vMax)
{
  if (!occtShapeIsPresent(face) || !uMin || !uMax || !vMin || !vMax)
    return false;
  try
  {
    BRepGProp_Face gpropFace(face->face);
    gpropFace.Bounds(*uMin, *uMax, *vMin, *vMax);
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFaceEvaluateNormalAtUV(OCCTFaceRef face,
                                double      u,
                                double      v,
                                double*     px,
                                double*     py,
                                double*     pz,
                                double*     nx,
                                double*     ny,
                                double*     nz)
{
  if (!occtShapeIsPresent(face) || !px || !py || !pz || !nx || !ny || !nz)
    return false;
  try
  {
    BRepGProp_Face gpropFace(face->face);
    gp_Pnt         point;
    gp_Vec         normal;
    gpropFace.Normal(u, v, point, normal);
    *px = point.X();
    *py = point.Y();
    *pz = point.Z();
    *nx = normal.X();
    *ny = normal.Y();
    *nz = normal.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

// MARK: - GProp Principal Inertia (v0.46)
bool OCCTShapeVolumeInertia(OCCTShapeRef shape, OCCTVolumeInertiaResult* result)
{
  if (!shape || !result)
    return false;
  try
  {
    GProp_GProps props;
    if (!occtVolumeMassProperties(shape->shape, props))
      return false;

    result->volume = props.Mass();

    gp_Pnt com      = props.CentreOfMass();
    result->centerX = com.X();
    result->centerY = com.Y();
    result->centerZ = com.Z();

    // Matrix of inertia about center of mass. This used to recompute the whole framework into a
    // second GProp_GProps before reading it, which cost a second integration for an identical
    // answer. MatrixOfInertia() is already referenced to the centre of mass.
    gp_Mat mat         = props.MatrixOfInertia();
    result->inertia[0] = mat(1, 1);
    result->inertia[1] = mat(1, 2);
    result->inertia[2] = mat(1, 3);
    result->inertia[3] = mat(2, 1);
    result->inertia[4] = mat(2, 2);
    result->inertia[5] = mat(2, 3);
    result->inertia[6] = mat(3, 1);
    result->inertia[7] = mat(3, 2);
    result->inertia[8] = mat(3, 3);

    // Principal properties
    GProp_PrincipalProps principal = props.PrincipalProperties();
    double               I1, I2, I3;
    principal.Moments(I1, I2, I3);
    result->principalMoment1 = I1;
    result->principalMoment2 = I2;
    result->principalMoment3 = I3;

    const gp_Vec& a1 = principal.FirstAxisOfInertia();
    result->axis1X   = a1.X();
    result->axis1Y   = a1.Y();
    result->axis1Z   = a1.Z();

    const gp_Vec& a2 = principal.SecondAxisOfInertia();
    result->axis2X   = a2.X();
    result->axis2Y   = a2.Y();
    result->axis2Z   = a2.Z();

    const gp_Vec& a3 = principal.ThirdAxisOfInertia();
    result->axis3X   = a3.X();
    result->axis3Y   = a3.Y();
    result->axis3Z   = a3.Z();

    principal.RadiusOfGyration(result->gyrationRadius1,
                               result->gyrationRadius2,
                               result->gyrationRadius3);

    // Same `principal` object OCCTShapeInertiaProperties reads these from, #848.
    result->hasSymmetryAxis  = principal.HasSymmetryAxis();
    result->hasSymmetryPoint = principal.HasSymmetryPoint();

    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTShapeSurfaceInertia(OCCTShapeRef shape, OCCTSurfaceInertiaResult* result)
{
  if (!shape || !result)
    return false;
  try
  {
    GProp_GProps props;
    if (!occtSurfaceMassProperties(shape->shape, props))
      return false;

    result->area = props.Mass();

    gp_Pnt com      = props.CentreOfMass();
    result->centerX = com.X();
    result->centerY = com.Y();
    result->centerZ = com.Z();

    gp_Mat mat         = props.MatrixOfInertia();
    result->inertia[0] = mat(1, 1);
    result->inertia[1] = mat(1, 2);
    result->inertia[2] = mat(1, 3);
    result->inertia[3] = mat(2, 1);
    result->inertia[4] = mat(2, 2);
    result->inertia[5] = mat(2, 3);
    result->inertia[6] = mat(3, 1);
    result->inertia[7] = mat(3, 2);
    result->inertia[8] = mat(3, 3);

    GProp_PrincipalProps principal = props.PrincipalProperties();
    double               I1, I2, I3;
    principal.Moments(I1, I2, I3);
    result->principalMoment1 = I1;
    result->principalMoment2 = I2;
    result->principalMoment3 = I3;

    // Same `principal` object OCCTShapeSurfaceInertiaProperties reads these from, #848.
    result->hasSymmetryAxis  = principal.HasSymmetryAxis();
    result->hasSymmetryPoint = principal.HasSymmetryPoint();

    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

// MARK: - GeomLProp CL/SL Props (v0.63)
// --- GeomLProp_CLProps ---

OCCTCurveLocalProps OCCTGeomLPropCLProps(OCCTShapeRef edgeShape, double param)
{
  OCCTCurveLocalProps result = {};
  if (!occtShapeIsPresent(edgeShape))
    return result;
  try
  {
    TopoDS_Edge        edge = TopoDS::Edge(edgeShape->shape);
    double             f, l;
    Handle(Geom_Curve) curve = BRep_Tool::Curve(edge, f, l);
    if (curve.IsNull())
      return result;

    // Was its own 1e-6 resolution, the third value the bridge passed to a GeomLProp_* props
    // (Precision::Confusion() from the canonical Curve3D/Surface entry points, 1e-10 from the
    // Local* family) and the same one #405 removed from OCCTSurfaceCurvatures, so this
    // reported a different answer than Edge.curvature3D(at:) for the same edge and parameter.
    GeomLProp_CLProps props = occtCurveLocalProps(curve, param, 2);
    gp_Pnt            pt    = props.Value();
    result.px               = pt.X();
    result.py               = pt.Y();
    result.pz               = pt.Z();
    // Asked before Curvature(), which is only meaningful once the tangent is established; the
    // old order relied on Curvature() raising, and it raises through
    // LProp_NotDefined_Raise_if, which compiles out under No_Exception.
    result.tangentDefined = props.IsTangentDefined();

    if (result.tangentDefined)
    {
      result.curvature = props.Curvature();

      gp_Dir tangent;
      props.Tangent(tangent);
      result.tx = tangent.X();
      result.ty = tangent.Y();
      result.tz = tangent.Z();

      // Rejects a cusp's RealLast() curvature too: Normal() raises on it, but
      // CentreOfCurvature() does not, and used to yield (nan, inf, nan) (#494).
      result.curvatureInvertible = occtCurveCurvatureIsInvertible(result.curvature);
      if (result.curvatureInvertible)
      {
        gp_Dir normal;
        props.Normal(normal);
        result.nx = normal.X();
        result.ny = normal.Y();
        result.nz = normal.Z();

        gp_Pnt center;
        props.CentreOfCurvature(center);
        result.cx = center.X();
        result.cy = center.Y();
        result.cz = center.Z();
      }
    }
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
  return result;
}

// --- GeomLProp_SLProps ---

OCCTSurfaceLocalProps OCCTGeomLPropSLProps(OCCTShapeRef faceShape, double u, double v)
{
  OCCTSurfaceLocalProps result = {};
  if (!occtShapeIsPresent(faceShape))
    return result;
  try
  {
    TopoDS_Face          face = TopoDS::Face(faceShape->shape);
    Handle(Geom_Surface) surf = BRep_Tool::Surface(face);
    if (surf.IsNull())
      return result;

    // Same 1e-6 drift as OCCTGeomLPropCLProps above: this disagreed with
    // OCCTFaceGetGaussianCurvature/MeanCurvature/PrincipalCurvatures, which read the same
    // quantities off the same surface through Precision::Confusion() props (#494).
    GeomLProp_SLProps props = occtSurfaceLocalProps(surf, u, v, 2);
    gp_Pnt            pt    = props.Value();
    result.px               = pt.X();
    result.py               = pt.Y();
    result.pz               = pt.Z();

    result.normalDefined = props.IsNormalDefined();
    if (result.normalDefined)
    {
      gp_Dir n  = props.Normal();
      result.nx = n.X();
      result.ny = n.Y();
      result.nz = n.Z();
    }

    if (props.IsTangentUDefined())
    {
      gp_Dir tu;
      props.TangentU(tu);
      result.tuX = tu.X();
      result.tuY = tu.Y();
      result.tuZ = tu.Z();
    }
    if (props.IsTangentVDefined())
    {
      gp_Dir tv;
      props.TangentV(tv);
      result.tvX = tv.X();
      result.tvY = tv.Y();
      result.tvZ = tv.Z();
    }

    result.curvatureDefined = props.IsCurvatureDefined();
    if (result.curvatureDefined)
    {
      result.maxCurvature      = props.MaxCurvature();
      result.minCurvature      = props.MinCurvature();
      result.meanCurvature     = props.MeanCurvature();
      result.gaussianCurvature = props.GaussianCurvature();
      result.isUmbilic         = props.IsUmbilic();
    }
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
  return result;
}

// MARK: - BRepGProp_MeshCinert + MeshProps (v0.74)
// --- BRepGProp_MeshCinert ---

int32_t OCCTMeshCinertPreparePolygon(OCCTEdgeRef _Nonnull edge,
                                     double* _Nonnull coords,
                                     int32_t maxPoints)
{
  if (!edge)
    return 0;
  try
  {
    Handle(NCollection_HArray1<gp_Pnt>) polyPts;
    BRepGProp_MeshCinert::PreparePolygon(TopoDS::Edge(edge->edge), polyPts);
    if (polyPts.IsNull() || polyPts->Length() == 0)
      return 0;
    int32_t count = std::min((int32_t)polyPts->Length(), maxPoints);
    for (int32_t i = 0; i < count; i++)
    {
      const gp_Pnt& pt  = polyPts->Value(polyPts->Lower() + i);
      coords[i * 3]     = pt.X();
      coords[i * 3 + 1] = pt.Y();
      coords[i * 3 + 2] = pt.Z();
    }
    return count;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

OCCTMeshCinertResult OCCTMeshCinertCompute(const double* _Nonnull coords, int32_t pointCount)
{
  OCCTMeshCinertResult result = {};
  if (pointCount < 2)
    return result;
  try
  {
    NCollection_Array1<gp_Pnt> points(1, pointCount);
    for (int32_t i = 0; i < pointCount; i++)
    {
      points.SetValue(i + 1, gp_Pnt(coords[i * 3], coords[i * 3 + 1], coords[i * 3 + 2]));
    }
    BRepGProp_MeshCinert cinert;
    cinert.SetLocation(gp_Pnt(0, 0, 0));
    cinert.Perform(points);
    result.mass    = cinert.Mass();
    gp_Pnt cm      = cinert.CentreOfMass();
    result.centerX = cm.X();
    result.centerY = cm.Y();
    result.centerZ = cm.Z();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
  return result;
}

// --- BRepGProp_MeshProps ---

OCCTMeshPropsResult OCCTMeshPropsCompute(OCCTFaceRef _Nonnull face, OCCTMeshPropsType type)
{
  OCCTMeshPropsResult result = {};
  if (!face)
    return result;
  try
  {
    TopLoc_Location            loc;
    Handle(Poly_Triangulation) tri = BRep_Tool::Triangulation(TopoDS::Face(face->face), loc);
    if (tri.IsNull())
      return result;

    BRepGProp_MeshProps::BRepGProp_MeshObjType objType =
      (type == OCCTMeshPropsSurface) ? BRepGProp_MeshProps::Sinert : BRepGProp_MeshProps::Vinert;
    BRepGProp_MeshProps props(objType);
    props.SetLocation(gp_Pnt(0, 0, 0));
    props.Perform(tri, loc, TopoDS::Face(face->face).Orientation());
    result.mass    = props.Mass();
    gp_Pnt cm      = props.CentreOfMass();
    result.centerX = cm.X();
    result.centerY = cm.Y();
    result.centerZ = cm.Z();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
  return result;
}

// MARK: - BRepGProp Cinert / Sinert / Vinert (v0.75)
// --- BRepGProp_Cinert ---

OCCTCurveInertiaResult OCCTBRepGPropCinert(OCCTEdgeRef _Nonnull edge)
{
  OCCTCurveInertiaResult result = {};
  if (!occtShapeIsPresent(edge))
    return result;
  try
  {
    BRepAdaptor_Curve curve(TopoDS::Edge(edge->edge));
    BRepGProp_Cinert  cinert(curve, gp_Pnt(0, 0, 0));
    result.mass    = cinert.Mass();
    gp_Pnt cm      = cinert.CentreOfMass();
    result.centerX = cm.X();
    result.centerY = cm.Y();
    result.centerZ = cm.Z();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
  return result;
}

// --- BRepGProp_Sinert ---

// #2204: a BRepGProp_Sinert integral needs the face's own BRepGProp_Domain, and neither Sinert
// overload builds one for you. Perform(face, eps) builds an EMPTY one
// (BRepGProp_Sinert.cxx:96-100), so the adaptive path integrated nothing and every face answered
// area 0; Perform(face) takes the no-domain Gauss overload, which integrates the surface over its
// natural UV bounds and so over-reports any face the wires trim. Measured on one 20x20 plate face
// with a radius-3 hole: 400 from Perform(face), 371.7256661176920 from OCCTFaceGetArea (which goes
// through BRepGProp::SurfaceProperties) for the same face, the difference being the hole.
//
// BRepGProp::surfaceProperties (BRepGProp.cxx:225-241) is the production caller behind every
// BRepGProp::SurfaceProperties entry point, STEP/IGES import measurement included, and it loads
// the domain from the face whenever the face has wires:
//
//   BF.Load(F);
//   bool IsNatRestr = (F.NbChildren() == 0);
//   if (!IsNatRestr) { BD.Init(F); }
//   if (Eps < 1.0) { G.Perform(BF, BD, Eps); Error = G.GetEpsilon(); }
//   else           { if (IsNatRestr) G.Perform(BF); else G.Perform(BF, BD); }
//
// The adaptive branch passes BD unconditionally because BRepGProp_Gauss re-derives the same
// NbChildren() == 0 test from the face itself (BRepGProp_Gauss.cxx:585-588) and ignores the domain
// for a naturally restricted one. occtLoadFaceDomain is that rule, once.
//
// #2806: the same rule, from the same page, for BRepGProp_Vinert and BRepGProp_VinertGK.
// volumePropertiesFaces (BRepGProp.cxx:355-390) and volumePropertiesGK (BRepGProp.cxx:698-710) are
// the production loops behind BRepGProp::VolumeProperties and ::VolumePropertiesGK, and both load
// the domain from the face whenever the face has wires, in the same four lines. The helper is
// shared rather than duplicated because the rule is a property of the face, not of the integrand:
// BRepGProp_Domain::Init(F) walks the face's own edges and takes F.Oriented(TopAbs_FORWARD)
// itself (BRepGProp_Domain.lxx:41), so the boundary it hands the integrator does not depend on the
// face's orientation, and neither does this test.
static bool occtLoadFaceDomain(const TopoDS_Face& face, BRepGProp_Domain& domain)
{
  if (face.NbChildren() == 0)
    return false; // naturally restricted: the surface's own bounds ARE the face
  domain.Init(face);
  return true;
}

OCCTFaceSurfaceInertia OCCTBRepGPropSinert(OCCTFaceRef _Nonnull face)
{
  OCCTFaceSurfaceInertia result = {};
  if (!occtShapeIsPresent(face))
    return result;
  try
  {
    const TopoDS_Face& f = TopoDS::Face(face->face);
    BRepGProp_Face     gpropFace(f);
    BRepGProp_Domain   domain;
    BRepGProp_Sinert   sinert;
    sinert.SetLocation(gp_Pnt(0, 0, 0));
    if (occtLoadFaceDomain(f, domain))
      sinert.Perform(gpropFace, domain);
    else
      sinert.Perform(gpropFace);
    result.mass    = sinert.Mass();
    gp_Pnt cm      = sinert.CentreOfMass();
    result.centerX = cm.X();
    result.centerY = cm.Y();
    result.centerZ = cm.Z();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
  return result;
}

OCCTFaceSurfaceInertia OCCTBRepGPropSinertAdaptive(OCCTFaceRef _Nonnull face, double epsilon)
{
  OCCTFaceSurfaceInertia result = {};
  if (!occtShapeIsPresent(face))
    return result;
  try
  {
    const TopoDS_Face& f = TopoDS::Face(face->face);
    BRepGProp_Face     gpropFace(f);
    BRepGProp_Domain   domain;
    BRepGProp_Sinert   sinert;
    sinert.SetLocation(gp_Pnt(0, 0, 0));
    // Discarded deliberately: the adaptive overload passes the domain either way, because
    // BRepGProp_Gauss re-derives NbChildren() == 0 itself. See the note above the helper.
    (void)occtLoadFaceDomain(f, domain);
    double err     = sinert.Perform(gpropFace, domain, epsilon);
    result.mass    = sinert.Mass();
    result.epsilon = err;
    gp_Pnt cm      = sinert.CentreOfMass();
    result.centerX = cm.X();
    result.centerY = cm.Y();
    result.centerZ = cm.Z();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
  return result;
}

// --- BRepGProp_Vinert ---

// #2806: what volumePropertiesFaces (BRepGProp.cxx:322-400) does about orientation, since a volume
// integral over a face depends on the face's sense in a way an area integral does not.
//
// It does nothing to the integrand and nothing to the domain. The sign lives one level down, in
// BRepGProp_Face::Load, which records mySReverse = (F.Orientation() == TopAbs_REVERSED)
// (BRepGProp_Face.cxx:196) and reverses the normal it hands the integrator
// (BRepGProp_Face.cxx:206), so loading the oriented face is the whole of it. The loop's own two
// orientation acts are both shape-level and neither applies to one face measured on its own:
//
//   1. it integrates only a FORWARD or REVERSED face, skipping INTERNAL and EXTERNAL ones, which
//      bound no volume;
//   2. under SkipShared it de-duplicates FORWARD and REVERSED faces in two separate maps, so a
//      seam face shared by two shells is counted once per sense.
//
// So this function stays a faithful single-face wrapper: it reports the face it was handed, with
// the sign its orientation gives it, and the caller-visible consequence of (1) is documented on
// Face.volumeInertia rather than reproduced here.

OCCTFaceVolumeInertia OCCTBRepGPropVinert(OCCTFaceRef _Nonnull face)
{
  OCCTFaceVolumeInertia result = {};
  if (!occtShapeIsPresent(face))
    return result;
  try
  {
    const TopoDS_Face& f = TopoDS::Face(face->face);
    BRepGProp_Face     gpropFace(f);
    BRepGProp_Domain   domain;
    BRepGProp_Vinert   vinert;
    vinert.SetLocation(gp_Pnt(0, 0, 0));
    if (occtLoadFaceDomain(f, domain))
      vinert.Perform(gpropFace, domain);
    else
      vinert.Perform(gpropFace);
    result.mass    = vinert.Mass();
    gp_Pnt cm      = vinert.CentreOfMass();
    result.centerX = cm.X();
    result.centerY = cm.Y();
    result.centerZ = cm.Z();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
  return result;
}

OCCTFaceVolumeInertia OCCTBRepGPropVinertPlane(OCCTFaceRef _Nonnull face,
                                               double planeNX,
                                               double planeNY,
                                               double planeNZ,
                                               double planeDist)
{
  OCCTFaceVolumeInertia result = {};
  if (!occtShapeIsPresent(face))
    return result;
  try
  {
    const TopoDS_Face& f = TopoDS::Face(face->face);
    BRepGProp_Face     gpropFace(f);
    gp_Dir             normal(planeNX, planeNY, planeNZ);
    // #2873: no mirror here since #3015. Carried patch 0048 corrects the kernel's offset sign, so
    // this hands the kernel the plane at planeDist. The comment below is the derivation and the
    // measurement, and the history of the minus this line used to carry.
    gp_Pln           plane(gp_Pnt(normal.XYZ() * planeDist), normal);
    BRepGProp_Domain domain;
    BRepGProp_Vinert vinert;
    vinert.SetLocation(gp_Pnt(0, 0, 0));
    // #2806: the same domain rule as the by-point overload above, and since 0043 (see below) it
    // changes the value rather than merely being ready to: without it a trimmed face is integrated
    // over the surface's natural UV bounds and its column over-reports.
    if (occtLoadFaceDomain(f, domain))
      vinert.Perform(gpropFace, domain, plane);
    else
      vinert.Perform(gpropFace, plane);
    // #2827: BRepGProp_Vinert's by-plane mass USED to be always exactly 0, whatever the face and
    // whatever the plane. BRepGProp_Gauss::convert (BRepGProp_Gauss.cxx:494-528) computed it
    // correctly in its four-argument form and then overwrote it in the six-argument one, whose
    // `if (std::abs(theInertia.Mass) >= EPS_DIM && theIsByPoint)` kept the value only for the
    // by-point form; the else branch, written for the vanishing-mass case, set theOutMass = 0.0 and
    // the centre of mass to (0, 0, 0) for every by-plane call. Carried patch
    // Scripts/patches/0043-BRepGProp_Gauss-keeps-the-by-plane-mass-2827.patch drops the condition
    // and is PINNED from v4.0.0-kernel.3, so what this function returns is now a measurement. A
    // consumer resolving an older asset still gets the zero. The wasm kernel carries the patch too
    // since its v4.0.0-kernel.4 rebuild (Scripts/wasm-kernel-pin.txt).
    //
    // What it measures, which had to be derived because OCCT has no caller of this path to copy
    // (BRepGProp.cxx:311 is its only BRepGProp_Vinert call site and passes a point): the integrand
    // is (n_hat . n_face) * d1 * dS with d1 affine in the point and gradient n_hat
    // (BRepGProp_Gauss.cxx:340-348), so each face's mass is the signed volume of the column between
    // it and the plane. Two identities follow for any plane, and both are asserted against
    // BRepGProp::VolumeProperties in BRepGPropVinertTests: the per-face sum over a closed shell is
    // the enclosed volume, and the mass-weighted sum of the per-face centres is the solid's first
    // moment. Scripts/repro/2827/patched-kernel-transcript.txt is the measurement.
    //
    // #2873, and why the gp_Pln built above used to be mirrored through the origin. The next three
    // paragraphs describe the kernel without 0048, which is what this function was written against.
    // The kernel's by-plane
    // integrand consumes theCoeff[0..3] as the plane n_hat . X = theCoeff[3] and subtracts that
    // fourth entry, in both of OCCT's by-plane implementations: BRepGProp_Gauss.cxx:343 for
    // BRepGProp_Vinert, BRepGProp_UFunction.cxx:99 for BRepGProp_VinertGK. What is wrong is the one
    // conversion that fills theCoeff from a gp_Pln, at BRepGProp_Vinert.cxx:279 and at
    // BRepGProp_VinertGK.cxx:219 and :244. gp_Pln::Coefficients answers the n_hat . X + d = 0 form,
    // so feeding its d into an n_hat . X = ... slot inverts the offset and the result is measured
    // about the plane mirrored through the origin.
    //
    // Measured, not argued: Scripts/repro/2873/transcript.txt, on a cap at z = 2. Handed the plane
    // as-is, d1 reads 2, 3, -98, 7 for planes at z = 0, 1, -100 and 5, where the geometric signed
    // distance is 2, 1, 102, -3, and the column's centroid comes back at z = 0.5 for the plane at
    // z = 1, which is the midpoint to z = -1. Both implementations print the same numbers and they
    // share no integrator, so that is a second construction rather than a re-run. SetLocation moves
    // nothing, at the origin, at (0, 0, 3) or at (-4, 11, 2.5): the - n_hat . loc re-basing cancels
    // the P - loc the integrand works in, exactly, which is what a distance to a plane has to do.
    // So there is ONE defect here, the offset's sign, and not the two #2873 was filed with.
    //
    // This function is handed (planeNormal, planeDistance) and picked the gp_Pln that represents
    // them, so the mirror was part of that conversion rather than a correction applied to an object
    // a caller owns. With it, d1 was the signed distance to the plane at planeDistance for all four
    // offsets and all three locations above, the centroid was the column's own, and both of #2827's
    // aggregate identities stayed exact.
    //
    // THE KERNEL IS FIXED AND THE MINUS IS GONE (#3015). Carried patch 0048 corrects the
    // conversion at all five sites, and this function now hands the kernel the plane the caller
    // named. The mirror had to go in the same change that pinned 0048: a kernel carrying the
    // patch plus the mirror measures about the mirrored plane again, which is what
    // BRepGPropVinertTests' two sign assertions caught on PR #3014 before the repin.
    result.mass    = vinert.Mass();
    gp_Pnt cm      = vinert.CentreOfMass();
    result.centerX = cm.X();
    result.centerY = cm.Y();
    result.centerZ = cm.Z();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
  return result;
}

// MARK: - BRepGProp_VinertGK (v0.79)
// --- BRepGProp_VinertGK ---
OCCTVinertGKResult OCCTBRepGPropVinertGK(OCCTShapeRef _Nonnull faceRef,
                                         double locX,
                                         double locY,
                                         double locZ,
                                         double tolerance,
                                         bool   computeCG)
{
  OCCTVinertGKResult result = {};
  if (!occtShapeIsPresent(faceRef))
    return result;
  try
  {
    const TopoDS_Shape& shape = *(const TopoDS_Shape*)faceRef;
    TopoDS_Face         face  = TopoDS::Face(shape);

    BRepGProp_Face bface(face);
    gp_Pnt         loc(locX, locY, locZ);

    // #2806: volumePropertiesGK (BRepGProp.cxx:698-710) loads the face's domain exactly as
    // volumePropertiesFaces does, so a trimmed face was integrated over its natural UV bounds here
    // too: the seven faces of a 20x20x2 plate with a radius-3 hole summed to 762.3008881569224
    // against Shape.volume 743.4513322353836, the hole counted on both large faces. The
    // constructor form is kept on both branches, since it is what this function already used and
    // it is the same Perform underneath. OCCT's loop aborts the whole shape when Perform returns a
    // negative error; the same signal reaches a Swift caller as errorReached == -1, which is what
    // BRepGProp_VinertGK sets on each of its three failure exits (BRepGProp_VinertGK.cxx:289, 430,
    // 455), so the abort is reportable here rather than reproduced.
    BRepGProp_Domain   domain;
    BRepGProp_VinertGK vgk = occtLoadFaceDomain(face, domain)
                               ? BRepGProp_VinertGK(bface, domain, loc, tolerance, computeCG, false)
                               : BRepGProp_VinertGK(bface, loc, tolerance, computeCG, false);
    result.mass            = vgk.Mass();
    result.errorReached    = vgk.GetErrorReached();

    if (computeCG)
    {
      gp_Pnt cg      = vgk.CentreOfMass();
      result.centerX = cg.X();
      result.centerY = cg.Y();
      result.centerZ = cg.Z();
    }
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
  return result;
}

// MARK: - v0.97: BRepGProp_Domain
// MARK: - BRepGProp_Domain (v0.97.0)

#include <BRepGProp_Domain.hxx>

int32_t OCCTShapeFaceDomainEdgeCount(OCCTShapeRef shape, int32_t faceIndex)
{
  if (!shape)
    return 0;
  try
  {
    TopoDS_Face face = occtFaceAt(shape->shape, faceIndex);
    if (face.IsNull())
      return 0;

    BRepGProp_Domain domain(face);
    int              count = 0;
    domain.Init();
    while (domain.More())
    {
      count++;
      domain.Next();
    }
    return count;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

// MARK: - v0.103/v0.104: GProp Element/Cylinder/Cone Properties
// MARK: - GProp Element Properties (v0.103.0)

#include <GProp_CelGProps.hxx>
#include <GProp_PGProps.hxx>
#include <GProp_SelGProps.hxx>
#include <GProp_VelGProps.hxx>

// GProp_CelGProps computes its centroid analytically rather than accumulating into a
// GProp_GProps framework, so a zero-*length* result is still a correct answer: a curve sampled
// over an empty parameter range has a mass of 0 and a centre at the point itself. What is NOT an
// answer is a rejected input. Both of these build a gp_Dir from caller data, and gp_Dir throws
// Standard_ConstructionError on a zero-length vector, two coincident endpoints here, a zero
// normal there, which the catch used to turn into mass 0 with a centre of (0,0,0). See #609.
bool OCCTGPropLineSegment(double  x1,
                          double  y1,
                          double  z1,
                          double  x2,
                          double  y2,
                          double  z2,
                          double* outLength,
                          double* cx,
                          double* cy,
                          double* cz)
{
  if (!outLength || !cx || !cy || !cz)
    return false;
  try
  {
    gp_Pnt          p1(x1, y1, z1), p2(x2, y2, z2);
    gp_Lin          line(p1, gp_Dir(gp_Vec(p1, p2)));
    double          u2 = p1.Distance(p2);
    GProp_CelGProps props(line, 0.0, u2, gp_Pnt(0, 0, 0));
    gp_Pnt          cm = props.CentreOfMass();
    *outLength         = props.Mass();
    *cx                = cm.X();
    *cy                = cm.Y();
    *cz                = cm.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTGPropCircularArc(double  centerX,
                          double  centerY,
                          double  centerZ,
                          double  normalX,
                          double  normalY,
                          double  normalZ,
                          double  radius,
                          double  u1,
                          double  u2,
                          double* outLength,
                          double* cx,
                          double* cy,
                          double* cz)
{
  if (!outLength || !cx || !cy || !cz)
    return false;
  try
  {
    gp_Ax2          ax(gp_Pnt(centerX, centerY, centerZ), gp_Dir(normalX, normalY, normalZ));
    gp_Circ         circ(ax, radius);
    GProp_CelGProps props(circ, u1, u2, gp_Pnt(0, 0, 0));
    gp_Pnt          cm = props.CentreOfMass();
    *outLength         = props.Mass();
    *cx                = cm.X();
    *cy                = cm.Y();
    *cz                = cm.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

double OCCTGPropPointSetCentroid(const double* points,
                                 int32_t       count,
                                 double*       cx,
                                 double*       cy,
                                 double*       cz)
{
  try
  {
    NCollection_Array1<gp_Pnt> pts(1, count);
    for (int i = 0; i < count; i++)
    {
      pts(i + 1) = gp_Pnt(points[i * 3], points[i * 3 + 1], points[i * 3 + 2]);
    }
    GProp_PGProps props(pts);
    gp_Pnt        cm = props.CentreOfMass();
    *cx              = cm.X();
    *cy              = cm.Y();
    *cz              = cm.Z();
    return props.Mass();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

double OCCTGPropSphereSurface(double radius, double* cx, double* cy, double* cz)
{
  try
  {
    gp_Sphere       sphere(gp_Ax3(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), radius);
    GProp_SelGProps props(sphere, 0, 2 * M_PI, -M_PI / 2, M_PI / 2, gp_Pnt(0, 0, 0));
    gp_Pnt          cm = props.CentreOfMass();
    *cx                = cm.X();
    *cy                = cm.Y();
    *cz                = cm.Z();
    return props.Mass();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

double OCCTGPropSphereVolume(double radius, double* cx, double* cy, double* cz)
{
  try
  {
    gp_Sphere       sphere(gp_Ax3(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), radius);
    GProp_VelGProps props(sphere, 0, 2 * M_PI, -M_PI / 2, M_PI / 2, gp_Pnt(0, 0, 0));
    gp_Pnt          cm = props.CentreOfMass();
    *cx                = cm.X();
    *cy                = cm.Y();
    *cz                = cm.Z();
    return props.Mass();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

// MARK: - GProp Cylinder/Cone (v0.104.0)

double OCCTGPropCylinderSurface(double radius, double height)
{
  try
  {
    gp_Cylinder     cyl(gp_Ax3(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), radius);
    GProp_SelGProps props(cyl, 0, 2 * M_PI, 0, height, gp_Pnt(0, 0, 0));
    return props.Mass();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

double OCCTGPropCylinderVolume(double radius, double height)
{
  try
  {
    gp_Cylinder     cyl(gp_Ax3(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), radius);
    GProp_VelGProps props(cyl, 0, 2 * M_PI, 0, height, gp_Pnt(0, 0, 0));
    return props.Mass();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

double OCCTGPropConeSurface(double semiAngle, double refRadius, double height)
{
  try
  {
    gp_Cone         cone(gp_Ax3(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), semiAngle, refRadius);
    GProp_SelGProps props(cone, 0, 2 * M_PI, 0, height, gp_Pnt(0, 0, 0));
    return props.Mass();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

double OCCTGPropConeVolume(double semiAngle, double refRadius, double height)
{
  try
  {
    gp_Cone         cone(gp_Ax3(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), semiAngle, refRadius);
    GProp_VelGProps props(cone, 0, 2 * M_PI, 0, height, gp_Pnt(0, 0, 0));
    return props.Mass();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

// MARK: - v0.105: GProp Torus + GProp weighted point sets
// MARK: - GProp Torus (v0.105.0)

double OCCTGPropTorusSurface(double majorRadius, double minorRadius)
{
  try
  {
    gp_Torus        torus(gp_Ax3(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), majorRadius, minorRadius);
    GProp_SelGProps props(torus, 0, 2 * M_PI, 0, 2 * M_PI, gp_Pnt(0, 0, 0));
    return props.Mass();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

double OCCTGPropTorusVolume(double majorRadius, double minorRadius)
{
  try
  {
    gp_Torus        torus(gp_Ax3(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), majorRadius, minorRadius);
    GProp_VelGProps props(torus, 0, 2 * M_PI, 0, 2 * M_PI, gp_Pnt(0, 0, 0));
    return props.Mass();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

// MARK: - GProp weighted point sets (v0.105.0)

double OCCTGPropPointSetWeightedCentroid(const double* points,
                                         const double* weights,
                                         int32_t       count,
                                         double*       cx,
                                         double*       cy,
                                         double*       cz)
{
  *cx = 0;
  *cy = 0;
  *cz = 0;
  try
  {
    GProp_PGProps props;
    for (int32_t i = 0; i < count; i++)
    {
      gp_Pnt p(points[i * 3], points[i * 3 + 1], points[i * 3 + 2]);
      props.AddPoint(p, weights[i]);
    }
    gp_Pnt cm = props.CentreOfMass();
    *cx       = cm.X();
    *cy       = cm.Y();
    *cz       = cm.Z();
    return props.Mass();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

bool OCCTGPropBarycentre(const double* points, int32_t count, double* cx, double* cy, double* cz)
{
  if (!points || !cx || !cy || !cz)
    return false;
  try
  {
    GProp_PGProps props;
    for (int32_t i = 0; i < count; i++)
    {
      gp_Pnt p(points[i * 3], points[i * 3 + 1], points[i * 3 + 2]);
      props.AddPoint(p);
    }
    // An empty point set has no barycentre. GProp_PGProps reports (0,0,0) for one, which is a
    // point a caller cannot distinguish from the barycentre of a set centred on the origin.
    // Mass is the point count here, so testing it is exact. See #609.
    if (props.Mass() == 0.0)
      return false;
    gp_Pnt cm = props.CentreOfMass();
    *cx       = cm.X();
    *cy       = cm.Y();
    *cz       = cm.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

// MARK: - v0.111: BRepLProp_CLProps + SLProps
//
// #529: every construction below goes through occtEdgeLocalProps / occtFaceLocalProps, so these
// fifteen entry points ask "does this quantity exist here" at the same resolution as the
// GeomLProp_*-backed entry points a few hundred lines above, which #494 converged. They used to
// pass a literal 1e-6, a decade looser, and a decade is where the disagreement lives: measured on a
// cone face, OCCTFaceLPropMeanCurvature returned 0 at v = 1e-6 while OCCTFaceGetMeanCurvature
// returned -8.66e5 for the same point of the same face.
//
// MARK: - BRepLProp_CLProps (v0.111.0)

bool OCCTEdgeLPropValue(OCCTShapeRef edge, double param, double* x, double* y, double* z)
{
  *x = 0;
  *y = 0;
  *z = 0;
  if (!occtShapeIsPresent(edge))
    return false;
  try
  {
    BRepAdaptor_Curve ac(TopoDS::Edge(edge->shape));
    BRepLProp_CLProps props = occtEdgeLocalProps(ac, param, 2);
    gp_Pnt            p     = props.Value();
    *x                      = p.X();
    *y                      = p.Y();
    *z                      = p.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTEdgeLPropTangent(OCCTShapeRef edge, double param, double* dx, double* dy, double* dz)
{
  *dx = 0;
  *dy = 0;
  *dz = 0;
  if (!occtShapeIsPresent(edge))
    return false;
  try
  {
    BRepAdaptor_Curve ac(TopoDS::Edge(edge->shape));
    BRepLProp_CLProps props = occtEdgeLocalProps(ac, param, 2);
    if (!props.IsTangentDefined())
      return false;
    gp_Dir tan;
    props.Tangent(tan);
    *dx = tan.X();
    *dy = tan.Y();
    *dz = tan.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

// #595, the same change the faceLProp* block above took in #583: an undefined tangent used to be
// spelled 0, which is a straight edge's real curvature. The degeneracy is reachable without
// constructing anything odd: a sphere carries a degenerate edge at each pole, with no 3D curve at
// all, and every Shape.edge* entry point walks edges without asking. A cusp still reports
// RealLast(), an answer rather than an absence.
bool OCCTEdgeLPropCurvature(OCCTShapeRef edge, double param, double* curvature)
{
  *curvature = 0;
  if (!occtShapeIsPresent(edge))
    return false;
  try
  {
    BRepAdaptor_Curve ac(TopoDS::Edge(edge->shape));
    BRepLProp_CLProps props = occtEdgeLocalProps(ac, param, 2);
    if (!props.IsTangentDefined())
      return false;
    *curvature = props.Curvature();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTEdgeLPropNormal(OCCTShapeRef edge, double param, double* dx, double* dy, double* dz)
{
  *dx = 0;
  *dy = 0;
  *dz = 0;
  if (!occtShapeIsPresent(edge))
    return false;
  try
  {
    BRepAdaptor_Curve ac(TopoDS::Edge(edge->shape));
    BRepLProp_CLProps props = occtEdgeLocalProps(ac, param, 2);
    if (!props.IsTangentDefined())
      return false;
    // The same gate OCCTEdgeGetNormal3D's neighbour uses. Normal() rejects both a null and a
    // RealLast() curvature itself, by throwing, so this only replaces an exception with a
    // return, but it is the predicate that makes the answer reportable rather than absorbed.
    if (!occtCurveCurvatureIsInvertible(props.Curvature()))
      return false;
    gp_Dir n;
    props.Normal(n);
    *dx = n.X();
    *dy = n.Y();
    *dz = n.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTEdgeLPropCentreOfCurvature(OCCTShapeRef edge,
                                    double       param,
                                    double*      x,
                                    double*      y,
                                    double*      z)
{
  *x = 0;
  *y = 0;
  *z = 0;
  if (!occtShapeIsPresent(edge))
    return false;
  try
  {
    BRepAdaptor_Curve ac(TopoDS::Edge(edge->shape));
    BRepLProp_CLProps props = occtEdgeLocalProps(ac, param, 2);
    if (!props.IsTangentDefined())
      return false;
    // Unlike Normal(), CentreOfCurvature() does *not* reject the RealLast() sentinel: it tests
    // only |Curvature()| <= resolution, which RealLast() passes, and then divides by the
    // myCurvature field the sentinel path never assigned. So a near-cusp used to come back as a
    // point of (nan, inf, nan). Measured, on a Bezier whose first two poles sit 1e-8 apart.
    // #494 found this on the Geom_ side; it is the same template.
    if (!occtCurveCurvatureIsInvertible(props.Curvature()))
      return false;
    gp_Pnt p;
    props.CentreOfCurvature(p);
    *x = p.X();
    *y = p.Y();
    *z = p.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTEdgeLPropD1(OCCTShapeRef edge, double param, double* d1x, double* d1y, double* d1z)
{
  *d1x = 0;
  *d1y = 0;
  *d1z = 0;
  if (!occtShapeIsPresent(edge))
    return false;
  try
  {
    BRepAdaptor_Curve ac(TopoDS::Edge(edge->shape));
    BRepLProp_CLProps props = occtEdgeLocalProps(ac, param, 1);
    const gp_Vec&     d1    = props.D1();
    *d1x                    = d1.X();
    *d1y                    = d1.Y();
    *d1z                    = d1.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

// MARK: - BRepLProp_SLProps (v0.111.0)

// #583: the six entry points that report a value below used to return it bare, with 0 (or the
// origin, for the point, or false for the umbilic predicate) standing in for every way of not
// having one: a null handle, a Shape that is not a face, and a point where IsCurvatureDefined() is
// false. That encoding has no spare value to spend: measured on the pinned kernel, a cylinder's
// Gaussian curvature and its maximum curvature are exactly 0 at every point of the surface, with
// the curvature defined, and a plane's four curvatures and its point at (0, 0) are all exactly zero
// as well. See Scripts/repro/583-lprop-zero-sentinel/.

bool OCCTFaceLPropValue(OCCTShapeRef face, double u, double v, double* x, double* y, double* z)
{
  *x = 0;
  *y = 0;
  *z = 0;
  if (!face)
    return false;
  try
  {
    BRepAdaptor_Surface as(TopoDS::Face(face->shape));
    BRepLProp_SLProps   props = occtFaceLocalProps(as, u, v, 2);
    gp_Pnt              p     = props.Value();
    *x                        = p.X();
    *y                        = p.Y();
    *z                        = p.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFaceLPropNormal(OCCTShapeRef face, double u, double v, double* dx, double* dy, double* dz)
{
  *dx = 0;
  *dy = 0;
  *dz = 0;
  if (!face)
    return false;
  try
  {
    BRepAdaptor_Surface as(TopoDS::Face(face->shape));
    BRepLProp_SLProps   props = occtFaceLocalProps(as, u, v, 2);
    if (!props.IsNormalDefined())
      return false;
    gp_Dir n = props.Normal();
    *dx      = n.X();
    *dy      = n.Y();
    *dz      = n.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFaceLPropMaxCurvature(OCCTShapeRef face, double u, double v, double* curvature)
{
  *curvature = 0;
  if (!face)
    return false;
  try
  {
    BRepAdaptor_Surface as(TopoDS::Face(face->shape));
    BRepLProp_SLProps   props = occtFaceLocalProps(as, u, v, 2);
    if (!props.IsCurvatureDefined())
      return false;
    *curvature = props.MaxCurvature();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFaceLPropMinCurvature(OCCTShapeRef face, double u, double v, double* curvature)
{
  *curvature = 0;
  if (!face)
    return false;
  try
  {
    BRepAdaptor_Surface as(TopoDS::Face(face->shape));
    BRepLProp_SLProps   props = occtFaceLocalProps(as, u, v, 2);
    if (!props.IsCurvatureDefined())
      return false;
    *curvature = props.MinCurvature();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFaceLPropMeanCurvature(OCCTShapeRef face, double u, double v, double* curvature)
{
  *curvature = 0;
  if (!face)
    return false;
  try
  {
    BRepAdaptor_Surface as(TopoDS::Face(face->shape));
    BRepLProp_SLProps   props = occtFaceLocalProps(as, u, v, 2);
    if (!props.IsCurvatureDefined())
      return false;
    *curvature = props.MeanCurvature();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFaceLPropGaussianCurvature(OCCTShapeRef face, double u, double v, double* curvature)
{
  *curvature = 0;
  if (!face)
    return false;
  try
  {
    BRepAdaptor_Surface as(TopoDS::Face(face->shape));
    BRepLProp_SLProps   props = occtFaceLocalProps(as, u, v, 2);
    if (!props.IsCurvatureDefined())
      return false;
    *curvature = props.GaussianCurvature();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFaceLPropIsUmbilic(OCCTShapeRef face, double u, double v, bool* isUmbilic)
{
  *isUmbilic = false;
  if (!face)
    return false;
  try
  {
    BRepAdaptor_Surface as(TopoDS::Face(face->shape));
    BRepLProp_SLProps   props = occtFaceLocalProps(as, u, v, 2);
    // The return is definedness, not the answer: without this the caller could not tell a
    // cylinder (genuinely not umbilic) from a cone apex (no principal curvatures to compare).
    if (!props.IsCurvatureDefined())
      return false;
    *isUmbilic = props.IsUmbilic();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFaceLPropTangentU(OCCTShapeRef face,
                           double       u,
                           double       v,
                           double*      dx,
                           double*      dy,
                           double*      dz)
{
  *dx = 0;
  *dy = 0;
  *dz = 0;
  if (!face)
    return false;
  try
  {
    BRepAdaptor_Surface as(TopoDS::Face(face->shape));
    BRepLProp_SLProps   props = occtFaceLocalProps(as, u, v, 2);
    if (!props.IsTangentUDefined())
      return false;
    gp_Dir tan;
    props.TangentU(tan);
    *dx = tan.X();
    *dy = tan.Y();
    *dz = tan.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFaceLPropTangentV(OCCTShapeRef face,
                           double       u,
                           double       v,
                           double*      dx,
                           double*      dy,
                           double*      dz)
{
  *dx = 0;
  *dy = 0;
  *dz = 0;
  if (!face)
    return false;
  try
  {
    BRepAdaptor_Surface as(TopoDS::Face(face->shape));
    BRepLProp_SLProps   props = occtFaceLocalProps(as, u, v, 2);
    if (!props.IsTangentVDefined())
      return false;
    gp_Dir tan;
    props.TangentV(tan);
    *dx = tan.X();
    *dy = tan.Y();
    *dz = tan.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

// MARK: - v0.114: Shape mass properties expansion
// --- Shape mass properties expansion ---

bool OCCTShapeLinearProperties(OCCTShapeRef shape,
                               double*      length,
                               double*      cx,
                               double*      cy,
                               double*      cz)
{
  if (!shape || !length || !cx || !cy || !cz)
    return false;
  try
  {
    GProp_GProps props;
    if (!occtLinearMassProperties(shape->shape, props))
      return false;
    gp_Pnt com = props.CentreOfMass();
    *length    = props.Mass();
    *cx        = com.X();
    *cy        = com.Y();
    *cz        = com.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTShapeMomentOfInertia(OCCTShapeRef shape,
                              double*      ixx,
                              double*      iyy,
                              double*      izz,
                              double*      ixy,
                              double*      ixz,
                              double*      iyz)
{
  if (!shape || !ixx || !iyy || !izz || !ixy || !ixz || !iyz)
    return false;
  try
  {
    GProp_GProps props;
    if (!occtVolumeMassProperties(shape->shape, props))
      return false;
    gp_Mat mat = props.MatrixOfInertia();
    *ixx       = mat(1, 1);
    *iyy       = mat(2, 2);
    *izz       = mat(3, 3);
    *ixy       = mat(1, 2);
    *ixz       = mat(1, 3);
    *iyz       = mat(2, 3);
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTShapePrincipalAxes(OCCTShapeRef shape, double* axes9)
{
  if (!shape || !axes9)
    return false;
  try
  {
    GProp_GProps props;
    // Without a mass test this hands back the identity basis for anything with no volume:
    // math_Jacobi on the zero inertia matrix returns three orthonormal eigenvectors, which
    // read as a perfectly plausible answer. See #609.
    if (!occtVolumeMassProperties(shape->shape, props))
      return false;
    GProp_PrincipalProps pp = props.PrincipalProperties();
    const gp_Vec&        v1 = pp.FirstAxisOfInertia();
    const gp_Vec&        v2 = pp.SecondAxisOfInertia();
    const gp_Vec&        v3 = pp.ThirdAxisOfInertia();
    axes9[0]                = v1.X();
    axes9[1]                = v1.Y();
    axes9[2]                = v1.Z();
    axes9[3]                = v2.X();
    axes9[4]                = v2.Y();
    axes9[5]                = v2.Z();
    axes9[6]                = v3.X();
    axes9[7]                = v3.Y();
    axes9[8]                = v3.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTShapeRadiusOfGyration(OCCTShapeRef shape,
                               double       ax,
                               double       ay,
                               double       az,
                               double       dx,
                               double       dy,
                               double       dz,
                               double*      outRadius)
{
  if (!shape || !outRadius)
    return false;
  try
  {
    GProp_GProps props;
    // GProp_GProps::RadiusOfGyration is sqrt(MomentOfInertia(A) / dim) with no guard, so a
    // zero-mass framework returns NaN rather than a zero. Its GProp_PrincipalProps sibling
    // does guard (`if (0.0e0 != dim)`), which is why the radii-triple read 0 from the same
    // framework that made this return NaN. See #609.
    if (!occtVolumeMassProperties(shape->shape, props))
      return false;
    gp_Ax1 axis(gp_Pnt(ax, ay, az), gp_Dir(dx, dy, dz));
    *outRadius = props.RadiusOfGyration(axis);
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

// MARK: - Measurement & Analysis (v0.7.0)

#include <Bnd_Box.hxx>
#include <BRepBndLib.hxx>
#include <BRepExtrema_DistShapeShape.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <TopExp.hxx>

OCCTShapeProperties OCCTShapeGetProperties(OCCTShapeRef shape, double density)
{
  OCCTShapeProperties result = {};
  result.isValid             = false;

  if (!shape)
    return result;

  try
  {
    // Volume + centre of mass. Without a closed volume there is no mass, no centre of mass and
    // no inertia tensor, so the whole framework is empty and the caller gets nil.
    GProp_GProps volumeProps;
    if (!occtVolumeMassProperties(shape->shape, volumeProps))
      return result;

    result.volume = volumeProps.Mass();
    result.mass   = result.volume * density;

    gp_Pnt com     = volumeProps.CentreOfMass();
    result.centerX = com.X();
    result.centerY = com.Y();
    result.centerZ = com.Z();

    // Inertia matrix (relative to center of mass)
    gp_Mat inertia = volumeProps.MatrixOfInertia();
    result.ixx     = inertia.Value(1, 1) * density;
    result.ixy     = inertia.Value(1, 2) * density;
    result.ixz     = inertia.Value(1, 3) * density;
    result.iyx     = inertia.Value(2, 1) * density;
    result.iyy     = inertia.Value(2, 2) * density;
    result.iyz     = inertia.Value(2, 3) * density;
    result.izx     = inertia.Value(3, 1) * density;
    result.izy     = inertia.Value(3, 2) * density;
    result.izz     = inertia.Value(3, 3) * density;

    // Surface area
    GProp_GProps surfaceProps;
    occtSurfaceProperties(shape->shape, surfaceProps);
    result.surfaceArea = surfaceProps.Mass();

    result.isValid = true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    // Return with isValid = false
  }

  return result;
}

bool OCCTShapeGetVolume(OCCTShapeRef shape, double* outVolume)
{
  if (!shape || !outVolume)
    return false;

  occtEnsureSignals();
  try
  {
    OCC_CATCH_SIGNALS
    GProp_GProps props;
    if (!occtVolumeMassProperties(shape->shape, props))
      return false;
    *outVolume = props.Mass();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTShapeSignedVolumeFlux(OCCTShapeRef shape, double* outFlux)
{
  if (!shape || !outFlux)
    return false;

  occtEnsureSignals();
  try
  {
    OCC_CATCH_SIGNALS
    GProp_GProps props;
    // Deliberately NOT occtVolumeMassProperties: this is the divergence integral with
    // OnlyClosed left at its default, which is exactly what the strict volume path refuses.
    //
    // The two want different things. As a *measurement* the open-surface result is worthless,
    // which is why OCCTShapeGetVolume refuses it. As an *orientation signal* it is sound for
    // any orientable surface, closed or not, because reversing the surface negates the flux.
    // Measured on five faces of a 10x20x30 box: +4800 forward, -4800 reversed. Shape.sweep
    // relies on that to normalise a pipe whose faces point inward (#170), and the pipe it
    // produces is an open shell, so a closed-only test would silently stop normalising it.
    // See #609.
    BRepGProp::VolumeProperties(shape->shape, props);
    *outFlux = props.Mass();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

double OCCTShapeGetSurfaceArea(OCCTShapeRef shape)
{
  if (!shape)
    return -1.0;

  try
  {
    GProp_GProps props;
    occtSurfaceProperties(shape->shape, props);
    return props.Mass();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1.0;
  }
}

bool OCCTShapeGetCenterOfMass(OCCTShapeRef shape, double* outX, double* outY, double* outZ)
{
  if (!shape || !outX || !outY || !outZ)
    return false;

  try
  {
    GProp_GProps props;
    if (!occtVolumeMassProperties(shape->shape, props))
      return false;

    gp_Pnt com = props.CentreOfMass();
    *outX      = com.X();
    *outY      = com.Y();
    *outZ      = com.Z();

    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

OCCTDistanceResult OCCTShapeDistance(OCCTShapeRef shape1, OCCTShapeRef shape2, double deflection)
{
  OCCTDistanceResult result = {};
  result.isValid            = false;

  if (!shape1 || !shape2)
    return result;

  try
  {
    BRepExtrema_DistShapeShape distCalc(shape1->shape, shape2->shape, deflection);

    if (distCalc.IsDone() && distCalc.NbSolution() > 0)
    {
      result.distance      = distCalc.Value();
      result.solutionCount = distCalc.NbSolution();

      // Get first solution points
      gp_Pnt p1 = distCalc.PointOnShape1(1);
      gp_Pnt p2 = distCalc.PointOnShape2(1);

      result.p1x = p1.X();
      result.p1y = p1.Y();
      result.p1z = p1.Z();
      result.p2x = p2.X();
      result.p2y = p2.Y();
      result.p2z = p2.Z();

      result.isValid = true;
    }
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    // Return with isValid = false
  }

  return result;
}

bool OCCTShapeIntersects(OCCTShapeRef shape1, OCCTShapeRef shape2, double tolerance)
{
  if (!shape1 || !shape2)
    return false;

  try
  {
    BRepExtrema_DistShapeShape distCalc(shape1->shape, shape2->shape, tolerance);

    if (distCalc.IsDone() && distCalc.NbSolution() > 0)
    {
      return distCalc.Value() <= tolerance;
    }
    return false;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

// The three vertex accessors below read the shared sub-shape enumeration (occtMapSubShapes,
// OCCTBridge_Internal.h), so "a vertex" here means what it means everywhere else in the bridge:
// one entry per distinct vertex, not one per occurrence in the topology tree (#502).

int32_t OCCTShapeGetVertexCount(OCCTShapeRef shape)
{
  return OCCTShapeGetSubShapeCount(shape, TopAbs_VERTEX);
}

bool OCCTShapeGetVertexAt(OCCTShapeRef shape,
                          int32_t      index,
                          double*      outX,
                          double*      outY,
                          double*      outZ)
{
  if (!shape || !outX || !outY || !outZ)
    return false;

  try
  {
    TopoDS_Shape vertex = occtSubShapeAt(shape->shape, TopAbs_VERTEX, index);
    if (vertex.IsNull())
      return false;

    gp_Pnt point = BRep_Tool::Pnt(TopoDS::Vertex(vertex));
    *outX        = point.X();
    *outY        = point.Y();
    *outZ        = point.Z();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

int32_t OCCTShapeGetVertices(OCCTShapeRef shape, double* outVertices)
{
  if (!shape || !outVertices)
    return 0;

  try
  {
    TopTools_IndexedMapOfShape vertexMap;
    int32_t                    count = occtMapSubShapes(shape->shape, TopAbs_VERTEX, vertexMap);
    for (int32_t i = 0; i < count; i++)
    {
      gp_Pnt point = BRep_Tool::Pnt(TopoDS::Vertex(vertexMap(i + 1))); // 1-based

      outVertices[i * 3]     = point.X();
      outVertices[i * 3 + 1] = point.Y();
      outVertices[i * 3 + 2] = point.Z();
    }
    return count;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

// MARK: - Bounds

// #943: returns false when the box is void, matching OCCTShapeBoundingBox/
// OCCTShapeBoundingBoxOptimal. The six doubles cannot carry the distinction on their own: a void
// shape and a genuinely zero-size shape at the world origin both serialize to six zeros, so a
// Swift caller reading only the values has to guess. Both this and the two entry points above now
// share occtComputeBoundingBox (OCCTBridge_Internal.h), which is the single place that decides
// void-vs-measured; before #834 this was the only bounds entry point with no IsVoid() check at
// all, and before #943 the guard it gained still could not be reported to the caller.
//
// The box itself is unchanged: BRepBndLib::Add with useTriangulation, exactly as
// OCCTShapeBoundingBox computes it.
bool OCCTShapeGetBounds(OCCTShapeRef shape,
                        double*      minX,
                        double*      minY,
                        double*      minZ,
                        double*      maxX,
                        double*      maxY,
                        double*      maxZ)
{
  if (!minX || !minY || !minZ || !maxX || !maxY || !maxZ)
    return false;
  *minX = *minY = *minZ = *maxX = *maxY = *maxZ = 0.0;
  if (!shape)
    return false;
  return occtComputeBoundingBox(shape->shape,
                                /*optimal=*/false,
                                /*useTriangulation=*/true,
                                /*useShapeTolerance=*/false,
                                *minX,
                                *minY,
                                *minZ,
                                *maxX,
                                *maxY,
                                *maxZ);
}

// MARK: - GProp_SelGProps / GProp_VelGProps on the analytic surfaces (#3091)

#include <gp_Ax3.hxx>
#include <gp_Cone.hxx>
#include <gp_Cylinder.hxx>
#include <gp_Mat.hxx>
#include <gp_Torus.hxx>

#include <cmath>

struct OCCTGProps
{
  GProp_GProps props;
};

namespace
{
bool occtGPropsMatrixIsFinite(const gp_Mat& m)
{
  for (int i = 1; i <= 3; ++i)
    for (int j = 1; j <= 3; ++j)
      if (!std::isfinite(m.Value(i, j)))
        return false;
  return true;
}

// A measurement is refused rather than reported as NaN: an empty range divides by zero in the
// centre of mass, and none of the values of such a system is a measurement of anything.
bool occtGPropsIsMeasurement(const GProp_GProps& p)
{
  const gp_Pnt cm = p.CentreOfMass();
  return std::isfinite(p.Mass()) && std::isfinite(cm.X()) && std::isfinite(cm.Y())
         && std::isfinite(cm.Z()) && occtGPropsMatrixIsFinite(p.MatrixOfInertia());
}

bool occtGPropsRangeOk(double a1, double a2)
{
  return std::isfinite(a1) && std::isfinite(a2) && a2 > a1;
}

// False, recording the failure, when OCCT rejects the frame: a zero direction, or an X direction
// along the main one.
bool occtGPropsMakeAx3(const OCCTGPropsFrame& f, gp_Ax3& outAx)
{
  try
  {
    const gp_Pnt o(f.ox, f.oy, f.oz);
    const gp_Dir z(f.zx, f.zy, f.zz);
    outAx = f.hasXDirection ? gp_Ax3(o, z, gp_Dir(f.xx, f.xy, f.xz)) : gp_Ax3(o, z);
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

OCCTGPropsRef occtGPropsWrap(const GProp_GProps& p)
{
  if (!occtGPropsIsMeasurement(p))
    return nullptr;
  OCCTGProps* h = new OCCTGProps();
  h->props      = p;
  return h;
}

bool occtGPropsAxisOk(double dx, double dy, double dz)
{
  return std::isfinite(dx) && std::isfinite(dy) && std::isfinite(dz);
}
} // namespace

OCCTGPropsRef OCCTGPropsCylinder(bool            volume,
                                 OCCTGPropsFrame frame,
                                 double          radius,
                                 double          alpha1,
                                 double          alpha2,
                                 double          z1,
                                 double          z2)
{
  if (!std::isfinite(radius) || !occtGPropsRangeOk(alpha1, alpha2) || !occtGPropsRangeOk(z1, z2))
    return nullptr;
  try
  {
    gp_Ax3 ax;
    if (!occtGPropsMakeAx3(frame, ax))
      return nullptr;
    const gp_Cylinder cyl(ax, radius);
    if (volume)
      return occtGPropsWrap(GProp_VelGProps(cyl, alpha1, alpha2, z1, z2, gp::Origin()));
    return occtGPropsWrap(GProp_SelGProps(cyl, alpha1, alpha2, z1, z2, gp::Origin()));
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTGPropsRef OCCTGPropsCone(bool            volume,
                             OCCTGPropsFrame frame,
                             double          semiAngle,
                             double          refRadius,
                             double          alpha1,
                             double          alpha2,
                             double          z1,
                             double          z2)
{
  if (!std::isfinite(semiAngle) || !std::isfinite(refRadius) || !occtGPropsRangeOk(alpha1, alpha2)
      || !occtGPropsRangeOk(z1, z2))
    return nullptr;
  try
  {
    gp_Ax3 ax;
    if (!occtGPropsMakeAx3(frame, ax))
      return nullptr;
    const gp_Cone cone(ax, semiAngle, refRadius);
    if (volume)
      return occtGPropsWrap(GProp_VelGProps(cone, alpha1, alpha2, z1, z2, gp::Origin()));
    return occtGPropsWrap(GProp_SelGProps(cone, alpha1, alpha2, z1, z2, gp::Origin()));
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTGPropsRef OCCTGPropsSphere(bool            volume,
                               OCCTGPropsFrame frame,
                               double          radius,
                               double          teta1,
                               double          teta2,
                               double          alpha1,
                               double          alpha2)
{
  if (!std::isfinite(radius) || !occtGPropsRangeOk(teta1, teta2)
      || !occtGPropsRangeOk(alpha1, alpha2))
    return nullptr;
  try
  {
    gp_Ax3 ax;
    if (!occtGPropsMakeAx3(frame, ax))
      return nullptr;
    const gp_Sphere sph(ax, radius);
    if (volume)
      return occtGPropsWrap(GProp_VelGProps(sph, teta1, teta2, alpha1, alpha2, gp::Origin()));
    return occtGPropsWrap(GProp_SelGProps(sph, teta1, teta2, alpha1, alpha2, gp::Origin()));
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTGPropsRef OCCTGPropsTorus(bool            volume,
                              OCCTGPropsFrame frame,
                              double          majorRadius,
                              double          minorRadius,
                              double          teta1,
                              double          teta2,
                              double          alpha1,
                              double          alpha2)
{
  if (!std::isfinite(majorRadius) || !std::isfinite(minorRadius) || !occtGPropsRangeOk(teta1, teta2)
      || !occtGPropsRangeOk(alpha1, alpha2))
    return nullptr;
  try
  {
    gp_Ax3 ax;
    if (!occtGPropsMakeAx3(frame, ax))
      return nullptr;
    const gp_Torus tor(ax, majorRadius, minorRadius);
    if (volume)
      return occtGPropsWrap(GProp_VelGProps(tor, teta1, teta2, alpha1, alpha2, gp::Origin()));
    return occtGPropsWrap(GProp_SelGProps(tor, teta1, teta2, alpha1, alpha2, gp::Origin()));
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

void OCCTGPropsRelease(OCCTGPropsRef props)
{
  delete props;
}

bool OCCTGPropsAdd(OCCTGPropsRef target, OCCTGPropsRef item, double density)
{
  if (!target || !item || !std::isfinite(density))
    return false;
  try
  {
    // Compose into a copy first: a result that is not a measurement leaves the target as it was.
    GProp_GProps sum = target->props;
    sum.Add(item->props, density);
    if (!occtGPropsIsMeasurement(sum))
      return false;
    target->props = sum;
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTGPropsMass(OCCTGPropsRef props, double* outMass)
{
  if (!outMass)
    return false;
  *outMass = 0;
  if (!props)
    return false;
  *outMass = props->props.Mass();
  return true;
}

bool OCCTGPropsCentreOfMass(OCCTGPropsRef props, double* outXYZ)
{
  if (!outXYZ)
    return false;
  outXYZ[0] = outXYZ[1] = outXYZ[2] = 0;
  if (!props)
    return false;
  const gp_Pnt cm = props->props.CentreOfMass();
  outXYZ[0]       = cm.X();
  outXYZ[1]       = cm.Y();
  outXYZ[2]       = cm.Z();
  return true;
}

bool OCCTGPropsMatrixOfInertia(OCCTGPropsRef props, double* outRowMajor9)
{
  if (!outRowMajor9)
    return false;
  for (int k = 0; k < 9; ++k)
    outRowMajor9[k] = 0;
  if (!props)
    return false;
  const gp_Mat m = props->props.MatrixOfInertia();
  for (int i = 1; i <= 3; ++i)
    for (int j = 1; j <= 3; ++j)
      outRowMajor9[(i - 1) * 3 + (j - 1)] = m.Value(i, j);
  return true;
}

bool OCCTGPropsStaticMoments(OCCTGPropsRef props, double* outXYZ)
{
  if (!outXYZ)
    return false;
  outXYZ[0] = outXYZ[1] = outXYZ[2] = 0;
  if (!props)
    return false;
  props->props.StaticMoments(outXYZ[0], outXYZ[1], outXYZ[2]);
  return true;
}

bool OCCTGPropsMomentOfInertia(OCCTGPropsRef props,
                               double        ox,
                               double        oy,
                               double        oz,
                               double        dx,
                               double        dy,
                               double        dz,
                               double*       outMoment)
{
  if (!outMoment)
    return false;
  *outMoment = 0;
  if (!props || !occtGPropsAxisOk(ox, oy, oz) || !occtGPropsAxisOk(dx, dy, dz))
    return false;
  try
  {
    const gp_Ax1 axis(gp_Pnt(ox, oy, oz), gp_Dir(dx, dy, dz));
    *outMoment = props->props.MomentOfInertia(axis);
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTGPropsRadiusOfGyration(OCCTGPropsRef props,
                                double        ox,
                                double        oy,
                                double        oz,
                                double        dx,
                                double        dy,
                                double        dz,
                                double*       outRadius)
{
  if (!outRadius)
    return false;
  *outRadius = 0;
  if (!props || !occtGPropsAxisOk(ox, oy, oz) || !occtGPropsAxisOk(dx, dy, dz))
    return false;
  try
  {
    const gp_Ax1 axis(gp_Pnt(ox, oy, oz), gp_Dir(dx, dy, dz));
    const double r = props->props.RadiusOfGyration(axis);
    if (!std::isfinite(r))
      return false;
    *outRadius = r;
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTGPropsPrincipalProperties(OCCTGPropsRef props, OCCTGPropsPrincipal* outPrincipal)
{
  if (!outPrincipal)
    return false;
  *outPrincipal = OCCTGPropsPrincipal{};
  if (!props)
    return false;
  try
  {
    const GProp_PrincipalProps pp = props->props.PrincipalProperties();
    pp.Moments(outPrincipal->moments[0], outPrincipal->moments[1], outPrincipal->moments[2]);
    pp.RadiusOfGyration(outPrincipal->radii[0], outPrincipal->radii[1], outPrincipal->radii[2]);
    const gp_Vec* axes[3] = {&pp.FirstAxisOfInertia(),
                             &pp.SecondAxisOfInertia(),
                             &pp.ThirdAxisOfInertia()};
    for (int a = 0; a < 3; ++a)
    {
      outPrincipal->axes[a * 3 + 0] = axes[a]->X();
      outPrincipal->axes[a * 3 + 1] = axes[a]->Y();
      outPrincipal->axes[a * 3 + 2] = axes[a]->Z();
    }
    outPrincipal->hasSymmetryAxis  = pp.HasSymmetryAxis();
    outPrincipal->hasSymmetryPoint = pp.HasSymmetryPoint();
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTGPropsPrincipalSymmetry(OCCTGPropsRef props,
                                 double        tolerance,
                                 bool*         outHasAxis,
                                 bool*         outHasPoint)
{
  if (!outHasAxis || !outHasPoint)
    return false;
  *outHasAxis  = false;
  *outHasPoint = false;
  if (!props || !std::isfinite(tolerance) || tolerance < 0)
    return false;
  try
  {
    const GProp_PrincipalProps pp = props->props.PrincipalProperties();
    *outHasAxis                   = pp.HasSymmetryAxis(tolerance);
    *outHasPoint                  = pp.HasSymmetryPoint(tolerance);
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}
