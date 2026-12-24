#ifndef VARIABLES_OF_THIS_PROCESS_H
#define VARIABLES_OF_THIS_PROCESS_H

#include <stddef.h>

/// The variables of this process as they are now, byte for byte and in their order: each entry with its NUL behind it, one
/// after another, `*size` bytes in all. Most are NAME=value, but whoever started this process may have given it any others.
/// The caller frees it. NULL where no memory is left.
///
/// It is in C because the C library holds them in a variable that any thread may set, and Swift 6 refuses a use of it.
char *copyOfTheVariablesOfThisProcess(size_t *size);

#endif
