#ifndef SIGNALS_AT_THE_START_H
#define SIGNALS_AT_THE_START_H

// No type of the system's headers: a public declaration of ProcessRunner that names one (siginfo_t) would take it from
// this module, which ProcessRunner imports as internal.

/// As in ProcessTable.h, which says what the mark means: neither of the two modules reads the other's header.
#define CALLED_BY_THE_SIGNAL_HANDLER __attribute__((swift_attr("@_noLocks")))

/// 1 where the signal was ignored when this process began, as nohup ignores SIGHUP and a shell SIGINT and SIGQUIT for a
/// program it starts in the background, else 0: read before main, so a signal the process ignored itself is not one.
/// It reads one number, written before main.
CALLED_BY_THE_SIGNAL_HANDLER int signalWasIgnoredWhenTheProcessBegan(int signal);

/// 1 where the signal is ignored as this is called, whoever made it so, else 0.
int signalIsIgnoredNow(int signal);

/// 1 where the system keeps the end of no child of this process as this is called, else 0: where this process ignored
/// SIGCHLD itself, or handles it with SA_NOCLDWAIT, and on Linux also where it was started with SIGCHLD ignored. macOS
/// keeps the ends for one that was started so and does nothing of its own about SIGCHLD.
int endsOfProgramsAreLostNow(void);

/// The first number past the system's signals, NSIG.
int signalNumbersEnd(void);

/// Writes out what this process's standard output and its standard errors hold, and touches no other stream. It is
/// in C because on Linux each of the two is a variable of the C library's that any thread may set, and Swift 6 refuses a
/// use of it.
void flushStandardOutputAndErrors(void);

#endif
