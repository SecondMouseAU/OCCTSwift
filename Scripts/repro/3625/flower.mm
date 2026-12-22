// #3625: is the clamped Gauss order a thread problem or a general one? A prism over a "flower"
// outline r(t) = R (1 + a cos(k t)), the outline interpolated as ONE periodic BSpline edge of N
// points. The area is known in closed form, (1/2) R^2 (2 pi) (1 + a^2 / 2), so the prism volume is
// exact to the interpolation error, which is far below the figures printed here.
//
// Every face of the prism is a plane or a cylinder-like extrusion; the only clamped order is the
// boundary curve's (BRepGProp_Face::IntegrationOrder, edge order). Prints the default rule against
// the span-aware rule and the closed form.
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepGProp.hxx>
#include <BRepMesh_IncrementalMesh.hxx>
#include <BRepGProp_Face.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <GProp_GProps.hxx>
#include <GeomAPI_Interpolate.hxx>
#include <TColgp_HArray1OfPnt.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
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
  std::setvbuf(stdout, nullptr, _IOLBF, 0);
  const double R = 10.0, h = 5.0;
  std::printf("%5s %5s %6s %9s %14s %14s | %20s | %20s | %20s\n", "petals", "amp", "N", "edge/cap",
              "closed form", "default (err)", "adaptive Eps=1e-3", "adaptive Eps=1e-4",
              "adaptive Eps=1e-6");
  for (int k : {3, 12, 30, 60})
    for (double a : {0.05, 0.2})
    {
      const int                   N = std::max(200, 20 * k);
      Handle(TColgp_HArray1OfPnt) pts = new TColgp_HArray1OfPnt(1, N);
      for (int i = 0; i < N; ++i)
      {
        const double t = 2.0 * M_PI * i / N;
        const double r = R * (1.0 + a * std::cos(k * t));
        pts->SetValue(i + 1, gp_Pnt(r * std::cos(t), r * std::sin(t), 0.0));
      }
      GeomAPI_Interpolate interp(pts, /*periodic*/ Standard_True, 1e-9);
      interp.Perform();
      TopoDS_Edge  e    = BRepBuilderAPI_MakeEdge(interp.Curve());
      TopoDS_Wire  wire = BRepBuilderAPI_MakeWire(e).Wire();
      TopoDS_Face  face = BRepBuilderAPI_MakeFace(wire, Standard_True).Face();
      TopoDS_Shape prism = BRepPrimAPI_MakePrism(face, gp_Vec(0, 0, h)).Shape();
      const double exact = 0.5 * R * R * 2.0 * M_PI * (1.0 + a * a / 2.0) * h;
      int          maxEdge = 0;
      for (TopExp_Explorer ex(prism, TopAbs_FACE); ex.More(); ex.Next())
      {
        BRepGProp_Face bf;
        bf.Load(TopoDS::Face(ex.Current()));
        for (TopExp_Explorer ee(ex.Current(), TopAbs_EDGE); ee.More(); ee.Next())
          if (bf.Load(TopoDS::Edge(ee.Current())))
            maxEdge = std::max(maxEdge, bf.IntegrationOrder());
      }
      GProp_GProps A;
      BRepGProp::VolumeProperties(prism, A, true);
      std::printf("%5d %5.2f %6d %9.1f %14.4f %14.4f (%+8.4f%%)", k, a, N, maxEdge / 61.0, exact,
                  A.Mass(), 100.0 * (A.Mass() - exact) / exact);
      for (double eps : {1e-3, 1e-4, 1e-6})
      {
        GProp_GProps B;
        const double t0 = cpu();
        BRepGProp::VolumeProperties(prism, B, eps, true);
        std::printf(" | %12.4f (%+7.3f%%) %5.2fs", B.Mass(), 100.0 * (B.Mass() - exact) / exact,
                    cpu() - t0);
      }
      if (k <= 12 && a < 0.1)
      {
        // Cross-check with no quadrature in the loop: the volume of the faces' own triangulation
        // (meshing a prism with many lobes or a large amplitude runs for minutes, so only the small cases).
        BRepMesh_IncrementalMesh mesher(prism, 0.005, false, 0.1, false);
        GProp_GProps             T;
        BRepGProp::VolumeProperties(prism, T, /*OnlyClosed*/ true, false, /*UseTriangulation*/ true);
        std::printf(" | triangulation %12.4f (%+7.3f%%)", T.Mass(), 100.0 * (T.Mass() - exact) / exact);
      }
      std::printf("\n");
    }
  return 0;
}
