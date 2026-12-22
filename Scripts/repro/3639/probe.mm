// #3639: which HLR compounds hold the outer half of a torus's +X outline, seen along -Y.
//
// Measured on kernel-8.0.2-c2 (2026-12-22). View coordinates: x is model Z, y is model X.
//   seam on the silhouette (0 deg): the whole u=0 meridian circle, y [22, 38], is in HCompound and
//     no visible outline reaches y > 30
//   turned 180 deg: the same on the -X side, HCompound y [-38, -22]
//   turned 0.001, 1, 30, 90 deg: the outer half, y [30, 38], is visible
//   HLRBRep_PolyAlgo at 0 deg: the outer half is visible (VCompound), so only the exact HLR does this
//
// Build against the pinned kernel (from the repository root, after `swift build`):
//   X=.build/artifacts/<package>/OCCT/OCCT.xcframework/macos-arm64
//   clang++ -std=c++17 -ObjC++ -w -I$X/Headers -L$X -lOCCT-macos -framework Foundation \
//     -framework AppKit -lz -lc++ Scripts/repro/3639/probe.mm -o probe && ./probe
#include <BRepBndLib.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepMesh_IncrementalMesh.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepPrimAPI_MakeSphere.hxx>
#include <BRepPrimAPI_MakeTorus.hxx>
#include <BRep_Tool.hxx>
#include <Bnd_Box.hxx>
#include <HLRAlgo_Projector.hxx>
#include <HLRBRep_Algo.hxx>
#include <HLRBRep_HLRToShape.hxx>
#include <HLRBRep_PolyAlgo.hxx>
#include <HLRBRep_PolyHLRToShape.hxx>
#include <TopExp_Explorer.hxx>
#include <cstdio>

static void dump(const char* name, const TopoDS_Shape& s)
{
  if (s.IsNull())
  {
    printf("  %-10s -\n", name);
    return;
  }
  for (TopExp_Explorer ex(s, TopAbs_EDGE); ex.More(); ex.Next())
  {
    Bnd_Box b;
    BRepBndLib::AddOptimal(ex.Current(), b, false, false);
    if (b.IsVoid())
      continue;
    double x0, y0, z0, x1, y1, z1;
    b.Get(x0, y0, z0, x1, y1, z1);
    printf("  %-10s x[%8.3f %8.3f] y[%8.3f %8.3f]\n", name, x0, x1, y0, y1);
  }
}

template <class T>
static void dumpAll(T& s)
{
  dump("VSharp", s.VCompound());
  dump("VSmooth", s.Rg1LineVCompound());
  dump("VSewn", s.RgNLineVCompound());
  dump("VOutline", s.OutLineVCompound());
  dump("HSharp", s.HCompound());
  dump("HSmooth", s.Rg1LineHCompound());
  dump("HSewn", s.RgNLineHCompound());
  dump("HOutline", s.OutLineHCompound());
}

static void exact(const char* label, const TopoDS_Shape& s, const gp_Dir& dir)
{
  printf("== exact %s\n", label);
  Handle(HLRBRep_Algo) a = new HLRBRep_Algo();
  a->Add(s);
  a->Projector(HLRAlgo_Projector(gp_Ax2(gp_Pnt(0, 0, 0), dir)));
  a->Update();
  a->Hide();
  HLRBRep_HLRToShape sh(a);
  dumpAll(sh);
}

static void poly(const char* label, const TopoDS_Shape& s, const gp_Dir& dir)
{
  printf("== poly %s\n", label);
  BRepMesh_IncrementalMesh mesh(s, 0.01);
  Handle(HLRBRep_PolyAlgo) a = new HLRBRep_PolyAlgo();
  a->Projector(HLRAlgo_Projector(gp_Ax2(gp_Pnt(0, 0, 0), dir)));
  a->Load(s);
  a->Update();
  HLRBRep_PolyHLRToShape sh;
  sh.Update(a);
  dumpAll(sh);
}

int main()
{
  TopoDS_Shape torus = BRepPrimAPI_MakeTorus(30, 8).Shape();
  gp_Dir       dir(0, -1, 0);
  exact("seam on silhouette", torus, dir);
  for (double deg : {30.0, 1.0, 0.001, 90.0, 180.0})
  {
    gp_Trsf t;
    t.SetRotation(gp::OZ(), deg * M_PI / 180);
    char label[64];
    snprintf(label, sizeof label, "turned %g deg", deg);
    exact(label, BRepBuilderAPI_Transform(torus, t).Shape(), dir);
  }
  poly("seam on silhouette", torus, dir);
  // Whether other seamed primitives do the same.
  exact("cylinder, seam on silhouette", BRepPrimAPI_MakeCylinder(10, 20).Shape(), dir);
  exact("sphere, seam on silhouette", BRepPrimAPI_MakeSphere(10).Shape(), dir);
  return 0;
}
