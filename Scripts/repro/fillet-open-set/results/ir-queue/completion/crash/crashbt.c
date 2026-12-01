// crashbt.c : print a stack trace to stderr on SIGSEGV/SIGBUS (on an alternate stack, so a stack overflow is caught too)
#include <execinfo.h>
#include <signal.h>
#include <stdlib.h>
#include <unistd.h>
static void handler(int sig, siginfo_t* info, void* ctx)
{
  (void)ctx;
  void* frames[80];
  int   n = backtrace(frames, 80);
  const char msg[] = "CRASHBT signal received, frames follow\n";
  write(2, msg, sizeof msg - 1);
  backtrace_symbols_fd(frames, n, 2);
  _exit(128 + sig);
}
__attribute__((constructor)) static void init(void)
{
  static char stack[1 << 16];
  stack_t ss = {.ss_sp = stack, .ss_size = sizeof stack, .ss_flags = 0};
  sigaltstack(&ss, 0);
  struct sigaction sa = {0};
  sa.sa_sigaction = handler;
  sa.sa_flags = SA_SIGINFO | SA_ONSTACK;
  sigemptyset(&sa.sa_mask);
  sigaction(SIGSEGV, &sa, 0);
  sigaction(SIGBUS, &sa, 0);
}
