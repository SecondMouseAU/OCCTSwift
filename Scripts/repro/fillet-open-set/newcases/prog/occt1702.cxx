// occt1702: OCCT#1702, a plate crossed by a round bar, fillet r=1.3 on two concave edges.
// compile: I=<scratchpad>/fillets/matrix/snap/ir; c++ -std=c++17 -O1 -I$I/inc occt1702.cxx -L$I/lib -Wl,-rpath,$I/lib -lTKFillet -lTKPrim -lTKBO -lTKBool -lTKTopAlgo -lTKShHealing -lTKGeomAlgo -lTKBRep -lTKG3d -lTKG2d -lTKGeomBase -lTKMath -lTKernel -o occt1702
// usage:
//   occt1702 brep FILE MODE RADIUS [ID...]     read FILE; ids are DRAW `explode` edge numbers (default: the reporter's
//                                              geometric picks "line" and "arc")
//   occt1702 build BARR MODE RADIUS [flats=0|1] [twoway=0|1] [half=42.5] [ends=2|-1]
//                                              build the solid from primitives as the reporter's solid() does
// MODE plain  = BRepFilletAPI_MakeFillet(shape) with no further setup, which is what the reporter's Python does
//      draw   = ChFi3d_Rational, SetParams(1e-2,1e-4,1e-5,1e-4,1e-5,1e-3), SetContinuity(C1,1e-2), which is what DRAW `blend` does
// Output: one RESULT line: done, valid (BRepCheck_Analyzer, the reporter's metric), selfint (faces whose wire gives
// BRepCheck_SelfIntersectingWire, with the surface type), bopfaults (BOPAlgo_ArgumentAnalyzer self-intersection+small edge, with a count per BOPAlgo_CheckStatus ordinal: 2 SelfIntersect, 3 TooSmallEdge), vol.
#include <BOPAlgo_ArgumentAnalyzer.hxx>
#include <BOPAlgo_CheckResult.hxx>
#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepAlgoAPI_Common.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepCheck_Wire.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRepTools.hxx>
#include <BRep_Builder.hxx>
#include <GC_MakeArcOfCircle.hxx>
#include <GCPnts_AbscissaPoint.hxx>
#include <GProp_GProps.hxx>
#include <NCollection_Map.hxx>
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
#include <cstring>
#include <map>
#include <string>
#include <vector>

static const double T = 1.25, END = 47.9;
static const double K = std::tan(M_PI / 180.0);

static TopoDS_Shape polygonPrism(const std::vector<gp_Pnt>& pts, const gp_Vec& v)
{
  BRepBuilderAPI_MakePolygon poly;
  for (auto& p : pts) poly.Add(p);
  poly.Close();
  return BRepPrimAPI_MakePrism(BRepBuilderAPI_MakeFace(poly.Wire()).Face(), v).Shape();
}

static TopoDS_Shape buildSolid(double r, bool flats, bool twoWay, double half, int ends /*2 both, -1 only y=-END*/)
{
  TopoDS_Shape plate;
  if (twoWay)
  {
    double w = half - T * K;
    plate = polygonPrism({gp_Pnt(0, -half, 0), gp_Pnt(0, -w, -T), gp_Pnt(0, w, -T), gp_Pnt(0, half, 0), gp_Pnt(0, w, T), gp_Pnt(0, -w, T)}, gp_Vec(-20, 0, 0));
  }
  else
    plate = polygonPrism({gp_Pnt(0, -half - T * K, -T), gp_Pnt(0, half + T * K, -T), gp_Pnt(0, half - T * K, T), gp_Pnt(0, -half + T * K, T)}, gp_Vec(-20, 0, 0));
  bool plusEnd = ends == 2, minusEnd = true;
  double y1 = plusEnd ? END + 2.0 : 300.0, y0 = minusEnd ? -END - 2.0 : -300.0;
  auto P = [&](double x, double z) { return gp_Pnt(x, y1, z); };
  double c = r * std::cos(M_PI / 180.0), s = r * std::sin(M_PI / 180.0), e = r / std::cos(M_PI / 180.0);
  std::vector<TopoDS_Edge> pieces;
  auto arc = [&](gp_Pnt a, gp_Pnt b, gp_Pnt d) { return BRepBuilderAPI_MakeEdge(GC_MakeArcOfCircle(a, b, d).Value()).Edge(); };
  if (flats)
  {
    pieces = {arc(P(c, s), P(0, r), P(-c, s)), BRepBuilderAPI_MakeEdge(P(-c, s), P(-e, 0)).Edge(),
              BRepBuilderAPI_MakeEdge(P(-e, 0), P(-c, -s)).Edge(), arc(P(-c, -s), P(0, -r), P(c, -s)),
              BRepBuilderAPI_MakeEdge(P(c, -s), P(e, 0)).Edge(), BRepBuilderAPI_MakeEdge(P(e, 0), P(c, s)).Edge()};
  }
  else
    pieces = {arc(P(r, 0), P(0, r), P(-r, 0)), arc(P(-r, 0), P(0, -r), P(r, 0))};
  BRepBuilderAPI_MakeWire wire;
  for (auto& ed : pieces) wire.Add(ed);
  TopoDS_Shape bar = BRepPrimAPI_MakePrism(BRepBuilderAPI_MakeFace(wire.Wire()).Face(), gp_Vec(0, y0 - y1, 0)).Shape();
  std::vector<int> signs;
  if (ends == 2) { signs = {-1, 1}; } else signs = {-1};
  for (int sign : signs)
  {
    TopoDS_Shape keep = polygonPrism({gp_Pnt(-300, -sign * 300, -10), gp_Pnt(-300, sign * END, -10), gp_Pnt(-300, sign * END, 10), gp_Pnt(-300, -sign * 300, 10)}, gp_Vec(600, 0, 0));
    bar = BRepAlgoAPI_Common(bar, keep).Shape();
  }
  return BRepAlgoAPI_Fuse(plate, bar).Shape();
}

static std::vector<TopoDS_Shape> explodeEdges(const TopoDS_Shape& s)
{
  NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> seen;
  std::vector<TopoDS_Shape> out;
  seen.Add(s);
  for (TopExp_Explorer ex(s, TopAbs_EDGE); ex.More(); ex.Next())
    if (seen.Add(ex.Current())) out.push_back(ex.Current());
  return out;
}

// the reporter's pick(): "line" = plate bottom face / bar, along y; "arc" = plate side y < 0 / bar, z > 0
static int pick(const std::vector<TopoDS_Shape>& E, const char* name)
{
  for (size_t i = 0; i < E.size(); ++i)
  {
    BRepAdaptor_Curve c(TopoDS::Edge(E[i]));
    gp_Pnt p = c.Value(0.5 * (c.FirstParameter() + c.LastParameter()));
    double len = GCPnts_AbscissaPoint::Length(c);
    if (!strcmp(name, "line") && len > 50 && std::fabs(p.Z() + T) < 1e-6 && -3 < p.X() && p.X() < 0) return (int)i + 1;
    if (!strcmp(name, "arc") && 0.5 < len && len < 5 && p.Y() < 0 && p.Z() > 0.05 && -3 < p.X() && p.X() < 0 && std::fabs(p.Y()) > 10) return (int)i + 1;
  }
  return -1;
}

int main(int argc, char** argv)
{
  if (argc < 5) return 2;
  std::string kind = argv[1], mode = argv[3];
  double radius = atof(argv[4]);
  TopoDS_Shape in;
  std::vector<int> ids;
  if (kind == "brep")
  {
    BRep_Builder bb;
    if (!BRepTools::Read(in, argv[2], bb)) { printf("RESULT readfail\n"); return 3; }
    for (int i = 5; i < argc; ++i) ids.push_back(atoi(argv[i]));
  }
  else
  {
    double r = atof(argv[2]);
    bool flats = true, twoWay = true; double half = 42.5; int ends = 2;
    for (int i = 5; i < argc; ++i)
    {
      if (!strncmp(argv[i], "flats=", 6)) flats = atoi(argv[i] + 6);
      else if (!strncmp(argv[i], "twoway=", 7)) twoWay = atoi(argv[i] + 7);
      else if (!strncmp(argv[i], "half=", 5)) half = atof(argv[i] + 5);
      else if (!strncmp(argv[i], "ends=", 5)) ends = atoi(argv[i] + 5);
    }
    in = buildSolid(r, flats, twoWay, half, ends);
  }
  std::vector<TopoDS_Shape> E = explodeEdges(in);
  if (ids.empty()) { ids.push_back(pick(E, "line")); ids.push_back(pick(E, "arc")); }
  int inFaults = -1;
  try { BOPAlgo_ArgumentAnalyzer a; a.SetShape1(in); a.SelfInterMode() = true; a.SmallEdgeMode() = true; a.Perform(); inFaults = a.HasFaulty() ? (int)a.GetCheckResult().Size() : 0; } catch (...) {}
  printf("INPUT valid=%d bopfaults=%d edges=%d picks=%d,%d\n", BRepCheck_Analyzer(in).IsValid() ? 1 : 0, inFaults, (int)E.size(), ids[0], ids.size() > 1 ? ids[1] : -1);
  for (int i : ids) if (i < 1 || i > (int)E.size()) { printf("RESULT badindex\n"); return 5; }
  fflush(stdout);
  TopoDS_Shape res;
  bool done = false;
  std::string note;
  auto t0 = std::chrono::steady_clock::now();
  try
  {
    BRepFilletAPI_MakeFillet mk(in, ChFi3d_Rational);
    if (mode == "draw") { mk.SetParams(1e-2, 1e-4, 1e-5, 1e-4, 1e-5, 1e-3); mk.SetContinuity(GeomAbs_C1, 1e-2); }
    for (int i : ids) mk.Add(radius, TopoDS::Edge(E[i - 1]));
    mk.Build(); done = mk.IsDone(); if (done) res = mk.Shape();
    else note = "faultyContours=" + std::to_string(mk.NbFaultyContours()) + " faultyVertices=" + std::to_string(mk.NbFaultyVertices());
  }
  catch (Standard_Failure const& e) { note = std::string("EXC ") + e.what(); }
  catch (...) { note = "EXC"; }
  double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
  if (!done || res.IsNull()) { printf("RESULT done=0 %s ms=%.0f\n", note.c_str(), ms); return 0; }
  int valid = BRepCheck_Analyzer(res).IsValid() ? 1 : 0;
  std::string selfint;
  int nSelf = 0;
  for (TopExp_Explorer fx(res, TopAbs_FACE); fx.More(); fx.Next())
  {
    TopoDS_Face f = TopoDS::Face(fx.Current());
    for (TopExp_Explorer wx(f, TopAbs_WIRE); wx.More(); wx.Next())
    {
      TopoDS_Edge e1, e2;
      BRepCheck_Status st = BRepCheck_Wire(TopoDS::Wire(wx.Current())).SelfIntersect(f, e1, e2);
      if (st != BRepCheck_NoError)
      {
        ++nSelf;
        selfint += (selfint.empty() ? "" : ",") + std::to_string((int)st) + "@type" + std::to_string((int)BRepAdaptor_Surface(f).GetType());
      }
    }
  }
  double vol = 0;
  try { GProp_GProps g; BRepGProp::VolumeProperties(res, g); vol = g.Mass(); } catch (...) {}
  int faults = -1;
  std::string kinds;
  try
  {
    BOPAlgo_ArgumentAnalyzer a; a.SetShape1(res); a.SelfInterMode() = true; a.SmallEdgeMode() = true; a.Perform();
    faults = a.HasFaulty() ? (int)a.GetCheckResult().Size() : 0;
    std::map<int, int> cnt;
    for (auto it = a.GetCheckResult().cbegin(); it != a.GetCheckResult().cend(); ++it) ++cnt[(int)it->GetCheckStatus()];
    for (auto& kv : cnt) kinds += (kinds.empty() ? "" : ",") + std::to_string(kv.first) + "x" + std::to_string(kv.second);
  }
  catch (...) { faults = -2; }
  printf("RESULT done=1 valid=%d selfint=%d[%s] bopfaults=%d[%s] vol=%.6g ms=%.0f\n", valid, nSelf, selfint.c_str(), faults, kinds.c_str(), vol, ms);
  return 0;
}
