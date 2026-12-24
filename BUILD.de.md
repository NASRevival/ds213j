[English](BUILD.md) · **Deutsch** · [Übersicht](README.de.md)

# Eigenbau aus den Quellen

Arbeitsstation mit Linux x86-64, Docker, Bash, Git, zstd, OpenSSH,
Python 3 und initramfs-tools-core. Alle QEMU-Aufrufe laufen in Docker.
Ausgaben enthalten zeitweise Schlüssel. Mit umask 077 arbeiten. Die
Build-Verzeichnisse dürfen keine früheren Installationen enthalten.
Debian- und Proxmox-Repositories verändern sich. Für reproduzierbare
Wiederholungen Paketspiegel, Compiler, Container-Digests und Quellstände
archivieren. Der RC ist kein Nachweis bitidentischer Neubauten.

## 1. PBS und UI

Die drei Git-Repositories als Geschwisterverzeichnisse auschecken.
Der PBS-Fork enthält die DS213j-Konfiguration und setzt die CPU-Flags.
Der Builder liefert die Docker-Toolchain. Aus dem Verzeichnis ds213j
starten und KEY vorher auf den Pfad des eigenen Ed25519-Schlüssels setzen.
Nur die öffentliche Datei wird verwendet.

```bash
set -euo pipefail
umask 077
CONFIG_DS213J=1 ../proxmox-backup/lab/arm-build/configure build/pbs
../backup-builder/build build/pbs
../backup-builder/build build/pbs test --release -p pbs-datastore --lib fixed_index::tests::test_grow_to_multiples_of_chunk_size
git clone https://git.proxmox.com/git/pve-xtermjs.git build/pbs/target/pve-xtermjs
git -C build/pbs/target/pve-xtermjs checkout --detach 57c1ad7c6937b7a6e42733c4938330866c36ba5c
../backup-builder/build build/pbs termproxy build --release
install -m 755 build/pbs/target/arm-lab/arm-unknown-linux-gnueabihf/release/proxmox-termproxy build/pbs/target/arm-lab/termproxy
scripts/inputs "$KEY.pub"
```

Die Eingaben für Debian liegen danach unter build/input. Der verwendete
PBS-Commit ist in build/pbs/lab/profile vermerkt.

## 2. Debian-Basis und Board-Kernel

1. Die [ARM-VM](https://github.com/NASRevival/backup-builder/tree/main/lab/armv7) einrichten. build/input und
   lab/ds213j-debian per SSH in die VM kopieren. Für die Beispiele heißen
   die Zielverzeichnisse /var/tmp/ds213j-input und /var/tmp/recipe.
   Bei Bedarf die virtuelle Systemplatte vorher vergrößern.
2. In /var/tmp/recipe die [Bootstrap-Schritte](lab/ds213j-debian/README.md)
   ausführen. Die Netzverbindung muss Debian trixie erreichen. Die
   fertige Installation vor dem Export nicht booten. Das exportierte
   ds213j-root.tar.zst privat auf den PC zurückkopieren.
3. Im Quellbaum vorbereiten. Nur ein armmp-Kernel darf enthalten sein.

```bash
P=$PWD/build/kernel
mkdir -p "$P"
zstd -dc ds213j-root.tar.zst > "$P/base.tar"
tar -xOf "$P/base.tar" ./boot/loader/initrd.img > "$P/initrd.img"
tar --wildcards -xOf "$P/base.tar" './boot/config-*-armmp' > "$P/config"
test -s "$P/config"
cd lab
```

Im Abschnitt [Private build](lab/ds213j-kernel/README.md) bis einschließlich
builder /recipe/assemble und dem chown-Schritt arbeiten. Der Builder nutzt
linux-source-6.12 in Version 6.12.121-1. Fehlt diese Version, einen
passenden archivierten Debian-Spiegel verwenden. Kernel, DTB und Initramfs
immer gemeinsam austauschen. Den Test mit dem personalisierten System
aus Schritt 3 ausführen. Zurück in die Projektwurzel wechseln.

## 3. Loader, Paket und Abnahme

```bash
cd ..
docker build --build-arg BUILD_UID="$(id -u)" -t pbs-ds213j-boot:local lab/ds213j-boot
mkdir build/loader
docker run --rm --network none --user "$(id -u):$(id -g)" \
  -v "$PWD/lab/ds213j-boot:/recipe:ro" -v "$PWD/build/loader:/build" \
  pbs-ds213j-boot:local bash -ec '/recipe/build.sh && /recipe/test.sh'
scripts/package "$P/out/root.tar" dist
cp build/loader/images/{mtd1-kernel.uImage,armada-370-synology-ds213j.dtb} dist/
for f in dist/*.tar.zst; do zstd -dc "$f" | python3 scripts/audit.py; done
```

Optional die [Offline-Pakete](lab/ds213j-kernel/README.md) nach der
Anleitung im Abschnitt Two-device Btrfs test im Verzeichnis lab
erstellen. Dann im Projektverzeichnis abschließen.

```bash
tar -C "$P/debs" -cf dist/btrfs-armhf.tar .
(cd dist && sha256sum -- *.tar* *.dtb *.uImage packages.tsv > SHA256SUMS)
```

Die Anleitung [AGENTS.de.md](AGENTS.de.md) ab Abschnitt 2 mit R=$PWD/dist
und einer frischen Testidentität durchlaufen. Tests und Geheimnisprüfung
vor jeder Veröffentlichung wiederholen. Keine Images aus gebooteten
Installationen erzeugen. Das Filterprogramm ist nur eine Zusatzprüfung.

## Validierung der ARM-Werkzeugkette

Eine Offline-Prüfung mit cargo check und dem arm-unknown-linux-gnueabihf
Target ist ein schneller Zwischenschritt. Sie ersetzt weder den Linker
noch einen Starttest. Der verwendete Rust-Compiler warnt bei mehreren
ARM-Feature-Flags, unter anderem vfp3d16 und hwdiv, und meldet eine
künftige Inkompatibilität in num-bigint-dig 0.8.4. Bei Toolchain-Wechsel
die generierten ARM-Instruktionen und den Start mit deaktiviertem NEON
und VFP-D32 erneut prüfen. Keine QEMU-Ausführung außerhalb von Docker.
