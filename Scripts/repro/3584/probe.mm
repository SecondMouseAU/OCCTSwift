// #3584: what a fault does to the process once the bridge has installed OCCT's signal handlers.
//
// Links the bridge's own OCCTBridge.mm, so `bridge` runs the shipped occtEnsureSignals() and
// `direct` runs what it did before #3584, one call to OSD::SetSignal(false). One process per case,
// because most of them end it. Built with -DOCC_CONVERT_SIGNALS (run.sh), so an OCC_CATCH_SIGNALS
// written here registers a handler, as one in an OCCT translation unit does.
//
// SIGINT, SIGHUP and SIGQUIT are cases too: `raise-hup`, `host-handler-int` and `host-ignores-quit`
// name the signal by their last word.
//
// Usage: probe <direct|bridge> <case> [fixture.brep]

#include <BRepCheck_Analyzer.hxx>
#include <BRepTools.hxx>
#include <BRep_Builder.hxx>
#include <OSD.hxx>
#include <OSD_ThreadPool.hxx>
#include <Standard_ErrorHandler.hxx>
#include <Standard_Failure.hxx>
#include <TopoDS_Shape.hxx>

#include <atomic>
#include <csetjmp>
#include <csignal>
#include <cstdio>
#include <cstring>
#include <dispatch/dispatch.h>
#include <pthread.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <unistd.h>

// Declared in Sources/OCCTBridge/src/OCCTBridge_Internal.h.
void occtEnsureSignals();

namespace
{

bool theUseBridge = false;

void install()
{
  if (theUseBridge)
    occtEnsureSignals();
  else
    OSD::SetSignal(false);
}

// Out of line and through volatile pointers, so -O0 keeps each access.
int readAt(uintptr_t theAddress)
{
  return *reinterpret_cast<volatile int*>(theAddress);
}

void callNull()
{
  void (*volatile aFunction)() = nullptr;
  aFunction();
}

void writeReadOnly()
{
  char* aPage =
    static_cast<char*>(mmap(nullptr, 16384, PROT_READ, MAP_ANON | MAP_PRIVATE, -1, 0));
  *reinterpret_cast<volatile char*>(aPage) = 1;
}

void undefinedInstruction()
{
  __asm__ volatile(".long 0x00000000");
}

// Runs theFault inside a try block with a registered handler and reports what came out.
template <typename Fault>
bool convertsInsideTry(Fault theFault)
{
  try
  {
    OCC_CATCH_SIGNALS
    theFault();
  }
  catch (Standard_Failure const& theFailure)
  {
    std::printf("  caught %s: %s\n", theFailure.ExceptionType(), theFailure.what());
    return true;
  }
  std::printf("  no exception\n");
  return false;
}

void hostHandler(int theSignal, siginfo_t* theInfo, void*)
{
  char      aLine[96];
  const int aLength = std::snprintf(aLine,
                                    sizeof aLine,
                                    "  host handler: signal %d, address %p\n",
                                    theSignal,
                                    theInfo->si_addr);
  write(STDOUT_FILENO, aLine, static_cast<size_t>(aLength));
  // The address shows this is the original fault: a signal sent again carries none.
  _exit(theInfo->si_addr == reinterpret_cast<void*>(0x10) ? 42 : 44);
}

sigjmp_buf            theHostRecovery;
volatile sig_atomic_t theHostRecoveries = 0;

void recoveringHandler(int, siginfo_t*, void*)
{
  ++theHostRecoveries;
  siglongjmp(theHostRecovery, 1);
}

void installHost(void (*theHandler)(int, siginfo_t*, void*))
{
  struct sigaction anAction;
  std::memset(&anAction, 0, sizeof anAction);
  anAction.sa_sigaction = theHandler;
  anAction.sa_flags     = SA_SIGINFO;
  sigaction(SIGSEGV, &anAction, nullptr);
  sigaction(SIGBUS, &anAction, nullptr);
}

// The signal a case names by its last word, when it is one of the three that OCCT's handlers take
// without being faults. 0 for any other case.
int requestSignalOf(const char* theCase)
{
  const char* aWord = std::strrchr(theCase, '-');
  if (aWord == nullptr)
    return 0;
  ++aWord;
  if (std::strcmp(aWord, "hup") == 0)
    return SIGHUP;
  if (std::strcmp(aWord, "int") == 0)
    return SIGINT;
  if (std::strcmp(aWord, "quit") == 0)
    return SIGQUIT;
  return 0;
}

void requestHandler(int)
{
  _exit(42);
}

std::atomic<bool> theOtherThreadIsInTry{false};

void* sitInsideTry(void*)
{
  try
  {
    OCC_CATCH_SIGNALS
    theOtherThreadIsInTry = true;
    for (;;)
      pause();
  }
  catch (Standard_Failure const&)
  {
    std::printf("  the OTHER thread caught the fault\n");
  }
  return nullptr;
}

struct FaultingJob
{
  void operator()(int, int theIndex) const
  {
    if (theIndex == 50)
      readAt(0);
  }
};

} // namespace

int main(int argc, char** argv)
{
  if (argc < 3)
  {
    std::printf("usage: probe <direct|bridge> <case> [fixture.brep]\n");
    return 2;
  }
  setvbuf(stdout, nullptr, _IONBF, 0);
  theUseBridge     = std::strcmp(argv[1], "bridge") == 0;
  const char* aCase = argv[2];
  const auto  is    = [aCase](const char* theName) { return std::strcmp(aCase, theName) == 0; };
  const auto  startsWith = [aCase](const char* thePrefix)
  { return std::strncmp(aCase, thePrefix, std::strlen(thePrefix)) == 0; };
  const int aRequest = requestSignalOf(aCase);

  // A case that spins rather than ending is a result too: exit 142 instead of a hang.
  alarm(20);

  // The host's own handlers, in place before the bridge's first call.
  if (is("host-handler") || is("host-handler-try"))
    installHost(hostHandler);
  else if (is("host-recovers"))
    installHost(recoveringHandler);
  else if (is("host-ignores-fault") || is("host-ignores-raise"))
    signal(SIGSEGV, SIG_IGN);
  else if (aRequest != 0 && startsWith("host-handler-"))
    signal(aRequest, requestHandler);
  else if (aRequest != 0 && startsWith("host-ignores-"))
    signal(aRequest, SIG_IGN);
  else if (aRequest != 0 && startsWith("raise-"))
    signal(aRequest, SIG_DFL); // not whatever the shell left, which is SIG_IGN for a background job

  install();

  // --- a fault with no OCCT handler on the thread ---
  if (is("null-read"))
    readAt(0);
  else if (is("null-call"))
    callNull();
  else if (is("readonly-write"))
    writeReadOnly();
  else if (is("undefined-instruction"))
    undefinedInstruction();
  else if (is("raise-segv"))
    raise(SIGSEGV);
  else if (is("kill-bus"))
  {
    kill(getpid(), SIGBUS);
    sleep(1);
  }
  else if (is("raise-fpe"))
    raise(SIGFPE);
  else if (is("bad-syscall"))
  {
    syscall(9999);
    sleep(1);
  }
  else if (is("raise-on-gcd-thread"))
  {
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
      raise(SIGSEGV);
      sleep(1);
      _exit(3);
    });
    for (;;)
      pause();
  }
  else if (is("fault-while-another-thread-is-in-try"))
  {
    pthread_t aThread;
    pthread_create(&aThread, nullptr, sitInsideTry, nullptr);
    while (!theOtherThreadIsInTry)
      usleep(1000);
    readAt(0);
  }

  // --- a fault inside a try block with a handler ---
  else if (is("try-null-read"))
    return convertsInsideTry([] { readAt(0); }) ? 0 : 5;
  else if (is("try-readonly-write"))
    return convertsInsideTry([] { writeReadOnly(); }) ? 0 : 5;
  else if (is("try-raise-segv"))
    return convertsInsideTry([] { raise(SIGSEGV); }) ? 0 : 5;
  else if (is("try-twice-then-outside"))
  {
    if (!convertsInsideTry([] { readAt(0); }) || !convertsInsideTry([] { readAt(0); }))
      return 5;
    readAt(0);
  }
  else if (is("kernel-try"))
  {
    // #2746's fault, inside BRepCheck_Analyzer's own OCC_CATCH_SIGNALS: an OCCT fault in an OCCT
    // try block, from the shipped kernel.
    TopoDS_Shape aShape;
    BRep_Builder aBuilder;
    if (argc < 4 || !BRepTools::Read(aShape, argv[3], aBuilder) || aShape.IsNull())
      return 2;
    for (int i = 0; i < 2; ++i)
    {
      BRepCheck_Analyzer anAnalyzer(aShape, true);
      std::printf("  survived, IsValid() = %d\n", static_cast<int>(anAnalyzer.IsValid()));
    }
    return 0;
  }
  else if (is("thread-pool-worker"))
  {
    // OSD_ThreadPool::performJob wraps each thread's work in OCC_CATCH_SIGNALS.
    try
    {
      OSD_ThreadPool::Launcher aLauncher(*OSD_ThreadPool::DefaultPool(), 4);
      aLauncher.Perform(0, 100, FaultingJob());
    }
    catch (Standard_Failure const& theFailure)
    {
      std::printf("  caught %s: %s\n", theFailure.ExceptionType(), theFailure.what());
      return 0;
    }
    return 5;
  }

  // --- a host that had its own action before the first bridge call ---
  else if (is("host-handler"))
    readAt(0x10);
  else if (is("host-handler-try"))
    return convertsInsideTry([] { readAt(0x10); }) ? 0 : 5;
  else if (is("host-recovers"))
  {
    for (int i = 0; i < 2; ++i)
      if (sigsetjmp(theHostRecovery, 1) == 0)
        readAt(0x10);
    std::printf("  host recovered %d times\n", static_cast<int>(theHostRecoveries));
    return theHostRecoveries == 2 ? 43 : 5;
  }
  else if (is("host-ignores-fault"))
    readAt(0);
  else if (is("host-ignores-raise"))
  {
    raise(SIGSEGV);
    return 0;
  }

  // --- SIGINT, SIGHUP and SIGQUIT: not faults, and the action the host had stays ---
  else if (aRequest != 0)
  {
    raise(aRequest);
    std::printf("  the signal did not end the process\n");
    return 0;
  }
  else
  {
    std::printf("unknown case: %s\n", aCase);
    return 2;
  }

  std::printf("  FAIL: the case returned, so no signal ended the process\n");
  return 4;
}
