// shift1824: the geometry of BRepFilletAPI_MakeFilletTest.CollapsedFreeBoundarySectionSharesEndpoint,
// run over every shift of #1824's widened test and print one line per shift: done, valid, area.
// usage: shift1824 [lo hi step]   (defaults: -0.0015 0.0015 5e-5, plus the three collapsed extras and IR's original three)
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepBuilderAPI_Sewing.hxx>
#include <BRepCheck.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepCheck_Result.hxx>
#include <TopExp_Explorer.hxx>
#include <iostream>
#include <ChFi3d_FilBuilder.hxx>
#include <ChFiDS_Stripe.hxx>
#include <ChFiDS_Spine.hxx>
#include <BRep_Tool.hxx>
#include <TopoDS_Vertex.hxx>
#include <ChFiDS_SurfData.hxx>
#include <TopOpeBRepDS_HDataStructure.hxx>
#include <TopOpeBRepBuild_HBuilder.hxx>
#include <TopOpeBRepDS_DataStructure.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <GProp_GProps.hxx>
#include <NCollection_IndexedDataMap.hxx>
#include <NCollection_List.hxx>
#include <NCollection_Map.hxx>
#include <TopExp.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Shape.hxx>
#include <gp_Circ.hxx>
#include <gp_Vec.hxx>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>


static void diag(const TopoDS_Shape& theShape)
{
  BRepCheck_Analyzer anAna(theShape);
  const TopAbs_ShapeEnum aTypes[] = {TopAbs_VERTEX, TopAbs_EDGE, TopAbs_WIRE, TopAbs_FACE, TopAbs_SHELL, TopAbs_SOLID};
  const char* aNames[] = {"VERTEX", "EDGE", "WIRE", "FACE", "SHELL", "SOLID"};
  for (int t = 0; t < 6; ++t)
  {
    int anIdx = 0;
    NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> aSeen;
    for (TopExp_Explorer ex(theShape, aTypes[t]); ex.More(); ex.Next())
    {
      if (!aSeen.Add(ex.Current())) continue;
      ++anIdx;
      const occ::handle<BRepCheck_Result>& aRes = anAna.Result(ex.Current());
      if (aRes.IsNull()) continue;
      for (const BRepCheck_Status& st : aRes->Status())
      {
        if (st == BRepCheck_NoError) continue;
        std::printf("  %s #%d: ", aNames[t], anIdx);
        BRepCheck::Print(st, std::cout);
        std::cout.flush();
        std::printf("\n");
      }
    }
  }
}

static bool gVerbose = false;
static void run(double aShift)
{
  const TopoDS_Edge anArc =
    BRepBuilderAPI_MakeEdge(gp_Circ(gp_Ax2(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), 500), 0, M_PI);
  const TopoDS_Edge aChord =
    BRepBuilderAPI_MakeEdge(TopExp::LastVertex(anArc), TopExp::FirstVertex(anArc));
  const TopoDS_Wire     aWire = BRepBuilderAPI_MakeWire(anArc, aChord);
  const TopoDS_Face     aBase = BRepBuilderAPI_MakeFace(aWire);
  BRepPrimAPI_MakePrism anUpper(aBase, gp_Vec(aShift, 100, 200));
  BRepPrimAPI_MakePrism aLower(aBase, gp_Vec(0, 0, -300));
  BRepBuilderAPI_Sewing aSewing;
  aSewing.Add(anUpper.Generated(anArc).First());
  aSewing.Add(aLower.Generated(anArc).First());
  aSewing.Perform();
  const TopoDS_Shape aShell = aSewing.SewedShape();
  const bool         aShellValid = BRepCheck_Analyzer(aShell).IsValid();
  NCollection_IndexedDataMap<TopoDS_Shape, NCollection_List<TopoDS_Shape>, TopTools_ShapeMapHasher>
    anEdgeFaces;
  TopExp::MapShapesAndAncestors(aShell, TopAbs_EDGE, TopAbs_FACE, anEdgeFaces);
  TopoDS_Edge aSharedEdge;
  for (int i = 1; i <= anEdgeFaces.Extent(); ++i)
  {
    if (anEdgeFaces(i).Size() == 2)
    {
      aSharedEdge = TopoDS::Edge(anEdgeFaces.FindKey(i));
      break;
    }
  }
  ChFi3d_FilBuilder aFillet(aShell, ChFi3d_Rational);
  aFillet.SetParams(0.01, 1.e-4, 1.e-5, 1.e-4, 1.e-5, 1.e-3);
  aFillet.Add(75, aSharedEdge);
  bool aThrew = false;
  try { aFillet.Compute(); } catch (...) { aThrew = true; }
  const bool aDone  = !aThrew && aFillet.IsDone();
  bool       aValid = false;
  double     anArea = 0;
  int nSD = -1, nSurf = -1, nF = 0, nE = 0, nV = 0;
  nSurf = aFillet.Builder()->DataStructure()->NbSurfaces();
  if (aDone)
  {
    aValid = BRepCheck_Analyzer(aFillet.Shape()).IsValid();
    GProp_GProps aProps;
    BRepGProp::SurfaceProperties(aFillet.Shape(), aProps);
    anArea = aProps.Mass();
    NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> mf, me, mv;
    for (TopExp_Explorer x(aFillet.Shape(), TopAbs_FACE); x.More(); x.Next()) mf.Add(x.Current());
    for (TopExp_Explorer x(aFillet.Shape(), TopAbs_EDGE); x.More(); x.Next()) me.Add(x.Current());
    for (TopExp_Explorer x(aFillet.Shape(), TopAbs_VERTEX); x.More(); x.Next()) mv.Add(x.Current());
    nF = mf.Extent(); nE = me.Extent(); nV = mv.Extent();
  }
  if (aDone && getenv("VERTS")) {
    NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> mv2; std::vector<TopoDS_Vertex> vs;
    for (TopExp_Explorer x(aFillet.Shape(), TopAbs_VERTEX); x.More(); x.Next()) if (mv2.Add(x.Current())) vs.push_back(TopoDS::Vertex(x.Current()));
    for (size_t i = 0; i < vs.size(); ++i) { gp_Pnt p = BRep_Tool::Pnt(vs[i]); std::printf("  V%zu (%.6f %.6f %.6f) tol=%.3g\n", i, p.X(), p.Y(), p.Z(), BRep_Tool::Tolerance(vs[i])); }
    double dmin = 1e300; size_t ia = 0, ib = 0;
    for (size_t i = 0; i < vs.size(); ++i) for (size_t j = i + 1; j < vs.size(); ++j) { double d = BRep_Tool::Pnt(vs[i]).Distance(BRep_Tool::Pnt(vs[j])); if (d < dmin) { dmin = d; ia = i; ib = j; } }
    std::printf("  closest vertex pair: V%zu V%zu distance=%.6g\n", ia, ib, dmin);
  }
  std::printf("shift=%+.5f surfdata=%d dsSurfaces=%d faces=%d edges=%d verts=%d ", aShift, nSD, nSurf, nF, nE, nV);
  if (aDone && !aValid && gVerbose) { std::printf("shift=%+.5f invalid, details:\n", aShift); diag(aFillet.Shape()); }
  std::printf("shift=%+.5f shellvalid=%d done=%d valid=%d area=%.1f%s\n", aShift, (int)aShellValid,
              (int)aDone, (int)aValid, anArea, aThrew ? " THREW" : "");
  std::fflush(stdout);
}

int main(int argc, char** argv)
{
  if (getenv("VERBOSE")) gVerbose = true;
  std::vector<double> aShifts;
  if (argc == 3 && std::string(argv[1]) == "idx")
  {
    // the test's own arithmetic: aStep * 5.e-5, for one aStep, in a fresh process
    aShifts.push_back(atoi(argv[2]) * 5.e-5);
  }
  else if (argc == 5 && std::string(argv[1]) == "fine")
  {
    // aStep from lo to hi in units of the given step: shift = i * step
    for (int i = atoi(argv[2]); i <= atoi(argv[3]); ++i)
      aShifts.push_back(i * atof(argv[4]));
  }
  else if (argc >= 3 && std::string(argv[1]) == "vals")
  {
    for (int i = 2; i < argc; ++i)
      aShifts.push_back(atof(argv[i]));
  }
  else if (argc == 4 && std::string(argv[1]) == "range")
  {
    // aStep from lo to hi, same arithmetic as the test, no earlier shifts run
    for (int i = atoi(argv[2]); i <= atoi(argv[3]); ++i)
      aShifts.push_back(i * 5.e-5);
  }
  else
  {
    for (int i = -30; i <= 30; ++i)
      aShifts.push_back(i * 5.e-5);
    for (double s : {-0.00246, -0.00227, -0.00336})
      aShifts.push_back(s);
  }
  for (double s : aShifts)
    run(s);
  return 0;
}
