// #3625: the same defect with no thread code and no boolean. A rectangle in an axial plane, swept
// by a screw motion through 13.333 turns and lofted smoothly through N sections, is a solid whose
// volume is known exactly (Pappus: area * 2 pi * centroid radius * turns, because the profile
// always contains the axis). Its four lateral faces are BSpline surfaces of N spans.
//
// Prints the default rule (what Shape.volume reads) against the span-aware rule and Pappus. Build
// and run as probe.mm's header says, with this file in its place.
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepAlgoAPI_Common.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <gp_Ax2.hxx>
#include <BRepGProp_Face.hxx>
#include <BRepOffsetAPI_ThruSections.hxx>
#include <GProp_GProps.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Wire.hxx>
#include <gp_Pnt.hxx>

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
  const double r0 = 4.0, w = 1.0, h = 0.6, pitch = 1.5;
  std::printf("rectangle %g x %g at radius %g, pitch %g\n", w, h, r0, pitch);
  std::printf("%7s %6s %5s %9s %14s %14s %14s  %10s %10s  %8s %8s\n", "turns", "N", "faces", "maxU/cap",
              "Pappus", "default", "adaptive1e-3", "default err", "adaptive err", "t(def)", "t(adapt)");
  for (double turns : {1.0, 2.0, 4.0, 8.0, 13.333, 20.0})
  {
    const int N = (int)std::lround(turns * 24);
    BRepOffsetAPI_ThruSections loft(/*isSolid*/ Standard_True, /*ruled*/ Standard_False);
    for (int i = 0; i <= N; ++i)
    {
      const double fr = (double)i / N, th = 2.0 * M_PI * turns * fr, z = pitch * turns * fr;
      const double c = std::cos(th), s = std::sin(th);
      BRepBuilderAPI_MakePolygon poly;
      const double rr[4] = {r0, r0 + w, r0 + w, r0};
      const double zz[4] = {-h / 2, -h / 2, h / 2, h / 2};
      for (int k = 0; k < 4; ++k)
        poly.Add(gp_Pnt(rr[k] * c, rr[k] * s, z + zz[k]));
      poly.Close();
      loft.AddWire(poly.Wire());
    }
    loft.Build();
    if (!loft.IsDone())
    {
      std::printf("%7.3f loft failed\n", turns);
      continue;
    }
    const TopoDS_Shape lofted = loft.Shape();
    // Second solid: the same loft cut by a coaxial cylinder of radius r0 + w/2, so its lateral
    // faces are trimmed (they carry pcurve boundaries, the case a threaded hole is made of).
    // The cut keeps the rectangle from r0 to r0 + w/2, so Pappus is still exact.
    TopoDS_Shape trimmed;
    {
      BRepPrimAPI_MakeCylinder cyl(gp_Ax2(gp_Pnt(0, 0, -50), gp_Dir(0, 0, 1)), r0 + w / 2,
                                   pitch * turns + 100);
      BRepAlgoAPI_Common       op(lofted, cyl.Shape());
      if (op.IsDone())
        trimmed = op.Shape();
    }
    for (int variant = 0; variant < 2; ++variant)
    {
      const TopoDS_Shape& solid = variant == 0 ? lofted : trimmed;
      if (solid.IsNull())
        continue;
      const double pappus = variant == 0 ? w * h * 2.0 * M_PI * (r0 + w / 2) * turns
                                         : (w / 2) * h * 2.0 * M_PI * (r0 + w / 4) * turns;
      int          nf = 0, maxU = 0;
      for (TopExp_Explorer ex(solid, TopAbs_FACE); ex.More(); ex.Next())
      {
        ++nf;
        BRepGProp_Face bf;
        bf.Load(TopoDS::Face(ex.Current()));
        maxU = std::max(maxU, std::max(bf.UIntegrationOrder(), bf.VIntegrationOrder()));
      }
      GProp_GProps a, b;
      double       t0 = cpu();
      BRepGProp::VolumeProperties(solid, a, /*OnlyClosed*/ true);
      const double tDefault = cpu() - t0;
      t0                    = cpu();
      BRepGProp::VolumeProperties(solid, b, 1e-4, /*OnlyClosed*/ true);
      const double tAdaptive = cpu() - t0;
      std::printf("%7.3f %6d %5d %9.1f %14.5f %14.5f %14.5f  %+9.4f%% %+9.4f%%  %7.3fs %7.3fs  %s\n", turns,
                  N, nf, maxU / 61.0, pappus, a.Mass(), b.Mass(), 100.0 * (a.Mass() - pappus) / pappus,
                  100.0 * (b.Mass() - pappus) / pappus, tDefault, tAdaptive,
                  variant == 0 ? "lofted" : "lofted, cut by a coaxial cylinder");
    }
  }
  return 0;
}
