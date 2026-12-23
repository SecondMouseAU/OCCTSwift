// OCCTSwift#3617: blend requests OCCT ignores without saying so. Build line in README.md.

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
template <class Maker>
static void run(const char* label, const std::function<void(Maker&)>& calls,
                const TopoDS_Edge& watched)
{
  Maker m(theShape);
  try
  {
    calls(m);
    printf("  %-52s Contour(e)=%d NbContours=%d", label, m.Contour(watched), m.NbContours());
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

using F = BRepFilletAPI_MakeFillet;
using C = BRepFilletAPI_MakeChamfer;

int main()
{
  // A 10 mm box whose four upright edges are rounded at 2: the lines where each round meets a side
  // plane join tangent faces, and the top rim is a chain of tangent edges.
  const TopoDS_Shape box = BRepPrimAPI_MakeBox(10.0, 10.0, 10.0).Shape();
  F                  round(box);
  for (TopExp_Explorer x(box, TopAbs_EDGE); x.More(); x.Next())
  {
    const TopoDS_Edge e = TopoDS::Edge(x.Current());
    GProp_GProps      p;
    BRepGProp::LinearProperties(e, p);
    if (std::abs(p.CentreOfMass().Z() - 5) < 1e-6 && round.Contour(e) == 0)
      round.Add(2.0, e);
  }
  const TopoDS_Shape rounded = round.Shape();
  const TopoDS_Shape foreignBox = BRepPrimAPI_MakeBox(10.0, 10.0, 10.0).Shape();

  theShape                  = rounded;
  const TopoDS_Edge tangent = findEdge(rounded, gp_Pnt(2, 0, 5));
  const TopoDS_Edge rim     = findEdge(rounded, gp_Pnt(5, 0, 10));
  const TopoDS_Edge rim2    = findEdge(rounded, gp_Pnt(10, 5, 10));
  const TopoDS_Edge foreign = findEdge(foreignBox, gp_Pnt(5, 0, 10));

  printf("rounded box, volume %.4f\n", volume(rounded));
  printf("FilletBuilder.addEdge, an edge OCCT makes no contour of\n");
  run<F>("rim r=1 alone", [&](F& m) { m.Add(1.0, rim); }, rim);
  run<F>("tangent edge r=1", [&](F& m) { m.Add(1.0, tangent); }, tangent);
  run<F>("rim r=1, then tangent edge r=1", [&](F& m) { m.Add(1.0, rim); m.Add(1.0, tangent); },
         tangent);
  run<F>("rim r=1, then tangent edge radii 1,2",
         [&](F& m) { m.Add(1.0, rim); m.Add(1.0, 2.0, tangent); }, tangent);
  run<F>("an edge of another box r=1", [&](F& m) { m.Add(1.0, foreign); }, foreign);
  run<F>("rim r=1, then an edge of another box r=1",
         [&](F& m) { m.Add(1.0, rim); m.Add(1.0, foreign); }, foreign);

  printf("FilletBuilder.addEdge, a second request for an edge of one chain\n");
  run<F>("rim r=0.5", [&](F& m) { m.Add(0.5, rim); }, rim);
  run<F>("rim r=1.5", [&](F& m) { m.Add(1.5, rim); }, rim);
  run<F>("rim r=0.5, then rim r=1.5", [&](F& m) { m.Add(0.5, rim); m.Add(1.5, rim); }, rim);
  run<F>("rim r=1.5, then rim r=0.5", [&](F& m) { m.Add(1.5, rim); m.Add(0.5, rim); }, rim);
  run<F>("rim r=0.5, then rim2 (same chain) r=1.5",
         [&](F& m) { m.Add(0.5, rim); m.Add(1.5, rim2); }, rim2);
  run<F>("rim2 r=1.5 alone", [&](F& m) { m.Add(1.5, rim2); }, rim2);

  theShape             = box;
  const TopoDS_Edge e  = findEdge(box, gp_Pnt(5, 0, 10));
  printf("plain box, one edge, volume %.4f\n", volume(box));
  run<F>("r=1", [&](F& m) { m.Add(1.0, e); }, e);
  run<F>("r=3", [&](F& m) { m.Add(3.0, e); }, e);
  run<F>("radii 1,3", [&](F& m) { m.Add(1.0, 3.0, e); }, e);
  run<F>("r=1, then r=3", [&](F& m) { m.Add(1.0, e); m.Add(3.0, e); }, e);
  run<F>("r=1, then radii 1,3", [&](F& m) { m.Add(1.0, e); m.Add(1.0, 3.0, e); }, e);
  run<F>("radii 1,3, then r=1", [&](F& m) { m.Add(1.0, 3.0, e); m.Add(1.0, e); }, e);

  theShape = rounded;
  printf("Shape.chamferedWithFullHistory: Add(d, e) for each index, then Build\n");
  run<C>("rim d=1 alone", [&](C& m) { m.Add(1.0, rim); }, rim);
  run<C>("tangent edge d=1", [&](C& m) { m.Add(1.0, tangent); }, tangent);
  run<C>("rim, then tangent edge", [&](C& m) { m.Add(1.0, rim); m.Add(1.0, tangent); }, tangent);
  run<C>("tangent edge, then rim", [&](C& m) { m.Add(1.0, tangent); m.Add(1.0, rim); }, tangent);
  run<C>("rim twice", [&](C& m) { m.Add(1.0, rim); m.Add(1.0, rim); }, rim);
  run<C>("rim, then rim2 (same chain)", [&](C& m) { m.Add(1.0, rim); m.Add(1.0, rim2); }, rim2);
  return 0;
}
