# System Files

This directory contains system-level configuration files that get copied directly into the OS image during build. It follows the Universal Blue pattern used in Bluefin's modular OCI architecture.

## Structure

```
system_files/
└── shared/
    ├── etc/
    │   ├── polkit-1/
    │   │   └── rules.d/
    │   │       └── *.rules          # PolicyKit authorization rules
    │   ├── profile.d/
    │   │   └── *.sh                 # Shell environment setup (bash/sh/zsh)
    │   └── udev/
    │       └── rules.d/
    │           └── *.rules          # Device access rules
    └── usr/
        ├── bin/
        │   └── *                    # System scripts and utilities
        ├── lib/
        │   └── tmpfiles.d/
        │       └── *.conf           # Boot-time directory/file creation
        └── share/
            └── fish/
                └── vendor_conf.d/
                    └── *.fish       # Fish shell environment setup
```

The `shared/` directory mirrors the root filesystem structure. Files are copied with:
```bash
cp -r /ctx/system_files/shared/* /
```

This means `system_files/shared/etc/polkit-1/rules.d/90-example.rules` becomes `/etc/polkit-1/rules.d/90-example.rules` in the final image.

### `bluefin/`: Bluefin-only files

`system_files/bluefin/` uses the same layout, but only the Bluefin-based `:stable` image copies it (`build/bluefin/10-bluefin-only.sh`). The experimental `:zest` image never does. It holds what exists only because the base is Bluefin: the fastfetch overrides, and the maintainer's own RDP polkit and udev rules (written for RDP on Bluefin, not part of Bluefin), which are parked here until an RDP test on `:zest` shows which parts are needed. Those two rules move back to `shared/` only if that test needs them. The folder is deleted when `:zest` becomes official (see `docs/silverblue-migration-plan.md`).

### `zest/`: zest-only files

`system_files/zest/` uses the same layout, but only the experimental `:zest` image (`Containerfile.zest`) copies it, first thing in `build/zest/build.sh`. It holds what a vanilla Silverblue base needs that Bluefin already had:

- `etc/containers/policy.json`: zest's own container signature policy (the `:stable` image patches Bluefin's instead, `build/03-patch-containers-policy.sh`)
- `usr/lib/systemd/system/flatpak-add-flathub-repos.service`: adds the full Flathub remote on first boot
- `usr/lib/systemd/system/flatpak-preinstall.service`: installs the listed Flatpaks at every boot (copied from Bluefin; Fedora has none)
- `usr/lib/systemd/system/flatpark-filter-copy.path`, `.service`, `flatpark-metadata-sync.service`, `.timer`, and `usr/share/flatpak/flatpark.filter`: FlatPark, a second app store in Bazaar (copied from Bluefin; the remote file itself is downloaded in `build/zest/10-foundation.sh`)
- `usr/libexec/greatlem0n-flatpak-links`: run by that service first; once `zest install-flatpaks` has turned the full list on, keeps its links in `/etc/flatpak/preinstall.d/` in step with the image
- `usr/lib/tmpfiles.d/flatpak-exports.conf`: creates Flatpak's D-Bus service folder at boot, so apps installed during the first login open from the menu
- `usr/share/flatpak/preinstall.d/`: `bazaar.preinstall` and `extension-manager.preinstall`, the two apps every zest machine gets (the rest wait for `zest install-flatpaks`, see `custom/flatpaks/README.md`)
- `usr/share/glib-2.0/schemas/zz0-greatlem0n-os.gschema.override`: GNOME defaults (the extensions turned on), compiled by `build/zest/30-gnome-extensions.sh`

A path may exist in only one of `shared/`, `bluefin/` and `zest/`, so copy order never decides which file wins.

## Adding System Files

### PolicyKit Rules

PolicyKit rules control authorization for system operations. Place `.rules` files in:
```
system_files/shared/etc/polkit-1/rules.d/
```

Example use cases:
- Remote desktop permissions
- Package manager authorization
- Hardware access control

### Udev Rules

Udev rules control device permissions and hardware access. Place `.rules` files in:
```
system_files/shared/etc/udev/rules.d/
```

Example use cases:
- Wheel group hardware access
- Custom device permissions
- USB device handling

### Other System Files

You can add any system configuration files by mirroring their final path:
- `/usr/share/` configs → `system_files/shared/usr/share/`
- `/etc/` configs → `system_files/shared/etc/`

## Why This Pattern?

This structure aligns with Universal Blue's modular architecture:

1. **Matches Bluefin OCI pattern** - When migrating to modular architecture, OCI containers use `system_files/shared/`
2. **Clear organization** - Mirrors actual filesystem layout
3. **Future-proof** - Ready for modular migration
4. **Explicit** - Easy to see what files go where

## Current System Files

### PolicyKit Rules

**`90-remote-desktop-permissions.rules`** - Remote Desktop (RDP) Authorization (in `bluefin/`)

Mirrors local behavior to remote sessions for wheel users. Fixes password prompts that don't appear when physically at the machine:

- **Pre-session**: Flatpak metadata updates, RDP login helpers
- **Active session**: NetworkManager, Flatpak operations, GNOME Control Center, Bluetooth, audio devices, color management, power operations
- **GVFS admin**: Allows `admin:///` in GNOME Files with proper authentication

**Philosophy**: Only mirrors actions that wheel users can do locally without password. Never suppresses prompts that would appear locally.

**Security**: All rules require wheel group membership. Session-based rules require active session. File operations require authentication (AUTH_ADMIN_KEEP).

### Udev Rules

**`90-wheel-hardware-access.rules`** - Hardware Access for Remote Sessions (in `bluefin/`)

Grants wheel users direct hardware access when connecting via RDP/SSH. Default `TAG=="uaccess"` only works for local sessions, causing permission denied errors remotely.

**Devices granted access**:
- Radio controls (`/dev/rfkill`) - WiFi/Bluetooth toggles
- Serial devices (`/dev/ttyUSB*`, `/dev/ttyACM*`) - Arduino, ESP32, serial consoles
- Video capture (`/dev/video*`) - Webcams, capture cards
- USB devices (`/dev/bus/usb/*`) - Firmware flashing, diagnostics
- Block devices (`/dev/sda`, `/dev/nvme*`) - Disk management, mounting
- Input devices (`/dev/input/*`) - Controllers, input remapping
- GPIO/embedded (`/dev/gpiochip*`, `/dev/spidev*`, `/dev/i2c-*`) - Raspberry Pi, sensors
- DRM/GPU (`/dev/dri/*`) - Graphics utilities, display config

**Permissions**: `MODE="0664"` (owner: rw, group: rw, others: r)

**Companion file**: Works with `90-remote-desktop-permissions.rules` for complete remote desktop functionality.

### Fastfetch Branding

**`fastfetch.json`** - Custom fastfetch logo configuration
**`fastfetch.jsonc`** - Default fastfetch layout, labels, and colors

Sets a custom logo directory and enables random logo selection:

- Config: `system_files/bluefin/etc/greatlem0n-os/fastfetch.json`
- Layout: `system_files/bluefin/usr/share/greatlem0n-os/fastfetch.jsonc`
- Wrapper: `system_files/bluefin/usr/bin/greatlem0n-fastfetch`
- Bling helper: `system_files/bluefin/usr/bin/greatlem0n-bling-fastfetch` (enabled via `FASTFETCH_USE_BLING=1`)
- Shell aliases: `system_files/bluefin/etc/profile.d/ublue-fastfetch.sh`
- Fish aliases: `system_files/bluefin/usr/share/fish/vendor_conf.d/ublue-fastfetch.fish`
- Logo assets: `system_files/bluefin/usr/share/greatlem0n-os/lemon-logos/symbols_custom/`
- Example logo: `TwoThumbsUpLemon.ansi`

### SSH Configuration

**`50-security.conf`** - SSH Security Hardening

Hardens SSH configuration for key-based authentication only.

- Config: `system_files/shared/etc/ssh/sshd_config.d/50-security.conf`
- Port: 22 (standard)
- Security: Disables root login and password authentication
- Protection: fail2ban automatically bans attackers (when enabled)

### fail2ban Configuration

**`jail.local`** - Intrusion Prevention

Bans IPs after repeated failed SSH login attempts with escalating ban times.

- Config: `system_files/shared/etc/fail2ban/jail.local`
- Initial ban: 1 hour after 3 failures in 10 minutes
- Escalation: 1h → 1 day → 1 week → 1 month (repeat offenders)
- Backend: firewalld rich rules

**`fail2ban-var-lib.conf`** - Boot-time Directory Creation

Creates `/var/lib/fail2ban` with correct SELinux context on boot. Required for bootc/ostree systems where `/var` isn't part of the image.

- Config: `system_files/shared/usr/lib/tmpfiles.d/fail2ban-var-lib.conf`

### libvirt Folders

**`libvirt-var-lib.conf`** - Boot-time Directory Creation

Creates libvirt's folders under `/var/lib/libvirt`, `/var/log/libvirt` and `/var/cache/libvirt` (plus `/var/lib/swtpm-localca` for the VMs' emulated TPM) on every boot if missing. On bootc, `/var` from the image only reaches a machine at first install, so a machine installed before libvirt was added never gets them. libvirt then creates `/var/lib/libvirt` itself with the wrong SELinux label, and the default network fails to start. New folders get the right label from policy, so there's no `Z` relabel line (it would crawl VM disks on every boot). The lines are the ones `bootc container lint` suggests.

- Config: `system_files/shared/usr/lib/tmpfiles.d/libvirt-var-lib.conf`
- One-time fix for folders already created with the wrong label: `sudo restorecon -Rv /var/lib/libvirt /var/log/libvirt /var/cache/libvirt`

**Enable fail2ban**:
```bash
sudo systemctl enable --now fail2ban
```

**Monitoring**:
```bash
# Check banned IPs
sudo fail2ban-client status sshd

# Unban an IP
sudo fail2ban-client set sshd unbanip <IP>

# View fail2ban log
sudo journalctl -u fail2ban
```

### Default Editor Configuration

**`default-editor.sh`** - Sets vim as the default editor for CLI tools (bash/sh/zsh)
**`default-editor.fish`** - Sets vim as the default editor for CLI tools (fish)

Sets `EDITOR`, `VISUAL`, and `SUDO_EDITOR` environment variables so vim is used by:
- git (commit messages, interactive rebase)
- crontab
- visudo and `sudo -e`
- Any tool that respects `$EDITOR`

- Bash/Zsh config: `system_files/shared/etc/profile.d/default-editor.sh`
- Fish config: `system_files/shared/usr/share/fish/vendor_conf.d/default-editor.fish`

### System Scripts

**`toggle-passwordless-sudo`** - Toggle passwordless sudo for the current user

Creates or removes a sudoers drop-in file (`/etc/sudoers.d/99-passwordless`) that grants NOPASSWD access to the invoking user. Useful for development/home systems where frequent sudo is needed.

- Script: `system_files/shared/usr/bin/toggle-passwordless-sudo`
- Recipe: `zest toggle-sudo` (in `custom/zest/system.just`)

**Usage**:
```bash
# Via the zest command
zest toggle-sudo

# Direct
sudo toggle-passwordless-sudo
```

**Security note**: Passwordless sudo reduces security. Only enable on trusted single-user systems.

### tmpfiles.d Configurations

Drop-in configs for systemd-tmpfiles, which creates directories and files at boot time. Essential for bootc/ostree where `/var` isn't part of the immutable image.

**`fail2ban-var-lib.conf`** - Creates `/var/lib/fail2ban` with correct SELinux context (`fail2ban_var_lib_t`) so fail2ban can store its persistent database.

## Migration Note

The `custom/` directory is still used for Brewfiles, Flatpaks, and the `zest` command's recipes. Eventually, those may migrate to `system_files/` to fully align with Universal Blue patterns, but for now:

- **System configs** (polkit, udev, etc.) → `system_files/shared/`
- **App configs** (brew, flatpak, zest recipes) → `custom/`

See [CLAUDE.md](../CLAUDE.md) for the long-term modular migration vision.
