// OCCTSwift#3588: what a reused BRepFilletAPI_MakeFillet / MakeChamfer does, one forked child per
// case so that a crash is a line of output and not the end of the probe. Build line in README.md.

#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeChamfer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <GProp_GProps.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <TopoDS.hxx>

#include <csignal>
#include <cstdio>
#include <functional>
#include <sys/wait.h>
#include <unistd.h>

static TopoDS_Shape               aBox;
static TopTools_IndexedMapOfShape anEdges, aFaces;

static TopoDS_Edge E(int i)
{
  return TopoDS::Edge(anEdges(i + 1));
}

static int faces(const TopoDS_Shape& s)
{
  int n = 0;
  for (TopExp_Explorer e(s, TopAbs_FACE); e.More(); e.Next())
    ++n;
  return n;
}

static double volume(const TopoDS_Shape& s)
{
  GProp_GProps p;
  BRepGProp::VolumeProperties(s, p);
  return p.Mass();
}

template <class Maker>
static void report(const char* label, Maker& m)
{
  try
  {
    m.Build();
    if (!m.IsDone())
    {
      printf("    %-44s not done\n", label);
      return;
    }
    const TopoDS_Shape& s = m.Shape();
    printf("    %-44s faces %2d volume %.4f valid %d\n",
           label,
           faces(s),
           volume(s),
           (int)BRepCheck_Analyzer(s).IsValid());
  }
  catch (const Standard_Failure& f)
  {
    printf("    %-44s threw %s\n", label, f.what());
  }
}

static void child(const char* name, const std::function<void()>& body)
{
  printf("%s\n", name);
  fflush(stdout);
  pid_t pid = fork();
  if (pid == 0)
  {
    alarm(60);
    try
    {
      body();
    }
    catch (const Standard_Failure& f)
    {
      printf("    threw %s\n", f.what());
    }
    fflush(stdout);
    _exit(0);
  }
  int status = 0;
  waitpid(pid, &status, 0);
  if (WIFSIGNALED(status))
    printf("    CHILD ENDED BY SIGNAL %d\n", WTERMSIG(status));
}

static BRepFilletAPI_MakeFillet cornerFillet()
{
  // edges 0, 4 and 8 of the box: the three checked below to meet at one vertex
  BRepFilletAPI_MakeFillet f(aBox);
  int                      added = 0;
  TopTools_IndexedMapOfShape verts;
  TopExp::MapShapes(aBox, TopAbs_VERTEX, verts);
  const TopoDS_Shape corner = verts(1);
  for (int i = 0; i < anEdges.Extent() && added < 3; ++i)
  {
    TopoDS_Vertex a, b;
    TopExp::Vertices(E(i), a, b);
    if (a.IsSame(corner) || b.IsSame(corner))
    {
      f.Add(2.0, E(i));
      ++added;
    }
  }
  return f;
}

static int foreignEdge(const BRepFilletAPI_MakeFillet& f)
{
  for (int i = 0; i < anEdges.Extent(); ++i)
    if (f.Contour(E(i)) == 0)
      return i;
  return -1;
}

int main()
{
  aBox = BRepPrimAPI_MakeBox(20., 20., 20.).Shape();
  TopExp::MapShapes(aBox, TopAbs_EDGE, anEdges);
  TopExp::MapShapes(aBox, TopAbs_FACE, aFaces);

  for (int n : {1, 2, 3, 8, 9, 12})
  {
    char name[128];
    snprintf(name, sizeof name, "fillet %d edges: build, build (no reset)", n);
    child(name, [n] {
      BRepFilletAPI_MakeFillet f(aBox);
      for (int i = 0; i < n; ++i)
        f.Add(2.0, E(i));
      report("first", f);
      report("second", f);
    });
    snprintf(name, sizeof name, "fillet %d edges: build, reset, build", n);
    child(name, [n] {
      BRepFilletAPI_MakeFillet f(aBox);
      for (int i = 0; i < n; ++i)
        f.Add(2.0, E(i));
      report("first", f);
      f.Reset();
      report("after reset", f);
    });
  }

  child("radius changed after a build and a reset", [] {
    BRepFilletAPI_MakeFillet f(aBox);
    f.Add(2.0, E(0));
    report("r 2", f);
    f.Reset();
    f.SetRadius(3.0, 1, E(0));
    printf("    IsConstant %d\n", (int)f.IsConstant(1));
    report("r 3", f);
    BRepFilletAPI_MakeFillet g(aBox);
    g.Add(3.0, E(0));
    report("new maker r 3", g);
  });

  child("declined r 30, reset, r 3, build, build", [] {
    BRepFilletAPI_MakeFillet f(aBox);
    f.Add(30.0, E(0));
    report("r 30", f);
    f.Reset();
    f.SetRadius(3.0, 1, E(0));
    report("r 3", f);
    report("r 3 again", f);
  });

  child("three edges at a corner, built: NbContours, then add a fourth", [] {
    BRepFilletAPI_MakeFillet f = cornerFillet();
    report("build", f);
    const int extra = foreignEdge(f);
    printf("    NbContours %d\n", f.NbContours());
    f.Add(2.0, E(extra));
    printf("    after Add: NbContours %d, Contour(new edge) %d\n", f.NbContours(), f.Contour(E(extra)));
  });

  child("three edges at a corner, built: Remove an edge in no contour", [] {
    BRepFilletAPI_MakeFillet f = cornerFillet();
    report("build", f);
    f.Remove(E(foreignEdge(f)));
    printf("    returned, NbContours %d\n", f.NbContours());
  });

  child("three edges at a corner, built: Simulate(contour 4)", [] {
    BRepFilletAPI_MakeFillet f = cornerFillet();
    report("build", f);
    printf("    NbComputedSurfaces(4) %d\n", f.NbComputedSurfaces(4));
    f.Simulate(4);
    printf("    returned\n");
  });

  child("build, then Simulate(1): history and surface counts", [] {
    BRepFilletAPI_MakeFillet f(aBox);
    f.Add(2.0, E(0));
    report("build", f);
    auto history = [&f](const char* label) {
      int m = 0, g = f.Generated(E(0)).Extent(), d = 0;
      for (int i = 1; i <= aFaces.Extent(); ++i)
        m += f.Modified(aFaces(i)).Extent();
      for (int i = 1; i <= anEdges.Extent(); ++i)
        d += f.IsDeleted(anEdges(i)) ? 1 : 0;
      printf("    %-10s generated %d modified %d deleted edges %d surfaces %d computed %d nbsurf %d\n",
             label,
             g,
             m,
             d,
             f.NbSurfaces(),
             f.NbComputedSurfaces(1),
             f.NbSurf(1));
    };
    history("built");
    f.Simulate(1);
    history("simulated");
  });

  child("build, then SetRadius at a vertex (no reset)", [] {
    BRepFilletAPI_MakeFillet f(aBox);
    f.Add(2.0, E(0));
    report("build", f);
    f.SetRadius(3.0, 1, f.FirstVertex(1));
    printf("    returned\n");
  });

  child("build, then SetRadius on the edge (no reset): contour queries", [] {
    BRepFilletAPI_MakeFillet f(aBox);
    f.Add(2.0, E(0));
    report("build", f);
    f.SetRadius(3.0, 1, E(0));
    printf("    IsConstant %d\n", (int)f.IsConstant(1));
    printf("    Radius %g\n", f.Radius(1));
  });

  child("ResetContour(1), Reset()", [] {
    BRepFilletAPI_MakeFillet f(aBox);
    f.Add(2.0, E(0));
    f.ResetContour(1);
    f.Reset();
    printf("    returned\n");
  });

  child("chamfer 12 edges: build, build", [] {
    BRepFilletAPI_MakeChamfer c(aBox);
    for (int i = 0; i < 12; ++i)
      c.Add(2.0, E(i));
    report("first", c);
    report("second", c);
  });

  child("chamfer 1 edge: build, build", [] {
    BRepFilletAPI_MakeChamfer c(aBox);
    c.Add(2.0, E(0));
    report("first", c);
    report("second", c);
  });
  return 0;
}
