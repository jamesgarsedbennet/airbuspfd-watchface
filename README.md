# AirbusPFD

An Airbus A320-style Primary Flight Display (PFD) watch face for Garmin Connect IQ. It is a sideloaded app, not a Connect IQ Store listing.

This repository holds the Connect IQ project and the SimWatch download page, which is live at [watchfaces.simjim.uk](https://watchfaces.simjim.uk/).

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

Twelve device ids are in `manifest.xml` and all of them build with `./build-all.sh` (SDK 9.3.0). Each device needs **its own `.prg`** (for example the Forerunner 165 and the Forerunner 165 Music are separate files).

**Real-watch testing:** only the **epix Gen 2** has been run on a real watch. Every other model was checked in the Garmin Connect IQ simulator (SDK 9.3.0 / simulator 5.2.0): it launches, draws the tapes, horizon, ladder and bitmaps, shows the low-power view, and stays well inside the memory limit (about 30 kB peak of 123.8 kB). It should work, but it has not been confirmed on real hardware.

| Model | Device id | Screen | Real-watch tested? | Prebuilt file |
|---|---|---|---|---|
| epix Gen 2 | `epix2` | 416×416 | **Yes** | `AirbusPFD-epix2.prg` |
| epix Pro (Gen 2) 42mm | `epix2pro42mm` | 390×390 | No (simulator only) | `AirbusPFD-epix2pro42mm.prg` |
| epix Pro (Gen 2) 47mm | `epix2pro47mm` | 416×416 | No (simulator only) | `AirbusPFD-epix2pro47mm.prg` |
| epix Pro (Gen 2) 51mm | `epix2pro51mm` | 454×454 | No (simulator only) | `AirbusPFD-epix2pro51mm.prg` |
| fēnix 8 47mm / 51mm | `fenix847mm` | 454×454 | No (simulator only) | `AirbusPFD-fenix847mm.prg` |
| Forerunner 165 | `fr165` | 390×390 | No (simulator only) | `AirbusPFD-fr165.prg` |
| Forerunner 165 Music | `fr165m` | 390×390 | No (simulator only) | `AirbusPFD-fr165m.prg` |
| Forerunner 265 (46mm) | `fr265` | 416×416 | No (simulator only) | `AirbusPFD-fr265.prg` |
| Forerunner 965 | `fr965` | 454×454 | No (simulator only) | `AirbusPFD-fr965.prg` |
| Venu 3 (45mm) | `venu3` | 454×454 | No (simulator only) | `AirbusPFD-venu3.prg` |
| vívoactive 5 | `vivoactive5` | 390×390 | No (simulator only) | `AirbusPFD-vivoactive5.prg` |
| vívoactive 6 | `vivoactive6` | 390×390 | No (simulator only) | `AirbusPFD-vivoactive6.prg` |

Known limitation: on the **vívoactive 5** the three-digit numbers on the two side tapes are clipped slightly, because this watch has no scalable (vector) fonts. Everything else displays normally in the simulator.

Ready-to-sideload binaries are in `bin/sideload/` (and also in `website/downloads/`).

### Developer notes

- Per-device behaviour lives in one view file. Functions marked `(:legacy)` are the original epix Gen 2 versions and are compiled for `epix2` only, so the epix Gen 2 build stays byte-identical to the tested one. Functions marked `(:safe)` are device-adapted copies (guarded Activity fields, font-width fallbacks, tape tick/label spacing) used for every other device. `monkey.jungle` selects them with `excludeAnnotations`.
- Some devices (vívoactive 5 / 6) have no barometer fields in `Activity.Info`, so those reads are guarded with `has` checks.

## SDK setup

The project targets **Connect IQ SDK 9.3.0** (simulator 5.2.0).

1. Install [Garmin Connect IQ SDK Manager](https://developer.garmin.com/connect-iq/sdk/).
2. Install SDK 9.3.0 and the device packages you need (`epix2`, `epix2pro42mm`, `epix2pro47mm`, `epix2pro51mm`, `fenix847mm`, `fr165`, `fr165m`, `fr265`, `fr965`, `venu3`, `vivoactive5`, `vivoactive6`).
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

If a script says `Permission denied`, make it executable once with `chmod +x build.sh build-all.sh`, or run it as `zsh build-all.sh`.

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

The `website/` folder is the **SimWatch** download page, live at [https://watchfaces.simjim.uk/](https://watchfaces.simjim.uk/). It is served by the Cloudflare Worker `simwatch` (`worker.js` and `wrangler.toml` in this repo), which also hosts the static assets, like [plates.simjim.uk](https://plates.simjim.uk/).

The page is a free download: pick a watch, then download the matching `.prg`. `index.html` and `watches.html` are identical. Source cutouts and `sideload.zip` are deliberately left out of this folder.

The Worker counts each successful download of a `.prg` file (not page views). HEAD requests, obvious bots, and mid-file Range resumes are ignored. Totals and per-model counts live in a Cloudflare D1 database named `simwatch-downloads`. No personal data is stored (no IP addresses).

- The page shows a small total such as “12 downloads”, hidden if the count cannot be loaded.
- JSON counts: [https://watchfaces.simjim.uk/api/stats](https://watchfaces.simjim.uk/api/stats) — `{ "total": N, "models": { "epix2": n, … } }`.

To reset the counters (for example after a test):

```bash
npx wrangler d1 execute simwatch-downloads --remote --command "DELETE FROM counts;"
```

Or in the Cloudflare dashboard: D1 → `simwatch-downloads` → run `DELETE FROM counts;`.
