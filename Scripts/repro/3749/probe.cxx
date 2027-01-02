// #3749: fillet corner on a sphere's seam. Posts fused with a sphere, root edges filleted, each
// compared with the exact mitred volume. The first cases are the sphere/cylinder pair of #3748,
// kept as an unaffected control.
#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepAlgoAPI_Common.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepClass_FaceClassifier.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRepPrimAPI_MakeSphere.hxx>
#include <BRepTools.hxx>
#include <BRep_Tool.hxx>
#include <GProp_GProps.hxx>
#include <Standard_Version.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <vector>

static const double R = 20.0;

static double volume(const TopoDS_Shape& s)
{
  GProp_GProps g;
  BRepGProp::VolumeProperties(s, g, 1e-10);
  return g.Mass();
}

static const char* typeName(GeomAbs_SurfaceType t)
{
  switch (t)
  {
    case GeomAbs_Plane: return "plane";
    case GeomAbs_Cylinder: return "cylinder";
    case GeomAbs_Sphere: return "sphere";
    case GeomAbs_Torus: return "torus";
    case GeomAbs_BSplineSurface: return "bspline";
    default: return "other";
  }
}

// Edges both of whose ends and middle lie on the sphere, above the equator.
static std::vector<TopoDS_Edge> rootEdges(const TopoDS_Shape& s)
{
  std::vector<TopoDS_Edge> out;
  for (TopExp_Explorer ex(s, TopAbs_EDGE); ex.More(); ex.Next())
  {
    const TopoDS_Edge& e = TopoDS::Edge(ex.Current());
    if (BRep_Tool::Degenerated(e))
      continue;
    BRepAdaptor_Curve c(e);
    bool              on = true;
    for (int i = 0; i <= 4; ++i)
    {
      gp_Pnt p = c.Value(c.FirstParameter() + i * (c.LastParameter() - c.FirstParameter()) / 4);
      on       = on && std::abs(p.Distance(gp::Origin()) - R) < 1e-6 && p.Z() > 1.0;
    }
    bool seen = false;
    for (const TopoDS_Edge& o : out)
      seen = seen || o.IsSame(e);
    if (on && !seen)
      out.push_back(e);
  }
  return out;
}

// A torus about theAxis (unit, through theCentre).
struct Torus
{
  gp_Pnt centre;
  gp_Dir axis;
  double major, minor;
  double distance(const gp_Pnt& p) const
  {
    gp_Vec v(centre, p);
    double h   = v.Dot(gp_Vec(axis));
    double rho = std::sqrt(std::max(0.0, v.SquareMagnitude() - h * h));
    return std::abs(std::hypot(rho - major, h) - minor);
  }
};

// Exact added volume for a regular n-gon post of apothem h: each face's torus fillet,
// mitred with its neighbours in the bisector planes. One sector, times n.
static double mitred(int n, double h, double r)
{
  const double M  = std::sqrt((R + r) * (R + r) - (h + r) * (h + r));
  const double x1 = (h + r) * R / (R + r); // the sphere contact
  const double t  = std::tan(M_PI / n);
  auto prim       = [](double a, double y) {
    y = std::min(y, a);
    return 0.5 * (y * std::sqrt(std::max(0.0, a * a - y * y)) + a * a * std::asin(y / a));
  };
  const int N   = 200000;
  double    sum = 0;
  // cosine spacing resolves the square-root ends
  for (int i = 0; i < N; ++i)
  {
    double s  = M_PI * (i + 0.5) / N;
    double x  = h + (x1 - h) * 0.5 * (1 - std::cos(s));
    double dx = (x1 - h) * 0.5 * std::sin(s) * M_PI / N;
    double hi = M - std::sqrt(std::max(0.0, r * r - (x - h - r) * (x - h - r)));
    double lo = std::max(std::sqrt(R * R - x * x), M * x / (h + r));
    if (hi > lo)
      sum += 2 * (prim(hi, x * t) - prim(lo, x * t)) * dx;
  }
  return n * sum;
}

static void report(const char* name, const TopoDS_Shape& solid, double r,
                   const std::vector<Torus>& tori, double exactAdded)
{
  std::vector<TopoDS_Edge> roots = rootEdges(solid);
  BRepFilletAPI_MakeFillet mk(solid);
  for (const TopoDS_Edge& e : roots)
    if (mk.Contour(e) == 0)
      mk.Add(r, e);
  mk.Build();
  if (!mk.IsDone())
  {
    std::printf("%s: not done\n", name);
    return;
  }
  const TopoDS_Shape out = mk.Shape();
  double             add = volume(out) - volume(solid);
  std::printf("%s: root edges %zu, valid %d, added %.6f", name, roots.size(),
              (int)BRepCheck_Analyzer(out).IsValid(), add);
  if (exactAdded > 0)
    std::printf(", exact %.6f, relative %+.2e", exactAdded, add / exactAdded - 1);
  std::printf(", largest tolerance %.2e\n",
              std::max({BRep_Tool::MaxTolerance(out, TopAbs_VERTEX),
                        BRep_Tool::MaxTolerance(out, TopAbs_EDGE),
                        BRep_Tool::MaxTolerance(out, TopAbs_FACE)}));
  for (TopExp_Explorer ex(out, TopAbs_FACE); ex.More(); ex.Next())
  {
    const TopoDS_Face& f = TopoDS::Face(ex.Current());
    BRepAdaptor_Surface s(f);
    GProp_GProps        g;
    BRepGProp::SurfaceProperties(f, g);
    std::printf("    %-8s area %12.6f", typeName(s.GetType()), g.Mass());
    if (s.GetType() == GeomAbs_BSplineSurface && !tori.empty())
    {
      double u0, u1, v0, v1;
      BRepTools::UVBounds(f, u0, u1, v0, v1);
      // 41 x 41 over the parameter box, keeping only the points that are on the face
      std::vector<gp_Pnt> on;
      for (int i = 0; i <= 40; ++i)
        for (int j = 0; j <= 40; ++j)
        {
          gp_Pnt2d uv(u0 + (u1 - u0) * i / 40, v0 + (v1 - v0) * j / 40);
          if (BRepClass_FaceClassifier(f, uv, 1e-9).State() != TopAbs_OUT)
            on.push_back(s.Value(uv.X(), uv.Y()));
        }
      double best = 1e100;
      for (const Torus& t : tori)
      {
        double worst = 0;
        for (const gp_Pnt& p : on)
          worst = std::max(worst, t.distance(p));
        best = std::min(best, worst);
      }
      std::printf("  max distance from the exact torus %.2e", best);
    }
    std::printf("\n");
  }
}

static TopoDS_Shape ball(const gp_Dir& axis)
{
  return BRepPrimAPI_MakeSphere(gp_Ax2(gp::Origin(), axis), R).Shape();
}

static void coaxial(const char* name, const gp_Dir& sphereAxis, double r)
{
  const double a    = 6.0;
  TopoDS_Shape post = BRepPrimAPI_MakeCylinder(a, 35).Shape();
  TopoDS_Shape u    = BRepAlgoAPI_Fuse(ball(sphereAxis), post).Shape();
  Torus        t{gp_Pnt(0, 0, std::sqrt((R + r) * (R + r) - (a + r) * (a + r))), gp::DZ(), a + r, r};
  report(name, u, r, {t}, 0);
}

// theTurn rotates the post about Z. A turn of 0 puts the sphere's seam through the middle of a
// face, a turn of pi/n puts it through a corner.
static void polygon(int n, double h, double r, double turn = 0)
{
  BRepBuilderAPI_MakePolygon poly;
  const double               rc = h / std::cos(M_PI / n);
  for (int i = 0; i < n; ++i)
  {
    double a = (2 * i + 1) * M_PI / n + turn;
    poly.Add(gp_Pnt(rc * std::cos(a), rc * std::sin(a), 0));
  }
  poly.Close();
  TopoDS_Shape post =
    BRepPrimAPI_MakePrism(BRepBuilderAPI_MakeFace(poly.Wire(), true).Face(), gp_Vec(0, 0, 35)).Shape();
  TopoDS_Shape       u = BRepAlgoAPI_Fuse(ball(gp::DZ()), post).Shape();
  std::vector<Torus> tori;
  for (int i = 0; i < n; ++i)
  {
    double a = 2 * i * M_PI / n + turn;
    gp_Dir d(std::cos(a), std::sin(a), 0);
    tori.push_back({gp_Pnt((h + r) * d.X(), (h + r) * d.Y(), 0), d,
                    std::sqrt((R + r) * (R + r) - (h + r) * (h + r)), r});
  }
  char name[96];
  std::snprintf(name, sizeof(name), "%d-gon post, apothem %g, r %g%s", n, h, r,
                turn != 0 ? ", a corner on the sphere seam" : "");
  report(name, u, r, tori, mitred(n, h, r));
}

// A 9 x 11 rectangle with one corner at (7,0), edges leaving at 180-theta and 270-theta degrees.
// Unturned, that corner is on the sphere seam, off the bisector unless theta is 45. Turning the
// post 13 degrees about Z moves the corner off the seam and leaves the true volume unchanged.
static void rect(double theta, double turn, double r)
{
  const double s1 = 9, s2 = 11;
  gp_Pnt c(7, 0, 0);
  auto dir = [](double d) { return gp_Vec(std::cos(d * M_PI / 180), std::sin(d * M_PI / 180), 0); };
  gp_Vec e1 = dir(180 - theta) * s1, e2 = dir(270 - theta) * s2;
  BRepBuilderAPI_MakePolygon poly;
  for (gp_Pnt p : {c, c.Translated(e1), c.Translated(e1 + e2), c.Translated(e2)})
  {
    gp_Trsf t; t.SetRotation(gp::OZ(), turn * M_PI / 180);
    poly.Add(p.Transformed(t));
  }
  poly.Close();
  TopoDS_Shape post = BRepPrimAPI_MakePrism(BRepBuilderAPI_MakeFace(poly.Wire(), true).Face(), gp_Vec(0, 0, 35)).Shape();
  TopoDS_Shape u = BRepAlgoAPI_Fuse(ball(gp::DZ()), post).Shape();
  char name[96];
  std::snprintf(name, sizeof(name), "rect theta %g turn %g", theta, turn);
  report(name, u, r, {}, 0);
}

int main()
{
  std::printf("OCCT %s\n", OCC_VERSION_COMPLETE);
  coaxial("sphere + coaxial cylinder, r 3", gp::DZ(), 3);
  std::printf("    exact added volume of the torus fillet (from the report) 30.402817\n");
  coaxial("same, sphere frame tilted", gp_Dir(1, 0, 1), 3);
  {
    TopoDS_Shape box = BRepPrimAPI_MakeBox(gp_Pnt(-20, -20, -20), gp_Pnt(20, 20, 0)).Shape();
    TopoDS_Shape u =
      BRepAlgoAPI_Fuse(box, BRepPrimAPI_MakeCylinder(6, 15).Shape()).Shape();
    BRepFilletAPI_MakeFillet mk(u);
    for (TopExp_Explorer ex(u, TopAbs_EDGE); ex.More(); ex.Next())
    {
      BRepAdaptor_Curve c(TopoDS::Edge(ex.Current()));
      if (c.GetType() == GeomAbs_Circle && std::abs(c.Circle().Location().Z()) < 1e-9
          && mk.Contour(TopoDS::Edge(ex.Current())) == 0)
        mk.Add(3, TopoDS::Edge(ex.Current()));
    }
    mk.Build();
    for (TopExp_Explorer ex(mk.Shape(), TopAbs_FACE); ex.More(); ex.Next())
      if (BRepAdaptor_Surface(TopoDS::Face(ex.Current())).GetType() == GeomAbs_Torus)
        std::printf("control, plane + cylinder: the fillet is a torus\n");
  }
  {
    // hemisphere cut: the other sphere pair, plane + sphere, one circular edge
    TopoDS_Shape box = BRepPrimAPI_MakeBox(gp_Pnt(-30, -30, 0), gp_Pnt(30, 30, 30)).Shape();
    TopoDS_Shape cap = BRepAlgoAPI_Common(ball(gp::DZ()), box).Shape();
    BRepFilletAPI_MakeFillet mk(cap);
    for (TopExp_Explorer ex(cap, TopAbs_EDGE); ex.More(); ex.Next())
    {
      BRepAdaptor_Curve c(TopoDS::Edge(ex.Current()));
      if (!BRep_Tool::Degenerated(TopoDS::Edge(ex.Current())) && c.GetType() == GeomAbs_Circle
          && std::abs(c.Circle().Axis().Direction().Z()) > 0.5
          && mk.Contour(TopoDS::Edge(ex.Current())) == 0)
        mk.Add(3, TopoDS::Edge(ex.Current()));
    }
    mk.Build();
    for (TopExp_Explorer ex(mk.Shape(), TopAbs_FACE); ex.More(); ex.Next())
      std::printf("plane + sphere (hemisphere rim): %s\n",
                  typeName(BRepAdaptor_Surface(TopoDS::Face(ex.Current())).GetType()));
  }
  polygon(4, 5.0, 2);
  polygon(4, 8.49 / 2, 2);
  polygon(5, 6 * std::cos(M_PI / 5), 2);
  polygon(4, 5.0, 2, M_PI / 4);
  polygon(4, 8.49 / 2, 2, M_PI / 4);
  polygon(5, 6 * std::cos(M_PI / 5), 2, M_PI / 5);
  for (double theta : {45., 30., 60., 10., 80.})
  {
    rect(theta, 0, 2);
    rect(theta, 13, 2);
  }
  return 0;
}
