# Development Instructions for greatlem0n-os

A personal bootc desktop and home-server image on vanilla **Fedora Silverblue
45**, published as `ghcr.io/isaiahaguilera/greatlem0n-os:stable`. It runs on
the maintainer's mini PC (no monitor: RDP, Guacamole and SSH) and in the test
VM `greatlem0n-zest`. This file says how things work **now**; history and
the reasons behind decisions live in `docs/` (linked below).

## Companion Repo: dotfiles

The maintainer's PC is described by two repos, and each must know about the
other. This one is the OS. The **private** dotfiles repo
(`~/Documents/dotfiles`) holds personal config and everything specific to that
PC, including what runs on it, its hardware and firmware, and its known quirks.

- **Before advising on the PC or changing what the image ships, read the
  dotfiles' `AGENTS.md`** and the docs it points to: a change here can break or
  duplicate something there.
- **Where a change goes:** useful on any machine running this image and safe
  to publish: here. Personal, private or tied to the PC: the dotfiles.
- **Keep both sides true:** when something moves between the repos, or a
  change here makes the dotfiles' docs wrong, say so and offer the matching
  dotfiles edit in the same session.
- **This repo is public:** never copy the dotfiles' contents here. Private
  details stay in the agents' memory, not in this file. The limits on editing
  the dotfiles are in "Standing rules" below.

## Before Every Commit

1. **Conventional Commits**, for every commit and PR title:
   `<type>[scope]: <description>` (`feat`, `fix`, `docs`, `chore`, `build`,
   `ci`, `refactor`, `test`; `!` for breaking). Examples:
   `.github/commit-convention.md`.
2. `just lint` (ShellCheck on every shell script, as in CI), and `bash -n` on
   each changed file separately (`bash -n a b` only checks `a`).
3. YAML: `python3 -c "import yaml; yaml.safe_load(open('file.yml'))"`.
4. `just --list` and `just check` when the Justfile or a recipe file changes
   (`just fix` repairs the formatting).
5. Commit without asking once the change is done and verified; **confirm
   every push** (see "Working With the Maintainer").
6. README.md's "What Makes this Image Different?" section and its "Last
   updated" date follow any change to packages, Flatpaks or system
   configuration.
7. The attribution lines in "Attribution" below.

Never commit `cosign.key` or anything from `iso/*.local.toml`.

## Repository Layout

```
├── Containerfile          # The image: ctx stage, brew stage, FROM silverblue:45 (pinned by digest), 3 RUN phases, lint
├── Justfile               # Local commands: just build, disk images, the test VM (zest-vm-*)
├── build/                 # Build-time scripts, run by build/build.sh by name
│   ├── build.sh           # Phase runner: packages | config | check
│   ├── 02-system-config.sh  # Builds /usr/bin/zest from custom/zest/*.just; enables sshd, podman.socket
│   ├── 04, 10-35-*.sh     # Package scripts (04 base list; 10 foundation/codecs/repos; 20 tools; 22 fonts; 24 starship; 30 extensions; 35 Tailscale)
│   ├── 11/12/13-*.sh      # VS Code, cloudflared, Claude Desktop (vendor repos)
│   ├── 14-proton.sh       # Proton Mail Bridge, Lumo, Drive CLI (pinned downloads, checked)
│   ├── keys/              # Public signing keys the build scripts check against
│   ├── 40/50/60-*.sh      # Config: Flatpak lists and services, hidden menu entries, services and timers
│   ├── 90-cleanup.sh      # Removes repo files and build leftovers (lint must pass)
│   ├── 99-checks.sh       # Fails the build if anything promised is missing
│   ├── copr-helpers.sh    # copr_install_isolated
│   └── tests/             # Script tests 99-checks.sh runs (update-check.sh)
├── system_files/          # etc/ and usr/ are copied onto / (README.md isn't)
├── custom/
│   ├── zest/*.just        # Recipes for the `zest` command
│   └── flatpaks/*.preinstall  # The full Flatpak list (opt-in, see "Flatpaks")
├── iso/                   # bootc-image-builder configs (disk.toml, iso.toml, zest-vm.toml.example; *.local.toml is secret)
├── docs/                  # Plans, research and decisions (not in the image)
└── .github/
    ├── workflows/         # build.yml, validate-*.yml, renovate.yml, stuck-updates.yml, clean.yml
    ├── scripts/           # rechunk.sh, promote.sh (+ tests/promote.sh), lint-shell.sh
    └── renovate.json5
```

## How the Image Is Built

- **`Containerfile`:** a `ctx` stage holds `build/`, `custom/` and
  `system_files/`; a `brew` stage pins `ghcr.io/ublue-os/brew` by digest;
  `FROM quay.io/fedora/fedora-silverblue:45@sha256:…`. Then
  `build/build.sh packages` (mounts only `build/`, so a config-only change
  reuses the cached package step), the Homebrew files copied from the brew
  stage, `build.sh config`, `build.sh check`, and
  `bootc container lint --fatal-warnings`.
- **`build/build.sh`** lists every script **by name**, in run order. Never use
  a glob: `[1-3]*.sh` would also catch `11`–`14` and change the order.
  Numbering: `0x` and `1x`–`3x` install packages, `4x`–`8x` place config and
  enable services (their unit files exist by then), `90` cleans up, `99`
  checks.
- **Config phase:** a collision check refuses any `system_files/etc` or `usr`
  file that would overwrite one the image already has (a file Fedora starts
  shipping would otherwise be replaced unnoticed); list a deliberate override
  in `intended_overrides` with a reason. Then the copy, `02`, `40`/`50`/`60`,
  `glib-compile-schemas --strict` (a mistyped key fails the build) and
  `dconf update` last.
- **Local build:** `just build` (default `greatlem0n-os:stable`; it removes
  the previous build's image, ~10 GB each). `just build <image> <tag>` for
  another name.

### Where things go

| Change | Where |
|---|---|
| A Fedora package | `build/20-tools.sh` (one array per row of the inventory's section 3) or `build/04-packages.sh` |
| A vendor repo package | its own numbered script like `11-vscode.sh`; the repo file is removed in `90-cleanup.sh` (repos don't work at runtime in bootc images) |
| A COPR package | `copr_install_isolated` from `build/copr-helpers.sh` (enable, install, disable) |
| A GitHub release download | pin version and sha256 under `# renovate: datasource=github-release-attachments depName=owner/repo`, then `NAME_VERSION=` and `…_SHA256=` (see `24-starship.sh`: when the release's checksum file holds only a hash, pin that file's sha256) |
| A vendor RPM with no repo | pin the version, check the vendor's signature before installing, and give Renovate a `customDatasources` entry (see `14-proton.sh`) |
| A config file | `system_files/etc/…` or `system_files/usr/…` at its installed path |
| A service or timer | unit in `system_files/usr/lib/systemd/…`, enabled in `build/60-services.sh` |
| A `zest` recipe | `custom/zest/<topic>.just` |
| An app for the user | Flatpak list (below) or the user's own Homebrew |

Rules: `dnf5 -y` only (never `dnf`, `yum`, `rpm-ostree` at build time); our
own units and helpers are named `greatlem0n-*`; remote-access rules (polkit,
udev) go in `/usr` so `/etc` stays free for fixes on the machine. Kernel
arguments (`kargs.d`) apply only through `bootc`, not `rpm-ostree upgrade`, and
only when a new image is installed: check `/proc/cmdline` after the reboot.

**Comment every logical piece (maintainer, 2026-12-02):** every script
section, config file and override starts with a comment saying what it does,
where it's installed, and which repo file wires it up, so someone reading only
that file can find everything connected to it. Files copied from upstream cite
the upstream path (such as `ublue-os/bluefin (system_files/shared/…`); a
deleted file of ours is cited as a working `git show <commit>:<path>`.

## Runtime Behavior

- **Updates:** `greatlem0n-update-system.timer` stages the next image with
  `bootc upgrade` (never a reboot), `-flatpak` and `-brew` timers update
  Flatpaks and Homebrew, all at 4 am, skipped on battery. `zest update` runs
  all three now; `zest toggle-updates` turns them off or on and leaves
  `/etc/greatlem0n-os/updates-off`, which every `greatlem0n-update-*.service`
  checks. A new update service needs that `ConditionPathExists=!` line and a
  `TimeoutStartSec` (2h); `99-checks.sh` fails without either. Fedora's
  `bootc-fetch-apply-updates.timer` (it reboots) stays off.
- **Staleness warning:** `/usr/libexec/greatlem0n-update-check` prints one
  line when the newest image is over 7 days old, or when an update is staged
  and the running image is over 14 days old (its age, not how long the update
  has waited); as a GNOME notification per login and in interactive
  shells. Test: `GREATLEM0N_NOW=$(( $(date +%s) + 8*86400 )) /usr/libexec/greatlem0n-update-check`.
  It's the safety net for any silent CI stop.
- **Firmware updates (2026-12-17):** image updates never touch firmware, and
  Fedora relies on GNOME Software (not in zest) to fetch fwupd's update list,
  so nothing ever looked. zest turns on Fedora's `fwupd-refresh.timer` (list
  only, about once a day) and the same check adds a line, and a separate
  notification, when fwupd's `/run/motd.d/85-fwupd` says devices have
  updates (its first non-blank line; the file starts with a blank one).
  Never installed automatically: a bad Secure Boot write can stop the PC
  booting. `99-checks.sh` fails if fwupd rewords that message.
- **The `zest` command:** `/usr/bin/zest` is an executable justfile (plain
  `just`, no ujust), built by `02-system-config.sh` from
  `custom/zest/*.just` in name order and parsed in the build. Rules
  (maintainer, 2026-12-02): only recipes the maintainer actually uses, only
  ones that depend on the image (personal ones go in the dotfiles' `just -g`),
  `[group(...)]` and a `#` description on every public recipe, each file
  stands alone (no calls across files), sudo inside the recipe, never run
  `zest` as root.
- **Flatpaks (opt-in, 2026-12-02/03):** `flatpak-preinstall.service` runs at
  every boot but installs only Bazaar, Extension Manager, Mission Center and
  Brave (`system_files/usr/share/flatpak/preinstall.d/`). `zest
  install-flatpaks` creates `/etc/greatlem0n-os/flatpaks-on` and links each
  list from `/usr/lib/greatlem0n-os/flatpaks/` (copied from
  `custom/flatpaks/` by `40-flatpaks.sh`) into `/etc/flatpak/preinstall.d/`;
  `/usr/libexec/greatlem0n-flatpak-links` keeps those links in step before
  every boot's sync, so removing an app from a list removes it from machines.
  Never make `/etc/flatpak/preinstall.d` itself a link: ostree then refuses
  every update. The service gives up after 2 hours so a stuck download gets
  retried. Bazaar replaces GNOME Software. **FlatPark** is in Bazaar by
  default with Bluefin's filter (Flathub wins for apps on both); its off
  switch is Bazaar's "Flathub Results Only".
- **Homebrew:** only ublue's tarball, `brew-setup.service` (unpacks it at
  first boot, owner UID 1000), the `profile.d` files and the limits file come
  from the brew stage; system programs come before Homebrew on PATH. System
  services start brew through `/usr/bin/bash -c` (SELinux won't let systemd
  run files under `/home`). No Brewfiles in the repo: Homebrew is the place
  for personal extras.
- **Shell:** login shells stay bash; `/etc/profile.d/zz-greatlem0n-fish.sh`
  swaps an interactive bash on a terminal for fish (not for root, `bash -c`,
  `AUTO_FISH=0`, or after `zest toggle-fish`). The switch skips Fedora's
  `~/.bashrc` PATH setup, so `greatlem0n-local-bin.fish` adds existing
  `~/.local/bin` and `~/bin` directories to interactive non-root fish shells
  without moving existing entries. starship's stock prompt is on.
- **Desktop defaults** are in `zz0-greatlem0n-os.gschema.override` and, for
  the three command shortcuts, `/etc/dconf/db/distro.d/50-greatlem0n-shortcuts`.
  Defaults only: a user's change wins. `greatlem0n-dconf-update.service`
  rebuilds dconf at every boot. A `[schema:GNOME]` key beats a plain one in a
  GNOME session. fastfetch's config was generated with Python's `json` so the
  Nerd Font glyphs survive: never regenerate it with `fastfetch --gen-config`.
  The login screen keeps Fedora's logo (the lemon covered the password prompt).
- **Remote access (polkit):** `40-greatlem0n-remote-desktop.rules` applies
  only to remote sessions (`subject.active && !subject.local`) and matches each
  action exactly. polkit counts only a session with a seat as local, so SSH
  gets RDP's answers: test with `pkcheck --action-id <id> --process $$` over
  SSH. Settings' Unlock (Users, Remote Login, Printers) works over RDP because
  those actions ask once for wheel (fixed 2026-12-06); the device name in
  About stays greyed (use `hostnamectl hostname`). Reboot, power off, suspend
  and hibernate always ask; `99-checks.sh` fails if logind adds an action that
  implies them. **GDM 51.2 (2026-12-08, CVE-2026-132858)** asks polkit before
  an RDP login. Fedora's `20-gnome-remote-desktop.rules` (gnome-remote-desktop
  51.1) lets `gnome-remote-desktop.service` through; an RDP login worked in
  the VM with it alone (2026-12-16), so our own stopgap rule was removed.
  `99-checks.sh` asks Fedora's rule (it must grant the service and nothing
  else) and stops the build if any other rule grants the action. Test it
  with a real RDP login only: `pkcheck --process <PID>` can't see
  `system_unit`, so it always says `auth_admin` (2026-12-17). Remote
  Login credentials live in a file GNOME Remote Desktop reads at start (not
  the TPM, on purpose): after setting them, restart `gnome-remote-desktop`.
  **Black screen from the Mac's Windows App (2026-12-23):** its `.rdp` file
  needs `use redirection server name:i:1` (export, edit, import); without it
  the login after GNOME's redirect fails with `MIC verification failed` in
  `journalctl _COMM=gnome-remote-de`. Nothing to change on the PC.

## CI and Publishing

- **`build.yml`** ("Build Image"; its job **"Build and push image"** is the
  branch's required check, keep the name): runs on every PR (no paths filter,
  or PRs that skip it would wait forever), on pushes to `main` except docs-only
  ones, and by hand. **No schedule**: GitHub runs schedules hours late, which
  races Fedora deleting old base digests; Renovate's Fedora digest bumps drive
  the builds. Build with 3 tries, then chunkah rechunks the image into up to
  128 content-based layers (`.github/scripts/rechunk.sh`; on failure the plain
  image is published with a warning). Exit rule: turn chunkah off if it needs
  fixing by us more than about twice by 2027-01-10.
- **Publishing (main only):** push the fixed tag `:candidate` and keep that
  digest → `cosign sign` the digest once → check it with the containers
  policy machines use → `.github/scripts/promote.sh` copies that exact
  manifest (`skopeo copy --preserve-digests`) to every tag in `RELEASE_TAGS`
  → check every tag has the digest. So no release tag ever points at an
  unsigned image, and all have one digest. PR builds publish nothing. Main
  runs queue (never cancelled mid-publish).
- **After a red main run:** before "Promote", no release tag moved. During it,
  the dated tags may have, but `:stable` goes last, so machines stay on the
  last good build. After it, the release may be complete: compare the tags'
  digests with the one in the "Push candidate" log. Try again with a new run
  from `main` (`gh workflow run build.yml`), not by re-running an old one: that
  rebuilds its old commit and could replace a newer release.
- **Tags:** `stable`, `stable.YYYYMMDD`, `YYYYMMDD` (the `zest` tags were
  dropped 2026-12-23, so `:zest` gets no more updates). The run summary shows
  commit, date, digest and the download size since the previous `:stable`.
- **Others:** `validate-shellcheck.yml` (every shell script in the repo, through
  `.github/scripts/lint-shell.sh`), `validate-flatpaks.yml` (every preinstall ID exists on
  Flathub, by full ref), `validate-justfiles.yml`, `validate-renovate.yml`;
  each fails if it finds no files. `renovate.yml` every 6 hours; `stuck-updates.yml` daily (see "Renovate and Merging"); `clean.yml`
  weekly (deletes versions over 90 days, keeps 7 tagged and 7 untagged). Disk
  images are only built locally (`just`).
- **Workflow edits** need `gh auth refresh -s workflow` for PR merges; direct
  pushes to `main` work for the maintainer (admin bypass of the required
  check).

**When the build fails pulling the base image** (Fedora deletes old
Silverblue digests within about a day, and Renovate can be quiet for hours):
1. Confirm the pin is gone: `skopeo inspect docker://quay.io/fedora/fedora-silverblue:45@<pinned>`
   fails (exit 125 alone isn't proof).
2. Read the current one: `skopeo inspect --format '{{.Digest}}' docker://quay.io/fedora/fedora-silverblue:45`.
3. Bump the pin in `Containerfile`, commit, push with the maintainer's OK,
   check the build (precedent: ecd9ae2, 2026-12-15).

## Signing (cosign v2, deliberately)

- Machines verify through `policy.json` (default `reject`, an open `""`
  entry per transport, our repo `sigstoreSigned` with `keyPath`
  `/etc/pki/containers/greatlem0n-os.pub` and `signedIdentity:
  matchRepository`). `bootc switch --enforce-container-sigpolicy` refuses a
  policy whose default is `insecureAcceptAnything`; `99-checks.sh` checks the
  shape and our whole rule, and CI's signature test uses the rule from the
  shipped file. `cosign.pub` must equal the installed key (CI compares them).
- **Stay on cosign v2** (`cosign-release: 'v2.6.6'`; Renovate holds
  `sigstore/cosign` at `<3`). v3 writes `sigstore.bundle.v0.3` referrers that
  containers-image can't read, so every update would be rejected; confirmed
  2026-10-29 on eaglesnest-os. `cosign verify` still passes, so it's not a
  test: CI's "Verify signature with containers policy" step is. Revisit when
  containers/container-libs#388 and coreos/rpm-ostree#5509 ship in Fedora.
- **Keep static keys; don't move to keyless OIDC**: `policy.json`'s fulcio
  mode needs a `subjectEmail` that Actions certificates don't carry.
- Test a signing change on its own: after CI signs one image, run
  `skopeo copy --policy <policy.json> --registries.d system_files/etc/containers/registries.d docker://ghcr.io/isaiahaguilera/greatlem0n-os:stable dir:/tmp/sigtest`.

## Renovate and Merging

- **Auto-merge by default (maintainer, 2026-12-09):** they check PRs rarely,
  so `automerge: true` merges every update once "Build and push image"
  passes: base-image digests (no wait), workflow updates (majors included),
  the bootc-image-builder digest, GitHub release downloads in `build/`, the
  chunkah image, pre-commit hooks, and the Proton apps. Everything but base
  digests and the Proton apps waits 3 days (GitHub's own `actions/*` exempt;
  chunkah updates without waiting if the registry gives no date). Manual only:
  a new Fedora major (dashboard approval; **stay on 45 until Fedora 46 is
  released**) and cosign v3.
- **No "wait is over" status (2027-01-02):** `statusCheckWhen` turns off
  Renovate's `renovate/stability-days` status, because the app may not write
  commit statuses and the 403 aborted nearly every run from 2026-12-12 (the runs
  still showed green). The 3-day waits still hold. Don't grant the permission:
  the app could then fake the required check.
- **Two alarms (2027-01-02):** both fail a run so GitHub can email the
  maintainer. `RENOVATE_EXIT_CODE_FOR_ERRORS` in `renovate.yml` turns an aborted
  Renovate run red (one can be harmless, several in a row aren't: read
  `"result":` in the log). `stuck-updates.yml` fails once a day while a Renovate
  PR has been open over 7 days: its build keeps failing, so read that build's log.
- **Known gap:** PR builds skip the publish half, so an update to the
  publishing tools can merge and then fail every main build. The staleness
  warning covers it.
- `gh pr merge` on a stale workflow PR fails without the `workflow` scope:
  tick the PR's rebase box on the Dependency Dashboard, run
  `gh workflow run Renovate`, then merge.

## Testing

- **VM `greatlem0n-zest`** (192.168.122.45, 8 GiB, Secure Boot, TPM)
  follows `:stable`. **On demand since 2026-12-16 (maintainer):** autostart
  is off and it's normally shut off, freeing the RAM. Start it with
  `sudo virsh -c qemu:///system start greatlem0n-zest` for a test, then
  shut it down. Update it with
  `ssh -i ~/.ssh/greatlem0n-zest_ed25519 isaiahaguilera@192.168.122.45 'sudo -n bootc upgrade'`
  and a reboot (the maintainer runs `ssh-add` first: the key has a
  passphrase; a PC reboot clears it). A VM made with `just zest-vm-create`
  starts on a local image: switch it to `:stable` with the command the recipe
  prints. Remote Login is on in the VM (the maintainer's
  credentials): test RDP with an RDP client on the PC.
- **Which changes need the VM first** (the PC has no monitor, so an image
  that won't boot or blocks RDP and SSH can only be fixed at the machine):
  Fedora majors, build or CI changes, GDM, polkit or remote-desktop rules,
  kernel arguments, and big package swaps. Routine nightly updates (Fedora's
  daily refresh, Renovate bumps) don't: if one breaks something while RDP or
  SSH still works, `bootc rollback` covers it. The VM stops being needed only
  if the PC gets a way back that doesn't depend on the image (automatic
  rollback after a failed boot, or a remote console).
- **What the VM can't test:** anything only the PC uses, such as the
  libvirt/QEMU host packages (the VM hosts no VMs) or the PC's drives. Say so
  up front when proposing such a change; its first real test is the PC.
- Check after an update: `bootc status` (image, `containerPolicy`, digest),
  `systemctl --failed` (the PC's known failures are in the dotfiles), `zest`, `sshd` and `gnome-remote-desktop` active, the
  three update timers listed, an RDP login.
- **After a VM test, before the PC reboots onto that image**, its staged
  digest must equal the one the VM booted and passed (Renovate can build in
  between).
- Rollback: `sudo bootc rollback` and a reboot.

## Status and Plans

- **Now (2026-12-23):** the move from Bluefin is finished
  ([design](docs/superpowers/specs/2026-12-16-make-zest-official-design.md),
  [plan](docs/superpowers/plans/2026-12-16-make-zest-official.md)). The PC and
  the VM follow `:stable`, the `zest` tags are gone, and Bluefin is unpinned:
  the fallback is the previous `:stable`.
- **Keep the full libvirt/QEMU and `git` packages** (maintainer, 2026-12-16):
  slimming them saves only about 53 MiB and the VM can't test it. Don't
  propose it again.
- **Proton Mail Bridge and Lumo (2026-12-23), Drive CLI (2026-12-24):**
  `build/14-proton.sh`; the
  design, its limits and what's left to check on the PC are in
  [docs/proton-apps-plan.md](docs/proton-apps-plan.md). A build never reads
  Proton's version files, so they can't block Fedora's updates.
- **Planned, one step at a time when the maintainer asks:** replace the P-256
  image signing key with RSA-4096 by the end of 2027
  ([plan](docs/signing-key-plan.md)). Machines must trust both keys before CI
  signs with the new one, and P-384 fails the containers policy check.
- **Parked (don't start unprompted):** the AI ideas
  ([research](docs/ai-integration-research.md); the cleanup they waited for is
  done); SSH post-quantum hardening (OpenSSH 10.6 already prefers ML-KEM; an
  `sshd_config.d/05-` drop-in tested against the Windows PC, ShellFish and
  Apple Shortcuts first); Flatseal-style overrides in the dotfiles.
- **Base choice:** our own Silverblue image because it depends on Fedora, not
  on Bluefin. Dakota (Bluefin on GNOME OS) is the alternative the maintainer
  may revisit at its GA with a VM trial; they only *lean* to Fedora, so don't
  record it as decided. Research: [docs/next-base-image.md](docs/next-base-image.md).
- **History:** [migration plan](docs/silverblue-migration-plan.md),
  [Bluefin inventory](docs/bluefin-inventory.md) (every Keep / Replace / Drop
  decision), and `docs/superpowers/specs/` and `plans/`.

## Maintainer Notes

When an agent saves or changes a memory about the image or how to work on this
repo, mirror it here. Nothing else (maintainer, 2026-12-25): this repo is
public, so facts about the PC go in the dotfiles, and personal ones stay in
the agents' memory.

### Working With the Maintainer

- **TL;DR at the end (2026-12-03):** every recommendation or finding ends
  with a short plain summary: what was found, what's recommended, what the
  maintainer needs to decide. Short status answers count too (2026-12-19).
  It includes a **"What I need from you:"** section (2026-12-23): the
  decisions, approvals or actions being waited on, or "Nothing".
- **Plain, conventional words (2026-12-03):** no coined process terms (say
  "parts", not "sittings").
- **Answer first:** a question such as "can this be done?" is not a go. Answer
  it, then wait for an explicit go, above all for long or background work.
  Read the repo and fetch freely for context; no repo edits until the approach
  is agreed.
- **Commits and pushes (2026-12-02):** commit without asking once a change is
  done and verified, and report each in one line. Ask before committing
  anything that encodes an unmade decision, deletes something of theirs,
  touches secrets or signing, or changes how the machines behave. **Always
  confirm every push** and run `git pull --rebase` first: a push to `main`
  publishes the image the machines pull at 04:00.
- **Batch docs-only commits (2026-12-17):** commits that touch only Markdown
  (no build, nothing reaches the machines) stay local. Push them with the
  next real change, or ask once at the end of a piece of work; don't ask to
  push each one. Pushes still always need the maintainer's OK.
- **Batch suggestions:** while the maintainer tries an image, list their
  suggestions and build them together, not one build and VM reboot each.
- **Clean up this project's old images** (`podman system df`,
  `sudo podman images` for bootc-image-builder): old base or brew images when
  a pin changes, images pulled for a test. `just build` removes the previous
  build itself. Never touch the maintainer's own containers or their images,
  or the Bluefin image: it's eaglesnest-os's base.
- **Standing rules (collected 2026-12-15):**
  - The dotfiles repo (`~/Documents/dotfiles`) is the maintainer's: edit only
    when asked, never commit to it. One standing exception (2026-12-26): when
    work here sets up a new secret on the PC, add its name and location, never
    its value, to the dotfiles' secrets list in the same session. The dotfiles'
    `AGENTS.md` says how. Don't name the secret or its location in this repo.
  - Secrets never go in git. Never read `iso/zest-vm.local.toml` (not even
    with grep); Remote Login credentials are set by the maintainer only; don't
    read root-only secret files (shadow, SSH host keys, credstore,
    Tailscale/cloudflared state, `rclone.conf`, tokens); never print a token's
    value (test with `>/dev/null`); never put the maintainer's email in
    requests to outside services.
  - No subagents unless asked (fetching a web page through one is fine).
  - Claude Desktop stays an RPM.
- Single branch (`main`), surgical changes, risky ones tested in the VM
  first. A personal daily driver: calculated risk is acceptable.
- Sibling repo: [eaglesnest-os](https://github.com/isaiahaguilera/eaglesnest-os)
  (a family image bootstrapped from this one; same signing setup, built
  separately).

## Attribution

AI agents disclose the model actually running in a `Co-Authored-By` trailer;
Claude Code also adds its session link:

```text
Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_...
```
