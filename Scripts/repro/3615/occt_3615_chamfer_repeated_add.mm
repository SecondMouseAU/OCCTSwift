// OCCTSwift#3615: a chamfer add for an edge that is already in a contour, what OCCT does with the
// second request. Build line in README.md.

#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeChamfer.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <GProp_GProps.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopTools_IndexedDataMapOfShapeListOfShape.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <TopoDS.hxx>

#include <cmath>
#include <cstdio>
#include <functional>

static double volume(const TopoDS_Shape& s)
{
  GProp_GProps p;
  BRepGProp::VolumeProperties(s, p);
  return p.Mass();
}

// What contour 1 holds.
static void describe(BRepFilletAPI_MakeChamfer& m)
{
  if (m.NbContours() < 1)
  {
    printf(" no contour");
    return;
  }
  double a = 0, b = 0;
  if (m.IsDistanceAngle(1))
  {
    m.GetDistAngle(1, a, b);
    printf(" contour 1: distance %.4f, angle %.1f deg", a, b * 180 / M_PI);
  }
  else if (m.IsTwoDistances(1))
  {
    m.Dists(1, a, b);
    printf(" contour 1: two distances %.4f, %.4f", a, b);
  }
  else
  {
    m.GetDist(1, a);
    printf(" contour 1: symmetric distance %.4f", a);
  }
}

static void run(const char* label, const TopoDS_Shape& s,
                const std::function<void(BRepFilletAPI_MakeChamfer&)>& calls)
{
  BRepFilletAPI_MakeChamfer m(s);
  try
  {
    calls(m);
    printf("  %-40s NbContours=%d;", label, m.NbContours());
    describe(m);
    m.Build();
    printf("; volume removed %.4f\n", 1000.0 - volume(m.Shape()));
  }
  catch (const Standard_Failure& e)
  {
    printf(" threw %s\n", e.GetMessageString());
  }
}

int main()
{
  const double angle = 30.0 * M_PI / 180.0;
  TopoDS_Shape box   = BRepPrimAPI_MakeBox(10.0, 10.0, 10.0).Shape();
  TopTools_IndexedMapOfShape                edges;
  TopTools_IndexedDataMapOfShapeListOfShape ef;
  TopExp::MapShapes(box, TopAbs_EDGE, edges);
  TopExp::MapShapesAndAncestors(box, TopAbs_EDGE, TopAbs_FACE, ef);
  const TopoDS_Edge e = TopoDS::Edge(edges(1));
  const TopoDS_Face f = TopoDS::Face(ef.FindFromKey(e).First());
  printf("10 mm box, edge 0 (10 mm long). A symmetric chamfer of d removes 5 d^2 of volume.\n");

  run("Add(1,e)", box, [&](auto& m) { m.Add(1, e); });
  run("Add(1,e); Add(3,e)", box, [&](auto& m) { m.Add(1, e); m.Add(3, e); });
  run("Add(1,e); Add(1,2,e,f)", box, [&](auto& m) { m.Add(1, e); m.Add(1, 2, e, f); });
  run("Add(1,e); AddDA(2,30,e,f)", box, [&](auto& m) { m.Add(1, e); m.AddDA(2, angle, e, f); });
  run("Add(1,2,e,f); Add(3,e)", box, [&](auto& m) { m.Add(1, 2, e, f); m.Add(3, e); });
  run("AddDA(2,30,e,f); Add(3,e)", box, [&](auto& m) { m.AddDA(2, angle, e, f); m.Add(3, e); });
  run("Add(1,e); Add(1,e)", box, [&](auto& m) { m.Add(1, e); m.Add(1, e); });
  return 0;
}
