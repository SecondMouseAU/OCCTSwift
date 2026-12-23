// #3628 ground truth: the same question on the other faces the default rule gives 8 or 18 points:
// an extrusion with few to many spans, a cylinder whose boundary is a wavy BSpline pcurve, and a
// revolved wavy meridian. Expected values are fine sums over the profile curve.
//
// Kernel: the pinned asset Package.swift resolves. Build and run:
//   KERNEL=.build/artifacts/<package>/OCCT/OCCT.xcframework/macos-arm64
//   clang++ -std=c++17 -ObjC++ -w -O1 -I"$KERNEL/Headers" -L"$KERNEL" -lOCCT-macos \
//     -framework Foundation -framework AppKit -lz -lc++ Scripts/repro/3628/surfaces.mm -o probe && ./probe

#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepGProp.hxx>
#include <BRepGProp_Domain.hxx>
#include <BRepGProp_Face.hxx>
#include <BRepGProp_Vinert.hxx>
#include <BRepGProp_VinertGK.hxx>
#include <BRepLib.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRepPrimAPI_MakeRevol.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <Geom2dAPI_Interpolate.hxx>
#include <Geom2d_Line.hxx>
#include <Geom2d_BSplineCurve.hxx>
#include <Geom_CylindricalSurface.hxx>
#include <Geom_BSplineCurve.hxx>
#include <GeomAPI_Interpolate.hxx>
#include <GProp_GProps.hxx>
#include <TColgp_HArray1OfPnt.hxx>
#include <TColgp_HArray1OfPnt2d.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <cmath>
#include <cstdio>

static void faceRules(const TopoDS_Face& face, const gp_Pnt& ref, double want)
{
  BRepGProp_Face bf; bf.Load(face);
  BRepGProp_Domain dom(face);
  BRepGProp_Vinert d; d.SetLocation(ref); d.Perform(bf, dom);
  printf("    type %d orders %d %d | default %+9.4f%%", (int)BRepAdaptor_Surface(face).GetType(),
         bf.UIntegrationOrder(), bf.VIntegrationOrder(), 100 * (d.Mass() - want) / want);
  BRepGProp_Face bf2; bf2.Load(face); BRepGProp_Domain dom2(face);
  BRepGProp_Vinert e; e.SetLocation(ref); e.Perform(bf2, dom2, 1e-4);
  printf(" | eps1e-4 %+9.4f%%", 100 * (e.Mass() - want) / want);
  BRepGProp_Face bf3(true); bf3.Load(face); BRepGProp_Domain dom3(face);
  BRepGProp_VinertGK g; g.SetLocation(ref); double err = g.Perform(bf3, dom3, 1e-6, true, true);
  printf(" | gk %+9.4f%% (e %g)\n", 100 * (g.Mass() - want) / want, err);
}

int main()
{
  // 1. extrusion side of a closed periodic outline of N points (N spans), k = 3 lobes
  for (int N : {6, 8, 10, 12, 16, 24, 40, 80})
    for (double a : {0.05, 0.2})
    {
      Handle(TColgp_HArray1OfPnt) pts = new TColgp_HArray1OfPnt(1, N);
      for (int i = 0; i < N; ++i)
      {
        const double t = 2 * M_PI * i / N, r = 10 * (1 + a * cos(3 * t));
        pts->SetValue(i + 1, gp_Pnt(r * cos(t), r * sin(t), 0));
      }
      GeomAPI_Interpolate it(pts, true, 1e-9); it.Perform();
      TopoDS_Face f = BRepBuilderAPI_MakeFace(
        BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(it.Curve()).Edge()).Wire(), true);
      TopoDS_Shape p = BRepPrimAPI_MakePrism(f, gp_Vec(0, 0, 5));
      // exact area of the interpolated curve, fine midpoint sum of (x dy - y dx)/2
      double A = 0; const Handle(Geom_BSplineCurve) c = it.Curve();
      const double t0 = c->FirstParameter(), t1 = c->LastParameter(); const int M = 200000;
      for (int i = 0; i < M; ++i)
      { gp_Pnt q; gp_Vec dq; c->D1(t0 + (t1 - t0) * (i + 0.5) / M, q, dq);
        A += 0.5 * (q.X() * dq.Y() - q.Y() * dq.X()) * (t1 - t0) / M; }
      GProp_GProps G; BRepGProp::VolumeProperties(p, G, true);
      printf("N=%d a=%g whole default %+9.4f%%\n", N, a, 100 * (G.Mass() - 5 * A) / (5 * A));
      for (TopExp_Explorer ex(p, TopAbs_FACE); ex.More(); ex.Next())
      {
        const TopoDS_Face face = TopoDS::Face(ex.Current());
        if (BRepAdaptor_Surface(face).GetType() == GeomAbs_Plane) continue;
        faceRules(face, gp_Pnt(0, 0, 2.5), 2 * 5 * A / 3);
      }
    }
  // 2. cylinder face of radius 10 with a wavy top boundary v = 5 + cos(k u), a BSpline pcurve
  for (int k : {3, 12, 30, 60})
  {
    Handle(Geom_CylindricalSurface) cyl = new Geom_CylindricalSurface(gp::XOY(), 10);
    const int N = std::max(100, 20 * k);
    Handle(TColgp_HArray1OfPnt2d) pts = new TColgp_HArray1OfPnt2d(1, N + 1);
    for (int i = 0; i <= N; ++i)
    { const double u = 2 * M_PI * (N - i) / N; pts->SetValue(i + 1, gp_Pnt2d(u, 5 + cos(k * u))); }
    Geom2dAPI_Interpolate it(pts, false, 1e-10); it.Perform();
    TopoDS_Edge bottom = BRepBuilderAPI_MakeEdge(new Geom2d_Line(gp_Pnt2d(0, 0), gp_Dir2d(1, 0)), cyl, 0, 2 * M_PI);
    TopoDS_Edge top = BRepBuilderAPI_MakeEdge(it.Curve(), cyl);
    gp_Pnt2d s = it.Curve()->StartPoint(), e = it.Curve()->EndPoint();
    TopoDS_Edge right = BRepBuilderAPI_MakeEdge(new Geom2d_Line(gp_Pnt2d(2 * M_PI, 0), gp_Dir2d(0, 1)), cyl, 0, s.Y());
    TopoDS_Edge left = BRepBuilderAPI_MakeEdge(new Geom2d_Line(gp_Pnt2d(0, e.Y()), gp_Dir2d(0, -1)), cyl, 0, e.Y());
    BRepBuilderAPI_MakeWire w;
    w.Add(bottom); w.Add(right); w.Add(top); w.Add(left);
    if (!w.IsDone()) { printf("wire failed %d\n", (int)w.Error()); continue; }
    TopoDS_Face face = BRepBuilderAPI_MakeFace(cyl, w.Wire());
    BRepLib::BuildCurves3d(face);
    double I = 0; const auto c = it.Curve(); const int M = 200000;
    const double t0 = c->FirstParameter(), t1 = c->LastParameter();
    for (int i = 0; i < M; ++i)
    { gp_Pnt2d q; gp_Vec2d dq; c->D1(t0 + (t1 - t0) * (i + 0.5) / M, q, dq); I += -q.Y() * dq.X() * (t1 - t0) / M; }
    printf("cylinder wavy k=%d\n", k);
    faceRules(face, gp_Pnt(0, 0, 0), 100.0 * I / 3);
  }
  // 3. revolution of a wavy meridian r = 10 + cos(k z / 2), 0 <= z <= 20, N points
  for (int k : {1, 3, 6, 12, 24})
  {
    const int N = std::max(10, 6 * k);
    Handle(TColgp_HArray1OfPnt) pts = new TColgp_HArray1OfPnt(1, N + 1);
    for (int i = 0; i <= N; ++i)
    { const double z = 20.0 * i / N; pts->SetValue(i + 1, gp_Pnt(10 + cos(k * z / 2), 0, z)); }
    GeomAPI_Interpolate it(pts, false, 1e-10); it.Perform();
    TopoDS_Edge m = BRepBuilderAPI_MakeEdge(it.Curve());
    TopoDS_Shape s = BRepPrimAPI_MakeRevol(m, gp::OZ());
    printf("revolution k=%d N=%d\n", k, N);
    // flux about the origin: (2 pi / 3) * integral of r (r z' - z r') dt
    double I = 0; const auto c = it.Curve(); const int M = 200000;
    const double t0 = c->FirstParameter(), t1 = c->LastParameter();
    for (int i = 0; i < M; ++i)
    { gp_Pnt q; gp_Vec dq; c->D1(t0 + (t1 - t0) * (i + 0.5) / M, q, dq);
      I += q.X() * (q.X() * dq.Z() - q.Z() * dq.X()) * (t1 - t0) / M; }
    for (TopExp_Explorer ex(s, TopAbs_FACE); ex.More(); ex.Next())
      faceRules(TopoDS::Face(ex.Current()), gp_Pnt(0, 0, 0), 2 * M_PI / 3 * I);
  }
  return 0;
}
