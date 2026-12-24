// #3720: a multi-section pipe shell misses its sections when the spine's parameter is not its arc
// length.
//
// The spine is straight and 20 long, a degree-2 Bezier with poles x = 0, 2, 20, so only its
// parameterisation differs from a line's. Five 2 x 1 rectangles turn half round along it.
// Measured on kernel-8.0.2-c2: Geom_Line 0 to round-off, Bezier 0.557.
//
// Cause: BRepFill_PipeShell places each section at its arc length (BRepFill_SectionPlacement::
// AbscissaOnPath), and BRepFill_Sweep / GeomFill_SweepFunction then map the location parameter to
// the section parameter linearly within each spine edge.
//
// Build against the pinned kernel (from the repository root, after `swift build`):
//   X=.build/artifacts/<package>/OCCT/OCCT.xcframework/macos-arm64
//   clang++ -std=c++17 -ObjC++ -w -I$X/Headers -L$X -lOCCT-macos -framework Foundation \
//     -framework AppKit -lz -lc++ Scripts/repro/3720/probe.mm -o probe && ./probe
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeVertex.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepExtrema_DistShapeShape.hxx>
#include <BRepOffsetAPI_MakePipeShell.hxx>
#include <Geom_BezierCurve.hxx>
#include <TColgp_Array1OfPnt.hxx>
#include <algorithm>
#include <cmath>
#include <cstdio>

static gp_Pnt corner(double x, int i)
{
  static const double c[4][2] = {{-1, -0.5}, {1, -0.5}, {1, 0.5}, {-1, 0.5}};
  const double        a       = M_PI * x / 20;
  return gp_Pnt(x,
                cos(a) * c[i][0] - sin(a) * c[i][1],
                sin(a) * c[i][0] + cos(a) * c[i][1]);
}

static void sweep(const char* name, const TopoDS_Edge& spine)
{
  BRepOffsetAPI_MakePipeShell pipe(BRepBuilderAPI_MakeWire(spine).Wire());
  pipe.SetMode(gp_Dir(0, 0, 1));
  for (double x : {0.0, 5.0, 10.0, 15.0, 20.0})
  {
    BRepBuilderAPI_MakePolygon poly;
    for (int i = 0; i < 4; ++i)
      poly.Add(corner(x, i));
    poly.Close();
    pipe.Add(poly.Wire());
  }
  pipe.Build();
  if (!pipe.IsDone())
  {
    printf("%-8s not done\n", name);
    return;
  }
  double worst = 0;
  for (double x : {0.0, 5.0, 10.0, 15.0, 20.0})
    for (int i = 0; i < 4; ++i)
    {
      BRepExtrema_DistShapeShape d(BRepBuilderAPI_MakeVertex(corner(x, i)).Vertex(), pipe.Shape());
      worst = std::max(worst, d.Value());
    }
  printf("%-8s worst miss %.6g, approximation error %.3g\n", name, worst, pipe.ErrorOnSurface());
}

int main()
{
  sweep("line", BRepBuilderAPI_MakeEdge(gp_Pnt(0, 0, 0), gp_Pnt(20, 0, 0)).Edge());
  TColgp_Array1OfPnt poles(1, 3);
  poles(1) = gp_Pnt(0, 0, 0);
  poles(2) = gp_Pnt(2, 0, 0);
  poles(3) = gp_Pnt(20, 0, 0);
  sweep("bezier", BRepBuilderAPI_MakeEdge(new Geom_BezierCurve(poles)).Edge());
  return 0;
}
