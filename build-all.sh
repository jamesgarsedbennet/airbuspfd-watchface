#!/bin/zsh
# Build one sideloadable .prg per target device into bin/<device>/AirbusPFD.prg.
# Devices not downloaded in SDK Manager are skipped and listed.
export PATH="/opt/homebrew/opt/openjdk@17/bin:$PATH"
SDK="$(cat "$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")"
DEVDIR="$HOME/Library/Application Support/Garmin/ConnectIQ/Devices"
cd "$(dirname "$0")"
DEVICES=(epix2 epix2pro42mm epix2pro47mm epix2pro51mm fenix847mm fr165 fr165m fr265 fr965 venu3 vivoactive5 vivoactive6)
for d in $DEVICES; do
  if [ ! -d "$DEVDIR/$d" ]; then echo "SKIP $d (not downloaded in SDK Manager)"; continue; fi
  mkdir -p "bin/$d"
  if "$SDK/bin/monkeyc" -d $d -f monkey.jungle -o "bin/$d/AirbusPFD.prg" -y "$HOME/Documents/Garmin/developer_key.der" -w >"bin/$d/build.log" 2>&1; then
    echo "OK   $d  $(stat -f %z "bin/$d/AirbusPFD.prg") bytes"
  else
    echo "FAIL $d (see bin/$d/build.log)"; tail -5 "bin/$d/build.log"
  fi
done
