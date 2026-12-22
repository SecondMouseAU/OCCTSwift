// OCCTSwift#3614: a chamfer add for an edge that gets no contour, what OCCT does and what it
// reports. Build line in README.md.

#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeChamfer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <GProp_GProps.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_IndexedDataMapOfShapeListOfShape.hxx>
#include <TopoDS.hxx>

#include <cmath>
#include <cstdio>
#include <functional>

static TopoDS_Shape                              theShape;
static TopTools_IndexedDataMapOfShapeListOfShape theEF;

static double volume(const TopoDS_Shape& s)
{
  GProp_GProps p;
  BRepGProp::VolumeProperties(s, p);
  return p.Mass();
}

static TopoDS_Edge findEdge(const TopoDS_Shape& in, const gp_Pnt& mid)
{
  for (TopExp_Explorer x(in, TopAbs_EDGE); x.More(); x.Next())
  {
    const TopoDS_Edge e = TopoDS::Edge(x.Current());
    GProp_GProps      p;
    BRepGProp::LinearProperties(e, p);
    if (p.CentreOfMass().Distance(mid) < 1e-6)
      return e;
  }
  printf("NO EDGE at %g %g %g\n", mid.X(), mid.Y(), mid.Z());
  return TopoDS_Edge();
}

static TopoDS_Face firstFace(const TopoDS_Edge& e)
{
  return TopoDS::Face(theEF.FindFromKey(e).First());
}

// Runs `calls`, then Build, and says what the maker holds and what it built.
static void run(const char* label, const std::function<void(BRepFilletAPI_MakeChamfer&)>& calls,
                const TopoDS_Edge& watched)
{
  BRepFilletAPI_MakeChamfer m(theShape);
  try
  {
    calls(m);
    printf("  %-44s Contour(e)=%d NbContours=%d", label, m.Contour(watched), m.NbContours());
    m.Build();
    if (!m.IsDone())
    {
      printf(" Build not done\n");
      return;
    }
    printf(" Build done, volume %.4f, valid %d\n", volume(m.Shape()),
           (int)BRepCheck_Analyzer(m.Shape()).IsValid());
  }
  catch (const Standard_Failure& e)
  {
    printf(" threw: %s\n", e.GetMessageString());
  }
}

int main()
{
  const double angle = 30.0 * M_PI / 180.0;

  // A 10 mm box whose four upright edges are rounded at 2: the lines where each round meets a side
  // plane join tangent faces, and the top rim is a chain of tangent edges.
  TopoDS_Shape            box = BRepPrimAPI_MakeBox(10.0, 10.0, 10.0).Shape();
  BRepFilletAPI_MakeFillet round(box);
  for (TopExp_Explorer x(box, TopAbs_EDGE); x.More(); x.Next())
  {
    const TopoDS_Edge e = TopoDS::Edge(x.Current());
    GProp_GProps      p;
    BRepGProp::LinearProperties(e, p);
    if (std::abs(p.CentreOfMass().Z() - 5) < 1e-6 && round.Contour(e) == 0)
      round.Add(2.0, e);
  }
  theShape = round.Shape();
  TopExp::MapShapesAndAncestors(theShape, TopAbs_EDGE, TopAbs_FACE, theEF);
  printf("rounded box: volume %.4f\n", volume(theShape));

  const TopoDS_Edge tangent = findEdge(theShape, gp_Pnt(2, 0, 5));  // round meets the plane y=0
  const TopoDS_Edge good    = findEdge(theShape, gp_Pnt(5, 0, 10)); // front rim edge
  const TopoDS_Edge other   = findEdge(theShape, gp_Pnt(0, 5, 10)); // left rim edge, same chain
  printf("tangent edge: %d faces in the edge-face map\n", theEF.FindFromKey(tangent).Extent());

  printf("only the tangent edge:\n");
  run("Add(1,2,e,f)", [&](auto& m) { m.Add(1, 2, tangent, firstFace(tangent)); }, tangent);
  run("AddDA(1,30,e,f)", [&](auto& m) { m.AddDA(1, angle, tangent, firstFace(tangent)); }, tangent);
  run("Add(1,e)", [&](auto& m) { m.Add(1, tangent); }, tangent);

  printf("a good edge on its own, then the same with the tangent edge added too:\n");
  run("Add(1,2,good,f)", [&](auto& m) { m.Add(1, 2, good, firstFace(good)); }, tangent);
  run("Add(1,2,good,f); Add(1,2,tangent,f)",
      [&](auto& m) {
        m.Add(1, 2, good, firstFace(good));
        m.Add(1, 2, tangent, firstFace(tangent));
      },
      tangent);
  run("AddDA(1,30,good,f); AddDA(1,30,tangent,f)",
      [&](auto& m) {
        m.AddDA(1, angle, good, firstFace(good));
        m.AddDA(1, angle, tangent, firstFace(tangent));
      },
      tangent);

  // An edge that is not an edge of the shape.
  TopoDS_Shape other_box = BRepPrimAPI_MakeBox(10.0, 10.0, 10.0).Shape();
  TopoDS_Edge  foreign   = findEdge(other_box, gp_Pnt(5, 0, 10));
  printf("an edge of another box:\n");
  run("Add(1,e)", [&](auto& m) { m.Add(1, foreign); }, foreign);
  run("Add(1,e) on the rim; Add(1,foreign)",
      [&](auto& m) {
        m.Add(1, good);
        m.Add(1, foreign);
      },
      foreign);
  (void)other;
  return 0;
}
