#if defined(__linux__)
#define _GNU_SOURCE
#endif

#include "VariablesOfThisProcess.h"

#include <stdlib.h>
#include <string.h>

// Both NULL where the system has none that it gives to others.
struct LockOfTheVariables {
  void (*lock)(void);
  void (*unlock)(void);
};

#if defined(__APPLE__)

#include <crt_externs.h>
#include <dlfcn.h>

// `environ` is there for a program alone, and a dynamic library that names it is not linked: this is Apple's call for both
static char **variables(void) { return *_NSGetEnviron(); }

// setenv and unsetenv free what they replace, and hold a lock meanwhile that Foundation holds too as it reads the variables.
// No public header declares it. Where the system has none by that name, they are read without it, as they are on Linux.
static struct LockOfTheVariables lockOfTheVariables(void) {
  struct LockOfTheVariables found = {
    (void (*)(void))dlsym(RTLD_DEFAULT, "environ_lock_np"),
    (void (*)(void))dlsym(RTLD_DEFAULT, "environ_unlock_np"),
  };
  if (found.lock == NULL || found.unlock == NULL) return (struct LockOfTheVariables){NULL, NULL};
  return found;
}

#else

#include <unistd.h>

static char **variables(void) { return environ; }

static struct LockOfTheVariables lockOfTheVariables(void) { return (struct LockOfTheVariables){NULL, NULL}; }

#endif

// Writes them to `copy` as far as its `room` goes, and gives the bytes that all of them take. By no call that allocates, as
// malloc reads a variable on macOS and would wait for the lock that this thread holds.
static size_t copyTheVariables(char *copy, size_t room, struct LockOfTheVariables its) {
  size_t size = 0;
  if (its.lock != NULL) its.lock();
  // NULL after clearenv
  for (char **entry = variables(); entry != NULL && *entry != NULL; entry++) {
    size_t length = strlen(*entry) + 1;
    if (length <= room && size <= room - length) memcpy(copy + size, *entry, length);
    size += length;
  }
  if (its.unlock != NULL) its.unlock();
  return size;
}

char *copyOfTheVariablesOfThisProcess(size_t *size) {
  struct LockOfTheVariables its = lockOfTheVariables();
  size_t room = copyTheVariables(NULL, 0, its);
  while (1) {
    // of 1 byte more, as malloc may give NULL for 0
    char *copy = malloc(room + 1);
    if (copy == NULL) return NULL;
    *size = copyTheVariables(copy, room, its);
    if (*size <= room) return copy;
    // another thread has set more of them since they were measured
    room = *size;
    free(copy);
  }
}
