# Plan: Move greatlem0n-os From Bluefin to Silverblue

> **History, not instructions.** The move finished on 2026-12-23. How things work
> now is in [AGENTS.md](../AGENTS.md); the last steps are in the
> [rollout plan](superpowers/plans/2026-12-16-make-zest-official.md). Some
> recipes and tags named below no longer exist.

**Status:** Milestone 1 (skeleton) done on 2026-12-02: `:zest` builds locally and boots in the VM `greatlem0n-zest`. Milestone 2 (the Bluefin inventory and the finpilot review) done on 2026-12-04: every Bluefin change has a decision in [docs/bluefin-inventory.md](bluefin-inventory.md), which ends with the build order. Milestone 3 (building the Keep and Replace items in the VM, [design](superpowers/specs/2026-12-04-zest-fill-in-design.md)) started 2026-12-04; chunk 1 of 4 (build structure, foundation, updates, recovery, Tailscale, Podman) done the same day, chunk 2 (packages and Homebrew) on 2026-12-05, chunk 3 (remote access rules, smart cards, desktop config, `zest bios`) the same day, with the maintainer's RDP retest passed; chunk 4 (AppIndicator, GNOME defaults, fastfetch) the same day, then the maintainer's taste ideas from the VM (inventory, build order step 26). The fresh install passed on 2026-12-06, and after the last taste rounds milestone 3 was done on 2026-12-07. The CI phase (inventory steps 27 and 28) was done on 2026-12-10 in 4 chunks (see the CI section). The PC switched to `:zest` (`zest.20261214`) on 2026-12-14, with the Bluefin deployment pinned as the rollback; all post-switch checks passed. Next: making it official. The rest of the plan is still a draft.
**Research behind it:** [next-base-image.md](next-base-image.md)

---

## The Decision So Far

Build greatlem0n-os on **`quay.io/fedora/fedora-silverblue:45`** instead of
`ghcr.io/ublue-os/bluefin:stable`. Grow it in a VM until it can replace the
current image, then switch the mini PC over on purpose.

### Why Silverblue

- **It removes layers instead of adding risk.** Bluefin Classic is built *on*
  Silverblue: `quay.io/fedora-ostree-desktops/silverblue` →
  `ublue-os/silverblue-main` → `ublue-os/bluefin` → greatlem0n-os. Building
  directly on Silverblue can't be less reliable than Bluefin, because Bluefin
  needs Silverblue to work.
- **The "small team" is only the integration layer.** The Atomic Desktops SIG
  assembles Silverblue. The packages, security updates and GNOME come from
  regular Fedora, the same as Fedora Workstation.
- **The dependency moves to Fedora.** Fedora is a 20-year-old project funded by
  Red Hat. Bluefin's ecosystem has reorganized several times in 2026: Classic
  was handed off, `projectbluefin/bluefin` was archived, and Dakota and Utah
  were launched.
- **Dakota doesn't reduce dependence for us.** Dakota frees *Bluefin* from
  Fedora, but by leaving Fedora, Bluefin became the distro. Running Dakota means
  depending on Bluefin for everything, with no dnf.
- **It builds mainstream skills.** A plain Fedora bootc base is RHEL image mode
  in everything but name. You learn what Bluefin used to hide, and you skip
  Bluefin-specific knowledge that goes out of date quickly.
- **This repo carries over.** The build scripts, `system_files/`, signing and
  Renovate config already assume Fedora with dnf5.

### Why Fedora 45, not 44

- Fedora 44's support ends around mid-2027. The build-out would have to change
  Fedora versions partway through.
- Bluefin Classic itself moved to Fedora 45 on 2026-12-01 (`45.20261201`), so
  the host will already be on 45 when it switches.
- Checked 2026-12-01: the host already uses Podman's SQLite database and pasta
  networking (Podman 5.8.9), so the BoltDB and slirp4netns removals in Podman 6
  don't affect the quadlets. The Ghostty COPR (`scottames/ghostty`) has Fedora
  45 builds.

### Codecs and `ublue-os/main` (2026-12-01)

- **Codecs: negativo17** (decided). It's what the host runs today without
  problems. RPM Fusion is the more mainstream choice and stays an option. A
  switch later is a few lines in the build script.
- **`ublue-os/main`: copy what it does, don't build on it** (decided
  2026-12-01). Start from vanilla Silverblue. Phase 1 reads its build scripts and puts each
  step in the inventory under "Foundation," kept by default. Basing on
  `ghcr.io/ublue-os/silverblue-main:45` remains the fallback if copying turns
  out fiddly.

---

## Requirements (from the maintainer, 2026-12-01)

**How the desktop is used:** for everything. It's the main machine, used over
RDP from work as a personal computer, so the remote desktop experience is
critical, not a side feature.

| Area | Wants | What this means for the image |
|---|---|---|
| Commands | No `ujust`; plain `just` | **Decided 2026-12-02:** the `zest` command, an executable justfile at `/usr/bin/zest` shipped in both images and assembled at build time from `custom/zest/*.just`, holds the system recipes (only ones he uses, only ones that depend on the image). Personal recipes stay in the dotfiles' global justfile (`just -g`), which can `import? '/usr/bin/zest'` if he wants one list. `custom/ujust/` was deleted the same day |
| Tailscale | Keep | Tailscale's repo + `tailscaled` in the image (Tailscale GNOME extension in use) |
| Distrobox | Keep | From Fedora repos. Current boxes (Arch, Fedora 42) have been unused for 2–3 months |
| Dev containers | Not used | Leave out |
| Welcome message (MOTD) | Drop | Leave out |
| fastfetch | Leaning toward the default config | Drop Bluefin's fastfetch setup; probably retire the custom lemon one too (confirm in review). **Decided 2026-12-02:** stock layout with the Fedora logo instead of Silverblue's (built later, see [the inventory](bluefin-inventory.md), section 10) |
| Homebrew | Keep, with automatic updates (open to alternatives) | Homebrew + an update timer |
| Flatpak | Keep automatic updates | An update timer |
| System updates | Automatic download, **reboot when he chooses** | Stage only, never `--apply`. Fedora's stock `bootc-fetch-apply-updates` **reboots**, so it's not suitable as is |
| eaglesnest-os | Undecided | Suggestion: don't design for it now. Finish greatlem0n first, keep scripts free of host-specific values, then decide |
| Pace | No deadline; "run before you walk" within reason; keep moving | Get a bootable skeleton early and improve it alongside the review, instead of finishing the whole review first |

**Today, uupd does all three updates** (system staged, Flatpak, Homebrew, plus
distrobox) at 4 am with no reboot. That's exactly the wanted behavior. The
choice to make: keep uupd (a Universal Blue package) or replace it with three
small systemd timers of our own. Decide in the review.

### Observed on the host (2026-12-01)

- Remote desktop runs as **system-level GNOME Remote Desktop** (RDP on 3389:
  you log in to GDM over RDP, not into a shared session). Fedora ships the
  same component, so this carries over.
- **How the box is reached:** RDP at home; Guacamole (in the browser) from
  everywhere else; heavy SSH terminal use. Tailscale stays: the tailnet is used
  sparingly. So the VM must work through Guacamole and SSH too, not just RDP.
- **Codecs come from negativo17**, through Bluefin's `ublue-os/main` layer: 44
  packages, including ffmpeg, x264/x265, fdk-aac, libheif, and a Mesa build
  with H.264/HEVC **hardware encode and decode** turned on (`vainfo` shows
  `EncSlice`). Fedora's own Mesa turns those off. Flatpak apps don't depend on
  this: they bring their own codecs (`org.freedesktop.Platform.codecs-extra` is
  installed).
- Kernel modules from Universal Blue akmods on the host: ZFS and v4l2loopback.
  They won't carry over (Secure Boot).
- **Host services vanilla Silverblue lacks** (checked 2026-12-01): fail2ban
  (already in shared `04-packages.sh`), Tailscale (keep), smartmontools
  (**keep**: drive health monitoring, given the data SSD's history),
  input-remapper (**drop**, decided 2026-12-01) and ZFS (**drop**, no pools).
- **Containers and data survive the switch:** quadlets, container storage,
  linger, `/etc/fstab` (data SSD) and group memberships all live in `/home`,
  `/var` or locally changed `/etc`. Only host services need their program in
  the image.
- Login shell: zsh.
- GNOME extensions in use: AppIndicator, Dash to Dock, Blur my Shell, Logo
  Menu, Alphabetical App Grid. Tailscale and Search Light are installed but
  turned off (corrected 2026-12-03, host check in
  [the inventory](bluefin-inventory.md)); the inventory drops them.
- About 40 Flatpaks installed, including Bluefin defaults (Bazaar, Warehouse,
  DistroShelf, GNOME apps). The review covers the first-boot list.

## Safety Design

### Repo layout

- **`Containerfile.zest`**: `FROM quay.io/fedora/fedora-silverblue:45`, pinned
  to a digest and updated by Renovate.
- **Shared, not copied:** reuse `system_files/` and the existing build scripts
  (packages, VS Code, cloudflared, Claude Desktop, signing policy). Copying them
  would let the two images drift apart.
- **New, zest-only scripts** in something like `build/zest/`, for what Bluefin
  used to provide.
- **Watch out:** a change to a shared file affects *both* images.
- Stays on `main`. The experiment is separate files and a separate tag, so it
  can't touch `:stable`.

### Image name: same image, new tag

The new image's tag is **`:zest`** (chosen 2026-12-01), and the same name is used
for its files: `Containerfile.zest`, `build/zest/`, `system_files/zest/`,
`just build-zest`, VM `greatlem0n-zest`.

Publish as **`ghcr.io/isaiahaguilera/greatlem0n-os:zest`**. The host's
`policy.json` rejects everything not explicitly trusted, and it already trusts
this image name. A new tag is trusted and signed with the same key without
changes. A new image name would need its own policy entry.

### CI

- A separate `build-zest.yml` that runs only when `Containerfile.zest` or
  `build/zest/**` changes (plus a manual trigger). It publishes **only
  `:zest`**. **Done 2026-12-08 (CI chunk 2):** it also runs daily at 10:35
  UTC, and its triggers cover all of zest's inputs (`build/`,
  `system_files/`, `custom/` too). Found while planning: `build.yml`'s
  BTRFS storage step mounts root's `/var/lib/containers`, but the builds
  run rootless, so it has never helped; if zest runs out of disk on
  GitHub, drop `target-dir` in `build-zest.yml` first.
- Same signing step, and the same "Verify signature with containers policy"
  check.
- **Gotcha:** pushing a *new* workflow file needs `workflow` scope on the
  GitHub token. Run `gh auth refresh -s workflow` first.
- **Fix two validation workflows (noted 2026-12-02, do in this phase): Done 2026-12-07 (CI chunk 1).**
  - `validate-justfiles.yml` still watches and checks `custom/ujust/`, which
    was deleted. Point it at `custom/zest/*.just` (format check per file).
  - `validate-flatpaks.yml` watches `custom/flatpak/**` and looks for `*.list*`
    files, but the folder is `custom/flatpaks/` and the file is
    `default.preinstall`, so this check has never run.
- **Gate Renovate's zest digest bumps (noted 2026-12-03, from the milestone 1
  review):** Renovate auto-merges base-image digest bumps once "Build and push
  image" passes, but that check builds `:stable` only. A broken Silverblue
  update to `Containerfile.zest` would merge as passing. **Decided 2026-12-07:
  no gate.** A bad bump fails the nightly zest build, which then publishes
  nothing, and the gap closes when zest becomes `:stable`
  ([CI design](superpowers/specs/2026-12-07-zest-ci-design.md)).
- **Sanity check for `:stable` (same review): Done 2026-12-07 (CI chunk 1).** the zest build runs
  `99-checks.sh`, `:stable` has none. Add a small one: `/usr/bin/zest` parses,
  `/etc/flatpak/preinstall.d/default.preinstall` exists.
- **From the finpilot review (decided 2026-12-04): done 2026-12-07 (CI chunk 1); the build summary 2026-12-08 (chunk 2).** a 3-day wait before
  Renovate merges third-party GitHub Actions updates; Fedora major versions
  wait for approval in Renovate's dependency dashboard; fix the pre-commit
  Brewfile hook (it looks in `brew/`, which doesn't exist) and let Renovate
  update it; an image size summary per build. Details in
  [the inventory](bluefin-inventory.md#finpilot).
- **Retry when an outside site is down (decided 2026-12-03, Bluefin
  inventory section 1): Done 2026-12-08 (CI chunk 2) for `:zest`: the build
  gets 3 tries, 5 minutes apart.** builds download from negativo17, Tailscale, COPR,
  Microsoft, Cloudflare and the Claude Desktop repo. When one is down the build
  fails (nothing breaks on the PC; there's just no new image that day). Retry
  the failed step or build a few times with a wait between. Keep our own copies
  of those packages only if outages keep happening.
- **VM on the registry tag (CI chunk 3, done 2026-12-09):** the VM runs the
  signed `:zest` from GitHub (`ostree-image-signed`, `bootc status` shows
  `signature: containerPolicy`), and its update service downloaded, staged
  and booted a newer `:zest` with the signature check on. The switch found
  a policy bug that would have broken the PC's switch too (fixed 2026-12-08,
  see AGENTS.md). Readings from the VM come from Renovate's Fedora update
  (run by hand) and the update service started by hand, with the
  maintainer's OK, instead of waiting for three nights.

  **Measured update sizes (VM, chunk 3):**

  | When | Image | Download |
  |---|---|---|
  | 2026-12-08, first pull after the switch | `zest.20261208` | 1 of 66 layers, 1.6 GB (Fedora's 65 already present) |
  | 2026-12-09, Fedora's daily update + our layer | `zest.20261209` | 29 of 66 layers, 3.1 GB (CI summary: 3139 MB) |

  `:stable` downloads about 1.1 GB a night. Our own layer (about 1.6 GB) is
  new on every build, so every update downloads all of it. The build
  summary's "New since the previous :zest" row matched the VM exactly, so
  later sizes can be read from GitHub.
- **Found in chunk 3 (2026-12-09):**
  - Fedora deletes an old `fedora-silverblue:45` digest from quay.io within
    about a day of a newer one, so a `:zest` build works only after Renovate
    has moved the pin. Renovate has done that within minutes of each run.
  - GitHub runs scheduled workflows late or skips them: `build.yml`'s 10:05
    UTC build ran between 07:36 and 23:38, and skipped a day. Renovate gets
    about 3 of its 4 runs a day.
- **Renovate merges by default (maintainer, 2026-12-09):** they check PRs
  rarely, so every update auto-merges once the build check passes, 3 days
  after its release (base-image digests have no wait). Only a new Fedora
  major and cosign v3 stay manual. Details in AGENTS.md, "Renovate &
  Merging".
- **Chunk 4 (decided 2026-12-09, done 2026-12-10): rechunk `:zest` with
  [chunkah](https://github.com/coreos/chunkah).** First the maintainer
  weighed leaving it out (no data cap), then chose to do it now: the
  industry does it (Bluefin, Aurora and Bazzite rechunk, Aurora and Bazzite
  with chunkah; ublue's image-template has it on, Bluefin's finpilot has
  it off by default), and now the VM takes the risk instead of the PC
  later. Conditions:
  - Use CoreOS's pinned chunkah image directly, not a wrapper action.
  - If chunkah fails, the build publishes the plain image and says so in
    the summary. Its known open bug, chunkah#189, is RPM 6 format packages;
    all 1,888 of ours are v4 today.
  - A before-and-after VM reading.
  - Turn it off if it needs fixing by us more than about twice in the
    first month.

  The same round:
  - drops `build-zest.yml`'s schedule (builds come from Renovate's daily
    Fedora update and repo changes, so there's no race with deleted
    digests and no meaningless failed runs);
  - adds a staleness warning on the PC: a login notification and a
    terminal line when the newest downloaded image is over 7 days old, a
    softer note when updates are off, and a nudge when a staged update has
    waited over 14 days for a reboot.

  **Measured update sizes (VM, chunk 4):**

  | When | Image | Download |
  |---|---|---|
  | 2026-12-10, first pull after rechunking | `zest.20261210` | 128 of 128 layers, 3.9 GB (every layer is new once) |
  | 2026-12-10, Fedora's daily update (PR #234) + the review fixes | `zest.20261210` | 11 of 128 layers, 829 MB (CI summary: 828 MB), 76 s |

  Against chunk 3's 3.1 GB, a daily update is now about a quarter of the
  size. The second reading also holds a round of our own fixes (the build
  for them failed on a deleted Fedora digest, so they shipped with
  Fedora's update), so Fedora's change alone is at most that. Exit rule
  clock: started 2026-12-10, the first `main` run with chunkah; if chunkah
  needs fixing by us more than about twice by 2027-01-10, turn the step
  off. The CI phase is done.

### VM

- **Runs under libvirt + QEMU/KVM** (added to the current image on 2026-12-01:
  `libvirt-daemon-kvm`, `qemu-kvm`, `virt-install`; the default NAT network
  `libvirt-daemon-config-network` followed after the first reboot showed no
  network), as a system VM that starts with the host. Managed with `virsh`, or
  with the virt-manager Flatpak (in the preinstall list). The `qemux/qemu` container recipe
  (`just run-vm-qcow2`) stays for quick boot checks only.
- **Recipes (milestone 1):** `just build-zest` builds the image,
  `just zest-vm-disk` makes `output/qcow2/disk.qcow2` from it (needs sudo and a
  terminal; stops if `output/qcow2/` isn't empty), `just zest-vm-create` moves
  the disk to `/var/lib/libvirt/images/greatlem0n-zest.qcow2` (so `output/qcow2/`
  is empty for the next rebuild) and creates the VM
  (8 GiB, 4 vCPUs, Secure Boot with enrolled keys, emulated TPM, autostart), and
  `just zest-vm-destroy` removes it so it can be rebuilt from a fresh disk.
- **Login details** live in `iso/zest-vm.local.toml` (gitignored; copy
  `iso/zest-vm.toml.example`): user `isaiahaguilera`, a password hash, and the
  key `~/.ssh/greatlem0n-zest_ed25519.pub`. SSH with
  `ssh isaiahaguilera@192.168.122.45` (the IP is reserved for the VM's MAC in
  libvirt's `default` network).
- **Checked from inside on 2026-12-02:** Secure Boot on, booted from
  `localhost/greatlem0n-os:zest`, Mesa from negativo17, sshd running, Flathub
  is the only system remote, stock fastfetch.
- **Findings for the fill-in phase:**
  - **First-boot Flatpaks didn't install** (0 apps after the first boot): the
    list was in the image, but Fedora ships nothing that runs
    `flatpak preinstall`. **Fixed 2026-12-02:** zest ships Bluefin's
    `flatpak-preinstall.service` (in `system_files/zest/`, ordered after the
    Flathub remote service), which runs `flatpak preinstall -y` on every boot.
    The maintainer first wanted a manual install, then chose automatic for all.
    The list is the source of truth both ways: apps taken out of it are
    removed at the next boot, and apps the user uninstalls stay gone. Bluefin's
    own list on the host holds only Bazaar, which is in ours, so the host
    switch won't remove any app. Tested on a fresh VM: all 41 entries
    installed in about 13 minutes (8.3 GB).
    **Changed 2026-12-02: opt-in.** The maintainer wanted bare-bones installs
    possible. The service still runs at every boot, but a fresh install gets
    only Bazaar (`system_files/zest/usr/share/flatpak/preinstall.d/bazaar.preinstall`,
    Bluefin's path) and Extension Manager (`extension-manager.preinstall`
    next to it). The full list ships in `/usr/lib/greatlem0n-os/flatpaks/`
    (`build/zest/40-flatpaks.sh`), where flatpak doesn't look;
    `zest install-flatpaks` creates the marker
    `/etc/greatlem0n-os/flatpaks-on`, links each list into
    `/etc/flatpak/preinstall.d/` and installs them, and every boot after that
    syncs them with the image. **Links kept in step (2026-12-03):** the
    milestone 1 review found that links made once go stale: a list added
    later was never linked, and a renamed list left a broken link that
    uninstalled its apps. A link for the whole folder fixed that but failed
    in the VM: ostree refused the next deployment ("Modified config file
    newly defaults to directory 'flatpak/preinstall.d', cannot merge"),
    which would block every update. So `flatpak-preinstall.service` now runs
    `/usr/libexec/greatlem0n-flatpak-links` first, which links new lists and
    unlinks dropped or renamed ones. The maintainer picked this over a manual
    install-only recipe, to keep removals automatic.
    **Tested on a fresh VM (2026-12-03):** `zest install-flatpaks` made the
    marker and link and installed 36 apps; a new deployment kept both; after
    rebooting into it the service had nothing to do and all 36 apps stayed. A
    link to a list the image doesn't have was removed at the next boot
    before flatpak ran, with no apps touched.
    **Host switch:** flatpak uninstalls apps it installed itself once they're
    no longer listed. On the host it tracks five: Bazaar (kept, same file),
    Connections and three runtimes (ffmpeg-full, openh264, Boxes OsinfoDb).
    The first zest boot removes those four; `zest install-flatpaks` right
    after brings them back. Apps installed by hand aren't touched.
    **Tested on a fresh VM (2026-12-02):** the first boot installed only
    Bazaar and Extension Manager; `zest install-flatpaks` installed the rest,
    and the apps opened from the app menu without logging out, which also
    confirms the D-Bus folder fix below.
  - **Apps didn't open from the app menu after the first login (fixed
    2026-12-02).** The session bus only watches D-Bus service folders that
    exist when it starts. The first Flatpak install created
    `/var/lib/flatpak/exports/share/dbus-1/services` 0.6 s after login, so
    that session's bus knew 0 of 29 app services and D-Bus-started apps
    (Calendar, Text Editor, Flatseal...) did nothing when clicked; Bazaar
    still launched them because it starts apps directly. Logging out and back
    in fixed it, and once the folder exists new installs open right away
    (tested with Weather). Fix: `system_files/zest/usr/lib/tmpfiles.d/flatpak-exports.conf`
    creates the folder at boot. Obsidian opens fine on zest with no override;
    the host's Wayland override for it may be outdated.
  - **App store: Bazaar, decided 2026-12-02.** GNOME Software is removed in
    `build/zest/10-foundation.sh` and Bazaar always installs at boot from its
    own list (a zest check keeps it there). Tested first: GNOME Software in zest showed
    no RPM apps (searching Tweaks and Firewall found nothing, though both are
    in its Fedora catalog), so it worked as a Flathub-only store. The choice
    was for Bazaar's speed. Bazaar (with Extension Manager) arrives a few
    minutes after the first boot, once the network is up. Fedora's default dash favorites still list
    `org.gnome.Software.desktop` (GNOME hides missing entries); set favorites
    with the other GNOME settings.
  - **GNOME extensions: Fedora packages, decided 2026-12-02.** Dash to Dock,
    Blur my Shell and Logo Menu are installed by
    `build/zest/30-gnome-extensions.sh` and turned on by default in
    `system_files/zest/usr/share/glib-2.0/schemas/zz0-greatlem0n-os.gschema.override`
    (Fedora's own `background-logo` stays on). All three are in Fedora 45 with
    the same IDs as the host's, so settings carry over. Logo Menu is the
    upstream project, not Bluefin's fork. AppIndicator was left out of
    milestone 1 and is Keep since 2026-12-04 (inventory section 9);
    Tailscale and Search Light are dropped; Alphabetical App Grid stays a
    per-user install.
    Blur my Shell and Logo Menu recommend GNOME's Extensions app, so they're
    installed without recommended packages; the maintainer prefers Extension
    Manager, which always installs like Bazaar.
  - **smartd skips itself in VMs** (`ConditionVirtualization=no`). It's enabled
    and will run on the real host. Not a bug.
  - **libvirt `/var` folders on the host** needed tmpfiles.d entries and a
    one-time `restorecon` (see `system_files/README.md`).
- Turn on GNOME Remote Desktop in the VM and RDP in, the same way the host is
  reached. That tests the real setup, RDP quirks included.
- To test services, stow the dotfiles in the VM and start a quadlet or two.
  The VM's networking is separate from the host's, so ports don't clash.
- Live in it for a few weeks, not just one boot.

### Moving the host over

- **Never let the new base arrive through an automatic update.** Don't promote
  `:zest` to `:stable` first, or the 4 am update would switch the base
  overnight. Switch on purpose:
  `sudo bootc switch --enforce-container-sigpolicy ghcr.io/isaiahaguilera/greatlem0n-os:zest`
  (the flag refuses any image the policy would let through unsigned).
- **Survives the switch:** everything in `/var` and `/home`: quadlets, the data
  SSD mount, Homebrew, Flatpaks, container databases and the backup setup.
- **Check afterwards:**
  - `/etc` keeps hand-edited files, so Bluefin leftovers can linger.
  - Exactly one update mechanism runs: zest's own update services, not
    uupd.
  - Group memberships are correct.
  - Every service is back up. fail2ban too: zest's build doesn't enable it
    (a fresh install has it off, maintainer 2026-12-06), but the PC's own
    enable link survives the switch (`systemctl is-active fail2ban`).
- **Rollback:** the Bluefin deployment stays as the previous boot entry.
  `sudo bootc rollback` and a reboot. Confirm the B2 backups are fresh first.

### Making it official

**Started early (maintainer, 2026-12-16):** "I am not going back. I say we
work on it now." The wait below is replaced. Design:
[2026-12-16-make-zest-official-design.md](superpowers/specs/2026-12-16-make-zest-official-design.md)
(step 1: one repo cleanup round with the folders folded together, publishing
`:stable` and `:zest`; step 2, separate: the VM, then the PC, switch to
`:stable`).

**When (maintainer, 2026-12-15, replaced 2026-12-16):** wait about a week, and don't plan it yet
either, in case things change. Revisit around 2026-12-22, once all of these hold:
a week of normal use with no new zest problems, at least one kernel update
installed and booted, a Sunday passed (the weekly jobs ran), and RDP, backups
and the 04:00 updates still fine. Then write a short design, then do one
cleanup round. Keep the Bluefin deployment pinned a couple of weeks after that.
The wait is for stability, not safety: the pinned Bluefin deployment and the
`:stable` images kept on GHCR are the fallback, not the repo files.

**Other follow-ups from the switch (2026-12-14/15):**
- Unpin the Bluefin deployment once confident:
  `sudo ostree admin pin --unpin <index>` (index 2 on 2026-12-15; check
  `rpm-ostree status` first).
- `bootloader-update.service` fails because the firmware lacks the
  "Microsoft UEFI CA 2023" certificate. It failed on Bluefin too. Don't force
  it. Updating the firmware's Secure Boot certificates is a separate task.
- `systemd-remount-fs` also fails, as it already did on Bluefin. Known; not
  looked into yet.

After running the host on `:zest` happily: `Containerfile.zest` becomes
`Containerfile`, CI publishes it as `:stable`, and the host switches back to
`:stable`. Only then remove the Bluefin-specific parts.

**Required in the same step (docs rule, agreed 2026-12-04):** delete
`Containerfile`, `build/bluefin/` and `system_files/bluefin/`, and rewrite
AGENTS.md for zest alone: how things work now, with history left in the
docs. Rough target: under about 400 lines (about 1,100 today, most of it
describing the Bluefin build).

**Queued for this step (maintainer, 2026-12-12: "queue for later"):** slim the
VM packages in `build/04-packages.sh` once that file is zest's alone.
`libvirt-daemon-kvm`, `qemu-kvm` and `git` pull in about 125 packages (70 MB)
that nothing uses: every libvirt storage driver (GlusterFS, Ceph, iSCSI,
multipath, which also turn on two iSCSI sockets and add a setuid GlusterFS
helper), every QEMU audio and display module, and Perl for `git`. Swap them for
the libvirt QEMU, network and disk-storage drivers, `qemu-kvm-core` plus the
display parts the VM uses, and `git-core`. Check in the VM that
`greatlem0n-zest` still starts and is reachable over RDP and SSH before
switching the host. Not done earlier because the file also builds `:stable`,
and the host's VM runs on it.

**Also queued for this step (maintainer, 2026-12-14):** remove
`system_files/shared/usr/lib/bootc/kargs.d/10-sata-max-performance.toml`
(`ahci.mobile_lpm_policy=1`). It was extra insurance for the Fanxiang S101Q's
freezes, but the SATA drive is now a Samsung 870 EVO and the Fanxiang is a
USB one-way mirror, where a SATA power setting doesn't apply. The PC never got
it anyway (not in `/proc/cmdline`). Keep the NCQ udev rule: the Fanxiang is
still in use.

**Also queued for this step (maintainer, 2026-12-15):** delete `custom/brew/`
and what exists only for it: `.github/workflows/validate-brewfiles.yml`,
`build/validate-brewfiles.sh`, the Brewfile hook in `.pre-commit-config.yaml`,
and its mentions in the `Justfile` and the READMEs. The Brewfiles are install
lists for Bluefin's tools, copied only by the `:stable` build
(`build/bluefin/10-bluefin-only.sh`); zest's checks forbid that folder, and
their command-line tools are Fedora packages in zest (inventory, 2026-12-03).
Nothing moves to the image: `cosign` stays a personal `brew` install, and VS
Code extensions belong in VS Code's Settings Sync or the dotfiles. Homebrew
itself stays in zest as the optional place for personal extras.

---

## Phases

Phases 1 and 2 overlap: get a bootable skeleton into the VM early, then grow
it as review decisions land.

**Lean start agreed 2026-12-01:** the zest image carries over nothing that
exists only to undo Bluefin. Those files (the fastfetch wrapper, aliases,
config and logos, the ujust merge, the Brewfile copy) move to
`system_files/bluefin/` and `build/bluefin/`, used only by today's `:stable`
build and deleted when `:zest` becomes official. fastfetch comes back as a
plain Fedora package with its default config. The zest image ships its own
`policy.json` instead of patching one. The RDP polkit rules and the
`wheel` udev rule stay out until the RDP test shows what's needed (the udev
rule gives `wheel` raw disk and keystroke access without sudo). Unused
template files get deleted separately.

**Order agreed 2026-12-01:** make the image solid first, remote access last.
Milestone 1 is the skeleton booting in the VM, checked from virt-manager's
console and SSH ([implementation plan](superpowers/plans/2026-12-01-zest-image-skeleton.md)).
RDP into the VM is the first fill-in item (it depends on the image and is the
main use case). Tailscale and Guacamole wait until the VM is used daily;
containers aren't retested because the host already runs the same Fedora 45
and Podman.

1. **Inventory and review:** go through everything Bluefin adds to or removes
   from Silverblue, one item at a time (or in small groups where that makes
   sense), and decide each one. Read-only until the decisions are made. See
   [Phase 1 in detail](#phase-1-in-detail-reviewing-bluefin-item-by-item).
2. **Skeleton:** Silverblue + shared `system_files/` and scripts. Builds
   locally, passes `bootc container lint`, boots in the VM.
3. **Fill in:** add Bluefin replacements one at a time.
4. **CI:** publish signed `:zest` images.
5. **Live in the VM** for a few weeks.
6. **Switch the host** on purpose, with rollback ready.
7. **Make it official** and clean up.

Steps 1 to 5 have no effect on the running system. Step 6 has a one-command
undo.

### Phase 1 in detail: reviewing Bluefin item by item

The goal is to take only what's wanted from Bluefin. Some of it is worth
bringing over and some isn't. Every item gets an explicit decision.

**Who does what:** Claude does the heavy lifting: builds the inventory,
explains each item, and **proposes** a decision with its reasoning, based on
how this box is actually used. The maintainer approves or overrides. Nothing
is kept or dropped without that sign-off.

**Where the item list comes from**

- **Primary: Bluefin's own source.** Bluefin's build scripts and package lists
  in `ublue-os/bluefin`, `ublue-os/main` and `projectbluefin/common` list what
  it adds and removes *on purpose*, and usually say why. That gives a list of
  intentional choices, not hundreds of automatic dependencies.
- **Cross-check: compare the images.** Compare `ghcr.io/ublue-os/bluefin:stable`
  (Fedora 45) with `quay.io/fedora-ostree-desktops/silverblue:45`, the image
  Bluefin is actually built from, so the difference is exactly Bluefin's
  changes. Compare packages in both directions, enabled and disabled services,
  and files. Anything found here but missing from the source lists gets added
  to the review.
- **Not the running host:** it also includes greatlem0n-os's own additions,
  which are already ours and are reviewed separately.

**Categories (reviewed one at a time)**

1. Packages added (top-level only; dependencies follow automatically)
2. Packages removed from Silverblue
3. Services and timers enabled, disabled or masked
4. `ujust` recipes
5. GNOME extensions and default settings (dconf)
6. Flatpaks Bluefin installs on first boot
7. Homebrew integration and Brewfiles
8. Configuration files and scripts (`/etc`, `/usr/share/ublue-os`,
   `/usr/libexec`, udev, polkit, sysctl, `profile.d`)
9. Repos and keys (COPRs, RPM Fusion/negativo17, signing keys, akmods)
10. Branding and artwork (wallpapers, logos, MOTD, fastfetch)

**Where decisions are recorded:** `docs/bluefin-inventory.md`, with one table
per category:

| Item | What it does | Bluefin adds / removes | Decision | Notes |
|---|---|---|---|---|
| (example) `tailscale` | Mesh VPN | Adds | Keep / Drop / Replace / Undecided | Why, and the replacement if any |

- **Keep:** bring it over as is.
- **Replace:** keep the function but do it differently (for example
  `bootc-fetch-apply-updates` instead of uupd).
- **Drop:** leave it out.
- **Undecided:** revisit after living in the VM.

The reviewed inventory becomes the build list for phases 2 and 3. Because
Bluefin changes over time, note the Bluefin image digest and date the
inventory was taken from.

### Items waiting for the inventory (moved 2026-12-03)

The taste items (fastfetch with Fedora's logo) and foundation items (builds
blocked by third-party sites) recorded here before the inventory existed now
live in [docs/bluefin-inventory.md](bluefin-inventory.md), sections 10 and 1.
New ones go straight into the inventory.

### Parked: SSH post-quantum hardening (2026-12-03)

The maintainer brought a hardening prompt from an audit of the host; parked
because nothing in it is urgent. It applies to both images
(`system_files/shared/etc/ssh/`), so it's not tied to a milestone.

- **Already covered:** OpenSSH 10.6p1 prefers `mlkem768x25519-sha256`, so
  every client that supports it already gets post-quantum key exchange,
  which is what protects recorded traffic. SSH signs the negotiation, so
  capable clients can't be downgraded. Removing the old algorithms only
  affects clients that can't do better; the real decision is whether to
  refuse non-post-quantum clients (the prompt's "phase 2").
- **When it's picked up:** an `sshd_config.d/05-` drop-in (sorts before
  `40-redhat-crypto-policies.conf`; first value wins) with the prompt's key
  exchanges (ML-KEM and sntrup761 first, curve25519 as fallback), 256-bit
  ciphers, ETM MACs, `RequiredRSASize 3072`, no ECDSA host key; decide on
  purpose whether to keep `mlkem768nistp256-sha256` and
  `mlkem1024nistp384-sha384`, which "drop NIST ECDH" would remove. The check
  goes in `build/zest/99-checks.sh` (`sshd -t`/`sshd -T` with a throwaway
  host key) and the planned `:stable` check, not a separate Containerfile step.
- **Test first, the host is headless:** before shipping, run a second sshd on
  a spare port with the new config and verbose logging (no `/etc` edits, gone
  at reboot), and connect once from the Windows work PC, ShellFish and Apple
  Shortcuts to see what each negotiates. Shortcuts is the unknown: if its
  library lacks chacha20, AES-GCM or ETM MACs, it breaks even with the
  curve25519 fallback.
- **Skip:** the client-side file. `WarnWeakCrypto` already defaults to on,
  and limiting client ciphers would hit every server the host connects to.
- **Defer:** the ML-DSA hybrid host key. `ssh-mldsa44-ed25519` is
  supported, but Fedora's `sshd-keygen` rejects that type and its crypto
  policy leaves it out of `HostKeyAlgorithms`, so it needs our own first-boot
  unit and an override. It only guards against live quantum impersonation,
  and none of the clients use it. Revisit when Fedora generates it.
- **Keys:** swapping the ShellFish ECDSA key for ed25519 gains nothing
  post-quantum (both are classical). If it's a Secure Enclave key, P-256 is
  why, and a software ed25519 key could be a step down; check in ShellFish
  first. RSA to ed25519 is tidiness only.

### Bluefin features to replace (first guess; the phase 1 inventory replaces this list)

| Bluefin provides | Candidate replacement on Silverblue |
|---|---|
| Homebrew | Copy in the `ghcr.io/ublue-os/brew` layer (optional) or install Homebrew directly |
| Flathub preconfigured | A remote file under `/etc/flatpak/remotes.d` |
| Media codecs, AMD hardware video decoding | RPM Fusion or negativo17 (`mesa-va-drivers-freeworld`) |
| Automatic updates (uupd) | `bootc-fetch-apply-updates.timer`, or uupd |
| `ujust` commands | The `zest` command (an executable justfile, plain `just`) |
| GNOME extensions and settings | Extensions: Fedora packages + a gschema override (decided 2026-12-02). Settings: same override, still to review |
| Tailscale, distrobox, other extras | dnf, only if actually used |

---

### Left over from milestone 3 (small; for the CI phase or sooner)

- `build/zest/99-checks.sh` reads GSettings with the memory backend, so a
  value from a dconf system database that beats a default isn't seen
  (`GSETTINGS_BACKEND=dconf` with temporary XDG folders works in the image).
- `build/zest/build.sh`'s `--strict` comment doesn't say it also fails on
  other packages' stale override keys (the right trade-off, worth saying).
- AGENTS.md: the GNOME defaults have their own bullet in "The :zest Image"
  instead of joining "Desktop config".
- A fresh install has no web browser (Firefox RPM dropped, none on the
  short Flatpak list). **Decided 2026-12-07:** Brave (`com.brave.Browser`)
  joins the always-installed Flatpaks, in the next image build round.
  **Done 2026-12-08** (`brave.preinstall`, with the policy fix found in CI
  chunk 3).

### Queued for the next zest build round

Suggestions agreed between builds, built together in one round (not one
build per suggestion).

- **FlatPark in Bazaar by default (decided 2026-12-10, maintainer: "stick
  with Bluefin's implementation").** Reverses the inventory's 2026-12-03 drop.
  Copy Bluefin's setup at Bluefin's exact paths, so the PC's existing
  FlatPark remote keeps working after `bootc switch`:
  - `/usr/share/flatpak/remotes.d/flatpark.flatpakrepo`, but downloaded from
    `https://dl.flatpark.org/flatpark.flatpakrepo` at build time (like
    Flathub's in `build/zest/10-foundation.sh`) with Bluefin's
    `Filter=/usr/share/flatpak/flatpark.filter` line added. Bluefin's copy
    only has FlatPark's first signing key; the official file also has the
    2026-11-15 one (`C790 7AB1 A4C3 CF08 614A 882F CB84 3F54 7366 42EF`).
  - `/usr/share/flatpak/flatpark.filter` (apps on both stores come from
    Flathub) from `projectbluefin/common`, which regenerates it monthly
    (15 entries on 2026-12-10), not Bluefin's 2026-11-18 copy (10).
  - `flatpark-filter-copy.path` and `.service`, `flatpark-metadata-sync.service`
    and `.timer` from `ublue-os/bluefin` #5260, unchanged, turned on in a
    zest build script. The sync runs once, 2 minutes after boot (accepted:
    after a FlatPark key change, FlatPark is missing from Bazaar until the
    next reboot).
  - `99-checks.sh`: the files are there, both units are on, the remote points
    at the filter, and `flatpak remote-modify` still has `--update-metadata`
    (Bluefin's `20-tests.sh` checks).
  - Toggle: Bazaar's own Preferences, "Flathub Results Only" (per user,
    off by default; FlatPark apps keep updating either way). Nothing to build.
  - Check in the VM: a FlatPark-only app (Heynote or Cursor) shows in Bazaar
    search, VS Code comes from Flathub, the toggle hides FlatPark, no failed
    units.
  - Afterwards: inventory "Flatpark" row becomes Keep (2026-12-10,
    maintainer).
  **Built 2026-12-10** (local build: all checks pass; in the image flatpak
  adds FlatPark with the filter, the sync stores `xa.gpg-keys-hash`, 421 apps
  listed, VS Code and Chrome filtered out). **On the VM 2026-12-11**
  (GitHub's zest.20261211, sha256:ba7ce17d…, built after Renovate #235):
  the filter was copied to `/var/lib/flatpak/repo/flatpark.filter`, the sync
  ran 2 minutes after boot and stored `xa.gpg-keys-hash`, no failed units,
  vm-check PASS. The maintainer checked Bazaar over RDP on 2026-12-12 and it
  looks good (Cursor found, VS Code from Flathub, "Flathub Results Only"
  hides FlatPark). FlatPark is done.

## Facts Checked (2026-12-01)

- **Secure Boot is on** for the mini PC. Silverblue's Fedora-signed kernel boots
  under Secure Boot with no extra setup. Bluefin's kernel modules signed with
  the Universal Blue key (akmods) won't come along, so any out-of-tree module
  that's wanted needs another plan. The review covers this in "Repos and keys."
- **Room for the VM:** 30 GiB RAM with about 17 GiB available while all
  services run, 16 threads, and `/dev/kvm` present. An 8 GB VM fits.
  The existing `just build-qcow2` / `just run-vm-qcow2` recipes can build and
  run it.

## Open Questions (still being worked out)

- **One box or split?** The mini PC is always remote (no monitor). An idea we
  discussed: a headless bootc *server* image on the host, with the desktop as a
  VM. Not decided. The maintainer pointed out that the RDP/desktop issues
  follow the desktop wherever it goes, so what the two jobs really share is the
  update and reboot schedule and the base choice, nothing deeper. Splitting
  would mainly buy different update speeds, for example a Dakota desktop VM
  as a learning sandbox.
- **Where `Containerfile.zest` lives:** this repo (current lean) or a new repo.
- **Bluefin's `common` and `brew` layers:** use them (as `projectbluefin/finpilot`
  does) or do everything ourselves?
- **Update mechanism:** uupd or `bootc-fetch-apply-updates`.
- **AI-assisted management ideas** (later): a PR-based change workflow,
  scheduled health checks (journal, SMART, backups), and Cloudflare tunnel and
  Access settings in Terraform/OpenTofu instead of only in the dashboard.
  How Bluefin (Dakota) builds AI in, and which parts might fit us, is in
  [ai-integration-research.md](ai-integration-research.md) (2026-12-15,
  research only, nothing decided). Parked until the "make it official" cleanup
  is done (maintainer, 2026-12-15).
