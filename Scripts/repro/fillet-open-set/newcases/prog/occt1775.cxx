// occt1775: OCCT#1775, ChFi3d_Builder::PerformIntersectionAtEnd and a vertex with many faces.
// Replays the reporter's pyramid (a cylinder cut by N half-spaces through the apex (0,0,30)), then one fillet or
// chamfer of a lateral edge (an edge ending at the apex). The reporter's code is followed line by line; the only
// additions are the argv handling, the apex face count, and the result checks after Build.
//
// build (IR = <scratchpad>/fillets/matrix/snap/ir):
//   clang++ -std=c++17 -O1 -I$IR/inc occt1775.cxx -o occt1775 -L$IR/lib -Wl,-rpath,$IR/lib \
//     -lTKernel -lTKMath -lTKG2d -lTKG3d -lTKGeomBase -lTKBRep -lTKGeomAlgo -lTKTopAlgo -lTKPrim -lTKBO -lTKBool -lTKFillet
// usage: occt1775 N [fillet|chamfer] [size]      N = number of lateral faces (default 24), size default 0.5
// env OCCT1775_WRITE=<path>: also dump the pyramid as a .brep and print the lateral edge's DRAW `explode s e` index (for dprobe).
// output: SETUP line, BUILD line as soon as Build returns, then one RESULT line. A signal ends the process before BUILD.
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeChamfer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepPrimAPI_MakeHalfSpace.hxx>
#include <BRepTools.hxx>
#include <BRep_Tool.hxx>
#include <GProp_GProps.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <NCollection_IndexedDataMap.hxx>
#include <NCollection_List.hxx>
#include <NCollection_Map.hxx>
#include <gp_Pln.hxx>

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <string>

int main(int argc, char** argv)
{
  const int         aNbSides = argc > 1 ? atoi(argv[1]) : 24; // 16 works, 17 and more do not
  const std::string anOp     = argc > 2 ? argv[2] : "fillet";
  const double      aSize    = argc > 3 ? atof(argv[3]) : 0.5;
  const double      aHeight = 30.0, anApothem = 20.0;
  const gp_Pnt      anApex(0.0, 0.0, aHeight);

  TopoDS_Shape aShape = BRepPrimAPI_MakeCylinder(3.0 * anApothem, aHeight).Shape();
  for (int k = 0; k < aNbSides; ++k)
  {
    const double anAngle = 2.0 * M_PI * k / aNbSides;
    const gp_Dir aNormal(aHeight * std::cos(anAngle), aHeight * std::sin(anAngle), anApothem);
    const gp_Pln aPlane(anApex, aNormal);
    const TopoDS_Face aFace = BRepBuilderAPI_MakeFace(aPlane).Face();
    const TopoDS_Solid aSpace =
      BRepPrimAPI_MakeHalfSpace(aFace, anApex.Translated(gp_Vec(aNormal))).Solid();
    aShape = BRepAlgoAPI_Cut(aShape, aSpace).Shape();
  }

  // a lateral edge: a straight edge ending at the apex
  TopTools_IndexedMapOfShape anEdges;
  TopExp::MapShapes(aShape, TopAbs_EDGE, anEdges);
  TopoDS_Edge aLateral;
  for (int i = 1; i <= anEdges.Extent() && aLateral.IsNull(); ++i)
  {
    const TopoDS_Edge& anEdge = TopoDS::Edge(anEdges(i));
    TopoDS_Vertex      aV1, aV2;
    TopExp::Vertices(anEdge, aV1, aV2);
    if (BRep_Tool::Pnt(aV1).Distance(anApex) < 1e-6 || BRep_Tool::Pnt(aV2).Distance(anApex) < 1e-6)
    {
      aLateral = anEdge;
    }
  }

  // not in the reporter's code: how many faces meet at the apex (the reporter's claim is about >= 17)
  int                                                      anApexFaces = 0;
  NCollection_IndexedDataMap<TopoDS_Shape, NCollection_List<TopoDS_Shape>, TopTools_ShapeMapHasher> aVF;
  TopExp::MapShapesAndAncestors(aShape, TopAbs_VERTEX, TopAbs_FACE, aVF);
  for (int i = 1; i <= aVF.Extent(); ++i)
    if (BRep_Tool::Pnt(TopoDS::Vertex(aVF.FindKey(i))).Distance(anApex) < 1e-6)
    {
      // MapShapesAndAncestors lists a face once per edge it reaches the vertex through; count each face once
      TopTools_IndexedMapOfShape aUnique;
      for (NCollection_List<TopoDS_Shape>::Iterator it(aVF(i)); it.More(); it.Next()) aUnique.Add(it.Value());
      anApexFaces = aUnique.Extent();
    }
  int aShapeFaces = 0;
  for (TopExp_Explorer ex(aShape, TopAbs_FACE); ex.More(); ex.Next()) ++aShapeFaces;
  if (aLateral.IsNull())
  {
    printf("RESULT n=%d setup_failed no_lateral_edge pyramid_faces=%d\n", aNbSides, aShapeFaces);
    return 0;
  }

  printf("SETUP n=%d pyramid_faces=%d apex_faces=%d\n", aNbSides, aShapeFaces, anApexFaces);
  fflush(stdout);
  if (const char* aPath = getenv("OCCT1775_WRITE")) // optional: dump the pyramid so dprobe can replay it, and print the lateral edge's DRAW index
  {
    BRepTools::Write(aShape, aPath);
    NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> aSeen;
    int                                                    aK = 0, aIdx = 0;
    aSeen.Add(aShape);
    for (TopExp_Explorer ex(aShape, TopAbs_EDGE); ex.More(); ex.Next())
      if (aSeen.Add(ex.Current()))
      {
        ++aK;
        if (ex.Current().IsSame(aLateral)) aIdx = aK;
      }
    printf("WROTE %s lateral_edge_draw_index=%d edges=%d\n", aPath, aIdx, aK);
    fflush(stdout);
  }
  bool         isDone = false;
  TopoDS_Shape aRes;
  std::string  aNote;
  try
  {
    if (anOp == "chamfer")
    {
      BRepFilletAPI_MakeChamfer aChamfer(aShape);
      aChamfer.Add(aSize, aLateral);
      aChamfer.Build(); // reaches the same code, per the reporter
      isDone = aChamfer.IsDone();
      if (isDone) aRes = aChamfer.Shape();
    }
    else
    {
      BRepFilletAPI_MakeFillet aFillet(aShape);
      aFillet.Add(aSize, aLateral);
      aFillet.Build(); // writes past Edge[]/Face[] in PerformIntersectionAtEnd
      isDone = aFillet.IsDone();
      if (isDone) aRes = aFillet.Shape();
    }
  }
  catch (Standard_Failure const& e)
  {
    aNote = std::string(" EXC=") + e.GetMessageString();
  }
  catch (...)
  {
    aNote = " EXC";
  }
  printf("BUILD n=%d IsDone=%d\n", aNbSides, (int)isDone);
  fflush(stdout);
  int    valid = -1, faces = 0;
  double vol = 0;
  if (isDone && !aRes.IsNull())
  {
    for (TopExp_Explorer ex(aRes, TopAbs_FACE); ex.More(); ex.Next()) ++faces;
    try { valid = BRepCheck_Analyzer(aRes).IsValid() ? 1 : 0; } catch (...) { valid = -2; }
    try { GProp_GProps g; BRepGProp::VolumeProperties(aRes, g); vol = g.Mass(); } catch (...) {}
  }
  printf("RESULT n=%d op=%s size=%g apex_faces=%d nbface=%d pyramid_faces=%d done=%d valid=%d faces=%d vol=%.6g%s\n",
         aNbSides, anOp.c_str(), aSize, anApexFaces, anApexFaces - 2, aShapeFaces, (int)isDone, valid, faces, vol,
         aNote.c_str());
  return 0;
}
