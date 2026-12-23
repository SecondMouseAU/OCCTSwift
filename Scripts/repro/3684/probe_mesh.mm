// #3684: what the auxiliary-spine sweep builds, and what meshing it costs.
//
// Compile (from the repo root, after `swift build` has resolved the pinned kernel asset):
//   X=$(echo .build/artifacts/*/OCCT/OCCT.xcframework/macos-arm64)
//   clang++ -std=c++17 -ObjC++ -O1 -w -I"$X/Headers" -L"$X" -lOCCT-macos \
//     -framework Foundation -framework AppKit -lz -lc++ \
//     Scripts/repro/3684/probe_mesh.mm -o /tmp/probe3684
// Run: probe3684 [linearDeflection angularDeflection]. With no argument nothing is meshed.
// MODE=frenet or MODE=curv (CurvilinearEquivalence on) are the two controls.
// 0.1 / 0.2 and finer run for minutes and grow without bound: run them under a time limit.
#include "sweep.hxx"

#include <BRepCheck_Analyzer.hxx>
#include <BRepGProp.hxx>
#include <GProp_GProps.hxx>
#include <BRepMesh_IncrementalMesh.hxx>
#include <BRepOffsetAPI_MakePipeShell.hxx>
#include <BRepTools.hxx>
#include <BRep_Tool.hxx>
#include <Geom_BSplineSurface.hxx>
#include <Poly_Triangulation.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <chrono>

int main(int argc, char** argv)
{
  const Sweep                 w = makeSweep();
  BRepOffsetAPI_MakePipeShell pipe(w.spine);
  pipe.SetIsBuildHistory(false); // as occtPipeShellFinish does
  const char* mode = getenv("MODE");
  if (mode && !strcmp(mode, "frenet"))
    pipe.SetMode(false);
  else
    pipe.SetMode(w.guide, mode && !strcmp(mode, "curv"));
  pipe.Add(w.profile);
  pipe.Build();
  pipe.MakeSolid();
  const TopoDS_Shape s = pipe.Shape();
  printf("done=%d valid=%d errorOnSurface=%g\n", pipe.IsDone(), BRepCheck_Analyzer(s).IsValid(),
         pipe.ErrorOnSurface());

  GProp_GProps mass;
  BRepGProp::VolumeProperties(s, mass, true); // as Shape.volume measures it
  printf("volume=%.3f\n", mass.Mass());

  // The first face, looked at along one corner rail of the square profile.
  TopExp_Explorer             e(s, TopAbs_FACE);
  Handle(Geom_BSplineSurface) b =
    Handle(Geom_BSplineSurface)::DownCast(BRep_Tool::Surface(TopoDS::Face(e.Current())));
  double u1, u2, v1, v2;
  b->Bounds(u1, u2, v1, v2);
  printf("face 1: degree %d x %d, poles %d x %d, V knots %d; first V knots (fraction):",
         b->UDegree(), b->VDegree(), b->NbUPoles(), b->NbVPoles(), b->NbVKnots());
  for (int k = 1; k <= b->NbVKnots(); ++k)
    if (k <= 8 || k > b->NbVKnots() - 8)
      printf(" %.5f", (b->VKnot(k) - v1) / (v2 - v1));
  printf("\n");
  double turn = 0, turnAt = 0;
  gp_Vec previous;
  for (int i = 0; i <= 20000; ++i)
  {
    gp_Pnt p;
    gp_Vec du, dv;
    b->D1(u1, v1 + (v2 - v1) * i / 20000.0, p, du, dv);
    if (i && previous.Angle(dv) > turn)
    {
      turn   = previous.Angle(dv);
      turnAt = i / 20000.0;
    }
    previous = dv;
  }
  printf("corner rail: largest turn between 20000 samples %.4f rad, at %.5f\n", turn, turnAt);
  fflush(stdout);
  if (argc < 3)
    return 0;

  const double             deflection = atof(argv[1]), angle = atof(argv[2]);
  const auto               start = std::chrono::steady_clock::now();
  BRepMesh_IncrementalMesh mesher(s, deflection, false, angle);
  const double             seconds =
    std::chrono::duration<double>(std::chrono::steady_clock::now() - start).count();
  int triangles = 0;
  for (TopExp_Explorer f(s, TopAbs_FACE); f.More(); f.Next())
  {
    TopLoc_Location                   location;
    const Handle(Poly_Triangulation)& t =
      BRep_Tool::Triangulation(TopoDS::Face(f.Current()), location);
    if (t.IsNull())
      continue;
    triangles += t->NbTriangles();
    printf("  face: %d triangles, achieved deflection %g\n", t->NbTriangles(), t->Deflection());
  }
  printf("deflection %g angle %g: %.2f s, %d triangles\n", deflection, angle, seconds, triangles);
}
