// #3701: STEPCAFControl_Writer::writeMaterials writes the unit of a material density as
// gram^3 centimetre^2 where a mass density is gram^1 centimetre^-3.
//
// OCCT only. Builds an XCAF document holding one box with a material of density 7.85 g/cm3,
// writes it to STEP with the material mode on, prints the entities that carry the density and its
// unit, and reads the file back with STEPCAFControl_Reader to print the density OCCT recovers.
//
// Compile line and the two kernels it was run against are in run.sh.
#include <BRepPrimAPI_MakeBox.hxx>
#include <STEPCAFControl_Reader.hxx>
#include <STEPCAFControl_Writer.hxx>
#include <TCollection_HAsciiString.hxx>
#include <TDF_Label.hxx>
#include <TDocStd_Document.hxx>
#include <XCAFDoc_DocumentTool.hxx>
#include <XCAFDoc_MaterialTool.hxx>
#include <XCAFDoc_ShapeTool.hxx>

#include <fstream>
#include <iostream>
#include <string>

static bool isUnitLine(const std::string& theLine)
{
  for (const char* aKey :
       {"DERIVED_UNIT", "MASS_UNIT", "MEASURE_REPRESENTATION_ITEM", "SI_UNIT(.CENTI.,.METRE.)"})
  {
    if (theLine.find(aKey) != std::string::npos)
    {
      return true;
    }
  }
  return false;
}

int main(int theArgc, char** theArgv)
{
  const std::string aPath = theArgc > 1 ? theArgv[1] : "density.step";

  occ::handle<TDocStd_Document> aDoc = new TDocStd_Document("XmlXCAF");
  occ::handle<XCAFDoc_ShapeTool>    aShapes    = XCAFDoc_DocumentTool::ShapeTool(aDoc->Main());
  occ::handle<XCAFDoc_MaterialTool> aMaterials = XCAFDoc_DocumentTool::MaterialTool(aDoc->Main());
  const TDF_Label aLabel = aShapes->AddShape(BRepPrimAPI_MakeBox(1., 2., 3.).Shape(), false);
  aMaterials->SetMaterial(aLabel,
                          new TCollection_HAsciiString("Steel"),
                          new TCollection_HAsciiString(""),
                          7.85,
                          new TCollection_HAsciiString("density measure"),
                          new TCollection_HAsciiString("POSITIVE_RATIO_MEASURE"));

  STEPCAFControl_Writer aWriter;
  aWriter.SetMaterialMode(true);
  if (!aWriter.Transfer(aDoc, STEPControl_AsIs) || aWriter.Write(aPath.c_str()) != IFSelect_RetDone)
  {
    std::cout << "WRITE FAILED\n";
    return 2;
  }

  std::cout << "-- written\n";
  std::ifstream aFile(aPath);
  std::string   aLine, aRecord;
  while (std::getline(aFile, aLine))
  {
    // A record can run over several lines; join up to the terminating semicolon.
    aRecord += aLine;
    if (aRecord.empty() || aRecord.back() != ';')
    {
      continue;
    }
    if (isUnitLine(aRecord))
    {
      std::cout << aRecord << "\n";
    }
    aRecord.clear();
  }

  occ::handle<TDocStd_Document> aBack = new TDocStd_Document("XmlXCAF");
  STEPCAFControl_Reader          aReader;
  aReader.SetMatMode(true);
  if (aReader.ReadFile(aPath.c_str()) != IFSelect_RetDone || !aReader.Transfer(aBack))
  {
    std::cout << "READ FAILED\n";
    return 3;
  }
  occ::handle<XCAFDoc_MaterialTool> aBackMaterials =
    XCAFDoc_DocumentTool::MaterialTool(aBack->Main());
  NCollection_Sequence<TDF_Label> aMaterialLabels;
  aBackMaterials->GetMaterialLabels(aMaterialLabels);
  std::cout << "-- read back: " << aMaterialLabels.Length() << " material(s)\n";
  for (NCollection_Sequence<TDF_Label>::Iterator anIt(aMaterialLabels); anIt.More(); anIt.Next())
  {
    occ::handle<TCollection_HAsciiString> aName, aDescription, aDensName, aDensValType;
    double                                aDensity = 0.;
    if (XCAFDoc_MaterialTool::GetMaterial(anIt.Value(),
                                          aName,
                                          aDescription,
                                          aDensity,
                                          aDensName,
                                          aDensValType))
    {
      std::cout << "name=" << aName->ToCString() << " density=" << aDensity << "\n";
    }
  }
  return 0;
}
