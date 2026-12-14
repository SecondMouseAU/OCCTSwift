// #3594: LocOpe_FindEdgesInFace and LocOpe_FindEdges dereference geometry that need not exist.
//
// OCCT alone, no bridge. One case per process, because a reproducing case is a signal and takes the
// rest of the transcript with it. Run through run.sh.

#include <BRepAdaptor_Surface.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeVertex.hxx>
#include <BRepTools.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeCone.hxx>
#include <BRep_Builder.hxx>
#include <BRep_Tool.hxx>
#include <Geom2d_Line.hxx>
#include <Geom_Plane.hxx>
#include <LocOpe_FindEdges.hxx>
#include <LocOpe_FindEdgesInFace.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Compound.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Vertex.hxx>
#include <TopoDS_Wire.hxx>
#include <gp_Pln.hxx>

#include <cstdio>
#include <cstring>

static TopoDS_Face planarFace(const TopoDS_Shape& shape)
{
  for (TopExp_Explorer ex(shape, TopAbs_FACE); ex.More(); ex.Next())
  {
    TopoDS_Face face = TopoDS::Face(ex.Current());
    if (BRepAdaptor_Surface(face).GetType() == GeomAbs_Plane)
      return face;
  }
  return TopoDS_Face();
}

static int findInFace(const TopoDS_Shape& shape, const TopoDS_Face& face)
{
  LocOpe_FindEdgesInFace finder;
  finder.Set(shape, face);
  int n = 0;
  for (finder.Init(); finder.More(); finder.Next())
    n++;
  return n;
}

static int findCommon(const TopoDS_Shape& from, const TopoDS_Shape& to)
{
  LocOpe_FindEdges finder;
  finder.Set(from, to);
  int n = 0;
  for (finder.InitIterator(); finder.More(); finder.Next())
    n++;
  return n;
}

// The shape without the edges that have no 3D curve: what the bridge hands the finders.
static TopoDS_Shape curvedEdgesOnly(const TopoDS_Shape& shape)
{
  BRep_Builder    builder;
  TopoDS_Compound out;
  builder.MakeCompound(out);
  for (TopExp_Explorer ex(shape, TopAbs_EDGE); ex.More(); ex.Next())
  {
    TopLoc_Location loc;
    double          first, last;
    if (!BRep_Tool::Curve(TopoDS::Edge(ex.Current()), loc, first, last).IsNull())
      builder.Add(out, ex.Current());
  }
  return out;
}

// A triangle on the XY plane with a degenerated edge at one corner, so the face itself is bounded by
// an edge with no 3D curve. The finder takes a face's own edges without reading a curve, so this one
// must stay in the answer.
static TopoDS_Face triangleWithADegeneratedEdge()
{
  BRep_Builder  builder;
  TopoDS_Vertex a = BRepBuilderAPI_MakeVertex(gp_Pnt(0, 0, 0));
  TopoDS_Vertex b = BRepBuilderAPI_MakeVertex(gp_Pnt(10, 0, 0));
  TopoDS_Vertex c = BRepBuilderAPI_MakeVertex(gp_Pnt(0, 10, 0));

  occ::handle<Geom_Plane> plane = new Geom_Plane(gp_Pln(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)));
  TopoDS_Face             face;
  builder.MakeFace(face, plane, 1e-7);

  TopoDS_Edge degenerated;
  builder.MakeEdge(degenerated);
  builder.Degenerated(degenerated, true);
  builder.Add(degenerated, a.Oriented(TopAbs_FORWARD));
  builder.Add(degenerated, a.Oriented(TopAbs_REVERSED));
  occ::handle<Geom2d_Line> pcurve = new Geom2d_Line(gp_Pnt2d(0, 0), gp_Dir2d(1, 0));
  builder.UpdateEdge(degenerated, pcurve, face, 1e-7);
  builder.Range(degenerated, 0.0, 1e-9);

  TopoDS_Wire wire;
  builder.MakeWire(wire);
  builder.Add(wire, BRepBuilderAPI_MakeEdge(a, b).Edge());
  builder.Add(wire, BRepBuilderAPI_MakeEdge(b, c).Edge());
  builder.Add(wire, BRepBuilderAPI_MakeEdge(c, a).Edge());
  builder.Add(wire, degenerated);
  builder.Add(face, wire);
  return face;
}

int main(int argc, char** argv)
{
  const char* which = argc > 1 ? argv[1] : "describe";

  TopoDS_Shape cone = BRepPrimAPI_MakeCone(5.0, 0.0, 10.0).Shape();
  TopoDS_Shape box  = BRepPrimAPI_MakeBox(10.0, 10.0, 10.0).Shape();

  if (!strcmp(which, "describe"))
  {
    TopTools_IndexedMapOfShape edges;
    TopExp::MapShapes(cone, TopAbs_EDGE, edges);
    for (int i = 1; i <= edges.Extent(); i++)
    {
      TopLoc_Location loc;
      double          first, last;
      const TopoDS_Edge& e = TopoDS::Edge(edges(i));
      printf("cone edge %d: degenerated=%d has3dCurve=%d\n",
             i - 1,
             (int)BRep_Tool::Degenerated(e),
             (int)!BRep_Tool::Curve(e, loc, first, last).IsNull());
    }
    return 0;
  }
  if (!strcmp(which, "box-in-face"))
    printf("found %d\n", findInFace(box, planarFace(box)));
  else if (!strcmp(which, "cone-in-face"))
    printf("found %d\n", findInFace(cone, planarFace(cone)));
  else if (!strcmp(which, "cone-common"))
    printf("found %d\n", findCommon(cone, cone));
  else if (!strcmp(which, "surfaceless-face"))
  {
    BRep_Builder builder;
    TopoDS_Face  bare;
    builder.MakeFace(bare);
    printf("found %d\n", findInFace(box, bare));
  }
  else if (!strcmp(which, "degenerated-on-face"))
  {
    TopoDS_Face face = triangleWithADegeneratedEdge();
    printf("found %d\n", findInFace(face, face));
  }
  else if (!strcmp(which, "write-fixture") && argc > 2)
  {
    printf("written %d\n", (int)BRepTools::Write(triangleWithADegeneratedEdge(), argv[2]));
  }
  else if (!strcmp(which, "cone-in-face-filtered"))
  {
    TopoDS_Face base = planarFace(cone);
    printf("found %d\n", findInFace(curvedEdgesOnly(cone), base));
  }
  else if (!strcmp(which, "cone-common-filtered"))
  {
    TopoDS_Shape edges = curvedEdgesOnly(cone);
    printf("found %d\n", findCommon(edges, edges));
  }
  else
  {
    printf("unknown case %s\n", which);
    return 2;
  }
  return 0;
}
