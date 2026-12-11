# Bluefin Inventory

Everything Bluefin adds to, removes from or changes in vanilla Fedora
Silverblue 45, with a decision for each item: what the `:zest` image keeps,
replaces or drops. Milestone 2 of the
[migration plan](silverblue-migration-plan.md); design in
[the spec](superpowers/specs/2026-12-03-bluefin-inventory-design.md).

**Status (2026-12-04): done.** Every item the image comparison found has a
decision signed off by the maintainer, with its date (reviewed in five parts,
foundation first, 2026-12-03 to 2026-12-04). The finpilot review is below, and
"Build order for milestone 3" at the end is the build list for milestone 3.

## How this list was built

- **Images compared (2026-12-03):**
  - Bluefin: `ghcr.io/ublue-os/bluefin:stable@sha256:b2230a7880550c5fd8c873484240b1bc45656f19d231659cf10585ee05707b83` (version `45.20261201`, the digest `Containerfile` pins, which is what the host runs)
  - Baseline: `quay.io/fedora-ostree-desktops/silverblue:45.20261130.0-x86_64` (`sha256:6527eb79bee4059665a1497bfa1dfd1ee41c48f3488e0a5640c12d091d738821`), the Fedora build Bluefin's base was made from
  - Zest's base: `quay.io/fedora/fedora-silverblue:45@sha256:68d7b696a265a7de83cacc3e8e43217f39e74980bd6fbe44928bf91ddd745196` (`45.20261202.0`)
- **Compared:** packages both ways (top-level ones listed; their dependencies grouped under them), packages with the same name but a different build, enabled and disabled services and timers (system and per-user), files no package owns, and Fedora files Bluefin edits or deletes (`rpm -Va`).
- **Source read:** `ublue-os/main` f66ef69, `ublue-os/bluefin` 4ce84d0 (which carries `projectbluefin/common`'s files, see its `NOTICE.common`), `ublue-os/packages` c1cb522, and the image layers Bluefin copies in: `ghcr.io/ublue-os/brew`, `bluefin-wallpapers-gnome`, ChairLift v26.11.8.
- **Zest's base vs. Bluefin's base:** the same packages and the same services; 41 packages differ only in version (built two days apart). Nothing below comes from that difference.
- **Not in this list:** greatlem0n-os's own additions (they're ours, not Bluefin's), Bluefin's developer edition (`bluefin-dx`), and build leftovers listed once under "Build noise" in section 5.
- **"Comparison only"** in the Source column means the image comparison found it but Bluefin's source doesn't name it (usually a dependency or a side effect).

## What the host actually uses (checked 2026-12-03)

The maintainer's memory isn't the safety net (their words: it "doesn't hold
much value"), so the host was checked read-only for evidence of use. Shell
history was searched for command names only and counted, never read line by
line. Used below means the evidence shows it; "not seen" means nothing
points to it.

- **GNOME extensions turned on:** Alphabetical App Grid, AppIndicator, Blur
  my Shell, Dash to Dock, Logo Menu. Not turned on: GSConnect, Caffeine,
  Gradia, Bazaar integration, and also the Tailscale and Search Light
  extensions the plan lists as in use.
- **GNOME settings:** Bluefin's settings file sets 76 keys; the maintainer
  has set 29 of them themselves (wallpaper, accent colour, favourites, app
  folders, part of the dock and Logo Menu, Ptyxis). The other 47, plus
  Bluefin's dconf files (keybindings, extension settings), are Bluefin
  defaults they live on without having chosen them. Among those: no
  overview at login, the dock's running-app dots, theme and transparency,
  popup blur off, and Logo Menu's Terminal, System Monitor and Software
  buttons. (Corrected 2026-12-04 by the final review: the first count read
  dconf's merged view, which includes Bluefin's own system database, and
  said 41.)
- **Commands used that Bluefin adds:** `vim` (Fedora's `vim-minimal` only
  provides `vi`), `htop`, `tmux`, `distrobox`, `just`, `ujust`, `brew`,
  `starship` (Bluefin installs `/usr/bin/starship` outside any package;
  the shell configs start it only if present). `sensors`, `tailscale`,
  `fastfetch`. The login shell is zsh, but `~/.zshrc` hands every
  interactive terminal to fish, the daily shell. `chsh` was tried and
  `usermod` used instead.
- **Not seen:** `restic`, `borg`, `cryfs`, `encfs`, iPhone tools, YubiKey
  tools, `ddcutil`, `evtest`, `ratbagctl`, `solaar`, `openrgb`, `powertop`,
  `nvtop`, `tcpdump`, `traceroute`, `net-tools`, `waypipe`, Kerberos and
  Samba tools, `glow`, `gum`, `gnome-tweaks`, `firewall-config` (Fedora's
  `firewall-cmd` is used), `zfs`.
- **Devices:** a USB audio adapter and the built-in Bluetooth radio; no
  paired Bluetooth devices, no printers, no iPhone service running, no
  smart card in use (`pcscd` only logs rejected container clients). No
  LUKS-encrypted disk, so TPM or FIDO unlock has nothing to unlock.
- **Services:** `uupd.timer` runs system updates; `podman-auto-update.timer`
  is on and one quadlet asks for auto-update; Bluefin's
  `ublue-gtk3-theme-sync` and `ublue-user-setup` run per user; the
  `sysstat` timers run (they come with ZFS). The maintainer's own backup,
  DNS and RDP timers live in their home folder and don't depend on the image.
- **Homebrew:** `eza fzf gh luajit node@24 shellcheck zoxide`, casks
  `chairlift` and `codex`.
- **Flatpaks:** 39 apps, Mission Center among them (Bluefin's stand-in for
  GNOME System Monitor).
- **Distrobox:** two boxes, unused for two months or more.

**TL;DR:** day to day the host leans on a handful of Bluefin things: `vim`,
`htop`, the `starship` prompt, Homebrew, uupd updates, Podman auto-update,
four Bluefin-shipped extensions and about 35 GNOME defaults. Most of the
hardware, backup, security-key and enterprise packages show no use.

Decision values: **Keep** (bring over as is), **Replace** (keep the job, do it differently), **Drop** (leave out), **Undecided** (revisit later, with what would decide it).

---

## 1. Repos and keys

| Item | What it does | Bluefin adds / removes / changes | Source | Decision | Notes |
|---|---|---|---|---|---|
| negativo17 `fedora-multimedia` repo and codec builds | Full codecs and hardware H.264/HEVC video. Swaps `intel-gmmlib intel-mediasdk libheif libva libva-intel-media-driver mesa-dri-drivers mesa-filesystem mesa-libEGL mesa-libGL mesa-libgbm mesa-vulkan-drivers xevd-libs xeve-libs` for negativo17's builds; removes Fedora's `fdk-aac-free ffmpeg-free libavcodec-free libavdevice-free libavfilter-free libavformat-free libavutil-free libheif-ffmpeg libswresample-free libswscale-free`; adds `ffmpeg ffmpeg-libs ffmpegthumbnailer pipewire-libs-extra libva-utils` | Adds, changes | `ublue-os/main:build_files/install.sh`, `packages.json` | Keep (2026-12-01, milestone 1) | Already in zest (`build/zest/10-foundation.sh`) |
| Extra codec libraries | `intel-vaapi-driver` (hardware video for Intel GPUs from before about 2015), `libde265` (HEVC), `uvg266-libs` and `vvdec-libs` (VVC/H.266) | Adds | `intel-vaapi-driver`: `ublue-os/main:packages.json`; the rest comparison only | Keep all four (2026-12-03, maintainer; `intel-vaapi-driver` "for now") | Checked 2026-12-03: zest already has `libde265`, `uvg266-libs` and `vvdec-libs` (negativo17's `libheif` loads them for HEIC and VVC images). Only `intel-vaapi-driver` is missing; this box has an AMD GPU, and newer Intel GPUs use `intel-media-driver`, which zest has |
| Third-party sites blocking builds | Any build that downloads from negativo17, Tailscale, COPR, Microsoft, Cloudflare or the Claude Desktop repo fails when that site is down | (foundation item) | Found 2026-12-03 (negativo17 down ~20 min; Claude Desktop repo returned 429) | Replace: CI retries the build when a site is down (2026-12-03, maintainer). Goes to the CI milestone; our own package copies only if outages keep happening | Options: base on `silverblue-main`, RPM Fusion, our own RPM copy, longer CI retries. Moved here from the plan's "Foundation items" table |
| Kernel held back to Universal Blue's akmods kernel | `kernel kernel-core kernel-modules kernel-modules-core kernel-modules-extra` at 7.2.11 instead of Fedora's 7.3.6, version-locked so prebuilt kernel modules match; adds `kernel-devel-matched`; removes `kernel-tools kernel-tools-libs` and `/usr/src` (`/usr/src/debug`, `/usr/src/kernels`); leaves the headers' build tools `bison flex elfutils-libelf-devel openssl-devel perl-interpreter` | Changes | `ublue-os/main:install.sh`, `ublue-os/bluefin:build_files/base/03-install-kernel-akmods.sh`, `05-override-install.sh`; build tools comparison only | Drop (2026-12-03, maintainer): zest runs Fedora's current, Fedora-signed kernel | Zest runs Fedora's own kernel today |
| Universal Blue akmods | `ublue-os-akmods-addons`: the `akmods-ublue.der` signing certificate and repo files `_copr_ublue-os-akmods.repo`, `_copr_rok-cdemu.repo`; kernel modules signed with Universal Blue's key | Adds | `ublue-os/bluefin:build_files/base/03-install-kernel-akmods.sh` | Drop (2026-12-03, maintainer): no extra Secure Boot key to enroll on a fresh install | The host has Universal Blue's key enrolled for Secure Boot (checked 2026-12-03, `mokutil --list-enrolled`), so its modules load today. A fresh install would need that key enrolled first. Zest's Fedora-signed kernel needs no extra key |
| v4l2loopback | Virtual webcam kernel module (`kmod-v4l2loopback`, `v4l2loopback` from RPM Fusion) | Adds | `ublue-os/bluefin:build_files/base/03-install-kernel-akmods.sh` | Drop (2026-12-03, maintainer) | Loaded on the host today (Universal Blue's key is enrolled), nothing attached to it (checked 2026-12-03). Keeping it in zest would mean signing it with our own key and enrolling that key on every machine |
| ZFS | `kmod-zfs zfs python3-pyzfs pv` (+ `libnvpair libuutil libzfs libzpool` and `sysstat`, which only comes in for ZFS); services `zfs.target zfs-import.target zfs-import-cache.service zfs-import-scan.service zfs-import.service zfs-load-key.service zfs-mount.service zfs-mount@.service zfs-share.service zfs-volume-wait.service zfs-volumes.target zfs-zed.service zed.service zfs-scrub@.service zfs-scrub-monthly@.timer zfs-scrub-weekly@.timer zfs-trim@.service zfs-trim-monthly@.timer zfs-trim-weekly@.timer sysstat.service sysstat-collect.service sysstat-collect.timer sysstat-rotate.service sysstat-rotate.timer sysstat-summary.service sysstat-summary.timer`; files `/usr/bin/zfs zpool zdb zed zfs_ids_to_path zgenhostid zhack zinject zstream zstreamdump ztest fsck.zfs mount.zfs`, `/etc/systemd/system/zed.service`, `60-zvol.rules 69-vdev.rules 90-zfs.rules vdev_id zvol_id`, `/usr/lib/modules-load.d/zfs.conf` | Adds | `ublue-os/bluefin:build_files/base/03-install-kernel-akmods.sh` | Drop (2026-12-01, plan "Observed on the host") | No pools on this box |
| Repo files left in the image (disabled) | `/etc/yum.repos.d/_copr:copr.fedorainfracloud.org:ublue-os:packages.repo`, `_copr:copr.fedorainfracloud.org:che:nerd-fonts.repo`, `tailscale.repo`, `_copr_ublue-os-akmods.repo`; `/usr/share/dnf5/repos.d/fedora-cisco-openh264.repo` turned off; `/etc/dnf/repos.override.d/99-config_manager.repo`; `/etc/dnf/dnf.conf` (`keepcache`) | Adds, changes | `ublue-os/bluefin:build_files/base/17-cleanup.sh`, `shared/build.sh` | Drop (2026-12-03, maintainer) | Zest removes repo files after use (AGENTS.md rule) |
| Package signing keys | `gpg-pubkey` entries for ublue-os packages and staging COPRs, negativo17, RPM Fusion free, Tailscale, che/nerd-fonts | Adds | Comparison only (imported with their repos) | Keep only the keys of repos zest uses (2026-12-03, maintainer) | Follow the repo decisions above |
| Container signature policy | `/etc/containers/policy.json`, `/etc/containers/registries.d/ublue-os.yaml` and `quay.io-toolbx-images.yaml`, keys in `/usr/lib/pki/containers` | Adds | `ublue-os/bluefin:system_files/shared` (from common) | Replace (2026-12-01, milestone 1) | Zest ships its own `policy.json` |

**TL;DR (decided 2026-12-03):** zest keeps Fedora's own signed kernel and drops Bluefin's kernel hold and Universal Blue's kernel modules (ZFS, virtual webcam), so Secure Boot works on any PC with no extra key. Codecs stay as they are, plus `intel-vaapi-driver` for old Intel GPUs. Leftover repo files go, and only keys for repos zest uses stay. When an outside site is down, CI retries (CI milestone). Milestone 3 work: add `intel-vaapi-driver`.

## 2. Services and timers

| Item | What it does | Bluefin adds / removes / changes | Source | Decision | Notes |
|---|---|---|---|---|---|
| uupd (system, Flatpak, Homebrew and distrobox updates) | `uupd` package: `uupd.timer` (enabled), `uupd.service`, `uupd-manual.service`, `/etc/uupd/config.json` (and `config.json.rpmnew`), `01-uupd.preset`, polkit `uupd.rules`; `rpm-ostreed-automatic.timer` turned off | Adds | `ublue-os/bluefin:build_files/base/04-packages.sh`, `17-cleanup.sh` | Replace (2026-12-03, maintainer): our own services, all three automatic at 4 am (system image staged with `bootc upgrade`, never rebooted; Flatpak; Homebrew), plus `zest update` to run them now. Battery check for laptops. Distrobox not updated (confirmed 2026-12-07, maintainer: the PC's `/etc/uupd/config.json` already had uupd's distrobox module off, the boxes sit idle for months, and an unattended Arch upgrade is better done by hand; `distrobox upgrade` when a box is used) | Requirement: download automatically, reboot only when the maintainer chooses |
| Staged OS updates | `/etc/rpm-ostreed.conf` (stage updates), `/usr/libexec/bootc-update-stage` | Adds, changes | `ublue-os/main:post-install.sh`; `bootc-update-stage` comparison only | Replace (2026-12-03, maintainer): zest's own update timer stages with `bootc upgrade`; `bootc-update-stage` dropped with ChairLift (section 5) | Goes with the uupd decision |
| bootc /etc-merge repair services | `bootc-update-ca-trust.service`, `bootc-update-crypto-policies.service`: rebuild the CA trust store and crypto-policy files after an update merges `/etc` | Adds | `ublue-os/main:sys_files` (Fedora bootc MR 663) | Keep (2026-12-03, maintainer): Fedora bootc's fix, not yet in Fedora's image (checked in the VM) | Likely worth keeping on any bootc image |
| Emergency shell with a locked root | `coreos-sulogin-force-generator` | Adds | `ublue-os/main:build_files/install.sh` | Keep (2026-12-03, maintainer): the recovery path; root is locked on zest, and the boot menu has no password, so it opens nothing new | |
| Flatpak install at boot | `flatpak-preinstall.service` | Adds | `ublue-os/bluefin:system_files/shared` | Keep (2026-12-02, milestone 1) | Zest's copy in `system_files/zest/`, opt-in list via `zest install-flatpaks` |
| Flathub instead of Fedora's Flatpak remote | `flatpak-add-fedora-repos.service` masked (`/etc/systemd/system/flatpak-add-fedora-repos.service`), Fedora's unit replaced (`/usr/lib/systemd/system/flatpak-add-fedora-repos.service`) | Changes | `ublue-os/main:install.sh`, `ublue-os/bluefin:17-cleanup.sh` | Replace (2026-12-01, milestone 1) | Zest: `flatpak-add-flathub-repos.service` |
| Remove Fedora's Flatpaks | `flatpak-nuke-fedora.service` | Adds | `ublue-os/bluefin:system_files/shared` | Drop (2026-12-03, maintainer): zest only has Flathub (checked in the VM) | |
| Flatpark | `flatpark.filter`, `flatpark.flatpakrepo`, `flatpark-filter-copy.path/.service`, `flatpark-metadata-sync.service/.timer` | Adds | `ublue-os/bluefin:system_files/shared` | Keep (2026-12-10, maintainer; dropped 2026-12-03, reversed): Bluefin's setup at Bluefin's paths, with FlatPark's own remote file (fetched at build, has the 2026-11 signing key) and `projectbluefin/common`'s newer filter. Built 2026-12-10 | Bluefin's Flatpak filter and metadata service |
| Tailscale | `tailscale` (Tailscale's repo), `tailscaled.service` (enabled), `tailscale-online.target`, `tailscale-wait-online.service`, `/usr/bin/tailscaled` | Adds | `ublue-os/bluefin:build_files/base/04-packages.sh` | Keep (2026-12-01, requirements) | Not in zest yet |
| smartmontools | `smartd.service` (enabled) | Adds | `ublue-os/main:packages.json` | Keep (2026-12-01, requirements) | Already in zest |
| input-remapper | `input-remapper` package and `input-remapper.service` | Adds | `ublue-os/bluefin:build_files/base/04-packages.sh` | Drop (2026-12-01, plan "Observed on the host") | |
| Hardware sensors | `lm_sensors.service` (enabled), `fancontrol.service` | Adds | `ublue-os/bluefin:04-packages.sh` (`lm_sensors`) | Drop the services (2026-12-03, maintainer): the CPU sensor (`k10temp`) loads by itself; the `sensors` command is decided in section 3 | Fedora's preset (`90-default.preset`) turns `lm_sensors.service` on whenever the package is installed, and section 3 keeps `lm_sensors`, so the zest build turns the service off |
| First-boot and first-login setup | `ublue-system-setup.service`, `ublue-user-setup.service` (per user), `ublue-privileged-setup`, hooks in `/usr/share/ublue-os/system-setup.hooks.d`, `user-setup.hooks.d`, `privileged-setup.hooks.d`, polkit `org.ublue.privileged.user.setup.policy` and `20-privileged-user-setup.rules`, `/usr/bin/ublue-system-setup ublue-user-setup ublue-privileged-setup` | Adds | `ublue-os/bluefin:system_files/shared` | Drop the hook system (2026-12-03, maintainer). Keep two jobs in zest: set the user as Tailscale operator (`tailscale` without sudo), and the GnuPG smart card line (`scdaemon-program`) for future YubiKey use. (2026-12-04: the GnuPG line turned out unnecessary on Fedora 45, see build order step 9.) Homebrew tap trust dropped with ChairLift (section 5) | The hooks do theming, GnuPG, Homebrew trust, Framework laptop fixes, Flatpak repair and Tailscale setup |
| Clear the console on login | `ublue-clear-vt.service`, `/usr/libexec/ublue-clear-vt`, drop-ins `session-.scope.d/10-clear-vt.conf` and `user@.service.d/10-clear-vt.conf` | Adds | `ublue-os/bluefin:system_files/shared` | Drop (2026-12-03, maintainer) | |
| GTK3 theme sync | `ublue-gtk3-theme-sync.service` (per user), `/usr/libexec/ublue-gtk3-theme-sync` | Adds | `ublue-os/bluefin:system_files/shared` | Keep (2026-12-03, maintainer): the host uses `adw-gtk3`; the package is decided in section 3 | Keeps GTK3 apps' light/dark theme matching GNOME |
| Podman container auto-update | `podman-auto-update.timer` turned on for every user | Changes | `ublue-os/bluefin:build_files/base/17-cleanup.sh` | Keep (2026-12-03, maintainer): one quadlet uses it; turn the timer on for every user | The host runs quadlets |
| Service drop-ins | `fstrim.service.d/workaround-no-root-trim.conf`, `mcelog.service.d/skip-unsupported-cpu.conf` | Adds | `ublue-os/bluefin:system_files/shared` | Keep both (2026-12-03, maintainer): fstrim fix for image-based roots; mcelog skip on unsupported (AMD) CPUs, zest has `mcelog` | |
| Services that come with added packages, off by default | `arp-ethers.service autofs.service containerd.service ead.service iwd.service nmb.service smb.service samba-bgqd.service winbind.service oddjobd.service powertop.service ratbagd.service tmux@.service usbip-client.service usbip-server.service xdg-native-messaging-proxy.service` | Adds | Comparison only | Follow their packages, section 3 (2026-12-03, maintainer) | Follow their packages (section 3) |
| Services removed with their packages | `cpupower.service`, `kvm_stat.service` (`kernel-tools`), `fedora-third-party-refresh.service`, `gnome-software.service` (per user) | Removes | Comparison only | Follow their packages, sections 1 and 4 (2026-12-03, maintainer) | Follow their packages (sections 1 and 4) |

**TL;DR (decided 2026-12-03):** updates move from uupd to zest's own services: system image staged at 4 am (never a reboot), Flatpak and Homebrew updated automatically, and `zest update` to run them now. Keep the small fixes (bootc repair services, emergency shell, fstrim and mcelog fixes, GTK3 theme sync, Podman auto-update). Drop Bluefin-only extras (Flatpark, first-boot scripts, console clear, sensor service). Two first-boot jobs move into zest: Tailscale operator and the YubiKey GnuPG line.

## 3. Packages added

| Item | What it does | Bluefin adds / removes / changes | Source | Decision | Notes |
|---|---|---|---|---|---|
| Already in zest | `just fastfetch smartmontools` (and `distrobox`, from Universal Blue's COPR build in Bluefin) | Adds | `ublue-os/main:packages.json` | Keep (2026-12-01, requirements; milestone 1) | `build/zest/20-tools.sh` |
| Already ours | `zsh fish tmux rclone` | Adds | `ublue-os/bluefin:04-packages.sh` | Keep (ours, `build/04-packages.sh`) | Installed by greatlem0n-os's shared script in both images |
| Hardware and peripherals | `openrgb-udev-rules` (RGB lights), `oversteer-udev` (steering wheels), `solaar-udev` (Logitech), `libratbag-ratbagd` (gaming mice), `ddcutil` (monitor control), `evtest`, `igt-gpu-tools`, `lm_sensors`, `powertop`, `powerstat`, `nvtop`, `lshw`, `usbip`, `bcache-tools`, `libcamera-gstreamer`, `libcamera-tools`, `gstreamer1-plugins-good-qt` | Adds | `ublue-os/main:packages.json`, `ublue-os/bluefin:04-packages.sh`; `gstreamer1-plugins-good-qt` comparison only | Keep `lm_sensors lshw evtest powertop nvtop` (troubleshooting); drop the rest (2026-12-03, maintainer) | |
| Security keys and smart cards | `pam_yubico`, `pamu2fcfg`, `yubikey-manager`, `openssh-askpass` | Adds | `ublue-os/main:packages.json`, `ublue-os/bluefin:04-packages.sh` | Keep all (2026-12-03, maintainer) | Maintainer wants YubiKey support kept for the future (2026-12-03) |
| Network and enterprise login | `adcli`, `krb5-workstation`, `oddjob-mkhomedir`, `samba`, `samba-winbind-clients`, `libsss_autofs`, `autofs`, `iwd`, `net-tools`, `tcpdump`, `traceroute`, `waypipe`, `gvfs-nfs`, `davfs2` | Adds | `ublue-os/main:packages.json`, `ublue-os/bluefin:04-packages.sh`; `libsss_autofs` comparison only | Keep `tcpdump traceroute net-tools`; drop the rest (2026-12-03, maintainer) | |
| Backup, storage and encryption | `borgbackup`, `restic`, `cryfs`, `fuse-encfs`, `squashfs-tools`, `symlinks` | Adds | `ublue-os/main:packages.json`, `ublue-os/bluefin:04-packages.sh` | Drop (2026-12-03, maintainer): backups use `rclone` | |
| iPhone access | `ifuse`, `libimobiledevice-utils` | Adds | `ublue-os/main:packages.json`, `ublue-os/bluefin:04-packages.sh` | Drop (2026-12-03, maintainer): charging and photo import come with Fedora (`gvfs-afc`, checked in the VM) | |
| Developer and command-line tools | `gcc-c++`, `python3-pip`, `python3-pygit2`, `git-credential-libsecret`, `setools-console`, `containerd`, `glow`, `gum`, `htop`, `vim-enhanced`, `grub2-tools-extra` | Adds | `ublue-os/main:packages.json`, `ublue-os/bluefin:04-packages.sh` | Keep `gcc-c++ setools-console htop vim-enhanced`; drop `python3-pip python3-pygit2 git-credential-libsecret containerd glow gum grub2-tools-extra` (2026-12-03, maintainer) | |
| Desktop helpers | `gnome-tweaks`, `firewall-config`, `zenity`, `adw-gtk3-theme`, `qadwaitadecorations-qt5`, `libappindicator-gtk3`, `libayatana-appindicator-gtk3`, `libgda-sqlite`, `xdg-native-messaging-proxy`, `xdg-terminal-exec`, `flatpak-spawn` | Adds | `ublue-os/main:packages.json`, `ublue-os/bluefin:04-packages.sh`; `qadwaitadecorations-qt5` comparison only | Keep `zenity adw-gtk3-theme qadwaitadecorations-qt5 libappindicator-gtk3 libayatana-appindicator-gtk3 xdg-native-messaging-proxy xdg-terminal-exec flatpak-spawn`; drop `gnome-tweaks firewall-config libgda-sqlite` (2026-12-03, maintainer) | |
| Fonts and input methods | `adwaita-fonts-all`, `jetbrains-mono-fonts-all`, `nerd-fonts` (COPR `che/nerd-fonts`), `opendyslexic-fonts`, `google-noto-sans-balinese-fonts`, `google-noto-sans-cjk-fonts`, `google-noto-sans-egyptian-hieroglyphs-fonts`, `google-noto-sans-javanese-fonts`, `google-noto-sans-sundanese-fonts`, `ibus-mozc`, `ibus-unikey` | Adds | `ublue-os/main:packages.json`, `ublue-os/bluefin:04-packages.sh` | Keep `jetbrains-mono-fonts-all` and the Nerd Font symbols (from the upstream release file, 2026-12-05); drop the rest (2026-12-03, maintainer): Fedora already has CJK and Adwaita fonts | |
| Printer drivers | `foo2zjs` | Adds | `ublue-os/bluefin:04-packages.sh` | Drop (2026-12-03, maintainer) | Only for older ZjStream lasers (HP LaserJet 1018, 1020, P1005/P1006; some Samsung, Konica Minolta, Xerox, Dell). Printing itself stays (checked in the VM 2026-12-04): Fedora's CUPS (socket-activated, as on the host), driverless AirPrint and IPP Everywhere, `hplip`, `printer-driver-brlaser`, `gutenprint-cups`, and scanning with `sane-airscan` and `sane-backends`. Maintainer wants printing to work (2026-12-04) |
| Compatibility and small tools | `libxcrypt-compat`, `lsb_release`, `dbus-tools` | Adds | `ublue-os/bluefin:04-packages.sh`; `lsb_release`, `dbus-tools` comparison only | Keep all (2026-12-03, maintainer) | |

Codec packages are in section 1, `tailscale`, `uupd` and `input-remapper` in section 2, GSConnect (`nautilus-gsconnect`) in section 9, ZFS (`python3-pyzfs`, `pv`) and the kernel in section 1, `generic-logos` in section 10.

**Also agreed (greatlem0n-os's own additions, not from Bluefin, 2026-12-03):** `eza fzf zoxide gh ShellCheck` from Fedora's repos instead of Homebrew (section 6, option C). `python3 -m venv` already works on Fedora's base (checked in the VM). **Dropped 2026-12-10:** `strace`, `iotop` (`iotop-c`) and `python3-devel`, also agreed here, were never on the PC, and `strace` pulled in `yama-ptrace-enable`, which turns off the kernel's ptrace protection (`kernel.yama.ptrace_scope` 0). `build/zest/99-checks.sh` now fails the build if `yama-ptrace-enable` is installed. A toolbox or distrobox container covers them when needed.

**TL;DR (decided 2026-12-03):** keep what's used (`vim`, `htop`, `sensors`, Nerd Font icons, JetBrains Mono), YubiKey tools, a troubleshooting kit (`tcpdump traceroute net-tools lshw evtest powertop nvtop setools-console`; our own `strace iotop` were dropped 2026-12-10), the C++ compiler (the Python headers were dropped 2026-12-10; `pip` comes inside every venv, so the system one is dropped) and small background pieces. Drop the rest: gear-specific add-ons, enterprise login, other backup tools, iPhone CLI, extra fonts and typing, printer driver. Any of them is a one-line add later.

## 4. Packages removed

| Item | What it does | Bluefin adds / removes / changes | Source | Decision | Notes |
|---|---|---|---|---|---|
| Firefox RPM | `firefox`, `firefox-langpacks` (Flatpak instead) | Removes | `ublue-os/bluefin:04-packages.sh` | Drop (ours, `build/04-packages.sh`) | |
| GNOME Software | `gnome-software`, `gnome-software-rpm-ostree` | Removes | `ublue-os/main:install.sh`, `ublue-os/bluefin:04-packages.sh` | Replace (2026-12-02, milestone 1) | Bazaar instead |
| Fedora's Flathub and third-party repo setup | `fedora-flathub-remote`, `fedora-third-party`, `fedora-workstation-repositories` | Removes | `ublue-os/main:install.sh`, `packages.json`; `fedora-workstation-repositories` comparison only | Drop (2026-12-01, milestone 1) | Zest removes them too |
| Fedora's wallpaper logo extension | `gnome-shell-extension-background-logo` | Removes | `ublue-os/bluefin:04-packages.sh` | Keep (2026-12-02, milestone 1); off by default since 2026-12-06 (maintainer's lemon wallpaper, build order step 26) | Installed, but off: it stamps the Fedora logo on the default wallpaper, now the maintainer's own logo |
| GNOME's Extensions app | `gnome-extensions-app` | Removes | `ublue-os/bluefin:04-packages.sh` | Drop (2026-12-02, milestone 1) | Extension Manager instead |
| System Monitor and Help | `gnome-system-monitor`, `yelp` | Removes | `ublue-os/bluefin:04-packages.sh` | Remove `gnome-system-monitor` (Mission Center replaces it); keep `yelp` so Help buttons work (2026-12-03, maintainer) | Bluefin uses Flatpaks (Mission Center) instead |
| Browser defaults | `fedora-bookmarks`, `fedora-chromium-config`, `fedora-chromium-config-gnome` | Removes | `ublue-os/bluefin:04-packages.sh` | Keep Fedora's packages, don't remove them (2026-12-03, maintainer): no effect on Flatpak Brave | |

`fedora-logos` is in section 10, `kernel-tools`, `kernel-tools-libs` and the `-free` codec packages in section 1.

**TL;DR (decided 2026-12-03):** follow Bluefin on Firefox, GNOME Software, the Extensions app and System Monitor (Flatpaks replace them) and on removing Fedora's Flathub and third-party repo setup; keep Fedora's Help viewer, browser defaults and wallpaper logo extension.

## 5. Configuration files and scripts

| Item | What it does | Bluefin adds / removes / changes | Source | Decision | Notes |
|---|---|---|---|---|---|
| Faster GNOME animations | `/etc/environment`: `GNOME_SHELL_SLOWDOWN_FACTOR=0.8` | Changes | `ublue-os/bluefin:system_files/shared` | Keep (2026-12-03, maintainer) | |
| Default apps | `/etc/xdg/mimeapps.list` | Adds | `ublue-os/bluefin:system_files/shared` | Keep the PDF → Papers and `.flatpakref` → Bazaar lines; drop the AppImage → `noop.desktop` line (2026-12-03, maintainer). In the VM, PDFs open in Brave without it | |
| Location service | `/etc/geoclue/conf.d/99-beacondb.conf` (BeaconDB instead of Mozilla's retired service) | Adds | `ublue-os/bluefin:system_files/shared` | Drop (2026-12-03, maintainer): Fedora's geoclue already defaults to BeaconDB (checked in the VM) | |
| First-login wizard | `/etc/gnome-initial-setup/vendor.conf` | Adds | `ublue-os/bluefin:system_files/shared` | Keep (2026-12-03, maintainer): skips the third-party repos page; zest removes `fedora-third-party` | |
| zsh system config | `/etc/zsh/zshrc zshenv zprofile zlogin zlogout` | Adds | `ublue-os/bluefin:system_files/shared` | Drop (2026-12-03, maintainer): Fedora's zsh never reads `/etc/zsh/` (traced the host's zsh startup) | The login shell is zsh, but `~/.zshrc` hands every interactive terminal to fish (`AUTO_FISH`); fish is the daily shell (518 history entries, used monthly through 2026-12) |
| `chsh` missing | `/usr/bin/chsh` (change login shell) is gone in Bluefin | Removes | Comparison only | Drop the removal: zest keeps Fedora's `chsh` (2026-12-03, maintainer) | Bluefin deletes it on purpose so users can't switch to a shell a later image removes and lock themselves out (maintainer). Zest controls its own shells, so that risk is ours to manage. `chsh` also only accepts shells in `/etc/shells`, which rules out Homebrew shells. Was tried on the host, `usermod` used instead. Milestone 3 (2026-12-03, maintainer): a build check that fails if fish or zsh goes missing from the image. Login shell plan: try `chsh -s /usr/bin/fish` in the VM; if VS Code Remote or other SSH hooks break (the reason for today's zsh-to-fish hand-off), keep the hand-off. Either way zsh and bash stay installed. Decided 2026-12-06 (maintainer): login shells stay bash, and zest's `/etc/profile.d/zz-greatlem0n-fish.sh` hands every interactive terminal to fish (per-user opt-out: `zest toggle-fish`); once that works on the PC, the maintainer moves off zsh and its hand-off |
| Shell prompt and aliases | `/etc/profile.d/90-bluefin-starship.sh` with `/usr/bin/starship`, `91-bluefin-aliases.sh`, `open.sh`, `uutils.sh`; fish prompt and greeting | Adds | `ublue-os/bluefin:system_files/shared`, `build_files/base/05-override-install.sh` | `starship`: Keep, in the image, downloaded from its GitHub releases with a checksum and tracked by Renovate (2026-12-03, maintainer; not in Fedora's repos). On by default since 2026-12-06 (maintainer): starship's stock prompt in interactive bash and fish (zest's own two files, not Bluefin's). `open.sh`: Keep as a zest file. Drop `90-bluefin-starship.sh`, `91-bluefin-aliases.sh`, `uutils.sh`. Fish files (2026-12-03, maintainer): Bluefin's `ublue-brew.fish` replaced by zest's own (Homebrew setup); `fish_greeting.fish` and `ublue-fastfetch.fish` dropped; `default-editor.fish` replaced by Fedora's `vim-default-editor` package instead of `nano-default-editor` (vim stays the editor for bash and fish) | |
| bling | `/usr/share/ublue-os/bling`, `/usr/share/ublue-os/bluefin-cli`, `/usr/bin/ublue-bling`, `ublue-bling-fastfetch` | Adds | `ublue-os/bluefin:system_files/shared`, `18-workarounds.sh` | Drop (2026-12-03, maintainer) | Bluefin's optional shell extras |
| New-user files | `/etc/skel/.local/share/flatpak/overrides/com.google.Chrome`, `com.visualstudio.code`, `/etc/skel/.local/share/org.gnome.Ptyxis/palettes/catppuccin-dynamic.palette` | Adds | `ublue-os/bluefin:system_files/shared` | Drop (2026-12-03, maintainer): no Chrome, VS Code is the RPM, Ptyxis profiles use the built-in Catppuccin Mocha | Only reach accounts created after install |
| TPM and FIDO disk unlock | `/usr/bin/luks-tpm2-autounlock`, dracut `90-passkeys-tpm.conf`, `fido-tpm2-luks.conf` | Adds | `ublue-os/bluefin:system_files/shared` | Drop (2026-12-03, maintainer): zest's initramfs already has TPM2 and FIDO2 support (checked in the VM); Fedora's `systemd-cryptenroll` sets up YubiKey or TPM unlock if a disk is ever encrypted | |
| Rollback and image info helpers | `/usr/bin/ublue-rollback-helper`, `/usr/bin/ublue-image-info.sh`, `/usr/share/ublue-os/image-info.json` | Adds | `ublue-os/bluefin:system_files/shared`, `00-image-info.sh` | Drop (2026-12-03, maintainer): `bootc rollback` is the native command | |
| ChairLift | `/usr/bin/chairlift-helper`, `distroshelf-helper`, `missioncenter-helper`, gschemas `io.projectbluefin.chairlift.firstrun.gschema.xml io.projectbluefin.chairlift.livery.gschema.xml io.projectbluefin.chairlift.printers.gschema.xml io.projectbluefin.chairlift.updates.gschema.xml`, polkit `io.projectbluefin.chairlift.bootc.policy io.projectbluefin.chairlift.ublue.policy` | Adds | `ublue-os/bluefin:Containerfile` (chairlift stage) | Drop (2026-12-03, maintainer): the helpers in the image and the Homebrew cask. Never opened on the host; zest covers its jobs (update timers and `zest update`, Bazaar, Mission Center). Bluefin's Homebrew tap trust and `bootc-update-stage` go with it | Helpers for Bluefin's settings and first-run app |
| sudo path for Homebrew | `/etc/sudoers` `secure_path` gains `/home/linuxbrew/.linuxbrew/bin` | Changes | `ublue-os/main:post-install.sh` | Drop (2026-12-03, maintainer): Homebrew is optional now | Goes with Homebrew (section 6) |
| Coredumps kept 5 days | `/usr/lib/tmpfiles.d/coredump.conf` | Adds | `ublue-os/main:sys_files` | Drop (2026-12-03, maintainer): Fedora's default keeps them 2 weeks | |
| Hidden menu entries | `htop.desktop`, `nvtop.desktop` (and fish) hidden from the app grid; extra entries `discourse.desktop documentation.desktop noop.desktop system-update.desktop` | Changes, adds | `ublue-os/bluefin:17-cleanup.sh`, `system_files/shared` | Keep hiding `htop` and `nvtop`; drop Bluefin's extra entries (2026-12-03, maintainer). Fish's launcher stays hidden too | |
| Firefox defaults | `/usr/share/ublue-os/firefox-config` | Adds | `ublue-os/bluefin:system_files/shared` | Drop (2026-12-03, maintainer) | |
| Smart card access | polkit `org.debian.pcsc-lite.access_card.rules` | Adds | `ublue-os/bluefin:system_files/shared` | Keep (2026-12-03, maintainer; Bluefin's file holds only the two wheel rules, and `sssd-pcsc.rules` is Fedora's own, from `sssd-common`, so nothing is removed): YubiKey smart-card use (GPG, PIV) over SSH and RDP, where Fedora's default only allows local sessions | Maintainer wants YubiKey support kept for the future (2026-12-03) |
| udev rules for devices | `10-switch.rules 50-framework13-wakeup.rules 50-framework16.rules 50-steam-horipad-controller.rules 50-usb-realtek-net.rules 50-zsa.rules 60-arduino-mbed.rules 70-titan-key.rules 70-u2f.rules 70-wooting.rules 71-uinput-dev-early-creation.rules 88-neutron_hifi_dac.rules 90-apple-superdrive.rules 92-viia.rules` and controller rules `71-8bitdo-gdu.rules 71-alpha_imaging_technology_co-gdu.rules 71-astro_gaming-gdu.rules 71-betop-gdu.rules 71-bigscreen-gdu.rules 71-cypress_semiconductor_corp-gdu.rules 71-google-gdu.rules 71-hori-gdu.rules 71-htc-gdu.rules 71-logitech-gdu.rules 71-mad_catz-gdu.rules 71-microsoft-gdu.rules 71-nacon-gdu.rules 71-nintendo-gdu.rules 71-nvidia-gdu.rules 71-pdp-gdu.rules 71-personal_communication_systems_inc-gdu.rules 71-pid_codes-gdu.rules 71-powera-gdu.rules 71-raspberry_pi_ltd-gdu.rules 71-razer-gdu.rules 71-sony-gdu.rules 71-thrustmaster-gdu.rules 71-valve-gdu.rules 71-vkb_sim-gdu.rules 71-zeroplus_technology_corporation-gdu.rules` | Adds | `ublue-os/bluefin:system_files/shared` (replaces `ublue-os-udev-rules`) | Drop (2026-12-03, maintainer): YubiKeys are covered by systemd's `60-fido-id.rules` (in the VM) and the kept YubiKey packages; add gear rules when the gear arrives | Game controllers, security keys, Framework laptops, keyboards. Maintainer wants YubiKey support kept for the future (2026-12-03) |
| greatlem0n's RDP polkit and udev rules | `90-remote-desktop-permissions.rules`, `90-wheel-hardware-access.rules` (ours, parked in `system_files/bluefin/`) | (ours) | `system_files/README.md` | Replace (2026-12-03, maintainer): a tighter polkit file in three groups (no password, password once, always ask) and a udev file with only the radio switch (rfkill) line. Built and retested over RDP and Guacamole in the zest VM in milestone 3. See "RDP rules: the plan and the path back" below | Only rfkill has a recorded problem behind it; the broad udev grants (disks, keyboards, USB, cameras, GPU, serial) arrived all at once in commit `5d93e46` (2026-01-02) with no recorded failure. The polkit file fixed real RDP prompts, but mostly mirrors Fedora's local rules without the "local" check, and its remote desktop rule has no session check at all |
| Build noise | `/usr/lib/.build-id`, `/etc/alternatives/ld`, `/etc/alternatives/qtchooser-5`, `/etc/alternatives/qtchooser-default`, `/etc/alternatives-admindir/ld`, `qtchooser-5`, `qtchooser-default`, `/etc/selinux/targeted/active`, `semanage.read.LOCK`, `semanage.trans.LOCK`, `/usr/lib64/libonnxruntime.so.1`, `/usr/libexec/utempter`, `/usr/bin/grub2-switch-to-blscfg`, `systemd` 262.1 → 262.2 (`systemd systemd-container systemd-libs systemd-networkd systemd-oomd-defaults systemd-pam systemd-resolved systemd-shared systemd-sysusers systemd-udev`) | Changes | Comparison only | Drop (2026-12-03, maintainer) | Side effects of installing packages or a later build date, not choices. Listed so the coverage check accounts for them |

**TL;DR (decided 2026-12-03):** of Bluefin's small conveniences, zest keeps the faster animations, two default-app lines, the first-login wizard setting, `starship` and `open.sh`, the hidden `htop`/`nvtop` entries and the smart card rules for `wheel`; it keeps Fedora's `chsh` (Bluefin deletes it) and swaps in `vim-default-editor`. The RDP rules are tightened (below). The rest is dropped.

### RDP rules: the plan and the path back (decided 2026-12-03, maintainer)

**Why they change.** Fedora asks for a password for most system actions in a
remote session (RDP, Guacamole, SSH), because it can't tell that the person
is at the machine. Our rules removed those prompts for `wheel`. Some prompts
are worth keeping: they're the only thing between "a program running as me"
and a system change. The prompts only protect anything while `sudo` asks for
a password too. On 2026-12-03 the host had passwordless sudo turned on with
`toggle-passwordless-sudo`, temporarily; the maintainer turns it off for
normal use.

**The polkit file for zest.** Every rule that stays also requires an active
session (`subject.active`), and `wheel`, except the app catalogue refresh
(Flatpak `metadata-update`, `appstream-update`, `update-remote`): that one
stays allowed for anyone, as in the old file, so the login screen doesn't
ask (2026-12-04, maintainer). It only downloads Flathub's signed catalogue
and can't install anything.

**Fedora's own defaults for remote sessions** (checked with `pkaction` on the
host, 2026-12-04, after the final review): polkit treats RDP, Guacamole and
SSH sessions as "any", not "active". For those, remote desktop settings
(`org.gnome.controlcenter.remote-session-helper`, `remote-login-helper`) and
the Settings date and time panel (`org.gnome.controlcenter.datetime.configure`)
are refused outright, with no prompt. Reboot, power off, hostname and
system-wide network changes ask once and then remember the password a few
minutes (`auth_admin_keep`). Flatpak `modify-repo` asks every time. So each
group below is an explicit rule, never "no rule".

| Group | Actions | Why |
|---|---|---|
| No password | Wi-Fi and Bluetooth on/off and joining networks (NetworkManager, `bluez`), app updates and update info (Flatpak `*-update`, `metadata-update`, `appstream-update`, `update-remote`), colour profiles (`colord`), keyboard and language (`locale1`) | Daily, low risk, the same as at the machine |
| Password once, remembered a few minutes (`AUTH_ADMIN_KEEP`) | Installing and removing apps (Flatpak `app-install`, `runtime-install`, `app-uninstall`, `runtime-uninstall`), date and time (`org.gnome.controlcenter.datetime.configure` for the Settings panel, `timedate1` behind it), hostname (`hostname1`), `admin:///` in Files (gvfs; already works this way); the Unlock button on the Users, Remote Login and Printers pages in Settings (`org.gnome.controlcenter.user-accounts.administration`, `org.gnome.controlcenter.remote-session-helper`, `org.opensuse.cupspkhelper.mechanism.all-edit`; moved here 2026-12-06, see step 18) | Real system changes, done rarely |
| Always ask (explicit `AUTH_ADMIN` rule) | The Secure Shell switch (`org.gnome.controlcenter.remote-login-helper`) and the gnome-remote-desktop daemon calls outside the Remote Login page's unlock (`org.gnome.remotedesktop.*`), adding or changing app sources (Flatpak `configure-remote`, and `configure`; corrected 2026-12-05, see step 18), turning all networking off (NetworkManager `enable-disable-network`; added 2026-12-05), system-wide network changes (VPN, DNS, connections for all users: NetworkManager `settings.modify.system`), reboot and power off (`login1`) | Each changes who or what can reach the box. Without the explicit rule, remote desktop settings would be refused and the rest only asked once |
| Dropped | ModemManager (no modem), audio and RealtimeKit, suspend and hibernate | Added "preventively", never tied to a problem. Come back only if the retest shows one |

The retest settles the exact NetworkManager actions: joining Wi-Fi must work
without a password, editing VPN or DNS settings must ask. If one action covers
both, security wins (2026-12-04, maintainer): joining a new network asks once,
and the Wi-Fi on/off switch stays free.

**The udev file for zest:** only
`KERNEL=="rfkill", SUBSYSTEM=="misc", GROUP="wheel", MODE="0664"` (the Wi-Fi
and Bluetooth toggles over RDP, recorded in dotfiles
`docs/system/archived/rfkill-remote-access-udev.md`). Instead of the rest:
GNOME Disks asks for a password (Fedora's normal behaviour); a serial device
(Arduino, ESP32) means joining the `dialout` group; GPU compute already works
(Fedora opens the render nodes to everyone). Raw disks and keyboards stay
closed.

**The retest (milestone 3), over RDP and Guacamole into the zest VM:** each
problem the old polkit file recorded (Wi-Fi settings, Bluetooth, app installs
in Bazaar and Warehouse, the hostname, date and locale panels, colour profile
prompts at login, the update info prompt at the login screen, `admin:///` in
Files), plus the Wi-Fi and Bluetooth toggles. Each one either works without a
prompt or asks as the table says.

**The path back, if something breaks:**

1. **See what asked.** After typing the password, `journalctl -b -u polkit`
   names the action that asked for it. A refusal with no prompt logs
   nothing, so for that add a temporary
   `/etc/polkit-1/rules.d/00-log.rules` holding
   `polkit.addRule(function(a, s) { polkit.log(a.id + " " + s); });`, try
   again, read `journalctl -u polkit`, then delete the file. For a device,
   the error usually names the `/dev/` path.
2. **Fix it on the machine right away, no rebuild.** Put one narrow rule for
   that action in `/etc/polkit-1/rules.d/` (polkit picks it up on its own),
   or one device line in `/etc/udev/rules.d/` and run
   `sudo udevadm control --reload && sudo udevadm trigger`. Files in `/etc`
   survive image updates.
3. **The old rules are in git** at commit `26804d6`:
   `git show 26804d6:system_files/bluefin/etc/polkit-1/rules.d/90-remote-desktop-permissions.rules`
   and
   `git show 26804d6:system_files/bluefin/etc/udev/rules.d/90-wheel-hardware-access.rules`.
   Copy only the rule you need, not the whole file.
4. **Then move it into the image** as its own rule, with a comment saying
   what failed and when (the old polkit file's "DISCOVERED" style), so every
   grant has a recorded reason. Delete the `/etc` copy after the update.
5. **If an update breaks remote access completely:** SSH in and run
   `sudo bootc rollback`, then reboot. The boot menu is the fallback only
   with a monitor and keyboard plugged in, since the box normally has none.

**At the host switch:** `sudo ostree admin config-diff | grep -E 'polkit|udev'`
lists hand-made rules in `/etc`, which would carry old grants over to zest
(plan, "Moving the host over").

**TL;DR:** the RDP rules get tighter, not removed. No password for Wi-Fi,
Bluetooth and app updates; one remembered password for installs, date and
time, hostname, admin files and Settings' Unlock buttons; always ask for
the Secure Shell switch, new app sources, VPN and DNS changes, and reboots. Only the radio switch device
rule stays. If something breaks: find the action in the polkit log, add one
narrow rule in `/etc`, then move it into the image with its reason.

## 6. Homebrew

| Item | What it does | Bluefin adds / removes / changes | Source | Decision | Notes |
|---|---|---|---|---|---|
| Homebrew itself | `ghcr.io/ublue-os/brew` layer: `brew-setup.service`, `/usr/bin/brew-preinstall`, `/usr/libexec/brew-preinstall`, `brew-preinstall.service` (per user), presets `01-homebrew.preset` and `01-brew-preinstall.preset`, `/etc/profile.d/brew.sh`, `brew-bash-completion.sh`, `/etc/security/limits.d/30-brew-limits.conf`; the `15-brew-trust.sh` hook (dropped with ChairLift, section 5) | Adds | `ublue-os/bluefin:Containerfile` (brew stage) | Keep (2026-12-01, requirements), as an optional lane (2026-12-03, maintainer, option C): daily shell tools come from the image, Homebrew is for fast-moving tools (`codex`, Node versions) and trying things without a rebuild; nothing important depends on it | Gets into zest by copying the brew layer, pinned by digest (2026-12-05, maintainer). Alternatives weighed: Homebrew for everything, no Homebrew, Nix, distrobox, version managers |
| Homebrew automatic updates | `brew-update.service`, `brew-update.timer`, `brew-upgrade.service`, `brew-upgrade.timer` (off; uupd runs updates instead) | Adds | `ublue-os/bluefin:Containerfile` (brew stage) | Keep, turned on (2026-12-03, maintainer): Homebrew's own upgrade timer replaces uupd's Homebrew step | Requirement: keep automatic updates; goes with the uupd decision |
| Bluefin's Brewfiles | `/usr/share/ublue-os/homebrew`: `ai-tools artwork cli cncf experimental-ide fonts full-desktop ide k8s-tools swift system-dx-flatpaks system-flatpaks` | Adds | `ublue-os/bluefin:system_files/shared` | Drop Bluefin's (2026-12-03, maintainer, with option C; confirmed on its own 2026-12-04) | greatlem0n-os's own Brewfiles (`custom/brew/`) carry over as optional lists, minus the tools that move into the image |

**TL;DR (decided 2026-12-03):** Homebrew stays but becomes optional: the tools your shell depends on (`eza fzf zoxide gh shellcheck`) move into the image from Fedora's repos, and Homebrew keeps fast-moving tools and experiments, updated automatically. Bluefin's Brewfiles go; ours stay as optional lists. Zest copies Homebrew from `ghcr.io/ublue-os/brew` (decided 2026-12-05).

## 7. Flatpaks

| Item | What it does | Bluefin adds / removes / changes | Source | Decision | Notes |
|---|---|---|---|---|---|
| Bazaar installed at boot | `/usr/share/flatpak/preinstall.d/bazaar.preinstall` | Adds | `ublue-os/bluefin:system_files/shared` | Keep (2026-12-02, milestone 1) | Same path in zest |
| Bazaar's configuration | `/etc/bazaar/bazaar.yaml`, `curated.yaml`, `blocklist.yaml`, banner images `01-bluefin-day.jxl 01-bluefin-night.jxl 02-bluefin-day.jxl 02-bluefin-night.jxl 03-bluefin-day.jxl 03-bluefin-night.jxl 04-bluefin-day.jxl 04-bluefin-night.jxl 05-bluefin-day.jxl 05-bluefin-night.jxl 06-bluefin-day.jxl 06-bluefin-night.jxl 08-bluefin-day.jxl 08-bluefin-night.jxl 10-bluefin-day.jxl 10-bluefin-night.jxl 11-bluefin-day.jxl 11-bluefin-night.jxl`, `/usr/share/ublue-os/flatpak-overrides`, `/usr/lib/tmpfiles.d/bazaar-flatpak.conf`, `bazaar.service` (per user), `/usr/share/ublue-os/bazaar-install-count` | Adds | `ublue-os/bluefin:system_files/shared` | Drop (2026-12-04, maintainer): Bazaar runs with its own defaults on Flathub | Bluefin's curated store page and the `host-etc` override. The hooks send JetBrains and VS Code installs to `ujust` and Homebrew, the store page and banners are Bluefin's, the blocklist only hides editors, and the override exists only so Bazaar can read `/run/host/etc/bazaar` |
| Flathub remote | `/etc/flatpak/remotes.d/flathub.flatpakrepo` | Adds | `ublue-os/main:install.sh` | Replace (2026-12-01, milestone 1) | Zest adds Flathub with its first-boot service |
| Full app list | Bluefin installs only Bazaar at boot; the rest through Brewfiles (`system-flatpaks`) and the `99-flatpaks` hook | Adds | `ublue-os/bluefin:system_files/shared` | Replace (2026-12-02, milestone 1) | Zest: Bazaar and Extension Manager always, the rest with `zest install-flatpaks` |
| Per-app overrides for new users | Chrome and VS Code Flatpak overrides in `/etc/skel` | Adds | `ublue-os/bluefin:system_files/shared` | Drop (2026-12-03, maintainer), see section 5 | See section 5; Flatseal overrides are parked (plan) |

**TL;DR (decided 2026-12-04):** how Flatpaks install is settled, and Bluefin's Bazaar setup (curated page, banners, blocklist, hooks) is dropped: Bazaar runs with its own defaults.

## 8. `ujust` recipes

| Item | What it does | Bluefin adds / removes / changes | Source | Decision | Notes |
|---|---|---|---|---|---|
| ujust | `/usr/bin/ujust`, recipes in `/usr/share/ublue-os/just` (`00-entry apps changelog default shared system update`), bash, zsh and fish completions | Adds | `ublue-os/bluefin:system_files/shared` | Replace (2026-12-02, milestone 1) | The `zest` command; only recipes the maintainer uses. Recipes kept as `zest` recipes (2026-12-04, maintainer, from the host's shell history): `update` (as `zest update`, already decided), `bios` (reboot into firmware setup, as `zest bios`), `toggle-updates` (pause or resume the automatic updates, as `zest toggle-updates`), `toggle-sudo` and `tailscale-exit-node` (kept 2026-12-06, maintainer: still used; they were listed as dropped, but zest already shipped both). Dropped: `bluefin-cli` and `toggle-user-motd` (their features are dropped), `install-vscode-extensions`, `changelogs` (each used once; the plain commands still work) |

**TL;DR (decided 2026-12-04):** the `zest` command replaces ujust, with three recipes from Bluefin's: `zest update`, `zest bios` and `zest toggle-updates`. The rest are dropped.

## 9. GNOME extensions and default settings

| Item | What it does | Bluefin adds / removes / changes | Source | Decision | Notes |
|---|---|---|---|---|---|
| Dash to Dock, Blur my Shell, Logo Menu | `/usr/share/gnome-shell/extensions/dash-to-dock@micxgx.gmail.com`, `blur-my-shell@aunetx`, `logomenu@aryan_k` | Adds | `ublue-os/bluefin:.gitmodules`, `build-gnome-extensions.sh` | Replace (2026-12-02, milestone 1) | Fedora packages in zest, on by default |
| AppIndicator | `/usr/share/gnome-shell/extensions/appindicatorsupport@rgcjonas.gmail.com` | Adds | `ublue-os/bluefin:.gitmodules` | Keep (2026-12-04, maintainer): Fedora's `gnome-shell-extension-appindicator`, turned on by default | In use on the host; left out of milestone 1 |
| GSConnect | `/usr/share/gnome-shell/extensions/gsconnect@andyholmes.github.io`, `nautilus-gsconnect`, `org.gnome.Shell.Extensions.GSConnect.metainfo.xml`, `/usr/libexec/installed-tests/gsconnect` | Adds | `ublue-os/bluefin:.gitmodules`, `04-packages.sh` | Drop (2026-12-04, maintainer): not turned on on the host | Phone integration (KDE Connect) |
| Caffeine | `/usr/share/gnome-shell/extensions/caffeine@patapon.info` | Adds | `ublue-os/bluefin:.gitmodules` | Drop (2026-12-04, maintainer): not turned on on the host | Keeps the screen awake |
| Gradia and Bazaar integration | `gradia-integration@alexandervanhee.github.io`, `bazaar-integration@kolunmi.github.io` | Adds | `ublue-os/bluefin:.gitmodules` | Drop (2026-12-04, maintainer): not turned on on the host | Screenshot tool and Bazaar hooks |
| Extensions the host uses that Bluefin doesn't ship | Tailscale, Search Light, Alphabetical App Grid | (host) | Plan "Observed on the host" | Alphabetical App Grid: Keep per user (2026-12-02). Tailscale and Search Light: Drop (2026-12-04, maintainer): not installed on the host; only stale entries in its enabled-extensions list | The plan listed Tailscale and Search Light as in use; the host check (2026-12-03) found them off, and the final review (2026-12-04) found they aren't installed at all |
| GNOME default settings | `/usr/share/glib-2.0/schemas/zz0-bluefin-modifications.gschema.override`; dconf `/etc/dconf/db/distro.d/01-bluefin-folders`, `02-bluefin-keybindings`, `03-bluefin-ptyxis-palette`, `04-bluefin-logomenu-extension`, `05-blur-my-shell-extension`, `06-bluefin-dash-to-dock-extension`, lock `01-bluefin-locked-settings`; `dconf-update.service` | Adds | `ublue-os/bluefin:system_files/shared`, `05-override-install.sh`, `17-cleanup.sh` | Replace (2026-12-04, maintainer): zest's own settings carry the Bluefin values the host uses today, so nothing changes at the switch. Desktop: weekday in the clock, minimise/maximise/close buttons, new windows centred, folders first in file pickers (GTK 3 and 4), the power button asks, no hot corner. One fixed workspace (`num-workspaces=1`, `dynamic-workspaces=false`; the maintainer uses a single workspace, Bluefin gave 4). Fonts and theme: Adwaita Sans (interface 11, documents 12, bold title bars), JetBrains Mono 11, `adw-gtk3`. Shortcuts: Super+D show desktop, Super+Tab switch apps, Alt+Tab switch windows (with Shift for backward), Super+Down restore, Super+E home folder, Ctrl+Alt+T and Ctrl+Alt+Return terminal (`xdg-terminal-exec`), Ctrl+Shift+Esc Mission Center. Search: Bazaar and Calculator. Ptyxis: no bell, no session or window size restore. Dropped: GNOME Software settings and their locks, the open-any-terminal settings (not installed), the Alpaca and emoji picker shortcuts (apps not installed), and Bluefin's favourites, extension list, app folders, wallpaper and Ptyxis palette defaults. Also kept (2026-12-04, maintainer, after the final review found the maintainer never set them): no overview at login (`disable-overview-on-startup`), the dock's running-app dots (`running-indicator-style='DOTS'`), theme (`apply-custom-theme`) and transparency (`customize-alphas`, `min-alpha=0.5`), popup blur off (Blur my Shell `popup/blur=false`), and Logo Menu's buttons pointed at zest's apps: Terminal `xdg-terminal-exec` (Ptyxis), Software `flatpak run io.github.kolunmi.Bazaar`, System Monitor `flatpak run io.missioncenter.MissionCenter`. Confirmed the same day: the second terminal shortcut, Ptyxis not restoring window size, bold title bars and size-12 document text | Zest has its own override (`zz0-greatlem0n-os.gschema.override`) with only the extensions turned on. Of Bluefin's 76 keys, the maintainer changed 29 personally (not 41, as first counted; corrected 2026-12-04); those live in `~/.config/dconf/user` and carry over on their own. Logo Menu's settings use the schema ID `org.gnome.shell.extensions.logo-menu` (lower case; Bluefin's override names `Logo-menu`, which doesn't match, so its values only came from dconf). Fedora's Logo Menu has no `show-power-option`, `show-gamemode` or `show-distroshelf` keys (those are Bluefin's fork). Its own defaults are `gnome-terminal`, `gnome-software` and `gnome-system-monitor`, none of which zest has. Shortcuts that run commands are dconf files, not the gschema override (relocatable schemas). Also kept (2026-12-04, maintainer): "app not responding" after 20 seconds instead of GNOME's 5 (`check-alive-timeout`, helps over laggy RDP) and subpixel font smoothing (`font-antialiasing=rgba`, today's look) |

**TL;DR (decided 2026-12-04):** AppIndicator joins the three main extensions; GSConnect, Caffeine, Gradia, Bazaar integration, Tailscale and Search Light are dropped (none are on). zest carries the Bluefin settings the host lives on (desktop, fonts, shortcuts, search, Ptyxis), with one workspace instead of 4. Also kept: the 20-second "not responding" wait, subpixel font smoothing, and (after the final review) Bluefin's dock, popup blur and overview-at-login values, with Logo Menu's buttons pointed at Ptyxis, Bazaar and Mission Center.

## 10. Branding and artwork

| Item | What it does | Bluefin adds / removes / changes | Source | Decision | Notes |
|---|---|---|---|---|---|
| Fedora logos replaced | `fedora-logos` removed (`generic-logos` swapped in, then erased from the package database); Bluefin art in `/usr/share/pixmaps`: `fedora-logo-icon.png fedora-logo-small.png fedora-logo-sprite.svg fedora-logo.png system-logo-white.png`; boot splash `/usr/share/plymouth/themes`; Fedora art gone from `/usr/share/anaconda`, `/usr/share/firstboot`, `/usr/share/oxygen` | Removes, changes | `ublue-os/bluefin:build_files/shared/build.sh`, `system_files/shared` | Drop (2026-12-04, maintainer): zest keeps Fedora's logos | |
| Wallpapers | `/usr/share/backgrounds` (Bluefin sets), `11-bluefin.xml` | Adds | `ublue-os/bluefin:Containerfile` (wallpapers stage), `05-override-install.sh` | Drop (2026-12-04, maintainer) | The host's wallpaper is the maintainer's own file in `~/.local/share/backgrounds`, so it carries over |
| Logos and icons | `/usr/share/ublue-os/bluefin-logos`, `/usr/share/icons/hicolor` | Adds | `ublue-os/bluefin:system_files/shared` | Drop (2026-12-04, maintainer) | |
| User pictures | `/usr/share/pixmaps/faces` replaced with Bluefin's | Changes | `ublue-os/bluefin:05-override-install.sh` | Drop (2026-12-04, maintainer) | The host's user picture is its own copy in `/var/lib/AccountsService/icons`, so it carries over |
| fastfetch | `/usr/share/ublue-os/fastfetch.jsonc`, `/etc/ublue-os/fastfetch.json`, `/usr/bin/ublue-fastfetch`, `/etc/profile.d/ublue-fastfetch.sh`, `/usr/share/ublue-os/fastfetch-user-count` | Adds | `ublue-os/bluefin:system_files/shared` | Replace (2026-12-02, plan "Requirements"; styling kept 2026-12-05, build order step 26) | Superseded by step 26: Fedora's logo with the maintainer's styling, not stock. Was: stock fastfetch; Fedora's logo instead of Silverblue's, built later (was the plan's taste item: ship `/etc/xdg/fastfetch/config.jsonc` with `"logo": {"source": "fedora"}` plus the `fastfetch --gen-config` module list). A `~/.config/fastfetch/config.jsonc` from dotfiles overrides `/etc/xdg`, so check dotfiles first |
| Welcome message (MOTD) | `/usr/share/ublue-os/motd`, `/usr/bin/ublue-motd`, `/etc/profile.d/ublue-motd.sh` | Adds | `ublue-os/bluefin:system_files/shared` | Drop (2026-12-01, requirements) | |

**TL;DR (decided 2026-12-04):** all of Bluefin's artwork is dropped and zest keeps Fedora's logos. Your wallpaper and user picture are your own files and carry over. fastfetch gets the Fedora logo with the maintainer's own styling (changed from stock 2026-12-05, build order step 26); the welcome message is dropped.

---

## finpilot

Read at `projectbluefin/finpilot` commit `8ab4465bf604d666a200703d8fab826338564df0`
(2026-12-04): `Containerfile`, `build/`, `.github/` (workflows, Renovate),
`Justfile`, `tests/`, `iso/`, `.pre-commit-config.yaml`, `AGENTS.md`. This
repo started from an older finpilot, so the Brewfile, Flatpak and Justfile
checks, Renovate and the cleanup workflow already match. Only what is new or
different is listed. Decisions: maintainer, 2026-12-04.

| Technique | What it does | Where in finpilot | This repo today | Recommendation | Decision |
|---|---|---|---|---|---|
| Build in separate steps | Packages, files and cleanup are separate `RUN` steps, so a config change doesn't redo the package step | `Containerfile` | `Containerfile.zest` runs everything in one step: any config change rebuilds every package | adopt | Adopt, milestone 3: faster local rebuilds. Smaller updates are not guaranteed: finpilot gets those from a CI layer cache and rechunking, so measure zest's update size before claiming it |
| Strict image check | `bootc container lint --fatal-warnings` | `Containerfile` | `bootc container lint` (warnings scroll past) | adopt | Adopt, milestone 3 |
| Retry the build | 3 tries, 5 minutes apart (`nick-fields/retry`) | `build-image.yml` | No retry | adopt | Adopt, CI phase (already decided 2026-12-03, plan "CI") |
| Wait before trusting new GitHub Actions | Renovate merges third-party Actions updates only once the release is 3 days old | `renovate.json` | Merged right away | adopt | Adopt, CI phase: time for a compromised update to be spotted before it runs in the build that holds the signing key |
| Fedora major versions wait | finpilot turns off Fedora major updates in Renovate, so a `46` PR can't appear before release | `renovate.json` | A major opens a PR (never auto-merged), possibly during Fedora's beta | adopt, adapted | Adopt, CI phase, adapted: major updates of the Fedora base wait for approval in Renovate's dependency dashboard (`dependencyDashboardApproval`), not turned off. Routine: a few weeks after release, tick it, let CI build, pause the PC with `zest toggle-updates`, merge, let the VM update first, resume the PC after a few days |
| Safe pre-commit Brewfile check | The hook calls a validation script and never runs a Brewfile as code; Renovate keeps the hook versions current (`:enablePreCommit`) | `.pre-commit-config.yaml`, `build/validate-brewfiles.sh` | Our hook looks in `brew/`, which doesn't exist, so it never runs; it would run `brew bundle check` (Brewfiles are Ruby). `pre-commit-hooks` is at v4.4.0 | adopt | Adopt, CI phase: point it at `custom/brew/`, check without running the Brewfile, let Renovate update it |
| Build summary | Each build reports image size and layer count | `build-image.yml` | None | adopt | Adopt, CI phase |
| Testing → stable promotion | Builds publish `:testing`; the exact tested image is copied to `:stable` after checks, without a rebuild | `promote-main-to-stable.yml`, `execute-release.yml` | Builds publish straight to `:stable`; during the migration `:zest` in the VM plays the testing role | later | Later: decide when zest becomes official |
| Rechunking | Reorganises layers for smaller update downloads | `build-image.yml` (`chunkah`) | Commented-out `hhd-dev/rechunk` | later | Later: measure zest's update size after the build is split into steps |
| CI package cache | Keeps DNF downloads between CI builds | `build-image.yml` (`dnf-cache`) | None | later | Later: speed only |
| CI layer cache | Stores built image layers in the registry and reuses them, so unchanged steps keep their layers and updates stay small (`REGISTRY_CACHE_WRITE`, `--cache-from`/`--cache-to`) | `build-image.yml`, `Justfile` | None | later | Later (2026-12-04, maintainer): with rechunking, once zest's update size is measured. Found by the final review |
| Keyless signing and provenance | Signs with GitHub's identity instead of a key; SLSA attestation | `build-image.yml` | Key-based cosign v2, checked through `policy.json` | skip | Skip: `policy.json` can't verify GitHub's keyless certificates (AGENTS.md, "Do NOT move to keyless OIDC"), so updates would break |
| Bluefin's shared CI actions and `common` layer | `projectbluefin/actions` for every build step; `ghcr.io/projectbluefin/common` copied into the image | `build-image.yml`, `Containerfile` | Our own steps | skip | Skip: would tie the build back to Bluefin |
| Software inventory (SBOM) and release pages | A package list bound to each image digest; GitHub releases | `build-image.yml`, `release-from-build.yml` | None | skip | Skip: built for a public image with many users; `rpm-ostree db diff` shows what changed |
| Alert issue when the build fails | Opens or reopens an issue on a failed main build | `ci-alert.yml` | None | skip | Skip: GitHub emails failed scheduled runs, and the PC keeps the last good image |
| Test suite | 27 `bats` files (372 tests) testing the template's own Justfile, scripts and workflows | `tests/`, `unit-tests.yml` | `build/zest/99-checks.sh` checks the image itself | skip | Skip |
| No optional packages anywhere | `install_weak_deps=0` for every install | `Containerfile` | Used per install where it helps (`30-gnome-extensions.sh`) | skip | Skip: could silently drop helpers, printing pieces included |
| The rest | Containerfile linter (hadolint), AI agent skill files (`.agents/`), Artifact Hub listing, issue templates | various | None | skip | Skip |

**Input for milestone 3:** finpilot installs Homebrew by copying
`ghcr.io/ublue-os/brew` into the image (`COPY --from=brew`). Zest does the
same (decided 2026-12-05, section 6).

**TL;DR (decided 2026-12-04):** from finpilot, zest adopts a build split into
steps and a strict image check (milestone 3), and in the CI phase: build
retries, a 3-day wait before trusting new GitHub Actions, Fedora major
versions waiting for your approval in Renovate's dashboard, a fixed
pre-commit Brewfile check, and an image size summary. Testing→stable
promotion, rechunking and CI caching (packages and layers) wait until zest
is official. Keyless
signing, Bluefin's shared actions, SBOMs, alert issues and finpilot's tests
are skipped.

## Build order for milestone 3

Every Keep and Replace row and every adopted finpilot technique, in the order
to build them. Foundation first, so each step stands on finished ones; look
and feel come after RDP works, so they can be judged the way the box is
really used. "Built in milestone 1" items only need a check that they still
work after the build is split into steps. Each step: build, boot the VM,
`99-checks.sh` passes, commit.

### 0. Build structure

1. **Build in separate steps** (finpilot): packages, then files, then
   cleanup, each its own step in `Containerfile.zest`. First, because every
   later item lands in this structure, and config changes stop re-downloading
   the package layer.
   **Built 2026-12-04:** a config-only change now updates in 2 layers,
   314 kB, against 3.1 GB when the package step changes.
2. **Strict image check** (finpilot): `bootc container lint --fatal-warnings`,
   so warnings from every later step fail the build.

### 1. Foundation: repos, keys, what's removed

3. **Package signing keys**: only the keys of repos zest uses. Repos come
   before packages.
4. **negativo17 `fedora-multimedia` repo and codec builds**, **Container
   signature policy**, **GNOME Software** (Bazaar instead), **Fedora's
   wallpaper logo extension**: built in milestone 1; check only.
5. **Extra codec libraries**: add `intel-vaapi-driver` (the other three are
   already there).
6. **Browser defaults**: Fedora's packages stay; nothing to remove. Recorded
   here so a later cleanup doesn't remove them.

### 2. Services and updates

7. **uupd (system, Flatpak, Homebrew and distrobox updates)** and **Staged
   OS updates**: zest's own services, all automatic at 4 am, with
   `zest update`, `zest toggle-updates` and the battery check. Early, because
   the VM should update itself from now on, as the PC will.
8. **bootc /etc-merge repair services** and **Emergency shell with a locked
   root**: recovery paths, before anything can need them.
   **Built 2026-12-04:** Fedora's base image ships its own CA trust refresh
   since 45.20261205 (`atomic-update-ca-trust.service`), which raced the
   copied `bootc-update-ca-trust.service` at boot, so zest keeps only the
   crypto-policies copy (the build fails once Fedora ships that one too).
   The emergency-shell generator is a pinned copy from fedora-coreos-config.
9. **Tailscale** and **First-boot and first-login setup** (set the user as
   Tailscale operator; the GnuPG smart card line): the package, its service,
   and the two setup jobs together.
   **Built 2026-12-04:** the GnuPG line isn't needed on Fedora 45 (tested
   in the VM: gpg-agent starts `/usr/libexec/scdaemon` with no config), so
   only the operator job was built (`greatlem0n-tailscale-operator.service`).
10. **Podman container auto-update** (timer on for every user), **GTK3 theme
    sync**, **Service drop-ins** (fstrim, mcelog).
    **Built 2026-12-04, except GTK3 theme sync,** which moved to step 15: it
    only works once `adw-gtk3` is installed.
11. **smartmontools**, **Flatpak install at boot**, **Flathub instead of
    Fedora's Flatpak remote**: built in milestone 1; check only.

### 3. Packages

12. **Already in zest** and **Already ours** (`zsh fish tmux rclone`, plus
    our VS Code, cloudflared and Claude Desktop scripts): check only.
13. **Hardware and peripherals**, **Network and enterprise login**,
    **Developer and command-line tools**, **Compatibility and small tools**:
    the kept troubleshooting kit and tools, plus the "Also agreed" additions
    (`eza fzf zoxide gh ShellCheck`; `strace iotop`, `python3-devel` were
    dropped 2026-12-10). Remove
    `gnome-system-monitor` (System Monitor and Help). Turn
    `lm_sensors.service` off (Hardware sensors, section 2): Fedora's preset
    turns it on with the package.
    **Built 2026-12-05:** `iotop` is the `iotop-c` package on Fedora 45 (same
    command); `fzf` and `chsh` were already in Fedora's base.
14. **Security keys and smart cards**: before the smart card rules in step 19.
15. **Desktop helpers** and **Fonts and input methods** (Nerd Font symbols
    from the upstream release file with a checksum, tracked by Renovate;
    decided 2026-12-05), plus **GTK3 theme sync** (moved here from step 10):
    before the GNOME settings that name `adw-gtk3` and JetBrains Mono.
    **Built 2026-12-05:** GTK3 theme sync is Bluefin's, copied unchanged as
    `greatlem0n-gtk3-theme-sync`. It acts once chunk 4 makes `adw-gtk3` the
    default theme.
16. **Shell prompt and aliases**: `starship` from its GitHub release with a
    checksum, tracked by Renovate; `open.sh`; zest's fish files;
    `vim-default-editor` in place of `nano-default-editor`; keep `chsh`, with
    a build check that fails if fish or zsh goes missing. Then try
    `chsh -s /usr/bin/fish` in the VM.
    **Built 2026-12-05.** `open.sh` is `greatlem0n-open.sh`. The `chsh` try
    was skipped: the maintainer keeps zsh as the login shell with the
    dotfiles' hand-off to fish (2026-12-05). `chsh` and the fish/zsh check
    stay in the image.
17. **Homebrew itself** (copy `ghcr.io/ublue-os/brew` as finpilot does,
    pinned by digest; decided 2026-12-05) and **Homebrew automatic
    updates**: last among packages, since it's the optional lane and its
    timer joins the update services from step 7.
    **Built 2026-12-05:** Homebrew adds 165 MB to the image. The update
    service starts brew through bash: SELinux doesn't let systemd execute
    files under `/home`. `zest toggle-updates` now also leaves a marker that
    every update service checks, so a timer that a later image adds stays
    off.

### 4. Config files and remote access

18. **greatlem0n's RDP polkit and udev rules**: the three-group polkit file
    and the rfkill-only udev rule, then the RDP and Guacamole retest in the
    VM. First in this group: the VM becomes reachable the way the PC is,
    and the rest of milestone 3 is tested that way.
    **Built 2026-12-05,** checked action by action with `pkcheck` over SSH
    (polkit sees SSH the same as RDP). **Retested over RDP 2026-12-05:**
    every item asked, or didn't, as the table says. Two things looked wrong
    but aren't the rules: Settings → About greys out the device name over
    RDP although polkit answers "ask once" (the same GNOME 50 problem as the
    Unlock button; `hostnamectl hostname NAME` in a terminal works), and
    after the RDP login's Force Stop ends a desktop still open at the
    machine, the keyring stays locked, so the first app that saves a secret
    (Bazaar) asks for the password once. Guacamole wasn't retested on its
    own: it connects through the same RDP server. GNOME Remote Desktop
    can't use the TPM (its user isn't in the `tss` group, on the PC too), so
    it keeps the Remote Login credentials in a file that it reads only when
    it starts: credentials set right after turning it on need
    `sudo systemctl restart gnome-remote-desktop` or a reboot. **Decided
    2026-12-05 (maintainer): keep Fedora's behaviour.** Adding the user to
    `tss` (a `sysusers.d` line) would fix the restart and stop keeping the
    password in a plain file, but GNOME Remote Desktop seals it to TPM
    measurements 0 to 3 (firmware code and settings, add-in card firmware),
    so a BIOS update or BIOS settings change would refuse every RDP login
    until the credentials are set again (`sudo grdctl --system rdp
    set-credentials` over SSH), and the switch day would need that too.
    Decided while building, against the table above: the rules apply only
    to remote sessions (`!subject.local`), so nothing new asks at the
    machine. `admin:///` was refused outright over RDP (Fedora allows the
    gvfs helper only locally), so the helper needs no password and each file
    operation asks once. Colour profiles are the old file's six actions.
    Reboot and power off also cover `halt` and the `set-reboot-*` actions,
    because logind's policy says they imply a reboot; otherwise a reboot
    would go through without asking for a few minutes after one of them.
    Installing a Flatpak runtime needs no password in practice: Flatpak's
    policy says an app update implies it. A non-wheel user gets Fedora's
    answers, apart from the catalogue refresh.
    **Decided 2026-12-05 (maintainer), after the final review:** Flatpak
    `modify-repo` isn't "adding app sources": it is the system repository
    work every update and install needs ("Update system repository"; an app
    update over SSH was refused until it was allowed). It joins "no
    password"; adding or changing sources is `configure-remote`, which
    always asks, with Flatpak's `configure`. Turning all networking off
    (`enable-disable-network`) always asks: it survives a reboot and would
    cut off a machine with no keyboard. The gnome-remote-desktop daemon
    actions behind the remote desktop settings always ask too, so changing
    those settings over RDP may ask more than once.
    **Decided 2026-12-06 (maintainer): Settings' Unlock asks once.** The
    Unlock button on the Users, Remote Login and Printers pages did nothing
    over RDP: Settings only acts on the click when polkit's answer is "ask
    once" (`auth_admin_keep`), and ignores it on "always ask" or "refused"
    (`.superpowers` overnight research, 2026-12-06, from GNOME's source).
    Their three actions moved to "password once", which reverses "always
    ask" for remote desktop settings. Cost: each action's policy covers
    more (`org.freedesktop.policykit.imply`), so after the password, for a
    few minutes in that session, user accounts (Users) and the
    gnome-remote-desktop settings and starting or stopping system services
    (Remote Login) need no further password, the same as at the machine.
    The device name in About stays greyed: that page wants a "yes" with no
    password, and gets none remotely (use `hostnamectl hostname NAME`).
    `99-checks.sh` fails if one of the three stops asking once.
19. **Smart card access** (wheel rules), after step 14's packages.
    **Built 2026-12-05,** Bluefin's file unchanged.
20. **Faster GNOME animations**, **Default apps** (PDF → Papers,
    `.flatpakref` → Bazaar), **First-login wizard**, **Hidden menu entries**
    (`htop`, `nvtop`, fish).
    **Built 2026-12-05:** the animation setting is in `environment.d`
    (Fedora ships `/etc/environment` itself). The wizard needed nothing:
    Fedora's own `vendor.conf` already skips the software page, and the
    build checks it still does. Fish has no menu entry on Fedora 45.
21. **ujust**: the `zest` recipes `zest bios` and `zest toggle-updates` (the
    second ships with step 7).
    **Built 2026-12-05:** `zest bios` asks with a plain y/N (no `gum`).

### 5. Apps

22. **Bazaar installed at boot**, **Flathub remote**, **Full app list**:
    built in milestone 1; check only. **Checked 2026-12-05:** passing.

### 6. Look and feel

23. **Dash to Dock, Blur my Shell, Logo Menu**: built in milestone 1; check
    only. **AppIndicator**: add `gnome-shell-extension-appindicator`, on by
    default. **Built 2026-12-05.**
24. **GNOME default settings**: the desktop, workspace, font, shortcut,
    search and Ptyxis values the PC uses today, the 20-second wait and
    subpixel smoothing, and Bluefin's dock, popup blur and overview values,
    with Logo Menu's buttons pointed at Ptyxis, Bazaar and Mission Center
    (schema ID `org.gnome.shell.extensions.logo-menu`). **Extensions the host uses that Bluefin doesn't
    ship**: Alphabetical App Grid stays a per-user install; nothing to build.
    **Built 2026-12-05,** with two findings: the mutter keys go in a
    GNOME-only section (`[org.gnome.mutter:GNOME]`), because Fedora's own
    GNOME-only section turns `dynamic-workspaces` back on in a GNOME
    session; and `glib-compile-schemas` skips a mistyped key silently, so
    the build now compiles with `--strict`. The three command shortcuts
    are a dconf file in `/etc/dconf/db/distro.d/`. The final review found
    that an update keeps a compiled dconf database that was changed on the
    machine, and the PC's is (Bluefin rebuilds it at every boot), so after
    the switch it would keep Bluefin's values and never show zest's
    shortcuts; `greatlem0n-dconf-update.service` rebuilds it at every
    boot, as Bluefin's own `dconf-update.service` does.
25. **fastfetch**: stock, with Fedora's logo (superseded by step 26: the maintainer's styling). **Built 2026-12-05:** the
    config repeats fastfetch's default module list, because a config
    without one shows no info lines.
26. Then new taste ideas, tried in the VM.
    **Decided 2026-12-05 (maintainer, in the VM):** the dock pins only
    Files and the terminal (`favorite-apps`; Fedora's list pinned Firefox,
    Calendar, Software, Text Editor and Calculator), and keeps the trash
    (Dash to Dock's default `show-trash`). A default only: the PC's own
    pinned list stays. Also: Logo Menu shows Fedora's logo, single-colour
    (`menu-button-icon-image=1`, `symbolic-icon=true`), instead of GNOME's.
    And fastfetch keeps the maintainer's own styling (separator, colours,
    icon and label per line) in zest's one config file, generated from
    `system_files/bluefin/usr/share/greatlem0n-os/fastfetch.jsonc`: Fedora's
    logo, fastfetch's own OS line, Bluefin's counters left out; no wrapper
    or shell hook.
    **Decided 2026-12-06 (maintainer), from the overnight reviews:** Logo
    Menu's "Extensions" item opens Extension Manager
    (`menu-button-extensions-app`; its default is GNOME's Extensions app,
    which zest leaves out). The login screen never suspends on mains power
    (`/etc/dconf/db/gdm.d/50-greatlem0n-power`): a server reached over RDP
    sits there. On battery it keeps Fedora's default, so a laptop still
    sleeps; the PC's hand-made `/etc/dconf/db/gdm.d/01-local-power` did this
    before and survives the switch. fail2ban ships off on a fresh install:
    zest's build doesn't enable it, and the PC keeps its own enable link
    through the switch.
    **Decided 2026-12-06 (maintainer, taste round 2):** Dash to Dock matches
    the maintainer's machine (small 24 px icons, the dock shrinks to fit,
    hides when any window touches it, shows without pushing against the
    edge, opacity 0.75; the RDP monitor's name and the unused custom colour
    left out). New users get the maintainer's Ghostty settings from
    `/etc/skel/.config/ghostty/config` (Catppuccin Mocha, JetBrains Mono 16,
    140×40, client-side decorations): Ghostty has no system-wide config, so
    existing users, the PC included, keep their own. Ghostty is the default
    terminal (`/etc/xdg/xdg-terminals.list`, so the shortcuts and Logo
    Menu follow, and the dock pins it); Ptyxis stays installed as the
    fallback, because Ghostty needs working OpenGL. The default wallpaper
    and lock screen are the maintainer's lemon logo centered on solid
    green `#2C8A22`, as on their machine
    (`/usr/share/backgrounds/greatlem0n-os/two-thumbs-up-lemon.png`, listed
    in Settings > Appearance). Fedora's background logo extension is
    therefore off by default (it would stamp the Fedora logo on it).
    **Decided 2026-12-07 (maintainer, taste round 3, from comparing the
    PC's settings with a fresh zest account):** Mission Center installs on
    every machine (`mission-center.preinstall`), so Ctrl+Shift+Esc and Logo
    Menu's System Monitor button work before `zest install-flatpaks`. A
    logged-in session never suspends on mains power either
    (`sleep-inactive-ac-type='nothing'`; battery keeps Fedora's default).
    From the PC: green accent colour, 12-hour clock, Files in list view
    with "Delete Permanently" in its menu, hidden files shown in GTK 4 file
    pickers, Shift+Super+S opens the screenshot tool (Print still does).
    The lemon logo on the login screen was tried and reverted the same
    day: GDM showed it at full size and it covered the password prompt,
    so Fedora's logo stays. fish starts without its "Welcome to fish"
    greeting (`greatlem0n-greeting.fish`; a greeting the user set stays).
    Left as they are: screen
    blanking after 5 minutes (it also locks), edge tiling and attached
    dialogs (Fedora's), no browser on a fresh install (still open), and
    personal settings (weather, the other dock pins, the Alpaca and emoji
    shortcuts), which the PC keeps in its own home folder.

**Fresh install, 2026-12-06 (closes milestone 3):** the VM was rebuilt from
scratch on that day's image and the maintainer logged in at its window. A
new account got every default (wallpaper and lock screen, dock, pins, Logo
Menu, one workspace, fonts, Ghostty as the terminal with its config copied
in); no failed units; only Bazaar and Extension Manager installed (Mission
Center joined the short list on 2026-12-07); the three update timers set;
the login screen awake on mains power; fail2ban and Remote Desktop off,
sshd and tailscaled on; Fedora's presets didn't turn `lm_sensors` back on
or add Fedora's Flatpak repo, so the presets fix proposed overnight isn't
needed. Extensions show INACTIVE only while the screen is locked (GNOME
pauses extensions without the `unlock-dialog` mode). The taste rounds of
2026-12-06 and 2026-12-07 above came after it. **Milestone 3 done
2026-12-07.**

### After milestone 3: the CI phase

27. **Third-party sites blocking builds** / **Retry the build** (finpilot):
    retries with a wait.
28. **Wait before trusting new GitHub Actions**, **Fedora major versions
    wait**, **Safe pre-commit Brewfile check**, **Build summary** (finpilot),
    with the plan's CI items (`build-zest.yml`, the two validation fixes,
    gating zest digest bumps, the `:stable` sanity check).

**TL;DR:** build structure first (steps, strict check), then repos and keys,
then the update services so the VM updates itself, then packages, then
remote access (RDP with the new rules, retested), then the rest of the
config, then look and feel. CI improvements follow in the CI phase.
