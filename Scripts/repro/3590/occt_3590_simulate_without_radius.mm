// OCCTSwift#3590 ground truth: Simulate(IC) on a contour that holds no radius.
//
// Every case runs in its own forked child, so a SIGSEGV is a line of output and not the end of the
// probe. See README.md for the compile line.

#include <BRepBuilderAPI_MakeVertex.hxx>
#include <BRepFilletAPI_MakeChamfer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRep_Tool.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Vertex.hxx>
#include <gp_Pnt.hxx>

#include <cmath>
#include <cstdio>
#include <functional>
#include <sys/wait.h>
#include <unistd.h>

static TopoDS_Shape theBox()
{
  return BRepPrimAPI_MakeBox(10.0, 10.0, 10.0).Shape();
}

static TopoDS_Edge edgeOf(const TopoDS_Shape& theShape, int theIndex)
{
  TopTools_IndexedMapOfShape aMap;
  TopExp::MapShapes(theShape, TopAbs_EDGE, aMap);
  return TopoDS::Edge(aMap(theIndex));
}

// A vertex that belongs to no shape under test.
static TopoDS_Vertex foreignVertex()
{
  return BRepBuilderAPI_MakeVertex(gp_Pnt(100.0, 100.0, 100.0)).Vertex();
}

// The box with its four vertical edges filleted at 2: its top is a closed tangent chain.
static TopoDS_Shape roundedBox()
{
  TopoDS_Shape               aBox = theBox();
  BRepFilletAPI_MakeFillet   aFillet(aBox);
  TopTools_IndexedMapOfShape aMap;
  TopExp::MapShapes(aBox, TopAbs_EDGE, aMap);
  for (int i = 1; i <= aMap.Extent(); ++i)
  {
    TopoDS_Vertex aV1, aV2;
    TopExp::Vertices(TopoDS::Edge(aMap(i)), aV1, aV2);
    const gp_Pnt aP1 = BRep_Tool::Pnt(aV1), aP2 = BRep_Tool::Pnt(aV2);
    if (std::abs(aP1.X() - aP2.X()) < 1e-9 && std::abs(aP1.Y() - aP2.Y()) < 1e-9)
      aFillet.Add(2.0, TopoDS::Edge(aMap(i)));
  }
  aFillet.Build();
  return aFillet.Shape();
}

static TopoDS_Edge topEdge(const TopoDS_Shape& theShape)
{
  TopTools_IndexedMapOfShape aMap;
  TopExp::MapShapes(theShape, TopAbs_EDGE, aMap);
  for (int i = 1; i <= aMap.Extent(); ++i)
  {
    TopoDS_Vertex aV1, aV2;
    TopExp::Vertices(TopoDS::Edge(aMap(i)), aV1, aV2);
    if (std::abs(BRep_Tool::Pnt(aV1).Z() - 10.0) < 1e-6
        && std::abs(BRep_Tool::Pnt(aV2).Z() - 10.0) < 1e-6)
      return TopoDS::Edge(aMap(i));
  }
  return TopoDS_Edge();
}

// What the bridge's #3367 test reads for each edge of contour 1.
static void printRadii(BRepFilletAPI_MakeFillet& theFillet)
{
  printf("edges=%d radii=[", theFillet.NbEdges(1));
  for (int e = 1; e <= theFillet.NbEdges(1); ++e)
  {
    try
    {
      printf("%s%g", e > 1 ? " " : "", theFillet.Radius(1, theFillet.Edge(1, e)));
    }
    catch (const Standard_Failure& aFailure)
    {
      printf("%sthrows", e > 1 ? " " : "");
    }
  }
  printf("] ");
}

static void simulate(BRepFilletAPI_MakeFillet& theFillet)
{
  printRadii(theFillet);
  fflush(stdout);
  theFillet.Simulate(1);
  printf("Simulate returned, NbComputedSurfaces=%d status=%d",
         theFillet.NbComputedSurfaces(1),
         (int)theFillet.StripeStatus(1));
}

static void build(BRepFilletAPI_MakeFillet& theFillet)
{
  printRadii(theFillet);
  fflush(stdout);
  theFillet.Build();
  printf("Build returned, IsDone=%d", theFillet.IsDone() ? 1 : 0);
}

static void child(const char* theName, const std::function<void()>& theCase)
{
  printf("%-50s ", theName);
  fflush(stdout);
  const pid_t aPid = fork();
  if (aPid == 0)
  {
    alarm(60);
    try
    {
      theCase();
    }
    catch (const Standard_Failure& aFailure)
    {
      printf("throws %s", aFailure.what());
    }
    printf("\n");
    fflush(stdout);
    _exit(0);
  }
  int aStatus = 0;
  waitpid(aPid, &aStatus, 0);
  if (WIFSIGNALED(aStatus))
    printf("SIGNAL %d\n", WTERMSIG(aStatus));
  fflush(stdout);
}

int main()
{
  setvbuf(stdout, nullptr, _IONBF, 0);

  // Each of Simulate and Build, after the same calls.
  struct Verb
  {
    const char* name;
    void (*run)(BRepFilletAPI_MakeFillet&);
  };
  const Verb verbs[] = {{"Simulate", simulate}, {"Build", build}};

  struct State
  {
    const char* name;
    bool        tangent;
    std::function<void(BRepFilletAPI_MakeFillet&, const TopoDS_Edge&)> calls;
  };
  const State states[] = {
    {"Add(1)", false, [](auto& f, const auto& e) { f.Add(1.0, e); }},
    {"Add(1), Reset",
     false,
     [](auto& f, const auto& e) {
       f.Add(1.0, e);
       f.ResetContour(1);
     }},
    {"Add(1,2), Reset",
     false,
     [](auto& f, const auto& e) {
       f.Add(1.0, 2.0, e);
       f.ResetContour(1);
     }},
    {"Add(E) only", false, [](auto& f, const auto& e) { f.Add(e); }},
    {"Add(0)", false, [](auto& f, const auto& e) { f.Add(0.0, e); }},
    {"Add(-1)", false, [](auto& f, const auto& e) { f.Add(-1.0, e); }},
    {"Add(1), Reset, SetRadius(1,edge)",
     false,
     [](auto& f, const auto& e) {
       f.Add(1.0, e);
       f.ResetContour(1);
       f.SetRadius(1.0, 1, e);
     }},
    {"Add(1), Reset, SetRadius(1,first vertex)",
     false,
     [](auto& f, const auto& e) {
       f.Add(1.0, e);
       f.ResetContour(1);
       f.SetRadius(1.0, 1, f.FirstVertex(1));
     }},
    {"Add(1), Reset, SetRadius(1,foreign vertex)",
     false,
     [](auto& f, const auto& e) {
       f.Add(1.0, e);
       f.ResetContour(1);
       f.SetRadius(1.0, 1, foreignVertex());
     }},
    {"Add(1), SetRadius(3,foreign vertex)",
     false,
     [](auto& f, const auto& e) {
       f.Add(1.0, e);
       f.SetRadius(3.0, 1, foreignVertex());
     }},
    {"tangent: Add(1)", true, [](auto& f, const auto& e) { f.Add(1.0, e); }},
    {"tangent: Add(1), Reset",
     true,
     [](auto& f, const auto& e) {
       f.Add(1.0, e);
       f.ResetContour(1);
     }},
    {"tangent: Add(1), Reset, SetRadius(1,one edge)",
     true,
     [](auto& f, const auto& e) {
       f.Add(1.0, e);
       f.ResetContour(1);
       f.SetRadius(1.0, 1, e);
     }},
  };

  for (const State& aState : states)
  {
    for (const Verb& aVerb : verbs)
    {
      char aName[128];
      snprintf(aName, sizeof(aName), "%s, %s", aState.name, aVerb.name);
      child(aName, [&]() {
        const TopoDS_Shape       aShape = aState.tangent ? roundedBox() : theBox();
        const TopoDS_Edge        anEdge = aState.tangent ? topEdge(aShape) : edgeOf(aShape, 1);
        BRepFilletAPI_MakeFillet aFillet(aShape);
        aState.calls(aFillet, anEdge);
        aVerb.run(aFillet);
      });
    }
  }

  // The chamfer maker has a ResetContour too. The bridge exposes no call to it.
  for (const bool doReset : {false, true})
  {
    for (const bool doBuild : {false, true})
    {
      char aName[128];
      snprintf(aName,
               sizeof(aName),
               "chamfer: Add(1)%s, %s",
               doReset ? ", Reset" : "",
               doBuild ? "Build" : "Simulate");
      child(aName, [&]() {
        const TopoDS_Shape        aShape = theBox();
        BRepFilletAPI_MakeChamfer aChamfer(aShape);
        aChamfer.Add(1.0, edgeOf(aShape, 1));
        if (doReset)
          aChamfer.ResetContour(1);
        double aDist = -1.0;
        aChamfer.GetDist(1, aDist);
        printf("dist=%g ", aDist);
        fflush(stdout);
        if (doBuild)
        {
          aChamfer.Build();
          printf("Build returned, IsDone=%d", aChamfer.IsDone() ? 1 : 0);
        }
        else
        {
          aChamfer.Simulate(1);
          printf("Simulate returned, NbSurf=%d", aChamfer.NbSurf(1));
        }
      });
    }
  }
  return 0;
}
