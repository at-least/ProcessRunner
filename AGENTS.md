# ProcessRunner

- Two or more projects use this library, OneGate among them: a change is weighed against each, and each is told of a new
  version.
- This repository is public: no file, test or commit message names a private repository, a customer or their machines.
- It knows nothing of its users: what one of them says of a signal or of a refusal is that one's own.
- The signal handler, and `SignalReport`'s `came` and `passedOn`, call the system alone: they may have interrupted the
  thread that holds the lock of an allocation.
- `onegate test` is the gate, from `onegate.json`. A version is tagged once `onegate test --all` passed on Linux, in
  the container of `onegate.Dockerfile`, and on macOS.

## On macOS

What the mini alone can do: the macOS branches of the code (`#if canImport(Darwin)`, in C `#if defined(__APPLE__)`)
built and tested, by `onegate test --all` in its checkout.
