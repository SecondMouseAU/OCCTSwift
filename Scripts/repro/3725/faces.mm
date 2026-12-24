// #3725: per-face volume of a BREP file under the four integrators: the default Gauss rule, the Eps
// overload at 1e-4 and 1e-7, and Gauss-Kronrod at 1e-7 and 1e-6 (mass only, then with moments).
// Write the BREP with dump.swift, then compile as in the ground-truth-probe skill and pass the path.
#include <BRep_Builder.hxx>
#include <BRep_Tool.hxx>
#include <BRepTools.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepGProp_Face.hxx>
#include <BRepGProp_Domain.hxx>
#include <BRepGProp_Vinert.hxx>
#include <BRepGProp_VinertGK.hxx>
#include <Geom_BSplineSurface.hxx>
#include <Geom2d_BSplineCurve.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Shape.hxx>
#include <math.hxx>
#include <cstdio>
#include <Bnd_Box.hxx>
#include <TopExp_Explorer.hxx>
#include <algorithm>
#include <chrono>
static double now() { return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count(); }
int main(int argc, char** argv)
{
  TopoDS_Shape s;
  BRep_Builder b;
  if (!BRepTools::Read(s, argv[1], b)) return 1;
  gp_XYZ sum(0,0,0); Bnd_Box box; int n=0;
  for (TopExp_Explorer v(s, TopAbs_VERTEX); v.More(); v.Next(), ++n) { gp_Pnt p = BRep_Tool::Pnt(TopoDS::Vertex(v.Current())); sum += p.XYZ(); box.Add(p); }
  const double size = std::max(1.0, std::sqrt(box.SquareExtent()));
  const gp_Pnt apex(sum/n + gp_XYZ(0.3713, 0.4127, 0.5291)*size);
  printf("apex %g %g %g size %g\n", apex.X(), apex.Y(), apex.Z(), size);
  for (TopExp_Explorer f(s, TopAbs_FACE); f.More(); f.Next())
  {
    TopoDS_Face face = TopoDS::Face(f.Current());
    BRepAdaptor_Surface a(face, false);
    BRepGProp_Face gf; gf.Load(face);
    printf("type %d orderU %d V %d", (int)a.GetType(), gf.UIntegrationOrder(), gf.VIntegrationOrder());
    if (a.GetType() == GeomAbs_BSplineSurface)
    {
      auto bs = a.BSpline();
      printf(" deg %d,%d knots %d,%d rat %d,%d", bs->UDegree(), bs->VDegree(), bs->NbUKnots(), bs->NbVKnots(), bs->IsURational(), bs->IsVRational());
    }
    printf("\n  pcurves:");
    for (TopExp_Explorer e(face, TopAbs_EDGE); e.More(); e.Next())
      if (gf.Load(TopoDS::Edge(e.Current())))
      {
        double x, y; auto pc = BRep_Tool::CurveOnSurface(TopoDS::Edge(e.Current()), face, x, y);
        printf(" %s:order %d", pc->DynamicType()->Name(), gf.IntegrationOrder());
        if (auto c = Handle(Geom2d_BSplineCurve)::DownCast(pc)) printf(" deg %d knots %d", c->Degree(), c->NbKnots());
      }
    printf("\n");
    auto run = [&](const char* name, double eps) {
      BRepGProp_Face F; F.Load(face);
      BRepGProp_Vinert v; v.SetLocation(apex);
      BRepGProp_Domain d(face);
      double t = now();
      if (eps < 1) v.Perform(F, d, eps); else v.Perform(F, d);
      printf("  %-8s %.10f %.3fs\n", name, v.Mass(), now() - t);
    };
    run("default", 1);
    run("eps1e-4", 1e-4);
    run("eps1e-7", 1e-7);
    BRepGProp_Face F(true); F.Load(face);
    BRepGProp_VinertGK g; g.SetLocation(apex);
    BRepGProp_Domain d(face);
    double t = now();
    double err = g.Perform(F, d, 1e-7, false, false);
    printf("  gk       %.10f %.3fs err %g\n", g.Mass(), now() - t, err);
    BRepGProp_Face F6(true); F6.Load(face);
    BRepGProp_VinertGK g6; g6.SetLocation(apex);
    BRepGProp_Domain d6(face);
    double err6 = g6.Perform(F6, d6, 1e-6, false, false);
    printf("  gk1e-6   %.10f err %g\n", g6.Mass(), err6);
    BRepGProp_Face F7(true); F7.Load(face);
    BRepGProp_VinertGK g7; g7.SetLocation(apex);
    BRepGProp_Domain d7(face);
    double err7 = g7.Perform(F7, d7, 1e-6, true, true);
    printf("  gk1e-6m  %.10f err %g\n", g7.Mass(), err7);
  }
}
