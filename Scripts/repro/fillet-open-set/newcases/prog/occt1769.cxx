// occt1769: OCCT#1769, MakeFillet reports IsDone() but returns an invalid shape for small tilts of a sewn half-cylinder.
// The reporter's fillet() function is reproduced as written (two prisms of a half-disc of radius 500, sewn, radius-75 fillet on
// the shared edge, SetParams(0.01,1e-4,1e-5,1e-4,1e-5,1e-3), no SetContinuity); only the printing is extended, and the shape
// is checked once more with the face count.
//
// build (IR = <scratchpad>/fillets/matrix/snap/ir):
//   clang++ -std=c++17 -O1 -I$IR/inc occt1769.cxx -o occt1769 -L$IR/lib -Wl,-rpath,$IR/lib \
//     -lTKernel -lTKMath -lTKG2d -lTKG3d -lTKGeomBase -lTKBRep -lTKGeomAlgo -lTKTopAlgo -lTKPrim -lTKBO -lTKBool -lTKShHealing -lTKFillet
// usage: occt1769 SHIFT         one process, one aShift, one RESULT line (what a case runs)
//        occt1769 brep FILE IDX [draw]   replay a dumped shell (see OCCT1769_WRITEDIR), optionally with DRAW's SetContinuity
//        occt1769 scan          the reporter's main(): aShift = -0.0005 + i*0.00005 for i in -20..20, one line each
// env OCCT1769_WRITEDIR=<dir>: also dump the sewn shell of each aShift as shell_<aShift>.brep and print the shared edge's DRAW index.
// A line is: RESULT shift=<aShift> done=<IsDone> valid=<BRepCheck_Analyzer> area=<SurfaceProperties mass> faces=<n>
#include <BRepAdaptor_Curve.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepBuilderAPI_Sewing.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRepTools.hxx>
#include <GProp_GProps.hxx>
#include <NCollection_IndexedDataMap.hxx>
#include <NCollection_List.hxx>
#include <NCollection_Map.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <TopoDS.hxx>
#include <gp_Circ.hxx>

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#include <BRep_Builder.hxx>

static void fillet(double aShift)
{
  const TopoDS_Edge anArc =
    BRepBuilderAPI_MakeEdge(gp_Circ(gp_Ax2(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), 500), 0, M_PI);
  const TopoDS_Edge aChord =
    BRepBuilderAPI_MakeEdge(TopExp::LastVertex(anArc), TopExp::FirstVertex(anArc));
  const TopoDS_Face aBase = BRepBuilderAPI_MakeFace(BRepBuilderAPI_MakeWire(anArc, aChord));
  BRepPrimAPI_MakePrism anUpper(aBase, gp_Vec(aShift, 100, 200));
  BRepPrimAPI_MakePrism aLower(aBase, gp_Vec(0, 0, -300));
  BRepBuilderAPI_Sewing aSewing;
  aSewing.Add(anUpper.Generated(anArc).First());
  aSewing.Add(aLower.Generated(anArc).First());
  aSewing.Perform();
  const TopoDS_Shape aShell = aSewing.SewedShape();
  // the edge shared by the two faces
  NCollection_IndexedDataMap<TopoDS_Shape, NCollection_List<TopoDS_Shape>, TopTools_ShapeMapHasher>
    anEdgeFaces;
  TopExp::MapShapesAndAncestors(aShell, TopAbs_EDGE, TopAbs_FACE, anEdgeFaces);
  TopoDS_Edge aSharedEdge;
  for (int i = 1; i <= anEdgeFaces.Extent() && aSharedEdge.IsNull(); ++i)
    if (anEdgeFaces(i).Size() == 2)
      aSharedEdge = TopoDS::Edge(anEdgeFaces.FindKey(i));
  if (aSharedEdge.IsNull())
  {
    printf("RESULT shift=%+.6f setup_failed no_shared_edge\n", aShift);
    return;
  }
  if (const char* aDir = getenv("OCCT1769_WRITEDIR")) // optional: dump the sewn shell so dprobe can replay it
  {
    char aPath[1024];
    snprintf(aPath, sizeof(aPath), "%s/shell_%+.6f.brep", aDir, aShift);
    BRepTools::Write(aShell, aPath);
    NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> aSeen;
    int                                                    aK = 0, aIdx = 0;
    aSeen.Add(aShell);
    for (TopExp_Explorer ex(aShell, TopAbs_EDGE); ex.More(); ex.Next())
      if (aSeen.Add(ex.Current()))
      {
        ++aK;
        if (ex.Current().IsSame(aSharedEdge)) aIdx = aK;
      }
    printf("WROTE %s shared_edge_draw_index=%d edges=%d\n", aPath, aIdx, aK);
  }
  BRepFilletAPI_MakeFillet aFillet(aShell);
  aFillet.SetParams(0.01, 1.e-4, 1.e-5, 1.e-4, 1.e-5, 1.e-3);
  aFillet.Add(75, aSharedEdge);
  aFillet.Build();
  if (!aFillet.IsDone())
  {
    printf("RESULT shift=%+.6f done=0 faultyContours=%d faultyVertices=%d\n", aShift, aFillet.NbFaultyContours(),
           aFillet.NbFaultyVertices());
    return;
  }
  GProp_GProps aProps;
  BRepGProp::SurfaceProperties(aFillet.Shape(), aProps);
  int aFaces = 0;
  for (TopExp_Explorer ex(aFillet.Shape(), TopAbs_FACE); ex.More(); ex.Next()) ++aFaces;
  std::printf("RESULT shift=%+.6f done=1 valid=%d area=%.3f faces=%d\n", aShift,
              BRepCheck_Analyzer(aFillet.Shape()).IsValid() ? 1 : 0, aProps.Mass(), aFaces);
}

// Replays a sewn shell written by OCCT1769_WRITEDIR the way the reporter's fillet() finishes: SetParams, Add(75, edge), Build; with
// "draw" it also does SetContinuity(C1, 1e-2) as DRAW's blend (and so dprobe) does. This separates the .brep round trip from the setup.
static void replay(const char* aFile, int anEdgeIdx, bool aDraw)
{
  TopoDS_Shape aShell;
  BRep_Builder aBB;
  if (!BRepTools::Read(aShell, aFile, aBB)) { printf("RESULT file=%s readfail\n", aFile); return; }
  NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> aSeen;
  std::vector<TopoDS_Shape>                              aE;
  aSeen.Add(aShell);
  for (TopExp_Explorer ex(aShell, TopAbs_EDGE); ex.More(); ex.Next())
    if (aSeen.Add(ex.Current())) aE.push_back(ex.Current());
  BRepFilletAPI_MakeFillet aFillet(aShell);
  aFillet.SetParams(0.01, 1.e-4, 1.e-5, 1.e-4, 1.e-5, 1.e-3);
  if (aDraw) aFillet.SetContinuity(GeomAbs_C1, 1e-2);
  aFillet.Add(75, TopoDS::Edge(aE[anEdgeIdx - 1]));
  aFillet.Build();
  if (!aFillet.IsDone()) { printf("RESULT file=%s draw=%d done=0\n", aFile, (int)aDraw); return; }
  GProp_GProps aProps;
  BRepGProp::SurfaceProperties(aFillet.Shape(), aProps);
  printf("RESULT file=%s draw=%d done=1 valid=%d area=%.3f\n", aFile, (int)aDraw, BRepCheck_Analyzer(aFillet.Shape()).IsValid() ? 1 : 0,
         aProps.Mass());
}

int main(int argc, char** argv)
{
  if (argc < 2) return 2;
  try
  {
    if (!strcmp(argv[1], "brep") && argc >= 4) // occt1769 brep shell.brep EDGEINDEX [draw]
    {
      replay(argv[2], atoi(argv[3]), argc > 4 && !strcmp(argv[4], "draw"));
      return 0;
    }
    if (!strcmp(argv[1], "scan"))
    {
      for (int i = -20; i <= 20; ++i)
      {
        fillet(-0.0005 + i * 0.00005);
        fflush(stdout);
      }
    }
    else
      fillet(atof(argv[1]));
  }
  catch (Standard_Failure const& e) { printf("RESULT shift=%s EXC=%s\n", argv[1], e.GetMessageString()); }
  return 0;
}
