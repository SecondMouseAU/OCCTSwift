// occt1673: OCCT#1673, ChFi3d_FilBuilder::Compute on the three edges meeting at the vertex (25, 15, 60) of a smooth three-section
// ThruSections loft (rectangle z=0 half sizes 30x20, ellipse z=30 centre (3,0,30) radii 20x12, rectangle z=60 half sizes 25x15).
// The issue reports a stack overflow (SIGSEGV) in Geom_RectangularTrimmedSurface::SetTrim (NaN bounds from GeomPlate_BuildAveragePlane) at radius 1.0 and 1.3, none at 0.25 .. 0.95, 1.05 .. 1.2, 1.5, 2, 3.
// compile: I=<scratchpad>/fillets/matrix/snap/ir; c++ -std=c++17 -O1 -I$I/inc occt1673.cxx -L$I/lib -Wl,-rpath,$I/lib -lTKFillet -lTKPrim -lTKBO -lTKBool -lTKTopAlgo -lTKOffset -lTKShHealing -lTKGeomAlgo -lTKBRep -lTKG3d -lTKG2d -lTKGeomBase -lTKMath -lTKernel -o occt1673
// usage: occt1673 [RADIUS] [EDGE_POINTS=3|2:a,b|1:a]   RADIUS defaults to 1.0. The edge subset defaults to the issue's three edges.
//   "2:a,b" and "1:a" take indices into the issue's three edges (0 = lateral loft edge, 1 = top edge through (25,7.5,60), 2 = short top edge)
//   to test the issue's remark that single edges and pairs return normally.
// The construction is the issue's, verbatim, apart from the argument handling and the RESULT line. A signal ends the process (the runner reports CRASH).
#include <BRepAdaptor_Curve.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepOffsetAPI_ThruSections.hxx>
#include <ChFi3d_FilBuilder.hxx>
#include <NCollection_IndexedMap.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Wire.hxx>
#include <gce_MakeElips.hxx>
#include <gp_Ax2.hxx>
#include <gp_Pnt.hxx>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <vector>

static TopoDS_Wire Rect(double z, double w, double h)
{
  BRepBuilderAPI_MakePolygon p;
  p.Add(gp_Pnt(-w, -h, z));
  p.Add(gp_Pnt(w, -h, z));
  p.Add(gp_Pnt(w, h, z));
  p.Add(gp_Pnt(-w, h, z));
  p.Close();
  return p.Wire();
}

// The edge whose mid-parameter point is nearest to theP (edge order is not a stable reference).
static TopoDS_Edge EdgeNear(const TopoDS_Shape& theS, const gp_Pnt& theP)
{
  NCollection_IndexedMap<TopoDS_Shape, TopTools_ShapeMapHasher> aMap;
  TopExp::MapShapes(theS, TopAbs_EDGE, aMap);
  TopoDS_Edge aBest;
  double      aBestD = 1e100;
  for (int i = 1; i <= aMap.Extent(); ++i)
  {
    BRepAdaptor_Curve aC(TopoDS::Edge(aMap(i)));
    const gp_Pnt      aM = aC.Value(0.5 * (aC.FirstParameter() + aC.LastParameter()));
    if (aM.Distance(theP) < aBestD)
    {
      aBestD = aM.Distance(theP);
      aBest  = TopoDS::Edge(aMap(i));
    }
  }
  return aBest;
}

int main(int argc, char** argv)
{
  const double aRadius = argc > 1 ? atof(argv[1]) : 1.0;
  std::vector<int> aSel = {0, 1, 2};
  if (argc > 2)
  {
    aSel.clear();
    const char* s = argv[2];
    if (!strncmp(s, "1:", 2)) aSel = {atoi(s + 2)};
    else if (!strncmp(s, "2:", 2)) { int a, b; sscanf(s + 2, "%d,%d", &a, &b); aSel = {a, b}; }
  }

  TopoDS_Wire anEllipse = BRepBuilderAPI_MakeWire(
    BRepBuilderAPI_MakeEdge(
      gce_MakeElips(gp_Ax2(gp_Pnt(3, 0, 30), gp_Dir(0, 0, 1)), 20, 12).Value())
      .Edge())
    .Wire();

  BRepOffsetAPI_ThruSections aLoft(true /*solid*/, false /*smooth*/);
  aLoft.AddWire(Rect(0, 30, 20));
  aLoft.AddWire(anEllipse);
  aLoft.AddWire(Rect(60, 25, 15));
  aLoft.Build();
  const TopoDS_Shape aSolid = aLoft.Shape();

  const gp_Pnt aPts[3] = {gp_Pnt(17.21, 8.52, 29.09), gp_Pnt(25.00, 7.50, 60.00), gp_Pnt(23.75, 15.00, 60.00)};
  NCollection_IndexedMap<TopoDS_Shape, TopTools_ShapeMapHasher> aAll;
  TopExp::MapShapes(aSolid, TopAbs_EDGE, aAll);
  printf("INPUT edges=%d valid=%d\n", aAll.Extent(), BRepCheck_Analyzer(aSolid).IsValid() ? 1 : 0);
  fflush(stdout);

  try
  {
    // The three edges that meet at the vertex (25, 15, 60).
    ChFi3d_FilBuilder aFillet(aSolid);
    for (int k : aSel) aFillet.Add(aRadius, EdgeNear(aSolid, aPts[k]));
    aFillet.Compute(); // SIGSEGV (stack overflow) in the issue
    std::cout << "IsDone " << aFillet.IsDone() << std::endl;
    int valid = -1;
    if (aFillet.IsDone())
    {
      try { valid = BRepCheck_Analyzer(aFillet.Shape()).IsValid() ? 1 : 0; } catch (...) {}
    }
    printf("RESULT done=%d valid=%d radius=%g edges=%d\n", aFillet.IsDone() ? 1 : 0, valid, aRadius, (int)aSel.size());
  }
  catch (Standard_Failure const& e) { printf("RESULT done=0 EXC %s radius=%g edges=%d\n", e.what(), aRadius, (int)aSel.size()); }
  return 0;
}
