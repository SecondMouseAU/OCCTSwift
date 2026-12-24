// prints sampled 2D points of visible (V) and hidden (H) compounds
#include <BRepAdaptor_Curve.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepBuilderAPI_NurbsConvert.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepLib.hxx>
#include <BRepPrimAPI_MakeCone.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepPrimAPI_MakeRevol.hxx>
#include <BRepPrimAPI_MakeSphere.hxx>
#include <BRepPrimAPI_MakeTorus.hxx>
#include <GCPnts_QuasiUniformAbscissa.hxx>
#include <GeomAPI_PointsToBSpline.hxx>
#include <Geom_BSplineCurve.hxx>
#include <Geom_Ellipse.hxx>
#include <HLRAlgo_Projector.hxx>
#include <HLRBRep_Algo.hxx>
#include <HLRBRep_HLRToShape.hxx>
#include <NCollection_Array1.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <cstdio>
#include <cstdlib>
#include <cstring>

static void pts(char k, const TopoDS_Shape& s)
{
  if (s.IsNull()) return;
  for (TopExp_Explorer ex(s, TopAbs_EDGE); ex.More(); ex.Next())
  {
    TopoDS_Edge E = TopoDS::Edge(ex.Current());
    BRepLib::BuildCurves3d(E);
    BRepAdaptor_Curve c(E);
    GCPnts_QuasiUniformAbscissa q(c, 2000);
    for (int i = 1; i <= q.NbPoints(); i++)
    {
      gp_Pnt p = c.Value(q.Parameter(i));
      printf("%c %.5f %.5f\n", k, p.X(), p.Y());
    }
  }
}

int main(int argc, char** argv)
{
  const char* name = argv[1];
  double      deg  = atof(argv[2]);
  gp_Dir      d(atof(argv[3]), atof(argv[4]), atof(argv[5]));
  TopoDS_Shape s;
  if (!strcmp(name, "torus")) s = BRepPrimAPI_MakeTorus(30, 8).Shape();
  if (!strcmp(name, "torusFat")) s = BRepPrimAPI_MakeTorus(12, 10).Shape();
  if (!strcmp(name, "torusNurbs")) s = BRepBuilderAPI_NurbsConvert(BRepPrimAPI_MakeTorus(30, 8).Shape()).Shape();
  if (!strcmp(name, "cylinder")) s = BRepPrimAPI_MakeCylinder(10, 20).Shape();
  if (!strcmp(name, "sphere")) s = BRepPrimAPI_MakeSphere(10).Shape();
  if (!strcmp(name, "cone")) s = BRepPrimAPI_MakeCone(12, 5, 20).Shape();
  if (!strcmp(name, "revEllipse"))
  {
    Handle(Geom_Ellipse) el = new Geom_Ellipse(gp_Ax2(gp_Pnt(30, 0, 0), gp_Dir(0, -1, 0), gp_Dir(1, 0, 0)), 10, 6);
    s = BRepPrimAPI_MakeRevol(BRepBuilderAPI_MakeEdge(el).Edge(), gp::OZ()).Shape();
  }
  if (!strcmp(name, "revSpline"))
  {
    NCollection_Array1<gp_Pnt> p(1, 5);
    p(1) = gp_Pnt(10, 0, 0); p(2) = gp_Pnt(16, 0, 8); p(3) = gp_Pnt(12, 0, 16);
    p(4) = gp_Pnt(8, 0, 22); p(5) = gp_Pnt(14, 0, 30);
    Handle(Geom_BSplineCurve) c = GeomAPI_PointsToBSpline(p).Curve();
    s = BRepPrimAPI_MakeRevol(BRepBuilderAPI_MakeEdge(c).Edge(), gp::OZ()).Shape();
  }
  gp_Trsf t;
  t.SetRotation(gp::OZ(), deg * M_PI / 180);
  s = BRepBuilderAPI_Transform(s, t).Shape();
  Handle(HLRBRep_Algo) a = new HLRBRep_Algo();
  a->Add(s);
  a->Projector(HLRAlgo_Projector(gp_Ax2(gp_Pnt(0, 0, 0), d)));
  a->Update();
  a->Hide();
  HLRBRep_HLRToShape sh(a);
  pts('V', sh.VCompound()); pts('V', sh.Rg1LineVCompound()); pts('V', sh.RgNLineVCompound()); pts('V', sh.OutLineVCompound());
  pts('H', sh.HCompound()); pts('H', sh.Rg1LineHCompound()); pts('H', sh.RgNLineHCompound()); pts('H', sh.OutLineHCompound());
}
