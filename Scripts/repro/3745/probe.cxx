// A helix as a degree-2 B-spline pcurve (a straight line in (angle, z)) on a cylinder.
// Prints what BRepLib::BuildCurves3d returns, what GeomLib::BuildCurve3d measured as its own
// deviation, and the deviation sampled independently, for several segment budgets.
#include <Adaptor3d_CurveOnSurface.hxx>
#include <BRepAdaptor_Curve.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepLib.hxx>
#include <BRep_Tool.hxx>
#include <GCPnts_AbscissaPoint.hxx>
#include <Geom2dAdaptor_Curve.hxx>
#include <Geom2d_BSplineCurve.hxx>
#include <GeomAdaptor_Surface.hxx>
#include <GeomLib.hxx>
#include <Geom_BSplineCurve.hxx>
#include <Geom_CylindricalSurface.hxx>
#include <TopoDS_Edge.hxx>
#include <chrono>
#include <cmath>
#include <cstdio>

static double sampled(const Adaptor3d_CurveOnSurface& theCOS, const occ::handle<Geom_Curve>& theC,
                      double theF, double theL)
{
  double aMax = 0;
  for (int i = 0; i <= 20000; ++i)
  {
    const double t = theF + (theL - theF) * i / 20000.0;
    aMax           = std::max(aMax, theCOS.Value(t).Distance(theC->Value(t)));
  }
  return aMax;
}

int main()
{
  const double aPi = 3.14159265358979323846;
  for (double aTol : {1e-7, 1e-5})
    for (double aR : {10.0, 50.0, 100.0, 200.0, 10000.0})
      for (double aTurns : {16.0, 24.0, 30.0, 100.0})
      {
        const double                     aEnd = aTurns * 2 * aPi;
        NCollection_Array1<gp_Pnt2d>     aPoles(1, 3);
        NCollection_Array1<double>       aKnots(1, 2);
        NCollection_Array1<int>          aMults(1, 2);
        aPoles(1) = gp_Pnt2d(0, 0);
        aPoles(2) = gp_Pnt2d(aEnd / 2, aTurns);
        aPoles(3) = gp_Pnt2d(aEnd, 2 * aTurns);
        aKnots(1) = 0;
        aKnots(2) = aEnd;
        aMults(1) = aMults(2) = 3;
        occ::handle<Geom2d_BSplineCurve> aPC =
          new Geom2d_BSplineCurve(aPoles, aKnots, aMults, 2);
        occ::handle<Geom_CylindricalSurface> aS = new Geom_CylindricalSurface(gp_Ax3(), aR);
        const double aExact = aTurns * std::sqrt(std::pow(2 * aPi * aR, 2) + 4.0);
        Adaptor3d_CurveOnSurface aCOS(new Geom2dAdaptor_Curve(aPC, 0, aEnd),
                                      new GeomAdaptor_Surface(aS));

        TopoDS_Edge  anEdge = BRepBuilderAPI_MakeEdge(aPC, aS, 0, aEnd).Edge();
        const bool   isOk   = BRepLib::BuildCurves3d(anEdge, aTol);
        const double aLen   = GCPnts_AbscissaPoint::Length(BRepAdaptor_Curve(anEdge));
        double       aF, aL;
        occ::handle<Geom_Curve> aC = BRep_Tool::Curve(anEdge, aF, aL);
        std::printf("tol %g R %g turns %g: ok %d rel %.3g sampled %.3g edgeTol %.3g\n", aTol, aR,
                    aTurns, isOk, aLen / aExact - 1, sampled(aCOS, aC, aF, aL),
                    BRep_Tool::Tolerance(anEdge));
        for (int aMaxSeg : {32, 64, 128, 256, 512, 1024, 4096})
        {
          occ::handle<Geom_Curve> aCurve;
          double                  aDev = -1, aAvg = 0;
          const auto              t0   = std::chrono::steady_clock::now();
          GeomLib::BuildCurve3d(aTol, aCOS, 0, aEnd, aCurve, aDev, aAvg, GeomAbs_C1, 14, aMaxSeg);
          const double aMs = std::chrono::duration<double, std::milli>(
                               std::chrono::steady_clock::now() - t0)
                               .count();
          if (aCurve.IsNull())
          {
            std::printf("    seg %4d: null\n", aMaxSeg);
            continue;
          }
          occ::handle<Geom_BSplineCurve> aB = occ::down_cast<Geom_BSplineCurve>(aCurve);
          const double aAct = sampled(aCOS, aCurve, 0, aEnd);
          std::printf("    seg %4d: reported %.3g sampled %.3g used %d deg %d %.1f ms\n", aMaxSeg,
                      aDev, aAct, aB->NbKnots() - 1, aB->Degree(), aMs);
          if (aDev <= aTol)
            break;
        }
      }
}
