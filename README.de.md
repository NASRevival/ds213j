[English](README.md) · **Deutsch**

> NASRevival veröffentlicht hier nur Quellcode und Bauanleitungen. RC1 beschreibt einen internen Teststand. Es stehen keine fertigen Images zum Download bereit.

# Debian + PBS für die Synology DS213j

Ein inoffizieller Port für die **DS213j mit Armada 370 und 512 MiB RAM**.
Ziel ist eine zweite, selbstständig abrufende Backup-Kopie. Ein kleiner
Flash-Kernel lädt Linux von SATA. Debian 13 armhf, der angepasste Kernel
6.12.121-ds213j2 und Proxmox Backup Server 4.2.15 laufen von Platte.
Der Start aus dem Flash ersetzt den DSM-Kernel. Andere Modelle sind ungetestet.

| Ziel | Einstieg |
|---|---|
| Installation mit Root-SSH und Rückweg | [Anleitung für Mensch und Agent](AGENTS.de.md) |
| PBS, Kernel und Debian selbst bauen | [Build](BUILD.de.md) |
| Funktionsumfang und Grenzen des Kandidaten | [Tests](TESTS.de.md) |
| Vor einer öffentlichen Freigabe | [Freigabe](RELEASE.de.md) |

## Messwerte auf der DS213j

Die DS213j holte Sicherungen von einem zweiten PBS-Server ab. Die Werte
stammen aus erfolgreichen PBS-Aufgaben auf echter Hardware mit einem
Armada-370-Kern und 512 MiB RAM. Sie messen den Pull zwischen zwei
PBS-Servern. Ein direktes Backup von Proxmox VE kann andere Werte erreichen.

| PBS-Aufgabe | Datenmenge | Laufzeit | Durchsatz |
|---|---:|---:|---:|
| Pull ohne gleichzeitige Verifizierung | 229,39 GiB | 11 h 34 min | 5,65 MiB/s |
| Pull während der Verifizierung | 66,47 GiB | 7 h 31 min | 2,52 MiB/s |
| Pull während der Verifizierung | 46,45 GiB | 6 h 27 min | 2,05 MiB/s |
| Verifizierung, gelesene Daten | 2,52 TiB | 79 h 43 min | 9,22 MiB/s |

**Für den Betrieb empfehlen wir getrennte Zeitfenster für Sync und
Verifizierung.** Die beiden überlappenden Pulls waren langsamer.
Da die Datenbestände unterschiedlich waren, lässt sich der Anteil der
Verifizierung an der Verlangsamung aus diesen Läufen allein nicht bestimmen.

Die Pull-Raten stammen aus der jeweiligen PBS-Zusammenfassung. Die
Laufzeiten zeigen die gesamte Zeit vom Start bis zum Abschluss der Aufgabe.
PBS berechnet die Pull-Rate mit der intern gemessenen Übertragungszeit.

Die Verifizierung erreichte 28 von 28 Backup-Gruppen und endete mit
`TASK OK`. Ein gesperrter Snapshot wurde übersprungen. Für die geprüften
Daten meldete PBS keine Fehler. Für die Leserate haben wir die gelesenen
MiB aus 862 Protokollzeilen addiert und durch die gesamte Laufzeit geteilt.
Nach dem Dekodieren entsprachen die Daten rund 3,44 TiB oder 12,57 MiB/s.

### Verifizierung ohne parallelen Sync

775 Prüfabschnitte lagen vollständig außerhalb der drei Sync-Läufe,
einschließlich eines fehlgeschlagenen Syncs. PBS las **9,06 MiB/s** und
verarbeitete **14,09 MiB/s dekodiert** (14,77 MB/s). Wir teilten die
jeweilige Datenmenge durch die summierte Prüfdauer von 38 h 20 min.
Alle 87 Abschnitte mit auch nur teilweiser Überschneidung blieben außen
vor. Die Teilmenge hat eine andere Datenzusammensetzung als der Gesamtlauf.

Ein separater Btrfs-Scrub des RAID1 meldete bis zur Unterbrechung
57,70 und 58,39 MiB/s je Platte (115,23 MiB/s laut Gesamtstatus).
Er prüft beide Kopien auf Dateisystemebene. Die Prüfung der PBS-Archive
und Wiederherstellungstests bleiben erforderlich.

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
