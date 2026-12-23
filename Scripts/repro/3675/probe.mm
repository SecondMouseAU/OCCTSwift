// #3675: what BOPAlgo_ArgumentAnalyzer itself records for closed ring lofts and a folded loft.
// Modes are the ones OCCTShapeSelfIntersectsBounded sets, with StopOnFirstFaulty off so the
// whole list is visible.
//
// Compile (from the repo root, after `swift build` has resolved the pinned kernel asset):
//   X=$(echo .build/artifacts/*/OCCT/OCCT.xcframework/macos-arm64)
//   clang++ -std=c++17 -ObjC++ -w -I"$X/Headers" -L"$X" -lOCCT-macos \
//     -framework Foundation -framework AppKit -lz -lc++ Scripts/repro/3675/probe.mm -o /tmp/probe3675
#include <BOPAlgo_ArgumentAnalyzer.hxx>
#include <BOPAlgo_CheckResult.hxx>
#include <BOPAlgo_CheckerSI.hxx>
#include <BOPDS_DS.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepGProp.hxx>
#include <BRepOffsetAPI_ThruSections.hxx>
#include <BRep_Tool.hxx>
#include <Geom_BSplineSurface.hxx>
#include <Geom_Surface.hxx>
#include <GProp_GProps.hxx>
#include <TopExp.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Wire.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <gp_Circ.hxx>
#include <cstdio>
#include <vector>
#include <cmath>

static TopoDS_Wire circle(gp_Pnt o, gp_Dir n, double r)
{
  return BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(gp_Circ(gp_Ax2(o, n), r)));
}

static TopoDS_Shape loft(const std::vector<TopoDS_Wire>& w)
{
  BRepOffsetAPI_ThruSections maker(true);
  maker.CheckCompatibility(true);
  for (const auto& x : w)
    maker.AddWire(x);
  maker.Build();
  return maker.Shape();
}

static const char* kStatus[] = {"CheckUnknown",      "BadType",         "SelfIntersect",
                                "TooSmallEdge",      "NonRecoverableFace",
                                "IncompatVertex",    "IncompatEdge",    "IncompatFace",
                                "OperationAborted",  "GeomAbs_C0",      "InvalidCurveOnSurface",
                                "NotValid"};

static void report(const char* name, const TopoDS_Shape& s)
{
  TopTools_IndexedMapOfShape maps[9];
  for (TopAbs_ShapeEnum t : {TopAbs_FACE, TopAbs_EDGE, TopAbs_VERTEX})
    TopExp::MapShapes(s, t, maps[t]);
  GProp_GProps g;
  BRepGProp::VolumeProperties(s, g);
  printf("== %s: valid=%d volume=%.3f faces=%d edges=%d vertices=%d\n", name,
         BRepCheck_Analyzer(s).IsValid(), g.Mass(), maps[TopAbs_FACE].Extent(),
         maps[TopAbs_EDGE].Extent(), maps[TopAbs_VERTEX].Extent());
  for (int i = 1; i <= maps[TopAbs_FACE].Extent(); ++i)
  {
    const TopoDS_Face&  f = TopoDS::Face(maps[TopAbs_FACE](i));
    BRepAdaptor_Surface a(f, false);
    Handle(Geom_BSplineSurface) b = Handle(Geom_BSplineSurface)::DownCast(BRep_Tool::Surface(f));
    printf("   face %d: type=%d uclosed=%d vclosed=%d uperiodic=%d vperiodic=%d\n", i, a.GetType(),
           a.IsUClosed(), a.IsVClosed(), a.IsUPeriodic(), a.IsVPeriodic());
  }
  BOPAlgo_ArgumentAnalyzer aa;
  aa.SetShape1(s);
  aa.ArgumentTypeMode()  = true;
  aa.SelfInterMode()     = true;
  aa.StopOnFirstFaulty() = false;
  aa.SetRunParallel(false);
  aa.Perform();
  int n = 0;
  for (NCollection_List<BOPAlgo_CheckResult>::Iterator it(aa.GetCheckResult()); it.More();
       it.Next(), ++n)
  {
    printf("   result %d: %s:", n, kStatus[it.Value().GetCheckStatus()]);
    for (NCollection_List<TopoDS_Shape>::Iterator f(it.Value().GetFaultyShapes1()); f.More();
         f.Next())
    {
      const TopAbs_ShapeEnum t = f.Value().ShapeType();
      printf(" %s%d",
             t == TopAbs_FACE ? "F" : t == TopAbs_EDGE ? "E" : t == TopAbs_VERTEX ? "V" : "?",
             maps[t].FindIndex(f.Value()));
    }
    printf("\n");
  }
  printf("   -> %d result(s)\n", n);
}

int main()
{
  const gp_Dir z(0, 0, 1);
  TopoDS_Wire  a = circle(gp_Pnt(0, 0, 0), z, 4);
  std::vector<TopoDS_Wire> open = {a, circle(gp_Pnt(0, 0, 5), z, 2), circle(gp_Pnt(0, 0, 10), z, 3)};
  report("open", loft(open));
  std::vector<TopoDS_Wire> ring = open;
  ring.push_back(a);
  report("ring", loft(ring));
  for (int count : {3, 4, 8})
  {
    std::vector<TopoDS_Wire> w;
    for (int i = 0; i < count; ++i)
    {
      const double t = 2 * M_PI * i / count;
      w.push_back(circle(gp_Pnt(10 * cos(t), 10 * sin(t), 0), gp_Dir(-sin(t), cos(t), 0), 2));
    }
    w.push_back(w[0]);
    char name[32];
    snprintf(name, sizeof name, "torus %d", count);
    report(name, loft(w));
  }
  report("fold", loft({circle(gp_Pnt(0, 0, 0), z, 2), circle(gp_Pnt(0, 0, 10), z, 2),
                       circle(gp_Pnt(0, 0, 5), z, 2)}));
}
