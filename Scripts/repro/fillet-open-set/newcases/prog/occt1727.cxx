// OCCT#1727: BRepFilletAPI_MakeFillet::Build discards the Law_Function installed by SetLaw after Simulate.
// Compile (macOS, against the IR snapshot; adjust IR to the snapshot directory):
//   IR=<scratchpad>/fillets/matrix/snap/ir; clang++ -std=c++17 -I$IR/inc occt1727.cxx -o occt1727 -L$IR/lib -lTKFillet -lTKBool -lTKBO -lTKPrim -lTKShHealing -lTKGeomAlgo -lTKTopAlgo -lTKBRep -lTKG3d -lTKG2d -lTKGeomBase -lTKMath -lTKernel -Wl,-rpath,$IR/lib
// Run: occt1727 [sim|r1r2|direct|nosim]
//   sim    (default) the reporter's sequence: Add(samples) ; Simulate(1) ; GetBounds ; SetLaw(Trim(law)) ; Build
//   r1r2   control: Add(0.8, 1.6, edge), the plain linear-radius API, no Simulate, no SetLaw
//   direct control: Add(law, edge) with the 0.8 -> 1.6 law, no Simulate, no SetLaw
//   nosim  control: Add(samples) ; GetBounds ; SetLaw ; Build, with no Simulate
// Re-expression of the program in the issue: same 20 x 16 x 12 body, same edge, same sample law (t, 1+t),
// same target law Law_Linear::Set(0, 0.8, 12, 1.6), same nine cross-section stations. Only the container types
// (occ::handle, NCollection_*) follow the IR headers, and the circle fit is the issue's three-point fit.
// Prints one RESULT line; the per-station radii follow as DETAIL lines.
#include <BRepAdaptor_Curve.hxx>
#include <BRepAlgoAPI_Section.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakeVertex.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <GProp_GProps.hxx>
#include <Law_Linear.hxx>
#include <NCollection_Array1.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Vertex.hxx>
#include <gp_Pln.hxx>
#include <gp_Pnt2d.hxx>
#include <gp_Vec.hxx>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <vector>

int main(int argc, char** argv)
{
  const char* mode = argc > 1 ? argv[1] : "sim";
  try
  {
    TopoDS_Vertex v[4];
    const gp_Pnt  p[4] = {gp_Pnt(0, 0, 0), gp_Pnt(20, 0, 0), gp_Pnt(20, 16, 0), gp_Pnt(0, 16, 0)};
    for (int i = 0; i < 4; ++i)
      v[i] = BRepBuilderAPI_MakeVertex(p[i]);
    BRepBuilderAPI_MakeWire wire;
    for (int i = 0; i < 3; ++i)
      wire.Add(BRepBuilderAPI_MakeEdge(v[i], v[i + 1]));
    const TopoDS_Edge side = BRepBuilderAPI_MakeEdge(v[0], v[3]);
    wire.Add(TopoDS::Edge(side.Reversed()));
    BRepBuilderAPI_MakeFace   profile(wire.Wire());
    BRepPrimAPI_MakePrism     prism(profile.Face(), gp_Vec(0, 0, 12), false, true);
    TopoDS_Edge               edge;
    for (const auto& s : prism.Generated(v[0]))
      if (s.ShapeType() == TopAbs_EDGE)
        edge = TopoDS::Edge(s);
    if (edge.IsNull())
    {
      printf("RESULT setup_failed no_edge\n");
      return 0;
    }
    BRepFilletAPI_MakeFillet maker(prism.Shape());
    NCollection_Array1<gp_Pnt2d> samples(1, 5);
    for (int i = 1; i <= 5; ++i)
    {
      const double t = (i - 1) / 4.0;
      samples.SetValue(i, gp_Pnt2d(t, 1 + t));
    }
    occ::handle<Law_Linear> law = new Law_Linear;
    law->Set(0, 0.8, 12, 1.6);
    double begin = 0, end = 0;
    if (!strcmp(mode, "direct"))
    {
      maker.Add(law, edge);
    }
    else if (!strcmp(mode, "r1r2"))
    {
      maker.Add(0.8, 1.6, edge);
    }
    else
    {
      maker.Add(samples, edge);
      if (!strcmp(mode, "sim"))
        maker.Simulate(1);
      if (!maker.GetBounds(1, edge, begin, end))
      {
        printf("RESULT setup_failed GetBounds_false mode=%s\n", mode);
        return 0;
      }
      maker.SetLaw(1, edge, law->Trim(begin, end, 1e-6));
    }
    maker.Build();
    if (!maker.IsDone())
    {
      printf("RESULT mode=%s done=0\n", mode);
      return 0;
    }
    GProp_GProps props;
    BRepGProp::VolumeProperties(maker.Shape(), props);
    const double vol      = props.Mass();
    const double expected = 3836.1543350880825;
    const int    valid    = BRepCheck_Analyzer(maker.Shape()).IsValid() ? 1 : 0;
    TopoDS_Face  fillet;
    for (const auto& s : maker.Generated(edge))
      if (s.ShapeType() == TopAbs_FACE)
        fillet = TopoDS::Face(s);
    if (fillet.IsNull())
    {
      printf("RESULT mode=%s done=1 valid=%d vol=%.10g expected_vol=%.10g dvol=%.6g no_fillet_face\n", mode,
             valid, vol, expected, vol - expected);
      return 0;
    }
    double r[9];
    double maxdev = 0;
    for (int station = 0; station <= 8; ++station)
    {
      r[station]            = -1;
      const double fraction = station / 8.0;
      BRepAlgoAPI_Section section(fillet, gp_Pln(gp_Pnt(0, 0, 12 * fraction), gp_Dir(0, 0, 1)), false);
      section.Build();
      if (!section.IsDone())
        continue;
      TopTools_IndexedMapOfShape edges;
      TopExp::MapShapes(section.Shape(), TopAbs_EDGE, edges);
      std::vector<gp_Pnt> points;
      for (int i = 1; i <= edges.Extent(); ++i)
      {
        BRepAdaptor_Curve curve(TopoDS::Edge(edges(i)));
        const double      a = curve.FirstParameter(), b = curve.LastParameter();
        for (int j = 0; j <= 16; ++j)
          points.push_back(curve.Value(a + (b - a) * j / 16.0));
      }
      if (points.size() < 3)
        continue;
      const gp_Pnt& a = points.front();
      std::size_t   farthest = 0, third = 0;
      for (std::size_t i = 1; i < points.size(); ++i)
        if (a.SquareDistance(points[i]) > a.SquareDistance(points[farthest]))
          farthest = i;
      const gp_Pnt& b     = points[farthest];
      double        cross = 0;
      for (std::size_t i = 0; i < points.size(); ++i)
      {
        const double c = (b.X() - a.X()) * (points[i].Y() - a.Y()) - (b.Y() - a.Y()) * (points[i].X() - a.X());
        if (std::abs(c) > std::abs(cross))
        {
          cross = c;
          third = i;
        }
      }
      if (std::abs(cross) < 1e-12)
        continue;
      const gp_Pnt& c  = points[third];
      const double  ux = b.X() - a.X(), uy = b.Y() - a.Y(), vx = c.X() - a.X(), vy = c.Y() - a.Y();
      const double  u2 = ux * ux + uy * uy, v2 = vx * vx + vy * vy;
      const double  cx = a.X() + (u2 * vy - v2 * uy) / (2 * cross), cy = a.Y() + (ux * v2 - vx * u2) / (2 * cross);
      r[station] = std::hypot(a.X() - cx, a.Y() - cy);
      const double dev = std::abs(r[station] - (0.8 + 0.8 * fraction));
      if (dev > maxdev)
        maxdev = dev;
      printf("DETAIL s/L=%g expected_radius=%.6f measured_radius=%.6f\n", fraction, 0.8 + 0.8 * fraction, r[station]);
    }
    printf("RESULT mode=%s done=1 valid=%d vol=%.10g expected_vol=%.10g dvol=%.6g r(0)=%.4f r(L/2)=%.4f r(L)=%.4f "
           "expected r(0)=0.8 r(L/2)=1.2 r(L)=1.6 maxradiusdev=%.4f\n",
           mode, valid, vol, expected, vol - expected, r[0], r[4], r[8], maxdev);
  }
  catch (Standard_Failure const& e)
  {
    printf("RESULT mode=%s EXC %s\n", mode, e.GetMessageString());
  }
  return 0;
}
