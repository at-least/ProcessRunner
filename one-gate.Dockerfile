FROM swift:6.4.3-trixie
RUN apt-get update -q && apt-get install -qy --no-install-recommends curl procps && rm -rf /var/lib/apt/lists/*
