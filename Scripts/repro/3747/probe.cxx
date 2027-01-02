// #3747: cost and result of IntTools_FaceFace::Perform(F, F), the face self-intersection that
// BOPAlgo_CheckerSI runs behind Shape.isSelfIntersecting, on a helical pipe whose one face covers
// N turns. Prints CPU time, the number of section curves and points found, and a sum over them so
// that two builds can be compared for an unchanged result.
//
// Usage: probe [turns...]   (default 2 4; 8 takes minutes on the unpatched kernel)
#include <BOPAlgo_ArgumentAnalyzer.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepLib.hxx>
#include <BRepOffsetAPI_MakePipeShell.hxx>
#include <Geom2d_BSplineCurve.hxx>
#include <Geom_BSplineSurface.hxx>
#include <Geom_CylindricalSurface.hxx>
#include <HelixBRep_BuilderHelix.hxx>
#include <IntTools_FaceFace.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <gp_Circ.hxx>

#include <sys/resource.h>

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <vector>

static double cpu()
{
  rusage r;
  getrusage(RUSAGE_SELF, &r);
  return r.ru_utime.tv_sec + r.ru_stime.tv_sec
         + 1e-6 * (r.ru_utime.tv_usec + r.ru_stime.tv_usec);
}

// The helical pipe of the issue: a circle of radius 1 swept with the Frenet law along a helix of
// radius 10, built either as one edge (a straight pcurve on a cylinder) or turn by turn.
static TopoDS_Shape pipe(double turns, double pitch, bool oneFace)
{
  TopoDS_Wire spine;
  if (oneFace)
  {
    const double               aU = 2 * M_PI * turns;
    NCollection_Array1<gp_Pnt2d> aPoles(1, 2);
    aPoles(1) = gp_Pnt2d(0, 0);
    aPoles(2) = gp_Pnt2d(aU, pitch * turns);
    NCollection_Array1<double> aKnots(1, 2);
    aKnots(1) = 0;
    aKnots(2) = aU;
    NCollection_Array1<int> aMults(1, 2);
    aMults(1) = 2;
    aMults(2) = 2;
    occ::handle<Geom2d_BSplineCurve> aLine = new Geom2d_BSplineCurve(aPoles, aKnots, aMults, 1);
    TopoDS_Edge anEdge =
      BRepBuilderAPI_MakeEdge(aLine, new Geom_CylindricalSurface(gp_Ax3(), 10.0));
    BRepLib::BuildCurves3d(anEdge, 1e-7);
    spine = BRepBuilderAPI_MakeWire(anEdge);
  }
  else
  {
    HelixBRep_BuilderHelix     aBuilder;
    NCollection_Array1<double> aPitch(1, 1), aTurns(1, 1);
    aPitch(1) = pitch;
    aTurns(1) = turns;
    aBuilder.SetParameters(gp_Ax3(), 20.0, aPitch, aTurns);
    aBuilder.Perform();
    spine = TopoDS::Wire(aBuilder.Shape());
  }
  const gp_Dir      aNormal(0, 10, pitch / (2 * M_PI));
  const TopoDS_Wire aProfile = BRepBuilderAPI_MakeWire(
    BRepBuilderAPI_MakeEdge(gp_Circ(gp_Ax2(gp_Pnt(10, 0, 0), aNormal), 1.0)).Edge());
  BRepOffsetAPI_MakePipeShell aSweep(spine);
  aSweep.SetMode(true);
  aSweep.Add(aProfile);
  aSweep.Build();
  aSweep.MakeSolid();
  return aSweep.Shape();
}

// A cubic surface whose section is a loop, extruded: one face that crosses itself along a line.
static TopoDS_Shape loopFace()
{
  NCollection_Array2<gp_Pnt> aPoles(1, 4, 1, 2);
  const double               aX[4] = {0, 12, -8, 4};
  const double               aY[4] = {0, 8, 8, 0};
  for (int i = 0; i < 4; ++i)
  {
    aPoles(i + 1, 1) = gp_Pnt(aX[i], aY[i], 0);
    aPoles(i + 1, 2) = gp_Pnt(aX[i], aY[i], 5);
  }
  NCollection_Array1<double> aUKnots(1, 2), aVKnots(1, 2);
  aUKnots(1) = aVKnots(1) = 0;
  aUKnots(2) = aVKnots(2) = 1;
  NCollection_Array1<int> aUMults(1, 2), aVMults(1, 2);
  aUMults(1) = aUMults(2) = 4;
  aVMults(1) = aVMults(2) = 2;
  return BRepBuilderAPI_MakeFace(
           new Geom_BSplineSurface(aPoles, aUKnots, aVKnots, aUMults, aVMults, 3, 1),
           1e-7)
    .Face();
}

static void run(const char* theName, const TopoDS_Shape& theShape)
{
  // The swept side face is the first one; the two end caps are planes and are never tested.
  const TopoDS_Face aFace = TopoDS::Face(TopExp_Explorer(theShape, TopAbs_FACE).Current());
  const double      t0    = cpu();
  IntTools_FaceFace anInter;
  anInter.Perform(aFace, aFace, false);
  const double t1 = cpu();

  double aSum = 0;
  for (int i = 1; i <= anInter.Lines().Length(); ++i)
  {
    const occ::handle<Geom_Curve>& aCurve = anInter.Lines().Value(i).Curve();
    const double                   f = aCurve->FirstParameter(), l = aCurve->LastParameter();
    for (int k = 0; k <= 4; ++k)
    {
      const gp_Pnt p = aCurve->Value(f + (l - f) * k / 4);
      aSum += p.X() + 2 * p.Y() + 3 * p.Z();
    }
  }

  BOPAlgo_ArgumentAnalyzer anAnalyzer;
  anAnalyzer.SetShape1(theShape);
  anAnalyzer.ArgumentTypeMode()  = true;
  anAnalyzer.SelfInterMode()     = true;
  anAnalyzer.StopOnFirstFaulty() = true;
  anAnalyzer.SetRunParallel(false);
  const double t2 = cpu();
  anAnalyzer.Perform();
  const double t3 = cpu();

  printf("%-24s FaceFace cpu %8.3f s  lines %d points %d sum %.12g | analyzer cpu %8.3f s "
         "faults %d\n",
         theName,
         t1 - t0,
         anInter.Lines().Length(),
         anInter.Points().Length(),
         aSum,
         t3 - t2,
         anAnalyzer.GetCheckResult().Extent());
  fflush(stdout);
}

int main(int argc, char** argv)
{
  std::vector<double> aTurns;
  for (int i = 1; i < argc; ++i)
  {
    aTurns.push_back(atof(argv[i]));
  }
  if (aTurns.empty())
  {
    aTurns = {2, 4};
  }
  run("loop surface", loopFace());
  run("overlapping, 2 turns", pipe(2, 1.5, true));
  for (double t : aTurns)
  {
    char aName[64];
    snprintf(aName, sizeof(aName), "face per turn, %g", t);
    run(aName, pipe(t, 7.25, false));
    snprintf(aName, sizeof(aName), "one face, %g turns", t);
    run(aName, pipe(t, 7.25, true));
  }
  return 0;
}
