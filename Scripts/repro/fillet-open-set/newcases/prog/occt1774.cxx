// occt1774: OCCT#1774, SIGSEGV in BRepFilletAPI_MakeFillet::Build for a 6-edge combination (r=0.5, edges 16 17 20 21 78 85).
// Follows the reporter's repro.cxx: read the .brep, take the first child of the compound (the solid), index its unique
// edges in TopExp_Explorer order, Add(0.5, edge) for each id, Build. Default MakeFillet(solid) setup, no SetParams.
//
// build (IR = <scratchpad>/fillets/matrix/snap/ir):
//   clang++ -std=c++17 -O1 -I$IR/inc occt1774.cxx -o occt1774 -L$IR/lib -Wl,-rpath,$IR/lib \
//     -lTKernel -lTKMath -lTKG2d -lTKG3d -lTKGeomBase -lTKBRep -lTKGeomAlgo -lTKTopAlgo -lTKPrim -lTKBO -lTKBool -lTKShHealing -lTKFillet
// usage: occt1774 file.brep [mode ...] [id ...]
//   modes: compound  fillet the compound itself instead of its first child (what dprobe does)
//          draw      set the fillet up as DRAW's blend does (SetParams 1e-2,1e-4,1e-5,1e-4,1e-5,1e-3 + SetContinuity C1,1e-2)
//          chamfer   BRepFilletAPI_MakeChamfer instead of MakeFillet
//          r=<x>     radius / distance (default 0.5)
//   ids default to the reporter's 16 17 20 21 78 85
#include <BOPAlgo_ArgumentAnalyzer.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeChamfer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepTools.hxx>
#include <BRep_Builder.hxx>
#include <GProp_GProps.hxx>
#include <Standard_Failure.hxx>
#include <TopAbs_ShapeEnum.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <TopoDS.hxx>
#include "brepcheck_report.h"
#include <TopoDS_Iterator.hxx>

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

int main(int argc, char** argv)
{
  if (argc < 2) return 2;
  bool        useCompound = false, drawSetup = false, chamfer = false;
  double      r = 0.5;
  std::vector<int> ids;
  for (int i = 2; i < argc; ++i)
  {
    std::string a = argv[i];
    if (a == "compound") useCompound = true;
    else if (a == "draw") drawSetup = true;
    else if (a == "chamfer") chamfer = true;
    else if (a.rfind("r=", 0) == 0) r = atof(a.c_str() + 2);
    else ids.push_back(atoi(a.c_str()));
  }
  if (ids.empty()) ids = {16, 17, 20, 21, 78, 85};

  TopoDS_Shape  shape;
  BRep_Builder builder;
  if (!BRepTools::Read(shape, argv[1], builder)) { printf("RESULT readfail\n"); return 2; }

  // the attached brep holds one solid inside a compound
  TopoDS_Shape solid = shape;
  if (shape.ShapeType() == TopAbs_COMPOUND && !useCompound)
  {
    TopoDS_Iterator it(shape);
    if (it.More()) solid = it.Value();
  }

  // unique edges in exploration order (indexing matches the attached file)
  TopTools_IndexedMapOfShape edges;
  for (TopExp_Explorer e(solid, TopAbs_EDGE); e.More(); e.Next()) edges.Add(e.Current());
  int nsol = 0, nface = 0;
  for (TopExp_Explorer e(solid, TopAbs_SOLID); e.More(); e.Next()) ++nsol;
  for (TopExp_Explorer e(solid, TopAbs_FACE); e.More(); e.Next()) ++nface;
  double invol = 0;
  { GProp_GProps g; BRepGProp::VolumeProperties(solid, g); invol = g.Mass(); }
  printf("INPUT type=%d solids=%d faces=%d edges=%d input_valid=%d vol=%.6g\n", (int)solid.ShapeType(), nsol, nface, edges.Extent(),
         (int)BRepCheck_Analyzer(solid).IsValid(), invol);
  fflush(stdout);

  bool         done = false;
  TopoDS_Shape res;
  std::string  note;
  try
  {
    if (chamfer)
    {
      BRepFilletAPI_MakeChamfer mk(solid);
      for (int i : ids) mk.Add(r, TopoDS::Edge(edges.FindKey(i)));
      mk.Build(); // SIGSEGV inside ChFi3d_Builder::Compute, per the reporter
      done = mk.IsDone();
      if (done) res = mk.Shape();
    }
    else
    {
      BRepFilletAPI_MakeFillet mk(solid);
      if (drawSetup)
      {
        mk.SetParams(1e-2, 1e-4, 1e-5, 1e-4, 1e-5, 1e-3);
        mk.SetContinuity(GeomAbs_C1, 1e-2);
      }
      for (int i : ids) mk.Add(r, TopoDS::Edge(edges.FindKey(i)));
      mk.Build(); // SIGSEGV inside ChFi3d_Builder::Compute, per the reporter
      done = mk.IsDone();
      if (done) res = mk.Shape();
      else note = " faultyContours=" + std::to_string(mk.NbFaultyContours()) + " faultyVertices=" + std::to_string(mk.NbFaultyVertices());
    }
  }
  catch (Standard_Failure const& e) { note = std::string(" EXC=") + e.GetMessageString(); }
  catch (...) { note = " EXC"; }
  printf("BUILD IsDone=%d\n", (int)done);
  fflush(stdout);
  if (!done || res.IsNull()) { printf("RESULT done=0%s\n", note.c_str()); return 0; }
  int valid = -1, faults = -1, solids = 0, faces = 0;
  double vol = 0;
  for (TopExp_Explorer ex(res, TopAbs_SOLID); ex.More(); ex.Next()) ++solids;
  for (TopExp_Explorer ex(res, TopAbs_FACE); ex.More(); ex.Next()) ++faces;
  try { valid = BRepCheck_Analyzer(res).IsValid() ? 1 : 0; } catch (...) { valid = -2; }
  try { GProp_GProps g; BRepGProp::VolumeProperties(res, g); vol = g.Mass(); } catch (...) {}
  printf("STAGE brepcheck_valid=%d solids=%d faces=%d\n", valid, solids, faces);
  fflush(stdout);
  try
  {
    BOPAlgo_ArgumentAnalyzer a; a.SetShape1(res); a.SelfInterMode() = true; a.SmallEdgeMode() = true; a.Perform();
    faults = a.HasFaulty() ? (int)a.GetCheckResult().Size() : 0;
  }
  catch (...) { faults = -2; }
  printf("BRepCheck %s\n", brepCheckSummary(res).c_str());
  printf("RESULT done=1 valid=%d bopfaults=%d solids=%d faces=%d vol=%.6g\n", valid, faults, solids, faces, vol);
  return 0;
}
