**English** · [Deutsch](RELEASE.de.md) · [Overview](README.md)

# Binary release checklist

The source code is public. RC1 was an internal test build.

## Before publishing

1. Confirm authorship and the license for project code. [NOTICE](NOTICE)
   contains the upstream PBS attribution. Collect the license texts and
   complete corresponding sources for the kernel, Debian packages, Rust
   crates, web assets, termproxy and tools. Include patches and build
   recipes matching the binaries. Complete this before distributing
   binaries. Exclude DSM files and SPI dumps.
2. Rebuild from the published sources in a clean environment. Record
   container digests and package versions. RC1 came from a pre-deployment
   build archive that already included ARM binaries. We normalized the
   administrator account name to `operator` before packaging. The source
   build creates `operator` directly.
3. Run `scripts/check` with an absolute release path, the loader tests and
   [section 2 of the installation guide](AGENTS.md#2-personalize-debian-and-the-recovery-disk).
   Include the [optional RAID test](TESTS.md). Inspect all tar archives,
   embedded initramfs images, kernel configurations, Git commits and
   binary strings for personal data and keys. Automated filters cannot
   detect every secret.
4. Use a second DS213j with a blank disk, its own backup and a serial
   recovery option for hardware acceptance. Test networking, SSH,
   filesystems, both SATA bays, cooling, the power button, recovery after
   power loss, RTC and Wake-on-LAN. Repeat the pull, verification and
   isolated restore.
5. Provide a signed tag and signed `SHA256SUMS` with an independently
   verifiable public key. Publish only the generic files listed in the
   [README](README.md), documentation and corresponding sources. Never
   upload anything under `private/`, any `known_hosts` file or `disk.img`.

## Verify checksums locally

After unpacking the release candidate, run this from the repository root.
Replace the example path with the absolute path to the release directory.

```bash
scripts/check /absolute/path/to/release
```

The check runs locally and executes no commands on the NAS. The simulated
maintenance test prints `errors` and `aborted` for intentional failure
cases. Check the exit status and the final archive audit messages.
