# Proton Mail Bridge and Lumo in the Image

**Researched:** 2026-11-24. **Status:** Parked. The design is agreed, but nothing
is built. The maintainer will pick a day to do it. Don't start without the go-ahead.

## Goal

Install Proton Mail Bridge and the Lumo desktop app in the image, and have them
update with no manual work. Proton doesn't publish either app in a repo or on
Flathub (as of 2026-11-24). It only publishes RPM downloads.

## Design

One script, `build/14-proton.sh`, in the shared `build/` folder, written the
same way as `13-claude-desktop.sh`. On every build it:

1. Reads Proton's version file for each app.
2. Downloads the current RPMs.
3. Checks each download.
4. Installs both with `dnf5`.

There's no Renovate rule and no version pinned in git. The daily scheduled build
picks up new releases. **Accepted trade-off:** the same commit can build
different versions on different days.

| | Bridge | Lumo |
|---|---|---|
| Version file | `https://proton.me/download/current_version_linux.json` (documented, used by Bridge itself) | `https://proton.me/download/lumo/desktop/linux/v1/version.json` (undocumented, found in the JavaScript behind the download page) |
| Version on 2026-11-24 | 3.27.2 | 0.5.9 |
| RPM link | Given in the version file | Given in the version file (served from `lumo.protondownload.com`), with a SHA-512 |
| Check | **Signed RPM.** Import Proton's key, but only after its fingerprint matches the value written into the script. Then `dnf5` verifies the signature | **Not signed.** Compare against the SHA-512 in the version file |
| Installs to | `/usr/lib/protonmail`, `/usr/bin` | `/usr/bin/lumo-desktop` (a single binary, about 7 MB, webkit2gtk, not Electron) |
| `/opt` or install scripts | None | None |
| Extra dependencies | `dejavu-sans-fonts` (dnf pulls it in) | None beyond what the image has |
| Autostart | **None** (maintainer's choice) | None |

Bridge signing key (from `https://proton.me/download/bridge/bridge_pubkey.gpg`):

```
pub   rsa4096 2017-12-22 [SC]
      D51E64D3E63EDC3EEF7864CEE2C75D68E6234B07
uid   Proton Technologies AG (ProtonMail Bridge developers) <bridge@protonmail.ch>
```

## Safeguards and Limits

- **A failure stops the build.** If a version file disappears or changes format,
  or a check fails, the script exits with an error. The build fails, GitHub
  sends an email, and the machine stays on the last good image. The Lumo file is
  the most likely to break someday, because it's undocumented.
- **The Lumo check has a limit.** The SHA-512 catches a broken download. It can't
  catch a compromised Proton server, because the checksum comes from the same
  server. Without a signature, that's the best available.
- **Bridge updates itself as well.** By default, Bridge silently downloads
  updates into the home folder, so it can run ahead of the image version. That's
  harmless. Turning auto-update off in Bridge's settings leaves updates to the
  image.

## Where It Fits

- **`:stable` (Bluefin):** add the script to `build/`. `build/build.sh` runs it
  with the other numbered scripts.
- **`:zest`:** `build/zest/build.sh` lists the shared scripts it runs, so add
  `14` to that list. This belongs in the fill-in phase of
  [silverblue-migration-plan.md](silverblue-migration-plan.md).
- Either order works. Building it on `:stable` first doesn't make extra work for
  zest.

## Before Building

Facts from 2026-11-24 may be out of date, so check these again first:

- [ ] Both version-file URLs still respond and have the same format.
- [ ] The Bridge key fingerprint still matches the one above.
- [ ] Proton still doesn't publish an official repo or Flatpak. If it does, use
      that instead.
- [ ] The RPMs still install only under `/usr`, with no install scripts
      (`rpm -qlp`, `rpm -qp --scripts`).
- [ ] Update `README.md` and `AGENTS.md` in the same commit, per the repo rules.
