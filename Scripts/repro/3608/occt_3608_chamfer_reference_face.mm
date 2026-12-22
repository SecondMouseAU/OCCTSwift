// OCCTSwift#3608: which face a chamfer measures its first distance on, for every OCCT call that
// takes a reference face. Build line in README.md.

#include <BRepBndLib.hxx>
#include <BRepBuilderAPI_Copy.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepExtrema_DistShapeShape.hxx>
#include <BRepFilletAPI_MakeChamfer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRep_Tool.hxx>
#include <ChFi3d_ChBuilder.hxx>
#include <GProp_GProps.hxx>
#include <Geom_Plane.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_IndexedDataMapOfShapeListOfShape.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <TopoDS.hxx>

#include <cmath>
#include <cstdio>
#include <functional>
#include <string>
#include <vector>

// The private and protected members the probe reads, named through explicit instantiation.
struct InnerTag
{
  typedef ChFi3d_ChBuilder BRepFilletAPI_MakeChamfer::* Type;
  friend Type innerOf(InnerTag);
};
struct FirstFaceTag
{
  typedef NCollection_DataMap<TopoDS_Shape, TopoDS_Shape, TopTools_ShapeMapHasher> ChFi3d_Builder::*
    Type;
  friend Type firstFaceOf(FirstFaceTag);
};
template <class Tag, typename Tag::Type M>
struct Open
{
  friend typename Tag::Type innerOf(Tag) { return M; }
};
template <class Tag, typename Tag::Type M>
struct OpenFace
{
  friend typename Tag::Type firstFaceOf(Tag) { return M; }
};
template struct Open<InnerTag, &BRepFilletAPI_MakeChamfer::myBuilder>;
template struct OpenFace<FirstFaceTag, &ChFi3d_Builder::myEdgeFirstFace>;

static TopoDS_Shape                              theShape;
static TopTools_IndexedMapOfShape                theEdges, theFaces;
static TopTools_IndexedDataMapOfShapeListOfShape theEF;

static void setShape(const TopoDS_Shape& s)
{
  theShape = s;
  theEdges.Clear();
  theFaces.Clear();
  theEF.Clear();
  TopExp::MapShapes(s, TopAbs_EDGE, theEdges);
  TopExp::MapShapes(s, TopAbs_FACE, theFaces);
  TopExp::MapShapesAndAncestors(s, TopAbs_EDGE, TopAbs_FACE, theEF);
}

static double volume(const TopoDS_Shape& s)
{
  GProp_GProps p;
  BRepGProp::VolumeProperties(s, p);
  return p.Mass();
}

// The name of the plane a face lies on, "x=0" and so on, or "curved".
static std::string planeName(const TopoDS_Face& f)
{
  Handle(Geom_Plane) pl = Handle(Geom_Plane)::DownCast(BRep_Tool::Surface(f));
  if (pl.IsNull())
    return "curved";
  double A, B, C, D;
  pl->Pln().Coefficients(A, B, C, D);
  const char* axis = std::abs(A) > 0.9 ? "x" : std::abs(B) > 0.9 ? "y" : "z";
  const double v   = std::abs(A) > 0.9 ? -D / A : std::abs(B) > 0.9 ? -D / B : -D / C;
  char         buf[32];
  snprintf(buf, sizeof buf, "%s=%g", axis, std::round(v * 1000) / 1000 + 0.0);
  return buf;
}

// The distance from `edge` to the face of `result` on the plane `name`.
static double distanceTo(const TopoDS_Shape& result, const TopoDS_Edge& edge,
                         const std::string& name)
{
  double best = -1;
  for (TopExp_Explorer x(result, TopAbs_FACE); x.More(); x.Next())
  {
    const TopoDS_Face f = TopoDS::Face(x.Current());
    if (planeName(f) != name)
      continue;
    BRepExtrema_DistShapeShape d(edge, f);
    if (d.IsDone() && (best < 0 || d.Value() < best))
      best = d.Value();
  }
  return best;
}

static TopoDS_Edge findEdge(const gp_Pnt& mid)
{
  for (int i = 1; i <= theEdges.Extent(); ++i)
  {
    const TopoDS_Edge e = TopoDS::Edge(theEdges(i));
    GProp_GProps      p;
    BRepGProp::LinearProperties(e, p);
    if (p.CentreOfMass().Distance(mid) < 1e-6)
      return e;
  }
  printf("NO EDGE at %g %g %g\n", mid.X(), mid.Y(), mid.Z());
  return TopoDS_Edge();
}

static TopoDS_Face findFace(const std::string& name)
{
  for (int i = 1; i <= theFaces.Extent(); ++i)
    if (planeName(TopoDS::Face(theFaces(i))) == name)
      return TopoDS::Face(theFaces(i));
  printf("NO FACE %s\n", name.c_str());
  return TopoDS_Face();
}

// Which faces OCCT holds as "first" for contour 1: those d1 (or the distance) is measured on.
static std::string firstSide(BRepFilletAPI_MakeChamfer& m)
{
  if (m.NbContours() < 1)
    return "-";
  const ChFi3d_ChBuilder& in  = m.*innerOf(InnerTag());
  const auto&             map = in.*firstFaceOf(FirstFaceTag());
  std::string             s;
  for (int j = 1; j <= m.NbEdges(1); ++j)
  {
    const TopoDS_Edge e = m.Edge(1, j);
    if (!map.IsBound(e))
      s += "?,";
    else
      s += planeName(TopoDS::Face(map(e))) + ",";
  }
  return s;
}

// Build, then say where the two distances landed, judged from `edge` against its two faces.
static void report(const char* label, BRepFilletAPI_MakeChamfer& m, const TopoDS_Edge& edge,
                   const std::string& faceA, const std::string& faceB)
{
  try
  {
    const std::string side = firstSide(m);
    m.Build();
    if (!m.IsDone())
    {
      printf("  %-40s not done\n", label);
      return;
    }
    const TopoDS_Shape& s = m.Shape();
    printf("  %-40s d(%s)=%.4f d(%s)=%.4f volume %.4f valid %d first [%s]\n",
           label,
           faceA.c_str(),
           distanceTo(s, edge, faceA),
           faceB.c_str(),
           distanceTo(s, edge, faceB),
           volume(s),
           (int)BRepCheck_Analyzer(s).IsValid(),
           side.c_str());
  }
  catch (const Standard_Failure& e)
  {
    printf("  %-40s threw %s\n", label, e.what());
  }
}

static void run(const char* label, const std::function<void(BRepFilletAPI_MakeChamfer&)>& calls,
                const TopoDS_Edge& edge, const std::string& faceA, const std::string& faceB)
{
  BRepFilletAPI_MakeChamfer m(theShape);
  try
  {
    calls(m);
  }
  catch (const Standard_Failure& e)
  {
    printf("  %-40s call threw: %s\n", label, e.what());
    return;
  }
  report(label, m, edge, faceA, faceB);
}

int main()
{
  const double angle = 30.0 * M_PI / 180.0;

  // ---- 10 mm box, one edge ----
  setShape(BRepPrimAPI_MakeBox(10.0, 10.0, 10.0).Shape());
  const TopoDS_Edge e0 = TopoDS::Edge(theEdges(1)); // Shape.edges()[0]
  const TopoDS_Face a  = TopoDS::Face(theEF.FindFromKey(e0).First());
  const TopoDS_Face b  = TopoDS::Face(theEF.FindFromKey(e0).Last());
  const std::string an = planeName(a), bn = planeName(b);
  printf("box: edge 0 lies between faces()[%d] (%s, first in the edge-face map) and faces()[%d] (%s)\n",
         theFaces.FindIndex(a) - 1, an.c_str(), theFaces.FindIndex(b) - 1, bn.c_str());

  for (int fi = 0; fi < theFaces.Extent(); ++fi)
  {
    const TopoDS_Face f = TopoDS::Face(theFaces(fi + 1));
    const bool        on = f.IsSame(a) || f.IsSame(b);
    printf(" faces()[%d] %s%s\n", fi, planeName(f).c_str(), on ? " (on the edge)" : " (NOT on the edge)");
    run("Add(1,2,e,f)", [&](auto& m) { m.Add(1, 2, e0, f); }, e0, an, bn);
    run("AddDA(1,30,e,f)", [&](auto& m) { m.AddDA(1, angle, e0, f); }, e0, an, bn);
    run("Add(.5,e); SetDists(1,2,1,f)", [&](auto& m) { m.Add(0.5, e0); m.SetDists(1, 2, 1, f); }, e0, an, bn);
    run("Add(.5,e); SetDistAngle(1,30,1,f)", [&](auto& m) { m.Add(0.5, e0); m.SetDistAngle(1, angle, 1, f); }, e0, an, bn);
    run("Add(.5,e); SetDist(1.5,1,f)", [&](auto& m) { m.Add(0.5, e0); m.SetDist(1.5, 1, f); }, e0, an, bn);
  }

  printf("box: setters after an Add that named the SECOND face of the edge (%s)\n", bn.c_str());
  run("Add(1,2,e,B); SetDists(1,2,1,B)", [&](auto& m) { m.Add(1, 2, e0, b); m.SetDists(1, 2, 1, b); }, e0, an, bn);
  run("Add(1,2,e,B); SetDists(1,2,1,A)", [&](auto& m) { m.Add(1, 2, e0, b); m.SetDists(1, 2, 1, a); }, e0, an, bn);
  run("AddDA(1,30,e,B); SetDistAngle(1,30,1,B)", [&](auto& m) { m.AddDA(1, angle, e0, b); m.SetDistAngle(1, angle, 1, b); }, e0, an, bn);
  run("AddDA(1,30,e,B); SetDistAngle(1,30,1,A)", [&](auto& m) { m.AddDA(1, angle, e0, b); m.SetDistAngle(1, angle, 1, a); }, e0, an, bn);
  run("AddDA(1,30,e,B); SetDists(1,2,1,B)", [&](auto& m) { m.AddDA(1, angle, e0, b); m.SetDists(1, 2, 1, b); }, e0, an, bn);

  // ---- tangent chain: the top rim of a box whose upright edges are rounded at 2 ----
  TopoDS_Shape box = BRepPrimAPI_MakeBox(10.0, 10.0, 10.0).Shape();
  BRepFilletAPI_MakeFillet round(box);
  for (TopExp_Explorer x(box, TopAbs_EDGE); x.More(); x.Next())
  {
    const TopoDS_Edge e = TopoDS::Edge(x.Current());
    GProp_GProps      p;
    BRepGProp::LinearProperties(e, p);
    const gp_Pnt c = p.CentreOfMass();
    if (std::abs(c.Z() - 5) < 1e-6 && round.Contour(e) == 0)
      round.Add(2.0, e);
  }
  setShape(round.Shape());
  printf("rounded box: volume %.4f, %d faces\n", volume(theShape), theFaces.Extent());

  const TopoDS_Face top = findFace("z=10"), front = findFace("y=0"), left = findFace("x=0"),
                    back = findFace("y=10"), bottom = findFace("z=0");
  struct Rim
  {
    const char* name;
    TopoDS_Edge edge;
    std::string side;
  };
  const std::vector<Rim> rim = {{"front", findEdge(gp_Pnt(5, 0, 10)), "y=0"},
                                {"left", findEdge(gp_Pnt(0, 5, 10)), "x=0"},
                                {"back", findEdge(gp_Pnt(5, 10, 10)), "y=10"},
                                {"right", findEdge(gp_Pnt(10, 5, 10)), "x=10"}};
  const std::vector<std::pair<const char*, TopoDS_Face>> named = {
    {"top", top}, {"front", front}, {"left", left}, {"back", back}, {"bottom", bottom}};

  for (const Rim& r : rim)
  {
    printf(" rim edge %s, its faces: %s, %s\n", r.name,
           planeName(TopoDS::Face(theEF.FindFromKey(r.edge).First())).c_str(),
           planeName(TopoDS::Face(theEF.FindFromKey(r.edge).Last())).c_str());
    for (const auto& nf : named)
    {
      const TopoDS_Face f = nf.second;
      std::string       l1 = std::string("Add(.5,1,e,") + nf.first + ")";
      run(l1.c_str(), [&](auto& m) { m.Add(0.5, 1, r.edge, f); }, r.edge, "z=10", r.side);
      std::string l2 = std::string("AddDA(.5,30,e,") + nf.first + ")";
      run(l2.c_str(), [&](auto& m) { m.AddDA(0.5, angle, r.edge, f); }, r.edge, "z=10", r.side);
      std::string l3 = std::string("Add(.5,e); SetDists(.5,1,1,") + nf.first + ")";
      run(l3.c_str(), [&](auto& m) { m.Add(0.5, r.edge); m.SetDists(0.5, 1, 1, f); }, r.edge, "z=10", r.side);
      std::string l4 = std::string("Add(.5,e); SetDistAngle(.5,30,1,") + nf.first + ")";
      run(l4.c_str(), [&](auto& m) { m.Add(0.5, r.edge); m.SetDistAngle(0.5, angle, 1, f); }, r.edge, "z=10", r.side);
    }
  }
  // ---- an open chain: one upright edge rounded, so the rim chain has two ends ----
  TopoDS_Shape             box1 = BRepPrimAPI_MakeBox(10.0, 10.0, 10.0).Shape();
  BRepFilletAPI_MakeFillet one(box1);
  for (TopExp_Explorer x(box1, TopAbs_EDGE); x.More(); x.Next())
  {
    const TopoDS_Edge e = TopoDS::Edge(x.Current());
    GProp_GProps      p;
    BRepGProp::LinearProperties(e, p);
    if (p.CentreOfMass().Distance(gp_Pnt(0, 0, 5)) < 1e-6 && one.Contour(e) == 0)
      one.Add(2.0, e);
  }
  setShape(one.Shape());
  printf("one upright edge rounded: the rim chain is open\n");
  const TopoDS_Face top1 = findFace("z=10"), front1 = findFace("y=0");
  const TopoDS_Edge chain[2] = {findEdge(gp_Pnt(6, 0, 10)), findEdge(gp_Pnt(0, 6, 10))};
  const char*       chainName[2] = {"front", "left"};
  const char*       chainSide[2] = {"y=0", "x=0"};
  for (int k = 0; k < 2; ++k)
  {
    const TopoDS_Edge e = chain[k];
    printf(" edge %s, first face in the edge-face map: %s\n", chainName[k],
           planeName(TopoDS::Face(theEF.FindFromKey(e).First())).c_str());
    run("Add(.5,e); SetDists(.5,1,1,top)",
        [&](auto& m) { m.Add(0.5, e); m.SetDists(0.5, 1, 1, top1); }, e, "z=10", chainSide[k]);
    run("Add(.5,e); SetDists(.5,1,1,front)",
        [&](auto& m) { m.Add(0.5, e); m.SetDists(0.5, 1, 1, front1); }, e, "z=10", chainSide[k]);
  }
  return 0;
}
