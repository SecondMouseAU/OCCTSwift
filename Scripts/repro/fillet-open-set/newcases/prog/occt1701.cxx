// occt1701: OCCT#1701, MakeFillet on the concave end edge of a lip whose root fillet has the same radius: vertex tolerance 4.83.
// compile: I=<scratchpad>/fillets/matrix/snap/ir; c++ -std=c++17 -O1 -I$I/inc occt1701.cxx -L$I/lib -Wl,-rpath,$I/lib -lTKFillet -lTKPrim -lTKBO -lTKBool -lTKTopAlgo -lTKShHealing -lTKGeomAlgo -lTKBRep -lTKG3d -lTKG2d -lTKGeomBase -lTKMath -lTKernel -o occt1701
// usage:
//   occt1701 brep FILE MODE RADIUS [EDGE]   read the reporter's prefillet.brep, fillet DRAW edge EDGE (default 6) with RADIUS
//   occt1701 build LEAN MODE RADIUS         build the plate+lip from primitives as the reporter's build(lean_deg) does
//                                           (LEAN=1 is the reporter's solid, LEAN=0 is the vertical-lip control)
// MODE plain = BRepFilletAPI_MakeFillet(shape) with no further setup (the reporter's Python); draw = DRAW `blend` setup
//   (ChFi3d_Rational, SetParams(1e-2,1e-4,1e-5,1e-4,1e-5,1e-3), SetContinuity(C1,1e-2)).
// The reporter's measurements, all of them: IsDone, BRepCheck_Analyzer, BOPAlgo_ArgumentAnalyzer CurveOnSurfaceMode,
// the maximum vertex tolerance, the volume removed by cutting the box (0,0,1)-(10,10,2) (expect 100), BRepCheck of the cut.
#include <BOPAlgo_ArgumentAnalyzer.hxx>
#include <BOPAlgo_CheckResult.hxx>
#include <BRepAdaptor_Curve.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRepTools.hxx>
#include <BRep_Builder.hxx>
#include <BRep_Tool.hxx>
#include <GProp_GProps.hxx>
#include <NCollection_Map.hxx>
#include <ShapeUpgrade_UnifySameDomain.hxx>
#include <Standard_Failure.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <TopoDS.hxx>
#include <gp_Pnt.hxx>
#include <gp_Vec.hxx>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>

static const double T = 2.5, L = 4.0, R_ROOT = 1.3;

static std::vector<TopoDS_Shape> explodeEdges(const TopoDS_Shape& s)
{
  NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> seen;
  std::vector<TopoDS_Shape> out;
  seen.Add(s);
  for (TopExp_Explorer ex(s, TopAbs_EDGE); ex.More(); ex.Next())
    if (seen.Add(ex.Current())) out.push_back(ex.Current());
  return out;
}

static double volume(const TopoDS_Shape& s)
{
  GProp_GProps g;
  BRepGProp::VolumeProperties(s, g);
  return g.Mass();
}

static double maxVertexTol(const TopoDS_Shape& s)
{
  double m = 0;
  for (TopExp_Explorer ex(s, TopAbs_VERTEX); ex.More(); ex.Next()) m = std::max(m, BRep_Tool::Tolerance(TopoDS::Vertex(ex.Current())));
  return m;
}

static int curveOnSurfaceFaulty(const TopoDS_Shape& s)
{
  BOPAlgo_ArgumentAnalyzer a;
  a.SetShape1(s);
  a.CurveOnSurfaceMode() = true;
  a.Perform();
  return a.HasFaulty() ? 1 : 0;
}

static TopoDS_Shape doFillet(const TopoDS_Shape& s, const std::vector<TopoDS_Shape>& edges, double r, bool draw, std::string& note)
{
  try
  {
    BRepFilletAPI_MakeFillet mk(s, ChFi3d_Rational);
    if (draw) { mk.SetParams(1e-2, 1e-4, 1e-5, 1e-4, 1e-5, 1e-3); mk.SetContinuity(GeomAbs_C1, 1e-2); }
    for (auto& e : edges) mk.Add(r, TopoDS::Edge(e));
    mk.Build();
    if (mk.IsDone()) return mk.Shape();
    note = "faultyContours=" + std::to_string(mk.NbFaultyContours()) + " faultyVertices=" + std::to_string(mk.NbFaultyVertices());
  }
  catch (Standard_Failure const& e) { note = std::string("EXC ") + e.what(); }
  catch (...) { note = "EXC"; }
  return TopoDS_Shape();
}

// edges whose both end points satisfy f
template <class F> static std::vector<TopoDS_Shape> edgesWhere(const TopoDS_Shape& s, F f)
{
  std::vector<TopoDS_Shape> out;
  for (auto& e : explodeEdges(s))
  {
    BRepAdaptor_Curve c(TopoDS::Edge(e));
    if (f(c.Value(c.FirstParameter())) && f(c.Value(c.LastParameter()))) out.push_back(e);
  }
  return out;
}

int main(int argc, char** argv)
{
  if (argc < 5) return 2;
  std::string kind = argv[1], mode = argv[3];
  double radius = atof(argv[4]);
  bool draw = mode == "draw";
  TopoDS_Shape in;
  TopoDS_Shape edge;
  if (kind == "brep")
  {
    BRep_Builder bb;
    if (!BRepTools::Read(in, argv[2], bb)) { printf("RESULT readfail\n"); return 3; }
    int idx = argc > 5 ? atoi(argv[5]) : 6;
    auto E = explodeEdges(in);
    if (idx < 1 || idx > (int)E.size()) { printf("RESULT badindex\n"); return 5; }
    edge = E[idx - 1];
  }
  else
  {
    double lean = atof(argv[2]);
    double fx = 3.2 + (L - T) * std::tan(lean * M_PI / 180.0);
    BRepBuilderAPI_MakePolygon poly;
    double pts[6][2] = {{0, 0}, {10, 0}, {10, T}, {fx, T}, {3.2, L}, {0, L}};
    for (auto& p : pts) poly.Add(gp_Pnt(p[0], 0, p[1]));
    poly.Close();
    TopoDS_Shape s = BRepPrimAPI_MakePrism(BRepBuilderAPI_MakeFace(poly.Wire()).Face(), gp_Vec(0, 10, 0)).Shape();
    std::string note;
    auto root = edgesWhere(s, [&](const gp_Pnt& p) { return std::fabs(p.X() - fx) < 1e-6 && std::fabs(p.Z() - T) < 1e-6; });
    s = doFillet(s, root, R_ROOT, draw, note);
    if (s.IsNull()) { printf("RESULT root fillet failed %s\n", note.c_str()); return 6; }
    s = BRepAlgoAPI_Cut(s, BRepPrimAPI_MakeBox(gp_Pnt(-1, 5, T), gp_Pnt(11, 11, 10)).Shape()).Shape();
    ShapeUpgrade_UnifySameDomain u(s, true, true, false);
    u.Build();
    in = u.Shape();
    auto cand = edgesWhere(in, [&](const gp_Pnt& p) { return std::fabs(p.Y() - 5) < 1e-6 && std::fabs(p.Z() - T) < 1e-6 && p.X() < fx + R_ROOT + 1e-3; });
    if (cand.size() != 1) { printf("RESULT build: %d candidate edges\n", (int)cand.size()); return 7; }
    edge = cand[0];
  }
  {
    auto E = explodeEdges(in);
    int idx = 0;
    for (size_t i = 0; i < E.size(); ++i) if (E[i].IsSame(edge)) idx = (int)i + 1;
    BRepAdaptor_Curve c(TopoDS::Edge(edge));
    gp_Pnt a = c.Value(c.FirstParameter()), b = c.Value(c.LastParameter());
    printf("INPUT valid=%d maxtol=%.3g edge=%d (%.4f,%.4f,%.4f)-(%.4f,%.4f,%.4f)\n", BRepCheck_Analyzer(in).IsValid() ? 1 : 0, maxVertexTol(in), idx,
           a.X(), a.Y(), a.Z(), b.X(), b.Y(), b.Z());
    fflush(stdout);
  }
  std::string note;
  auto t0 = std::chrono::steady_clock::now();
  TopoDS_Shape res = doFillet(in, {edge}, radius, draw, note);
  double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
  if (res.IsNull()) { printf("RESULT done=0 %s ms=%.0f\n", note.c_str(), ms); return 0; }
  int valid = BRepCheck_Analyzer(res).IsValid() ? 1 : 0;
  int cos = -1;
  try { cos = curveOnSurfaceFaulty(res); } catch (...) {}
  double tol = maxVertexTol(res), removed = -1;
  int cutValid = -1;
  try
  {
    TopoDS_Shape cut = BRepAlgoAPI_Cut(res, BRepPrimAPI_MakeBox(gp_Pnt(0, 0, 1), gp_Pnt(10, 10, 2)).Shape()).Shape();
    removed = volume(res) - volume(cut);
    cutValid = BRepCheck_Analyzer(cut).IsValid() ? 1 : 0;
  }
  catch (...) {}
  printf("RESULT done=1 valid=%d cosfaulty=%d maxtol=%.4g removed=%.4f cutvalid=%d vol=%.6g ms=%.0f\n", valid, cos, tol, removed, cutValid, volume(res), ms);
  return 0;
}
