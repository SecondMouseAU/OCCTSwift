// OCCT#1704 (partial, the part expressible without DataExchange): builds the issue's concave full-turn toroidal fillet in code and
// reports whether the fillet FACE itself is sound. The reported defect is in the STEP writer (TopoDSToStep_MakeStepWire / FACE_BOUND
// sense), which this build cannot run, so the STEP part is NOT EXPRESSIBLE here. What the issue says about the face before the
// writer touches it is checked: valid, area 2134.449, torus frame indirect (Direct()==false), and that ShapeCustom::DirectFaces (the
// ToSTEP.exec.op step the issue names) leaves it valid.
// Compile (macOS, against the IR snapshot; adjust IR to the snapshot directory):
//   IR=<scratchpad>/fillets/matrix/snap/ir; clang++ -std=c++17 -I$IR/inc occt1704.cxx -o occt1704 -L$IR/lib -lTKFillet -lTKBool -lTKBO -lTKPrim -lTKShHealing -lTKGeomAlgo -lTKTopAlgo -lTKBRep -lTKG3d -lTKG2d -lTKGeomBase -lTKMath -lTKernel -Wl,-rpath,$IR/lib
// Inputs as in the issue: plate box (-100,-100,-20) 200 x 200 x 20, cylinder axis +z at the origin r = 38.1 - 6.35, h = 60, fused;
// fillet r = 6.35 on the circle (radius 31.75, z = 0) at the foot of the cylinder.
#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <GProp_GProps.hxx>
#include <Geom_ToroidalSurface.hxx>
#include <ShapeCustom.hxx>
#include <Standard_Failure.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <cmath>
#include <cstdio>

static void report(const char* label, const TopoDS_Shape& shape)
{
  for (TopExp_Explorer ex(shape, TopAbs_FACE); ex.More(); ex.Next())
  {
    const TopoDS_Face f = TopoDS::Face(ex.Current());
    BRepAdaptor_Surface sa(f);
    if (sa.GetType() != GeomAbs_Torus)
      continue;
    GProp_GProps g;
    BRepGProp::SurfaceProperties(f, g);
    const gp_Torus t = sa.Torus();
    printf("DETAIL %s toroidal face: orientation=%d valid=%d area=%.3f torus_R=%.3f r=%.3f frame_direct=%d\n", label,
           (int)f.Orientation(), BRepCheck_Analyzer(f).IsValid() ? 1 : 0, g.Mass(), t.MajorRadius(), t.MinorRadius(),
           t.Position().Direct() ? 1 : 0);
  }
}

int main()
{
  try
  {
    const TopoDS_Shape plate = BRepPrimAPI_MakeBox(gp_Pnt(-100, -100, -20), 200, 200, 20).Shape();
    const TopoDS_Shape cyl   = BRepPrimAPI_MakeCylinder(gp_Ax2(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), 38.1 - 6.35, 60).Shape();
    const TopoDS_Shape fused = BRepAlgoAPI_Fuse(plate, cyl).Shape();
    TopoDS_Edge        foot;
    for (TopExp_Explorer ex(fused, TopAbs_EDGE); ex.More(); ex.Next())
    {
      BRepAdaptor_Curve c(TopoDS::Edge(ex.Current()));
      if (c.GetType() == GeomAbs_Circle && std::abs(c.Circle().Location().Z()) < 1e-6 && std::abs(c.Circle().Radius() - 31.75) < 1e-6)
        foot = TopoDS::Edge(ex.Current());
    }
    if (foot.IsNull())
    {
      printf("RESULT setup_failed no_foot_circle\n");
      return 0;
    }
    BRepFilletAPI_MakeFillet fil(fused);
    fil.Add(6.35, foot);
    fil.Build();
    if (!fil.IsDone())
    {
      printf("RESULT done=0\n");
      return 0;
    }
    const TopoDS_Shape filleted = fil.Shape();
    report("after_fillet", filleted);
    const TopoDS_Shape direct = ShapeCustom::DirectFaces(filleted);
    report("after_DirectFaces", direct);
    printf("RESULT fillet_done=1 fillet_valid=%d after_DirectFaces_valid=%d (STEP writer part not expressible in this build)\n",
           BRepCheck_Analyzer(filleted).IsValid() ? 1 : 0, BRepCheck_Analyzer(direct).IsValid() ? 1 : 0);
  }
  catch (Standard_Failure const& e)
  {
    printf("RESULT EXC %s\n", e.GetMessageString());
  }
  return 0;
}
