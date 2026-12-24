// #3702: BRepSweep_Rotation::SetGeneratingPCurve on a horn torus. Plain C++, run with run.sh.
// A circle that touches the axis has R == r; rounding of the three-point arc leaves R a few ulps
// over r at some bearings, and only there OCCT builds a Geom_ToroidalSurface. A meridian starting
// at the torus centre then got the pcurve u = 0 whether it was the generating or the rotated one.
//
// Before and after patch 0082. Ratios are area or volume over the expected value, "BAD" is what
// BRepCheck_Analyzer rejects. Measured on the pinned kernel.
//
//   angle                                      90        180       270        360   -90
//   issue arc, bearings 270, 315      before   0 BAD     0 BAD     1.333 BAD  1     0 BAD
//                                     after    1         1         1          1     1
//   quarter disk, d = 1e-12 .. 1e-7   before   0.796 BAD 0.867 BAD 1.068      1     0.796 BAD
//                                     after    1         1         1          1     1
//   BRepFeat_MakeRevol, torus result  before   75.838 BAD          0 volume
//                                     after    79.173              117.518 (both expected)
//
// The other bearings (Geom_SurfaceOfRevolution) and the ring, spindle and sphere controls print the
// same lines before and after.
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFeat_MakeRevol.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeRevol.hxx>
#include <BRep_Tool.hxx>
#include <GC_MakeArcOfCircle.hxx>
#include <GProp_GProps.hxx>
#include <Geom_Circle.hxx>
#include <Geom_ToroidalSurface.hxx>
#include <Geom_TrimmedCurve.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <gp_Circ.hxx>
#include <gp_Lin.hxx>
#include <cmath>
#include <cstdio>

static const double THE_R = 3.0;
static const gp_Pnt THE_C(10, 5, 0);
static const int    THE_ANGLES[] = {90, 180, 270, 360, -90};

// The point at (rho, z) of the meridian half plane at the bearing.
static gp_Pnt at(double theBearing, double theRho, double theZ)
{
  return THE_C.Translated(
    gp_Vec(theRho * std::cos(theBearing), theRho * std::sin(theBearing), theZ));
}

// The arc from theV0 to theV1 of the meridian circle of radius THE_R centred at rho = theMajor.
static TopoDS_Edge arc(double theBearing, double theMajor, double theV0, double theV1)
{
  auto aPnt = [&](double theV) {
    return at(theBearing, theMajor + THE_R * std::cos(theV), THE_R * std::sin(theV));
  };
  Handle(Geom_TrimmedCurve) aCurve =
    GC_MakeArcOfCircle(aPnt(theV0), aPnt((theV0 + theV1) / 2), aPnt(theV1)).Value();
  return BRepBuilderAPI_MakeEdge(aCurve).Edge();
}

// Prints area (over theUnit * angle when theUnit > 0) and validity for each angle.
static void sweep(const char* theName, const TopoDS_Shape& theProfile, double theUnit)
{
  printf("%-34s", theName);
  for (int aDeg : THE_ANGLES)
  {
    const double          anAngle = aDeg * M_PI / 180;
    BRepPrimAPI_MakeRevol aMaker(theProfile, gp_Ax1(THE_C, gp::DZ()), anAngle);
    GProp_GProps          aProps;
    BRepGProp::SurfaceProperties(aMaker.Shape(), aProps);
    const double aRatio =
      theUnit > 0 ? aProps.Mass() / (theUnit * std::abs(anAngle)) : aProps.Mass();
    printf("  %4d %.10g %s", aDeg, aRatio, BRepCheck_Analyzer(aMaker.Shape()).IsValid() ? "ok" : "BAD");
  }
  printf("\n");
}

static void horn()
{
  struct
  {
    const char* myName;
    double      myV0, myV1;
  } aCases[] = {{"eighth-from-axis", M_PI, 0.75 * M_PI},
                {"eighth-to-axis", 0.75 * M_PI, M_PI},
                {"through-axis", 0.75 * M_PI, 1.25 * M_PI},
                {"half-from-axis", M_PI, 2 * M_PI}};
  for (auto& aCase : aCases)
    for (int aDeg = 0; aDeg < 360; aDeg += 45)
    {
      const TopoDS_Edge anEdge = arc(aDeg * M_PI / 180, THE_R, aCase.myV0, aCase.myV1);
      double            aFirst, aLast;
      const gp_Circ     aCirc =
        Handle(Geom_Circle)::DownCast(BRep_Tool::Curve(anEdge, aFirst, aLast))
          ->Circ();
      const double aGap = gp_Lin(gp_Ax1(THE_C, gp::DZ())).Distance(aCirc.Location()) - aCirc.Radius();
      BRepPrimAPI_MakeRevol aMaker(anEdge, gp_Ax1(THE_C, gp::DZ()), M_PI / 2);
      const bool            isTorus = !Handle(Geom_ToroidalSurface)::DownCast(
                              BRep_Tool::Surface(TopoDS::Face(aMaker.Shape())))
                              .IsNull();
      char aName[80];
      snprintf(aName, sizeof(aName), "%s %3d R-r %8.1e %s", aCase.myName, aDeg, aGap,
               isTorus ? "torus" : "rev");
      // Area per radian: r^2 times the integral of 1 + cos v.
      const double aUnit = THE_R * THE_R
                           * std::abs(aCase.myV1 + std::sin(aCase.myV1) - aCase.myV0
                                      - std::sin(aCase.myV0));
      printf("%-42s", aName);
      sweep("", anEdge, aUnit);
    }
}

static void controls()
{
  for (int aDeg : {0, 270, 315})
  {
    const double a = aDeg * M_PI / 180;
    printf("bearing %d\n", aDeg);
    sweep("  ring torus, R=5 r=3", arc(a, 5, 0.25 * M_PI, 1.5 * M_PI), 0);
    sweep("  ring torus, full meridian",
          BRepBuilderAPI_MakeEdge(
            gp_Circ(gp_Ax2(at(a, 5, 0), gp_Dir(std::sin(a), -std::cos(a), 0)), THE_R))
            .Edge(),
          0);
    sweep("  spindle torus, R=1 r=3, outer", arc(a, 1, -0.5 * M_PI, 0.5 * M_PI), 0);
    sweep("  spindle torus, R=1 r=3, inner", arc(a, 1, 0.75 * M_PI, 1.25 * M_PI), 0);
    sweep("  sphere, quarter from the pole", arc(a, 0, 0.5 * M_PI, 0), 0);
    sweep("  sphere, half", arc(a, 0, -0.5 * M_PI, 0.5 * M_PI), 0);
  }
}

// Upstream OCCT#1566: a quarter disk whose arc ends d off the axis, revolved into a solid.
static void gap()
{
  const gp_Ax1 anAxis(gp::Origin(), gp::DZ());
  for (double d : {0.0, 1e-12, 1e-8, 1e-7, 2e-7, 1e-6})
  {
    const double  r = 1 - d;
    const gp_Circ aCirc(gp_Ax2(gp_Pnt(1, 0, 1), gp_Dir(0, -1, 0), gp_Dir(-1, 0, 0)), r);
    const gp_Pnt  A(d, 0, 1), B(1, 0, d), C(1, 0, 1);
    const TopoDS_Face aFace = BRepBuilderAPI_MakeFace(
      BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(aCirc, A, B), BRepBuilderAPI_MakeEdge(B, C),
                              BRepBuilderAPI_MakeEdge(C, A))
        .Wire(),
      true);
    printf("d %-7.0e", d);
    for (int aDeg : THE_ANGLES)
    {
      const double          anAngle = aDeg * M_PI / 180;
      BRepPrimAPI_MakeRevol aMaker(aFace, anAxis, anAngle);
      GProp_GProps          aProps;
      BRepGProp::VolumeProperties(aMaker.Shape(), aProps);
      const double anExpected = M_PI * r * r / 4 * (1 - 4 * r / (3 * M_PI)) * std::abs(anAngle);
      printf("  %4d %.6f %s", aDeg, std::abs(aProps.Mass()) / anExpected,
             BRepCheck_Analyzer(aMaker.Shape()).IsValid() ? "ok" : "BAD");
    }
    printf("\n");
  }
}

// The arc of the issue, at its eight bearings: an eighth of a circle from the axis upwards.
static void issue()
{
  for (int aDeg = 0; aDeg < 360; aDeg += 45)
  {
    const double a = aDeg * M_PI / 180;
    Handle(Geom_TrimmedCurve) aCurve =
      GC_MakeArcOfCircle(at(a, 0, 0),
                         at(a, THE_R * (1 - std::cos(M_PI / 8)), THE_R * std::sin(M_PI / 8)),
                         at(a, THE_R * (1 - std::cos(M_PI / 4)), THE_R * std::sin(M_PI / 4)))
        .Value();
    char aName[40];
    snprintf(aName, sizeof(aName), "issue bearing %3d", aDeg);
    sweep(aName, BRepBuilderAPI_MakeEdge(aCurve).Edge(),
          THE_R * THE_R * (M_PI / 4 - std::sin(M_PI / 4)));
  }
}

static bool hasTorus(const TopoDS_Shape& theShape)
{
  for (TopExp_Explorer anExp(theShape, TopAbs_FACE); anExp.More(); anExp.Next())
    if (!Handle(Geom_ToroidalSurface)::DownCast(BRep_Tool::Surface(TopoDS::Face(anExp.Current())))
           .IsNull())
      return true;
  return false;
}

// BRepFeat_MakeRevol goes through LocOpe_Revol to the same sweep. The base is a box whose side face
// is the sketch plane; the profile is bounded by a quarter arc starting on the axis. Only the
// bearings whose result holds a torus surface are printed.
static void feature()
{
  const gp_Ax1 anAxis(THE_C, gp::DZ());
  for (int aStep = 0; aStep < 64; ++aStep)
  {
    const double a = aStep * M_PI / 32;
    Handle(Geom_TrimmedCurve) aCurve =
      GC_MakeArcOfCircle(at(a, 0, 0),
                         at(a, THE_R * (1 - std::sqrt(0.5)), THE_R * std::sqrt(0.5)),
                         at(a, THE_R, THE_R))
        .Value();
    const TopoDS_Face aProfile = BRepBuilderAPI_MakeFace(
      BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(aCurve).Edge(),
                              BRepBuilderAPI_MakeEdge(at(a, THE_R, THE_R), at(a, THE_R, 0)),
                              BRepBuilderAPI_MakeEdge(at(a, THE_R, 0), at(a, 0, 0)))
        .Wire(),
      true);
    gp_Trsf aTurn;
    aTurn.SetRotation(anAxis, a);
    TopoDS_Shape aBase =
      BRepPrimAPI_MakeBox(THE_C.Translated(gp_Vec(0, -2, -1)), THE_C.Translated(gp_Vec(6, 0, 4)))
        .Shape();
    aBase.Move(aTurn);
    bool isTorus = false;
    for (int aDeg : {90, 270})
    {
      BRepFeat_MakeRevol aFeat(aBase, aProfile, TopoDS_Face(), anAxis, 1, false);
      aFeat.Perform(aDeg * M_PI / 180);
      if (!aFeat.IsDone())
      {
        printf("feature step %2d angle %3d not done\n", aStep, aDeg);
        continue;
      }
      // The torus is looked for at a quarter turn and the same bearing kept for the other angle.
      if (aDeg == 90)
        isTorus = hasTorus(aFeat.Shape());
      if (!isTorus)
        continue;
      GProp_GProps aProps;
      BRepGProp::VolumeProperties(aFeat.Shape(), aProps);
      // Box (6 x 2 x 5) plus Pappus: the quarter disk of radius r centred at rho = r.
      const double aMoment = THE_R * THE_R * THE_R * (M_PI / 4 - 1. / 3);
      const double aTheory = 60 + aMoment * aDeg * M_PI / 180;
      printf("feature step %2d angle %3d volume %.6f (expected %.6f) %s\n",
             aStep, aDeg, aProps.Mass(), aTheory,
             BRepCheck_Analyzer(aFeat.Shape()).IsValid() ? "ok" : "BAD");
    }
  }
}

int main()
{
  setvbuf(stdout, nullptr, _IONBF, 0);
  issue();
  horn();
  controls();
  gap();
  feature();
}
