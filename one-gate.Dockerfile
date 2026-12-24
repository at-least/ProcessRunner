FROM swift:6.4.3-trixie
# beside curl and procps the programs by which a refusal has its reader look at something, which a test runs: lsattr (e2fsprogs),
# file, man with the pages of the system's calls (man-db, manpages-dev) and fuser (psmisc)
RUN apt-get update -q && apt-get install -qy --no-install-recommends curl e2fsprogs file man-db manpages-dev procps psmisc && rm -rf /var/lib/apt/lists/*
