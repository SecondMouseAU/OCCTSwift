#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBndLib.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepBuilderAPI_NurbsConvert.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepLib.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeCone.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepPrimAPI_MakeRevol.hxx>
#include <BRepPrimAPI_MakeSphere.hxx>
#include <BRepPrimAPI_MakeTorus.hxx>
#include <Bnd_Box.hxx>
#include <GProp_GProps.hxx>
#include <GeomAPI_PointsToBSpline.hxx>
#include <Geom_BSplineCurve.hxx>
#include <Geom_Ellipse.hxx>
#include <HLRAlgo_Projector.hxx>
#include <HLRBRep_Algo.hxx>
#include <HLRBRep_HLRToShape.hxx>
#include <NCollection_Array1.hxx>
#include <Standard_Failure.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <cstdio>
#include <cstring>
#include <string>
#include <functional>
#include <vector>

static void one(const std::string& tag, const char* n, const TopoDS_Shape& s)
{
  int    cnt = 0;
  double len = 0;
  Bnd_Box all;
  if (!s.IsNull())
    for (TopExp_Explorer ex(s, TopAbs_EDGE); ex.More(); ex.Next())
    {
      TopoDS_Edge E = TopoDS::Edge(ex.Current());
      BRepLib::BuildCurves3d(E);
      Bnd_Box b;
      BRepBndLib::AddOptimal(E, b, false, false);
      if (b.IsVoid())
        continue;
      GProp_GProps g;
      BRepGProp::LinearProperties(E, g);
      cnt++;
      len += g.Mass();
      all.Add(b);
    }
  if (!cnt)
  {
    printf("%s %-8s n=0\n", tag.c_str(), n);
    return;
  }
  double x0, y0, z0, x1, y1, z1;
  all.Get(x0, y0, z0, x1, y1, z1);
  auto r = [](double v) { return std::abs(v) < 5e-3 ? 0.0 : v; };
  printf("%s %-8s n=%d len=%.3f x[%.3f %.3f] y[%.3f %.3f]\n", tag.c_str(), n, cnt, len, r(x0), r(x1), r(y0), r(y1));
}

static void run(const std::string& tag, const TopoDS_Shape& s, const gp_Dir& d)
{
  try
  {
    Handle(HLRBRep_Algo) a = new HLRBRep_Algo();
    a->Add(s);
    a->Projector(HLRAlgo_Projector(gp_Ax2(gp_Pnt(0, 0, 0), d)));
    a->Update();
    a->Hide();
    HLRBRep_HLRToShape sh(a);
    one(tag, "VSharp", sh.VCompound());
    one(tag, "VSmooth", sh.Rg1LineVCompound());
    one(tag, "VSewn", sh.RgNLineVCompound());
    one(tag, "VOutline", sh.OutLineVCompound());
    one(tag, "HSharp", sh.HCompound());
    one(tag, "HSmooth", sh.Rg1LineHCompound());
    one(tag, "HSewn", sh.RgNLineHCompound());
    one(tag, "HOutline", sh.OutLineHCompound());
  }
  catch (const Standard_Failure& e)
  {
    printf("%s EXC %s\n", tag.c_str(), e.what());
  }
}

static TopoDS_Shape rot(const TopoDS_Shape& s, double deg)
{
  gp_Trsf t;
  t.SetRotation(gp::OZ(), deg * M_PI / 180);
  return BRepBuilderAPI_Transform(s, t).Shape();
}

static TopoDS_Shape revolved(const Handle(Geom_Curve)& c, double a, double b)
{
  TopoDS_Edge e = BRepBuilderAPI_MakeEdge(c, a, b).Edge();
  return BRepPrimAPI_MakeRevol(e, gp::OZ()).Shape();
}

int main(int argc, char** argv)
{
  const std::string mode = argc > 1 ? argv[1] : "seam";
  struct S { const char* name; TopoDS_Shape s; };
  Handle(Geom_Ellipse) el = new Geom_Ellipse(gp_Ax2(gp_Pnt(30, 0, 0), gp_Dir(0, -1, 0), gp_Dir(1, 0, 0)), 10, 6);
  NCollection_Array1<gp_Pnt> pts(1, 5);
  pts(1) = gp_Pnt(10, 0, 0); pts(2) = gp_Pnt(16, 0, 8); pts(3) = gp_Pnt(12, 0, 16);
  pts(4) = gp_Pnt(8, 0, 22); pts(5) = gp_Pnt(14, 0, 30);
  Handle(Geom_Curve) sp = GeomAPI_PointsToBSpline(pts).Curve();
  TopoDS_Shape torus = BRepPrimAPI_MakeTorus(30, 8).Shape();
  TopoDS_Shape box = BRepPrimAPI_MakeBox(gp_Pnt(-10, -15, -5), 20, 30, 10).Shape();
  BRepFilletAPI_MakeFillet f(box);
  for (TopExp_Explorer ex(box, TopAbs_EDGE); ex.More(); ex.Next())
    f.Add(2.0, TopoDS::Edge(ex.Current()));
  std::vector<S> seamed = {
    {"torus", torus},
    {"torusFat", BRepPrimAPI_MakeTorus(12, 10).Shape()},
    {"torus270", BRepPrimAPI_MakeTorus(30, 8, 1.5 * M_PI).Shape()},
    {"torusNurbs", BRepBuilderAPI_NurbsConvert(torus).Shape()},
    {"revEllipse", revolved(el, 0, 2 * M_PI)},
    {"revSpline", revolved(sp, sp->FirstParameter(), sp->LastParameter())},
    {"cylinder", BRepPrimAPI_MakeCylinder(10, 20).Shape()},
    {"sphere", BRepPrimAPI_MakeSphere(10).Shape()},
    {"cone", BRepPrimAPI_MakeCone(12, 5, 20).Shape()},
  };
  if (mode == "seam")
  {
    for (auto& s : seamed)
      for (double deg : {0.0, 0.001, 30.0})
        for (int k = 0; k < 4; k++)
        {
          const gp_Dir dirs[4] = {gp_Dir(0, -1, 0), gp_Dir(0, 1, 0), gp_Dir(1, 0, 0), gp_Dir(-1, 0, 0)};
          const char* dn[4] = {"-Y", "+Y", "+X", "-X"};
          char tag[96];
          // For the X views the seam is first turned to the silhouette.
          snprintf(tag, sizeof tag, "%s turn=%g view=%s", s.name, deg, dn[k]);
          run(tag, rot(s.s, deg + (k >= 2 ? 90 : 0)), dirs[k]);
          fflush(stdout);
        }
  }
  else
  {
    TopoDS_Shape holed = BRepAlgoAPI_Cut(box, BRepPrimAPI_MakeCylinder(gp_Ax2(gp_Pnt(0, 0, -10), gp::DZ()), 5, 20).Shape()).Shape();
    std::vector<S> plain = {{"box", box}, {"filletBox", f.Shape()}, {"holedBox", holed},
                            {"boxTorus", BRepAlgoAPI_Fuse(box, torus).Shape()}};
    plain.insert(plain.end(), seamed.begin(), seamed.end());
    for (auto& s : plain)
    {
      const gp_Dir dirs[6] = {gp_Dir(0, -1, 0), gp_Dir(1, 0, 0), gp_Dir(0, 0, 1),
                              gp_Dir(1, 1, 1), gp_Dir(0, -1, -1), gp_Dir(0.3, -0.8, 0.5)};
      for (int k = 0; k < 6; k++)
      {
        char tag[96];
        snprintf(tag, sizeof tag, "%s dir%d", s.name, k);
        run(tag, s.s, dirs[k]);
        fflush(stdout);
      }
    }
  }
}
