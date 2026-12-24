// #3702: BRepSweep_Rotation::SetGeneratingPCurve on a horn torus. Run with no arguments. The circle
// radius is 1e-13 under the distance to the axis, so OCCT builds a Geom_ToroidalSurface. Where the
// meridian starts on the axis the two meridian edges both get u = 0: area 0 and invalid below a half
// turn, the area of a whole turn above it. Compile as in the ground-truth-probe skill.
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepPrimAPI_MakeRevol.hxx>
#include <GC_MakeArcOfCircle.hxx>
#include <BRep_Tool.hxx>
#include <BRepGProp.hxx>
#include <GProp_GProps.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <Geom_ToroidalSurface.hxx>
#include <Geom2d_Curve.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepTools.hxx>
#include <cstdio>
#include <gp_Circ.hxx>
#include <Geom_Circle.hxx>
#include <ElSLib.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
static void run(const char* name, const TopoDS_Shape& profile, const gp_Ax1& ax, double angle)
{
  BRepPrimAPI_MakeRevol m(profile, ax, angle);
  for (TopExp_Explorer f(m.Shape(), TopAbs_FACE); f.More(); f.Next())
  {
    TopoDS_Face face = TopoDS::Face(f.Current());
    Handle(Geom_Surface) s = BRep_Tool::Surface(face);
    GProp_GProps p;
    BRepGProp::SurfaceProperties(face, p);
    printf("%-22s ang %.2f %-24s area %.10g valid %d\n", name, angle, s->DynamicType()->Name(), p.Mass(),
           (int)BRepCheck_Analyzer(face).IsValid());
    for (TopExp_Explorer e(face, TopAbs_EDGE); e.More(); e.Next())
    {
      double fp, lp;
      TopoDS_Edge E = TopoDS::Edge(e.Current());
      Handle(Geom2d_Curve) pc = BRep_Tool::CurveOnSurface(E, face, fp, lp);
      gp_Pnt2d A = pc->Value(fp), B = pc->Value(lp);
      printf("    or %d degen %d seam %d uv (%g,%g)->(%g,%g)\n", (int)E.Orientation(),
             (int)BRep_Tool::Degenerated(E), (int)BRep_Tool::IsClosed(E, face), A.X(), A.Y(), B.X(), B.Y());
    }
  }
}

int main()
{
  const double r = 3.0;
  const gp_Pnt c(10, 5, 0);
  for (int deg : {0, 270, 315})
  {
    const double a = deg * M_PI / 180;
    const gp_Dir n(cos(a), sin(a), 0);
    const gp_Pnt O = c.Translated(gp_Vec(n) * r);
    // circle in the meridian plane, parameter 0 at the outer point, PI on the axis
    const gp_Circ circ(gp_Ax2(O, n.Crossed(gp::DZ()), n), r - 1e-13);
    const gp_Ax1 ax(c, gp::DZ());
    printf("== bearing %d\n", deg);
    struct { const char* n; double f, l; } cases[] = {
      {"from-axis", M_PI, 1.25 * M_PI}, {"to-axis", 0.75 * M_PI, M_PI},
      {"through-axis", 0.75 * M_PI, 1.25 * M_PI}, {"half-from-axis", M_PI, 2 * M_PI},
      {"full-from-axis", M_PI, 3 * M_PI}, {"full-from-outer", 0, 2 * M_PI}};
    for (auto& k : cases)
      for (double angle : {M_PI / 2, 1.5 * M_PI, 2 * M_PI, -M_PI / 2})
      {
        Handle(Geom_Circle) gc = new Geom_Circle(circ);
        run(k.n, BRepBuilderAPI_MakeEdge(gc, k.f, k.l).Edge(), ax, angle);
      }
  }
}
