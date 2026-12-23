// #3671 ground truth: surface area of a prism over a many-lobed periodic BSpline outline.
// The default BRepGProp::SurfaceProperties, the Eps overload, and the same default call on the
// shape after ShapeUpgrade_ShapeConvertToBezier (which splits faces and edges at their knots),
// against the closed form (two caps plus the extrusion's height times the outline length).
//
// Build and run from the repository root, KERNEL being the pinned macOS slice:
//   clang++ -std=c++17 -ObjC++ -w -O1 -I"$KERNEL/Headers" -L"$KERNEL" -lOCCT-macos \
//     -framework Foundation -framework AppKit -lz -lc++ Scripts/repro/3671/probe.mm -o probe && ./probe

#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <GCPnts_AbscissaPoint.hxx>
#include <GProp_GProps.hxx>
#include <GeomAPI_Interpolate.hxx>
#include <GeomAdaptor_Curve.hxx>
#include <ShapeUpgrade_ShapeConvertToBezier.hxx>
#include <TColgp_HArray1OfPnt.hxx>
#include <TopExp_Explorer.hxx>
#include <cmath>
#include <cstdio>
#include <ctime>

static double cpu()
{
  timespec ts;
  clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &ts);
  return (double)ts.tv_sec + 1e-9 * (double)ts.tv_nsec;
}

int main()
{
  for (int k : {3, 12, 30, 60})
    for (double a : {0.05, 0.2})
    {
      const int N = std::max(200, 20 * k);
      Handle(TColgp_HArray1OfPnt) pts = new TColgp_HArray1OfPnt(1, N);
      for (int i = 0; i < N; ++i)
      {
        const double t = 2.0 * M_PI * i / N;
        const double r = 10.0 * (1.0 + a * std::cos(k * t));
        pts->SetValue(i + 1, gp_Pnt(r * std::cos(t), r * std::sin(t), 0.0));
      }
      GeomAPI_Interpolate interp(pts, true, 1e-9);
      interp.Perform();
      // Length of the outline, summed span by span.
      const Handle(Geom_BSplineCurve) c = interp.Curve();
      GeomAdaptor_Curve adaptor(c);
      double length = 0;
      for (int i = c->FirstUKnotIndex(); i < c->LastUKnotIndex(); ++i)
        length += GCPnts_AbscissaPoint::Length(adaptor, c->Knot(i), c->Knot(i + 1), 1e-12);
      const double cap   = 0.5 * 100.0 * 2.0 * M_PI * (1.0 + a * a / 2.0);
      const double exact = 2 * cap + 5.0 * length;

      TopoDS_Wire  w = BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(c).Edge()).Wire();
      TopoDS_Shape s =
        BRepPrimAPI_MakePrism(BRepBuilderAPI_MakeFace(w, true).Face(), gp_Vec(0, 0, 5)).Shape();

      GProp_GProps d, e, b;
      double       t0 = cpu();
      BRepGProp::SurfaceProperties(s, d);
      const double td = cpu() - t0;
      t0              = cpu();
      BRepGProp::SurfaceProperties(s, e, 1e-6);
      const double te = cpu() - t0;
      t0              = cpu();
      ShapeUpgrade_ShapeConvertToBezier tool(s);
      tool.SetSurfaceConversion(true);
      tool.Set2dConversion(true);
      tool.Set3dConversion(true);
      tool.Perform();
      BRepGProp::SurfaceProperties(tool.Result(), b);
      const double tb = cpu() - t0;
      int          faces = 0;
      for (TopExp_Explorer ex(tool.Result(), TopAbs_FACE); ex.More(); ex.Next())
        ++faces;
      printf("k=%2d a=%.2f exact=%10.4f | default %+8.3f%% %.3fs | eps1e-6 %+8.3f%% %.3fs | "
             "bezier %+9.5f%% %.3fs faces=%d valid=%d\n",
             k, a, exact, 100 * (d.Mass() - exact) / exact, td, 100 * (e.Mass() - exact) / exact, te,
             100 * (b.Mass() - exact) / exact, tb, faces, BRepCheck_Analyzer(tool.Result()).IsValid());
    }
  return 0;
}
