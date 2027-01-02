// Fillets of many kinds of solid, and of posts on a sphere with its seam at, near and away from
// their corners, each measured against the volume bound the bridge applies (check.h, run.sh).
#include "check.h"
#include <BRepAlgoAPI_Common.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeCone.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRepPrimAPI_MakeSphere.hxx>
#include <BRepPrimAPI_MakeTorus.hxx>
#include <Standard_Version.hxx>
#include <algorithm>
#include <cstdio>
#include <functional>
#include <string>

typedef std::function<bool(const TopoDS_Edge&, const BRepAdaptor_Curve&, const gp_Pnt&)> Pick;

static double volume(const TopoDS_Shape& s)
{
  GProp_GProps g;
  BRepGProp::VolumeProperties(s, g, 1e-10);
  return g.Mass();
}

static std::vector<TopoDS_Edge> edgesOf(const TopoDS_Shape& s, const Pick& pick)
{
  TopTools_IndexedMapOfShape map;
  TopExp::MapShapes(s, TopAbs_EDGE, map);
  std::vector<TopoDS_Edge> out;
  for (int i = 1; i <= map.Extent(); ++i)
  {
    const TopoDS_Edge& e = TopoDS::Edge(map(i));
    if (BRep_Tool::Degenerated(e))
      continue;
    BRepAdaptor_Curve c(e);
    gp_Pnt            mid = c.Value(0.5 * (c.FirstParameter() + c.LastParameter()));
    if (pick(e, c, mid))
      out.push_back(e);
  }
  return out;
}

static int nCases = 0, nDone = 0, nOver = 0;
static double worstSound = 0;

// r2 < 0: constant radius r1. Otherwise the radius runs from r1 to r2 along each edge.
static void run(const std::string& name, const TopoDS_Shape& solid,
                const std::vector<TopoDS_Edge>& edges, double r1, double r2 = -1)
{
  ++nCases;
  if (edges.empty())
  {
    std::printf("%-66s NO EDGES\n", name.c_str());
    return;
  }
  try
  {
    BRepFilletAPI_MakeFillet mk(solid);
    for (const TopoDS_Edge& e : edges)
      if (mk.Contour(e) == 0)
      {
        if (r2 < 0)
          mk.Add(r1, e);
        else
          mk.Add(r1, r2, e);
      }
    FilletSpan span = filletSpan(mk);
    mk.Build();
    if (!mk.IsDone())
    {
      std::printf("%-66s not done\n", name.c_str());
      return;
    }
    ++nDone;
    const TopoDS_Shape out   = mk.Shape();
    const bool         valid = BRepCheck_Analyzer(out).IsValid();
    const double       v0 = volume(solid), dv = volume(out) - v0;
    const double       reach = filletReach(mk, span, out);
    const double       bound = reach < 0 ? -1 : filletVolumeBound(span, reach);
    const double       tol   = std::max({BRep_Tool::MaxTolerance(out, TopAbs_VERTEX),
                                         BRep_Tool::MaxTolerance(out, TopAbs_EDGE),
                                         BRep_Tool::MaxTolerance(out, TopAbs_FACE)});
    TopTools_IndexedMapOfShape faces;
    TopExp::MapShapes(out, TopAbs_FACE, faces);
    const double ratio = bound > 0 ? std::abs(dv) / bound : -1;
    const double unresolved = kBlendVolumeResolution * (std::abs(v0) + std::abs(v0 + dv));
    const bool   over       = bound > 0 && std::abs(dv) > bound + unresolved;
    if (over)
      ++nOver;
    else if (valid && ratio > worstSound)
      worstSound = ratio;
    std::printf("%-66s valid %d faces %3d V %12.4f dV %+14.6f reach %8.4f L %9.4f c %2d bound %12.4f ratio %9.5f tol %.1e %s\n",
                name.c_str(), (int)valid, faces.Extent(), v0, dv, reach, span.length,
                (int)span.contours.size(), bound, ratio, tol, over ? "REFUSED" : "");
  }
  catch (const Standard_Failure& f)
  {
    std::printf("%-66s threw %s\n", name.c_str(), f.what());
  }
}

static std::string nm(const char* fmt, double a = 0, double b = 0, double c = 0)
{
  char buf[128];
  std::snprintf(buf, sizeof(buf), fmt, a, b, c);
  return buf;
}

static const Pick kAll = [](const TopoDS_Edge&, const BRepAdaptor_Curve&, const gp_Pnt&) { return true; };

static TopoDS_Shape polyPrism(const std::vector<gp_Pnt>& pts, const gp_Vec& up)
{
  BRepBuilderAPI_MakePolygon poly;
  for (const gp_Pnt& p : pts)
    poly.Add(p);
  poly.Close();
  return BRepPrimAPI_MakePrism(BRepBuilderAPI_MakeFace(poly.Wire(), true).Face(), up).Shape();
}

static const double R = 20.0;
static std::vector<TopoDS_Edge> rootEdges(const TopoDS_Shape& s)
{
  return edgesOf(s, [](const TopoDS_Edge&, const BRepAdaptor_Curve& c, const gp_Pnt&) {
    bool on = true;
    for (int i = 0; i <= 4; ++i)
    {
      gp_Pnt p = c.Value(c.FirstParameter() + i * (c.LastParameter() - c.FirstParameter()) / 4);
      on       = on && std::abs(p.Distance(gp::Origin()) - R) < 1e-6 && p.Z() > 1.0;
    }
    return on;
  });
}

static TopoDS_Shape ngonOnSphere(int n, double h, double turn)
{
  std::vector<gp_Pnt> pts;
  const double        rc = h / std::cos(M_PI / n);
  for (int i = 0; i < n; ++i)
  {
    double a = (2 * i + 1) * M_PI / n + turn;
    pts.push_back(gp_Pnt(rc * std::cos(a), rc * std::sin(a), 0));
  }
  return BRepAlgoAPI_Fuse(BRepPrimAPI_MakeSphere(R).Shape(), polyPrism(pts, gp_Vec(0, 0, 35))).Shape();
}

static TopoDS_Shape rectOnSphere(double theta, double turn)
{
  const double s1 = 9, s2 = 11;
  gp_Pnt       c(7, 0, 0);
  auto dir = [](double d) { return gp_Vec(std::cos(d * M_PI / 180), std::sin(d * M_PI / 180), 0); };
  gp_Vec e1 = dir(180 - theta) * s1, e2 = dir(270 - theta) * s2;
  std::vector<gp_Pnt> pts;
  for (gp_Pnt p : {c, c.Translated(e1), c.Translated(e1 + e2), c.Translated(e2)})
  {
    gp_Trsf t;
    t.SetRotation(gp::OZ(), turn * M_PI / 180);
    pts.push_back(p.Transformed(t));
  }
  return BRepAlgoAPI_Fuse(BRepPrimAPI_MakeSphere(R).Shape(), polyPrism(pts, gp_Vec(0, 0, 35))).Shape();
}

int main(int argc, char** argv)
{
  const bool spheresOnly = argc > 1 && std::string(argv[1]) == "spheres";
  std::printf("OCCT %s\n", OCC_VERSION_COMPLETE);
  if (!spheresOnly)
  {
  // --- boxes
  TopoDS_Shape box = BRepPrimAPI_MakeBox(10, 20, 30).Shape();
  for (double r : {0.25, 0.5, 1., 2., 3., 4., 4.5, 4.9, 4.99})
    run(nm("box 10x20x30, all 12 edges, r %g", r), box, edgesOf(box, kAll), r);
  {
    std::vector<TopoDS_Edge> all = edgesOf(box, kAll);
    for (size_t i = 0; i < all.size(); ++i)
      for (double r : {1., 4., 9.})
        run(nm("box, edge %g alone, r %g", (double)i, r), box, {all[i]}, r);
    for (size_t i = 0; i < all.size(); ++i)
      run(nm("box, edge %g alone, r 1 to 3", (double)i), box, {all[i]}, 1, 3);
    for (size_t i = 0; i + 1 < all.size(); i += 2)
      run(nm("box, edges %g and %g, r 2", (double)i, (double)i + 1), box, {all[i], all[i + 1]}, 2);
  }
  for (double r : {1., 3., 4.5, 4.99})
    run(nm("box, the 4 edges of the top face, r %g", r), box,
        edgesOf(box, [](const TopoDS_Edge&, const BRepAdaptor_Curve&, const gp_Pnt& m) { return std::abs(m.Z() - 30) < 1e-9; }), r);
  for (double r : {1., 3., 4.5})
    run(nm("box, the 4 vertical edges, r %g", r), box,
        edgesOf(box, [](const TopoDS_Edge&, const BRepAdaptor_Curve&, const gp_Pnt& m) { return std::abs(m.Z() - 15) < 1e-9; }), r);
  for (double r : {1., 3., 4.5})
    run(nm("box, 3 edges at the origin corner, r %g", r), box,
        edgesOf(box, [](const TopoDS_Edge&, const BRepAdaptor_Curve& c, const gp_Pnt&) {
          return c.Value(c.FirstParameter()).Distance(gp::Origin()) < 1e-9 || c.Value(c.LastParameter()).Distance(gp::Origin()) < 1e-9; }), r);
  run("box, the 4 vertical edges, r 1 to 3", box,
      edgesOf(box, [](const TopoDS_Edge&, const BRepAdaptor_Curve&, const gp_Pnt& m) { return std::abs(m.Z() - 15) < 1e-9; }), 1, 3);
  run("box, all 12 edges, r 0.5 to 1.5", box, edgesOf(box, kAll), 0.5, 1.5);
  TopoDS_Shape plate = BRepPrimAPI_MakeBox(40, 40, 2).Shape();
  for (double r : {0.25, 0.5, 0.9, 0.99})
    run(nm("plate 40x40x2, all edges, r %g", r), plate, edgesOf(plate, kAll), r);
  TopoDS_Shape cube = BRepPrimAPI_MakeBox(1000, 1000, 1000).Shape();
  for (double r : {1., 100., 400.})
    run(nm("cube 1000, all edges, r %g", r), cube, edgesOf(cube, kAll), r);
  TopoDS_Shape tiny = BRepPrimAPI_MakeBox(0.01, 0.01, 0.01).Shape();
  run("cube 0.01, all edges, r 0.002", tiny, edgesOf(tiny, kAll), 0.002);

  // --- cylinders, cones
  TopoDS_Shape cyl = BRepPrimAPI_MakeCylinder(10, 20).Shape();
  const Pick   circles = [](const TopoDS_Edge&, const BRepAdaptor_Curve& c, const gp_Pnt&) { return c.GetType() == GeomAbs_Circle; };
  for (double r : {0.5, 1., 3., 6., 9., 9.9})
  {
    run(nm("cylinder R10 H20, top rim, r %g", r), cyl,
        edgesOf(cyl, [](const TopoDS_Edge&, const BRepAdaptor_Curve& c, const gp_Pnt& m) { return c.GetType() == GeomAbs_Circle && m.Z() > 10; }), r);
    run(nm("cylinder R10 H20, both rims, r %g", r), cyl, edgesOf(cyl, circles), r);
  }
  run("cylinder, top rim, r 1 to 3", cyl,
      edgesOf(cyl, [](const TopoDS_Edge&, const BRepAdaptor_Curve& c, const gp_Pnt& m) { return c.GetType() == GeomAbs_Circle && m.Z() > 10; }), 1, 3);
  TopoDS_Shape pin = BRepPrimAPI_MakeCylinder(1, 50).Shape();
  for (double r : {0.2, 0.9})
    run(nm("pin R1 H50, both rims, r %g", r), pin, edgesOf(pin, circles), r);
  TopoDS_Shape cone = BRepPrimAPI_MakeCone(10, 5, 12).Shape();
  for (double r : {0.5, 1., 2., 4.})
    run(nm("cone 10 to 5, H12, both rims, r %g", r), cone, edgesOf(cone, circles), r);
  TopoDS_Shape cone2 = BRepPrimAPI_MakeCone(3, 12, 6).Shape();
  for (double r : {0.5, 1., 2.})
    run(nm("cone 3 to 12, H6, both rims, r %g", r), cone2, edgesOf(cone2, circles), r);
  TopoDS_Shape sector = BRepPrimAPI_MakeCylinder(10, 20, M_PI / 2).Shape();
  for (double r : {0.5, 2.})
    run(nm("quarter cylinder, all edges, r %g", r), sector, edgesOf(sector, kAll), r);

  // --- spheres and tori cut by planes
  TopoDS_Shape half = BRepAlgoAPI_Common(BRepPrimAPI_MakeSphere(R).Shape(),
                                         BRepPrimAPI_MakeBox(gp_Pnt(-30, -30, 0), gp_Pnt(30, 30, 30)).Shape()).Shape();
  for (double r : {0.5, 1., 3., 6., 10.})
    run(nm("hemisphere R20, rim, r %g", r), half, edgesOf(half, circles), r);
  TopoDS_Shape capS = BRepAlgoAPI_Common(BRepPrimAPI_MakeSphere(R).Shape(),
                                         BRepPrimAPI_MakeBox(gp_Pnt(-30, -30, 12), gp_Pnt(30, 30, 30)).Shape()).Shape();
  for (double r : {0.5, 1., 2.})
    run(nm("sphere cap above z 12, rim, r %g", r), capS, edgesOf(capS, circles), r);
  TopoDS_Shape slab = BRepAlgoAPI_Common(BRepPrimAPI_MakeSphere(R).Shape(),
                                         BRepPrimAPI_MakeBox(gp_Pnt(-30, -30, -8), gp_Pnt(30, 30, 8)).Shape()).Shape();
  for (double r : {1., 3.})
    run(nm("sphere slab, both rims, r %g", r), slab, edgesOf(slab, circles), r);
  TopoDS_Shape octant = BRepAlgoAPI_Common(BRepPrimAPI_MakeSphere(R).Shape(),
                                           BRepPrimAPI_MakeBox(gp_Pnt(0, 0, 0), gp_Pnt(30, 30, 30)).Shape()).Shape();
  for (double r : {1., 3.})
    run(nm("sphere octant, all edges, r %g", r), octant, edgesOf(octant, kAll), r);
  TopoDS_Shape halfTorus = BRepAlgoAPI_Common(BRepPrimAPI_MakeTorus(15, 5).Shape(),
                                              BRepPrimAPI_MakeBox(gp_Pnt(-30, 0, -10), gp_Pnt(30, 30, 10)).Shape()).Shape();
  for (double r : {0.5, 1., 2., 4.})
    run(nm("half torus 15/5, end rims, r %g", r), halfTorus, edgesOf(halfTorus, kAll), r);
  TopoDS_Shape flatTorus = BRepAlgoAPI_Common(BRepPrimAPI_MakeTorus(15, 5).Shape(),
                                              BRepPrimAPI_MakeBox(gp_Pnt(-30, -30, -2), gp_Pnt(30, 30, 2)).Shape()).Shape();
  for (double r : {0.5, 1., 1.9})
    run(nm("torus slab 15/5 |z|<2, all edges, r %g", r), flatTorus, edgesOf(flatTorus, kAll), r);
  TopoDS_Shape torusSeg = BRepPrimAPI_MakeTorus(15, 5, M_PI / 2).Shape();
  for (double r : {0.5, 2.})
    run(nm("quarter torus, end rims, r %g", r), torusSeg, edgesOf(torusSeg, kAll), r);

  // --- concave and mixed
  TopoDS_Shape ell = BRepAlgoAPI_Cut(BRepPrimAPI_MakeBox(30, 30, 10).Shape(),
                                     BRepPrimAPI_MakeBox(gp_Pnt(15, 15, -1), gp_Pnt(31, 31, 11)).Shape()).Shape();
  const Pick inner = [](const TopoDS_Edge&, const BRepAdaptor_Curve&, const gp_Pnt& m) { return std::abs(m.X() - 15) < 1e-9 && std::abs(m.Y() - 15) < 1e-9; };
  for (double r : {1., 3., 5., 10., 14.})
    run(nm("L bracket, the concave edge, r %g", r), ell, edgesOf(ell, inner), r);
  for (double r : {1., 3., 5.})
  {
    run(nm("L bracket, all 6 vertical edges, r %g", r), ell,
        edgesOf(ell, [](const TopoDS_Edge&, const BRepAdaptor_Curve&, const gp_Pnt& m) { return std::abs(m.Z() - 5) < 1e-9; }), r);
    run(nm("L bracket, top outline, r %g", r), ell,
        edgesOf(ell, [](const TopoDS_Edge&, const BRepAdaptor_Curve&, const gp_Pnt& m) { return std::abs(m.Z() - 10) < 1e-9; }), r);
  }
  for (double r : {0.5, 1., 2.})
    run(nm("L bracket, all edges, r %g", r), ell, edgesOf(ell, kAll), r);
  run("L bracket, the concave edge, r 1 to 4", ell, edgesOf(ell, inner), 1, 4);
  TopoDS_Shape step = BRepAlgoAPI_Fuse(BRepPrimAPI_MakeBox(40, 40, 10).Shape(),
                                       BRepPrimAPI_MakeBox(gp_Pnt(10, 10, 10), gp_Pnt(30, 30, 25)).Shape()).Shape();
  const Pick foot = [](const TopoDS_Edge&, const BRepAdaptor_Curve& c, const gp_Pnt& m) {
    return std::abs(m.Z() - 10) < 1e-9 && m.X() > 5 && m.X() < 35 && m.Y() > 5 && m.Y() < 35; };
  for (double r : {0.5, 2., 5., 9.})
    run(nm("boss on a plate, the 4 foot edges, r %g", r), step, edgesOf(step, foot), r);
  for (double r : {0.5, 2., 4.})
    run(nm("boss on a plate, all edges, r %g", r), step, edgesOf(step, kAll), r);
  TopoDS_Shape pocket = BRepAlgoAPI_Cut(BRepPrimAPI_MakeBox(40, 40, 20).Shape(),
                                        BRepPrimAPI_MakeBox(gp_Pnt(10, 10, 8), gp_Pnt(30, 30, 21)).Shape()).Shape();
  for (double r : {0.5, 2., 5.})
  {
    run(nm("pocket, floor edges, r %g", r), pocket,
        edgesOf(pocket, [](const TopoDS_Edge&, const BRepAdaptor_Curve&, const gp_Pnt& m) { return std::abs(m.Z() - 8) < 1e-9; }), r);
    run(nm("pocket, its 4 vertical edges, r %g", r), pocket,
        edgesOf(pocket, [](const TopoDS_Edge&, const BRepAdaptor_Curve&, const gp_Pnt& m) { return std::abs(m.Z() - 14) < 1e-9 && m.X() > 5 && m.X() < 35 && m.Y() > 5 && m.Y() < 35; }), r);
    run(nm("pocket, mouth edges, r %g", r), pocket,
        edgesOf(pocket, [](const TopoDS_Edge&, const BRepAdaptor_Curve&, const gp_Pnt& m) { return std::abs(m.Z() - 20) < 1e-9 && m.X() > 5 && m.X() < 35 && m.Y() > 5 && m.Y() < 35; }), r);
  }
  TopoDS_Shape base = BRepPrimAPI_MakeBox(gp_Pnt(-20, -20, -10), gp_Pnt(20, 20, 0)).Shape();
  for (double a : {1., 3., 6.})
  {
    TopoDS_Shape post = BRepAlgoAPI_Fuse(base, BRepPrimAPI_MakeCylinder(a, 15).Shape()).Shape();
    const Pick   rootC = [](const TopoDS_Edge&, const BRepAdaptor_Curve& c, const gp_Pnt& m) { return c.GetType() == GeomAbs_Circle && std::abs(m.Z()) < 1e-9; };
    for (double r : {0.5, 1., 3., 6.})
      run(nm("round post a %g on a plate, root, r %g", a, r), post, edgesOf(post, rootC), r);
    run(nm("round post a %g on a plate, root and top, r 0.5", a), post, edgesOf(post, circles), 0.5);
    TopoDS_Shape hole = BRepAlgoAPI_Cut(base, BRepPrimAPI_MakeCylinder(gp_Ax2(gp_Pnt(0, 0, -11), gp::DZ()), a, 12).Shape()).Shape();
    for (double r : {0.5, 1., 2.})
      run(nm("hole a %g in a plate, both rims, r %g", a, r), hole, edgesOf(hole, circles), r);
  }
  TopoDS_Shape dimple = BRepAlgoAPI_Cut(base, BRepPrimAPI_MakeSphere(gp_Pnt(0, 0, 4), 8).Shape()).Shape();
  for (double r : {0.5, 1., 2.})
    run(nm("spherical dimple in a plate, rim, r %g", r), dimple, edgesOf(dimple, circles), r);
  TopoDS_Shape bump = BRepAlgoAPI_Fuse(base, BRepPrimAPI_MakeSphere(gp_Pnt(0, 0, 3), 8).Shape()).Shape();
  for (double r : {0.5, 1., 3.})
    run(nm("spherical bump on a plate, root, r %g", r), bump,
        edgesOf(bump, [](const TopoDS_Edge&, const BRepAdaptor_Curve& c, const gp_Pnt& m) { return c.GetType() == GeomAbs_Circle && std::abs(m.Z()) < 1e-9; }), r);
  TopoDS_Shape bump2 = BRepAlgoAPI_Fuse(base, BRepPrimAPI_MakeSphere(gp_Pnt(0, 0, 0.9), 1).Shape()).Shape();
  for (double r : {0.2, 1., 2., 4.})
    run(nm("small near-full sphere on a plate, root, r %g", r), bump2,
        edgesOf(bump2, [](const TopoDS_Edge&, const BRepAdaptor_Curve& c, const gp_Pnt& m) { return c.GetType() == GeomAbs_Circle && std::abs(m.Z()) < 1e-9; }), r);

  // --- dihedral angles other than a right angle
  for (double deg : {15., 30., 60., 90., 120., 150., 170.})
  {
    const double a = deg * M_PI / 180;
    // triangle with the angle `deg` at the origin, sides 40
    TopoDS_Shape wedge = polyPrism({gp_Pnt(0, 0, 0), gp_Pnt(40, 0, 0), gp_Pnt(40 * std::cos(a), 40 * std::sin(a), 0)}, gp_Vec(0, 0, 25));
    const Pick apex = [](const TopoDS_Edge&, const BRepAdaptor_Curve&, const gp_Pnt& m) { return std::hypot(m.X(), m.Y()) < 1e-9; };
    for (double r : {0.5, 1., 2.})
      run(nm("wedge of %g degrees, the apex edge, r %g", deg, r), wedge, edgesOf(wedge, apex), r);
    run(nm("wedge of %g degrees, all edges, r 0.5", deg), wedge, edgesOf(wedge, kAll), 0.5);
  }
  for (double deg : {210., 240., 300., 330.})
  {
    // a groove cut into a block: the edge at the origin is concave, with `deg` of solid round it
    const double g = (360 - deg) * M_PI / 360;
    TopoDS_Shape notch = BRepAlgoAPI_Cut(BRepPrimAPI_MakeBox(gp_Pnt(-40, -40, 0), gp_Pnt(40, 40, 25)).Shape(),
                                         polyPrism({gp_Pnt(0, 0, -1), gp_Pnt(100 * std::cos(g), -100 * std::sin(g), -1),
                                                    gp_Pnt(100 * std::cos(g), 100 * std::sin(g), -1)}, gp_Vec(0, 0, 27))).Shape();
    const Pick apex = [](const TopoDS_Edge&, const BRepAdaptor_Curve&, const gp_Pnt& m) { return std::hypot(m.X(), m.Y()) < 1e-9; };
    for (double r : {0.5, 2.})
      run(nm("groove leaving %g degrees of solid, its floor edge, r %g", deg, r), notch, edgesOf(notch, apex), r);
  }
  for (int n : {3, 5, 6, 8})
  {
    std::vector<gp_Pnt> pts;
    for (int i = 0; i < n; ++i)
      pts.push_back(gp_Pnt(10 * std::cos(2 * M_PI * i / n), 10 * std::sin(2 * M_PI * i / n), 0));
    TopoDS_Shape prism = polyPrism(pts, gp_Vec(0, 0, 15));
    for (double r : {0.5, 1., 2.})
    {
      run(nm("%g-gon prism, vertical edges, r %g", n, r), prism,
          edgesOf(prism, [](const TopoDS_Edge&, const BRepAdaptor_Curve&, const gp_Pnt& m) { return std::abs(m.Z() - 7.5) < 1e-9; }), r);
      run(nm("%g-gon prism, all edges, r %g", n, r), prism, edgesOf(prism, kAll), r);
    }
  }
  // --- curved against curved
  TopoDS_Shape tee = BRepAlgoAPI_Fuse(BRepPrimAPI_MakeCylinder(gp_Ax2(gp_Pnt(-30, 0, 0), gp::DX()), 10, 60).Shape(),
                                      BRepPrimAPI_MakeCylinder(6, 25).Shape()).Shape();
  for (double r : {0.5, 1., 2.})
    run(nm("tee of two cylinders, the joint, r %g", r), tee,
        edgesOf(tee, [](const TopoDS_Edge&, const BRepAdaptor_Curve& c, const gp_Pnt&) { return c.GetType() != GeomAbs_Circle && c.GetType() != GeomAbs_Line; }), r);
  TopoDS_Shape cross = BRepAlgoAPI_Fuse(BRepPrimAPI_MakeCylinder(gp_Ax2(gp_Pnt(-30, 0, 0), gp::DX()), 10, 60).Shape(),
                                        BRepPrimAPI_MakeBox(gp_Pnt(-4, -4, 0), gp_Pnt(4, 4, 25)).Shape()).Shape();
  for (double r : {0.5, 1., 2.})
    run(nm("square post on a cylinder, root, r %g", r), cross,
        edgesOf(cross, [](const TopoDS_Edge&, const BRepAdaptor_Curve& c, const gp_Pnt& m) { return std::abs(std::hypot(m.Y(), m.Z()) - 10) < 1e-6 && m.Z() > 0 && std::abs(m.X()) < 5 && std::abs(m.Y()) < 5; }), r);
  TopoDS_Shape coneP = BRepAlgoAPI_Fuse(BRepPrimAPI_MakeCone(20, 8, 30).Shape(),
                                        BRepPrimAPI_MakeBox(gp_Pnt(-3, -3, 5), gp_Pnt(40, 3, 11)).Shape()).Shape();
  for (double r : {0.5, 1.})
    run(nm("bar through a cone, root, r %g", r), coneP,
        edgesOf(coneP, [](const TopoDS_Edge&, const BRepAdaptor_Curve& c, const gp_Pnt& m) { double rc = 20 - 12.0 * m.Z() / 30; return std::abs(std::hypot(m.X(), m.Y()) - rc) < 1e-6 && m.Z() > 4.9 && m.Z() < 11.1 && m.X() > 0 && c.GetType() != GeomAbs_Circle ? true : (std::abs(std::hypot(m.X(), m.Y()) - rc) < 1e-6 && m.Z() > 4.9 && m.Z() < 11.1 && m.X() > 0 && std::abs(m.Y()) < 3.1); }), r);
  }

  // --- posts on a sphere
  {
    TopoDS_Shape u = BRepAlgoAPI_Fuse(BRepPrimAPI_MakeSphere(R).Shape(), BRepPrimAPI_MakeCylinder(6, 35).Shape()).Shape();
    for (double r : {1., 3.})
      run(nm("sphere and coaxial cylinder, root, r %g", r), u, rootEdges(u), r);
  }
  for (int n : {3, 4, 5, 6})
    for (double frac : {0., 0.25, 0.5, 0.9, 1.})
      for (double r : {1., 2.})
      {
        TopoDS_Shape u = ngonOnSphere(n, n == 4 ? 5.0 : 6 * std::cos(M_PI / n), frac * M_PI / n);
        run(nm("%g-gon post on a sphere, turned %g of the way to the seam, r %g", n, frac, r), u, rootEdges(u), r);
      }
  for (double theta : {10., 30., 45., 60., 80.})
    for (double turn : {-13., -5., 0., 2., 5., 13., 20., 40.})
      for (double r : {1., 2.})
      {
        TopoDS_Shape u = rectOnSphere(theta, turn);
        run(nm("rect post on a sphere, theta %g turn %g, r %g", theta, turn, r), u, rootEdges(u), r);
      }
  std::printf("cases %d, done %d, over the bound %d, largest ratio among the rest that are valid %.5f\n",
              nCases, nDone, nOver, worstSound);
  return 0;
}
