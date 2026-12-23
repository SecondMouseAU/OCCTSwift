// #3684: the trihedron law the auxiliary-spine mode uses (GeomFill_GuideTrihedronPlan), compared
// with the answer it is defined to give. Its normal points at where the plane normal to the spine
// meets the guide, nearest the spine point. That root is found here by bisection, independently.
// Compile line as in probe_mesh.mm, with this file.
#include "sweep.hxx"

#include <BRepAdaptor_CompCurve.hxx>
// SearchOrigin is private; a probe may reach it.
#define private public
#include <BRepFill.hxx>
#undef private
#include <GeomFill_GuideTrihedronPlan.hxx>

int main()
{
  Sweep w = makeSweep();
  // What BRepFill_PipeShell::Set does with a closed guide before building the law: move its origin
  // to the spine's start and orient it (100 * the default 3D tolerance of 1e-4).
  {
    BRepAdaptor_CompCurve bc(w.spine);
    gp_Pnt                origin;
    gp_Vec                direction;
    bc.D1(0, origin, direction);
    BRepFill::SearchOrigin(w.guide, origin, direction, 100 * 1e-4);
  }
  Handle(BRepAdaptor_CompCurve)       spine = new BRepAdaptor_CompCurve(w.spine);
  Handle(BRepAdaptor_CompCurve)       guide = new BRepAdaptor_CompCurve(w.guide);
  Handle(GeomFill_GuideTrihedronPlan) law   = new GeomFill_GuideTrihedronPlan(guide);
  law->SetCurve(spine);
  const double g0 = guide->FirstParameter(), span = guide->LastParameter() - g0;
  printf("guide parameter range [%g, %g]\n", g0, g0 + span);

  const int N = 4000;
  int       off = 0, outOfPlane = 0, onFarRoot = 0;
  double    worst = 0, first = -1, last = -1;
  for (int i = 0; i <= N; ++i)
  {
    const double u = (double)i / N;
    gp_Pnt       p;
    gp_Vec       tangent, t, n, b;
    spine->D1(u, p, tangent);
    tangent.Normalize();
    law->D0(u, t, n, b);
    auto g = [&](double x) { return gp_Vec(p, guide->Value(g0 + span * (x - std::floor(x)))).Dot(tangent); };
    // every root of g on the closed guide; keep the nearest and the farthest
    double nearW = 0, farW = 0, nearD = 1e9, farD = 0;
    for (int k = 0; k < 4000; ++k)
    {
      double lo = k / 4000.0, hi = (k + 1) / 4000.0;
      if ((g(lo) < 0) == (g(hi) < 0))
        continue;
      for (int it = 0; it < 60; ++it)
      {
        const double mid = (lo + hi) / 2;
        ((g(lo) < 0) == (g(mid) < 0) ? lo : hi) = mid;
      }
      const double d = p.Distance(guide->Value(g0 + span * lo));
      if (d < nearD)
      {
        nearD = d;
        nearW = lo;
      }
      if (d > farD)
      {
        farD = d;
        farW = lo;
      }
    }
    const double error = n.Angle(gp_Vec(p, guide->Value(g0 + span * nearW))) * 180 / M_PI;
    if (error <= 0.1)
      continue;
    ++off;
    if (first < 0)
      first = u;
    last  = u;
    worst = std::max(worst, error);
    if (std::abs(n.Dot(tangent)) > 1e-4)
      ++outOfPlane; // not a root at all
    else if (n.Angle(gp_Vec(p, guide->Value(g0 + span * farW))) * 180 / M_PI < 0.1)
      ++onFarRoot; // the other side of the ring
  }
  printf("%d of %d samples are off by more than 0.1 deg (max %.3f deg), between u = %.5f and "
         "%.5f: %d point at the far intersection, %d at a point outside the normal plane\n",
         off, N + 1, worst, first, last, onFarRoot, outOfPlane);
}
