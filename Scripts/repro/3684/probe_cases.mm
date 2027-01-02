// #3684: other auxiliary-spine sweeps, to show what the proposed change to
// GeomFill_GuideTrihedronPlan (proposed-GeomFill_GuideTrihedronPlan.patch) moves and what it
// leaves alone. Run one case per process, under a time limit: probe_cases <case> [deflection angle].
// Compile line as in probe_mesh.mm, with this file. To measure the change without rebuilding the
// kernel, compile the patched GeomFill_GuideTrihedronPlan.cxx against the same headers and put
// its object file before -lOCCT-macos: the linker then takes the class from the object.
#include "sweep.hxx"

#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepGProp.hxx>
#include <BRepMesh_IncrementalMesh.hxx>
#include <BRepOffsetAPI_MakePipeShell.hxx>
#include <BRep_Tool.hxx>
#include <GC_MakeCircle.hxx>
#include <GProp_GProps.hxx>
#include <Poly_Triangulation.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <chrono>

static TopoDS_Wire wireOf(const Handle(Geom_Curve)& c)
{
  return BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(c).Edge()).Wire();
}

static TopoDS_Wire wireOf(const Handle(Geom_Curve)& c, double first, double last)
{
  return BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(c, first, last).Edge()).Wire();
}

static Handle(Geom_Curve) circle(double radius, double z, double startAngle)
{
  const gp_Ax2 axes(gp_Pnt(0, 0, z), gp::DZ(), gp_Dir(cos(startAngle), sin(startAngle), 0));
  return GC_MakeCircle(axes, radius).Value();
}

// A square of side 4 centred on (12, 0, 0), in the plane y = 0.
static TopoDS_Wire squareAt12()
{
  BRepBuilderAPI_MakePolygon poly;
  const double               sq[4][2] = {{2, 2}, {-2, 2}, {-2, -2}, {2, -2}};
  for (const auto& s : sq)
    poly.Add(gp_Pnt(12 + s[0], 0, s[1]));
  poly.Close();
  return poly.Wire();
}

int main(int argc, char** argv)
{
  if (argc < 2)
    return 2;
  const int   which = atoi(argv[1]);
  const char* name  = "";
  TopoDS_Wire spine, profile, guide;
  switch (which)
  {
    case 0: {
      name          = "the issue: closed spline spine, closed spline guide";
      const Sweep w = makeSweep();
      spine = w.spine, profile = w.profile, guide = w.guide;
      break;
    }
    case 1:
      name  = "circle spine, concentric circle guide, both starting at angle 0";
      spine = wireOf(circle(12, 0, 0)), guide = wireOf(circle(9, 0, 0)), profile = squareAt12();
      break;
    case 2:
      name  = "circle spine, circle guide starting a quarter turn later";
      spine = wireOf(circle(12, 0, 0)), guide = wireOf(circle(9, 0, M_PI / 2));
      profile = squareAt12();
      break;
    case 3:
      name  = "circle spine, circle guide starting just after the spine's start";
      spine = wireOf(circle(12, 0, 0)), guide = wireOf(circle(9, 0, 0.05));
      profile = squareAt12();
      break;
    case 4:
      name  = "circle spine, circle guide starting just before the spine's start";
      spine = wireOf(circle(12, 0, 0)), guide = wireOf(circle(9, 0, -0.05));
      profile = squareAt12();
      break;
    case 5:
      name  = "open arc spine, open arc guide that overshoots it at both ends";
      spine = wireOf(circle(12, 0, 0), 0, 4), guide = wireOf(circle(9, 0, -0.2), 0, 4.4);
      profile = squareAt12();
      break;
    case 6: {
      name = "circle spine, closed guide of 12 straight edges";
      BRepBuilderAPI_MakePolygon poly;
      for (int i = 0; i < 12; ++i)
        poly.Add(gp_Pnt(9 * cos(i * M_PI / 6 + 0.1), 9 * sin(i * M_PI / 6 + 0.1), 0));
      poly.Close();
      spine = wireOf(circle(12, 0, 0)), guide = poly.Wire(), profile = squareAt12();
      break;
    }
    default:
      return 2;
  }
  printf("case %d, %s\n", which, name);
  BRepOffsetAPI_MakePipeShell pipe(spine);
  pipe.SetIsBuildHistory(false);
  pipe.SetMode(guide, false);
  pipe.Add(profile);
  const auto buildStart = std::chrono::steady_clock::now();
  pipe.Build();
  const double buildSeconds =
    std::chrono::duration<double>(std::chrono::steady_clock::now() - buildStart).count();
  if (!pipe.IsDone())
  {
    printf("  done=0\n");
    return 0;
  }
  pipe.MakeSolid();
  const TopoDS_Shape s = pipe.Shape();
  GProp_GProps       mass;
  BRepGProp::VolumeProperties(s, mass, true);
  printf("  done=1 valid=%d errorOnSurface=%.3g volume=%.3f build %.2f s\n",
         BRepCheck_Analyzer(s).IsValid(), pipe.ErrorOnSurface(), mass.Mass(), buildSeconds);
  fflush(stdout);
  if (argc < 4)
    return 0;
  const auto               start = std::chrono::steady_clock::now();
  BRepMesh_IncrementalMesh mesher(s, atof(argv[2]), false, atof(argv[3]));
  int                      triangles = 0;
  for (TopExp_Explorer f(s, TopAbs_FACE); f.More(); f.Next())
  {
    TopLoc_Location                   location;
    const Handle(Poly_Triangulation)& t =
      BRep_Tool::Triangulation(TopoDS::Face(f.Current()), location);
    if (!t.IsNull())
      triangles += t->NbTriangles();
  }
  printf("  mesh %s %s: %.2f s, %d triangles\n", argv[2], argv[3],
         std::chrono::duration<double>(std::chrono::steady_clock::now() - start).count(),
         triangles);
}
