// The measurement the bridge makes on a fillet result (occtFilletSpan, occtFilletReach and
// occtFilletVolumeBound in Sources/OCCTBridge/src/OCCTBridge_Internal.h), restated against OCCT
// alone so that a probe can link it without the bridge. Keep the two in step.
#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepTools.hxx>
#include <BRep_Tool.hxx>
#include <GCPnts_AbscissaPoint.hxx>
#include <GProp_GProps.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <TopoDS.hxx>
#include <algorithm>
#include <cmath>
#include <limits>
#include <vector>

static const double kBlendVolumeResolution = 1.0e-4;
static const int    kFilletSpanSegments    = 64;

struct FilletContourSpan
{
  std::vector<TopoDS_Edge> edges;
  std::vector<gp_XYZ>      points; // kFilletSpanSegments + 1 an edge
};

struct FilletSpan
{
  std::vector<FilletContourSpan> contours;
  double                         length = 0.0;
  double                         sag    = 0.0;
};

// Before Build(): the edges the maker will blend, tangent neighbours included.
inline FilletSpan filletSpan(const BRepFilletAPI_MakeFillet& fillet)
{
  FilletSpan span;
  for (int ic = 1; ic <= fillet.NbContours(); ++ic)
  {
    FilletContourSpan contour;
    for (int j = 1; j <= fillet.NbEdges(ic); ++j)
    {
      const TopoDS_Edge& edge = fillet.Edge(ic, j);
      if (edge.IsNull() || BRep_Tool::Degenerated(edge))
        continue;
      const BRepAdaptor_Curve curve(edge);
      const double            first = curve.FirstParameter();
      const double            step  = (curve.LastParameter() - first) / kFilletSpanSegments;
      span.length += GCPnts_AbscissaPoint::Length(curve, first, curve.LastParameter(), 1e-9);
      contour.edges.push_back(edge);
      for (int i = 0; i <= kFilletSpanSegments; ++i)
      {
        contour.points.push_back(curve.Value(first + step * i).XYZ());
        if (i > 0)
        {
          const gp_XYZ& a    = contour.points[contour.points.size() - 2];
          const gp_XYZ  half = 0.5 * (a + contour.points.back());
          span.sag = std::max(span.sag, (curve.Value(first + step * (i - 0.5)).XYZ() - half).Modulus());
        }
      }
    }
    if (!contour.edges.empty())
      span.contours.push_back(contour);
  }
  return span;
}

inline double filletDistanceToContour(const FilletContourSpan& contour, const gp_XYZ& point)
{
  double       best    = std::numeric_limits<double>::max();
  const size_t perEdge = kFilletSpanSegments + 1;
  for (size_t e = 0; e < contour.points.size() / perEdge; ++e)
    for (size_t i = 0; i + 1 < perEdge; ++i)
    {
      const gp_XYZ& a       = contour.points[e * perEdge + i];
      const gp_XYZ  along   = contour.points[e * perEdge + i + 1] - a;
      const double  square  = along.SquareModulus();
      const double  raw     = square > 0.0 ? (point - a).Dot(along) / square : 0.0;
      const double  clamped = std::min(1.0, std::max(0.0, raw));
      best                  = std::min(best, (point - (a + clamped * along)).SquareModulus());
    }
  return std::sqrt(best);
}

// After Build(): how far the faces the maker generated from the blended edges reach from those
// edges' own contours. Negative when the result holds no such face.
inline double filletReach(BRepFilletAPI_MakeFillet& fillet, const FilletSpan& span, const TopoDS_Shape& result)
{
  TopTools_IndexedMapOfShape inResult;
  TopExp::MapShapes(result, TopAbs_FACE, inResult);
  double reach = -1.0;
  for (const FilletContourSpan& contour : span.contours)
  {
    TopTools_IndexedMapOfShape strips;
    for (const TopoDS_Edge& edge : contour.edges)
      for (const TopoDS_Shape& made : fillet.Generated(edge))
        if (!made.IsNull() && made.ShapeType() == TopAbs_FACE && inResult.Contains(made))
          strips.Add(made);
    for (int k = 1; k <= strips.Extent(); ++k)
    {
      const TopoDS_Face& face = TopoDS::Face(strips(k));
      for (TopExp_Explorer boundary(face, TopAbs_EDGE); boundary.More(); boundary.Next())
      {
        const TopoDS_Edge& edge = TopoDS::Edge(boundary.Current());
        if (BRep_Tool::Degenerated(edge))
          continue;
        const BRepAdaptor_Curve curve(edge);
        const double            first = curve.FirstParameter();
        const double            step  = (curve.LastParameter() - first) / 16;
        for (int i = 0; i <= 16; ++i)
          reach = std::max(reach, filletDistanceToContour(contour, curve.Value(first + step * i).XYZ()));
      }
      const BRepAdaptor_Surface surface(face);
      double                    u0, u1, v0, v1;
      BRepTools::UVBounds(face, u0, u1, v0, v1);
      for (int i = 0; i <= 8; ++i)
        for (int j = 0; j <= 8; ++j)
          reach = std::max(reach,
                           filletDistanceToContour(contour,
                                                   surface.Value(u0 + (u1 - u0) * i / 8, v0 + (v1 - v0) * j / 8).XYZ()));
    }
  }
  return reach < 0.0 ? reach : reach + span.sag;
}

// The volume of the points within `reach` of the blended edges is at most this.
inline double filletVolumeBound(const FilletSpan& span, double reach)
{
  return M_PI * reach * reach * span.length + 4.0 / 3.0 * M_PI * reach * reach * reach * span.contours.size();
}
