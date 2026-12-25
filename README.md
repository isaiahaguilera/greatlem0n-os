# greatlem0n-os

[![Build Image](https://github.com/isaiahaguilera/greatlem0n-os/actions/workflows/build.yml/badge.svg)](https://github.com/isaiahaguilera/greatlem0n-os/actions/workflows/build.yml)

A personal bootc desktop and home-server image built on vanilla
[Fedora Silverblue 45](https://fedoraproject.org/atomic-desktops/silverblue/).
It runs on a mini PC with no monitor, reached over RDP, Guacamole and SSH.
Until 2026-12-16 it was built on [Bluefin](https://projectbluefin.io); the
move is described in [docs/silverblue-migration-plan.md](docs/silverblue-migration-plan.md).

## What Makes this Image Different?

### Desktop and Apps
- **Codecs** from negativo17 (full ffmpeg, hardware video decoding), and Flathub ready to use.
- **Flatpaks, opt-in:** Bazaar (replacing GNOME Software), Extension Manager, Mission Center and Brave are always installed. The rest of the list (`custom/flatpaks/`) installs on request with `zest install-flatpaks` and then stays in sync with the image at every boot. FlatPark apps show in Bazaar too (Bazaar's "Flathub Results Only" hides them).
- **GNOME extensions** as Fedora packages: Dash to Dock, Blur my Shell, Logo Menu, AppIndicator. Our GNOME defaults and shortcuts, a green accent, and the lemon wallpaper.
- **Terminal:** Ghostty (default terminal, `scottames/ghostty` COPR), fish for interactive terminals (`zest toggle-fish` to stay in bash), starship's prompt, fastfetch with Fedora's logo and our styling. Interactive fish shells pick up personal commands in `~/.local/bin` and `~/bin` for non-root users.
- **Development:** Visual Studio Code (Microsoft's repo), Claude Desktop (`claude-desktop-debian`), distrobox, gcc, vim, gh, ShellCheck, eza, fzf, zoxide.
- **Proton Mail Bridge, Lumo and the Proton Drive CLI** (`proton-drive`) from Proton's downloads, checked in the build (signatures for the first two, a pinned checksum for the CLI). The image starts none of them; Bridge turns on its own start at login once it's opened.
- **Virtual machines:** libvirt with QEMU/KVM and `virt-install` (UEFI, Secure Boot and TPM), the default NAT network, and tmpfiles.d entries for libvirt's `/var/lib` folders.
- **Homebrew** as an optional place for personal extras (none installed by the image).

### Remote Access and Security
- **Remote desktop rules (polkit):** over RDP or SSH, daily things need no password, real system changes ask once, and reboot, power off, sleep, new app sources and network-wide changes always ask. RDP logins work with GDM 51.2 (which started asking polkit before a remote login).
- **SSH:** keys only, no root login; **fail2ban** with escalating bans (1 h, 1 day, 1 week, 4 weeks), installed but off on a fresh install (`sudo systemctl enable --now fail2ban`).
- **Signed updates:** `policy.json` accepts only images signed with this repo's key (`/etc/pki/containers/greatlem0n-os.pub`).
- **Tailscale**, with IP forwarding so the machine can be an exit node (`zest tailscale-exit-node enable|disable`); cloudflared.
- **Smart cards and security keys** work in remote sessions (YubiKey tools included).

### Updates and Hardware
- **Automatic updates at 4 am:** the next image is downloaded and staged, Flatpaks and Homebrew are updated, and **nothing ever reboots on its own**. `zest update` runs them now; `zest toggle-updates` pauses them. A notification appears if the image is more than 7 days old.
- **Firmware updates are found, never installed on their own:** the list is checked about once a day, and a notification and terminal line say when updates are available (Secure Boot certificates included). `fwupdmgr update` installs them.
- **Never suspends on mains power** (login screen or logged-in session).
- smartmontools, lm_sensors, powertop, nvtop, GParted.

The full Keep / Replace / Drop list compared with Bluefin is in [docs/bluefin-inventory.md](docs/bluefin-inventory.md).

*Last updated: 2026-12-25*

## Quick Start

**No monitor on the machine? Check your way back in first.** This image turns
off SSH password and root logins, and has no remote desktop login until you set
one. Before rebooting, confirm that you can log in over SSH with a key, as a user
who can use `sudo`. `sudo bootc rollback` and a reboot return to the old image.

Switch an existing bootc machine to this image, then reboot:

```bash
sudo bootc switch ghcr.io/isaiahaguilera/greatlem0n-os:stable
sudo systemctl reboot
```

The first switch from another image can't use
`--enforce-container-sigpolicy`: the machine's own policy doesn't trust this
key yet. After the reboot this image's policy is in place, and updates are
checked against it.

## Working on It

- **[AGENTS.md](AGENTS.md):** how the image is built and published, where
  things go, and the rules for changing it.
- **Build locally:** `just build` (builds `greatlem0n-os:stable`; the build
  checks itself with `build/99-checks.sh`).
- **Test VM:** `just zest-vm-disk`, then `just zest-vm-create` runs it as the
  libvirt VM `greatlem0n-zest`. It starts on the local image; the recipe prints
  the command that makes it follow `:stable`.
- **Check your changes:** `just lint` (shell scripts) and `just check`
  (justfiles).
- **Where things go:** packages in `build/` ([build/README.md](build/README.md)),
  config files in `system_files/` ([system_files/README.md](system_files/README.md)),
  Flatpaks in `custom/flatpaks/` ([custom/flatpaks/README.md](custom/flatpaks/README.md)),
  `zest` recipes in `custom/zest/*.just` (only recipes actually used, and only
  ones that depend on the image).

## Build System

- **GitHub Actions** (`build.yml`) builds every change to `main` except
  docs-only ones, and every Fedora base update Renovate brings in. Each build is
  rechunked with chunkah so updates download only what changed (if that fails,
  the plain image is used), pushed once, signed with cosign, and checked with the
  same policy machines use. Only then is that exact image tagged
  `stable.YYYYMMDD`, `YYYYMMDD` and, last, `stable`.
- **Renovate** keeps the base image, Actions and downloads current, merging
  automatically once the build passes.
- **Checks** on pull requests: shellcheck, Flatpak IDs, justfile formatting,
  Renovate config. Old images are deleted after 90 days.

## Resources

- [bootc documentation](https://bootc-dev.github.io/bootc/)
- [Fedora Silverblue](https://docs.fedoraproject.org/en-US/fedora-silverblue/)
- [Universal Blue](https://universal-blue.org/) and [Bluefin](https://docs.projectbluefin.io/), where parts of this image come from
