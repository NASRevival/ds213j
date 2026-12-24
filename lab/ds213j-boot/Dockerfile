FROM debian:trixie-slim
RUN dpkg --add-architecture armhf && apt-get update && \
    apt-get install -y --no-install-recommends bc bison build-essential cpio device-tree-compiler \
      e2fsprogs fdisk flex gcc-arm-linux-gnueabihf libelf-dev libssl-dev linux-source-6.12 \
      python3 qemu-system-arm u-boot-tools xz-utils ca-certificates \
      libc6:armhf libfdt1:armhf liblzma5:armhf zlib1g:armhf libzstd1:armhf && \
    mkdir -p /opt/armhf /opt/linux && cd /tmp && apt-get download busybox-static:armhf kexec-tools:armhf && \
    for deb in ./*.deb; do dpkg-deb -x "$deb" /opt/armhf; done && \
    rm -f /tmp/*.deb && tar -xf /usr/src/linux-source-6.12.tar.xz --strip-components=1 -C /opt/linux && \
    rm -rf /var/lib/apt/lists/*
WORKDIR /recipe
# The disk probe boots the ordinary non-LPAE Debian armmp kernel.
RUN apt-get update && cd /tmp && \
    kernel=$(apt-cache depends linux-image-armmp:armhf | sed -n 's/^ *Depends: //p' | head -1) && \
    apt-get download "${kernel%:armhf}:armhf" && mkdir -p /opt/disk-kernel && \
    dpkg-deb -x ./*.deb /opt/disk-kernel && rm -f /tmp/*.deb && \
    apt-get install -y --no-install-recommends kmod libc6-dev-armhf-cross && rm -rf /var/lib/apt/lists/*
RUN apt-get update && cd /tmp && apt-get download dropbear-bin:armhf && \
    dpkg-deb -x ./*.deb /opt/armhf && rm -f /tmp/*.deb && \
    apt-get install -y --no-install-recommends dropbear-bin openssh-client \
      libcrypt1:armhf libtomcrypt1:armhf libtommath1:armhf && rm -rf /var/lib/apt/lists/*
ARG BUILD_UID=1000
RUN if ! getent passwd "$BUILD_UID" >/dev/null; then useradd -M -u "$BUILD_UID" builder; fi
