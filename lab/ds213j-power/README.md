# Optional maintenance

The disk kernel owns the RTC and power controller. Use the services installed by
ds213j-kernel/assemble. Set the board clock via NTP before testing alarms.
The hourly timer also targets 06:50 in Europe/Vienna. After configuring the
daily 07:00 pull from-primary and verify job synology-verify, enable the idle
timer only if automatic shutdown is desired. The script assumes those names,
times and a Btrfs store. Read idle before enabling it. SSH or UI connections
can defer shutdown. A successful pull on this boot gates maintenance.

If the NAS starts again about a minute after shutdown, test creating the
empty file `/etc/ds213j-wol-at-boot-only` as root. The clock service still
arms the network adapter at boot. Idle and panel shutdown then leave the
adapter and controller WoL settings alone. Verify the RTC alarm and local
access before testing. Wait beyond the usual restart time, then send a
magic packet well before the alarm. Confirm SSH and the datastore return.
Remove the file to restore the normal shutdown sequence. A controller
that has never been armed may still need the default sequence first.
