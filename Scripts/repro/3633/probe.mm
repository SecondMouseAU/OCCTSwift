// #3633 ground truth: which BRepBndLib box moves when a shape is meshed.
//
// A radius 5, height 6 cylinder (the M10 blank of the issue), measured before meshing and after
// BRepMesh_IncrementalMesh at two deflections. Every box call is one the Draw `bounding` command
// can make (BRepTest_BasicCommands.cxx): default is Add(useTriangulation = true),
// -notriangulation turns that off, -optimal selects AddOptimal.
//
// Kernel: the pinned asset Package.swift resolves. Build and run:
//   KERNEL=.build/artifacts/<package>/OCCT/OCCT.xcframework/macos-arm64
//   clang++ -std=c++17 -ObjC++ -w -I"$KERNEL/Headers" -L"$KERNEL" -lOCCT-macos \
//     -framework Foundation -framework AppKit -lz -lc++ Scripts/repro/3633/probe.mm -o probe3633
//   ./probe3633
#include <BRepBndLib.hxx>
#include <BRepMesh_IncrementalMesh.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <Bnd_Box.hxx>
#include <Bnd_OBB.hxx>
#include <TopoDS_Shape.hxx>
#include <cstdio>

static void report(const char* name, const Bnd_Box& box)
{
  double x0, y0, z0, x1, y1, z1;
  box.Get(x0, y0, z0, x1, y1, z1);
  printf("  %-34s x [%+.7f, %+.7f]  z [%+.7f, %+.7f]\n", name, x0, x1, z0, z1);
}

static void measure(const TopoDS_Shape& s)
{
  for (int tri = 1; tri >= 0; --tri)
  {
    Bnd_Box a, o;
    BRepBndLib::Add(s, a, tri);
    BRepBndLib::AddOptimal(s, o, tri, false);
    report(tri ? "Add(useTriangulation=true)" : "Add(useTriangulation=false)", a);
    report(tri ? "AddOptimal(useTriangulation=true)" : "AddOptimal(useTriangulation=false)", o);
    Bnd_OBB obb;
    BRepBndLib::AddOBB(s, obb, tri, false, false);
    printf("  %-34s half sizes %.7f %.7f %.7f\n",
           tri ? "AddOBB(useTriangulation=true)" : "AddOBB(useTriangulation=false)",
           obb.XHSize(), obb.YHSize(), obb.ZHSize());
  }
}

int main()
{
  for (double deflection : {0.0, 0.02, 0.5})
  {
    TopoDS_Shape cyl = BRepPrimAPI_MakeCylinder(5.0, 6.0).Shape();
    if (deflection > 0)
      BRepMesh_IncrementalMesh mesher(cyl, deflection);
    printf("deflection %g\n", deflection);
    measure(cyl);
  }
  return 0;
}
