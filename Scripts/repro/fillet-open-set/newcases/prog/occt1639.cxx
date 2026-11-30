// occt1639: OCCT#1639, MakeFillet (r=2 on the top arc and the top straight edge meeting the arc's high end) of a drafted
// prism gives a different result depending on the order of the shell's faces.
// compile: I=<scratchpad>/fillets/matrix/snap/ir; c++ -std=c++17 -O1 -I$I/inc occt1639.cxx -L$I/lib -Wl,-rpath,$I/lib -lTKFillet -lTKPrim -lTKOffset -lTKBO -lTKBool -lTKTopAlgo -lTKShHealing -lTKGeomAlgo -lTKBRep -lTKG3d -lTKG2d -lTKGeomBase -lTKMath -lTKernel -o occt1639
// usage:
//   occt1639 corner FILE                        print the DRAW `explode` indices of the arc and the straight edge in FILE
//   occt1639 brep FILE MODE [SCALE]             read one of the reporter's two text BREPs and fillet its corner edges
//   occt1639 build ORDER MODE [SCALE]           rebuild the drafted prism as the reporter's script does. ORDER is
//                                               asbuilt (the draft's own face order), reversed, or six face indices "5,4,3,2,1,0"
//   occt1639 perm MODE                          all 720 face orders at 1x, tallied the way the reporter's script does
// MODE plain = BRepFilletAPI_MakeFillet(shape) as the reporter's Python; draw = ChFi3d_Rational + SetParams(1e-2,1e-4,1e-5,1e-4,1e-5,1e-3)
//   + SetContinuity(C1,1e-2) as DRAW `blend`.
// SCALE scales the solid and the radius together; volume and rise are printed scaled back to 1x, as the reporter's are.
// The reporter's reference result is volume 29799.8675 with a bounding-box rise of at most 1e-6 (BRepBndLib::AddOptimal, no triangulation).
#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepBndLib.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeSolid.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepOffsetAPI_DraftAngle.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRepTools.hxx>
#include <BRep_Builder.hxx>
#include <BRep_Tool.hxx>
#include <Bnd_Box.hxx>
#include <GC_MakeArcOfCircle.hxx>
#include <GProp_GProps.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Shell.hxx>
#include <gp_Ax3.hxx>
#include <gp_Dir.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt.hxx>
#include <gp_Trsf.hxx>
#include <gp_Vec.hxx>
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <set>
#include <string>
#include <vector>

// each distinct sub-shape once, in exploration order (IsSame), as the reporter's explore() does and as DRAW `explode` does
static std::vector<TopoDS_Shape> explore(const TopoDS_Shape& s, TopAbs_ShapeEnum k)
{
  std::vector<TopoDS_Shape> out;
  for (TopExp_Explorer ex(s, k); ex.More(); ex.Next())
  {
    bool seen = false;
    for (auto& o : out) if (o.IsSame(ex.Current())) { seen = true; break; }
    if (!seen) out.push_back(ex.Current());
  }
  return out;
}

static double topZ(const TopoDS_Shape& s)
{
  double z = -1e300;
  for (auto& v : explore(s, TopAbs_VERTEX)) z = std::max(z, BRep_Tool::Pnt(TopoDS::Vertex(v)).Z());
  return z;
}

static bool allVerticesAt(const TopoDS_Shape& s, double top)
{
  double tol = 1e-9 * std::max(1.0, std::fabs(top));
  for (auto& v : explore(s, TopAbs_VERTEX)) if (std::fabs(BRep_Tool::Pnt(TopoDS::Vertex(v)).Z() - top) >= tol) return false;
  return true;
}

// the top arc and the top straight edge that meets the arc's end of greater y
static bool cornerEdges(const TopoDS_Shape& s, TopoDS_Edge& arc, TopoDS_Edge& line)
{
  double top = topZ(s), tol = 1e-9 * std::max(1.0, std::fabs(top));
  std::vector<TopoDS_Edge> arcs, level;
  for (auto& e : explore(s, TopAbs_EDGE)) if (allVerticesAt(e, top)) level.push_back(TopoDS::Edge(e));
  for (auto& e : level) if (BRepAdaptor_Curve(e).GetType() == GeomAbs_Circle) arcs.push_back(e);
  if (arcs.size() != 1) return false;
  gp_Pnt a = BRep_Tool::Pnt(TopExp::FirstVertex(arcs[0])), b = BRep_Tool::Pnt(TopExp::LastVertex(arcs[0]));
  gp_Pnt high = a.Y() > b.Y() ? a : b;
  std::vector<TopoDS_Edge> lines;
  for (auto& e : level)
  {
    if (BRepAdaptor_Curve(e).GetType() != GeomAbs_Line) continue;
    for (auto& v : explore(e, TopAbs_VERTEX)) if (BRep_Tool::Pnt(TopoDS::Vertex(v)).Distance(high) < tol) { lines.push_back(e); break; }
  }
  if (lines.size() != 1) return false;
  arc = arcs[0];
  line = lines[0];
  return true;
}

static TopoDS_Shape draftedPrism()
{
  double top = 72.5, cy = 22.5;
  double mx = 50.0 * std::cos(0.75 * M_PI), my = cy + 50.0 * std::sin(0.75 * M_PI);
  BRepBuilderAPI_MakeWire wire;
  wire.Add(BRepBuilderAPI_MakeEdge(gp_Pnt(0, 0, 0), gp_Pnt(0, top, 0)).Edge());
  wire.Add(BRepBuilderAPI_MakeEdge(GC_MakeArcOfCircle(gp_Pnt(0, top, 0), gp_Pnt(mx, my, 0), gp_Pnt(-50, cy, 0)).Value()).Edge());
  wire.Add(BRepBuilderAPI_MakeEdge(gp_Pnt(-50, cy, 0), gp_Pnt(-50, 0, 0)).Edge());
  wire.Add(BRepBuilderAPI_MakeEdge(gp_Pnt(-50, 0, 0), gp_Pnt(0, 0, 0)).Edge());
  TopoDS_Face face = BRepBuilderAPI_MakeFace(gp_Pln(gp_Ax3(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1))), wire.Wire()).Face();
  BRepPrimAPI_MakePrism prism(face, gp_Vec(0, 0, 10.0));
  TopoDS_Shape caps[2] = {prism.FirstShape(), prism.LastShape()};
  BRepOffsetAPI_DraftAngle draft(prism.Shape());
  gp_Pln neutral(gp_Ax3(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)));
  for (auto& wall : explore(prism.Shape(), TopAbs_FACE))
    if (!wall.IsSame(caps[0]) && !wall.IsSame(caps[1])) draft.Add(TopoDS::Face(wall), gp_Dir(0, 0, 1), 5.0 * M_PI / 180.0, neutral);
  draft.Build();
  return draft.IsDone() ? draft.Shape() : TopoDS_Shape();
}

static TopoDS_Shape inOrder(const TopoDS_Shape& s, const std::vector<int>& order)
{
  auto faces = explore(s, TopAbs_FACE);
  BRep_Builder bb;
  TopoDS_Shell shell;
  bb.MakeShell(shell);
  for (int i : order) bb.Add(shell, faces[i]);
  shell.Closed(true);
  return BRepBuilderAPI_MakeSolid(shell).Solid();
}

static TopoDS_Shape scaled(const TopoDS_Shape& s, double k)
{
  if (k == 1.0) return s;
  gp_Trsf t;
  t.SetScale(gp_Pnt(0, 0, 0), k);
  return BRepBuilderAPI_Transform(s, t, true).Shape();
}

static double volume(const TopoDS_Shape& s)
{
  GProp_GProps g;
  BRepGProp::VolumeProperties(s, g);
  return g.Mass();
}

static double optimalTop(const TopoDS_Shape& s)
{
  Bnd_Box b;
  BRepBndLib::AddOptimal(s, b, false, false);
  return b.CornerMax().Z();
}

struct Row
{
  bool done = false;
  int valid = -1, fc = -1, fv = -1;
  double vol = 0, rise = 0, maxz = 0, etol = 0, vtol = 0;
  std::string statuses, faces, note;
};

static Row runFillet(const TopoDS_Shape& solid, double scale, bool draw)
{
  Row r;
  TopoDS_Edge arc, line;
  if (!cornerEdges(solid, arc, line)) { r.note = "corner edges not found"; return r; }
  try
  {
    BRepFilletAPI_MakeFillet mk(solid, ChFi3d_Rational);
    if (draw) { mk.SetParams(1e-2, 1e-4, 1e-5, 1e-4, 1e-5, 1e-3); mk.SetContinuity(GeomAbs_C1, 1e-2); }
    mk.Add(2.0 * scale, arc);
    mk.Add(2.0 * scale, line);
    mk.Build();
    std::set<int> st;
    for (int i = 1; i <= mk.NbContours(); ++i) st.insert((int)mk.StripeStatus(i));
    for (int s : st) r.statuses += (r.statuses.empty() ? "" : ",") + std::to_string(s);
    if (!mk.IsDone()) { r.note = "IsDone false"; return r; }
    TopoDS_Shape res = mk.Shape();
    r.done = true;
    r.fc = mk.NbFaultyContours();
    r.fv = mk.NbFaultyVertices();
    r.valid = BRepCheck_Analyzer(res).IsValid() ? 1 : 0;
    r.vol = volume(res) / (scale * scale * scale);
    r.rise = (optimalTop(res) - optimalTop(solid)) / scale;
    std::map<int, int> cnt;
    for (auto& f : explore(res, TopAbs_FACE)) ++cnt[(int)BRepAdaptor_Surface(TopoDS::Face(f)).GetType()];
    // GeomAbs_SurfaceType ordinals: 0 Plane 1 Cylinder 2 Cone 3 Sphere 4 Torus
    for (auto& kv : cnt) r.faces += (r.faces.empty() ? "" : ",") + std::string(kv.first == 0 ? "Plane" : kv.first == 1 ? "Cylinder" : kv.first == 2 ? "Cone" : kv.first == 3 ? "Sphere" : kv.first == 4 ? "Torus" : "T" + std::to_string(kv.first)) + std::to_string(kv.second);
    // the edge whose 3D curve reaches highest
    double best = -1e300;
    TopoDS_Edge be;
    for (auto& e : explore(res, TopAbs_EDGE))
    {
      if (BRep_Tool::Degenerated(TopoDS::Edge(e))) continue;
      BRepAdaptor_Curve c(TopoDS::Edge(e));
      for (int k = 0; k <= 200; ++k)
      {
        double z = c.Value(c.FirstParameter() + (c.LastParameter() - c.FirstParameter()) * k / 200.0).Z();
        if (z > best) { best = z; be = TopoDS::Edge(e); }
      }
    }
    r.maxz = best / scale;
    r.etol = BRep_Tool::Tolerance(be) / scale;
    for (auto& v : explore(be, TopAbs_VERTEX)) r.vtol = std::max(r.vtol, BRep_Tool::Tolerance(TopoDS::Vertex(v)) / scale);
  }
  catch (Standard_Failure const& e) { r.note = std::string("EXC ") + e.what(); }
  catch (...) { r.note = "EXC"; }
  return r;
}

static void printRow(const Row& r, double ms)
{
  if (!r.done) { printf("RESULT done=0 %s stripes=[%s] ms=%.0f\n", r.note.c_str(), r.statuses.c_str(), ms); return; }
  printf("RESULT done=1 valid=%d stripes=[%s] faulty=%d/%d vol=%.4f rise=%.4f faces=%s maxz=%.3f etol=%.3f vtol=%.3f ms=%.0f\n", r.valid, r.statuses.c_str(), r.fc, r.fv,
         r.vol, r.rise, r.faces.c_str(), r.maxz, r.etol, r.vtol, ms);
}

int main(int argc, char** argv)
{
  if (argc < 3) return 2;
  std::string cmd = argv[1];
  if (cmd == "corner")
  {
    TopoDS_Shape s; BRep_Builder bb;
    if (!BRepTools::Read(s, argv[2], bb)) { printf("RESULT readfail\n"); return 3; }
    TopoDS_Edge a, l;
    if (!cornerEdges(s, a, l)) { printf("RESULT corner edges not found\n"); return 4; }
    auto E = explore(s, TopAbs_EDGE);
    int ia = 0, il = 0;
    for (size_t i = 0; i < E.size(); ++i) { if (E[i].IsSame(a)) ia = (int)i + 1; if (E[i].IsSame(l)) il = (int)i + 1; }
    auto F = explore(s, TopAbs_FACE);
    printf("RESULT arc=%d line=%d edges=%d faces=%d\n", ia, il, (int)E.size(), (int)F.size());
    return 0;
  }
  std::string mode = (cmd == "perm" ? argv[2] : argc > 3 ? argv[3] : "plain");
  bool draw = mode == "draw";
  double scale = (cmd != "perm" && argc > 4) ? atof(argv[4]) : 1.0;
  TopoDS_Shape in;
  if (cmd == "brep")
  {
    BRep_Builder bb;
    if (!BRepTools::Read(in, argv[2], bb)) { printf("RESULT readfail\n"); return 3; }
    in = scaled(in, scale);
  }
  else if (cmd == "build" || cmd == "perm")
  {
    TopoDS_Shape drafted = draftedPrism();
    if (drafted.IsNull()) { printf("RESULT draft failed\n"); return 6; }
    auto faces = explore(drafted, TopAbs_FACE);
    int n = (int)faces.size();
    if (cmd == "perm")
    {
      // reference: the reversed order; same = volume within 1e-3 of it and rise at most 1e-6
      std::vector<int> rev(n);
      for (int i = 0; i < n; ++i) rev[i] = n - 1 - i;
      Row ref = runFillet(inOrder(drafted, rev), 1.0, draw);
      double top = topZ(drafted);
      int topIdx = -1, wallIdx = -1;
      TopoDS_Edge arc, line;
      cornerEdges(drafted, arc, line);
      for (int i = 0; i < n; ++i)
      {
        if (allVerticesAt(faces[i], top)) topIdx = i;
        else for (auto& e : explore(faces[i], TopAbs_EDGE)) if (e.IsSame(line)) wallIdx = i;
      }
      printf("REFERENCE reversed vol=%.4f rise=%.6f; top face idx=%d, side wall holding the straight edge idx=%d\n", ref.vol, ref.rise, topIdx, wallIdx);
      fflush(stdout);
      std::vector<int> ord(n);
      for (int i = 0; i < n; ++i) ord[i] = i;
      std::map<std::string, int> tally;
      std::map<std::string, std::set<std::string>> vols;
      do
      {
        Row r = runFillet(inOrder(drafted, ord), 1.0, draw);
        bool same = r.done && std::fabs(r.vol - ref.vol) <= 1e-3 && r.rise <= 1e-6;
        int pTop = (int)(std::find(ord.begin(), ord.end(), topIdx) - ord.begin()), pWall = (int)(std::find(ord.begin(), ord.end(), wallIdx) - ord.begin());
        std::string key = std::string(pTop < pWall ? "top face first" : "side wall first") + (same ? ": same as reversed" : ": different");
        ++tally[key];
        if (!same) { char b[64]; snprintf(b, sizeof b, r.done ? "%.3f" : "not done", r.vol); vols[key].insert(b); }
      } while (std::next_permutation(ord.begin(), ord.end()));
      for (auto& kv : tally)
      {
        printf("TALLY %s: %d orders", kv.first.c_str(), kv.second);
        if (vols.count(kv.first)) { printf(", volumes"); for (auto& v : vols[kv.first]) printf(" %s", v.c_str()); }
        printf("\n");
      }
      printf("RESULT perm done\n");
      return 0;
    }
    std::string ord = argv[2];
    std::vector<int> order;
    if (ord == "asbuilt") for (int i = 0; i < n; ++i) order.push_back(i);
    else if (ord == "reversed") for (int i = 0; i < n; ++i) order.push_back(n - 1 - i);
    else { char* p = strdup(ord.c_str()); for (char* t = strtok(p, ","); t; t = strtok(nullptr, ",")) order.push_back(atoi(t)); }
    if ((int)order.size() != n) { printf("RESULT bad order\n"); return 5; }
    in = scaled(inOrder(drafted, order), scale);
  }
  else return 2;
  printf("INPUT valid=%d vol=%.4f top=%.3f\n", BRepCheck_Analyzer(in).IsValid() ? 1 : 0, volume(in) / (scale * scale * scale), topZ(in) / scale);
  fflush(stdout);
  auto t0 = std::chrono::steady_clock::now();
  Row r = runFillet(in, scale, draw);
  printRow(r, std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count());
  return 0;
}
