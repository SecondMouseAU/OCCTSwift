// #3625 ground truth: why Shape.volume is up to 2.2% off on some threadedHole results while the
// tessellated volume matches an independent prediction.
//
// No Swift in the loop. This rebuilds the same shapes the Swift path builds and measures their
// volume every way BRepGProp offers:
//   * the cutter is a line-for-line copy of OCCTShapeBuildThreadCutter
//     (Sources/OCCTBridge/src/OCCTBridge_AdvancedModeling.mm)
//   * the blank, the bore and the dimensions are ThreadFeatures.swift's, for an ISO-68 60 degree V
//     internal thread (apexSign +1, radial0 = (0,1,0) for axis +Z, nAnalytic as applyThreadCut)
//   * the boolean is the one runBooleanEx runs: BRepAlgoAPI_Cut / Fuse with SetArguments and
//     SetTools, glue off, no fuzzy value
//   * "Shape.volume" is occtVolumeMassProperties: BRepGProp::VolumeProperties(S, props, true)
//
// The independent prediction needs no kernel at all. The groove is a trapezoid swept by a screw
// motion about the axis; at each (r, theta) the removed material is the overlap of the groove's
// axial extent [zc(theta) - h(r), zc(theta) + h(r)] with the blank [0, depth], so
//     V_removed = integral over r in [Rm, Rm + cutDepth], theta in [0, 2 pi turns] of r * overlap
// (the bleed part of the cutter, r < Rm, lies in the bore and removes nothing).
//
// Kernel: the pinned kernel-8.0.2-c2 asset (checksum 0a01bb79...), unzipped to a directory; pass it
// as $KERNEL. Build and run:
//   KERNEL=<dir containing OCCT.xcframework>/OCCT.xcframework/macos-arm64
//   clang++ -std=c++17 -ObjC++ -w -O1 -I"$KERNEL/Headers" -L"$KERNEL" -lOCCT-macos \
//     -framework Foundation -framework AppKit -lz -lc++ Scripts/repro/3625/probe.mm -o probe3625
//   ./probe3625 [case ...]      cases: M30 M10L M10x3 M3 UNF14 (default: all)
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeSolid.hxx>
#include <BRepBuilderAPI_Sewing.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFill.hxx>
#include <BRepGProp.hxx>
#include <BRepAdaptor_Curve.hxx>
#include <BRepAdaptor_Surface.hxx>
#include <GeomAbs_SurfaceType.hxx>
#include <math.hxx>
#include <gp_XYZ.hxx>
#include <ShapeFix_Shape.hxx>
#include <BRepGProp_Domain.hxx>
#include <BRepGProp_Face.hxx>
#include <BRepGProp_Vinert.hxx>
#include <BRepGProp_VinertGK.hxx>
#include <BRepLib.hxx>
#include <BRepMesh_IncrementalMesh.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepTools.hxx>
#include <BRep_Tool.hxx>
#include <GProp_GProps.hxx>
#include <BRep_Builder.hxx>
#include <TopoDS_Shell.hxx>
#include <Geom_BSplineSurface.hxx>
#include <GeomAPI_Interpolate.hxx>
#include <GeomAdaptor_Surface.hxx>
#include <Geom_BSplineSurface.hxx>
#include <Geom_Surface.hxx>
#include <Poly_Triangulation.hxx>
#include <TColgp_HArray1OfPnt.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_ListOfShape.hxx>
#include <TopLoc_Location.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Solid.hxx>
#include <gp_Ax2.hxx>
#include <gp_Pnt.hxx>
#include <gp_Trsf.hxx>
#include <gp_Vec.hxx>

#include <algorithm>
#include <ctime>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

// ---- the cutter: copy of OCCTShapeBuildThreadCutter -------------------------------------------
static TopoDS_Shape buildThreadCutter(double ox, double oy, double oz, double ax, double ay,
                                      double az, double rx, double ry, double rz, double pitch,
                                      double turns, double apexSign, double helixRadius,
                                      double cutDepth, double outerHalf, double apexHalf,
                                      double bleed, double phase, double handed, int nSections)
{
  const gp_Vec O(ox, oy, oz), A(ax, ay, az), R0(rx, ry, rz);
  const gp_Vec T0     = A.Crossed(R0);
  const double outerR = helixRadius - apexSign * bleed;
  const double apexR  = helixRadius + apexSign * cutDepth;
  const double cr[4]  = {outerR, apexR, apexR, outerR};
  const double cz[4]  = {-outerHalf, -apexHalf, apexHalf, outerHalf};
  const int    N      = nSections;
  TopoDS_Edge  edges[4];
  for (int k = 0; k < 4; ++k)
  {
    Handle(TColgp_HArray1OfPnt) pts = new TColgp_HArray1OfPnt(1, N + 1);
    for (int i = 0; i <= N; ++i)
    {
      const double fr     = (double)i / (double)N;
      const double theta  = handed * (phase + 2.0 * M_PI * turns * fr);
      const double zc     = pitch * turns * fr + cz[k];
      const gp_Vec radial = R0 * std::cos(theta) + T0 * std::sin(theta);
      const gp_Vec P      = O + A * zc + radial * cr[k];
      pts->SetValue(i + 1, gp_Pnt(P.X(), P.Y(), P.Z()));
    }
    GeomAPI_Interpolate interp(pts, Standard_False, 1e-7);
    interp.Perform();
    edges[k] = BRepBuilderAPI_MakeEdge(interp.Curve());
  }
  BRepBuilderAPI_Sewing sewer(1e-6);
  for (int k = 0; k < 4; ++k)
    sewer.Add(BRepFill::Face(edges[k], edges[(k + 1) % 4]));
  for (int cap = 0; cap < 2; ++cap)
  {
    const double               fr     = (double)cap;
    const double               theta  = handed * (phase + 2.0 * M_PI * turns * fr);
    const double               zbase  = pitch * turns * fr;
    const gp_Vec               radial = R0 * std::cos(theta) + T0 * std::sin(theta);
    BRepBuilderAPI_MakePolygon poly;
    for (int k = 0; k < 4; ++k)
    {
      const gp_Vec P = O + A * (zbase + cz[k]) + radial * cr[k];
      poly.Add(gp_Pnt(P.X(), P.Y(), P.Z()));
    }
    poly.Close();
    BRepBuilderAPI_MakeFace mf(poly.Wire(), Standard_True);
    sewer.Add(mf.Face());
  }
  sewer.Perform();
  TopoDS_Shape    shell = sewer.SewedShape();
  TopExp_Explorer se(shell, TopAbs_SHELL);
  TopoDS_Solid    solid = BRepBuilderAPI_MakeSolid(TopoDS::Shell(se.Current())).Solid();
  BRepLib::OrientClosedSolid(solid);
  return solid;
}

struct Case
{
  const char* name;
  double      D;       // nominal diameter (mm)
  double      P;       // pitch (mm)
  bool        left;    // left handed
  int         starts;  // thread starts
};

static const Case kCases[] = {
  {"M30", 30.0, 3.5, false, 1},
  {"M10L", 10.0, 1.5, true, 1},
  {"M10x3", 10.0, 1.5, false, 3},
  {"M3", 3.0, 0.5, false, 1},
  {"UNF14", 6.35, 25.4 / 28.0, false, 1},
};

struct Dims
{
  double D, P, depth, turns, cutDepth, minorR, apexHalf, outerHalf, bleed;
};

static Dims dimsOf(const Case& c, double depthOverride = 0.0)
{
  Dims d;
  d.D         = c.D;
  d.P         = c.P;
  d.depth     = depthOverride > 0.0 ? depthOverride : 2.0 * c.D;
  d.turns     = d.depth / c.P;
  d.cutDepth  = (c.P * std::sqrt(3.0) / 2.0) * 5.0 / 8.0;
  d.minorR    = (c.D - 2.0 * d.cutDepth) / 2.0;
  d.bleed     = std::max(d.cutDepth * 0.05, 1e-3);
  d.apexHalf  = c.P / 4.0 / 2.0;
  d.outerHalf = d.apexHalf + (d.cutDepth + d.bleed) * std::tan(M_PI / 6.0);
  return d;
}

// The independent prediction (kernel free). A cutter of start s centres its groove at
// zc = P * tau / (2 pi) for tau in [0, 2 pi turns], at geometric angle theta = tau + 2 pi s / starts
// (mirrored for a left-handed thread, which removes the same volume). So at a fixed geometric
// angle theta0 each start has centres on a lattice of spacing P inside [0, depth], and the removed
// axial length at (r, theta0) is the length of the union of [zc - h(r), zc + h(r)] clipped to the
// blank [0, depth]. Starts overlap (the lead is the pitch, the starts are rotated copies), so the
// union matters for starts > 1.
static double removedVolumePrediction(const Case& c, const Dims& d)
{
  const int NR = 200;
  const int NT = 20000;
  double    volume = 0.0;
  std::vector<std::pair<double, double>> iv;
  for (int ir = 0; ir < NR; ++ir)
  {
    const double r = d.minorR + d.cutDepth * (ir + 0.5) / NR;
    // half axial width at radius r: outerHalf at r = minorR - bleed, apexHalf at r = minorR + cutDepth
    const double f = (r - (d.minorR - d.bleed)) / (d.cutDepth + d.bleed);
    const double h = d.outerHalf + (d.apexHalf - d.outerHalf) * f;
    double       ang = 0.0;
    for (int it = 0; it < NT; ++it)
    {
      const double theta0 = 2.0 * M_PI * (it + 0.5) / NT;
      iv.clear();
      for (int s = 0; s < c.starts; ++s)
      {
        // zc = P * (theta0/(2 pi) - s/starts + k), keep zc in [0, depth]
        double frac = theta0 / (2.0 * M_PI) - (double)s / c.starts;
        frac -= std::floor(frac);
        for (double zc = d.P * frac; zc <= d.depth + 1e-12; zc += d.P)
          iv.emplace_back(std::max(zc - h, 0.0), std::min(zc + h, d.depth));
      }
      std::sort(iv.begin(), iv.end());
      double len = 0.0, curLo = 0.0, curHi = -1e300;
      for (auto& p : iv)
      {
        if (p.second <= p.first)
          continue;
        if (p.first > curHi)
        {
          if (curHi > curLo)
            len += curHi - curLo;
          curLo = p.first;
          curHi = p.second;
        }
        else if (p.second > curHi)
          curHi = p.second;
      }
      if (curHi > curLo)
        len += curHi - curLo;
      ang += len;
    }
    volume += r * (ang * 2.0 * M_PI / NT) * (d.cutDepth / NR);
  }
  return volume;
}

// Same triangle sum as the issue's tessellatedVolume (Swift), over the faces' own triangulations.
static double tessellatedVolume(const TopoDS_Shape& s, double lin, double ang)
{
  BRepMesh_IncrementalMesh mesher(s, lin, false, ang, false);
  double                   v = 0.0;
  for (TopExp_Explorer ex(s, TopAbs_FACE); ex.More(); ex.Next())
  {
    const TopoDS_Face& f = TopoDS::Face(ex.Current());
    TopLoc_Location    loc;
    Handle(Poly_Triangulation) tri = BRep_Tool::Triangulation(f, loc);
    if (tri.IsNull())
      continue;
    for (int i = 1; i <= tri->NbTriangles(); ++i)
    {
      int a, b, cc;
      tri->Triangle(i).Get(a, b, cc);
      if (f.Orientation() == TopAbs_REVERSED)
        std::swap(b, cc);
      gp_Pnt pa = tri->Node(a), pb = tri->Node(b), pc = tri->Node(cc);
      if (!loc.IsIdentity())
      {
        pa.Transform(loc.Transformation());
        pb.Transform(loc.Transformation());
        pc.Transform(loc.Transformation());
      }
      const gp_Vec A(pa.XYZ()), B(pb.XYZ()), C(pc.XYZ());
      v += A.Dot(B.Crossed(C)) / 6.0;
    }
  }
  return v;
}

// Process CPU time, not wall time: the timings are read on a loaded machine.
static double now()
{
  timespec ts;
  clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &ts);
  return (double)ts.tv_sec + 1e-9 * (double)ts.tv_nsec;
}

static TopoDS_Shape cylinderAt(double r, double h, double z0)
{
  gp_Ax2 ax(gp_Pnt(0, 0, z0), gp_Dir(0, 0, 1));
  return BRepPrimAPI_MakeCylinder(ax, r, h).Shape();
}

static TopoDS_Shape cut(const TopoDS_Shape& a, const TopoDS_Shape& b)
{
  BRepAlgoAPI_Cut      op;
  TopTools_ListOfShape args, tools;
  args.Append(a);
  tools.Append(b);
  op.SetArguments(args);
  op.SetTools(tools);
  op.Build();
  return op.IsDone() ? op.Shape() : TopoDS_Shape();
}

static TopoDS_Shape fuse(const TopoDS_Shape& a, const TopoDS_Shape& b)
{
  BRepAlgoAPI_Fuse     op;
  TopTools_ListOfShape args, tools;
  args.Append(a);
  tools.Append(b);
  op.SetArguments(args);
  op.SetTools(tools);
  op.Build();
  return op.IsDone() ? op.Shape() : TopoDS_Shape();
}

// roughBaryCenter, as BRepGProp.cxx computes the reference point of a volume integral
static gp_Pnt roughBaryCenter(const TopoDS_Shape& S)
{
  gp_XYZ xyz(0, 0, 0);
  int    n = 0;
  for (TopExp_Explorer ex(S, TopAbs_VERTEX); ex.More(); ex.Next(), ++n)
    xyz += BRep_Tool::Pnt(TopoDS::Vertex(ex.Current())).XYZ();
  if (n > 0)
    xyz /= n;
  return gp_Pnt(xyz);
}

static TopoDS_Shape buildHole(const Case& c, const Dims& d, int nAnalyticOverride)
{
  const double handed = c.left ? -1.0 : 1.0;
  const int    nAnalytic = nAnalyticOverride > 0
                             ? nAnalyticOverride
                             : std::min(400, std::max(64, (int)std::lround(d.turns * 24)));
  TopoDS_Shape blank = cut(cylinderAt(c.D, d.depth, 0.0), cylinderAt(d.minorR, d.depth + 2.0, -1.0));
  TopoDS_Shape combined;
  for (int s = 0; s < c.starts; ++s)
  {
    const double phase = 2.0 * M_PI * (double)s / (double)c.starts;
    TopoDS_Shape cutter = buildThreadCutter(0, 0, 0, 0, 0, 1, 0, 1, 0, d.P, d.turns, +1.0, d.minorR,
                                            d.cutDepth, d.outerHalf, d.apexHalf, d.bleed, phase,
                                            handed, nAnalytic);
    combined = (s == 0) ? cutter : fuse(combined, cutter);
  }
  return cut(blank, combined);
}

static double shapeVolumeDefault(const TopoDS_Shape& s)
{
  GProp_GProps p;
  BRepGProp::VolumeProperties(s, p, /*OnlyClosed*/ true);
  return p.Mass();
}

// ---- the fix: a copy of occtVolumeMassProperties from Sources/OCCTBridge/src/OCCTBridge_Properties.mm
// (the probe cannot include the bridge, which needs the Swift package). Only g_forceDefaultRule is
// added, so the copy can be run with the clamped-face rule switched off and compared with OCCT's own
// call, to show that the loop copies BRepGProp.cxx's face by face sum.
static bool g_forceDefaultRule = false;

// Any Eps below 1 selects the per-span rule, and any below 0.001 the verified one.
constexpr double kSpanAwareEps = 1e-4;

// True when BRepGProp_Face asks for more Gauss points along a parameter of this face's BSpline or
// Bezier surface than math::GaussPointsMax() can give, so that the default rule is truncated on it.
// Only those two surface types can exceed the cap: every other type's request is a constant.
bool occtVolumeRuleIsClamped(const TopoDS_Face& face)
{
  if (g_forceDefaultRule) // probe only: lets the replica be checked against OCCT's own call
    return false;
  TopLoc_Location            location;
  const Handle(Geom_Surface) surface = BRep_Tool::Surface(face, location);
  if (surface.IsNull())
    return false;
  const GeomAbs_SurfaceType type = BRepAdaptor_Surface(face, false).GetType();
  if (type != GeomAbs_BSplineSurface && type != GeomAbs_BezierSurface)
    return false;
  BRepGProp_Face brepFace;
  brepFace.Load(face);
  const int cap = math::GaussPointsMax();
  return brepFace.UIntegrationOrder() > cap || brepFace.VIntegrationOrder() > cap;
}

bool occtShapeHasClampedVolumeFace(const TopoDS_Shape& shape)
{
  for (TopExp_Explorer faces(shape, TopAbs_FACE); faces.More(); faces.Next())
  {
    if (occtVolumeRuleIsClamped(TopoDS::Face(faces.Current())))
      return true;
  }
  return false;
}

// The sum BRepGProp::VolumeProperties(S, props, /*OnlyClosed*/ true) forms (volumeProperties and
// volumePropertiesFaces in BRepGProp.cxx at V8_0_2): one framework seeded at the shape's location,
// every closed shell integrated about its own reference point, the mean of its vertices, over its
// FORWARD and REVERSED faces. The one difference is which rule integrates a clamped face.
//
// Returns false, leaving `props` to be recomputed by OCCT's own call, when the shape holds
// something OCCT handles in a way this does not copy: a face with no surface (OCCT falls back to
// its triangulation) or a shell with no vertex (OCCT takes a triangulation node as the reference
// point).
bool occtClosedShellVolumeProperties(const TopoDS_Shape& shape, GProp_GProps& props)
{
  gp_Pnt origin(0.0, 0.0, 0.0);
  origin.Transform(shape.Location());
  props = GProp_GProps(origin);

  for (TopExp_Explorer shells(shape, TopAbs_SHELL); shells.More(); shells.Next())
  {
    const TopoDS_Shape& shell = shells.Current();
    if (!BRep_Tool::IsClosed(shell))
      continue;

    gp_XYZ sum(0.0, 0.0, 0.0);
    int    count = 0;
    for (TopExp_Explorer vertices(shell, TopAbs_VERTEX); vertices.More(); vertices.Next(), ++count)
      sum += BRep_Tool::Pnt(TopoDS::Vertex(vertices.Current())).XYZ();
    if (count == 0)
      return false;
    const gp_Pnt reference(sum / count);

    for (TopExp_Explorer faces(shell, TopAbs_FACE); faces.More(); faces.Next())
    {
      const TopoDS_Face&       face        = TopoDS::Face(faces.Current());
      const TopAbs_Orientation orientation = face.Orientation();
      TopLoc_Location          location;
      if (BRep_Tool::Surface(face, location).IsNull())
        return false;
      if (orientation != TopAbs_FORWARD && orientation != TopAbs_REVERSED)
        continue;

      BRepGProp_Face brepFace;
      brepFace.Load(face);
      const bool       naturalRestriction = (face.NbChildren() == 0);
      BRepGProp_Domain domain;
      if (!naturalRestriction)
        domain.Init(face);

      BRepGProp_Vinert faceProps;
      faceProps.SetLocation(reference);
      if (occtVolumeRuleIsClamped(face))
      {
        if (naturalRestriction)
          faceProps.Perform(brepFace, kSpanAwareEps);
        else
          faceProps.Perform(brepFace, domain, kSpanAwareEps);
      }
      else if (naturalRestriction)
        faceProps.Perform(brepFace);
      else
        faceProps.Perform(brepFace, domain);
      props.Add(faceProps);
    }
  }
  return true;
}

// What occtVolumeMassProperties does, reporting whether the clamped-face rule was taken.
static double fixedVolume(const TopoDS_Shape& shape, bool* flagged)
{
  GProp_GProps props;
  const bool   clamped = occtShapeHasClampedVolumeFace(shape);
  if (flagged)
    *flagged = clamped;
  if (!clamped || !occtClosedShellVolumeProperties(shape, props))
    BRepGProp::VolumeProperties(shape, props, /*OnlyClosed*/ true);
  return props.Mass();
}

// The replica with the clamped-face rule off: must equal BRepGProp::VolumeProperties bit for bit.
static void replicaCheck(const TopoDS_Shape& shape, const char* label)
{
  GProp_GProps oursProps, occtProps;
  g_forceDefaultRule = true;
  const bool ok      = occtClosedShellVolumeProperties(shape, oursProps);
  g_forceDefaultRule = false;
  BRepGProp::VolumeProperties(shape, occtProps, /*OnlyClosed*/ true);
  const gp_Pnt a = oursProps.CentreOfMass(), b = occtProps.CentreOfMass();
  std::printf("   replica of OCCT's own call, %-6s mass %.10f vs %.10f (diff %.3g), centre diff %.3g, inertia(1,1) diff %.3g, replicated=%d\n",
              label, oursProps.Mass(), occtProps.Mass(), oursProps.Mass() - occtProps.Mass(),
              a.Distance(b), oursProps.MatrixOfInertia()(1, 1) - occtProps.MatrixOfInertia()(1, 1), (int)ok);
}

// ---- survey: every way BRepGProp can integrate the volume of one shape -------------------------
static const char* typeName(GeomAbs_SurfaceType t)
{
  switch (t)
  {
    case GeomAbs_Plane: return "plane";
    case GeomAbs_Cylinder: return "cylinder";
    case GeomAbs_Cone: return "cone";
    case GeomAbs_Sphere: return "sphere";
    case GeomAbs_Torus: return "torus";
    case GeomAbs_BezierSurface: return "bezier";
    case GeomAbs_BSplineSurface: return "bspline";
    default: return "other";
  }
}

static double adaptiveVolume(const TopoDS_Shape& s, double eps, double* err, double* secs)
{
  GProp_GProps p;
  const double t0 = now();
  const double e  = BRepGProp::VolumeProperties(s, p, eps, /*OnlyClosed*/ true);
  if (secs)
    *secs = now() - t0;
  if (err)
    *err = e;
  return p.Mass();
}

static double gkVolume(const TopoDS_Shape& s, double tol, bool span, double* err, double* secs)
{
  GProp_GProps p;
  const double t0 = now();
  const double e  = BRepGProp::VolumePropertiesGK(s, p, tol, /*OnlyClosed*/ true, span);
  if (secs)
    *secs = now() - t0;
  if (err)
    *err = e;
  return p.Mass();
}

static void survey(const TopoDS_Shape& hole, const char* label, double ref, const char* refName)
{
  int nf = 0;
  for (TopExp_Explorer ex(hole, TopAbs_FACE); ex.More(); ex.Next())
    ++nf;
  std::printf("== survey %s: faces=%d valid=%d\n", label, nf, (int)BRepCheck_Analyzer(hole).IsValid());
  auto pct = [&](double v) { return 100.0 * (v - ref) / ref; };
  double t0 = now();
  const double gauss = shapeVolumeDefault(hole);
  std::printf("   reference (%s)                       %14.4f\n", refName, ref);
  std::printf("   Gauss default (what Shape.volume is)       %14.4f  %+9.5f%%  %.3fs\n", gauss,
              pct(gauss), now() - t0);
  for (double eps : {1e-3, 1e-4, 1e-5, 1e-6, 1e-8})
  {
    double err, secs;
    const double v = adaptiveVolume(hole, eps, &err, &secs);
    std::printf("   adaptive Gauss Eps=%-8g err=%-9.3g  %14.4f  %+9.5f%%  %.3fs\n", eps, err, v,
                pct(v), secs);
  }
  for (bool span : {false, true})
    for (double tol : {1e-3, 1e-6, 1e-8})
    {
      double err, secs;
      const double v = gkVolume(hole, tol, span, &err, &secs);
      std::printf("   Gauss-Kronrod span=%d tol=%-8g err=%-9.3g %14.4f  %+9.5f%%  %.3fs\n", (int)span,
                  tol, err, v, pct(v), secs);
    }
  for (double lin : {0.01, 0.001})
  {
    BRepMesh_IncrementalMesh m(hole, lin, false, 0.1, false);
    GProp_GProps             p;
    BRepGProp::VolumeProperties(hole, p, true, false, /*UseTriangulation*/ true);
    std::printf("   VolumeProperties on triangulation (lin %-6g) %14.4f  %+9.5f%%\n", lin, p.Mass(),
                pct(p.Mass()));
  }
  // Rigid motions: a quadrature error moves, a geometric error does not.
  for (int k = 0; k < 3; ++k)
  {
    gp_Trsf t;
    if (k == 0)
      t.SetTranslation(gp_Vec(100, -50, 25));
    else if (k == 1)
      t.SetRotation(gp_Ax1(gp_Pnt(0, 0, 0), gp_Dir(1, 0, 0)), 0.7);
    else
    {
      t.SetRotation(gp_Ax1(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), 0.3);
    }
    BRepBuilderAPI_Transform xf(hole, t, /*copy*/ Standard_True);
    const double             v = shapeVolumeDefault(xf.Shape());
    std::printf("   Gauss default after rigid motion %d         %14.4f  %+9.5f%%\n", k, v, pct(v));
  }
  {
    ShapeFix_Shape fix(hole);
    fix.Perform();
    std::printf("   Gauss default after ShapeFix_Shape         %14.4f  %+9.5f%%\n",
                shapeVolumeDefault(fix.Shape()), pct(shapeVolumeDefault(fix.Shape())));
  }
  // Per face, with the one reference point the shell integral uses.
  TopExp_Explorer shEx(hole, TopAbs_SHELL);
  if (!shEx.More())
    return;
  const gp_Pnt P = roughBaryCenter(shEx.Current());
  double       sumG = 0.0, sumA = 0.0;
  std::printf("   per face: gauss | adaptive(1e-8) | diff | surface\n");
  for (TopExp_Explorer ex(shEx.Current(), TopAbs_FACE); ex.More(); ex.Next())
  {
    const TopoDS_Face& F = TopoDS::Face(ex.Current());
    BRepGProp_Face     BF;
    BF.Load(F);
    BRepGProp_Domain BD;
    const bool       nat = (F.NbChildren() == 0);
    if (!nat)
      BD.Init(F);
    BRepGProp_Vinert G;
    G.SetLocation(P);
    nat ? G.Perform(BF) : G.Perform(BF, BD);
    BRepGProp_Vinert A;
    A.SetLocation(P);
    if (!nat)
      BD.Init(F); // a BRepGProp_Domain is a one-shot iterator
    nat ? (void)A.Perform(BF, 1e-8) : (void)A.Perform(BF, BD, 1e-8);
    sumG += G.Mass();
    sumA += A.Mass();
    TopLoc_Location          loc;
    Handle(Geom_Surface)     surf = BRep_Tool::Surface(F, loc);
    GeomAdaptor_Surface      ad(surf);
    char                     desc[200] = "";
    int                      edgeOrder = 0, nEdges = 0;
    for (TopExp_Explorer ee(F, TopAbs_EDGE); ee.More(); ee.Next())
    {
      ++nEdges;
      if (BF.Load(TopoDS::Edge(ee.Current())))
        edgeOrder = std::max(edgeOrder, BF.IntegrationOrder());
    }
    if (ad.GetType() == GeomAbs_BSplineSurface)
    {
      Handle(Geom_BSplineSurface) bs = ad.BSpline();
      std::snprintf(desc, sizeof desc, "bspline deg(%d,%d) knots(%d,%d) polesU=%d  U/V/edge order=%d/%d/%d",
                    bs->UDegree(), bs->VDegree(), bs->NbUKnots(), bs->NbVKnots(), bs->NbUPoles(),
                    BF.UIntegrationOrder(), BF.VIntegrationOrder(), edgeOrder);
    }
    else
      std::snprintf(desc, sizeof desc, "%s", typeName(ad.GetType()));
    const double diff = G.Mass() - A.Mass();
    if (std::fabs(diff) > 1e-9 * std::fabs(ref) || ad.GetType() == GeomAbs_BSplineSurface)
      std::printf("   %14.4f | %14.4f | %+12.4f | %s edges=%d\n", G.Mass(), A.Mass(), diff, desc,
                  nEdges);
  }
  std::printf("   per-face sums: gauss %.4f adaptive %.4f (difference %+.4f)\n", sumG, sumA,
              sumG - sumA);
}

// Cost and accuracy of the span-aware (Eps < 1) integration, face by face and for the whole shape.
static void perFace(const TopoDS_Shape& hole, const char* label, double ref)
{
  std::printf("== perface %s\n", label);
  TopExp_Explorer shEx(hole, TopAbs_SHELL);
  const gp_Pnt    P = roughBaryCenter(shEx.Current());
  auto            pct = [&](double v) { return 100.0 * (v - ref) / ref; };
  for (double eps : {1.0, 0.5, 1e-2, 1e-3, 1e-4, 1e-5, 1e-6})
  {
    double sum = 0.0, secs = 0.0;
    for (TopExp_Explorer ex(shEx.Current(), TopAbs_FACE); ex.More(); ex.Next())
    {
      const TopoDS_Face& F = TopoDS::Face(ex.Current());
      BRepGProp_Face     BF;
      BF.Load(F);
      BRepGProp_Domain BD;
      const bool       nat = (F.NbChildren() == 0);
      if (!nat)
        BD.Init(F);
      BRepGProp_Vinert G;
      G.SetLocation(P);
      const double t0 = now();
      if (eps >= 1.0)
        nat ? G.Perform(BF) : G.Perform(BF, BD);
      else
        nat ? (void)G.Perform(BF, eps) : (void)G.Perform(BF, BD, eps);
      const double dt = now() - t0;
      secs += dt;
      sum += G.Mass();
      TopLoc_Location loc;
      Handle(Geom_Surface) surf = BRep_Tool::Surface(F, loc);
      GeomAdaptor_Surface ad(surf);
      if (ad.GetType() == GeomAbs_BSplineSurface && eps == 1.0)
      {
        Handle(Geom_BSplineSurface) bs = ad.BSpline();
        int edgeOrder = 0, maxEdgeKnots = 0;
        for (TopExp_Explorer ee(F, TopAbs_EDGE); ee.More(); ee.Next())
          if (BF.Load(TopoDS::Edge(ee.Current())))
            edgeOrder = std::max(edgeOrder, BF.IntegrationOrder());
        std::printf("   bspline face: deg(%d,%d) knots(%d,%d) requested order U=%d V=%d edge=%d (cap 61)\n",
                    bs->UDegree(), bs->VDegree(), bs->NbUKnots(), bs->NbVKnots(),
                    BF.UIntegrationOrder(), BF.VIntegrationOrder(), edgeOrder);
      }
    }
    std::printf("   Eps=%-6g sum over faces %14.4f  %+9.5f%%  integration time %.3fs\n", eps, sum,
                pct(sum), secs);
  }
}

// Which faces carry the error, and what OCCT's own order formula asked of each (cap 61).
static void faceErrors(const TopoDS_Shape& hole, const char* label)
{
  std::printf("== faces %s: default Gauss vs adaptive Eps=1e-3, per face (same reference point)\n",
              label);
  TopExp_Explorer shEx(hole, TopAbs_SHELL);
  const gp_Pnt    P = roughBaryCenter(shEx.Current());
  double          total = 0.0;
  for (TopExp_Explorer ex(shEx.Current(), TopAbs_FACE); ex.More(); ex.Next())
  {
    const TopoDS_Face& F = TopoDS::Face(ex.Current());
    BRepGProp_Face     BF;
    BF.Load(F);
    BRepGProp_Domain BD;
    const bool       nat = (F.NbChildren() == 0);
    if (!nat)
      BD.Init(F);
    BRepGProp_Vinert G, A;
    G.SetLocation(P);
    A.SetLocation(P);
    nat ? G.Perform(BF) : G.Perform(BF, BD);
    if (!nat)
      BD.Init(F); // a BRepGProp_Domain is a one-shot iterator
    nat ? (void)A.Perform(BF, 1e-3) : (void)A.Perform(BF, BD, 1e-3);
    int edgeOrder = 0, nEdges = 0, maxKnots = 0;
    for (TopExp_Explorer ee(F, TopAbs_EDGE); ee.More(); ee.Next())
    {
      ++nEdges;
      if (BF.Load(TopoDS::Edge(ee.Current())))
        edgeOrder = std::max(edgeOrder, BF.IntegrationOrder());
    }
    TopLoc_Location      loc;
    Handle(Geom_Surface) surf = BRep_Tool::Surface(F, loc);
    GeomAdaptor_Surface  ad(surf);
    total += G.Mass() - A.Mass();
    std::printf("   %-9s requested U=%-5d V=%-4d edge=%-4d  default %14.6f adaptive %14.6f diff %+12.6f\n",
                typeName(ad.GetType()), BF.UIntegrationOrder(), BF.VIntegrationOrder(), edgeOrder,
                G.Mass(), A.Mass(), G.Mass() - A.Mass());
  }
  std::printf("   total default - adaptive = %+.6f\n", total);
}

// The short comparison: default rule, span-aware rule, and the faces' own triangulation (which has
// no quadrature in it) at three deflections. The triangulated volume converges to the true volume
// from below as the deflection falls.
static void quick(const TopoDS_Shape& hole, const char* label)
{
  std::printf("== quick %s\n", label);
  std::printf("   Gauss default                     %14.4f\n", shapeVolumeDefault(hole));
  double err = 0, secs = 0;
  const double a = adaptiveVolume(hole, 1e-4, &err, &secs);
  std::printf("   adaptive Eps=1e-4                 %14.4f  (%.2fs cpu)\n", a, secs);
  for (double lin : {0.01, 0.002, 0.0005})
  {
    BRepMesh_IncrementalMesh m(hole, lin, false, 0.05, false);
    GProp_GProps             p;
    BRepGProp::VolumeProperties(hole, p, true, false, /*UseTriangulation*/ true);
    std::printf("   triangulation, linear deflection %-7g %14.4f  (%+.4f%% vs adaptive)\n", lin, p.Mass(),
                100.0 * (p.Mass() - a) / a);
  }
}

// Is it the shape, its position, its healing state, or the integration? Same solid, five forms.
static void variants(const TopoDS_Shape& hole, const char* label)
{
  std::printf("== variants %s: default rule and span-aware rule (Eps=1e-3) on the same solid\n", label);
  auto report = [&](const char* what, const TopoDS_Shape& s) {
    const double d = shapeVolumeDefault(s);
    const double a = adaptiveVolume(s, 1e-3, nullptr, nullptr);
    std::printf("   %-34s valid=%d default %14.4f  adaptive %14.4f  default vs adaptive %+8.4f%%\n", what,
                (int)BRepCheck_Analyzer(s).IsValid(), d, a, 100.0 * (d - a) / a);
  };
  report("as built", hole);
  for (int k = 0; k < 3; ++k)
  {
    gp_Trsf t;
    if (k == 0)
      t.SetTranslation(gp_Vec(100, -50, 25));
    else if (k == 1)
      t.SetRotation(gp_Ax1(gp_Pnt(0, 0, 0), gp_Dir(1, 0, 0)), 0.7);
    else
      t.SetRotation(gp_Ax1(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1)), 0.3);
    BRepBuilderAPI_Transform xf(hole, t, Standard_True);
    const char*              names[] = {"translated (100,-50,25)", "rotated 0.7 rad about X",
                                        "rotated 0.3 rad about Z"};
    report(names[k], xf.Shape());
  }
  {
    ShapeFix_Shape fix(hole);
    fix.Perform();
    report("after ShapeFix_Shape", fix.Shape());
  }
  {
    BRepBuilderAPI_Sewing sew(1e-6);
    sew.Add(hole);
    sew.Perform();
    TopExp_Explorer se(sew.SewedShape(), TopAbs_SHELL);
    if (se.More())
      report("sewn again (BRepBuilderAPI_Sewing)", BRepBuilderAPI_MakeSolid(TopoDS::Shell(se.Current())).Solid());
  }
}

// The divergence theorem says the volume of a closed shell does not depend on the point the cones
// are drawn from. An integrator that returns the same volume from every reference point has closed
// the surface; one that does not has a gap (or an overlap) between faces, which is worth knowing
// before deciding which of two volumes is the true one.
static void refPoints(const TopoDS_Shape& hole, const char* label)
{
  std::printf("== refpoints %s: per-face sum for different reference points\n", label);
  {
    double maxEdgeTol = 0.0, maxVertexTol = 0.0, maxFaceTol = 0.0;
    for (TopExp_Explorer ex(hole, TopAbs_EDGE); ex.More(); ex.Next())
      maxEdgeTol = std::max(maxEdgeTol, BRep_Tool::Tolerance(TopoDS::Edge(ex.Current())));
    for (TopExp_Explorer ex(hole, TopAbs_VERTEX); ex.More(); ex.Next())
      maxVertexTol = std::max(maxVertexTol, BRep_Tool::Tolerance(TopoDS::Vertex(ex.Current())));
    for (TopExp_Explorer ex(hole, TopAbs_FACE); ex.More(); ex.Next())
      maxFaceTol = std::max(maxFaceTol, BRep_Tool::Tolerance(TopoDS::Face(ex.Current())));
    std::printf("   max tolerance: edges %.3g  vertices %.3g  faces %.3g\n", maxEdgeTol, maxVertexTol,
                maxFaceTol);
  }
  TopExp_Explorer shEx(hole, TopAbs_SHELL);
  const gp_Pnt    vertexMean = roughBaryCenter(shEx.Current());
  const gp_Pnt    pts[] = {vertexMean, gp_Pnt(0, 0, 0), gp_Pnt(0, 0, 10), gp_Pnt(100, 50, -30),
                        gp_Pnt(5000, 0, 0)};
  for (const gp_Pnt& P : pts)
  {
    double sumDefault = 0.0, sumAdaptive = 0.0;
    for (TopExp_Explorer ex(shEx.Current(), TopAbs_FACE); ex.More(); ex.Next())
    {
      const TopoDS_Face& F = TopoDS::Face(ex.Current());
      BRepGProp_Face     BF;
      BF.Load(F);
      BRepGProp_Domain BD;
      const bool       nat = (F.NbChildren() == 0);
      BRepGProp_Vinert G, A;
      G.SetLocation(P);
      A.SetLocation(P);
      if (!nat)
        BD.Init(F);
      nat ? G.Perform(BF) : G.Perform(BF, BD);
      if (!nat)
        BD.Init(F);
      nat ? (void)A.Perform(BF, 1e-3) : (void)A.Perform(BF, BD, 1e-3);
      sumDefault += G.Mass();
      sumAdaptive += A.Mass();
    }
    std::printf("   P = (%8.2f %8.2f %8.2f)   default %14.4f   adaptive Eps=1e-3 %14.4f\n", P.X(), P.Y(),
                P.Z(), sumDefault, sumAdaptive);
  }
}

static const Case* findCase(const char* n)
{
  for (const Case& c : kCases)
    if (!std::strcmp(c.name, n))
      return &c;
  return nullptr;
}

int main(int argc, char** argv)
{
  std::setvbuf(stdout, nullptr, _IOLBF, 0);
  std::string mode = argc > 1 ? argv[1] : "table";
  std::vector<std::string> rest;
  for (int i = 2; i < argc; ++i)
    rest.push_back(argv[i]);
  if (mode == "brep" && !rest.empty())
  {
    TopoDS_Shape s;
    BRep_Builder b;
    BRepTools::Read(s, rest[0].c_str(), b);
    if (rest.size() > 1 && rest[1] == "quick")
    {
      quick(s, rest[0].c_str());
      return 0;
    }
    const double t = tessellatedVolume(s, 0.01, 0.1);
    survey(s, rest[0].c_str(), t, "tessellated 0.01/0.1");
    return 0;
  }
  if (mode == "predicate" || mode == "refpoints" || mode == "variants" || mode == "quick" || mode == "survey" || mode == "sections" || mode == "turns" || mode == "perface" || mode == "faces")
  {
    const Case* c = rest.empty() ? nullptr : findCase(rest[0].c_str());
    if (!c)
    {
      std::printf("unknown case\n");
      return 2;
    }
    if (mode == "predicate")
    {
      // What the clamped-face test costs next to the integral it guards: it runs once per call on
      // every shape, and a second time per face on the shapes that take the new rule.
      const Dims   d    = dimsOf(*c);
      TopoDS_Shape hole = buildHole(*c, d, 0);
      int          faces = 0;
      for (TopExp_Explorer ex(hole, TopAbs_FACE); ex.More(); ex.Next())
        ++faces;
      const int    reps = 200;
      const double t0   = now();
      bool         any  = false;
      for (int i = 0; i < reps; ++i)
        for (TopExp_Explorer ex(hole, TopAbs_FACE); ex.More(); ex.Next()) // every face, no early exit
          any = occtVolumeRuleIsClamped(TopoDS::Face(ex.Current())) || any;
      const double per = (now() - t0) / reps;
      std::printf("== predicate %s: %d faces, clamped face found %d, %.6f s to test every face once (%.1f us a face)\n",
                  c->name, faces, (int)any, per, 1e6 * per / faces);
    }
    else if (mode == "refpoints")
    {
      const Dims d = dimsOf(*c);
      refPoints(buildHole(*c, d, 0), c->name);
    }
    else if (mode == "variants")
    {
      const Dims d = dimsOf(*c);
      variants(buildHole(*c, d, 0), c->name);
    }
    else if (mode == "quick")
    {
      const Dims d = dimsOf(*c);
      quick(buildHole(*c, d, 0), c->name);
    }
    else if (mode == "survey")
    {
      const Dims   d    = dimsOf(*c);
      TopoDS_Shape hole = buildHole(*c, d, 0);
      const double blankV = M_PI * (c->D * c->D - d.minorR * d.minorR) * d.depth;
      survey(hole, c->name, blankV - removedVolumePrediction(*c, d), "Pappus-style prediction");
    }
    else if (mode == "faces")
    {
      const Dims d = dimsOf(*c);
      faceErrors(buildHole(*c, d, 0), c->name);
    }
    else if (mode == "perface")
    {
      const Dims   d    = dimsOf(*c);
      TopoDS_Shape hole = buildHole(*c, d, 0);
      perFace(hole, c->name, 0.0 + (M_PI * (c->D * c->D - d.minorR * d.minorR) * d.depth - removedVolumePrediction(*c, d)));
    }
    else if (mode == "sections")
    {
      // The BSpline knot count of the cutter faces changes; the turns and the geometry do not.
      const Dims d = dimsOf(*c);
      std::printf("== sections %s (turns %.3f)\n   N   faces  Gauss default   tessellated   Gauss vs tess\n",
                  c->name, d.turns);
      for (int n : {100, 200, 320, 400, 800, 1200})
      {
        TopoDS_Shape hole = buildHole(*c, d, n);
        if (hole.IsNull())
        {
          std::printf("   %-5d boolean failed\n", n);
          continue;
        }
        int nf = 0;
        for (TopExp_Explorer ex(hole, TopAbs_FACE); ex.More(); ex.Next())
          ++nf;
        const double g = shapeVolumeDefault(hole), t = tessellatedVolume(hole, 0.01, 0.1);
        std::printf("   %-5d %-5d %14.4f %14.4f %+9.4f%%\n", n, nf, g, t, 100.0 * (g - t) / t);
      }
    }
    else
    {
      // The number of turns one face spans changes; the cross-section does not. The error of the
      // default rule is read against the span-aware integration (converged, see survey), and set
      // beside the Gauss order OCCT's own formula asks the face for (the rule has a cap of 61).
      std::printf("== turns %s\n   depth   turns  faces  maxU/cap   Gauss default   adaptive 1e-3   default vs adaptive   default vs tess\n",
                  c->name);
      for (double mult : {0.15, 0.3, 0.6, 1.0, 1.5, 2.0, 3.0, 4.0})
      {
        const Dims   d    = dimsOf(*c, mult * c->D);
        TopoDS_Shape hole = buildHole(*c, d, 0);
        if (hole.IsNull())
        {
          std::printf("   %-7.2f boolean failed\n", d.depth);
          continue;
        }
        int nf = 0, maxU = 0;
        for (TopExp_Explorer ex(hole, TopAbs_FACE); ex.More(); ex.Next())
        {
          ++nf;
          BRepGProp_Face BF;
          BF.Load(TopoDS::Face(ex.Current()));
          maxU = std::max(maxU, std::max(BF.UIntegrationOrder(), BF.VIntegrationOrder()));
        }
        const double g = shapeVolumeDefault(hole), t = tessellatedVolume(hole, 0.01, 0.1);
        const double a = adaptiveVolume(hole, 1e-3, nullptr, nullptr);
        std::printf("   %-7.2f %-7.2f %-5d %-9.1f %14.4f %14.4f %+10.4f%% %+10.4f%%\n", d.depth, d.turns, nf,
                    maxU / 61.0, g, a, 100.0 * (g - a) / a, 100.0 * (g - t) / t);
      }
    }
    return 0;
  }
  std::vector<std::string>& want = rest;
  if (mode != "table")
    want.insert(want.begin(), mode);
  for (const Case& c : kCases)
  {
    bool run = want.empty();
    for (auto& w : want)
      if (w == c.name)
        run = true;
    if (!run)
      continue;
    const Dims   d = dimsOf(c);
    TopoDS_Shape hole = buildHole(c, d, 0);
    if (hole.IsNull())
    {
      std::printf("%s: boolean failed\n", c.name);
      continue;
    }
    int nf = 0;
    for (TopExp_Explorer ex(hole, TopAbs_FACE); ex.More(); ex.Next())
      ++nf;
    const double blankV =
      M_PI * (c.D * c.D - d.minorR * d.minorR) * d.depth;
    const double removed = removedVolumePrediction(c, d);
    const double pred    = blankV - removed;
    const double tess    = tessellatedVolume(hole, 0.01, 0.1);
    const double vol     = shapeVolumeDefault(hole);
    std::printf("== %s (D=%g P=%g %s starts=%d depth=%g turns=%.3f) faces=%d valid=%d\n", c.name, c.D,
                c.P, c.left ? "left" : "right", c.starts, d.depth, d.turns, nf,
                (int)BRepCheck_Analyzer(hole).IsValid());
    std::printf("   Shape.volume (Gauss, OnlyClosed)  %14.4f  %+8.4f%% vs prediction\n", vol,
                100.0 * (vol - pred) / pred);
    std::printf("   tessellated (0.01, 0.1)           %14.4f  %+8.4f%% vs prediction\n", tess,
                100.0 * (tess - pred) / pred);
    {
      bool         flagged = false;
      const double t0 = now();
      const double fixedV = fixedVolume(hole, &flagged);
      std::printf("   with the fix (clamped faces, Eps 1e-4)  %14.4f  %+8.4f%% vs prediction  (%.2fs cpu, clamped face found: %d)\n",
                  fixedV, 100.0 * (fixedV - pred) / pred, now() - t0, (int)flagged);
      replicaCheck(hole, "hole");
    }
    double       tAdapt = 0.0, errAdapt = 0.0;
    const double adapt  = adaptiveVolume(hole, 1e-4, &errAdapt, &tAdapt);
    std::printf("   adaptive Eps=1e-4 (span-aware)    %14.4f  %+8.4f%% vs prediction  (%.2fs cpu)\n", adapt,
                100.0 * (adapt - pred) / pred, tAdapt);
    std::printf("   Pappus-style prediction           %14.4f\n", pred);
  }
  return 0;
}
