FROM debian:13-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates linux-source-6.12=6.12.121-1 gcc-arm-linux-gnueabihf libc6-dev build-essential bc flex bison libelf-dev libssl-dev kmod cpio xz-utils zstd device-tree-compiler rsync && rm -rf /var/lib/apt/lists/*
