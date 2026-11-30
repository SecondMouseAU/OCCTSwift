// occt1631: OCCT#1631, an external Law_Function radius law on MakeFillet: Build() throws NCollection_Sequence::First.
// compile: I=<scratchpad>/fillets/matrix/snap/ir; c++ -std=c++17 -O1 -I$I/inc occt1631.cxx -L$I/lib -Wl,-rpath,$I/lib -lTKFillet -lTKPrim -lTKBO -lTKBool -lTKTopAlgo -lTKShHealing -lTKGeomAlgo -lTKBRep -lTKG3d -lTKG2d -lTKGeomBase -lTKMath -lTKernel -o occt1631
// usage: occt1631 [VARIANT]
//   setradius (default)  the issue's reproducer: Add(edge); Contour(edge); SetRadius(law, contour, 1); Build()
//   addlaw               the first comment's second sequence: Add(law, edge); Build()
//   setradiusfirst       SetRadius(law, 1, 1) straight after Add(edge), without querying Contour() (the comment's first sequence)
//   simple               control: the same edge with a constant radius 2 (no external law)
// The solid and the edge are the issue's: a 40 x 20 x 10 box at (-20,-10,-5); the edge of length 40 centred (0,10,5);
// the law is Law_Linear from 1 at parameter 0 to 3 at the contour length. Expected by the issue: IsDone true, one closed BRepCheck-valid
// solid of volume 8000 - (1 - pi/4) * 40 * (1^2 + 1*3 + 3^2)/3 = 7962.8023483222241.
// Differences from the issue's source: TopTools_IndexedMapOfShape (deprecated in 8.x) is spelled NCollection_IndexedMap<TopoDS_Shape, TopTools_ShapeMapHasher>, same type; the process also prints one RESULT line, and a signal ends it (the
// runner reports CRASH).
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <GProp_GProps.hxx>
#include <Law_Linear.hxx>
#include <Standard_Failure.hxx>
#include <TopAbs_ShapeEnum.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <NCollection_IndexedMap.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <TopoDS.hxx>
#include <gp_Pnt.hxx>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <iostream>
#include <string>

int main(int argc, char** argv)
{
  std::string variant = argc > 1 ? argv[1] : "setradius";
  const auto shape = BRepPrimAPI_MakeBox(gp_Pnt(-20, -10, -5), 40, 20, 10).Shape();
  NCollection_IndexedMap<TopoDS_Shape, TopTools_ShapeMapHasher> edges;
  TopExp::MapShapes(shape, TopAbs_EDGE, edges);
  for (int i = 1; i <= edges.Extent(); ++i)
  {
    const auto edge = TopoDS::Edge(edges.FindKey(i));
    GProp_GProps props;
    BRepGProp::LinearProperties(edge, props);
    if (std::abs(props.Mass() - 40) > 1e-8 || props.CentreOfMass().Distance(gp_Pnt(0, 10, 5)) > 1e-8) continue;
    try
    {
      BRepFilletAPI_MakeFillet builder(shape);
      occ::handle<Law_Linear> law(new Law_Linear);
      if (variant == "simple")
      {
        builder.Add(2.0, edge);
      }
      else if (variant == "addlaw")
      {
        law->Set(0, 1, 40.0, 3); // the contour is the one edge, length 40
        builder.Add(law, edge);
      }
      else if (variant == "setradiusfirst")
      {
        builder.Add(edge);
        law->Set(0, 1, 40.0, 3);
        builder.SetRadius(law, 1, 1);
      }
      else
      {
        builder.Add(edge);
        const int contour = builder.Contour(edge);
        law->Set(0, 1, builder.Length(contour), 3);
        builder.SetRadius(law, contour, 1);
      }
      builder.Build();
      std::cout << "{\"is_done\":" << (builder.IsDone() ? "true" : "false") << "}\n";
      if (builder.IsDone())
      {
        GProp_GProps vp;
        BRepGProp::VolumeProperties(builder.Shape(), vp);
        int solids = 0;
        for (TopExp_Explorer ex(builder.Shape(), TopAbs_SOLID); ex.More(); ex.Next()) ++solids;
        printf("RESULT done=1 valid=%d solids=%d vol=%.10g expected=%s\n", BRepCheck_Analyzer(builder.Shape()).IsValid() ? 1 : 0, solids, vp.Mass(),
               variant == "simple" ? "(control, constant radius 2)" : "7962.8023483222241");
      }
      else
        printf("RESULT done=0\n");
      return builder.IsDone() ? 0 : 1;
    }
    catch (const Standard_Failure& failure)
    {
      std::cout << "{\"is_done\":false,\"exception\":\"" << failure.what() << "\"}\n";
      printf("RESULT done=0 EXC %s\n", failure.what());
      return 1;
    }
  }
  std::cout << "{\"error\":\"authored physical edge missing\"}\n";
  printf("RESULT error edge missing\n");
  return 2;
}
