// occt1695: OCCT#1695 (and its second solid, from the issue's comment): two concave edges meeting at one vertex,
// MakeFillet reports success but the result has an invalid curve on surface / huge vertex tolerance.
// compile: I=<scratchpad>/fillets/matrix/snap/ir; c++ -std=c++17 -O1 -I$I/inc occt1695.cxx -L$I/lib -Wl,-rpath,$I/lib -lTKFillet -lTKPrim -lTKFeat -lTKOffset -lTKBO -lTKBool -lTKTopAlgo -lTKShHealing -lTKGeomAlgo -lTKBRep -lTKG3d -lTKG2d -lTKGeomBase -lTKMath -lTKernel -o occt1695
// usage:
//   occt1695 convert IN.bbrep OUT.brep        rewrite a BinTools binary BREP as the text BREP dprobe reads
//   occt1695 FILE WHICH MODE RADIUS [ID...]   FILE is a .brep (text) or .bbrep (BinTools binary)
//   occt1695 build1 WHICH MODE RADIUS [ID...] FIRST solid rebuilt from primitives (the reporter's --build path)
//     WHICH picks the edges when no ID is given: pick1 = the first issue's selectors (top = line along y at z=-1.9,
//     side = ellipse in the upper -y side face), pick2 = the comment's two edges by mid-point
//     ((0.5679,0,-1) and (0.98366,-19.9792,-0.59574)). ID... = DRAW `explode s e` edge numbers instead.
// MODE plain = BRepFilletAPI_MakeFillet(shape) as the reporter's Python; draw = ChFi3d_Rational + SetParams(1e-2,1e-4,1e-5,1e-4,1e-5,1e-3)
//   + SetContinuity(C1,1e-2) as DRAW `blend` (the issue's own Tcl).
// Output: INPUT line (the input's own measurements), then RESULT: done, BRepCheck_Analyzer, max vertex tolerance, max
// curve-on-surface deviation (BOPAlgo_ArgumentAnalyzer CurveOnSurfaceMode, GetMaxDistance1, the reporter's metric), min face area
// (BRepGProp::SurfaceProperties, the comment's metric), BOPAlgo faults count by BOPAlgo_CheckStatus ordinal (10 = InvalidCurveOnSurface);
// a WORSTEDGE line gives the result edge with the largest tolerance and, as dev3d_vs_pcurve, the largest distance between its 3D curve and
// each of its curves on surface, sampled at 201 points parameter-proportionally.
#include <BOPAlgo_ArgumentAnalyzer.hxx>
#include <BOPAlgo_CheckResult.hxx>
#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <Geom2d_Curve.hxx>
#include <gp_Pnt2d.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepOffsetAPI_ThruSections.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepTools.hxx>
#include <BRep_Builder.hxx>
#include <BRep_Tool.hxx>
#include <BinTools.hxx>
#include <GProp_GProps.hxx>
#include <LocOpe_DPrism.hxx>
#include <NCollection_Map.hxx>
#include <Standard_Failure.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <TopoDS.hxx>
#include <gp_Ax2.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <map>
#include <string>
#include <vector>

static std::vector<TopoDS_Shape> explodeEdges(const TopoDS_Shape& s)
{
  NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> seen;
  std::vector<TopoDS_Shape> out;
  seen.Add(s);
  for (TopExp_Explorer ex(s, TopAbs_EDGE); ex.More(); ex.Next())
    if (seen.Add(ex.Current())) out.push_back(ex.Current());
  return out;
}

static bool readAny(TopoDS_Shape& s, const std::string& path)
{
  if (path.size() > 6 && path.substr(path.size() - 6) == ".bbrep") return BinTools::Read(s, path.c_str());
  BRep_Builder bb;
  return BRepTools::Read(s, path.c_str(), bb);
}

static TopoDS_Wire rect(double z, double d)
{
  BRepBuilderAPI_MakePolygon p;
  double c[4][2] = {{40 + d, -45 + d}, {50 - d, -45 + d}, {50 - d, 45 - d}, {40 + d, 45 - d}};
  for (auto& q : c) p.Add(gp_Pnt(q[0], q[1], z));
  p.Close();
  return p.Wire();
}

static TopoDS_Shape buildFirst()
{
  double a = M_PI / 180.0;
  TopoDS_Shape upper = LocOpe_DPrism(BRepBuilderAPI_MakeFace(rect(-3.15, 0.0), true).Face(), 1.25 / std::cos(a), a).Shape();
  BRepOffsetAPI_ThruSections lower(true, false);
  lower.AddWire(rect(-3.15, 0.0));
  lower.AddWire(rect(-4.4, 1.25 * std::tan(a)));
  lower.Build();
  TopoDS_Shape toe = BRepPrimAPI_MakeCylinder(gp_Ax2(gp_Pnt(50, 48, -3.15), gp_Dir(0, -1, 0), gp_Dir(1, 0, 0)), 1.6, 96).Shape();
  return BRepAlgoAPI_Fuse(BRepAlgoAPI_Fuse(upper, lower.Shape()).Shape(), toe).Shape();
}

struct V { double x, y, z, tol; };
static std::vector<V> verticesOf(const TopoDS_Shape& s)
{
  std::vector<V> out;
  for (TopExp_Explorer ex(s, TopAbs_VERTEX); ex.More(); ex.Next())
  {
    TopoDS_Vertex v = TopoDS::Vertex(ex.Current());
    gp_Pnt p = BRep_Tool::Pnt(v);
    out.push_back({p.X(), p.Y(), p.Z(), BRep_Tool::Tolerance(v)});
  }
  return out;
}

static int pick1(const std::vector<TopoDS_Shape>& E, bool top)
{
  for (size_t i = 0; i < E.size(); ++i)
  {
    // the reporter iterates TopExp_Explorer (no de-duplication); the first match in that order is wanted
    auto p = verticesOf(E[i]);
    if (p.size() != 2) continue;
    bool ok;
    if (top) ok = std::fabs(p[0].z + 1.9) < 1e-6 && std::fabs(p[1].z + 1.9) < 1e-6 && 48.5 < p[0].x && p[0].x < 49.5 && 48.5 < p[1].x && p[1].x < 49.5;
    else ok = p[0].y < -44 && p[1].y < -44 && 48 < p[0].x && p[0].x < 49.5 && 48 < p[1].x && p[1].x < 49.5 && std::max(p[0].z, p[1].z) > -2;
    if (ok) return (int)i + 1;
  }
  return -1;
}

static int edgeAt(const std::vector<TopoDS_Shape>& E, double x, double y, double z)
{
  for (size_t i = 0; i < E.size(); ++i)
  {
    BRepAdaptor_Curve c(TopoDS::Edge(E[i]));
    if (c.Value(0.5 * (c.FirstParameter() + c.LastParameter())).Distance(gp_Pnt(x, y, z)) < 1e-3) return (int)i + 1;
  }
  return -1;
}

struct Meas { int valid; double maxtol, cos, minArea; int faults; std::string kinds; };
static Meas measure(const TopoDS_Shape& s)
{
  Meas m{BRepCheck_Analyzer(s).IsValid() ? 1 : 0, 0, 0, 1e300, -1, ""};
  for (auto& v : verticesOf(s)) m.maxtol = std::max(m.maxtol, v.tol);
  try
  {
    BOPAlgo_ArgumentAnalyzer a;
    a.SetShape1(s);
    a.CurveOnSurfaceMode() = true;
    a.Perform();
    std::map<int, int> cnt;
    m.faults = a.HasFaulty() ? (int)a.GetCheckResult().Size() : 0;
    for (auto it = a.GetCheckResult().cbegin(); it != a.GetCheckResult().cend(); ++it)
    {
      m.cos = std::max(m.cos, it->GetMaxDistance1());
      ++cnt[(int)it->GetCheckStatus()];
    }
    for (auto& kv : cnt) m.kinds += (m.kinds.empty() ? "" : ",") + std::to_string(kv.first) + "x" + std::to_string(kv.second);
  }
  catch (...) { m.faults = -2; }
  for (TopExp_Explorer ex(s, TopAbs_FACE); ex.More(); ex.Next())
  {
    GProp_GProps g;
    BRepGProp::SurfaceProperties(ex.Current(), g);
    m.minArea = std::min(m.minArea, g.Mass());
  }
  return m;
}

int main(int argc, char** argv)
{
  if (argc < 3) return 2;
  std::string first = argv[1];
  TopoDS_Shape in;
  if (first == "convert")
  {
    if (argc < 4 || !readAny(in, argv[2])) { printf("RESULT readfail\n"); return 3; }
    BRepTools::Write(in, argv[3]);
    printf("RESULT converted edges=%d\n", (int)explodeEdges(in).size());
    return 0;
  }
  if (argc < 5) return 2;
  std::string which = argv[2], mode = argv[3];
  double radius = atof(argv[4]);
  if (first == "build1") in = buildFirst();
  else if (!readAny(in, first)) { printf("RESULT readfail\n"); return 3; }
  std::vector<TopoDS_Shape> E = explodeEdges(in);
  std::vector<int> ids;
  for (int i = 5; i < argc; ++i) ids.push_back(atoi(argv[i]));
  if (ids.empty())
  {
    if (which == "pick1") { ids.push_back(pick1(E, true)); ids.push_back(pick1(E, false)); }
    else if (which == "pick2") { ids.push_back(edgeAt(E, 0.5679, 0.0, -1.0)); ids.push_back(edgeAt(E, 0.98366, -19.97920, -0.59574)); }
  }
  for (int i : ids) if (i < 1 || i > (int)E.size()) { printf("RESULT badindex ids=%d\n", i); return 5; }
  {
    Meas m = measure(in);
    printf("INPUT valid=%d maxtol=%.3g cos=%.3g minarea=%.4g edges=%d ids=", m.valid, m.maxtol, m.cos, m.minArea, (int)E.size());
    for (size_t k = 0; k < ids.size(); ++k) printf("%s%d", k ? "," : "", ids[k]);
    printf("\n");
    fflush(stdout);
  }
  std::string note;
  TopoDS_Shape res;
  auto t0 = std::chrono::steady_clock::now();
  try
  {
    BRepFilletAPI_MakeFillet mk(in, ChFi3d_Rational);
    if (mode == "draw") { mk.SetParams(1e-2, 1e-4, 1e-5, 1e-4, 1e-5, 1e-3); mk.SetContinuity(GeomAbs_C1, 1e-2); }
    for (int i : ids) mk.Add(radius, TopoDS::Edge(E[i - 1]));
    mk.Build();
    if (mk.IsDone()) res = mk.Shape();
    else note = "faultyContours=" + std::to_string(mk.NbFaultyContours()) + " faultyVertices=" + std::to_string(mk.NbFaultyVertices());
  }
  catch (Standard_Failure const& e) { note = std::string("EXC ") + e.what(); }
  catch (...) { note = "EXC"; }
  double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
  if (res.IsNull()) { printf("RESULT done=0 %s ms=%.0f\n", note.c_str(), ms); return 0; }
  Meas m = measure(res);
  // the edge with the largest tolerance, with its end points
  double etol = 0;
  TopoDS_Edge worst;
  for (TopExp_Explorer ex(res, TopAbs_EDGE); ex.More(); ex.Next())
  {
    double t = BRep_Tool::Tolerance(TopoDS::Edge(ex.Current()));
    if (t > etol) { etol = t; worst = TopoDS::Edge(ex.Current()); }
  }
  if (!worst.IsNull())
  {
    BRepAdaptor_Curve c(worst);
    gp_Pnt a = c.Value(c.FirstParameter()), b = c.Value(c.LastParameter());
    // deviation of the edge's 3D curve from each of its curves on surface, sampled at 201 points (my own measurement, independent of
    // the tolerance the edge carries)
    double dev = 0;
    for (TopExp_Explorer fx(res, TopAbs_FACE); fx.More(); fx.Next())
    {
      TopoDS_Face f = TopoDS::Face(fx.Current());
      bool has = false;
      for (TopExp_Explorer ex(f, TopAbs_EDGE); ex.More(); ex.Next()) if (ex.Current().IsSame(worst)) { has = true; break; }
      if (!has) continue;
      double f0, l0;
      occ::handle<Geom2d_Curve> pc = BRep_Tool::CurveOnSurface(worst, f, f0, l0);
      if (pc.IsNull()) continue;
      BRepAdaptor_Surface sf(f);
      for (int k = 0; k <= 200; ++k)
      {
        double t = c.FirstParameter() + (c.LastParameter() - c.FirstParameter()) * k / 200.0;
        double tp = f0 + (l0 - f0) * k / 200.0;
        gp_Pnt2d uv = pc->Value(tp);
        dev = std::max(dev, c.Value(t).Distance(sf.Value(uv.X(), uv.Y())));
      }
    }
    printf("WORSTEDGE tol=%.4g (%.3f,%.3f,%.3f)-(%.3f,%.3f,%.3f) dev3d_vs_pcurve=%.4g\n", etol, a.X(), a.Y(), a.Z(), b.X(), b.Y(), b.Z(), dev);
  }
  printf("RESULT done=1 valid=%d maxtol=%.4g cos=%.4g minarea=%.4g bopfaults=%d[%s] ms=%.0f\n", m.valid, m.maxtol, m.cos, m.minArea, m.faults, m.kinds.c_str(), ms);
  return 0;
}
