#include <BOPAlgo_GlueEnum.hxx>
#include <BOPAlgo_Tools.hxx>
#include <BRep_Builder.hxx>
#include <BRepAdaptor_Curve.hxx>
#include <BRepAlgoAPI_BooleanOperation.hxx>
#include <BRepAlgoAPI_Common.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepBuilderAPI_Sewing.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepClass_FaceClassifier.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <ChFi3d_FilletShape.hxx>
#include <ChFiDS_ErrorStatus.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeCone.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRepPrimAPI_MakeRevol.hxx>
#include <BRepPrimAPI_MakeSphere.hxx>
#include <BRep_Tool.hxx>
#include <BRepTools.hxx>
#include <NCollection_IndexedDataMap.hxx>
#include <NCollection_IndexedMap.hxx>
#include <ShapeUpgrade_UnifySameDomain.hxx>
#include <TopExp.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <gp_Ax1.hxx>
#include <GeomAbs_Shape.hxx>
#include <GC_MakeArcOfCircle.hxx>
#include <GC_MakeCircle.hxx>
#include <GC_MakeSegment.hxx>
#include <GProp_GProps.hxx>
#include <NCollection_Array1.hxx>
#include <NCollection_List.hxx>
#include <NCollection_Sequence.hxx>
#include <ShapeFix_Shape.hxx>
#include <TopAbs_ShapeEnum.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Compound.hxx>
#include <TopoDS_Edge.hxx>
#include <TopoDS_Face.hxx>
#include <TopoDS_Shape.hxx>
#include <TopoDS_Vertex.hxx>
#include <TopoDS_Wire.hxx>
#include <gp_Ax2.hxx>
#include <gp_Circ.hxx>
#include <gp_Dir.hxx>
#include <gp_Pnt.hxx>
#include <gp_Pnt2d.hxx>
#include <gp_Trsf.hxx>
#include <gp_Vec.hxx>
#include <Standard_Failure.hxx>
#include <Precision.hxx>
#include <algorithm>
#include <cmath>
#include <string>
#include <BRepBuilderAPI_Copy.hxx>
#include <BRepLib.hxx>
#include <Precision.hxx>

#include <BRepCheck.hxx>
#include <ShapeFix_Shape.hxx>
#include <ShapeFix_Wire.hxx>
#include <ShapeFix_Face.hxx>
#include <BRepCheck_Result.hxx>
#include <NCollection_Map.hxx>
#include <iostream>
static void diag(const TopoDS_Shape& theShape)
{
  BRepCheck_Analyzer anAna(theShape);
  const TopAbs_ShapeEnum aTypes[] = {TopAbs_VERTEX, TopAbs_EDGE, TopAbs_WIRE, TopAbs_FACE, TopAbs_SHELL, TopAbs_SOLID};
  const char* aNames[] = {"VERTEX", "EDGE", "WIRE", "FACE", "SHELL", "SOLID"};
  for (int t = 0; t < 6; ++t)
  {
    int anIdx = 0;
    NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> aSeen;
    for (TopExp_Explorer ex(theShape, aTypes[t]); ex.More(); ex.Next())
    {
      if (!aSeen.Add(ex.Current())) continue;
      ++anIdx;
      const occ::handle<BRepCheck_Result>& aRes = anAna.Result(ex.Current());
      if (aRes.IsNull()) continue;
      for (const BRepCheck_Status& st : aRes->Status())
      {
        if (st == BRepCheck_NoError) continue;
        std::printf("    %s #%d: ", aNames[t], anIdx);
        BRepCheck::Print(st, std::cout); std::cout.flush(); std::printf("\n");
        if (t == 1) { TopoDS_Edge e = TopoDS::Edge(ex.Current()); BRepAdaptor_Curve c(e);
          gp_Pnt a = c.Value(c.FirstParameter()), b = c.Value(c.LastParameter());
          std::printf("      edge type=%d len-ish (%.4f %.4f %.4f)->(%.4f %.4f %.4f) tol=%g\n", (int)c.GetType(), a.X(), a.Y(), a.Z(), b.X(), b.Y(), b.Z(), BRep_Tool::Tolerance(e)); }
      }
    }
  }
}

static int g_fail=0;

#include <cstdio>
#define ASSERT_FALSE(x) do{ if(x){ std::printf("ASSERT_FALSE failed: %s\n", #x); g_fail++; return; } }while(0)
#define ASSERT_TRUE(x)  do{ if(!(x)){ std::printf("ASSERT_TRUE failed: %s\n", #x); g_fail++; return; } }while(0)
#define EXPECT_TRUE(x)  do{ std::printf("  EXPECT_TRUE(%s) = %d\n", #x, (int)(x)); }while(0)
#define EXPECT_NEAR(a,b,c) do{ std::printf("  volume check: got %.3f expected %.3f\n", (double)(a), (double)(b)); }while(0)
#define ASSERT_NO_THROW(s) do{ try { s; } catch(Standard_Failure const& e){ std::printf("THROW: %s\n", e.GetMessageString()); g_fail++; return; } }while(0)
#define ASSERT_EQ(a,b) do{ if(!((a)==(b))){ std::printf("ASSERT_EQ failed: %s == %s\n", #a, #b); g_fail++; return; } }while(0)
#define EXPECT_EQ(a,b) do{ std::printf("  EXPECT_EQ(%s,%s): %s\n", #a, #b, ((a)==(b))?"ok":"DIFFERS"); }while(0)
#define SCOPED_TRACE(x) do{ std::printf("case: %s\n", std::string(#x).c_str()); }while(0)
void seamBody()
{
  const double R1 = 71.17837530536337, R2 = 39.84213779071566, aX2 = 208.783941307075;
  const double aW = 9.51997786041947, aXa = 54.96881671696694, aH = 26.37514170968751;
  const double aHB   = 105.46342595333519;
  const auto   aFuse = [](const TopoDS_Shape& theArg, const TopoDS_Shape& theTool) {
    BRepAlgoAPI_Fuse               aBuilder;
    NCollection_List<TopoDS_Shape> anArgs, aTools;
    anArgs.Append(theArg);
    aTools.Append(theTool);
    aBuilder.SetArguments(anArgs);
    aBuilder.SetTools(aTools);
    aBuilder.SetRunParallel(false);
    aBuilder.SetFuzzyValue(1.e-6);
    aBuilder.SetGlue(BOPAlgo_GlueOff);
    aBuilder.SetCheckInverted(true);
    aBuilder.SetUseOBB(false);
    aBuilder.SetToFillHistory(true);
    aBuilder.SetNonDestructive(true);
    aBuilder.Build();
    aBuilder.SimplifyResult(true, true, 1.e-3);
    return aBuilder.Shape();
  };
  const auto aPrism = [](const NCollection_List<TopoDS_Shape>& theFaces, const double theDepth) {
    TopoDS_Compound aCompound;
    BRep_Builder    aBuilder;
    aBuilder.MakeCompound(aCompound);
    for (const TopoDS_Shape& aFace : theFaces)
    {
      aBuilder.Add(aCompound, aFace);
    }
    NCollection_Sequence<TopoDS_Shape> aSolids;
    for (TopExp_Explorer anExp(BRepPrimAPI_MakePrism(aCompound, gp_Vec(0, 0, theDepth)).Shape(),
                               TopAbs_SOLID);
         anExp.More();
         anExp.Next())
    {
      aSolids.Append(anExp.Current());
    }
    return aSolids;
  };

  // The sketch's regions.
  TopoDS_Compound anEdges;
  BRep_Builder    aBuilder;
  aBuilder.MakeCompound(anEdges);
  aBuilder.Add(anEdges,
               BRepBuilderAPI_MakeEdge(
                 GC_MakeCircle(gp_Circ(gp_Ax2(gp::Origin(), gp::DZ(), gp::DX()), R1)).Value()));
  aBuilder.Add(
    anEdges,
    BRepBuilderAPI_MakeEdge(
      GC_MakeCircle(gp_Circ(gp_Ax2(gp_Pnt(aX2, 3.838566100485021e-14, 0), gp::DZ(), gp::DX()), R2))
        .Value()));
  // The rectangle's corners as the sketch solver left them: the crash depends on their last digits.
  const gp_Pnt aCorners[] = {gp_Pnt(aXa, 9.51997786041947, 0),
                             gp_Pnt(aX2, 9.519977860419486, 0),
                             gp_Pnt(aX2, -9.519977860419452, 0),
                             gp_Pnt(54.96881671696695, -9.519977860419463, 0)};
  for (int anIndex = 0; anIndex < 4; ++anIndex)
  {
    aBuilder.Add(anEdges, BRepBuilderAPI_MakeEdge(aCorners[anIndex], aCorners[(anIndex + 1) % 4]));
  }
  TopoDS_Shape aWires, aFaces;
  ASSERT_EQ(BOPAlgo_Tools::EdgesToWires(anEdges, aWires, false, 1.e-8), 0);
  ASSERT_TRUE(BOPAlgo_Tools::WiresToFaces(aWires, aFaces, 1.e-8));
  NCollection_List<TopoDS_Shape> anAll, aCircles;
  for (TopExp_Explorer anExp(aFaces, TopAbs_FACE); anExp.More(); anExp.Next())
  {
    TopoDS_Face aFace = TopoDS::Face(anExp.Current());
    BRepTools::RemoveInternals(aFace);
    anAll.Append(aFace);
    // All but the arm between the circles.
    if (BRepClass_FaceClassifier(aFace, gp_Pnt(0.5 * (R1 + aX2 - R2), 0, 0), 1.e-7).State()
        != TopAbs_IN)
    {
      aCircles.Append(aFace);
    }
  }
  ASSERT_EQ(anAll.Size(), 5);
  ASSERT_EQ(aCircles.Size(), 4);

  // Pieces fused level by level, two at a time.
  const auto aFuseInPairs = [&aFuse](NCollection_Sequence<TopoDS_Shape> theLevel) {
    while (theLevel.Size() > 1)
    {
      NCollection_Sequence<TopoDS_Shape> aNext;
      for (int anIndex = 1; anIndex <= theLevel.Size(); anIndex += 2)
      {
        aNext.Append(anIndex < theLevel.Size() ? aFuse(theLevel(anIndex), theLevel(anIndex + 1))
                                               : theLevel(anIndex));
      }
      theLevel = aNext;
    }
    return theLevel(1);
  };
  const TopoDS_Shape                       aPlate  = aFuseInPairs(aPrism(anAll, aH));
  const NCollection_Sequence<TopoDS_Shape> aBosses = aPrism(aCircles, aHB);
  ASSERT_EQ(aBosses.Size(), 4);

  struct Case
  {
    const char* Order; // the plate (0) and the bosses' pieces (1 to 4), in the order they are fused
    bool        IsSeamAlong;
  };

  for (const Case& aCase : {Case{"01234", true}, Case{"02341", false}})
  {
    SCOPED_TRACE(aCase.Order);
    NCollection_Sequence<TopoDS_Shape> aPieces;
    for (const char* aChar = aCase.Order; *aChar != 0; ++aChar)
    {
      aPieces.Append(*aChar == '0' ? aPlate : aBosses(*aChar - '0'));
    }
    const TopoDS_Shape aSolid = aFuseInPairs(aPieces);
    ASSERT_TRUE(BRepCheck_Analyzer(aSolid).IsValid());

    // The R39.84 boss's arc at the arm's top, and its sewing edge at the arc's +y corner.
    const gp_Pnt aCorner(aX2 - std::sqrt(R2 * R2 - aW * aW), aW, aH);
    TopoDS_Edge  anArc;
    bool         isSeamAlong = false, isClosingEdgeAtCorner = false;
    NCollection_IndexedMap<TopoDS_Shape, TopTools_ShapeMapHasher> aSolidEdges;
    TopExp::MapShapes(aSolid, TopAbs_EDGE, aSolidEdges);
    NCollection_IndexedDataMap<TopoDS_Shape,
                               NCollection_List<TopoDS_Shape>,
                               TopTools_ShapeMapHasher>
      anEdgeFaces;
    TopExp::MapShapesAndAncestors(aSolid, TopAbs_EDGE, TopAbs_FACE, anEdgeFaces);
    for (int anIndex = 1; anIndex <= aSolidEdges.Extent(); ++anIndex)
    {
      const TopoDS_Edge& anEdge = TopoDS::Edge(aSolidEdges(anIndex));
      BRepAdaptor_Curve  aCurve(anEdge);
      const gp_Pnt       aFirst = aCurve.Value(aCurve.FirstParameter());
      const gp_Pnt       aLast  = aCurve.Value(aCurve.LastParameter());
      const gp_Pnt aMid = aCurve.Value(0.5 * (aCurve.FirstParameter() + aCurve.LastParameter()));
      const NCollection_List<TopoDS_Shape>& aFacesOfEdge = anEdgeFaces.FindFromKey(anEdge);
      const bool                            isSewing =
        aFacesOfEdge.Size() == 2 && aFacesOfEdge.First().IsSame(aFacesOfEdge.Last());
      const bool isAtCorner = aFirst.Distance(aCorner) < 1.e-6 || aLast.Distance(aCorner) < 1.e-6;
      if (isSewing && isAtCorner)
      {
        (aCurve.GetType() == GeomAbs_Line ? isSeamAlong : isClosingEdgeAtCorner) = true;
      }
      if (aCurve.GetType() == GeomAbs_Circle && !isSewing
          && std::abs(aCurve.Circle().Radius() - R2) < 1.e-6 && std::abs(aMid.Z() - aH) < 1.e-6
          && aMid.X() < aX2)
      {
        anArc = anEdge;
      }
    }
    ASSERT_FALSE(anArc.IsNull());
    // The layout the fuse order is meant to give.
    EXPECT_EQ(isSeamAlong, aCase.IsSeamAlong);
    EXPECT_EQ(isClosingEdgeAtCorner, !aCase.IsSeamAlong);

    GProp_GProps aBefore;
    BRepGProp::VolumeProperties(aSolid, aBefore, 1.e-7);
    BRepFilletAPI_MakeFillet aFillet(aSolid);
    aFillet.Add(11.31318695020745, anArc);
    ASSERT_NO_THROW(aFillet.Build());
    ASSERT_TRUE(aFillet.IsDone());
  { const TopoDS_Shape& r = aFillet.Shape();
    bool v = BRepCheck_Analyzer(r).IsValid();
    BRepBuilderAPI_Copy cp(r); BRepLib::SameParameter(cp.Shape(), Precision::Confusion(), true);
    bool v2 = BRepCheck_Analyzer(cp.Shape()).IsValid();
    std::printf("  FIRST fillet: BRepCheck valid=%d, valid after SameParameter on a copy=%d\n", (int)v, (int)v2); if (!v) { diag(r);
      { ShapeFix_Shape sf(r); sf.Perform(); TopoDS_Shape h = sf.Shape(); bool hv = BRepCheck_Analyzer(h).IsValid();
        GProp_GProps hp; BRepGProp::VolumeProperties(h, hp, 1.e-7);
        GProp_GProps rp; BRepGProp::VolumeProperties(r, rp, 1.e-7);
        std::printf("  HEAL ShapeFix_Shape: valid=%d volume=%.3f  unhealed=%.3f  before=%.3f  added(healed)=%.3f added(unhealed)=%.3f expected 527.47\n", (int)hv, hp.Mass(), rp.Mass(), aBefore.Mass(), hp.Mass()-aBefore.Mass(), rp.Mass()-aBefore.Mass()); }
      { BRepBuilderAPI_Copy cp2(r); ShapeFix_Shape sf(cp2.Shape()); sf.SetPrecision(1e-6); sf.SetMaxTolerance(1e-3); sf.Perform(); TopoDS_Shape h = sf.Shape(); bool hv = BRepCheck_Analyzer(h).IsValid();
        GProp_GProps hp; BRepGProp::VolumeProperties(h, hp, 1.e-7);
        std::printf("  HEAL ShapeFix_Shape(prec 1e-6, maxtol 1e-3): valid=%d volume=%.3f\n", (int)hv, hp.Mass()); }
      } }
    // Along the seam the result is still invalid: the seam is not cut where the fillet meets it.
    if (!aCase.IsSeamAlong)
    {
      EXPECT_TRUE(BRepCheck_Analyzer(aFillet.Shape()).IsValid());
    }
    GProp_GProps anAfter;
    BRepGProp::VolumeProperties(aFillet.Shape(), anAfter, 1.e-7);
    EXPECT_NEAR(anAfter.Mass() - aBefore.Mass(), 527.47, 1.e-3 * 527.47);
  }
}
int main(){ seamBody(); std::printf("g_fail=%d\n", g_fail); return g_fail; }
