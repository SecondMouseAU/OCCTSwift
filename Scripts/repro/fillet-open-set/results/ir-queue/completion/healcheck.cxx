// healcheck: for raw (ungated) fillet results that BRepCheck rejects, does ShapeFix make them valid, with what volume/area, and does the BOP self-interference check pass on the healed shape?
#include <BOPAlgo_ArgumentAnalyzer.hxx>
#include <BRepBuilderAPI_Copy.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepBuilderAPI_Sewing.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRepTools.hxx>
#include <BRep_Builder.hxx>
#include <BRepAdaptor_Curve.hxx>
#include <ChFi3d_FilBuilder.hxx>
#include <GProp_GProps.hxx>
#include <NCollection_IndexedMap.hxx>
#include <ShapeFix_Shape.hxx>
#include <ShapeFix_FixSmallFace.hxx>
#include <Precision.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <TopoDS.hxx>
#include <gp_Circ.hxx>
#include <cmath>
#include <cstdio>
#include <string>
#include <vector>

static int bopFaultsMode(const TopoDS_Shape& s, bool selfInter, bool smallEdge)
{
  BOPAlgo_ArgumentAnalyzer a; a.SetShape1(s); a.SelfInterMode() = selfInter; a.SmallEdgeMode() = smallEdge; a.Perform();
  return a.HasFaulty() ? (int)a.GetCheckResult().Size() : 0;
}
static int bopFaults(const TopoDS_Shape& s) { return bopFaultsMode(s, true, true); }
static void report(const char* label, const TopoDS_Shape& raw)
{
  const bool isSolid = TopExp_Explorer(raw, TopAbs_SOLID).More();
  auto prop = [&](const TopoDS_Shape& s) { GProp_GProps p; if (isSolid) BRepGProp::VolumeProperties(s, p, 1e-7); else BRepGProp::SurfaceProperties(s, p, 1e-7); return p.Mass(); };
  const bool rv = BRepCheck_Analyzer(raw).IsValid();
  BRepBuilderAPI_Copy cp(raw); ShapeFix_Shape sf(cp.Shape()); sf.Perform(); const TopoDS_Shape h = sf.Shape();
  const bool hv = !h.IsNull() && BRepCheck_Analyzer(h).IsValid();
  const double pr = prop(raw), ph = h.IsNull() ? 0 : prop(h);
  std::printf("%-40s %s raw: valid=%d prop=%.6g bop=%d | healed: valid=%d prop=%.6g bop=%d reldiff=%.2g\n", label, isSolid ? "solid" : "shell", (int)rv, pr, bopFaults(raw), (int)hv, ph, hv ? bopFaults(h) : -1, std::abs(ph - pr) / std::max(1e-300, std::abs(pr)));
  { BRepBuilderAPI_Copy cp2(raw); ShapeFix_FixSmallFace fs; fs.Init(cp2.Shape()); fs.SetPrecision(Precision::Confusion()); fs.FixStripFace(); const TopoDS_Shape st = fs.Shape();
    if (st.IsNull()) std::printf("      FixStripFace: null\n"); else { const bool sv = BRepCheck_Analyzer(st).IsValid(); std::printf("      FixStripFace: valid=%d prop=%.6g bop(selfinter)=%d bop(small)=%d reldiff=%.2g\n", (int)sv, prop(st), bopFaultsMode(st, true, false), bopFaultsMode(st, false, true), std::abs(prop(st) - pr) / std::max(1e-300, std::abs(pr)));
      if (!sv) { BRepBuilderAPI_Copy cp3(st); ShapeFix_Shape sf3(cp3.Shape()); sf3.Perform(); const TopoDS_Shape h3 = sf3.Shape(); std::printf("      FixStripFace then ShapeFix_Shape: valid=%d prop=%.6g bop(selfinter)=%d bop(small)=%d\n", (int)BRepCheck_Analyzer(h3).IsValid(), prop(h3), bopFaultsMode(h3, true, false), bopFaultsMode(h3, false, true)); } } }
  if (hv) std::printf("      healed split: selfinter-only=%d smalledge-only=%d | raw split: selfinter-only=%d smalledge-only=%d\n", bopFaultsMode(h, true, false), bopFaultsMode(h, false, true), bopFaultsMode(raw, true, false), bopFaultsMode(raw, false, true));
  std::fflush(stdout);
}
static TopoDS_Shape raw(const TopoDS_Shape& in, const std::vector<std::pair<double, TopoDS_Edge>>& ed)
{
  ChFi3d_FilBuilder b(in, ChFi3d_Rational);
  b.SetParams(1e-2, 1e-4, 1e-5, 1e-4, 1e-5, 1e-3);
  b.SetContinuity(GeomAbs_C1, 1e-2);
  for (auto& e : ed) b.Add(e.first, e.second);
  try { b.Compute(); } catch (...) { return TopoDS_Shape(); }
  return b.IsDone() ? b.Shape() : TopoDS_Shape();
}
static TopoDS_Edge edgeAt(const TopoDS_Shape& s, const gp_Pnt& p)
{
  NCollection_IndexedMap<TopoDS_Shape, TopTools_ShapeMapHasher> m; TopExp::MapShapes(s, TopAbs_EDGE, m);
  for (int i = 1; i <= m.Extent(); ++i) { BRepAdaptor_Curve c(TopoDS::Edge(m(i))); if (c.Value(0.5 * (c.FirstParameter() + c.LastParameter())).Distance(p) < 1e-6) return TopoDS::Edge(m(i)); }
  return TopoDS_Edge();
}
int main(int argc, char** argv)
{
  // (a) the overlapping box case: raw result is wrong (volume above the box) and must NOT be legitimised
  { TopoDS_Shape box = BRepPrimAPI_MakeBox(4.0, 10.0, 6.0).Shape();
    for (double ex : {1e-12, 1e-9, 1e-7, 1e-5}) { auto r = raw(box, {{2.0 + ex, edgeAt(box, gp_Pnt(0, 5, 6))}, {2.0 + ex, edgeAt(box, gp_Pnt(4, 5, 6))}}); char l[64]; std::snprintf(l, 64, "box 4x10x6 radii 2+%g", ex); if (r.IsNull()) std::printf("%-40s builder refused\n", l); else report(l, r); } }
  // (b) the #1824 residual shift, as a shell
  for (int idx : {28, 27, 29, 0}) {
    const double aShift = idx * 5.e-5;
    const TopoDS_Edge anArc = BRepBuilderAPI_MakeEdge(gp_Circ(gp_Ax2(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), 500), 0, M_PI);
    const TopoDS_Edge aChord = BRepBuilderAPI_MakeEdge(TopExp::LastVertex(anArc), TopExp::FirstVertex(anArc));
    const TopoDS_Wire aWire = BRepBuilderAPI_MakeWire(anArc, aChord); const TopoDS_Face aBase = BRepBuilderAPI_MakeFace(aWire);
    BRepPrimAPI_MakePrism up(aBase, gp_Vec(aShift, 100, 200)), lo(aBase, gp_Vec(0, 0, -300));
    BRepBuilderAPI_Sewing sw; sw.Add(up.Generated(anArc).First()); sw.Add(lo.Generated(anArc).First()); sw.Perform();
    const TopoDS_Shape shell = sw.SewedShape();
    NCollection_IndexedDataMap<TopoDS_Shape, NCollection_List<TopoDS_Shape>, TopTools_ShapeMapHasher> ef; TopExp::MapShapesAndAncestors(shell, TopAbs_EDGE, TopAbs_FACE, ef);
    TopoDS_Edge shared; for (int i = 1; i <= ef.Extent(); ++i) if (ef(i).Size() == 2) { shared = TopoDS::Edge(ef.FindKey(i)); break; }
    auto r = raw(shell, {{75, shared}}); char l[64]; std::snprintf(l, 64, "#1824 shell, step %d (%+.5f)", idx, aShift);
    if (r.IsNull()) std::printf("%-40s builder refused\n", l); else report(l, r);
  }
  // (c) a BREP + edges: healcheck file r:edge ...
  if (argc > 2) { BRep_Builder bb; TopoDS_Shape in; if (!BRepTools::Read(in, argv[1], bb)) return 3;
    NCollection_IndexedMap<TopoDS_Shape, TopTools_ShapeMapHasher> m; TopExp::MapShapes(in, TopAbs_EDGE, m);
    std::vector<std::pair<double, TopoDS_Edge>> ed; for (int i = 2; i < argc; ++i) { double r; int k; std::sscanf(argv[i], "%lf:%d", &r, &k); ed.push_back({r, TopoDS::Edge(m(k))}); }
    { GProp_GProps ip; BRepGProp::VolumeProperties(in, ip, 1e-7); double L = 0; for (auto& e : ed) { GProp_GProps lp; BRepGProp::LinearProperties(e.second, lp); L += lp.Mass(); BRepAdaptor_Curve c(e.second); std::printf("edge type=%d length=%.4f\n", (int)c.GetType(), lp.Mass()); }
      std::printf("input volume=%.4f  edge length sum=%.4f  (1-pi/4)*r^2*L = %.4f (straight edge)\n", ip.Mass(), L, (1 - M_PI / 4) * ed[0].first * ed[0].first * L); }
    auto r = raw(in, ed); if (r.IsNull()) std::printf("brep: builder refused\n"); else report("brep", r); }
}
