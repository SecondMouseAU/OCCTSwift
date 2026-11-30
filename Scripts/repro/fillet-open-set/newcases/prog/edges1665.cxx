// OCCT#1665 helper: lists the edges of a shape numbered as DRAW `explode s e` (same as dprobe), with the adjacent face types and the
// angle between the outward face normals at the edge midpoint (0 = tangent / smooth join, larger = crease). Used to pick the
// fillet candidates among the 24 edges of the reporter's solid, since the issue does not say which edges were selected.
// Compile (macOS, against the IR snapshot; adjust IR to the snapshot directory):
//   IR=<scratchpad>/fillets/matrix/snap/ir; clang++ -std=c++17 -I$IR/inc edges1665.cxx -o edges1665 -L$IR/lib -lTKTopAlgo -lTKBRep -lTKG3d -lTKG2d -lTKGeomBase -lTKMath -lTKernel -lTKGeomAlgo -lTKShHealing -Wl,-rpath,$IR/lib
// Run: edges1665 shape.brep
#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepGProp.hxx>
#include <BRepTools.hxx>
#include <BRep_Builder.hxx>
#include <BRep_Tool.hxx>
#include <GProp_GProps.hxx>
#include <Geom2d_Curve.hxx>
#include <NCollection_IndexedDataMap.hxx>
#include <NCollection_List.hxx>
#include <NCollection_Map.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <TopoDS.hxx>
#include <cmath>
#include <cstdio>
#include <vector>

int main(int argc, char** argv)
{
  TopoDS_Shape s;
  BRep_Builder bb;
  if (argc < 2 || !BRepTools::Read(s, argv[1], bb))
    return 2;
  NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> seen;
  std::vector<TopoDS_Edge>                               E;
  seen.Add(s);
  for (TopExp_Explorer ex(s, TopAbs_EDGE); ex.More(); ex.Next())
    if (seen.Add(ex.Current()))
      E.push_back(TopoDS::Edge(ex.Current()));
  NCollection_IndexedDataMap<TopoDS_Shape, NCollection_List<TopoDS_Shape>, TopTools_ShapeMapHasher> anc;
  TopExp::MapShapesAndAncestors(s, TopAbs_EDGE, TopAbs_FACE, anc);
  static const char* surfName[] = {"plane", "cylinder", "cone", "sphere", "torus", "bezier", "bspline", "revolution", "extrusion", "offset", "other"};
  for (size_t i = 0; i < E.size(); ++i)
  {
    const TopoDS_Edge& e   = E[i];
    BRepAdaptor_Curve  c(e);
    GProp_GProps       g;
    BRepGProp::LinearProperties(e, g);
    const int idx = anc.FindIndex(e);
    std::vector<gp_Vec> normals;
    std::vector<int>    types;
    for (const auto& fs : anc(idx))
    {
      const TopoDS_Face f = TopoDS::Face(fs);
      double            a, b;
      auto              pc = BRep_Tool::CurveOnSurface(e, f, a, b);
      if (pc.IsNull())
        continue;
      gp_Pnt2d     uv = pc->Value(0.5 * (a + b));
      BRepAdaptor_Surface sa(f);
      gp_Pnt       p;
      gp_Vec       du, dv;
      sa.D1(uv.X(), uv.Y(), p, du, dv);
      gp_Vec n = du.Crossed(dv);
      if (n.Magnitude() < 1e-12)
        continue;
      n.Normalize();
      if (f.Orientation() == TopAbs_REVERSED)
        n.Reverse();
      normals.push_back(n);
      types.push_back((int)sa.GetType());
    }
    double ang = -1;
    if (normals.size() == 2)
      ang = std::acos(std::max(-1.0, std::min(1.0, normals[0].Dot(normals[1])))) * 180.0 / M_PI;
    printf("edge %2d curve=%d len=%.3f faces=%d", (int)i + 1, (int)c.GetType(), g.Mass(), (int)anc(idx).Size());
    for (int t : types)
      printf(" %s", t >= 0 && t <= 9 ? surfName[t] : "other");
    printf(" normal_angle_deg=%.2f%s%s\n", ang, BRep_Tool::Degenerated(e) ? " DEGENERATED" : "", normals.size() < 2 ? " (<2 face normals)" : "");
  }
  return 0;
}
