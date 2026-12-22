#ifndef PROCESS_TABLE_H
#define PROCESS_TABLE_H

/// A process as it was when the table was read, one that has ended and is not yet waited for too: it may be the last to
/// name its group.
struct ProcessRow {
  int pid;
  int parent;
  int group;
  /// When it started, in a unit of the system's: with `pid` it names one process, as a number is given again.
  unsigned long long started;
};

/// Fills `rows` with the system's processes, on macOS this user's alone, and gives how many it wrote, or -1 where the
/// system gave none: on Linux they are files, and none may be left to open. It stops at `room` rows.
///
/// By system calls alone, on memory of its caller's: a signal handler may call it, on any thread and at any place.
int readProcessTable(struct ProcessRow *rows, int room);

#endif
