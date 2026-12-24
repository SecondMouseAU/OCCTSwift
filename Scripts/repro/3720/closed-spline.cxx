// #3720: the reported closed spline spine with sections turned once round.
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeVertex.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepExtrema_DistShapeShape.hxx>
#include <BRepOffsetAPI_MakePipeShell.hxx>
#include <BRepGProp.hxx>
#include <GProp_GProps.hxx>
#include <GeomAPI_Interpolate.hxx>
#include <Geom_BSplineCurve.hxx>
#include <NCollection_HArray1.hxx>
#include <TopExp_Explorer.hxx>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <vector>
static occ::handle<Geom_BSplineCurve> gCurve;
static std::vector<gp_Pnt> corners(double u, double turns)
{
  const double f = gCurve->FirstParameter(), l = gCurve->LastParameter();
  gp_Pnt p; gp_Vec t; gCurve->D1(f + u * (l - f), p, t); t.Normalize();
  gp_Vec side = gp_Vec(0, 0, 1).Crossed(t), up(0, 0, 1);
  const double a = 2 * M_PI * u * turns;
  static const double c[4][2] = {{-1, -0.5}, {1, -0.5}, {1, 0.5}, {-1, 0.5}};
  std::vector<gp_Pnt> r;
  for (auto& q : c)
    r.push_back(p.Translated(side * (cos(a) * q[0] - sin(a) * q[1]) + up * (sin(a) * q[0] + cos(a) * q[1])));
  return r;
}
int main()
{
  occ::handle<NCollection_HArray1<gp_Pnt>> pts = new NCollection_HArray1<gp_Pnt>(1, 8);
  for (int i = 0; i < 8; i++) { double a = i / 8.0 * 2 * M_PI, r = 12 + 3 * cos(2 * a); pts->SetValue(i + 1, gp_Pnt(r * cos(a), r * sin(a), 0)); }
  GeomAPI_Interpolate interp(pts, true, 1e-7); interp.Perform(); gCurve = interp.Curve();
  TopoDS_Wire spine = BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(gCurve).Edge()).Wire();
  for (double turns : {0.0, 1.0})
    for (int count : {8, 64, 128})
    {
      BRepOffsetAPI_MakePipeShell pipe(spine);
      pipe.SetMode(gp_Dir(0, 0, 1));
      for (int k = 0; k < count; k++)
      {
        auto c = corners(double(k) / count, turns);
        BRepBuilderAPI_MakePolygon poly(c[0], c[1], c[2], c[3], true);
        pipe.Add(poly.Wire(), false, false);
      }
      bool ok = false;
      try { pipe.Build(); ok = pipe.IsDone(); } catch (...) { ok = false; }
      if (!ok) { printf("turns %.0f count %3d  NOT DONE\n", turns, count); continue; }
      bool solid = pipe.MakeSolid();
      TopoDS_Shape s = pipe.Shape();
      double worst = 0; int nf = 0;
      for (TopExp_Explorer e(s, TopAbs_FACE); e.More(); e.Next()) nf++;
      for (int k : {1, 13, 24, 35, 52, 60})
        for (auto& c : corners(double(k * count / 64) / count, turns))
        {
          BRepExtrema_DistShapeShape d(BRepBuilderAPI_MakeVertex(c).Vertex(), s);
          worst = std::max(worst, d.Value());
        }
      GProp_GProps g; BRepGProp::VolumeProperties(s, g);
      printf("turns %.0f count %3d  solid %d valid %d faces %d volume %.4f worst miss %.3g\n", turns, count, solid, (int)BRepCheck_Analyzer(s).IsValid(), nf, g.Mass(), worst);
    }
}
