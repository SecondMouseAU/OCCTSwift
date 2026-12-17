// OCCTSwift#3604 ground truth: what Build() does with each state a fillet contour's radius list can be in.
//
// Every case runs in its own forked child, so a SIGSEGV or a hang is a line of output and not the
// end of the probe. Each row also says what two bridge guards decide for that state:
//   per-edge  the #3367 test (every edge of every contour reads a positive radius, or throws)
//   contour   the #3604 test (every contour holds a radius, and no constant radius is <= 0)

#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBuilderAPI_MakeVertex.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRep_Tool.hxx>
#include <GProp_GProps.hxx>
#include <Standard_DomainError.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Vertex.hxx>
#include <gp_Pnt.hxx>

#include <cmath>
#include <csignal>
#include <cstdio>
#include <functional>
#include <limits>
#include <string>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>

static const double THE_NAN = std::numeric_limits<double>::quiet_NaN();
static const double THE_INF = std::numeric_limits<double>::infinity();

// --- shapes -----------------------------------------------------------------------------------

static TopoDS_Edge edgeOf(const TopoDS_Shape& theShape, int theIndex)
{
  TopTools_IndexedMapOfShape aMap;
  TopExp::MapShapes(theShape, TopAbs_EDGE, aMap);
  return TopoDS::Edge(aMap(theIndex));
}

static bool isVertical(const TopoDS_Edge& theEdge)
{
  TopoDS_Vertex aV1, aV2;
  TopExp::Vertices(theEdge, aV1, aV2);
  const gp_Pnt aP1 = BRep_Tool::Pnt(aV1), aP2 = BRep_Tool::Pnt(aV2);
  return std::abs(aP1.X() - aP2.X()) < 1e-9 && std::abs(aP1.Y() - aP2.Y()) < 1e-9
         && std::abs(aP1.Z() - aP2.Z()) > 1e-9;
}

// A 20 box with the vertical edges that pass the filter rounded at 4.
static TopoDS_Shape roundedBox(const std::function<bool(const gp_Pnt&)>& theFilter)
{
  TopoDS_Shape               aBox = BRepPrimAPI_MakeBox(20.0, 20.0, 20.0).Shape();
  BRepFilletAPI_MakeFillet   aFillet(aBox);
  TopTools_IndexedMapOfShape aMap;
  TopExp::MapShapes(aBox, TopAbs_EDGE, aMap);
  for (int i = 1; i <= aMap.Extent(); ++i)
  {
    const TopoDS_Edge anEdge = TopoDS::Edge(aMap(i));
    TopoDS_Vertex     aV1, aV2;
    TopExp::Vertices(anEdge, aV1, aV2);
    if (isVertical(anEdge) && theFilter(BRep_Tool::Pnt(aV1)))
      aFillet.Add(4.0, anEdge);
  }
  aFillet.Build();
  return aFillet.Shape();
}

// A straight edge of the top rim at y == 0, or the first top edge.
static TopoDS_Edge topEdge(const TopoDS_Shape& theShape)
{
  TopTools_IndexedMapOfShape aMap;
  TopExp::MapShapes(theShape, TopAbs_EDGE, aMap);
  double aTop = -1e100;
  for (int i = 1; i <= aMap.Extent(); ++i)
  {
    TopoDS_Vertex aV1, aV2;
    TopExp::Vertices(TopoDS::Edge(aMap(i)), aV1, aV2);
    aTop = std::max(aTop, BRep_Tool::Pnt(aV1).Z());
  }
  for (int i = 1; i <= aMap.Extent(); ++i)
  {
    TopoDS_Vertex aV1, aV2;
    TopExp::Vertices(TopoDS::Edge(aMap(i)), aV1, aV2);
    const gp_Pnt aP1 = BRep_Tool::Pnt(aV1), aP2 = BRep_Tool::Pnt(aV2);
    if (std::abs(aP1.Z() - aTop) < 1e-6 && std::abs(aP2.Z() - aTop) < 1e-6
        && std::abs(aP1.Y()) < 1e-6 && std::abs(aP2.Y()) < 1e-6)
      return TopoDS::Edge(aMap(i));
  }
  for (int i = 1; i <= aMap.Extent(); ++i)
  {
    TopoDS_Vertex aV1, aV2;
    TopExp::Vertices(TopoDS::Edge(aMap(i)), aV1, aV2);
    if (std::abs(BRep_Tool::Pnt(aV1).Z() - aTop) < 1e-6
        && std::abs(BRep_Tool::Pnt(aV2).Z() - aTop) < 1e-6)
      return TopoDS::Edge(aMap(i));
  }
  return TopoDS_Edge();
}

struct Shape
{
  const char*  name;
  TopoDS_Shape shape;
  TopoDS_Edge  seed; // the edge whose contour the states are applied to
};

// --- the two guards ---------------------------------------------------------------------------

static bool perEdgeGuard(BRepFilletAPI_MakeFillet& f)
{
  for (int c = 1; c <= f.NbContours(); ++c)
    for (int e = 1; e <= f.NbEdges(c); ++e)
    {
      double r = 0.0;
      try
      {
        r = f.Radius(c, f.Edge(c, e));
      }
      catch (const Standard_DomainError&)
      {
        continue;
      }
      if (!(r > 0.0))
        return false;
    }
  return true;
}

// The bridge's rule since #3604, copied from OCCTBridge_Modeling_Fillet.mm.
static bool occtFilletContourHasRadius(BRepFilletAPI_MakeFillet& fillet, int contourIndex)
{
  if (fillet.IsConstant(contourIndex))
    return true;
  for (int e = 1; e <= fillet.NbEdges(contourIndex); ++e)
  {
    try
    {
      if (fillet.Radius(contourIndex, fillet.Edge(contourIndex, e)) != 0.0)
        return true;
    }
    catch (const Standard_DomainError&)
    {
      return true;
    }
  }
  return false;
}

static bool contourGuard(BRepFilletAPI_MakeFillet& f)
{
  for (int c = 1; c <= f.NbContours(); ++c)
    if (!occtFilletContourHasRadius(f, c) || (f.IsConstant(c) && !(f.Radius(c) > 0.0)))
      return false;
  return true;
}

// --- one case ---------------------------------------------------------------------------------

struct Chain
{
  std::vector<TopoDS_Edge>   edges;
  std::vector<TopoDS_Vertex> vertices; // vertices[i] starts edges[i]; the last one ends the chain
  bool                       closed = false;
};

static Chain chainOf(const Shape& theShape)
{
  BRepFilletAPI_MakeFillet f(theShape.shape);
  f.Add(1.0, theShape.seed);
  Chain aChain;
  for (int e = 1; e <= f.NbEdges(1); ++e)
    aChain.edges.push_back(f.Edge(1, e));
  aChain.vertices.push_back(f.FirstVertex(1));
  for (size_t i = 0; i + 1 < aChain.edges.size(); ++i)
  {
    TopoDS_Vertex aCommon;
    TopExp::CommonVertex(aChain.edges[i], aChain.edges[i + 1], aCommon);
    aChain.vertices.push_back(aCommon);
  }
  aChain.vertices.push_back(f.LastVertex(1));
  aChain.closed = f.Closed(1);
  return aChain;
}

typedef std::function<void(BRepFilletAPI_MakeFillet&, const Shape&, const Chain&)> Calls;

static double volumeOf(const TopoDS_Shape& theShape)
{
  GProp_GProps aProps;
  BRepGProp::VolumeProperties(theShape, aProps);
  return aProps.Mass();
}

static void child(const Shape& theShape, const Chain& theChain, const std::string& theName,
                  const Calls& theCalls)
{
  printf("%-10s %-44s ", theShape.name, theName.c_str());
  fflush(stdout);
  const pid_t aPid = fork();
  if (aPid == 0)
  {
    alarm(30);
    try
    {
      BRepFilletAPI_MakeFillet f(theShape.shape);
      theCalls(f, theShape, theChain);
      printf("per-edge=%s contour=%s ", perEdgeGuard(f) ? "pass  " : "refuse",
             contourGuard(f) ? "pass  " : "refuse");
      fflush(stdout);
      f.Build();
      if (!f.IsDone())
        printf("not done");
      else
      {
        int aSolids = 0;
        for (TopExp_Explorer x(f.Shape(), TopAbs_SOLID); x.More(); x.Next())
          ++aSolids;
        printf("done vol=%.3f solids=%d valid=%d", volumeOf(f.Shape()), aSolids,
               BRepCheck_Analyzer(f.Shape()).IsValid() ? 1 : 0);
      }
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
    printf("SIGNAL %d%s\n", WTERMSIG(aStatus), WTERMSIG(aStatus) == SIGALRM ? " (hang)" : "");
  fflush(stdout);
}

static std::string fmt(const char* theFormat, double a = 0, double b = 0, double c = 0)
{
  char aBuffer[128];
  snprintf(aBuffer, sizeof(aBuffer), theFormat, a, b, c);
  return aBuffer;
}

// Does occtFilletContourHasRadius() find a radius wherever one was given at a vertex? Every
// assignment of {none, 0, 1, 2} to the vertices of each chain, written in both orders.
static void checkVertexArrangements(const std::vector<Shape>& aShapes)
{
  printf("# vertex arrangements\n");
  for (const Shape& aShape : aShapes)
  {
    const Chain aChain = chainOf(aShape);
    // A closed chain's last vertex is its first.
    const int nv = (int)aChain.vertices.size() - (aChain.closed ? 1 : 0);
    long long aCombos = 1;
    for (int i = 0; i < nv; ++i)
      aCombos *= 4;
    long long aChecked = 0, aMissed = 0, aPhantom = 0;
    BRepFilletAPI_MakeFillet f(aShape.shape);
    f.Add(1.0, aShape.seed);
    for (long long m = 0; m < aCombos; ++m)
      for (const bool aReverse : {false, true})
      {
        f.ResetContour(1);
        bool aGiven = false;
        for (int k = 0; k < nv; ++k)
        {
          const int i = aReverse ? nv - 1 - k : k;
          const int aDigit = (int)((m >> (2 * i)) & 3);
          if (aDigit == 0)
            continue;
          f.SetRadius(double(aDigit - 1), 1, aChain.vertices[i]);
          aGiven = true;
        }
        const bool aFound = occtFilletContourHasRadius(f, 1);
        ++aChecked;
        if (aGiven && !aFound)
          ++aMissed;
        if (!aGiven && aFound)
          ++aPhantom;
      }
    printf("%-10s vertices=%d states=%lld given-but-not-found=%lld found-but-not-given=%lld\n",
           aShape.name, nv, aChecked, aMissed, aPhantom);
  }
}

int main()
{
  setvbuf(stdout, nullptr, _IONBF, 0);

  std::vector<Shape> aShapes;
  {
    TopoDS_Shape aBox = BRepPrimAPI_MakeBox(10.0, 10.0, 10.0).Shape();
    aShapes.push_back({"box-edge", aBox, edgeOf(aBox, 1)});
    TopoDS_Shape aClosed = roundedBox([](const gp_Pnt&) { return true; });
    aShapes.push_back({"closed-8", aClosed, topEdge(aClosed)});
    TopoDS_Shape anOpen = roundedBox([](const gp_Pnt& p) { return p.Y() < 1.0; });
    aShapes.push_back({"open-5", anOpen, topEdge(anOpen)});
    TopoDS_Shape aCylinder = BRepPrimAPI_MakeCylinder(10.0, 10.0).Shape();
    aShapes.push_back({"circle", aCylinder, topEdge(aCylinder)});
  }

  for (const Shape& aShape : aShapes)
  {
    const Chain aChain = chainOf(aShape);
    const int   n      = (int)aChain.edges.size();
    printf("# %s: %d edges, %s, volume %.3f\n", aShape.name, n,
           aChain.closed ? "closed" : "open", volumeOf(aShape.shape));
    auto run = [&](const std::string& theName, const Calls& theCalls) {
      child(aShape, aChain, theName, theCalls);
    };
    // Every state below starts from a contour with an empty list, so indices are stable.
    auto reset = [](BRepFilletAPI_MakeFillet& f, const Shape& s) {
      f.Add(1.0, s.seed);
      f.ResetContour(1);
    };

    run("reference: Add(1,seed)", [](auto& f, const auto& s, const auto&) { f.Add(1.0, s.seed); });
    run("empty list", [&](auto& f, const auto& s, const auto&) { reset(f, s); });

    for (int k = 0; k < n; ++k)
    {
      run(fmt("Add(1) on edge %g only", k), [k](auto& f, const auto&, const auto& c) {
        f.Add(1.0, c.edges[k]);
      });
      run(fmt("reset, radius 1 on edge %g", k), [&, k](auto& f, const auto& s, const auto& c) {
        reset(f, s);
        f.SetRadius(1.0, 1, c.edges[k]);
      });
    }

    const int nv = (int)aChain.vertices.size();
    for (int i = 0; i < nv; ++i)
      run(fmt("reset, radius 1 at vertex %g", i), [&, i](auto& f, const auto& s, const auto& c) {
        reset(f, s);
        f.SetRadius(1.0, 1, c.vertices[i]);
      });

    const std::vector<std::pair<int, int>> aPairs = {
      {0, nv - 1}, {0, nv / 2}, {1 % nv, nv / 2}, {nv / 2, nv - 1}, {(nv / 2) % nv, (nv / 2 + 1) % nv}};
    for (const auto& aPair : aPairs)
      for (const double r2 : {1.0, 2.0, 0.0})
        run(fmt("reset, vertex %g=1, vertex %g=%g", aPair.first, aPair.second, r2),
            [&, aPair, r2](auto& f, const auto& s, const auto& c) {
              reset(f, s);
              f.SetRadius(1.0, 1, c.vertices[aPair.first]);
              f.SetRadius(r2, 1, c.vertices[aPair.second]);
            });

    auto foreign = []() {
      return BRepBuilderAPI_MakeVertex(gp_Pnt(100.0, 100.0, 100.0)).Vertex();
    };
    run("reset, foreign vertex=1", [&](auto& f, const auto& s, const auto&) {
      reset(f, s);
      f.SetRadius(1.0, 1, foreign());
    });
    run("reset, foreign vertex=1, vertex 0=2", [&](auto& f, const auto& s, const auto& c) {
      reset(f, s);
      f.SetRadius(1.0, 1, foreign());
      f.SetRadius(2.0, 1, c.vertices[0]);
    });
    run("reset, foreign vertex=2, edge 0=1", [&](auto& f, const auto& s, const auto& c) {
      reset(f, s);
      f.SetRadius(2.0, 1, foreign());
      f.SetRadius(1.0, 1, c.edges[0]);
    });
    run("Add(1), foreign vertex=3", [&](auto& f, const auto& s, const auto&) {
      f.Add(1.0, s.seed);
      f.SetRadius(3.0, 1, foreign());
    });

    for (const double x : {0.0, -1.0, THE_NAN, THE_INF, 1e300})
    {
      run(fmt("Add(%g,seed)", x), [x](auto& f, const auto& s, const auto&) { f.Add(x, s.seed); });
      run(fmt("reset, radius %g at vertex 0", x), [&, x](auto& f, const auto& s, const auto& c) {
        reset(f, s);
        f.SetRadius(x, 1, c.vertices[0]);
      });
      run(fmt("Add(1,%g,seed)", x), [x](auto& f, const auto& s, const auto&) {
        f.Add(1.0, x, s.seed);
      });
      run(fmt("Add(%g,1,seed)", x), [x](auto& f, const auto& s, const auto&) {
        f.Add(x, 1.0, s.seed);
      });
      // one good edge, one edge or vertex holding x
      const std::vector<std::pair<int, int>> anEdgePairs = {
        {0, 1 % n}, {0, n / 2}, {1 % n, 0}, {n - 1, 0}};
      for (const auto& aPair : anEdgePairs)
      {
        if (aPair.first == aPair.second)
          continue;
        run(fmt("reset, edge %g=1, edge %g=%g", aPair.first, aPair.second, x),
            [&, aPair, x](auto& f, const auto& s, const auto& c) {
              reset(f, s);
              f.SetRadius(1.0, 1, c.edges[aPair.first]);
              f.SetRadius(x, 1, c.edges[aPair.second]);
            });
      }
      run(fmt("reset, edge 0=1, vertex %g=%g", nv / 2, x), [&, x, nv](auto& f, const auto& s,
                                                                      const auto& c) {
        reset(f, s);
        f.SetRadius(1.0, 1, c.edges[0]);
        f.SetRadius(x, 1, c.vertices[nv / 2]);
      });
    }

    auto foreignEdge = []() {
      return edgeOf(BRepPrimAPI_MakeBox(gp_Pnt(100.0, 100.0, 100.0), 3.0, 3.0, 3.0).Shape(), 1);
    };
    run("reset, foreign EDGE=1", [&](auto& f, const auto& s, const auto&) {
      reset(f, s);
      f.SetRadius(1.0, 1, foreignEdge());
    });
    run("Add(1), foreign EDGE=3", [&](auto& f, const auto& s, const auto&) {
      f.Add(1.0, s.seed);
      f.SetRadius(3.0, 1, foreignEdge());
    });
    run("reset, two radii (1,2) on edge 1 of contour", [&](auto& f, const auto& s, const auto&) {
      reset(f, s);
      f.SetRadius(1.0, 2.0, 1, 1);
    });
    run("reset, two radii (0,1) on edge 1 of contour", [&](auto& f, const auto& s, const auto&) {
      reset(f, s);
      f.SetRadius(0.0, 1.0, 1, 1);
    });
    run("reset, two radii (0,0) on edge 1 of contour", [&](auto& f, const auto& s, const auto&) {
      reset(f, s);
      f.SetRadius(0.0, 0.0, 1, 1);
    });
    run("Simulate, reset, radius 1 at vertex 0", [&](auto& f, const auto& s, const auto& c) {
      f.Add(1.0, s.seed);
      f.Simulate(1);
      f.ResetContour(1);
      f.SetRadius(1.0, 1, c.vertices[0]);
    });
  }

  // Two contours: the second one decides.
  {
    TopoDS_Shape aBox = BRepPrimAPI_MakeBox(10.0, 10.0, 10.0).Shape();
    // Two parallel vertical edges.
    TopTools_IndexedMapOfShape aMap;
    TopExp::MapShapes(aBox, TopAbs_EDGE, aMap);
    std::vector<TopoDS_Edge> aVertical;
    for (int i = 1; i <= aMap.Extent(); ++i)
      if (isVertical(TopoDS::Edge(aMap(i))))
        aVertical.push_back(TopoDS::Edge(aMap(i)));
    const Shape aShape = {"two", aBox, aVertical[0]};
    const Chain aChain;
    const TopoDS_Edge aSecond = aVertical[2];
    child(aShape, aChain, "both Add(1)", [&](auto& f, const auto& s, const auto&) {
      f.Add(1.0, s.seed);
      f.Add(1.0, aSecond);
    });
    child(aShape, aChain, "second reset", [&](auto& f, const auto& s, const auto&) {
      f.Add(1.0, s.seed);
      f.Add(1.0, aSecond);
      f.ResetContour(2);
    });
    child(aShape, aChain, "second reset, vertex radius", [&](auto& f, const auto& s, const auto&) {
      f.Add(1.0, s.seed);
      f.Add(1.0, aSecond);
      f.ResetContour(2);
      f.SetRadius(1.0, 2, f.FirstVertex(2));
    });
    for (const double x : {0.0, -1.0, THE_NAN})
      child(aShape, aChain, fmt("second Add(%g)", x), [&, x](auto& f, const auto& s, const auto&) {
        f.Add(1.0, s.seed);
        f.Add(x, aSecond);
      });
  }
  checkVertexArrangements(aShapes);
  return 0;
}
