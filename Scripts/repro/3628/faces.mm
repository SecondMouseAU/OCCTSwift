// #3628 ground truth: which face of a prism over a many-lobed BSpline outline reads wrong, and
// which integral reads it right. Per face: the default rule (BRepGProp_Vinert), the Eps overload
// and Gauss-Kronrod with IsUseSpan, against the closed form (each cap V/6 and the side 2V/3 about
// the vertex mean); then the whole shape, its centre and axial inertia under Gauss-Kronrod.
//
// Kernel: the pinned asset Package.swift resolves. Build and run:
//   KERNEL=.build/artifacts/<package>/OCCT/OCCT.xcframework/macos-arm64
//   clang++ -std=c++17 -ObjC++ -w -O1 -I"$KERNEL/Headers" -L"$KERNEL" -lOCCT-macos \
//     -framework Foundation -framework AppKit -lz -lc++ Scripts/repro/3628/faces.mm -o probe && ./probe

#include <BRepAdaptor_Surface.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepGProp.hxx>
#include <BRepGProp_Domain.hxx>
#include <BRepGProp_Face.hxx>
#include <BRepGProp_Vinert.hxx>
#include <BRepGProp_VinertGK.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRep_Tool.hxx>
#include <GProp_GProps.hxx>
#include <GeomAPI_Interpolate.hxx>
#include <TColgp_HArray1OfPnt.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <gp_Vec.hxx>
#include <cmath>
#include <cstdio>
#include <ctime>

static double cpu()
{
  timespec ts;
  clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &ts);
  return (double)ts.tv_sec + 1e-9 * (double)ts.tv_nsec;
}

static TopoDS_Shape flower(int k, double a)
{
  const double R = 10.0, h = 5.0;
  const int N = std::max(200, 20 * k);
  Handle(TColgp_HArray1OfPnt) pts = new TColgp_HArray1OfPnt(1, N);
  for (int i = 0; i < N; ++i)
  {
    const double t = 2.0 * M_PI * i / N;
    const double r = R * (1.0 + a * std::cos(k * t));
    pts->SetValue(i + 1, gp_Pnt(r * std::cos(t), r * std::sin(t), 0.0));
  }
  GeomAPI_Interpolate interp(pts, true, 1e-9);
  interp.Perform();
  TopoDS_Edge e = BRepBuilderAPI_MakeEdge(interp.Curve());
  TopoDS_Wire w = BRepBuilderAPI_MakeWire(e).Wire();
  TopoDS_Face f = BRepBuilderAPI_MakeFace(w, true).Face();
  return BRepPrimAPI_MakePrism(f, gp_Vec(0, 0, h)).Shape();
}

int main()
{
  for (int k : {3, 12, 30, 60})
    for (double a : {0.05, 0.2})
    {
      TopoDS_Shape prism = flower(k, a);
      const double exact = 0.5 * 100.0 * 2.0 * M_PI * (1.0 + a * a / 2.0) * 5.0;
      // reference point: mean of the shell's vertices, as BRepGProp uses
      gp_XYZ sum(0, 0, 0);
      int count = 0;
      for (TopExp_Explorer v(prism, TopAbs_VERTEX); v.More(); v.Next(), ++count)
        sum += BRep_Tool::Pnt(TopoDS::Vertex(v.Current())).XYZ();
      const gp_Pnt ref(sum / count);
      printf("k=%d a=%g exact=%.4f ref=(%.3f %.3f %.3f)  per face: type orders(u,v) | default (cap V/6, side 2V/3)\n",
             k, a, exact, ref.X(), ref.Y(), ref.Z());
      for (TopExp_Explorer ex(prism, TopAbs_FACE); ex.More(); ex.Next())
      {
        const TopoDS_Face face = TopoDS::Face(ex.Current());
        BRepGProp_Face bf;
        bf.Load(face);
        const int type = BRepAdaptor_Surface(face).GetType();
        const double want = type == GeomAbs_Plane ? exact / 6 : 2 * exact / 3;
        BRepGProp_Domain domain(face);
        BRepGProp_Vinert d;
        d.SetLocation(ref);
        d.Perform(bf, domain);
        printf("   type %d orders %d %d | default %+9.3f%%", type, bf.UIntegrationOrder(),
               bf.VIntegrationOrder(), 100 * (d.Mass() - want) / want);
        for (double eps : {1e-3, 1e-6})
        {
          BRepGProp_Face bf2;
          bf2.Load(face);
          BRepGProp_Domain dom(face);
          BRepGProp_Vinert p;
          p.SetLocation(ref);
          p.Perform(bf2, dom, eps);
          printf(" | eps %g %+9.3f%%", eps, 100 * (p.Mass() - want) / want);
        }
        for (double tol : {1e-4, 1e-6})
        {
          BRepGProp_Face   bf3(true);
          bf3.Load(face);
          BRepGProp_Domain dom(face);
          BRepGProp_VinertGK g;
          g.SetLocation(ref);
          const double t0 = cpu();
          const double err = g.Perform(bf3, dom, tol, true, true);
          printf(" | GK %g %+9.4f%% (e %g %.3fs)", tol, 100 * (g.Mass() - want) / want, err, cpu() - t0);
        }
        printf("\n");
      }
      {
        GProp_GProps G;
        BRepGProp::VolumePropertiesGK(prism, G, 1e-6, true, true, true, true);
        const double Izz = 5.0 * 1e4 / 4 * 2 * M_PI * (1 + 3 * a * a + 3.0 / 8 * pow(a, 4));
        const gp_Pnt c = G.CentreOfMass();
        printf("  GK centre (%.6f %.6f %.6f) Izz %+9.4f%%\n", c.X(), c.Y(), c.Z(),
               100 * (G.MatrixOfInertia()(3, 3) - Izz) / Izz);
      }
      GProp_GProps A;
      BRepGProp::VolumeProperties(prism, A, true);
      printf("  whole default %+9.4f%%\n", 100 * (A.Mass() - exact) / exact);
      for (double tol : {1e-3, 1e-6})
      {
        GProp_GProps G;
        const double t0 = cpu();
        const double err = BRepGProp::VolumePropertiesGK(prism, G, tol, true, true);
        printf("  GK tol %g span: %+9.4f%% err=%g %.3fs\n", tol, 100 * (G.Mass() - exact) / exact,
               err, cpu() - t0);
      }
    }
  return 0;
}
