#!/bin/zsh
# Build AirbusPFD for the Epix Gen 2 (epix2). Needs the epix2 device downloaded in SDK Manager.
export PATH="/opt/homebrew/opt/openjdk@17/bin:$PATH"
SDK="$(cat "$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")"
cd "$(dirname "$0")" && mkdir -p bin
"$SDK/bin/monkeyc" -d epix2 -f monkey.jungle -o bin/AirbusPFD.prg -y "$HOME/Documents/Garmin/developer_key.der" -w "$@"
