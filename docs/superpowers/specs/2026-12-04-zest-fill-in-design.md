# Milestone 3 Design: Building the Bluefin Replacements Into :zest

Date: 2026-12-04. Part of [docs/silverblue-migration-plan.md](../../silverblue-migration-plan.md)
(phase 3, "Fill in"). Works from "Build order for milestone 3" in
[docs/bluefin-inventory.md](../../bluefin-inventory.md#build-order-for-milestone-3).

## Intent

greatlem0n-os is moving from Bluefin to its own image, `:zest`, on vanilla
Fedora Silverblue 45, so the maintainer is no longer at Bluefin's mercy.
Milestone 1 made a skeleton that boots in the VM. Milestone 2 decided every
Bluefin item: Keep, Replace or Drop. Milestone 3 builds the Keep and Replace
items, so the VM ends up doing everything the PC relies on today.

Before starting, the maintainer asked whether this is still a sound idea or
whether it is creating a bloated repo that Bluefin would have handled. The
answer, agreed on 2026-12-04, shapes this design:

- The image stays small because most of Bluefin was dropped.
- The real cost is upkeep: a Fedora upgrade every six months, and the
  occasional outside repo breaking a build.
- The bloat is in the docs (AGENTS.md is about 1,100 lines), not the image.

So milestone 3 has rules that keep it lean. The big docs cut waits for the
end, because most of AGENTS.md still describes the Bluefin build the PC runs.

## Goals

- Every build-order step from 0 to 26 is built (or checked, where milestone 1
  already built it) and works in the VM.
- The VM updates itself the way the PC will: system image staged at 4 am and
  never rebooted, Flatpak and Homebrew updated automatically.
- RDP and Guacamole work in the VM under the new, tighter polkit rules.
- The image stays lean. The target is under 200 lines of new script code
  outside `99-checks.sh`, reported at the end of each chunk; going over
  isn't a failure, but it gets explained. No new outside repo or download
  beyond the ones the inventory already approved (Tailscale's repo,
  `starship`, plus whatever source is picked for the Nerd Font symbols).

## Non-goals

- **CI** (build-order steps 27 and 28, `build-zest.yml`, signing `:zest`).
  That is the next phase.
- **Switching the PC**, and anything that changes `:stable`.
- **New features** beyond the inventory. "New taste ideas" (step 26) are
  tried in the VM and then come back as their own decisions.
- **The docs cleanup.** It happens at "Making it official" (see "The docs
  rule"), not in this milestone.
- Parked work: SSH post-quantum hardening, Proton apps.

## Anti-goals (would make this a failure even if it works)

- **Rebuilding Bluefin.** Lots of clever custom machinery: helpers,
  hook systems, wrappers. Where Fedora or systemd already does the job, use
  it.
- **Touching `:stable` by accident.** Changes to shared files reach the PC's
  image at the next 4 am update.
- **A reboot nobody asked for.** Any update path that applies itself.
- **Docs that grow with every step.**

## Constraints (standing rules)

- Never push `:zest` to a registry. Pushing commits to `main` needs the
  maintainer's OK each time.
- Shared files (`build/0*.sh`, `build/1*.sh`, `system_files/shared/`,
  `custom/zest/*.just`) also build `:stable`. Milestone 3 changes only
  zest-only files (`Containerfile.zest`, `build/zest/`, `system_files/zest/`).
  If a step seems to need a shared file, ask first.
- No `.github/workflows` edits in this milestone.
- Secrets never go in git. The VM's login file `iso/zest-vm.local.toml` is
  never read for its password.
- Comment every logical piece (AGENTS.md rule): what it does, where it is
  installed, and which file wires it up.
- Conventional commits with the attribution lines. Commit once a step is
  verified, reporting each commit in one line. Ask before committing anything
  that encodes a decision not yet made.
- Plain words. A TL;DR at the end of every recommendation.

## The lean rules (agreed 2026-12-04)

1. **A Fedora package or a systemd feature beats a script.** For example,
   the battery check is `ConditionACPower=true` in a unit file, not a script.
   Write our own only when Fedora has nothing.
2. **One file per custom piece**, with the header comment the AGENTS.md rule
   asks for.
3. **No new outside repo or download** without the maintainer's OK.
   Approved so far: Tailscale's repo, and `starship` (GitHub release,
   checksum, Renovate).
4. **Name our own pieces `greatlem0n-*`** (units and helpers), like the
   existing `greatlem0n-flatpak-links`, so a search finds all of them.
5. **Every step adds its checks to `99-checks.sh`.** Checks are the
   cheapest guard against breaking something two steps later.

## The docs rule (agreed 2026-12-04)

- **During milestone 3**, zest notes go into one short zest section of
  AGENTS.md (how things work now). Decisions and their history go into the
  plan or the inventory, not AGENTS.md. Memory mirrors AGENTS.md as before.
- **At "Making it official"**, deleting `Containerfile`, `build/bluefin/` and
  `system_files/bluefin/` comes with a rewrite of AGENTS.md for zest alone.
  The rough target is under about 400 lines. This step is added to the
  plan's "Making it official" list in chunk 1, so it can't be forgotten.

## Approaches considered for testing each build

| Approach | What it is | Trade-off |
|---|---|---|
| **Update the running VM (chosen)** | Build on the host, copy the image into the VM over SSH, `bootc upgrade`, reboot, check | Fast, and Claude can run it alone. Matches how the PC gets updates. Doesn't exercise first-boot jobs, so a fresh install is tested separately |
| Fresh VM disk each build | `zest-vm-destroy`, `zest-vm-disk`, `zest-vm-create`, as in milestone 1 | Tests first boot every time, but needs sudo in a terminal (so the maintainer every round) and about 15 minutes per round |
| Local registry the VM pulls from | A registry container on the host; the VM's `bootc upgrade` pulls only changed layers | Smallest transfers, but adds a host service, a firewall opening and an insecure-registry setting. Kept as the fallback if copying turns out too slow |

The maintainer agreed to updating the running VM on 2026-12-04, with a fresh
install at the end.

## The VM update recipe

A new Justfile recipe in the Zest group, `zest-vm-update`, does one round:

1. `podman save localhost/greatlem0n-os:zest`, piped over SSH into
   `sudo podman load` in the VM. The image is about 9 GB today; the VM has
   44 GB free in `/var`.
2. Then `sudo bootc upgrade`, but the first time
   `sudo bootc switch --transport containers-storage localhost/greatlem0n-os:zest`
   instead. The VM's current boot entry is a hand-made ostree test
   deployment from milestone 2, so the switch is needed once.
3. Reboot, wait for SSH, then show `bootc status`.
4. Remove the old image copy from the VM's storage (`podman image prune`),
   so `/var` doesn't fill up over about 25 rounds.

The VM address and key default to the current VM (`192.168.122.45`,
`~/.ssh/greatlem0n-zest_ed25519`) and can be overridden. It needs no sudo
on the host and no password (the VM has passwordless sudo), so Claude runs
it unattended.
`bootc rollback` in the VM undoes a bad round.

## How a round works

One round is one build-order step (or a small group, where the inventory
groups them):

1. Edit the zest-only files and add the step's checks to `99-checks.sh`.
2. `just build-zest`. The build fails if a check fails.
3. `just zest-vm-update`.
4. Check in the VM over SSH what the build can't see: services running,
   timers scheduled, settings applied. The plan lists the exact commands
   per step.
5. Commit, and report the commit in one line.

"Check only" steps (built in milestone 1) need step 4 only, plus a check in
`99-checks.sh` if one is missing.

## The four chunks

Each chunk ends with a working VM, a one-line summary per commit, and a
question about pushing. Milestone 3 gets one implementation plan per chunk,
written when the chunk starts, so later plans use what earlier chunks
taught.

| Chunk | Build-order steps | Maintainer check-in |
|---|---|---|
| 1. Structure, foundation, updates | 0 to 11: separate build steps, `--fatal-warnings`, keys, codecs, the update services, recovery services, Tailscale and the two first-login jobs, Podman auto-update, GTK3 theme sync, service drop-ins | Short: see the timers and `zest update` work |
| 2. Packages and Homebrew | 12 to 17: the kept packages, smart card tools, fonts, `starship` and the shell files, Homebrew and its update timer | Try fish as the login shell over SSH and VS Code Remote |
| 3. Remote access and config | 18 to 22: the RDP polkit and udev rules, smart card rules, animations, default apps, first-login wizard, hidden menu entries, `zest bios`; apps check | RDP and Guacamole retest (the retest list in inventory section 5) |
| 4. Look and feel | 23 to 26: AppIndicator, GNOME default settings, fastfetch, taste ideas | Try it over RDP; then the fresh install |

**The fresh install, at the end of chunk 4.** The maintainer runs
`just zest-vm-destroy`, `just zest-vm-disk` and `just zest-vm-create` (they
need sudo in a terminal). Claude then checks what only a first boot shows:
the first-login jobs, the first-login wizard setting, Bazaar and Extension
Manager arriving, and the GNOME defaults on a new user.

## Decided parts of the how

These come from the inventory and the plan; the builder follows them as
written.

- **Update services** (step 7): three of our own, all at 4 am. The system
  image is staged with `bootc upgrade` and never rebooted. Flatpak updates
  system-wide. Homebrew upgrades as the user who owns it. Plus
  `zest update` to run all three now, and `zest toggle-updates` to turn the
  timers on or off. The battery check skips the timed runs on battery.
  Fedora's `bootc-fetch-apply-updates.timer` and
  `rpm-ostreed-automatic.timer` stay off, with a check in `99-checks.sh`,
  because the first reboots by itself. Distrobox isn't updated.
- **RDP rules** (step 18): exactly the three groups, the catalogue-refresh
  exception and the rfkill-only udev rule in inventory section 5, "RDP
  rules: the plan and the path back". The path back stays documented there.
- **GNOME settings** (step 24): exactly the values listed in inventory
  section 9, as a system default (gschema override or dconf system DB) that
  users can still change.
- **`chsh`** (step 16): keep Fedora's. A build check fails if fish or zsh
  goes missing. `chsh -s /usr/bin/fish` is tried in the VM; if VS Code Remote
  or other SSH tools break, keep today's zsh-to-fish hand-off.
- **`lm_sensors.service`** off (Fedora's preset turns it on).
  **`gnome-system-monitor`** removed. **`vim-default-editor`** in place of
  `nano-default-editor`.
- **Build steps** (step 0): `Containerfile.zest` is split so a change to
  config files doesn't redo the package downloads. Measure how much a
  config-only change adds to an update and write the number in the plan.
- **Zest-only `zest` recipes** (`zest update`, `zest toggle-updates`,
  `zest bios`) must not reach `:stable`, where the units they run don't
  exist. They go in a folder the shared build doesn't read (see "Calls
  Claude made").

## Decided by the maintainer at the start of chunk 2 (2026-12-05)

- **Homebrew install method:** copy `ghcr.io/ublue-os/brew` into the image
  as finpilot does, pinned by digest and kept current by Renovate. It is the
  one Universal Blue piece zest keeps.
- **Nerd Font symbols source:** the upstream release file
  (`NerdFontsSymbolsOnly.tar.xz` from ryanoasis/nerd-fonts) with a
  checksum, tracked by Renovate, like `starship`. It holds the same two
  fonts and fontconfig file as the `che/nerd-fonts` package; no COPR and
  no extra signing key.

## Calls Claude made (the maintainer can overrule)

- **One plan per chunk**, not one for all of milestone 3. Each chunk's plan
  uses what the chunk before taught.
- **Zest-only recipes** live in `custom/zest/zest-only/*.just`. The shared
  build only reads `custom/zest/*.just`, so `:stable` never sees them. A
  zest-only build script appends them to `/usr/bin/zest` after the shared
  build has written it. No shared file changes.
- **Copy rather than a local registry** for VM updates: no host service and
  no firewall change. Revisit if a round takes more than about 5 minutes.
- **New unit and helper names start `greatlem0n-`.**
- **`--fatal-warnings` lands in step 0** together with fixes for any warning
  the current image already raises.

## Left to the builder

- The exact split of `Containerfile.zest` into RUN steps, and which script
  runs in which step. Constraint: files that a service-enable step needs must
  be in place before that step.
- File names inside `build/zest/` and `system_files/zest/`, following the
  existing numbering (`10-`, `20-`, ... for setup, `90-` cleanup, `99-checks`).
- Unit details: `Persistent=`, random delay, and how `zest update` runs the
  jobs on battery when asked by hand.
- How the first-login jobs (Tailscale operator, GnuPG `scdaemon-program`)
  run: a per-user unit, a systemd user preset or another Fedora mechanism.
  No hook system.

## TL;DR

Build the inventory's steps 0 to 26 into `:zest` in four chunks:

1. structure, foundation and updates;
2. packages and Homebrew;
3. remote access and config;
4. look and feel.

Each round is an edit, a build, a copy into the running VM, a check and a
commit, which Claude runs alone. The maintainer checks in about five times:
the timers, fish as the login shell, the RDP retest, look and feel, and a
fresh install at the end. Lean rules:

- Fedora and systemd before scripts;
- no new outside downloads without asking;
- only zest-only files change.

Docs notes stay short until the cleanup at "Making it official". Homebrew
comes from the copied `ghcr.io/ublue-os/brew` image and the Nerd Font from
its upstream release file (decided 2026-12-05).
