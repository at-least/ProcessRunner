#include "SignalsAtTheStart.h"

#include <signal.h>
#include <stddef.h>
#include <stdio.h>

static int ignoredAtTheStart[NSIG];

int signalIsIgnoredNow(int signal) {
  struct sigaction now;
  // glibc keeps 32 and 33 for its threads, and refuses them: neither is ignored
  return sigaction(signal, NULL, &now) == 0 && now.sa_handler == SIG_IGN;
}

int endsOfProgramsAreLostNow(void) {
  struct sigaction now;
  if (sigaction(SIGCHLD, NULL, &now) != 0) return 0;
  if ((now.sa_flags & SA_NOCLDWAIT) != 0) return 1;
#if defined(__APPLE__)
  // the flag alone tells it: macOS gives it for a SIGCHLD that this process ignored itself too, and where the process was
  // started with it ignored there is no flag, and macOS keeps the ends
  return 0;
#else
  // Linux gives no flag for one that is ignored, and keeps no end then, whoever ignored it
  return now.sa_handler == SIG_IGN;
#endif
}

// Before main, as Swift has no code of a library that runs at the start: it reads, and changes nothing.
__attribute__((constructor)) static void readTheSignalsIgnoredAtTheStart(void) {
  for (int signal = 1; signal < NSIG; signal++) {
    ignoredAtTheStart[signal] = signalIsIgnoredNow(signal);
  }
}

int signalWasIgnoredWhenTheProcessBegan(int signal) {
  return signal > 0 && signal < NSIG ? ignoredAtTheStart[signal] : 0;
}

int signalNumbersEnd(void) { return NSIG; }

void flushStandardOutputAndErrors(void) {
  fflush(stdout);
  fflush(stderr);
}
