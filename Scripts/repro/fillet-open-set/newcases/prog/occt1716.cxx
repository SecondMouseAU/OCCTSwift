// OCCT#1716: BRepFilletAPI_MakeFillet::NbSurfaces() after a Build() that fails (IsDone() false).
// Compile (macOS, against the IR snapshot; adjust IR to the snapshot directory):
//   IR=<scratchpad>/fillets/matrix/snap/ir; clang++ -std=c++17 -I$IR/inc occt1716.cxx -o occt1716 -L$IR/lib -lTKFillet -lTKBool -lTKBO -lTKPrim -lTKShHealing -lTKGeomAlgo -lTKTopAlgo -lTKBRep -lTKG3d -lTKG2d -lTKGeomBase -lTKMath -lTKernel -Wl,-rpath,$IR/lib
// Run: occt1716 SHAPE R QUERY
//   SHAPE  hub     the issue's description rebuilt: cylinder r95 along X, x in [-70,70], fused with three r80 cylinders
//                  along Z (z in [0,135]) rotated 0/120/240 deg about X, cut to the slab |x|<=70; the edges filleted are
//                  the arm/disc intersection curves (an r80 cylindrical face meets the r95 cylindrical face)
//          box     control: 10 x 10 x 10 box, one edge, R as given (R=10 and R=100 make Build fail)
//   R      fillet radius (the issue: 17 and 40 fail, 15 builds)
//   QUERY  nbsurf  (default) call NbSurfaces() after Build, the call the issue reports as a SIGSEGV
//          ncomp   call NbComputedSurfaces(1) instead
//          csurf   call ComputedSurface(1,1) instead
//          none    call nothing after Build (state only)
// IMPORTANT, faithfulness: the issue says the reproducer blend.cpp is attached but the issue body carries no link and has no
// comments, so the original file could not be fetched. The shape is rebuilt from the prose only (see SHAPE hub).
// The program prints BUILD/STAGE lines first, so a crash in the query is visible as CRASH with the stage reached.
#include <BRepAdaptor_Surface.hxx>
#include <BRepAlgoAPI_Common.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <GProp_GProps.hxx>
#include <NCollection_IndexedDataMap.hxx>
#include <NCollection_List.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <TopoDS.hxx>
#include <gp_Ax1.hxx>
#include <gp_Ax2.hxx>
#include <gp_Cylinder.hxx>
#include <gp_Trsf.hxx>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

static bool isCylFace(const TopoDS_Shape& f, double radius, bool alongX)
{
  BRepAdaptor_Surface s(TopoDS::Face(f));
  if (s.GetType() != GeomAbs_Cylinder)
    return false;
  gp_Cylinder c = s.Cylinder();
  if (std::abs(c.Radius() - radius) > 1e-6)
    return false;
  const double dx = std::abs(c.Axis().Direction().X());
  return alongX ? dx > 1 - 1e-9 : dx < 1e-9;
}

int main(int argc, char** argv)
{
  const char*  shapeKind = argc > 1 ? argv[1] : "hub";
  const double R         = argc > 2 ? atof(argv[2]) : 17.0;
  const char*  query     = argc > 3 ? argv[3] : "nbsurf";
  TopoDS_Shape body;
  std::vector<TopoDS_Edge> sel;
  try
  {
    if (!strcmp(shapeKind, "box"))
    {
      body = BRepPrimAPI_MakeBox(10, 10, 10).Shape();
      NCollection_IndexedMap<TopoDS_Shape, TopTools_ShapeMapHasher> edges;
      TopExp::MapShapes(body, TopAbs_EDGE, edges);
      sel.push_back(TopoDS::Edge(edges(10)));
    }
    else
    {
      const double halfLen = 70, discR = 95, armR = 80, armLen = 135;
      TopoDS_Shape disc = BRepPrimAPI_MakeCylinder(gp_Ax2(gp_Pnt(-halfLen, 0, 0), gp_Dir(1, 0, 0)), discR, 2 * halfLen).Shape();
      TopoDS_Shape arm0 = BRepPrimAPI_MakeCylinder(gp_Ax2(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), armR, armLen).Shape();
      TopoDS_Shape fused = disc;
      for (int k = 0; k < 3; ++k)
      {
        gp_Trsf t;
        t.SetRotation(gp_Ax1(gp_Pnt(0, 0, 0), gp_Dir(1, 0, 0)), k * 2.0 * M_PI / 3.0);
        TopoDS_Shape arm = BRepBuilderAPI_Transform(arm0, t, true).Shape();
        fused = BRepAlgoAPI_Fuse(fused, arm).Shape();
      }
      TopoDS_Shape slab = BRepPrimAPI_MakeBox(gp_Pnt(-halfLen, -500, -500), 2 * halfLen, 1000, 1000).Shape();
      body = BRepAlgoAPI_Common(fused, slab).Shape();
      NCollection_IndexedDataMap<TopoDS_Shape, NCollection_List<TopoDS_Shape>, TopTools_ShapeMapHasher> anc;
      TopExp::MapShapesAndAncestors(body, TopAbs_EDGE, TopAbs_FACE, anc);
      for (int i = 1; i <= anc.Extent(); ++i)
      {
        bool hasDisc = false, hasArm = false;
        for (const auto& f : anc(i))
        {
          hasDisc = hasDisc || isCylFace(f, discR, true);
          hasArm  = hasArm || isCylFace(f, armR, false);
        }
        if (hasDisc && hasArm)
          sel.push_back(TopoDS::Edge(anc.FindKey(i)));
      }
      GProp_GProps g;
      BRepGProp::VolumeProperties(body, g);
      printf("STAGE body valid=%d vol=%.6g arm_disc_edges=%d\n", BRepCheck_Analyzer(body).IsValid() ? 1 : 0, g.Mass(),
             (int)sel.size());
      fflush(stdout);
      if (sel.empty())
      {
        printf("RESULT setup_failed no_arm_disc_edges\n");
        return 0;
      }
    }
    BRepFilletAPI_MakeFillet mk(body);
    for (const auto& e : sel)
      mk.Add(R, e);
    mk.Build();
    printf("BUILD IsDone=%d valid=%d nbContours=%d faultyContours=%d faultyVertices=%d hasResult=%d\n",
           mk.IsDone() ? 1 : 0, mk.IsDone() ? (BRepCheck_Analyzer(mk.Shape()).IsValid() ? 1 : 0) : -1, mk.NbContours(),
           mk.NbFaultyContours(), mk.NbFaultyVertices(), mk.HasResult() ? 1 : 0);
    fflush(stdout);
    int value = -99;
    if (!strcmp(query, "none"))
    {
      printf("RESULT shape=%s R=%g IsDone=%d query=none\n", shapeKind, R, mk.IsDone() ? 1 : 0);
      return 0;
    }
    printf("STAGE calling %s\n", query);
    fflush(stdout);
    if (!strcmp(query, "ncomp"))
      value = mk.NbComputedSurfaces(1);
    else if (!strcmp(query, "csurf"))
      value = mk.ComputedSurface(1, 1).IsNull() ? 0 : 1;
    else
      value = mk.NbSurfaces();
    printf("RESULT shape=%s R=%g IsDone=%d %s returned %d\n", shapeKind, R, mk.IsDone() ? 1 : 0, query, value);
  }
  catch (Standard_Failure const& e)
  {
    printf("RESULT shape=%s R=%g query=%s EXC %s\n", shapeKind, R, query, e.GetMessageString());
  }
  return 0;
}
