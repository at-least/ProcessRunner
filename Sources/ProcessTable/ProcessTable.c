#if defined(__linux__)
#define _GNU_SOURCE
#endif

#include "ProcessTable.h"

#include <errno.h>
#include <signal.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

#if defined(__linux__)
#include <sys/syscall.h>
#endif

int readChildEnd(int pid, struct ChildEnd *end) {
  // left at 0 where the child still runs
  siginfo_t read = {0};
#if defined(__linux__)
  // glibc's own ends a thread that is to be cancelled, in the midst of a handler too
  long failed = syscall(SYS_waitid, P_PID, (id_t)pid, &read, WEXITED | WNOHANG | WNOWAIT, NULL);
#else
  // macOS has no public call that is none: a thread that another cancels by pthread_cancel may end in this one
  int failed = waitid(P_PID, (id_t)pid, &read, WEXITED | WNOHANG | WNOWAIT);
#endif
  if (failed != 0) return -1;
  struct ChildEnd found = {0};
  switch (read.si_code) {
  case CLD_EXITED:
  case CLD_KILLED:
  case CLD_DUMPED:
    found.hasEnded = 1;
    found.isBySignal = read.si_code != CLD_EXITED;
    found.number = read.si_status & 0xff;
    break;
  default:
    // The child runs. macOS answers for one that is stopped too, though only an end is asked for: by CLD_STOPPED, with the
    // signal that stopped it where that of an end would be, for as long as it is stopped. That is no end, as it may go on.
    break;
  }
  *end = found;
  return 0;
}

static _Atomic(void *) shared = NULL;

void giveToTheSignalHandler(void *given) { atomic_store(&shared, given); }

void *sharedWithTheSignalHandler(void) {
  void *given = atomic_load(&shared);
  if (given == NULL) {
    static const char said[] = "ProcessRunner's signal handler was set before giveToTheSignalHandler was called\n";
    write(STDERR_FILENO, said, sizeof said - 1);
    abort();
  }
  return given;
}

int errorNumber(void) { return errno; }

void setErrorNumber(int error) { errno = error; }

void sendToTheGroup(int group, int signal) { kill(-group, signal); }

void raiseAtItsDefault(int signal) {
  struct sigaction byDefault = {0};
  sigaction(signal, &byDefault, NULL);
  raise(signal);
}

void callCame(void (*came)(void), int signal, bool isFirst, void *info) {
  ((void (*)(int, bool, siginfo_t *))came)(signal, isFirst, info);
}

void callProgramsSignaled(void (*programsSignaled)(int, bool), int signal, bool isFirst) {
  programsSignaled(signal, isFirst);
}

// Of the system's error for one process, by the rule that the header gives.
static int isLeftOutFor(int error) {
  return error == ENOENT || error == ESRCH || error == EACCES || error == EPERM;
}

#if defined(__APPLE__)

#include <libproc.h>
#include <sys/proc.h>

// proc_listpids and proc_pidinfo are each one system call (proc_info) and hold no lock.
int readProcessTable(struct ProcessRow *rows, int room) {
  // the numbers alone come first, into the same memory: a row is longer than a number, so from the last to the first
  // each is read before a row is written over it
  int *numbers = (int *)rows;
  // one more than there are rows for, as the system fills what it is given and does not say that there are more. Whether one of
  // them is gone by now is not asked where they are too many: the memory has room for the numbers or for the rows, not for both
  int listed = proc_listpids(PROC_UID_ONLY, geteuid(), numbers, (room + 1) * (int)sizeof(int)) / (int)sizeof(int);
  if (listed <= 0) return -1;
  if (listed > room) {
    errno = EOVERFLOW;
    return -1;
  }
  for (int i = listed - 1; i >= 0; i--) {
    struct proc_bsdinfo info;
    int pid = numbers[i];
    struct ProcessRow row = {0};
    // 1 for one that has ended and is not yet waited for too; one left out is a row of 0, which goes below
    if (proc_pidinfo(pid, PROC_PIDTBSDINFO, 1, &info, sizeof info) == sizeof info) {
      row.pid = pid;
      row.parent = (int)info.pbi_ppid;
      row.group = (int)info.pbi_pgid;
      row.hasEnded = info.pbi_status == SZOMB;
      row.started = info.pbi_start_tvsec * 1000000 + info.pbi_start_tvusec;
    } else if (!isLeftOutFor(errno)) {
      return -1;
    }
    rows[i] = row;
  }
  int written = 0;
  for (int i = 0; i < listed; i++) {
    if (rows[i].pid != 0) rows[written++] = rows[i];
  }
  return written;
}

#else

#include <dirent.h>
#include <fcntl.h>
#include <string.h>
#include <sys/syscall.h>

// The system calls themselves here and below: opendir allocates, readdir takes a lock, and glibc's open, read and close
// end a thread that is to be cancelled, in the midst of a handler too.
static int openToRead(int folder, const char *path, int flags) {
  return (int)syscall(SYS_openat, folder, path, O_RDONLY | O_CLOEXEC | flags);
}

static int isDigit(char c) { return c >= '0' && c <= '9'; }

// The number that begins at `*at`, which is left behind it.
static unsigned long long number(const char **at) {
  unsigned long long value = 0;
  for (; isDigit(**at); (*at)++) value = value * 10 + (unsigned long long)(**at - '0');
  return value;
}

// Reads /proc/<pid>/stat: "<pid> (<name>) <state> <parent> <group> ...", the number of its threads the 20th field and the
// start the 22nd. Gives 1, or 0 where the process is left out, or -1 with errno.
static int readRow(int proc, const char *pid, struct ProcessRow *row) {
  char path[32], text[1024];
  size_t length = strlen(pid);
  if (length > sizeof path - sizeof "/stat") return 0;
  memcpy(path, pid, length);
  memcpy(path + length, "/stat", sizeof "/stat");
  int file = openToRead(proc, path, 0);
  if (file == -1) return isLeftOutFor(errno) ? 0 : -1;
  long size = syscall(SYS_read, file, text, sizeof text - 1);
  int error = errno;
  syscall(SYS_close, file);
  if (size < 0) {
    errno = error;
    return isLeftOutFor(error) ? 0 : -1;
  }
  text[size] = 0;
  // the name is any bytes, a bracket and a space too, so it ends at the last bracket
  const char *at = NULL;
  for (const char *c = text; c < text + size; c++) {
    if (*c == ')') at = c;
  }
  if (at == NULL) {
    errno = EBADMSG;
    return -1;
  }
  row->pid = (int)number(&pid);
  int field = 2;
  int isZombie = 0;
  while (*at != 0) {
    if (*at++ != ' ') continue;
    field++;
    if (field == 3) isZombie = *at == 'Z';
    if (field == 4) row->parent = (int)number(&at);
    if (field == 5) row->group = (int)number(&at);
    // the state is that of the main thread, which is Z too where that has ended and others run
    if (field == 20) row->hasEnded = isZombie && number(&at) <= 1;
    if (field == 22) {
      row->started = number(&at);
      return 1;
    }
  }
  errno = EBADMSG;
  return -1;
}

int readProcessTable(struct ProcessRow *rows, int room) { return readProcessTableIn("/proc", rows, room); }

int readProcessTableIn(const char *folder, struct ProcessRow *rows, int room) {
  int proc = openToRead(AT_FDCWD, folder, O_DIRECTORY);
  if (proc == -1) return -1;
  int written = 0;
  _Alignas(struct dirent64) char entries[4096];
  // the first error, after which nothing more is read: what was read before it is not all, and a process left out would be
  // taken for one that is gone
  int error = 0;
  long size = 1;
  while (error == 0 && size > 0) {
    size = syscall(SYS_getdents64, proc, entries, sizeof entries);
    if (size < 0) error = errno;
    for (long at = 0; error == 0 && at < size;) {
      const struct dirent64 *entry = (const struct dirent64 *)(entries + at);
      if (isDigit(entry->d_name[0])) {
        // beside the rows, as one that is left out needs no room, and one that cannot be read has an error of its own
        struct ProcessRow row = {0};
        int isRead = readRow(proc, entry->d_name, &row);
        if (isRead == -1) {
          error = errno;
        } else if (isRead == 1 && written == room) {
          error = EOVERFLOW;
        } else if (isRead == 1) {
          rows[written++] = row;
        }
      }
      at += entry->d_reclen;
    }
  }
  syscall(SYS_close, proc);
  // this process is one at least, so none could be read though no call failed: /proc is a folder that is not the system's
  if (error == 0 && written == 0) error = ESRCH;
  if (error == 0) return written;
  errno = error;
  return -1;
}

#endif
