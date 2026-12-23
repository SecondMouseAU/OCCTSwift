// #3675, one level down: what IntTools_FaceFace returns for a face against itself, which is the
// call BOPAlgo_CheckerSI::CheckFaceSelfIntersection makes. A face with any line or point is
// recorded as self-intersecting. Each is printed with its (u, v) so it can be placed on the face.
// Then the same surface converted to periodic form, to see whether the answer follows the surface's
// representation or its geometry. Compile line as in probe.mm. PROBE_VERBOSE=1 prints each
// line at 21 parameters.
#include <BOPAlgo_ArgumentAnalyzer.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepOffsetAPI_ThruSections.hxx>
#include <BRepTools.hxx>
#include <BRep_Tool.hxx>
#include <Geom_BSplineSurface.hxx>
#include <IntTools_FaceFace.hxx>
#include <Precision.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Wire.hxx>
#include <gp_Circ.hxx>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <vector>

static TopoDS_Wire circle(const gp_Pnt& o, const gp_Dir& n, double r)
{
  return BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(gp_Circ(gp_Ax2(o, n), r))).Wire();
}

static TopoDS_Shape loft(const std::vector<TopoDS_Wire>& w)
{
  BRepOffsetAPI_ThruSections maker(true);
  maker.CheckCompatibility(true);
  for (const TopoDS_Wire& x : w)
    maker.AddWire(x);
  maker.Build();
  return maker.Shape();
}

static int analyzerResults(const TopoDS_Shape& s)
{
  BOPAlgo_ArgumentAnalyzer aa;
  aa.SetShape1(s);
  aa.ArgumentTypeMode()  = true;
  aa.SelfInterMode()     = true;
  aa.StopOnFirstFaulty() = false;
  aa.SetRunParallel(false);
  aa.Perform();
  return aa.GetCheckResult().Extent();
}

static void faces(const char* name, const TopoDS_Shape& s)
{
  printf("== %s\n", name);
  int i = 0;
  for (TopExp_Explorer e(s, TopAbs_FACE); e.More(); e.Next(), ++i)
  {
    const TopoDS_Face f = TopoDS::Face(e.Current());
    Handle(Geom_BSplineSurface) b = Handle(Geom_BSplineSurface)::DownCast(BRep_Tool::Surface(f));
    if (b.IsNull())
      continue;
    double u1, u2, v1, v2;
    BRepTools::UVBounds(f, u1, u2, v1, v2);
    printf("   face %d: u [%.4f, %.4f] v [%.4f, %.4f] closed u=%d v=%d periodic u=%d v=%d\n", i, u1,
           u2, v1, v2, b->IsUClosed(), b->IsVClosed(), b->IsUPeriodic(), b->IsVPeriodic());
    IntTools_FaceFace ff;
    ff.Perform(f, f, false);
    printf("   FaceFace(F,F): done=%d tangent=%d lines=%d points=%d\n", ff.IsDone(),
           ff.TangentFaces(), ff.Lines().Length(), ff.Points().Length());
    for (int k = 1; k <= ff.Lines().Length(); ++k)
    {
      const IntTools_Curve& c = ff.Lines()(k);
      if (c.Curve().IsNull())
        continue;
      gp_Pnt     p, q;
      double     t0 = 0, t1 = 0;
      const bool bounded = c.Bounds(t0, t1, p, q);
      printf("     line %d: (%.4f %.4f %.4f) .. (%.4f %.4f %.4f) bounds=%d\n", k, p.X(), p.Y(),
             p.Z(), q.X(), q.Y(), q.Z(), bounded);
      // How far apart, in parameter space, the two sides of the line are. A line that only joins
      // the two ends of a closed direction has u1 == u2 and v1 == v2 once the period is taken out.
      if (!c.FirstCurve2d().IsNull() && !c.SecondCurve2d().IsNull())
      {
        const auto wrapped = [](double d, double period) {
          d = std::fmod(std::abs(d), period);
          return std::min(d, period - d);
        };
        double apart = 0, gap = 0;
        for (int n = 0; n <= 20; ++n)
        {
          const double   t = t0 + (t1 - t0) * n / 20;
          const gp_Pnt2d a = c.FirstCurve2d()->Value(t), z = c.SecondCurve2d()->Value(t);
          if (getenv("PROBE_VERBOSE"))
            printf("         %.3f uv1 (%.4f, %.4f) uv2 (%.4f, %.4f) c=(%.3f %.3f %.3f) s1z=%.3f s2z=%.3f\n", t, a.X(), a.Y(), z.X(), z.Y(), c.Curve()->Value(t).X(), c.Curve()->Value(t).Y(), c.Curve()->Value(t).Z(), b->Value(a.X(), a.Y()).Z(), b->Value(z.X(), z.Y()).Z());
          const double du = b->IsUClosed() ? wrapped(a.X() - z.X(), u2 - u1) : std::abs(a.X() - z.X());
          const double dv = b->IsVClosed() ? wrapped(a.Y() - z.Y(), v2 - v1) : std::abs(a.Y() - z.Y());
          apart = std::max(apart, std::hypot(du, dv));
          gap   = std::max(gap, b->Value(a.X(), a.Y()).Distance(b->Value(z.X(), z.Y())));
        }
        printf("       over 21 samples: max parameter separation modulo period %.3g, max 3d gap %.3g\n",
               apart, gap);
      }
      for (int w = 0; w < 2; ++w)
      {
        const Handle(Geom2d_Curve)& c2 = w ? c.SecondCurve2d() : c.FirstCurve2d();
        if (c2.IsNull())
          continue;
        const gp_Pnt2d a = c2->Value(c2->FirstParameter()), z = c2->Value(c2->LastParameter());
        printf("       uv%d: (%.4f, %.4f) .. (%.4f, %.4f)\n", w + 1, a.X(), a.Y(), z.X(), z.Y());
      }
    }
    for (int k = 1; k <= ff.Points().Length(); ++k)
    {
      double a, b2, c, d;
      ff.Points()(k).P1().Parameters(a, b2);
      ff.Points()(k).P2().Parameters(c, d);
      printf("     point %d: uv1 (%.4f, %.4f) uv2 (%.4f, %.4f)\n", k, a, b2, c, d);
    }
    // Same geometry, periodic representation in whichever direction is closed.
    Handle(Geom_BSplineSurface) p = Handle(Geom_BSplineSurface)::DownCast(b->Copy());
    try
    {
      if (p->IsUClosed() && !p->IsUPeriodic())
        p->SetUPeriodic();
      if (p->IsVClosed() && !p->IsVPeriodic())
        p->SetVPeriodic();
      const TopoDS_Face pf = BRepBuilderAPI_MakeFace(p, Precision::Confusion()).Face();
      double            drift = 0;
      for (int iu = 0; iu <= 20; ++iu)
        for (int iv = 0; iv <= 20; ++iv)
        {
          const double u = u1 + (u2 - u1) * iu / 20, v = v1 + (v2 - v1) * iv / 20;
          drift = std::max(drift, b->Value(u, v).Distance(p->Value(u, v)));
        }
      IntTools_FaceFace pp;
      pp.Perform(pf, pf, false);
      printf("   periodic copy (drift %.3g): done=%d lines=%d points=%d\n", drift, pp.IsDone(),
             pp.Lines().Length(), pp.Points().Length());
    }
    catch (const Standard_Failure& x)
    {
      printf("   periodic copy: threw\n");
    }
  }
  printf("   analyzer: %d result(s)\n", analyzerResults(s));
}

int main()
{
  const gp_Dir z(0, 0, 1);
  TopoDS_Wire  a = circle(gp_Pnt(0, 0, 0), z, 4);
  faces("ring", loft({a, circle(gp_Pnt(0, 0, 5), z, 2), circle(gp_Pnt(0, 0, 10), z, 3), a}));
  for (int count : {3, 8})
  {
    std::vector<TopoDS_Wire> w;
    for (int i = 0; i < count; ++i)
    {
      const double t = 2 * M_PI * i / count;
      w.push_back(circle(gp_Pnt(10 * cos(t), 10 * sin(t), 0), gp_Dir(-sin(t), cos(t), 0), 2));
    }
    w.push_back(w[0]);
    char name[32];
    snprintf(name, sizeof name, "torus %d", count);
    faces(name, loft(w));
  }
  const TopoDS_Shape fold = loft({circle(gp_Pnt(0, 0, 0), z, 2), circle(gp_Pnt(0, 0, 10), z, 2),
                                  circle(gp_Pnt(0, 0, 5), z, 2)});
  faces("fold", fold);
  const TopoDS_Face          wall = TopoDS::Face(TopExp_Explorer(fold, TopAbs_FACE).Current());
  const Handle(Geom_Surface) ws   = BRep_Tool::Surface(wall);
  double                     zmax = 0;
  for (int n = 0; n <= 100; ++n)
    zmax = std::max(zmax, ws->Value(0, n / 100.).Z());
  printf("   fold wall along u=0: z(v=0)=%.3f max z=%.3f z(v=1)=%.3f\n", ws->Value(0, 0).Z(), zmax,
         ws->Value(0, 1).Z());
}
