// occt1632: OCCT#1632 is an API request (BRepFilletAPI_MakeChamfer exposes no NbFaultyContours/FaultyContour/NbFaultyVertices/
// FaultyVertex/StripeStatus; its ChFi3d_ChBuilder member is private). This program checks the issue's use case at the level the
// issue itself says exists: the same builder driven directly, which does have those accessors, and the MakeChamfer wrapper
// edge by edge. It is context for the request, not a defect reproducer.
// compile: I=<scratchpad>/fillets/matrix/snap/ir; c++ -std=c++17 -O1 -I$I/inc occt1632.cxx -L$I/lib -Wl,-rpath,$I/lib -lTKFillet -lTKPrim -lTKBO -lTKBool -lTKTopAlgo -lTKShHealing -lTKGeomAlgo -lTKBRep -lTKG3d -lTKG2d -lTKGeomBase -lTKMath -lTKernel -o occt1632
// usage: occt1632 [D]    D = chamfer distance on all 12 edges of a 10 x 10 x 2 box, default 2.5 (the issue's use case)
// Output: one line per contour of the ChFi3d_ChBuilder run (the edge's length and the contour's status; status ordinals are
// ChFiDS_ErrorStatus: 0 Ok, 1 Error, 2 WalkingFailure, 3 StartsolFailure, 4 TwistedSurface), one line per edge for the wrapper
// used on that edge alone, then RESULT.
#include <BRepAdaptor_Curve.hxx>
#include <BRepFilletAPI_MakeChamfer.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <ChFi3d_ChBuilder.hxx>
#include <GProp_GProps.hxx>
#include <NCollection_IndexedMap.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <TopoDS.hxx>
#include <cstdio>
#include <cstdlib>
#include <string>

int main(int argc, char** argv)
{
  double d = argc > 1 ? atof(argv[1]) : 2.5;
  TopoDS_Shape box = BRepPrimAPI_MakeBox(10, 10, 2).Shape();
  NCollection_IndexedMap<TopoDS_Shape, TopTools_ShapeMapHasher> E;
  TopExp::MapShapes(box, TopAbs_EDGE, E);
  std::string alone;
  int aloneFailed = 0;
  for (int i = 1; i <= E.Extent(); ++i)
  {
    bool done = false;
    try { BRepFilletAPI_MakeChamfer mk(box); mk.Add(d, TopoDS::Edge(E(i))); mk.Build(); done = mk.IsDone(); } catch (...) {}
    GProp_GProps g; BRepGProp::LinearProperties(E(i), g);
    printf("ALONE edge=%d length=%g done=%d\n", i, g.Mass(), done ? 1 : 0);
    if (!done) { ++aloneFailed; alone += (alone.empty() ? "" : ",") + std::to_string(i); }
  }
  try
  {
    ChFi3d_ChBuilder cb(box);
    for (int i = 1; i <= E.Extent(); ++i) cb.Add(d, TopoDS::Edge(E(i)));
    cb.Compute();
    printf("BUILDER done=%d faultyContours=%d faultyVertices=%d\n", cb.IsDone() ? 1 : 0, cb.NbFaultyContours(), cb.NbFaultyVertices());
    for (int k = 1; k <= cb.NbFaultyContours(); ++k)
    {
      int ic = cb.FaultyContour(k);
      printf("CONTOUR %d status=%d\n", ic, (int)cb.StripeStatus(ic));
    }
    printf("RESULT builder done=%d faultyContours=%d faultyVertices=%d; edges failing alone: %d [%s]\n", cb.IsDone() ? 1 : 0, cb.NbFaultyContours(), cb.NbFaultyVertices(),
           aloneFailed, alone.c_str());
  }
  catch (Standard_Failure const& e) { printf("RESULT EXC %s\n", e.what()); }
  return 0;
}
