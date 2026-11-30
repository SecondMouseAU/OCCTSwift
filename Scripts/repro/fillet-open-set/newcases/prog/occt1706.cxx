// OCCT#1706: fillet -> offset (tests/bugs/modalg_8/bug31601). The issue says the result is invalid / wrong geometry.
// Compile (macOS, against the IR snapshot; adjust IR to the snapshot directory):
//   IR=<scratchpad>/fillets/matrix/snap/ir; clang++ -std=c++17 -I$IR/inc occt1706.cxx -o occt1706 -L$IR/lib -lTKFillet -lTKBool -lTKBO -lTKPrim -lTKShHealing -lTKGeomAlgo -lTKTopAlgo -lTKBRep -lTKG3d -lTKG2d -lTKGeomBase -lTKMath -lTKernel -lTKOffset -Wl,-rpath,$IR/lib
// Run: occt1706 [OFFSET=1] [JOIN a|i=a] [INTER c|p=c] [FACE=11]
// The defaults are the DRAW script of bug31601, step for step:
//   box b 50 50 10 ; explode b E ; compound b_1..b_12 c ; fillet s b 4 c       -> every one of the 12 edges, r=4,
//        BRepFilletAPI_MakeFillet(ChFi3d_Rational), SetParams(1e-2,1e-4,1e-5,1e-4,1e-5,1e-3), SetContinuity(C1,1e-2)
//        (the values BRepTest_FeatureCommands.cxx's `fillet` passes)
//   explode s F                                                                  -> faces numbered as DRAW does (unique, explorer order)
//   offsetparameter 1.e-7 c a ; offsetload s 1 s_11 ; offsetperform r            -> BRepOffset_MakeOffset.Initialize(s, 1, 1e-7,
//        BRepOffset_Skin, Intersection=true, SelfInter=false, GeomAbs_Arc, Thickening=false, RemoveIntEdges=false),
//        AddFace(s_11), MakeThickSolid (DRAW takes that branch whenever a face is loaded)
// Prints one RESULT line: done, BRepOffset_Error, BRepCheck validity, BOPAlgo_ArgumentAnalyzer fault count, solids/shells/faces, volume.
#include <BOPAlgo_ArgumentAnalyzer.hxx>
#include <BOPAlgo_CheckResult.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <Bnd_Box.hxx>
#include <BRepBndLib.hxx>
#include <BRepCheck.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepCheck_Result.hxx>
#include <iostream>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepOffset_Error.hxx>
#include <BRepOffset_MakeOffset.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <GProp_GProps.hxx>
#include <NCollection_Map.hxx>
#include <Standard_Failure.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <TopoDS.hxx>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

template <class T>
static std::vector<TopoDS_Shape> explodeUnique(const TopoDS_Shape& s, T type)
{
  NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> seen;
  std::vector<TopoDS_Shape>                              out;
  seen.Add(s);
  for (TopExp_Explorer ex(s, type); ex.More(); ex.Next())
    if (seen.Add(ex.Current()))
      out.push_back(ex.Current());
  return out;
}

static int count(const TopoDS_Shape& s, TopAbs_ShapeEnum t)
{
  int n = 0;
  for (TopExp_Explorer ex(s, t); ex.More(); ex.Next())
    ++n;
  return n;
}

int main(int argc, char** argv)
{
  const double offset = argc > 1 ? atof(argv[1]) : 1.0;
  const char*  join   = argc > 2 ? argv[2] : "a";
  const char*  inter  = argc > 3 ? argv[3] : "c";
  const int    faceNo = argc > 4 ? atoi(argv[4]) : 11;
  try
  {
    TopoDS_Shape box   = BRepPrimAPI_MakeBox(50, 50, 10).Shape();
    auto         edges = explodeUnique(box, TopAbs_EDGE);
    BRepFilletAPI_MakeFillet fil(box, ChFi3d_Rational);
    fil.SetParams(1e-2, 1e-4, 1e-5, 1e-4, 1e-5, 1e-3);
    fil.SetContinuity(GeomAbs_C1, 1e-2);
    for (const auto& e : edges)
      fil.Add(4.0, TopoDS::Edge(e));
    fil.Build();
    if (!fil.IsDone())
    {
      printf("RESULT setup_failed fillet_not_done\n");
      return 0;
    }
    TopoDS_Shape s = fil.Shape();
    GProp_GProps gv, ga;
    BRepGProp::VolumeProperties(s, gv);
    BRepGProp::SurfaceProperties(s, ga);
    auto faces = explodeUnique(s, TopAbs_FACE);
    printf("STAGE input valid=%d vol=%.6g area=%.6g faces=%d edges_filleted=%d\n", BRepCheck_Analyzer(s).IsValid() ? 1 : 0,
           gv.Mass(), ga.Mass(), (int)faces.size(), (int)edges.size());
    if (faceNo < 1 || faceNo > (int)faces.size())
    {
      printf("RESULT setup_failed face_index_out_of_range\n");
      return 0;
    }
    {
      const TopoDS_Face f = TopoDS::Face(faces[faceNo - 1]);
      BRepAdaptor_Surface sa(f);
      GProp_GProps gf;
      BRepGProp::SurfaceProperties(f, gf);
      printf("STAGE closing_face s_%d type=%d area=%.6g centre=(%.3f,%.3f,%.3f)\n", faceNo, (int)sa.GetType(), gf.Mass(),
             gf.CentreOfMass().X(), gf.CentreOfMass().Y(), gf.CentreOfMass().Z());
    }
    fflush(stdout);
    GeomAbs_JoinType jt = !strcmp(join, "i") ? GeomAbs_Intersection : GeomAbs_Arc;
    BRepOffset_MakeOffset mk;
    mk.Initialize(s, offset, 1e-7, BRepOffset_Skin, strcmp(inter, "p") != 0, false, jt, false, false);
    mk.AddFace(TopoDS::Face(faces[faceNo - 1]));
    mk.MakeThickSolid();
    if (!mk.IsDone())
    {
      printf("RESULT offset=%g join=%s inter=%s done=0 error=%d\n", offset, join, inter, (int)mk.Error());
      return 0;
    }
    TopoDS_Shape r = mk.Shape();
    int    valid = BRepCheck_Analyzer(r).IsValid() ? 1 : 0;
    double vol   = 0;
    {
      GProp_GProps g;
      BRepGProp::VolumeProperties(r, g);
      vol = g.Mass();
    }
    {
      GProp_GProps g;
      BRepGProp::SurfaceProperties(r, g);
      Bnd_Box bb;
      BRepBndLib::Add(r, bb);
      double x0, y0, z0, x1, y1, z1;
      bb.Get(x0, y0, z0, x1, y1, z1);
      printf("STAGE result area=%.10g vol=%.10g same_as_input=%d bbox=(%.3f,%.3f,%.3f)-(%.3f,%.3f,%.3f)\n", g.Mass(), vol,
             r.IsSame(s) ? 1 : 0, x0, y0, z0, x1, y1, z1);
    }
    int faults = -1;
    try
    {
      BOPAlgo_ArgumentAnalyzer a;
      a.SetShape1(r);
      a.SelfInterMode() = true;
      a.SmallEdgeMode() = true;
      a.Perform();
      faults = a.HasFaulty() ? (int)a.GetCheckResult().Size() : 0;
    }
    catch (...)
    {
      faults = -2;
    }
    int badFaces = 0, badEdges = 0;
    {
      BRepCheck_Analyzer an(r);
      for (const auto& f : explodeUnique(r, TopAbs_FACE))
      {
        if (an.IsValid(f))
          continue;
        ++badFaces;
        std::cout << "STAGE invalid_face statuses:";
        for (const auto& st : an.Result(f)->Status())
        {
          std::cout << ' ';
          BRepCheck::Print(st, std::cout);
        }
        std::cout << std::endl;
      }
      for (const auto& e : explodeUnique(r, TopAbs_EDGE))
        badEdges += an.IsValid(e) ? 0 : 1;
    }
    printf("RESULT offset=%g join=%s inter=%s done=1 error=%d valid=%d invalid_faces=%d invalid_edges=%d bopfaults=%d "
           "solids=%d shells=%d faces=%d vol=%.6g\n",
           offset, join, inter, (int)mk.Error(), valid, badFaces, badEdges, faults, count(r, TopAbs_SOLID),
           count(r, TopAbs_SHELL), count(r, TopAbs_FACE), vol);
  }
  catch (Standard_Failure const& e)
  {
    printf("RESULT offset=%g join=%s inter=%s EXC %s\n", offset, join, inter, e.GetMessageString());
  }
  return 0;
}
