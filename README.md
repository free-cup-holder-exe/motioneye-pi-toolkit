# motioneye-pi-toolkit

Tools and field notes for running [motionEye](https://github.com/motioneye-project/motioneye) on Raspberry Pi cameras with ribbon (CSI) camera modules, from a small home setup of four Pis: three Pi 4s and a Pi Zero 2 W.

Almost everything here was built to fix a real problem on those cameras and is still running on them. The notes say what worked, what did not, and what is still unknown.

## Getting started (new to Linux?)

You need a Raspberry Pi running Raspberry Pi OS with motionEye already working, and a computer on the same network.

1. **Connect to the Pi.** On Windows open PowerShell, on a Mac or Linux open a terminal, and type `ssh <user>@<pi-address>`, for example `ssh admin@192.0.2.10`. Everything below runs on the Pi. Commands that start with `sudo` run as the administrator and may ask for your password.

2. **Download the toolkit.** Two commands on the Pi install any tool straight from this repo, no copying of files:

   ```sh
   wget https://raw.githubusercontent.com/free-cup-holder-exe/motioneye-pi-toolkit/main/install.sh
   sudo bash install.sh journald cam-heartbeat
   ```

   The script fetches the rest of the toolkit into a temporary folder by itself. If you prefer to have the whole toolkit on the Pi, to read the scripts or run the ones that are not installed, no git needed:

   ```sh
   cd ~
   wget -O motioneye-pi-toolkit.tar.gz https://github.com/free-cup-holder-exe/motioneye-pi-toolkit/archive/refs/heads/main.tar.gz
   tar -xzf motioneye-pi-toolkit.tar.gz
   cd motioneye-pi-toolkit-main
   ```

   Every tool with an installer can then be set up with one command from this folder, for example:

   ```sh
   sudo ./install.sh journald cam-heartbeat
   ```

   `./install.sh --list` shows the tools, `./install.sh --dry-run <tool>` only prints what would be done, and `sudo ./install.sh --uninstall <tool>` undoes it. The tool pages show the same steps by hand.

   Only download from the two addresses above: the `main` branch of this repo is the one official source. Don't run an installer from a link in an issue, from a fork or from a commit page, even when the page shows this repo's name.

3. **Install one tool at a time, in this order,** and check each one works before the next:
   1. [Keep logs across reboots](tools/journald): without it, everything from before a crash is lost.
   2. [Heartbeat](tools/cam-heartbeat): one line a minute that proves the Pi was alive.
   3. [Health check](tools/health-check): run it to see where your camera stands. It changes nothing.
   4. [Alert logging](tools/motioneye-notify): if you use email or Telegram alerts.
   5. Only for ribbon (CSI) cameras: the [MJPEG bridge](tools/picam-mjpeg), then the [dark-camera watchdog](tools/cam-watchdog).

   The other four are for specific problems, so read their page first: [Wi-Fi power save](tools/wifi-powersave-off), the [Wi-Fi watchdog](tools/wifi-watchdog), the [Pi Zero W firmware fix](tools/zero-w-wifi-firmware) and [canary builds](tools/canary).

4. **If something goes wrong,** every tool page has an **Undo** line, and `sudo ./install.sh --uninstall <tool>` does it for you. To read the logs: `sudo journalctl -e` shows the latest system log, and `sudo journalctl -u motioneye -e` shows motionEye's.

A few words you will meet: `sudo` runs a command as the administrator, `systemctl` starts, stops and enables services, `journalctl` reads the logs, and `crontab` holds scheduled jobs.

## Tools

| Tool | What it does |
|---|---|
| [`tools/picam-mjpeg`](tools/picam-mjpeg) | Serves a CSI camera as an MJPEG stream (libcamera ISP + hardware JPEG) for motionEye to use as a network camera; exits for a restart when the camera stalls |
| [`tools/cam-watchdog`](tools/cam-watchdog) | If the picture stays dark: restarts the bridge, then reboots (max 3 per day) |
| [`tools/motioneye-notify`](tools/motioneye-notify) | Logs the outcome of every email/Telegram alert (and a redacted reason on failure); a heal script re-adds it after motionEye rewrites the command |
| [`tools/cam-heartbeat`](tools/cam-heartbeat) | One journal line a minute: temperature, throttling, load, free memory |
| [`tools/journald`](tools/journald) | Keeps the journal across reboots on Raspberry Pi OS |
| [`tools/wifi-powersave-off`](tools/wifi-powersave-off) | Turns Wi-Fi power save off at boot |
| [`tools/wifi-watchdog`](tools/wifi-watchdog) | If the Wi-Fi silently stops passing traffic: bounces the interface, then reboots (max 2 per day) |
| [`tools/zero-w-wifi-firmware`](tools/zero-w-wifi-firmware) | For a Pi Zero W that no longer joins Wi-Fi after a firmware package update: puts the firmware link back and keeps updates from changing it |
| [`tools/health-check`](tools/health-check) | Read-only status report for one camera |
| [`tools/canary`](tools/canary) | Installs a motionEye build from the dev branch on one camera, with a backup, and checks the alerts with a test event |

## Docs

Troubleshooting, by symptom:

- [Camera picture freezes or goes dark](docs/troubleshooting/camera-goes-dark.md)
- [Alerts not arriving](docs/troubleshooting/alerts-not-arriving.md)
- [Alerts arrive without pictures](docs/troubleshooting/alerts-missing-pictures.md)
- [Disk filling up](docs/troubleshooting/disk-filling-up.md)
- [Camera unreachable but the Pi is alive (Wi-Fi)](docs/troubleshooting/wifi-drops.md)
- [Adding a camera fails, hangs or accepts a wrong password](docs/troubleshooting/adding-a-camera.md)

How-to:

- [CSI camera through an MJPEG bridge](docs/howto/csi-camera-mjpeg-bridge.md)
- [Log what happens to every alert](docs/howto/log-notification-outcomes.md)
- [Keep logs across reboots](docs/howto/persistent-journal.md)
- [A one-minute heartbeat](docs/howto/heartbeat.md)
- [Safe nightly updates](docs/howto/nightly-updates.md)
- [Test motionEye's dev branch on one camera](docs/howto/canary-testing-dev.md)
- [Health checks](docs/howto/health-checks.md)
- [Fix a Pi that is off the network from its SD card](docs/howto/fix-a-pi-from-its-sd-card.md)

Investigations:

- [Software vs hardware H.264 encoding on a Pi Zero 2 W](docs/investigations/pi-zero-2w-software-encoding.md)
- [Python 3.14 and the cleanup that deleted nothing](docs/investigations/python-3.14-forkserver.md)

[Fixes contributed to motionEye from this setup](docs/upstream-fixes.md): 41 merged into the dev branch for 0.45.0, one more open.

## Tested with

Raspberry Pi OS 13 (Trixie) with kernel 6.18, Python 3.13, motion 4.7.x, motionEye 0.44.0 and the 0.45.0 development builds, Picamera2 0.3.39 with libcamera 0.8 from the Raspberry Pi OS packages, and OV5647 and IMX219 camera modules. In November 2026 the installers also set up a Pi 4 from a fresh Raspberry Pi OS 13 Lite install, with motionEye in a venv as motionEye's README describes.

## Before you use anything

- Try it on one camera first. The scripts assume motionEye's defaults: config in `/etc/motioneye`, media in `/var/lib/motioneye`, web UI on port 8765, an admin user with `sudo`.
- Camera names (`cam-a` … `cam-d`), addresses (`192.0.2.x`) and host names (`example.com`) in the docs are placeholders.
- No warranty; see [LICENSE](LICENSE) (MIT).

## Contributing to this repo

Before committing, run `scripts/scrub-check.sh` (or install it as a pre-commit hook with `scripts/install-hooks.sh`). It refuses private IPs, MAC and email addresses, tokens and anything on your own private denylist, which you keep outside the repo (`~/.config/motioneye-pi-toolkit/denylist.txt`).
