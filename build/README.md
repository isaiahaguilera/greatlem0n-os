# Build Scripts

This directory contains build scripts that run during image creation. Scripts are executed in explicit order via `build.sh`.

## How It Works

The `build.sh` script explicitly declares which scripts to run and in what order. This provides clarity, control, and supports conditional logic.

## Current Scripts

Shared (both images):

- **`build.sh`** - Runner for the `:stable` image (`Containerfile`), executes scripts in explicit order (Bluefin pattern)
- **`02-system-config.sh`** - Copy `system_files/shared/`, build the `zest` command (`/usr/bin/zest`) from `custom/zest/*.just`, enable services
- **`03-patch-containers-policy.sh`** - Container signature policy (`:stable` only; zest ships its own `policy.json`)
- **`04-packages.sh`** - Package installation and removal
- **`11-vscode.sh`** - Install Visual Studio Code from the official Microsoft repository
- **`12-cloudflared.sh`** - Install cloudflared from Cloudflare's repository
- **`13-claude-desktop.sh`** - Install Claude Desktop
- **`copr-helpers.sh`** - Helper functions for COPR repositories (sourced, not executed)

`:stable` only:

- **`bluefin/10-bluefin-only.sh`** - Copy `system_files/bluefin/`, the Flatpak lists to `/etc/flatpak/preinstall.d/` and the Brewfiles

`:zest` only (`Containerfile.zest`, run by `zest/build.sh`):

- **`zest/10-foundation.sh`** - negativo17 codecs, Flathub, Bazaar instead of GNOME Software
- **`zest/20-tools.sh`** - CLI tools (distrobox, just, smartmontools, fastfetch)
- **`zest/30-gnome-extensions.sh`** - Dash to Dock, Blur my Shell and Logo Menu as Fedora packages
- **`zest/40-flatpaks.sh`** - Ship the full Flatpak list for `zest install-flatpaks`
- **`zest/90-cleanup.sh`** - Remove build-only repo files
- **`zest/99-checks.sh`** - Fail the build if the image isn't what it should be

## Adding New Scripts

**Follow the explicit pattern** - add your script to `build.sh`:

1. **Create your script** with numbered prefix:
   ```bash
   # build/25-my-feature.sh
   #!/usr/bin/bash
   set -eoux pipefail

   echo "Installing my feature..."
   dnf5 install -y my-package
   ```

2. **Make it executable**:
   ```bash
   chmod +x build/25-my-feature.sh
   ```

3. **Add to `build.sh`**:
   ```bash
   # In build.sh, add:
   /ctx/build/25-my-feature.sh
   ```

## Script Numbering Convention

Scripts use numbered prefixes to indicate execution order:

- **00-09**: Reserved for orchestration (build.sh)
- **10-19**: Core build operations (packages, system files)
- **20-29**: Additional software (editors, tools)
- **30-39**: Desktop customization (themes, extensions)
- **40-49**: Hardware-specific (drivers, firmware)
- **50-59**: Cleanup and validation
- **90-99**: Reserved for future use

## Best Practices

- **Use descriptive names**: `20-nvidia-drivers.sh` is better than `20-stuff.sh`
- **One purpose per script**: Easier to debug and maintain
- **Clean up after yourself**: Remove temporary files and disable temporary repos
- **Test incrementally**: Add one script at a time and test builds
- **Comment your code**: Future you will thank present you
- **Use dnf5 exclusively**: Never use `dnf`, `yum`, or `rpm-ostree`
- **Always use `-y` flag**: For non-interactive installs
- **Disable COPRs after use**: Use `copr_install_isolated` function

## Execution in Containerfile

The Containerfile runs:

```dockerfile
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build/build.sh
```

## Notes

- Scripts run as root during build
- Build context is available at `/ctx`
- Use dnf5 for package management
- See `copr-helpers.sh` for COPR installation patterns
- Check the existing scripts for working patterns before creating new ones: `11-vscode.sh` and `12-cloudflared.sh` (third-party repos), `04-packages.sh` (COPR)
