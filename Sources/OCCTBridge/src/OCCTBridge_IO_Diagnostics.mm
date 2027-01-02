//
//  OCCTBridge_IO_Diagnostics.mm
//  OCCTSwift
//
//  Split from OCCTBridge_IO.mm (#396/#1378-follow-on): Message_Messenger/Report/Msg, UnitsAPI,
//  UnitsMethods. Public C surface unchanged; every sibling file imports the same headers this one
//  does (the shared preamble below). No symbol changes, pure file move -- see
//  Scripts/repro/396-bridge-mm-split/ for how.
//

//
//  OCCTBridge_IO.mm
//  OCCTSwift
//
//  Extracted from OCCTBridge.mm, issue #99.
//
//  File I/O surface: STEP / IGES / STL / BREP / OBJ writers and the matching
//  importers. Plus the import-progress + cancellation channel from v0.168.0
//  / v0.169.0 (issue #98), since those entry points share readers/writers
//  with the synchronous variants.
//
//  Public C surface unchanged. No symbol changes: a pure file move.
//

#import "../include/OCCTBridge.h"
#import "OCCTBridge_Internal.h"

// === Area-specific OCCT headers ===

#include <Standard_ErrorHandler.hxx> // OCC_CATCH_SIGNALS (#175)
#include <STEPControl_Reader.hxx>
#include <STEPControl_Writer.hxx>
#include <STEPControl_StepModelType.hxx>
#include <STEPCAFControl_Reader.hxx>
#include <STEPCAFControl_Writer.hxx>
#include <IGESControl_Reader.hxx>
#include <IGESControl_Writer.hxx>
#include <Interface_Static.hxx>
#include <IFSelect_ReturnStatus.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepBuilderAPI_Sewing.hxx>
#include <BRepBuilderAPI_MakeSolid.hxx>
#include <ShapeFix_Shape.hxx>
#include <ShapeExtend.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Shell.hxx>
#include <Message_ProgressIndicator.hxx>
#include <Message_ProgressScope.hxx>
#include <Message_ProgressRange.hxx>
#include <GeomTools_CurveSet.hxx>
#include <GeomTools_Curve2dSet.hxx>
#include <GeomTools_SurfaceSet.hxx>
#include <VrmlAPI_Writer.hxx>
#include <VrmlAPI_RepresentationOfShape.hxx>
#include <UnitsAPI.hxx>
#include <UnitsAPI_SystemUnits.hxx>
#include <BinTools.hxx>
#include <BinTools_ShapeReader.hxx>
#include <BinTools_ShapeWriter.hxx>
#include <Message.hxx>
#include <Message_Messenger.hxx>
#include <Message_PrinterOStream.hxx>
#include <Message_Report.hxx>
#include <Message_Gravity.hxx>
#include <APIHeaderSection_MakeHeader.hxx>
#include <Resource_Manager.hxx>
#include <UnitsMethods.hxx>
#include <atomic>
#include <mutex>
#include <sstream>
#include <XCAFDoc_DocumentTool.hxx>
#include <TDF_LabelSequence.hxx>
#include <TDF_Label.hxx>
#include <RWObj_CafReader.hxx>
#include <RWObj_CafWriter.hxx>
#include <RWPly_CafWriter.hxx>
#include <TDocStd_Document.hxx>
#include <TDocStd_Application.hxx>
#include <BRepMesh_IncrementalMesh.hxx>
#include <IMeshTools_Parameters.hxx>
#include <StlAPI_Writer.hxx>
#include <StlAPI_Reader.hxx>
#include <BRepTools.hxx>
#include <BRep_Builder.hxx>
#include <TopoDS_Iterator.hxx>
#include <TopoDS_Compound.hxx>

// Additional includes gathered from throughout the original file (#396/#1378-follow-on):
#include <StepTidy_DuplicateCleaner.hxx>
#include <RWMesh_CoordinateSystemConverter.hxx>
#include <RWMesh_CoordinateSystem.hxx>
#include <OSD_Timer.hxx>
#include <OSD_MemInfo.hxx>
#include <OSD_Environment.hxx>
#include <OSD_Path.hxx>
#include <OSD_Process.hxx>
#include <OSD_File.hxx>
#include <OSD_Protection.hxx>
#include <OSD_OpenMode.hxx>
#include <OSD_Host.hxx>
#include <OSD_PerfMeter.hxx>
#include <OSD_Directory.hxx>
#include <Resource_Unicode.hxx>
#include <OSD_DirectoryIterator.hxx>
#include <OSD_FileIterator.hxx>
#include <OSD_Disk.hxx>
#include <OSD_SharedLibrary.hxx>
#include <Message_Msg.hxx>
#include <Message_MsgFile.hxx>
#include <GeomLProp_CLProps.hxx>
#include <RWGltf_CafReader.hxx>
#include <RWGltf_CafWriter.hxx>

// Shared private structs/helpers (#396/#1378-follow-on): every split file gets this identical
// block, compiled independently per TU -- see this split's own README for why.

namespace
{

class BridgeProgressIndicator : public Message_ProgressIndicator
{
public:
  BridgeProgressIndicator(const OCCTImportProgress* ctx)
      : myCtx(ctx)
  {
  }

  void Show(const Message_ProgressScope& theScope, const Standard_Boolean isForce) override
  {
    (void)isForce;
    if (!myCtx || !myCtx->onProgress)
      return;
    // GetPosition() reports global progress 0.0...1.0.
    const double fraction = GetPosition();
    const char*  name     = theScope.Name();
    myCtx->onProgress(fraction, name, myCtx->userData);
  }

  // Latches the break rather than re-asking. OCCT polls this from every scope that guards a
  // loop, and the bridge polls it again at each phase boundary, so a caller that answers
  // "cancel" once -- a one-shot flag, a Task.isCancelled read that has already been consumed --
  // used to have that answer overwritten by the next poll: the algorithm aborted, the later
  // poll said "no break", and the call handed back its half-finished result as a success.
  // The documented contract is that a single true stops the call (#525).
  Standard_Boolean UserBreak() override
  {
    if (myBroken.load(std::memory_order_relaxed))
      return Standard_True;
    if (!myCtx || !myCtx->shouldCancel)
      return Standard_False;
    if (!myCtx->shouldCancel(myCtx->userData))
      return Standard_False;
    myBroken.store(true, std::memory_order_relaxed);
    return Standard_True;
  }

  // Whether a break was ever observed, without polling the caller again. std::atomic because
  // OCCT documents UserBreak() as callable concurrently (Message_ProgressIndicator.hxx).
  bool Cancelled() const { return myBroken.load(std::memory_order_relaxed); }

  DEFINE_STANDARD_RTTI_INLINE(BridgeProgressIndicator, Message_ProgressIndicator)

private:
  const OCCTImportProgress* myCtx;
  std::atomic<bool>         myBroken{false};
};

DEFINE_STANDARD_HANDLE(BridgeProgressIndicator, Message_ProgressIndicator)

} // namespace

struct OCCTTimer
{
  OSD_Timer timer;
};

// Every OCCTOSDPath* string accessor differs only in which component it reads back, so they share
// one construction, one strdup and one failure outcome (nullptr). #499 folded the parallel
// TDocStd_PathParser family into this one; OSD_Path is the workhorse the rest of the bridge already
// uses, and it parses the cases TDocStd_PathParser::Parse() got wrong (extension-less paths,
// dotfiles inside a directory, a dot in a directory name).
namespace
{
enum class OSDPathComponent
{
  Name,
  Extension,
  Trek,
  SystemName
};

const char* osdPathComponent(const char* path, OSDPathComponent which)
{
  try
  {
    TCollection_AsciiString apath(path);
    OSD_Path                p(apath);
    TCollection_AsciiString result;
    switch (which)
    {
      case OSDPathComponent::Name:
        result = p.Name();
        break;
      case OSDPathComponent::Extension:
        result = p.Extension();
        break;
      case OSDPathComponent::Trek:
        result = p.Trek();
        break;
      case OSDPathComponent::SystemName:
        p.SystemName(result);
        break;
    }
    return strdup(result.ToCString());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}
} // namespace

struct OCCTOSDFile
{
  OSD_File file;

  OCCTOSDFile() {}

  explicit OCCTOSDFile(const OSD_Path& path)
      : file(path)
  {
  }
};

struct OCCTStepHeader
{
  APIHeaderSection_MakeHeader header;

  OCCTStepHeader(const char* filename)
      : header(0)
  {
    header.Init(filename);
  }
};

struct OCCTResourceManager
{
  Handle(Resource_Manager) mgr;
};

struct OCCTPerfMeter
{
  OSD_PerfMeter meter;
};

struct OCCTSharedLib
{
  OSD_SharedLibrary lib;

  OCCTSharedLib(const char* name)
      : lib(name)
  {
  }
};

double OCCTUnitsAnyToAny(double value, const char* fromUnit, const char* toUnit)
{
  try
  {
    return UnitsAPI::AnyToAny(value, fromUnit, toUnit);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0.0;
  }
}

double OCCTUnitsAnyToSI(double value, const char* unit)
{
  try
  {
    return UnitsAPI::AnyToSI(value, unit);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0.0;
  }
}

double OCCTUnitsAnyFromSI(double value, const char* unit)
{
  try
  {
    return UnitsAPI::AnyFromSI(value, unit);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0.0;
  }
}

double OCCTUnitsAnyToLS(double value, const char* unit)
{
  try
  {
    return UnitsAPI::AnyToLS(value, unit);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0.0;
  }
}

double OCCTUnitsAnyFromLS(double value, const char* unit)
{
  try
  {
    return UnitsAPI::AnyFromLS(value, unit);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0.0;
  }
}

void OCCTUnitsSetLocalSystem(int system)
{
  try
  {
    UnitsAPI::SetLocalSystem(static_cast<UnitsAPI_SystemUnits>(system));
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

int OCCTUnitsGetLocalSystem()
{
  try
  {
    return static_cast<int>(UnitsAPI::LocalSystem());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

OCCTMessengerRef OCCTMessengerCreate()
{
  try
  {
    Handle(Message_Messenger) msg = new Message_Messenger();
    if (msg.IsNull())
      return nullptr;
    // #2952: record the borrow, so OCCTMessengerRelease can tell a release it owes from one it
    // does not. BEFORE the IncrementRefCounter it is made of, because it throws
    // Standard_ProgramError on an address already registered the way Standard_Transient::This()
    // throws on a zero count, and This() throws before any reference is taken; throwing after the
    // increment would leave the Handle unwinding to one rather than zero and strand the object.
    // IncrementRefCounter is noexcept, so nothing can throw in between. OCCTBridge_Internal.h
    // carries the OCCT sources this follows.
    occtBorrowRegister(msg.get());
    msg->IncrementRefCounter();
    return msg.get();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

void OCCTMessengerRelease(OCCTMessengerRef messenger)
{
  // #2952: give back a reference this bridge actually took, and nothing else. A null, a second
  // release of the same pointer, or a pointer OCCTMessengerCreate never returned is refused here
  // and counted by OCCTBridgeRefusedReleaseCount. `_Nonnull` on the declaration is a promise the
  // compiler does not enforce, and OCCTBridge is reachable to a consumer (#967), so the null
  // does arrive. Unlike OCCTTObjApplicationRelease (#2897) there is no process-wide static
  // holding a reference to absorb an over-release: the first release already drops the count to
  // zero and destroys, so a second one reads the reference count out of freed memory and may
  // free the block again. This one guard covers both cases because a null is never registered.
  if (!occtBorrowGiveBack(messenger))
    return;

  try
  {
    auto* m = static_cast<Message_Messenger*>(messenger);
    // Exactly opencascade::handle::EndScope (Standard_Handle.hxx:389-394), which is the kernel's
    // only caller of DecrementRefCounter: use the value the decrement returns, and call the
    // virtual Delete(). This used to re-read with GetRefCount() and call `delete`; see
    // OCCTBridge_Internal.h for what the separate relaxed read costs.
    if (m->DecrementRefCounter() == 0)
      m->Delete();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

int OCCTMessengerPrinterCount(OCCTMessengerRef messenger)
{
  try
  {
    auto* m = static_cast<Message_Messenger*>(messenger);
    return static_cast<int>(m->Printers().Size());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

void OCCTMessengerSend(OCCTMessengerRef messenger, const char* message, int gravity)
{
  try
  {
    auto*           m = static_cast<Message_Messenger*>(messenger);
    Message_Gravity g = static_cast<Message_Gravity>(gravity);
    m->Send(TCollection_AsciiString(message), g);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

bool OCCTMessengerAddFilePrinter(OCCTMessengerRef messenger, const char* filePath, int gravity)
{
  try
  {
    auto*                          m       = static_cast<Message_Messenger*>(messenger);
    Message_Gravity                g       = static_cast<Message_Gravity>(gravity);
    Handle(Message_PrinterOStream) printer = new Message_PrinterOStream(filePath, false, g);
    return m->AddPrinter(printer);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

void OCCTMessengerRemoveAllPrinters(OCCTMessengerRef messenger)
{
  try
  {
    auto* m = static_cast<Message_Messenger*>(messenger);
    // Remove by type: remove all Standard_Transient printers
    Handle(Standard_Type) printerType = STANDARD_TYPE(Message_Printer);
    m->RemovePrinters(printerType);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

// MARK: - Message::DefaultMessenger() capture (#3021)
//
// Everything above acts on a messenger the caller created. OCCT itself prints through a different
// object, the one static Message::DefaultMessenger(), and nothing here reached it, so OCCT's own
// output landed in whatever transcript the process was writing. An expected
// `**** ERR StepFile : Undefined Parsing` from a deliberately malformed file and a genuine kernel
// complaint are then the same red text on the same stream, which is #3021: a passing run reads as a
// failing one, and a real error has nothing to distinguish it from an expected one. A capture
// collects that output instead, so a scope whose expected OCCT output is known can assert on it
// rather than merely silencing it.
//
// THE MESSENGER'S PRINTER LIST IS WRITTEN ONCE, WHEN THE IMAGE LOADS, AND NOT AGAIN (#3567).
// Message_Messenger::Send walks that list with no lock, on whichever thread is printing
// (Message_Messenger.cxx), and a capture used to clear the list, attach its own printer, and at the
// end remove and destroy it. A STEP export flushing its statistics on another thread was then
// walking freed nodes and calling a destroyed printer: a SIGSEGV in 21 of 22 runs of a two-thread
// loop. The valid export that failed with IFSelect_RetFail beside a capturing test suite is the
// same fault, caught: OCCT's signal handler turned it into an exception inside
// XSControl_TransferWriter::TransferWriteShape, which printed "TransferWriteShape, EXCEPTION :
// SIGSEGV" into the capture and returned IFSelect_RetFail (9 of 28 runs of the IO test bundle).
// igesMutex() does not help, since the capture never held it and OCCT prints from far more than
// data exchange.
//
// So the list holds one printer this bridge owns, the relay, for the life of the process, and the
// printers that were there move behind it. Outside a capture the relay hands each message to them
// as it came; inside one it accumulates the text. Beginning and ending a capture change a flag
// under the state's mutex, which the relay takes for every message, and nothing OCCT reads without
// a lock is written after load.

namespace
{

// 1 MiB. Past this the capture stops appending and says so once, in the text itself: a capture left
// running across a large import would otherwise grow without bound, and a silent truncation would
// be worse than a bounded one.
const size_t THE_MESSENGER_CAPTURE_LIMIT = 1024 * 1024;
const char*  THE_MESSENGER_CAPTURE_TRUNCATED =
  "[OCCTSwift: messenger capture truncated at 1048576 bytes]\n";

// The capture's state, and the printers OCCT's output goes to outside a capture.
//
// PROCESS-WIDE and not thread-local, unlike the diagnostics ring in OCCTBridge.mm, because
// Message::DefaultMessenger() is one static object every OCCT translation unit prints through, and
// because a reader such as Transfer_ProcessForFinder::SetMessenger copies that handle rather than
// its printers. A thread-local buffer would collect whatever the printing thread happened to be.
//
// RECURSIVE, deliberately. occtRecordCaughtException's logging tail sends to this same messenger,
// so a diagnostic raised while the lock is held re-enters the relay on the same thread; a plain
// std::mutex deadlocks there and a recursive one records both lines.
struct OCCTMessengerCaptureState
{
  std::recursive_mutex                          mutex;
  bool                                          active    = false;
  bool                                          truncated = false;
  std::string                                   text;
  Handle(Message_Printer)                       relay;
  NCollection_Sequence<Handle(Message_Printer)> host;
};

// Never destroyed: the relay stays attached until the process ends, and a thread that prints while
// static destructors run would otherwise lock a mutex that is gone.
OCCTMessengerCaptureState& occtMessengerCaptureState()
{
  static OCCTMessengerCaptureState* THE_STATE = new OCCTMessengerCaptureState();
  return *THE_STATE;
}

// The one printer Message::DefaultMessenger() holds. Every overload Message_Printer declares is
// forwarded as it arrived, so a host printer that treats a stream or an object differently from a
// string (Message_PrinterToReport does) still gets the form OCCT sent.
class OCCTMessengerRelayPrinter : public Message_Printer
{
  DEFINE_STANDARD_RTTI_INLINE(OCCTMessengerRelayPrinter, Message_Printer)

public:
  // Nothing is dropped here: each host printer filters on its own trace level, and the capture on
  // the level OCCT's default printer has.
  OCCTMessengerRelayPrinter() { myTraceLevel = Message_Trace; }

  void Send(const TCollection_ExtendedString& theString,
            const Message_Gravity             theGravity) const override
  {
    OCCTMessengerCaptureState&            aState = occtMessengerCaptureState();
    std::lock_guard<std::recursive_mutex> aLock(aState.mutex);
    if (aState.active)
      Message_Printer::Send(theString, theGravity);
    else
      for (int index = 1; index <= aState.host.Size(); ++index)
        aState.host.Value(index)->Send(theString, theGravity);
  }

  void Send(const char* const theString, const Message_Gravity theGravity) const override
  {
    OCCTMessengerCaptureState&            aState = occtMessengerCaptureState();
    std::lock_guard<std::recursive_mutex> aLock(aState.mutex);
    if (aState.active)
      Message_Printer::Send(theString, theGravity);
    else
      for (int index = 1; index <= aState.host.Size(); ++index)
        aState.host.Value(index)->Send(theString, theGravity);
  }

  void Send(const TCollection_AsciiString& theString,
            const Message_Gravity          theGravity) const override
  {
    send(theString, theGravity);
  }

  void SendStringStream(const Standard_SStream& theStream,
                        const Message_Gravity   theGravity) const override
  {
    OCCTMessengerCaptureState&            aState = occtMessengerCaptureState();
    std::lock_guard<std::recursive_mutex> aLock(aState.mutex);
    if (aState.active)
      Message_Printer::SendStringStream(theStream, theGravity);
    else
      for (int index = 1; index <= aState.host.Size(); ++index)
        aState.host.Value(index)->SendStringStream(theStream, theGravity);
  }

  void SendObject(const Handle(Standard_Transient)& theObject,
                  const Message_Gravity             theGravity) const override
  {
    OCCTMessengerCaptureState&            aState = occtMessengerCaptureState();
    std::lock_guard<std::recursive_mutex> aLock(aState.mutex);
    if (aState.active)
      Message_Printer::SendObject(theObject, theGravity);
    else
      for (int index = 1; index <= aState.host.Size(); ++index)
        aState.host.Value(index)->SendObject(theObject, theGravity);
  }

protected:
  // Where Message_Printer's own conversions of the other overloads arrive during a capture.
  void send(const TCollection_AsciiString& theString,
            const Message_Gravity          theGravity) const override
  {
    OCCTMessengerCaptureState&            aState = occtMessengerCaptureState();
    std::lock_guard<std::recursive_mutex> aLock(aState.mutex);
    if (!aState.active)
    {
      for (int index = 1; index <= aState.host.Size(); ++index)
        aState.host.Value(index)->Send(theString, theGravity);
      return;
    }

    // Message_PrinterOStream::send's own first line at its default level, so the capture holds
    // exactly what OCCT's default printer would have written and no more.
    if (theGravity < Message_Info)
      return;

    const size_t aLength = static_cast<size_t>(theString.Length());
    if (aState.text.size() + aLength + 1 > THE_MESSENGER_CAPTURE_LIMIT)
    {
      if (!aState.truncated)
      {
        aState.truncated = true;
        aState.text += THE_MESSENGER_CAPTURE_TRUNCATED;
      }
      return;
    }
    aState.text.append(theString.ToCString(), aLength);
    // Message_PrinterOStream terminates each message with a bare '\n' rather than with std::endl.
    aState.text += '\n';
  }
};

// How many printers are attached to the messenger itself, the relay not counted. Zero unless the
// host attached one to Message::DefaultMessenger() directly, which nothing in this package does.
// The caller holds theState.mutex.
int occtMessengerDirectPrinterCount(const Handle(Message_Messenger)& theMessenger,
                                    const OCCTMessengerCaptureState& theState)
{
  int count = 0;
  for (NCollection_Sequence<Handle(Message_Printer)>::Iterator anIter(theMessenger->Printers());
       anIter.More();
       anIter.Next())
  {
    if (anIter.Value() != theState.relay)
      ++count;
  }
  return count;
}

// Makes the relay the messenger's only printer and moves every other printer behind it.
//
// Writes the messenger's list only when it is not already exactly the relay, so after the call at
// load this is a read. It writes again only if the host attached a printer to the messenger
// directly, or removed the relay, and that write is as unsynchronised with a printing thread as the
// host's own was. The caller holds theState.mutex.
bool occtMessengerRelayInstall(OCCTMessengerCaptureState& theState)
{
  const Handle(Message_Messenger)& messenger = Message::DefaultMessenger();
  if (messenger.IsNull())
    return false;
  if (theState.relay.IsNull())
    theState.relay = new OCCTMessengerRelayPrinter();

  const NCollection_Sequence<Handle(Message_Printer)>& attached = messenger->Printers();
  if (attached.Size() == 1 && attached.First() == theState.relay)
    return true;

  for (NCollection_Sequence<Handle(Message_Printer)>::Iterator anIter(attached); anIter.More();
       anIter.Next())
  {
    const Handle(Message_Printer)& printer = anIter.Value();
    if (printer.IsNull() || printer == theState.relay)
      continue;
    bool known = false;
    for (int index = 1; index <= theState.host.Size() && !known; ++index)
      known = theState.host.Value(index) == printer;
    if (!known)
      theState.host.Append(printer);
  }
  messenger->ChangePrinters().Clear();
  return messenger->AddPrinter(theState.relay);
}

// Installs the relay while the image loads, before any thread of the process can be printing
// through OCCT. That is the one moment the messenger's list can be written with nothing reading it.
struct OCCTMessengerRelayAtLoad
{
  OCCTMessengerRelayAtLoad()
  {
    try
    {
      OCCTMessengerCaptureState&            aState = occtMessengerCaptureState();
      std::lock_guard<std::recursive_mutex> aLock(aState.mutex);
      occtMessengerRelayInstall(aState);
    }
    catch (...)
    {
      // Nothing to report to at load. The first capture installs it instead.
    }
  }
};

const OCCTMessengerRelayAtLoad THE_MESSENGER_RELAY_AT_LOAD;

} // namespace

bool OCCTDefaultMessengerBeginCapture()
{
  OCCTMessengerCaptureState& aState = occtMessengerCaptureState();
  try
  {
    std::lock_guard<std::recursive_mutex> aLock(aState.mutex);
    if (aState.active)
      return false;
    // A read unless the host changed the messenger's list itself since load.
    if (!occtMessengerRelayInstall(aState))
      return false;

    aState.text.clear();
    aState.truncated = false;
    aState.active    = true;
    return true;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

const char* OCCTDefaultMessengerEndCapture()
{
  OCCTMessengerCaptureState& aState = occtMessengerCaptureState();
  try
  {
    std::lock_guard<std::recursive_mutex> aLock(aState.mutex);
    if (!aState.active)
      return nullptr;
    // The relay goes back to handing messages to the host's printers. Nothing is attached or
    // detached, so a printer the host attached during the capture is where it was.
    aState.active = false;

    char* result = static_cast<char*>(malloc(aState.text.size() + 1));
    if (result != nullptr)
      memcpy(result, aState.text.c_str(), aState.text.size() + 1);
    aState.text.clear();
    aState.truncated = false;
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

bool OCCTDefaultMessengerIsCapturing()
{
  OCCTMessengerCaptureState& aState = occtMessengerCaptureState();
  try
  {
    std::lock_guard<std::recursive_mutex> aLock(aState.mutex);
    return aState.active;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

int OCCTDefaultMessengerPrinterCount()
{
  OCCTMessengerCaptureState& aState = occtMessengerCaptureState();
  try
  {
    std::lock_guard<std::recursive_mutex> aLock(aState.mutex);
    const Handle(Message_Messenger)&      messenger = Message::DefaultMessenger();
    if (messenger.IsNull())
      return 0;
    // What a message reaches: inside a capture the accumulating relay, outside it the printers
    // behind the relay, and either way any printer the host attached to the messenger directly.
    const int reached = aState.active ? 1 : static_cast<int>(aState.host.Size());
    return reached + occtMessengerDirectPrinterCount(messenger, aState);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

// MARK: - The trace level of the host's printers (#3029)
//
// Every STEP write prints a statistics block through Message::DefaultMessenger() at Message_Info,
// and nothing in the writer lets a caller turn it off: two of its four messages go through the
// writer's own Transfer_FinderProcess messenger and two are Message::SendInfo() calls inside
// IFSelect_ModelCopier and StepSelect_WorkLibrary::WriteFile, so a per-writer messenger silences
// half of it (measured in Scripts/repro/3029-step-write-statistics). OCCT's convention is that the
// host owns the default messenger: src/Draw/TKDraw/Draw/Draw_BasicCommands.cxx's `dtracelevel`
// sets the trace level of every printer on it, and a printer drops a message below its level
// (Message_Printer.hxx). These two functions are that command, and nothing more.
//
// The printers whose level is the host's are the ones behind the relay, inside a capture and
// outside it, and any the host attached to the messenger directly. The relay's own level is not
// the host's: it passes everything and lets each of those decide. The relay hands a message to the
// printers behind it under the state's mutex, which both functions hold, so a level set here is
// not read half-written by a thread that is printing.

namespace
{

// Calls theVisit with every printer whose trace level is the host's.
// The caller holds theState.mutex.
template <typename Visit>
void occtForEachHostPrinter(const Handle(Message_Messenger)& theMessenger,
                            const OCCTMessengerCaptureState& theState,
                            Visit                            theVisit)
{
  for (int index = 1; index <= theState.host.Size(); ++index)
    theVisit(theState.host.Value(index));
  for (NCollection_Sequence<Handle(Message_Printer)>::Iterator anIter(theMessenger->Printers());
       anIter.More();
       anIter.Next())
  {
    if (!anIter.Value().IsNull() && anIter.Value() != theState.relay)
      theVisit(anIter.Value());
  }
}

} // namespace

int OCCTDefaultMessengerTraceLevel()
{
  OCCTMessengerCaptureState& aState = occtMessengerCaptureState();
  try
  {
    std::lock_guard<std::recursive_mutex> aLock(aState.mutex);
    const Handle(Message_Messenger)&      messenger = Message::DefaultMessenger();
    if (messenger.IsNull())
      return -1;

    int lowest = -1;
    occtForEachHostPrinter(messenger, aState, [&lowest](const Handle(Message_Printer)& printer) {
      const int level = static_cast<int>(printer->GetTraceLevel());
      if (lowest < 0 || level < lowest)
        lowest = level;
    });
    return lowest;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1;
  }
}

int OCCTDefaultMessengerSetTraceLevel(int level)
{
  if (level < static_cast<int>(Message_Trace) || level > static_cast<int>(Message_Fail))
    return -1;

  OCCTMessengerCaptureState& aState = occtMessengerCaptureState();
  try
  {
    std::lock_guard<std::recursive_mutex> aLock(aState.mutex);
    const Handle(Message_Messenger)&      messenger = Message::DefaultMessenger();
    if (messenger.IsNull())
      return 0;

    int changed = 0;
    occtForEachHostPrinter(messenger,
                           aState,
                           [&changed, level](const Handle(Message_Printer)& printer) {
                             printer->SetTraceLevel(static_cast<Message_Gravity>(level));
                             ++changed;
                           });
    return changed;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return -1;
  }
}

OCCTReportRef OCCTReportCreate()
{
  try
  {
    Handle(Message_Report) report = new Message_Report();
    if (report.IsNull())
      return nullptr;
    // #2952: record the borrow before the reference it is made of, exactly as OCCTMessengerCreate
    // above and for the same reason; OCCTBridge_Internal.h carries the OCCT sources this follows.
    occtBorrowRegister(report.get());
    report->IncrementRefCounter();
    return report.get();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

void OCCTReportRelease(OCCTReportRef report)
{
  // #2952: the OCCTMessengerRelease guard above, for the same reasons. See OCCTBridge_Internal.h.
  if (!occtBorrowGiveBack(report))
    return;

  try
  {
    auto* r = static_cast<Message_Report*>(report);
    // opencascade::handle::EndScope (Standard_Handle.hxx:389-394), as in OCCTMessengerRelease.
    if (r->DecrementRefCounter() == 0)
      r->Delete();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTReportSetLimit(OCCTReportRef report, int limit)
{
  try
  {
    auto* r = static_cast<Message_Report*>(report);
    r->SetLimit(limit);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

int OCCTReportGetLimit(OCCTReportRef report)
{
  try
  {
    auto* r = static_cast<Message_Report*>(report);
    return r->Limit();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0;
  }
}

void OCCTReportClear(OCCTReportRef report)
{
  try
  {
    auto* r = static_cast<Message_Report*>(report);
    r->Clear();
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

void OCCTReportClearByGravity(OCCTReportRef report, int gravity)
{
  try
  {
    auto* r = static_cast<Message_Report*>(report);
    r->Clear(static_cast<Message_Gravity>(gravity));
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
  }
}

const char* OCCTReportDump(OCCTReportRef report)
{
  try
  {
    auto*              r = static_cast<Message_Report*>(report);
    std::ostringstream oss;
    r->Dump(oss);
    std::string str    = oss.str();
    char*       result = (char*)malloc(str.size() + 1);
    strcpy(result, str.c_str());
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

const char* OCCTReportDumpByGravity(OCCTReportRef report, int gravity)
{
  try
  {
    auto*              r = static_cast<Message_Report*>(report);
    std::ostringstream oss;
    r->Dump(oss, static_cast<Message_Gravity>(gravity));
    std::string str    = oss.str();
    char*       result = (char*)malloc(str.size() + 1);
    strcpy(result, str.c_str());
    return result;
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

char* OCCTMessageMsgGet(const char* key)
{
  try
  {
    Message_Msg                msg(key);
    TCollection_ExtendedString str = msg.Get();
    TCollection_AsciiString    astr(str);
    return strdup(astr.ToCString());
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}

bool OCCTMessageMsgFileLoad(const char* fileName)
{
  try
  {
    return Message_MsgFile::LoadFile(fileName);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTMessageMsgFileLoadDefault(void)
{
  try
  {
    // "CSF_XHatch" (issue #1422) was a fabricated env var name -- it appears nowhere in OCCT and
    // could never resolve. The only two real upstream "default message set" loaders are
    // ShapeExtend::Init() (CSF_SHMessage/"SHAPE", ShapeExtend.cxx) and
    // Interface_Static::Standards() (CSF_XSMessage/"XSTEP", Interface_StaticStandards.cxx).
    // ShapeExtend::Init() is the one chosen here: it does nothing but load ShapeFix diagnostic
    // messages, matching this function's own documented, narrow contract, where
    // Interface_Static::Standards() would also silently configure ~15 unrelated XSTEP read/write
    // precision/tolerance static parameters as a side effect. Both internally retry
    // Message_MsgFile::LoadFromEnv(<real env var>, <real file name>) first (matching the upstream
    // precedent's shape) and fall back to a message set compiled into the OCCT static library on
    // failure, so this reliably succeeds even though neither env var is ever set anywhere in this
    // project or by any downstream SwiftPM consumer.
    ShapeExtend::Init();
    return Message_MsgFile::HasMsg(TCollection_AsciiString("ShapeFix.FixSmallSolid.MSG0"));
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

bool OCCTMessageMsgHasMsg(const char* key)
{
  try
  {
    return Message_MsgFile::HasMsg(TCollection_AsciiString(key));
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return false;
  }
}

// MARK: - v0.116: UnitsAPI helpers
double OCCTUnitsGetLengthFactor(int32_t unit)
{
  try
  {
    return UnitsMethods::GetLengthFactorValue(unit);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0.0;
  }
}

double OCCTUnitsGetLengthUnitScale(int32_t fromUnit, int32_t toUnit)
{
  try
  {
    return UnitsMethods::GetLengthUnitScale((UnitsMethods_LengthUnit)fromUnit,
                                            (UnitsMethods_LengthUnit)toUnit);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return 0.0;
  }
}

const char* _Nullable OCCTUnitsDumpLengthUnit(int32_t unit)
{
  try
  {
    return UnitsMethods::DumpLengthUnit((UnitsMethods_LengthUnit)unit);
  }
  catch (...)
  {
    occtRecordCaughtException(__func__);
    return nullptr;
  }
}
