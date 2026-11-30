// boxchamfer: chamfer each edge of a 10-cube with distance D; print done/valid per edge. usage: boxchamfer D
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeChamfer.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <NCollection_IndexedMap.hxx>
#include <TopExp.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <TopoDS.hxx>
#include <cstdio>
#include <cstdlib>
int main(int argc, char** argv)
{
  const double D = argc > 1 ? atof(argv[1]) : 10.0;
  const TopoDS_Shape aBox = BRepPrimAPI_MakeBox(10.0, 10.0, 10.0).Shape();
  NCollection_IndexedMap<TopoDS_Shape, TopTools_ShapeMapHasher> anEdges;
  TopExp::MapShapes(aBox, TopAbs_EDGE, anEdges);
  for (int i = 1; i <= anEdges.Extent(); ++i)
  {
    BRepFilletAPI_MakeChamfer aMk(aBox);
    aMk.Add(D, TopoDS::Edge(anEdges(i)));
    bool aThrew = false;
    try { aMk.Build(); } catch (...) { aThrew = true; }
    const bool aDone = !aThrew && aMk.IsDone();
    std::printf("D=%g edge %2d done=%d valid=%d%s\n", D, i, (int)aDone, aDone ? (int)BRepCheck_Analyzer(aMk.Shape()).IsValid() : -1, aThrew ? " THREW" : "");
  }
}
