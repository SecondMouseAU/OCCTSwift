// The spine, profile and auxiliary spine of #3684, built the way the issue's Swift builds them.
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <GeomAPI_Interpolate.hxx>
#include <Geom_BSplineCurve.hxx>
#include <TColgp_HArray1OfPnt.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Wire.hxx>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

struct Sweep
{
  Handle(Geom_BSplineCurve) path;
  TopoDS_Wire               spine, profile, guide;
};

static Handle(Geom_BSplineCurve) interpolate(const std::vector<gp_Pnt>& p)
{
  Handle(TColgp_HArray1OfPnt) h = new TColgp_HArray1OfPnt(1, (int)p.size());
  for (size_t i = 0; i < p.size(); ++i)
    h->SetValue((int)i + 1, p[i]);
  GeomAPI_Interpolate it(h, true, 1e-6);
  it.Perform();
  return it.Curve();
}

static gp_Vec sideOf(const gp_Vec& tangent)
{
  gp_Vec s = gp_Vec(0, 0, 1).Crossed(tangent);
  s.Normalize();
  return s;
}

static Sweep makeSweep()
{
  Sweep               w;
  std::vector<gp_Pnt> pts;
  for (int i = 0; i < 8; ++i)
  {
    const double a = i / 8.0 * 2 * M_PI;
    pts.push_back(gp_Pnt(12 * cos(a), 12 * sin(a), 3 * sin(2 * a)));
  }
  w.path          = interpolate(pts);
  const double f  = w.path->FirstParameter();
  const double l  = w.path->LastParameter();
  auto         at = [&](double u, gp_Pnt& p, gp_Vec& t) {
    w.path->D1(f + (l - f) * u, p, t);
    t.Normalize();
  };
  gp_Pnt p0;
  gp_Vec t0;
  at(0, p0, t0);
  const gp_Vec            x        = sideOf(t0);
  const gp_Vec            y        = t0.Crossed(x);
  const double            sq[4][2] = {{2, 2}, {-2, 2}, {-2, -2}, {2, -2}};
  BRepBuilderAPI_MakePolygon poly;
  for (const auto& s : sq)
    poly.Add(p0.Translated(x * s[0] + y * s[1]));
  poly.Close();
  std::vector<gp_Pnt> g;
  for (int i = 0; i < 64; ++i)
  {
    gp_Pnt p;
    gp_Vec t;
    at(i / 64.0, p, t);
    g.push_back(p.Translated(sideOf(t) * 3));
  }
  w.spine   = BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(w.path).Edge()).Wire();
  w.profile = poly.Wire();
  w.guide   = BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(interpolate(g)).Edge()).Wire();
  return w;
}
