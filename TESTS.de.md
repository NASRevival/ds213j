[English](TESTS.md) · **Deutsch** · [Übersicht](README.de.md)

# Testprotokoll vom 23. Dezember 2026

## Hardware mit der vorherigen privaten Installation

Die DS213j lieferte eine vollständige Container-Sicherung aus dem lokalen
Btrfs-Mirror. Die Arbeitsstation las die beiden dynamischen Indizes,
prüfte Konfiguration und Indizes gegen das Manifest sowie die Prüfsummen
aller 593 Nutzdatenblöcke und zwei Metadatenblöcke. Nutzdatenumfang
1.393.025.830 Byte. Für diesen Test war die Sicherung unverschlüsselt.

Auf Proxmox wurde der gesplittete PXAR-Datenstrom mit pxar in einem
unprivilegierten Benutzer-Namensraum extrahiert und per pct restore mit
eigener Identität ohne Netzwerkkarte, Host-Mounts oder Autostart importiert.
Systemd, Docker und Mosquitto starteten. Der Broker antwortete über
Loopback auf MQTT CONNECT mit 20 02 00 00 und auf PINGREQ mit D0 00.
Der Testgast und seine temporären Dateien wurden entfernt. Der Quellgast
lief durch. Der Hypervisor erhielt keine NAS-Zugangsdaten.

Damit ist ein Container samt Dienst geprüft. Diese Prüfung deckt weder
alle Gäste noch verschlüsselte Sicherungen oder einen vollständigen
Disaster-Recovery-Fall ab. Sie ersetzt keinen weiteren Test des RC auf
echter Hardware. Keine Änderung des produktiven Flash für diesen RC.

## Wiederholbare Tests

* scripts/check prüft die Shell-Syntax, Archivfilter, simulierte
  Lüfter- und Tastenereignisse, Panel, RTC-Zeitpunkte und Wartungslogik.
  Die Wartungstests enthalten absichtlich simulierte Fehlerfälle.
* Der Test aus lab/ds213j-boot prüft Header, CRC, DTB und Größe des
  Loaders. Mit Docker/QEMU muss eine einzelne gültige Bootpartition
  zur SSH-Anmeldung führen. Ohne Treffer und bei doppeltem Label muss
  der generische Loader anhalten.
* Die Recovery-Variante formatiert nur eine virtuelle 256-MiB-Platte
  und liest die Testdatei nach erneutem Mount.
* Der Systemtest startet die Disk-Kernel-Stufe direkt unter QEMU.
  Er erwartet Schlüssel-Login, UID 0, drei beschreibbare Mounts, PBS,
  einen Verify-Lauf auf dem leeren Teststore und persistente Dateien
  nach dem Reboot. Die optionale RAID-Probe läuft auf Wegwerfplatten.

Für den RAID-Test zusätzlich vor dem Systemtest aus AGENTS.de.md ausführen.

```bash
mkdir "$P/debs"
tar -xf "$R/btrfs-armhf.tar" -C "$P/debs"
export BTRFS_TEST_DEBS="$P/debs"
```

Die QEMU-Tests bilden weder Synology U-Boot noch die tatsächliche
SATA-Spannungsversorgung oder den MSP430 nach.

## Ergebnis RC1

| Prüfung | Beobachtung |
|---|---|
| PBS-Patch auf festgelegtem Upstream | Alle 28 Dateien stimmen mit dem Arbeitsstand überein. Cargo check für API, Proxy und Manager unter armhf bestanden, Warnungen in BUILD.de.md. |
| Loader | 2.918.608 Byte, 30.512 Byte Reserve. SSH bei einem Treffer, korrekter Halt bei null und zwei Treffern. |
| Rettungsdisk | Root per SSH, sfdisk, mkfs.ext4 und recovery-write-ok. |
| Personalisiertes System | operator mit sudo und root per Schlüssel, ext4-Mounts rw, aktiver Swap, SMART-Werkzeuge, PBS Verify mit TASK OK. |
| Neustart | reboot-write-read-ok für Root, Loader und Datastore. |
| Zwei zusätzliche Testplatten | Daten, Metadaten und System unter RAID1, Scrub ohne Fehler. btrfs-reboot-ok und alle fünf Fehlerzähler je Platte null. |
| Archivprüfung | System und PBS bestanden. Die Prüfung umfasst die komprimierten Boot-Initramfs. |

Der virtuelle Scrub umfasste nur 288 KiB. Dieser Test prüft die Funktion,
nicht den Durchsatz einer produktiven Spiegelung.
