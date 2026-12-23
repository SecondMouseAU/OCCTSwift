// OCCTSwift#3674: how far BiTgte_Blend carries a ball set on one edge. See README.md.
#include <BiTgte_Blend.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepGProp.hxx>
#include <GProp_GProps.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <NCollection_IndexedMap.hxx>
#include <NCollection_IndexedDataMap.hxx>
#include <NCollection_List.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <Standard_Failure.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <gp_Pnt.hxx>
#include <cstdio>

typedef NCollection_IndexedMap<TopoDS_Shape, TopTools_ShapeMapHasher> Map;

static void run(const char* label, const TopoDS_Shape& s, int edge, double r, bool stop)
{
  Map edges, faces;
  TopExp::MapShapes(s, TopAbs_EDGE, edges);
  TopExp::MapShapes(s, TopAbs_FACE, faces);
  try
  {
    BiTgte_Blend b(s, r, 1e-3, false);
    const TopoDS_Edge e = TopoDS::Edge(edges(edge + 1));
    b.SetEdge(e);
    if (stop)
      for (int i = 1; i <= faces.Extent(); i++)
      {
        bool adj = false;
        for (TopExp_Explorer x(faces(i), TopAbs_EDGE); x.More(); x.Next())
          adj = adj || x.Current().IsSame(e);
        if (!adj)
          b.SetStoppingFace(TopoDS::Face(faces(i)));
      }
    b.Perform(true);
    if (!b.IsDone())
    {
      printf("%s e%d r=%g stop=%d: not done\n", label, edge, r, stop);
      return;
    }
    GProp_GProps v;
    BRepGProp::VolumeProperties(b.Shape(), v);
    int n = 0;
    for (TopExp_Explorer x(b.Shape(), TopAbs_FACE); x.More(); x.Next())
      n++;
    NCollection_IndexedDataMap<TopoDS_Shape, NCollection_List<TopoDS_Shape>, TopTools_ShapeMapHasher> ef;
    TopExp::MapShapesAndAncestors(b.Shape(), TopAbs_EDGE, TopAbs_FACE, ef);
    int free = 0;
    for (int i = 1; i <= ef.Extent(); i++)
      if (ef(i).Extent() == 1)
        free++;
    printf("%s e%d r=%g stop=%d: type %d faces %d blends %d vol %.3f freeEdges %d valid %d\n", label,
           edge, r, stop, (int)b.Shape().ShapeType(), n, b.NbSurfaces(), v.Mass(), free,
           (int)BRepCheck_Analyzer(b.Shape()).IsValid());
  }
  catch (Standard_Failure const& f)
  {
    printf("%s e%d r=%g stop=%d: threw\n", label, edge, r, stop);
  }
}

int main()
{
  TopoDS_Shape box  = BRepPrimAPI_MakeBox(10, 10, 10).Shape();
  TopoDS_Shape slab = BRepPrimAPI_MakeBox(40, 40, 10).Shape();
  TopoDS_Shape wall = BRepPrimAPI_MakeBox(40, 10, 30).Shape();
  TopoDS_Shape l    = BRepAlgoAPI_Fuse(slab, wall).Shape();
  for (int e : {0, 1, 3})
    for (bool stop : {false, true})
      run("box", box, e, -1, stop);
  run("box", box, 0, 1, false);
  for (int e : {0, 4, 22})
    for (bool stop : {false, true})
    {
      run("L", l, e, -1, stop);
      run("L+", l, e, 1, stop);
    }
  // A box with a square pocket: the pocket's floor and wall edges are the concave ones.
  TopoDS_Shape pocket =
    BRepAlgoAPI_Cut(BRepPrimAPI_MakeBox(20, 20, 20).Shape(),
                    BRepPrimAPI_MakeBox(gp_Pnt(5, 5, 10), 10, 10, 10).Shape()).Shape();
  Map pe;
  TopExp::MapShapes(pocket, TopAbs_EDGE, pe);
  for (int e = 0; e < pe.Extent(); e++)
    run("pocket", pocket, e, 1, false);
}
