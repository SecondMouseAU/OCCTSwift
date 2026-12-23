//
//  OCCTBridge_Modeling_Chamfer.mm
//  OCCTSwift
//
//  Split from OCCTBridge_Modeling.mm (#396/#819): ChFi2d, ChFiDS, ChFi3d, ChamferBuilder.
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

// #794: shared helper for ChamferBuilder history queries (Generated/Modified)
static int32_t occtChamferBuilderHistoryQuery(
  OCCTChamferBuilderRef builder,
  OCCTShapeRef          shape,
  OCCTShapeRef**        outShapes,
  const TopTools_ListOfShape& (BRepFilletAPI_MakeChamfer::*query)(const TopoDS_Shape&))
{
  if (!builder || !shape || !outShapes)
    return 0;
  *outShapes = nullptr;
  try
  {
    const TopTools_ListOfShape& list  = (builder->state.report().*query)(shape->shape);
    int32_t                     count = static_cast<int32_t>(list.Size());
    if (count == 0)
      return 0;
    *outShapes = (OCCTShapeRef*)malloc(count * sizeof(OCCTShapeRef));
    int32_t i  = 0;
    for (auto it = list.cbegin(); it != list.cend(); ++it, ++i)
    {
      (*outShapes)[i] = new OCCTShape{*it};
    }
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
      : myDeadline(std::chrono::steady_clock::now()
                   + std::chrono::duration_cast<std::chrono::steady_clock::duration>(
                     std::chrono::duration<double>(seconds)))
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

OCCTAnaFilletResult OCCTChFi2dAnaFillet(OCCTShapeRef edge1,
                                        OCCTShapeRef edge2,
                                        double       planeOx,
                                        double       planeOy,
                                        double       planeOz,
                                        double       planeNx,
                                        double       planeNy,
                                        double       planeNz,
                                        double       radius)
{
  OCCTAnaFilletResult result = {};
  if (!edge1 || !edge2)
    return result;
  try
  {
    // #975: the same edge extraction OCCTChFi2dFilletAlgo above uses. See OCCTBridge_Internal.h.
    TopoDS_Edge e1 = occtEdgeAt(edge1->shape, 0);
    TopoDS_Edge e2 = occtEdgeAt(edge2->shape, 0);
    if (e1.IsNull() || e2.IsNull())
      return result;

    gp_Pln plane(gp_Pnt(planeOx, planeOy, planeOz), gp_Dir(planeNx, planeNy, planeNz));
    ChFi2d_AnaFilletAlgo fillet(e1, e2, plane);
    if (!fillet.Perform(radius))
      return result;

    TopoDS_Edge re1, re2;
    TopoDS_Edge filletEdge = fillet.Result(re1, re2);
    if (filletEdge.IsNull())
      return result;

    result.success     = true;
    auto* filletShape  = new OCCTShape();
    filletShape->shape = filletEdge;
    result.fillet      = filletShape;

    auto* e1Shape  = new OCCTShape();
    e1Shape->shape = re1;
    result.edge1   = e1Shape;

    auto* e2Shape  = new OCCTShape();
    e2Shape->shape = re2;
    result.edge2   = e2Shape;

    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return result;
  }
}

OCCTShapeRef _Nullable OCCTChFi2dAddFillet(OCCTShapeRef _Nonnull face,
                                           int32_t vertexIndex,
                                           double  radius)
{
  try
  {
    const TopoDS_Face& f = TopoDS::Face(face->shape);
    ChFi2d_Builder     builder(f);

    TopTools_IndexedMapOfShape vertexMap;
    TopExp::MapShapes(f, TopAbs_VERTEX, vertexMap);
    int32_t idx = vertexIndex + 1;
    if (idx < 1 || idx > vertexMap.Extent())
      return nullptr;
    TopoDS_Vertex v = TopoDS::Vertex(vertexMap(idx));

    builder.AddFillet(v, radius);
    if (builder.Status() != ChFi2d_IsDone)
      return nullptr;
    TopoDS_Face result = builder.Result();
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

OCCTShapeRef _Nullable OCCTChFi2dAddChamfer(OCCTShapeRef _Nonnull face,
                                            int32_t edge1Index,
                                            int32_t edge2Index,
                                            double  d1,
                                            double  d2)
{
  try
  {
    const TopoDS_Face& f = TopoDS::Face(face->shape);
    ChFi2d_Builder     builder(f);

    TopTools_IndexedMapOfShape edgeMap;
    TopExp::MapShapes(f, TopAbs_EDGE, edgeMap);
    int32_t idx1 = edge1Index + 1;
    int32_t idx2 = edge2Index + 1;
    if (idx1 < 1 || idx1 > edgeMap.Extent())
      return nullptr;
    if (idx2 < 1 || idx2 > edgeMap.Extent())
      return nullptr;
    TopoDS_Edge e1 = TopoDS::Edge(edgeMap(idx1));
    TopoDS_Edge e2 = TopoDS::Edge(edgeMap(idx2));

    builder.AddChamfer(e1, e2, d1, d2);
    if (builder.Status() != ChFi2d_IsDone)
      return nullptr;
    TopoDS_Face result = builder.Result();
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

OCCTShapeRef _Nullable OCCTChFi2dAddChamferAngle(OCCTShapeRef _Nonnull face,
                                                 int32_t edgeIndex,
                                                 int32_t vertexIndex,
                                                 double  distance,
                                                 double  angle)
{
  try
  {
    const TopoDS_Face& f = TopoDS::Face(face->shape);
    ChFi2d_Builder     builder(f);

    TopTools_IndexedMapOfShape edgeMap, vertexMap;
    TopExp::MapShapes(f, TopAbs_EDGE, edgeMap);
    TopExp::MapShapes(f, TopAbs_VERTEX, vertexMap);
    int32_t ei = edgeIndex + 1;
    int32_t vi = vertexIndex + 1;
    if (ei < 1 || ei > edgeMap.Extent())
      return nullptr;
    if (vi < 1 || vi > vertexMap.Extent())
      return nullptr;
    TopoDS_Edge   e = TopoDS::Edge(edgeMap(ei));
    TopoDS_Vertex v = TopoDS::Vertex(vertexMap(vi));

    builder.AddChamfer(e, v, distance, angle);
    if (builder.Status() != ChFi2d_IsDone)
      return nullptr;
    TopoDS_Face result = builder.Result();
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

OCCTShapeRef _Nullable OCCTChFi2dModifyFillet(OCCTShapeRef _Nonnull originalFace,
                                              OCCTShapeRef _Nonnull modifiedFace,
                                              int32_t filletEdgeIndex,
                                              double  newRadius)
{
  try
  {
    const TopoDS_Face& origF = TopoDS::Face(originalFace->shape);
    const TopoDS_Face& modF  = TopoDS::Face(modifiedFace->shape);
    ChFi2d_Builder     builder;
    builder.Init(origF, modF);

    TopTools_IndexedMapOfShape edgeMap;
    TopExp::MapShapes(modF, TopAbs_EDGE, edgeMap);
    int32_t idx = filletEdgeIndex + 1;
    if (idx < 1 || idx > edgeMap.Extent())
      return nullptr;
    TopoDS_Edge filletEdge = TopoDS::Edge(edgeMap(idx));

    builder.ModifyFillet(filletEdge, newRadius);
    if (builder.Status() != ChFi2d_IsDone)
      return nullptr;
    TopoDS_Face result = builder.Result();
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

OCCTShapeRef _Nullable OCCTChFi2dRemoveFillet(OCCTShapeRef _Nonnull originalFace,
                                              OCCTShapeRef _Nonnull modifiedFace,
                                              int32_t filletEdgeIndex)
{
  try
  {
    const TopoDS_Face& origF = TopoDS::Face(originalFace->shape);
    const TopoDS_Face& modF  = TopoDS::Face(modifiedFace->shape);
    ChFi2d_Builder     builder;
    builder.Init(origF, modF);

    TopTools_IndexedMapOfShape edgeMap;
    TopExp::MapShapes(modF, TopAbs_EDGE, edgeMap);
    int32_t idx = filletEdgeIndex + 1;
    if (idx < 1 || idx > edgeMap.Extent())
      return nullptr;
    TopoDS_Edge filletEdge = TopoDS::Edge(edgeMap(idx));

    builder.RemoveFillet(filletEdge);
    if (builder.Status() != ChFi2d_IsDone)
      return nullptr;
    TopoDS_Face result = builder.Result();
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

OCCTShapeRef _Nullable OCCTChFi2dRemoveChamfer(OCCTShapeRef _Nonnull originalFace,
                                               OCCTShapeRef _Nonnull modifiedFace,
                                               int32_t chamferEdgeIndex)
{
  try
  {
    const TopoDS_Face& origF = TopoDS::Face(originalFace->shape);
    const TopoDS_Face& modF  = TopoDS::Face(modifiedFace->shape);
    ChFi2d_Builder     builder;
    builder.Init(origF, modF);

    TopTools_IndexedMapOfShape edgeMap;
    TopExp::MapShapes(modF, TopAbs_EDGE, edgeMap);
    int32_t idx = chamferEdgeIndex + 1;
    if (idx < 1 || idx > edgeMap.Extent())
      return nullptr;
    TopoDS_Edge chamferEdge = TopoDS::Edge(edgeMap(idx));

    builder.RemoveChamfer(chamferEdge);
    if (builder.Status() != ChFi2d_IsDone)
      return nullptr;
    TopoDS_Face result = builder.Result();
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

OCCTChamfer2DResult OCCTChFi2dChamferEdges(OCCTShapeRef _Nonnull edge1,
                                           OCCTShapeRef _Nonnull edge2,
                                           double d1,
                                           double d2)
{
  OCCTChamfer2DResult result = {nullptr, nullptr, nullptr};
  // #3613: ChFi2d_ChamferAPI answers with an edge for a negative distance.
  if (!occtValidChamferDistance(d1) || !occtValidChamferDistance(d2))
    return result;
  try
  {
    TopoDS_Edge       e1 = TopoDS::Edge(edge1->shape);
    TopoDS_Edge       e2 = TopoDS::Edge(edge2->shape);
    ChFi2d_ChamferAPI chamfer(e1, e2);
    if (!chamfer.Perform())
      return result;
    TopoDS_Edge me1, me2;
    TopoDS_Edge chamferEdge = chamfer.Result(me1, me2, d1, d2);
    if (chamferEdge.IsNull())
      return result;
    result.chamferEdge   = new OCCTShape(chamferEdge);
    result.modifiedEdge1 = new OCCTShape(me1);
    result.modifiedEdge2 = new OCCTShape(me2);
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return result;
  }
}

OCCTFillet2DResult OCCTChFi2dFilletEdges(OCCTShapeRef _Nonnull edge1,
                                         OCCTShapeRef _Nonnull edge2,
                                         double planeOx,
                                         double planeOy,
                                         double planeOz,
                                         double planeNx,
                                         double planeNy,
                                         double planeNz,
                                         double radius,
                                         double nearX,
                                         double nearY,
                                         double nearZ)
{
  OCCTFillet2DResult result = {nullptr, nullptr, nullptr, 0};
  try
  {
    TopoDS_Edge      e1 = TopoDS::Edge(edge1->shape);
    TopoDS_Edge      e2 = TopoDS::Edge(edge2->shape);
    gp_Pln           plane(gp_Pnt(planeOx, planeOy, planeOz), gp_Dir(planeNx, planeNy, planeNz));
    ChFi2d_FilletAPI fillet(e1, e2, plane);
    if (!fillet.Perform(radius))
      return result;
    gp_Pnt nearPt(nearX, nearY, nearZ);
    result.solutionCount = fillet.NbResults(nearPt);
    TopoDS_Edge me1, me2;
    TopoDS_Edge filletEdge = fillet.Result(nearPt, me1, me2);
    if (filletEdge.IsNull())
      return result;
    result.filletEdge    = new OCCTShape(filletEdge);
    result.modifiedEdge1 = new OCCTShape(me1);
    result.modifiedEdge2 = new OCCTShape(me2);
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return result;
  }
}

// MARK: - ChamferBuilder: the faces a chamfer measures from

// BRepFilletAPI_MakeChamfer keeps its ChFi3d_ChBuilder in a private field, and ChFi3d_Builder keeps
// the two maps this file reads in protected ones. C++ allows exactly one spelling of such a
// member's name outside its class, the argument of an explicit instantiation ([temp.spec], access
// checking does not apply to it), and the instantiations below use it to take pointers to the
// members. That is standard C++, not a macro over `private`, it reads each object through its own
// member function, and it changes no layout. A rename of a field upstream is a compile error here,
// not a silent miss.
namespace
{
struct OCCTChamferInnerBuilderTag
{
  typedef ChFi3d_ChBuilder BRepFilletAPI_MakeChamfer::* Type;
  friend Type occtChamferMemberOf(OCCTChamferInnerBuilderTag);
};

// The face of each edge of a contour that ChFi3d takes as first, the side it measures Dis1 on.
struct OCCTChamferFirstFaceTag
{
  typedef NCollection_DataMap<TopoDS_Shape, TopoDS_Shape, TopTools_ShapeMapHasher> ChFi3d_Builder::*
                                                                                   Type;
  friend Type occtChamferMemberOf(OCCTChamferFirstFaceTag);
};

// The edge-face map the builder pairs faces from.
struct OCCTChamferEdgeFaceTag
{
  typedef ChFiDS_Map ChFi3d_Builder::* Type;
  friend Type                          occtChamferMemberOf(OCCTChamferEdgeFaceTag);
};

template <class Tag, typename Tag::Type Member>
struct OCCTChamferMemberOpener
{
  friend typename Tag::Type occtChamferMemberOf(Tag) { return Member; }
};

template struct OCCTChamferMemberOpener<OCCTChamferInnerBuilderTag,
                                        &BRepFilletAPI_MakeChamfer::myBuilder>;
template struct OCCTChamferMemberOpener<OCCTChamferFirstFaceTag, &ChFi3d_Builder::myEdgeFirstFace>;
template struct OCCTChamferMemberOpener<OCCTChamferEdgeFaceTag, &ChFi3d_Builder::myEFMap>;

// The side of a contour a face is on. First is the side OCCT measures Dis1, or the distance, on.
enum class OCCTChamferSide
{
  Neither,
  First,
  Second
};
} // namespace

static const ChFi3d_ChBuilder& occtChamferInner(const BRepFilletAPI_MakeChamfer& chamfer)
{
  return chamfer.*occtChamferMemberOf(OCCTChamferInnerBuilderTag());
}

static const ChFiDS_Map& occtChamferEdgeFaces(const BRepFilletAPI_MakeChamfer& chamfer)
{
  const ChFi3d_Builder& anInner = occtChamferInner(chamfer);
  return anInner.*occtChamferMemberOf(OCCTChamferEdgeFaceTag());
}

static const TopoDS_Shape* occtChamferFirstFace(const BRepFilletAPI_MakeChamfer& chamfer,
                                                const TopoDS_Edge&               edge)
{
  const ChFi3d_Builder& anInner = occtChamferInner(chamfer);
  return (anInner.*occtChamferMemberOf(OCCTChamferFirstFaceTag())).Seek(edge);
}

// The side of contour `contour`, which must be in range, that `face` is on. Neither also for a face
// found on both sides.
static OCCTChamferSide occtChamferSideOf(const BRepFilletAPI_MakeChamfer& chamfer,
                                         int                              contour,
                                         const TopoDS_Face&               face)
{
  const ChFiDS_Map& anEdgeFaces = occtChamferEdgeFaces(chamfer);
  bool              onFirst     = false;
  bool              onSecond    = false;
  for (int i = 1; i <= chamfer.NbEdges(contour); ++i)
  {
    const TopoDS_Edge&  anEdge = chamfer.Edge(contour, i);
    const TopoDS_Shape* aFirst = occtChamferFirstFace(chamfer, anEdge);
    if (!aFirst)
      continue;
    for (const TopoDS_Shape& aFace : anEdgeFaces(anEdge))
    {
      if (aFace.IsSame(face))
        (aFace.IsSame(*aFirst) ? onFirst : onSecond) = true;
    }
  }
  if (onFirst == onSecond)
    return OCCTChamferSide::Neither;
  return onFirst ? OCCTChamferSide::First : OCCTChamferSide::Second;
}

// The face of `edge` to give Add or AddDA so that Dis1 lands on the side of `face`, for an edge
// that is in no contour of `chamfer`. Null when there is none.
static TopoDS_Face occtChamferFaceToAdd(const BRepFilletAPI_MakeChamfer& chamfer,
                                        const TopoDS_Shape&              shape,
                                        const TopoDS_Edge&               edge,
                                        const TopoDS_Face&               face)
{
  const ChFiDS_Map& anEdgeFaces = occtChamferEdgeFaces(chamfer);
  if (!anEdgeFaces.Contains(edge))
    return TopoDS_Face();
  for (const TopoDS_Shape& aFace : anEdgeFaces(edge))
  {
    if (aFace.IsSame(face))
      return face;
  }

  // A face beside another edge of the contour. A second maker, never built, walks the contour OCCT
  // would make of this edge and says which side that face is on.
  BRepFilletAPI_MakeChamfer aWalk(shape);
  aWalk.Add(1.0, edge);
  const int aContour = aWalk.Contour(edge);
  if (aContour == 0)
    return TopoDS_Face();
  const OCCTChamferSide aSide  = occtChamferSideOf(aWalk, aContour, face);
  const TopoDS_Shape*   aFirst = occtChamferFirstFace(aWalk, edge);
  if (aSide == OCCTChamferSide::Neither || !aFirst)
    return TopoDS_Face();
  for (const TopoDS_Shape& aFace : anEdgeFaces(edge))
  {
    if (aFace.IsSame(*aFirst) == (aSide == OCCTChamferSide::First))
      return TopoDS::Face(aFace);
  }
  return TopoDS_Face();
}

// The two distances contour `contour` of `chamfer` measures, first and second as OCCT holds them
// (a symmetric one measures the same on both). False for a contour that measures a distance and an
// angle.
static bool occtChamferContourDistances(const BRepFilletAPI_MakeChamfer& chamfer,
                                        int                              contour,
                                        double&                          first,
                                        double&                          second)
{
  if (chamfer.IsTwoDistances(contour))
  {
    chamfer.Dists(contour, first, second);
    return true;
  }
  if (chamfer.IsSymetric(contour))
  {
    chamfer.GetDist(contour, first);
    second = first;
    return true;
  }
  return false;
}

// A symmetric add. OCCT's Add does nothing for an edge that is already in a contour, whatever the
// call asks (#3615), so the call stands only when that contour already measures `dist` on both
// sides.
static OCCTChamferAdd occtChamferPlanSymmetric(const BRepFilletAPI_MakeChamfer& chamfer,
                                               const TopoDS_Edge&               edge,
                                               double                           dist)
{
  const int aContour = chamfer.Contour(edge);
  if (aContour == 0)
    return OCCTChamferAdd::Add;
  double aFirst  = 0.0;
  double aSecond = 0.0;
  if (!occtChamferContourDistances(chamfer, aContour, aFirst, aSecond))
    return OCCTChamferAdd::Refuse;
  return aFirst == dist && aSecond == dist ? OCCTChamferAdd::Present : OCCTChamferAdd::Refuse;
}

OCCTChamferAdd occtChamferPlanTwoDists(const BRepFilletAPI_MakeChamfer& chamfer,
                                       const TopoDS_Shape&              shape,
                                       const TopoDS_Edge&               edge,
                                       const TopoDS_Face&               face,
                                       double                           dist1,
                                       double                           dist2,
                                       TopoDS_Face&                     addFace)
{
  const int aContour = chamfer.Contour(edge);
  if (aContour == 0)
  {
    addFace = occtChamferFaceToAdd(chamfer, shape, edge, face);
    return addFace.IsNull() ? OCCTChamferAdd::Refuse : OCCTChamferAdd::Add;
  }
  // OCCT's Add does nothing for an edge that is already in a contour, so the call stands only when
  // that contour already measures what it asks.
  double aFirst  = 0.0;
  double aSecond = 0.0;
  if (!occtChamferContourDistances(chamfer, aContour, aFirst, aSecond))
    return OCCTChamferAdd::Refuse;
  const OCCTChamferSide aSide = occtChamferSideOf(chamfer, aContour, face);
  if (aSide == OCCTChamferSide::Neither)
    return OCCTChamferAdd::Refuse;
  const bool onFirst = aSide == OCCTChamferSide::First;
  return aFirst == (onFirst ? dist1 : dist2) && aSecond == (onFirst ? dist2 : dist1)
           ? OCCTChamferAdd::Present
           : OCCTChamferAdd::Refuse;
}

OCCTChamferAdd occtChamferPlanDistAngle(const BRepFilletAPI_MakeChamfer& chamfer,
                                        const TopoDS_Shape&              shape,
                                        const TopoDS_Edge&               edge,
                                        const TopoDS_Face&               face,
                                        double                           dist,
                                        double                           angle,
                                        TopoDS_Face&                     addFace)
{
  const int aContour = chamfer.Contour(edge);
  if (aContour == 0)
  {
    addFace = occtChamferFaceToAdd(chamfer, shape, edge, face);
    return addFace.IsNull() ? OCCTChamferAdd::Refuse : OCCTChamferAdd::Add;
  }
  // As occtChamferPlanTwoDists.
  if (!chamfer.IsDistanceAngle(aContour)
      || occtChamferSideOf(chamfer, aContour, face) != OCCTChamferSide::First)
    return OCCTChamferAdd::Refuse;
  double aDist   = 0.0;
  double anAngle = 0.0;
  chamfer.GetDistAngle(aContour, aDist, anAngle);
  return aDist == dist && anAngle == angle ? OCCTChamferAdd::Present : OCCTChamferAdd::Refuse;
}

OCCTChamferBuilderRef OCCTChamferBuilderCreate(OCCTShapeRef shape)
{
  if (!shape)
    return nullptr;
  try
  {
    return new OCCTChamferBuilder(shape->shape);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

void OCCTChamferBuilderRelease(OCCTChamferBuilderRef builder)
{
  delete builder;
}

bool OCCTChamferBuilderAddEdge(OCCTChamferBuilderRef builder, OCCTEdgeRef edge, double dist)
{
  // #3613: see occtValidChamferDistance.
  if (!builder || !edge || !occtValidChamferDistance(dist))
    return false;
  try
  {
    // #3614: OCCT's Add makes no contour for an edge between tangent faces, or one the shape does
    // not hold, and says nothing. Such an add is refused, and not recorded. #3615: and it does
    // nothing for an edge that is already in a contour, which is refused unless it asks for what
    // the contour already measures.
    const OCCTChamferAdd aPlan =
      occtChamferPlanSymmetric(builder->state.config(), edge->edge, dist);
    if (aPlan != OCCTChamferAdd::Add)
      return aPlan == OCCTChamferAdd::Present;
    return builder->state.changeIf([anEdge = edge->edge, dist](auto& aMaker) {
      aMaker.Add(dist, anEdge);
      return aMaker.Contour(anEdge) != 0;
    });
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTChamferBuilderAddEdgeTwoDists(OCCTChamferBuilderRef builder,
                                       OCCTEdgeRef           edge,
                                       OCCTFaceRef           face,
                                       double                d1,
                                       double                d2)
{
  // #3613: see occtValidChamferDistance.
  if (!builder || !edge || !face || !occtValidChamferDistance(d1) || !occtValidChamferDistance(d2))
    return false;
  try
  {
    // #3608: OCCT's Add measures d1 from the face it is given only when that face is one of the
    // edge's two, and says nothing otherwise.
    TopoDS_Face          anAddFace;
    const OCCTChamferAdd aPlan = occtChamferPlanTwoDists(builder->state.config(),
                                                         builder->state.shape(),
                                                         edge->edge,
                                                         face->face,
                                                         d1,
                                                         d2,
                                                         anAddFace);
    if (aPlan != OCCTChamferAdd::Add)
      return aPlan == OCCTChamferAdd::Present;
    // #3614: as OCCTChamferBuilderAddEdge.
    return builder->state.changeIf([anEdge = edge->edge, anAddFace, d1, d2](auto& aMaker) {
      aMaker.Add(d1, d2, anEdge, anAddFace);
      return aMaker.Contour(anEdge) != 0;
    });
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTChamferBuilderAddEdgeDistAngle(OCCTChamferBuilderRef builder,
                                        OCCTEdgeRef           edge,
                                        OCCTFaceRef           face,
                                        double                dist,
                                        double                angle)
{
  // #3613: see occtValidChamferDistance and occtValidChamferAngle.
  if (!builder || !edge || !face || !occtValidChamferDistance(dist)
      || !occtValidChamferAngle(angle))
    return false;
  try
  {
    // #3608: as OCCTChamferBuilderAddEdgeTwoDists.
    TopoDS_Face          anAddFace;
    const OCCTChamferAdd aPlan = occtChamferPlanDistAngle(builder->state.config(),
                                                          builder->state.shape(),
                                                          edge->edge,
                                                          face->face,
                                                          dist,
                                                          angle,
                                                          anAddFace);
    if (aPlan != OCCTChamferAdd::Add)
      return aPlan == OCCTChamferAdd::Present;
    // #3614: as OCCTChamferBuilderAddEdge.
    return builder->state.changeIf([anEdge = edge->edge, anAddFace, dist, angle](auto& aMaker) {
      aMaker.AddDA(dist, angle, anEdge, anAddFace);
      return aMaker.Contour(anEdge) != 0;
    });
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

OCCTShapeRef OCCTChamferBuilderBuild(OCCTChamferBuilderRef builder)
{
  if (!builder)
    return nullptr;
  try
  {
    // #3588: a maker that has never run, so a second build answers what a first one would.
    auto& aMaker = builder->state.build();
    aMaker.Build();
    if (!aMaker.IsDone())
      return nullptr;
    if (!occtBlendResultIsValid(aMaker.Shape())) // #3200
      return nullptr;
    return new OCCTShape(aMaker.Shape());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

int32_t OCCTChamferBuilderNbContours(OCCTChamferBuilderRef builder)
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

bool OCCTChamferBuilderIsDistAngle(OCCTChamferBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return false;
  try
  {
    // #3523: IsDistanceAngle(IC) reads Value(IC) with no test of either end (see
    // occtBlendContourInRange). false is this function's refusal.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
      return false;
    return builder->state.config().IsDistanceAngle(contourIndex);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

int32_t OCCTChamferBuilderNbEdges(OCCTChamferBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return 0;
  try
  {
    // #3523: NbEdges(I) walks the stripe list with no range test; the header documents 0 for an
    // index outside the table of contours, and that is the refusal.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
      return 0;
    return builder->state.config().NbEdges(contourIndex);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

void OCCTChamferBuilderGetDist(OCCTChamferBuilderRef builder, int32_t contourIndex, double* dist)
{
  if (!builder || !dist)
    return;
  try
  {
    // #3523: GetDist(IC) reads Value(IC) unchecked. -1 is the sentinel the catch below, and the
    // header for Dists, give for an index outside the table of contours.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
    {
      *dist = -1.0;
      return;
    }
    builder->state.config().GetDist(contourIndex, *dist);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    *dist = -1.0;
  }
}

void OCCTChamferBuilderGetDists(OCCTChamferBuilderRef builder,
                                int32_t               contourIndex,
                                double*               d1,
                                double*               d2)
{
  if (!builder || !d1 || !d2)
    return;
  try
  {
    // #3523: as GetDist.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
    {
      *d1 = -1.0;
      *d2 = -1.0;
      return;
    }
    builder->state.config().Dists(contourIndex, *d1, *d2);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    *d1 = -1.0;
    *d2 = -1.0;
  }
}

void OCCTChamferBuilderGetDistAngle(OCCTChamferBuilderRef builder,
                                    int32_t               contourIndex,
                                    double*               dist,
                                    double*               angle)
{
  if (!builder || !dist || !angle)
    return;
  try
  {
    // #3523: as GetDist.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
    {
      *dist  = -1.0;
      *angle = -1.0;
      return;
    }
    builder->state.config().GetDistAngle(contourIndex, *dist, *angle);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    *dist  = -1.0;
    *angle = -1.0;
  }
}

bool OCCTChamferBuilderSetDist(OCCTChamferBuilderRef builder,
                               double                dist,
                               int32_t               contourIndex,
                               OCCTFaceRef           face)
{
  // #3613: see occtValidChamferDistance.
  if (!builder || !face || !occtValidChamferDistance(dist))
    return false;
  try
  {
    // #3523: SetDist tests only IC <= NbElements(), so 0 and the negatives rewrote contour 1 (or
    // faulted with none), and an IC past the end reported success for a write that never happened.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
      return false;
    builder->state.change([aFace = face->face, dist, contourIndex](auto& aMaker) {
      aMaker.SetDist(dist, contourIndex, aFace);
    });
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTChamferBuilderSetDists(OCCTChamferBuilderRef builder,
                                double                d1,
                                double                d2,
                                int32_t               contourIndex,
                                OCCTFaceRef           face)
{
  // #3613: see occtValidChamferDistance.
  if (!builder || !face || !occtValidChamferDistance(d1) || !occtValidChamferDistance(d2))
    return false;
  try
  {
    // #3523: as SetDist.
    const BRepFilletAPI_MakeChamfer& aConfig = builder->state.config();
    if (!occtBlendContourInRange(aConfig, contourIndex))
      return false;
    // #3608: SetDists takes its bearings from the first face of the contour's first edge in the
    // edge-face map, not from the side the contour holds as first (ChFi3d_ChBuilder.cxx), so after
    // an add that named the other face it exchanged the distances. Given that first face it
    // exchanges nothing, so it is given the distances in the contour's own order.
    const OCCTChamferSide aSide = occtChamferSideOf(aConfig, contourIndex, face->face);
    if (aSide == OCCTChamferSide::Neither)
      return false;
    const TopoDS_Face anAnchor =
      TopoDS::Face(occtChamferEdgeFaces(aConfig)(aConfig.Edge(contourIndex, 1)).First());
    const double aFirst  = aSide == OCCTChamferSide::First ? d1 : d2;
    const double aSecond = aSide == OCCTChamferSide::First ? d2 : d1;
    builder->state.change([anAnchor, aFirst, aSecond, contourIndex](auto& aMaker) {
      aMaker.SetDists(aFirst, aSecond, contourIndex, anAnchor);
    });
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTChamferBuilderSetDistAngle(OCCTChamferBuilderRef builder,
                                    double                dist,
                                    double                angle,
                                    int32_t               contourIndex,
                                    OCCTFaceRef           face)
{
  // #3613: see occtValidChamferDistance and occtValidChamferAngle.
  if (!builder || !face || !occtValidChamferDistance(dist) || !occtValidChamferAngle(angle))
    return false;
  try
  {
    // #3523: as SetDist.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
      return false;
    // #3608: OCCT's SetDistAngle checks that the face is on the contour and then applies neither it
    // nor its side (ChFi3d_ChBuilder.cxx): the distance stays on the side the contour holds as
    // first. So a face on the other side is refused rather than measured from the wrong one.
    if (occtChamferSideOf(builder->state.config(), contourIndex, face->face)
        != OCCTChamferSide::First)
      return false;
    builder->state.change([aFace = face->face, dist, angle, contourIndex](auto& aMaker) {
      aMaker.SetDistAngle(dist, angle, contourIndex, aFace);
    });
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

double OCCTChamferBuilderLength(OCCTChamferBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return -1.0;
  try
  {
    // #3523: -1 is the value the header documents for an index outside the table of contours; 0
    // and the negatives used to answer contour 1's length, and any index faulted with no contour.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
      return -1.0;
    return builder->state.config().Length(contourIndex);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1.0;
  }
}

bool OCCTChamferBuilderRemoveEdge(OCCTChamferBuilderRef builder, OCCTEdgeRef edge)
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

void OCCTChamferBuilderReset(OCCTChamferBuilderRef builder)
{
  if (!builder)
    return;
  try
  {
    builder->state.reset();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

bool OCCTChamferBuilderClosed(OCCTChamferBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return false;
  try
  {
    // #3523: false, as the header documents for an index outside the table of contours.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
      return false;
    return builder->state.config().Closed(contourIndex);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTChamferBuilderClosedAndTangent(OCCTChamferBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return false;
  try
  {
    // #3523: as Closed.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
      return false;
    return builder->state.config().ClosedAndTangent(contourIndex);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTChamferBuilderIsSymmetric(OCCTChamferBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return false;
  try
  {
    // #3523: as IsDistanceAngle.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
      return false;
    return builder->state.config().IsSymetric(contourIndex);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTChamferBuilderIsTwoDists(OCCTChamferBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return false;
  try
  {
    // #3523: as IsDistanceAngle.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
      return false;
    return builder->state.config().IsTwoDistances(contourIndex);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

OCCTShapeRef OCCTChamferBuilderEdge(OCCTChamferBuilderRef builder,
                                    int32_t               contourIndex,
                                    int32_t               edgeIndex)
{
  if (!builder)
    return nullptr;
  try
  {
    // #3523: Edge(I, J) checks neither index. I walks the stripe list unchecked, and J indexes the
    // spine's edge sequence unchecked: 0 faults, and past the end it answers a stale node. The
    // header documents a null shape for either index outside its table.
    if (!occtBlendEdgeInContourInRange(builder->state.config(), contourIndex, edgeIndex))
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

OCCTShapeRef OCCTChamferBuilderFirstVertex(OCCTChamferBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return nullptr;
  try
  {
    // #3523: nullptr, as the header documents for an index outside the table of contours.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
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

OCCTShapeRef OCCTChamferBuilderLastVertex(OCCTChamferBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return nullptr;
  try
  {
    // #3523: as FirstVertex.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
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

int32_t OCCTChamferBuilderContour(OCCTChamferBuilderRef builder, OCCTEdgeRef edge)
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

double OCCTChamferBuilderAbscissa(OCCTChamferBuilderRef builder,
                                  int32_t               contourIndex,
                                  OCCTShapeRef          vertex)
{
  if (!builder || !vertex)
    return -1.0;
  try
  {
    // #3523: -1, as the header documents for an index outside the table of contours.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
      return -1.0;
    return builder->state.config().Abscissa(contourIndex, TopoDS::Vertex(vertex->shape));
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1.0;
  }
}

double OCCTChamferBuilderRelativeAbscissa(OCCTChamferBuilderRef builder,
                                          int32_t               contourIndex,
                                          OCCTShapeRef          vertex)
{
  if (!builder || !vertex)
    return -1.0;
  try
  {
    // #3523: as Abscissa.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
      return -1.0;
    return builder->state.config().RelativeAbscissa(contourIndex, TopoDS::Vertex(vertex->shape));
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1.0;
  }
}

int32_t OCCTChamferBuilderGenerated(OCCTChamferBuilderRef builder,
                                    OCCTShapeRef          shape,
                                    OCCTShapeRef**        outShapes)
{
  return occtChamferBuilderHistoryQuery(builder,
                                        shape,
                                        outShapes,
                                        &BRepFilletAPI_MakeChamfer::Generated);
}

int32_t OCCTChamferBuilderModified(OCCTChamferBuilderRef builder,
                                   OCCTShapeRef          shape,
                                   OCCTShapeRef**        outShapes)
{
  return occtChamferBuilderHistoryQuery(builder,
                                        shape,
                                        outShapes,
                                        &BRepFilletAPI_MakeChamfer::Modified);
}

bool OCCTChamferBuilderIsDeleted(OCCTChamferBuilderRef builder, OCCTShapeRef shape)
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

void OCCTChamferBuilderSetMode(OCCTChamferBuilderRef builder, int32_t mode)
{
  if (!builder)
    return;
  try
  {
    ChFiDS_ChamfMode chamfMode;
    switch (mode)
    {
      case 1:
        chamfMode = ChFiDS_ConstThroatChamfer;
        break;
      case 2:
        chamfMode = ChFiDS_ConstThroatWithPenetrationChamfer;
        break;
      default:
        chamfMode = ChFiDS_ClassicChamfer;
        break;
    }
    builder->state.change([chamfMode](auto& aMaker) { aMaker.SetMode(chamfMode); });
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

bool OCCTChamferBuilderSimulate(OCCTChamferBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return false;
  try
  {
    // An index outside the table of contours runs nothing, so it does not count as a run.
    auto& aMaker = occtBlendContourInRange(builder->state.config(), contourIndex)
                     ? builder->state.simulate(contourIndex)
                     : builder->state.config();
    aMaker.Simulate(contourIndex);
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

// === #3522: NbSurf needs OCCT's own stripe test, and it sits behind a private member ===
//
// ChFi3d_ChBuilder::NbSurf(IC) is `stripe->SetOfSurfData()->Length()` with no null test, and a
// stripe's sequence is null until Build or Simulate reaches the stripe and null again after
// Reset(), so NbSurf faults the process on a contour never run, after reset(), and on a contour a
// Simulate of another contour never reached (Scripts/repro/3522/, the chamfer half of
// Scripts/repro/3519/). ChFi3d_Builder::NbComputedSurfaces(IC) reads the same length behind
// `if (hd.IsNull()) return 0;` (ChFi3d_Builder_1.cxx:460-465), which is the null test OCCT ships,
// and BRepFilletAPI_MakeFillet exposes it, which is how the fillet side was guarded (#3519).
// BRepFilletAPI_MakeChamfer has no such member and keeps its ChFi3d_ChBuilder in a private field,
// which occtChamferInner reaches (see the accessors above OCCTChamferBuilderCreate).
//
// The state cannot be tracked from outside instead: whether a stripe holds a sequence depends on
// Build, Simulate, Reset, Add and Remove together, and Remove renumbers contours. So the bridge
// asks OCCT.

// Equals NbSurf(IC) in every state where NbSurf answers for a contour (1..NbContours()), and 0
// where it would fault. Also 0 for an IC with no stripe and for a corner stripe (one with no spine,
// past NbContours()), which NbSurf(IC) reads as a contour.
static int32_t occtChamferComputedSurfaces(const BRepFilletAPI_MakeChamfer& chamfer,
                                           int32_t                          contourIndex)
{
  return occtChamferInner(chamfer).NbComputedSurfaces(contourIndex);
}

int32_t OCCTChamferBuilderNbSurf(OCCTChamferBuilderRef builder, int32_t contourIndex)
{
  if (!builder)
    return 0;
  try
  {
    // #3522: 0 is this function's answer for a contour with no simulation, as after a declined
    // build or simulation (the sequence is then set and empty). NbSurf is read only for a contour
    // that holds surface data, so a completed build keeps the count it always answered. The
    // predicate is also 0 for an index with no stripe and for a corner stripe, which has no spine
    // and sits past NbContours() where NbSurf(IC) would read it as a contour.
    if (!occtBlendContourInRange(builder->state.config(), contourIndex))
      return 0;
    const auto aRun = builder->state.lastRun(contourIndex);
    if (occtChamferComputedSurfaces(aRun.maker, aRun.contour) <= 0)
      return 0;
    return aRun.maker.NbSurf(aRun.contour);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}
