# ProcessRunner

- Two or more projects use this library, OneGate among them: a change is weighed against each, and each is told of a new
  version.
- This repository is public: no file, test or commit message names a private repository, a customer or their machines.
- It knows nothing of its users: what one of them says of a signal or of a refusal is that one's own.
- The signal handler, and `SignalReport`'s `came` and `programsSignaled`, call the system alone: they may have
  interrupted the thread that holds the lock of an allocation.
- `one-gate test` is the gate, from `one-gate.json`. A version is tagged once `one-gate test --all` passed on Linux, in
  the container of `one-gate.Dockerfile`, and on macOS.
- A tag's message says what a user has to know of the change since the tag before: what a caller sees otherwise now, and
  what it has to write.

## On macOS

What the mini alone can do: the macOS branches of the code (`#if canImport(Darwin)`, in C `#if defined(__APPLE__)`)
built and tested, by `one-gate test --all` in its checkout.
