// #3628: what BRepGProp_VinertGK costs on one revolved wavy meridian, by what is asked of it and
// by the reference point. It asks a relative error of every moment, so a moment that is zero by
// symmetry about the reference point is never met. Run with the case as the argument:
//   mass     mass only, reference on the axis (milliseconds)
//   centre   mass and centre, reference on the axis (did not finish in 120 s of wall time)
//   offaxis  mass, centre and inertia, reference off the axis (about 0.2 s)
//
// Kernel: the pinned asset Package.swift resolves. Build and run:
//   KERNEL=.build/artifacts/<package>/OCCT/OCCT.xcframework/macos-arm64
//   clang++ -std=c++17 -ObjC++ -w -O1 -I"$KERNEL/Headers" -L"$KERNEL" -lOCCT-macos \
//     -framework Foundation -framework AppKit -lz -lc++ Scripts/repro/3628/moments.mm -o probe \
//     && ./probe mass

#include <BRepAdaptor_Surface.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepGProp_Domain.hxx>
#include <BRepGProp_Face.hxx>
#include <BRepGProp_VinertGK.hxx>
#include <BRepPrimAPI_MakeRevol.hxx>
#include <GeomAPI_Interpolate.hxx>
#include <Geom_BSplineCurve.hxx>
#include <TColgp_HArray1OfPnt.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <ctime>

int main(int argc, char** argv)
{
  const char* mode    = argc > 1 ? argv[1] : "mass";
  const bool  moments = std::strcmp(mode, "mass") != 0;
  const bool  offaxis = std::strcmp(mode, "offaxis") == 0;

  const int                   k = 6, N = 6 * k;
  Handle(TColgp_HArray1OfPnt) pts = new TColgp_HArray1OfPnt(1, N + 1);
  for (int i = 0; i <= N; ++i)
  {
    const double z = 20.0 * i / N;
    pts->SetValue(i + 1, gp_Pnt(10 + cos(k * z / 2), 0, z));
  }
  GeomAPI_Interpolate it(pts, false, 1e-9);
  it.Perform();
  TopoDS_Shape solid = BRepPrimAPI_MakeRevol(BRepBuilderAPI_MakeEdge(it.Curve()), gp::OZ());

  for (TopExp_Explorer ex(solid, TopAbs_FACE); ex.More(); ex.Next())
  {
    const TopoDS_Face face = TopoDS::Face(ex.Current());
    if (BRepAdaptor_Surface(face).GetType() != GeomAbs_SurfaceOfRevolution)
      continue;
    BRepGProp_Face spanFace(true);
    spanFace.Load(face);
    BRepGProp_Domain   domain(face);
    BRepGProp_VinertGK kronrod;
    kronrod.SetLocation(offaxis ? gp_Pnt(37, 41, 53) : gp_Pnt(0, 0, 0));
    const clock_t start = clock();
    kronrod.Perform(spanFace, domain, 1e-6, moments, offaxis);
    printf("%s: mass %.6f cpu %.3f s\n", mode, kronrod.Mass(),
           double(clock() - start) / CLOCKS_PER_SEC);
  }
  return 0;
}
