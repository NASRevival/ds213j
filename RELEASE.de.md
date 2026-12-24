[English](RELEASE.md) · **Deutsch** · [Übersicht](README.de.md)

# Checkliste für eine Binärveröffentlichung

Der Quellcode ist öffentlich. RC1 war ein interner Teststand.

## Freigabeschritte

1. Autorenschaft und Lizenz für den eigenen Code festlegen. NOTICE enthält
   die Angaben zum PBS-Upstream. Für Kernel, Debian-Pakete, Rust-Crates,
   Webassets, termproxy und Werkzeuge Lizenztexte und vollständige
   korrespondierende Quellen einschließlich aller Patches und Buildrezepte
   passend zu den angebotenen Binärständen zusammenstellen. Vorher
   keine öffentliche Binärdistribution. Keine DSM-Dateien oder SPI-Dumps.
2. Neubau in sauberer Umgebung aus dem veröffentlichten Quellstand.
   Container-Digests und Paketstände protokollieren. RC1 wurde aus einem
   vor dem Einsatz erzeugten Build-Tar mit bereits integrierten ARM-Binaries
   abgeleitet. Die Namen des Administrationskontos wurden vor dem Verpacken
   auf operator normalisiert. Der Eigenbau legt operator direkt an.
3. scripts/check mit absolutem Release-Verzeichnis, Loader-Tests und
   AGENTS.de.md Abschnitt 2 durchlaufen. Teste zusätzlich die Btrfs-Variante.
   Alle Tar-Dateien, eingebetteten Initramfs, Kernel-Konfigurationen,
   Git-Commits und Binärstrings auf personenbezogene Daten und Schlüssel
   prüfen. Der automatische Filter ist keine vollständige Geheimnisprüfung.
4. Eine zweite DS213j mit leerer Platte, eigenem Backup und serieller
   Rückfallebene für die physische Abnahme verwenden. Netzwerk, SSH,
   Dateisysteme, beide SATA-Bays, Kühlung, Power-Taste, Stromwiederkehr,
   RTC und WoL testen. Pull, Verify und isolierten Restore wiederholen.
5. Signiertes Tag und signierte SHA256SUMS samt separat verifizierbarem
   öffentlichem Schlüssel bereitstellen. Nur die in README genannten
   generischen Dateien, Dokumentation und zugehörigen Quellen freigeben.
   Keine Datei unter private, keine known_hosts und kein disk.img hochladen.

## Prüfsummen lokal prüfen

Nach dem Entpacken der RC-Dateien im Quellbaum ausführen.

```bash
scripts/check /absoluter/pfad/zum/release
```

Der Check führt keine Befehle auf dem NAS aus. Die Meldungen errors und
aborted im simulierten Wartungstest gehören zum Negativtest. Maßgeblich
sind der Exit-Code und die abschließenden Meldungen der Archivprüfung.
