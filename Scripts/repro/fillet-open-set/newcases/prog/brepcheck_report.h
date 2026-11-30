// brepcheck_report.h: what BRepCheck_Analyzer objects to, as "ShapeType:Status=count" for every distinct sub-shape and every context
// it was checked in (the part of `checkshape`'s output that says where). Header-only, shared by the occt17xx programs.
#pragma once
#include <BRepCheck_Analyzer.hxx>
#include <BRepCheck_Result.hxx>
#include <NCollection_List.hxx>
#include <NCollection_Map.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_ShapeMapHasher.hxx>
#include <map>
#include <string>

static inline std::string brepCheckSummary(const TopoDS_Shape& theShape)
{
  static const char* const THE_NAMES[] = {
    "NoError", "InvalidPointOnCurve", "InvalidPointOnCurveOnSurface", "InvalidPointOnSurface", "No3DCurve", "Multiple3DCurve",
    "Invalid3DCurve", "NoCurveOnSurface", "InvalidCurveOnSurface", "InvalidCurveOnClosedSurface", "InvalidSameRangeFlag",
    "InvalidSameParameterFlag", "InvalidDegeneratedFlag", "FreeEdge", "InvalidMultiConnexity", "InvalidRange", "EmptyWire",
    "RedundantEdge", "SelfIntersectingWire", "NoSurface", "InvalidWire", "RedundantWire", "IntersectingWires",
    "InvalidImbricationOfWires", "EmptyShell", "RedundantFace", "InvalidImbricationOfShells", "UnorientableShape", "NotClosed",
    "NotConnected", "SubshapeNotInShape", "BadOrientation", "BadOrientationOfSubshape", "InvalidPolygonOnTriangulation",
    "InvalidToleranceValue", "EnclosedRegion", "CheckFail"};
  static const TopAbs_ShapeEnum THE_TYPES[] = {TopAbs_VERTEX, TopAbs_EDGE, TopAbs_WIRE, TopAbs_FACE, TopAbs_SHELL, TopAbs_SOLID};
  static const char* const THE_TYPE_NAMES[] = {"Vertex", "Edge", "Wire", "Face", "Shell", "Solid"};
  std::map<std::string, int> aCount;
  try
  {
    BRepCheck_Analyzer anAna(theShape);
    for (int t = 0; t < 6; ++t)
    {
      NCollection_Map<TopoDS_Shape, TopTools_ShapeMapHasher> aSeen;
      for (TopExp_Explorer ex(theShape, THE_TYPES[t]); ex.More(); ex.Next())
      {
        if (!aSeen.Add(ex.Current())) continue;
        auto aRes = anAna.Result(ex.Current());
        if (aRes.IsNull()) continue;
        auto aAdd = [&](const NCollection_List<BRepCheck_Status>& theList) {
          for (NCollection_List<BRepCheck_Status>::Iterator it(theList); it.More(); it.Next())
            if (it.Value() != BRepCheck_NoError) ++aCount[std::string(THE_TYPE_NAMES[t]) + ":" + THE_NAMES[(int)it.Value()]];
        };
        aAdd(aRes->Status());
        for (aRes->InitContextIterator(); aRes->MoreShapeInContext(); aRes->NextShapeInContext()) aAdd(aRes->StatusOnShape());
      }
    }
  }
  catch (...)
  {
    return "BRepCheck_summary_threw";
  }
  std::string aOut;
  for (auto& kv : aCount) aOut += (aOut.empty() ? "" : ",") + kv.first + "=" + std::to_string(kv.second);
  return aOut.empty() ? "none" : aOut;
}
