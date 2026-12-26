// #3746: a circle swept along one degree 2 B-spline edge whose curvature jumps inside it.
#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepGProp.hxx>
#include <BRepLib.hxx>
#include <BRepOffsetAPI_MakePipeShell.hxx>
#include <BRep_Tool.hxx>
#include <Extrema_ExtPC.hxx>
#include <GCPnts_AbscissaPoint.hxx>
#include <GProp_GProps.hxx>
#include <Geom2d_BSplineCurve.hxx>
#include <Geom_BSplineSurface.hxx>
#include <Geom_CylindricalSurface.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <gp_Ax2.hxx>
#include <gp_Circ.hxx>
#include <cmath>
#include <cstdio>
#include <vector>

struct Piece
{
  gp_Pnt2d p[3];
};

static void run(const char* theName, bool isSingle, int theDeg, int theSeg, double theTol,
                double theBound)
{
  const double two = 2 * M_PI, turns = 8.0, total = two * turns, half = M_PI / 4;
  const double a = 2.0012 / two, b = theBound / two;
  const double spans[5][4] = {{0, two - half, a, a},
                              {two - half, two + half, a, b},
                              {two + half, total - two - half, b, b},
                              {total - two - half, total - two + half, b, a},
                              {total - two + half, total, a, a}};
  std::vector<Piece> pieces;
  double             z = 0;
  for (const auto& s : spans)
  {
    const double span = s[1] - s[0], end = z + (s[2] + s[3]) / 2 * span;
    pieces.push_back(
      {{gp_Pnt2d(s[0], z), gp_Pnt2d(s[0] + span / 2, z + s[2] * span / 2), gp_Pnt2d(s[1], end)}});
    z = end;
  }
  double length = 0;
  for (const Piece& q : pieces)
    for (int i = 0; i < 2000; ++i)
    {
      const double   t = (i + 0.5) / 2000;
      const gp_XY    d = 2 * (1 - t) * (q.p[1].XY() - q.p[0].XY()) + 2 * t * (q.p[2].XY() - q.p[1].XY());
      length += std::hypot(10 * d.X(), d.Y()) / 2000;
    }

  auto surf = new Geom_CylindricalSurface(gp_Ax3(), 10.0);
  Handle(Geom_Surface)     S(surf);
  BRepBuilderAPI_MakeWire  mw;
  double                   curveLen = 0;
  auto                     addEdge  = [&](const std::vector<gp_Pnt2d>& poles,
                     const std::vector<double>& knots, const std::vector<int>& mults) {
    NCollection_Array1<gp_Pnt2d> P(1, (int)poles.size());
    NCollection_Array1<double>   K(1, (int)knots.size());
    NCollection_Array1<int>      M(1, (int)mults.size());
    for (size_t i = 0; i < poles.size(); ++i) P((int)i + 1) = poles[i];
    for (size_t i = 0; i < knots.size(); ++i) K((int)i + 1) = knots[i];
    for (size_t i = 0; i < mults.size(); ++i) M((int)i + 1) = mults[i];
    Handle(Geom2d_Curve) c = new Geom2d_BSplineCurve(P, K, M, 2);
    TopoDS_Edge          e = BRepBuilderAPI_MakeEdge(c, S);
    BRepLib::BuildCurves3d(e, 1e-7);
    BRepAdaptor_Curve ac(e);
    curveLen += GCPnts_AbscissaPoint::Length(ac, 1e-10);
    mw.Add(e);
  };
  if (isSingle)
  {
    std::vector<gp_Pnt2d> poles{pieces[0].p[0]};
    std::vector<double>   knots{pieces[0].p[0].X()};
    for (const Piece& q : pieces)
    {
      poles.push_back(q.p[1]);
      poles.push_back(q.p[2]);
      knots.push_back(q.p[2].X());
    }
    addEdge(poles, knots, {3, 2, 2, 2, 2, 3});
  }
  else
    for (const Piece& q : pieces)
      addEdge({q.p[0], q.p[1], q.p[2]}, {q.p[0].X(), q.p[2].X()}, {3, 3});

  TopoDS_Wire spine = mw.Wire();
  gp_Dir      n(0, 10, a);
  gp_Circ     circ(gp_Ax2(gp_Pnt(10, 0, 0), n), 1.0);
  TopoDS_Wire section = BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(circ).Edge()).Wire();

  BRepOffsetAPI_MakePipeShell ps(spine);
  ps.SetMode(true); // Frenet
  if (theDeg > 0) ps.SetMaxDegree(theDeg);
  if (theSeg > 0) ps.SetMaxSegments(theSeg);
  if (theTol > 0) ps.SetTolerance(theTol, theTol, 1e-2);
  ps.Add(section, false, false);
  ps.Build();
  if (!ps.IsDone())
  {
    printf("%s: not done\n", theName);
    return;
  }
  const double err = ps.ErrorOnSurface();
  ps.MakeSolid();
  TopoDS_Shape solid = ps.Shape();
  // Adaptive integration: the default Gauss rule of BRepGProp::VolumeProperties cannot resolve a
  // face with this many knot spans (#3625).
  GProp_GProps g2;
  BRepGProp::VolumePropertiesGK(solid, g2, 1e-9);
  printf("%s valid=%d curve %.2e volume %.3e errorOnSurface %.3g\n", theName,
         BRepCheck_Analyzer(solid).IsValid(), curveLen / length - 1,
         g2.Mass() / (M_PI * length) - 1, err);

  // distance of the swept faces from the spine, against the radius 1
  for (TopExp_Explorer fx(solid, TopAbs_FACE); fx.More(); fx.Next())
  {
    BRepAdaptor_Surface as(TopoDS::Face(fx.Current()));
    if (as.GetType() == GeomAbs_Plane) continue;
    double worst = 0, sum = 0, wu = 0, wv = 0;
    int    cnt = 0;
    const int NU = 24, NV = 1600;
    for (int i = 0; i < NU; ++i)
      for (int j = 0; j <= NV; ++j)
      {
        double u = as.FirstUParameter() + (as.LastUParameter() - as.FirstUParameter()) * i / NU;
        double v = as.FirstVParameter() + (as.LastVParameter() - as.FirstVParameter()) * j / NV;
        gp_Pnt P = as.Value(u, v);
        double best = 1e100;
        for (TopExp_Explorer ex(spine, TopAbs_EDGE); ex.More(); ex.Next())
        {
          BRepAdaptor_Curve ac(TopoDS::Edge(ex.Current()));
          Extrema_ExtPC     ext(P, ac, 1e-12);
          if (ext.IsDone())
            for (int k = 1; k <= ext.NbExt(); ++k)
              best = std::min(best, ext.SquareDistance(k));
          best = std::min(best, P.SquareDistance(ac.Value(ac.FirstParameter())));
          best = std::min(best, P.SquareDistance(ac.Value(ac.LastParameter())));
        }
        const double d = std::sqrt(best) - 1.0;
        sum += d;
        ++cnt;
        if (std::abs(d) > std::abs(worst)) { worst = d; wu = u; wv = v; }
      }
    Handle(Geom_BSplineSurface) bs =
      Handle(Geom_BSplineSurface)::DownCast(BRep_Tool::Surface(TopoDS::Face(fx.Current())));
    printf("   face: worst radius error %.3e at u=%.4f v=%.4f, mean %.3e", worst, wu, wv, sum / cnt);
    if (!bs.IsNull())
      printf(", deg %d/%d poles %d/%d knots %d/%d", bs->UDegree(), bs->VDegree(), bs->NbUPoles(),
             bs->NbVPoles(), bs->NbUKnots(), bs->NbVKnots());
    printf("\n");
  }
}

int main(int argc, char** argv)
{
  run("five edges", false, 0, 0, 0, 332);
  run("one edge  ", true, 0, 0, 0, 332);
  run("one edge seg100", true, 0, 100, 0, 332);
  run("one edge seg300", true, 0, 300, 0, 332);
  run("one edge tol1e-7", true, 0, 0, 1e-7, 332);
  run("one edge tol1e-7 seg300", true, 0, 300, 1e-7, 332);
}
