# System Files

Files copied into the image at their installed path: `system_files/etc/…`
becomes `/etc/…` and `system_files/usr/…` becomes `/usr/…`. This README
stays in the repo (only `etc/` and `usr/` are copied).

## How They Get In

`build/build.sh` (config phase) first checks that no file here would
overwrite one the image already has, from Fedora's base or a package.
Otherwise a file Fedora starts shipping, such as one we copied from upstream,
would be replaced without anyone noticing. A deliberate override goes in
`intended_overrides` in `build.sh`, with a reason. Then:

```bash
cp -R /ctx/system_files/etc /ctx/system_files/usr /
```

Later scripts in the same phase enable services (`build/60-services.sh`),
compile the GNOME schemas and run `dconf update`. `build/99-checks.sh` checks
that what's promised here is in the image.

## Rules

- **Every file starts with a comment:** what it does, where it's installed,
  and which repo file wires it up (enables it, compiles it, reads it). A file
  copied from upstream cites the upstream path, such as
  `ublue-os/bluefin (system_files/shared/…`, which is that repo's layout, not
  ours.
- **Prefer `/usr`** for our own rules and units: an update replaces them
  cleanly, and `/etc` stays free for fixes made on the machine. Use `/etc`
  only where the program reads nothing else (sshd drop-ins, `profile.d`, skel,
  dconf databases, `policy.json`).
- **Our own units and helpers are named `greatlem0n-*`.**
- **`/var` isn't updated by the image** (only at first install), so folders a
  program needs under `/var` come from a `tmpfiles.d` entry.

## What's Here

**Updates** (`build/60-services.sh` enables them)
- `usr/lib/systemd/system/greatlem0n-update-{system,flatpak,brew}.{service,timer}`: 4 am, skipped on battery, never a reboot; paused by `/etc/greatlem0n-os/updates-off` (`zest toggle-updates`)
- `usr/libexec/greatlem0n-update-check`, `etc/xdg/autostart/greatlem0n-update-check.desktop`, `etc/profile.d/greatlem0n-update-check.sh`: the warning when the image is over 7 days old
- `usr/lib/systemd/system/bootc-update-crypto-policies.service`: regenerates the crypto-policy files kept by `/etc`'s merge after an update (from ublue-os/main)

**Flatpaks** (see `custom/flatpaks/README.md`)
- `usr/share/flatpak/preinstall.d/`: Bazaar, Extension Manager, Mission Center and Brave, always installed
- `usr/lib/systemd/system/flatpak-preinstall.service`, `flatpak-add-flathub-repos.service`: the boot-time sync and the full Flathub remote (copied from Bluefin; Fedora has neither)
- `usr/libexec/greatlem0n-flatpak-links`: keeps `/etc/flatpak/preinstall.d/` links in step after `zest install-flatpaks`
- `usr/lib/systemd/system/flatpark-*`, `usr/share/flatpak/flatpark.filter`: FlatPark in Bazaar (from Bluefin and projectbluefin/common)
- `usr/lib/tmpfiles.d/flatpak-exports.conf`: Flatpak's D-Bus service folder at boot, so apps installed during the first login open from the menu

**Remote access**
- `usr/share/polkit-1/rules.d/40-greatlem0n-remote-desktop.rules`: what wheel may do in a remote (RDP or SSH) session: no password, ask once, or always ask
- `usr/share/polkit-1/rules.d/40-greatlem0n-grd-remote-login.rules`: lets GNOME Remote Desktop start RDP logins under GDM 51.2 (kept next to Fedora's new `20-gnome-remote-desktop.rules` until an RDP test shows Fedora's works alone)
- `usr/share/polkit-1/rules.d/40-greatlem0n-smart-card.rules`: smart cards and security keys in remote sessions
- `usr/lib/udev/rules.d/90-greatlem0n-rfkill.rules`: Wi-Fi and Bluetooth switches for wheel over RDP
- `etc/ssh/sshd_config.d/50-security.conf`: keys only, no root login
- `etc/fail2ban/jail.local`, `usr/lib/tmpfiles.d/fail2ban-var-lib.conf`: bans after 3 failures in 10 minutes, escalating 1 h, 1 day, 1 week, 4 weeks (firewalld); off on a fresh install
- `etc/sysctl.d/99-tailscale.conf`, `usr/libexec/greatlem0n-tailscale-operator` and its service: IP forwarding for an exit node, and the admin user as Tailscale's operator (`tailscale` without sudo)

**Signing**
- `etc/containers/policy.json`: default `reject`; our repo `sigstoreSigned` (see AGENTS.md, "Signing")
- `etc/containers/registries.d/greatlem0n-os.yaml`: find cosign signatures as registry attachments
- `etc/pki/containers/greatlem0n-os.pub`: the public key (same as `cosign.pub`)

**Desktop and shell**
- `usr/share/glib-2.0/schemas/zz0-greatlem0n-os.gschema.override`: GNOME defaults (extensions, accent, clock, Files, power)
- `etc/dconf/db/distro.d/50-greatlem0n-shortcuts`, `etc/dconf/db/gdm.d/50-greatlem0n-power`: command shortcuts; the login screen never suspends on mains power. `greatlem0n-dconf-update.service` rebuilds dconf at every boot
- `usr/lib/environment.d/60-greatlem0n-animations.conf`, `etc/xdg/mimeapps.list`, `etc/xdg/xdg-terminals.list`: animations, default apps, Ghostty as the terminal
- `etc/skel/.config/ghostty/config`: Ghostty's settings for new users
- `etc/xdg/fastfetch/config.jsonc`: Fedora's logo with our styling (never regenerate it with `fastfetch --gen-config`)
- `usr/share/backgrounds/greatlem0n-os/`, `usr/share/gnome-background-properties/greatlem0n-os.xml`: the lemon wallpaper
- `usr/libexec/greatlem0n-gtk3-theme-sync` and its user service: GTK 3 apps follow light or dark
- `etc/profile.d/zz-greatlem0n-fish.sh`: interactive bash on a terminal becomes fish (`zest toggle-fish`)
- `etc/profile.d/greatlem0n-starship.sh`, `usr/share/fish/vendor_conf.d/greatlem0n-*.fish`: starship, Homebrew for fish, no greeting
- `etc/profile.d/greatlem0n-open.sh`: `open` opens a file or link in its default app, quietly (from Bluefin)
- `etc/profile.d/default-editor.sh`, `usr/share/fish/vendor_conf.d/default-editor.fish`: vim as `EDITOR`, `VISUAL` and `SUDO_EDITOR`

**System**
- `usr/bin/toggle-passwordless-sudo` (`zest toggle-sudo`): adds or removes `/etc/sudoers.d/99-passwordless` for the current user. Only on trusted single-user machines
- `etc/udev/rules.d/61-fanxiang-s101q-noncq.rules`: NCQ off for the Fanxiang S101Q only (AGENTS.md, "Data SSDs")
- `usr/lib/tmpfiles.d/libvirt-var-lib.conf`: libvirt's `/var` folders with the right SELinux labels (one-time fix for folders made with the wrong label: `sudo restorecon -Rv /var/lib/libvirt /var/log/libvirt /var/cache/libvirt`)
- `usr/lib/systemd/system/fstrim.service.d/`, `mcelog.service.d/`: small fixes copied from Bluefin; `usr/lib/systemd/system-generators/coreos-sulogin-force-generator`: from Fedora CoreOS (pinned copy)

## Useful Commands

```bash
sudo systemctl enable --now fail2ban        # turn fail2ban on
sudo fail2ban-client status sshd            # banned IPs
sudo fail2ban-client set sshd unbanip <IP>  # unban one
pkcheck --action-id <id> --process $$       # test a polkit rule over SSH
```
