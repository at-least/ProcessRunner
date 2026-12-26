#ifndef PROCESS_TABLE_H
#define PROCESS_TABLE_H

#include <stdbool.h>

#pragma clang assume_nonnull begin

/// Of a function that the signal handler calls: Swift's compiler lets a function marked `@_noLocks` call no C function
/// without this. The compiler does not read what the C function does, so the mark is this library's word, and nothing but a
/// reader holds the function to it: the function neither allocates nor takes a lock, and calls the system alone, by system
/// calls that do no more than that and by functions that POSIX lets a signal handler call. The two that call a function of a
/// `SignalReport` have the word of who gave that.
#define CALLED_BY_THE_SIGNAL_HANDLER __attribute__((swift_attr("@_noLocks")))

/// A process as it was when the table was read, one that has ended and is not yet waited for too: it may be the last to
/// name its group.
struct ProcessRow {
  int pid;
  int parent;
  int group;
  /// 1 where it has ended and is not yet waited for, else 0: also where its main thread alone has ended, as it runs on by
  /// its others.
  int hasEnded;
  /// When it started, in a unit of the system's: with `pid` it names one process, as a number is given again.
  unsigned long long started;
};

/// Fills `rows` with the system's processes, on macOS this user's alone, and gives how many it wrote, or -1 with errno where the
/// system did not give them all: on Linux they are files, and none may be left to open, for some of them alone too, as another
/// thread opens files meanwhile. EOVERFLOW is of no call to the system: there are more than `room`, which is 1 at least. On Linux one
/// more than that was read, so those that are left out, as said below, do not count. On macOS the system listed more numbers of this
/// user's processes than that, and one of them may be gone by the time that it would have been read.
///
/// Two are left out with no error: one that is gone by the time it is read (ENOENT, ESRCH), and one that the system lets this
/// user read nothing of (EACCES, EPERM), which it does for the processes of another, as with a /proc that is mounted with
/// hidepid. One that this user started is among those where its program runs with another's rights, as a set-user-ID one does.
/// Each other error of one process is an error of the whole look, as a process left out is taken for one that is gone. So is a
/// file of Linux's that does not say of a process what is asked here, which is EBADMSG and of no call to the system either.
///
/// By system calls alone, on memory of its caller's: a signal handler may call it, on any thread and at any place.
CALLED_BY_THE_SIGNAL_HANDLER int readProcessTable(struct ProcessRow *rows, int room);

#if defined(__linux__)
/// As `readProcessTable`, which gives it /proc: for a test, which makes a folder with processes that cannot be read.
int readProcessTableIn(const char *folder, struct ProcessRow *rows, int room);
#endif

/// How a child of this process ended.
struct ChildEnd {
  /// 0 while it runs, also where it is stopped (SIGSTOP, SIGTSTP) and may go on. The two after are 0 too then.
  int hasEnded;
  /// 1 where a signal ended it, also one that left a core file, else 0.
  int isBySignal;
  /// The signal, or the exit status, of which waitpid keeps the last 8 bits alone.
  int number;
};

/// Reads whether the child has ended, and how, and leaves it to be waited for, so its number stays its own. Gives 0, or
/// -1 with errno where the system refuses, as it does for a process that is no child of this one. It is in C because
/// Swift names what it reads otherwise on macOS than on Linux.
CALLED_BY_THE_SIGNAL_HANDLER int readChildEnd(int pid, struct ChildEnd *end);

// The rest is what the signal handler calls of the system beside these, each here as the system's own function has no such
// mark. No type of the system's headers is named: a public declaration of ProcessRunner that names one (siginfo_t) would take
// it from this module, which ProcessRunner imports as internal.

/// What the handler shares with the rest of this process, given before the handler is set. It is held in C, whose variables are
/// there as the process begins: Swift may make a global `Atomic` at its first use, by a call that holds a lock. Where nothing
/// was given it says so on standard error and ends this process by SIGABRT.
CALLED_BY_THE_SIGNAL_HANDLER void *sharedWithTheSignalHandler(void);
void giveToTheSignalHandler(void *shared);

/// The calling thread's errno.
CALLED_BY_THE_SIGNAL_HANDLER int errorNumber(void);
CALLED_BY_THE_SIGNAL_HANDLER void setErrorNumber(int error);

/// To each process of the group.
CALLED_BY_THE_SIGNAL_HANDLER void sendToTheGroup(int group, int signal);

/// Gives the signal its default and raises it: called in the handler of that signal, it ends this process as that returns.
CALLED_BY_THE_SIGNAL_HANDLER void raiseAtItsDefault(int signal);

/// Calls `came`, a `void (*)(int signal, bool isFirst, siginfo_t *info)` given as another type of function, with `info`, which
/// is a `siginfo_t *` or NULL. What `came` does is its caller's word, as `SignalReport` says.
CALLED_BY_THE_SIGNAL_HANDLER void callCame(
    void (*came)(void), int signal, bool isFirst, void *_Nullable info);
CALLED_BY_THE_SIGNAL_HANDLER void callProgramsSignaled(
    void (*programsSignaled)(int signal, bool isFirst), int signal, bool isFirst);

#pragma clang assume_nonnull end

#endif
