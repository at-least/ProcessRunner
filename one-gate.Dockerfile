FROM swift:6.4.3-trixie
# beside curl and procps the programs by which a refusal has its reader look at something, which a test runs: lsattr (e2fsprogs),
# file, man with the pages of the system's calls (man-db, manpages-dev) and fuser (psmisc)
RUN apt-get update -q && apt-get install -qy --no-install-recommends curl e2fsprogs file man-db manpages-dev procps psmisc && rm -rf /var/lib/apt/lists/*
# read by Tests/SharedByTheTests/CommandsOfARefusal.swift: this image is to have every program that a refusal names, so a test
# whose program is missing here fails with its name, while on another machine it is cancelled, which passes
ENV PROCESS_RUNNER_TESTS_LACK_NO_PROGRAM=1
