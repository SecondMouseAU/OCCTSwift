// #3746: the same spine as one edge, as one edge per piece, and cut at the knots where the Frenet
// normal turns (what the bridge now does).
#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepGProp.hxx>
#include <BRepOffsetAPI_MakePipeShell.hxx>
#include <BRep_Tool.hxx>
#include <cmath>
#include <Extrema_ExtPC.hxx>
#include <GCPnts_AbscissaPoint.hxx>
#include <GProp_GProps.hxx>
#include <Geom_BSplineCurve.hxx>
#include <GeomAdaptor_Curve.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <gp_Circ.hxx>
#include <cstdio>
#include <vector>
typedef std::vector<gp_Pnt> Q; // three poles of a quadratic
static TopoDS_Wire split(const TopoDS_Wire& w)
{
  BRepBuilderAPI_MakeWire mw;
  for (TopExp_Explorer ex(w, TopAbs_EDGE); ex.More(); ex.Next())
  {
    double f, l;
    Handle(Geom_Curve) c = BRep_Tool::Curve(TopoDS::Edge(ex.Current()), f, l);
    GeomAdaptor_Curve a(c, f, l);
    const int ni = a.NbIntervals(GeomAbs_C2);
    NCollection_Array1<double> t(1, ni + 1);
    a.Intervals(t, GeomAbs_C2);
    double start = f;
    for (int i = 2; i <= ni; ++i)
    {
      gp_Vec nrm[2];
      double k[2];
      for (int side = 0; side < 2; ++side)
      {
        GeomAdaptor_Curve s(c, side ? t(i) : t(i - 1), side ? t(i + 1) : t(i));
        gp_Pnt p; gp_Vec d1, d2;
        s.D2(t(i), p, d1, d2);
        nrm[side] = (d1 ^ d2) ^ d1;
        k[side] = (d1 ^ d2).Magnitude() / std::pow(d1.Magnitude(), 3);
      }
      const double ang = (k[0] > 1e-9 && k[1] > 1e-9) ? nrm[0].Angle(nrm[1]) : -1;
      if (ang > 0.01 || (ang < 0 && (k[0] > 1e-9 || k[1] > 1e-9)))
      {
        mw.Add(BRepBuilderAPI_MakeEdge(c, start, t(i)).Edge());
        start = t(i);
      }
    }
    mw.Add(BRepBuilderAPI_MakeEdge(c, start, l).Edge());
  }
  return mw.Wire();
}
static TopoDS_Edge spline(const std::vector<Q>& q)
{
  const int n = (int)q.size();
  NCollection_Array1<gp_Pnt> P(1, 2 * n + 1);
  NCollection_Array1<double> K(1, n + 1);
  NCollection_Array1<int>    M(1, n + 1);
  P(1) = q[0][0];
  K(1) = 0; M(1) = 3;
  for (int i = 0; i < n; ++i)
  {
    P(2 + 2 * i) = q[i][1];
    P(3 + 2 * i) = q[i][2];
    K(i + 2) = i + 1; M(i + 2) = 2;
  }
  M(n + 1) = 3;
  return BRepBuilderAPI_MakeEdge(new Geom_BSplineCurve(P, K, M, 2)).Edge();
}
static void sweep(const char* name, const TopoDS_Wire& spine, const std::vector<Q>& q, bool square, bool frenet)
{
  double length = 0, curve = 0;
  for (const Q& s : q)
  {
    BRepAdaptor_Curve ac(spline({s}));
    length += GCPnts_AbscissaPoint::Length(ac, 1e-10);
  }
  gp_Pnt o = q[0][0];
  gp_Vec n(q[0][0], q[0][1]); n.Normalize();
  TopoDS_Wire section = BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(gp_Circ(gp_Ax2(o, gp_Dir(n)), 1.0)).Edge()).Wire();
  if (square)
  {
    gp_Vec x = n.Crossed(gp_Vec(0.3, 0.2, 1)).Normalized(), y = n.Crossed(x);
    section = BRepBuilderAPI_MakePolygon(o.Translated(x + y), o.Translated(-x + y), o.Translated(-x - y), o.Translated(x - y), true).Wire();
  }
  BRepOffsetAPI_MakePipeShell ps(spine);
  ps.SetMode(frenet);
  ps.Add(section, false, false);
  ps.Build();
  if (!ps.IsDone()) { printf("%s: not done\n", name); return; }
  const bool solidOk = ps.MakeSolid();
  GProp_GProps g;
  BRepGProp::VolumePropertiesGK(ps.Shape(), g, 1e-9);
  double worst = 0; int faces = 0;
  std::vector<BRepAdaptor_Curve*> gAc;
  for (const Q& s : q) gAc.push_back(new BRepAdaptor_Curve(spline({s})));
  for (TopExp_Explorer fx(ps.Shape(), TopAbs_FACE); fx.More(); fx.Next(), ++faces)
  {
    BRepAdaptor_Surface as(TopoDS::Face(fx.Current()));
    if (square || as.GetType() == GeomAbs_Plane) continue;
    for (int i = 0; i < 12; ++i)
      for (int j = 0; j <= 150; ++j)
      {
        gp_Pnt P = as.Value(as.FirstUParameter() + (as.LastUParameter() - as.FirstUParameter()) * i / 12,
                            as.FirstVParameter() + (as.LastVParameter() - as.FirstVParameter()) * j / 150);
        double best = 1e100;
        for (size_t e = 0; e < q.size(); ++e)
        {
          const Q& s = q[e];
          BRepAdaptor_Curve& ac = *gAc[e];
          Extrema_ExtPC ext(P, ac, 1e-12);
          if (ext.IsDone())
            for (int k = 1; k <= ext.NbExt(); ++k) best = std::min(best, ext.SquareDistance(k));
          best = std::min({best, P.SquareDistance(s[0]), P.SquareDistance(s[2])});
        }
        const double d = std::sqrt(best) - 1;
        if (std::abs(d) > std::abs(worst)) worst = d;
      }
  }
  printf("%-34s solid=%d valid=%d faces %d volume %.3e radius %.3e\n", name, solidOk,
         BRepCheck_Analyzer(ps.Shape()).IsValid(), faces, g.Mass() / ((square ? 4 : M_PI) * length) - 1, worst);
}
static void all(const char* what, const std::vector<Q>& q)
{
  printf("== %s\n", what);
  BRepBuilderAPI_MakeWire one(spline(q)), many;
  for (const Q& s : q) many.Add(spline({s}));
  for (int m = 1; m >= 0; --m)
    for (int sq = 0; sq < 2; ++sq)
    {
      printf("  %s %s\n", m ? "frenet" : "correctedFrenet", sq ? "square" : "circle");
      sweep("    edges", many.Wire(), q, sq, m);
      sweep("    one edge", one.Wire(), q, sq, m);
      sweep("    split", split(one.Wire()), q, sq, m);
    }
}
int main()
{
  setvbuf(stdout, nullptr, _IOLBF, 0);
  auto P = [](double x, double y, double z) { return gp_Pnt(x, y, z); };
  all("line, bend, line, bend", {{P(0,0,0),P(5,0,0),P(10,0,0)}, {P(10,0,0),P(15,0,0),P(15,5,0)},
    {P(15,5,0),P(15,10,0),P(15,15,0)}, {P(15,15,0),P(15,20,0),P(15,20,5)}, {P(15,20,5),P(15,20,10),P(15,20,15)}});
  all("planar S", {{P(0,0,0),P(10,0,0),P(10,10,0)}, {P(10,10,0),P(10,20,0),P(20,20,0)}});
  auto L = [&](gp_Pnt a, gp_Pnt b) { return Q{a, gp_Pnt((a.XYZ() + b.XYZ()) / 2), b}; };
  all("planar rounded rectangle", {L(P(5,0,0), P(25,0,0)), {P(25,0,0),P(30,0,0),P(30,5,0)}, L(P(30,5,0), P(30,15,0)),
    {P(30,15,0),P(30,20,0),P(25,20,0)}, L(P(25,20,0), P(5,20,0)), {P(5,20,0),P(0,20,0),P(0,15,0)}, L(P(0,15,0), P(0,5,0)),
    {P(0,5,0),P(0,0,0),P(5,0,0)}});
}
