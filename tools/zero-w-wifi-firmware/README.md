# zero-w-wifi-firmware

For one problem on one board: a Raspberry Pi Zero W (the first model) that no longer joins Wi-Fi after the `firmware-brcm80211` package was updated to `1:20260519-1~bpo13+1+rpt3`. See [Wi-Fi drops, cause 4](../../docs/troubleshooting/wifi-drops.md#4-a-firmware-update-the-board-cannot-join-with-pi-zero-w) for the symptom and how to check that this is your case.

`zero-w-wifi-firmware-fix.sh` puts the board's firmware link back to the firmware it joined with before, and registers the link as a local dpkg diversion, so that later package upgrades leave it alone:

| | |
|---|---|
| link | `/usr/lib/firmware/brcm/brcmfmac43430-sdio.raspberrypi,model-zero-w.bin` |
| the package made it point at | `brcmfmac43436s-sdio.bin` (firmware 7.45.96.s1) |
| the script points it back at | `../cypress/cyfmac43430-sdio.bin` (firmware 7.45.98) |
| the package's own link | kept beside it as `....bin.pkg` |

It acts only on a Pi Zero W (it reads the board's name from the device tree), and only when the link is the changed one and the old firmware file is still there. In every other case it changes nothing and says so in its log. The log is `zero-w-wifi-firmware-fix.log` beside the boot files (`/boot/firmware/`), or in `/var/log/` when that folder cannot be written. When it changed the link, it also leaves a note with the undo steps in `/etc/zero-w-wifi-firmware.txt`.

The diversion keeps the link. The old firmware file itself still comes from the package: if a later package changes or removes that file, check again with the commands on the Wi-Fi page.

## Use

**From the SD card.** This is the usual case, because the Pi is off the network. [Fix a Pi that is off the network from its SD card](../../docs/howto/fix-a-pi-from-its-sd-card.md) explains the way. For this tool:

1. On a computer, save the script from this address. Save the file; do not copy and paste its text, so that it keeps its Unix line endings.

   ```
   https://raw.githubusercontent.com/free-cup-holder-exe/motioneye-pi-toolkit/main/tools/zero-w-wifi-firmware/zero-w-wifi-firmware-fix.sh
   ```

2. Put the card into the computer and copy the script to its `bootfs` drive. Make a copy of `cmdline.txt` there, for example `cmdline.txt.before`.

3. Add these words at the end of the one line in `cmdline.txt`, after a space, and keep it one line:

   ```
   systemd.run=/boot/firmware/zero-w-wifi-firmware-fix.sh systemd.run_success_action=reboot systemd.run_failure_action=none systemd.unit=kernel-command-line.target
   ```

4. Put the card back and power the Pi. It runs the script once, restarts by itself and joins the network. Afterwards the log is `/boot/firmware/zero-w-wifi-firmware-fix.log`; delete the script and your copy of `cmdline.txt`.

The script takes those words out of `cmdline.txt` before it does anything else. If it cannot, because the boot drive cannot be written, it still does the repair and then ends with an error, so that the Pi stops instead of restarting for ever. Take the words out on the computer then.

**On the Pi itself,** if you have a screen and keyboard or a serial cable for it. The Pi is off the network, so get the file onto it through the card: copy it to the `bootfs` drive on a computer, and it is at `/boot/firmware/` on the Pi.

```sh
sudo bash /boot/firmware/zero-w-wifi-firmware-fix.sh
sudo reboot
```

The board loads firmware only when it boots, so the reboot is part of the fix.

## Check it worked

```sh
readlink '/usr/lib/firmware/brcm/brcmfmac43430-sdio.raspberrypi,model-zero-w.bin'    # ../cypress/cyfmac43430-sdio.bin
sudo journalctl -k -b | grep 'brcmf_c_preinit_dcmds: Firmware'                       # ... version 7.45.98 ...
dpkg-divert --list | grep model-zero-w                                               # one local diversion
```

## Undo

```sh
sudo rm '/usr/lib/firmware/brcm/brcmfmac43430-sdio.raspberrypi,model-zero-w.bin'
sudo dpkg-divert --local --rename --remove '/usr/lib/firmware/brcm/brcmfmac43430-sdio.raspberrypi,model-zero-w.bin'
sudo rm /etc/zero-w-wifi-firmware.txt
sudo reboot
```

In this order: the diversion cannot be removed while the link is in the way. That gives the package its own link back. Do it when a later firmware package works for the board.

## What was tested

- The fix itself, the diversion and the link, started once from the SD card, ran on one Pi Zero W in December 2026. The board joined at the first try with firmware 7.45.98.
- No newer firmware package has come since, so a real upgrade has not yet put the diversion to the test. With made-up packages installed by `dpkg` into a test folder, the link stayed through an upgrade that shipped the changed link again, and the undo gave the package's link back.
- The script in this folder has the same two commands, with other file names and with checks added around them: for root, for the board, for the result of each step, and for start words that could not be taken out. In this form it was tried on made-up system folders only: the fix, a second run, the undo, start words at the end, at the start, in the middle and on a second line of `cmdline.txt`, a boot folder that cannot be written, a Pi 4, and a failing `dpkg-divert`. It has not gone through a real boot in this form.
- With the link back, the board uses firmware from 2021. The package's changelog gives WPA3 support as the reason for the newer one, so expect none with the old.
