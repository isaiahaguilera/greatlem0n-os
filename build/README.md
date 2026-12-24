# Build Scripts

The scripts that build the image. The `Containerfile` runs `build.sh` once per
phase, each in its own RUN step, so a change to config files reuses the cached
package step:

```dockerfile
RUN --mount=type=bind,source=build,target=/ctx/build ... /ctx/build/build.sh packages
RUN --mount=type=bind,from=ctx,source=/,target=/ctx ... /ctx/build/build.sh config
RUN --mount=type=bind,from=ctx,source=/,target=/ctx ... /ctx/build/build.sh check
RUN bootc container lint --fatal-warnings
```

The packages phase mounts only `build/`, so an edit under `system_files/` or
`custom/` doesn't download every package again. Any edit under `build/`
(`99-checks.sh` included) reruns it.

## The Scripts, in Run Order

`build.sh` lists every script by name. Never use a glob such as `[1-3]*.sh`:
it would also catch `11`-`14` and change the order.

**packages:**
- **`10-foundation.sh`** - negativo17 codecs, Flathub, FlatPark, Bazaar instead of GNOME Software
- **`20-tools.sh`** - Fedora packages kept from Bluefin, one array per row of the inventory's section 3
- **`22-nerd-font-symbols.sh`**, **`24-starship.sh`** - GitHub release downloads, pinned by version and sha256 (Renovate updates both)
- **`30-gnome-extensions.sh`** - Dash to Dock, Blur my Shell, Logo Menu, AppIndicator
- **`35-tailscale.sh`** - Tailscale from its repo
- **`04-packages.sh`** - Shells, tools, fail2ban, GParted, libvirt/QEMU, Ghostty (COPR)
- **`11-vscode.sh`**, **`12-cloudflared.sh`**, **`13-claude-desktop.sh`** - from the vendors' repos
- **`14-proton.sh`** - Proton Mail Bridge, Lumo and the Proton Drive CLI: downloads pinned by version (Renovate updates them). The two RPMs are checked against Proton's signatures (`keys/proton-bridge.asc`, Lumo's minisign key in the script), the Drive CLI against a pinned SHA-512
- **`90-cleanup.sh`** - Removes repo files and build leftovers, so the lint passes

**config:**
- Copies `system_files/etc` and `system_files/usr` onto `/`, after a check that
  none of them overwrites a file the image already has (deliberate overrides
  go in `intended_overrides` with a reason)
- **`02-system-config.sh`** - Builds `/usr/bin/zest` from `custom/zest/*.just`; enables sshd and podman.socket
- **`40-flatpaks.sh`** - The Flatpak lists for `zest install-flatpaks`, the FlatPark units
- **`50-hidden-entries.sh`** - Hides menu entries
- **`60-services.sh`** - Enables our services and timers
- Then `glib-compile-schemas --strict` and `dconf update`

**check:**
- **`99-checks.sh`** - Fails the build if the image isn't what it should be (runs `tests/update-check.sh` too)

**Helpers:** `copr-helpers.sh` (`copr_install_isolated`: enable, install,
disable; sourced, not run).

## Adding a Script

1. Pick the number by phase: `1x`-`3x` (or `0x`) install packages, `4x`-`8x`
   place config and enable services (unit files from `system_files/` exist by
   then), `90` cleans up, `99` checks.
2. Start it with `#!/usr/bin/bash`, `set -eoux pipefail`, and a header
   comment: what it does, what it installs where, and which file wires it up.
3. `chmod +x` it and add it to the right phase in `build.sh`, by name.
4. Use `dnf5 -y` only. A vendor repo's file must be gone by the end of the
   packages phase (`90-cleanup.sh` checks); a COPR goes through
   `copr_install_isolated`.
5. Add what it promises to `99-checks.sh`, then `just build`.

## Notes

- Scripts run as root during the build; the build context is at `/ctx`.
- Working examples: `11-vscode.sh` and `12-cloudflared.sh` (vendor repos),
  `04-packages.sh` (COPR), `24-starship.sh` (a pinned GitHub download), `14-proton.sh` (a pinned vendor
  RPM with its own signature).
