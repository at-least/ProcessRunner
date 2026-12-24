#ifndef PROCESS_TABLE_H
#define PROCESS_TABLE_H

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
/// system gave none: on Linux they are files, and none may be left to open, for some of them alone too, as another thread
/// opens files meanwhile. EOVERFLOW is of no call to the system: there are more than `room`, which is 1 at least.
///
/// By system calls alone, on memory of its caller's: a signal handler may call it, on any thread and at any place.
int readProcessTable(struct ProcessRow *rows, int room);

/// How a child of this process ended.
struct ChildEnd {
  /// 0 while it runs, where the two after are 0 too.
  int hasEnded;
  /// 1 where a signal ended it, also one that left a core file, else 0.
  int isBySignal;
  /// The signal, or the exit status, of which waitpid keeps the last 8 bits alone.
  int number;
};

/// Reads whether the child has ended, and how, and leaves it to be waited for, so its number stays its own. Gives 0, or
/// -1 with errno where the system refuses, as it does for a process that is no child of this one. It is in C because
/// Swift names what it reads otherwise on macOS than on Linux.
int readChildEnd(int pid, struct ChildEnd *end);

#endif
