// Helper for OCCT#1665 only: the IR build has no DataExchange libraries, so the reporter's s5.step is translated to a .brep with
// a separate OCCT that does (Homebrew OCCT 7.9.3 here), and the .brep is what dprobe reads. Reads the STEP data only as data.
// Compile (macOS, Homebrew OCCT):
//   clang++ -std=c++17 -I/opt/homebrew/include/opencascade step2brep_1665.cxx -o step2brep_1665 -L/opt/homebrew/lib -lTKDESTEP -lTKXSBase -lTKShHealing -lTKGeomAlgo -lTKTopAlgo -lTKBRep -lTKG3d -lTKG2d -lTKGeomBase -lTKMath -lTKernel -Wl,-rpath,/opt/homebrew/lib
// Run: step2brep_1665 in.step out.brep      (prints solids/faces/edges/validity/volume of what it translated)
#include <BRepCheck_Analyzer.hxx>
#include <BRepGProp.hxx>
#include <BRepTools.hxx>
#include <GProp_GProps.hxx>
#include <IFSelect_ReturnStatus.hxx>
#include <STEPControl_Reader.hxx>
#include <TColStd_SequenceOfTransient.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <cstdio>

int main(int argc, char** argv)
{
  if (argc < 3)
    return 2;
  STEPControl_Reader rd;
  if (rd.ReadFile(argv[1]) != IFSelect_RetDone)
  {
    printf("RESULT readfail\n");
    return 3;
  }
  rd.TransferRoots();
  TopoDS_Shape s = rd.OneShape();
  if (s.IsNull())
  {
    printf("RESULT empty\n");
    return 4;
  }
  TopTools_IndexedMapOfShape f, e;
  TopExp::MapShapes(s, TopAbs_FACE, f);
  TopExp::MapShapes(s, TopAbs_EDGE, e);
  int solids = 0;
  for (TopExp_Explorer x(s, TopAbs_SOLID); x.More(); x.Next())
    ++solids;
  GProp_GProps g;
  BRepGProp::VolumeProperties(s, g);
  printf("RESULT type=%d solids=%d faces=%d edges=%d valid=%d vol=%.6g\n", (int)s.ShapeType(), solids, f.Extent(), e.Extent(),
         BRepCheck_Analyzer(s).IsValid() ? 1 : 0, g.Mass());
  return BRepTools::Write(s, argv[2]) ? 0 : 5;
}
