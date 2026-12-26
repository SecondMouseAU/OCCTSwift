// #3749: what meets at each post corner, and whether ChFi3d calls each edge tangent.
// The corner on the seam has a fourth edge, the seam itself: G1 1, G2 0, recorded continuity CN.
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRepPrimAPI_MakeSphere.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRep_Tool.hxx>
#include <ChFi3d.hxx>
#include <NCollection_IndexedDataMap.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <NCollection_List.hxx>
#include <cmath>
#include <cstdio>
typedef NCollection_IndexedDataMap<TopoDS_Shape, NCollection_List<TopoDS_Shape>, TopTools_ShapeMapHasher> M;
int main()
{
  double h = 5.0, R = 20; int n = 4;
  for (int turned = 0; turned < 2; ++turned)
  {
    double turn = turned ? M_PI / n : 0;
    BRepBuilderAPI_MakePolygon poly;
    for (int i = 0; i < n; ++i)
    {
      double a = (2 * i + 1) * M_PI / n + turn, rc = h / cos(M_PI / n);
      poly.Add(gp_Pnt(rc * cos(a), rc * sin(a), 0));
    }
    poly.Close();
    TopoDS_Shape post = BRepPrimAPI_MakePrism(BRepBuilderAPI_MakeFace(poly.Wire(), true).Face(), gp_Vec(0, 0, 35)).Shape();
    TopoDS_Shape u = BRepAlgoAPI_Fuse(BRepPrimAPI_MakeSphere(R).Shape(), post).Shape();
    M ve, ef;
    TopExp::MapShapesAndAncestors(u, TopAbs_VERTEX, TopAbs_EDGE, ve);
    TopExp::MapShapesAndAncestors(u, TopAbs_EDGE, TopAbs_FACE, ef);
    printf("== turned %d\n", turned);
    for (int iv = 1; iv <= ve.Extent(); ++iv)
    {
      gp_Pnt p = BRep_Tool::Pnt(TopoDS::Vertex(ve.FindKey(iv)));
      if (std::abs(p.Distance(gp::Origin()) - R) > 1e-6 || p.Z() < 1) continue;
      printf("vertex (%.3f %.3f %.3f) entries %d\n", p.X(), p.Y(), p.Z(), ve(iv).Extent());
      for (auto& es : ve(iv))
      {
        TopoDS_Edge e = TopoDS::Edge(es);
        auto& fs = ef.FindFromKey(e);
        TopoDS_Face F1 = TopoDS::Face(fs.First()), F2 = TopoDS::Face(fs.Last());
        double f, l; BRep_Tool::Range(e, f, l);
        bool g1 = ChFi3d::IsTangentFaces(e, F1, F2, GeomAbs_G1), g2 = ChFi3d::IsTangentFaces(e, F1, F2, GeomAbs_G2);
        printf("  edge %p degen %d nfaces %d same %d closed %d type %d/%d range [%g %g] G1 %d G2 %d cont %d\n", (void*)e.TShape().get(),
               BRep_Tool::Degenerated(e), fs.Extent(), F1.IsSame(F2), BRep_Tool::IsClosed(e, F1),
               BRepAdaptor_Surface(F1).GetType(), BRepAdaptor_Surface(F2).GetType(), f, l, g1, g2,
               (int)BRep_Tool::Continuity(e, F1, F2));
      }
    }
  }
}
