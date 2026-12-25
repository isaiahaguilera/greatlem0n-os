# Proton Mail Bridge and Lumo in the Image

**First researched:** 2026-11-24. **Revised and built:** 2026-12-23 (new
research, and two review rounds with Codex, which reached the same design on
its own). The first version downloaded the latest release on every build; see
"What changed" below.

## Goal

Proton Mail Bridge and the Lumo desktop app in the image, updated with no
manual work. Lumo's Proton Mail connector reads mail through Bridge
([Proton](https://proton.me/support/lumo-connectors)), so they're used
together. Proton publishes both only as downloads, with no package repo.

## Design

`build/14-proton.sh` downloads one pinned version of each RPM, checks Proton's
signature, and installs both with `dnf5`.

| | Bridge | Lumo |
|---|---|---|
| Signature | Inside the RPM (OpenPGP) | minisign, in a `.sig` file next to each RPM (made for Lumo's own updater) |
| Key | `build/keys/proton-bridge.asc`, fingerprint `D51E64D3E63EDC3EEF7864CEE2C75D68E6234B07` | In the script; it's the key built into the app, the same in 0.5.9 and 0.5.12 |
| Newest version, read by Renovate only | `https://proton.me/download/current_version_linux.json` | `https://proton.me/download/lumo/desktop/linux/v1/version.json` |
| Starts by itself | Not from the image, but Bridge turns on its own start at login the first time it's opened | No |

- **Updates:** Renovate reads the version files (`customDatasources` in
  `.github/renovate.json5`), bumps the version in the script and merges once
  the image builds. The machines get it with the next image and a reboot.
- **No 3-day wait,** unlike other downloads: Renovate gets no release dates
  from a custom datasource. A signature proves the RPM is Proton's, not that
  the release is a good one.
- **The build also refuses** an RPM with another name or version, one that
  runs scripts at install, or one with files outside `/usr`. Bridge's key
  doesn't enter the image's own list of trusted keys.
- **Without weak dependencies:** Bridge's RPM recommends `gnome-keyring`, which
  would compete with oo7 for every app's saved passwords. `99-checks.sh` fails
  if it's there.
- **If Proton changes a version file,** only updates to that app stop.
  That's easy to miss: at most, Renovate's log and dashboard mention it. **If Proton's download server is down,** the build
  fails and the release tags stay on the last good image.

## Proton Drive CLI (added 2026-12-24)

`/usr/bin/proton-drive`, one program file from
`https://proton.me/download/drive/cli/`. It replaces a copy installed by hand
and never updated. It isn't in Homebrew.

- **No signature:** Proton only lists a SHA-512, in
  `https://proton.me/download/drive/cli/version.json`. Renovate pins it with
  the version, so a file changed later is refused, but it can't show that
  Proton's own server wasn't compromised.
- **Its output changes between versions,** and scripts outside this repo read
  it. Updates still merge by themselves (maintainer, 2026-12-24).
- A copy in `~/.local/bin` can run instead of the image's: remove it.
- **After a reboot, log in to the desktop once before using it.** Its sign-in is
  in the keyring (oo7), which starts at a desktop login and stops when you log
  out, so disconnect RDP instead of logging out. Without it the CLI fails with
  "Failed to load session from secrets". Ways to unlock it unattended were
  declined (maintainer, 2026-12-25).

## The Apps' Own Updaters

- **Bridge** updates itself into the home folder, so it can run ahead of the
  image, and `bootc rollback` doesn't undo that. Turn off automatic updates in
  Bridge's settings once per machine.
- **Lumo** installs an RPM into the system, which can't work on the image's
  read-only `/usr`. When a newer version is out it still asks "Update" or
  "Later" (tested with 0.5.9 on a read-only system): choose Later. "Update"
  asks for a password and has nowhere to install. Proton can also set a minimum version (0.5.2 on
  2026-12-23) that stops older ones from working until the image is updated.

## Start at Login

The image starts neither app (maintainer's choice, 2026-11-24). Bridge adds
itself to `~/.config/autostart` the first time it's opened (seen in the VM,
2026-12-23); its settings turn that off. Lumo can read mail only while Bridge
is running and signed in.

## Lumo's Permissions

Every connector action is approved automatically by default. Before connecting
mail, set sending to "Ask human" and deleting to "Deny" (Customize >
Connectors > Proton Mail > Functions).

## Why Not

- **Latest version on every build (the first design):** a changed version file
  would have failed every build, Fedora's security updates included, and the
  same commit could build different versions.
- **Flathub:** both are there now, but as unverified community packages, and
  Lumo's has no permission for the keyring it saves logins in. Worth another
  look if Proton takes them over.

## What Changed Since 2026-11-24

There's no daily build any more, Lumo's signature was found, both apps reached
Flathub, and Bridge 3.27.2 added support for oo7, this image's keyring.

## Still to Check on the PC

- [ ] Bridge and Lumo keep their sign-ins after a logout and a reboot.
- [ ] Lumo reads mail through Bridge.
- [ ] Whether Lumo's schedules run with its window closed, or logged out
      (Proton doesn't say).
