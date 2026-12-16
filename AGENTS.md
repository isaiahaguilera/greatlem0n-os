# Development Instructions for greatlem0n-os

## CRITICAL: Pre-Commit Checklist

**Execute before EVERY commit:**
1. **Conventional Commits** - ALL commits MUST follow conventional commit format (see below)
2. **Shellcheck** - `shellcheck *.sh` on all modified shell files
3. **YAML validation** - `python3 -c "import yaml; yaml.safe_load(open('file.yml'))"` on all modified YAML
4. **Justfile syntax** - `just --list` to verify
5. **Commits and pushes** - commit without asking once a change is done and verified, and report each commit in one line; always confirm before pushing (details in "Working With the Maintainer")

**Never commit files with syntax errors.**

### REQUIRED: Conventional Commit Format

**ALL commits MUST use conventional commits format**

```
<type>[optional scope]: <description>
```

## Repository Structure

```
├── Containerfile          # Main build definition (FROM image, /opt config)
├── Containerfile.zest     # Experimental :zest image on vanilla Silverblue 45 (local only for now)
├── Justfile              # Local build automation (image name, build commands)
├── build/                # Build-time scripts (numbered, run via build.sh)
│   ├── build.sh         # Main runner (explicit order)
│   ├── bluefin/         # Bluefin-only steps (stable build only; deleted when :zest is official)
│   ├── zest/            # Zest-only steps: build.sh (packages|config|check), 1x-3x package and 4x-8x config scripts, 90-cleanup.sh, 99-checks.sh, tests/ (script tests 99-checks.sh runs)
│   ├── NN-*.sh          # Build steps (numbered prefix for order)
│   ├── copr-helpers.sh  # Helper functions for COPR repositories
│   └── README.md        # Build scripts documentation
├── system_files/         # System-level configs (polkit, udev, etc.) - Universal Blue pattern
│   ├── shared/          # Mirrors root filesystem structure (copied by every image)
│   │   └── etc/         # System configuration files (udev rules, profile.d, sshd, container signing keys)
│   ├── bluefin/         # Bluefin-only files (fastfetch overrides, parked RDP polkit/udev rules); stable build only
│   ├── zest/            # Zest-only files (own policy.json, Flathub and Flatpak preinstall services, Bazaar's, Extension Manager's, Mission Center's and Brave's always-on lists, GNOME defaults override); zest build only
│   └── README.md        # System files documentation
├── custom/               # User customizations (NOT in container, installed at runtime/first boot)
│   ├── brew/            # Homebrew Brewfiles (CLI tools, dev tools)
│   │   ├── default.Brewfile      # General CLI tools
│   │   ├── development.Brewfile  # Dev environments
│   │   ├── fonts.Brewfile        # Font packages
│   │   └── README.md             # Homebrew documentation
│   ├── flatpaks/        # Flatpak preinstall (GUI apps, post-first-boot)
│   │   ├── default.preinstall    # Default GUI apps (INI format)
│   │   └── README.md             # Flatpak documentation
│   └── zest/            # Recipes for the zest command (*.just), built into /usr/bin/zest by 02; zest-only/ is appended on :zest only
├── docs/                 # Maintainer research and decision write-ups (not built into the image)
│   ├── next-base-image.md          # Options after Bluefin Classic (Dakota, Utah, Silverblue + parts)
│   ├── proton-apps-plan.md          # Parked plan: Proton Mail Bridge + Lumo in the image
│   └── silverblue-migration-plan.md # Draft plan: own image on Silverblue 45, grown in a VM
├── iso/                  # Local testing only (no CI/CD)
│   ├── disk.toml        # VM/disk image config (QCOW2/RAW)
│   ├── iso.toml         # ISO installer config (bootc switch URL)
│   └── rclone/          # Upload configs (Cloudflare R2, AWS S3, etc.)
├── .github/              # GitHub configuration and CI/CD
│   ├── workflows/       # GitHub Actions workflows
│   │   ├── build.yml               # Builds :stable on main
│   │   ├── build-zest.yml          # Builds :zest on change (rechunked by scripts/rechunk-zest.sh)
│   │   ├── clean.yml               # Deletes images >90 days old
│   │   ├── renovate.yml            # Renovate bot updates (6h interval)
│   │   ├── validate-*.yml          # Pre-merge validation checks
│   │   └── ...
│   ├── scripts/         # CI helper scripts: rechunk-zest.sh (chunkah step of build-zest.yml)
│   ├── copilot-instructions.md  # THIS FILE - Instructions for Copilot
│   ├── commit-convention.md     # Conventional commits guide
│   └── renovate.json5           # Renovate configuration
├── .pre-commit-config.yaml   # Pre-commit hooks (optional local use)
└── .gitignore                # Prevents committing secrets (cosign.key, etc.)
```

---

## Core Principles

### Build-time vs Runtime
- **Build-time** (`build/`): Baked into container. Use `dnf5 install`. Services, configs, system packages.
- **Runtime** (`custom/`): User installs after deployment. Use Brewfiles, Flatpaks. CLI tools, GUI apps, dev environments.

### Comment Every Logical Piece
Every script section, config file and override starts with a comment that says what it does, where it ends up in the image (the installed path), and where it's turned on or wired up (the other file involved, by repo path). Someone reading only that file should be able to find everything connected to it. Example: `build/zest/30-gnome-extensions.sh` names each package, its install folder and the override file that enables it. (Maintainer's rule, 2026-12-02.)

### README Maintenance
**ALWAYS update README.md "What's Different" section when modifying:**
- OS packages (build-time or runtime)
- GUI applications (Flatpaks)
- System configuration (polkit, udev, systemd services)
- Desktop environment or major system changes

**Update the "Last updated" date** after changes to help track image evolution.

### Bluefin Convention Compliance
**ALWAYS follow @ublue-os/bluefin patterns. Confirm before deviating.**
- Use `dnf5` exclusively (never `dnf`, `yum`, `rpm-ostree`)
- Always `-y` flag for non-interactive
- COPRs: enable → install → **DISABLE** (critical, prevents repo persistence)
- Use `copr_install_isolated` function pattern
- Numbered scripts with a numeric prefix (e.g., `03-...`, `11-...`) to indicate order (no fixed ranges)
- Check @bootc-dev for container best practices

### Branch Strategy
- **main** = Single branch for all development. Builds `:stable` images.
- **Conventional Commits** = REQUIRED. `feat:`, `fix:`, `chore:`, etc.
- **Testing** = Test risky changes in VM before pushing (`just build-qcow2 && just run-vm-qcow2`)
- **Rollback** = Use `bootc switch` to previous image if needed

### Validation Workflows
The repository includes automated validation on pull requests:
- **validate-shellcheck.yml** - Runs shellcheck on all `build/*.sh` scripts
- **validate-brewfiles.yml** - Checks every brew/cask entry in `custom/brew/*.Brewfile` exists, with `build/validate-brewfiles.sh` (from finpilot; reads Brewfiles as text, never runs them as Ruby). The pre-commit hook runs the same script. Third-party taps must be trusted: current Homebrew refuses formulae from an untrusted tap
- **validate-flatpaks.yml** - Checks every `[Flatpak Preinstall <id>]` in `custom/flatpaks/` and zest's `preinstall.d/` exists on Flathub, by full ref (runtimes have several branches)
- **validate-justfiles.yml** - Checks the formatting of the Justfile and `custom/zest/**/*.just`
- **validate-renovate.yml** - Validates Renovate configuration

**When adding files**: These validations run automatically on PRs. Fix any errors before merge. Each fails if it finds no files, so a moved folder can't make it pass silently (fixed 2026-12-07). `build.yml` also runs a "Sanity check" step on `:stable`: `/usr/bin/zest` parses and `/etc/flatpak/preinstall.d/default.preinstall` exists.

**Renovate rules (2026-12-07, auto-merge by default since 2026-12-09):** third-party GitHub Actions and cosign releases wait 3 days; new Fedora versions wait for approval in the dependency dashboard (no PR on their own); `:enablePreCommit` keeps the pre-commit hooks current. Zest's own digest bumps auto-merge without a zest build on purpose (CI design, decision 2).

---

## Where to Add Packages

This section provides clear guidance on where to add different types of packages.

### System Packages (dnf5 - Build-time)

**Location**: `build/04-packages.sh`

System packages are installed at build-time and baked into the container image. Use `dnf5` exclusively.

**Example**:
```bash
# In build/04-packages.sh
dnf5 install -y vim git htop neovim tmux
```

**When to use**: 
- System utilities and services
- Dependencies required for other build-time operations
- Packages that need to be available immediately on first boot
- Services that need to be enabled with `systemctl enable`

**Important**: 
- Always use `dnf5` (never `dnf`, `yum`, or `rpm-ostree`)
- Always add `-y` flag for non-interactive installs
- For COPR repositories, use `copr_install_isolated` pattern and disable after use
- For third-party repos, see `build/11-vscode.sh` and `build/12-cloudflared.sh`

**Script Naming Convention**:
- `NN-<description>.sh` - Numbered prefix for order; name describes purpose
- Prefer zero-padded numbers (e.g., `03-`, `11-`) to keep lexical order stable
- Order is defined in `build/build.sh` (explicit)

### Homebrew Packages (Brew - Runtime)

**Location**: `custom/brew/*.Brewfile`

Homebrew packages are installed by users after deployment. Best for CLI tools and development environments.

**Files**:
- `custom/brew/default.Brewfile` - General purpose CLI tools
- `custom/brew/development.Brewfile` - Development tools and environments
- `custom/brew/fonts.Brewfile` - Font packages
- Create custom `*.Brewfile` as needed

**Example**:
```ruby
# In custom/brew/default.Brewfile
brew "bat"        # cat with syntax highlighting
brew "eza"        # Modern replacement for ls
brew "ripgrep"    # Faster grep
brew "fd"         # Simple alternative to find
```

**When to use**:
- CLI tools and utilities
- Development tools (node, python, go, etc.)
- User-specific tools that don't need to be in the base image
- Tools that update frequently

**Important**:
- Brewfiles use Ruby syntax
- Users install with `brew bundle --file /usr/share/ublue-os/homebrew/<name>.Brewfile` (`:stable` only; Homebrew in zest is an inventory decision)
- Not installed in ISO/container - users install after deployment

### Flatpak Applications (GUI Apps - Runtime)

**Location**: `custom/flatpaks/*.preinstall`

Flatpak applications are GUI apps installed after first boot. Use INI format.

**Files**:
- `custom/flatpaks/default.preinstall` - Default GUI applications
- Create custom `*.preinstall` files as needed

**Example**:
```ini
# In custom/flatpaks/default.preinstall
[Flatpak Preinstall org.mozilla.firefox]
Branch=stable

[Flatpak Preinstall com.visualstudio.code]
Branch=stable

[Flatpak Preinstall org.gnome.Calculator]
Branch=stable
```

**When to use**:
- GUI applications
- Desktop apps (browsers, editors, media players)
- Apps that users expect to have immediately available
- Apps from Flathub (https://flathub.org/)

**Important**:
- Installed post-first-boot (not in ISO/container)
- Requires internet connection
- Find app IDs at https://flathub.org/
- Use INI format with `[Flatpak Preinstall APP_ID]` sections
- Always specify `Branch=stable` (or another branch)

### System Configuration Files (Build-time)

**Location**: `system_files/shared/`

System configuration files (polkit, udev, etc.) are copied directly into the OS image during build. This follows the Universal Blue pattern used in Bluefin's modular OCI architecture.

**Structure**:
```
system_files/shared/    # Mirrors root filesystem
├── etc/                 # udev rules, profile.d, sshd, container signing keys
└── usr/                 # zest-era files both images share
```

**Example - PolicyKit rule**:
```javascript
// In system_files/shared/etc/polkit-1/rules.d/90-custom.rules
polkit.addRule(function(action, subject) {
    if (action.id === "org.example.some-action" &&
        subject.isInGroup("wheel")) {
        return polkit.Result.YES;
    }
    return polkit.Result.NOT_HANDLED;
});
```

**Example - Udev rule**:
```bash
# In system_files/shared/etc/udev/rules.d/90-custom.rules
# Grant wheel group access to rfkill device
KERNEL=="rfkill", SUBSYSTEM=="misc", GROUP="wheel", MODE="0664"
```

**When to use**:
- PolicyKit authorization rules (mirror local behavior to remote sessions)
- Udev device permission rules (hardware access for wheel users)
- Other system configuration files that need specific filesystem paths

**Current files** (in `system_files/bluefin/`, stable build only, parked until the `:zest` RDP test):
- `90-remote-desktop-permissions.rules` - RDP authorization (NetworkManager, Flatpak, GNOME settings, power ops)
- `90-wheel-hardware-access.rules` - Hardware access for remote sessions (rfkill, USB, video, block devices)

**Important**:
- Files are copied with `cp -r /ctx/system_files/shared/* /` during build
- Directory structure mirrors final filesystem paths
- See `system_files/README.md` for complete documentation

---

## Quick Reference: Common User Requests

| Request | Action | Location |
|---------|--------|----------|
| Add package (build-time) | `dnf5 install -y pkg` | `build/04-packages.sh` |
| Add system config (polkit/udev) | Mirror filesystem structure | `system_files/shared/etc/` |
| Add package (runtime) | `brew "pkg"` | `custom/brew/default.Brewfile` |
| Add GUI app | `[Flatpak Preinstall org.app.id]` | `custom/flatpaks/default.preinstall` |
| Add system command | Recipe in a `zest` source file (see its rules) | `custom/zest/*.just` |
| Add third-party repo | Copy an existing repo script | `build/11-vscode.sh`, `build/12-cloudflared.sh` |
| Switch base image | Update FROM line | `Containerfile` line 24 |
| Test locally | `just build && just build-qcow2 && just run-vm-qcow2` | Terminal |
| Deploy (production) | `sudo bootc switch ghcr.io/user/repo:stable` | Terminal |
| Enable service | `systemctl enable service.name` | `build/02-system-config.sh` |
| Add COPR | enable → install → **DISABLE** | `build/04-packages.sh` |
| Validate changes | Automatic on PR | `.github/workflows/validate-*.yml` |

---

## Detailed Workflows

### 1. Base Images

**File**: `Containerfile` line 24

**Common choices**:
```dockerfile
FROM ghcr.io/ublue-os/bluefin:stable      # Dev, GNOME, `:stable` or `:gts`
FROM ghcr.io/ublue-os/bazzite:stable      # Gaming, Steam Deck
FROM ghcr.io/ublue-os/aurora:stable       # KDE Plasma
FROM quay.io/fedora/fedora-bootc:42       # Upstream Fedora
FROM quay.io/centos-bootc/centos-bootc:stream10  # Enterprise
```

**Tags**: `:stable` (recommended), `:latest` (bleeding edge), `-nvidia` variants available

**Renovate**: Base image SHA is auto-updated by Renovate bot every 6 hours (see `.github/renovate.json5`)

### 2. Build Scripts (`build/`)

**Pattern**: Numbered files run in explicit order via `build/build.sh`. Use numeric prefixes to control order; no fixed ranges.

**Example - `build/04-packages.sh`**:
```bash
#!/usr/bin/env bash
set -euo pipefail

# Install packages
dnf5 install -y vim git htop neovim
```

**Example - COPR pattern** (see `build/04-packages.sh`):
```bash
#!/usr/bin/env bash
set -euo pipefail

source /ctx/build/copr-helpers.sh

# Chrome
dnf config-manager addrepo --from-repofile=https://dl.google.com/linux/linux_signing_key.pub
dnf5 install -y google-chrome-stable

# 1Password via COPR (isolated)
copr_install_isolated username/repo package-name
```

**CRITICAL**: Use `copr_install_isolated` function. Always disable COPRs.

**Working examples**: `build/11-vscode.sh` and `build/12-cloudflared.sh` (third-party repos), `build/04-packages.sh` (COPR).

### 3. Homebrew (`custom/brew/`)

**Files**: `*.Brewfile` (Ruby syntax)

**Example - `custom/brew/default.Brewfile`**:
```ruby
# CLI tools
brew "bat"        # Better cat
brew "eza"        # Better ls
brew "ripgrep"    # Better grep
brew "fd"         # Better find

# Dev tools
tap "homebrew/cask"
brew "node"
brew "python"
```

**Users install via**: `brew bundle --file /usr/share/ublue-os/homebrew/default.Brewfile`

### 4. The `zest` Command (`custom/zest/*.just`)

**What it is**: `/usr/bin/zest`, an executable justfile. Its first line is
`#!/usr/bin/env -S just --working-directory . --justfile`, so `zest` lists the
recipes and `zest <recipe> [args]` runs one from any folder. Plain `just`, no
ujust.

**How it's built**: the recipes live as plain `.just` files in `custom/zest/`
(one file per topic). Shared `build/02-system-config.sh` writes `/usr/bin/zest`
for both images: a fixed header (shebang, rules comment, the `default` recipe
that lists everything), then each `custom/zest/*.just` in name order. It then
runs `just --summary` on the result, so a syntax error or a recipe name used
twice fails the build. The zest build also checks the recipes are there
(`build/zest/99-checks.sh`). Never edit `/usr/bin/zest` by hand.

**RULES** (the maintainer's, 2026-12-02; this is what keeps it from becoming
ujust again):
- **Only recipes the maintainer actually uses.** No examples or placeholders.
  Remove a recipe that has gone unused.
- **Only system-level recipes**: ones that depend on the image (its packages,
  services or config). Personal workflow goes in the dotfiles' global justfile
  (`just -g`). That file can `import? '/usr/bin/zest'` to show both lists in one
  place.
- Use `[group('Category')]` and a `#` comment on every public recipe (it's the
  description `zest` lists). Check each file with `just --unstable --fmt --check --justfile custom/zest/<file>.just`.
- Each file must stand on its own (it's format-checked alone), so a recipe
  can't call a recipe in another file. Put such recipes in the same file.
- Ask for sudo inside the recipe where needed; don't run `zest` itself as root.

### 5. Flatpaks (`custom/flatpaks/`)

**Files**: `*.preinstall` (INI format, installed after first boot)

**Example - `custom/flatpaks/default.preinstall`**:
```ini
[Flatpak Preinstall org.mozilla.firefox]
Branch=stable

[Flatpak Preinstall org.gnome.Calculator]
Branch=stable

[Flatpak Preinstall com.visualstudio.code]
Branch=stable
```

**Important**: Not in ISO/container. Installed post-first-boot. Requires internet. Find IDs at https://flathub.org/

**Per image**: `:stable` copies the lists to `/etc/flatpak/preinstall.d/` (`build/bluefin/10-bluefin-only.sh`), so they install at every boot. `:zest` copies them to `/usr/lib/greatlem0n-os/flatpaks/` (`build/zest/40-flatpaks.sh`) and installs only Bazaar, Extension Manager and Mission Center until the user runs `zest install-flatpaks`, which creates the marker `/etc/greatlem0n-os/flatpaks-on` and links each list into `/etc/flatpak/preinstall.d/`. Before every boot's sync, `/usr/libexec/greatlem0n-flatpak-links` (an `ExecStartPre` of `flatpak-preinstall.service`) links lists the image added and unlinks ones it dropped or renamed. Never make `/etc/flatpak/preinstall.d` itself a link: the image ships it as a folder and ostree then refuses every update (tested 2026-12-03). Apps taken out of an active list are uninstalled at the next boot.

### 6. ISO/Disk Images (`iso/`)

**For local testing only. No CI/CD.**

**Files**:
- `iso/disk.toml` - VM images (QCOW2/RAW): `just build-qcow2`
- `iso/iso.toml` - Installer ISO: `just build-iso`

**CRITICAL** - Update bootc switch URL in `iso/iso.toml`:
```toml
[customizations.installer.kickstart]
contents = """
%post
bootc switch --mutate-in-place --transport registry ghcr.io/USERNAME/REPO:stable
%end
"""
```

**Upload**: Use `iso/rclone/` configs (Cloudflare R2, AWS S3, Backblaze B2, SFTP)

### 7. Build & Release Workflow

**Branch**:
- `main` - Single branch. All commits build `:stable` images.

**Workflows**:
- `build.yml` - Builds `:stable` on every push to main
- `build-zest.yml` - Builds, signs and publishes `:zest` on pushes and PRs that change its inputs (`Containerfile.zest`, `build/`, `system_files/`, `custom/`, itself, `.github/scripts/rechunk-zest.sh`) and by hand. No schedule (since 2026-12-09): GitHub ran it hours late, racing Fedora deleting old base digests, and Renovate's daily Fedora digest update to `Containerfile.zest` builds it anyway. After the build, "Rechunk with chunkah" runs `.github/scripts/rechunk-zest.sh`, which re-splits the image into up to 128 content-based layers (one group per package) so an update downloads only what changed; if chunkah or its checks (bootc label, version label, `bootc container lint`) fail, the plain image is published instead with a warning, and the summary's "Rechunked" row says so. It runs on PRs too. Since rechunking, `:zest` and `zest.YYYYMMDD` are separate manifests with different digests, so "Verify signature" checks every tag by name, never the push step's digest (2026-12-10). Runs on `main` are never cancelled by a newer push (a cancel between push and sign could leave `:zest` unsigned); they queue. `:stable`'s `build.yml` follows the same rule (2026-12-10). Exit rule: if chunkah needs fixing by us more than about twice in its first month, turn the step off (one `if:`). Design: [docs/superpowers/specs/2026-12-09-zest-ci-chunk-4-design.md](docs/superpowers/specs/2026-12-09-zest-ci-chunk-4-design.md). A near-copy of `build.yml` (each difference has a `zest:` comment): tags `zest` and `zest.YYYYMMDD` only, never the bare date tag (`:stable`'s); the build gets 3 tries, 5 minutes apart; the run's summary page shows the download size against the previous `:zest`. PR runs build only. A red run publishes nothing, so `:zest` stays on the last good build. Not a required check.
- `renovate.yml` - Monitors base image updates (every 6 hours)
- `clean.yml` - Deletes images >90 days (weekly)
- `validate-*.yml` - Validation checks (shellcheck, Brewfile, Flatpak, etc.)

**Image Tags**:
- `:stable` - Latest stable release from main branch
- `:stable.YYYYMMDD` - Datestamped stable release
- `:YYYYMMDD` - Date only
- `:pr-123` - Pull request builds (for testing)
- `:sha-abc123` - Git commit SHA (short)

**Renovate Bot**: 
- Automatically updates base image SHAs in `Containerfile`
- Runs every 6 hours (configured in `.github/renovate.json5`)
- Creates PRs for updates - review and merge to keep images current

### 8. Image Signing (Optional, Recommended for Production)

**Default**: DISABLED (commented out in workflows) to allow first builds.

**Enable**:
```bash
# Generate keys
COSIGN_PASSWORD="" cosign generate-key-pair
# Creates: cosign.key (SECRET), cosign.pub (COMMIT)

# Add to GitHub
# Settings → Secrets and Variables → Actions → New secret
# Name: SIGNING_SECRET
# Value: <paste entire contents of cosign.key>

# Uncomment signing sections in:
# - .github/workflows/build.yml
# - .github/workflows/build-testing.yml
```

**NEVER commit `cosign.key`**. Already in `.gitignore`.

---

## Critical Rules (Enforced)

1. **ALWAYS** use Conventional Commits format for ALL commits (required for Release Please)
   - Format: `<type>[scope]: <description>`
   - Valid types: `feat:`, `fix:`, `docs:`, `chore:`, `build:`, `ci:`, `refactor:`, `test:`
   - Breaking changes: Add `!` or `BREAKING CHANGE:` in footer
   - See `.github/commit-convention.md` for examples
2. **NEVER** commit `cosign.key` to repository
3. **ALWAYS** disable COPRs after use (`copr_install_isolated` function)
4. **ALWAYS** use `dnf5` exclusively (never `dnf`, `yum`, `rpm-ostree`)
5. **ALWAYS** use `-y` flag for non-interactive installs
6. **NEVER** add example or unused recipes to the `zest` command - only system recipes the maintainer uses
7. **ALWAYS** update README.md "What's Different" section when modifying packages/configs
8. **ALWAYS** confirm with user before deviating from @ublue-os/bluefin patterns
9. **ALWAYS** run shellcheck/YAML validation before committing
10. **ALWAYS** update bootc switch URL in `iso/iso.toml` to match repo
11. **ALWAYS** use numbered prefixes for build scripts and keep execution order explicit in `build/build.sh`
12. **ALWAYS** check the existing build scripts before creating new patterns
13. **ALWAYS** validate that new Flatpak IDs exist on Flathub before adding
14. **NEVER** modify validation workflows without understanding impact on PR checks
---

## Troubleshooting

| Symptom | Cause | Solution |
|---------|-------|----------|
| Build fails: "permission denied" | Signing misconfigured | Verify signing commented out OR `SIGNING_SECRET` set |
| Build fails: "package not found" | Typo or unavailable | Check spelling, verify on RPMfusion, add COPR if needed |
| Build fails: "base image not found" | Invalid FROM line | Check syntax in `Containerfile` line 24 |
| Build fails: "shellcheck error" | Script syntax error | Run `shellcheck build/*.sh` locally, fix errors |
| PR validation fails: Brewfile | Invalid Brewfile syntax | Check Ruby syntax, ensure packages exist |
| PR validation fails: Flatpak | Invalid app ID | Verify app ID exists on https://flathub.org/ |
| PR validation fails: justfile | Invalid just syntax | Run `just --list` locally to test |
| Changes not in production | Wrong workflow | Push to main (via PR) to trigger stable builds |
| ISO missing customizations | Wrong bootc URL | Update `iso/iso.toml` bootc switch URL to match repo |
| COPR packages missing after boot | COPR not disabled | COPRs persist if not disabled - use `copr_install_isolated` |
| `zest` recipe missing or `zest` fails to parse | Syntax error or file not executable | Check `just --unstable --fmt --check --justfile custom/zest/<file>.just`; the build log's "Build the zest Command" group shows the parse error |
| Flatpaks not installed | Expected behavior | Flatpaks install post-first-boot, not in ISO/container. On `:zest` only Bazaar, Extension Manager, Mission Center and Brave install until you run `zest install-flatpaks` |
| Local build fails | Wrong environment | Must run on bootc-based system or have podman installed |
| Renovate not creating PRs | Configuration issue | Check `.github/renovate.json5` syntax |
| Third-party repo not working | Repo file persists | Remove repo file at end of script (see examples) |

---

## Common Patterns & Examples

### Pattern 1: Adding Third-Party RPM Repositories

**Use case**: Installing Google Chrome, 1Password, VS Code, etc.

**Example**: See `build/11-vscode.sh` and `build/12-cloudflared.sh`

**Steps**:
1. Add GPG key (if required)
2. Create repo file in `/etc/yum.repos.d/`
3. Install packages with `dnf5 install -y`
4. **CRITICAL**: Remove repo file at end

```bash
# Add repo
cat > /etc/yum.repos.d/google-chrome.repo << 'EOF'
[google-chrome]
name=google-chrome
baseurl=https://dl.google.com/linux/chrome/rpm/stable/x86_64
enabled=1
gpgcheck=1
gpgkey=https://dl.google.com/linux/linux_signing_key.pub
EOF

# Install
dnf5 install -y google-chrome-stable

# Clean up (required!)
rm -f /etc/yum.repos.d/google-chrome.repo
```

### Pattern 2: Using COPR Repositories

**Use case**: Installing packages from Fedora COPR (community repos)

**Example**: See `build/copr-helpers.sh` and `build/04-packages.sh`

**Always use `copr_install_isolated` function**:
```bash
source /ctx/build/copr-helpers.sh

# Install from COPR (isolated - auto-disables after install)
copr_install_isolated "ublue-os/staging" package-name

# Install multiple packages
copr_install_isolated "ryanabx/cosmic-epoch" \
    cosmic-session \
    cosmic-greeter \
    cosmic-comp
```

### Pattern 3: Enabling System Services

**Location**: `build/02-system-config.sh`

```bash
# Enable service
systemctl enable podman.socket

# Mask unwanted service
systemctl mask unwanted-service

# Set default target
systemctl set-default graphical.target
```

### Pattern 4: Adding a `zest` Recipe

**Location**: a file in `custom/zest/` (follow the rules in "The `zest` Command" above)

```just
# Describe what it does (this line is what `zest` lists)
[group('System')]
my-recipe arg:
    #!/usr/bin/bash
    set -euo pipefail
    sudo some-command "{{ arg }}"
```

Add the recipe name to the zest checks in `build/zest/99-checks.sh`.

### Pattern 5: Local Testing Workflow

**Complete local testing cycle**:
```bash
# 1. Build container image
just build

# 2. Build QCOW2 disk image
just build-qcow2

# 3. Run in VM
just run-vm-qcow2

# Or combine all steps
just build && just build-qcow2 && just run-vm-qcow2
```

**Alternative**: Build ISO for installation testing
```bash
just build
just build-iso
just run-vm-iso
```

### Pattern 6: Pre-commit Validation (Optional)

**Setup pre-commit hooks locally**:
```bash
# Install pre-commit
pip install pre-commit

# Install hooks
pre-commit install

# Run manually
pre-commit run --all-files
```

**Note**: Pre-commit config exists (`.pre-commit-config.yaml`) but is optional. CI validation runs automatically on PRs.

---

## Advanced Topics

### /opt Immutability
Some packages (Chrome, Docker Desktop) write to `/opt`. On Fedora, it's symlinked to `/var/opt` (mutable). To make immutable:

Uncomment `Containerfile` line 20:
```dockerfile
RUN rm /opt && mkdir /opt
```

### Multi-Architecture
- Local `just` commands support your platform
- Most UBlue images support amd64/arm64
- Add `-arm64` suffix if needed: `bluefin-arm64:stable`
- Cross-platform builds require additional setup

### Custom Build Functions
See `build/copr-helpers.sh` for reusable patterns:
- `copr_install_isolated` - Enable COPR, install packages, disable COPR
- Follow @ublue-os/bluefin conventions exactly

### Rechunker (Optional)
Rechunker optimizes container layer distribution for better resumability.

**Default**: Disabled (faster initial builds)

**To enable**:
1. Edit `.github/workflows/build.yml`
2. Uncomment "Run Rechunker" step (~line 124)
3. Uncomment "Load in podman and tag" step (~line 151)
4. Comment out "Tag for registry" step (~line 159)

**Recommendation**: Enable for production after initial testing succeeds.

**Documentation**: https://github.com/hhd-dev/rechunk

---

## Understanding the Build Process

### Container Build Flow

1. **Base Image** - Pulls base image specified in `Containerfile` FROM line
2. **Context Stage** - Mounts `build/` and `custom/` directories
3. **Build Scripts** - Runs scripts listed in `build/build.sh` (explicit order)
4. **Container Lint** - Validates final image with `bootc container lint`
5. **Push to Registry** - Uploads to GitHub Container Registry (ghcr.io)

### What Gets Included in the Image

**Build-time (baked into image)**:
- System packages from `dnf5 install`
- Enabled systemd services
- Custom files copied from `/ctx/custom/` to standard locations:
  - Brewfiles → `/usr/share/ublue-os/homebrew/`
  - Flatpak preinstall → `/etc/flatpak/preinstall.d/`

**Runtime (installed after deployment)**:
- Homebrew packages (user runs `brew bundle`)
- Flatpak applications (installed on first boot, requires internet)

### Local vs CI Builds

**Local builds** (with `just build`):
- Uses your local podman
- Faster for testing
- No signing, no rechunking
- No automatic push to registry

**CI builds** (GitHub Actions):
- Uses GitHub runners
- Automatic on push/PR
- Includes validation steps
- Can include signing and rechunking
- Automatic push to ghcr.io

### Image Layers and Caching

**Efficient layering**:
- Each `RUN` command creates a new layer
- Layers are cached between builds
- Changes near end of Containerfile = faster rebuilds
- Use `--mount=type=cache` for package managers

**Best practices**:
- Group related `dnf5 install` commands together
- Don't install and remove in same layer
- Clean up in same RUN command as install

---

## Image Tags Reference

**Main branch** (production releases):
- `stable` - Latest stable release (recommended)
- `stable.20250129` - Datestamped stable release
- `20250129` - Date only
- `v1.0.0` - Version from Release Please

**PR builds**:
- `pr-123` - Pull request number
- `sha-abc123` - Git commit SHA (short)

---

## File Modification Priority

When user requests customization, check in this order:

1. **`build/*.sh`** (50%) - Build-time packages, services, system configs
2. **`custom/brew/`** (20%) - Runtime CLI tools, dev environments
3. **`custom/zest/`** (15%) - System commands for `zest` (only ones the maintainer uses)
4. **`custom/flatpaks/`** (5%) - GUI applications
5. **`Containerfile`** (5%) - Base image, /opt config, advanced builds
6. **`Justfile`** (2%) - Image name, build parameters
7. **`iso/*.toml`** (2%) - ISO/disk customization for testing
8. **`.github/workflows/`** (1%) - Metadata, triggers, workflow config

### Files to AVOID Modifying

**Do NOT modify unless specifically requested or necessary**:
- `.github/renovate.json5` - Renovate configuration (auto-updates)
- `.github/workflows/validate-*.yml` - Validation workflows
- `.gitignore` - Prevents committing secrets
- `build/copr-helpers.sh` - Helper functions (stable patterns)
- `LICENSE` - Repository license
- `cosign.pub` - Public signing key (regenerate if changing keys)

**Modify with extreme caution**:
- `.github/workflows/build.yml` - Core build workflow
- `.github/workflows/clean.yml` - Image cleanup
- `Justfile` - Local build automation (users rely on these commands)

---

## Debugging Tips

### Local Debugging

**Build failures**:
```bash
# Build with verbose output
podman build --log-level=debug .

# Check build script syntax
shellcheck build/*.sh

# Test specific script in container
podman run --rm -it ghcr.io/ublue-os/bluefin:stable bash
# Then run your script commands manually
```

**Brewfile issues**:
```bash
# Validate Brewfile syntax
brew bundle check --file custom/brew/default.Brewfile

# List what would be installed
brew bundle list --file custom/brew/default.Brewfile
```

**Just file issues**:
```bash
# Check syntax
just --list

# Check specific file
just --unstable --fmt --check --justfile custom/zest/system.just

# Run specific command with debug
just --verbose <recipe>
```

### CI Debugging

**Check workflow logs**:
1. Go to Actions tab in GitHub
2. Click on failed workflow run
3. Expand failed step
4. Look for error messages

**Common CI failures**:
- Shellcheck errors: Fix script syntax
- Brewfile validation: Check package names exist
- Flatpak validation: Verify app IDs on Flathub
- Image pull failures: Check base image SHA/tag

**Test PR before merge**:
```bash
# PR builds are tagged as :pr-NUMBER
podman pull ghcr.io/YOUR_USERNAME/YOUR_REPO:pr-123
podman run --rm -it ghcr.io/YOUR_USERNAME/YOUR_REPO:pr-123 bash
```

### Runtime Debugging

**After deployment**:
```bash
# Check system info
bootc status

# Check running services
systemctl list-units --failed

# Check logs
journalctl -b -p err

# List the zest commands
zest

# Check Brewfiles location
ls -la /usr/share/ublue-os/homebrew/

# Check Flatpak preinstall
ls -la /etc/flatpak/preinstall.d/
```

**Flatpak debugging**:
```bash
# Check Flatpak remotes
flatpak remotes

# Check installed Flatpaks
flatpak list

# Install Flatpak manually
flatpak install -y flathub org.mozilla.firefox
```

**Homebrew debugging**:
```bash
# Check Homebrew status
brew doctor

# Check Brewfile
cat /usr/share/ublue-os/homebrew/default.Brewfile

# Install manually
brew install package-name
```

---

## The :zest Image

`:zest` is our own image on vanilla Fedora Silverblue 45 (`Containerfile.zest`), built next to the Bluefin-based `:stable` until it replaces it. Milestone 3 builds the Bluefin replacements into it: design in `docs/superpowers/specs/2026-12-04-zest-fill-in-design.md`, decisions per item in `docs/bluefin-inventory.md`. This section says how things work now; history and decisions go in those docs.

- **Build steps:** `Containerfile.zest` runs `build/zest/build.sh` three times, one RUN step each: `packages` (zest scripts `1x`–`3x`, then shared `04 11 12 13`, then `90-cleanup.sh`; mounts only `build/`), `config` (copy `system_files/zest/`, shared `02`, zest scripts `4x`–`8x`, compile GNOME schemas) and `check` (`99-checks.sh`). Then `bootc container lint --fatal-warnings`, so lint warnings fail the build. Number new zest scripts by phase: `1x`–`3x` install packages, `4x`–`8x` place config and enable services (their unit files exist by then). Locally, a change that leaves `build/` alone (only `system_files/` or `custom/`) reuses the cached package step: a few hundred kB instead of gigabytes. Any edit under `build/`, `99-checks.sh` included, reruns the package step. CI has no layer cache, but it rechunks the published image (see `build-zest.yml` in the workflow list), so updates download only the layers whose content changed.
- **Updates:** `greatlem0n-update-system.timer` stages the next image with `bootc upgrade` (never a reboot), `greatlem0n-update-flatpak.timer` updates system Flatpaks and `greatlem0n-update-brew.timer` updates Homebrew, all at 4 am and skipped on battery (`system_files/zest/usr/lib/systemd/system/`, enabled in `build/zest/60-services.sh`). `zest update` runs all three now, `zest toggle-updates` turns every `greatlem0n-update-*.timer` off or on and, when off, leaves `/etc/greatlem0n-os/updates-off`, which every `greatlem0n-update-*.service` checks (so a timer a later image adds stays quiet). A new update service needs that `ConditionPathExists=!` line and a `TimeoutStartSec` (2h today: a oneshot has no start timeout, and a stuck update would block every later run until a reboot); `99-checks.sh` fails without either. Fedora's `bootc-fetch-apply-updates.timer` (it reboots) stays off. **Staleness warning (2026-12-09):** `/usr/libexec/greatlem0n-update-check` reads `rpm-ostree status --json` (no root needed) and prints one line when the newest booted or staged image is more than 7 days old (a softer line if updates are off), or when an update is staged and the running image is more than 14 days old (reboot nudge); otherwise nothing, and never an error. It also says nothing while `greatlem0n-update-system.service` runs or waits to start (a PC switched on after a week off catches up at boot). `/etc/xdg/autostart/greatlem0n-update-check.desktop` sends it as one GNOME notification per login; `/etc/profile.d/greatlem0n-update-check.sh` prints it in interactive shells on a terminal (not `bash -c`/`bash -ic`, not for root; cached for 60 minutes in `$XDG_RUNTIME_DIR`; its name sorts before `zz-greatlem0n-fish.sh`, so it prints in bash just before the hand-off to fish). Tests: `build/zest/tests/update-check.sh`, run in every build by `99-checks.sh`. Show it live with a faked clock: `GREATLEM0N_NOW=$(( $(date +%s) + 8*86400 )) /usr/libexec/greatlem0n-update-check`.
- **Packages:** kept Fedora packages are listed in `build/zest/20-tools.sh`, one array per row of the inventory's section 3. Downloads from GitHub releases (`22-nerd-font-symbols.sh`, `24-starship.sh`) pin a version and a sha256 under a `# renovate: datasource=github-release-attachments depName=owner/repo` line, then `NAME_VERSION=` and a line ending `_SHA256=`; the regex manager in `.github/renovate.json5` updates both together. The pin must be a value Renovate can compute for the next release: the download's own sha256 works when the release has no checksum file or one that lists filenames (Nerd Fonts); when the release's checksum file holds only a hash (starship's `.sha256` files), pin that file's sha256 and check the download against the hash inside it, as `24-starship.sh` does.
- **Homebrew** comes from a `brew` stage in `Containerfile.zest` (`ghcr.io/ublue-os/brew`, pinned by digest): only the tarball, `brew-setup.service` (unpacks it at first boot, owner UID 1000), the `profile.d` files and the limits file are copied. ublue's own update timers and its preset are left out on purpose. Fish gets Homebrew from `greatlem0n-brew.fish`, with system programs ahead of Homebrew's. System services must start brew through `/usr/bin/bash -c`: SELinux doesn't let systemd execute files under `/home`.
- **Remote access rules** live in `/usr`, so an update replaces them cleanly and `/etc` stays free for fixes made on the machine: polkit in `system_files/zest/usr/share/polkit-1/rules.d/40-greatlem0n-*.rules`, udev in `system_files/zest/usr/lib/udev/rules.d/90-greatlem0n-rfkill.rules`. The remote desktop rules apply only to remote sessions (`subject.active && !subject.local`) and match each action ID exactly; at the machine, Fedora's answers stay. polkit counts only a session with a seat as local, so an SSH session gets the same answers as RDP: test a rule with `pkcheck --action-id <id> --process $$` over SSH and read `polkit\56result=` (exit 0 is yes, `auth_admin_keep` asks once, `auth_admin` asks every time, exit 1 is refused). Don't trust the `retains_authorization_after_challenge` line: an action whose policy implies this one (`org.freedesktop.policykit.imply`) can add it. For the same reason, an action that implies reboot or power off must be in the always-ask rule; `99-checks.sh` fails if logind adds one. Suspend and hibernate always ask too (maintainer, 2026-12-10): a sleeping headless PC can only be woken at the machine; the same implies-check covers them. Remote Login credentials: GNOME Remote Desktop can't use the TPM (its user isn't in `tss`), so it keeps them in a file it reads only at start; after setting them, run `sudo systemctl restart gnome-remote-desktop` or reboot. Kept on purpose (maintainer, 2026-12-05): with the TPM, a BIOS update would lock RDP until the credentials are set again (inventory, build order step 18).
- **Desktop config:** animations through `/usr/lib/environment.d/60-greatlem0n-animations.conf`, default apps in `/etc/xdg/mimeapps.list`, hidden menu entries in `build/zest/50-hidden-entries.sh`. The first-login wizard skips the software page through Fedora's own `/usr/share/gnome-initial-setup/vendor.conf`, which `99-checks.sh` watches.
- **GNOME defaults** (inventory section 9) are in `zz0-greatlem0n-os.gschema.override`, except the three command shortcuts (relocatable schemas), which are in `/etc/dconf/db/distro.d/50-greatlem0n-shortcuts`; `build.sh` compiles both (`glib-compile-schemas --strict`, so a mistyped key fails the build, then `dconf update`). Defaults only, nothing locked: a user's change wins. `greatlem0n-dconf-update.service` rebuilds the dconf databases at every boot, because an update keeps a compiled database that was changed on the machine (the PC's Bluefin one, or one rebuilt by authselect). A `[schema:GNOME]` section beats a plain one in a GNOME session, so keys Fedora sets in one (mutter's `dynamic-workspaces`) need one too; `99-checks.sh` reads every value with `XDG_CURRENT_DESKTOP=GNOME`. fastfetch: `/etc/xdg/fastfetch/config.jsonc`, Fedora's logo plus the maintainer's styling (colours, separators, icons, module list; 2026-12-05), generated with Python's `json` from the old `system_files/bluefin/usr/share/greatlem0n-os/fastfetch.jsonc` so the Nerd Font glyphs survive; never replace it with `fastfetch --gen-config`. The login screen never suspends on mains power: `/etc/dconf/db/gdm.d/50-greatlem0n-power`, compiled by the same `dconf update` (battery keeps Fedora's default, 2026-12-06); since 2026-12-07 a logged-in session does too (`sleep-inactive-ac-type` in the override). The login screen keeps Fedora's logo: the lemon there showed at full size and covered the password prompt (tried and reverted 2026-12-07); `99-checks.sh` fails if anything sets it. Also from the maintainer's machine (2026-12-07): green accent, 12-hour clock, Files in list view with "Delete Permanently", hidden files in GTK 4 file pickers, Shift+Super+S for screenshots (Print kept). Ghostty's starting settings for new users are in `/etc/skel/.config/ghostty/config` (Ghostty has no system-wide config); `99-checks.sh` runs `ghostty +validate-config` on it. Ghostty is the default terminal through `/etc/xdg/xdg-terminals.list` (xdg-terminal-exec; Ptyxis stays as the fallback). The default wallpaper and lock screen are the lemon logo in `/usr/share/backgrounds/greatlem0n-os/`, so Fedora's background-logo extension is off by default (it stamps its logo on the default wallpaper). Shell (2026-12-06): starship's stock prompt is on in interactive bash and fish (`/etc/profile.d/greatlem0n-starship.sh`, `/usr/share/fish/vendor_conf.d/greatlem0n-starship.fish`); a user's own `starship init` runs after and wins. fish's "Welcome to fish" greeting is off (`/usr/share/fish/vendor_conf.d/greatlem0n-greeting.fish`, an empty global `fish_greeting` only when the user set none; 2026-12-07). Login shells stay bash; `/etc/profile.d/zz-greatlem0n-fish.sh` swaps an interactive bash on a real terminal for fish, except for root, a bash started from fish, `bash -c`, `AUTO_FISH=0` and users who ran `zest toggle-fish` (a marker file, `~/.config/greatlem0n-os/no-auto-fish`). `99-checks.sh` tests each case on a fake terminal (Python's `pty`).
- **Zest-only recipes** go in `custom/zest/zest-only/*.just`; `build/zest/45-zest-recipes.sh` appends them to `/usr/bin/zest`. The shared build reads only `custom/zest/*.just`, so `:stable` never gets them.
- **Our own units and helpers are named `greatlem0n-*`.**
- **Test a build:** `just build-zest` (fails if `build/zest/99-checks.sh` fails), then `just zest-vm-update`, which copies the image into the VM `greatlem0n-zest` over SSH, updates it with bootc, reboots it and shows `bootc status`. A round takes about 2 minutes for a config-only change, about 4 when anything under `build/` changes (that reruns the package step). Undo one in the VM with `sudo bootc rollback` and a reboot. The VM key has a passphrase: load it with `ssh-add ~/.ssh/greatlem0n-zest_ed25519` first, or SSH fails with "Permission denied".

## Project Vision & Modular Migration

### Current State

This repository currently uses a **monolithic base image**:
```dockerfile
FROM ghcr.io/ublue-os/bluefin:stable
```

Since Sept 2026 that image is called **Bluefin Classic**. It is maintained by new volunteer maintainers and still ships on time (moved to Fedora 45 on 2026-12-01). It is no longer Bluefin's main effort. Nothing is urgent: stay on it until a deliberate move.

### Where Bluefin Is Going (researched 2026-11-25)

**Direction chosen (2026-12-01): build our own image on Silverblue 45.** Milestones 1 (skeleton, 2026-12-02) and 2 (the Bluefin inventory, 2026-12-04) are done. Milestone 3 (building the inventory's Keep and Replace items in the VM) is done (2026-12-07; fresh install passed 2026-12-06); the CI phase is done too (2026-12-10, design: [docs/superpowers/specs/2026-12-07-zest-ci-design.md](docs/superpowers/specs/2026-12-07-zest-ci-design.md)); **the PC switched to `:zest` on 2026-12-14** (Bluefin deployment pinned as the rollback; unpin it with `sudo ostree admin pin --unpin <index>` once confident); next is "make it official". RDP logins need `system_files/zest/usr/share/polkit-1/rules.d/40-greatlem0n-grd-remote-login.rules` since GDM 51.2 (2026-12-08, CVE-2026-132858); `build/zest/99-checks.sh` fails once Fedora grants that action itself, and then the rule goes. The PC's `minecraft-server` quadlet (dotfiles) has no `[Install]` on purpose: the maintainer starts it only when family wants to play, so it being down after a reboot is expected (2026-12-15). "Make it official" started early (maintainer, 2026-12-16, replacing the 2026-12-15 wait until about 2026-12-22): design in [docs/superpowers/specs/2026-12-16-make-zest-official-design.md](docs/superpowers/specs/2026-12-16-make-zest-official-design.md): one repo cleanup round (Bluefin files and `custom/brew` deleted, `build/zest`, `system_files/zest` and `system_files/shared` folded together, CI publishes `:stable` and `:zest`), then, separately, the VM and the PC switch to `:stable`. The plan ([docs/superpowers/plans/2026-12-16-make-zest-official.md](docs/superpowers/plans/2026-12-16-make-zest-official.md)) was adjusted after Codex's review ([docs/2026-12-16-make-zest-official-review.md](docs/2026-12-16-make-zest-official-review.md)): CI signs one digest and promotes that exact manifest to every tag; VM package slimming is its own push; the PC reboots only onto the digest the VM passed. Queued for it (2026-12-15): delete `custom/brew/` and its checks (Bluefin-only install lists; Homebrew itself stays), see the plan's "Making it official". Other switch follow-ups (unpin Bluefin when confident; `bootloader-update.service` fails for lack of the firmware's "Microsoft UEFI CA 2023" certificate, as on Bluefin: don't force it, the firmware certificate update is a separate task) are in the same section. **AI research (2026-12-15, nothing decided):** how Bluefin/Dakota builds AI in (opt-in AI tools bundle, local-only llmman "Agent Mode", Goose with the read-only `linux-mcp-server`, agent notes shipped in `/usr/share/ublue-os/agent/`, and AI agents opening PRs for human review) and which ideas might fit us is in [docs/ai-integration-research.md](docs/ai-integration-research.md). Parked as ideas until the "make it official" cleanup is done (maintainer, 2026-12-15). `:zest` builds locally with `just build-zest` and runs as the libvirt VM `greatlem0n-zest` at `192.168.122.45`. The later milestones (CI, moving the host over, making it official) wait for the maintainer's go-ahead. How the image works is in "The :zest Image" above; history and decisions are in the plan and the inventory. **Decided for zest (2026-12-02):** Flatpaks are opt-in (changed 2026-12-02, so a bare-bones install is possible): `flatpak-preinstall.service` (copied from Bluefin) runs at every boot but installs only Bazaar, Extension Manager, Mission Center and Brave (`bazaar.preinstall`, `extension-manager.preinstall`, `mission-center.preinstall` (added 2026-12-07) and `brave.preinstall` (added 2026-12-08), in `system_files/zest/usr/share/flatpak/preinstall.d/`) until `zest install-flatpaks` creates the marker `/etc/greatlem0n-os/flatpaks-on` and links each list in `/usr/lib/greatlem0n-os/flatpaks/` (from `build/zest/40-flatpaks.sh`) into `/etc/flatpak/preinstall.d/`; before each boot's sync `/usr/libexec/greatlem0n-flatpak-links` keeps those links in step with the image's lists (maintainer chose this automatic design over a manual one, 2026-12-03; a link for the whole folder was tried and blocks ostree updates), after which every boot syncs it with the image (removing an app from the list removes it from machines too); Bazaar replaces GNOME Software, which `build/zest/10-foundation.sh` removes; `system_files/zest/usr/lib/tmpfiles.d/flatpak-exports.conf` creates Flatpak's D-Bus service folder at boot, because a session bus started before that folder exists never sees it and apps then don't open from the menu until the next login; system commands live in `custom/zest/*.just`, built into `/usr/bin/zest`; GNOME extensions are Fedora packages installed by `build/zest/30-gnome-extensions.sh` (Dash to Dock, Blur my Shell, Logo Menu, and AppIndicator since milestone 3; not built from source like Bluefin) and turned on by default in `system_files/zest/usr/share/glib-2.0/schemas/zz0-greatlem0n-os.gschema.override`, which keeps Fedora's `background-logo` on; AppIndicator was left out of milestone 1 (Keep since 2026-12-04, inventory section 9), and Alphabetical App Grid stays a per-user install; they're installed without recommended packages, so GNOME's Extensions app stays out (Extension Manager replaces it). **Parked (2026-12-02):** Flatseal overrides stay out of the image; a dotfiles script using `flatpak override --user` (Obsidian/Podman Desktop Wayland, Pinta and Nautilus Previewer paths) was proposed but not started. Obsidian opens fine on zest without its override, so that one may be outdated. **Parked (2026-12-03): SSH post-quantum hardening.** Not urgent: OpenSSH 10.6 already prefers ML-KEM key exchange. When picked up: an `sshd_config.d/05-` drop-in in `system_files/shared`, tested first with a temporary second sshd against the Windows PC, ShellFish and Apple Shortcuts (headless host); no client-side file; ML-DSA host key deferred (Fedora's keygen and crypto policy don't support it yet). Details in the plan's "Parked: SSH post-quantum hardening" section. **CI milestone, chunk 1 done 2026-12-07:** the validation workflows check the files that exist, the Brewfile check no longer runs Brewfiles, the Renovate rules above, and `:stable`'s sanity check (pushed 2026-12-08, CI green; `bbrew` dropped from `default.Brewfile`; #220, Fedora 46, closed: `46` is still Rawhide, stay on 45 until Fedora 46 is released, then bring it back from the dashboard, #7). **Chunk 2 done 2026-12-08:** `build-zest.yml` (see the workflow list) ([plan](docs/superpowers/plans/2026-12-08-ci-chunk-2.md)). **Chunk 3 done 2026-12-09:** the VM updates from the signed GitHub `:zest`; one day's update measured 3.1 GB (29 of 66 layers: Fedora's daily changes plus our whole 1.6 GB layer, which is new on every build), against about 1.1 GB for `:stable`; Renovate auto-merges by default; Fedora deletes old Silverblue digests within a day; GitHub runs schedules hours late (sizes and findings in the plan's CI section). **Chunk 4 done 2026-12-10:** `:zest` is rechunked with chunkah into 128 layers, `build-zest.yml` has no schedule, and the PC warns when its image is over 7 days old (see the workflow list and "Updates"); Fedora's next daily update downloaded 11 of 128 layers, 829 MB, about a quarter of chunk 3's 3.1 GB (that reading also held a round of review fixes, so Fedora's change alone is at most that). Exit rule: turn chunkah off if it needs fixing by us more than about twice by 2027-01-10. **Extras dropped (2026-12-10, maintainer's call):** `strace`, `iotop-c` and `python3-devel` are out of `build/zest/20-tools.sh` (never on the PC; `strace` pulled in `yama-ptrace-enable`, which sets `kernel.yama.ptrace_scope` to 0), and `99-checks.sh` fails the build if `yama-ptrace-enable` is installed. **FlatPark in Bazaar by default (decided and built 2026-12-10):** Bluefin's setup at Bluefin's paths (`/usr/share/flatpak/remotes.d/flatpark.flatpakrepo`, downloaded from FlatPark in `build/zest/10-foundation.sh` so it has every signing key, plus Bluefin's `Filter=` line; `/usr/share/flatpak/flatpark.filter` from `projectbluefin/common`; `flatpark-filter-copy.path` and `flatpark-metadata-sync.timer` from Bluefin #5260, on in `build/zest/40-flatpaks.sh`), checked in `99-checks.sh`. The on/off switch is Bazaar's Preferences, "Flathub Results Only"; the sync runs once per boot (accepted). Details in the plan's "Queued for the next zest build round". The CI phase is done; next is living in the VM, then the PC switch (waits for the maintainer's go-ahead). **Found in chunk 3 (2026-12-08):** `bootc switch --enforce-container-sigpolicy` refuses a `policy.json` whose default is `insecureAcceptAnything`, which zest's (Fedora's stock policy plus our entry) had; zest's policy now has `:stable`'s shape (default `reject`, an open `""` entry for each of the 9 transports, our repo `sigstoreSigned`), checked in `99-checks.sh`. Without it the PC's switch would have failed too. Renovate auto-merges zest digest bumps (the Fedora base and `ghcr.io/ublue-os/brew`) on a check that only builds `:stable`; decided 2026-12-07 not to gate them (a failed nightly zest build publishes nothing, and the gap closes when zest becomes `:stable`) (meanwhile `99-checks.sh` fails a local build if ublue's brew files go missing, `brew.sh` stops putting Homebrew last in PATH, or `brew-setup.service` stops giving Homebrew to UID 1000; decided 2026-12-05). Workflow edits need `gh auth refresh -s workflow`. New taste ideas go straight into the inventory. Plan: [docs/silverblue-migration-plan.md](docs/silverblue-migration-plan.md). Key points: **Switch-day decision (2026-12-14, maintainer):** after the switch, reset the Logo Menu icon to Fedora's (`dconf reset /org/gnome/shell/extensions/Logo-menu/menu-button-icon-image`; that is the user's own value). `menu-button-system-monitor` needs no reset: its `missioncenter-helper` value comes from Bluefin's system dconf file, which leaves with the switch (checked 2026-12-14). Also skip the audit's SATA kernel-argument step (the Samsung 870 EVO is the SATA data drive now; the Fanxiang S101Q is a USB one-way mirror) and the Flatpak marker step (letting the switch remove Connections and the Boxes OsinfoDb add-on, unused). `nautilus-python` stays out of zest for now (maintainer 2026-12-14): only Ghostty's "Open in Ghostty" Files item needs it; Bluefin had it only through GSConnect, which was dropped.

- Base: `quay.io/fedora/fedora-silverblue:45`. Bluefin Classic is itself built on Silverblue (`fedora-ostree-desktops/silverblue` → `ublue-os/silverblue-main` → `bluefin`), so this removes layers and moves our dependency to Fedora. Dakota was rejected because it makes us *more* dependent on Bluefin (Bluefin became the distro), not less.
- Safety design: `Containerfile.zest` in this repo, sharing `system_files/` and the build scripts. Published as `ghcr.io/isaiahaguilera/greatlem0n-os:zest` (same image name, so the host's `policy.json` already trusts it) by a separate `build-zest.yml` that never touches `:stable`. Grow it in a VM over RDP. Switch the host on purpose with `bootc switch` to `:zest` (never through an automatic update), roll back with `bootc rollback`, then make it official as `:stable`.
- Phases: inventory and review (every Bluefin add/remove versus `fedora-ostree-desktops/silverblue:45`, taken from Bluefin's source lists and checked against an image comparison, reviewed category by category with the maintainer, each marked Keep / Replace / Drop / Undecided in `docs/bluefin-inventory.md`; the agent proposes each decision with reasons, the maintainer approves) → skeleton → fill in Bluefin replacements → CI → live in the VM → switch the host → make it official.
- Maintainer requirements (full list in the plan doc): the desktop is the main machine, reached by RDP at home, Guacamole everywhere else, and a lot of SSH; codecs and "it just works" are what drew him to Bluefin (today's codecs come from negativo17 through `ublue-os/main`). **Codecs: stay on negativo17** (decided); start from vanilla Silverblue and copy what `ublue-os/main` does instead of building on it (decided; `FROM silverblue-main` is the fallback); drop input-remapper and ZFS, keep smartmontools; build order: image solid first, remote access (Tailscale, Guacamole) last, with RDP into the VM as the first fill-in item. Milestone 1 plan: `docs/superpowers/plans/2026-12-01-zest-image-skeleton.md`. Lean start: nothing that only undoes Bluefin carries over (those files move to `system_files/bluefin/` + `build/bluefin/`, stable-only, deleted when `:zest` becomes official); fastfetch as a plain package with default config; the zest image ships its own `policy.json`; RDP polkit/udev rules parked until the RDP test; no ujust (plain just); keep Tailscale, distrobox, Homebrew, and automatic Flatpak/Homebrew updates; no MOTD or dev containers; system updates download automatically but **never reboot automatically**. Get a skeleton booting early instead of finishing the whole review first.
- Open questions: one box vs a headless server host + desktop VM, using Bluefin's `common`/`brew` layers or not, uupd vs `bootc-fetch-apply-updates`.

Background research: [docs/next-base-image.md](docs/next-base-image.md). Summary as of 2026-11-25:

| Option | Image | Status | `dnf` in Containerfile? |
|---|---|---|---|
| Bluefin Classic | `ghcr.io/ublue-os/bluefin:stable` | Current base. Volunteer-maintained. | Yes |
| Dakota | `ghcr.io/projectbluefin/dakota:stable` | Flagship. Built on GNOME OS with BuildStream, from source. Stable since Sept 2026. | **No.** Only files on top of `FROM dakota`; software via Flatpak, Homebrew, sysext or containers |
| Utah | `ghcr.io/projectbluefin/utah` | Pre-alpha. Bluefin on Fedora Hummingbird (Red Hat; rolling, Rawhide-based, no desktop of its own). Secure Boot off. | Yes |
| Silverblue + parts | `quay.io/fedora-ostree-desktops/silverblue:44` + `common` + `brew` | Active template: `projectbluefin/finpilot` | Yes |

- **The deciding question:** can this image's RPM installs (VS Code, Claude Desktop, fail2ban, cloudflared, shells, Ghostty) move to Flatpak, Homebrew or containers? If yes, Dakota is the likely long-term home. If no, stay RPM-based: Classic, then Silverblue + parts if Classic falls behind, then Utah once it's mature.
- **Works on any base:** everything in `system_files/` (polkit, udev, sysctl, sshd, fail2ban config, `kargs.d`, signature policy).
- **A move to Dakota or Utah means a reinstall** (both use systemd-boot, not GRUB) and revisiting signing (see the cosign section below).
- **Don't** propose moving the daily driver to Utah while it's pre-alpha, or to anything without a VM trial first.

### Modular Option: Silverblue + Bluefin OCI Parts

The lowest-risk RPM-based move off Classic. Bluefin split its OS into reusable OCI images:
- `ghcr.io/projectbluefin/common` - Core Bluefin personality (ujust, GNOME config, systemd units)
- `ghcr.io/ublue-os/brew` - Homebrew implementation
- `ghcr.io/projectbluefin/bluefin-wallpapers-gnome` / `projectbluefin/artwork` - Visual assets

**Reference:** [`projectbluefin/finpilot`'s Containerfile](https://github.com/projectbluefin/finpilot/blob/main/Containerfile). Copy its current layout rather than this sketch, because the `COPY` paths change:
```dockerfile
FROM ghcr.io/projectbluefin/common:latest AS common
FROM ghcr.io/ublue-os/brew:latest AS brew
FROM quay.io/fedora-ostree-desktops/silverblue:44
# Bring in common + brew files (see finpilot for the exact paths)
# Custom build scripts and system_files
```

### Philosophy

- **OS as Infrastructure Code**: Dockerfiles are the new package managers
- **Composable Components**: Mix and match OCI layers like cloud services
- **Zero Reinstalls**: `rpm-ostree rebase` to switch entire OS
- **90+ Day Rollback**: Image history in registry provides long rollback window

### Implementation Approach

**This is NOT a rush migration.** Changes will be made incrementally when requested.

- Repository is experimental/educational, not production-critical
- VM testing required before any hardware deployment
- Reference implementation: [bluefin-lts](https://github.com/ublue-os/bluefin-lts/) commit 83d5b68
- Hardware specs: AMD Ryzen 7 5700U, 32GB RAM, currently running greatlem0n-os:stable (Bluefin Classic, Fedora 44)

### Deferred: Cosign v3 Migration

**Status**: Not done. Deferred deliberately on 2026-07-27. Revisit when convenient.

`cosign-release` in `.github/workflows/build.yml` is pinned to the **v2 line** (v2.6.5 as of 2026-10-26; patch bumps auto-merge). Renovate's v3 bump (PR #166) was closed, not merged.

**Why deferred**: cosign v3 changes the signature format (Sigstore Bundle v0.3). This host enforces signature verification — `build/03-patch-containers-policy.sh` sets `policy.json` to `sigstoreSigned` with `keyPath`, and the global default is `reject`. If podman/containers-image cannot read the new format, `bootc upgrade` stops being able to pull images.

**Confirmed (2026-10-29): a plain v3 bump breaks updates.** The sibling eaglesnest-os moved to cosign v3 on 2026-07-30, and every image it signed since then is rejected by this same policy setup ("A signature was required, but no signature exists"). v3 `sign --key` writes OCI-referrer `sigstore.bundle.v0.3` artifacts (tag `sha256-<digest>`, no `.sig`), which containers-image does not read. `cosign verify` still passes, so it is not a valid test. greatlem0n-os `:stable` on v2.6.5 passes the policy check.

**Blast radius is low**: the running system is unaffected; a bad pull just fails loudly and the fix is reverting one line.

**How to test any cosign change** (as its own PR, not bundled with other changes): after CI signs one image, run the real verification path locally before rebooting:

```bash
# policy.json: {"default":[{"type":"reject"}],"transports":{"docker":{"ghcr.io/isaiahaguilera/greatlem0n-os":[{"type":"sigstoreSigned","keyPath":"<repo>/system_files/shared/etc/pki/containers/greatlem0n-os.pub","signedIdentity":{"type":"matchRepository"}}]},"dir":{"":[{"type":"insecureAcceptAnything"}]}}}
skopeo copy --policy policy.json --registries.d system_files/shared/etc/containers/registries.d \
  docker://ghcr.io/isaiahaguilera/greatlem0n-os:stable dir:/tmp/sigtest
```

If it is rejected, revert the one line.

CI runs this check automatically: the **"Verify signature with containers policy"** step in `.github/workflows/build.yml` (added 2026-10-29, identical in both repos) fails the build if the freshly pushed image would be rejected.

**Static keys are fine — keep them.** v3 still supports `cosign sign --key`. Tool version and signing method are independent choices.

**Do NOT move to keyless OIDC.** `projectbluefin/finpilot` mandates keyless, but it verifies with the **cosign CLI**, which handles GitHub Actions workflow identities. This repo verifies through podman's `policy.json`, whose `fulcio` mode requires a mandatory `subjectEmail` that Actions certificates likely cannot satisfy (they carry a workflow URI, not an email). Adopting finpilot's signing without finpilot's verification method would likely break updates.

**Upstream status (checked 2026-10-29)**: `ublue-os/bluefin` and `ublue-os/bluefin-lts` (what `Containerfile` FROM tracks) sign with cosign **v2.6.1** (the cosign-installer default). Bazzite uses v2.6.5. Aurora (v3.1.4) and `ublue-os/image-template` (v3.1.2, PR #243) run v3 only with `cosign sign --new-bundle-format=false --use-signing-config=false` (both flags are required) to keep the legacy `.sig` format. `projectbluefin/bluefin` and `projectbluefin/bluefin-lts` are now **archived**; Bluefin development is back under `ublue-os`. Native bundle support on the verify side is still open upstream: [containers/container-libs#388](https://github.com/containers/container-libs/issues/388), [coreos/rpm-ostree#5509](https://github.com/coreos/rpm-ostree/issues/5509). Revisit v3 when those ship in Fedora.

**Both repos match (2026-10-29)**: eaglesnest-os was moved back to this same v2 setup so there is one signing method to maintain. `.github/renovate.json5` (identical in both repos) holds `sigstore/cosign` at `<3`.

### Key Resources

- [docs/silverblue-migration-plan.md](docs/silverblue-migration-plan.md) - Draft plan: own image on Silverblue 45
- [docs/next-base-image.md](docs/next-base-image.md) - Next base image research (Classic, Dakota, Utah, Silverblue + parts)
- [docs/proton-apps-plan.md](docs/proton-apps-plan.md) - Parked plan: Proton Mail Bridge and Lumo in the image
- [Bluefin 2025 Blog](https://docs.projectbluefin.io/blog/bluefin-2025/) - Architecture context and rationale
- [projectbluefin/finpilot](https://github.com/projectbluefin/finpilot) - Reference for the Silverblue + parts build
- [projectbluefin/dakota](https://github.com/projectbluefin/dakota) / [projectbluefin/utah](https://github.com/projectbluefin/utah) - Next-generation Bluefin images
- [Universal Blue Discord](https://discord.gg/WEu6BdFEtp) - Community support

### Repository Strategy

**Single repo, single branch approach:**
- Make changes directly to `main` branch
- Test risky changes in VM first (`just build-qcow2 && just run-vm-qcow2`)
- Deploy to hardware when confident
- Use `bootc switch` for rollback if needed
- Accept calculated risk for personal/experimental use

**Why this works:**
- Real daily usage drives development
- Simpler than multi-branch/multi-repo strategies
- bootc provides safety net with rollback capability
- Matches learning-by-doing philosophy

---

## Resources & Documentation

- **Bluefin patterns**: https://github.com/ublue-os/bluefin
- **bootc documentation**: https://github.com/containers/bootc
- **Conventional Commits**: https://www.conventionalcommits.org/
- **RPMfusion packages**: https://mirrors.rpmfusion.org/
- **Flatpak IDs**: https://flathub.org/
- **Homebrew**: https://brew.sh/
- **Universal Blue**: https://universal-blue.org/
- **Renovate**: https://docs.renovatebot.com/
- **GitHub Actions**: https://docs.github.com/en/actions
- **Podman**: https://podman.io/
- **Justfile**: https://just.systems/

---

## Maintainer Notes

Project knowledge that agents need. Keep this in sync with any agent memory: when a memory is added or changed, mirror it here. (The cosign decision is mirrored in "Deferred: Cosign v3 Migration" above. The next-base-image research is mirrored in "Where Bluefin Is Going" above.)

### Working With the Maintainer

**TL;DR at the end (2026-12-03):** every recommendation or finding, in chat and in documents such as the Bluefin inventory, ends with a short plain summary: what was found, what's recommended, what the maintainer needs to decide. Normal detail above it is fine.

- **Plain, conventional words (2026-12-03):** don't coin process terms. Example: the inventory review is done in "parts", not "sittings" (the maintainer found that word confusing).
- Answer questions first, before taking any action. Only start work once the maintainer confirms.
- **Commits and pushes (changed 2026-12-02):** commit without asking once a change is done and verified (build and checks pass, docs updated), and report each commit in one line. Still ask before committing anything that encodes a decision the maintainer hasn't made, deletes something of theirs, touches secrets, signing or workflows, or changes how `:stable` behaves on the host. **Always confirm before every push**: a push to `main` builds `:stable`, which the host pulls in its nightly update. Local commits are easy to amend or drop; pushes are the real gate.
- **Standing rules (collected 2026-12-15 so they survive a context reset):**
  - Run `git pull --rebase` before every push, and confirm every push with the maintainer first.
  - The dotfiles repo (`~/Documents/dotfiles`) is the maintainer's: edit it only when asked, and never commit to it (they commit).
  - Secrets never go in git. Never read the VM password in `iso/zest-vm.local.toml`; Remote Login credentials are set by the maintainer only; don't read root-only secret files (shadow, SSH host keys, credstore, Tailscale/cloudflared state, `rclone.conf`, tokens); never print a token's value (test with `>/dev/null`); never put the maintainer's email in requests to outside services.
  - No subagents unless asked (fetching a web page through one is fine).
  - Claude Desktop stays an RPM. Stay on Fedora 45 until Fedora 46 is released.
  - Fedora vs Dakota: the maintainer only *leans* toward Fedora; don't record it as decided.
  - VM: don't run `just zest-vm-update`. Update it with `ssh -i ~/.ssh/greatlem0n-zest_ed25519 isaiahaguilera@192.168.122.45 'sudo -n bootc upgrade'`, then reboot it. The key has a passphrase, so SSH needs the maintainer's `ssh-add` first.
- Single branch (`main`). Prefer surgical, minimal changes. Test risky changes in a VM first; bootc rollback is the safety net. This is a personal daily-driver image, so calculated risk is acceptable.
- **Parked: Proton Mail Bridge and Lumo** (design agreed 2026-11-24, recorded 2026-12-01). The full plan is in [docs/proton-apps-plan.md](docs/proton-apps-plan.md). Nothing is built yet; the maintainer will choose the day. Don't start it unprompted.
- Sibling repo: [eaglesnest-os](https://github.com/isaiahaguilera/eaglesnest-os), a family/homeschool image bootstrapped from this one. It shares build patterns but intentionally drops this repo's dev/remote-admin features.

### Renovate & Merging

- **Auto-merge by default (maintainer, 2026-12-09):** they check PRs rarely, sometimes a month apart, so `.github/renovate.json5` sets `automerge: true` at the top (one line since 2026-12-10, not one rule per kind of update) and auto-merges every update once the required "Build and push image" check passes: base-image digests (`Containerfile`, `Containerfile.zest`, no wait: Fedora deletes old Silverblue digests within a day), workflow updates **majors included**, the `bootc-image-builder` digest, the GitHub release downloads in `build/zest/` and the pre-commit hooks. Everything except base-image digests waits 3 days after its release (GitHub's own `actions/*` are exempt). Only two stay manual: a new Fedora major (dashboard approval, then the pause-the-PC steps) and cosign v3 (held at `<3`). The chunkah image (`CHUNKAH_IMAGE` in `build-zest.yml`, tag and digest) is tracked by a regex manager and waits 3 days like third-party Actions; if the registry gives no release date it updates without waiting (`minimumReleaseAgeBehaviour: 'timestamp-optional'`) rather than getting stuck. `renovate.yml` doesn't pass the config file to the action: Renovate finds it in the repo, and passing it too loaded it twice (2026-12-10).
- **Known gap:** PR builds skip the publish half (login, push, `cosign-installer`, signing), so a major update to one of those can merge and then fail every build on `main`. The PC then keeps its last image quietly; the staleness warning on `:zest` (see "Updates" in "The :zest Image") covers this and any other silent stop (agreed 2026-12-09).
- The maintainer's `gh` token has no `workflow` scope. `gh pr merge` fails on a PR that edits `.github/workflows/*` if main changed that file after the PR branch was created. Workaround: tick the PR's rebase checkbox on the Dependency Dashboard issue, run `gh workflow run Renovate`, wait for the rebased build, then merge. The Renovate GitHub App has workflow permission. Alternatively, the maintainer runs `gh auth refresh -s workflow`.
- Direct pushes to `main` work for the maintainer: the branch ruleset requires the build check, but the admin role bypasses it.

### Data SSD: NCQ and SATA Power Saving

The maintainer's mini PC has a 2 TB Fanxiang S101Q SATA SSD (XFS, `/var/mnt/data`) that freezes under long, heavy reads: `READ FPDMA QUEUED` timeouts, hard link resets, and once XFS shutting the filesystem down. It happened on 2026-06-10 and 2026-11-14.

**The cause is NCQ (queued reads), not power saving.** On 2026-11-14 power saving was blamed first, because the errors seemed to stop after the link was set to `max_performance`. The kernel log shows otherwise. Both boots kept freezing until the kernel logged `NCQ disabled due to excessive errors` (22:14, then 23:09:45), with no errors after that. In the second boot, power saving had already been off since 23:06:40, and it froze three times anyway.

- **The fix:** `system_files/shared/etc/udev/rules.d/61-fanxiang-s101q-noncq.rules` sets `queue_depth` to 1 for `ID_MODEL=="Fanxiang_S101Q*"` only, which turns NCQ off for that drive. It's matched by model, so a replacement drive keeps full NCQ and nothing needs reverting. It applies a few seconds into boot, so an early freeze can still slip through. The kernel still turns NCQ off by itself after repeated errors.
- **Power saving stays off too.** `kargs.d/10-sata-max-performance.toml` (`ahci.mobile_lpm_policy=1`) is kept by the maintainer's choice. It isn't the fix.
- **If freezes return with NCQ off:** replace the drive.
- **Drive health on 2026-11-14:** SMART showed 42 reallocated sectors (0 in June) and about 54°C at idle.

**`kargs.d` only applies through bootc.** The first image with this file was installed with `ujust update`, which ran `rpm-ostree upgrade`. rpm-ostree ignores `/usr/lib/bootc/kargs.d/`, so the argument never reached the boot command line. Bluefin's `update.just` takes the rpm-ostree path when `/etc/rpm-ostreed.conf` matches `LockLayering=false`. The stock file only has that text in a comment (`# LockLayering=false`), and the grep matches the comment, so it always uses rpm-ostree, even though this host has no layered packages. Updates that do apply `kargs.d`: the nightly `uupd.timer` (4 am, runs `bootc upgrade` and also updates Flatpaks and Homebrew) and a manual `sudo bootc upgrade`. Bootc adds new kargs only when it installs a new image. After that reboot, check `/proc/cmdline`. If an argument is still missing, `sudo rpm-ostree kargs --append-if-missing=<arg>` sets it on the host, and both tools carry it forward. Upstream Bluefin hasn't been told about the grep bug.

### Known Issue: GNOME Settings Unlock Over RDP

Over RDP, the **Unlock** button in GNOME Settings (Users, Remote Login, Printers) did nothing (seen since 2026-07-15). Cause found 2026-12-06: over RDP the session has no seat, so polkit answers "refused" or "always ask" (`auth_admin`) for these pages, and Settings only acts on the Unlock click when the answer is "ask once" (`auth_admin_keep`); otherwise it ignores the click without a word. **Fixed in `:zest` (maintainer, 2026-12-06):** the Users, Remote Login and Printers unlock actions ask once for wheel in a remote session (`40-greatlem0n-remote-desktop.rules`, "password once" group; `99-checks.sh` checks it). Unlocking also covers what those actions imply for a few minutes in that session (user accounts; remote desktop settings and starting or stopping system services), as at the machine. Not fixed on `:stable` (Bluefin). The device name in About stays greyed over RDP (it wants a "yes" with no password); use `hostnamectl hostname NAME`. Separately, polkit-127 aborts on `unix-session` subjects for seatless sessions (fixed upstream, polkit #699, not released yet). No upstream reports filed (maintainer's choice).

## Other Rules that are Important to the Maintainers

- Ensure that [conventional commits](https://www.conventionalcommits.org/en/v1.0.0/#specification) are used and enforced for every commit and pull request title.
- Always be surgical with the least amount of code, the project strives to be easy to maintain.
- Mirror every agent memory into the "Maintainer Notes" section of this file (or the relevant existing section) and keep the two in sync.
- Remove this project's old builds and images once they're no longer needed, so the drive doesn't fill up (it reached ~190 GB by milestone 3 chunk 4). `just build-zest` removes the previous `:zest` after a successful build, `zest-vm-update` prunes and trims the VM, and `zest-vm-create` gives the VM disk `discard=unmap`. By hand: remove the old base or brew image when its pin changes, images pulled only for a comparison or test, and older bootc-image-builder images in root storage; check `podman system df` and `sudo podman images` at the end of each chunk. Never touch the maintainer's own containers or their images.
- A question such as "can this be done?" is not a go-ahead: answer it, then wait for an explicit go before starting the work, above all long, unattended or background jobs.
- While the maintainer tries an image and suggests changes (for example the taste step), list the suggestions and build them together when it makes sense, not one build and VM update per suggestion: each round takes minutes and reboots the VM, dropping their RDP session.

## Attribution Requirements

AI agents must disclose the model they are using in a `Co-Authored-By` commit
trailer, naming the model actually running. Claude Code also adds its session
link:

```text
Co-Authored-By: [Model Name] <noreply@[vendor domain]>
```

Example:

```text
Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_...
```

---

**Last Updated**: 2026-11-14
**Image**: greatlem0n-os (Custom bootc image with system_files support and modular migration vision)
**Based On**: Universal Blue finpilot template
