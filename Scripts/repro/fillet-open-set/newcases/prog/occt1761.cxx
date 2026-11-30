// occt1761: OCCT#1761, false "fillets have too big radiuses" that depends on the order the edges are added.
// Follows the reporter's repro_fillet_y_rib.cpp: r=3 on all edges of faces 43 and 46 (TopExp::MapShapes face order) of
// conge-y-nervure-base.brep, default MakeFillet(base) setup, Add in the order the faces' edges are met, Build, IsDone.
// Order variants (not in the reporter's file, they test the title's claim): rev, rot<k>, shuf<seed>.
//
// build (IR = <scratchpad>/fillets/matrix/snap/ir):
//   clang++ -std=c++17 -O1 -I$IR/inc occt1761.cxx -o occt1761 -L$IR/lib -Wl,-rpath,$IR/lib \
//     -lTKernel -lTKMath -lTKG2d -lTKG3d -lTKGeomBase -lTKBRep -lTKGeomAlgo -lTKTopAlgo -lTKPrim -lTKBO -lTKBool -lTKShHealing -lTKFillet
// usage: occt1761 base.brep [order] [draw]
//   order: asis (default, the reporter's), rev, rot<k> (rotate the list by k), shuf<seed> (std::mt19937 shuffle)
//   draw : DRAW-style setup (ChFi3d_Rational, SetParams 1e-2,1e-4,1e-5,1e-4,1e-5,1e-3, SetContinuity C1,1e-2) instead of the default
// output: INDICES line = the edges in Add order as DRAW `explode s e` / dprobe numbering (1 based), then RESULT.
#include <BOPAlgo_ArgumentAnalyzer.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepTools.hxx>
#include <BRep_Builder.hxx>
#include <GProp_GProps.hxx>
#include <NCollection_Map.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <TopoDS.hxx>
#include "brepcheck_report.h"

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>
#include <string>
#include <vector>

int main(int argc, char** argv)
{
  TopoDS_Shape base;
  BRep_Builder b;
  if (argc < 2 || !BRepTools::Read(base, argv[1], b)) { std::printf("usage: occt1761 base.brep [order] [draw]\n"); return 2; }
  std::string order = argc > 2 ? argv[2] : "asis";
  bool        draw  = argc > 3 && !strcmp(argv[3], "draw");

  TopTools_IndexedMapOfShape faces, edges;
  TopExp::MapShapes(base, TopAbs_FACE, faces);
  for (int f : {43, 46})
    for (TopExp_Explorer x(faces(f), TopAbs_EDGE); x.More(); x.Next())
      edges.Add(x.Current());

  // DRAW `explode s e` / dprobe numbering of the whole shape: unique edges in TopExp_Explorer order
  NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> seen;
  std::vector<TopoDS_Shape> E;
  seen.Add(base);
  for (TopExp_Explorer ex(base, TopAbs_EDGE); ex.More(); ex.Next())
    if (seen.Add(ex.Current())) E.push_back(ex.Current());

  std::vector<int> seq; // positions into `edges`, 1 based, in the order they will be added
  for (int i = 1; i <= edges.Extent(); ++i) seq.push_back(i);
  if (order == "rev") std::reverse(seq.begin(), seq.end());
  else if (order.rfind("rot", 0) == 0) std::rotate(seq.begin(), seq.begin() + (atoi(order.c_str() + 3) % seq.size()), seq.end());
  else if (order.rfind("shuf", 0) == 0) { std::mt19937 g(atoi(order.c_str() + 4)); std::shuffle(seq.begin(), seq.end(), g); }

  printf("INPUT faces=%d input_valid=%d\n", faces.Extent(), (int)BRepCheck_Analyzer(base).IsValid());
  printf("INDICES");
  for (int s : seq)
  {
    int idx = 0;
    for (size_t k = 0; k < E.size(); ++k) if (E[k].IsSame(edges(s))) { idx = (int)k + 1; break; }
    printf(" %d", idx);
  }
  printf("\n");
  fflush(stdout);

  bool         done = false;
  TopoDS_Shape res;
  std::string  note;
  try
  {
    BRepFilletAPI_MakeFillet mk(base, ChFi3d_Rational);
    if (draw)
    {
      mk.SetParams(1e-2, 1e-4, 1e-5, 1e-4, 1e-5, 1e-3);
      mk.SetContinuity(GeomAbs_C1, 1e-2);
    }
    for (int s : seq) mk.Add(3.0, TopoDS::Edge(edges(s)));
    mk.Build();
    done = mk.IsDone();
    if (done) res = mk.Shape();
    else note = " faultyContours=" + std::to_string(mk.NbFaultyContours()) + " faultyVertices=" + std::to_string(mk.NbFaultyVertices());
  }
  catch (Standard_Failure const& e) { note = std::string(" EXC=") + e.GetMessageString(); }
  catch (...) { note = " EXC"; }
  printf("BUILD IsDone=%d\n", (int)done);
  fflush(stdout);
  if (!done || res.IsNull()) { printf("RESULT order=%s edges=%d done=0%s\n", order.c_str(), edges.Extent(), note.c_str()); return 0; }
  int valid = -1, faults = -1, solids = 0, nf = 0;
  double vol = 0;
  for (TopExp_Explorer ex(res, TopAbs_SOLID); ex.More(); ex.Next()) ++solids;
  for (TopExp_Explorer ex(res, TopAbs_FACE); ex.More(); ex.Next()) ++nf;
  try { valid = BRepCheck_Analyzer(res).IsValid() ? 1 : 0; } catch (...) { valid = -2; }
  try { GProp_GProps g; BRepGProp::VolumeProperties(res, g); vol = g.Mass(); } catch (...) {}
  if (!getenv("OCCT_NOBOP")) // OCCT_NOBOP=1 skips the (slow, ~10 s) BOPAlgo_ArgumentAnalyzer pass; bopfaults is then -1
  try
  {
    BOPAlgo_ArgumentAnalyzer a; a.SetShape1(res); a.SelfInterMode() = true; a.SmallEdgeMode() = true; a.Perform();
    faults = a.HasFaulty() ? (int)a.GetCheckResult().Size() : 0;
  }
  catch (...) { faults = -2; }
  printf("BRepCheck %s\n", brepCheckSummary(res).c_str());
  printf("RESULT order=%s edges=%d done=1 valid=%d bopfaults=%d solids=%d faces=%d vol=%.9g\n", order.c_str(), edges.Extent(), valid,
         faults, solids, nf, vol);
  return 0;
}
