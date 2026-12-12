//
//  OCCTBridge_Modeling_Transform.mm
//  OCCTSwift
//
//  Split from OCCTBridge_Modeling.mm (#396/#819): BRepBuilderAPI_{Transform,GTransform},
//  BRepTools_*Modification. Public C surface unchanged; imports the same OCCTBridge_Modeling.h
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
#include <gp.hxx>
#include <gp_XYZ.hxx>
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
#include <cmath>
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

static void _storeTrsf(const gp_Trsf& t, double* matrix)
{
  for (int r = 1; r <= 3; r++)
    for (int c = 1; c <= 4; c++)
      matrix[(r - 1) * 4 + (c - 1)] = t.Value(r, c);
}

static void _storeTrsf2d(const gp_Trsf2d& t, double* matrix)
{
  for (int r = 1; r <= 2; r++)
    for (int c = 1; c <= 3; c++)
      matrix[(r - 1) * 3 + (c - 1)] = t.Value(r, c);
}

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

struct OCCTFilletBuilder
{
  OCCTBlendMaker<BRepFilletAPI_MakeFillet> fillet;

  OCCTFilletBuilder(const TopoDS_Shape& s)
      : fillet(s)
  {
  }
};

struct OCCTChamferBuilder
{
  OCCTBlendMaker<BRepFilletAPI_MakeChamfer> chamfer;

  OCCTChamferBuilder(const TopoDS_Shape& s)
      : chamfer(s)
  {
  }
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

OCCTShapeRef OCCTShapeNonUniformScale(OCCTShapeRef shape, double sx, double sy, double sz)
{
  if (!shape)
    return nullptr;
  try
  {
    gp_GTrsf gtrsf;
    gtrsf.SetVectorialPart(gp_Mat(sx, 0, 0, 0, sy, 0, 0, 0, sz));
    BRepBuilderAPI_GTransform builder(shape->shape, gtrsf, true);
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

OCCTShapeRef OCCTShapeLinearPattern(OCCTShapeRef shape,
                                    double       dirX,
                                    double       dirY,
                                    double       dirZ,
                                    double       spacing,
                                    int32_t      count)
{
  if (!shape || count < 1)
    return nullptr;

  try
  {
    BRep_Builder    builder;
    TopoDS_Compound compound;
    builder.MakeCompound(compound);

    gp_Vec direction(dirX, dirY, dirZ);
    direction.Normalize();

    for (int32_t i = 0; i < count; i++)
    {
      gp_Trsf transform;
      transform.SetTranslation(direction * (spacing * i));

      BRepBuilderAPI_Transform xform(shape->shape, transform, true);
      if (xform.IsDone())
      {
        builder.Add(compound, xform.Shape());
      }
    }

    return new OCCTShape(compound);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTShapeCircularPattern(OCCTShapeRef shape,
                                      double       axisX,
                                      double       axisY,
                                      double       axisZ,
                                      double       axisDirX,
                                      double       axisDirY,
                                      double       axisDirZ,
                                      int32_t      count,
                                      double       angle)
{
  if (!shape || count < 1)
    return nullptr;

  try
  {
    BRep_Builder    builder;
    TopoDS_Compound compound;
    builder.MakeCompound(compound);

    gp_Pnt axisPoint(axisX, axisY, axisZ);
    gp_Dir axisDir(axisDirX, axisDirY, axisDirZ);
    gp_Ax1 axis(axisPoint, axisDir);

    // `angle` is the total span, the last copy sits at `angle` (#3356); 0 is a full circle.
    const double stepAngle = occtCircularPatternStep(angle, count);

    for (int32_t i = 0; i < count; i++)
    {
      gp_Trsf transform;
      transform.SetRotation(axis, stepAngle * i);

      BRepBuilderAPI_Transform xform(shape->shape, transform, true);
      if (xform.IsDone())
      {
        builder.Add(compound, xform.Shape());
      }
    }

    return new OCCTShape(compound);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTWireRef OCCTWireOffset3D(OCCTWireRef wire,
                             double      distance,
                             double      dirX,
                             double      dirY,
                             double      dirZ)
{
  if (!wire)
    return nullptr;

  try
  {
    // Create translation vector
    gp_Vec offset(dirX, dirY, dirZ);
    if (offset.Magnitude() > 1e-10)
    {
      offset.Normalize();
    }
    offset.Multiply(distance);

    // Create transformation
    gp_Trsf transform;
    transform.SetTranslation(offset);

    // Apply transformation
    BRepBuilderAPI_Transform transformer(wire->wire, transform, Standard_True);
    if (!transformer.IsDone())
      return nullptr;

    TopoDS_Shape result = transformer.Shape();
    if (result.ShapeType() != TopAbs_WIRE)
      return nullptr;

    return new OCCTWire(TopoDS::Wire(result));
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef _Nullable OCCTShapeMirrorAboutPoint(OCCTShapeRef shape,
                                                 double       px,
                                                 double       py,
                                                 double       pz)
{
  if (!shape)
    return nullptr;
  try
  {
    GC_MakeMirror mm(gp_Pnt(px, py, pz));
    gp_Trsf       trsf  = mm.Value()->Trsf();
    TopoDS_Shape  moved = occtTransformShape(shape->shape, trsf);
    if (moved.IsNull())
      return nullptr;
    auto* result  = new OCCTShape();
    result->shape = moved;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef _Nullable OCCTShapeMirrorAboutAxis(OCCTShapeRef shape,
                                                double       ox,
                                                double       oy,
                                                double       oz,
                                                double       dx,
                                                double       dy,
                                                double       dz)
{
  if (!shape)
    return nullptr;
  try
  {
    GC_MakeMirror mm(gp_Ax1(gp_Pnt(ox, oy, oz), gp_Dir(dx, dy, dz)));
    gp_Trsf       trsf  = mm.Value()->Trsf();
    TopoDS_Shape  moved = occtTransformShape(shape->shape, trsf);
    if (moved.IsNull())
      return nullptr;
    auto* result  = new OCCTShape();
    result->shape = moved;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef _Nullable OCCTShapeScaleAboutPoint(OCCTShapeRef shape,
                                                double       px,
                                                double       py,
                                                double       pz,
                                                double       factor)
{
  if (!shape)
    return nullptr;
  // #2860 finding 7: gp_Trsf::SetScale's Standard_ConstructionError_Raise_if is out-of-line
  // (gp_Trsf.cxx:164) and so absent from the kernel we ship, and GC_MakeScale has no status
  // accessor at all, so there is nothing to test after the call. Measured with factor 0:
  // BRepBuilderAPI_Transform::IsDone() is true, the Shape is not null, and
  // BRepGProp::VolumeProperties of it is 0, a collapsed solid handed back as a valid Shape;
  // gp_Trsf::Invert() of the same transform reports ScaleFactor = inf. Guard the value, per rule 1
  // of okf/policies/occt-validation-is-compiled-out.md. gp::Resolution() is the threshold
  // gp_Trsf::SetScale itself uses, so this refuses exactly what it would have refused, and 1e-15 is
  // still accepted.
  if (std::abs(factor) < gp::Resolution())
    return nullptr;
  try
  {
    GC_MakeScale ms(gp_Pnt(px, py, pz), factor);
    gp_Trsf      trsf  = ms.Value()->Trsf();
    TopoDS_Shape moved = occtTransformShape(shape->shape, trsf);
    if (moved.IsNull())
      return nullptr;
    auto* result  = new OCCTShape();
    result->shape = moved;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef _Nullable OCCTShapeTranslateByPoints(OCCTShapeRef shape,
                                                  double       p1x,
                                                  double       p1y,
                                                  double       p1z,
                                                  double       p2x,
                                                  double       p2y,
                                                  double       p2z)
{
  if (!shape)
    return nullptr;
  try
  {
    GC_MakeTranslation mt(gp_Pnt(p1x, p1y, p1z), gp_Pnt(p2x, p2y, p2z));
    gp_Trsf            trsf  = mt.Value()->Trsf();
    TopoDS_Shape       moved = occtTransformShape(shape->shape, trsf);
    if (moved.IsNull())
      return nullptr;
    auto* result  = new OCCTShape();
    result->shape = moved;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef _Nullable OCCTShapeTrsfModification(OCCTShapeRef _Nonnull shapeRef,
                                                 double a11,
                                                 double a12,
                                                 double a13,
                                                 double a14,
                                                 double a21,
                                                 double a22,
                                                 double a23,
                                                 double a24,
                                                 double a31,
                                                 double a32,
                                                 double a33,
                                                 double a34)
{
  // #2860 finding 6: gp_Trsf::SetValues rejects a null determinant with a
  // Standard_ConstructionError_Raise_if at gp_Trsf.cxx:366, out-of-line and therefore absent from
  // the kernel we ship; with it gone it reaches M.Divide(s) with s == 0, whose own inline check is
  // expanded inside that same .cxx and so is gone too. Measured on an all-zero 3x3 and on a rank-2
  // one: SetValues returns normally with ScaleFactor = -0 and Value(1,1) = Value(2,2) = nan, and
  // the nan transform is then handed to BRepTools_TrsfModification. This is the kernel's own test,
  // on the kernel's own quantity: gp_Mat(col1, col2, col3).Determinant() against gp::Resolution(),
  // which measures 0 for both singular cases above and 1e-15 for a legitimate 1e-5 uniform scale,
  // so it refuses what SetValues would have refused and nothing else.
  {
    const gp_Mat matrix(gp_XYZ(a11, a21, a31), gp_XYZ(a12, a22, a32), gp_XYZ(a13, a23, a33));
    if (std::abs(matrix.Determinant()) < gp::Resolution())
      return nullptr;
  }
  try
  {
    auto&   shape = reinterpret_cast<OCCTShape*>(shapeRef)->shape;
    gp_Trsf trsf;
    trsf.SetValues(a11, a12, a13, a14, a21, a22, a23, a24, a31, a32, a33, a34);
    Handle(BRepTools_TrsfModification) mod = new BRepTools_TrsfModification(trsf);
    BRepTools_Modifier                 modifier(shape, mod);
    if (!modifier.IsDone())
      return nullptr;
    TopoDS_Shape result = modifier.ModifiedShape(shape);
    if (result.IsNull())
      return nullptr;
    return reinterpret_cast<OCCTShapeRef>(new OCCTShape{result});
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef _Nullable OCCTShapeGTrsfModification(OCCTShapeRef _Nonnull shapeRef,
                                                  double a11,
                                                  double a12,
                                                  double a13,
                                                  double a14,
                                                  double a21,
                                                  double a22,
                                                  double a23,
                                                  double a24,
                                                  double a31,
                                                  double a32,
                                                  double a33,
                                                  double a34)
{
  try
  {
    auto&    shape = reinterpret_cast<OCCTShape*>(shapeRef)->shape;
    gp_GTrsf gtrsf;
    gtrsf.SetValue(1, 1, a11);
    gtrsf.SetValue(1, 2, a12);
    gtrsf.SetValue(1, 3, a13);
    gtrsf.SetValue(1, 4, a14);
    gtrsf.SetValue(2, 1, a21);
    gtrsf.SetValue(2, 2, a22);
    gtrsf.SetValue(2, 3, a23);
    gtrsf.SetValue(2, 4, a24);
    gtrsf.SetValue(3, 1, a31);
    gtrsf.SetValue(3, 2, a32);
    gtrsf.SetValue(3, 3, a33);
    gtrsf.SetValue(3, 4, a34);
    Handle(BRepTools_GTrsfModification) mod = new BRepTools_GTrsfModification(gtrsf);
    BRepTools_Modifier                  modifier(shape, mod);
    if (!modifier.IsDone())
      return nullptr;
    TopoDS_Shape result = modifier.ModifiedShape(shape);
    if (result.IsNull())
      return nullptr;
    return reinterpret_cast<OCCTShapeRef>(new OCCTShape{result});
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef _Nullable OCCTShapeCopyModification(OCCTShapeRef _Nonnull shapeRef,
                                                 bool copyGeometry,
                                                 bool copyMesh)
{
  try
  {
    auto&                              shape = reinterpret_cast<OCCTShape*>(shapeRef)->shape;
    Handle(BRepTools_CopyModification) mod = new BRepTools_CopyModification(copyGeometry, copyMesh);
    BRepTools_Modifier                 modifier(shape, mod);
    if (!modifier.IsDone())
      return nullptr;
    TopoDS_Shape result = modifier.ModifiedShape(shape);
    if (result.IsNull())
      return nullptr;
    return reinterpret_cast<OCCTShapeRef>(new OCCTShape{result});
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

void OCCTMakeMirrorPoint(double px, double py, double pz, double* matrix)
{
  gce_MakeMirror mm(gp_Pnt(px, py, pz));
  _storeTrsf(mm.Value(), matrix);
}

void OCCTMakeMirrorAxis(double  px,
                        double  py,
                        double  pz,
                        double  dx,
                        double  dy,
                        double  dz,
                        double* matrix)
{
  try
  {
    gce_MakeMirror mm(gp_Ax1(gp_Pnt(px, py, pz), gp_Dir(dx, dy, dz)));
    _storeTrsf(mm.Value(), matrix);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTMakeMirrorPlane(double  px,
                         double  py,
                         double  pz,
                         double  nx,
                         double  ny,
                         double  nz,
                         double* matrix)
{
  try
  {
    gce_MakeMirror mm(gp_Pln(gp_Pnt(px, py, pz), gp_Dir(nx, ny, nz)));
    _storeTrsf(mm.Value(), matrix);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTMakeRotation(double  px,
                      double  py,
                      double  pz,
                      double  dx,
                      double  dy,
                      double  dz,
                      double  angle,
                      double* matrix)
{
  try
  {
    gce_MakeRotation mr(gp_Ax1(gp_Pnt(px, py, pz), gp_Dir(dx, dy, dz)), angle);
    _storeTrsf(mr.Value(), matrix);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTMakeScaleTransform(double px, double py, double pz, double factor, double* matrix)
{
  gce_MakeScale ms(gp_Pnt(px, py, pz), factor);
  _storeTrsf(ms.Value(), matrix);
}

void OCCTMakeTranslationVec(double vx, double vy, double vz, double* matrix)
{
  gce_MakeTranslation mt(gp_Vec(vx, vy, vz));
  _storeTrsf(mt.Value(), matrix);
}

void OCCTMakeTranslationPoints(double  x1,
                               double  y1,
                               double  z1,
                               double  x2,
                               double  y2,
                               double  z2,
                               double* matrix)
{
  gce_MakeTranslation mt(gp_Pnt(x1, y1, z1), gp_Pnt(x2, y2, z2));
  _storeTrsf(mt.Value(), matrix);
}

void OCCTMakeMirror2dPoint(double px, double py, double* matrix)
{
  gce_MakeMirror2d mm(gp_Pnt2d(px, py));
  _storeTrsf2d(mm.Value(), matrix);
}

void OCCTMakeMirror2dAxis(double px, double py, double dx, double dy, double* matrix)
{
  try
  {
    gce_MakeMirror2d mm(gp_Ax2d(gp_Pnt2d(px, py), gp_Dir2d(dx, dy)));
    _storeTrsf2d(mm.Value(), matrix);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTMakeRotation2d(double px, double py, double angle, double* matrix)
{
  gce_MakeRotation2d mr(gp_Pnt2d(px, py), angle);
  _storeTrsf2d(mr.Value(), matrix);
}

void OCCTMakeScale2d(double px, double py, double factor, double* matrix)
{
  gce_MakeScale2d ms(gp_Pnt2d(px, py), factor);
  _storeTrsf2d(ms.Value(), matrix);
}

void OCCTMakeTranslation2dVec(double vx, double vy, double* matrix)
{
  gce_MakeTranslation2d mt(gp_Vec2d(vx, vy));
  _storeTrsf2d(mt.Value(), matrix);
}

void OCCTMakeTranslation2dPoints(double x1, double y1, double x2, double y2, double* matrix)
{
  gce_MakeTranslation2d mt(gp_Pnt2d(x1, y1), gp_Pnt2d(x2, y2));
  _storeTrsf2d(mt.Value(), matrix);
}

OCCTShapeRef OCCTShapeTransformed(OCCTShapeRef shape, const double* matrix12)
{
  if (!shape || !matrix12)
    return nullptr;
  occtEnsureSignals();
  try
  {
    OCC_CATCH_SIGNALS
    // #1009: GROUPED layout, nine rotation values then three translations. OCCTShapeGTransformed
    // below reads the same twelve doubles INTERLEAVED, which is why the reader carries its layout
    // in its name; see OCCTBridge_Internal.h.
    BRepBuilderAPI_Transform xform(shape->shape,
                                   occtTrsfFromMatrix12Grouped(matrix12),
                                   Standard_True);
    if (xform.IsDone())
    {
      return new OCCTShape{xform.Shape()};
    }
    return nullptr;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTShapeGTransformed(OCCTShapeRef shape, const double* matrix12)
{
  if (!shape || !matrix12)
    return nullptr;
  try
  {
    gp_GTrsf gtrsf;
    gtrsf.SetValue(1, 1, matrix12[0]);
    gtrsf.SetValue(1, 2, matrix12[1]);
    gtrsf.SetValue(1, 3, matrix12[2]);
    gtrsf.SetValue(1, 4, matrix12[3]);
    gtrsf.SetValue(2, 1, matrix12[4]);
    gtrsf.SetValue(2, 2, matrix12[5]);
    gtrsf.SetValue(2, 3, matrix12[6]);
    gtrsf.SetValue(2, 4, matrix12[7]);
    gtrsf.SetValue(3, 1, matrix12[8]);
    gtrsf.SetValue(3, 2, matrix12[9]);
    gtrsf.SetValue(3, 3, matrix12[10]);
    gtrsf.SetValue(3, 4, matrix12[11]);
    BRepBuilderAPI_GTransform xform(shape->shape, gtrsf, Standard_True);
    if (xform.IsDone())
    {
      return new OCCTShape{xform.Shape()};
    }
    return nullptr;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTShapeTranslate(OCCTShapeRef shape, double dx, double dy, double dz)
{
  if (!shape)
    return nullptr;
  try
  {
    gp_Trsf transform;
    transform.SetTranslation(gp_Vec(dx, dy, dz));
    TopoDS_Shape moved = occtTransformShape(shape->shape, transform);
    if (moved.IsNull())
      return nullptr;
    return new OCCTShape(moved);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTShapeRotate(OCCTShapeRef shape,
                             double       axisX,
                             double       axisY,
                             double       axisZ,
                             double       angle)
{
  if (!shape)
    return nullptr;
  try
  {
    gp_Ax1  axis(gp_Pnt(0, 0, 0), gp_Dir(axisX, axisY, axisZ));
    gp_Trsf transform;
    transform.SetRotation(axis, angle);
    TopoDS_Shape moved = occtTransformShape(shape->shape, transform);
    if (moved.IsNull())
      return nullptr;
    return new OCCTShape(moved);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTShapeScale(OCCTShapeRef shape, double factor)
{
  if (!shape)
    return nullptr;
  try
  {
    gp_Trsf transform;
    transform.SetScale(gp_Pnt(0, 0, 0), factor);
    TopoDS_Shape moved = occtTransformShape(shape->shape, transform);
    if (moved.IsNull())
      return nullptr;
    return new OCCTShape(moved);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

OCCTShapeRef OCCTShapeMirror(OCCTShapeRef shape,
                             double       originX,
                             double       originY,
                             double       originZ,
                             double       normalX,
                             double       normalY,
                             double       normalZ)
{
  if (!shape)
    return nullptr;
  try
  {
    gp_Ax2  mirrorPlane(gp_Pnt(originX, originY, originZ), gp_Dir(normalX, normalY, normalZ));
    gp_Trsf transform;
    transform.SetMirror(mirrorPlane);
    TopoDS_Shape moved = occtTransformShape(shape->shape, transform);
    if (moved.IsNull())
      return nullptr;
    return new OCCTShape(moved);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}
