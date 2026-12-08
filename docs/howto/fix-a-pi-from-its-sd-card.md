# Fix a Pi that is off the network from its SD card

A Pi without screen and keyboard that no longer joins the network cannot be reached to repair it. This way needs only the SD card and any computer that can read it: you put a script on the card, and the Pi runs it once, as root, at its next boot.

Commands and paths assume Raspberry Pi OS 12 or 13 (boot files in `/boot/firmware`). We used it once, on Raspberry Pi OS 13.

## How it works

The card has two parts. The small first one (`bootfs`) holds the boot files and is readable on Windows, macOS and Linux. The big second one holds the system; Windows cannot read it, and you don't need it.

One of the boot files, `cmdline.txt`, is the kernel's command line. systemd reads it too: with the four words of step 4 on that line it boots only as far as the basic system (disks mounted, no network, no login), runs the script as root, and then does what `systemd.run_success_action=` says, here a restart. Raspberry Pi Imager has used the same mechanism for its first-run script.

## Steps

1. **Take the card out** (pull the Pi's power first) and put it into the computer. Open the `bootfs` drive.

2. **Keep a copy of `cmdline.txt`,** for example as `cmdline.txt.before`. It is your way back.

3. **Put the script on the drive,** for example as `fix-once.sh`. To write your own, start from this:

   ```sh
   #!/bin/bash
   C=/boot/firmware/cmdline.txt
   # first of all, make the next boot a normal one again, whatever happens below
   sed -i -E 's/(^|[[:space:]])systemd\.run(_success_action|_failure_action)?=[^[:space:]]*//g; s/(^|[[:space:]])systemd\.unit=kernel-command-line\.target//g; s/^[[:space:]]+//' "$C"
   sync
   {
     echo "=== $(date) fix-once"
     # ... your repair goes here ...
     echo "done"
   } >> /boot/firmware/fix-once.log 2>&1
   sync
   # start words still there (the boot drive could not be written): stop here, do not restart for ever
   if grep -q 'systemd\.run' "$C"; then exit 1; fi
   exit 0
   ```

   Three rules for the script:
   - **Unix line endings.** A script typed in a Windows editor usually has Windows line endings and will not start. Download the script instead of retyping it, or set the editor to "LF".
   - **It takes its own start words out of `cmdline.txt` first,** as above. Then a mistake further down cannot make the Pi run it at every boot.
   - **It ends with `exit 0`,** whatever the repair did, and writes what it did into a file on the boot drive, where you can read it from the computer if the Pi does not come back. The one exception is in the last lines above: when the start words could not be taken out, it ends with an error. The Pi then stops, where a success would restart it into the same script again and again.

4. **Add the start words to `cmdline.txt`,** with your script's name in the first of them. The file is one single line. Put this at its end, after a space, and keep it one line:

   ```
   systemd.run=/boot/firmware/fix-once.sh systemd.run_success_action=reboot systemd.run_failure_action=none systemd.unit=kernel-command-line.target
   ```

5. **Eject the drive, put the card back and power the Pi.** It runs the script, restarts by itself and then boots as always. Expect one extra restart.

6. **Afterwards,** on the Pi: read `/boot/firmware/fix-once.log`, check that `cmdline.txt` is the old line again, and delete the script and your copy of `cmdline.txt`.

## If the Pi does not come back

Put the card into the computer again.

- `fix-once.log` is there: the script ran. Read what it says.
- No log, and `cmdline.txt` still has the start words: the script did not start, or could not write to the boot drive. With `systemd.run_failure_action=none` the Pi then stops at that point, without network. Look for Windows line endings and for a wrong name in the start words.
- In both cases, copying `cmdline.txt.before` back over `cmdline.txt` gives you the boot you had before.

## Things to know

- The script runs as root with the system's disks mounted, before the network and before any login. It can change anything, so keep it short and try it first where you can.
- Most Pis have no clock that runs without power. During this boot the time is the one of the last shutdown, so the dates in the log are off.
- The boot drive may show as "needs repair" on Windows when the Pi was unplugged while running. It showed like that here before anything was written to it, and the Pi booted from the card without trouble.

## What was tested

- One real use, in December 2026 on a Raspberry Pi Zero W with Raspberry Pi OS 13: the firmware fix in [`tools/zero-w-wifi-firmware`](../../tools/zero-w-wifi-firmware), started exactly as above with its own file name. The Pi ran it once, restarted by itself, and `cmdline.txt` was the old line again.
- Before that, the script was tried on a test copy of a system, and systemd's own generator (systemd 257) was fed the new command line to see the unit it makes of it (`SYSTEMD_PROC_CMDLINE='...' /usr/lib/systemd/system-generators/systemd-run-generator /tmp/a /tmp/b /tmp/c`).
- Not tested through a real boot: a script that cannot start, and a boot drive that cannot be written. The section above describes what the settings say should happen. The clean-up line and the last lines of the skeleton were tried on test folders, with the start words at the end, at the start, in the middle and on a second line.
