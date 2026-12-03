# AirbusPFD

An Airbus A320-style Primary Flight Display (PFD) watch face for Garmin Connect IQ. It is a sideloaded app, not a Connect IQ Store listing.

This is an unofficial fan project. It is not affiliated with, endorsed by, or connected to Airbus or Garmin. Airbus, Garmin, and other product names are trademarks of their respective owners.

This repository holds the Connect IQ project and the SimWatch download page planned for [watchfaces.simjim.uk](https://watchfaces.simjim.uk/).

## Features

- Airbus-style layout with a large central time
- Steps tape on the left, altitude tape on the right
- Body Battery as a thin VSI (0 at the bottom, 100 at the top)
- Compass heading
- Left-justified purple date (month / DD / YY.YY)
- QNH pressure
- Battery and heart rate
- Attitude lock toggle and PFD / ND swap are sketched in as button actions, to be refined

Some Body Battery and sensor values are still placeholders pending fuller API use. Attitude live mode can be expanded with Sensor History.

## Supported devices

| Model | Device id | Screen | Status |
|---|---|---|---|
| epix Gen 2 | `epix2` | 416×416 | Built |
| epix Pro 42mm | `epix2pro42mm` | 390×390 | Built |
| epix Pro 47mm | `epix2pro47mm` | 416×416 | Built |
| epix Pro 51mm | `epix2pro51mm` | 454×454 | Built |
| fēnix 8 47mm / 51mm | `fenix847mm` | 454×454 | Built |
| Forerunner 265 | `fr265` | 416×416 | In the manifest; download the device in SDK Manager before building |
| Forerunner 965 | `fr965` | 454×454 | In the manifest; download the device in SDK Manager before building |
| Venu 3 | `venu3` | 454×454 | In the manifest; download the device in SDK Manager before building |

Ready-to-sideload binaries for the built devices are in `bin/sideload/` (and also in `website/downloads/`).

## SDK setup

The project targets **Connect IQ SDK 9.3.0** (simulator 5.2.0).

1. Install [Garmin Connect IQ SDK Manager](https://developer.garmin.com/connect-iq/sdk/).
2. Install SDK 9.3.0 and the device packages you need (`epix2`, `epix2pro42mm`, `epix2pro47mm`, `epix2pro51mm`, `fenix847mm`, and optionally `fr265`, `fr965`, `venu3`).
3. You can also open this folder in VS Code with the Connect IQ extension and build from there.
4. Keep your developer key **local**. It is not in this repository. Typical location on a Mac:

   `~/Documents/Garmin/developer_key.der`

   The build scripts point at that path with `-y`; they do not embed the key. Do not commit `*.der`, `*.pem`, or any `developer_key*` file. `.gitignore` already excludes them.

## Build

From the project root:

```bash
# epix2 only — writes bin/AirbusPFD.prg
./build.sh

# every manifest device that is installed in SDK Manager — writes bin/<device>/AirbusPFD.prg
# devices that are not downloaded are skipped
./build-all.sh
```

Sideload-ready copies of the last successful builds live in `bin/sideload/` as `AirbusPFD-<device>.prg`. Copy a new build there if you want to keep that folder up to date.

## Sideloading

Quit **Garmin Express** and **Google Drive** first, so they do not lock the watch when it is mounted.

Copy the matching `.prg` to `GARMIN/APPS` on the watch and name it **`AirbusPFD.prg`** (the watch expects that filename).

### Mac

1. Install the free [OpenMTP](https://openmtp.ganeshrvel.com/) app.
2. Plug the watch in and open it in OpenMTP.
3. Copy the device’s `.prg` into `GARMIN/APPS`.
4. Rename it to `AirbusPFD.prg` if it is not already called that.
5. Eject/unplug, then on the watch choose the AirbusPFD face.

### Windows

1. Plug the watch in and open it in File Explorer.
2. Drag the device’s `.prg` into `GARMIN/APPS`.
3. Rename it to `AirbusPFD.prg` if it is not already called that.
4. Eject/unplug, then on the watch choose the AirbusPFD face.

### To remove it

Switch the watch to a different face first, then delete `AirbusPFD.prg` from `GARMIN/APPS` with OpenMTP (Mac) or File Explorer (Windows) and unplug. Nothing else is installed, so that removes it completely.

## Website

The `website/` folder is the **SimWatch** download page. It is planned to go live at [https://watchfaces.simjim.uk/](https://watchfaces.simjim.uk/) via GitHub to Cloudflare Pages, the same route as [plates.simjim.uk](https://plates.simjim.uk/). It is **not deployed yet**.

The page is a free download: pick a watch from the dropdown, then download the matching `.prg`. Source cutouts and `sideload.zip` are deliberately left out of this folder.
