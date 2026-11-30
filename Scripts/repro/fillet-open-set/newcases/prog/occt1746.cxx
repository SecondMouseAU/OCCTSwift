// occt1746: OCCT#1746, fillet time grows with the square of the edge count (plate with n x n square through pockets).
// The reporter's example, with n taken from argv so that each size is one process: plate n*20 x n*20 x 10 cut by n*n boxes
// 12 x 12 x 10 at pitch 20, every upright straight edge filleted at radius 2 in one BRepFilletAPI_MakeFillet (default setup).
// Times are wall-clock steady_clock, as in the reporter's code (Add calls alone, then Add + Build).
//
// build (IR = <scratchpad>/fillets/matrix/snap/ir):
//   clang++ -std=c++17 -O1 -I$IR/inc occt1746.cxx -o occt1746 -L$IR/lib -Wl,-rpath,$IR/lib \
//     -lTKernel -lTKMath -lTKG2d -lTKG3d -lTKGeomBase -lTKBRep -lTKGeomAlgo -lTKTopAlgo -lTKPrim -lTKBO -lTKBool -lTKFillet
// usage: occt1746 n [chamfer]          prints one RESULT line: n, edges, add_s, total_s, done
#include <BRepAdaptor_Curve.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepFilletAPI_MakeChamfer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <NCollection_List.hxx>
#include <TopoDS.hxx>
#include <chrono>
#include <cmath>
#include <ctime>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iostream>

int main(int argc, char** argv)
{
  const int  n       = argc > 1 ? atoi(argv[1]) : 4;
  const bool chamfer = argc > 2 && !strcmp(argv[2], "chamfer");
  const double pitch = 20.0;

  // A plate with n x n square through pockets.
  TopoDS_Shape plate = BRepPrimAPI_MakeBox(gp_Pnt(0, 0, 0), n * pitch, n * pitch, 10).Shape();
  NCollection_List<TopoDS_Shape> args, tools;
  args.Append(plate);
  for (int i = 0; i < n; ++i)
    for (int j = 0; j < n; ++j)
      tools.Append(BRepPrimAPI_MakeBox(gp_Pnt(i * pitch + 4, j * pitch + 4, 0), 12, 12, 10).Shape());
  BRepAlgoAPI_Cut cut;
  cut.SetArguments(args);
  cut.SetTools(tools);
  cut.Build();
  plate = cut.Shape();

  // Fillet every upright edge (outer corners and pocket corners), radius 2.
  TopTools_IndexedMapOfShape edges;
  TopExp::MapShapes(plate, TopAbs_EDGE, edges);
  int    nadd = 0, ncont = 0;
  bool   done = false;
  double add = 0, all = 0;
  const std::clock_t cpu0 = std::clock(); // not in the reporter's code: process CPU time of the same span, immune to machine load
  double cpuAdd = 0, cpuAll = 0;
  try
  {
    auto t0 = std::chrono::steady_clock::now();
    if (chamfer)
    {
      BRepFilletAPI_MakeChamfer fillet(plate);
      for (int k = 1; k <= edges.Extent(); ++k)
      {
        const TopoDS_Edge& e = TopoDS::Edge(edges(k));
        BRepAdaptor_Curve  c(e);
        if (c.GetType() == GeomAbs_Line && std::abs(c.Line().Direction().Z()) > 0.99) { fillet.Add(2.0, e); ++nadd; }
      }
      add = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
      cpuAdd = double(std::clock() - cpu0) / CLOCKS_PER_SEC;
      fillet.Build();
      all = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
      cpuAll = double(std::clock() - cpu0) / CLOCKS_PER_SEC;
      ncont = fillet.NbContours();
      done  = fillet.IsDone();
    }
    else
    {
      BRepFilletAPI_MakeFillet fillet(plate);
      for (int k = 1; k <= edges.Extent(); ++k)
      {
        const TopoDS_Edge& e = TopoDS::Edge(edges(k));
        BRepAdaptor_Curve  c(e);
        if (c.GetType() == GeomAbs_Line && std::abs(c.Line().Direction().Z()) > 0.99) { fillet.Add(2.0, e); ++nadd; }
      }
      add = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
      cpuAdd = double(std::clock() - cpu0) / CLOCKS_PER_SEC;
      fillet.Build();
      all = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
      cpuAll = double(std::clock() - cpu0) / CLOCKS_PER_SEC;
      ncont = fillet.NbContours();
      done  = fillet.IsDone();
    }
  }
  catch (Standard_Failure const& e) { printf("RESULT n=%d EXC=%s\n", n, e.GetMessageString()); return 0; }
  printf("RESULT op=%s n=%d plate_edges=%d added=%d contours=%d add_s=%.3f total_s=%.3f cpu_add_s=%.3f cpu_total_s=%.3f done=%d\n",
         chamfer ? "chamfer" : "fillet", n, edges.Extent(), nadd, ncont, add, all, cpuAdd, cpuAll, (int)done);
  return 0;
}
