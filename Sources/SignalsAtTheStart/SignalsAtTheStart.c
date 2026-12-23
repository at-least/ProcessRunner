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
  return sigaction(SIGCHLD, NULL, &now) == 0 &&
         (now.sa_handler == SIG_IGN || (now.sa_flags & SA_NOCLDWAIT) != 0);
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
