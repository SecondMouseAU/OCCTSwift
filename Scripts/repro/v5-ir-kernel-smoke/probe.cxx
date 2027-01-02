// Smoke probe of the v5 macOS slice: three of the patch-set decisions, measured.
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRep_Tool.hxx>
#include <CPnts_AbscissaPoint.hxx>
#include <GProp_SelGProps.hxx>
#include <GeomAdaptor_Curve.hxx>
#include <Geom_Curve.hxx>
#include <Geom_Ellipse.hxx>
#include <Standard_Version.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <gp_Cylinder.hxx>
#include <gp_Elips.hxx>
#include <cmath>
#include <cstdio>

static bool filletTwoTopEdges(double r, bool& valid)
{
  TopoDS_Shape box = BRepPrimAPI_MakeBox(4.0, 10.0, 6.0).Shape();
  BRepFilletAPI_MakeFillet mk(box);
  int n = 0;
  for (TopExp_Explorer ex(box, TopAbs_EDGE); ex.More(); ex.Next())
  {
    const TopoDS_Edge& e = TopoDS::Edge(ex.Current());
    double f, l;
    occ::handle<Geom_Curve> c = BRep_Tool::Curve(e, f, l);
    gp_Pnt a = c->Value(f), b = c->Value(l);
    // the two top edges along Y: z = 6 at both ends, x constant, y from 0 to 10
    if (std::abs(a.Z() - 6) < 1e-9 && std::abs(b.Z() - 6) < 1e-9 && std::abs(a.X() - b.X()) < 1e-9
        && std::abs(a.Y() - b.Y()) > 9)
    {
      mk.Add(r, e);
      ++n;
    }
  }
  try { mk.Build(); } catch (const Standard_Failure&) { valid = false; std::printf(" (threw)"); return false; }
  valid = mk.IsDone() && BRepCheck_Analyzer(mk.Shape()).IsValid();
  std::printf(" (contours %d)", mk.NbContours());
  return mk.IsDone();
}

int main()
{
  std::printf("OCC_VERSION_COMPLETE %s\n", OCC_VERSION_COMPLETE);
  GeomAdaptor_Curve ell(new Geom_Ellipse(gp_Elips(gp::XOY(), 10.0, 1.0)));
  const double whole = CPnts_AbscissaPoint::Length(ell, 0.0, 2 * M_PI);
  double parts = 0;
  for (int i = 0; i < 64; ++i)
    parts += CPnts_AbscissaPoint::Length(ell, 2 * M_PI * i / 64, 2 * M_PI * (i + 1) / 64, 1e-12);
  std::printf("0021 ellipse(10,1) length: one call %.9f, 64 pieces %.9f, relative %.2e\n", whole, parts,
              (whole - parts) / parts);
  GProp_SelGProps cyl(gp_Cylinder(gp::XOY(), 5.0), 0.0, 2 * M_PI, 0.0, 10.0, gp_Pnt(0, 0, 0));
  std::printf("0057 cylinder R=5 H=10: area %.6f (expect %.6f), Izz %.4f (expect %.4f)\n", cyl.Mass(),
              2 * M_PI * 5 * 10, cyl.MatrixOfInertia()(3, 3), 2 * M_PI * 125 * 10);
  for (double r : {1.0, 2.0, 2.0 + 1e-9, 3.0})
  {
    bool valid = false;
    std::printf("0112 r = %.10g:", r);
    const bool done = filletTwoTopEdges(r, valid);
    std::printf(" IsDone %d, done and BRepCheck-valid %d\n", done, valid);
  }
  return 0;
}
