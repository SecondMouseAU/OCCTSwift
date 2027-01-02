//
//  OCCTBridge_Modeling_Fillet.mm
//  OCCTSwift
//
//  Split from OCCTBridge_Modeling.mm (#396/#819): BRepFilletAPI, FilletSurf, BiTgte, FilletBuilder.
//  Public C surface unchanged; imports the same OCCTBridge_Modeling.h every sibling file does.
//  No symbol changes, pure file move -- see Scripts/repro/396-modeling-mm-split/ for how.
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
#include <Standard_DomainError.hxx>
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
#include <cstring>
#include <new>
#include <ChFiDS_ChamfMode.hxx>
#include <gp_Trsf2d.hxx>
#include <XCAFDoc_DocumentTool.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepPrimAPI_MakeSphere.hxx>
#include <BRepPrimAPI_MakeCone.hxx>
#include <BRepPrimAPI_MakeTorus.hxx>
#include <BRepOffsetAPI_MakePipe.hxx>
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
struct OffsetAncestorsOpaque
{
  BRepFill_OffsetWire      offsetWire;
  BRepFill_OffsetAncestors ancestors;
  bool                     isDone;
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

// #794: shared helper for FilletBuilder history queries (Generated/Modified)
static int32_t occtFilletBuilderHistoryQuery(
  OCCTFilletBuilderRef builder,
  OCCTShapeRef         shape,
  OCCTShapeRef**       outShapes,
  const TopTools_ListOfShape& (BRepFilletAPI_MakeFillet::*query)(const TopoDS_Shape&))
{
  if (!builder || !shape || !outShapes)
    return 0;
  *outShapes = nullptr;
  try
  {
    const TopTools_ListOfShape& list  = (builder->state.report().*query)(shape->shape);
    int                         count = static_cast<int>(list.Size());
    if (count == 0)
      return 0;
    OCCTShapeRef* shapes = (OCCTShapeRef*)malloc(count * sizeof(OCCTShapeRef));
    if (!shapes)
      return 0;
    int i = 0;
    for (auto it = list.cbegin(); it != list.cend(); ++it, ++i)
    {
      shapes[i] = new OCCTShape(*it);
    }
    *outShapes = shapes;
    return count;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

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

OCCTShapeRef OCCTShapeChamferTwoDistances(OCCTShapeRef   shape,
                                          const int32_t* edgeIndices,
                                          const int32_t* faceIndices,
                                          const double*  dist1,
                                          const double*  dist2,
                                          int32_t        count)
{
  if (!shape || !edgeIndices || !faceIndices || !dist1 || !dist2 || count <= 0)
    return nullptr;
  try
  {
    BRepFilletAPI_MakeChamfer  chamfer(shape->shape);
    TopTools_IndexedMapOfShape edgeMap, faceMap;
    TopExp::MapShapes(shape->shape, TopAbs_EDGE, edgeMap);
    TopExp::MapShapes(shape->shape, TopAbs_FACE, faceMap);

    for (int32_t i = 0; i < count; i++)
    {
      int32_t ei = edgeIndices[i] + 1; // 0-based to 1-based
      int32_t fi = faceIndices[i] + 1;
      if (ei < 1 || ei > edgeMap.Extent())
        return nullptr;
      if (fi < 1 || fi > faceMap.Extent())
        return nullptr;
      // #3608: the face is measured from, or the whole call is refused.
      const TopoDS_Edge    anEdge = TopoDS::Edge(edgeMap(ei));
      TopoDS_Face          anAddFace;
      const OCCTChamferAdd aPlan = occtChamferPlanTwoDists(chamfer,
                                                           shape->shape,
                                                           anEdge,
                                                           TopoDS::Face(faceMap(fi)),
                                                           dist1[i],
                                                           dist2[i],
                                                           anAddFace);
      if (aPlan == OCCTChamferAdd::Refuse)
        return nullptr;
      if (aPlan == OCCTChamferAdd::Add)
      {
        chamfer.Add(dist1[i], dist2[i], anEdge, anAddFace);
        // #3614: OCCT makes no contour of an edge between tangent faces, and says nothing.
        if (chamfer.Contour(anEdge) == 0)
          return nullptr;
      }
    }
    chamfer.Build();
    if (!chamfer.IsDone())
      return nullptr;
    if (!occtBlendResultIsAnswer(shape->shape, chamfer.Shape())) // #3200
      return nullptr;
    return new OCCTShape(chamfer.Shape());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTShapeChamferDistAngle(OCCTShapeRef   shape,
                                       const int32_t* edgeIndices,
                                       const int32_t* faceIndices,
                                       const double*  distances,
                                       const double*  anglesDeg,
                                       int32_t        count)
{
  if (!shape || !edgeIndices || !faceIndices || !distances || !anglesDeg || count <= 0)
    return nullptr;
  try
  {
    BRepFilletAPI_MakeChamfer  chamfer(shape->shape);
    TopTools_IndexedMapOfShape edgeMap, faceMap;
    TopExp::MapShapes(shape->shape, TopAbs_EDGE, edgeMap);
    TopExp::MapShapes(shape->shape, TopAbs_FACE, faceMap);

    for (int32_t i = 0; i < count; i++)
    {
      int32_t ei = edgeIndices[i] + 1;
      int32_t fi = faceIndices[i] + 1;
      if (ei < 1 || ei > edgeMap.Extent())
        return nullptr;
      if (fi < 1 || fi > faceMap.Extent())
        return nullptr;
      double angleRad = anglesDeg[i] * M_PI / 180.0;
      // #3608: as OCCTShapeChamferTwoDistances.
      const TopoDS_Edge    anEdge = TopoDS::Edge(edgeMap(ei));
      TopoDS_Face          anAddFace;
      const OCCTChamferAdd aPlan = occtChamferPlanDistAngle(chamfer,
                                                            shape->shape,
                                                            anEdge,
                                                            TopoDS::Face(faceMap(fi)),
                                                            distances[i],
                                                            angleRad,
                                                            anAddFace);
      if (aPlan == OCCTChamferAdd::Refuse)
        return nullptr;
      if (aPlan == OCCTChamferAdd::Add)
      {
        chamfer.AddDA(distances[i], angleRad, anEdge, anAddFace);
        // #3614: as OCCTShapeChamferTwoDistances.
        if (chamfer.Contour(anEdge) == 0)
          return nullptr;
      }
    }
    chamfer.Build();
    if (!chamfer.IsDone())
      return nullptr;
    if (!occtBlendResultIsAnswer(shape->shape, chamfer.Shape())) // #3200
      return nullptr;
    return new OCCTShape(chamfer.Shape());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

// The multi-edge member of the radius-law pair. It shares occtFilletAddEdges with the other four
// entry points and occtFilletSetRadiusProfile with OCCTShapeFilletVariable (OCCTBridge_Healing.mm).
//
// Two contract changes, #520. `edgeIndices` is 0-based, as it is for every sibling; it was the one
// 1-based edge index in the family. And a per-edge point count below 1 is now rejected: it used to
// take neither branch, leaving a contour with no radius at all, which SIGSEGVs in Build() rather
// than failing IsDone(). Reachable from Swift as EvolvingFilletEdge(edge:radiusPoints: []).
//
// #639: `declinedEdgeIndices`/`outDeclinedCount` report which of `edgeIndices` OCCT declined, same
// contract as OCCTShapeFilletEdges. This is the entry point the census named directly: filleting an
// open shell's whole edge list SKIPs the edges OCCT declines with no way to learn which or how
// many. `filletEvolving(_:)` passes null for both; `filletEvolvingWithReport(_:)` does not.
OCCTShapeRef OCCTShapeFilletEvolving(OCCTShapeRef                 shape,
                                     const int32_t*               edgeIndices,
                                     int32_t                      edgeCount,
                                     const OCCTFilletRadiusPoint* radiusPoints,
                                     const int32_t*               pointCounts,
                                     int32_t*                     declinedEdgeIndices,
                                     int32_t*                     outDeclinedCount)
{
  if (outDeclinedCount)
    *outDeclinedCount = 0;
  if (!shape || !edgeIndices || edgeCount <= 0 || !radiusPoints || !pointCounts)
    return nullptr;
  try
  {
    BRepFilletAPI_MakeFillet fillet(shape->shape);

    // The profile of edge i starts where the profiles of edges 0..i-1 end, so the offset walks
    // forward with the loop inside occtFilletAddEdges rather than being indexable from `entry`.
    int32_t offset = 0;
    bool    ok     = occtFilletAddEdges(
      fillet,
      shape->shape,
      edgeIndices,
      edgeCount,
      [&](BRepFilletAPI_MakeFillet& f, const TopoDS_Edge& edge, int32_t entry) {
        f.Add(edge);
        const OCCTFilletRadiusPoint* points = radiusPoints + offset;
        // Both the contour and the edge's slot within it are resolved from `edge` inside the
        // helper, not from (NbContours(), 1). Two tangent-continuous edges share a contour but
        // not a slot, so both laws are honoured, measured 10139.793468, byte-identical to the
        // blendedEdges request that always could. #612
        bool profileOk =
          occtFilletSetRadiusProfile(f, edge, pointCounts[entry], [points](int32_t j) {
            return gp_Pnt2d(points[j].parameter, points[j].radius);
          });
        offset += pointCounts[entry];
        return profileOk;
      });
    if (!ok)
      return nullptr;

    occtFilletWriteDeclined(fillet,
                            shape->shape,
                            edgeIndices,
                            edgeCount,
                            declinedEdgeIndices,
                            outDeclinedCount);

    const OCCTFilletSpan span = occtFilletSpan(fillet); // #3755, read before the build
    fillet.Build();
    if (!fillet.IsDone())
      return nullptr;

    TopoDS_Shape result = fillet.Shape();
    if (!occtBlendResultIsAnswer(shape->shape, result)) // #3200
      return nullptr;
    if (!occtFilletResultIsLocal(fillet, span, shape->shape, result)) // #3755
      return nullptr;
    return new OCCTShape(result);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

// #443 audit: first face only, and the result is that face alone. Left as-is because the
// vertex indices are numbered within it, so filleting every face would need per-face index
// lists, a different signature. Documented on Shape.fillet2D.
OCCTShapeRef OCCTFace2DFillet(OCCTShapeRef   shape,
                              const int32_t* vertexIndices,
                              const double*  radii,
                              int32_t        count)
{
  if (!shape || !vertexIndices || !radii || count <= 0)
    return nullptr;
  try
  {
    // Get face from shape
    TopExp_Explorer faceExp(shape->shape, TopAbs_FACE);
    if (!faceExp.More())
      return nullptr;
    TopoDS_Face face = TopoDS::Face(faceExp.Current());

    BRepFilletAPI_MakeFillet2d fillet(face);

    // #568: a vertex index naming no vertex of that first face rejects the whole call. It used
    // to be skipped, so a list mixing real corners with unresolvable ones rounded the corners
    // that resolved and reported success. See OCCTBridge_Internal.h.
    if (!occtUseSubShapesByIndex(face,
                                 TopAbs_VERTEX,
                                 vertexIndices,
                                 count,
                                 [&](const TopoDS_Shape& vertex, int32_t i) {
                                   fillet.AddFillet(TopoDS::Vertex(vertex), radii[i]);
                                 }))
      return nullptr;

    fillet.Build();
    if (!fillet.IsDone())
      return nullptr;
    if (!occtBlendResultIsValid(fillet.Shape())) // #3200
      return nullptr;
    return new OCCTShape(fillet.Shape());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

// #443 audit: first face only, same reasoning as OCCTFace2DFillet above.
OCCTShapeRef OCCTFace2DChamfer(OCCTShapeRef   shape,
                               const int32_t* edge1Indices,
                               const int32_t* edge2Indices,
                               const double*  distances,
                               int32_t        count)
{
  if (!shape || !edge1Indices || !edge2Indices || !distances || count <= 0)
    return nullptr;
  try
  {
    TopExp_Explorer faceExp(shape->shape, TopAbs_FACE);
    if (!faceExp.More())
      return nullptr;
    TopoDS_Face face = TopoDS::Face(faceExp.Current());

    BRepFilletAPI_MakeFillet2d chamfer(face);

    // #568: either half of a pair naming no edge of that first face rejects the whole call. It
    // used to drop just that pair, so a list mixing real pairs with unresolvable ones chamfered
    // the corners that resolved and reported success. This is the one site whose entries name
    // two sub-shapes each, so it reads the map directly rather than through
    // occtUseSubShapesByIndex; the map and the lookup are the same ones. See
    // OCCTBridge_Internal.h.
    TopTools_IndexedMapOfShape edgeMap;
    occtMapSubShapes(face, TopAbs_EDGE, edgeMap);

    for (int32_t i = 0; i < count; i++)
    {
      TopoDS_Shape e1 = occtMappedSubShapeAt(edgeMap, edge1Indices[i]);
      TopoDS_Shape e2 = occtMappedSubShapeAt(edgeMap, edge2Indices[i]);
      if (e1.IsNull() || e2.IsNull())
        return nullptr;

      // #705: the exact same edge pair named twice SIGSEGVs, uncatchably, inside the repeat
      // call's own BRepFilletAPI_MakeFillet2d::AddChamfer. Measured order-independent: (0,1)
      // then (1,0) crashes the same way as (0,1) twice. Root cause is an upstream OCCT
      // defect, not this bridge's: AddChamfer(edge1, edge2, ...) calls
      // ChFi2d::FindConnectedEdges to look up the pair's shared vertex and dereferences the
      // two edges it returns without checking the returned status first; that lookup leaves
      // both edges null on every failure path, and the pair's second call fails it, because
      // the shared vertex was already consumed chamfering the pair the first time. The
      // sibling overload (AddChamfer(edge, vertex, distance, angle)) checks the identical
      // status correctly. Filed upstream as OCCT#1431 (repro) / OCCT#1432 (fix). The kernel
      // patch carrying that fix lands in its own PR and is inert until the pinned
      // xcframework is rebuilt, so this guard is what protects callers meanwhile. Reusing ONE edge
      // across two DIFFERENT pairs is ordinary and measured safe, e.g. chamfering adjacent corners
      // of a rectangle with (0,1) then (1,2); only the identical pair repeated crashes, so this
      // checks the pair, not the individual indices. Rejected rather than skipped, matching
      // fillet2D's own contract for a duplicated vertex (#568): this site already rejects the whole
      // batch on one bad index instead of dropping just that entry, and a repeated pair has
      // the same "which distance wins" ambiguity a bad index does, so the whole call fails
      // instead of guessing.
      for (int32_t j = 0; j < i; j++)
      {
        bool sameOrder = edge1Indices[i] == edge1Indices[j] && edge2Indices[i] == edge2Indices[j];
        bool swappedOrder =
          edge1Indices[i] == edge2Indices[j] && edge2Indices[i] == edge1Indices[j];
        if (sameOrder || swappedOrder)
          return nullptr;
      }

      chamfer.AddChamfer(TopoDS::Edge(e1), TopoDS::Edge(e2), distances[i], distances[i]);
    }

    chamfer.Build();
    if (!chamfer.IsDone())
      return nullptr;
    if (!occtBlendResultIsValid(chamfer.Shape())) // #3200, validity only: a 2D blend answers a face
                                                  // (see OCCTFace2DFillet)
      return nullptr;
    return new OCCTShape(chamfer.Shape());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

int32_t OCCTFilletSurfBuild(OCCTShapeRef _Nonnull shape,
                            const OCCTShapeRef _Nonnull* _Nonnull edges,
                            int32_t edgeCount,
                            double  radius,
                            OCCTFilletSurfInfo* _Nullable* _Nonnull outSurfaces,
                            int32_t* _Nonnull outCount)
{
  *outSurfaces = nullptr;
  *outCount    = 0;
  try
  {
    NCollection_List<TopoDS_Shape> edgeList;
    for (int32_t i = 0; i < edgeCount; i++)
    {
      edgeList.Append(edges[i]->shape);
    }
    FilletSurf_Builder fb(shape->shape, edgeList, radius);
    fb.Perform();
    FilletSurf_StatusDone status = fb.IsDone();
    if (status == FilletSurf_IsNotOk)
      return 1;

    int32_t n = fb.NbSurface();
    *outCount = n;
    if (n > 0)
    {
      *outSurfaces = (OCCTFilletSurfInfo*)calloc(n, sizeof(OCCTFilletSurfInfo));
      for (int32_t i = 0; i < n; i++)
      {
        const Handle(Geom_Surface)& surf = fb.SurfaceFillet(i + 1);
        if (!surf.IsNull())
        {
          (*outSurfaces)[i].surface = new OCCTSurface(surf);
        }
        (*outSurfaces)[i].supportFace1 = new OCCTShape(fb.SupportFace1(i + 1));
        (*outSurfaces)[i].supportFace2 = new OCCTShape(fb.SupportFace2(i + 1));
        (*outSurfaces)[i].tolerance    = fb.TolApp3d(i + 1);
        (*outSurfaces)[i].firstParam   = fb.FirstParameter();
        (*outSurfaces)[i].lastParam    = fb.LastParameter();
        (*outSurfaces)[i].startStatus  = (int32_t)fb.StartSectionStatus();
        (*outSurfaces)[i].endStatus    = (int32_t)fb.EndSectionStatus();
      }
    }
    return (status == FilletSurf_IsOk) ? 0 : 2;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 1;
  }
}

int32_t OCCTFilletSurfError(OCCTShapeRef _Nonnull shape,
                            const OCCTShapeRef _Nonnull* _Nonnull edges,
                            int32_t edgeCount,
                            double  radius)
{
  try
  {
    NCollection_List<TopoDS_Shape> edgeList;
    for (int32_t i = 0; i < edgeCount; i++)
    {
      edgeList.Append(edges[i]->shape);
    }
    FilletSurf_Builder fb(shape->shape, edgeList, radius);
    fb.Perform();
    return (int32_t)fb.StatusError();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    // FilletSurf_ErrorTypeStatus is EmptyList=0, EdgeNotG1=1, FacesNotG1=2, EdgeNotOnShape=3,
    // NotSharpEdge=4, PbFilletCompute=5 (#1439); an exception here has no verdict of its own, so
    // this reports PbFilletCompute, the closest real category, and deliberately not 4, which
    // FilletSurf_Builder also returns for a genuine (non-exceptional) NotSharpEdge verdict.
    return 5;
  }
}

OCCTShapeRef _Nullable OCCTBiTgteBlend(OCCTShapeRef _Nonnull shape,
                                       const int32_t* _Nonnull edgeIndices,
                                       int32_t edgeCount,
                                       double  radius,
                                       double  tolerance,
                                       bool    nubs)
{
  // #3613: the sign is let through. It is OCCT's choice of the side the ball rolls on
  // (BiTgte_Blend.cxx:1303, `if (myRadius < 0.) Side = TopAbs_OUT`, and DRAW rollingball passes its
  // argument unchanged), so only 0, NaN and the infinities are refused.
  if (!shape || edgeCount <= 0 || !std::isfinite(radius) || radius == 0)
    return nullptr;
  try
  {
    BiTgte_Blend blend(shape->shape, radius, tolerance, nubs);

    // #613: this filled a std::vector from a bare TopExp_Explorer, one entry per OCCURRENCE,
    // and subscripted it with the caller's edgeIndices, which come from edges() / Edge.index and
    // so are positions in the deduplicated enumeration. A 10mm box has 24 edge occurrences over
    // 12 edges, so from index 9 on this blended a different edge than the caller selected, and
    // indices 12..23 were accepted although edge(at:) refuses every one of them. Not named by
    // the issue or its audit; found by sweeping for the same idiom.
    //
    // occtUseSubShapesByIndex also settles the #568 question this site got wrong in the same
    // breath: an index naming no edge used to be SILENTLY SKIPPED, so a blend of 3 edges naming
    // one that does not exist blended 2 and reported an ordinary success. The batch is refused
    // now, as it is for every other index-taking builder.
    //
    // Safe on the map: BiTgte_Blend keys the edge into its own myEdges, an
    // NCollection_IndexedMap<TopoDS_Shape, TopTools_ShapeMapHasher> (BiTgte_Blend.hxx:202),
    // whose equality is TopoDS_Shape::IsSame, so orientation cannot select a different entry.
    if (!occtUseSubShapesByIndex(
          shape->shape,
          TopAbs_EDGE,
          edgeIndices,
          edgeCount,
          [&](const TopoDS_Shape& sub, int32_t) { blend.SetEdge(TopoDS::Edge(sub)); }))
    {
      return nullptr;
    }

    blend.Perform(true);
    if (!blend.IsDone())
      return nullptr;

    TopoDS_Shape result = blend.Shape();
    if (result.IsNull())
      return nullptr;
    auto* ref  = new OCCTShape();
    ref->shape = result;
    return ref;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTBiTgteBlendInfo OCCTBiTgteBlendInfo_(OCCTShapeRef _Nonnull shape,
                                         const int32_t* _Nonnull edgeIndices,
                                         int32_t edgeCount,
                                         double  radius,
                                         double  tolerance)
{
  OCCTBiTgteBlendInfo info = {};
  // #3613: as OCCTBiTgteBlend.
  if (!shape || edgeCount <= 0 || !std::isfinite(radius) || radius == 0)
    return info;
  try
  {
    BiTgte_Blend blend(shape->shape, radius, tolerance, false);

    // #613: the same explorer-indexed walk as OCCTBiTgteBlend above, written out a second time.
    // Both are converted together, since fixing one alone would have left the two entry points
    // disagreeing about what edgeIndices means for the identical operation.
    if (!occtUseSubShapesByIndex(
          shape->shape,
          TopAbs_EDGE,
          edgeIndices,
          edgeCount,
          [&](const TopoDS_Shape& sub, int32_t) { blend.SetEdge(TopoDS::Edge(sub)); }))
    {
      return info;
    }

    blend.Perform(true);
    info.isDone = blend.IsDone();
    if (info.isDone)
    {
      info.nbSurfaces = blend.NbSurfaces();
    }
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
  return info;
}

OCCTFilletBuilderRef OCCTFilletBuilderCreate(OCCTShapeRef shape)
{
  if (!shape)
    return nullptr;
  try
  {
    return new OCCTFilletBuilder(shape->shape);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

void OCCTFilletBuilderRelease(OCCTFilletBuilderRef builder)
{
  delete builder;
}

// === #3524: a contour that holds a build or a simulation refuses a radius at a vertex ===
//
// On a contour that has run, ChFiDS_FilSpine::SetRadius(UandR, IinC) replays the radius law and
// reads the first of the spine's elementary spines, which an analytic blend leaves empty
// (Scripts/repro/3524/). Since #3588 no call reaches a maker that has run, so that read cannot
// happen from here. The refusal stays because it is the contract FilletBuilder documents: after a
// build or a simulation, reset() before changing a radius at a vertex, two radii, or the radius of
// an edge that is already in a contour. Four public setters are those: SetRadius(R, IC, vertex),
// SetRadius(R1, R2, IC, IinC), and Add(R, E) and Add(R1, R2, E) for an edge already in a contour.
// SetRadius(R, IC, edge) is not refused.
//
// IsDone() alone is not the predicate: Simulate(IC) leaves it false, and so does a build that
// completed contour 1 and declined contour 2, so the contour's own computed surfaces are read too.
static bool occtFilletContourHoldsResult(const OCCTFilletBuilder& builder, int32_t contourIndex)
{
  if (builder.state.report().IsDone())
    return true;
  const auto aRun = builder.state.lastRun(contourIndex);
  return aRun.maker.NbComputedSurfaces(aRun.contour) > 0;
}

// === #3590, #3604: a contour that holds no radius makes Build() and Simulate() SIGSEGV ===
//
// ResetContour leaves a contour that way. The fault is ChFiDS_FilSpine::Reset(false), which reads
// the first of the contour's radii with no test that there is one (Scripts/repro/3590/). One radius
// anywhere on the contour, at one vertex or on one edge of a tangent chain, is enough, because OCCT
// carries it along the whole contour. So the test is per contour and not per edge: on a chain given
// one radius, Radius(IC, E) answers 0 for every other edge. None of the three reads here can find a
// radius on a contour that has none. `contourIndex` must be in range.
//
// There is no per-vertex reader, and none is needed: every radius sits at the abscissa of a vertex
// of the contour, since the setters refuse anything off it (#3604), so radii that differ leave an
// edge that reads one of them or throws. Checked over every arrangement in Scripts/repro/3604/.
static bool occtFilletContourHasRadius(BRepFilletAPI_MakeFillet& fillet, int32_t contourIndex)
{
  if (fillet.IsConstant(contourIndex))
    return true;
  const int edgeCount = fillet.NbEdges(contourIndex);
  for (int e = 1; e <= edgeCount; ++e)
  {
    try
    {
      if (fillet.Radius(contourIndex, fillet.Edge(contourIndex, e)) != 0.0)
        return true;
    }
    catch (const Standard_DomainError&)
    {
      return true; // "Edge is not constant": a variable radius, it has a law
    }
  }
  return false;
}

bool OCCTFilletBuilderAddEdge(OCCTFilletBuilderRef builder, OCCTEdgeRef edge, double radius)
{
  // #3613: see occtValidFilletRadius.
  if (!builder || !edge || !occtValidFilletRadius(radius))
    return false;
  try
  {
    // #3524: an edge that already belongs to a contour that holds a result is refused. An edge in
    // no contour (Contour answers 0) opens a new one.
    const int32_t existing = builder->state.config().Contour(edge->edge);
    if (existing > 0 && occtFilletContourHoldsResult(*builder, existing))
      return false;
    // #3617: OCCT's Add makes no contour for an edge between tangent faces, or one the shape does
    // not hold, and says nothing (Scripts/repro/3617/). Such an add is refused, and not recorded.
    // A second add for an edge in a contour is not dropped: OCCT sets the new radius on it.
    return builder->state.changeIf([anEdge = edge->edge, radius](auto& aMaker) {
      aMaker.Add(radius, anEdge);
      return aMaker.Contour(anEdge) != 0;
    });
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFilletBuilderAddEdgeEvolving(OCCTFilletBuilderRef builder,
                                      OCCTEdgeRef          edge,
                                      double               r1,
                                      double               r2)
{
  // #3613: see occtValidFilletRadiusEnds.
  if (!builder || !edge || !occtValidFilletRadiusEnds(r1, r2))
    return false;
  try
  {
    // #3524: as AddEdge.
    const int32_t existing = builder->state.config().Contour(edge->edge);
    if (existing > 0 && occtFilletContourHoldsResult(*builder, existing))
      return false;
    // #3617: as AddEdge.
    return builder->state.changeIf([anEdge = edge->edge, r1, r2](auto& aMaker) {
      aMaker.Add(r1, r2, anEdge);
      return aMaker.Contour(anEdge) != 0;
    });
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

OCCTShapeRef OCCTFilletBuilderBuild(OCCTFilletBuilderRef builder)
{
  if (!builder)
    return nullptr;
  try
  {
    // #3367: a contour that holds no radius makes Build() SIGSEGV (the #520 family), and
    // ResetContour leaves one that way. #3604: that is the whole fault, so one radius anywhere on
    // the contour is enough, as for Simulate(). A constant radius that is not positive is still
    // refused without running the maker: OCCT only answers "not done" to it.
    auto&     aConfig      = builder->state.config();
    const int contourCount = aConfig.NbContours();
    for (int c = 1; c <= contourCount; ++c)
    {
      if (!occtFilletContourHasRadius(aConfig, c)
          || (aConfig.IsConstant(c) && !(aConfig.Radius(c) > 0.0)))
        return nullptr; // a refusal is control flow, not a diagnostic
    }
    // #3588: a maker that has never run, so a second build answers what a first one would.
    auto&                aMaker = builder->state.build();
    const OCCTFilletSpan span   = occtFilletSpan(aMaker); // #3755, read before the build
    aMaker.Build();
    if (!aMaker.IsDone())
      return nullptr;
    if (!occtBlendResultIsValid(aMaker.Shape())) // #3200
      return nullptr;
    if (!occtFilletResultIsLocal(aMaker, span, builder->state.shape(), aMaker.Shape())) // #3755
      return nullptr;
    return new OCCTShape(aMaker.Shape());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

int32_t OCCTFilletBuilderNbContours(OCCTFilletBuilderRef builder)
{
  if (!builder)
    return 0;
  try
  {
    return builder->state.config().NbContours();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

int32_t OCCTFilletBuilderNbEdges(OCCTFilletBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return 0;
  try
  {
    // #3518: NbEdges(I) walks the stripe list with no range test; a contour that does not exist
    // is 0 edges. See occtFilletContourInRange for what OCCT does with it.
    if (!occtFilletContourInRange(builder->state.config(), contourIndex))
      return 0;
    return builder->state.config().NbEdges(contourIndex);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

bool OCCTFilletBuilderHasResult(OCCTFilletBuilderRef builder)
{
  if (!builder)
    return false;
  try
  {
    return builder->state.report().HasResult();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

OCCTShapeRef OCCTFilletBuilderBadShape(OCCTFilletBuilderRef builder)
{
  if (!builder)
    return nullptr;
  try
  {
    const TopoDS_Shape& bad = builder->state.report().BadShape();
    if (bad.IsNull())
      return nullptr;
    return new OCCTShape(bad);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

int32_t OCCTFilletBuilderNbFaultyContours(OCCTFilletBuilderRef builder)
{
  if (!builder)
    return 0;
  try
  {
    return builder->state.report().NbFaultyContours();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

int32_t OCCTFilletBuilderNbFaultyVertices(OCCTFilletBuilderRef builder)
{
  if (!builder)
    return 0;
  try
  {
    return builder->state.report().NbFaultyVertices();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

double OCCTFilletBuilderGetRadius(OCCTFilletBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return -1.0;
  try
  {
    // #3518: -1 is the sentinel OCCT documents for an IC past the table; 0 and the negatives used
    // to answer contour 1's radius, and any IC faulted on a builder with no contour.
    if (!occtFilletContourInRange(builder->state.config(), contourIndex))
      return -1.0;
    // #3554: Radius(IC) is ChFiDS_FilSpine::Radius(), which throws "Spine is not constant" unless
    // IsConstant(): an evolving contour, one whose radii differ, or one with no radius at all.
    return builder->state.config().Radius(contourIndex);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1.0;
  }
}

double OCCTFilletBuilderGetLength(OCCTFilletBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return 0;
  try
  {
    // #3518: -1, as OCCT documents for an IC outside the table (see GetRadius above).
    if (!occtFilletContourInRange(builder->state.config(), contourIndex))
      return -1.0;
    return builder->state.config().Length(contourIndex);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

bool OCCTFilletBuilderIsConstant(OCCTFilletBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return false;
  try
  {
    // #3518: false, as OCCT documents for an IC outside the table.
    if (!occtFilletContourInRange(builder->state.config(), contourIndex))
      return false;
    return builder->state.config().IsConstant(contourIndex);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFilletBuilderRemoveEdge(OCCTFilletBuilderRef builder, OCCTEdgeRef edge)
{
  if (!builder || !edge)
    return false;
  try
  {
    builder->state.remove(edge->edge);
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

void OCCTFilletBuilderReset(OCCTFilletBuilderRef builder)
{
  if (!builder)
    return;
  try
  {
    // #3588: not BRepFilletAPI_MakeFillet::Reset(), which segfaults after ResetContour().
    builder->state.reset();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

bool OCCTFilletBuilderSetRadiusOnEdge(OCCTFilletBuilderRef builder,
                                      double               radius,
                                      int32_t              contourIndex,
                                      OCCTEdgeRef          edge)
{
  // #3613: a constant radius on the edge, so 0 is refused; see occtValidFilletRadius.
  if (!builder || !edge || !occtValidFilletRadius(radius))
    return false;
  try
  {
    // #3518: SetRadius tests only IC <= NbElements(), so 0 and the negatives re-radiused contour
    // 1, and an IC past the end reported success for a write that never happened.
    // #3604: it does not test that the contour holds the edge either. For one it does not,
    // ChFiDS_FilSpine::Index answers 0 and the radius is written at the abscissae 0 and 1.
    if (!occtFilletContourHoldsEdge(builder->state.config(), contourIndex, edge->edge))
      return false;
    builder->state.change([anEdge = edge->edge, radius, contourIndex](auto& aMaker) {
      aMaker.SetRadius(radius, contourIndex, anEdge);
    });
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFilletBuilderSetRadiusAtVertex(OCCTFilletBuilderRef builder,
                                        double               radius,
                                        int32_t              contourIndex,
                                        OCCTShapeRef         vertex)
{
  // #3613: one point of a variable law, so 0 is let through; see occtValidFilletPointRadius.
  if (!builder || !vertex || !occtValidFilletPointRadius(radius))
    return false;
  try
  {
    // #3518: as SetRadiusOnEdge.
    if (!occtFilletContourInRange(builder->state.config(), contourIndex))
      return false;
    // #3524: false, and the radius is not changed, while the contour holds a build or a
    // simulation. reset() lifts it.
    if (occtFilletContourHoldsResult(*builder, contourIndex))
      return false;
    const TopoDS_Vertex aVertex = TopoDS::Vertex(vertex->shape);
    // #3604: OCCT takes a vertex that is not on the contour and stores the radius at abscissa -1,
    // which is what Abscissa() answers for exactly those vertices.
    if (builder->state.config().Abscissa(contourIndex, aVertex) < 0.0)
      return false;
    builder->state.change([aVertex, radius, contourIndex](auto& aMaker) {
      aMaker.SetRadius(radius, contourIndex, aVertex);
    });
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFilletBuilderSetTwoRadii(OCCTFilletBuilderRef builder,
                                  double               r1,
                                  double               r2,
                                  int32_t              contourIndex,
                                  int32_t              edgeInContour)
{
  // #3613: see occtValidFilletRadiusEnds.
  if (!builder || !occtValidFilletRadiusEnds(r1, r2))
    return false;
  try
  {
    // #3518: both indices. IC is as SetRadiusOnEdge; edgeInContour then indexes the spine's
    // abscissa table unchecked (0 is OCCT's absolute-abscissa spelling, not an edge, and a bus
    // error for the extremes).
    if (!occtFilletEdgeInContourInRange(builder->state.config(), contourIndex, edgeInContour))
      return false;
    // #3524: as SetRadiusAtVertex.
    if (occtFilletContourHoldsResult(*builder, contourIndex))
      return false;
    builder->state.change([r1, r2, contourIndex, edgeInContour](auto& aMaker) {
      aMaker.SetRadius(r1, r2, contourIndex, edgeInContour);
    });
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

int32_t OCCTFilletBuilderContour(OCCTFilletBuilderRef builder, OCCTEdgeRef edge)
{
  if (!builder || !edge)
    return 0;
  try
  {
    return builder->state.config().Contour(edge->edge);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

OCCTShapeRef OCCTFilletBuilderEdge(OCCTFilletBuilderRef builder,
                                   int32_t              contourIndex,
                                   int32_t              edgeIndex)
{
  if (!builder)
    return nullptr;
  try
  {
    // #3518: Edge(I, J) checks neither index. I walks the stripe list unchecked, and J indexes the
    // spine's edge sequence unchecked: 0 faults, and past the end it answers a stale node or
    // memory that is not an edge, which new OCCTShape(e) below would copy.
    if (!occtFilletEdgeInContourInRange(builder->state.config(), contourIndex, edgeIndex))
      return nullptr;
    const TopoDS_Edge& e = builder->state.config().Edge(contourIndex, edgeIndex);
    if (e.IsNull())
      return nullptr;
    return new OCCTShape(e);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTFilletBuilderFirstVertex(OCCTFilletBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return nullptr;
  try
  {
    // #3518: nullptr, as OCCT documents for an IC outside the table.
    if (!occtFilletContourInRange(builder->state.config(), contourIndex))
      return nullptr;
    TopoDS_Vertex v = builder->state.config().FirstVertex(contourIndex);
    if (v.IsNull())
      return nullptr;
    return new OCCTShape(v);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTFilletBuilderLastVertex(OCCTFilletBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return nullptr;
  try
  {
    // #3518: as FirstVertex.
    if (!occtFilletContourInRange(builder->state.config(), contourIndex))
      return nullptr;
    TopoDS_Vertex v = builder->state.config().LastVertex(contourIndex);
    if (v.IsNull())
      return nullptr;
    return new OCCTShape(v);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

double OCCTFilletBuilderAbscissa(OCCTFilletBuilderRef builder,
                                 int32_t              contourIndex,
                                 OCCTShapeRef         vertex)
{
  if (!builder || !vertex)
    return -1.0;
  try
  {
    // #3518: -1, as OCCT documents for an IC outside the table.
    if (!occtFilletContourInRange(builder->state.config(), contourIndex))
      return -1.0;
    return builder->state.config().Abscissa(contourIndex, TopoDS::Vertex(vertex->shape));
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1.0;
  }
}

double OCCTFilletBuilderRelativeAbscissa(OCCTFilletBuilderRef builder,
                                         int32_t              contourIndex,
                                         OCCTShapeRef         vertex)
{
  if (!builder || !vertex)
    return -1.0;
  try
  {
    // #3518: as Abscissa.
    if (!occtFilletContourInRange(builder->state.config(), contourIndex))
      return -1.0;
    return builder->state.config().RelativeAbscissa(contourIndex, TopoDS::Vertex(vertex->shape));
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1.0;
  }
}

bool OCCTFilletBuilderClosedAndTangent(OCCTFilletBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return false;
  try
  {
    // #3518: false, as OCCT documents for an IC outside the table.
    if (!occtFilletContourInRange(builder->state.config(), contourIndex))
      return false;
    return builder->state.config().ClosedAndTangent(contourIndex);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTFilletBuilderClosed(OCCTFilletBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return false;
  try
  {
    // #3518: as ClosedAndTangent.
    if (!occtFilletContourInRange(builder->state.config(), contourIndex))
      return false;
    return builder->state.config().Closed(contourIndex);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

int32_t OCCTFilletBuilderNbSurfaces(OCCTFilletBuilderRef builder)
{
  if (!builder)
    return 0;
  try
  {
    // #3516 (OCCT#1716): NbSurfaces() is Builder()->DataStructure()->NbSurfaces(), and that
    // data structure is assigned only once Compute() reaches TopOpeBRepBuild_HBuilder::Perform
    // (ChFi3d_Builder.cxx), so it is null for a builder never built, one whose build was
    // declined and one with no contour: an uncatchable SIGSEGV. OCCT's own read of the same
    // count, the SameParameter pass at the end of ChFi3d_Builder::Compute, sits under
    // `if (IsDone())`, and nothing else in the OCCT tree calls NbSurfaces(). The refusal is 0,
    // as for every other accessor on this builder; OCCTBiTgteBlendInfo_ gates its own
    // BiTgte_Blend::NbSurfaces() on IsDone() the same way.
    if (!builder->state.report().IsDone())
      return 0;
    return builder->state.report().NbSurfaces();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

int32_t OCCTFilletBuilderNbComputedSurfaces(OCCTFilletBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return 0;
  try
  {
    // #3588: a corner stripe sits past NbContours() and is not a contour.
    if (!occtFilletContourInRange(builder->state.config(), contourIndex))
      return 0;
    const auto aRun = builder->state.lastRun(contourIndex);
    return aRun.maker.NbComputedSurfaces(aRun.contour);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

int32_t OCCTFilletBuilderStripeStatus(OCCTFilletBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return -1;
  try
  {
    // #3518: StripeStatus(IC) walks the stripe list and dereferences the stripe whether or not it
    // found one, so any IC outside the table faulted. -1 is this function's own refusal.
    if (!occtFilletContourInRange(builder->state.config(), contourIndex))
      return -1;
    const auto aRun = builder->state.lastRun(contourIndex);
    return static_cast<int32_t>(aRun.maker.StripeStatus(aRun.contour));
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1;
  }
}

int32_t OCCTFilletBuilderFaultyContour(OCCTFilletBuilderRef builder, int32_t faultIndex)
{
  if (!builder)
    return 0;
  try
  {
    return builder->state.report().FaultyContour(faultIndex);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

OCCTShapeRef OCCTFilletBuilderFaultyVertex(OCCTFilletBuilderRef builder, int32_t faultIndex)
{
  if (!builder)
    return nullptr;
  try
  {
    TopoDS_Vertex v = builder->state.report().FaultyVertex(faultIndex);
    if (v.IsNull())
      return nullptr;
    return new OCCTShape(v);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

// MARK: - FilletBuilder/ChamferBuilder extensions (hoisted with structs)
void OCCTFilletBuilderSetParams(OCCTFilletBuilderRef builder,
                                double               tang,
                                double               tesp,
                                double               t2d,
                                double               tApp3d,
                                double               tApp2d,
                                double               fleche)
{
  if (!builder)
    return;
  // #3367: a tolerance that is not a finite positive number is left unapplied. A zero or
  // negative tApp3d makes Build() SIGSEGV (measured: 0 and -1 crash, 1e-15 and up build); the
  // other five slots were measured to survive 0, but none has a meaning at zero either, and a
  // NaN tApp3d did not return within the probe's time.
  const double tolerances[] = {tang, tesp, t2d, tApp3d, tApp2d, fleche};
  for (double t : tolerances)
  {
    if (!std::isfinite(t) || t <= 0.0)
      return;
  }
  try
  {
    builder->state.change(
      [=](auto& aMaker) { aMaker.SetParams(tang, tesp, t2d, tApp3d, tApp2d, fleche); });
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

// #490: this was the one request-side site that decoded nothing at all, a raw cast, which made the
// argument a GeomAbs_Shape ordinal (1 = G1, 2 = C1) while the Swift entry point documented the
// parametric ladder (0=C0, 1=C1, 2=C2), so every value from 1 up asked for one class less than the
// caller read. BRepFilletAPI_MakeFillet.hxx agrees the domain is "an continuity Ci (i=0,1 or 2)".
// Flagged in #513's census; fixed here because it is the same defect this issue is about.
void OCCTFilletBuilderSetContinuity(OCCTFilletBuilderRef builder,
                                    int32_t              internalContinuity,
                                    double               angularTolerance)
{
  if (!builder)
    return;
  try
  {
    const GeomAbs_Shape aContinuity = occtGeomAbsFromParametricContinuity(internalContinuity);
    builder->state.change([aContinuity, angularTolerance](auto& aMaker) {
      aMaker.SetContinuity(aContinuity, angularTolerance);
    });
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTFilletBuilderSetFilletShape(OCCTFilletBuilderRef builder, int32_t filletShape)
{
  if (!builder)
    return;
  try
  {
    builder->state.change(
      [filletShape](auto& aMaker) { aMaker.SetFilletShape((ChFi3d_FilletShape)filletShape); });
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

int32_t OCCTFilletBuilderGetFilletShape(OCCTFilletBuilderRef builder)
{
  if (!builder)
    return 0;
  try
  {
    return (int32_t)builder->state.config().GetFilletShape();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

void OCCTFilletBuilderResetContour(OCCTFilletBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return;
  try
  {
    // #3518: ResetContour tests only IC <= NbElements(), so 0 and the negatives reset contour 1.
    if (!occtFilletContourInRange(builder->state.config(), contourIndex))
      return;
    builder->state.change([contourIndex](auto& aMaker) { aMaker.ResetContour(contourIndex); });
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTFilletBuilderSimulate(OCCTFilletBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return;
  try
  {
    // An index outside the table of contours runs nothing, so it does not count as a run.
    // #3590: neither does a contour with no radius, on which Simulate() faults.
    if (!occtFilletContourInRange(builder->state.config(), contourIndex)
        || !occtFilletContourHasRadius(builder->state.config(), contourIndex))
      return; // a refusal is control flow, not a diagnostic
    builder->state.simulate(contourIndex).Simulate(contourIndex);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

int32_t OCCTFilletBuilderNbSimulatedSurf(OCCTFilletBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return 0;
  try
  {
    // #3519: NbSurf(IC) is `stripe->SetOfSurfData()->Length()` (ChFi3d_FilBuilder.cxx:439-451)
    // with no null test. A stripe's surface-data sequence is null until Build or Simulate reaches
    // it (ChFi3d_Builder::PerformSetOfKPart assigns it) and null again after Reset()
    // (ChFiDS_Stripe::Reset, which ChFi3d_Builder::Reset runs on every stripe), so the read is an
    // uncatchable SIGSEGV on a builder never built or simulated, on one reset since, and on a
    // contour a Simulate of another contour never reached. NbComputedSurfaces(IC) reads the same
    // length behind `if (hd.IsNull()) return 0;` (ChFi3d_Builder_1.cxx:460-465), the null test
    // OCCT ships for that sequence. Nothing in OCCT calls MakeFillet::NbSurf; its nearest reader
    // of simulated data, FilletSurf_Builder::NbSection, throws StdFail_NotDone unless a
    // Simulate() completed (FilletSurf_Builder.cxx:326-352), and 0 is this builder's refusal.
    // Measured, Scripts/repro/3519: NbComputedSurfaces equals NbSurf in every state where NbSurf
    // answers, and is 0 in every state where it faults.
    if (!occtFilletContourInRange(builder->state.config(), contourIndex))
      return 0;
    const auto aRun = builder->state.lastRun(contourIndex);
    if (aRun.maker.NbComputedSurfaces(aRun.contour) <= 0)
      return 0;
    return (int32_t)aRun.maker.NbSurf(aRun.contour);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

bool OCCTFilletBuilderGetBounds(OCCTFilletBuilderRef builder,
                                int32_t              contourIndex,
                                OCCTEdgeRef          edge,
                                double*              outFirst,
                                double*              outLast)
{
  if (!builder || !edge || !outFirst || !outLast)
    return false;
  try
  {
    if (!occtFilletContourHoldsEdge(builder->state.config(), contourIndex, edge->edge))
      return false;
    return builder->state.config().GetBounds(contourIndex, edge->edge, *outFirst, *outLast);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

OCCTLawFunctionRef OCCTFilletBuilderGetLaw(OCCTFilletBuilderRef builder,
                                           int32_t              contourIndex,
                                           OCCTEdgeRef          edge)
{
  if (!builder || !edge)
    return nullptr;
  try
  {
    if (!occtFilletContourHoldsEdge(builder->state.config(), contourIndex, edge->edge))
      return nullptr;
    Handle(Law_Function) law = builder->state.config().GetLaw(contourIndex, edge->edge);
    if (law.IsNull())
      return nullptr;
    return new OCCTLawFunction(law);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

bool OCCTFilletBuilderSetLaw(OCCTFilletBuilderRef builder,
                             int32_t              contourIndex,
                             OCCTEdgeRef          edge,
                             OCCTLawFunctionRef   law)
{
  if (!builder || !edge || !law)
    return false;
  try
  {
    if (!occtFilletContourHoldsEdge(builder->state.config(), contourIndex, edge->edge))
      return false;
    // #3613: the law's values are not checked. It is read back by GetLaw and never reaches the
    // geometry: OCCT's Build() computes its laws again from the radii.
    builder->state.config().SetLaw(contourIndex, edge->edge, law->law);
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

int32_t OCCTFilletBuilderGenerated(OCCTFilletBuilderRef builder,
                                   OCCTShapeRef         shape,
                                   OCCTShapeRef**       outShapes)
{
  return occtFilletBuilderHistoryQuery(builder,
                                       shape,
                                       outShapes,
                                       &BRepFilletAPI_MakeFillet::Generated);
}

int32_t OCCTFilletBuilderModified(OCCTFilletBuilderRef builder,
                                  OCCTShapeRef         shape,
                                  OCCTShapeRef**       outShapes)
{
  return occtFilletBuilderHistoryQuery(builder,
                                       shape,
                                       outShapes,
                                       &BRepFilletAPI_MakeFillet::Modified);
}

bool OCCTFilletBuilderIsDeleted(OCCTFilletBuilderRef builder, OCCTShapeRef shape)
{
  if (!builder || !shape)
    return false;
  try
  {
    return builder->state.report().IsDeleted(shape->shape);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

OCCTShapeRef OCCTShapeFillet(OCCTShapeRef shape, double radius)
{
  if (!shape)
    return nullptr;
  try
  {
    BRepFilletAPI_MakeFillet fillet(shape->shape);

    // Add fillet to all edges
    TopExp_Explorer explorer(shape->shape, TopAbs_EDGE);
    while (explorer.More())
    {
      fillet.Add(radius, TopoDS::Edge(explorer.Current()));
      explorer.Next();
    }

    const OCCTFilletSpan span = occtFilletSpan(fillet); // #3755, read before the build
    fillet.Build();
    if (!fillet.IsDone())
      return nullptr;
    if (!occtBlendResultIsAnswer(shape->shape, fillet.Shape())) // #3200
      return nullptr;
    if (!occtFilletResultIsLocal(fillet, span, shape->shape, fillet.Shape())) // #3755
      return nullptr;
    return new OCCTShape(fillet.Shape());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTShapeChamfer(OCCTShapeRef shape, double distance)
{
  if (!shape)
    return nullptr;
  try
  {
    BRepFilletAPI_MakeChamfer chamfer(shape->shape);

    // Add chamfer to all edges
    TopExp_Explorer explorer(shape->shape, TopAbs_EDGE);
    while (explorer.More())
    {
      chamfer.Add(distance, TopoDS::Edge(explorer.Current()));
      explorer.Next();
    }

    chamfer.Build();
    if (!chamfer.IsDone())
      return nullptr;
    if (!occtBlendResultIsAnswer(shape->shape, chamfer.Shape())) // #3200
      return nullptr;
    return new OCCTShape(chamfer.Shape());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

bool OCCTBlendResultIsSane(OCCTShapeRef input, OCCTShapeRef result)
{
  if (!input || !result)
    return false;
  try
  {
    return occtBlendResultIsSane(input->shape, result->shape);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}
