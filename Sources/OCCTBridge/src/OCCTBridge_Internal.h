//
//  OCCTBridge_Internal.h
//  OCCTSwift
//
//  Private (src-only) header for the OCCTBridge target. Holds the foundation
//  struct definitions and helper declarations that any per-area .mm file in
//  the bridge needs.
//
//  This header is NOT public: it's never imported from Swift. It exists so
//  that splitting OCCTBridge.mm into multiple translation units (issue #99)
//  doesn't require duplicating struct definitions in every file.
//
//  Per-area .mm conventions:
//    #import "../include/OCCTBridge.h"     // public C surface
//    #import "OCCTBridge_Internal.h"        // shared structs + helpers
//    #include <... area-specific OCCT headers ...>
//

#ifndef OCCTBridge_Internal_h
#define OCCTBridge_Internal_h

// The std threading stand-ins, on WASI only, and FIRST because the declarations below name
// std::mutex and std::recursive_mutex and the pinned Swift SDK's libc++ is built with
// _LIBCPP_HAS_THREADS 0, which removes them. #2174 measured that this is a requirement on anything
// that merely INCLUDES OCCT, not only on OCCT's own compile: Message_ProgressIndicator.hxx,
// NCollection_IncAllocator.hxx and Poly_Triangulation.hxx name std::mutex or std::shared_mutex in
// PUBLIC headers, so a bridge translation unit fails on those before it reaches its own mutexes.
//
// A guarded #include rather than the `-include` Scripts/build-occt-wasm.sh uses for OCCT's own
// sources, because a flag would have to come from the consumer's toolset and a consumer who
// forgets it gets six errors naming std::mutex, while a consumer who forgets nothing cannot forget
// this. Both mechanisms were measured to work in Scripts/repro/2048/run.sh, cases 4 and 8. The
// header search path that finds it is `Scripts/wasm-shims`, already in Package.swift's WASI
// OCCTBridge target, and the shim compiles to nothing against a libc++ that has threads.
#if defined(__wasi__)
  #include "wasi-std-threading.hpp"
#endif

// Which kernel defects the OCCT this bridge links against holds a fix for (#3543). Each kernel
// asset ships its own OCCTKernelFixes.h, generated from Scripts/kernel-fixes.tsv by the build, so a
// guard written for a missing fix can name its ledger row and compile out where the fix is present:
//
//     // kernel-defect: F0080
//     #if !OCCTSWIFT_KERNEL_HAS_F0080
//     ...the guard...
//     #endif
//
// A kernel built before the ledger has no such header. Every OCCTSWIFT_KERNEL_HAS_Fxxxx then reads
// as 0, so every guard compiles in, which is the safe direction. The policy and the gate that fails
// a guard that can never run are okf/policies/kernel-fix-ledger.md and
// Scripts/check-kernel-fixes.py.
#if __has_include(<OCCTKernelFixes.h>)
  #include <OCCTKernelFixes.h>
#else
  #define OCCTSWIFT_KERNEL_FLAVOUR "unlabelled"
  #define OCCTSWIFT_KERNEL_OCCT_VERSION "unknown"
  #define OCCTSWIFT_KERNEL_FIX_LIST(X)
#endif

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cstring>
#include <functional>
#include <memory>
#include <mutex>
#include <new>
#include <string>
#include <vector>

// === Foundation OCCT headers ===
//
// The minimum set required for the foundation struct definitions below.
// Per-area .mm files can include additional OCCT headers as needed; this
// header is intentionally not the kitchen sink.

#include <Standard.hxx>
#include <NCollection_Array1.hxx>
#include <TopoDS_Shape.hxx>
#include <TopoDS_Wire.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Shell.hxx>
#include <Geom_Curve.hxx>
#include <Geom2d_Curve.hxx>
#include <Geom_Surface.hxx>
#include <GeomAbs_Shape.hxx>
#include <BRep_Tool.hxx>
#include <BRep_TEdge.hxx>               // #2750: the BRepCheck_Edge::InContext precondition
#include <BRep_CurveRepresentation.hxx> // #2750: same
#include <Poly_Triangulation.hxx>
#include <Poly_Polygon3D.hxx>
#include <Poly_Polygon2D.hxx>
#include <Poly_PolygonOnTriangulation.hxx>
#include <BRepTools_History.hxx>
#include <TDocStd_Application.hxx>
#include <TDocStd_Document.hxx>
#include <XCAFDoc_ShapeTool.hxx>
#include <XCAFDoc_ColorTool.hxx>
#include <XCAFDoc_VisMaterialTool.hxx>
#include <XCAFDoc_DocumentTool.hxx>
#include <XCAFDimTolObjects_DimensionObject.hxx> // #1628: occtDimensionApplyTolerance
#include <TDF_Label.hxx>
#include <TNaming_Scope.hxx>
// The rest serve the shared algorithm helpers at the bottom of this header
// (occtFillingAddConstraint, occtShapeFilletEdgeList, occtDefeaturePerform,
// occtBRepFeatCylindricalHole) rather than the
// structs above.
#include <BRepOffsetAPI_MakeFilling.hxx>
#include <BRep_Builder.hxx> // #1190: occtAddShapeIfPresent's guard-then-add helper
#include <BRepCheck_Analyzer.hxx>
#include <BRepCheck_Status.hxx> // #1628: mapBRepCheckStatus, hoisted here from two .mm files
#include <BRepCheck_Result.hxx>
#include <BRepCheck_ListOfStatus.hxx>
#include <BRepFilletAPI_MakeChamfer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepAdaptor_Curve.hxx>   // #3755: occtFilletSpan, occtFilletReach
#include <BRepAdaptor_Surface.hxx> // #3755: same
#include <BRepTools.hxx>           // #3755: same
#include <limits>                  // #3755: same
#include <Bnd_Box.hxx>             // #943: the shared bounding-box helper below
#include <BRepBndLib.hxx>          // #943: same
#include <BRepGProp.hxx>           // #3627: occtSolidEnclosesNothing
#include <GProp_GProps.hxx>        // #3627: same
#include <BRepFeat_MakeCylindricalHole.hxx>
#include <BRepOffsetAPI_MakePipeShell.hxx>
#include <BRepTools_Quilt.hxx> // #1628: occtQuiltShells, hoisted here from two .mm files
#include <TopoDS_Wire.hxx>
#include <BRepFeat_Status.hxx>
#include <Precision.hxx>
#include <gp_Ax1.hxx>
#include <gp_Dir.hxx>
#include <gp_Ax3.hxx>
#include <gp_Pnt.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>          // #613: occtForEachOrientedFace's per-occurrence walk
#include <BRepBuilderAPI_Transform.hxx> // #3388: occtTransformShape
#include <BRepTools_ReShape.hxx>        // #3388: occtTransformShape, mixed shapes
#include <TopLoc_Location.hxx>
#include <gp_Trsf.hxx>
#include <TopoDS.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <NCollection_DataMap.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <GProp_GProps.hxx>
#include <Standard_Failure.hxx>
#include <TopTools_ListOfShape.hxx>
#include <TColgp_Array1OfPnt2d.hxx>
#include <gp_Pnt2d.hxx>
// These four serve the local-properties helpers (occtSurfaceLocalProps and friends).
#include <GeomLProp_SLProps.hxx>
#include <GeomLProp_CLProps.hxx>
#include <BRepLProp_SLProps.hxx>
#include <BRepLProp_CLProps.hxx>
#include <Precision.hxx>
#include <GCPnts_AbscissaPoint.hxx>    // occtAdaptorLengthBetween, the shared ranged arc length
#include <CPnts_AbscissaPoint.hxx>     // occtArcQuadrature's per-span integrator (#603)
#include <TColStd_Array1OfReal.hxx>    // the GeomAbs_CN interval array the same helpers walk
#include <IFSelect_ReturnStatus.hxx>   // occtRecordReturnStatus (#1644)
#include <OSD_FileSystem.hxx>          // occtStepReadFile (#3529)
#include <Aspect_TypeOfDeflection.hxx> // occtDrawerGetEffectiveDeflection (#1418)
#include <Prs3d.hxx>        // occtDrawerGetEffectiveDeflection: Prs3d::GetDeflection (#1418)
#include <Prs3d_Drawer.hxx> // occtDrawerGetEffectiveDeflection (#1418)
#include <cmath>

// === Foundation struct definitions ===

struct OCCTShape
{
  TopoDS_Shape shape;

  OCCTShape() {}

  OCCTShape(const TopoDS_Shape& s)
      : shape(s)
  {
  }
};

struct OCCTWire
{
  TopoDS_Wire wire;

  OCCTWire() {}

  OCCTWire(const TopoDS_Wire& w)
      : wire(w)
  {
  }
};

struct OCCTEdge
{
  TopoDS_Edge edge;

  OCCTEdge() {}

  OCCTEdge(const TopoDS_Edge& e)
      : edge(e)
  {
  }
};

struct OCCTFace
{
  TopoDS_Face face;

  OCCTFace() {}

  OCCTFace(const TopoDS_Face& f)
      : face(f)
  {
  }
};

struct OCCTMesh
{
  std::vector<float>    vertices;
  std::vector<float>    normals;
  std::vector<uint32_t> indices;
  std::vector<int32_t>  faceIndices;     // Source B-Rep face index per triangle
  std::vector<float>    triangleNormals; // Per-triangle normals (nx,ny,nz per triangle)
};

// XDE Document for assembly structure, colors, materials (v0.6.0)
struct OCCTDocument
{
  // #371: a private instance, NOT XCAFApp_Application::GetApplication() -- that singleton is
  // shared process-wide and was the root cause of #344/#349/#353 (CDF_Directory/driver-cache/
  // metadata-table races), per upstream maintainer feedback on OCCT#1396: OCCT's own guidance
  // since 7.1 is a private TDocStd_Application per caller, not the shared singleton.
  Handle(TDocStd_Application)     app;
  Handle(TDocStd_Document)        doc;
  Handle(XCAFDoc_ShapeTool)       shapeTool;
  Handle(XCAFDoc_ColorTool)       colorTool;
  Handle(XCAFDoc_VisMaterialTool) materialTool;
  std::vector<TDF_Label>          labels; // Label registry (index = labelId)
  // #363: per-document, not a shared process-wide static (see docNamingScopeMutex's
  // old comment / issue #361) -- TNaming_Scope's own NCollection_Map<TDF_Label>
  // myValid has no internal synchronization, and (independent of the race) sharing
  // one instance across every document meant one document's valid-label set could
  // leak into another's. Each OCCTDocument owns its own scope instead; the WithValid
  // ctor arg matches the shared instance's prior behavior (map-defined scope).
  TNaming_Scope namingScope{true};

  // #970: the name handed to OCCTDocumentOpenNamedTransaction, held until the commit that can
  // record it. TDocStd_Document::OpenCommand takes no name and the document's own TDF_Transaction
  // is named "UNDO" at construction with no setter, so an open transaction has nowhere to carry
  // one. OCCT puts a caller-supplied transaction name on the committed TDF_Delta instead. Empty
  // when no named transaction is open; see occtApplyPendingTransactionName in
  // OCCTBridge_Document.mm.
  std::string pendingTransactionName;

  OCCTDocument() { app = new TDocStd_Application(); }

  // Get or register a label, returns labelId
  int64_t registerLabel(const TDF_Label& label)
  {
    for (size_t i = 0; i < labels.size(); i++)
    {
      if (labels[i].IsEqual(label))
      {
        return static_cast<int64_t>(i);
      }
    }
    labels.push_back(label);
    return static_cast<int64_t>(labels.size() - 1);
  }

  // Get label by ID
  TDF_Label getLabel(int64_t labelId) const
  {
    if (labelId < 0 || labelId >= static_cast<int64_t>(labels.size()))
    {
      return TDF_Label();
    }
    return labels[labelId];
  }
};

// === Document initialization helpers (shared across TUs) ===
//
// Extracts the common document creation + XCAF tool initialization boilerplate.
// Used by OCCTDocumentCreate, OCCTDocumentLoadSTEP, and 12 sites in OCCTBridge_IO.mm.
// Returns false on failure (doc null or tool fetch failed).
//
// Pattern A: OCCTDocument* (full tool initialization)
inline bool occtDocumentInit(OCCTDocument* document)
{
  document->app->NewDocument("MDTV-XCAF", document->doc);

  if (document->doc.IsNull())
    return false;

  document->shapeTool    = XCAFDoc_DocumentTool::ShapeTool(document->doc->Main());
  document->colorTool    = XCAFDoc_DocumentTool::ColorTool(document->doc->Main());
  document->materialTool = XCAFDoc_DocumentTool::VisMaterialTool(document->doc->Main());

  return true;
}

// Pattern B: bare Handle(TDocStd_Document) + Handle(TDocStd_Application)
// Overload for sites that don't use OCCTDocument struct.
// Optional tool pointers are fetched only when non-null.
inline bool occtDocumentInit(Handle(TDocStd_Application)&     app,
                             Handle(TDocStd_Document)&        doc,
                             Handle(XCAFDoc_ShapeTool)*       shapeTool    = nullptr,
                             Handle(XCAFDoc_ColorTool)*       colorTool    = nullptr,
                             Handle(XCAFDoc_VisMaterialTool)* materialTool = nullptr)
{
  if (app.IsNull())
    return false;
  app->NewDocument("MDTV-XCAF", doc);

  if (doc.IsNull())
    return false;

  if (shapeTool)
    *shapeTool = XCAFDoc_DocumentTool::ShapeTool(doc->Main());
  if (colorTool)
    *colorTool = XCAFDoc_DocumentTool::ColorTool(doc->Main());
  if (materialTool)
    *materialTool = XCAFDoc_DocumentTool::VisMaterialTool(doc->Main());

  return true;
}

// 2D Drawing from HLR projection (v0.6.0)
struct OCCTDrawing
{
  TopoDS_Shape visibleSharp;
  TopoDS_Shape visibleSmooth;
  TopoDS_Shape visibleOutline;
  TopoDS_Shape hiddenSharp;
  TopoDS_Shape hiddenSmooth;
  TopoDS_Shape hiddenOutline;
};

// === Geometry handle wrappers ===

struct OCCTCurve3D
{
  Handle(Geom_Curve) curve;

  OCCTCurve3D() {}

  OCCTCurve3D(const Handle(Geom_Curve)& c)
      : curve(c)
  {
  }
};

struct OCCTCurve2D
{
  Handle(Geom2d_Curve) curve;

  OCCTCurve2D() {}

  OCCTCurve2D(const Handle(Geom2d_Curve)& c)
      : curve(c)
  {
  }
};

struct OCCTSurface
{
  Handle(Geom_Surface) surface;

  OCCTSurface() {}

  OCCTSurface(const Handle(Geom_Surface)& s)
      : surface(s)
  {
  }
};

// === Poly handle opaques ===

struct Poly_TriangulationOpaque
{
  Handle(Poly_Triangulation) triangulation;
};

struct Poly_Polygon3DOpaque
{
  Handle(Poly_Polygon3D) polygon;
};

struct Poly_Polygon2DOpaque
{
  Handle(Poly_Polygon2D) polygon;
};

struct Poly_PolygonOnTriangulationOpaque
{
  Handle(Poly_PolygonOnTriangulation) polygon;
};

// === History ===

// Wrapper for a BRepTools_History handle. Shared rather than area-local because
// two areas exchange it: the modeling area synthesizes one from a retained
// builder, and the BRepGraph area absorbs it into a graph's history layer.
struct OCCTHistoryStorage
{
  Handle(BRepTools_History) history;
};

// === Mutex helpers ===
//
// Definitions live in OCCTBridge.mm. Marked extern so per-area TUs can call
// them without each ending up with its own static instance.

std::recursive_mutex& occtGlobalMutex();
std::mutex&           igesMutex();
// #298: the fillet/chamfer serialization lock (occtFilletMutex) was removed in
// v1.12.3. The underlying OCCT non-reentrancy (STATIC_SOLIDINDEX and the blend
// scratch) is now fixed in the pinned kernel via Scripts/patches/0003, so 3D
// fillet/chamfer builds are reentrant and no longer need serialising.
// #341: XCAFDoc_ShapeTool::theAutoNaming raced across concurrent OBJ/glTF/PLY
// bridge calls (confirmed via ThreadSanitizer against V8_0_0_p1), fixed in the
// kernel via Scripts/patches/0011 (XCAFDoc_ShapeTool::AutoNamingScope). The
// interim meshCafMutex() bridge-side lock this comment used to describe was
// removed once the xcframework carried the patch.
// #349: CDF_Application::WriterFromFormat/ReaderFromFormat cache one storage/
// retrieval driver instance per format and reuse it for every Save/Load: the
// driver's own Write()/Read() isn't reentrant (e.g. BinLDrivers_
// DocumentStorageDriver's instance-level myRelocTable/myTypesMap scratch state),
// so two threads saving/loading the same format concurrently corrupt it
// (SIGSEGV in BinLDrivers_DocumentStorageDriver::Write/WriteSubTree, observed via
// OCCTDocumentSaveOCAF/OCCTDocumentSaveOCAFInPlace). Interim mitigation until a
// kernel fix lands. Matches the #298/#341 PR1→PR2 pattern.
std::mutex& ocafStoreMutex();
// #361/#363: naming-scope state moved to a per-OCCTDocument TNaming_Scope field
// instead of one shared process-wide instance -- no lock needed, see OCCTDocument's
// namingScope member above. (docNamingScopeMutex() existed briefly in v1.15.13 and
// was removed once the shared-instance design itself was replaced.)
// #361: g_fontList/g_fontListPopulated (OCCTBridge_Visualization.mm) are plain
// globals with an unsynchronized check-then-act lazy-init, plus
// OCCTFontMgrInitDatabase() can reassign both at any time from any thread.
// Bridge-only (no OCCT source involved).
std::mutex& fontListMutex();
// #1404: TObj_Application::GetInstance() is a process-wide singleton whose lazy-init is
// thread-safe (a C++11 function-local static) but whose own two fields are not. myIsVerbose is a
// plain unguarded bool behind SetVerbose/IsVerbose, and CreateNewDocument() writes myIsError =
// false at its top, calls NewDocument(), then reads myIsError back as its return value, so two
// concurrent createDocument() calls can each clear the other's in-flight error signal. Distinct
// from #341/#344/#349/#353/#371/#374: all of those fixed XCAFApp_Application / CDF_Application /
// CDM_Application / Resource_Manager / Storage_Schema state, which NewDocument()'s downstream
// machinery does now cover in the pinned kernel (patches 0012/0014/0015/0016). TObj_Application's
// own two fields sit one layer above that and no kernel fix touches them. Bridge-side lock rather
// than a carried patch: the class has no lock of its own, the API is niche, and upstream has no
// PR in this area (checked against Open-Cascade-SAS/OCCT before filing).
std::mutex& tobjApplicationMutex();

// #2897: the number of IncrementRefCounter() calls OCCTTObjApplicationGetInstance has made and
// OCCTTObjApplicationRelease has not yet undone, so a release with no matching get can be refused
// instead of decrementing a reference the bridge never took.
//
// Without it that release is not harmless. It leaves the process-wide singleton one reference
// BELOW what TObj_Application::GetInstance()'s own function-local static handle represents, and
// nothing is freed at that moment, which is exactly what made it look safe. The object is freed
// later, by the next ordinary occ::handle to fall out of scope: its EndScope decrements to zero
// and calls Delete(), which is `delete this`. The static handle then dangles and every later
// caller reads a vptr out of reclaimed memory and dispatches through it.
//
// Atomic rather than guarded by tobjApplicationMutex(), because neither entry point takes that
// lock today and giving them one would be a wider change than the defect needs. The ordering is
// what makes the counter sound: GetInstance increments the OCCT counter first and this one
// second, Release decrements this one first and the OCCT counter second, so this count is never
// ABOVE the number of outstanding increments and a concurrent release can only refuse, never
// over-release.
std::atomic<int>& tobjApplicationBorrowCount();

// === #2952: the borrow registry for bridge-owned Standard_Transient objects ===
//
// Definitions live in OCCTBridge.mm, non-static so every per-area TU shares one registry.
//
// A bridge function that hands a caller a raw `Standard_Transient*` and takes one
// IncrementRefCounter() for it (OCCTMessengerCreate, OCCTReportCreate) records the pointer here,
// and the matching release gives it back. The release then acts on the object only when the
// registry says this bridge actually handed that pointer out and has not already taken it back.
//
// Without that check the release is not merely wrong, it is a use-after-free and a double free in
// the same call. These objects have no process-wide static holding a reference the way
// TObj_Application does (#2897), so the FIRST release already drops the count to zero and
// deletes; a second one reads GetRefCount() out of freed memory and may delete it again. #2897 is
// the same mistake with the slower ending, and it cost a SIGSEGV on Apple and an
// `indirect call type mismatch` on wasm about 660 test lines from its cause.
//
// Keyed on the address, and type-agnostic on purpose: the addresses of two live objects are
// always distinct, so one registry serves every adopter, and a pointer the allocator later
// recycles is registered again by whichever create returned it. What it does NOT check is that
// the pointer is being released as the type it was created as; releasing a messenger through
// OCCTReportRelease was already undefined through the static_cast and is not what this guards.
//
// A set rather than tobjApplicationBorrowCount()'s single counter above, because that object is
// one process-wide singleton and these are per-caller: with N messengers alive, a bare count of N
// would let a double release of one consume another's borrow and delete a live object.
//
// WHAT OCCT SAYS ABOUT A REGISTERED ADDRESS COMING BACK, which is what decides the contract
// below. OCCT has no precedent for handing a raw Standard_Transient* to a foreign caller and
// taking it back: grep the pinned tree and the ONLY callers of IncrementRefCounter and
// DecrementRefCounter anywhere in it are opencascade::handle's BeginScope and EndScope
// (Standard_Handle.hxx:382-394). The handle is the kernel's whole borrow protocol. So this
// registry has no OCCT shape to copy and the reasoning is recorded here rather than cited. Two
// narrower questions OCCT does answer, and they settle it:
//
//   1. Can a LIVE borrowed object's address collide with an entry already in the registry?
//      No. EndScope destroys only when DecrementRefCounter() returns 0 (Standard_Handle.hxx:391).
//      The reference this bridge takes keeps the count above zero for the whole borrow, so no
//      other holder's EndScope can reach Delete(), the storage is never freed, and the allocator
//      cannot hand that address out again. A collision is reachable only by breaking the borrow
//      protocol itself, which is a programming error and not a state to absorb.
//   2. What does OCCT do when a reference count says something impossible? It throws.
//      Standard_Transient::This() (Standard_Transient.cxx:68-76) raises Standard_ProgramError
//      on a zero count, with a message naming the programming error, in every build.
//
// So occtBorrowRegister returns void and THROWS Standard_ProgramError on a collision, which is
// OCCT's answer rather than ours. It must be called inside the caller's catch (...), which both
// creates already have: the throw is recorded by occtRecordCaughtException as an OCCTFailure
// carrying the message, and the create returns a null handle.
//
// The two answers this replaced, for the record, because both were argued from first principles
// before the kernel was read:
//   return a bool and check it   The value is unreadable at a call site: nothing a create can do
//                                with "already registered" is better than refusing, and refusing
//                                silently is worse than OCCT's own raise.
//   assert()                     Inert under NDEBUG, which is where it would have to fire, and an
//                                abort in this build is an uncatchable signal (no
//                                OCC_CONVERT_SIGNALS). Standard_ProgramError is OCCT's mechanism
//                                for the same situation and it works in a release build.
//
// CALL ORDER: register BEFORE the IncrementRefCounter() the borrow is made of. Standard_Transient
// ::This() throws before any reference is taken, and so must this: if it threw after the
// increment, the Handle unwinding in the create would decrement back to one rather than zero and
// strand the object. IncrementRefCounter is noexcept, so nothing can throw between the two and
// leave an entry with no reference behind it.
//
// occtBorrowGiveBack is the query: true only for a pointer that was registered, removing it; every
// false, null included, is counted by OCCTBridgeRefusedReleaseCount. It does not throw, because a
// release of a pointer the bridge never handed out is exactly the consumer mistake this exists to
// absorb, not a broken invariant.
//
// WHAT A RELEASE DOES AFTER THE GIVE-BACK is also OCCT's to decide, and EndScope decides it:
//
//     if (entity != nullptr && entity->DecrementRefCounter() == 0)
//       entity->Delete();                              // Standard_Handle.hxx:389-394
//
// Use the value the decrement returns, and call the virtual Delete(). Never a second
// GetRefCount() load (it is a separate relaxed read, so another thread's BeginScope between the
// two hides a zero and leaks, an EndScope between them frees the block this one is about to read,
// and the acquire fence DecrementRefCounter issues only on the zero-returning RMW is skipped), and
// never a bare `delete` (Delete() is virtual, and OCCTTObjApplicationRelease's own comment already
// names it as what the kernel calls). No class in the pinned tree overrides it, so today the two
// spellings run the same code; the divergence is from the kernel's only caller, which is the thing
// okf/policies/follow-occt-callers.md says not to do.
void occtBorrowRegister(const void* theObject);
bool occtBorrowGiveBack(const void* theObject);

// === OCCT signal handling ===
//
// Installs OCCT's signal handlers (OSD::SetSignal) once, process-wide, so that OCCT's own
// OCC_CATCH_SIGNALS blocks can turn a fault on degenerate geometry into an exception. Call at the
// top of any modelling op that can hit degenerate input (loft, booleans, sweep, fillet).
// Definition lives in OCCTBridge.mm. See issue #175.
//
// With no such block on the faulting thread, the bridge hands a fault signal to the action the
// process had before (#3584), so the process ends by that signal and the system writes its report.
// OCCT's own handler would print and call exit(1). SIGHUP, SIGINT and SIGQUIT are not faults and
// the bridge has no use for OCCT's handler for them, so their previous action is put back right
// after OSD::SetSignal, and a bridge call does not change what the host does with them.
//
// Not in a bridge try block: OCC_CONVERT_SIGNALS is undefined for the bridge's own compile, not for
// OCCT's, whose CMake adds it on every non-Windows target (#2188), so an OCC_CATCH_SIGNALS written
// here expands to nothing and registers no handler. Treat an OS signal inside OCCT as fatal and
// guard the input instead.
void occtEnsureSignals();

// === #1161: caught-exception diagnostics ===
//
// Call from INSIDE a `catch (...)` block, as its first statement:
//
//   catch (...)
//   {
//     occtRecordCaughtException(__func__);
//     return nullptr;
//   }
//
// It classifies the exception that is already in flight with a bare `throw;` and records the
// Standard_Failure's type name, message and (if a depth is set) stack trace, so the caller can
// read back WHY a call refused instead of only that it did. Control flow is untouched: the
// exception stays caught, the catch block still returns whatever it returned before. Definition
// lives in OCCTBridge.mm, public accessors in OCCTBridge.h under "Caught-exception diagnostics".
//
// Two rules, both load-bearing:
//
//   * Only from inside a catch block. A bare `throw;` with no exception in flight calls
//     std::terminate. There is a std::current_exception() guard here so a misplaced call returns
//     instead of killing the process, but the guard is a backstop, not a licence.
//   * Only from a catch block that FAILS the call. A `catch (...) { continue; }` inside a loop is
//     ordinary control flow, not a diagnostic: recording it would report an error for a call that
//     went on to succeed.
//
// Costs one thread-local read and one relaxed atomic load when neither capture nor logging is on,
// which is the default.
void occtRecordCaughtException(const char* theContext);

// === #263: self-intersecting-wire guard ===
//
// Returns true if `s` contains a wire that BRepCheck flags as SelfIntersectingWire
// (and/or a face/shape flagged UnorientableShape). Such a profile extrudes into a
// prism that crashes OCCT's ShapeFix_Shape with uncatchable heap corruption (#263),
// and an OS signal raised inside OCCT cannot be caught here (OCC_CATCH_SIGNALS is inert in
// bridge code, which SwiftPM compiles without OCC_CONVERT_SIGNALS). So the prism/heal
// wrappers must DETECT and refuse the input (return nil) rather than build/heal the
// crashing solid. Cheap: a pure
// BRepCheck topology pass, no meshing. Definition lives in OCCTBridge.mm. See issue #263.
bool occtHasSelfIntersectingWire(const TopoDS_Shape& s);

// === #446: ShapeUpgrade_UnifySameDomain consumes the shape it is given ===
//
// The algorithm rewrites sub-shapes of its INPUT, and those rewrites reach the TShapes the
// caller's shape still shares, so a caller who discards the result still ends up with a
// different (measurably worse: reported self-intersecting, and here provably larger in BREP)
// shape than the one they handed in. `SetSafeInputMode` does not cover it: even in safe mode,
// TransformPCurves (ShapeUpgrade_UnifySameDomain.cxx) writes temporary pcurves onto the input's
// edges against a scratch reference face, and only ever removes them again when that face is
// later replaced. OCCT documents the class as producing a new shape and says nothing about the
// input being consumed.
//
// Every entry point in this bridge therefore unifies a private COPY: the three below, plus the
// OCCTUnifySameDomain builder (OCCTBridge_Modeling.mm), which keeps its copier alive so
// KeepShape can map the caller's sub-shapes onto their counterparts in the copy.
// Definitions live in OCCTBridge_Healing.mm. See issue #446.
class BRepBuilderAPI_Copy;

// Copy `shape` through `copier`, which the caller owns and must keep alive for as long as it
// needs to map sub-shapes (occtUnifySameDomainMapped). Returns a null shape if the copy fails.
TopoDS_Shape occtUnifySameDomainInput(const TopoDS_Shape& shape, BRepBuilderAPI_Copy& copier);

// The counterpart of `sub` inside a copy made by `copier`, or `sub` itself when it is not a
// sub-shape of what was copied (in which case it was never going to match anything either way).
TopoDS_Shape occtUnifySameDomainMapped(const TopoDS_Shape& sub, BRepBuilderAPI_Copy& copier);

// One-shot unify over a private copy: the whole copy/construct/Build/result sequence the
// non-builder entry points share. Returns a null shape on failure.
TopoDS_Shape occtUnifySameDomain(const TopoDS_Shape& shape,
                                 bool                unifyEdges,
                                 bool                unifyFaces,
                                 bool                concatBSplines);

// === #442/#443: multi-body shell selection ===
//
// Definitions live in OCCTBridge_Healing.mm, next to the ShapeFix_Solid entry points they
// were written for (#442). Shared because the same "which shells bound a body" question is
// asked by every call that turns shells into solids: the solid-from-shell entry points in
// OCCTBridge_Modeling.mm ask it too, and each having its own answer is what #443 records.

// The shells that bound a body, in exploration order: every shell an even number of the
// others in its group enclose, where a group is one solid's own shells, or all the shells
// belonging to no solid at all (free shells go through the same parity pass as a solid's own
// shells, not added unconditionally, #443). A cavity shell is left out, because a hole is not
// a body and turning one into a positive solid would give a compound whose volume
// double-counts the part. Returns empty when `shape` holds no shell, which callers take as
// "nothing to build".
std::vector<TopoDS_Shell> occtBodyBoundingShells(const TopoDS_Shape& shape);

// Assemble one result shape from bodies: the body itself when there is exactly one, a
// compound when there are several, a null shape when there are none.
TopoDS_Shape occtSolidBodiesToShape(const std::vector<TopoDS_Shape>& bodies);

// The body a ShapeFix_Solid left behind, read the way OCCT's own caller reads it (#3041).
//
// `applied` is `fixer.Shape()`, which is `Context()->Apply(myShape)`: the one view that holds every
// replacement the fixer made. `ShapeFix_Shape::Perform` takes a solid's outcome from the context
// too (ShapeFix_Shape.cxx:165 to 170, `myResult = Context()->Apply(S)` at :257) and never reads
// `ShapeFix_Solid::Solid()`, which only the closed-shell branches assign. A single shell that
// cannot be closed takes the "Solid can not be created from open shell" branch, which replaces
// the solid by its repaired shell in the context and leaves `Solid()` the unrepaired wrapper.
// Returns `applied` when it is a solid, a solid wrapping it when it is the repaired shell of a
// body that stays open (the documented contract: an open shell comes back as a solid that is not
// closed), and `unfixed` for anything else, including a null or compound result.
TopoDS_Shape occtSolidBodyFromFixed(const TopoDS_Shape& applied, const TopoDS_Solid& unfixed);

// === #490: the three int -> GeomAbs_Shape continuity decoders ===
//
// Every bridge function that takes a continuity as an integer decodes it here. There used to be
// one decoder per call site instead: seven independently-named statics (fourteen copies) plus
// six more switches written inline in the function that needed them, and they disagreed, which
// is not a hypothetical: #433 shipped a broken fill because one local copy mapped order 1 to
// GeomAbs_C1 instead of GeomAbs_G1, and until #490 `bsplineRestriction` and
// `bsplineRestrictionAdvanced` drove the identical OCCT operation off two different numberings.
//
// There are exactly three vocabularies, each named after the Swift enum that feeds it
// (Sources/OCCTSwift/Continuity.swift), which is the whole point of the naming: a call site
// picks its decoder by naming the contract its caller was typed against.
//
// All three saturate rather than fall back to a fixed value: an out-of-range integer decodes to
// the nearest end of that vocabulary, so a larger number never yields a *weaker* continuity than
// a smaller one. The old copies used three different out-of-range defaults (GeomAbs_CN,
// GeomAbs_C2, GeomAbs_C1), so the same invalid input silently meant different things depending
// only on which entry point received it.

// `SurfaceContinuity` (0=G0, 1=G1, 2=G2): the geometric constraint order handed to a plate
// solver. Saturates at GeomAbs_C1.
//
// BRepOffsetAPI_MakeFilling forwards the enum straight through to
// GeomPlate_CurveConstraint/BRepFill_CurveConstraint as an integer order, and both reject
// anything outside [-1, 2]. So curvature is GeomAbs_C1 (ordinal 2); GeomAbs_G2 (ordinal 3) and
// GeomAbs_C2 (ordinal 4) always throw, whatever BRepOffsetAPI_MakeFilling.hxx claims. #430/#434.
inline GeomAbs_Shape occtGeomAbsFromSurfaceContinuity(int32_t order)
{
  if (order <= 0)
    return GeomAbs_C0; // order 0: position
  if (order == 1)
    return GeomAbs_G1; // order 1: position + tangency
  return GeomAbs_C1;   // order 2: position + tangency + curvature
}

// `ParametricContinuity` (0=C0, 1=C1, 2=C2, 3=C3): "make every piece at least Cn". Saturates at
// GeomAbs_CN, which is the top of this same ladder (C0 < C1 < C2 < C3 < CN) rather than a
// different kind of answer, and is what `Curve3D/Curve2D.splitByContinuity` has always
// documented for criterion 4.
//
// What each consumer does with the strict end differs, and the decoder deliberately does not
// paper over it: measured against the pinned kernel (Scripts/repro is not needed for this one;
// the probe is reproduced in the #490 tests):
//   - ShapeUpgrade_Split{Curve3d,Curve2d,Surface}Continuity::SetCriterion recognises C0/C1/C2/C3
//     and CN; anything else falls to its own C1 default.
//   - The GeomConvert/Geom2dConvert Approx* family accepts C0/C1/C2 only. AdvApprox throws
//     Standard_ConstructionError for C3 and CN (and for G1/G2), which the bridge's catch(...)
//     turns into a nullptr, so asking for more than C2 there fails the call outright.
//   - ShapeCustom_BSplineRestriction likewise yields a null shape above C2.
//   - GeomAPI_PointsToBSpline/Geom2dAPI_PointsToBSpline/GeomAPI_PointsToBSplineSurface accept
//     every value without throwing.
inline GeomAbs_Shape occtGeomAbsFromParametricContinuity(int32_t level)
{
  switch (level)
  {
    case 0:
      return GeomAbs_C0;
    case 1:
      return GeomAbs_C1;
    case 2:
      return GeomAbs_C2;
    case 3:
      return GeomAbs_C3;
    default:
      return level < 0 ? GeomAbs_C0 : GeomAbs_CN;
  }
}

// A GeomAbs_Shape class named by its own ordinal (0=C0, 1=G1, 2=C1, 3=G2, 4=C2), which is the
// vocabulary the LocalAnalysis_* junction analysers speak in both directions: it is what they
// are asked to check and what they report back as `ContinuityAnalysis.status`.
//
// Saturates at GeomAbs_C2 on purpose: LocalAnalysis_CurveContinuity/SurfaceContinuity implement
// no predicate above C2/G2, and asking them for C3 or CN leaves every predicate reporting true
// (measured), i.e. the analysis silently becomes meaningless. C2 is the strictest question these
// two classes can actually answer.
inline GeomAbs_Shape occtGeomAbsFromAnalysisOrder(int32_t order)
{
  switch (order)
  {
    case 0:
      return GeomAbs_C0;
    case 1:
      return GeomAbs_G1;
    case 2:
      return GeomAbs_C1;
    case 3:
      return GeomAbs_G2;
    case 4:
      return GeomAbs_C2;
    default:
      return order < 0 ? GeomAbs_C0 : GeomAbs_C2;
  }
}

// The inverse of occtGeomAbsFromAnalysisOrder, for reporting a measured class back to Swift.
// Returns -1 for GeomAbs_C3/GeomAbs_CN: those are outside the analysers' vocabulary, so a
// caller seeing -1 knows the status was not one of the five classes it can interpret.
inline int32_t occtAnalysisOrderFromGeomAbs(GeomAbs_Shape shape)
{
  switch (shape)
  {
    case GeomAbs_C0:
      return 0;
    case GeomAbs_G1:
      return 1;
    case GeomAbs_C1:
      return 2;
    case GeomAbs_G2:
      return 3;
    case GeomAbs_C2:
      return 4;
    default:
      return -1;
  }
}

/// #793: int -> TopAbs_Orientation decoder (shared between BRepGraph and Topology)
/// Both OCCTBridge_BRepGraph.mm (oriFromInt) and OCCTBridge_Topology.mm (intToOrientation)
/// had identical copies. This is the canonical implementation.
/// Out-of-range saturates to FORWARD. For BRepGraph and the Topology `intToOrientation` this
/// preserves their original behavior. For the three Topology orientation setters
/// (OCCTShapeSetOrientation, OCCTShapeComposed, OCCTShapeOriented) this changes from
/// raw cast (undefined behavior for invalid inputs) to defined saturation, a deliberate
/// safety improvement.
inline TopAbs_Orientation occtOrientationFromInt(int32_t o)
{
  switch (o)
  {
    case 0:
      return TopAbs_FORWARD;
    case 1:
      return TopAbs_REVERSED;
    case 2:
      return TopAbs_INTERNAL;
    case 3:
      return TopAbs_EXTERNAL;
    default:
      return TopAbs_FORWARD;
  }
}

// Which of the five analysis predicates an analysis order actually computes. Bit layout matches
// the OCCTLocalAnalysis*ContinuityFlags bitmask: bit0=C0, bit1=G1, bit2=C1, bit3=G2, bit4=C2.
//
// LocalAnalysis_CurveContinuity and LocalAnalysis_SurfaceContinuity run exactly one branch of a
// switch on the order they were constructed with, and only that branch's quantities are ever
// computed. Every other predicate then reads a member still at its 0.0 initialiser and compares
// it against a tolerance, so its Is*() returns true whatever the geometry does: a sharp
// 90-degree corner analysed at order C0 reports IsC2() == true, and C2Angle() answers 0.0 (a
// perfect match) to go with it. The five branches are cumulative only along their own ladder,
// and no order computes all five: not even the C2 default, which never touches G1 or G2.
//
// Callers mask against this so an unmeasured class is reported as "not asked" rather than as a
// false positive. #495; OCCT's own header says as much ("the constructor computes the quantities
// which are necessary to check the continuity in the following cases"), just not in a form any
// caller can act on.
inline int32_t occtAnalysisMeasuredMask(GeomAbs_Shape order)
{
  switch (order)
  {
    case GeomAbs_C0:
      return 0x01; // C0
    case GeomAbs_G1:
      return 0x01 | 0x02; // C0, G1
    case GeomAbs_C1:
      return 0x01 | 0x04; // C0, C1
    case GeomAbs_G2:
      return 0x01 | 0x02 | 0x08; // C0, G1, G2
    case GeomAbs_C2:
      return 0x01 | 0x04 | 0x10; // C0, C1, C2
    default:
      return 0x01; // unreachable: the order saturates
  }
}

// === #430/#432/#434: surface-filling helpers ===
//
// Shared by both filling entry points: OCCTShapeFill* (OCCTBridge_Healing.mm) and OCCTFilling*
// (OCCTBridge_Modeling.mm). Both now build on BRepOffsetAPI_MakeFilling (#434 converged
// OCCTFilling* off its own separate BRepFill_Filling onto the same class). Definitions live in
// OCCTBridge_Healing.mm.

// Construct a BRepOffsetAPI_MakeFilling, binding every argument to the parameter it names: the
// pre-#431 code passed maxDegree/maxSegments/continuity into Degree/NbPtsOnCur/TolAng, which left
// MaxDeg/MaxSegments at their defaults and made TolAng the continuity ordinal. Tol2d/Tol3d are a
// parameter-space/model-space tolerance pair; a tenth reproduces OCCT's own default ratio
// (1e-5 / 1e-4) at the default tolerance.
//
// Returned by value: C++17 guaranteed copy elision (Package.swift sets .cxx17) constructs it
// directly into the caller's variable, so no copy or move of the filler is performed.
BRepOffsetAPI_MakeFilling occtFillingMakeBuilder(int32_t degree,
                                                 int32_t nbPtsOnCur,
                                                 int32_t maxDegree,
                                                 int32_t maxSegments,
                                                 double  tolerance3d);

// Build a support face carrying the edge's own pcurve, for edges with no nominated support face.
//
// This exists to keep BRepFill_Filling's face-less Add(edge, order) overload out of the call
// path for continuity above C0. That overload builds its constraint from the UNTRIMMED pcurve
// (it fetches the edge's [f, l] range and then discards it), which for the usual Geom2d_Line
// pcurve means a +/-2e100 parameter range instead of the edge's own. What happens next depends
// on the support surface: a bounded one throws a catchable Standard_Failure ("U parameters out
// of range"), but an unbounded or periodic one accepts the garbage, the constraint cannot be
// projected, and GeomPlate_BuildPlateSurface::Perform's recovery path then dereferences its own
// still-null myGeomPlateSurface: an uncatchable SIGSEGV, not an exception. That planar/curved
// split is why the defect stayed hidden. Routing through Add(edge, face, order) instead uses
// BRepAdaptor_Curve2d, which trims correctly, and yields results identical to a real support
// face. Upstream defect; see issue #430 and Scripts/repro/430-fill-untrimmed-pcurve/.
//
// Returns false when the edge has no pcurve at all, or when the synthesized face does not
// resolve one: callers must then either skip the constraint or accept position-only continuity.
bool occtFillingSupportFaceFromPCurve(const TopoDS_Edge& edge, TopoDS_Face& outFace);

// Where a support face came from, which decides what happens when it turns out to be unusable.
enum class OCCTFillingSupport
{
  // The caller named this exact face. If it cannot serve as the continuity reference, that is
  // a failure, not something to paper over: substituting a different surface would answer a
  // question the caller did not ask.
  Nominated,
  // The bridge picked or derived this face on the caller's behalf (an ancestor lookup, or none
  // at all). Falling back to another reference is the documented behaviour.
  Inferred,
};

// Add one edge constraint to `filling`, preferring the face-carrying overload whenever a
// support face is available or derivable.
//
// No longer templated: before #434, the two callers held different (but Add-compatible) filler
// types: BRepOffsetAPI_MakeFilling here, BRepFill_Filling directly in OCCTBridge_Modeling.mm,
// with no common base to take a reference to. #434 moved OCCTFilling* onto
// BRepOffsetAPI_MakeFilling too, so both callers now share the same concrete type.
//
// Returns false only when `kind` is Nominated and that face carries no pcurve for the edge; the
// constraint is then NOT added and the caller should fail the whole fill. Every other path adds
// a constraint and returns true, including the no-pcurve-anywhere case, which downgrades `order`
// to GeomAbs_C0 before adding: with no pcurve to build a tangent constraint from, the face-less
// overload throws OCCT's documented Standard_Failure at Build() time for anything above C0
// (#1503).
bool occtFillingAddConstraint(BRepOffsetAPI_MakeFilling& filling,
                              const TopoDS_Edge&         edge,
                              const TopoDS_Face&         support,
                              OCCTFillingSupport         kind,
                              GeomAbs_Shape              order,
                              bool                       isBound);

// === #605 / #609: mass properties, computed the way OCCT itself computes them ===
//
// Every one of these returns false when the framework OCCT built has no mass, which is OCCT's way
// of saying there is nothing of that measure here to have a centre of mass, an inertia tensor or
// principal axes. Testing the mass is the caller's job under OCCT's contract, and it is the only
// sound test: `GProp_GProps` seeds itself with `gp_Pnt(0,0,0)` transformed by the shape's
// *location*, so a zero-mass `CentreOfMass()` is a plausible point that follows the part around
// rather than a recognisable sentinel. Measured, for a face moved to (100,200,300) and then moved
// again by the same vector: (100,200,300) then (200,400,600). No caller can defend itself with
// `if com == .zero`. See Scripts/repro/609-zero-mass/.
//
// Everything downstream of a zero-mass framework is an artefact, not merely a zero: the principal
// axes come back as the identity basis (math_Jacobi on a zero matrix), `HasSymmetryAxis()` and
// `HasSymmetryPoint()` both report true because every moment is equal at zero, and
// `GProp_GProps::RadiusOfGyration` returns NaN because it is `sqrt(0/0)` with no guard.
//
// The guard is `Mass() != 0`, not `> 0`: a reversed solid's negative volume is the documented job
// of Shape.signedVolume. It is exact rather than tolerant because there is no scale-free tolerance
// to pick, and OCCT draws the same line itself (`GProp_GProps::Add` tests `|dim| >= 1.e-20`).
class GProp_GProps;

// Volume properties with `OnlyClosed = true`, matching OCCT's own `XCAFDoc_Centroid` writer
// (`XDEDRAW_Props.cxx`) and the `c` flag on Draw's `vprops`.
//
// The flag matters as much as the mass test. Left at its default, `VolumeProperties` runs the
// divergence integral over whatever it is given, and a surface that encloses nothing still returns
// a number: 4800 for five faces of a 10x20x30 box, with a centroid 2.6 units adrift, and 6857 for a
// compound of that box plus one loose face where the answer is 6000. `OnlyClosed = true` explores
// shells and admits only those `BRep_Tool::IsClosed` accepts, so those contribute nothing instead.
//
// Closedness there is *topological sharing*, computed per shell rather than read from the cached
// `Closed()` flag: every non-degenerate, non-internal edge must be shared an even number of times.
// A sewn-but-unflagged closed shell counts, and a closed shell outside any solid counts, but six
// geometrically coincident faces that were never sewn do not. Callers holding unsewn mesh geometry
// must sew before asking for a volume.
//
// #3625: OCCT's default rule gives a face one Gauss rule capped at 61 points, which cannot resolve
// a BSpline surface of hundreds of knot spans (the thread surface of a threadedHole read up to 2.2%
// off). A shape holding such a face is integrated face by face with that face split at its knot
// spans. #3628: the same holds for a face whose boundary pcurve, or whose swept basis curve, has
// that many spans (a prism over a many-lobed outline read -183%), and those are also run through
// OCCT's Gauss-Kronrod integral, which is taken where the two disagree. Every other shape takes
// OCCT's own call unchanged. The reasoning and the measurements are at the definition.
bool occtVolumeMassProperties(const TopoDS_Shape& shape, GProp_GProps& props);

// Surface (area) properties. No `OnlyClosed` analogue exists or is needed: the area integral is
// well defined over any set of faces. Only the mass test applies, and it fails for a shape with no
// faces at all (a wire, edge or vertex), where the area centroid is the location sentinel again.
bool occtSurfaceMassProperties(const TopoDS_Shape& shape, GProp_GProps& props);

// BRepGProp::SurfaceProperties(shape, props), except that a face the default Gauss rule cannot
// resolve (#3671) is split at its knots first. Every area the bridge reports goes through this; the
// reasoning is at the definition.
void occtSurfaceProperties(const TopoDS_Shape& shape, GProp_GProps& props);

// Linear (length) properties. As above; fails for a shape with no edges, such as a lone vertex.
bool occtLinearMassProperties(const TopoDS_Shape& shape, GProp_GProps& props);

// === #571: one GeomPlate_MakeApprox contract behind all six plate entry points ===

class GeomPlate_Surface;
class Geom_BSplineSurface;
//
// GeomPlate_MakeApprox is the one consumer of AdvApp2Var_ApproxAFunc2Var that does not go through
// GeomConvert_ApproxSurface: it drives the approximator directly, so it sat outside every census
// built by grepping for GeomConvert_ApproxSurface, including the PrecisCode census in
// OCCTBridge_Surface.mm. Six bridge functions construct it: OCCTShapePlatePoints and
// OCCTShapePlateCurves (OCCTBridge_Healing.mm), OCCTShapePlatePointsAdvanced, OCCTShapePlateMixed,
// OCCTSurfacePlateThrough and OCCTGeomPlateSurface (OCCTBridge_ProjLib_NLPlate.mm). Five of them
// hard-coded `Nbmax = 1, dmax = tolerance * 10`; the sixth passed the caller's maxSegments and
// `dmax = tolerance * 0.1`. Definition lives in OCCTBridge_ProjLib_NLPlate.mm.
//
// The two arguments that differed are the two that decide whether `tolerance` means anything:
//
//   Nbmax caps the number of Bezier patches, and 1 is the one value that breaks the algorithm.
//   AdvApp2Var_ApproxAFunc2Var::ComputePatches derives its cut decision NumDec from myMaxPatches,
//   and at 1 every branch leaves NumDec = 0; AdvApp2Var_Patch::CutSense then returns 0 whether or
//   not the criterion is satisfied, so "the fit missed" and "the fit is fine" issue the same
//   instruction: keep this patch. The criterion is still evaluated and still reported through
//   CriterionError(), it just cannot act. Measured on a 25-point wavy plate at tolerance 1e-2:
//   Nbmax = 1 returns a 9x9 surface deviating 9.8e-2, i.e. 9.8x the tolerance it was given, with
//   the criterion violated (critErr 9.8e-2 against a 1e-2 threshold) and ignored; Nbmax = 2 or
//   more returns 16x16 deviating 4.4e-3, inside tolerance. Sweeping dmax across nine orders of
//   magnitude at Nbmax = 1 yields bit-identical control nets, a dead argument in the sense of
//   #497's inert SetFuzzyValue.
//
//   dmax sets the criterion threshold, as seuil = max(Tol3d, 10 * dmax) (GeomPlate_MakeApprox.cxx).
//   So `dmax = tolerance * 10` asks the G0 criterion to accept 100x the tolerance the caller
//   requested, and it is not merely dead weight once Nbmax allows subdivision: at Nbmax = 20 that
//   value reproduces the bad 9x9 answer exactly, while tolerance * 0.1 gives the good 16x16 one.
//   tolerance * 0.1 makes 10 * dmax == Tol3d, so seuil is the caller's own tolerance. It is the
//   value the sixth site already used, and measurement picks it over the other five.
//
// CritOrder stays 0. The G0 criterion measures the distance between the fitted patch and the plate
// at the plate's own order-0 constraint UVs, which is exactly what `tolerance` promises for a
// surface built to pass through points. CritOrder = -1 disables the criterion outright (and flips
// the Jacobi precision, myPrec 0 -> 1); CritOrder = 1 measures normals instead of positions.
//
// `continuity` is the continuity of the joins BETWEEN patches, a different axis from the
// constraint order handed to GeomPlate_PointConstraint/GeomPlate_CurveConstraint, which is why
// OCCTShapePlateCurves' caller-supplied order is NOT forwarded here. It was implicit at all six
// sites (GeomPlate_MakeApprox.hxx defaults it to GeomAbs_C1); passing it explicitly keeps that
// value while making it reviewable, and it is not cosmetic: C0/C1/C2 give 17x17, 16x16 and 21x21
// control nets on the fixture above. Only those three are accepted: G1, G2, C3 and CN all throw
// Standard_Failure ("AdvApp2Var_ApproxAFunc2Var : UContinuity Error"), measured, so callers must
// clamp into the parametric ladder rather than reach for occtGeomAbsFromSurfaceContinuity, whose
// order-1 answer is GeomAbs_G1.
//
// Returns a null handle when the approximation cannot be built; callers treat that as failure.
//
// #597 investigated whether ApproxError() should also gate acceptance here (GeomPlate_MakeApprox's
// own doc promises Tol3d only "if possible"). Measured and reverted: ApproxError() is "the
// distance between the entire target BSpline surface and the entire original [GeomPlate_Surface]",
// i.e. fidelity to an intermediate object the caller never sees, NOT fidelity to the caller's own
// input points/curves, which is what every one of the six entry points' own contract (and their
// existing tests) actually checks. On the #571 fixture ApproxError() exceeds `tolerance` by up to
// 5.8x while the deviation from the caller's own constraint points stays inside it throughout;
// gating on ApproxError() would reject results Issue571PlateApproxTests already proves are within
// the tolerance that matters. See Scripts/repro/597-bridge-modeling-healing-approx-error.
occ::handle<Geom_BSplineSurface> occtPlateApproxSurface(const occ::handle<GeomPlate_Surface>& plate,
                                                        double        tolerance,
                                                        int32_t       maxDegree,
                                                        int32_t       maxSegments,
                                                        GeomAbs_Shape continuity);

// The patch-join continuity every plate entry point asks for unless told otherwise. C1 is what all
// six sites got from GeomPlate_MakeApprox's own default before #571 made it explicit.
inline GeomAbs_Shape occtPlateApproxDefaultContinuity()
{
  return GeomAbs_C1;
}

// The largest number of Bezier patches a plate approximation may use unless the caller names one.
// A cap, not a target: the approximator stops as soon as the criterion is met, and on the #571
// fixture everything from 2 upwards produces the identical surface. Matches the `maxSegments: 20`
// default that Shape.plateSurface(points:) already exposed.
inline int32_t occtPlateApproxDefaultMaxSegments()
{
  return 20;
}

// The largest Bezier degree a plate approximation may use unless the caller names one. All six
// sites already used 8.
inline int32_t occtPlateApproxDefaultMaxDegree()
{
  return 8;
}

// === #497: one BRepAlgoAPI_Defeaturing skeleton ===
//
// Four entry points remove faces with BRepAlgoAPI_Defeaturing: OCCTShapeRemoveFeatures and
// OCCTShapeDefeature (the plain index- and shape-addressed forms), OCCTShapeHistoryFromDefeature
// (same operation, keeping the builder alive for its history), and OCCTShapeRemoveSmallFaces
// (OCCTBridge_Healing.mm, which picks the faces itself by area). They had four independent copies
// of the same SetShape/AddFaceToRemove/Build/IsDone sequence, and the copies had drifted apart on
// every precondition: one silently skipped an out-of-range face index while another failed the
// call, one dereferenced its faces array without a null check, and only two of them checked the
// result shape for null. Definitions live in OCCTBridge_Modeling.mm.
//
// A fifth wrapper, OCCTDefeatureWithTolerance, was deleted rather than folded in. It differed from
// OCCTShapeDefeature only by calling SetFuzzyValue, and that call does nothing:
// BRepAlgoAPI_Defeaturing::Build forwards exactly myInputShape, myFacesToRemove, myFillHistory and
// myRunParallel to the BOPAlgo_RemoveFeatures that does the work, so the fuzzy value inherited from
// BOPAlgo_Options is stored and never read, as BRepAlgoAPI_Defeaturing.hxx says outright ("the
// other options of the base class are not supported here and will have no effect"). Measured, not
// assumed: identical BREP output for fuzzy values from 1e-7 to 100 on a 10mm box, against a
// BRepAlgoAPI_Cut control that those same magnitudes visibly wreck. See
// Scripts/repro/497-defeaturing-fuzzy-inert/.
class BRepAlgoAPI_Defeaturing;

// Resolve caller-supplied face indices, 0-based, into the shape's own TopExp face map, to the
// faces themselves. Returns false, adding nothing, when the request is empty or names an index the
// shape does not have. Failing an out-of-range index is the contract the majority of the callers
// already had: quietly dropping it (the pre-#497 OCCTShapeRemoveFeatures behaviour) hands back a
// shape that still carries the feature the caller asked to remove, with nothing to distinguish it
// from a successful removal.
bool occtDefeaturingFacesByIndex(const TopoDS_Shape&   shape,
                                 const int32_t*        faceIndices,
                                 int32_t               faceCount,
                                 TopTools_ListOfShape& outFaces);

// The same resolution for faces addressed as shape handles. Returns false when the request is
// empty, the array itself is null, or any element is null: a null element used to be dereferenced
// unchecked by OCCTShapeDefeature, which no try/catch could have saved.
//
// #578: each element is a face *carrier*, not necessarily a face. AddFaceToRemove takes a
// TopoDS_Shape and its own documentation calls it "the shape to extract the faces for removal", so
// a compound, a shell or the whole input solid is a legal way to name faces: measured, and passing
// the faces a carrier explores to is the same request BREP for BREP. Every element is therefore
// exploded for TopAbs_FACE and each face checked against the input's own face map. The rule, chosen
// to match the index-addressed occtDefeaturingFacesByIndex above rather than the kernel's own:
//
//   every element must contribute at least one face, and every face it contributes must belong to
//   `shape`, otherwise the whole request fails and nothing is removed.
//
// Membership is TopTools_ShapeMapHasher, i.e. IsSame, so a reversed face still belongs (measured)
// while a face off an identically-built shape does not. The kernel's own rule is to ignore what
// does not belong ("those that do not belong will be ignored", BRepAlgoAPI_Defeaturing.hxx), which
// succeeds while silently leaving the named feature in place: the failure mode #497 removed from
// the index-addressed spelling, on the entry point #536 made canonical. This changes only requests
// that were being partly discarded: nothing whose carriers all belong behaves differently. See
// Scripts/repro/578-defeature-face-membership/ for the whole matrix.
bool occtDefeaturingFacesFromShapes(const TopoDS_Shape&     shape,
                                    const OCCTShape* const* faces,
                                    int32_t                 faceCount,
                                    TopTools_ListOfShape&   outFaces);

// Run `defeaturing` over `shape`, removing `facesToRemove`. The builder is the caller's, because
// OCCTShapeHistoryFromDefeature has to outlive this call to read its history. Returns false unless
// the operation is done AND produced a non-null shape.
bool occtDefeaturePerform(BRepAlgoAPI_Defeaturing&    defeaturing,
                          const TopoDS_Shape&         shape,
                          const TopTools_ListOfShape& facesToRemove,
                          TopoDS_Shape&               outResult);

// === #480: what a knot-splitting `continuity` argument actually means ===
//
// Four OCCT analyzers split a BSpline at knots: GeomConvert_BSplineCurveKnotSplitting,
// Geom2dConvert_BSplineCurveKnotSplitting, GeomConvert_BSplineSurfaceKnotSplitting (once per
// parametric direction) and Law_BSplineKnotSplitting. All four run a byte-for-byte identical
// algorithm, so every bridge function below shares one contract, measured against the pinned
// kernel on 3D curves, 2D curves, laws and surfaces (identical counts in all four):
//
//   - The argument is a `ContinuityRange`: a literal derivative order, not a GeomAbs_Shape.
//     It must reach OCCT as the raw integer the caller asked for. Decoding it to a GeomAbs_Shape
//     first would be silently wrong, since GeomAbs_C3 is ordinal 5 and would split at knots the
//     caller never asked about.
//   - A knot splits when `degree - multiplicity(knot) < ContinuityRange`. Range 0 short-circuits
//     to the two bracketing knots, and so does any range the whole curve already satisfies.
//   - So the useful domain is 0...degree and it saturates there: on a cubic with simple interior
//     knots, ranges 0, 1 and 2 all return just the two bracketing knots and range 3 returns every
//     knot; on a degree-5 curve nothing below 5 reaches a simple interior knot. That cap is the
//     defect #398 found on curves and #480 fixed across the rest of the family: the Swift range
//     was documented as 0...2, which on ordinary cubic geometry is every value that does nothing.
//   - A negative range throws Standard_RangeError. That one is an explicit `throw`, not a
//     *_Raise_if macro, so unlike most OCCT preconditions it survives this kernel's No_Exception
//     build (verified) and reaches the catch(...) in each bridge function below.
//
// === #403/#481: shared BSpline knot-splitting buffer contract ===
//
// Curve3D.continuityBreaks, LawFunction.knotSplitting, LawFunction.knotSplitParameters and
// Surface.knotSplitting each wrap a different OCCT *KnotSplitting analyzer
// (GeomConvert_BSplineCurveKnotSplitting, Law_BSplineKnotSplitting, and
// GeomConvert_BSplineSurfaceKnotSplitting, the last one calling this twice, once per
// parametric direction) but all reduce to the identical loop: walk the N computed split
// points, write up to maxOut of them into the caller's buffer, and report the TRUE split
// count even when writing was truncated, so a caller that came up short can retry at the
// size it was just told. #481: LawFunction.knotSplitting was the one that returned the
// written count instead, silently capping itself at its Swift caller's first-pass buffer.
//
// valueAt(i) produces split i's value (1-based, matching every *KnotSplitting class's own
// SplitValue/USplitValue/VSplitValue numbering).
template <class T, class ValueAt>
int32_t occtWriteKnotSplits(int32_t nbSplits, ValueAt valueAt, T* outValues, int32_t maxOut)
{
  int32_t count = std::min(nbSplits, maxOut);
  for (int32_t i = 0; i < count; i++)
  {
    outValues[i] = valueAt(i + 1);
  }
  return nbSplits;
}

// The parameter-valued form of the above: splitIndexAt(i) returns the underlying knot-table
// index for split i, and knotAt(index) converts that index to an actual parameter value.
template <class SplitIndexAt, class KnotAt>
int32_t occtWriteKnotSplitParams(int32_t      nbSplits,
                                 SplitIndexAt splitIndexAt,
                                 KnotAt       knotAt,
                                 double*      outParams,
                                 int32_t      maxParams)
{
  return occtWriteKnotSplits<double>(
    nbSplits,
    [&](int32_t i) { return knotAt(splitIndexAt(i)); },
    outParams,
    maxParams);
}

// === #399/#411/#487/#514/#554: conic dimension preconditions ===
//
// The dimensions a circle, ellipse, hyperbola or parabola needs in order to be that curve rather
// than a degenerate stand-in for a point or a line. Not dimension-specific: whether the conic is
// built in a plane or in space changes nothing about which radii describe one, so these four
// predicates serve both the Curve3D and the Curve2D factories.
//
// Four routes reach a conic from caller-supplied dimensions, and every one of them needs the same
// answer: the direct family (OCCTCurve3DCreate*, OCCTCurve2DCreate*, including the ArcOf* variants)
// constructing a gp_* / Geom_* / Geom2d_* object outright, the gce family (OCCTGceMake*) and the GC
// family (OCCTGCMake*, OCCTCurve3DMake*) going through an algorithm class first, and the setters
// (OCCTCurve3D{Ellipse,Hyperbola,Parabola,Circle}Set*) rewriting one dimension of a live curve.
//
// They must be checked here, in the bridge, and not left to OCCT. Most OCCT preconditions are
// written as a *_Raise_if macro, and the pinned OCCT.xcframework is a Release build, where OCCT's
// own BUILD_RELEASE_DISABLE_EXCEPTIONS (default ON) defines No_Exception and expands all of those
// macros to nothing inside OCCT's translation units. Which checks survive therefore depends on
// *where the check is written*, and the three cases behave differently (measured, #487/#514/#554):
//
//   - A macro inside OCCT's own .cxx is gone. gce_MakeElips2d(ax, 5, -3) reports gce_Done and
//     yields a live Geom2d_Ellipse whose MinorRadius() is -3; gce_MakeHypr2d(ax, 0, 0, true) and
//     gce_MakeParab2d(ax, 0) both succeed. OCCT accepts these through every route.
//   - A macro in a header the bridge includes still runs, because it is compiled in *our* TU.
//     gp_Elips/gp_Hypr/gp_Parab (and their 2d counterparts) are constexpr in the header, so
//     gp_Elips(ax, 5, -3), gp_Elips(ax, 3, 5), gp_Hypr(ax, -5, 3) and gp_Parab(ax, -2) all raise
//     and the surrounding catch already turns them into a failure.
//   - A hand-written `if (...) throw` is not a macro and survives everywhere. Geom_Ellipse's
//     setters are spelled that way, so SetMinorRadius(-3) and SetMajorRadius below the current
//     minor both raise from inside OCCT's TU.
//
// The residue those three leave is the same in every family: ZERO. It satisfies every check
// written (`minor < 0 || major < minor` is false for (0, 0)), so it is the one degenerate input
// that arrives intact by every route, and it is what these predicates exist to reject.
//
// A degenerate conic is not a harmless curve either: a zero-radius ellipse evaluates to its own
// centre at every parameter while still reporting a [0, 2pi] range, so it reads as a curve
// everywhere downstream and behaves as a point. The sharpest measured case is
// GC_MakeArcOfEllipse's two-point form, where a zero minor radius makes the ElCLib::Parameter
// inversion return NaN for both bounds: IsDone() still reports true, so the `if (!IsDone())` guard
// a bridge function would normally rely on passes, and the caller receives a live curve whose
// every evaluation is NaN.
//
// One definition each, because the alternative is what the audit found: #399 added these four to
// OCCTBridge_Curve3D.mm, #411 added a byte-equivalent occtValidCircle2dRadius to
// OCCTBridge_Geom2d.mm, and the 2D direct factories spelled the same conditions inline in six more
// places, which is how the 2D gce factories came to be skipped by both passes.
//
// Whether a *query* taking these dimensions needs the same guard is decided per site by the test
// #553 settled on: probe whether OCCT actually returns the degenerate answer. Being a read-only
// query is not the criterion, since that is exactly where a wrong answer hides quietly.
//
// Guarded, because OCCT does not answer the degenerate question (#554):
//
//   - OCCTExtremaExtPElCElips / OCCTExtremaExtPElCParab: Extrema_ExtPElC reports NbExt() == 0
//     against a (0, 0) ellipse rather than the one extremum at its centre.
//   - OCCTExtremaElCLinElips: Extrema_ExtElC reports IsParallel() whatever the line does.
//
// Not guarded, because OCCT does answer it, and neither has a channel to report a rejection
// through without widening its signature:
//
//   - OCCTElCLibValueOnEllipse evaluates the degenerate conic exactly as it is defined
//     (ElCLib::Value(1.0, gp_Elips(ax, 5, 0)) is (2.70151, 0, 0), a point on the collapsed
//     segment), and returns void.
//   - The OCCTBndLib* conic entry points return the true bounding box of the degenerate curve
//     (a tolerance-sized box at the centre for (0, 0)), and return void.

// A circle needs a positive radius. Zero collapses it to its own centre.
inline bool occtValidCircleRadius(double radius)
{
  return radius > 0;
}

// An ellipse needs both radii positive, and the minor no larger than the major, which is the
// orientation OCCT's own gp_Elips2d/gp_Elips invariant requires.
inline bool occtValidEllipseRadii(double majorR, double minorR)
{
  return majorR > 0 && minorR > 0 && minorR <= majorR;
}

// A hyperbola needs both radii positive. Unlike an ellipse it puts no ordering on them: a minor
// radius larger than the major is an ordinary hyperbola, not an inverted one.
inline bool occtValidHyperbolaRadii(double majorR, double minorR)
{
  return majorR > 0 && minorR > 0;
}

// A parabola needs a positive focal length. At zero it degenerates to a line parallel to its own
// axis of symmetry, which is gp_Parab2d's documented behaviour, not an error it reports.
inline bool occtValidParabolaFocal(double focal)
{
  return focal > 0;
}

// === #486: shared batch grid-evaluation packing/unpacking ===
//
// Curve3D, Curve2D and Surface each grew three generations of "evaluate at N parameters"
// bridge functions (v0.28/v0.29, v0.110, v0.111) that each hand-rolled their own parameter
// pack loop and their own result unpack loop. With nothing shared, the two Surface entry
// points drifted onto opposite grid layouts: OCCTSurfaceEvaluateGrid wrote v-major while
// OCCTGridEvalSurfaceD0 wrote u-major, and both header comments called their own layout
// "row-major". The duplicate spellings are gone; these helpers are what stops a future
// second spelling from re-deriving (and re-diverging on) the same two loops.

/// Copy a caller's parameter array into the 1-based NCollection_Array1 that every
/// GeomGridEval_* / Geom2dGridEval_* evaluator takes.
inline NCollection_Array1<double> occtGridEvalParams(const double* params, int32_t count)
{
  NCollection_Array1<double> arr(1, count);
  for (int32_t i = 0; i < count; i++)
  {
    arr.SetValue(i + 1, params[i]);
  }
  return arr;
}

/// THE definition of OCCTSwift's surface-grid buffer layout: **U-major**, u varying slowest and
/// v fastest. Shared by OCCTSurfaceEvaluateGrid, OCCTSurfaceEvaluateGridD1, OCCTSurfaceDrawMesh
/// and the Swift SurfaceGrid/SurfaceGridD1 types (#404). "Row-major" is ambiguous for a UV grid,
/// since either parameter can be the row, so the index lives here in code instead of being
/// re-spelled in prose at each call site.
inline int32_t occtSurfaceGridIndex(int32_t iu, int32_t iv, int32_t vCount)
{
  return iu * vCount + iv;
}

/// THE definition of the i-th of `count` uniformly spaced parameters across `[lo, hi]`.
///
/// The whole content of this function is the divisor. `count - 1` is the number of *intervals*,
/// which is the right spacing for two or more samples and a division by zero for one, and a
/// single sample is a legitimate request: it means the low end of the range, the degenerate
/// interval. Every sampling loop in this file needs that guard, and #620 is what happens when one
/// of them is written without it: OCCTSurfaceDrawMesh divided by `count - 1` bare, so it had to
/// reject `count == 1` to avoid handing NaN to Geom_Surface::D0, which does not throw on NaN but
/// returns NaN coordinates. The bound that cost the caller was never OCCT's; it was this
/// expression's. It is written once here so no future loop can re-derive the version without the
/// guard, which is exactly how DrawGrid and DrawMesh came to disagree in the commit that
/// introduced both of them.
///
/// Not every `count > 1 ? ... : ...` in the bridge is this function. OCCTGeomFillCoonsPatchEval's
/// pair reads `(evalU > 1) ? (double)i / (evalU - 1) : 0.5`, its single-sample answer is the
/// patch MIDPOINT, not the low end, so it is a different contract that happens to share a shape.
/// Check the else-branch before folding a site in here.
inline double occtUniformParameter(double lo, double hi, int32_t index, int32_t count)
{
  return lo + (hi - lo) * index / (count > 1 ? (count - 1) : 1);
}

// === #501: GCPnts arc-length samplers can return more points than were asked for ===
//
// GCPnts_UniformAbscissa::initialize sizes its own parameter array at `nbPoints + 5` and lets the
// arc-length walk fill it as far as it runs, so NbPoints() is not bounded by the requested count.
// GCPnts_QuasiUniformAbscissa inherits that for every curve which is neither Bezier nor BSpline,
// because it forwards to GCPnts_UniformAbscissa for those.
//
// Measured on an ellipse with major radius 1e6 and minor radius 1e-3: the walk lands ~1.6e-8 in
// parameter short of the end, which is far outside the sampler's own epsilon (Resolution(1e-7),
// about 1e-13 there), so it takes one more step and snaps that step to the end parameter. 22 of 59
// point counts overshoot by exactly one. Every bridge function here is handed a buffer sized from
// the count the caller asked for, so writing NbPoints() values was a heap write past the end.
// Scripts/repro/501-quasiuniform-buffer-overflow reproduces it against the shipped functions.
//
// Clamping alone is not enough: the surplus point *is* the curve's end parameter, so dropping the
// tail drops the end of the curve. Keep the first `capacity - 1` samples and the sampler's own last
// one, which is what OCCTGCPntsQuasiUniform (the only member of the family that already clamped)
// was silently getting wrong.
//
// === #2977: carried patch `0018` moved the threshold, it did not close the hole ===
//
// `0018` adds a second acceptance test to the walk's end condition: a step is also the end when it
// is within `theTol` of the end **in 3D**, not only within the parametric epsilon. The ellipse
// above stops overshooting under that, and #501's sixteen counts therefore do not reach the
// surplus-point path any more on the pinned kernel.
//
// The hole is still open on a larger curve, because the same relative shortfall is a larger 3D
// distance. Re-measured 2026-10-02 against `v4.0.0-kernel.3`, both samplers, 2D and 3D:
//
//   1e6 x 1e-3 ellipse, counts 2..60 and the test's sixteen   no overshoot
//   1e6 x 1e-2, 1e-4, 1e-6 ellipses                           no overshoot
//   degenerate-aspect 4-pole Bezier, 2D and 3D, 2..60         no overshoot
//   1e8 x 0.1 ellipse                                         OVERSHOOTS, by one
//   1e10 x 10 ellipse                                         OVERSHOOTS, by one
//
// The surplus point is the end parameter exactly, and the one before it is about 5.4e-8 short of
// it, which is #501's shape unchanged. Both samplers agree on every row, so the 2D uniform path is
// not an odd one out and #501's own quasi-uniform reproducer behaves the same way.
// Scripts/repro/2977-uniformabscissa-no-overshoot/ holds the probes and the transcript, including
// one that confirms `0018` is in the pinned asset behaviourally, since the patch adds no symbol for
// `check-pinned-asset-patches.py` to find.
//
// So both helpers are live, and the regression tests are pointed at an input that reaches them.

/// How many of a GCPnts sampler's `nbPoints` samples fit in a buffer of `capacity` slots.
inline int32_t occtSamplerKept(int32_t nbPoints, int32_t capacity)
{
  return std::min(nbPoints, std::max(capacity, 0));
}

/// The 1-based sampler index feeding output slot `slot`, given `kept` of `nbPoints` samples fit.
/// Identity while everything fits; otherwise the final slot takes the sampler's last point so a
/// clamped distribution still spans the whole curve.
inline int32_t occtSamplerIndex(int32_t slot, int32_t kept, int32_t nbPoints)
{
  return (slot == kept - 1) ? nbPoints : slot + 1;
}

/// The point-count precondition every GCPnts_UniformAbscissa / GCPnts_QuasiUniformAbscissa entry
/// point has to apply itself. Both classes document (and `Raise_if`) `nbPoints >= 2`, but the
/// pinned kernel is a Release build, where OCCT defines No_Exception and every `*_Raise_if`
/// compiles to nothing (see #487). Below 2 the algorithms do not fail cleanly:
/// GCPnts_QuasiUniformAbscissa(bezier_or_bspline, 0) builds an NCollection_HArray1 with the empty
/// range (1, 0) and then writes element 1 of it, an out-of-bounds store that SIGSEGVs (measured on
/// a 4-pole Bezier, an all-coincident-pole Bezier and an 8-point BSpline fit); on an ellipse the
/// same call reports IsDone() with five points for a request of zero.
inline bool occtValidSampleCount(int32_t nbPoints)
{
  return nbPoints >= 2;
}

/// The parameter-range precondition every ranged arc-length entry point has to apply itself:
/// both bounds finite. `GCPnts_AbscissaPoint::Length(adaptor, u1, u2)` does not check, and what a
/// non-finite bound produces is curve-type dependent, so without this the "nil means the
/// computation failed" contract of Curve3D/Curve2D.length(from:to:) held only for some curves.
///
/// Measured on the pinned kernel (Scripts/repro/548-nonfinite-length-bounds/): on a line, a
/// segment, a circle and a Bezier a NaN bound propagates to NaN, which the `l >= 0` guard reads
/// as failure -- but on a 5-point interpolated BSpline `length(from: f, to: .nan)` returned 0
/// (the encoding of a genuine zero-width interval) and `length(from: .nan, to: l)` returned the
/// curve's entire length, indistinguishable from a valid measurement. An infinite bound is worse:
/// on the line, segment and circle it returns +inf, which passes `l >= 0` and reaches the caller.
///
/// The mechanism is not the domain clamping #477 describes. Curves with more than one GeomAbs_CN
/// interval take GCPnts_AbscissaPoint::length's `GCPnts_AbsComposite` branch, which reduces the
/// caller's bounds with `std::min`/`std::max`. Those return their *first* argument when the
/// comparison is false, so `std::min(u, NaN) == std::max(u, NaN) == u` while
/// `std::min(NaN, u) == std::max(NaN, u) == NaN`: a NaN upper bound collapses the interval to
/// [u1, u1] and measures 0, and a NaN lower bound makes both bounds NaN, which turns every
/// per-span skip test (`aTI(i) > aUU2`, `aTI(i+1) < aUU1`) false and integrates every span in
/// full. Single-span curves take the branches that propagate NaN instead, which is the only
/// reason the existing parity test (built on a segment) passed. #548.
inline bool occtValidParameterRange(double u1, double u2)
{
  return std::isfinite(u1) && std::isfinite(u2);
}

/// The vector precondition for a prism or extrusion (#3100): all three components finite, and a
/// squared magnitude that is finite and nonzero.
///
/// `BRepPrimAPI_MakePrism` and the `gp_Dir` it builds from a direction answer a NaN, an infinity, a
/// zero vector or a vector whose squared magnitude over- or underflows with a shape instead of a
/// refusal, and the first call that walks that shape never returns: `BRepCheck_Edge::InContext`
/// spins in `Geom_TrimmedCurve::SetTrim`. Measured on the released kernel, one process per input:
/// the squared magnitude underflows to zero at about 1.5e-162 (1e-160 builds, 1e-162 spins) and
/// overflows to infinity at about 1.34e154 (1e154 builds, 1e155 spins). Everything between, which
/// is every vector a caller means, passes. The test is on the squared magnitude and not on a chosen
/// length because the squared magnitude is the quantity OCCT computes first.
inline bool occtIsUsableVector(double x, double y, double z)
{
  if (!std::isfinite(x) || !std::isfinite(y) || !std::isfinite(z))
    return false;
  const double squared = x * x + y * y + z * z;
  return std::isfinite(squared) && squared > 0.0;
}

/// The angle precondition for a revolution or a draft (#3100): finite.
///
/// `BRepSweep_Revol`'s constructor never returns for an infinite angle, `BRepFeat_MakeDPrism` and
/// `BRepFeat_MakeRevol` never return for a NaN one (`BRepFill_Evolved::PrepareProfile` and
/// `BRepLib::FindValidRange` spin), and `BRepPrimAPI_MakeRevol` answers a NaN with an invalid
/// shape. Any finite angle, a zero one and a full turn included, is left to OCCT.
inline bool occtIsUsableAngle(double angle)
{
  return std::isfinite(angle);
}

/// The rotation step, in radians, between consecutive copies of a circular pattern (#3356).
///
/// `angle` is the TOTAL angle the pattern spans and `count` includes the original, so a partial
/// angle puts the last copy AT `angle`: `count - 1` steps of `angle / (count - 1)`. This is the
/// convention of every parametric CAD polar pattern (FreeCAD's PolarPattern, SolidWorks and
/// Fusion's circular pattern), and what the Swift doc comment promised; OCCT itself has no
/// circular-pattern algorithm for a call site to follow.
///
/// A full circle is the one place the step is `2 pi / count`, because copy `count` would land on
/// the original: `angle == 0` means a full turn, and so does an explicit `+-2 pi`, which is what
/// callers passing the span literally got before this helper and still get (no coincident
/// duplicate). A single copy has no step to take.
///
/// Shared by `OCCTShapeCircularPattern` (Transform.mm) and `OCCTShapeHistoryFromCircularPattern`
/// (Boolean.mm), per `okf/policies/helper-placement-by-reach.md`.
inline double occtCircularPatternStep(double angle, int32_t count)
{
  if (count < 1)
    return 0.0;
  const double aFullTurn = 2.0 * M_PI;
  if (angle == 0.0)
    return aFullTurn / count;
  if (std::fabs(std::fabs(angle) - aFullTurn) <= 1e-9)
    return std::copysign(aFullTurn, angle) / count;
  return count > 1 ? angle / (count - 1) : 0.0;
}

/// The largest sweep angle, in radians, a revolve builder is handed (#3109): `1e4`, about 1591
/// turns.
///
/// A finite angle is not a safe one. Every revolve builder runs for a time proportional to the
/// angle, because the sweep walks the turns, and none of them stops itself. Measured on the
/// released kernel, one process per input, killed at 8 s (`Scripts/repro/3109/`): `Shape.revolve`,
/// `revolved(angle:)` and the three `localRevolution` forms return in 1.6 s at 1e9 and never
/// return from 1e10; `Shape.revolution(meridian:)` costs about 8 microseconds a radian, 4 s at
/// 5e5, and from 1e6 is killed by the OS (status 137, then SIGSEGV from 1e9); the revolved
/// feature, which takes degrees, never returns from 1e12 degrees. A negative angle costs the same.
/// At the bound the slowest builder returns in 0.04 s. A sweep past one turn only repeats
/// the first, so no angle a caller means is refused: 0, 1e-12, -1, pi, 2 pi and multiples of 2 pi
/// up to this bound reach OCCT unchanged.
inline constexpr double occtMaxRevolveAngle = 1e4;

/// The angle precondition for a revolve builder (#3109): finite and no larger than
/// `occtMaxRevolveAngle` in magnitude, in radians. A builder taking degrees converts first.
inline bool occtIsUsableRevolveAngle(double angleRadians)
{
  return std::isfinite(angleRadians) && std::fabs(angleRadians) <= occtMaxRevolveAngle;
}

/// The axis precondition for a revolution (#3100, #3113): a finite origin and a usable direction.
///
/// A NaN, infinite, zero or overflowing direction made `BRepPrimAPI_MakeRevol` (shape overload),
/// `LocOpe_Revol` and `LocOpe_RevolutionForm` never return, and made the other revolve builders
/// answer a shape as if the revolution had been made: `BRepFeat_MakeRevol::PerformThruAll` handed
/// back the original shape, a silent no-op reported as success. Measured one process per input:
/// unit axes, a tilted axis and axes of length 1e-6 and 1e6 pass and build exactly what they did
/// before.
inline bool occtIsUsableAxis(double ox, double oy, double oz, double dx, double dy, double dz)
{
  return std::isfinite(ox) && std::isfinite(oy) && std::isfinite(oz)
         && occtIsUsableVector(dx, dy, dz);
}

/// A frame whose origin and three axes are all finite (#3368).
///
/// `BRepFill::Axe` leaves its `gp_Ax3` with a NaN X direction when no profile vertex has a minimum
/// distance to the spine (a profile through the centre of a circular spine: every point of the
/// circle is equally near, the extremum search finds no minimum, and the tangent stays the zero
/// vector `gp_Ax3(Loc, Normal, Tang)` is then built from). `gp_Ax3`'s constructor does not check
/// (this kernel is built Release, okf/policies/occt-validation-is-compiled-out.md), and
/// `BRepFill_Evolved::PrepareProfile` then transforms the profile by the NaN frame:
/// `GeomProjLib::ProjectOnPlane` builds a `Geom_TrimmedCurve` with NaN bounds, whose `SetTrim`
/// reverses forever (`!(U1 < U2)` is true for NaN, and `Reverse()` calls `SetTrim` again with the
/// still-NaN reversed bounds). Same loop, same place, as the #3100 draft-prism hang.
///
/// A caller-supplied frame (`BRepFill_Evolved::Perform`'s `AxeProf`) reaches the same loop through
/// `gp_Dir`s built from NaN or parallel vectors, so it is checked with this too.
inline bool occtIsFiniteFrame(const gp_Ax3& frame)
{
  const gp_Pnt& o = frame.Location();
  const gp_Dir& x = frame.XDirection();
  const gp_Dir& y = frame.YDirection();
  const gp_Dir& z = frame.Direction();
  return std::isfinite(o.X()) && std::isfinite(o.Y()) && std::isfinite(o.Z())
         && std::isfinite(x.X()) && std::isfinite(x.Y()) && std::isfinite(x.Z())
         && std::isfinite(y.X()) && std::isfinite(y.Y()) && std::isfinite(y.Z())
         && std::isfinite(z.X()) && std::isfinite(z.Y()) && std::isfinite(z.Z());
}

/// Whether a shape built by an evolved/sweep builder has at least one face (#3368).
///
/// `BRepFill_Evolved` and `BRepFill_AdvancedEvolved` report done with an empty compound when the
/// profile offsets the spine to nothing (a lateral offset at or past the spine's inradius) or lies
/// in the spine's own plane. That is no sweep, and `isValid` accepts it, so it reads as a result.
/// Same shape of failure as #3061 and #726.
inline bool occtHasFaces(const TopoDS_Shape& shape)
{
  return !shape.IsNull() && TopExp_Explorer(shape, TopAbs_FACE).More();
}

/// The deflection precondition every `GCPnts_TangentialDeflection` entry point has to apply itself.
/// `GCPnts_TangentialDeflection::initialize` opens with
/// `Standard_ConstructionError_Raise_if(theCurvatureDeflection < Precision::Confusion() ||
/// theAngularDeflection < Precision::Angular(), ...)` (GCPnts_TangentialDeflection.cxx:395), and
/// this kernel is built Release, which defines No_Exception and empties every `*_Raise_if` in a
/// `.cxx` (okf/policies/occt-validation-is-compiled-out.md). Same class of gap as
/// `occtValidSampleCount` above, on a different sampler.
///
/// Measured on the pinned v4.0.0-kernel.2 asset (Scripts/repro/2801-sweep-convert, modes 61-62): on
/// a half-circle edge, `(angular = 0.1, curvature = 0, minPoints = 2)` reported
/// `NbPoints() == 1000001` where a valid request gives 33, stopped only by an internal 1e6 cap, and
/// the bridge's own `maxPoints` truncation then handed Swift the first 10,000 of them, which cover
/// 1.00% of the arc with no error signal. `curvature = 1e-12` does the same. #2861.
///
/// Spelled as a conjunction of `>=` so a NaN deflection refuses rather than passing two `<` tests
/// that are both false on NaN. A negative deflection gives `NbPoints() == 2`, degenerate rather
/// than misleading, and is refused here too because that is what the kernel's own check refused.
inline bool occtValidTangentialDeflection(double angularDeflection, double curvatureDeflection)
{
  return curvatureDeflection >= Precision::Confusion() && angularDeflection >= Precision::Angular();
}

/// The linear-deflection precondition every `BRepMesh_IncrementalMesh` entry point has to apply
/// itself. A different consumer and a different bound from `occtValidTangentialDeflection` above,
/// which is the adaptive curve sampler's; the two share an argument in one bridge function and
/// nothing else (#2879).
///
/// **The bound is `Precision::Confusion()` (1e-7), and it is OCCT's, not ours.** Three of OCCT's
/// own callers apply it to an absolute linear deflection, and the kernel itself enforces it
/// (okf/policies/follow-occt-callers.md):
///
///   - `MeshTest.cxx:208`, the `incmesh` DRAW command, parsing its `LinDefl` argument:
///     `aMeshParams.Deflection = std::max(Draw::Atof(...), Precision::Confusion());`
///   - `MeshTest.cxx:199`, the same command's `-di` (interior deflection), which *refuses*
///     rather than clamping: `if (aVal <= Precision::Confusion()) { "Syntax error"; return 1; }`
///   - `Prs3d.hxx:71`, reached from `StdPrs_ToolTriangulatedShape::GetDeflection`, which is the
///     AIS presentation path: `std::max(aDiag.maxComp() * theDeviationCoefficient * 4.0,
///     Precision::Confusion())`. Note what the bounding box is for there: it *derives* an absolute
///     deflection from a relative coefficient. It does not floor an absolute one, so a
///     bounding-box-derived floor is not a shape any OCCT caller applies to this argument.
///   - `BRepMesh_IncrementalMesh::initParameters` (`BRepMesh_IncrementalMesh.hxx:81`) throws
///     `Standard_NumericError` on `myParameters.Deflection < Precision::Confusion()`.
///
/// **That last one is a literal `throw` in an inline header function, so unlike the `*_Raise_if`
/// family it does survive into the pinned kernel** (okf/policies/occt-validation-is-compiled-out.md
/// covers the distinction). Measured on the pinned `v4.0.0-kernel.3` asset, on a radius-10 cylinder
/// (`Scripts/repro/2879/`): 0.0, -1.0, 1e-12 and 9e-8 all throw from `initParameters` in under a
/// second, and the bridge's own `catch` already turns that into the site's refusal.
///
/// **NaN is the value that gets through, and it is why this guard exists.** `NaN < x` is false, so
/// `initParameters` accepts NaN, and so does every one of the three callers above: `std::max(NaN,
/// Precision::Confusion())` returns NaN. On the same cylinder, NaN did not return in ten minutes.
/// Spelled as `>=` so NaN takes the refusing branch, the same spelling and the same reason as
/// `occtValidTangentialDeflection`. This is not a divergence from OCCT's bound; it is that bound
/// applied to a value OCCT's own `<` test cannot place on either side of it.
///
/// **A small deflection is expensive, not invalid, and is deliberately not refused here.** On that
/// cylinder the same probe measured 1e-4 in 1 s (3,978 nodes), 1e-5 in 5 s (12,570), 1e-6 in 72 s
/// (39,742) and the floor value itself, 1e-7, in 92 s (88,862). It terminates; it is slow. And
/// 1e-7 is the value `incmesh` clamps *to*, so refusing it would be inventing a bound OCCT does
/// not have. Callers who need a cheap mesh choose the deflection, exactly as they do in `incmesh`.
inline bool occtValidMeshDeflection(double linearDeflection)
{
  return linearDeflection >= Precision::Confusion();
}

/// The angular-deflection precondition every `BRepMesh_IncrementalMesh` entry point has to apply
/// itself: the same hole as `occtValidMeshDeflection` above, one field along, at the same call
/// (#2900).
///
/// `BRepMesh_IncrementalMesh::initParameters` (`BRepMesh_IncrementalMesh.hxx:99`) tests the angle
/// exactly as it tests the linear value, `myParameters.Angle < Precision::Angular()`, and throws
/// `Standard_NumericError`. That is a literal `throw` in an inline header function, so
/// `No_Exception` does not remove it (`okf/policies/occt-validation-is-compiled-out.md`) and the
/// refusal for an ordinary too-small angle is live. `NaN < x` is false, so NaN alone walks past it.
///
/// **Measured on the pinned `v4.0.0-kernel.3` asset** (`Scripts/repro/2900/`), 36 cases over a
/// radius-10 cylinder and a 10x5x3 box, through both the 4-argument constructor and the
/// `IMeshTools_Parameters` one. `0.0`, `-1.0` and `9e-13` throw from `initParameters` in under a
/// second on both shapes and through both constructors, leaving no triangulation, and the bridge's
/// own `catch` already turns that into the site's refusal. **NaN is the value that gets through**,
/// and unlike the linear case it does not hang: it returns in about a second with `IsDone() == 1`,
/// no status flag, and a mesh. The mesh is the wrong one. Every comparison against a NaN angle is
/// false, so the angular criterion never asks for a subdivision, and the result is the coarsest
/// tessellation the linear rule alone will accept. On the cylinder with a linear deflection of
/// 10.0, where the angle is the criterion that decides:
///
///   angle    nodes   triangles
///   0.05       254         248
///   0.2        254         248
///   0.5        106         100
///   1.0         54          48
///   NaN         18          12
///
/// Eighteen nodes for a cylinder, returned as a measurement of the shape with no error signal,
/// which is the #726 shape rather than #2879's hang. Spelled as `>=` so NaN takes the refusing
/// branch, the same spelling and the same reason as `occtValidMeshDeflection`.
///
/// **Three call sites, not the five the linear guard has.** `OCCTShapeCreateMesh`,
/// `OCCTShapeCreateMeshWithParams` and `OCCTShapeIncrementalMeshProgress` take the angle straight
/// from the caller. The two presentation sites that read `Prs3d_Drawer::DeviationAngle()` do not
/// need it and deliberately do not call it: that accessor is
/// `myDeviationAngle > 0.0 ? myDeviationAngle : (link ? link->DeviationAngle() : 20 deg)`
/// (`Prs3d_Drawer.hxx:243-248`), a test NaN fails in the safe direction, so the drawer answers
/// 20 degrees for NaN, zero and negative alike. Measured: a NaN on the drawer produces the
/// ordinary 24-vertex box mesh, not a degraded one. #2900 named those two sites from a reading of
/// `SetDeviationAngle`, and the measurement closed them.
///
/// **`AngleInterior` deliberately gets no guard of its own.** `initParameters` *rewrites* a
/// sub-threshold interior angle to `2.0 * Angle` rather than refusing it, so a NaN `Angle` would
/// propagate into it by arithmetic; guarding `Angle` is what closes that, and the probe confirms
/// `AngleInterior` is NaN in exactly the cases `Angle` is. In the other direction a NaN
/// `AngleInterior` cannot reach the kernel from Swift at all: `OCCTShapeCreateMeshWithParams` sets
/// it through `params.angleInterior > 0 ? ... : params.angle`, a test NaN fails, and it is the
/// only bridge site that sets the field. Measured anyway, with `Angle` held at 0.5: a NaN
/// `AngleInterior` that does reach `initParameters` changes neither the node count nor the triangle
/// count on either fixture.
inline bool occtValidMeshAngle(double angularDeflection)
{
  return angularDeflection >= Precision::Angular();
}

// === #603: one Gauss quadrature is not enough to measure an arc ===
//
// `CPnts_AbscissaPoint::Length` integrates |C'(u)| with a SINGLE fixed-order Gauss rule over the
// whole range it is handed -- order 10 for a conic, 5 for a parabola, 2*Degree for a Bezier.
// #477 moved this family onto `GCPnts_AbscissaPoint::Length`, which splits at the GeomAbs_CN
// interval boundaries first, so a multi-span BSpline gets one rule per span. That helps only as
// far as the curve happens to have spans: a conic has exactly one, so the rule still has to cover
// the whole domain in one go, and it cannot.
//
// Measured against a 16-point composite Gauss-Legendre quadrature of |C'(u)| over 40,000 panels,
// cross-checked against a Richardson-extrapolated chord sum (Scripts/repro/603-single-span-
// quadrature/). Every one of these is the WHOLE curve, measured through the shipped bridge:
//
//   curve                          kernel        truth      error
//   ellipse 8 x 3                36.489427    36.366863    +0.337%
//   ellipse 10 x 1               41.243158    40.639742    +1.485%
//   ellipse 1 x 0.05              4.089251     4.019426    +1.737%
//   parabola f=3 over [-100,100] 1638.523403  1690.708712  -3.087%
//   hyperbola 5/2 over [-4,4]    285.669841   285.479769   +0.067%
//   Bezier degree 3, whipping    48.124451    48.215370    -0.189%
//   circle r=5                   31.415927    31.415927     exact  (length-parametrized)
//   line                             exact       exact      exact  (length-parametrized)
//
// It is not a conic defect and not a single-span defect either: the SAME rule is what GCPnts
// applies per span, so a 5-point interpolated BSpline (4 spans) is 6.0e-5 out and a 40-point one
// 1.5e-6. Sub-ranges of a bad curve are accurate -- the 8 x 3 ellipse is exact to 1e-14 over
// [0, pi/2] -- because the error is set by how much |C'| varies across ONE integration interval,
// not by the curve's type.
//
// The fix WAS to keep subdividing until it stopped mattering: measure each GeomAbs_CN interval,
// then the same interval halved, quartered, and so on until two successive levels agreed to 1e-9
// relative. That loop is retired as of the v4.0.0-kernel.1 repin (#603, #1690), because carried
// patch 0021 fixes the same errors in the kernel: it replaces CPnts' math_GaussSingleIntegration
// with an adaptive rule, so one span is already accurate.
//
// The paragraphs above are kept because they describe the DEFECT, which is what a reader needs to
// understand why 0021 exists and why this file once carried a loop. The costs the loop used to
// add (an 8 x 3 ellipse 0.11 us -> 3.5 us, a 40-span BSpline 17 us -> 95 us, a 200-span one
// 89 us -> 452 us, roughly 5x) are now not paid at all.
//
// Retired on measurement, not on reasoning. The loop was instrumented to report any convergence
// past n=2 or any exhaustion, and the full suite run: 6,384 tests, zero reports. It always
// agreed on its first comparison, on every curve the tree covers.

/// One quadrature over [lo, hi]. A curve with a single GeomAbs_CN interval goes through GCPnts so
/// the length-parametrized closed forms (line, circle, 2-pole Bezier/BSpline) are kept exactly; a
/// composite curve cannot be any of those (GCPnts tests the interval count first), and calling
/// GCPnts per piece would only re-derive the whole interval array on each call before delegating
/// to CPnts for the one interval the piece lies in, so it is called directly.
template <class TheAdaptor>
inline double occtArcQuadrature(const TheAdaptor& adaptor, double lo, double hi, bool singleSpan)
{
  return singleSpan ? GCPnts_AbscissaPoint::Length(adaptor, lo, hi)
                    : CPnts_AbscissaPoint::Length(adaptor, lo, hi);
}

/// The length of ONE GeomAbs_CN interval's [lo, hi]. `pieces` reports the subdivision the inverse
/// should re-walk, so the measurement and its inverse are built out of the same quadratures rather
/// than merely aiming at the same number.
///
/// RETIRED at the v4.0.0-kernel.1 repin (#603, #1690): this ran an adaptive subdivision loop,
/// doubling `n` until two successive sums agreed to 1e-9 relative. It was a mitigation
/// for a kernel defect the pinned kernel no longer has. Carried patch `0021` replaces
/// `math_GaussSingleIntegration` in CPnts with an adaptive rule, so a single span is already
/// accurate and the loop's test passed on its first comparison every time.
///
/// Measured rather than argued, twice. `Scripts/repro/1690-arc-quadrature-redundancy/` put the
/// single span within 1.6e-14 relative of an independent Simpson ground truth on an ellipse,
/// against a tolerance of 1e-9. Then the loop was instrumented to report any convergence past
/// n=2 or any exhaustion, and the FULL suite was run: **6,384 tests, zero reports**, across the
/// ellipse, parabola, hyperbola, whipping Bezier and multi-span interpolated BSpline that
/// `Issue603SingleSpanQuadratureTests` covers, plus every other curve the tree touches.
///
/// `pieces` is now always 1, so `occtAdaptorParameterAtLength` hands its whole interval to
/// GCPnts_AbscissaPoint instead of a half. That is the only behaviour this retirement changes, and
/// the arc-length and parameter-at-length suites pass either way.
template <class TheAdaptor>
inline double occtArcConvergedLength(const TheAdaptor& adaptor,
                                     double            lo,
                                     double            hi,
                                     bool              singleSpan,
                                     int&              pieces)
{
  pieces = 1;
  return occtArcQuadrature(adaptor, lo, hi, singleSpan);
}

/// Fill `bounds` (sized 1..count+1) with the adaptor's GeomAbs_CN interval boundaries, or with its
/// own parameter range when `count` is 1 -- so a caller can walk "the intervals" uniformly without
/// branching on whether the curve has more than one.
template <class TheAdaptor>
inline void occtArcIntervals(const TheAdaptor& adaptor, int count, TColStd_Array1OfReal& bounds)
{
  if (count > 1)
  {
    adaptor.Intervals(bounds, GeomAbs_CN);
  }
  else
  {
    bounds(1) = adaptor.FirstParameter();
    bounds(2) = adaptor.LastParameter();
  }
}

/// The arc length of [u1, u2], subdivided per GeomAbs_CN interval until it converges. Bounds may
/// be given in either order; a range that misses the curve's intervals measures 0, exactly as
/// GCPnts' own composite branch does. Callers keep their own try/catch and null checks.
template <class TheAdaptor>
inline double occtAdaptorArcLength(const TheAdaptor& adaptor, double u1, double u2)
{
  const double lo = std::min(u1, u2), hi = std::max(u1, u2);
  if (!(hi > lo))
    return 0.0;

  const int intervals = adaptor.NbIntervals(GeomAbs_CN);
  int       pieces    = 0;
  if (intervals <= 1)
    return occtArcConvergedLength(adaptor, lo, hi, true, pieces);

  TColStd_Array1OfReal bounds(1, intervals + 1);
  adaptor.Intervals(bounds, GeomAbs_CN);
  double total = 0.0;
  for (int i = 1; i <= intervals; ++i)
  {
    const double pieceLo = std::max(bounds(i), lo), pieceHi = std::min(bounds(i + 1), hi);
    if (pieceHi > pieceLo)
    {
      total += occtArcConvergedLength(adaptor, pieceLo, pieceHi, false, pieces);
    }
  }
  return total;
}

/// Walk `abscissa` of arc length from `u0` (backwards when it is negative) using the same
/// subdivision occtAdaptorArcLength measures with, and hand the final sub-piece -- narrow enough
/// that its single quadrature has converged -- to the kernel's own root finder. Returns false when
/// the travel runs off the end of the curve.
///
/// Without this the fix above would break a pairing that used to hold: the kernel's solver inverts
/// the very quadrature this replaces (`CPnts_MyRootFunction::Value` is one Gauss rule over
/// [u0, X]), so today `parameterAtLength(length)` lands exactly on the last parameter -- both
/// sides wrong by the same 0.337%. Make only the length accurate and it stops landing there: on
/// an 8 x 3 ellipse the solver answers 6.2438 for a target of 36.3669, 0.33% short in arc, and on
/// a 10 x 1 ellipse 6.0358 for 40.6397, 1.0% short. Measured the same way, this walk lands within
/// 2e-13 on every fixture, at every fraction of the length.
template <class TheAdaptor>
inline bool occtArcWalkToLength(const TheAdaptor& adaptor,
                                double            abscissa,
                                double            u0,
                                double&           parameter)
{
  if (!std::isfinite(abscissa) || !std::isfinite(u0))
    return false;
  if (abscissa == 0.0)
  {
    parameter = u0;
    return true;
  }

  const bool   backwards = abscissa < 0.0;
  const double want      = std::abs(abscissa);
  const double first = adaptor.FirstParameter(), last = adaptor.LastParameter();
  const int    intervals  = adaptor.NbIntervals(GeomAbs_CN);
  const bool   singleSpan = intervals <= 1;
  const int    count      = singleSpan ? 1 : intervals;

  TColStd_Array1OfReal bounds(1, count + 1);
  occtArcIntervals(adaptor, count, bounds);

  double walked = 0.0;
  for (int k = 0; k < count; ++k)
  {
    const int    i  = backwards ? count - k : k + 1;
    const double lo = std::max(bounds(i), backwards ? first : u0);
    const double hi = std::min(bounds(i + 1), backwards ? u0 : last);
    if (!(hi > lo))
      continue;

    int          pieces = 0;
    const double whole  = occtArcConvergedLength(adaptor, lo, hi, singleSpan, pieces);
    if (walked + whole < want)
    {
      walked += whole;
      continue;
    }

    // Inside this interval: re-walk the very pieces its converged length was summed from, so
    // the running total is the same arithmetic and cannot drift away from it.
    const double h = (hi - lo) / pieces;
    for (int j = 0; j < pieces; ++j)
    {
      const double pieceLo = backwards ? hi - (j + 1) * h : lo + j * h;
      const double pieceHi = backwards ? hi - j * h : lo + (j + 1) * h;
      const double piece   = occtArcQuadrature(adaptor, pieceLo, pieceHi, singleSpan);
      // The last piece is always taken: `want` cannot exceed `whole` here, so only the
      // rounding of the running sum can leave it fractionally short of this piece's end.
      if (walked + piece < want && j + 1 < pieces)
      {
        walked += piece;
        continue;
      }
      const double         rest = want - walked;
      GCPnts_AbscissaPoint solver(adaptor, backwards ? -rest : rest, backwards ? pieceHi : pieceLo);
      if (!solver.IsDone())
        return false;
      parameter = solver.Parameter();
      return true;
    }
    walked += whole;
  }
  return false;
}

/// The one "parameter at arc length" every entry point makes: the accurate walk when the travel
/// lands on the curve, and the kernel solver otherwise. The fallback is deliberate -- asked for
/// more length than a curve has, the solver reports a parameter outside the curve's own domain
/// (12.566 on an ellipse bounded by 2*pi) yet reports IsDone, and turning that into a failure is
/// a contract change #603 has no measurement to justify.
///
/// #3034: a distance or start that is not finite is refused here, before either solver, so every
/// caller (Curve2D, Curve3D, the shape-edge entry points, the composite curves) answers it the same
/// way. It used to depend on curve and sign: +infinity came back as an infinite "parameter" on a
/// segment, a circle and an infinite line and as a failure on a BSpline and a Bezier, while
/// -infinity and NaN always failed. The Swift 2D doc says the same for `length(from:to:)` (#548).
template <class TheAdaptor>
inline bool occtAdaptorParameterAtLength(const TheAdaptor& adaptor,
                                         double            abscissa,
                                         double            u0,
                                         double&           parameter)
{
  if (!std::isfinite(abscissa) || !std::isfinite(u0))
    return false;
  if (occtArcWalkToLength(adaptor, abscissa, u0, parameter))
    return true;
  GCPnts_AbscissaPoint solver(adaptor, abscissa, u0);
  if (!solver.IsDone())
    return false;
  parameter = solver.Parameter();
  return true;
}

// === #600: what a ranged arc length measures when the range reaches outside the domain ===
//
// One rule, applied here rather than left to whichever GCPnts branch the curve's type happens to
// take: **a ranged arc length measures the part of the requested range that lies on the curve.**
// A curve whose parameter domain covers a whole period exists at every parameter, so for those the
// whole range lies on the curve and a range longer than the period winds round it again.
//
// GCPnts confines the range to the curve only in its `GCPnts_AbsComposite` branch (it intersects
// the range with each GeomAbs_CN interval), so before this the answer was an accident of span
// count. Measured on the pinned kernel over [f, l + span], one domain width past the end
// (Scripts/repro/600-out-of-domain-length/):
//
//   curve                        was          now      why
//   segment, 10 long             20           10       the line stops at the trim
//   Bezier, 122.14 long          1002.29      122.14   extrapolated its polynomial past the poles
//   arc, half a circle           31.42        15.71    left the arc and finished the basis circle
//   multi-span BSpline           528.75       528.75   already confined
//   circle                       62.83        62.83    two turns, and it really does travel them
//   periodic BSpline, one period 548.51       1097.02  dropped the second winding silently
//
// The periodic BSpline is the case that makes "confine unless periodic" insufficient on its own:
// it is periodic *and* composite, so GCPnts confined it to one period and returned less than was
// asked for. Winding has to be computed here (whole turns times one period's length, plus the
// remainder wrapped into the domain) rather than delegated.
//
// `IsPeriodic()` alone is not the test: a `Geom_TrimmedCurve` over half a circle reports
// IsPeriodic() == true with Period() == 2*pi, because it inherits the basis curve's periodicity.
// Its domain covers half a period, and measuring past the trim means measuring a curve the caller
// trimmed away, so the domain must cover a whole period before the range is allowed to wind.

template <class TheAdaptor>
inline bool occtAdaptorWindsPeriodically(const TheAdaptor& adaptor)
{
  if (!adaptor.IsPeriodic())
    return false;
  const double period = adaptor.Period();
  if (!(period > 0))
    return false;
  const double span = adaptor.LastParameter() - adaptor.FirstParameter();
  return span >= period * (1.0 - 1e-9);
}

/// Clamp `u1`/`u2` into the adaptor's own parameter range, preserving their order (so a caller
/// that raises on a reversed range still sees one). Used for curves that do not wind.
template <class TheAdaptor>
inline void occtConfineToDomain(const TheAdaptor& adaptor, double& u1, double& u2)
{
  const double first = adaptor.FirstParameter(), last = adaptor.LastParameter();
  u1 = std::min(std::max(u1, first), last);
  u2 = std::min(std::max(u2, first), last);
}

/// The one ranged arc-length measurement every entry point makes: the length of the part of
/// [u1, u2] that lies on the curve, winding included when the curve's domain covers a period.
/// Bounds may be given in either order. Callers keep their own try/catch and null checks.
/// Every integral here goes through occtAdaptorArcLength, so a wound period is as accurate as a
/// single one and a whole ellipse no longer measures 0.337% long. #603.
template <class TheAdaptor>
inline double occtAdaptorLengthBetween(const TheAdaptor& adaptor, double u1, double u2)
{
  double lo = std::min(u1, u2), hi = std::max(u1, u2);

  if (occtAdaptorWindsPeriodically(adaptor))
  {
    const double first  = adaptor.FirstParameter();
    const double period = adaptor.Period();
    const double seam   = first + period;
    // One period's worth, not the whole domain: a curve trimmed to more than a period would
    // otherwise multiply the wrong number.
    const double perPeriod = occtAdaptorArcLength(adaptor, first, seam);
    const double turns     = std::floor((hi - lo) / period);
    double       total     = turns * perPeriod;
    const double rest      = (hi - lo) - turns * period;
    if (rest > 0)
    {
      double start = first + std::fmod(lo - first, period);
      if (start < first)
        start += period;
      const double end = start + rest;
      total += (end <= seam) ? occtAdaptorArcLength(adaptor, start, end)
                             : occtAdaptorArcLength(adaptor, start, seam)
                                 + occtAdaptorArcLength(adaptor, first, first + (end - seam));
    }
    return total;
  }

  occtConfineToDomain(adaptor, lo, hi);
  if (hi <= lo)
    return 0.0;
  return occtAdaptorArcLength(adaptor, lo, hi);
}

// === #1026: a caller-supplied shape may carry a null TopoDS_Shape ===
//
// TopoDS_Shape::ShapeType() is a bare `myTShape->ShapeType()` (TopoDS_Shape.hxx:140) with no null
// test, and TopoDS_TShape::ShapeType() is a plain member read of the packed state word
// (`myState & Bits_ShapeType_Mask`, TopoDS_TShape.hxx:144), not a virtual call. So reading the type
// off a null shape loads from the offset of myState inside the zero page: a SIGSEGV at address
// 0x38, which the enclosing catch (...) cannot absorb, exactly as an OS signal never can (#345).
// Measured in Scripts/repro/1026-null-shape-type-guard/, which prints the faulting address.
//
// The input is reachable from public Swift alone: Shape.nullified copies a shape, calls
// TopoDS_Shape::Nullify() on the copy and wraps the result, so `box.nullified!.shapeType` was a
// crash from one public property to another. #1008 fixed the two builder entry points that reach
// the same read through TopoDS::Edge / TopoDS::Face; these two predicates are for the
// forty-two that reach an unguarded TopoDS_Shape accessor directly, with no cast involved
// at all. The issue was filed with fifteen, from a census that accepted an IsNull() on any
// subject as a guard; the corrected count and the seven it hid are in that census's own
// docstring, Scripts/repro/1008-topods-cast-guard/shapetype_census.py.
//
// They live here rather than as a file-static because their reach is seven .mm files
// (OCCTBridge_AIS, _Curve3D, _Geom2d, _Healing, _IO, _Modeling and _Topology), and a static helper
// in one .mm cannot be shared with another. #1027 put its own version of this predicate at file
// scope for the opposite reason: its reach was two functions in one file.
//
// The predicate they replace is this bridge's own existing spelling,
// `if (!x || x->shape.IsNull() || x->shape.ShapeType() != TopAbs_T)`, already written out at eight
// sites in OCCTBridge_Surface.mm and OCCTBridge_Healing.mm.

/// `BRepLib::BuildCurve3d`, but never `true` with a curve that does not follow the pcurve. Defined
/// in OCCTBridge_Topology_ShapeQueries.mm, which explains why the kernel call alone is not enough.
/// Every bridge function that builds a 3D curve from a pcurve on a curved surface calls this.
bool occtBuildCurve3d(const TopoDS_Edge& edge, double tolerance);

/// `occtBuildCurve3d` on each edge of `shape` once, as `BRepLib::BuildCurves3d` does.
bool occtBuildCurves3d(const TopoDS_Shape& shape, double tolerance);

/// Whether `shape` is a usable wrapper: a non-null pointer carrying a non-null TopoDS_Shape.
/// Checking the pointer alone says nothing about the shape it carries, which is the whole of
/// #1026.
inline bool occtShapeIsPresent(OCCTShapeRef shape)
{
  return shape && !shape->shape.IsNull();
}

/// Whether `wire` is a usable wrapper: a non-null pointer carrying a non-null TopoDS_Wire.
/// Overloaded on the wrapper type rather than given its own name, so a call site reads the same
/// whichever of the four topology wrappers it is guarding (#1035).
inline bool occtShapeIsPresent(OCCTWireRef wire)
{
  return wire && !wire->wire.IsNull();
}

/// Whether `edge` is a usable wrapper: a non-null pointer carrying a non-null TopoDS_Edge.
inline bool occtShapeIsPresent(OCCTEdgeRef edge)
{
  return edge && !edge->edge.IsNull();
}

/// Whether `face` is a usable wrapper: a non-null pointer carrying a non-null TopoDS_Face.
inline bool occtShapeIsPresent(OCCTFaceRef face)
{
  return face && !face->face.IsNull();
}

/// Whether `shape` is present (above) and of exactly `type`. A null shape has no type at all, so
/// it answers false for every `type`, including TopAbs_SHAPE.
inline bool occtShapeIsType(OCCTShapeRef shape, TopAbs_ShapeEnum type)
{
  return occtShapeIsPresent(shape) && shape->shape.ShapeType() == type;
}

// === #2750: the shape that takes BRepCheck_Analyzer's process down (#2746) ===
//
// BRepCheck_Edge::InContext(face) faults on one precise input, and BRepCheck_Analyzer::Perform()
// calls it once per edge per face, so every BRepCheck_Analyzer this bridge constructs can reach it.
// What the fault DOES is a race the caller does not control, measured in
// Scripts/repro/2750-analyzer-incontext-guard/signal-probe.mm: after occtEnsureSignals() has run,
// which any of fourteen bridge entry points does once per process, OCCT's SegvHandler reaches
// Standard_ErrorHandler::Abort, which longjmps to the nearest registered handler, and
// BRepCheck_Analyzer.cxx's own `try { OCC_CATCH_SIGNALS ... } catch (Standard_Failure const&)`
// around every InContext call is one, so the fault lands as BRepCheck_CheckFail. Before
// occtEnsureSignals(), the process dies with SIGSEGV. One wrong answer, one dead process, same
// input.
//
// #2763 corrected two claims here, both measured in Scripts/repro/2763-abort-signal-mechanism/
// against the pinned asset. Abort is not "a plain `throw` with OCC_CONVERT_SIGNALS undefined":
// OSD_signal.cxx is the only translation unit that instantiates the template and OCCT compiles it
// with the define, so it longjmps, or prints and calls exit(1) when FindHandler() finds nothing.
// And Perform()'s OCC_CATCH_SIGNALS does not "absorb nothing": it is live, because BRepCheck is an
// OCCT translation unit, and it is the whole reason the analyzer survives. Inert is what a bridge
// OCC_CATCH_SIGNALS is, which is why a fault with no OCCT site above it still ends the process (by
// its signal since #3584, because the bridge's handler no longer reaches Abort in that case).
//
// The fault, read from the pinned BRepCheck_Edge.cxx:488-489 and measured in
// Scripts/repro/2746-brepcheck-incontext-sigsegv/:
//
//   occ::handle<GeomAdaptor_Curve> Gac = occ::down_cast<GeomAdaptor_Curve>(myHCurve);
//   occ::handle<Geom_Curve>        C3d = Gac->Curve();
//
// myHCurve is declared handle<Adaptor3d_Curve>, and Minimum() sets it to an
// Adaptor3d_CurveOnSurface in exactly one case: when no curve-3D representation of the edge holds
// a non-null Geom_Curve, the edge is not degenerated, and some curve-on-surface representation is
// there to be adopted as myCref instead. The down_cast then yields null and Gac->Curve() reads
// through it.
//
// So the predicate is: A NON-DEGENERATED EDGE OF A FACE, WITH NO VALID 3D CURVE AND AT LEAST ONE
// PCURVE. The face clause is not decoration: BRepCheck_Analyzer::Perform reaches
// BRepCheck_Edge::InContext only from its TopAbs_FACE case, so a loose edge in the same state is
// checked with Minimum() alone and never crashes, and a predicate that ignored this would refuse
// shapes that are safe.
// The rest is written to mirror Minimum()'s own scan rather than approximate it, because the
// obvious predicate is wrong in a way that matters. "Has a null Curve3D representation" is FALSE
// for the shape a BRepTools::Write/Read round trip produces, which drops the null record on the way
// out and crashes the analyzer anyway. Measured, four shapes:
//
//                                              null Curve3D rep   pcurve-only   faults
//   healthy box                                false              false         no
//   box with the 3D curve nulled in place      true               true          yes
//   box with the Curve3D representation gone   false              true          yes
//   cylinder (seam plus degenerated edges)     false              false         no
//
// A .brep file is therefore enough to reach this through the shipped validity API, with no
// BRep_Builder call anywhere, which is why the guard lives here rather than at one entry point.
//
// It lives in this header, not as a file static, because its reach is six files:
// OCCTBridge.mm, OCCTBridge_Healing_Analysis.mm, OCCTBridge_IO_IgesFormat.mm,
// OCCTBridge_IO_Misc.mm, OCCTBridge_Modeling_HealingSewing.mm and this header's own
// occtBRepCheckSubShapeStatus below.
//
// What a guarded site answers is decided per site and is never "I could not check": an edge in
// this state is a shape OCCT's own BRepCheck_No3DCurve status exists to describe, so a whole-shape
// validity question is answered "invalid" from a measurement that was taken, while a question
// about one named sub-shape uses the site's existing "could not determine" channel, because the
// predicate says nothing about which sub-shape the caller asked after.

/// Counts the edges of `shape` that would drive BRepCheck_Edge::InContext into its null
/// GeomAdaptor_Curve dereference: an edge OF A FACE that is not degenerated, has no curve-3D
/// representation carrying a non-null Geom_Curve, and has at least one curve-on-surface
/// representation for Minimum() to adopt instead. `limit` stops the walk once that many have been
/// found; pass 0 to count them all.
inline int32_t occtShapePCurveOnlyEdgeCount(const TopoDS_Shape& shape, int32_t limit)
{
  if (shape.IsNull())
    return 0;
  // Only an edge reachable from a face can reach the fault: BRepCheck_Analyzer::Perform calls
  // BRepCheck_Edge::InContext(face) from its TopAbs_FACE case alone, walking that face's own
  // edges. A loose edge, or a compound of them, is checked with Minimum() only and is safe, so
  // testing every edge of the shape would refuse shapes that never crash. The indexed map is
  // what keeps an edge two faces share from being counted twice.
  TopTools_IndexedMapOfShape faceEdges;
  for (TopExp_Explorer faceExp(shape, TopAbs_FACE); faceExp.More(); faceExp.Next())
  {
    TopExp::MapShapes(faceExp.Current(), TopAbs_EDGE, faceEdges);
  }

  int32_t found = 0;
  for (int i = 1; i <= faceEdges.Extent(); i++)
  {
    const TopoDS_Edge& edge = TopoDS::Edge(faceEdges.FindKey(i));
    if (BRep_Tool::Degenerated(edge))
      continue; // Minimum() guards the curve-on-surface fallback with !Degenerated
    const BRep_TEdge* tedge = static_cast<const BRep_TEdge*>(edge.TShape().get());
    if (!tedge)
      continue;
    // Minimum() adopts the first curve-3D representation whose Curve3D() is non-null, and only
    // when there is none does it fall back to the first curve-on-surface one. BRep_Tool::Curve is
    // not a substitute: it returns the first curve-3D representation whatever it holds, so an
    // edge carrying a null one ahead of a usable one would read as curveless here and does not.
    bool hasCurve3D = false;
    bool hasPCurve  = false;
    for (NCollection_List<occ::handle<BRep_CurveRepresentation>>::Iterator it(tedge->Curves());
         it.More();
         it.Next())
    {
      const occ::handle<BRep_CurveRepresentation>& rep = it.Value();
      if (rep->IsCurve3D())
      {
        if (!rep->Curve3D().IsNull())
        {
          hasCurve3D = true;
          break;
        }
      }
      else if (rep->IsCurveOnSurface())
      {
        hasPCurve = true;
      }
    }
    if (!hasCurve3D && hasPCurve)
    {
      found++;
      if (limit > 0 && found >= limit)
        break;
    }
  }
  return found;
}

/// Whether `shape` carries at least one such edge, and so must not be handed to a
/// BRepCheck_Analyzer. Short-circuits on the first one.
inline bool occtShapeHasPCurveOnlyEdge(const TopoDS_Shape& shape)
{
  return occtShapePCurveOnlyEdgeCount(shape, 1) > 0;
}

// === #2773: the face that takes ShapeUpgrade_ShapeDivide::Perform()'s process down ===
//
// The fault, read from the pinned ShapeAnalysis.cxx:274-282 and measured in
// Scripts/repro/2773-shapedivide-surfaceless-face/:
//
//   TopExp_Explorer ex(FF, TopAbs_EDGE);
//   if (!ex.More())
//   {
//     TopLoc_Location L;
//     BRep_Tool::Surface(F, L)->Bounds(UMin, UMax, VMin, VMax);
//     return;
//   }
//
// ShapeAnalysis::GetFaceUVBounds dereferences the surface handle with no test, in the one branch
// it takes when the face has no edges at all. ShapeUpgrade_FaceDivide::SplitSurface calls it on
// every face it is given, and ShapeUpgrade_ShapeDivide::Perform()'s TopAbs_FACE loop calls
// SplitFace->Perform() on every face of the shape, so a single surface-less, edgeless face
// anywhere in a compound reaches it.
//
// SO THE PREDICATE IS: A FACE WITH NO SURFACE AND NO EDGES, and both clauses are load-bearing. A
// surface-less face that DOES carry a wire takes the pcurve loop below instead, where every
// ShapeAnalysis_Edge::PCurve lookup fails, Bnd_Box2d::Get throws Standard_ConstructionError on the
// void box, and ShapeUpgrade_ShapeDivide.cxx:216's catch encodes ShapeExtend_FAIL2 exactly as the
// kernel intends. Measured: that input returns perform=false status-fail=true FAIL2=true and never
// faults, with or without a signal handler, so a predicate that tested the surface alone would
// refuse a shape the kernel handles correctly.
//
// A .brep file is enough to reach it, which is what makes it a guard rather than a curiosity.
// Measured, one process per row:
//
//                                                        no signal handler   OSD::SetSignal first
//   compound + surface-less edgeless face, in memory      SIGSEGV, exit 139   FAIL2, no crash
//   the same compound written and read back off disk      SIGSEGV, exit 139   FAIL2, no crash
//   compound + surface-less face carrying a wire          FAIL2, no crash     FAIL2, no crash
//   healthy box                                           no fault            no fault
//
// BRepTools::Write accepts the shape, BRepTools::Read returns it with the null surface and the zero
// edges intact, and OCCTImportBREP has no filter, so Shape.loadBREP(from:) followed by any wrapper
// in the population below is the whole route. STEP cannot carry it: STEPControl_Writer transfers
// the compound as 20 entities and STEPControl_Reader gives back a compound with no faces at all.
// IGESControl_Writer::AddShape faults on the same input, so no IGES file carrying it can be
// produced either.
//
// The two columns are the #2750 race again, and here the second column is the kernel's OWN correct
// answer: ShapeUpgrade_ShapeDivide.cxx:190's OCC_CATCH_SIGNALS is live, because OCCT's own
// translation units are compiled with OCC_CONVERT_SIGNALS, so once a handler is installed the
// fault is converted and line 216 encodes FAIL2. What decides which column a process is in is
// whether OSD::SetSignal has run, which none of the guarded functions and no .brep import does.
// Guard the fault; never rely on either outcome.

/// Counts the faces of `shape` that would drive ShapeAnalysis::GetFaceUVBounds into its untested
/// `BRep_Tool::Surface(F, L)->Bounds(...)` dereference: a face with a null surface AND no edges.
/// `limit` stops the walk once that many have been found; pass 0 to count them all.
inline int32_t occtShapeSurfacelessEdgelessFaceCount(const TopoDS_Shape& shape, int32_t limit)
{
  if (shape.IsNull())
    return 0;
  int32_t found = 0;
  for (TopExp_Explorer faceExp(shape, TopAbs_FACE); faceExp.More(); faceExp.Next())
  {
    const TopoDS_Face& face = TopoDS::Face(faceExp.Current());
    TopExp_Explorer    edgeExp(face, TopAbs_EDGE);
    if (edgeExp.More())
      continue; // GetFaceUVBounds takes its pcurve loop, which raises a catchable failure
    TopLoc_Location loc;
    if (!BRep_Tool::Surface(face, loc).IsNull())
      continue; // a surface to read Bounds() from, which is the ordinary edgeless-face case
    found++;
    if (limit > 0 && found >= limit)
      break;
  }
  return found;
}

/// Whether `shape` carries at least one such face, and so must not be handed to a
/// ShapeUpgrade_ShapeDivide or ShapeUpgrade_FaceDivide. Short-circuits on the first one.
inline bool occtShapeHasSurfacelessEdgelessFace(const TopoDS_Shape& shape)
{
  return occtShapeSurfacelessEdgelessFaceCount(shape, 1) > 0;
}

// === #2777: the same face, the wider predicate, on the export path ===
//
// The pair above is deliberately narrow because ShapeAnalysis::GetFaceUVBounds only faults in the
// branch it takes for a face with NO EDGES. The IGES export path faults on the same face with no
// such qualification, so it needs the surface clause on its own, and reusing the narrower predicate
// would leave the with-wire half of the input space crashing.
//
// Three untested null-surface dereferences, all reached by an IGES export, all measured in
// Scripts/repro/2777-iges-writer-surfaceless-face/:
//
//   1. IGESControl_Writer::AddShape runs XSAlgo_ShapeProcessor::ProcessShape first, and
//      IGESControl_Writer::InitializeMissingParameters turns on exactly one operation, DirectFaces
//      (IGESControl_Writer.cxx:355-359). That operator drives BRepTools_Modifier, whose
//      FillNewSurfaceInfo calls ShapeCustom_DirectModification::NewSurface on EVERY face of the
//      shape (BRepTools_Modifier.cxx:718, no edge test anywhere in it). NewSurface's first
//      statement is S = BRep_Tool::Surface(F, L) and its second hands S to IsIndirectSurface,
//      whose own first statement is TS->IsKind(...) on it, untested:
//      ShapeCustom_DirectModification.cxx:55.
//   2. BRepToIGES_BRShell::TransferFace guards the surface it reads at line 249 and then
//      dereferences the same handle unguarded at line 382, in the "protection against faces on
//      infinite surfaces" block. Reached when something has absorbed 1, which the writer's own
//      ShapeProcess::Perform does once OSD::SetSignal has run.
//   3. BRepCheck_Analyzer, which all five bridge export functions already construct to refuse an
//      invalid shape, faults on a surface-less face that carries a wire. That is a third defect of
//      the family, not located to a line here, and it is why the guard goes AHEAD of the analyzer.
//
// The predicate is the surface clause alone, and the with-wire fixture is what decided it, one
// process per row, no OSD signal handler, on the v4.0.0-kernel.2 pin:
//
//                                  null-surface  edgeless  IGESControl_Writer::AddShape
//   healthy box 10x20x30                0           0       AddShape true, Write true
//   surface-less edgeless face          1           1       SIGSEGV, exit 139
//   surface-less face WITH a wire       1           0       SIGSEGV, exit 139
//
// Row three is the one occtShapeHasSurfacelessEdgelessFace answers false for, and it crashes just
// as hard, so that predicate is not the one to reuse here.
//
// OCCT's own STEP writer agrees with this predicate and not with the narrower one:
// STEPControl_ActorWrite::hasGeometry (STEPControl_ActorWrite.cxx:190-197) returns false for a
// TopAbs_FACE whose BRep_TFace::Surface() is null, with no edge clause, and ProcessShape is called
// only `if (hasGeometry(aShape))` at line 1158. That is why STEP write survives all four fixtures
// while IGES write dies on all four, measured both ways.

/// Counts the faces of `shape` whose surface handle is null: the faces that drive
/// ShapeCustom_DirectModification::NewSurface, BRepToIGES_BRShell::TransferFace and
/// BRepCheck_Analyzer into an untested dereference, whatever edges they carry (#2777).
/// `limit` stops the walk once that many have been found; pass 0 to count them all.
inline int32_t occtShapeSurfacelessFaceCount(const TopoDS_Shape& shape, int32_t limit)
{
  if (shape.IsNull())
    return 0;
  int32_t found = 0;
  for (TopExp_Explorer faceExp(shape, TopAbs_FACE); faceExp.More(); faceExp.Next())
  {
    const TopoDS_Face& face = TopoDS::Face(faceExp.Current());
    TopLoc_Location    loc;
    if (!BRep_Tool::Surface(face, loc).IsNull())
      continue;
    found++;
    if (limit > 0 && found >= limit)
      break;
  }
  return found;
}

/// Whether `shape` carries at least one face with no surface, and so must not be handed to an
/// IGES export, to ShapeCustom::DirectFaces, or to any of the three ShapeCustom converters named
/// in the #2790 note below. Short-circuits on the first one.
inline bool occtShapeHasSurfacelessFace(const TopoDS_Shape& shape)
{
  return occtShapeSurfacelessFaceCount(shape, 1) > 0;
}

// === #3200: a done blend is not a valid blend ===
//
// BRepFilletAPI_MakeFillet and MakeChamfer report IsDone() true for results BRepCheck_Analyzer
// rejects: fillets whose radii overlap on a shared face (a 4-edge frame above half the face width,
// all 12 edges above half width), and the vertex-snap window of the #2881 model (#3209, 27 or 28
// faces, about 26000 mm3 missing). The shape handed back read as a result and was not one.
//
// Every success path of the fillet and chamfer entry points answers nullptr when this is false.
// It runs only after the builder reported done, so a failing blend pays nothing, and it is the
// predicate Shape.isValid uses (OCCTShapeIsValid), so "invalid" means the same thing on both sides.
// A throw out of the analyzer counts as invalid: a result that cannot be checked is not certified.
inline bool occtBlendResultIsValid(const TopoDS_Shape& result)
{
  if (result.IsNull())
    return false;
  try
  {
    BRepCheck_Analyzer analyzer(result);
    return analyzer.IsValid();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

// === #3297, #3298: a done, valid blend can still be the wrong shape ===
//
// BRepCheck cannot see two answers the kernel gives where blends (or a blend and the face it runs
// along) meet exactly, because both are well-formed solids:
//
//   * #3297: a chamfer at d = edge/2 on a 10 cube is handed back as the unchanged cube (6 faces,
//     volume 1000). A blend that was asked for and changed nothing is not an answer.
//   * #3298: both rims of a cylinder at r = R = H/2 come back as TWO solids with twice the
//     one-rim volume. A blend of one solid answers one solid.
//
// Both are measured through raw BRepFilletAPI_MakeFillet/MakeChamfer, so no bridge call is at
// fault. A correct build is not reachable from here: the tie is a tolerance comparison inside the
// kernel (compare #3207, OCCT#1177), the step below it (d = 4.9999) is the right answer and the
// step above it is declined. So the result is refused, and the reason is recorded as an
// OCCTFailure.
//
// The volume is NOT bounded above by the input's: a fillet or chamfer of a concave edge adds
// material, so "a blend removes material" is false in general and is not tested. Only equality is,
// and only when the face count is unchanged, so a normal blend pays two MapShapes per shape.
inline int32_t occtBlendCount(const TopoDS_Shape& shape, TopAbs_ShapeEnum type)
{
  TopTools_IndexedMapOfShape map;
  TopExp::MapShapes(shape, type, map);
  return static_cast<int32_t>(map.Extent());
}

inline void occtBlendRecordRefusal(const char* reason)
{
  try
  {
    throw Standard_Failure(reason);
  }
  catch (...)
  {
    occtRecordCaughtException(reason);
  }
}

// A null input or result returns TRUE: there is nothing to compare, and whether a null result is
// acceptable is occtBlendResultIsValid's job (it refuses one), so this predicate adds no second
// refusal for the same defect. Every in-bridge caller reaches it through occtBlendResultIsAnswer,
// which runs validity first. The public wrapper OCCTBlendResultIsSane has the opposite null
// contract on purpose, see OCCTBridge_Modeling.h.
inline bool occtBlendResultIsSane(const TopoDS_Shape& input, const TopoDS_Shape& result)
{
  if (input.IsNull() || result.IsNull())
    return true; // nothing to compare against; validity is the other predicate's job
  const int32_t inSolids = occtBlendCount(input, TopAbs_SOLID);
  if (inSolids < 1)
    return true; // a shell or face input has no volume to compare; 2D blends land here
  if (occtBlendCount(result, TopAbs_SOLID) != inSolids)
  {
    occtBlendRecordRefusal("blend answered a different number of solids than it was given");
    return false;
  }
  if (occtBlendCount(result, TopAbs_FACE) == occtBlendCount(input, TopAbs_FACE))
  {
    GProp_GProps before, after;
    if (occtVolumeMassProperties(input, before) && occtVolumeMassProperties(result, after))
    {
      const double a = before.Mass();
      const double b = after.Mass();
      if (std::abs(a - b) <= 1.0e-9 * std::max(std::abs(a), std::abs(b)))
      {
        occtBlendRecordRefusal("blend answered its input unchanged");
        return false;
      }
    }
  }
  return true;
}

// The predicate every solid-blend entry point answers through: valid (#3200) and not one of the
// two valid-but-wrong shapes above. `input` is the shape the blend was built on.
inline bool occtBlendResultIsAnswer(const TopoDS_Shape& input, const TopoDS_Shape& result)
{
  return occtBlendResultIsValid(result) && occtBlendResultIsSane(input, result);
}

// === #2790: the same predicate, three more lines, and the two subclasses OCCT got right ===
//
// The pair above is the right one for the rest of the ShapeCustom family too, and that was measured
// per site rather than inherited, because #2777 had to kill exactly that assumption about #2773's
// narrower pair. Every ShapeCustom operation the bridge wraps, over every fixture, no OSD signal
// handler, on the v4.0.0-kernel.2 pin, in Scripts/repro/2790-shapecustom-surfaceless-face/:
//
//                          bare face   compound   face+wire   compound+wire   box
//   SURFACELESS / BOTH       1 / 1       1 / 1       1 / 0         1 / 0       0 / 0
//   DirectFaces (#2777)       139         139         139           139       clean
//   SweptToElementary         139         139         139           139       clean
//   ConvertToRevolution       139         139         139           139       clean
//   ConvertToBSpline          139         139         139           139       clean
//   ScaleShape              clean       clean       clean         clean       clean
//   BSplineRestriction      clean       clean      CAUGHT        CAUGHT       clean
//
// The SURFACELESS row is what this pair counts and the BOTH row is what #2773's counts, so the two
// with-wire columns are the ones that decide it: they crash exactly as hard as the edgeless ones,
// so the surface clause alone is the predicate here as well, for all three operations, and reusing
// #2773's pair would leave half the input space faulting.
//
// Three files, three lines, none of them ShapeCustom_DirectModification.cxx:55.
// BRepTools_Modifier:: FillNewSurfaceInfo (BRepTools_Modifier.cxx:705-723) calls NewSurface on
// every face of the shape with no test of anything, and each subclass dereferences the handle it
// has just fetched:
//
//   ShapeCustom_SweptToElementary::NewSurface   :96 S = BRep_Tool::Surface(F, L), :98 IsToConvert
//     ShapeCustom_SweptToElementary.cxx:59      S->IsKind(STANDARD_TYPE(Geom_SweptSurface))
//   ShapeCustom_ConvertToRevolution::NewSurface :86 the same read,          :89 IsToConvert
//     ShapeCustom_ConvertToRevolution.cxx:54 S->IsKind(STANDARD_TYPE(Geom_RectangularTrimmed...))
//       (:51's occ::down_cast is a dynamic_cast and survives a null handle; :52 then takes the
//        IsNull branch and :54 dereferences it)
//   ShapeCustom_ConvertToBSpline::NewSurface    :102 the same read
//     ShapeCustom_ConvertToBSpline.cxx:104      S->Bounds(U1, U2, V1, V2), in NewSurface itself
//
// Measured to the frame: calling each NewSurface directly on the bare and with-wire faces, with
// BRep_Tool::Surface printed NULL in the same process, exits 139 for these three and returns false
// for the two below. Nothing runs inside NewSurface before those statements, so a fault there is
// those lines and no other.
//
// AND THE NEGATIVES ARE THE UPSTREAM ARGUMENT, per okf/policies/follow-occt-callers.md. Two of the
// five subclasses hold the test the other three are missing, in the same class family:
//
//   ShapeCustom_BSplineRestriction.cxx:429-433   aSurface = BRep_Tool::Surface(F, L);
//                                                if (aSurface.IsNull()) return false;
//   BRepTools_TrsfModification.cxx:72-77         S = BRep_Tool::Surface(F, L);
//                                                if (S.IsNull())
//                                                  // processing cases when there is no geometry
//                                                  return false;
//
// reached by ShapeCustom::BSplineRestriction and by ShapeCustom::ScaleShape (whose
// ShapeCustom_TrsfModification::NewSurface delegates at ShapeCustom_TrsfModification.cxx:49). OCCT
// names the case in a comment, so the kernel fix is copying a line OCCT wrote itself, three times.
// The CAUGHT cells above are BSplineRestriction on a with-wire face raising Standard_NullObject
// from GeomAdaptor_Surface::Load further down the modifier, which every bridge wrapper's catch
// (...) already turns into the nullptr it documents. Those wrappers are deliberately NOT guarded.
//
// Unlike #2773, there is no signal disposition under which the kernel survives: with OSD::SetSignal
// installed all three still abort with "an exception was raised, but no catch was found", because
// ShapeCustom::ApplyModifier has no OCC_CATCH_SIGNALS of its own (the one at ShapeCustom.cxx:52 is
// in the history helper, off this path). Through the bridge the process now ends by the signal
// instead (#3584). Guard it; there is no correct kernel outcome to wait for.
//
// The population is six bridge functions, not the four the issue derived, because two of them
// construct the modification subclass and drive BRepTools_Modifier themselves instead of calling a
// ShapeCustom:: free function: OCCTShapeConvertToBSplineAdvanced reaches
// ShapeCustom_ConvertToBSpline.cxx:104, and OCCTShapeCustomDirectModification reaches #2777's own
// ShapeCustom_DirectModification.cxx:55, which #2791's derivation missed for the same reason. Both
// measured to fault on all four fixtures with the modifier driven directly.

// === #502: one sub-shape enumeration ===
//
// "Give me this shape's sub-shapes of type T" was implemented twice, on two different OCCT
// primitives that answer differently:
//
//   * OCCTShapeGetSolidCount/GetSolids, GetShellCount/GetShells, GetWireCount/GetWires drove a
//     bare TopExp_Explorer, which yields one entry per *occurrence* in the topology tree.
//   * OCCTShapeGetSubShapeCount/GetSubShapeByTypeIndex (and OCCTShapeUniqueSubShapeCount, and the
//     fixed-type counts for faces, edges and vertices) built a TopTools_IndexedMapOfShape through
//     TopExp::MapShapes, which keeps one entry per *distinct* sub-shape.
//
// The gap is not cosmetic and not rare. TopTools_ShapeMapHasher's equality is
// TopoDS_Shape::IsSame (same TShape and same location, orientation ignored), so the map drops
// every repeat visit. Measured on the pinned kernel (Scripts/repro/502-subshape-traversal-dedup/):
// a plain 10mm box has 24 edge occurrences over 12 edges and 48 vertex occurrences over 8
// vertices, because each edge is reached once per adjacent face. For SOLID/SHELL/WIRE the two
// agreed on every ordinary shape tried (primitives, a hollow solid's two shells, two distinct
// bodies, two placements of one body, a sewn stack, a compsolid) and diverged exactly when one
// sub-shape is reachable from two parents: one Shape compounded with itself (2 solids vs 1), one
// shell handed to two solidFromShells calls (2 shells vs 1, #502's own example), one wire used to
// build two faces (2 wires vs 1), a face and its own reverse in one shell (2 faces vs 1).
//
// Deduplicated is the answer this API gives everywhere else (a box has 12 edges, not 24), so that
// is the answer all of it gives now. What made the choice cheap is that the two primitives
// are not independent: TopExp::MapShapes(S, T, M) is literally a TopExp_Explorer walk piped into
// the map (TopExp.cxx:34-45), so the deduplicated sequence is the explorer's sequence with later
// repeats removed. Order is preserved, no index moves, and one traversal serves both spellings.

/// THE sub-shape enumeration. Fills `outMap` with `shape`'s sub-shapes of TopAbs type `type`,
/// in TopExp_Explorer order, one entry per distinct sub-shape (`TopoDS_Shape::IsSame`: same
/// TShape and location, orientation ignored). Returns the number of entries.
///
/// `type` is the raw TopAbs_ShapeEnum ordinal as it arrives from Swift (0=COMPOUND..7=VERTEX);
/// anything outside that range yields 0 rather than being cast to an enum it has no value in.
/// Note that a shape IS its own sub-shape when it is of the requested type: a solid asked for
/// SOLID answers 1.
inline int32_t occtMapSubShapes(const TopoDS_Shape&         shape,
                                int32_t                     type,
                                TopTools_IndexedMapOfShape& outMap)
{
  if (type < TopAbs_COMPOUND || type > TopAbs_VERTEX)
    return 0;
  TopExp::MapShapes(shape, static_cast<TopAbs_ShapeEnum>(type), outMap);
  return outMap.Extent();
}

/// The single sub-shape at 0-based `index` in the enumeration above, or a null TopoDS_Shape when
/// the index is negative or past the end. Callers that want the whole set should map once and
/// read the map, rather than calling this in a loop: Shape.edges() did, and was quadratic until
/// OCCTShapeGetEdges read the map once (#3526).
inline TopoDS_Shape occtSubShapeAt(const TopoDS_Shape& shape, int32_t type, int32_t index)
{
  if (index < 0)
    return TopoDS_Shape();
  TopTools_IndexedMapOfShape map;
  if (index >= occtMapSubShapes(shape, type, map))
    return TopoDS_Shape();
  return map(index + 1); // OCCT's indexed maps are 1-based
}

// === #943: one meaning for "this shape has no bounding box" ===
//
// Every bounds entry point in the bridge builds a Bnd_Box and hands six doubles back. A void box
// (no geometry contributed anything) and a genuinely zero-size box (a point-like shape at the
// world origin) are different answers that serialize to the same six zeros, so the six doubles
// alone cannot carry the distinction: only the bool return can. Inferring "void" from all-zero
// values at the Swift end is the sentinel this issue exists to remove, and #900 already fixed
// exactly that for OCCTShapeBoundingBoxOptimal, where BRepBndLib::AddOptimal measures a vertex at
// the origin as exactly (0,0,0)-(0,0,0) (measured, Scripts/repro/943-bounds-void-vs-zero/).
//
// Add() escapes the same collision today only because BRep_Tool::Tolerance floors every
// vertex/edge/face tolerance at Precision::Confusion() and Add() enlarges by it, so its boxes
// land on +/-1e-7 rather than exact zero. That is a kernel constant this package neither controls
// nor pins, which is why the guard belongs here rather than in a value comparison upstream.
//
// This helper is that one decision point, shared by every bounds entry point (#834's duplication
// finding was that only one of them guarded at all). It came from OCCTBridge_Topology.mm, where
// it served OCCTShapeBoundingBox/OCCTShapeBoundingBoxOptimal; OCCTShapeGetBounds lives in
// OCCTBridge_Properties.mm and could not reach a file-static, which is how the two implementations
// drifted apart in the first place.

// #3627: `BRepOffsetAPI_ThruSections` answers `IsDone` with a `TopoDS_Solid` for sections that
// enclose nothing (all in one plane, or out and back over themselves), and `BRepCheck_Analyzer`
// calls the flat one valid. Its own callers (the `thrusections` DRAW command) test `IsDone` only,
// so nothing upstream answers this. The measure is the mean thickness, volume over area, against
// `Precision::Confusion()`: measured, a flat loft gives at most 1e-8 volume at a 1e6 offset from
// the origin with area 100, and two discs 1e-5 apart give 5e-4. Anything but a solid is not judged,
// since the volume integral of an open shell is not a volume.
inline bool occtSolidEnclosesNothing(const TopoDS_Shape& shape)
{
  if (shape.IsNull() || shape.ShapeType() != TopAbs_SOLID)
    return false;
  GProp_GProps volume, area;
  BRepGProp::VolumeProperties(shape, volume);
  BRepGProp::SurfaceProperties(shape, area);
  return std::abs(volume.Mass()) <= area.Mass() * Precision::Confusion();
}

// #3648: the deadline a watchdog compares against is 64 bit nanoseconds on the steady clock, which
// ends about 9.2e9 s out, so converting a larger `seconds` (or adding it to now) wrapped into the
// past and the operation was over before it started. A bound past half of what the clock has left,
// over a century, is no bound. NaN is too, though the callers build no watchdog for it.
inline std::chrono::steady_clock::time_point occtDeadlineAfter(double seconds)
{
  using Clock                              = std::chrono::steady_clock;
  const Clock::time_point             now  = Clock::now();
  const std::chrono::duration<double> left = Clock::time_point::max() - now;
  if (!(seconds < left.count() / 2))
    return Clock::time_point::max();
  return now + std::chrono::duration_cast<Clock::duration>(std::chrono::duration<double>(seconds));
}

/// Builds `forShape`'s axis-aligned bounding box and writes its six corners, returning false when
/// there is no box to report.
///
/// `optimal` picks `BRepBndLib::AddOptimal` over `BRepBndLib::Add`; `useTriangulation` and
/// `useShapeTolerance` are those calls' own flags (`useShapeTolerance` is read only by
/// `AddOptimal`, matching OCCT's own signature).
///
/// Zeroing the six out-params as the very first statement, before the IsNull() check and again in
/// the catch block, means every failure path leaves deterministic zeros rather than the
/// uninitialized stack memory a caller that doesn't gate on the bool return would otherwise read.
/// forShape.IsNull() stays reachable and load-bearing: the public callers only guard the raw
/// handle pointer, not whether the wrapped TopoDS_Shape is itself null, so a non-null handle
/// wrapping an empty shape reaches this check with the pointer guard already passed.
///
/// - Returns: true when the six out-params hold a measured box, false when the box is void, the
///   shape is null, or OCCT raised.
inline bool occtComputeBoundingBox(const TopoDS_Shape& forShape,
                                   bool                optimal,
                                   bool                useTriangulation,
                                   bool                useShapeTolerance,
                                   double&             outXmin,
                                   double&             outYmin,
                                   double&             outZmin,
                                   double&             outXmax,
                                   double&             outYmax,
                                   double&             outZmax)
{
  outXmin = outYmin = outZmin = outXmax = outYmax = outZmax = 0.0;
  if (forShape.IsNull())
    return false;
  try
  {
    Bnd_Box box;
    if (optimal)
      BRepBndLib::AddOptimal(forShape, box, useTriangulation, useShapeTolerance);
    else
      BRepBndLib::Add(forShape, box, useTriangulation);
    // All-zero coordinates are indistinguishable from a genuinely degenerate/point shape at
    // the world origin -- IsVoid() is the real signal (#900, #943).
    if (box.IsVoid())
      return false;
    box.Get(outXmin, outYmin, outZmin, outXmax, outYmax, outZmax);
    return true;
  }
  catch (...)
  {
    outXmin = outYmin = outZmin = outXmax = outYmax = outZmax = 0.0;
    return false;
  }
}

// === #541: one meaning for a face index ===
//
// A face index crossing this bridge is a 0-based position in the enumeration above, the one
// Shape.faces(), Shape.faceCount and Shape.face(at:) all read. Before #541 it was three things:
// OCCTShapeGetFaces walked a bare TopExp_Explorer (one entry per *occurrence*, so the index it
// wrote into Face.index could name a face no other entry point had), fourteen consumers walked
// their own explorer to match it, and a handful read the deduplicated map 1-based, so a Face.index
// addressed the face before the one it named and could never name the last face at all.
//
// Measured on the pinned kernel (Scripts/repro/541-face-index-contract/): the explorer/map
// divergence is not a hand-built curiosity. One BRepAlgoAPI_Splitter run cutting a box with a
// plane leaves two solids sharing the single cut face (12 occurrences over 11 distinct faces), and
// the duplicate is not last, so from index 10 onwards the two schemes named *different* faces.
// A caller holding Face.index from faces() drafted, deleted or opened a face it had not selected.
// On the ten fixtures that share no face the two orders are identical face-by-face, so converging
// them moved no index on any shape without a shared sub-shape.
//
// Use these two rather than open-coding an explorer walk or a map lookup: a null return means
// "no such index", which is the only failure they have.

/// The face at 0-based `index` in `shape`'s face enumeration, or a null face when the index is
/// negative, past the end, or names a sub-shape that is not a face.
inline TopoDS_Face occtFaceAt(const TopoDS_Shape& shape, int32_t index)
{
  TopoDS_Shape sub = occtSubShapeAt(shape, TopAbs_FACE, index);
  if (sub.IsNull() || sub.ShapeType() != TopAbs_FACE)
    return TopoDS_Face();
  return TopoDS::Face(sub);
}

/// `shape` transformed by `trsf` as a new shape, or a null shape when OCCT does not finish.
///
/// #3388: `BRepBuilderAPI_Transform(shape, trsf, Copy = true)` hands back a face that has no
/// surface (what `Shape.readSTL` builds: a `Poly_Triangulation` on a bare `TopoDS_Face`)
/// untouched, because `BRepTools_Modifier` only rebuilds a face through its surface. Measured in
/// `Scripts/repro/3388/probe.mm`: translate and scale both return the input's own TShape with the
/// triangulation unmoved, and `Copy = false` moves a translation but not a scale. Such a shape is
/// placed with `TopoDS_Shape::Moved` instead, which carries the transformation in the shape's
/// location and so applies to the triangulation when it is read. A shape with no such face keeps
/// the `Copy = true` path, so a box, a compound of faces with surfaces and so on come back as
/// before.
///
/// A shape that mixes the two (a compound of a box and an STL face) takes the `Copy = true` path
/// and then has each triangulation-only face replaced by its `Moved` self. `Moved` on the whole
/// shape would also put a scale or a mirror into the location of every face that has a surface,
/// which OCCT forbids there (`TopoDS_Shape::Move`, `theRaiseExc`) and which downstream algorithms
/// do not expect; `BRepBuilderAPI_Transform` rebuilds those faces instead.
inline TopoDS_Shape occtTransformShape(const TopoDS_Shape& shape, const gp_Trsf& trsf)
{
  if (shape.IsNull())
    return TopoDS_Shape();
  std::vector<TopoDS_Shape> bare;
  bool                      anySurface = false;
  for (TopExp_Explorer ex(shape, TopAbs_FACE); ex.More(); ex.Next())
  {
    if (BRep_Tool::Surface(TopoDS::Face(ex.Current())).IsNull())
      bare.push_back(ex.Current());
    else
      anySurface = true;
  }
  if (!bare.empty() && !anySurface)
    return shape.Moved(TopLoc_Location(trsf));
  BRepBuilderAPI_Transform transformer(shape, trsf, Standard_True);
  if (!transformer.IsDone())
    return TopoDS_Shape();
  if (bare.empty())
    return transformer.Shape();
  occ::handle<BRepTools_ReShape> reshape = new BRepTools_ReShape();
  for (const TopoDS_Shape& face : bare)
    reshape->Replace(face, face.Moved(TopLoc_Location(trsf)));
  return reshape->Apply(transformer.Shape());
}

/// The edge at 0-based `index` in `shape`'s edge enumeration, or a null edge when the index is
/// negative, past the end, or names a sub-shape that is not an edge. `shape` is often a single
/// face, whose edges are enumerated the same way, or a bare edge, which enumerates as itself.
///
/// `occtEdgeAt(shape, 0)` is also the answer to "the first edge of this shape", which four entry
/// points used to open-code as `ShapeType() == TopAbs_EDGE ? TopoDS::Edge(shape) : <first hit of a
/// TopExp_Explorer>`, seven copies of it across two files (#975). Measured equivalent over eleven
/// fixtures, including a bare edge, a reversed bare edge, a shape whose explorer walk repeats an
/// edge, both orderings of an edge/wire compound, and two shapes with no edge at all: same edge by
/// IsSame and the same orientation on every one, Scripts/repro/975-first-edge-idiom/.
inline TopoDS_Edge occtEdgeAt(const TopoDS_Shape& shape, int32_t index)
{
  TopoDS_Shape sub = occtSubShapeAt(shape, TopAbs_EDGE, index);
  if (sub.IsNull() || sub.ShapeType() != TopAbs_EDGE)
    return TopoDS_Edge();
  return TopoDS::Edge(sub);
}

// === #613: the same enumeration, read backwards ===
//
// occtSubShapeAt answers "which sub-shape is index n". Some entry points need the inverse: they
// already hold a sub-shape -- one an OCCT finder handed back, or one the traversal is standing on
// -- and have to report WHICH index names it, so a caller can feed that index to every other
// index-taking entry point.
//
// Doing it by hand is where the index contract leaks. Two bridge functions used to report the
// position in their own RESULT array instead (Shape.edgesInFace / Shape.commonEdges, measured on a
// 10mm box: edgesInFace(at: 3) handed back 0,1,2,3 for edges whose real indices are 2, 6, 10 and
// 11), which is not an index into anything the caller can address.
//
// The lookup is cheap and exact because the map's equality IS TopoDS_Shape::IsSame
// (TopTools_ShapeMapHasher.hxx:35-38): a REVERSED occurrence resolves to the index its FORWARD
// twin was stored under, so an entry point can hold the oriented occurrence for its geometry and
// still stamp the deduplicated index, with no second traversal.

/// The 0-based index of `sub` in `shape`'s sub-shape enumeration of TopAbs type `type`, or -1 when
/// `shape` has no such sub-shape. Matching is `TopoDS_Shape::IsSame`, so orientation is ignored --
/// both occurrences of a shared sub-shape report the one index that names it.
inline int32_t occtIndexOfSubShape(const TopoDS_Shape& shape, int32_t type, const TopoDS_Shape& sub)
{
  if (sub.IsNull())
    return -1;
  TopTools_IndexedMapOfShape map;
  if (occtMapSubShapes(shape, type, map) == 0)
    return -1;
  int32_t found = map.FindIndex(sub);
  return (found > 0) ? found - 1 : -1; // OCCT's indexed maps are 1-based
}

/// The 0-based index of `sub` in an already-built enumeration map, or -1 when the map has no such
/// entry. The read half of occtIndexOfSubShape, for callers resolving many sub-shapes against one
/// map rather than mapping per lookup.
inline int32_t occtMappedIndexOf(const TopTools_IndexedMapOfShape& map, const TopoDS_Shape& sub)
{
  if (sub.IsNull())
    return -1;
  int32_t found = map.FindIndex(sub);
  return (found > 0) ? found - 1 : -1;
}

// === #613/#614: the walk that needs BOTH the orientation and the index ===
//
// #541 put every face index on the deduplicated map and #614 established that a normal must come
// off the traversal instead, because TopExp::MapShapes keys on IsSame and so keeps only the
// orientation a shared face was FIRST seen with. Meshing needs both at once: the winding of every
// emitted triangle is set by `if (face.Orientation() == TopAbs_REVERSED) std::swap(n2, n3)`, while
// the faceIndex stamped on that triangle has to be one a caller can hand to face(at:).
//
// Measured on the pinned kernel, one BRepAlgoAPI_Splitter cut of a 20x10x10 block at x=10
// (Scripts/repro/613-index-contract-sites/, and the ground-truth run in the PR): 12 face
// occurrences over 11 distinct faces, exactly one face present in both orientations, and the map
// stores it FORWARD. Meshing that compound off the map would emit the shared wall once, wound for
// the lower solid, leaving the upper solid's floor missing and the wall it does have facing INTO
// it. Meshing it off a bare explorer -- what the mesh entry points did -- emits both sides
// correctly but stamps faceIndex 0..11 on an 11-face shape, so triangles claim a face index
// face(at:) cannot address and, from index 5 on, name a different face than faces() does.
//
// Neither enumeration alone is right. This hands out both from one traversal: the occurrence for
// its orientation, and the index the same occurrence has in the enumeration faces() reads.
// TopExp::MapShapes(S, T, M) is literally this explorer walk piped into that map
// (TopExp.cxx:35-45), so adding each occurrence as it is visited builds exactly that enumeration in
// exactly that order, and the just-added occurrence is always findable -- a repeat returns the
// existing index and leaves the stored key untouched (NCollection_IndexedMap.hxx:684-710).

/// Walk `shape`'s FACE occurrences in TopExp_Explorer order, calling `use(face, mapIndex)` once per
/// occurrence. `face` carries the orientation it has in its parent -- the flag that decides
/// triangle winding and the sign of a surface normal. `mapIndex` is that face's 0-based position in
/// the deduplicated enumeration Shape.faces() / Shape.face(at:) read, so a shared face's two
/// occurrences report the SAME index. -1 would mean the two walks had diverged and is never
/// expected; it is reported rather than silently written as a valid-looking index.
template <class Use>
void occtForEachOrientedFace(const TopoDS_Shape& shape, Use use)
{
  TopTools_IndexedMapOfShape faceMap;
  for (TopExp_Explorer ex(shape, TopAbs_FACE); ex.More(); ex.Next())
  {
    const TopoDS_Shape& current = ex.Current();
    faceMap.Add(current);
    use(TopoDS::Face(current), occtMappedIndexOf(faceMap, current));
  }
}

// === #568: one answer for an index that names no sub-shape ===
//
// A batch entry point takes an array of 0-based indices into the enumeration above and hands each
// resolved sub-shape to some OCCT builder. What it does with an index that resolves to nothing is
// the contract question #520 settled for the fillet family and #541 for OCCTShapeOffsetPerFace:
// the whole request is refused. Six sites disagreed with them, dropping the unresolvable entry and
// building from the rest.
//
// The reason to refuse rather than skip is that the partial result is not distinguishable from the
// complete one. Measured on the pinned kernel (Scripts/repro/568-index-skip-idiom/), every builder
// behind those sites reports an ordinary success for a batch it was never told was short:
//
//   BRepFilletAPI_MakeChamfer, 2 of 3 edges     IsDone, valid, volume 7922.666667 (3 of 3: 7885.33)
//   BRepOffsetAPI_DraftAngle, 2 of 4 faces      IsDone, valid, volume 7299.820338 (4 of 4: 6681.35)
//   BRepOffsetAPI_MakeThickSolid, 1 of 2 open   IsDone, valid, volume 3392.000000 (2 of 2: 2880.00)
//   BRepFilletAPI_MakeFillet2d, 2 of 4 vertices IsDone, valid, area 1189.269908 (4 of 4: 1178.54)
//
// BRepOffsetAPI_DraftAngle is the one that shows why this is not merely untidy: handed *no* faces
// at all it still reports IsDone() and returns the input shape unchanged, so a draft naming only
// faces the shape does not have used to succeed and draft nothing. The others at least fail an
// empty batch (MakeChamfer throws "There are no suitable edges for chamfer or fillet";
// MakeFillet2d fails IsDone), which is why only the *mixed* batch escaped for them.
//
// A caller who wants best-effort can filter its own indices against the counts this API already
// exposes. A caller who cannot tell a partial result from a complete one had no way back.

/// The sub-shape at 0-based `index` in an already-built enumeration map, or a null TopoDS_Shape
/// when the index is negative or past the end. This is the read half of occtSubShapeAt, for the
/// callers that resolve several indices against one map rather than mapping per lookup.
inline TopoDS_Shape occtMappedSubShapeAt(const TopTools_IndexedMapOfShape& map, int32_t index)
{
  if (index < 0 || index >= map.Extent())
    return TopoDS_Shape();
  return map(index + 1); // OCCT's indexed maps are 1-based
}

/// Resolve all `count` 0-based `indices` against `shape`'s sub-shapes of TopAbs type `type` and
/// hand each to `use(sub, i)`, where `i` is the caller's own array position so it can read a
/// parallel array of its own (a per-entry radius, distance or offset). Returns false, having used
/// nothing further, when an index names no such sub-shape, and false outright for a null array or
/// a count below 1.
///
/// `type` is passed through occtMapSubShapes, so the enumeration is exactly the one Shape.faces(),
/// Shape.edges() and Face.index read; an index out of range here is out of range there too.
template <class Use>
bool occtUseSubShapesByIndex(const TopoDS_Shape& shape,
                             int32_t             type,
                             const int32_t*      indices,
                             int32_t             count,
                             Use                 use)
{
  if (!indices || count < 1)
    return false;

  TopTools_IndexedMapOfShape map;
  occtMapSubShapes(shape, type, map);

  for (int32_t i = 0; i < count; i++)
  {
    TopoDS_Shape sub = occtMappedSubShapeAt(map, indices[i]);
    if (sub.IsNull())
      return false;
    use(sub, i);
  }
  return true;
}

// === #489: shared BRepFilletAPI_MakeFillet edge-list skeleton ===
//
// Three bridge functions fillet a caller-supplied list of edge indices and differ only in what
// radius each of those edges gets: OCCTShapeFilletEdges (one radius for the whole list) and
// OCCTShapeFilletEdgesLinear (a start and an end radius, applied per edge) in
// OCCTBridge_Modeling.mm, and OCCTShapeBlendEdges (one radius per edge) in OCCTBridge_Healing.mm.
// Everything either side of the per-edge Add (the null/count guard, the TopExp::MapShapes edge
// map, the 0-based-to-1-based index translation and its bounds check, Build/IsDone/Shape, and the
// catch(...) that turns any OCCT failure into nullptr) was written out three times.
//
// That is how the radius precondition came to be missing from one of them. Both fillet* functions
// reject a non-positive radius before OCCT is touched; the blend function checked only that the
// radii pointer was non-null, and never looked at a single element. Copies do not propagate a
// guard added to one of them, which is the whole argument for one skeleton: the next piece of
// hardening this family needs lands in one place, on all three call sites at once.
//
// The precondition belongs here in the bridge, for the same reason the conic predicates above do:
// the pinned OCCT.xcframework is a Release build, so OCCT's own *_Raise_if preconditions are
// compiled out by No_Exception and nothing inside the library will reject the value for us.
// Measured against that kernel (Scripts/repro/489-fillet-radius-validation/):
// BRepFilletAPI_MakeFillet::Add(r, edge) with r of 0, a negative r, or NaN neither throws nor
// yields a wrong shape. It fails IsDone(), so wherever the bad radius did reach OCCT the result
// was already nullptr. The case that escaped was a bad radius paired with an out-of-range edge
// index: the bounds check dropped the pair, and the batch then built from the remaining edges and
// reported success for a request that was never fully honoured.

// #3613: a radius or a chamfer distance has to be finite and positive. OCCT checks neither:
// BRepTest_FilletCommands.cxx:184-190 (blend) passes the parsed number straight to Add, and so do
// BRepTest_ChamferCommands.cxx and BRepTest_Fillet2DCommands.cxx:119-143, then read only
// IsDone/Status. That reading is not enough: measured (Scripts/repro/3613/), an infinite radius
// is "> 0", a NaN beside a positive radius is ignored by Build(), BiTgte_Blend and
// ChFi2d_ChamferAPI answer with a shape for a negative one, and ChFiDS_FilSpine.cxx:414-442 reads
// a negative radius as its own "not set" marker. A NaN fails the comparison, so isfinite is for
// the infinities.
inline bool occtValidFilletRadius(double radius)
{
  return std::isfinite(radius) && radius > 0;
}

// The radius at one point of a variable law: a vertex of a contour, or one end of an evolving
// radius. 0 is let through here because OCCT builds a valid solid from it, the blend closing to a
// point there (Scripts/repro/3613/). Two ends that are both 0 are a constant radius of 0 and are
// refused by occtValidFilletRadiusEnds.
inline bool occtValidFilletPointRadius(double radius)
{
  return std::isfinite(radius) && radius >= 0;
}

inline bool occtValidFilletRadiusEnds(double start, double end)
{
  return occtValidFilletPointRadius(start) && occtValidFilletPointRadius(end)
         && (start > 0 || end > 0);
}

// #3613: the same test for a chamfer distance, and for the angle of a distance-and-angle chamfer.
inline bool occtValidChamferDistance(double distance)
{
  return std::isfinite(distance) && distance > 0;
}

inline bool occtValidChamferAngle(double angle)
{
  return std::isfinite(angle) && angle > 0;
}

// Every radius in a per-edge radius array, checked up front. One bad element rejects the whole
// batch, matching the uniform-radius entry point: it rejects its single radius before looking at
// any index, so a per-edge list cannot make its own validity depend on which indices resolve.
inline bool occtValidFilletRadii(const double* radii, int32_t count)
{
  if (!radii || count < 1)
    return false;
  for (int32_t i = 0; i < count; i++)
  {
    if (!occtValidFilletRadius(radii[i]))
      return false;
  }
  return true;
}

// === #3575: a blend maker's IsDeleted knows faces only ===
//
// BRepFilletAPI_MakeFillet::Build and BRepFilletAPI_MakeChamfer::Build record the result's FACES,
// and IsDeleted asks that map about every shape type, so an edge or a vertex that is in the result
// unchanged reads as deleted (OCCT#1036; the kernel fix is OCCT#1836, unmerged). Answered here from
// the result instead. A kernel with that fix gives the same answer, so this is unconditional.
//
// The rule is OCCT#1836's: deleted means not in the result and not replaced there. Generated is
// deliberately not consulted: a filleted edge is gone AND generates the blend face
// (BRepTools_History.hxx).
//
// Every maker whose history a caller can read is built as one of these. IsDeleted is virtual, so
// OCCTBooleanHistoryIsDeleted and the BRepTools_History synthesized from the builder both reach it.
//
// An unfinished maker keeps OCCT's own answer: asking it for Shape() would build it.
template <class TheMaker>
class OCCTBlendMaker : public TheMaker
{
public:
  using TheMaker::TheMaker;

  bool IsDeleted(const TopoDS_Shape& theShape) override
  {
    if (!this->IsDone())
      return TheMaker::IsDeleted(theShape);
    const TopoDS_Shape& aResult = this->Shape();
    if (!aResult.IsEqual(myMappedResult))
    {
      myResultShapes.Clear();
      TopExp::MapShapes(aResult, myResultShapes);
      myMappedResult = aResult;
    }
    return !myResultShapes.Contains(theShape) && this->Modified(theShape).IsEmpty();
  }

private:
  TopoDS_Shape               myMappedResult;
  TopTools_IndexedMapOfShape myResultShapes;
};

// === #3588: a maker that has run is never changed, reset or built again ===
//
// Measured on the pinned kernel, Scripts/repro/3588/. A second Build() on a
// BRepFilletAPI_MakeFillet or MakeChamfer segfaults with 9 or more edges of a box and returns the
// input shape with fewer, and a radius changed between the two is ignored. A build appends corner
// stripes with no spine, so a contour added afterwards is invisible and Remove() of an edge in no
// contour reads a null spine. Reset() segfaults after ResetContour(). So the builders record every
// call that changes a maker, and make a new maker from the record whenever the one they hold has
// run a build or a simulation.
template <class TheMaker>
class OCCTBlendBuilderState
{
public:
  using Maker = OCCTBlendMaker<TheMaker>;

  // A contour as it was last run: the maker to ask, and its index there.
  struct Run
  {
    Maker& maker;
    int    contour;
  };

  explicit OCCTBlendBuilderState(const TopoDS_Shape& theShape)
      : myShape(theShape),
        myConfig(newMaker(theShape))
  {
  }

  // Holds the contours and settings as they are now.
  Maker& config() const { return *myConfig; }

  // The shape every maker is made from.
  const TopoDS_Shape& shape() const { return myShape; }

  // Reports the result, the faults and the history: the maker that last built, or config() before
  // any build and after reset().
  Maker& report() const { return myBuilt ? *myBuilt : *myConfig; }

  // What last ran contour `theContour` of config(), which must be in range, by a build or a
  // simulation. Contours are matched by their first edge, since Remove() renumbers them. config()
  // itself, which answers as never run, when nothing has run that contour.
  Run lastRun(int theContour) const
  {
    const TopoDS_Edge anEdge = myConfig->Edge(theContour, 1);
    if (const std::shared_ptr<Maker>* aMaker = myRuns.Seek(anEdge))
    {
      const int aContour = (*aMaker)->Contour(anEdge);
      if (aContour > 0)
        return {**aMaker, aContour};
    }
    return {*myConfig, theContour};
  }

  // Makes a call that changes a maker, and records it. A call that throws leaves no trace.
  void change(std::function<void(Maker&)> theCall)
  {
    renew();
    try
    {
      theCall(*myConfig);
    }
    catch (...)
    {
      myConfig = replay();
      throw;
    }
    myCalls.push_back(std::move(theCall));
  }

  // Like change(), for a call that answers whether it did anything. One that did not is not
  // recorded, and it must have left the maker as it found it. Answers the call's answer.
  bool changeIf(std::function<bool(Maker&)> theCall)
  {
    renew();
    bool aDone = false;
    try
    {
      aDone = theCall(*myConfig);
    }
    catch (...)
    {
      myConfig = replay();
      throw;
    }
    if (aDone)
      myCalls.push_back([theCall = std::move(theCall)](Maker& aMaker) { theCall(aMaker); });
    return aDone;
  }

  // Remove(), which forgets what ran the contour: one that is added again is a new contour.
  void remove(const TopoDS_Edge& theEdge)
  {
    const int aContour = myConfig->Contour(theEdge);
    if (aContour > 0)
      myRuns.UnBind(myConfig->Edge(aContour, 1));
    change([theEdge](Maker& aMaker) { aMaker.Remove(theEdge); });
  }

  // A maker that has never run, holding the recorded contours and settings, for the caller to
  // Build.
  Maker& build()
  {
    renew();
    myRuns.Clear();
    for (int i = 1; i <= myConfig->NbContours(); ++i)
      myRuns.Bind(myConfig->Edge(i, 1), myConfig);
    myBuilt     = myConfig;
    myConfigRan = true;
    return *myConfig;
  }

  // config(), for the caller to Simulate contour `theContour`, which must be in range. It keeps
  // what it has already run.
  Maker& simulate(int theContour)
  {
    myRuns.Bind(myConfig->Edge(theContour, 1), myConfig);
    myConfigRan = true;
    return *myConfig;
  }

  // Forgets every build and simulation. The contours and settings stay.
  void reset()
  {
    renew();
    myBuilt.reset();
    myRuns.Clear();
  }

private:
  static std::shared_ptr<Maker> newMaker(const TopoDS_Shape& theShape)
  {
    // #3137: ChFi3d_Builder's constructor leaves `hasresult` unset and only Compute() assigns it,
    // so HasResult() on a maker never built reads whatever the storage held. Zero it first.
    void* aStorage = ::operator new(sizeof(Maker));
    memset(aStorage, 0, sizeof(Maker));
    Maker* aMaker = nullptr;
    try
    {
      aMaker = ::new (aStorage) Maker(theShape);
    }
    catch (...)
    {
      ::operator delete(aStorage);
      throw;
    }
    return std::shared_ptr<Maker>(aMaker, [](Maker* theMaker) {
      theMaker->~Maker();
      ::operator delete(theMaker);
    });
  }

  std::shared_ptr<Maker> replay() const
  {
    std::shared_ptr<Maker> aMaker = newMaker(myShape);
    for (const auto& aCall : myCalls)
      aCall(*aMaker);
    return aMaker;
  }

  void renew()
  {
    if (!myConfigRan)
      return;
    myConfig    = replay();
    myConfigRan = false;
  }

  TopoDS_Shape                             myShape;
  std::vector<std::function<void(Maker&)>> myCalls;
  std::shared_ptr<Maker>                   myConfig;
  bool                                     myConfigRan = false; // myConfig has built or simulated
  std::shared_ptr<Maker>                   myBuilt;             // ran the last Build()

  // The maker that last built or simulated each contour, keyed by the contour's first edge.
  NCollection_DataMap<TopoDS_Shape, std::shared_ptr<Maker>, TopTools_ShapeMapHasher> myRuns;
};

// The handles behind OCCTFilletBuilderRef and OCCTChamferBuilderRef. Here, in the one header every
// bridge file includes, so that there is one definition of each.
struct OCCTFilletBuilder
{
  OCCTBlendBuilderState<BRepFilletAPI_MakeFillet> state;

  OCCTFilletBuilder(const TopoDS_Shape& s)
      : state(s)
  {
  }
};

struct OCCTChamferBuilder
{
  OCCTBlendBuilderState<BRepFilletAPI_MakeChamfer> state;

  OCCTChamferBuilder(const TopoDS_Shape& s)
      : state(s)
  {
  }
};

// Add the edges named by `edgeIndices` (0-based, indexing `shape`'s own TopExp edge map) to
// `fillet`, through whichever Add overload the caller's radius law needs. Returns false, having
// added nothing further, when an index does not name an edge of `shape`.
//
// `addEdge(fillet, edge, entry)` is the only part that varies between the callers: `entry` is the
// index into the caller's own arrays, so a per-edge radius list can read its own element. It is
// called only for indices that resolve to a real edge.
//
// #520 made an out-of-range index reject the call. It used to be skipped here, so a batch with one
// bad index filleted the rest and reported success: a request honoured in part, presented as
// honoured in full, the same defect class as #439/#442/#443. The two radius-law entry points
// (OCCTShapeFilletVariable, OCCTShapeFilletEvolving) already rejected, so this is what makes all
// five agree. #568 finished the sweep, and this is now a thin wrapper over the resolution helper
// the five remaining sites share: only the TopoDS_Edge cast is specific to the fillet family.
//
// Not folded into occtShapeFilletEdgeList below because OCCTShapeHistoryFromFilletEdges has to
// keep its builder alive past the call, to hand back a BRepTools_History over it.
//
// Radius validation is the caller's, since the shapes it takes (one scalar, two scalars, an array,
// a (parameter, radius) point list) have nothing in common but occtValidFilletRadius above.
//
// #612: `addEdge` answers false for a request it cannot honour, in practice a malformed radius
// law, which is a caller error rather than a property of the geometry. The rest of the batch is
// then left unadded and the whole call fails, because every caller returns before Build() on false
// and a fillet carrying a contour with no radius must never reach it (see the SIGSEGV #520
// measured, below). The shared index resolver's own visitor stays void: the five other families
// that share it have nothing to refuse.
template <class AddEdge>
bool occtFilletAddEdges(BRepFilletAPI_MakeFillet& fillet,
                        const TopoDS_Shape&       shape,
                        const int32_t*            edgeIndices,
                        int32_t                   edgeCount,
                        AddEdge                   addEdge)
{
  bool honoured = true;
  bool resolved = occtUseSubShapesByIndex(shape,
                                          TopAbs_EDGE,
                                          edgeIndices,
                                          edgeCount,
                                          [&](const TopoDS_Shape& edge, int32_t i) {
                                            if (!honoured)
                                              return;
                                            honoured = addEdge(fillet, TopoDS::Edge(edge), i);
                                          });
  return resolved && honoured;
}

// === #612: a radius law belongs to the edge's own slot, in the edge's own contour ===
//
// Two independent facts about BRepFilletAPI_MakeFillet, both of which the bridge used to get wrong
// by writing `SetRadius(law, NbContours(), 1)`.
//
// (1) Add(edge) does not always create a contour. An edge tangent-continuous with one already added
// *extends* that contour instead, so NbContours(), "the contour that exists after the most recent
// Add", names the edge's own contour only when every Add happens to create one. Measured on a
// rounded-slot prism (2 lines + 2 semicircular arcs, extruded), adding a top-rim edge, a bottom-rim
// edge, then a second top-rim edge:
//
//   add top    -> NbContours()=1  Contour(edge)=1
//   add bottom -> NbContours()=2  Contour(edge)=2
//   add top    -> NbContours()=2  Contour(edge)=1   <<< the third law lands on the bottom rim
//
// Contour(E) returns the index of the contour holding E, or 0 for an edge in none, and is populated
// by Add() rather than by Build(), the same property #505 relies on.
//
// (2) SetRadius's third argument, IinC, is the index of the edge *within* that contour, and it
// selects a distinct per-edge slot. The bridge hardcoded it to 1, which is what made two edges of
// one contour look like an unresolvable conflict: both laws went to the same slot and the second
// replaced the first. It is not a conflict at all. Measured on the same slot rim, filleting the
// straight side and the tangent arc with radius 2 and 5:
//
//   both laws at IinC=1 (the old idiom)      9974.608333   <- the arc's 5 overwrote the line's 2
//   each law at its own IinC                10139.793468   <- BOTH honoured
//   Add(Radius, E), i.e. blendedEdges       10139.793468   <- byte-identical
//
// The Add(Radius, E) overload resolves the same slot internally (BRepFilletAPI_MakeFillet.cxx:67-77
// walks Contains(E, IinC)), which is why blendedEdges already honoured the very request
// filletEvolving could not. A non-constant law makes the slot visible on a single edge too: a
// 1 -> 4 taper on one added edge measures 10273.238348 / 10297.711861 / 10343.333856 / 10402.168644
// at IinC 1/2/3/4.
//
// So there is no ambiguity to refuse and no law to discard: each edge's law goes to its own slot.
// A single edge named twice in one call writes the same slot twice, and the later law wins: the
// ordinary meaning of assigning the same thing twice, not a silent substitution of some *other*
// edge's request.
//
// `indexInContour` is 0 when the edge is not in the named contour. Add() legitimately refuses an
// edge it cannot fillet, a free-boundary edge of an open shell, 4 of 12 on a box missing a face,
// and then Contour(E) is 0 and there is no slot to write. That is not an error here: Add(Radius, E)
// silently declines the same edges, and skipping them makes the law paths agree with it to the
// digit: surface area 465.09733552923257 both ways over all 12 edges of that shell. Measure such a
// shell by AREA: it is not a solid, so BRepGProp::VolumeProperties fabricates a number for it (the
// #605/#609 defect class), and that number is not even a property of the shape: it ranges 746.83
// to 748.28 depending on which face is dropped, while the area is 465.097 for all six.
//
// A batch in which *every* edge is refused leaves zero contours and Build() throws, so an
// all-refused request still fails rather than quietly returning the unfilleted input.
inline bool occtFilletEdgeSlot(const BRepFilletAPI_MakeFillet& fillet,
                               const TopoDS_Edge&              edge,
                               int32_t&                        contourIndex,
                               int32_t&                        indexInContour)
{
  contourIndex = fillet.Contour(edge);
  if (contourIndex < 1 || contourIndex > fillet.NbContours())
    return false;
  for (int32_t j = 1; j <= fillet.NbEdges(contourIndex); j++)
  {
    if (fillet.Edge(contourIndex, j).IsSame(edge))
    {
      indexInContour = j;
      return true;
    }
  }
  return false;
}

// === #520: the radius law, for the two entry points that take one ===
//
// A contour added by the law-taking Add(edge) overload carries no radius of its own, and
// BRepFilletAPI_MakeFillet::Build() **SIGSEGVs** on a contour that never receives one: an OS
// signal, so no catch(...) on this side of the bridge can turn it into nullptr. Every path that
// calls Add(edge) therefore has to reach a successful SetRadius, or return before Build().
// Measured in Scripts/repro/520-fillet-edge-index-contracts/ (`no-radius`, `radius-dropped`).
//
// Applying the law is one SetRadius(UandR, contour, 1) call, which is what makes the validation
// below worth sharing. OCCT's own contract for that array (BRepFilletAPI_MakeFillet.hxx):
//
//   - X is a *relative* parameter on the contour, between 0 and 1; Y is the radius there.
//   - With 1 point the X is ignored and the radius is constant; with 2 the X values are ignored
//     too and only the endpoint radii are used; with 3 or more OCCT renormalises via
//     (U - Uf) / (Ul - Uf), so the profile always spans the whole contour whatever the caller
//     wrote, and only the *relative* placement of the interior points survives.
//
// So the [0,1] range is not load-bearing inside OCCT, and that is exactly why it is checked here:
// a profile written outside it is silently reinterpreted rather than rejected, e.g.
// [(-5, 1), (0, 4), (7, 1)] puts its peak at 41.7% of the contour rather than at the start. The
// two degenerate orderings are worse than reinterpreted: equal parameters divide by zero, and
// descending ones reverse the law the caller wrote (measured: 7960.426609 against 7963.730821 for
// the ascending equivalent).
//
// Unlike the Add(radius, edge) path #489 measured, a non-positive radius here is not caught by
// OCCT at all: a profile containing -3.0 reports IsDone() == 1 and hands back a shape
// BRepCheck_Analyzer rejects. This predicate is the only thing standing between that and a caller.
//
// `pointAt(i)` returns the i-th point as a gp_Pnt2d(relative parameter, radius); the two callers
// hold their profiles in different layouts (parallel arrays, and an array of OCCTFilletRadiusPoint)
// and neither is worth copying to share this.
//
// #612: this takes the *edge* rather than a contour index and resolves both the contour and the
// edge's slot within it (occtFilletEdgeSlot above), so a caller can no longer name the wrong one,
// which is exactly what `SetRadius(law, NbContours(), 1)` did here.
//
// False means the *profile* is malformed, which is a caller error and rejects the whole call. An
// edge OCCT declined to add is not a caller error and returns true having placed nothing: see
// occtFilletEdgeSlot for why that matches what Add(Radius, E) does with the same edge.
template <class PointAt>
bool occtFilletSetRadiusProfile(BRepFilletAPI_MakeFillet& fillet,
                                const TopoDS_Edge&        edge,
                                int32_t                   pointCount,
                                PointAt                   pointAt)
{
  if (pointCount < 1)
    return false;

  TColgp_Array1OfPnt2d UandR(1, pointCount);
  double               previous = 0;
  for (int32_t i = 0; i < pointCount; i++)
  {
    gp_Pnt2d point = pointAt(i);
    if (!occtValidFilletRadius(point.Y()))
      return false;
    // Written as a positive test so NaN, which compares false against everything, is rejected
    // by the same expression rather than needing its own.
    if (!(point.X() >= 0.0 && point.X() <= 1.0))
      return false;
    if (i > 0 && !(point.X() > previous))
      return false;
    previous = point.X();
    UandR.SetValue(i + 1, point);
  }

  int32_t contourIndex = 0, indexInContour = 0;
  if (!occtFilletEdgeSlot(fillet, edge, contourIndex, indexInContour))
    return true;

  fillet.SetRadius(UandR, contourIndex, indexInContour);
  return true;
}

// === #639: which requested edges did OCCT decline ===
//
// Add(edge) and its radius-carrying overloads add a fillet contour, or do nothing at all when the
// edge cannot support one (a free-boundary edge of an open shell, one adjacent face short of the
// two a blend needs) -- silently, with no exception and no false return, which is why
// filleted(edges:radius:) and its siblings could only ever SKIP a declined edge, never report it.
// Contour(E) is the one signal OCCT exposes for this: 0 when E landed in no contour, populated by
// Add() itself rather than by Build() (the same fact #612's occtFilletEdgeSlot above already
// relies on for per-edge radius-law placement). There is no second signal for *why* -- Add()
// returns void, and BRepFilletAPI_MakeFillet's own NbFaultyContours()/BadShape()/StripeStatus()
// describe a contour that failed during Build(), which a never-added edge never reaches -- so this
// reports WHICH edges were declined, not why, matching what OCCT itself can answer.
//
// Called after every Add() in `edgeIndices` has run and before Build(), so a later edge's Add()
// extending an earlier edge's tangent contour is already reflected. Re-resolves `edgeIndices`
// against `shape`'s own edge map rather than threading resolved TopoDS_Edge values out of
// occtFilletAddEdges's visitor, trading one extra read-only walk for keeping that helper's
// signature untouched. An index the map cannot resolve is skipped rather than asserted: the caller
// (occtFilletAddEdges) already rejected the whole request in that case, so every index reaching
// here resolved the first time too.
inline std::vector<int32_t> occtFilletDeclinedIndices(const BRepFilletAPI_MakeFillet& fillet,
                                                      const TopoDS_Shape&             shape,
                                                      const int32_t*                  edgeIndices,
                                                      int32_t                         count)
{
  std::vector<int32_t>       declined;
  TopTools_IndexedMapOfShape map;
  occtMapSubShapes(shape, TopAbs_EDGE, map);
  for (int32_t i = 0; i < count; i++)
  {
    TopoDS_Shape sub = occtMappedSubShapeAt(map, edgeIndices[i]);
    if (sub.IsNull())
      continue;
    if (fillet.Contour(TopoDS::Edge(sub)) == 0)
      declined.push_back(edgeIndices[i]);
  }
  return declined;
}

// Writes occtFilletDeclinedIndices's result into the two optional caller-owned out-params every
// #639-reporting entry point takes: `outDeclinedCount` gets the true count, and (when non-null)
// `declinedEdgeIndices` gets that many indices, in `edgeIndices`' own order. The caller is
// responsible for sizing `declinedEdgeIndices` to at least `edgeCount` -- the mathematical upper
// bound on how many of `edgeCount` requested edges can be declined -- so there is no separate
// capacity parameter to get wrong.
inline void occtFilletWriteDeclined(const BRepFilletAPI_MakeFillet& fillet,
                                    const TopoDS_Shape&             shape,
                                    const int32_t*                  edgeIndices,
                                    int32_t                         edgeCount,
                                    int32_t*                        declinedEdgeIndices,
                                    int32_t*                        outDeclinedCount)
{
  if (!declinedEdgeIndices && !outDeclinedCount)
    return;
  std::vector<int32_t> declined = occtFilletDeclinedIndices(fillet, shape, edgeIndices, edgeCount);
  if (outDeclinedCount)
    *outDeclinedCount = static_cast<int32_t>(declined.size());
  if (declinedEdgeIndices)
  {
    for (size_t i = 0; i < declined.size(); i++)
      declinedEdgeIndices[i] = declined[i];
  }
}

// === #3755: a done, valid fillet can have lost most of the body ===
//
// Measured on the pinned kernel, Scripts/repro/3755/. A post united with a sphere of radius 20,
// its root edges filleted at radius 2, comes back done and valid with 31850 of the sphere's 33510
// missing when the sphere's seam passes near a corner of the post: the corner is closed by one
// face generated from the vertex that spans the hole, and the sphere face is cut down to what is
// left. BRepCheck_Analyzer has nothing to object to and the face and solid counts are ordinary, so
// neither predicate above sees it. Carried patch 0119 corrects the cause in the kernel; this stays
// as the check on the result, since the same routine (PerformMoreThreeCorner) closes other
// corners. It has a second case already, which no patch corrects: a cube less its inscribed
// sphere, whose void touches the six faces, is filleted into a cube with no void.
//
// What is tested is the one thing a rolling-ball blend cannot do. It changes the solid only between
// each blended edge and the two lines where the ball touches the faces, so every point added or
// removed lies within `reach` of a blended edge, where `reach` is how far those contact lines are
// from the edge. The points within `reach` of a connected curve of length L fill at most
// pi * reach^2 * L + 4/3 * pi * reach^3 (a tube and its two end caps; joining a further piece of
// curve at a point already covered adds its tube alone), so over all contours
//
//   |volume after - volume before|  <=  pi * reach^2 * L + 4/3 * pi * reach^3 * contours.
//
// It is a containment and not an estimate: for two planes at a dihedral angle the blend changes
// (t - atan t) / (pi * t^2) of the tube, t = cot(angle / 2), which peaks at 0.073. Over 342 sound
// fillets (boxes, cylinders, cones, spheres, tori, concave and mixed selections, 15 to 330 degrees
// of solid round the edge, variable radii, radii up to the face width) the largest share measured
// is 0.0703; the 29 results that had lost the sphere are 18 to 174 times over the bound
// (Scripts/repro/3755/).
//
// `reach` is measured on the result, on the faces the maker generated from the blended EDGES only.
// Those are the blend's own strips, and their far boundaries are the contact lines. The faces
// generated from a vertex are left out on purpose: the face that spans the hole is one of them, and
// measuring it would make the bound as large as the damage. It is measured and not derived from
// the radius because the contact line's distance depends on the angle and the curvature of the two
// faces, which the radius does not carry (at a dihedral angle of 15 degrees it is 7.6 radii).
//
// The direction of every approximation is towards accepting. The blended edges are measured as
// polylines and the largest gap between a polyline and its curve is added to `reach`; the strips
// are sampled over their whole parameter box, which holds the face; and a volume difference below
// what the volume integral resolves (kBlendVolumeResolution of the two volumes, the accuracy
// occtVolumeMassProperties accepts a face at, #3625) is not counted. A result this cannot measure
// (no solid, no strip, a throw while measuring) is accepted: this predicate refuses what it has
// measured to be impossible and nothing else.
//
// It holds where each face turns through less than a right angle between the edge and its contact
// line. Past that a point between them can be farther from the edge than the contact line is.
constexpr double kBlendVolumeResolution = 1.0e-4;
constexpr int    kFilletSpanSegments    = 64;

// One contour of a fillet as it stood before Build(): its edges, and their polylines,
// kFilletSpanSegments + 1 points an edge.
struct OCCTFilletContourSpan
{
  std::vector<TopoDS_Edge> edges;
  std::vector<gp_XYZ>      points;
};

struct OCCTFilletSpan
{
  std::vector<OCCTFilletContourSpan> contours;
  double                             length = 0.0; // of every blended edge
  double                             sag    = 0.0; // largest gap between a polyline and its curve
};

// The edges `fillet` will blend, tangent neighbours included. Read BEFORE Build(): a build appends
// corner stripes that have no spine (#3588), and NbEdges reads the spine.
inline OCCTFilletSpan occtFilletSpan(const BRepFilletAPI_MakeFillet& fillet)
{
  OCCTFilletSpan span;
  try
  {
    const int contourCount = fillet.NbContours();
    for (int ic = 1; ic <= contourCount; ++ic)
    {
      OCCTFilletContourSpan contour;
      const int             edgeCount = fillet.NbEdges(ic);
      for (int j = 1; j <= edgeCount; ++j)
      {
        const TopoDS_Edge& edge = fillet.Edge(ic, j);
        if (edge.IsNull() || BRep_Tool::Degenerated(edge))
          continue;
        const BRepAdaptor_Curve curve(edge);
        const double            first = curve.FirstParameter();
        const double            step  = (curve.LastParameter() - first) / kFilletSpanSegments;
        span.length += occtAdaptorArcLength(curve, first, curve.LastParameter());
        contour.edges.push_back(edge);
        for (int i = 0; i <= kFilletSpanSegments; ++i)
        {
          contour.points.push_back(curve.Value(first + step * i).XYZ());
          if (i > 0)
          {
            const gp_XYZ& a    = contour.points[contour.points.size() - 2];
            const gp_XYZ  half = 0.5 * (a + contour.points.back());
            span.sag =
              std::max(span.sag, (curve.Value(first + step * (i - 0.5)).XYZ() - half).Modulus());
          }
        }
      }
      if (!contour.edges.empty())
        span.contours.push_back(std::move(contour));
    }
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    span = OCCTFilletSpan(); // nothing measured: occtFilletResultIsLocal then accepts
  }
  return span;
}

inline double occtFilletDistanceToContour(const OCCTFilletContourSpan& contour, const gp_XYZ& point)
{
  double       best     = std::numeric_limits<double>::max();
  const size_t perEdge  = kFilletSpanSegments + 1;
  const size_t edgeSpan = contour.points.size() / perEdge;
  for (size_t e = 0; e < edgeSpan; ++e)
  {
    for (size_t i = 0; i + 1 < perEdge; ++i)
    {
      const gp_XYZ& a       = contour.points[e * perEdge + i];
      const gp_XYZ  along   = contour.points[e * perEdge + i + 1] - a;
      const double  square  = along.SquareModulus();
      const double  raw     = square > 0.0 ? (point - a).Dot(along) / square : 0.0;
      const double  clamped = std::min(1.0, std::max(0.0, raw));
      best                  = std::min(best, (point - (a + clamped * along)).SquareModulus());
    }
  }
  return std::sqrt(best);
}

// How far the strips the maker generated from the blended edges reach from those edges' own
// contours, or a negative number when the result holds no such strip. Read AFTER Build().
inline double occtFilletReach(BRepFilletAPI_MakeFillet& fillet,
                              const OCCTFilletSpan&     span,
                              const TopoDS_Shape&       result)
{
  TopTools_IndexedMapOfShape inResult;
  TopExp::MapShapes(result, TopAbs_FACE, inResult);
  double reach = -1.0;
  for (const OCCTFilletContourSpan& contour : span.contours)
  {
    TopTools_IndexedMapOfShape strips;
    for (const TopoDS_Edge& edge : contour.edges)
    {
      for (const TopoDS_Shape& made : fillet.Generated(edge))
      {
        if (!made.IsNull() && made.ShapeType() == TopAbs_FACE && inResult.Contains(made))
          strips.Add(made);
      }
    }
    for (int k = 1; k <= strips.Extent(); ++k)
    {
      const TopoDS_Face& face = TopoDS::Face(strips(k));
      for (TopExp_Explorer boundary(face, TopAbs_EDGE); boundary.More(); boundary.Next())
      {
        const TopoDS_Edge& edge = TopoDS::Edge(boundary.Current());
        if (BRep_Tool::Degenerated(edge))
          continue;
        const BRepAdaptor_Curve curve(edge);
        const double            first = curve.FirstParameter();
        const double            step  = (curve.LastParameter() - first) / 16;
        for (int i = 0; i <= 16; ++i)
          reach =
            std::max(reach,
                     occtFilletDistanceToContour(contour, curve.Value(first + step * i).XYZ()));
      }
      TopLoc_Location location;
      if (BRep_Tool::Surface(face, location).IsNull())
        continue;
      const BRepAdaptor_Surface surface(face);
      double                    u0 = 0.0, u1 = 0.0, v0 = 0.0, v1 = 0.0;
      BRepTools::UVBounds(face, u0, u1, v0, v1);
      for (int i = 0; i <= 8; ++i)
      {
        for (int j = 0; j <= 8; ++j)
        {
          const gp_Pnt at = surface.Value(u0 + (u1 - u0) * i / 8, v0 + (v1 - v0) * j / 8);
          reach           = std::max(reach, occtFilletDistanceToContour(contour, at.XYZ()));
        }
      }
    }
  }
  return reach < 0.0 ? reach : reach + span.sag;
}

// The most a fillet over `span` can change the volume of its solid, given how far it reaches.
inline double occtFilletVolumeBound(const OCCTFilletSpan& span, double reach)
{
  return M_PI * reach * reach * span.length
         + 4.0 / 3.0 * M_PI * reach * reach * reach * static_cast<double>(span.contours.size());
}

// False when `result` differs from `input` by more volume than the blended edges can reach, which
// no fillet of them can do. `span` is occtFilletSpan(fillet) as read before fillet.Build().
inline bool occtFilletResultIsLocal(BRepFilletAPI_MakeFillet& fillet,
                                    const OCCTFilletSpan&     span,
                                    const TopoDS_Shape&       input,
                                    const TopoDS_Shape&       result)
{
  if (input.IsNull() || result.IsNull() || span.contours.empty())
    return true;
  try
  {
    GProp_GProps before, after;
    if (!occtVolumeMassProperties(input, before) || !occtVolumeMassProperties(result, after))
      return true; // a shell or a face: no volume to compare
    const double reach = occtFilletReach(fillet, span, result);
    if (reach < 0.0)
      return true; // no strip to measure
    const double changed = std::abs(after.Mass() - before.Mass());
    const double unresolved =
      kBlendVolumeResolution * (std::abs(before.Mass()) + std::abs(after.Mass()));
    if (changed <= occtFilletVolumeBound(span, reach) + unresolved)
      return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return true; // not measured, so not refused
  }
  occtBlendRecordRefusal("fillet changed the volume by more than its blended edges can reach");
  return false;
}

// occtFilletAddEdges plus the build-and-wrap half: the guard, the perform/check/result triad, and
// the catch(...) that turns any OCCT failure into nullptr. This is the whole body of the three
// edge-list fillet entry points bar their radius law.
//
// `declinedEdgeIndices`/`outDeclinedCount` default to null for the two callers that do not report
// (#639): occtFilletWriteDeclined is then a no-op and nothing about the existing skip behaviour or
// its cost changes.
template <class AddEdge>
OCCTShapeRef occtShapeFilletEdgeList(OCCTShapeRef   shape,
                                     const int32_t* edgeIndices,
                                     int32_t        edgeCount,
                                     AddEdge        addEdge,
                                     int32_t*       declinedEdgeIndices = nullptr,
                                     int32_t*       outDeclinedCount    = nullptr)
{
  if (outDeclinedCount)
    *outDeclinedCount = 0;
  if (!shape || !edgeIndices || edgeCount < 1)
    return nullptr;

  try
  {
    BRepFilletAPI_MakeFillet fillet(shape->shape);
    if (!occtFilletAddEdges(fillet, shape->shape, edgeIndices, edgeCount, addEdge))
    {
      return nullptr;
    }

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
    if (!occtBlendResultIsAnswer(shape->shape, result)
        || !occtFilletResultIsLocal(fillet, span, shape->shape, result))
      return nullptr;

    return new OCCTShape(result);
  }
  catch (...)
  {
    return nullptr;
  }
}

// === #3518: a contour index is valid in 1..NbContours(), and OCCT checks neither end reliably ===
//
// ChFi3d_Builder::Value(I) walks the stripe list I-1 times and dereferences the iterator it ends
// on, so I <= 1 runs no steps (0 and every negative index read contour 1) and I past the list, or
// any I on a builder with no contour, steps onto a null node. NbEdges and Edge call it with no test
// at all, and StripeStatus dereferences the stripe it failed to find; Length, Radius, IsConstant,
// Closed, ClosedAndTangent, FirstVertex, LastVertex, Abscissa, RelativeAbscissa, SetRadius and
// ResetContour test only `IC <= NbElements()`, the upper bound. The lower one is the one that
// matters: 0 and the negatives pass it, read or write contour 1, and fault when there is none.
// Scripts/repro/3518/ measured every accessor in nine builder states, one forked process per
// (state, accessor, index).
//
// NbContours() is safe in every one of those states (it only walks the stripe list), so it is the
// bound to test against. The edge index within a contour (Edge(I, J), SetRadius(R1, R2, IC, IinC))
// indexes the spine's edge sequence unchecked as well; NbEdges(IC) is safe once IC is in range.
//
// BRepFilletAPI_MakeChamfer shares ChFi3d_Builder::Value and the same unchecked accessors, so the
// rule is one template over the two builder classes (#3523): OCCTBridge_Modeling_Fillet.mm and
// OCCTBridge_Modeling_Chamfer.mm both reach it, which is what places it here and not in either .mm
// (okf/policies/helper-placement-by-reach.md). The two fillet names below are kept for the sites
// that already call them.
template <class Blend>
inline bool occtBlendContourInRange(const Blend& blend, int32_t contourIndex)
{
  return contourIndex >= 1 && contourIndex <= blend.NbContours();
}

template <class Blend>
inline bool occtBlendEdgeInContourInRange(const Blend& blend,
                                          int32_t      contourIndex,
                                          int32_t      edgeIndex)
{
  return occtBlendContourInRange(blend, contourIndex) && edgeIndex >= 1
         && edgeIndex <= blend.NbEdges(contourIndex);
}

inline bool occtFilletContourInRange(const BRepFilletAPI_MakeFillet& fillet, int32_t contourIndex)
{
  return occtBlendContourInRange(fillet, contourIndex);
}

inline bool occtFilletEdgeInContourInRange(const BRepFilletAPI_MakeFillet& fillet,
                                           int32_t                         contourIndex,
                                           int32_t                         edgeIndex)
{
  return occtBlendEdgeInContourInRange(fillet, contourIndex, edgeIndex);
}

// === #3608: the face a chamfer measures from ===
//
// BRepFilletAPI_MakeChamfer::Add and AddDA take the face "where Dis1 is measured", and use it only
// if it is one of the two faces of the edge given: any other face silently becomes the first face
// of the edge in the edge-face map (ChFi3d_Builder_1.cxx, PerformElement), so the first distance
// can land on the opposite side and nothing says so. SetDists, SetDist and SetDistAngle take a face
// on any edge of the contour and throw for the rest ("the face is not common to any of edges of the
// contour", ChFi3d_ChBuilder.cxx), which is OCCT's own rule for a reference face of a contour, and
// the one applied here. Implemented in OCCTBridge_Modeling_Chamfer.mm; measured by
// Scripts/repro/3608/.

// What to do with a chamfer add that names a face.
enum class OCCTChamferAdd
{
  Refuse,  // the face is on no side of the edge's contour: add nothing, report failure
  Present, // the edge is already in a contour that measures exactly this: OCCT would do nothing
  Add      // call Add or AddDA with `addFace`
};

// `shape` is the shape `chamfer` was made from, and is not changed. `addFace` is set only for Add:
// the face of `edge` on the side of `face`, which is `face` itself when it is one of the edge's
// two.
OCCTChamferAdd occtChamferPlanTwoDists(const BRepFilletAPI_MakeChamfer& chamfer,
                                       const TopoDS_Shape&              shape,
                                       const TopoDS_Edge&               edge,
                                       const TopoDS_Face&               face,
                                       double                           dist1,
                                       double                           dist2,
                                       TopoDS_Face&                     addFace);
OCCTChamferAdd occtChamferPlanDistAngle(const BRepFilletAPI_MakeChamfer& chamfer,
                                        const TopoDS_Shape&              shape,
                                        const TopoDS_Edge&               edge,
                                        const TopoDS_Face&               face,
                                        double                           dist,
                                        double                           angle,
                                        TopoDS_Face&                     addFace);

// === #505: the precondition BRepFilletAPI_MakeFillet's edge-keyed radius laws never check ===
//
// GetBounds, GetLaw and SetLaw each take a (contour index, TopoDS_Edge) pair and each resolve it
// through ChFiDS_FilSpine::ChangeLaw(E), which asks ChFiDS_Spine::Index(E) where the edge sits in
// that contour's spine. Index returns 0 for an edge the spine does not hold, and ChangeLaw then
// uses it anyway: ElSpine(0) -> FirstParameter(0) -> abscissa->Value(-1). Neither that access nor
// ChFi3d_FilBuilder's own Value(IC) has a live bounds check, because OCCT's *_Raise_if macros are
// compiled out of the pinned Release build. So nothing anywhere rejects the request; it just
// answers about whatever the out-of-range index lands on. Measured on a 10x10x10 box
// (Scripts/repro/505-filletbuilder-edge-type/):
//
//   - Two contours, GetBounds(1, edgeOfContour2): returns true, with contour 1's bounds and contour
//     1's law. The edge argument stops mattering the moment Index() answers 0.
//   - GetBounds(1, edgeInNoContour): same, true with contour 1's law.
//   - SetLaw(1, edgeInNoContour, law): overwrites contour 1's law and reports nothing.
//   - GetBounds(0, e) and GetBounds(-1, e): true, again with contour 1's answer. The upper bound is
//     checked upstream (IC <= NbElements()), so 2 and 99 do return false; only the low side leaks.
//
// Contour(E) is the same TopoDS_Shape::IsSame walk over the same spines that Index(E) is about to
// do, so it decides exactly this question, and it is populated by Add() rather than by Build(),
// which means it is equally valid before and after the fillet is built.
inline bool occtFilletContourHoldsEdge(const BRepFilletAPI_MakeFillet& fillet,
                                       int32_t                         contourIndex,
                                       const TopoDS_Edge&              edge)
{
  if (!occtFilletContourInRange(fillet, contourIndex))
    return false;
  return fillet.Contour(edge) == contourIndex;
}

// === #492: one analytical-conversion path per GeomConvert converter class ===
//
// GeomConvert_CurveToAnaCurve and GeomConvert_SurfToAnaSurf each had two independently-grown
// wrapper families (v0.30.0 and v0.78) that made the identical OCCT call and then disagreed about
// what to do with the answer: the older curve wrapper hardcoded the curve's own parameter range and
// discarded newFirst/newLast/Gap(), and the older surface wrapper carried an "already analytical"
// guard its younger sibling never grew. These two helpers are the single path all of them now take.
//
// The contract both entry points guarantee, and neither guaranteed before:
//
//   1. Success yields a NEW object that shares no state with the input. This is not decoration.
//      GeomConvert_CurveToAnaCurve::ConvertToAnalytical hands back the *input handle itself* when
//      the curve is already analytical -- ComputeLine and ComputeCircle both down-cast the input
//      and return it (GeomConvert_CurveToAnaCurve.cxx:186, :296) -- and for a Geom_TrimmedCurve it
//      returns the basis curve the trim still holds. Both wrappers then handed that shared curve to
//      Swift as a separate Curve3D, so an in-place transform on the "converted" curve moved the
//      original too. Measured, not theorised: translating the result of
//      Curve3D.circle(...).toAnalytical() by 100 moved the source circle by exactly 100.
//
//      GeomConvert_SurfToAnaSurf never does this -- every branch allocates
//      (GeomConvert_SurfToAnaSurf.cxx:791-807 for already-analytical input, and every newSurf[]
//      assignment elsewhere), so the old same-handle guard was dead code against this kernel. It is
//      still copied here, because "the current kernel happens to allocate" is exactly the
//      assumption that let the two families drift apart in the first place. Both results are tiny
//      analytic objects (line/circle/ellipse; plane/cylinder/cone/sphere/torus), so the copy is
//      free.
//
//   2. Failure is one outcome, not three. A null input, an unrecognisable input and a thrown
//      Standard_Failure (the bounded surface overload throws Geom_BSplineSurface::Segment on
//      inverted UV bounds) all return false, leaving the out-parameters untouched.
//
// "Already analytical" is a success, not a rejection, on both sides -- a circle IS its analytical
// form. Gap() reports 0 exactly for those, which is how a caller tells them apart.

#include <GeomConvert_CurveToAnaCurve.hxx>
#include <GeomConvert_SurfToAnaSurf.hxx>

// Recognise `curve` over [first, last] as a line, circle or ellipse.
//
// outFirst/outLast come back in the RECOGNISED curve's own parameterisation, which is not the
// input's: a BSpline circle asked about [pi/2, 3pi/2] reports [0, 3.06] on the Geom_Circle it
// returns. Trimmed curves are unwrapped to their basis curve before recognition.
inline bool occtCurveToAnalytical(const occ::handle<Geom_Curve>& curve,
                                  double                         tolerance,
                                  double                         first,
                                  double                         last,
                                  occ::handle<Geom_Curve>&       outCurve,
                                  double&                        outFirst,
                                  double&                        outLast,
                                  double&                        outGap)
{
  if (curve.IsNull())
    return false;
  try
  {
    GeomConvert_CurveToAnaCurve converter(curve);
    occ::handle<Geom_Curve>     result;
    double                      newFirst = first, newLast = last;
    if (!converter.ConvertToAnalytical(tolerance, result, first, last, newFirst, newLast))
    {
      return false;
    }
    if (result.IsNull())
      return false;
    occ::handle<Geom_Curve> detached = occ::handle<Geom_Curve>::DownCast(result->Copy());
    if (detached.IsNull())
      return false;
    outCurve = detached;
    outFirst = newFirst;
    outLast  = newLast;
    outGap   = converter.Gap();
    return true;
  }
  catch (...)
  {
    return false;
  }
}

// Recognise `surface` as a plane, cylinder, cone, sphere or torus.
//
// uvBounds is either null, for the whole surface, or four doubles {uMin, uMax, vMin, vMax}
// selecting the sub-patch to fit. Those are the two ConvertToAnalytical overloads; nothing else
// differs between them.
inline bool occtSurfaceToAnalytical(const occ::handle<Geom_Surface>& surface,
                                    double                           tolerance,
                                    const double*                    uvBounds,
                                    occ::handle<Geom_Surface>&       outSurface,
                                    double&                          outGap)
{
  if (surface.IsNull())
    return false;
  try
  {
    GeomConvert_SurfToAnaSurf converter(surface);
    occ::handle<Geom_Surface> result = uvBounds ? converter.ConvertToAnalytical(tolerance,
                                                                                uvBounds[0],
                                                                                uvBounds[1],
                                                                                uvBounds[2],
                                                                                uvBounds[3])
                                                : converter.ConvertToAnalytical(tolerance);
    if (result.IsNull())
      return false;
    occ::handle<Geom_Surface> detached = occ::handle<Geom_Surface>::DownCast(result->Copy());
    if (detached.IsNull())
      return false;
    outSurface = detached;
    outGap     = converter.Gap();
    return true;
  }
  catch (...)
  {
    return false;
  }
}

// === #405/#494: one resolution behind every GeomLProp_* local-property construction ===
//
// GeomLProp_SLProps / GeomLProp_CLProps / GeomLProp_CLProps2d each take a `Resolution` their own
// headers document as "the linear tolerance (it is used to test if a vector is null)". It is not a
// comparison or display tolerance: it decides whether a derivative at one (u, v) counts as null,
// and so whether the tangent, normal and curvature are reported as existing at all. Two entry
// points that pass different values disagree about the *existence* of curvature at the same point
// on the same geometry, which is the defect #405 fixed for three Surface entry points and #494
// finished for the rest.
//
// A *smaller* resolution is the more permissive one. The null test is
// `derivative.SquareMagnitude() > resolution * resolution`, so the 1e-10 the Local* family used to
// pass called a derivative significant that Precision::Confusion() calls null -- the opposite of
// how a tolerance usually reads, which is why the drift survived #405's own audit.
//
// Measured before converging them (Scripts/repro/494-lprop-resolution/): on a cone approaching its
// apex, 1e-10 reports curvature defined with mean curvature -8.66e7 at v = 1e-8 where
// Precision::Confusion() reports it undefined; on a cubic Bezier whose first two poles sit 1e-8
// apart, 1e-10 returns curvature 6.67e15 where Precision::Confusion() returns RealLast(). The
// third value in play, the 1e-6 of OCCTGeomLPropCLProps/OCCTGeomLPropSLProps, was the same value
// #405 removed from OCCTSurfaceCurvatures.
//
// #529 finished the job on the adaptor side. BRepLProp_SLProps and BRepLProp_CLProps are not a
// different class family at all: in OCCT 8.0 they are `using` aliases for the very templates
// GeomLProp_SLProps/GeomLProp_CLProps alias, instantiated over
// BRepAdaptor_Surface/BRepAdaptor_Curve instead of a Geom_ handle (BRepLProp_SLProps.hxx is nine
// lines long). Same Resolution, same meaning, so the same value -- see
// occtFaceLocalProps/occtEdgeLocalProps below.
inline double occtLocalPropsResolution()
{
  return Precision::Confusion();
}

// Construct the local-properties object for a surface at (u, v), computing derivatives up to
// `order` (1 for tangents and the normal, 2 for curvature). C++17 guarantees the returned prvalue
// is constructed directly into the caller's variable, so nothing is copied or moved.
inline GeomLProp_SLProps occtSurfaceLocalProps(const occ::handle<Geom_Surface>& surface,
                                               double                           u,
                                               double                           v,
                                               int                              order)
{
  return GeomLProp_SLProps(surface, u, v, order, occtLocalPropsResolution());
}

// Curve counterpart. The parameter is bound here rather than through a later SetParameter() call,
// which the two-step callers (construct, then SetParameter) get for free.
inline GeomLProp_CLProps occtCurveLocalProps(const occ::handle<Geom_Curve>& curve,
                                             double                         u,
                                             int                            order)
{
  return GeomLProp_CLProps(curve, u, order, occtLocalPropsResolution());
}

// 2D curve counterpart, over Geom2d_Curve.
inline GeomLProp_CLProps2d occtCurve2dLocalProps(const occ::handle<Geom2d_Curve>& curve,
                                                 double                           u,
                                                 int                              order)
{
  return GeomLProp_CLProps2d(curve, u, order, occtLocalPropsResolution());
}

// The topological counterparts (#529). A face and the surface under it are the same geometry asked
// the same question, so OCCTFaceLPropMeanCurvature and OCCTFaceGetMeanCurvature have to agree about
// whether the curvature exists at a given (u, v); the adaptor these read through changes how the
// derivatives are fetched, not what counts as a null one.
//
// Measured on the pinned kernel (Scripts/repro/529-breplprop-resolution/), the two values disagree
// exactly where the derivative magnitude falls between them: on a cone face approaching its apex,
// 1e-6 reports the curvature undefined at v = 1e-6 where every Geom_-side entry point reports mean
// curvature -8.66e5, and the disagreement runs down to v = 3e-7.
//
// The adaptor is the caller's, not built here: every one of these call sites needs it for something
// else too -- its parameter bounds, or a second props object at a different order.
inline BRepLProp_SLProps occtFaceLocalProps(const BRepAdaptor_Surface& surface,
                                            double                     u,
                                            double                     v,
                                            int                        order)
{
  return BRepLProp_SLProps(surface, u, v, order, occtLocalPropsResolution());
}

// Edge counterpart, over BRepAdaptor_Curve. As with occtCurveLocalProps the parameter is bound in
// the constructor rather than through a later SetParameter() call.
inline BRepLProp_CLProps occtEdgeLocalProps(const BRepAdaptor_Curve& curve, double u, int order)
{
  return BRepLProp_CLProps(curve, u, order, occtLocalPropsResolution());
}

// Whether a curvature reported by GeomLProp_CLProps/CLProps2d can be turned into a radius, and so
// into a normal direction or a centre of curvature.
//
// Two ways it cannot, and every bridge entry point that inverts a curvature has to reject both:
//
//   - Curvature at or below the resolution. A straight stretch of curve has no centre of
//     curvature; OCCT's own CentreOfCurvature() throws LProp_NotDefined here.
//
//   - Curvature exactly RealLast(). OCCT returns that sentinel, meaning infinite curvature, when
//     the first significant derivative has order > 1 -- a cusp, e.g. a Bezier whose first two
//     poles coincide. IsTangentDefined() is still true there (the search falls through to D2), and
//     RealLast() passes any "is the curvature big enough" test, so the sentinel used to flow
//     straight into CentreOfCurvature(). That is worse than an exception: LProp_CurveUtils::
//     Curvature() returns the sentinel *without* assigning the myCurvature field it normally sets,
//     leaving it 0.0, so ComputeCentreOfCurvature divides the normal by zero and the caller gets
//     (nan, inf, nan) reported as a successfully computed point. Measured on the same cusped
//     Bezier. Normal() rejects the sentinel explicitly and throws, so it was never exposed there.
//
// Non-finite values cannot arise from OCCT's own arithmetic here, but are rejected too so that a
// caller of this predicate never has to ask a second question about the value it approved.
inline bool occtCurveCurvatureIsInvertible(double curvature)
{
  return std::isfinite(curvature) && curvature != RealLast()
         && std::abs(curvature) > occtLocalPropsResolution();
}

// === #539: the nearest point on a curve, over the range the caller actually has ===
//
// For every bridge entry point that promises the CLOSEST point on a bounded curve, rather than the
// closest of whatever an OCCT search happened to find. No single OCCT call answers this correctly,
// which is why the two entry points that asked it had picked one each and were wrong in different
// ways:
//
//   ShapeAnalysis_Curve::Project answers on any curve, but on an analytic basis (line, circle,
//     ellipse) it solves on the basis curve and reports a parameter outside [first, last] as though
//     it were on the curve. A segment trimmed to [3, 8] calls (100, 0, 0) distance 0; a point on
//     the full circle but off the arc reads as distance 0 too. Passing the range does not help --
//     the 7-argument overload documents itself as EXTENDING the range, and measured identically.
//     Its AdjustToEnds flag, which reads like it might already cover this, changed no measured
//     answer either way.
//
//   GeomAPI_ProjectPointOnCurve honours the range, but returns extrema, not minima: on a half
//     circle the only extremum in range can be the FAR side, reported as LowerDistance (11 where
//     the truth is 7.81), and it finds nothing at all whenever the nearest point is an end.
//
//   The ends themselves are the answer whenever the nearest point is not a perpendicular foot --
//     the ordinary case for a point beyond a trimmed curve, and the one neither call covers.
//
// Taking the minimum over all three is correct on all 51 curve/point combinations measured for
// #539 (line, circle, ellipse, parabola, hyperbola, Bezier, BSpline and offset curves, trimmed and
// not), where ShapeAnalysis_Curve alone was right on 37 and GeomAPI alone on 25. The two it fixes
// beyond the trimmed-range defect the issue named: a parabola or hyperbola whose only in-range
// extremum is a MAXIMUM (both calls answered 20 and 27 where the truth was 19.6 and 25.5), and any
// arc queried from outside its own span.
//
// Periodic bases need no special handling here, and deliberately get none. Geom_TrimmedCurve
// normalises its own domain (trimming a circle to [-1, 1] reports [5.28, 7.28]) and Project returns
// the periodic representative nearest that domain, so a parameter landing outside it is genuinely
// outside the curve -- verified over ten seam-crossing and beyond-one-period cases, every one of
// which the plain clamp below answered exactly.
//
// `first`/`last` are passed in rather than read off the curve because the two callers disagree
// about where the range lives: a Curve3D carries its own, while an edge's range comes from
// BRep_Tool::Curve and usually bounds an unbounded basis curve.
//
// Returns false only when there is nothing to answer with -- a null curve, or a curve on which
// every candidate failed to evaluate. An unbounded curve with no extremum keeps the
// ShapeAnalysis_Curve answer, so callers that always answered still always answer.

#include <ShapeAnalysis_Curve.hxx>
#include <GeomAPI_ProjectPointOnCurve.hxx>

inline bool occtNearestPointOnCurveRange(const occ::handle<Geom_Curve>& curve,
                                         const gp_Pnt&                  point,
                                         double                         first,
                                         double                         last,
                                         double                         precision,
                                         gp_Pnt*                        outPoint,
                                         double*                        outParameter,
                                         double*                        outDistance)
{
  if (curve.IsNull())
    return false;

  const bool firstFinite = !Precision::IsInfinite(first);
  const bool lastFinite  = !Precision::IsInfinite(last);

  double bestParam = 0.0, bestDistance = RealLast();
  gp_Pnt bestPoint;
  bool   found = false;

  // A candidate parameter counts only if it lies in the range AND the curve can be evaluated
  // there; everything else about it is decided by the distance it produces.
  auto consider = [&](double param) {
    if (firstFinite && param < first)
      return;
    if (lastFinite && param > last)
      return;
    gp_Pnt candidate;
    try
    {
      candidate = curve->Value(param);
    }
    catch (...)
    {
      return;
    }
    double distance = point.Distance(candidate);
    if (distance < bestDistance)
    {
      bestDistance = distance;
      bestParam    = param;
      bestPoint    = candidate;
      found        = true;
    }
  };

  // 1. ShapeAnalysis_Curve's answer, kept when it landed inside the range.
  gp_Pnt analysisPoint;
  double analysisParam = 0.0, analysisDistance = RealLast();
  bool   haveAnalysis = false;
  try
  {
    ShapeAnalysis_Curve analyzer;
    analysisDistance = analyzer.Project(curve, point, precision, analysisPoint, analysisParam);
    haveAnalysis     = true;
    consider(analysisParam);
  }
  catch (...)
  {
    // Leave it to the other two sources.
  }

  // 2. Every extremum inside the range, since the nearest one is not always the first.
  try
  {
    GeomAPI_ProjectPointOnCurve projector(point, curve, first, last);
    for (int i = 1; i <= projector.NbPoints(); i++)
      consider(projector.Parameter(i));
  }
  catch (...)
  {
    // Same.
  }

  // 3. The ends, where they are real parameters rather than OCCT's infinity sentinel.
  if (firstFinite)
    consider(first);
  if (lastFinite)
    consider(last);

  if (!found)
  {
    if (!haveAnalysis)
      return false;
    bestParam    = analysisParam;
    bestDistance = analysisDistance;
    bestPoint    = analysisPoint;
  }

  if (outPoint)
    *outPoint = bestPoint;
  if (outParameter)
    *outParameter = bestParam;
  if (outDistance)
    *outDistance = bestDistance;
  return true;
}

// === #615: the same question in 2D ===
//
// The twin of occtNearestPointOnCurveRange above, for every 2D entry point that promises the
// CLOSEST point on a bounded curve. #539/#580 converted the 3D side and left this one reporting
// Geom2dAPI_ProjectPointOnCurve::LowerDistance directly, so the 2D API was wrong in exactly the two
// ways the 3D API used to be: a half circle of radius 5 queried from (0, -6) reported the FAR side
// at distance 11 where the truth is 7.81, and a segment trimmed to [3, 8] queried at (100, 0)
// reported no projection at all where the truth is its own end, 92 away.
//
// ONE candidate source is missing relative to the 3D helper, and it is missing from OCCT, not from
// here: ShapeAnalysis_Curve has no 2D projection. Its Project overloads take Geom_Curve or
// Adaptor3d_Curve only -- the Geom2d_Curve members of that class (FillBndBox, SelectForwardSeam,
// GetSamplePoints, IsPeriodic) do something else entirely. So the 2D candidate set is the extrema
// plus both ends, which is the "all extrema + the two ends" row #580 measured at 188/189 rather
// than the 189/189 the 3D helper's third source buys. The one case that row misses is Extrema
// failing to converge on a BSpline, where an end then wins by a fraction of a percent; there is no
// 2D-NATIVE second algorithm to break that tie. (A Geom2d_Curve could in principle be lifted into
// the z = 0 plane and run through the 3D ShapeAnalysis_Curve. Not done: #580 measured
// extrema-plus-ends at 188/189, so the lift would buy one case in 189 at the cost of a per-call
// curve conversion.)
//
// Everything else matches the 3D helper deliberately, including the treatment of infinite bounds
// and of periodic bases; see its comment for why each choice is what it is.
//
// Returns false only when there is nothing to answer with: a null curve, or a curve on which every
// candidate failed to evaluate. With no ShapeAnalysis fallback there is no "kept the analytic
// answer" path, so an unbounded 2D curve with no extremum at all -- which no Geom2d type measured
// here actually produces, since a line, parabola and hyperbola each always have a perpendicular
// foot -- would report false rather than a wrong answer.

#include <Geom2dAPI_ProjectPointOnCurve.hxx>

inline bool occtNearestPointOnCurve2dRange(const occ::handle<Geom2d_Curve>& curve,
                                           const gp_Pnt2d&                  point,
                                           double                           first,
                                           double                           last,
                                           gp_Pnt2d*                        outPoint,
                                           double*                          outParameter,
                                           double*                          outDistance)
{
  if (curve.IsNull())
    return false;

  const bool firstFinite = !Precision::IsInfinite(first);
  const bool lastFinite  = !Precision::IsInfinite(last);

  double   bestParam = 0.0, bestDistance = RealLast();
  gp_Pnt2d bestPoint;
  bool     found = false;

  auto consider = [&](double param) {
    if (firstFinite && param < first)
      return;
    if (lastFinite && param > last)
      return;
    gp_Pnt2d candidate;
    try
    {
      candidate = curve->Value(param);
    }
    catch (...)
    {
      return;
    }
    double distance = point.Distance(candidate);
    if (distance < bestDistance)
    {
      bestDistance = distance;
      bestParam    = param;
      bestPoint    = candidate;
      found        = true;
    }
  };

  // 1. Every extremum inside the range, since the nearest one is not always the first.
  try
  {
    Geom2dAPI_ProjectPointOnCurve projector(point, curve, first, last);
    for (int i = 1; i <= projector.NbPoints(); i++)
      consider(projector.Parameter(i));
  }
  catch (...)
  {
    // Leave it to the ends.
  }

  // 2. The ends, where they are real parameters rather than OCCT's infinity sentinel.
  if (firstFinite)
    consider(first);
  if (lastFinite)
    consider(last);

  if (!found)
    return false;

  if (outPoint)
    *outPoint = bestPoint;
  if (outParameter)
    *outParameter = bestParam;
  if (outDistance)
    *outDistance = bestDistance;
  return true;
}

// === #496: the drilling preconditions, and one BRepFeat_MakeCylindricalHole skeleton ===
//
// OCCTSwift drills round holes two ways, and the audit read the older one as a crude
// reimplementation of the newer one, to be folded into it. Measuring both against the pinned kernel
// (Scripts/repro/496-drill-hole-contracts/) says otherwise: they answer different questions, and
// six of thirteen probed requests change answer under a delegation. The two that stay:
//
//   OCCTShapeDrillHole      cuts a FINITE cylinder that starts at `position` and runs `depth` along
//                           `direction` (or a bounding-box-derived length when depth <= 0), with
//                           BRepAlgoAPI_Cut. Works on any shape, overshoots harmlessly, and cannot
//                           say why it failed.
//   BRepFeat_MakeCylindricalHole  is OCCT's local-operation feature drill. Needs a solid, reports a
//                           real BRepFeat_Status, and each of its five modes bounds the hole its
//                           own way, none of which is "start at the origin and run for a length"
//                           except PerformBlind, which then rejects a length that leaves the stock.
//
// So this section does not merge the two algorithms. It gives them the one thing they genuinely
// should share, the preconditions on a drilling request, and collapses the feature family's five
// modes and its status query onto one skeleton, since those really were five copies of one body.

// Both families need a real axis. OCCTShapeDrillHole always checked this; the feature family
// reached gp_Dir, threw Standard_ConstructionError ("input vector has zero norm") and swallowed it
// in its own catch (...). Same answer today, by an accident that any narrowing of that catch would
// have taken away. NaN fails this too, since every NaN comparison is false.
inline bool occtValidDrillDirection(double dirX, double dirY, double dirZ)
{
  double sq = dirX * dirX + dirY * dirY + dirZ * dirZ;
  return sq >= 1e-20; // matches OCCTShapeDrillHole's historical 1e-10 on the magnitude
}

// Both families need a radius OCCT can actually build a cylinder from. Not just positive: the
// pinned xcframework is a Release build, so OCCT's own Raise_if preconditions are compiled out by
// No_Exception (#487) and nothing below the bridge rejects a degenerate one.
//
// Measured on that kernel: a radius of 0, or any radius below Precision::Confusion, e.g. 1e-14,
// makes every BRepFeat_MakeCylindricalHole mode return BRepFeat_NoError and a shape identical to
// the input: same volume, same six faces, no material removed. A drill that reports success and
// removes nothing is the worst of the three possible answers. A negative radius throws, and both
// families already turned that into a failure.
inline bool occtValidDrillRadius(double radius)
{
  return radius > Precision::Confusion();
}

// The five ways BRepFeat_MakeCylindricalHole can bound a hole. Kept in one place because the Swift
// CylindricalHoleExtent enum, the two bridge entry points and this skeleton all have to agree.
enum OCCTCylindricalHoleExtent : int32_t
{
  OCCTCylindricalHoleThroughAll = 0, // Perform(R): an INFINITE cylinder, both
                                     //   ways along the axis; the origin anchors it, and is not
                                     //   a starting point
  OCCTCylindricalHoleUntilEnd = 1,   // PerformUntilEnd(R): bounded by the stock's own
                                     //   entry and exit faces
  OCCTCylindricalHoleThruNext = 2,   // PerformThruNext(R): stops at the next face
  OCCTCylindricalHoleBlind    = 3,   // PerformBlind(R, length): `p0` is the length, measured
                                     //   from the origin; HoleTooLong if it leaves the stock
  OCCTCylindricalHoleRange = 4,      // Perform(R, PFrom, PTo): `p0`/`p1` are parameters on
                                     //   the axis
};

// The status vocabulary shared with Swift's Shape.CylindricalHoleStatus. Values are the wire
// contract; do not renumber.
enum OCCTCylindricalHoleStatus : int32_t
{
  OCCTCylindricalHoleNoError          = 0,
  OCCTCylindricalHoleInvalidPlacement = 1,
  OCCTCylindricalHoleHoleTooLong      = 2,
  OCCTCylindricalHoleUnknown          = 3,
};

inline int32_t occtCylindricalHoleStatusCode(BRepFeat_Status status)
{
  switch (status)
  {
    case BRepFeat_NoError:
      return OCCTCylindricalHoleNoError;
    case BRepFeat_InvalidPlacement:
      return OCCTCylindricalHoleInvalidPlacement;
    case BRepFeat_HoleTooLong:
      return OCCTCylindricalHoleHoleTooLong;
    default:
      return OCCTCylindricalHoleUnknown;
  }
}

// Init, run the requested mode, read Status(), and, only when `outShape` is given and the status
// is clean, Build() and wrap the result. The whole body of what used to be four functions, three
// of which differed by a single Perform* line and the fourth of which was the third with the Build
// deleted.
//
// The status is always returned, which is the point: reporting it was the feature family's one real
// advantage over the boolean drill, and only the ThroughAll mode had an entry point that surfaced
// it. BRepFeat_HoleTooLong is written in exactly two places in the kernel
// (BRepFeat_MakeCylindricalHole.cxx:526 and :667), both inside PerformBlind, so the Swift enum
// carried a case that no public spelling could produce.
//
// A malformed request (no axis direction, a radius OCCT cannot build) is InvalidPlacement rather
// than Unknown: the caller named a placement that cannot define a hole, which is actionable, where
// Unknown means "OCCT raised something we do not recognise".
inline int32_t occtBRepFeatCylindricalHole(OCCTShapeRef  shape,
                                           double        originX,
                                           double        originY,
                                           double        originZ,
                                           double        dirX,
                                           double        dirY,
                                           double        dirZ,
                                           double        radius,
                                           int32_t       extent,
                                           double        p0,
                                           double        p1,
                                           OCCTShapeRef* outShape)
{
  if (outShape)
    *outShape = nullptr;
  if (!shape)
    return OCCTCylindricalHoleInvalidPlacement;
  if (!occtValidDrillDirection(dirX, dirY, dirZ))
    return OCCTCylindricalHoleInvalidPlacement;
  if (!occtValidDrillRadius(radius))
    return OCCTCylindricalHoleInvalidPlacement;

  try
  {
    gp_Ax1                       axis(gp_Pnt(originX, originY, originZ), gp_Dir(dirX, dirY, dirZ));
    BRepFeat_MakeCylindricalHole hole;
    hole.Init(shape->shape, axis);

    switch (extent)
    {
      case OCCTCylindricalHoleUntilEnd:
        hole.PerformUntilEnd(radius);
        break;
      case OCCTCylindricalHoleThruNext:
        hole.PerformThruNext(radius);
        break;
      case OCCTCylindricalHoleBlind:
        hole.PerformBlind(radius, p0);
        break;
      case OCCTCylindricalHoleRange:
        hole.Perform(radius, p0, p1);
        break;
      case OCCTCylindricalHoleThroughAll:
        hole.Perform(radius);
        break;
      default:
        return OCCTCylindricalHoleInvalidPlacement;
    }

    int32_t status = occtCylindricalHoleStatusCode(hole.Status());
    if (!outShape || status != OCCTCylindricalHoleNoError)
      return status;

    hole.Build();
    TopoDS_Shape result = hole.Shape();
    if (result.IsNull())
      return OCCTCylindricalHoleUnknown;

    *outShape = new OCCTShape(result);
    return OCCTCylindricalHoleNoError;
  }
  catch (...)
  {
    return OCCTCylindricalHoleUnknown;
  }
}

// === #994 and #1009: one reader per 12-double matrix layout, and never one for both ===
//
// OCCTBridge_Topology.mm had trsfFromMatrix12 and matrix12FromTrsf, a static pair serving three
// call sites; OCCTBridge_BRepGraph.mm had locationFromMatrix, doing the identical SetValues and
// wrapping the answer in a TopLoc_Location, serving four (#994). The GROUPED reader was a fourth
// copy of the same statement, byte-identical in OCCTBridge_Curve3D.mm, OCCTBridge_Document.mm and
// OCCTBridge_Modeling.mm (#1009). Two files and three files respectively, so both live here rather
// than static in any of them (#943, #957): a static copy in another translation unit is one that
// can never converge on this one.
//
// THE LAYOUT IS IN THE NAME ON PURPOSE, and the two readers must never be merged into one. This
// bridge carries two 12-double conventions and they are not interchangeable, which is what #835
// fixed on the Swift side by giving each its own type. INTERLEAVED is the 3x4 row-major order
// gp_Trsf::SetValues itself takes,
//
//     m[0..3]  = row 1: r00 r01 r02 tx
//     m[4..7]  = row 2: r10 r11 r12 ty
//     m[8..11] = row 3: r20 r21 r22 tz
//
// which is what Swift's TransformMatrix3D holds and what Shape.located/locationMatrix/setLocation
// and every BRepGraph placement pass. GROUPED, Swift's Matrix12Grouped, is the nine rotation values
// followed by the three translations,
//
//     m[0..8]  = r00 r01 r02 r10 r11 r12 r20 r21 r22
//     m[9..11] = tx ty tz
//
// which OCCTShapeTransformed, OCCTCurve3DParametricTransformation and
// OCCTDocumentAddComponentMatrix take.
//
// Reading one layout with the other reader is a silent wrong answer, not a refusal. Both arrays
// below mean "translate by (5, 6, 7)":
//
//     INTERLEAVED array through the INTERLEAVED reader: translation (5, 6, 7)
//     GROUPED array through the GROUPED reader:         translation (5, 6, 7)
//     GROUPED array through the INTERLEAVED reader:     translation (0, 0, 7)  accepted
//
// gp_Trsf::SetValues refuses nothing at all here, which is stronger than "its precondition is
// compiled out": its own header names ONE precondition, a null determinant, not orthonormality,
// and SetValues is Standard_EXPORT, compiled inside OCCT's Release TUs where No_Exception removes
// even that. Measured against the pinned kernel, a reflection (det -1), a singular matrix (det 0),
// an all-zero matrix and a shear are each ACCEPTED, and the reflection then reflects correctly
// (a box's centre of mass moves x = 6 to x = -6, volume unchanged).
// Scripts/repro/1009-matrix12-grouped/ carries both measurements.
//
// Nothing here guards a null `m`: every caller's bridge declaration is `const double* _Nonnull`
// or, in OCCTBRepGraphLinkProductToTopology's one `_Nullable` case, tests the pointer before
// reaching the helper.
#include <TopLoc_Location.hxx>
#include <gp_Trsf.hxx>

/// The transform described by the twelve INTERLEAVED doubles at `m`.
inline gp_Trsf occtTrsfFromMatrix12Interleaved(const double* m)
{
  gp_Trsf t;
  t.SetValues(m[0], m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8], m[9], m[10], m[11]);
  return t;
}

/// The inverse of occtTrsfFromMatrix12Interleaved: writes `t`'s twelve INTERLEAVED doubles to `m`.
inline void occtMatrix12InterleavedFromTrsf(const gp_Trsf& t, double* m)
{
  m[0]  = t.Value(1, 1);
  m[1]  = t.Value(1, 2);
  m[2]  = t.Value(1, 3);
  m[3]  = t.Value(1, 4);
  m[4]  = t.Value(2, 1);
  m[5]  = t.Value(2, 2);
  m[6]  = t.Value(2, 3);
  m[7]  = t.Value(2, 4);
  m[8]  = t.Value(3, 1);
  m[9]  = t.Value(3, 2);
  m[10] = t.Value(3, 3);
  m[11] = t.Value(3, 4);
}

/// Convert a TopLoc_Location to twelve INTERLEAVED doubles (row-major 3x4 matrix).
/// Inverse of occtLocationFromMatrix12Interleaved.
inline void occtMatrix12FromLocation(const TopLoc_Location& loc, double* m)
{
  occtMatrix12InterleavedFromTrsf(loc.Transformation(), m);
}

/// The location described by the twelve INTERLEAVED doubles at `m`. The composite both callers
/// wanted: a gp_Trsf built as above and wrapped, which is what a placement or a shape location is.
inline TopLoc_Location occtLocationFromMatrix12Interleaved(const double* m)
{
  return TopLoc_Location(occtTrsfFromMatrix12Interleaved(m));
}

/// The transform described by the twelve GROUPED doubles at `m`: nine rotation values, then three
/// translations. NOT interchangeable with occtTrsfFromMatrix12Interleaved above, which reads the
/// same twelve doubles as three rows of `r r r t`; see the block comment there.
inline gp_Trsf occtTrsfFromMatrix12Grouped(const double* m)
{
  gp_Trsf t;
  t.SetValues(m[0], m[1], m[2], m[9], m[3], m[4], m[5], m[10], m[6], m[7], m[8], m[11]);
  return t;
}

// === #995: one discriminated gp_Trsf builder for the 3D transform families ===
//
// OCCTBridge_Curve3D.mm and OCCTBridge_Surface.mm each defined this, forward-declared near the top
// of the file and defined next to their own in-place transform dispatcher, with byte-identical
// bodies. Each file's copy served seven call sites: the dispatcher (OCCTCurve3DTransform /
// OCCTSurfaceTransform, which take the type selector straight from Swift) and the six immutable
// translate/rotate/scale/mirror-point/mirror-axis/mirror-plane entry points. Two files, so the
// builder lives here rather than static in either (#943, #957).
//
// The type codes are the bridge's own public contract, documented on OCCTCurve3DTransform in
// OCCTBridge_Curve3D.h and referenced by OCCTSurfaceTransform in OCCTBridge_Surface.h; do not
// renumber them. OCCTBridge_Geom2d.mm's buildTrsf2D is the 2D sibling and shares codes 0-4, but it
// builds gp_Trsf2d from four doubles rather than gp_Trsf from seven and has exactly one file's
// worth of call sites, so it stays static there (#478).
//
// #345: this constructs gp_Dir/gp_Ax1/gp_Ax2 from caller-supplied doubles, and gp_Dir's
// constructor throws Standard_ConstructionError for a zero-length direction. It is safe without
// its own try only because every one of the fourteen call sites already runs inside its function's
// own try/catch, which is what the #345 sweep measured and left it alone for. Keep that true: a
// caller that reaches this from outside a try turns a degenerate axis into a std::terminate.

#include <gp_Ax2.hxx>
#include <gp_Trsf.hxx>
#include <gp_Vec.hxx>

/// Build `trsf` as the transform named by `type`, reading as many of `p1`..`p7` as that type
/// takes. Returns false, leaving `trsf` untouched, for any other `type`.
inline bool occtBuildTrsf3D(gp_Trsf& trsf,
                            int32_t  type,
                            double   p1,
                            double   p2,
                            double   p3,
                            double   p4,
                            double   p5,
                            double   p6,
                            double   p7)
{
  switch (type)
  {
    case 0: // translation (dx, dy, dz)
      trsf.SetTranslation(gp_Vec(p1, p2, p3));
      return true;
    case 1: // rotation (ox, oy, oz, dx, dy, dz, angle)
      trsf.SetRotation(gp_Ax1(gp_Pnt(p1, p2, p3), gp_Dir(p4, p5, p6)), p7);
      return true;
    case 2: // scale (cx, cy, cz, factor)
      trsf.SetScale(gp_Pnt(p1, p2, p3), p4);
      return true;
    case 3: // mirror point (px, py, pz)
      trsf.SetMirror(gp_Pnt(p1, p2, p3));
      return true;
    case 4: // mirror axis (ox, oy, oz, dx, dy, dz)
      trsf.SetMirror(gp_Ax1(gp_Pnt(p1, p2, p3), gp_Dir(p4, p5, p6)));
      return true;
    case 5: // mirror plane (ox, oy, oz, nx, ny, nz)
      trsf.SetMirror(gp_Ax2(gp_Pnt(p1, p2, p3), gp_Dir(p4, p5, p6)));
      return true;
    default:
      return false;
  }
}

// #3746: `spine` with each edge cut at the knots where its Frenet frame jumps, so that BRepFill
// joins the frames as it does between edges; `spine` itself where none jumps. Defined in
// OCCTBridge_AdvancedModeling.mm.
TopoDS_Wire occtSpineSplitAtFrenetJumps(const TopoDS_Wire& spine);

// === Pipe Shell helpers (shared with AdvancedModeling) ===
//
// Apply an orientation mode. Returns false when the mode's own argument is missing;
// a zero-length binormal throws out of gp_Dir and is caught by the caller.
//
// SetMode's own parameter is named IsFrenet, and its header says so: "If IsFrenet is false,
// a corrected Frenet trihedron is used." #598: this used to pass the opposite boolean for
// both cases, so OCCTPipeModeFrenet built a corrected-Frenet sweep and OCCTPipeModeCorrectedFrenet
// built a plain Frenet one, straight through to every public PipeSweepMode caller.
inline bool occtPipeShellSetMode(BRepOffsetAPI_MakePipeShell& pipeShell,
                                 OCCTPipeMode                 mode,
                                 double                       bnX,
                                 double                       bnY,
                                 double                       bnZ,
                                 OCCTWireRef                  auxSpine)
{
  switch (mode)
  {
    case OCCTPipeModeFrenet:
      pipeShell.SetMode(Standard_True);
      return true;
    case OCCTPipeModeCorrectedFrenet:
      pipeShell.SetMode(Standard_False);
      return true;
    case OCCTPipeModeFixedBinormal:
      pipeShell.SetMode(gp_Dir(bnX, bnY, bnZ));
      return true;
    case OCCTPipeModeAuxiliary:
      if (!auxSpine)
        return false;
      pipeShell.SetMode(auxSpine->wire, Standard_False); // curvilinear equivalence = false
      return true;
  }
  return false;
}

// Build the configured shell and, when asked, close it into a solid. Holds the sole copy
// of the build-history workaround that used to be pasted into all six entry points.
//
// #1414: BRepOffsetAPI_MakePipeShell::MakeSolid() never touches Done()/NotDone(), it only
// reads IsDone() once as a precondition (inherited from the Build() above), so re-testing
// IsDone() after calling it was always true regardless of whether MakeSolid() itself closed
// the shell. BRepFill_PipeShell::MakeSolid() (the class it wraps) genuinely returns false
// for a real, reachable input, e.g. an unclosed profile wire, whose swept shell can never be
// capped into a solid, so the stale check silently handed callers the open shell under a
// "solid" label it never earned. Use MakeSolid()'s own return value instead, and refuse
// (nullptr) on a genuine failure rather than return an open shell mislabeled as the solid
// the caller asked for: every other failure in this function already signals nullptr, and
// this project has already made the equivalent call for BRepOffsetAPI_ThruSections::MakeSolid
// (#905): fail visibly rather than silently demote the result.
//
// #3680: IsDone() and MakeSolid() are both true for solids BRepCheck_Analyzer rejects: a cornered
// spine under BRepBuilderAPI_Transformed, which BRepOffsetAPI_MakePipeShell.hxx says "assumes
// building a self-intersected shell", a section wider than the bend it turns, and a spline spine
// that leaves the shell with free edges. OCCT's own caller (DRAW `buildsweep`,
// BRepTest_SweepCommands.cxx) reports only those two flags and leaves validity to `checkshape`, so
// this goes further than OCCT does, because the result is handed to the caller as a solid. A shell
// makes no such claim and is returned unchecked.
inline OCCTShapeRef occtPipeShellFinish(BRepOffsetAPI_MakePipeShell& pipeShell, bool solid)
{
  pipeShell.SetIsBuildHistory(false); // avoid SEGV on closed spine+profile (OCCT bug)
  pipeShell.Build();
  if (!pipeShell.IsDone())
    return nullptr;

  TopoDS_Shape result = pipeShell.Shape();
  if (solid)
  {
    if (!pipeShell.MakeSolid())
      return nullptr;
    result = pipeShell.Shape();
    if (!BRepCheck_Analyzer(result).IsValid())
      return nullptr;
    // #3700: a profile whose plane holds the spine's tangent gives a flat solid that the analyzer
    // passes.
    if (occtSolidEnclosesNothing(result))
      return nullptr;
  }
  return new OCCTShape(result);
}

// === #1077: shared BRepCheck tri-state decoder ===
//
// The three functions OCCTCheckFaceStatus, OCCTCheckEdgeStatus, OCCTCheckVertexStatus
// all implement the identical tri-state pattern:
//   -1 = error (null input, analyzer failed, result null)
//    0 = BRepCheck_NoError (status list empty)
//   >0 = first BRepCheck_Status value from the list
//
// This helper consolidates that logic so the three call sites share one implementation.
//
// Returns: -1 on error, 0 for NoError, >0 for first status enum value.
inline int32_t occtBRepCheckSubShapeStatus(const TopoDS_Shape& shape, const TopoDS_Shape& subShape)
{
  // Since v4.0.0-kernel.8 the analyzer survives both shapes; -1 stays as the contract of the three
  // call sites (the sub-shape status entry points answer "could not determine" for a parent the
  // analyzer cannot vouch for, #2755), not as a safeguard (#3503).
  //
  // #2750: the analyzer faulted on this shape (#2746). -1 is the answer rather than
  // a status, because this entry point reports on ONE named sub-shape and the guard's predicate
  // is a property of the whole shape: it says nothing about whether `subShape` is the offending
  // edge or an unrelated vertex. -1 is this function's existing "could not determine", already
  // returned for a null input and for a null BRepCheck_Result, and it is outside the
  // BRepCheck_Status range, so it cannot be misread as BRepCheck_NoError.
  //
  // #2789: the second shape the analyzer cannot survive, a face with no surface that carries a
  // wire, faults at BRepCheck_Edge.cxx:463 rather than at #2746's line, and reaches this call the
  // same way (Perform() walks the whole shape whichever sub-shape is asked after). Same -1, same
  // reasoning. This is the answer #2755 argues the Bool-returning sibling should have had all
  // along, and it is why that sibling now returns OCCTSubShapeValidity rather than bool.
  if (occtShapeHasPCurveOnlyEdge(shape) || occtShapeHasSurfacelessFace(shape))
    return -1;
  try
  {
    BRepCheck_Analyzer       analyzer(shape, Standard_True);
    Handle(BRepCheck_Result) res = analyzer.Result(subShape);
    if (res.IsNull())
      return -1;
    const BRepCheck_ListOfStatus& st = res->Status();
    if (st.IsEmpty())
      return 0; // BRepCheck_NoError
    return static_cast<int32_t>(st.First());
  }
  catch (...)
  {
    return -1;
  }
}

// === #1190: one guard for "fold this shape into a compound if it isn't null" ===
//
// OCCTDrawingGetEdges (OCCTBridge_HLR.mm) reimplemented `if (!x.IsNull()) { builder.Add(compound,
// x); }` eight times, once per TopoDS_Shape drawing field its three switch cases might contribute.
// All eight blocks were byte-identical apart from which field they read, so a change to the
// guard/add logic applied to fewer than all eight would have no compiler or test signal. This
// helper collapses each to one call; placed here (rather than as a static helper local to
// OCCTBridge_HLR.mm) so any other bridge site with the same idiom can share it too.
//
// #1421: returns whether it actually added anything, so a caller can tell "every contributing
// field was null" (an empty result) from "at least one edge landed in the compound" -- the
// compound handle itself is never null once BRep_Builder::MakeCompound has run (it unconditionally
// allocates a fresh TopoDS_TCompound), so IsNull() on the compound can never signal that.
inline bool occtAddShapeIfPresent(BRep_Builder&       builder,
                                  TopoDS_Shape&       compound,
                                  const TopoDS_Shape& shape)
{
  if (!shape.IsNull())
  {
    builder.Add(compound, shape);
    return true;
  }
  return false;
}

// === #1418: the drawer's real, size-scaled mesh deflection ===
//
// Prs3d_Drawer::DeviationCoefficient() is a dimensionless coefficient (OCCT default 0.001), not a
// usable absolute deflection, whenever the drawer's TypeOfDeflection() is Aspect_TOD_RELATIVE
// (itself OCCT's own default type), and must be scaled by the shape's own size before it means
// anything, per Prs3d_Drawer.hxx's own doc comment ("SizeOfObject * DeviationCoefficient").
// This mirrors OCCT's own reference caller, StdPrs_ToolTriangulatedShape::GetDeflection, computing
// a Bnd_Box and scaling through Prs3d::GetDeflection rather than returning the bare coefficient.
//
// #1399: the size in question is the LONGEST BOUNDING-BOX SIDE, times four, not the diagonal.
// Prs3d::GetDeflection is max(aDiag.maxComp() * coefficient * 4.0, Precision::Confusion()) over
// the box's own extent vector. This comment and three doc sites said "diagonal" until it was
// measured; see Scripts/repro/1399-refman-coverage-unlaned/probe_foundation.mm.
//
// Was duplicated verbatim as a static, non-shared OCCTDrawerGetEffectiveDeflection in all four
// OCCTBridge_Visualization_*.mm split files with none of this scaling, live (called) only from
// _Presentation.mm and dead code in the other three; consolidated here rather than fixed four
// times over, following this file's own occtPipeShellFinish precedent for a cross-split-file
// helper.
inline double occtDrawerGetEffectiveDeflection(const Handle(Prs3d_Drawer)& drawer,
                                               const TopoDS_Shape&         shape)
{
  if (drawer.IsNull())
    return 0.1;
  if (drawer->TypeOfDeflection() != Aspect_TOD_RELATIVE)
    return drawer->MaximalChordialDeviation();

  Bnd_Box box;
  BRepBndLib::Add(shape, box, false);
  return Prs3d::GetDeflection(box,
                              drawer->DeviationCoefficient(),
                              drawer->MaximalChordialDeviation());
}

// === #1644: IFSelect_ReturnStatus, reported instead of discarded ===
//
// Every STEP/IGES read, transfer and write step in the bridge used to end in
// `if (status != IFSelect_RetDone) return false;`, which is one bit of a five-valued answer. These
// two record it into the caller's optional out-parameter instead, so "the path is wrong", "the
// file is malformed" and "the model is empty" stop arriving as the same `nil`.
//
// The static_asserts are the point of doing the conversion here rather than casting at 50 call
// sites: OCCTReturnStatus's ordinals are IFSelect_ReturnStatus's own, and an OCCT repin that
// renumbers or reorders that enum has to fail this compile rather than silently relabel every
// status the bridge reports.
static_assert(static_cast<int>(OCCTReturnStatusVoid) == static_cast<int>(IFSelect_RetVoid),
              "OCCTReturnStatusVoid tracks IFSelect_RetVoid");
static_assert(static_cast<int>(OCCTReturnStatusDone) == static_cast<int>(IFSelect_RetDone),
              "OCCTReturnStatusDone tracks IFSelect_RetDone");
static_assert(static_cast<int>(OCCTReturnStatusError) == static_cast<int>(IFSelect_RetError),
              "OCCTReturnStatusError tracks IFSelect_RetError");
static_assert(static_cast<int>(OCCTReturnStatusFail) == static_cast<int>(IFSelect_RetFail),
              "OCCTReturnStatusFail tracks IFSelect_RetFail");
static_assert(static_cast<int>(OCCTReturnStatusStop) == static_cast<int>(IFSelect_RetStop),
              "OCCTReturnStatusStop tracks IFSelect_RetStop");

//! Writes `theStatus` into `theOut` when the caller asked for it.
inline void occtSetReturnStatus(OCCTReturnStatus* theOut, OCCTReturnStatus theStatus)
{
  if (theOut)
    *theOut = theStatus;
}

//! Records an OCCT data-exchange status and reports whether it was IFSelect_RetDone, so a call
//! site reads `if (!occtRecordReturnStatus(reader.ReadFile(path), outStatus)) return nullptr;`
//! and neither drops the status nor forgets the Done test.
inline bool occtRecordReturnStatus(IFSelect_ReturnStatus theStatus, OCCTReturnStatus* theOut)
{
  occtSetReturnStatus(theOut, static_cast<OCCTReturnStatus>(static_cast<int>(theStatus)));
  return theStatus == IFSelect_RetDone;
}

// === #3529: a STEP file that starts with a UTF-8 byte order mark ===
//
// STEPControl_Reader::ReadFile and STEPCAFControl_Reader::ReadFile open the file through
// OSD_FileSystem::DefaultFileSystem()->OpenIStream and hand the stream to the scanner
// (StepSelect_WorkLibrary.cxx:63, StepFile_Read.cxx:77-89 and :105-108), which expects
// `ISO-10303-21;` first. A UTF-8 mark (EF BB BF) in front of it is a syntax error, and the
// kernel's only word on it is `Incorrect syntax: unexpected QUID, expecting STEP`. A mark in front
// of a text file is ordinary, since some Windows editors add one on save, and a producer that
// writes one would have every file it writes refused (Scripts/repro/3529/).
//
// ReadStream(name, stream) is the same read with the stream given by the caller
// (StepSelect_WorkLibrary.cxx:78), so a file with a mark is opened exactly as ReadFile opens it,
// its first three bytes are read, and the stream goes to ReadStream positioned after them. A file
// that does not start with the mark goes through ReadFile unchanged, so nothing that loaded before
// reads differently now. All fifteen STEP readers in OCCTBridge_IO_StepFormat.mm and
// OCCTBridge_Document_DocumentLifecycle.mm go through this one function, which is what places it
// here and not in either .mm (okf/policies/helper-placement-by-reach.md).
//
// Only the UTF-8 mark is skipped, and only one: OCCT does not read UTF-16 or UTF-32 STEP, and a
// second mark is as much a syntax error as the first was.
template <class Reader>
inline IFSelect_ReturnStatus occtStepReadFile(Reader& reader, const char* path)
{
  {
    const occ::handle<OSD_FileSystem>& fileSystem = OSD_FileSystem::DefaultFileSystem();
    std::shared_ptr<std::istream>      stream =
      fileSystem->OpenIStream(path, std::ios::in | std::ios::binary);
    if (stream && !stream->fail())
    {
      char mark[3] = {0, 0, 0};
      stream->read(mark, 3);
      if (stream->gcount() == 3 && static_cast<unsigned char>(mark[0]) == 0xEF
          && static_cast<unsigned char>(mark[1]) == 0xBB
          && static_cast<unsigned char>(mark[2]) == 0xBF)
      {
        return reader.ReadStream(path, *stream);
      }
    }
  }
  return reader.ReadFile(path);
}

// MARK: - Helpers hoisted out of the .mm splits, because more than one file reaches them (#1628)
//
// Six helpers the `.mm` splits under #396 copied into every file of a domain, each of which is
// called from MORE THAN ONE of those files. Reach is what decides placement, not style, so they
// belong here as `inline` rather than `static` in whichever file happened to be open:
// okf/policies/helper-placement-by-reach.md, whose "Why" is #943 and #957, two guards lost in
// exactly this way. Every copy was byte-identical when this moved, verified by
// Scripts/repro/1628-dead-file-statics/, so nothing here changes behaviour at any site.

//! Adds every shape in `shapes` to `quilt` and returns its shells, or a null shape as soon as one
//! input handle is absent, so the caller cannot read shells built from a partial set.
//!
//! #1628: it was `static` in twelve `OCCTBridge_Modeling_*.mm` files, reachable in two of them
//! (`_Boolean.mm` and `_SolidPrimitives.mm`) and dead in the other ten. Two files holding the logic
//! reachably is what decides the placement, per okf/policies/helper-placement-by-reach.md: a
//! file-static cannot converge, and `occtShapePeriodicImpl` and `fillCommonPart` are what that
//! costs when one live copy is later fixed.
inline TopoDS_Shape occtQuiltShells(BRepTools_Quilt&    quilt,
                                    const OCCTShapeRef* shapes,
                                    int32_t             count)
{
  for (int32_t i = 0; i < count; i++)
  {
    if (!shapes[i])
      return TopoDS_Shape();
    quilt.Add(shapes[i]->shape);
  }
  return quilt.Shells();
}

//! Maps one `BRepCheck_Status` to its `OCCTCheckStatus`. `default:` answers `OCCTCheckCheckFail`,
//! which is what an unrecognised kernel status means to a caller: the check did not conclude.
//!
//! #1628: it was `static` in seven `OCCTBridge_Healing_*.mm` files, reachable in
//! `_Analysis.mm` and `_Fix.mm`. A 37-case switch mapping two enums to each other is the shape
//! where a copy silently loses a case, and seven copies is seven places for that to happen.
inline OCCTCheckStatus mapBRepCheckStatus(BRepCheck_Status status)
{
  switch (status)
  {
    case BRepCheck_NoError:
      return OCCTCheckNoError;
    case BRepCheck_InvalidPointOnCurve:
      return OCCTCheckInvalidPointOnCurve;
    case BRepCheck_InvalidPointOnCurveOnSurface:
      return OCCTCheckInvalidPointOnCurveOnSurface;
    case BRepCheck_InvalidPointOnSurface:
      return OCCTCheckInvalidPointOnSurface;
    case BRepCheck_No3DCurve:
      return OCCTCheckNo3DCurve;
    case BRepCheck_Multiple3DCurve:
      return OCCTCheckMultiple3DCurve;
    case BRepCheck_Invalid3DCurve:
      return OCCTCheckInvalid3DCurve;
    case BRepCheck_NoCurveOnSurface:
      return OCCTCheckNoCurveOnSurface;
    case BRepCheck_InvalidCurveOnSurface:
      return OCCTCheckInvalidCurveOnSurface;
    case BRepCheck_InvalidCurveOnClosedSurface:
      return OCCTCheckInvalidCurveOnClosedSurface;
    case BRepCheck_InvalidSameRangeFlag:
      return OCCTCheckInvalidSameRangeFlag;
    case BRepCheck_InvalidSameParameterFlag:
      return OCCTCheckInvalidSameParameterFlag;
    case BRepCheck_InvalidDegeneratedFlag:
      return OCCTCheckInvalidDegeneratedFlag;
    case BRepCheck_FreeEdge:
      return OCCTCheckFreeEdge;
    case BRepCheck_InvalidMultiConnexity:
      return OCCTCheckInvalidMultiConnexity;
    case BRepCheck_InvalidRange:
      return OCCTCheckInvalidRange;
    case BRepCheck_EmptyWire:
      return OCCTCheckEmptyWire;
    case BRepCheck_RedundantEdge:
      return OCCTCheckRedundantEdge;
    case BRepCheck_SelfIntersectingWire:
      return OCCTCheckSelfIntersectingWire;
    case BRepCheck_NoSurface:
      return OCCTCheckNoSurface;
    case BRepCheck_InvalidWire:
      return OCCTCheckInvalidWire;
    case BRepCheck_RedundantWire:
      return OCCTCheckRedundantWire;
    case BRepCheck_IntersectingWires:
      return OCCTCheckIntersectingWires;
    case BRepCheck_InvalidImbricationOfWires:
      return OCCTCheckInvalidImbricationOfWires;
    case BRepCheck_EmptyShell:
      return OCCTCheckEmptyShell;
    case BRepCheck_RedundantFace:
      return OCCTCheckRedundantFace;
    case BRepCheck_InvalidImbricationOfShells:
      return OCCTCheckInvalidImbricationOfShells;
    case BRepCheck_UnorientableShape:
      return OCCTCheckUnorientableShape;
    case BRepCheck_NotClosed:
      return OCCTCheckNotClosed;
    case BRepCheck_NotConnected:
      return OCCTCheckNotConnected;
    case BRepCheck_SubshapeNotInShape:
      return OCCTCheckSubshapeNotInShape;
    case BRepCheck_BadOrientation:
      return OCCTCheckBadOrientation;
    case BRepCheck_BadOrientationOfSubshape:
      return OCCTCheckBadOrientationOfSubshape;
    case BRepCheck_InvalidPolygonOnTriangulation:
      return OCCTCheckInvalidPolygonOnTriangulation;
    case BRepCheck_InvalidToleranceValue:
      return OCCTCheckInvalidToleranceValue;
    case BRepCheck_EnclosedRegion:
      return OCCTCheckEnclosedRegion;
    case BRepCheck_CheckFail:
      return OCCTCheckCheckFail;
    default:
      return OCCTCheckCheckFail;
  }
}

//! The document label a caller's tag names: tag 0 is the root, any other tag is that child of the
//! root, created on demand.
//!
//! #1628: it was `static` in six `OCCTBridge_Document_*.mm` files, reachable in `_Attributes.mm`
//! and `_DocumentLifecycle.mm`. `Standard_True` is the create-if-absent argument, and it is the
//! kind of flag a second copy gets wrong.
inline TDF_Label getLabelForTag(OCCTDocumentRef document, int tag)
{
  if (tag == 0)
    return document->doc->Main();
  return document->doc->Main().FindChild(tag, Standard_True);
}

//! Whether a caller's `lower`/`upper` is a range a `TDataStd_*Array` attribute can be built on
//! and then saved. Call it before every `TDataStd_*Array::Set`, and answer the refusal the
//! function already gives a bad input.
//!
//! Every `Init` in that family opens with
//! `Standard_RangeError_Raise_if(upper < lower, "TDataStd_<T>Array::Init")`, which is out-of-line
//! and therefore absent from the Release kernel we link, per
//! `okf/policies/occt-validation-is-compiled-out.md`. The range reaches `NCollection_HArray1`
//! unchecked, where `mySize` is `upper - lower + 1` evaluated in `int` and stored in a `size_t`.
//!
//! Measured against the pinned kernel in `Scripts/repro/2866/`, one process per case. With
//! `lower` 10 and `upper` 1, `TDataStd_ByteArray`, `TDataStd_ExtStringArray` and
//! `TDataStd_ReferenceArray` each ask the allocator for 18446744073709551608 elements and
//! SIGSEGV inside `Set`, uncatchably. `TDataStd_BooleanArray` alone survives, because its `Init`
//! allocates `HArray1(0, Length() >> 3)` and a negative `Length()` shifts to -1, i.e. a zero-size
//! array; it stores the caller's bounds anyway, so it builds an attribute whose `Upper()` is
//! below its `Lower()` and whose `Length()` is negative.
//!
//! The bound is `upper < lower`, not `upper < lower - 1`. Admitting the exactly-empty spelling
//! would stop the fault, since `NCollection_Array1` early-returns on a zero `mySize`, but it is
//! not a value OCAF can persist: an attribute built that way saves to BinOcaf or XmlOcaf and
//! reloads as "failure reading attribute", measured for all four in both formats. The drivers
//! spell the refusal themselves wherever they spell it at all, as a live `if` rather than a
//! compiled-out macro (`BinMDataStd_ByteArrayDriver.cxx:55` and `:106`, on the retrieve and the
//! store side; `XmlMDataStd_ByteArrayDriver.cxx:85`, "The last index is greater than the first
//! index"), which is OCCT's own callers answering the question its headers leave open, per
//! `okf/policies/follow-occt-callers.md`. A collection that may legitimately be empty belongs in
//! the `TDataStd_*List` attributes, which carry no range.
//!
//! #2866. #2855 wrote the same test inline in `OCCTDocumentInitIntegerArray` and
//! `OCCTDocumentInitRealArray`; those two predate this helper and are left as they are, so that
//! this change is the four setters it is about.
inline bool occtArrayRangeIsStorable(int lower, int upper)
{
  return upper >= lower;
}

//! Sets both tolerance values on a dimension object and reports whether the kernel kept them, by
//! reading them back rather than trusting the setters' own return.
//!
//! #1628: it was `static` in six `OCCTBridge_Document_*.mm` files, reachable in `_GDT.mm` and
//! `_DocumentLifecycle.mm`. The read-back is exactly the sort of check #957's six diverged copies
//! had lost.
inline bool occtDimensionApplyTolerance(const Handle(XCAFDimTolObjects_DimensionObject)& dimObj,
                                        double                                           lowerTol,
                                        double                                           upperTol)
{
  const bool lowerOk = dimObj->SetLowerTolValue(lowerTol);
  const bool upperOk = dimObj->SetUpperTolValue(upperTol);
  return lowerOk && upperOk && dimObj->GetLowerTolValue() == lowerTol
         && dimObj->GetUpperTolValue() == upperTol;
}

//! The nearest point on a whole 3D curve, over the curve's own parameter range, via
//! `occtNearestPointOnCurveRange` above.
//!
//! #1628: it was `static` in six `OCCTBridge_Curve3D_*.mm` files, reachable in `_Curves.mm` and
//! `_Conversion.mm`. Note the handle guard it opens with, which is the one
//! okf/policies/null-handle-guards.md requires and the one a copy loses: the dead copies of
//! `occtShapePeriodicImpl` retired under #1628 had lost precisely that.
inline bool occtNearestProjectionOnCurve3d(OCCTCurve3DRef curve,
                                           const gp_Pnt&  point,
                                           gp_Pnt*        outNearest,
                                           double*        outParameter,
                                           double*        outDistance)
{
  if (!curve || curve->curve.IsNull())
    return false;
  try
  {
    return occtNearestPointOnCurveRange(curve->curve,
                                        point,
                                        curve->curve->FirstParameter(),
                                        curve->curve->LastParameter(),
                                        Precision::Confusion(),
                                        outNearest,
                                        outParameter,
                                        outDistance);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

//! Writes `false` into a caller's cancellation flag when it asked for one.
//!
//! #1628: it was `static inline` in seven `OCCTBridge_IO_*.mm` files, reachable in three
//! (`_IgesFormat.mm`, `_MeshFormats.mm`, `_StepFormat.mm`). Its sibling `setCancelOut` CANNOT move
//! here yet and deliberately stays put: it names `BridgeProgressIndicator`, a file-local
//! `Message_ProgressIndicator` subclass the same splits duplicated into every IO file, so hoisting
//! the helper means hoisting an ODR-sensitive class first. That is a separate decision, recorded
//! rather than taken here.
inline void clearCancelOut(bool* outCancelled)
{
  if (outCancelled)
    *outCancelled = false;
}

#endif /* OCCTBridge_Internal_h */
