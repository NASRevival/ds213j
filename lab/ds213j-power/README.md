# Optional maintenance

The disk kernel owns the RTC and power controller. Use the services installed by
ds213j-kernel/assemble. Set the board clock via NTP before testing alarms.
The hourly timer also targets 06:50 in Europe/Vienna. After configuring the
daily 07:00 pull from-primary and verify job synology-verify, enable the idle
timer only if automatic shutdown is desired. The script assumes those names,
times and a Btrfs store. Read idle before enabling it. SSH or UI connections
can defer shutdown. A successful pull on this boot gates maintenance.
