#!/bin/bash
# motioneye-pi-toolkit: https://github.com/free-cup-holder-exe/motioneye-pi-toolkit
# SPDX-License-Identifier: MIT
# Raspberry Pi Zero W (first model): put the Wi-Fi firmware link back to the firmware the board joined with
# before firmware-brcm80211 1:20260519-1~bpo13+1+rpt3 changed it, and register the link as a local dpkg
# diversion, so that package upgrades leave it alone. See docs/troubleshooting/wifi-drops.md, cause 4.
#
# On the Pi:           sudo bash zero-w-wifi-firmware-fix.sh     then reboot
# From the SD card:    as a one-time boot script, see docs/howto/fix-a-pi-from-its-sd-card.md
#
# It only acts on a Pi Zero W, when the link is the changed one and the old firmware file is still there;
# otherwise it changes nothing. A log is left beside the boot files, a note with the undo steps in /etc.
set +e
R="${FIX_TEST_ROOT:-}" # only set to try the script out on a made-up or mounted copy of a system
BOOT="$R/boot/firmware"
L='/usr/lib/firmware/brcm/brcmfmac43430-sdio.raspberrypi,model-zero-w.bin'

if [ "$(id -u)" != 0 ]; then echo "run with sudo"; exit 1; fi

# Started from the kernel command line (systemd.run=): first of all make the next boot a normal one again,
# whatever happens below. Without those words in cmdline.txt this changes nothing.
STILL=0
if [ -f "$BOOT/cmdline.txt" ]; then
  if grep -q 'systemd\.run' "$BOOT/cmdline.txt"; then
    sed -i -E 's/(^|[[:space:]])systemd\.run(_success_action|_failure_action)?=[^[:space:]]*//g; s/(^|[[:space:]])systemd\.unit=kernel-command-line\.target//g; s/^[[:space:]]+//' "$BOOT/cmdline.txt"
    sync
    if grep -q 'systemd\.run' "$BOOT/cmdline.txt"; then STILL=1; fi
  fi
elif grep -q 'systemd\.run=' "$R/proc/cmdline" 2> /dev/null; then
  STILL=1 # started from the kernel command line, but its file is not where it is expected
fi

# the log: beside the boot files, or in /var/log, or nowhere; the repair must not depend on it
LOG="$BOOT/zero-w-wifi-firmware-fix.log"
if ! { : >> "$LOG"; } 2> /dev/null; then LOG="$R/var/log/zero-w-wifi-firmware-fix.log"; fi
if ! { : >> "$LOG"; } 2> /dev/null; then LOG=/dev/null; fi

{
  echo "=== $(date) zero-w-wifi-firmware-fix"
  BOARD=$(tr '\0' '\n' < "$R/proc/device-tree/compatible" 2> /dev/null | head -n 1)
  echo "board: ${BOARD:-unknown}"
  echo "before: $(readlink "$R$L")"
  if [ -n "$BOARD" ] && [ "$BOARD" != raspberrypi,model-zero-w ]; then
    echo "this is not a Pi Zero W: nothing changed"
  elif [ "$(readlink "$R$L")" != brcmfmac43436s-sdio.bin ] || [ ! -f "$R/usr/lib/firmware/cypress/cyfmac43430-sdio.bin" ]; then
    echo "the link is not the changed one, or the old firmware file is missing: nothing changed"
  else
    dpkg-divert ${R:+--root="$R"} --local --rename --divert "$L.pkg" --add "$L"
    # a diversion that is on record while the package's link was never moved aside (an earlier run was cut short)
    if [ -L "$R$L" ] && [ ! -L "$R$L.pkg" ] && [ ! -e "$R$L.pkg" ] && dpkg-divert ${R:+--root="$R"} --list 2> /dev/null | grep -q 'brcmfmac43430-sdio.raspberrypi,model-zero-w.bin'; then
      mv "$R$L" "$R$L.pkg"
    fi
    if [ ! -L "$R$L" ] && [ ! -e "$R$L" ]; then ln -s ../cypress/cyfmac43430-sdio.bin "$R$L"; fi
    if [ "$(readlink "$R$L")" = ../cypress/cyfmac43430-sdio.bin ]; then
      cat > "$R/etc/zero-w-wifi-firmware.txt" << 'EOF'
The Wi-Fi firmware link of this Pi Zero W was put back by zero-w-wifi-firmware-fix.sh (motioneye-pi-toolkit).

The package firmware-brcm80211 1:20260519-1~bpo13+1+rpt3 made
/usr/lib/firmware/brcm/brcmfmac43430-sdio.raspberrypi,model-zero-w.bin point at brcmfmac43436s-sdio.bin
(firmware 7.45.96.s1). It points at ../cypress/cyfmac43430-sdio.bin again (firmware 7.45.98), as before that
package, and is a local dpkg diversion, so package upgrades leave the link alone. The package's own link is
kept beside it with the suffix .pkg. The firmware file itself still comes from the package.

To undo:  rm '/usr/lib/firmware/brcm/brcmfmac43430-sdio.raspberrypi,model-zero-w.bin'
          dpkg-divert --local --rename --remove '/usr/lib/firmware/brcm/brcmfmac43430-sdio.raspberrypi,model-zero-w.bin'
          rm /etc/zero-w-wifi-firmware.txt
          reboot
EOF
    else
      echo "the link could not be changed, see the message above"
    fi
  fi
  echo "after: $(readlink "$R$L")"
  echo "diversion on record: $(dpkg-divert ${R:+--root="$R"} --list 2> /dev/null | grep -c 'brcmfmac43430-sdio.raspberrypi,model-zero-w.bin')"
  if [ "$STILL" = 1 ]; then echo "the start words could not be taken out of cmdline.txt: stopping here, take them out by hand"; fi
  echo "done"
} >> "$LOG" 2>&1
sync
if [ "$LOG" != /dev/null ]; then tail -n 7 "$LOG"; fi
# Ending with an error makes "systemd.run_failure_action=none" apply: the Pi then stops, instead of
# restarting into this script for ever.
if [ "$STILL" = 1 ]; then exit 1; fi
exit 0
