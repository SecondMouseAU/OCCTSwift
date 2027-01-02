// A void that touches the faces of its solid, filleted: the kernel answers a solid with no void.
// The same void clear of the faces is kept. One line each, with the bound of check.h.
#include "check.h"
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeSphere.hxx>
#include <BRepBuilderAPI_MakeSolid.hxx>
#include <BRep_Builder.hxx>
#include <TopoDS_Solid.hxx>
#include <cstdio>
static double vol(const TopoDS_Shape& s) { GProp_GProps g; BRepGProp::VolumeProperties(s, g); return g.Mass(); }
static int count(const TopoDS_Shape& s, TopAbs_ShapeEnum t) { TopTools_IndexedMapOfShape m; TopExp::MapShapes(s, t, m); return m.Extent(); }
static void run(const char* name, const TopoDS_Shape& solid, bool oneEdge)
{
  BRepFilletAPI_MakeFillet mk(solid);
  int n = 0;
  for (TopExp_Explorer e(solid, TopAbs_EDGE); e.More(); e.Next())
  {
    const TopoDS_Edge& ed = TopoDS::Edge(e.Current());
    if (BRep_Tool::Degenerated(ed) || BRepAdaptor_Curve(ed).GetType() != GeomAbs_Line) continue;
    if (mk.Contour(ed) == 0) { mk.Add(0.5, ed); ++n; }
    if (oneEdge) break;
  }
  FilletSpan span = filletSpan(mk);
  mk.Build();
  if (!mk.IsDone()) { std::printf("%s: not done\n", name); return; }
  TopoDS_Shape out = mk.Shape();
  double reach = filletReach(mk, span, out), bound = filletVolumeBound(span, reach);
  std::printf("%s: edges %d, in: shells %d faces %d V %.6f; out: valid %d shells %d faces %d V %.6f; change %+.6f bound %.4f share %.4f\n",
              name, n, count(solid, TopAbs_SHELL), count(solid, TopAbs_FACE), vol(solid),
              (int)BRepCheck_Analyzer(out).IsValid(), count(out, TopAbs_SHELL), count(out, TopAbs_FACE), vol(out),
              vol(out) - vol(solid), bound, std::abs(vol(out) - vol(solid)) / bound);
}
int main()
{
  TopoDS_Shape box = BRepPrimAPI_MakeBox(gp_Pnt(-5, -5, -5), gp_Pnt(5, 5, 5)).Shape();
  for (double r : {5.0, 4.9, 3.0, 1.0})
  {
    TopoDS_Shape cut = BRepAlgoAPI_Cut(box, BRepPrimAPI_MakeSphere(r).Shape()).Shape();
    char nm[96];
    std::snprintf(nm, 96, "cube 10 less a central sphere r %g, every straight edge", r);
    run(nm, cut, false);
    std::snprintf(nm, 96, "cube 10 less a central sphere r %g, one edge", r);
    run(nm, cut, true);
  }
  TopoDS_Shape cut = BRepAlgoAPI_Cut(box, BRepPrimAPI_MakeBox(gp_Pnt(-2, -2, -2), gp_Pnt(2, 2, 2)).Shape()).Shape();
  run("cube 10 less a central cube 4, every straight edge (the void's too)", cut, false);
  return 0;
}
