//
//  OCCTBridge_Modeling_Sweep.mm
//  OCCTSwift
//
//  Split from OCCTBridge_Modeling.mm (#396/#819): BRepOffsetAPI, BRepFill, Law, Filling,
//  ThruSections, PipeShell. Public C surface unchanged; imports the same OCCTBridge_Modeling.h
//  every sibling file does. No symbol changes, pure file move -- see
//  Scripts/repro/396-modeling-mm-split/ for how.
//

//
//  OCCTBridge_Modeling.mm
//  OCCTSwift
//
//  Extracted from OCCTBridge.mm, issue #99.
//
//  Drawing + Advanced Modeling + Surfaces & Curves cluster:
//
//  - 2D Drawing / HLR projection (HLRBRep_Algo + HLRToShape, generates the
//    visible / hidden / sharp / smooth / outline edge stacks)
//  - Advanced modeling (v0.8.0): pipe shells along path, draft angle,
//    thick solid offset, defeaturing, fillet variants
//  - Surfaces & Curves (v0.9.0): BSpline surface construction, surface-of-
//    revolution / extrusion, planar face from Geom_Plane, edge length /
//    abscissa parameter helpers
//
//  These three areas live in one TU because they share a common dependency
//  set (BRepBuilderAPI primitives + Geom_BSpline + gp + TColgp), and
//  splitting them three ways would force near-duplicate header includes
//  in each file.
//
//  Public C surface unchanged. No symbol changes, pure file move.
//

#import "../include/OCCTBridge.h"
#import "OCCTBridge_Internal.h"

// === Area-specific OCCT headers ===

#include <HLRBRep_Algo.hxx>
#include <HLRBRep_HLRToShape.hxx>
#include <HLRAlgo_Projector.hxx>

#include <BRep_Builder.hxx>
#include <BRepLib_FindSurface.hxx>
#include <BRepLib.hxx>
#include <Geom_Plane.hxx>
#include <BRepAdaptor_CompCurve.hxx>
#include <BRepAlgoAPI_Defeaturing.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepFill.hxx>
#include <BRepOffsetAPI_MakeFilling.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <LocOpe_CSIntersector.hxx>
#include <LocOpe_PntFace.hxx>
#include <LocOpe_DPrism.hxx>
#include <LocOpe_FindEdges.hxx>
#include <LocOpe_FindEdgesInFace.hxx>
#include <LocOpe_LinearForm.hxx>
#include <LocOpe_Pipe.hxx>
#include <LocOpe_Prism.hxx>
#include <LocOpe_Revol.hxx>
#include <LocOpe_RevolutionForm.hxx>
#include <LocOpe_SplitShape.hxx>
#include <BRepLib_MakePolygon.hxx>
#include <BRepLib_MakeWire.hxx>
#include <BRepLib_MakeSolid.hxx>
#include <GC_MakeMirror.hxx>
#include <GC_MakeScale.hxx>
#include <GC_MakeTranslation.hxx>
#include <Geom_Transformation.hxx>
#include <BRepFill_AdvancedEvolved.hxx>
#include <BRepFill_CompatibleWires.hxx>
#include <BRepFill_Draft.hxx>
#include <BRepFill_Generator.hxx>
#include <BRepFill_OffsetWire.hxx>
#include <BRepAlgo_FaceRestrictor.hxx>
#include <cmath>
#include <vector>
#include <BRepFill_Pipe.hxx>
#include <ChFi2d_AnaFilletAlgo.hxx>
#include <ChFi2d_FilletAlgo.hxx>
#include <LocOpe_BuildShape.hxx>
#include <BOPAlgo_ArgumentAnalyzer.hxx>
#include <BOPAlgo_CellsBuilder.hxx>
#include <BOPAlgo_Splitter.hxx>
#include <BRepBuilderAPI_MakeShapeOnMesh.hxx>
#include <BRepLib_MakeEdge.hxx>
#include <BRepLib_MakeFace.hxx>
#include <BRepLib_MakeShell.hxx>
#include <BOPAlgo_Section.hxx>
#include <BRepFeat_Builder.hxx>
#include <Law_BSplineKnotSplitting.hxx>
#include <Law_Composite.hxx>
#include <BOPAlgo_BuilderFace.hxx>
#include <BOPAlgo_BuilderSolid.hxx>
#include <BOPAlgo_ShellSplitter.hxx>
#include <BOPAlgo_WireSplitter.hxx>
#include <BRepFeat_Gluer.hxx>
#include <BRepFeat_MakeCylindricalHole.hxx>
#include <BiTgte_Blend.hxx>
#include <BRepPreviewAPI_MakeBox.hxx>
#include <BRepTools_CopyModification.hxx>
#include <BRepTools_GTrsfModification.hxx>
#include <BRepTools_TrsfModification.hxx>
#include <BRepFill_Evolved.hxx>
#include <BRepFill_NSections.hxx>
#include <BRepFill_OffsetAncestors.hxx>
#include <BRepAlgo_AsDes.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepBuilderAPI_FindPlane.hxx>
#include <BRepBuilderAPI_Copy.hxx>
#include <BRepTools.hxx>
#include <BRepTools_WireExplorer.hxx>
#include <BRepAdaptor_Curve.hxx>
#include <ShapeUpgrade_UnifySameDomain.hxx>
#include <HLRAppli_ReflectLines.hxx>
#include <HLRBRep_TypeOfResultingEdge.hxx>
#include <BRepFeat_Status.hxx>
#include <ChFi2d_ChamferAPI.hxx>
#include <ChFi2d_FilletAPI.hxx>
#include <FilletSurf_Builder.hxx>
#include <FilletSurf_StatusDone.hxx>
#include <FilletSurf_ErrorTypeStatus.hxx>
#include <FilletSurf_StatusType.hxx>
#include <IntTools_BeanFaceIntersector.hxx>
#include <LocOpe_Gluer.hxx>
#include <BOPAlgo_Tools.hxx>
#include <BOPTools_AlgoTools.hxx>
#include <BOPTools_AlgoTools3D.hxx>
#include <IntTools_CommonPrt.hxx>
#include <IntTools_Context.hxx>
#include <IntTools_Curve.hxx>
#include <IntTools_EdgeEdge.hxx>
#include <IntTools_EdgeFace.hxx>
#include <IntTools_FaceFace.hxx>
#include <IntTools_FClass2d.hxx>
#include <IntTools_PntOn2Faces.hxx>
#include <IntTools_Range.hxx>
#include <IntTools_SequenceOfCommonPrts.hxx>
#include <IntTools_SequenceOfCurves.hxx>
#include <IntTools_SequenceOfPntOn2Faces.hxx>
#include <BRepOffset_Offset.hxx>
#include <BRepOffset_SimpleOffset.hxx>
#include <BRepTools_Modifier.hxx>
#include <BRepTools_NurbsConvertModification.hxx>
#include <Geom_CylindricalSurface.hxx>
#include <LocOpe_BuildWires.hxx>
#include <LocOpe_CurveShapeIntersector.hxx>
#include <LocOpe_Spliter.hxx>
#include <LocOpe_WiresOnShape.hxx>
#include <Poly_Array1OfTriangle.hxx>
#include <Poly_Triangulation.hxx>
#include <BRepOffsetAPI_DraftAngle.hxx>
#include <BRepOffsetAPI_MakePipeShell.hxx>
#include <BRepOffsetAPI_MakeThickSolid.hxx>
#include <BRepFilletAPI_MakeChamfer.hxx>
#include <BRepOffsetAPI_ThruSections.hxx>
#include <BRepOffsetAPI_MakeOffsetShape.hxx>
#include <Standard_ErrorHandler.hxx> // OCC_CATCH_SIGNALS (issue #175)
#include <BRepOffsetAPI_MakeOffset.hxx>
#include <BRepOffset.hxx>
#include <BRepBuilderAPI_MakeVertex.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepBuilderAPI_TransitionMode.hxx>
#include <BRepFeat_MakeRevolutionForm.hxx>
#include <BRepFeat_MakeDPrism.hxx>
#include <BRepFeat_MakeRevol.hxx>
#include <BRepFeat_MakePipe.hxx>
#include <BRepFeat_MakePrism.hxx>
#include <BRepFeat_SplitShape.hxx>
#include <BRepAlgoAPI_Section.hxx>
#include <BRepAlgoAPI_BuilderAlgo.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRepProj_Projection.hxx>
#include <HLRBRep_PolyAlgo.hxx>
#include <HLRBRep_PolyHLRToShape.hxx>
#include <GeomAbs_JoinType.hxx>
#include <BRepOffsetAPI_MakeEvolved.hxx>
#include <BRepBuilderAPI_MakeSolid.hxx>
#include <BRepBuilderAPI_Sewing.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <GCE2d_MakeSegment.hxx>
#include <Geom2d_TrimmedCurve.hxx>
#include <ShapeFix_Face.hxx>
#include <ShapeBuild_ReShape.hxx>
#include <BRepPrimAPI_MakeRevol.hxx>
#include <Geom_Circle.hxx>
#include <Geom_TrimmedCurve.hxx>
#include <Geom_BSplineCurve.hxx>
#include <GC_MakeArcOfCircle.hxx>
#include <GeomAPI_PointsToBSpline.hxx>
#include <TColgp_Array1OfPnt.hxx>
#include <TColStd_Array1OfReal.hxx>
#include <TColStd_Array1OfInteger.hxx>
#include <TColStd_HArray1OfBoolean.hxx>
#include <BRepBndLib.hxx>
#include <BRepAlgoAPI_Splitter.hxx>
#include <ShapeFix_Solid.hxx>
#include <GeomAPI_Interpolate.hxx>
#include <TColgp_HArray1OfPnt.hxx>
#include <gp_Ax1.hxx>
#include <Bnd_Box.hxx>
#include <TopoDS_Shell.hxx>
#include <TopoDS_Solid.hxx>
#include <TColgp_Array1OfPnt2d.hxx>
#include <BRepMesh_IncrementalMesh.hxx>
#include <ShapeAnalysis_FreeBounds.hxx>
#include <ShapeFix_FreeBounds.hxx>
#include <gp_Pnt2d.hxx>

#include <Geom_BSplineSurface.hxx>
#include <GCPnts_AbscissaPoint.hxx>

#include <gp_Ax2.hxx>
#include <gp_Dir.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt.hxx>
#include <gp_Trsf.hxx>
#include <gp_Vec.hxx>

#include <TColgp_Array2OfPnt.hxx>

#include <TopAbs.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopLoc_Location.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Compound.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <TopTools_ListOfShape.hxx>

// Additional includes gathered from throughout the original file (#396):
#include <HelixBRep_BuilderHelix.hxx>
#include <BRepPrimAPI_MakeWedge.hxx>
#include <BRepOffsetAPI_NormalProjection.hxx>
#include <BRepPrimAPI_MakeHalfSpace.hxx>
#include <BOPAlgo_MakePeriodic.hxx>
#include <BRepOffsetAPI_MakeDraft.hxx>
#include <BRepBuilderAPI_GTransform.hxx>
#include <gp_GTrsf.hxx>
#include <gp_Mat.hxx>
#include <BRepBuilderAPI_MakeShell.hxx>
#include <BRepOffset_MakeSimpleOffset.hxx>
#include <BRepOffsetAPI_MiddlePath.hxx>
#include <BRepLib_FuseEdges.hxx>
#include <BOPAlgo_MakerVolume.hxx>
#include <BOPAlgo_MakeConnected.hxx>
#include <BRepTools_Quilt.hxx>
#include <BRepPrimAPI_MakeRevolution.hxx>
#include <BRepFeat_MakeLinearForm.hxx>
#include <BRepAlgoAPI_Common.hxx>
#include <BRepBuilderAPI_MakeShape.hxx>
#include <TopoDS_Iterator.hxx>
#include <functional>
#include <memory>
#include <BRepOffset_MakeOffset.hxx>
#include <ShapeFix_Shape.hxx>
#include <Law_Function.hxx>
#include <Law_Constant.hxx>
#include <Law_Linear.hxx>
#include <Law_S.hxx>
#include <Law_Interpol.hxx>
#include <Law_BSpline.hxx>
#include <Law_BSpFunc.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepFilletAPI_MakeFillet2d.hxx>
#include <GProp_PEquation.hxx>
#include <BRepOffsetAPI_FindContigousEdges.hxx>
#include <IntTools_Tools.hxx>
#include <BRepAlgo_Image.hxx>
#include <BRepAlgo_Loop.hxx>
#include <Draft_Modification.hxx>
#include <gce_MakeMirror.hxx>
#include <gce_MakeRotation.hxx>
#include <gce_MakeScale.hxx>
#include <gce_MakeTranslation.hxx>
#include <gce_MakeMirror2d.hxx>
#include <gce_MakeRotation2d.hxx>
#include <gce_MakeScale2d.hxx>
#include <gce_MakeTranslation2d.hxx>
#include <gce_MakeDir2d.hxx>
#include <Law_Interpolate.hxx>
#include <BRepFill_PipeShell.hxx>
#include <BRepFill_TransitionStyle.hxx>
#include <BRepAlgo_NormalProjection.hxx>
#include <BOPAlgo_GlueEnum.hxx>
#include <Convert_CompPolynomialToPoles.hxx>
#include <sstream>
#include <gp_Lin.hxx>
#include <Geom_BezierSurface.hxx>
#include <Geom2d_BezierCurve.hxx>
#include <Geom2d_BSplineCurve.hxx>
#import <XCAFDoc_ShapeTool.hxx>
#include <ChFiDS_ChamfMode.hxx>
#include <gp_Trsf2d.hxx>
#include <XCAFDoc_DocumentTool.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepPrimAPI_MakeSphere.hxx>
#include <BRepPrimAPI_MakeCone.hxx>
#include <BRepPrimAPI_MakeTorus.hxx>
#include <BRepOffsetAPI_MakePipe.hxx>
#include <BRepGProp.hxx>
#include <GProp_GProps.hxx>
#include <Message_ProgressIndicator.hxx>
#include <Message_ProgressRange.hxx>
#include <Message_ProgressScope.hxx>
#include <chrono>
#include <BOPAlgo_CheckResult.hxx>
#include <BOPAlgo_CheckStatus.hxx>
#include <TopTools_HSequenceOfShape.hxx>

// Shared private structs/helpers (#396): every one of the twelve split files gets this
// identical block, compiled independently per TU -- see this split's own README for why.

// OCCTBooleanHistory struct definition
struct OCCTBooleanHistory
{
  // Builder kept alive for the lifetime of the handle. unique_ptr because
  // BRepBuilderAPI_MakeShape carries large internal state and is not
  // safely copyable. Upcast from concrete Fuse / Cut / Common / Splitter.
  // Null when `prebuilt` is used instead (sewing / quilting / healing,
  // issue #327, those algorithms don't derive from BRepBuilderAPI_MakeShape).
  std::unique_ptr<BRepBuilderAPI_MakeShape> op;

  // The shapes the builder ran on. Retained because BRepTools_History's
  // template constructor needs the argument list to know which subshapes to
  // walk, and a type-erased BRepBuilderAPI_MakeShape cannot report its own
  // inputs. See OCCTBooleanHistoryAsBRepToolsHistory. Unused when `prebuilt`
  // is set.
  TopTools_ListOfShape args;

  // Already-complete history for algorithms that expose one natively
  // (BRepTools_ReShape::History(), used by sewing and healing) or that need
  // hand-built history (quilting). Set instead of `op`/`args`.
  Handle(BRepTools_History) prebuilt;

  OCCTBooleanHistory(std::unique_ptr<BRepBuilderAPI_MakeShape> theOp,
                     const TopTools_ListOfShape&               theArgs)
      : op(std::move(theOp)),
        args(theArgs)
  {
  }

  explicit OCCTBooleanHistory(const Handle(BRepTools_History)& thePrebuilt)
      : prebuilt(thePrebuilt)
  {
  }
};

struct OCCTLawFunction
{
  Handle(Law_Function) law;

  OCCTLawFunction() {}

  OCCTLawFunction(const Handle(Law_Function)& l)
      : law(l)
  {
  }
};

// MARK: - BRepOffsetAPI_MakeFilling (v0.45, converged onto BRepOffsetAPI_MakeFilling by #434)
//
// This used to hold a BRepFill_Filling directly. #430/#432 already routed every Add() here
// through occtFillingAddConstraint to dodge BRepFill_Filling's untrimmed-pcurve SIGSEGV, and
// #431 already reimplemented BRepOffsetAPI_MakeFilling's own correctly-bound construction
// (OCCTShapeFillMakeBuilder in OCCTBridge_Healing.mm) once for OCCTShapeFill*, so the two
// entry points were independently reaching for the same fix. #434 converges them: this struct
// now holds the same BRepOffsetAPI_MakeFilling that OCCTShapeFill* does, built through the same
// occtFillingMakeBuilder, and every Add() below shares occtFillingAddConstraint outright rather
// than each having its own copy of the same defensive logic. BRepOffsetAPI_MakeFilling is a
// thin forwarder to a private BRepFill_Filling (BRepOffsetAPI_MakeFilling.hxx), so nothing
// observable changes for a caller other than gaining BRepBuilderAPI_MakeShape's Generated()
// history for free.
struct OCCTFilling
{
  BRepOffsetAPI_MakeFilling filler;
  // #482: how many Add* calls were refused. A refused constraint is one that is NOT in
  // `filler`. Building over the rest would answer a different question than the caller
  // asked, so the refusal is sticky and OCCTFillingBuild fails on it. See the note there.
  int32_t refusedCount = 0;
};

struct OCCTCellsBuilder
{
  BOPAlgo_CellsBuilder builder;
};

// MARK: - IntTools EdgeEdge / EdgeFace / FaceFace / FClass2d (v0.70)
// MARK: - BOPAlgo BuilderFace / BuilderSolid / ShellSplitter / EdgesToWires / WiresToFaces (v0.70)
// MARK: - BOPTools NormalOnEdge / PointInFace / IsEmptyShape / IsOpenShell (v0.70)
// MARK: - BRepFill_OffsetAncestors (v0.79)
// --- BRepFill_OffsetAncestors ---
// The domains an offset runs on (#3364); see occtBuildOffsetDomains.
struct OcctOffsetDomains
{
  std::vector<BRepFill_OffsetWire> algos;
  bool                             wasReversed = false;
};

struct OcctOffsetAncestors
{
  // One entry per domain BRepOffsetAPI_MakeOffset's own construction produces (#3364): an
  // outward offset runs on the complement domain, a face with separate outer wires gives several.
  OcctOffsetDomains                     domains;
  std::vector<BRepFill_OffsetAncestors> ancestors;
  TopoDS_Shape                          offsetShape;
  bool                                  isDone = false;
};

// MARK: - BRepFill_NSections (v0.79)
// --- BRepFill_NSections ---
struct NSectionsOpaque
{
  Handle(BRepFill_NSections) nsec;
};

struct OCCTBRepAlgoImage
{
  BRepAlgo_Image image;
};

struct OCCTPipeShell
{
  Handle(BRepFill_PipeShell) ps;
};

// OCCTSewing struct duplicated in main bridge (ODR-safe across TUs)
struct OCCTSewing
{
  BRepBuilderAPI_Sewing sewing;

  OCCTSewing(double tol)
      : sewing(tol)
  {
  }
};

struct OCCTNormalProjection
{
  BRepAlgo_NormalProjection proj;

  OCCTNormalProjection(const TopoDS_Shape& s)
      : proj(s)
  {
  }
};

struct OCCTAsDes
{
  Handle(BRepAlgo_AsDes) ad;

  OCCTAsDes()
      : ad(new BRepAlgo_AsDes())
  {
  }
};

struct OCCTWireBuilder
{
  BRepBuilderAPI_MakeWire maker;
};

struct OCCTThruSections
{
  BRepOffsetAPI_ThruSections* builder;
  int                         sectionCount = 0;
  // #910: neither IsDone() nor GetStatus() alone is a reliable "did the last Build() succeed"
  // signal on a REUSED builder. Build()'s two punctual-section WrongUsage returns skip
  // NotDone(), so IsDone() can stay stale-true past a failed rebuild; the AND-form here is what
  // Shape()/GeneratedFace() gate on instead of re-deriving it from OCCT state per call. Every
  // mutator (AddWire/AddVertex/the six Set*/CheckCompatibility calls) resets this to false, and
  // GeneratedFace() separately confirms the face it finds is still part of the current Shape()
  //, see each of those functions' own comments for why. OCCTSectionBuilder (below in this same
  // file) has the identical unfixed bug as of this writing (#916), not a working precedent to
  // copy, a sibling still waiting on this same fix.
  //
  // Bridge-side, not a kernel patch: the WrongUsage-skips-NotDone() gap IS a real upstream OCCT
  // defect (unlike #905/#913's memory corruption, nothing here is unsafe to leave as-is), but
  // fixing it in Build() wouldn't remove the need for this pattern. GetStatus()/IsDone() only
  // answer "what did the last Build() call decide", and this bridge's own contract is "did the
  // last build() call on THIS Swift-visible instance succeed", which needs bridge-owned state
  // regardless of how precise OCCT's own bookkeeping is.
  bool built = false;
};

struct OCCTUnifySameDomain
{
  ShapeUpgrade_UnifySameDomain* usd = nullptr;
  // #446: the algorithm rewrites its input, so it is given a private copy. The copier, and with
  // it the copy and the modifier's sub-shape map, is held for the builder's whole lifetime, not
  // just the copy call: that is what KeepShape needs to map the caller's own sub-shapes onto
  // their counterparts inside the copy. Costs one duplicated shape per live builder.
  BRepBuilderAPI_Copy copier;
};

struct OCCTSectionBuilder
{
  BRepAlgoAPI_Section section;
  // #916, the same class of bug #910/PR #912 fixed for OCCTThruSections (predates it, though,
  // this struct's `built` field is the older of the two). Section() is a BOPAlgo-backed op:
  // AncestorFaceOn1/2 read intersection data (myDSFiller) that Build() never clears on a failed
  // rebuild, so `built` has to be tracked and reset explicitly rather than re-derived from
  // IsDone() per accessor. Set true only on success; every Build()/Init* path that invalidates
  // the last build's result must reset it to false, or a reused builder keeps answering from a
  // prior successful build (or worse: a builder that failed via a null/too-few-arguments early
  // return in BOPAlgo_PaveFiller::Init() leaves its PaveFiller's myDS unset, and
  // HasAncestorFaceOn1/2 dereferencing it uncatchably SIGSEGVs, not just returns stale data).
  bool built;

  OCCTSectionBuilder()
      : section(),
        built(false)
  {
  }

  OCCTSectionBuilder(const TopoDS_Shape& s1, const TopoDS_Shape& s2)
      : section(s1, s2, false),
        built(false)
  {
  }
};

// Wall-clock watchdog: asks the BOP to stop once a deadline passes. OCCT's
// BRepAlgoAPI_*::Build(range) polls UserBreak() at scope boundaries and leaves
// IsDone() == false when it trips, so a pathological operand that would
// otherwise spin forever (#206: self-intersecting B-spline loft) returns
// promptly instead of hanging. Verified to interrupt the real #206 operands.
class OCCTBoolTimeoutBreaker : public Message_ProgressIndicator
{
public:
  explicit OCCTBoolTimeoutBreaker(double seconds)
      : myDeadline(occtDeadlineAfter(seconds))
  {
  }

  Standard_Boolean UserBreak() override
  {
    if (std::chrono::steady_clock::now() >= myDeadline)
    {
      myTripped = true;
      return Standard_True;
    }
    return Standard_False;
  }

  void Show(const Message_ProgressScope&, const Standard_Boolean) override {}

  bool tripped() const { return myTripped; } // deadline was hit at least once

  bool deadlinePassed() const { return std::chrono::steady_clock::now() >= myDeadline; }

  DEFINE_STANDARD_RTTI_INLINE(OCCTBoolTimeoutBreaker, Message_ProgressIndicator)
private:
  std::chrono::steady_clock::time_point myDeadline;
  bool                                  myTripped = false;
};

// The section wire BRepOffsetAPI_MiddlePath's constructor takes from an end shape: the outer wire
// of a face (as its constructor does), the wire itself, and a null wire for anything else.
static TopoDS_Wire occtMiddlePathSection(const TopoDS_Shape& end)
{
  if (end.ShapeType() == TopAbs_FACE)
    return BRepTools::OuterWire(TopoDS::Face(end));
  if (end.ShapeType() == TopAbs_WIRE)
    return TopoDS::Wire(end);
  return TopoDS_Wire();
}

OCCTShapeRef OCCTShapeMiddlePath(OCCTShapeRef shape, OCCTShapeRef startShape, OCCTShapeRef endShape)
{
  // The constructor reads StartShape.ShapeType() and casts with the unchecked TopoDS::Wire, so a
  // null end faults and an edge end is read as a wire (#3098). Both are uncatchable signals.
  if (!occtShapeIsPresent(shape) || !occtShapeIsPresent(startShape)
      || !occtShapeIsPresent(endShape))
    return nullptr;
  if ((startShape->shape.ShapeType() != TopAbs_FACE && startShape->shape.ShapeType() != TopAbs_WIRE)
      || (endShape->shape.ShapeType() != TopAbs_FACE && endShape->shape.ShapeType() != TopAbs_WIRE))
    return nullptr;
  try
  {
    // Build() assumes the two sections are disjoint: it starts one path per start vertex along an
    // edge outside the start wire and stops it at an end vertex. When the sections share a
    // vertex (the same face twice, adjacent faces, faces touching at a corner) a path is a bare
    // vertex where Build() casts it to an edge (BRepOffsetAPI_MiddlePath.cxx, the "for the end of
    // initial shape" block) and faults. BRepTest's middlepath command, the only OCCT caller,
    // checks nothing but null, so the precondition is read from Build() itself.
    // Carried patch 0058 (#3105, v4.0.0-kernel.6) made these pairs answer nil on every solid
    // scanned (Issue3105MiddlePathKernelTests walks every pair, the face with itself included), so
    // with the guard removed all of Issue3098MiddlePathGuardTests still passes. It is KEPT:
    // redundant rather than wrong, it refuses nothing the kernel answers, and a signal here is
    // uncatchable.
    TopTools_IndexedMapOfShape startVertices;
    TopExp::MapShapes(occtMiddlePathSection(startShape->shape), TopAbs_VERTEX, startVertices);
    for (TopExp_Explorer explorer(occtMiddlePathSection(endShape->shape), TopAbs_VERTEX);
         explorer.More();
         explorer.Next())
    {
      if (startVertices.Contains(explorer.Current()))
        return nullptr;
    }
    BRepOffsetAPI_MiddlePath builder(shape->shape, startShape->shape, endShape->shape);
    builder.Build();
    if (!builder.IsDone())
      return nullptr;
    return new OCCTShape(builder.Shape());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTShapeOffsetByJoin(OCCTShapeRef shape,
                                   double       distance,
                                   double       tolerance,
                                   int32_t      joinType,
                                   bool         removeInternalEdges)
{
  if (!shape)
    return nullptr;
  // #3455: a NaN or infinite distance is not an offset. The Arc join never returns on it for a
  // box and faults for a cylinder, and the simple path returns a shape built on NaN geometry; the
  // finite extremes (1e300) all return, so the guard is exactly the non-finite inputs.
  if (!std::isfinite(distance) || !std::isfinite(tolerance))
    return nullptr;
  try
  {
    BRepOffsetAPI_MakeOffsetShape offsetter;
    GeomAbs_JoinType              join = GeomAbs_Arc;
    if (joinType == 1)
      join = GeomAbs_Tangent;
    else if (joinType == 2)
      join = GeomAbs_Intersection;
    offsetter.PerformByJoin(shape->shape,
                            distance,
                            tolerance,
                            BRepOffset_Skin,
                            false,
                            false,
                            join,
                            removeInternalEdges);
    if (!offsetter.IsDone())
      return nullptr;
    // #3061: IsDone() is true for a null result too; a wrapper around it answers every query
    // with a meaningless value, so it takes the refusal a failed build gets.
    TopoDS_Shape result = offsetter.Shape();
    if (result.IsNull())
      return nullptr;
    return new OCCTShape(result);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

int32_t OCCTWireMultiOffset(OCCTShapeRef  face,
                            const double* offsets,
                            int32_t       count,
                            int32_t       joinType,
                            OCCTWireRef*  outWires,
                            int32_t       maxWires)
{
  if (!face || !offsets || count < 1 || !outWires || maxWires < 1)
    return 0;
  try
  {
    // Extract the face from the shape
    TopTools_IndexedMapOfShape faceMap;
    TopExp::MapShapes(face->shape, TopAbs_FACE, faceMap);
    if (faceMap.Extent() < 1)
      return 0;
    TopoDS_Face topoFace = TopoDS::Face(faceMap(1));

    GeomAbs_JoinType join = GeomAbs_Arc;
    if (joinType == 1)
      join = GeomAbs_Tangent;
    else if (joinType == 2)
      join = GeomAbs_Intersection;

    BRepOffsetAPI_MakeOffset offsetMaker(topoFace, join);

    int32_t totalWires = 0;
    for (int32_t i = 0; i < count && totalWires < maxWires; ++i)
    {
      offsetMaker.Perform(offsets[i]);
      if (!offsetMaker.IsDone())
        continue;
      TopoDS_Shape result = offsetMaker.Shape();
      // Extract wires from the result
      TopExp_Explorer wireExp(result, TopAbs_WIRE);
      while (wireExp.More() && totalWires < maxWires)
      {
        outWires[totalWires] = new OCCTWire(TopoDS::Wire(wireExp.Current()));
        totalWires++;
        wireExp.Next();
      }
    }
    return totalWires;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

OCCTShapeRef OCCTShapeCreateEvolvedAdvanced(OCCTShapeRef spine,
                                            OCCTWireRef  profile,
                                            int32_t      joinType,
                                            bool         axeProf,
                                            bool         solid,
                                            bool         volume,
                                            double       tolerance)
{
  if (!occtShapeIsPresent(spine) || !occtShapeIsPresent(profile))
    return nullptr;
  try
  {
    GeomAbs_JoinType join = GeomAbs_Arc;
    if (joinType == 1)
      join = GeomAbs_Tangent;
    else if (joinType == 2)
      join = GeomAbs_Intersection;
    // #3368: a face spine must be planar. The non-volume path enforces it itself, with the test
    // below (BRepFill_Evolved::FindLocation throws "The Face is not planar" when the surface is not
    // a Geom_Plane and BRepLib_FindSurface, planar only, finds none). Volume mode skips that test
    // and hands the face's first wire to BRepFill_AdvancedEvolved, which segfaulted in
    // BRepFill_TrimShellCorner::Perform on a curved face. The test is applied to both modes.
    if (spine->shape.ShapeType() == TopAbs_FACE)
    {
      TopLoc_Location           spineLoc;
      occ::handle<Geom_Surface> spineSurf =
        BRep_Tool::Surface(TopoDS::Face(spine->shape), spineLoc);
      if (spineSurf.IsNull())
        return nullptr;
      if (!spineSurf->IsKind(STANDARD_TYPE(Geom_Plane)))
      {
        BRepLib_FindSurface planarCheck(spine->shape, -1, true);
        if (!planarCheck.Found())
          return nullptr;
      }
    }
    // #3368: with `axeProf` false the frame is computed by BRepFill::Axe, and a profile through
    // the centre of a circular spine leaves it NaN, after which BRepOffsetAPI_MakeEvolved never
    // returns (see occtIsFiniteFrame). The constructor calls Axe itself, with exactly these
    // arguments and only in this mode (BRepOffsetAPI_MakeEvolved.cxx:66-78), so the frame is
    // computed here first and the call refused before it can reach the loop. Volume mode does
    // not use the frame.
    if (!volume && !axeProf)
    {
      gp_Ax3 frame(gp::Origin(), gp::DZ(), gp::DX());
      bool   profileOnSpine = false;
      BRepFill::Axe(spine->shape,
                    profile->wire,
                    frame,
                    profileOnSpine,
                    std::max(tolerance, Precision::Confusion()));
      if (!occtIsFiniteFrame(frame))
        return nullptr;
    }
    BRepOffsetAPI_MakeEvolved
      evolved(spine->shape, profile->wire, join, axeProf, solid, false, tolerance, volume, false);
    if (!evolved.IsDone())
      return nullptr;
    TopoDS_Shape result = evolved.Shape();
    // #3368: done with an empty compound is the offset collapsing to nothing; refused.
    if (!occtHasFaces(result))
      return nullptr;
    return new OCCTShape(result);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTShapeCreateEvolved(OCCTWireRef spine, OCCTWireRef profile)
{
  if (!spine || !profile)
    return nullptr;

  try
  {
    BRepOffsetAPI_MakeEvolved evolved(spine->wire, profile->wire);
    if (!evolved.IsDone())
      return nullptr;

    TopoDS_Shape result = evolved.Shape();
    // #3368: done with an empty compound is the offset collapsing to nothing; refused.
    if (!occtHasFaces(result))
      return nullptr;

    return new OCCTShape(result);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

void OCCTLawFunctionRelease(OCCTLawFunctionRef l)
{
  delete l;
}

double OCCTLawFunctionValue(OCCTLawFunctionRef l, double param)
{
  if (!l || l->law.IsNull())
    return 0.0;
  try
  {
    return l->law->Value(param);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0.0;
  }
}

void OCCTLawFunctionBounds(OCCTLawFunctionRef l, double* first, double* last)
{
  if (!l || l->law.IsNull() || !first || !last)
    return;
  try
  {
    l->law->Bounds(*first, *last);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    *first = 0;
    *last  = 0;
  }
}

OCCTLawFunctionRef OCCTLawCreateConstant(double value, double first, double last)
{
  try
  {
    Handle(Law_Constant) law = new Law_Constant();
    law->Set(value, first, last);
    return new OCCTLawFunction(law);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTLawFunctionRef OCCTLawCreateLinear(double first, double startVal, double last, double endVal)
{
  try
  {
    Handle(Law_Linear) law = new Law_Linear();
    law->Set(first, startVal, last, endVal);
    return new OCCTLawFunction(law);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTLawFunctionRef OCCTLawCreateS(double first, double startVal, double last, double endVal)
{
  try
  {
    Handle(Law_S) law = new Law_S();
    law->Set(first, startVal, last, endVal);
    return new OCCTLawFunction(law);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTLawFunctionRef OCCTLawCreateInterpolate(const double* paramValues, int32_t count, bool periodic)
{
  if (!paramValues || count < 2)
    return nullptr;
  try
  {
    TColgp_Array1OfPnt2d pts(1, count);
    for (int32_t i = 0; i < count; i++)
    {
      pts.SetValue(i + 1, gp_Pnt2d(paramValues[i * 2], paramValues[i * 2 + 1]));
    }
    Handle(Law_Interpol) law = new Law_Interpol();
    law->Set(pts, periodic ? Standard_True : Standard_False);
    return new OCCTLawFunction(law);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTLawFunctionRef OCCTLawCreateBSpline(const double*  poles,
                                        int32_t        poleCount,
                                        const double*  knots,
                                        int32_t        knotCount,
                                        const int32_t* multiplicities,
                                        int32_t        degree)
{
  if (!poles || !knots || !multiplicities || poleCount < 2 || knotCount < 2)
    return nullptr;
  try
  {
    TColStd_Array1OfReal poleArr(1, poleCount);
    for (int32_t i = 0; i < poleCount; i++)
      poleArr.SetValue(i + 1, poles[i]);

    TColStd_Array1OfReal knotArr(1, knotCount);
    for (int32_t i = 0; i < knotCount; i++)
      knotArr.SetValue(i + 1, knots[i]);

    TColStd_Array1OfInteger multArr(1, knotCount);
    for (int32_t i = 0; i < knotCount; i++)
      multArr.SetValue(i + 1, multiplicities[i]);

    Handle(Law_BSpline) bsp = new Law_BSpline(poleArr, knotArr, multArr, degree);
    Handle(Law_BSpFunc) law = new Law_BSpFunc(bsp, knots[0], knots[knotCount - 1]);
    return new OCCTLawFunction(law);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

// The one pipe shell that is not an Add() sweep: SetLaw scales a single profile along the
// spine, and OCCT's own header warns against combining the two. It shares the build tail
// (and so the build-history workaround) with OCCTShapeCreatePipeShellMultiSection.
OCCTShapeRef OCCTShapeCreatePipeShellWithLaw(OCCTWireRef        spine,
                                             OCCTWireRef        profile,
                                             OCCTLawFunctionRef law,
                                             bool               solid)
{
  if (!spine || !profile || !law || law->law.IsNull())
    return nullptr;
  try
  {
    BRepOffsetAPI_MakePipeShell pipeShell(spine->wire);
    // Standard_False -> corrected Frenet (#598 found this comment claiming plain Frenet,
    // which SetMode's own IsFrenet parameter does not: no public mode parameter reaches
    // this entry point, so the trihedron itself is unchanged, only the comment was wrong).
    pipeShell.SetMode(Standard_False); // corrected Frenet
    pipeShell.SetLaw(profile->wire, law->law, Standard_False, Standard_False);
    return occtPipeShellFinish(pipeShell, solid);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

// Record a refused constraint and report the refusal to the caller, in one expression.
// Refusing with a null handle is not recordable, so it is only reported.
static bool OCCTFillingRefuse(OCCTFillingRef filling)
{
  if (filling)
    filling->refusedCount++;
  return false;
}

OCCTFillingRef OCCTFillingCreate(int32_t degree,
                                 int32_t nbPtsOnCur,
                                 int32_t maxDegree,
                                 int32_t maxSegments,
                                 double  tolerance3d)
{
  try
  {
    // Aggregate-initializing filler directly from occtFillingMakeBuilder's returned prvalue
    // is covered by the same guaranteed-copy-elision guarantee that function's own comment
    // documents: no copy or move of the BRepOffsetAPI_MakeFilling is performed here either.
    return new OCCTFilling{
      occtFillingMakeBuilder(degree, nbPtsOnCur, maxDegree, maxSegments, tolerance3d)};
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

void OCCTFillingRelease(OCCTFillingRef filling)
{
  delete filling;
}

// #432/#433: route through occtFillingAddConstraint rather than calling the face-less
// BRepOffsetAPI_MakeFilling::Add(edge, order) overload directly, which SIGSEGVs on any curved
// boundary edge for continuity above C0 (see OCCTBridge_Internal.h and issue #430 for the
// mechanism); and use occtGeomAbsFromSurfaceContinuity for the order mapping rather than a local
// copy, the local one that used to be here mapped order 1 to GeomAbs_C1 (curvature) instead of
// GeomAbs_G1 (tangency) and order 2 to GeomAbs_C2 (ordinal 4, rejected outright), failing the
// whole fill (#433). Note Add() only appends and never validates the order itself, so returning
// true here says nothing about the constraint's validity, a bad order still only surfaces as a
// nil Build() later.
bool OCCTFillingAddEdge(OCCTFillingRef filling, OCCTEdgeRef edge, int32_t continuity)
{
  if (!filling)
    return false;
  if (!edge)
    return OCCTFillingRefuse(filling);
  try
  {
    occtFillingAddConstraint(filling->filler,
                             edge->edge,
                             TopoDS_Face(),
                             OCCTFillingSupport::Inferred,
                             occtGeomAbsFromSurfaceContinuity(continuity),
                             /*isBound=*/true);
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return OCCTFillingRefuse(filling);
  }
}

bool OCCTFillingAddFreeEdge(OCCTFillingRef filling, OCCTEdgeRef edge, int32_t continuity)
{
  if (!filling)
    return false;
  if (!edge)
    return OCCTFillingRefuse(filling);
  try
  {
    occtFillingAddConstraint(filling->filler,
                             edge->edge,
                             TopoDS_Face(),
                             OCCTFillingSupport::Inferred,
                             occtGeomAbsFromSurfaceContinuity(continuity),
                             /*isBound=*/false);
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return OCCTFillingRefuse(filling);
  }
}

// #434: gives FillingSurface the same explicit-support-face capability
// Shape.fill(constraints:)/FillConstraint already has. A face named here is Nominated: if it
// cannot carry `edge`'s continuity, the constraint is not added and the whole fill fails,
// matching OCCTShapeFillConstraints, which returns NULL on that same refusal (#482).
bool OCCTFillingAddEdgeWithSupport(OCCTFillingRef filling,
                                   OCCTEdgeRef    edge,
                                   OCCTFaceRef    support,
                                   int32_t        continuity)
{
  if (!filling)
    return false;
  if (!edge)
    return OCCTFillingRefuse(filling);
  try
  {
    TopoDS_Face supportFace;
    if (support)
      supportFace = support->face;
    if (!occtFillingAddConstraint(filling->filler,
                                  edge->edge,
                                  supportFace,
                                  support ? OCCTFillingSupport::Nominated
                                          : OCCTFillingSupport::Inferred,
                                  occtGeomAbsFromSurfaceContinuity(continuity),
                                  /*isBound=*/true))
    {
      return OCCTFillingRefuse(filling);
    }
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return OCCTFillingRefuse(filling);
  }
}

bool OCCTFillingAddPoint(OCCTFillingRef filling, double x, double y, double z)
{
  if (!filling)
    return false;
  try
  {
    filling->filler.Add(gp_Pnt(x, y, z));
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return OCCTFillingRefuse(filling);
  }
}

int32_t OCCTFillingRefusedConstraintCount(OCCTFillingRef filling)
{
  return filling ? filling->refusedCount : 0;
}

// #482: a refused Add* fails the build outright rather than fitting a surface to whatever did
// make it in. The one-shot entry point has always behaved this way: OCCTShapeFillConstraints
// returns NULL the moment occtFillingAddConstraint refuses a nominated support face. The
// incremental one carried on, so the same geometry answered differently depending on which API
// the caller reached for, and the difference was a plausible-looking face that neither passed
// through nor was bounded by the constraint the caller cared most about.
//
// Build() is not attempted at all, so IsDone() stays false and the face/error accessors keep
// reporting "not built" rather than describing a surface no caller asked for.
bool OCCTFillingBuild(OCCTFillingRef filling)
{
  if (!filling || filling->refusedCount > 0)
    return false;
  try
  {
    filling->filler.Build();
    return filling->filler.IsDone();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFillingIsDone(OCCTFillingRef filling)
{
  if (!filling)
    return false;
  return filling->filler.IsDone();
}

OCCTShapeRef OCCTFillingGetFace(OCCTFillingRef filling)
{
  if (!filling || !filling->filler.IsDone())
    return nullptr;
  try
  {
    // BRepOffsetAPI_MakeFilling has no Face() of its own (BRepFill_Filling's accessor);
    // Shape() is BRepBuilderAPI_MakeShape's, and Build() sets it to the same face.
    TopoDS_Shape result = filling->filler.Shape();
    if (result.IsNull())
      return nullptr;
    return new OCCTShape(result);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

double OCCTFillingG0Error(OCCTFillingRef filling)
{
  if (!filling || !filling->filler.IsDone())
    return -1.0;
  try
  {
    return filling->filler.G0Error();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1.0;
  }
}

double OCCTFillingG1Error(OCCTFillingRef filling)
{
  if (!filling || !filling->filler.IsDone())
    return -1.0;
  try
  {
    return filling->filler.G1Error();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1.0;
  }
}

double OCCTFillingG2Error(OCCTFillingRef filling)
{
  if (!filling || !filling->filler.IsDone())
    return -1.0;
  try
  {
    return filling->filler.G2Error();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1.0;
  }
}

// MARK: - BRepFill Generator/Evolved/Offset/Draft/Pipe/Compatible (v0.52)
OCCTShapeRef _Nullable OCCTBRepFillGenerator(const OCCTWireRef _Nonnull* _Nonnull wires,
                                             int32_t count)
{
  if (!wires || count < 2)
    return nullptr;
  try
  {
    BRepFill_Generator gen;
    for (int i = 0; i < count; i++)
    {
      if (!wires[i])
        return nullptr;
      gen.AddWire(wires[i]->wire);
    }
    gen.Perform();
    TopoDS_Shell shell = gen.Shell();
    if (shell.IsNull())
      return nullptr;
    auto* result  = new OCCTShape();
    result->shape = shell;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef _Nullable OCCTBRepFillAdvancedEvolved(OCCTWireRef spine,
                                                   OCCTWireRef profile,
                                                   double      tolerance,
                                                   bool        solidReq)
{
  if (!spine || !profile)
    return nullptr;
  try
  {
    BRepFill_AdvancedEvolved ae;
    ae.Perform(spine->wire, profile->wire, tolerance, solidReq);
    if (!ae.IsDone())
      return nullptr;
    TopoDS_Shape shape = ae.Shape();
    // #3368: a profile in the spine's own plane gives an empty compound that isValid accepts.
    if (!occtHasFaces(shape))
      return nullptr;
    auto* result  = new OCCTShape();
    result->shape = shape;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

// The domains BRepFill_OffsetWire has to be given, built the way OCCT's own caller builds them
// (#3364). BRepFill_OffsetWire::Perform only offsets to the inside of the face it is handed
// (BRepMAT2d_BisectingLocus is computed with MAT_Left), so an outward offset needs the
// complement domain: a face whose wires are reversed. BRepOffsetAPI_MakeOffset::Perform does
// exactly this, calling its static BuildDomains with `isPositive` false for offset <= 0 and true
// for offset > 0, then Perform(abs(offset)) on each domain (BRepOffsetAPI_MakeOffset.cxx
// :172-337 BuildDomains, :341-474 Perform), and reverses each result back when it reversed the
// wires. Handing the face straight to Perform(+d), as this wrapper used to, shrinks it, and
// Perform(-d) returns untrimmed bisector lines because there is no exterior locus to trim on.
//
// A face whose wires are not all closed is refused: BuildDomains' classification of open wires
// into the closed domains serves BRepOffsetAPI_MakeOffset's wire-set input, which a face never
// is.
static bool occtBuildOffsetDomains(const TopoDS_Face& face,
                                   bool               outward,
                                   GeomAbs_JoinType   join,
                                   OcctOffsetDomains& domains)
{
  NCollection_List<TopoDS_Shape> workWires;
  for (TopExp_Explorer exp(face, TopAbs_WIRE); exp.More(); exp.Next())
    workWires.Append(exp.Current());
  if (workWires.IsEmpty())
    return false;

  // BuildDomains compares the first work wire with the face's first wire; they are the same
  // wire here, so the reversal reduces to `outward`, kept in OCCT's form so the correspondence
  // stays checkable.
  TopExp_Explorer anExp(face, TopAbs_WIRE);
  TopoDS_Shape    wire1 = workWires.First();
  TopoDS_Shape    wire2 = anExp.Current();
  if ((wire1.Orientation() == wire2.Orientation() && outward)
      || (wire1.Orientation() == TopAbs::Complement(wire2.Orientation()) && !outward))
  {
    NCollection_List<TopoDS_Shape> reversed;
    for (NCollection_List<TopoDS_Shape>::Iterator it(workWires); it.More(); it.Next())
      reversed.Append(it.Value().Reversed());
    domains.wasReversed = true;
    workWires           = reversed;
  }

  BRepAlgo_FaceRestrictor        restrictor;
  NCollection_List<TopoDS_Shape> openWires;
  restrictor.Init(face, true);
  for (NCollection_List<TopoDS_Shape>::Iterator it(workWires); it.More(); it.Next())
  {
    TopoDS_Wire& w = TopoDS::Wire(it.ChangeValue());
    if (w.Closed())
    {
      restrictor.Add(w);
      continue;
    }
    TopoDS_Vertex first, last;
    TopExp::Vertices(w, first, last);
    if (first.IsSame(last))
      restrictor.Add(w);
    else
      openWires.Append(w);
  }
  restrictor.Perform();
  if (!restrictor.IsDone())
    return false;

  NCollection_List<TopoDS_Shape> faces;
  for (; restrictor.More(); restrictor.Next())
    faces.Append(restrictor.Current());

  if (faces.IsEmpty())
  {
    // No closed wire: one domain holding the open wires (BuildDomains "only one domain").
    if (openWires.IsEmpty())
      return false;
    TopoDS_Face  domain = TopoDS::Face(face.EmptyCopied());
    BRep_Builder builder;
    for (NCollection_List<TopoDS_Shape>::Iterator it(openWires); it.More(); it.Next())
      builder.Add(domain, it.Value());
    domains.algos.push_back(BRepFill_OffsetWire(domain, join, false));
    return true;
  }
  if (!openWires.IsEmpty())
    return false;
  for (NCollection_List<TopoDS_Shape>::Iterator it(faces); it.More(); it.Next())
    domains.algos.push_back(BRepFill_OffsetWire(TopoDS::Face(it.Value()), join, false));
  return true;
}

// The shape BRepOffsetAPI_MakeOffset::Perform hands back for the domains it ran: the one
// domain's shape as it is, a compound when there are several (:449 `if (i > 2) myShape = Res`),
// reversed back when the wires were (:411, :437). Null when no domain produced a shape.
static TopoDS_Shape occtAssembleOffsetDomains(const OcctOffsetDomains& domains)
{
  TopoDS_Compound result;
  BRep_Builder    builder;
  builder.MakeCompound(result);
  TopoDS_Shape first;
  int          count = 0;
  for (const BRepFill_OffsetWire& algo : domains.algos)
  {
    if (!algo.IsDone() || algo.Shape().IsNull())
      continue;
    TopoDS_Shape shape = domains.wasReversed ? algo.Shape().Reversed() : algo.Shape();
    builder.Add(result, shape);
    if (count == 0)
      first = shape;
    count++;
  }
  if (count == 0)
    return TopoDS_Shape();
  if (count == 1)
    return first;
  return result;
}

OCCTShapeRef _Nullable OCCTBRepFillOffsetWire(OCCTFaceRef faceRef, double offset)
{
  if (!faceRef || faceRef->face.IsNull() || !std::isfinite(offset))
    return nullptr;
  try
  {
    OcctOffsetDomains domains;
    // Positive is outward, negative inward, as BRepOffsetAPI_MakeOffset's `Offset <= 0` left
    // branch and `Offset > 0` right branch define them; zero follows the left branch.
    if (!occtBuildOffsetDomains(faceRef->face, offset > 0.0, GeomAbs_Arc, domains))
      return nullptr;
    for (BRepFill_OffsetWire& algo : domains.algos)
      algo.Perform(std::abs(offset));
    TopoDS_Shape shape = occtAssembleOffsetDomains(domains);
    if (shape.IsNull())
      return nullptr;
    // BRepOffsetAPI_MakeOffset reports done with an empty compound when the offset collapses
    // the face (an inward offset past the inradius). That is no wire, and it reads as a
    // successful measurement of one, so it takes the refusal a failed build gets.
    if (!TopExp_Explorer(shape, TopAbs_EDGE).More())
      return nullptr;
    auto* result  = new OCCTShape();
    result->shape = shape;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef _Nullable OCCTBRepFillDraft(OCCTWireRef wire,
                                         double      dirX,
                                         double      dirY,
                                         double      dirZ,
                                         double      angle,
                                         double      length)
{
  if (!wire)
    return nullptr;
  try
  {
    gp_Dir         dir(dirX, dirY, dirZ);
    BRepFill_Draft draft(wire->wire, dir, angle);
    draft.Perform(length);
    if (!draft.IsDone())
      return nullptr;
    TopoDS_Shape shape = draft.Shape();
    if (shape.IsNull())
      return nullptr;
    auto* result  = new OCCTShape();
    result->shape = shape;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTBRepFillPipeResult OCCTBRepFillPipe(OCCTWireRef spine, OCCTWireRef profile)
{
  OCCTBRepFillPipeResult result = {};
  if (!spine || !profile)
    return result;
  try
  {
    BRepFill_Pipe pipe(spine->wire, profile->wire, GeomFill_IsCorrectedFrenet, false, false);
    TopoDS_Shape  shape = pipe.Shape();
    if (shape.IsNull())
      return result;
    result.errorOnSurface = pipe.ErrorOnSurface();
    auto* s               = new OCCTShape();
    s->shape              = shape;
    result.shape          = s;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return result;
  }
}

int32_t OCCTBRepFillCompatibleWires(const OCCTWireRef _Nonnull* _Nonnull wires,
                                    int32_t count,
                                    OCCTWireRef _Nullable* _Nonnull outWires)
{
  if (!wires || count < 2 || !outWires)
    return 0;
  try
  {
    NCollection_Sequence<TopoDS_Shape> sections;
    for (int i = 0; i < count; i++)
    {
      if (!wires[i])
        return 0;
      sections.Append(wires[i]->wire);
    }
    BRepFill_CompatibleWires cw(sections);
    cw.Perform();
    if (!cw.IsDone())
      return 0;
    auto&   result = cw.Shape();
    int32_t n      = (int32_t)result.Size();
    if (n > count)
      n = count;
    for (int i = 0; i < n; i++)
    {
      TopoDS_Wire w       = TopoDS::Wire(result.Value(i + 1)); // 1-indexed
      auto*       wireObj = new OCCTWire();
      wireObj->wire       = w;
      outWires[i]         = wireObj;
    }
    return n;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

// #481: reports the true split count even when maxIndices truncated the write, and fails
// with -1, matching OCCTLawBSplineKnotSplitParams below in both respects. The two wrap the
// same analyzer over the same law, so a caller pairing them must be able to size a retry off
// either one. Returning the written count instead capped LawFunction.knotSplitting at its
// caller's first-pass buffer with nothing to signal that anything had been dropped.
int32_t OCCTLawBSplineKnotSplitting(OCCTLawFunctionRef law,
                                    int32_t            continuityOrder,
                                    int32_t*           outIndices,
                                    int32_t            maxIndices)
{
  if (!law || !outIndices || maxIndices <= 0)
    return -1;
  try
  {
    auto* wrapper = reinterpret_cast<OCCTLawFunction*>(law);
    // The law must be a BSpline-based law (Law_BSpFunc or similar)
    Handle(Law_BSpFunc) bspFunc = Handle(Law_BSpFunc)::DownCast(wrapper->law);
    if (bspFunc.IsNull())
      return -1;

    Handle(Law_BSpline) bspl = bspFunc->Curve();
    if (bspl.IsNull())
      return -1;

    Law_BSplineKnotSplitting splitter(bspl, continuityOrder);
    return occtWriteKnotSplits<int32_t>(
      splitter.NbSplits(),
      [&](int32_t i) { return (int32_t)splitter.SplitValue(i); },
      outIndices,
      maxIndices);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1;
  }
}

// #403: same analyzer as above, but converts each split's knot-table index to an actual
// parameter value via Law_BSpline::Knot(); raw indices are otherwise uninterpretable
// since the public API exposes no way to read the law's own knot vector.
int32_t OCCTLawBSplineKnotSplitParams(OCCTLawFunctionRef law,
                                      int32_t            continuityOrder,
                                      double*            outParams,
                                      int32_t            maxParams)
{
  if (!law || !outParams || maxParams <= 0)
    return -1;
  try
  {
    auto*               wrapper = reinterpret_cast<OCCTLawFunction*>(law);
    Handle(Law_BSpFunc) bspFunc = Handle(Law_BSpFunc)::DownCast(wrapper->law);
    if (bspFunc.IsNull())
      return -1;

    Handle(Law_BSpline) bspl = bspFunc->Curve();
    if (bspl.IsNull())
      return -1;

    Law_BSplineKnotSplitting splitter(bspl, continuityOrder);
    return occtWriteKnotSplitParams(
      splitter.NbSplits(),
      [&](int32_t i) { return splitter.SplitValue(i); },
      [&](int32_t idx) { return bspl->Knot(idx); },
      outParams,
      maxParams);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1;
  }
}

OCCTLawFunctionRef OCCTLawComposite(const OCCTLawFunctionRef* lawRefs,
                                    int32_t                   count,
                                    double                    first,
                                    double                    last)
{
  try
  {
    Handle(Law_Composite)                   composite = new Law_Composite(first, last, 1.0e-6);
    NCollection_List<Handle(Law_Function)>& laws      = composite->ChangeLaws();
    for (int32_t i = 0; i < count; i++)
    {
      auto* wrapper = reinterpret_cast<OCCTLawFunction*>(lawRefs[i]);
      laws.Append(wrapper->law);
    }

    auto* result = new OCCTLawFunction();
    result->law  = composite;
    return reinterpret_cast<OCCTLawFunctionRef>(result);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

// MARK: - BRepFill_Evolved (v0.79)
// --- BRepFill_Evolved ---
OCCTShapeRef _Nullable OCCTBRepFillEvolved(OCCTShapeRef _Nonnull spineFaceRef,
                                           OCCTShapeRef _Nonnull profileWireRef,
                                           double axOriginX,
                                           double axOriginY,
                                           double axOriginZ,
                                           double axNormalX,
                                           double axNormalY,
                                           double axNormalZ,
                                           double axXDirX,
                                           double axXDirY,
                                           double axXDirZ,
                                           int    joinType,
                                           bool   makeSolid)
{
  // #3368 (Kilo): the casts below dereference both handles, so a null wrapper or a wrapper
  // carrying a null shape is refused the way a wrong-typed one is.
  if (!occtShapeIsPresent(spineFaceRef) || !occtShapeIsType(profileWireRef, TopAbs_WIRE))
    return nullptr;
  try
  {
    const TopoDS_Shape& spineShape   = *(const TopoDS_Shape*)spineFaceRef;
    const TopoDS_Shape& profileShape = *(const TopoDS_Shape*)profileWireRef;

    // #3368: a NaN or zero normal or X direction builds a NaN frame, and
    // BRepFill_Evolved::PrepareProfile then never returns (see occtIsFiniteFrame).
    if (!occtIsUsableAxis(axOriginX, axOriginY, axOriginZ, axNormalX, axNormalY, axNormalZ)
        || !occtIsUsableVector(axXDirX, axXDirY, axXDirZ))
      return nullptr;
    gp_Ax3 axe(gp_Pnt(axOriginX, axOriginY, axOriginZ),
               gp_Dir(axNormalX, axNormalY, axNormalZ),
               gp_Dir(axXDirX, axXDirY, axXDirZ));
    if (!occtIsFiniteFrame(axe))
      return nullptr;

    GeomAbs_JoinType jt = GeomAbs_Arc;
    if (joinType == 1)
      jt = GeomAbs_Tangent;
    else if (joinType == 2)
      jt = GeomAbs_Intersection;

    TopoDS_Wire profile = TopoDS::Wire(profileShape);

    BRepFill_Evolved evolved;
    if (spineShape.ShapeType() == TopAbs_FACE)
    {
      evolved.Perform(TopoDS::Face(spineShape), profile, axe, jt, makeSolid);
    }
    else if (spineShape.ShapeType() == TopAbs_WIRE)
    {
      evolved.Perform(TopoDS::Wire(spineShape), profile, axe, jt, makeSolid);
    }
    else
    {
      return nullptr;
    }

    if (!evolved.IsDone())
      return nullptr;
    // #3368: done with an empty compound is the offset collapsing to nothing; refused.
    if (!occtHasFaces(evolved.Shape()))
      return nullptr;
    return (OCCTShapeRef) new TopoDS_Shape(evolved.Shape());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTOffsetAncestorsRef OCCTBRepFillOffsetAncestorsCreate(OCCTShapeRef _Nonnull faceRef,
                                                         double offset,
                                                         int    joinType)
{
  if (!faceRef || !std::isfinite(offset))
    return nullptr;
  try
  {
    const TopoDS_Shape& shape = *(const TopoDS_Shape*)faceRef;
    if (shape.IsNull() || shape.ShapeType() != TopAbs_FACE)
      return nullptr;
    TopoDS_Face face = TopoDS::Face(shape);

    GeomAbs_JoinType jt = GeomAbs_Arc;
    if (joinType == 1)
      jt = GeomAbs_Tangent;
    else if (joinType == 2)
      jt = GeomAbs_Intersection;

    // The same domains, and the same sign, as OCCTBRepFillOffsetWire: the ancestry of the wire
    // that call returns. OCCT's own caller does the same: BRepFill_Evolved.cxx:1312 and :1459
    // `OffAnc.Perform(Paral)` on the BRepFill_OffsetWire that built the wire, then walks
    // `Paral.Shape()`'s edges, so each domain's ancestry is computed on the algo that built
    // that domain's wire and is keyed on that wire's edges.
    auto* opaque = new OcctOffsetAncestors();
    if (!occtBuildOffsetDomains(face, offset > 0.0, jt, opaque->domains))
    {
      opaque->isDone = false;
      return opaque;
    }
    bool allDone = true;
    for (BRepFill_OffsetWire& algo : opaque->domains.algos)
    {
      algo.Perform(std::abs(offset));
      allDone = allDone && algo.IsDone();
    }
    if (allDone)
    {
      for (BRepFill_OffsetWire& algo : opaque->domains.algos)
      {
        BRepFill_OffsetAncestors ancestors;
        ancestors.Perform(algo);
        allDone = allDone && ancestors.IsDone();
        opaque->ancestors.push_back(ancestors);
      }
    }
    opaque->offsetShape = occtAssembleOffsetDomains(opaque->domains);
    // An offset that collapses the face is done with an empty compound, which is no wire and
    // has no edge to be an ancestor of (the refusal OCCTBRepFillOffsetWire gives it too).
    if (opaque->offsetShape.IsNull() || !TopExp_Explorer(opaque->offsetShape, TopAbs_EDGE).More())
    {
      opaque->offsetShape = TopoDS_Shape();
      allDone             = false;
    }
    opaque->isDone = allDone;
    return opaque;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

bool OCCTBRepFillOffsetAncestorsIsDone(OCCTOffsetAncestorsRef _Nonnull ref)
{
  return ref && ((OcctOffsetAncestors*)ref)->isDone;
}

OCCTShapeRef _Nullable OCCTBRepFillOffsetAncestorsOffsetWire(OCCTOffsetAncestorsRef _Nonnull ref)
{
  if (!ref)
    return nullptr;
  try
  {
    auto* opaque = (OcctOffsetAncestors*)ref;
    if (!opaque->isDone || opaque->offsetShape.IsNull())
      return nullptr;
    return (OCCTShapeRef) new TopoDS_Shape(opaque->offsetShape);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

bool OCCTBRepFillOffsetAncestorsHasAncestor(OCCTOffsetAncestorsRef _Nonnull ref,
                                            OCCTShapeRef _Nonnull edgeRef)
{
  if (!ref || !edgeRef)
    return false;
  try
  {
    auto*               opaque    = (OcctOffsetAncestors*)ref;
    const TopoDS_Shape& edgeShape = *(const TopoDS_Shape*)edgeRef;
    if (!opaque->isDone || edgeShape.IsNull() || edgeShape.ShapeType() != TopAbs_EDGE)
      return false;
    const TopoDS_Edge& edge = TopoDS::Edge(edgeShape);
    for (const BRepFill_OffsetAncestors& ancestors : opaque->ancestors)
    {
      if (ancestors.HasAncestor(edge))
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

OCCTShapeRef _Nullable OCCTBRepFillOffsetAncestorsGetAncestor(OCCTOffsetAncestorsRef _Nonnull ref,
                                                              OCCTShapeRef _Nonnull edgeRef)
{
  if (!ref || !edgeRef)
    return nullptr;
  try
  {
    auto*               opaque    = (OcctOffsetAncestors*)ref;
    const TopoDS_Shape& edgeShape = *(const TopoDS_Shape*)edgeRef;
    if (!opaque->isDone || edgeShape.IsNull() || edgeShape.ShapeType() != TopAbs_EDGE)
      return nullptr;
    const TopoDS_Edge& edge = TopoDS::Edge(edgeShape);
    for (const BRepFill_OffsetAncestors& ancestors : opaque->ancestors)
    {
      if (ancestors.HasAncestor(edge))
        return (OCCTShapeRef) new TopoDS_Shape(ancestors.Ancestor(edge));
    }
    return nullptr;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

void OCCTBRepFillOffsetAncestorsRelease(OCCTOffsetAncestorsRef _Nonnull ref)
{
  delete (OcctOffsetAncestors*)ref;
}

OCCTNSectionsRef OCCTBRepFillNSectionsCreate(const OCCTShapeRef _Nonnull* _Nonnull wireRefs,
                                             int count)
{
  try
  {
    NCollection_Sequence<TopoDS_Shape> sections;
    for (int i = 0; i < count; i++)
    {
      const TopoDS_Shape& shape = *(const TopoDS_Shape*)wireRefs[i];
      sections.Append(shape);
    }
    auto* opaque = new NSectionsOpaque();
    opaque->nsec = new BRepFill_NSections(sections);
    return opaque;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

int OCCTBRepFillNSectionsNbLaw(OCCTNSectionsRef _Nonnull ref)
{
  try
  {
    auto* opaque = (NSectionsOpaque*)ref;
    return opaque->nsec->NbLaw();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

bool OCCTBRepFillNSectionsIsConstant(OCCTNSectionsRef _Nonnull ref)
{
  try
  {
    auto* opaque = (NSectionsOpaque*)ref;
    return opaque->nsec->IsConstant();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTBRepFillNSectionsIsVertex(OCCTNSectionsRef _Nonnull ref)
{
  try
  {
    auto* opaque = (NSectionsOpaque*)ref;
    return opaque->nsec->IsVertex();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

void OCCTBRepFillNSectionsRelease(OCCTNSectionsRef _Nonnull ref)
{
  delete (NSectionsOpaque*)ref;
}

OCCTContigousEdgeResult OCCTShapeFindContigousEdges(OCCTShapeRef shape, double tolerance)
{
  OCCTContigousEdgeResult result = {0, 0};
  try
  {
    BRepOffsetAPI_FindContigousEdges finder(tolerance, true);
    finder.Add(shape->shape);
    finder.Perform();
    result.contigousEdgeCount    = finder.NbContigousEdges();
    result.degeneratedShapeCount = finder.NbDegeneratedShapes();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
  return result;
}

OCCTLawFunctionRef OCCTLawInterpolate(const double* values,
                                      int32_t       count,
                                      const double* parameters,
                                      bool          periodic)
{
  try
  {
    Handle(NCollection_HArray1<double>) pts = new NCollection_HArray1<double>(1, count);
    for (int i = 0; i < count; i++)
      pts->SetValue(i + 1, values[i]);

    Law_Interpolate* interp;
    if (parameters)
    {
      Handle(NCollection_HArray1<double>) params = new NCollection_HArray1<double>(1, count);
      for (int i = 0; i < count; i++)
        params->SetValue(i + 1, parameters[i]);
      interp = new Law_Interpolate(pts, params, periodic, 1e-6);
    }
    else
    {
      interp = new Law_Interpolate(pts, periodic, 1e-6);
    }
    interp->Perform();
    if (!interp->IsDone())
    {
      delete interp;
      return nullptr;
    }
    Handle(Law_BSpline) curve = interp->Curve();
    delete interp;
    if (curve.IsNull())
      return nullptr;
    Handle(Law_Function) func =
      new Law_BSpFunc(curve, curve->FirstParameter(), curve->LastParameter());
    auto result = new OCCTLawFunction();
    result->law = func;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTPipeShellRef OCCTPipeShellCreate(OCCTShapeRef spineWire)
{
  if (!spineWire)
    return nullptr;
  try
  {
    // #3746: the trihedron is chosen after this, by which time BRepFill_PipeShell holds its spine,
    // so the spine is split for every mode. The pieces are the same curve.
    TopoDS_Wire wire   = occtSpineSplitAtFrenetJumps(TopoDS::Wire(spineWire->shape));
    auto        result = new OCCTPipeShell();
    result->ps         = new BRepFill_PipeShell(wire);
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

void OCCTPipeShellRelease(OCCTPipeShellRef ps)
{
  delete ps;
}

void OCCTPipeShellSetFrenet(OCCTPipeShellRef ps, bool frenet)
{
  if (!ps)
    return;
  try
  {
    ps->ps->Set(frenet);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTPipeShellSetDiscrete(OCCTPipeShellRef ps)
{
  if (!ps)
    return;
  try
  {
    ps->ps->SetDiscrete();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTPipeShellSetFixed(OCCTPipeShellRef ps, double bx, double by, double bz)
{
  if (!ps)
    return;
  try
  {
    ps->ps->Set(gp_Dir(bx, by, bz));
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTPipeShellAdd(OCCTPipeShellRef ps, OCCTShapeRef profile)
{
  if (!ps || !profile)
    return;
  try
  {
    ps->ps->Add(profile->shape);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTPipeShellAddAtVertex(OCCTPipeShellRef ps, OCCTShapeRef profile, OCCTShapeRef vertex)
{
  if (!ps || !profile || !vertex)
    return;
  try
  {
    TopoDS_Vertex v = TopoDS::Vertex(vertex->shape);
    ps->ps->Add(profile->shape, v);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTPipeShellSetLaw(OCCTPipeShellRef ps, OCCTShapeRef profile, OCCTLawFunctionRef law)
{
  if (!ps || !profile || !law)
    return;
  try
  {
    ps->ps->SetLaw(profile->shape, law->law);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTPipeShellSetTolerance(OCCTPipeShellRef ps,
                               double           tol3d,
                               double           boundTol,
                               double           tolAngular)
{
  if (!ps)
    return;
  try
  {
    ps->ps->SetTolerance(tol3d, boundTol, tolAngular);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTPipeShellSetTransition(OCCTPipeShellRef ps, int32_t mode)
{
  if (!ps)
    return;
  try
  {
    BRepFill_TransitionStyle ts = BRepFill_Modified;
    switch (mode)
    {
      case 0:
        ts = BRepFill_Modified;
        break;
      case 1:
        ts = BRepFill_Right;
        break;
      case 2:
        ts = BRepFill_Round;
        break;
    }
    ps->ps->SetTransition(ts);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

bool OCCTPipeShellBuild(OCCTPipeShellRef ps)
{
  if (!ps)
    return false;
  try
  {
    // Disable history tracking to avoid segfault on closed spine+profile
    // geometries (OCCT bug: BuildHistory crashes via null WireExplorer)
    ps->ps->SetIsBuildHistory(false);
    return ps->ps->Build();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

// #3721: the two checks occtPipeShellFinish applies to a solid, so the builder and the `pipeShell`
// sweeps refuse the same results. BRepFill_PipeShell::MakeSolid() answers true for a solid
// BRepCheck_Analyzer rejects (#3680) and for a flat one that encloses nothing (#3700). The
// builder's shape is a solid only after MakeSolid(), so a shell is never judged. Asked of the shape
// each time, because the handle struct is declared in every Modeling file and carries no state of
// its own.
static bool occtPipeShellSolidRefused(const TopoDS_Shape& shape)
{
  if (shape.IsNull() || shape.ShapeType() != TopAbs_SOLID)
    return false;
  return !BRepCheck_Analyzer(shape).IsValid() || occtSolidEnclosesNothing(shape);
}

OCCTShapeRef OCCTPipeShellShape(OCCTPipeShellRef ps)
{
  if (!ps)
    return nullptr;
  try
  {
    const TopoDS_Shape& shape = ps->ps->Shape();
    if (shape.IsNull() || occtPipeShellSolidRefused(shape))
      return nullptr;
    return new OCCTShape(shape);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

bool OCCTPipeShellMakeSolid(OCCTPipeShellRef ps)
{
  if (!ps || ps->ps.IsNull())
    return false;
  try
  {
    if (!ps->ps->MakeSolid())
      return false;
    return !occtPipeShellSolidRefused(ps->ps->Shape());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

double OCCTPipeShellError(OCCTPipeShellRef ps)
{
  if (!ps)
    return 0;
  try
  {
    return ps->ps->ErrorOnSurface();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

bool OCCTPipeShellIsReady(OCCTPipeShellRef ps)
{
  if (!ps)
    return false;
  try
  {
    return ps->ps->IsReady();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

void OCCTPipeShellSetMaxDegree(OCCTPipeShellRef ps, int32_t maxDeg)
{
  if (!ps || ps->ps.IsNull())
    return;
  try
  {
    ps->ps->SetMaxDegree(maxDeg);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTPipeShellSetMaxSegments(OCCTPipeShellRef ps, int32_t maxSeg)
{
  if (!ps || ps->ps.IsNull())
    return;
  try
  {
    ps->ps->SetMaxSegments(maxSeg);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTPipeShellSetForceApproxC1(OCCTPipeShellRef ps, bool force)
{
  if (!ps || ps->ps.IsNull())
    return;
  try
  {
    ps->ps->SetForceApproxC1(force);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTPipeShellSetBuildHistory(OCCTPipeShellRef ps, bool enabled)
{
  if (!ps || ps->ps.IsNull())
    return;
  try
  {
    ps->ps->SetIsBuildHistory(enabled);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

double OCCTPipeShellErrorOnSurface(OCCTPipeShellRef ps)
{
  if (!ps || ps->ps.IsNull())
    return 0;
  try
  {
    return ps->ps->ErrorOnSurface();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

OCCTShapeRef OCCTPipeShellFirstShape(OCCTPipeShellRef ps)
{
  if (!ps || ps->ps.IsNull())
    return nullptr;
  try
  {
    TopoDS_Shape s = ps->ps->FirstShape();
    if (s.IsNull())
      return nullptr;
    auto result   = new OCCTShape();
    result->shape = s;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTPipeShellLastShape(OCCTPipeShellRef ps)
{
  if (!ps || ps->ps.IsNull())
    return nullptr;
  try
  {
    TopoDS_Shape s = ps->ps->LastShape();
    if (s.IsNull())
      return nullptr;
    auto result   = new OCCTShape();
    result->shape = s;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

int32_t OCCTPipeShellGetStatus(OCCTPipeShellRef ps)
{
  if (!ps)
    return 1; // NotOk
  try
  {
    GeomFill_PipeError status = ps->ps->GetStatus();
    return (int32_t)status;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 1;
  }
}

OCCTShapeRef* OCCTPipeShellSimulate(OCCTPipeShellRef ps, int32_t numSections, int32_t* outCount)
{
  *outCount = 0;
  if (!ps || numSections <= 0)
    return nullptr;
  try
  {
    NCollection_List<TopoDS_Shape> sections;
    ps->ps->Simulate(numSections, sections);
    int32_t count = (int32_t)sections.Size();
    if (count == 0)
      return nullptr;
    auto result = (OCCTShapeRef*)malloc(sizeof(OCCTShapeRef) * count);
    int  i      = 0;
    for (auto it = sections.cbegin(); it != sections.cend(); ++it, ++i)
    {
      result[i] = new OCCTShape{*it};
    }
    *outCount = count;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

void OCCTPipeShellSimulateFree(OCCTShapeRef* shapes, int32_t count)
{
  if (!shapes)
    return;
  for (int32_t i = 0; i < count; i++)
  {
    delete shapes[i];
  }
  free(shapes);
}

OCCTShapeRef OCCTOffsetWireOnPlane(OCCTShapeRef wire, double distance, int32_t joinType)
{
  if (!wire)
    return nullptr;
  try
  {
    GeomAbs_JoinType jt = GeomAbs_Arc;
    if (joinType == 1)
      jt = GeomAbs_Tangent;
    else if (joinType == 2)
      jt = GeomAbs_Intersection;
    BRepOffsetAPI_MakeOffset offset(TopoDS::Wire(wire->shape), jt);
    offset.Perform(distance);
    if (!offset.IsDone())
      return nullptr;
    // #3061: IsDone() is true for a null result too; a wrapper around it answers every query
    // with a meaningless value, so it takes the refusal a failed build gets.
    TopoDS_Shape result = offset.Shape();
    if (result.IsNull())
      return nullptr;
    return new OCCTShape(result);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTOffsetFace(OCCTShapeRef face, double distance, int32_t joinType)
{
  if (!face)
    return nullptr;
  try
  {
    GeomAbs_JoinType jt = GeomAbs_Arc;
    if (joinType == 1)
      jt = GeomAbs_Tangent;
    else if (joinType == 2)
      jt = GeomAbs_Intersection;
    BRepOffsetAPI_MakeOffset offset(TopoDS::Face(face->shape), jt);
    offset.Perform(distance);
    if (!offset.IsDone())
      return nullptr;
    // #3061: IsDone() is true for a null result too; a wrapper around it answers every query
    // with a meaningless value, so it takes the refusal a failed build gets.
    TopoDS_Shape result = offset.Shape();
    if (result.IsNull())
      return nullptr;
    return new OCCTShape(result);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTThickSolidWithOptions(OCCTShapeRef        shape,
                                       OCCTShapeRef const* facesToRemove,
                                       int32_t             faceCount,
                                       double              offset,
                                       double              tolerance,
                                       int32_t             joinType)
{
  if (!shape || !facesToRemove || faceCount <= 0)
    return nullptr;
  try
  {
    TopTools_ListOfShape facesToHollow;
    for (int32_t i = 0; i < faceCount; i++)
    {
      if (facesToRemove[i])
      {
        facesToHollow.Append(facesToRemove[i]->shape);
      }
    }
    GeomAbs_JoinType jt = GeomAbs_Arc;
    if (joinType == 1)
      jt = GeomAbs_Tangent;
    else if (joinType == 2)
      jt = GeomAbs_Intersection;
    BRepOffsetAPI_MakeThickSolid maker;
    maker.MakeThickSolidByJoin(shape->shape,
                               facesToHollow,
                               offset,
                               tolerance,
                               BRepOffset_Skin,
                               false,
                               false,
                               jt);
    if (!maker.IsDone())
      return nullptr;
    // #3061: IsDone() is true for a null result too; a wrapper around it answers every query
    // with a meaningless value, so it takes the refusal a failed build gets.
    TopoDS_Shape result = maker.Shape();
    if (result.IsNull())
      return nullptr;
    return new OCCTShape(result);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTThruSectionsRef OCCTThruSectionsCreate(bool isSolid, bool isRuled, double pres3d)
{
  auto ts     = new OCCTThruSections();
  ts->builder = new BRepOffsetAPI_ThruSections(isSolid, isRuled, pres3d);
  return (OCCTThruSectionsRef)ts;
}

void OCCTThruSectionsRelease(OCCTThruSectionsRef ref)
{
  auto ts = (OCCTThruSections*)ref;
  if (ts)
  {
    delete ts->builder;
    delete ts;
  }
}

void OCCTThruSectionsAddWire(OCCTThruSectionsRef ref, OCCTShapeRef wire)
{
  auto ts = (OCCTThruSections*)ref;
  if (!ts || !wire)
    return;
  try
  {
    ts->builder->AddWire(TopoDS::Wire(wire->shape));
    ts->sectionCount++;
    // #910: a section added after a successful build belongs to a build that hasn't happened
    // yet, see the struct's `built` comment.
    ts->built = false;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTThruSectionsAddVertex(OCCTThruSectionsRef ref, OCCTShapeRef vertex)
{
  auto ts = (OCCTThruSections*)ref;
  if (!ts || !vertex)
    return;
  try
  {
    ts->builder->AddVertex(TopoDS::Vertex(vertex->shape));
    ts->sectionCount++;
    ts->built = false; // see OCCTThruSectionsAddWire's comment
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTThruSectionsSetSmoothing(OCCTThruSectionsRef ref, bool smoothing)
{
  auto ts = (OCCTThruSections*)ref;
  if (!ts)
    return;
  ts->builder->SetSmoothing(smoothing);
  ts->built = false; // #910 review round 2 finding 2: see OCCTThruSectionsAddWire's comment,
  // every setter that changes what the NEXT Build() will produce needs the same invalidation
  // AddWire/AddVertex already got, or a caller reading .shape/.generatedFace after changing a
  // setting on a previously-built instance gets stale geometry that predates the change.
}

void OCCTThruSectionsSetMaxDegree(OCCTThruSectionsRef ref, int32_t maxDeg)
{
  auto ts = (OCCTThruSections*)ref;
  if (!ts)
    return;
  ts->builder->SetMaxDegree(maxDeg);
  ts->built = false; // see OCCTThruSectionsSetSmoothing's comment
}

void OCCTThruSectionsSetContinuity(OCCTThruSectionsRef ref, int32_t continuity)
{
  auto ts = (OCCTThruSections*)ref;
  if (!ts)
    return;
  ts->builder->SetCriteriumWeight(1.0, 1.0, 1.0); // ensure defaults
  ts->builder->SetContinuity(occtGeomAbsFromParametricContinuity(continuity));
  ts->built = false; // see OCCTThruSectionsSetSmoothing's comment
}

bool OCCTThruSectionsBuild(OCCTThruSectionsRef ref)
{
  auto ts = (OCCTThruSections*)ref;
  if (!ts)
    return false;
  // ThruSections requires at least 2 sections. OCCT segfaults otherwise
  if (ts->sectionCount < 2)
  {
    ts->built = false;
    return false;
  }
  try
  {
    ts->builder->Build();
    // IsDone() alone is not enough: see the struct's own comment. GetStatus() reports what
    // Build() actually decided, including the two WrongUsage returns that leave IsDone() in
    // whatever state a PRIOR successful build left it.
    // #3705: a solid that encloses nothing is refused here, as OCCTShapeCreateLoft refuses it,
    // so build(), shape and generatedFace agree. A shell is not judged.
    ts->built = ts->builder->IsDone()
                && ts->builder->GetStatus() == BRepFill_ThruSectionErrorStatus_Done
                && !occtSolidEnclosesNothing(ts->builder->Shape());
    return ts->built;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    ts->built = false;
    return false;
  }
}

OCCTShapeRef OCCTThruSectionsShape(OCCTThruSectionsRef ref)
{
  auto ts = (OCCTThruSections*)ref;
  if (!ts)
    return nullptr;
  try
  {
    if (!ts->built)
      return nullptr;
    return new OCCTShape{ts->builder->Shape()};
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

void OCCTThruSectionsCheckCompatibility(OCCTThruSectionsRef ref, bool check)
{
  auto ts = (OCCTThruSections*)ref;
  if (!ts)
    return;
  try
  {
    ts->builder->CheckCompatibility(check);
    ts->built = false;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
  // see OCCTThruSectionsSetSmoothing's comment
}

void OCCTThruSectionsSetParType(OCCTThruSectionsRef ref, int32_t parType)
{
  auto ts = (OCCTThruSections*)ref;
  if (!ts)
    return;
  try
  {
    Approx_ParametrizationType pt = Approx_ChordLength;
    switch (parType)
    {
      case 0:
        pt = Approx_ChordLength;
        break;
      case 1:
        pt = Approx_Centripetal;
        break;
      case 2:
        pt = Approx_IsoParametric;
        break;
    }
    ts->builder->SetParType(pt);
    ts->built = false; // see OCCTThruSectionsSetSmoothing's comment
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

bool OCCTThruSectionsSetCriteriumWeight(OCCTThruSectionsRef ref, double w1, double w2, double w3)
{
  auto ts = (OCCTThruSections*)ref;
  if (!ts)
    return false;
  // Reject negative weights before calling OCCT: OCCT's SetCriteriumWeight silently
  // ignores them (sets myStatus = Failed but doesn't update myCritWeights), and
  // Build() then resets myStatus = Done, making the rejection unobservable.
  if (w1 < 0 || w2 < 0 || w3 < 0)
    return false;
  try
  {
    ts->builder->SetCriteriumWeight(w1, w2, w3);
    ts->built = false;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
  // see OCCTThruSectionsSetSmoothing's comment
  return true;
}

OCCTShapeRef OCCTThruSectionsGeneratedFace(OCCTThruSectionsRef ref, OCCTShapeRef edge)
{
  auto ts = (OCCTThruSections*)ref;
  if (!ts || !edge)
    return nullptr;
  try
  {
    // #910: GeneratedFace() is a bare lookup into myEdgeFace, which Build() never clears,
    // see the struct's `built` comment. `built` alone isn't sufficient here, though: a THIRD
    // build succeeding after an intervening failure (build ok -> add a mismatched section,
    // build fails -> CheckCompatibility(true) reconciles it, build ok again) can rebuild every
    // section's edges, not just the new one's, stranding `edge`'s ORIGINAL binding in the map
    // without ever overwriting it, measured empirically, `built` is true and GeneratedFace()
    // answers non-null with a face that provably isn't part of the new build's own Shape().
    // myEdgeFace is a private OCCT member with no public clear(), so confirm membership in the
    // current Shape() directly instead of trusting the map (#910 review round 2 finding 1).
    if (!ts->built)
      return nullptr;
    TopoDS_Shape face = ts->builder->GeneratedFace(edge->shape);
    if (face.IsNull())
      return nullptr;
    TopoDS_Shape current = ts->builder->Shape();
    for (TopExp_Explorer exp(current, TopAbs_FACE); exp.More(); exp.Next())
    {
      if (exp.Current().IsSame(face))
      {
        return new OCCTShape{face};
      }
    }
    return nullptr;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTShapeCreatePipeSweep(OCCTWireRef profile, OCCTWireRef path)
{
  if (!profile || !path || profile->wire.IsNull() || path->wire.IsNull())
    return nullptr;
  try
  {
    // #3679: BRepOffsetAPI_MakePipe sweeps a wire into a shell and a face into a solid
    // (BRepFill_Pipe::MakeShape, the TopAbs_WIRE and TopAbs_FACE cases), so a solid needs the
    // face. It is built the way DRAW's `mkplane` builds one with OnlyPlane set
    // (BRepTest_SurfaceCommands.cxx). An open or non-planar wire bounds no face and stays a shell.
    TopoDS_Shape section    = profile->wire;
    bool         solidAsked = false;
    if (BRep_Tool::IsClosed(profile->wire))
    {
      BRepBuilderAPI_MakeFace face(profile->wire, Standard_True);
      if (face.IsDone())
      {
        // #263: the refusal OCCTShapeCreateExtrusion makes for the same face.
        if (occtHasSelfIntersectingWire(face.Face()))
          return nullptr;
        section    = face.Face();
        solidAsked = true;
      }
    }
    BRepOffsetAPI_MakePipe maker(path->wire, section);
    maker.Build();
    if (!maker.IsDone())
      return nullptr;
    if (solidAsked)
    {
      // MakePipe documents a G1 spine and reports IsDone() on a cornered one all the same. A
      // profile whose plane holds the path's tangent gives a flat solid that BRepCheck_Analyzer
      // passes. Neither is the solid asked for, so both are refused.
      if (!BRepCheck_Analyzer(maker.Shape()).IsValid())
        return nullptr;
      GProp_GProps volume, area;
      BRepGProp::VolumeProperties(maker.Shape(), volume);
      occtSurfaceProperties(maker.Shape(), area);
      // Mean thickness below OCCT's own confusion tolerance.
      if (std::abs(volume.Mass()) <= Precision::Confusion() * area.Mass())
        return nullptr;
    }
    return new OCCTShape(maker.Shape());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTShapeCreateLoft(const OCCTWireRef* profiles, int32_t count, bool solid)
{
  if (!profiles || count < 2)
    return nullptr;
  occtEnsureSignals();
  try
  {
    OCC_CATCH_SIGNALS
    BRepOffsetAPI_ThruSections maker(solid ? Standard_True : Standard_False);

    // Enable compatibility checking to:
    // - Compute origin and orientation on wires to avoid twisted results
    // - Update wires to have same number of edges
    maker.CheckCompatibility(Standard_True);

    for (int32_t i = 0; i < count; i++)
    {
      if (profiles[i])
      {
        maker.AddWire(profiles[i]->wire);
      }
    }

    maker.Build();
    if (!maker.IsDone())
      return nullptr;
    if (occtSolidEnclosesNothing(maker.Shape()))
      return nullptr;
    return new OCCTShape(maker.Shape());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

// Thicken a non-closed shell or face into a solid. A closed solid is refused, by the kernel
// rather than by a guard here, and #2739 settled that this is the routing to keep:
//
//   * OCCT's own two callers of MakeThickSolidBySimple both hand it a single extracted face, with
//     the comment "Extract a single face (non-closed shell) for MakeThickSolidBySimple"
//     (GTests/BRepOffsetAPI_MakeThickSolid_Test.cxx:98 and :122), and read IsDone() exactly as
//     this function does. Neither pre-tests closedness.
//   * Re-routing onto MakeThickSolidByJoin with an empty closing-face list does not hollow
//     anything. Measured, that returns the plain offset solid: a 20-box at +2.0 comes back as a
//     24-box, one shell, six faces, the same geometry MakeOffsetShape::PerformByJoin returns, so
//     the re-route would duplicate OCCTShapeOffsetByJoin rather than shell.
//   * Hollowing needs at least one closing face, which is OCCTShapeShellWithOpenFaces, and that
//     is what a caller wanting a hollow closed solid must use.
//   * An explicit closedness guard here was measured and declined: BRep_Tool::IsClosed answers
//     only for SHELL and WIRE, so it returns false for the closed TopoDS_Solid the kernel refuses.
//
// Evidence: Scripts/repro/2739-shelled-single-argument-routing/.
OCCTShapeRef OCCTShapeShell(OCCTShapeRef shape, double thickness)
{
  if (!occtShapeIsPresent(shape))
    return nullptr;
  // #3455: a NaN or infinite thickness is not a shell operation; refuse it before OCCT sees it.
  if (!std::isfinite(thickness))
    return nullptr;
  try
  {
    BRepOffsetAPI_MakeThickSolid thickSolid;
    thickSolid.MakeThickSolidBySimple(shape->shape, thickness);
    if (!thickSolid.IsDone())
      return nullptr;
    // #3061: IsDone() is true for a null result too; a wrapper around it answers every query
    // with a meaningless value, so it takes the refusal a failed build gets.
    TopoDS_Shape result = thickSolid.Shape();
    if (result.IsNull())
      return nullptr;
    return new OCCTShape(result);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTShapeOffset(OCCTShapeRef shape, double distance)
{
  if (!shape)
    return nullptr;
  // #3455: a NaN or infinite distance is not an offset. The Arc join never returns on it for a
  // box and faults for a cylinder, and the simple path returns a shape built on NaN geometry; the
  // finite extremes (1e300) all return, so the guard is exactly the non-finite inputs.
  if (!std::isfinite(distance))
    return nullptr;
  try
  {
    BRepOffsetAPI_MakeOffsetShape offsetter;
    offsetter.PerformBySimple(shape->shape, distance);
    if (!offsetter.IsDone())
      return nullptr;
    // #3061: IsDone() is true for a null result too; a wrapper around it answers every query
    // with a meaningless value, so it takes the refusal a failed build gets.
    TopoDS_Shape result = offsetter.Shape();
    if (result.IsNull())
      return nullptr;
    return new OCCTShape(result);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTWireRef OCCTWireOffset(OCCTWireRef wire, double distance, int32_t joinType)
{
  if (!wire)
    return nullptr;

  try
  {
    TopoDS_Wire theWire = wire->wire;

    // Create a planar face from the wire (required for BRepOffsetAPI_MakeOffset)
    BRepBuilderAPI_MakeFace faceMaker(theWire, Standard_True);
    if (!faceMaker.IsDone())
      return nullptr;
    TopoDS_Face face = faceMaker.Face();

    // Select join type
    GeomAbs_JoinType join = (joinType == 0) ? GeomAbs_Arc : GeomAbs_Intersection;

    // Create offset using the face
    BRepOffsetAPI_MakeOffset offsetMaker(face, join);
    offsetMaker.Perform(distance);

    if (!offsetMaker.IsDone())
      return nullptr;

    // Extract the offset wire from the result shape
    TopoDS_Shape result = offsetMaker.Shape();

    // The result may contain multiple wires - get the first one
    TopExp_Explorer explorer(result, TopAbs_WIRE);
    if (explorer.More())
    {
      TopoDS_Wire resultWire = TopoDS::Wire(explorer.Current());
      return new OCCTWire(resultWire);
    }

    return nullptr;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}
