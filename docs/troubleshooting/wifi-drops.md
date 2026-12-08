# Wi-Fi drops

A camera stops answering ping, SSH and the web UI, sometimes for hours, while the Pi itself keeps
running. This fleet hit three different causes. The fixes differ, so find out which one you have.
A fourth cause is of another kind: a Pi Zero W that no longer joins Wi-Fi at all after a firmware
update. It is described as cause 4.

Commands assume Raspberry Pi OS (Trixie) and an admin account with sudo.

## Symptoms

- The camera's tile in motionEye goes offline. Ping and SSH fail until someone power-cycles the Pi.
  After the power cycle everything works, so it looks like a crash.
- A milder form: the camera answers, but slowly (pings up to about 1,200 ms). Tiles on the hub
  time out and look offline even though SSH works.
- Alerts from that camera fail to send.
- If the camera that serves your dashboard (the hub, cam-a here) loses Wi-Fi, every camera looks offline.
- A Pi Zero W that joined fine until then is gone from the network after a reboot and stays gone,
  although nobody changed anything on it by hand (cause 4).

## Why it happens

### 1. The silent brcmfmac wedge

The Wi-Fi (brcmfmac driver) stops passing traffic. `wlan0` still reports up. Usually nothing is
logged: no disconnect, no deauthentication, nothing in the last hour. cam-a (Pi 4) did this in
mid-July and on 5, 10 and 13 August. By August that was about every three days, mostly in the evening.

The persistent journal proved the OS was alive. In the last hour before one power cycle there were
61 heartbeats in a row with no gap, cron jobs ran, the temperature was 48°C, load 0.80, 3.3 GB free.
The July event could not be diagnosed, because the journal was still volatile. The ext4 orphan
cleanup at the next boot came from the power cycle, not from a crash.

The common factor was signal. cam-a had the weakest link in the fleet: -66 dBm, later -70 to
-72 dBm, on the 5 GHz SSID. The other cameras sat between -36 and -57 dBm. Once the last kernel
lines were SDIO errors (`brcmf_proto_bcdc_msg failed w/status -110`), and that time the board
rebooted itself later that evening. Other times there was nothing at all.

### 2. Sticky clients and two access points

AP 1 (the main router, both bands) and AP 2 (a second AP near cam-d) both broadcast the 2.4 GHz
SSID. A Wi-Fi client picks an AP when it connects and does not move on its own. After a power cut
every box reconnects at once, and not always to the nearest AP. cam-d joined the far AP at -64 dBm
while the near one was at full signal: pings up to 1,200 ms and hub tiles timing out. cam-a did the
same after a later power cut (-63 dBm on the far AP, against -54 on the near one).

### 3. A board-specific SDIO fault (cam-b)

cam-b's kernel logged 664 SDIO "halting operation" events over its life; the other boards logged
none. It lost Wi-Fi once, in September. We put that down as a one-off; it logged none across the two
reboots of the September kernel and firmware upgrade.

### 4. A firmware update the board cannot join with (Pi Zero W)

In November 2026 a Raspberry Pi Zero W (the first model) on Raspberry Pi OS 13 stopped joining Wi-Fi.
The board itself kept running; only the Wi-Fi was gone. At every boot it tried to join nine times,
and eight of the tries failed with `CTRL-EVENT-ASSOC-REJECT ... status_code=16` in the journal. It
never got further.

The cause was an update of the `firmware-brcm80211` package to `1:20260519-1~bpo13+1+rpt3`, which an
unattended package update had installed the day before. Its changelog says "Add WPA3 support for 3B, Zero W,
Zero 2 W, Pi 400". For the Zero W it changes one link in `/usr/lib/firmware/brcm/`:

| Package | `brcmfmac43430-sdio.raspberrypi,model-zero-w.bin` points at | Firmware |
|---|---|---|
| `...rpt2` | `../cypress/cyfmac43430-sdio.bin` | 7.45.98 (2021) |
| `...rpt3` | `brcmfmac43436s-sdio.bin` | 7.45.96.s1 (2023) |

The board's `.txt` and `.clm_blob` links are the same in both packages. A board loads its firmware
only when it boots, so nothing happened when the update was installed. The board went off the network at
its next boot, about a day later. With the link put back it joined at the first try.

What we know beyond that:

- A Pi Zero 2 W (cam-d) runs the same 7.45.96.s1 firmware from the same package and joins without
  trouble.
- For a Pi 4 the package does not change a link, it replaces the firmware file itself (7.45.265 to
  7.45.286). We restarted one of ours on purpose to try it: it loaded 7.45.286 and joined at the
  first try, 15 s after boot. The others run 7.45.265 until their next reboot.
- We did not find out why the Zero W cannot join with the new firmware. This was seen on one board.

## Check

Was the OS alive? Run this after the box is back:

```sh
sudo journalctl -t cam-heartbeat -b -1 -o short-iso | tail -30
sudo journalctl -k -b -1 --no-pager | grep -i brcmf | tail
```

One heartbeat a minute right up to the power cycle means the network failed, not the Pi. A gap
means a real crash. The heartbeat comes from
`tools/cam-heartbeat/` ([../howto/heartbeat.md](../howto/heartbeat.md)) and needs a
[persistent journal](../howto/persistent-journal.md).

Which AP, which band, how strong:

```sh
sudo /usr/sbin/iw dev wlan0 link     # BSSID = which AP; freq 24xx = 2.4 GHz, 5xxx = 5 GHz; signal
sudo nmcli dev wifi rescan; nmcli -f IN-USE,SSID,BSSID,CHAN,SIGNAL dev wifi list
nmcli -f NAME,AUTOCONNECT,AUTOCONNECT-PRIORITY con show
sudo /usr/sbin/iw dev wlan0 get power_save
/usr/sbin/iw phy | grep -E '^\s*Band'  # bands the radio supports
```

- Use `sudo` and the full path for `iw`. Without them (for example in a non-interactive SSH
  command) it can print nothing, which looks like a pass.
- On cam-d (Pi Zero 2 W) the `iw phy` line shows only Band 1, with no 5 GHz channels. A Pi Zero 2 W
  is 2.4 GHz only and cannot join a 5 GHz SSID.
- Write down each camera's normal AP and signal while it is healthy. Compare after every power cut.
- Probe from another machine on the same LAN. Pings from our admin PC were not a reliable sign of
  whether a Pi was up. A camera that is "offline" in the hub but answers SSH is usually slow, not down.
- If a Pi never joins at all, check that a profile exists (the `con show` line above) before you
  blame range or the password.

**Did a firmware update change what the board loads?** You need a shell on the Pi for this (screen
and keyboard, or a serial cable). Without one, go by the symptom and let the tool of fix 5 decide: it
checks the board and the link itself, and writes what it found into its log on the boot drive.

```sh
# the firmware the board loaded at this boot
sudo journalctl -k -b | grep 'brcmf_c_preinit_dcmds: Firmware'
# the firmware it will load at the next boot: this board's links, and the version inside each file
c=$(tr '\0' '\n' < /proc/device-tree/compatible | head -1)
for l in /usr/lib/firmware/brcm/brcmfmac*-sdio."$c".bin; do
  echo "${l##*/} -> $(readlink "$l"): $(tail -c 500 "$(readlink -f "$l")" | tr -c '[:print:]' ' ' | grep -o 'Version: [0-9.a-z]*')"
done
# failed tries to join at this boot, and when the firmware package last changed
sudo journalctl -b | grep -c 'ASSOC-REJECT'
zgrep -a -h ' upgrade ' /var/log/dpkg.log* | grep -a firmware-brcm80211 | sort | tail -3
```

A version on disk that differs from the loaded one means the next boot brings new firmware. On one of
our Pi 4s the first line showed 7.45.265 and the second 7.45.286, eleven days after the update.

A healthy Pi 4 here showed one failed try in nineteen days of uptime. Cause 4 is eight at every boot
and no join.
The `-a` matters on a board that has lost power while running: its logs can contain bytes that make
`grep` hide the lines it found, and without `-a` the update you are looking for does not show.

## Fix

### 1. Turn Wi-Fi power save off (every board)

The toolkit's [`wifi-powersave-off`](../../tools/wifi-powersave-off) service does this at every boot: `wget https://raw.githubusercontent.com/free-cup-holder-exe/motioneye-pi-toolkit/main/install.sh` then `sudo bash install.sh wifi-powersave-off`. By hand, through NetworkManager:

Every Pi 4 in the fleet had power save on. `tools/wifi-powersave-off/` turns it off at every boot.
Set it in each NetworkManager profile too (`2` means disable):

```sh
sudo nmcli con modify "<profile>" 802-11-wireless.powersave 2
```

This was **not enough for cam-a**. It wedged twice more with power save confirmed off.

### 2. Get a better signal: move to the 2.4 GHz SSID (what fixed cam-a)

cam-a only had a profile for the 5 GHz SSID. Our router uses a separate SSID for each band, so
locking that profile to 2.4 GHz (`802-11-wireless.band bg`) fails with "network could not be
found": that SSID does not exist on 2.4 GHz. Add a profile for the 2.4 GHz SSID instead, and keep
the 5 GHz one as a low-priority fallback:

```sh
sudo nmcli con add type wifi ifname wlan0 con-name wifi24 ssid "<2.4 GHz SSID>" \
  wifi-sec.key-mgmt wpa-psk wifi-sec.psk "<passphrase>" \
  802-11-wireless.powersave 2 connection.autoconnect-priority 20
sudo nmcli con modify "<5 GHz profile>" connection.autoconnect-priority 0
```

- Store the plain passphrase, not a 64-hex pre-hashed key. Hashed keys broke on this network once
  the APs offered WPA3 (a separate story).
- Switching networks over SSH cuts your session. Run the switch detached (`setsid` or `nohup`) and
  set up an automatic revert first. Ours brought the box back when the band-lock attempt failed.
- The new network may hand out a different address. Use a DHCP reservation on the router, or a
  static address outside the DHCP pool. A static address inside the pool can collide with a lease.

Result for cam-a: 2,442 MHz at -50 dBm, about 20 dB better. In the next 9 days there were no
wedges: 114 single lost pings, never 3 in a row.

Wired Ethernet is the sure fix if you can run a cable. The Pi 4 has the port; for cam-a it was not
an option.

### 3. A ping watchdog for a box that wedges silently

[`tools/wifi-watchdog`](../../tools/wifi-watchdog) pings the gateway every minute from a systemd
timer. After 3 misses in a row it bounces the interface through NetworkManager; if the gateway is
still unreachable 3 runs later, it reboots, at most twice in 24 hours. It starts 5 minutes after
boot, logs every action with `logger -t wifi-watchdog`, and logs nothing while the link is fine.
It has a dry-run mode, so test it before you enable the timer. Install: `wget https://raw.githubusercontent.com/free-cup-holder-exe/motioneye-pi-toolkit/main/install.sh` then `sudo bash install.sh wifi-watchdog`; the tool page has the by-hand steps.

cam-c runs it since a silent wedge in October that needed a power cycle: 19 hours of heartbeats
and then nothing, no kernel message, until the plug was pulled. cam-a has run an older cron
variant of the same idea since late September (radio off and on instead of an interface bounce);
it bounced the radio twice, both times during a large nightly upload, and Wi-Fi was back in 8 s.
We have not rolled it out to cameras that don't need it.

### 4. Sticky client: bounce the connection

```sh
sudo setsid sh -c 'nmcli con down "<profile>"; nmcli con up "<profile>"' >/dev/null 2>&1 < /dev/null &
```

cam-d moved straight to the near AP at -35 dBm, and hub fetches dropped to 0.1 s.

### 5. Pi Zero W: put the firmware link back

For cause 4 only. [`tools/zero-w-wifi-firmware`](../../tools/zero-w-wifi-firmware) does it and checks
first that the link really is the changed one. By hand, as root:

```sh
L='/usr/lib/firmware/brcm/brcmfmac43430-sdio.raspberrypi,model-zero-w.bin'
readlink "$L"        # brcmfmac43436s-sdio.bin: the changed link. Anything else: stop here.
dpkg-divert --local --rename --divert "$L.pkg" --add "$L"
ln -s ../cypress/cyfmac43430-sdio.bin "$L"
reboot
```

The diversion tells the package system that this link is yours, so later updates of the firmware
package leave it alone. It keeps the link only: the old firmware file still comes from the package,
so if a later package changes or removes that file, check again with the commands under Check. No
newer firmware package has come since, so a real upgrade has not yet put the diversion to the test;
in a test with made-up packages the link stayed.

A board with this problem is off the network, so you usually cannot type any of this.
[Fix a Pi that is off the network from its SD card](../howto/fix-a-pi-from-its-sd-card.md) shows how
to run the tool once at the next boot instead. That is how this board was fixed.

The board then stays on firmware from 2021. The tool page has the undo for the day a newer package
works for it.

## Verify

- `sudo /usr/sbin/iw dev wlan0 get power_save` says `Power save: off`, also after a reboot.
- `sudo /usr/sbin/iw dev wlan0 link` shows the AP, band and signal you expect.
- Heartbeats run without gaps, and the camera stays reachable for longer than its old wedge
  interval. cam-a wedged about every 3 days, so judge over a week or more.
- After every power cut, check each camera's AP and signal again.

## Limits and open questions

- We don't know what wedges the driver. Weak signal is the strongest link we found. We keep power
  save off on every board, but have no proof that it prevented a wedge.
- The evening clustering may be neighbourhood Wi-Fi congestion. We have not tested that.
- `brcmf_run_escan: error (-52)` scan errors appear in the kernel log with no loss of connection.
  On their own they are not a sign of a wedge.
- cam-a still has short network blips. In October it failed to send some alerts while other
  cameras sent fine in the same minutes. Its alert error lines showed DNS lookups failing
  (`Temporary failure in name resolution`) and connections dropping, so it is the network, not the
  pre-release motionEye it runs; see [Alerts not arriving](./alerts-not-arriving.md).
- Once, after a power cycle, cam-a was up for 76 minutes before it accepted any inbound connection.
  The cause is unknown. To spot this, compare `uptime -s` with the first `Connection from` line in
  `sudo journalctl -t sshd-session -b` (on Trixie, OpenSSH logs as `sshd-session`, not `sshd`).
- Cause 4 was seen once, on one board. If your Zero W joins fine with the new package, leave it alone.
- All numbers come from one home network with two APs and a handful of Pis.
