# LARPLOG for iPhone

Moves the iPhone's GPS location from the iPhone itself, using Apple's developer location-simulation service (the one Xcode uses). Not for the App Store: it's installed with SideStore. **Setup: see [SETUP.md](SETUP.md).**

## How it works

- **LocalDevVPN** (App Store) makes a loopback tunnel so the app can reach the iPhone's own developer service at `10.7.0.1`.
- **idevice** (MIT, <https://github.com/jkcoxson/idevice>) speaks the protocol: pairing file › CoreDeviceProxy › RSD › DVT LocationSimulation. It also mounts the personalized developer disk image (downloaded on the phone from <https://github.com/doronz88/DeveloperDiskImage>).
- `LARPLOG/Bridge/larp_link.c` is a small C layer over idevice; the SwiftUI app calls it.
- While a plan plays, the app sends a new position every second and keeps itself alive with background location updates.

## Building

GitHub Actions builds an unsigned `LARPLOG.ipa` on every push (`.github/workflows/build.yml`): it builds idevice for `aarch64-apple-ios` at a pinned commit, generates the Xcode project with XcodeGen and builds without signing. SideStore signs it on install. Download it from the run's artifacts, or from Releases for `v*` tags.

Locally on a Mac: run the same steps as the workflow (needs Rust, Xcode 16 and `brew install xcodegen`).

## Layout

- `LARPLOG/` SwiftUI app (Home, Location Larp, Setup), neon style matching the Android app.
- `LARPLOG/Resources/destinations.json` same cities, spots and world wonders as Android.
- `project.yml` XcodeGen project.

## Status

Not yet tested on a real iPhone.
