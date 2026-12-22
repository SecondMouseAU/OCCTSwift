// #3612 ground truth: what OCCT's own sense argument does on a periodic basis curve.
//
// Question: which call gives an arc that STARTS at startAngle, ENDS at endAngle and runs clockwise?
// Candidates, per curve: Geom_TrimmedCurve(C, a, b, true)   the default, counter-clockwise a to b
//                        Geom_TrimmedCurve(C, a, b, false)  OCCT's Sense = false, as Curve3D.arcOfEllipse(counterclockwise: false)
//                        Geom_TrimmedCurve(C, b, a, false)  the arguments swapped with Sense = false, as
//                                                           StepToGeom::MakeTrimmedCurve does for sense_agreement = false
//                                                           (StepToGeom.cxx: "reverse parameters in case of reversed curve")
//
// Build and run: see run.sh. Output: transcript.txt.
#include <BRepAdaptor_Curve.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <GC_MakeArcOfEllipse.hxx>
#include <GCPnts_AbscissaPoint.hxx>
#include <Geom2d_Circle.hxx>
#include <Geom2d_Ellipse.hxx>
#include <Geom2d_TrimmedCurve.hxx>
#include <Geom2dAdaptor_Curve.hxx>
#include <Geom_Circle.hxx>
#include <Geom_Ellipse.hxx>
#include <Geom_TrimmedCurve.hxx>
#include <GeomAdaptor_Curve.hxx>
#include <GCPnts_AbscissaPoint.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Vertex.hxx>
#include <BRep_Tool.hxx>
#include <TopExp.hxx>
#include <gp_Ax2.hxx>
#include <gp_Ax22d.hxx>
#include <gp_Circ.hxx>
#include <gp_Elips.hxx>
#include <cmath>
#include <cstdio>

static const double kPi = M_PI;

// Signed sweep about the plane normal: positive counter-clockwise. Measured from the angle of
// the start and end points (and the midpoint, to tell a short way from a long way).
static void report3d(const char* label, const Handle(Geom_Curve)& c, double cx, double cy)
{
  double f = c->FirstParameter(), l = c->LastParameter();
  gp_Pnt s = c->Value(f), e = c->Value(l), m = c->Value(0.5 * (f + l));
  GeomAdaptor_Curve ad(c);
  double len = GCPnts_AbscissaPoint::Length(ad);
  // Direction of travel at the start: tangent z-component of (P - centre) x T. + = counter-clockwise.
  gp_Pnt p; gp_Vec t;
  c->D1(f, p, t);
  double ccw = (p.X() - cx) * t.Y() - (p.Y() - cy) * t.X();
  printf("  %-34s first=%+.6f last=%+.6f start=(%+.4f,%+.4f) end=(%+.4f,%+.4f) mid=(%+.4f,%+.4f) len=%.6f travel=%s\n",
         label, f, l, s.X(), s.Y(), e.X(), e.Y(), m.X(), m.Y(), len, ccw > 0 ? "ccw" : "cw");
}

static void report2d(const char* label, const Handle(Geom2d_Curve)& c, double cx, double cy)
{
  double f = c->FirstParameter(), l = c->LastParameter();
  gp_Pnt2d s = c->Value(f), e = c->Value(l), m = c->Value(0.5 * (f + l));
  Geom2dAdaptor_Curve ad(c);
  double len = GCPnts_AbscissaPoint::Length(ad);
  gp_Pnt2d p; gp_Vec2d t;
  c->D1(f, p, t);
  double ccw = (p.X() - cx) * t.Y() - (p.Y() - cy) * t.X();
  printf("  %-34s first=%+.6f last=%+.6f start=(%+.4f,%+.4f) end=(%+.4f,%+.4f) mid=(%+.4f,%+.4f) len=%.6f travel=%s\n",
         label, f, l, s.X(), s.Y(), e.X(), e.Y(), m.X(), m.Y(), len, ccw > 0 ? "ccw" : "cw");
}

static void run3d(const char* name, const Handle(Geom_Curve)& base, double a, double b)
{
  printf("%s, startAngle=%+.4f endAngle=%+.4f\n", name, a, b);
  report3d("(a, b, true)  default",           new Geom_TrimmedCurve(base, a, b, true), 0, 0);
  report3d("(a, b, false) Sense=false only",  new Geom_TrimmedCurve(base, a, b, false), 0, 0);
  report3d("(b, a, false) swapped, STEP way", new Geom_TrimmedCurve(base, b, a, false), 0, 0);
  report3d("(b, a, true)  swapped only",      new Geom_TrimmedCurve(base, b, a, true), 0, 0);
}

static void run2d(const char* name, const Handle(Geom2d_Curve)& base, double a, double b)
{
  printf("%s, startAngle=%+.4f endAngle=%+.4f\n", name, a, b);
  report2d("(a, b, true)  default",           new Geom2d_TrimmedCurve(base, a, b, true), 0, 0);
  report2d("(a, b, false) Sense=false only",  new Geom2d_TrimmedCurve(base, a, b, false), 0, 0);
  report2d("(b, a, false) swapped, STEP way", new Geom2d_TrimmedCurve(base, b, a, false), 0, 0);
  report2d("(b, a, true)  swapped only",      new Geom2d_TrimmedCurve(base, b, a, true), 0, 0);
}

int main()
{
  gp_Ax2 ax(gp_Pnt(0, 0, 0), gp_Dir(0, 0, 1));
  Handle(Geom_Circle)    circle  = new Geom_Circle(gp_Circ(ax, 5.0));
  Handle(Geom_Ellipse)   ellipse = new Geom_Ellipse(gp_Elips(ax, 10.0, 5.0));
  Handle(Geom2d_Circle)  circle2 = new Geom2d_Circle(gp_Ax2d(gp_Pnt2d(0, 0), gp_Dir2d(1, 0)), 5.0);
  Handle(Geom2d_Ellipse) ellipse2 =
    new Geom2d_Ellipse(gp_Ax22d(gp_Pnt2d(0, 0), gp_Dir2d(1, 0), gp_Dir2d(0, 1)), 10.0, 5.0);

  printf("=== 1. Which argument pair starts at startAngle, ends at endAngle, runs clockwise?\n");
  printf("Circle r=5, a=pi/2 (0,5), b=0 (5,0): clockwise quarter is length %.6f, ccw is %.6f\n",
         kPi / 2 * 5, 3 * kPi / 2 * 5);
  run3d("Geom_Circle", circle, kPi / 2, 0);
  run3d("Geom_Circle", circle, 0, kPi / 2);
  run3d("Geom_Ellipse 10x5", ellipse, 0, kPi / 2);
  run2d("Geom2d_Circle", circle2, kPi / 2, 0);
  run2d("Geom2d_Circle", circle2, 0, kPi / 2);
  run2d("Geom2d_Ellipse 10x5", ellipse2, kPi / 2, 0);
  run2d("Geom2d_Ellipse 10x5", ellipse2, 0, kPi / 2);

  printf("\n=== 2. Angles outside one period, and a whole turn (the swapped Sense=false form is the one tested)\n");
  run3d("Geom_Circle", circle, 7.0, 0.5);
  run3d("Geom_Circle", circle, -1.0, -2.0);
  run3d("Geom_Circle", circle, 0, 2 * kPi);
  run3d("Geom_Circle", circle, 2 * kPi, 0);
  run3d("Geom_Circle", circle, 0, 4 * kPi);
  run3d("Geom_Circle", circle, 0.5, 0.5 + 2 * kPi + 1.0);

  printf("\n=== 3. Equal angles\n");
  try { Handle(Geom_TrimmedCurve) t = new Geom_TrimmedCurve(circle, 1.0, 1.0, false); printf("  equal angles, Sense=false: built\n"); }
  catch (Standard_Failure const& f) { printf("  equal angles, Sense=false: throws %s\n", f.GetMessageString()); }

  printf("\n=== 4. Sweeps below Precision::PConfusion (1e-9): the trimmed curve, and the edge BRepBuilderAPI_MakeEdge makes of it\n");
  printf("  r=1000 from 1 rad, clockwise (swapped, Sense=false): startAngle=1, endAngle=1-sweep\n");
  Handle(Geom_Circle) big = new Geom_Circle(gp_Circ(ax, 1000.0));
  for (double sweep : {2e-9, 9e-10, 5e-10, 1.01e-10})
  {
    double a = 1.0, b = 1.0 - sweep;
    Handle(Geom_TrimmedCurve) t = new Geom_TrimmedCurve(big, b, a, false);
    BRepBuilderAPI_MakeEdge me(t);
    double elen = -1;
    if (me.IsDone())
    {
      BRepAdaptor_Curve bc(me.Edge());
      elen = GCPnts_AbscissaPoint::Length(bc);
    }
    printf("  sweep %.3g: last-first=%.6g curveLen=%.9g edgeDone=%d edgeLen=%.9g\n", sweep,
           t->LastParameter() - t->FirstParameter(), t->LastParameter() - t->FirstParameter(),
           (int)me.IsDone(), elen);
  }

  printf("\n=== 5. The edge built from the clockwise curve: start and end vertex, length, orientation\n");
  {
    Handle(Geom_TrimmedCurve) t = new Geom_TrimmedCurve(circle, 0.0, kPi / 2, false); // a=pi/2, b=0
    BRepBuilderAPI_MakeEdge me(t);
    TopoDS_Edge e = me.Edge();
    TopoDS_Vertex v1, v2;
    TopoDS_Vertex vf = TopExp::FirstVertex(e), vl = TopExp::LastVertex(e);
    gp_Pnt p1 = BRep_Tool::Pnt(vf), p2 = BRep_Tool::Pnt(vl);
    BRepAdaptor_Curve bc(e);
    printf("  edge first vertex (%+.4f,%+.4f) last vertex (%+.4f,%+.4f) len=%.6f orientation=%d\n", p1.X(), p1.Y(), p2.X(), p2.Y(),
           GCPnts_AbscissaPoint::Length(bc), (int)e.Orientation());
  }

  printf("\n=== 6. GC_MakeArcOfEllipse(elips, a, b, Sense), the call Curve3D.arcOfEllipse(counterclockwise:) makes\n");
  {
    gp_Elips el(ax, 10.0, 5.0);
    GC_MakeArcOfEllipse mk1(el, 0.0, kPi / 2, true), mk2(el, 0.0, kPi / 2, false), mk3(el, kPi / 2, 0.0, false);
    report3d("(el, 0, pi/2, true)", mk1.Value(), 0, 0);
    report3d("(el, 0, pi/2, false)", mk2.Value(), 0, 0);
    report3d("(el, pi/2, 0, false)", mk3.Value(), 0, 0);
  }
  return 0;
}
