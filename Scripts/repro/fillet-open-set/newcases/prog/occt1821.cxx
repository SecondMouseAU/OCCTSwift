// occt1821: OCCT#1821, fillet self-intersections. Re-expresses the reporter's five DRAW scripts
//   (restore model.brep; explode model e; blend result model R model_i ...; checkshape result | bopcheck result)
// with the same fillet setup as DRAW's `blend` and BOTH of the reporter's checks: `checkshape` is BRepCheck_Analyzer, `bopcheck` is
// BOPAlgo_CheckerSI at the default level (9) counting interferences between non-new shapes, as BOPTest_CheckCommands.cxx does.
// (dprobe's own bopfaults is BOPAlgo_ArgumentAnalyzer, a different check; this program exists to run the reporter's.)
//
// build (IR = <scratchpad>/fillets/matrix/snap/ir):
//   clang++ -std=c++17 -O1 -I$IR/inc occt1821.cxx -o occt1821 -L$IR/lib -Wl,-rpath,$IR/lib \
//     -lTKernel -lTKMath -lTKG2d -lTKG3d -lTKGeomBase -lTKBRep -lTKGeomAlgo -lTKTopAlgo -lTKPrim -lTKBO -lTKBool -lTKShHealing -lTKFillet
// usage: occt1821 model.brep R:i [R:i ...]       i is DRAW's `explode model e` index, 1 based
// output: BUILD, STAGE lines as each check finishes, then one RESULT line. A signal ends the process before RESULT.
#include <BOPAlgo_CheckerSI.hxx>
#include <BOPDS_DS.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepTools.hxx>
#include <BRep_Builder.hxx>
#include <GProp_GProps.hxx>
#include <NCollection_List.hxx>
#include <NCollection_Map.hxx>
#include <Standard_Failure.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <TopoDS.hxx>

#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>

int main(int argc, char** argv)
{
  if (argc < 3) return 2;
  TopoDS_Shape in;
  BRep_Builder bb;
  if (!BRepTools::Read(in, argv[1], bb)) { printf("RESULT readfail\n"); return 3; }
  NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> seen;
  std::vector<TopoDS_Shape>                              E;
  seen.Add(in);
  for (TopExp_Explorer ex(in, TopAbs_EDGE); ex.More(); ex.Next())
    if (seen.Add(ex.Current())) E.push_back(ex.Current());

  bool         done = false;
  TopoDS_Shape res;
  std::string  note;
  try
  {
    BRepFilletAPI_MakeFillet mk(in, ChFi3d_Rational);
    mk.SetParams(1e-2, 1e-4, 1e-5, 1e-4, 1e-5, 1e-3);
    mk.SetContinuity(GeomAbs_C1, 1e-2);
    for (int i = 2; i < argc; ++i)
    {
      double r; int idx;
      if (sscanf(argv[i], "%lf:%d", &r, &idx) != 2 || idx < 1 || idx > (int)E.size()) { printf("RESULT badspec\n"); return 4; }
      mk.Add(r, TopoDS::Edge(E[idx - 1]));
    }
    mk.Build();
    done = mk.IsDone();
    if (done) res = mk.Shape();
  }
  catch (Standard_Failure const& e) { note = std::string(" EXC=") + e.GetMessageString(); }
  catch (...) { note = " EXC"; }
  printf("BUILD done=%d\n", (int)done);
  fflush(stdout);
  if (!done || res.IsNull()) { printf("RESULT done=0%s\n", note.c_str()); return 0; }

  int solids = 0, faces = 0, valid = -1, nInterf = -1, hasErr = -1;
  double vol = 0;
  for (TopExp_Explorer ex(res, TopAbs_SOLID); ex.More(); ex.Next()) ++solids;
  for (TopExp_Explorer ex(res, TopAbs_FACE); ex.More(); ex.Next()) ++faces;
  try { valid = BRepCheck_Analyzer(res).IsValid() ? 1 : 0; } catch (...) { valid = -2; }
  printf("STAGE checkshape valid=%d solids=%d faces=%d\n", valid, solids, faces);
  fflush(stdout);
  try { GProp_GProps g; BRepGProp::VolumeProperties(res, g); vol = g.Mass(); } catch (...) {}
  printf("STAGE volume=%.6g\n", vol);
  fflush(stdout);
  try
  {
    BOPAlgo_CheckerSI              aChecker;
    NCollection_List<TopoDS_Shape> aLS;
    aLS.Append(res);
    aChecker.SetArguments(aLS);
    aChecker.SetLevelOfCheck(BOPDS_DS::NbInterfTypes() - 1);
    aChecker.SetRunParallel(false);
    aChecker.Perform();
    hasErr = aChecker.HasErrors() ? 1 : 0;
    nInterf = 0;
    if (aChecker.PDS() != nullptr)
    {
      const BOPDS_DS& aDS = *(aChecker.PDS());
      for (NCollection_Map<BOPDS_Pair>::Iterator it(aDS.Interferences()); it.More(); it.Next())
      {
        int n1, n2;
        it.Value().Indices(n1, n2);
        if (!aDS.IsNewShape(n1) && !aDS.IsNewShape(n2)) ++nInterf;
      }
    }
  }
  catch (...) { nInterf = -2; }
  printf("RESULT done=1 checkshape_valid=%d bopcheck_interferences=%d bopcheck_errors=%d solids=%d faces=%d vol=%.6g\n", valid, nInterf,
         hasErr, solids, faces, vol);
  return 0;
}
