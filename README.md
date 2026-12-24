> NASRevival veröffentlicht hier nur Quellcode und Bauanleitungen. RC1 beschreibt einen internen Teststand. Es stehen keine fertigen Images zum Download bereit.

# Debian + PBS für die Synology DS213j

Ein inoffizieller Port für die **DS213j mit Armada 370 und 512 MiB RAM**.
Ziel ist eine zweite, selbstständig abrufende Backup-Kopie. Ein kleiner
Flash-Kernel lädt Linux von SATA. Debian 13 armhf, der angepasste Kernel
6.12.121-ds213j2 und Proxmox Backup Server 4.2.15 laufen von Platte.
Der Start aus dem Flash ersetzt den DSM-Kernel. Andere Modelle sind ungetestet.

| Ziel | Einstieg |
|---|---|
| Installation mit Root-SSH und Rückweg | [Anleitung für Mensch und Agent](AGENTS.md) |
| PBS, Kernel und Debian selbst bauen | [Build](BUILD.md) |
| Funktionsumfang und Grenzen des Kandidaten | [Tests](TESTS.md) |
| Vor einer öffentlichen Freigabe | [Freigabe](RELEASE.md) |

## PBS für mehrere Architekturen

Der Quellstand bleibt ohne Optionen unverändert. CONFIG_ARM32=1 aktiviert den ARM-Port. CONFIG_DS213J=1 schließt diesen ein und wählt die Board-Optimierungen. Siehe [Build-Profile](https://github.com/NASRevival/proxmox-backup/tree/master/lab/arm-build). Die fertigen RC1-Binärdateien sind weiterhin ausschließlich für die DS213j bestimmt.

## Dateien für RC1

* `system.tar.zst` enthält Debian, Kernel und PBS. Vor Gebrauch personalisieren.
* `pbs-armhf.tar.zst` enthält die drei Serverprogramme, termproxy und Webdateien für den Eigenbau. Kein vollständiges Debian-Paket oder Update-Installer.
* `mtd1-kernel.uImage` ist der erste Loader. Die zugehörige DTB dient seiner Prüfung.
* `btrfs-armhf.tar` enthält optionale Werkzeuge zur Offline-Installation.
* `packages.tsv` dokumentiert Debian-Pakete. SHA256SUMS dient der Integritätskontrolle.

Die RC-Dateien sind separat vom Quellcode. Das Testlayout verwendet ext4
und 42 GiB. Ein zweites Laufwerk wird niemals automatisch formatiert.
Btrfs RAID1 ist eine eigene Entscheidung nach erfolgreicher Inbetriebnahme.
Die Weboberfläche ist anfangs über einen SSH-Tunnel erreichbar. Es gibt
weder ein Standardpasswort noch einen allgemein gültigen SSH-Schlüssel.

Kein offizielles Produkt von Synology oder Proxmox. Für diesen Port gibt
es keinen automatischen PBS- oder Board-Kernel-Updatekanal. Betreibe ihn
in einem vertrauenswürdigen Verwaltungsnetz. Halte eine andere, geprüfte
Kopie vor und teste regelmäßig eine isolierte Wiederherstellung.
