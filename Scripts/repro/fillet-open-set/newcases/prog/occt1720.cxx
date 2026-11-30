// OCCT#1720: MakeThickSolidByJoin on the same chamfered solid, other join modes (reported: Arc+Intersection=true IsDone false on
// Windows / intermittently on Linux; Arc+false returns the input unchanged; Intersection+false returns an invalid shape).
// Compile (macOS, against the IR snapshot; adjust IR to the snapshot directory):
//   IR=<scratchpad>/fillets/matrix/snap/ir; clang++ -std=c++17 -I$IR/inc occt1720.cxx -o occt1720 -L$IR/lib -lTKOffset -lTKFillet -lTKBool -lTKBO -lTKPrim -lTKShHealing -lTKGeomAlgo -lTKTopAlgo -lTKBRep -lTKG3d -lTKG2d -lTKGeomBase -lTKMath -lTKernel -Wl,-rpath,$IR/lib
// Run: occt1720 [SRC=build [JOIN a|i  INTER 1|0  [N=40]]]
//   With no JOIN argument the default rows run in one process and one RESULT line carries them all: Arc/true x40 copies, Arc/false x10, Intersection/false x10 (kept small so a loaded machine finishes inside 60 s; pass
//   `build a 1 300` style arguments for a larger sample, about 0.15 s per copy on an idle machine)
//   SRC    build            the solid is rebuilt as the issue / its comment describe: two 10 x 10 x 20 boxes overlapping 5 x 5
//                           (boxes at (0,0,0) and (5,5,0)), fused, ShapeUpgrade_UnifySameDomain(true,true,true), a 1 mm chamfer
//                           on every unique edge (24 edges), BRepFilletAPI_MakeChamfer
//          path.brep        the reporter's chamfered_double_square.brep, read with BRepTools::Read
//   JOIN   a = GeomAbs_Arc, i = GeomAbs_Intersection
//   INTER  the `Intersection` argument of MakeThickSolidByJoin
//   N      number of runs; each run uses a fresh BRepBuilderAPI_Copy(solid, false) so the TShapes get new addresses (the
//          issue 1720 comment's method; address-dependent behaviour shows as differing outcomes)
// The call is MakeThickSolidByJoin(shape, {top face}, -2.0, 1e-3, BRepOffset_Skin, INTER, SelfInter=false, JOIN), the top face being
// the one whose centre of mass is at z=20 (the DRAW script uses s_11 of `explode s F`; this program prints whether that is the same
// face). One RESULT line gives a histogram of the outcomes: done flag, BRepOffset_Error, BRepCheck validity, volume.
// A segmentation fault ends the process before the RESULT line (STAGE lines show how far it got); the runner reports CRASH.
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBuilderAPI_Copy.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeChamfer.hxx>
#include <BRepGProp.hxx>
#include <BRepOffsetAPI_MakeThickSolid.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepTools.hxx>
#include <BRep_Builder.hxx>
#include <GProp_GProps.hxx>
#include <NCollection_IndexedMap.hxx>
#include <NCollection_List.hxx>
#include <NCollection_Map.hxx>
#include <ShapeUpgrade_UnifySameDomain.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <TopoDS.hxx>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <string>
#include <vector>

static double centreZ(const TopoDS_Shape& f)
{
  GProp_GProps p;
  BRepGProp::SurfaceProperties(f, p);
  return p.CentreOfMass().Z();
}

static double volume(const TopoDS_Shape& s)
{
  GProp_GProps p;
  BRepGProp::VolumeProperties(s, p);
  return p.Mass();
}

static std::vector<TopoDS_Shape> explodeUnique(const TopoDS_Shape& s, TopAbs_ShapeEnum t)
{
  NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> seen;
  std::vector<TopoDS_Shape>                              out;
  seen.Add(s);
  for (TopExp_Explorer ex(s, t); ex.More(); ex.Next())
    if (seen.Add(ex.Current()))
      out.push_back(ex.Current());
  return out;
}

struct Row
{
  const char* join;
  int         inter;
  int         n;
};

// Runs one row; returns "label: outcome xK | outcome xK".
static std::string runRow(const TopoDS_Shape& solid, const Row& row)
{
  const GeomAbs_JoinType     jt = !strcmp(row.join, "i") ? GeomAbs_Intersection : GeomAbs_Arc;
  std::map<std::string, int> outcomes;
  for (int k = 0; k < row.n; ++k)
  {
    char key[256];
    try
    {
      const TopoDS_Shape             shape = row.n > 1 ? BRepBuilderAPI_Copy(solid, false).Shape() : solid;
      NCollection_List<TopoDS_Shape> removed;
      for (TopExp_Explorer ex(shape, TopAbs_FACE); ex.More(); ex.Next())
        if (std::abs(centreZ(ex.Current()) - 20.0) < 1e-6)
          removed.Append(ex.Current());
      if (k == 0)
      {
        printf("STAGE calling MakeThickSolidByJoin join=%s inter=%d removed_faces=%d n=%d\n", row.join, row.inter,
               (int)removed.Size(), row.n);
        fflush(stdout);
      }
      BRepOffsetAPI_MakeThickSolid mk;
      mk.MakeThickSolidByJoin(shape, removed, -2.0, 1e-3, BRepOffset_Skin, row.inter != 0, false, jt);
      if (!mk.IsDone())
      {
        snprintf(key, sizeof key, "IsDone=0 error=%d", (int)mk.MakeOffset().Error());
      }
      else
      {
        const TopoDS_Shape r = mk.Shape();
        int faces = 0;
        for (TopExp_Explorer fx(r, TopAbs_FACE); fx.More(); fx.Next())
          ++faces;
        snprintf(key, sizeof key, "IsDone=1 error=%d valid=%d vol=%.4f faces=%d same_shape_as_input=%d",
                 (int)mk.MakeOffset().Error(), BRepCheck_Analyzer(r).IsValid() ? 1 : 0, volume(r), faces, r.IsSame(shape) ? 1 : 0);
      }
    }
    catch (Standard_Failure const& e)
    {
      snprintf(key, sizeof key, "EXC %s", e.GetMessageString());
    }
    ++outcomes[key];
  }
  std::string line = std::string(!strcmp(row.join, "i") ? "Intersection" : "Arc") + "/Intersection=" + (row.inter ? "true" : "false")
                     + " n=" + std::to_string(row.n) + ": ";
  bool first = true;
  for (const auto& o : outcomes)
  {
    line += (first ? "" : " | ") + o.first + " x" + std::to_string(o.second);
    first = false;
  }
  return line;
}

int main(int argc, char** argv)
{
  const std::string src = argc > 1 ? argv[1] : "build";
  std::vector<Row>  rows;
  if (argc > 3)
    rows.push_back({!strcmp(argv[2], "i") ? "i" : "a", atoi(argv[3]), argc > 4 ? atoi(argv[4]) : 40});
  else
    rows = {{"a", 1, 40}, {"a", 0, 10}, {"i", 0, 10}};
  TopoDS_Shape solid;
  try
  {
    if (src == "build")
    {
      const TopoDS_Shape fused = BRepAlgoAPI_Fuse(BRepPrimAPI_MakeBox(gp_Pnt(0, 0, 0), 10, 10, 20).Shape(),
                                                  BRepPrimAPI_MakeBox(gp_Pnt(5, 5, 0), 10, 10, 20).Shape())
                                   .Shape();
      ShapeUpgrade_UnifySameDomain unify(fused, true, true, true);
      unify.Build();
      NCollection_IndexedMap<TopoDS_Shape, TopTools_ShapeMapHasher> edges;
      TopExp::MapShapes(unify.Shape(), TopAbs_EDGE, edges);
      BRepFilletAPI_MakeChamfer ch(unify.Shape());
      for (int i = 1; i <= edges.Extent(); ++i)
        ch.Add(1.0, TopoDS::Edge(edges(i)));
      ch.Build();
      if (!ch.IsDone())
      {
        printf("RESULT setup_failed chamfer_not_done\n");
        return 0;
      }
      solid = ch.Shape();
      printf("STAGE built edges_chamfered=%d\n", edges.Extent());
    }
    else
    {
      BRep_Builder bb;
      if (!BRepTools::Read(solid, src.c_str(), bb))
      {
        printf("RESULT setup_failed readfail\n");
        return 0;
      }
    }
    printf("STAGE input valid=%d vol=%.4f faces=%d\n", BRepCheck_Analyzer(solid).IsValid() ? 1 : 0, volume(solid),
           (int)explodeUnique(solid, TopAbs_FACE).size());
    {
      auto faces = explodeUnique(solid, TopAbs_FACE);
      int  top   = 0;
      for (size_t i = 0; i < faces.size(); ++i)
        if (std::abs(centreZ(faces[i]) - 20.0) < 1e-6)
          top = (int)i + 1;
      printf("STAGE top_face explode_index=%d (DRAW s_11 centre z=%.4f)\n", top,
             faces.size() >= 11 ? centreZ(faces[10]) : -1.0);
    }
    fflush(stdout);
  }
  catch (Standard_Failure const& e)
  {
    printf("RESULT setup_failed EXC %s\n", e.GetMessageString());
    return 0;
  }
  std::string all;
  for (const auto& r : rows)
    all += (all.empty() ? "" : " ;; ") + runRow(solid, r);
  printf("RESULT src=%s %s\n", src == "build" ? "build" : "brep", all.c_str());
  return 0;
}
