# `:zest` Image Skeleton and Test VM Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A lean `greatlem0n-os:zest` image, built locally from vanilla Fedora Silverblue 45 with negativo17 codecs and none of the files that only existed to undo Bluefin, booting as a libvirt VM on the mini PC, checked from virt-manager's console and over SSH.

**Architecture:** First, the repo's Bluefin-only files move into `system_files/bluefin/` and `build/bluefin/`, which only the current `:stable` build uses (its output stays identical). Then `Containerfile.zest` starts from `quay.io/fedora/fedora-silverblue:45` and runs `build/zest/build.sh`: zest-only scripts in `build/zest/` (what `ublue-os/main` used to provide) around the shared scripts `02`, `04`, `11`, `12`, `13`. A self-check script (`build/zest/99-checks.sh`) runs at the end of every zest build and fails it if anything the image promises is missing or anything left behind is present; it's this plan's test suite. `bootc-image-builder` turns the local image into a qcow2 disk, and `virt-install` imports it as a system VM.

**Tech Stack:** bootc, Podman, dnf5, negativo17 `fedora-multimedia`, bootc-image-builder, libvirt/QEMU/KVM (`virt-install`, `virsh`, virt-manager), just.

**Spec:** [`docs/silverblue-migration-plan.md`](../../silverblue-migration-plan.md) (phase 2 "Skeleton"). Order agreed 2026-12-01: get the image solid first; remote access (RDP into the VM, Tailscale, Guacamole) comes later. Agreed the same day: the zest image carries over nothing that exists only to undo Bluefin, ships its own `policy.json`, leaves the RDP polkit/udev rules out until an RDP test shows what's needed, and installs fastfetch as a plain package with its default config. See "After This Plan" at the end.

## Global Constraints

- Base image: `quay.io/fedora/fedora-silverblue:45@sha256:2aba9e4ed881cb73ecfdd946350f54311f2c887ad0c9b224ca2b7334fd4d22df` (`45.20261201.0`, kernel `7.3.6-300.fc45`). Renovate bumps the digest afterwards.
- Local image name: `localhost/greatlem0n-os:zest`. This plan **never pushes** `:zest` and **doesn't edit `.github/workflows/`** (that needs `gh auth refresh -s workflow` and belongs to the CI phase).
- **`:stable` must not change.** Task 1 rearranges files for it and proves the result identical; Task 6 deletes only files no build uses. No other task touches `Containerfile`, `build/0*.sh`, `build/1*.sh`, `system_files/shared/` or `custom/`.
- **No path exists in more than one of** `system_files/shared/`, `system_files/bluefin/`, `system_files/zest/`, so copy order never decides which file wins.
- Build rules (AGENTS.md): `dnf5` only, always `-y`. Third-party repo files are removed after install (same as `11-vscode.sh`). COPRs go through `copr_install_isolated`. Scripts start `#!/usr/bin/bash` + `set -eoux pipefail`, follow the existing header-comment style, and are executable.
- Codecs copy `ublue-os/main` (`build_files/install.sh`, read 2026-12-01): negativo17 repo at priority 90, and `distro-sync` of exactly this override list: `intel-gmmlib intel-mediasdk intel-vpl-gpu-rt libheif libva libva-intel-media-driver mesa-dri-drivers mesa-filesystem mesa-libEGL mesa-libGL mesa-libgbm mesa-va-drivers mesa-vulkan-drivers`.
- VM: name `greatlem0n-zest`, 8 GiB RAM, 4 vCPUs, `host-passthrough` CPU, UEFI **Secure Boot with Microsoft keys enrolled**, emulated TPM 2.0, libvirt `default` NAT network, reserved IP `192.168.122.45`, starts with the host.
- **Secrets never enter git:** the VM password hash and keys live only in `iso/zest-vm.local.toml` (gitignored).
- Every commit: Conventional Commits; `shellcheck` on changed `.sh`; `just --list` if the Justfile changed; README/AGENTS.md updated where the rules require it; footer `Co-Authored-By: <running model> <noreply@anthropic.com>` + `Claude-Session: <link>`. **The maintainer confirms before each commit and before the single push at the end.**
- Steps marked **(maintainer)** need an interactive terminal, a browser, or a password; Claude prepares the exact command and the maintainer runs it (or types `! <command>`).

## Review Focus

1. **Hardware video codecs can't be tested in the VM.** The VM's virtio GPU has no H.264/HEVC engine, so `vainfo` there proves nothing. The test is the RPM vendor check (`negativo17.org`) in Task 3. Real `vainfo` `EncSlice` lines are checked on the host after the switch (phase 6), not here.
2. **First-boot Flatpaks may not install on vanilla Silverblue.** Bluefin runs the preinstall for us; Fedora may not. Task 5 Step 6 checks this and records the answer for the inventory, without fixing it here.
3. **Task 1 touches the build of the image the host runs.** A wrong move or a script split in the wrong order would change `:stable` and reach the host at 4 am. Task 1's before/after manifest comparison must be identical before it's committed. Later, an edit to shared `02`/`04` for `:stable` can also break the zest image; `99-checks.sh` turns that into a failed zest build.
4. **Leftover third-party repo files** would make later `dnf5` runs pull from repos nobody meant to keep. Every task that adds a repo also adds a `forbid_file` check for it.
5. **Host services that only Bluefin provided.** The host runs services vanilla Silverblue lacks (checked 2026-12-01): fail2ban (shared `04`), Tailscale (later plan), smartmontools (kept: Task 4 checks `smartd` is enabled), input-remapper and ZFS (both dropped by the maintainer). Anything missed here would silently stop after the host switch.

Known and accepted for now: every commit to `main` also rebuilds `:stable` (`build.yml` doesn't ignore `Containerfile.zest` / `build/zest/**`). It's harmless and gets fixed in the CI phase.

---

### Task 1: Move the Bluefin-only files out of the shared set (`:stable` unchanged)

**Files:**
- Move with `git mv`, keeping each path below the new root, from `system_files/shared/` to `system_files/bluefin/`:
  - Fastfetch overrides: `etc/profile.d/ublue-fastfetch.sh`, `usr/share/fish/vendor_conf.d/ublue-fastfetch.fish`, `usr/bin/greatlem0n-fastfetch`, `usr/bin/greatlem0n-bling-fastfetch`, `usr/bin/greatlem0n-image-info.sh`, `etc/greatlem0n-os/fastfetch.json`, the whole `usr/share/greatlem0n-os/` directory
  - Pending the RDP test: `etc/polkit-1/rules.d/90-remote-desktop-permissions.rules`, `etc/udev/rules.d/90-wheel-hardware-access.rules` (the `.gitkeep` files stay in `shared`)
- Create: `build/bluefin/10-bluefin-only.sh`
- Modify: `build/02-system-config.sh` (remove the Brewfile and ujust steps; keep the shared copy, the Flatpak preinstall copy and the service enables)
- Modify: `build/build.sh` (run `/ctx/build/bluefin/10-bluefin-only.sh` right after `02-system-config.sh`)
- Modify: `README.md` ("Configuration Files" paths), `system_files/README.md` (paths, plus one paragraph: `bluefin/` is used only by the Bluefin-based `:stable` image and is deleted when `:zest` becomes official; the two RDP rules move back to `shared/` only if the RDP test needs them), `AGENTS.md` (repo tree)

**Interfaces:**
- Produces: `build/bluefin/10-bluefin-only.sh`, which copies `/ctx/system_files/bluefin/*` onto `/`, then runs the Brewfile copy and the ujust merge moved **verbatim** from `02-system-config.sh`.
- Produces: the folder rule other tasks rely on: `system_files/bluefin/` is never copied by the zest build.

- [ ] **Step 1: Record "before".** On the unchanged tree: `just build localhost/greatlem0n-os before`. Then write the manifest with this command, saving it to the scratchpad as `before.txt`:
  ```bash
  podman run --rm localhost/greatlem0n-os:before bash -c 'cd / && find etc/profile.d etc/greatlem0n-os etc/polkit-1/rules.d etc/udev/rules.d etc/ssh/sshd_config.d etc/sysctl.d etc/fail2ban etc/containers etc/pki/containers etc/flatpak/preinstall.d usr/bin usr/share/greatlem0n-os usr/share/ublue-os usr/share/fish/vendor_conf.d usr/lib/bootc/kargs.d usr/lib/tmpfiles.d -type f -print0 2>/dev/null | sort -z | xargs -0 sha256sum'
  ```
- [ ] **Step 2: Make the move, the new script, and the `02`/`build.sh` edits** listed under Files.
- [ ] **Step 3: Record "after" and compare.** `just build localhost/greatlem0n-os after`, the same command against `:after` into `after.txt`, then `diff before.txt after.txt`. Expected: **no output**. Any difference means `:stable` would change: fix it, don't commit.
- [ ] **Step 4: Docs** as listed under Files. Verify: `shellcheck build/*.sh build/bluefin/*.sh`; `grep -rn 'system_files/shared/.*fastfetch' README.md system_files/README.md AGENTS.md` prints nothing.
- [ ] **Step 5: Clean up** the two local test images: `podman rmi localhost/greatlem0n-os:before localhost/greatlem0n-os:after`.
- [ ] **Step 6: Commit** (after the maintainer confirms): `refactor: move Bluefin-only files out of the shared system files`

### Task 2: Skeleton image that builds and checks itself

**Files:**
- Create: `Containerfile.zest`
- Create: `build/zest/build.sh`
- Create: `build/zest/99-checks.sh`
- Create: `system_files/zest/etc/containers/policy.json`
- Modify: `Justfile` (new `build-zest` recipe in a new `[group('Zest')]`)
- Modify: `.github/renovate.json5` (add `Containerfile.zest` to the "Auto-merge digest updates for base image" rule's `matchFileNames`)
- Modify: `AGENTS.md` (repo tree: `Containerfile.zest`, `build/zest/`, `system_files/zest/`), `README.md` (one short "Experimental `:zest` image" note under the intro, pointing to the migration plan)

**Interfaces:**
- Consumes: the Task 1 folder rule (`system_files/bluefin/` is never copied here).
- Produces: `build/zest/99-checks.sh` with helpers `require_pkg PKG...`, `forbid_pkg PKG...`, `require_vendor VENDOR PKG...`, `require_enabled UNIT...`, `require_disabled UNIT...`, `require_file PATH...`, `forbid_file PATH...`. `require_file`/`forbid_file` test existence (`-e`), so they work for directories too. Each helper records failures instead of exiting. The script prints every failure and exits 1 at the end if there were any. Later tasks append checks under a `# --- Task N: <name> ---` comment.
- Produces: `build/zest/build.sh`, which runs, in order: copy `/ctx/system_files/zest/*` onto `/`; the zest-only `build/zest/[1-8]*.sh` in numeric order; the shared scripts `02 04 11 12 13` (**not** `03`: the zest image ships its policy file instead of patching one); `build/zest/9[0-8]*.sh`; then `99-checks.sh`.
- Produces: `just build-zest` → `podman build --pull=newer -f Containerfile.zest -t localhost/greatlem0n-os:zest .`
- Produces: `system_files/zest/etc/containers/policy.json`: Fedora 45's `/usr/share/containers/policy.json` (default `insecureAcceptAnything`, the two Red Hat registry entries, the `docker-daemon` entry) with one entry added under `transports.docker`:
  ```json
  "ghcr.io/isaiahaguilera/greatlem0n-os": [
    {
      "type": "sigstoreSigned",
      "keyPath": "/etc/pki/containers/greatlem0n-os.pub",
      "signedIdentity": { "type": "matchRepository" }
    }
  ]
  ```
  The default must stay `insecureAcceptAnything`: the quadlets pull unsigned images from Docker Hub and GHCR.

- [ ] **Step 1: Write the checks first.** Create `build/zest/99-checks.sh` with the helpers and this Task 2 block:
  - `require_pkg gdm gnome-shell gnome-remote-desktop openssh-server zsh fish tmux keychain git stow rclone fail2ban gparted ghostty libvirt-daemon-kvm libvirt-daemon-config-network qemu-kvm virt-install code cloudflared claude-desktop`
  - `forbid_pkg firefox`
  - `require_enabled sshd.service podman.socket`
  - `require_file /etc/pki/containers/greatlem0n-os.pub /etc/containers/registries.d/greatlem0n-os.yaml /etc/ssh/sshd_config.d/50-security.conf /etc/flatpak/preinstall.d/default.preinstall`
  - Nothing from `bluefin/` came along: `forbid_file /etc/profile.d/ublue-fastfetch.sh /usr/bin/greatlem0n-fastfetch /usr/share/greatlem0n-os /usr/share/ublue-os/just/60-custom.just /usr/share/ublue-os/homebrew /etc/polkit-1/rules.d/90-remote-desktop-permissions.rules /etc/udev/rules.d/90-wheel-hardware-access.rules`
  - `forbid_file /etc/yum.repos.d/vscode.repo /etc/yum.repos.d/cloudflared.repo /etc/yum.repos.d/claude-desktop.repo`
  - Policy checks, each recorded as a failure if not true: `jq -e '.transports.docker["ghcr.io/isaiahaguilera/greatlem0n-os"][0].type == "sigstoreSigned"' /etc/containers/policy.json` and `jq -e '.default[0].type == "insecureAcceptAnything"' /etc/containers/policy.json`.
- [ ] **Step 2: Wire only the checks.** Create `Containerfile.zest` (same `ctx` stage and `RUN --mount` block as `Containerfile`, the pinned base from Global Constraints, `RUN bootc container lint` last) and `build/zest/build.sh` running only `99-checks.sh`. Add the `build-zest` recipe.
- [ ] **Step 3: Run it and watch it fail.** `just build-zest`. Expected: the build fails in `99-checks.sh`, listing missing packages (zsh, ghostty, code, …), firefox present, missing files, and both policy checks failing.
- [ ] **Step 4: Create the policy file and wire the rest of `build.sh`** in the order in Interfaces (the zest-only globs match nothing yet).
- [ ] **Step 5: Run it and watch it pass.** `just build-zest`. Expected: `99-checks.sh` prints no failures, `bootc container lint` passes, the image `localhost/greatlem0n-os:zest` exists. If lint fails, stop and report the lint output; don't work around it.
- [ ] **Step 6: Renovate + docs.** Make the Renovate, AGENTS.md and README edits listed under Files.
- [ ] **Step 7: Verify.** `shellcheck build/zest/*.sh`; `just --list`; `jq empty system_files/zest/etc/containers/policy.json`; no shared paths: `comm -12 <(cd system_files/shared && find . -type f | sort) <(cd system_files/zest && find . -type f | sort)` prints nothing; `podman run --rm -v "$PWD":/repo:Z -w /repo ghcr.io/renovatebot/renovate:latest renovate-config-validator .github/renovate.json5` (the image is already on the host). Expected: no shellcheck output, recipes listed, valid JSON, no overlap, `Config validated successfully`.
- [ ] **Step 8: Commit** (after the maintainer confirms): `feat: add Containerfile.zest skeleton on vanilla Silverblue 45`

### Task 3: Foundation — negativo17 codecs and Flathub (copied from `ublue-os/main`)

**Files:**
- Create: `build/zest/10-foundation.sh`
- Create: `build/zest/90-cleanup.sh`
- Create: `system_files/zest/usr/lib/systemd/system/flatpak-add-flathub-repos.service` (copy of `ublue-os/main`'s `sys_files/.../flatpak-add-flathub-repos.service`, with the condition file renamed to `/var/lib/flatpak/.greatlem0n-initialized`)
- Modify: `build/zest/99-checks.sh` (Task 3 block)
- Modify: `README.md` (the `:zest` note gains "codecs from negativo17, Flathub")

**Interfaces:**
- Consumes: `99-checks.sh` helpers and the `build.sh` ordering from Task 2 (`10-*` runs before the shared scripts, `90-*` after).
- Produces: during the build the repo file `/etc/yum.repos.d/negativo17-fedora-multimedia.repo` (repo id `fedora-multimedia`, `priority=90`) exists, so every later install in the same build prefers negativo17. `90-cleanup.sh` deletes it.

- [ ] **Step 1: Add the Task 3 checks:**
  - `require_vendor negativo17.org mesa-dri-drivers mesa-vulkan-drivers libva ffmpeg ffmpeg-libs libavcodec libfdk-aac x264-libs x265-libs`
  - `require_pkg ffmpegthumbnailer heif-pixbuf-loader libheif libva-utils pipewire-libs-extra fdk-aac`
  - `forbid_pkg ffmpeg-free libavcodec-free fedora-flathub-remote fedora-third-party gnome-software-rpm-ostree`
  - `require_file /etc/flatpak/remotes.d/flathub.flatpakrepo /usr/lib/systemd/system/flatpak-add-flathub-repos.service`
  - `require_enabled flatpak-add-flathub-repos.service`, `require_disabled flatpak-add-fedora-repos.service`
  - `forbid_file /etc/yum.repos.d/negativo17-fedora-multimedia.repo`
- [ ] **Step 2: Run and watch it fail.** `just build-zest`. Expected: failures for the vendor checks (`Fedora Project` instead of `negativo17.org`), the missing ffmpeg packages, the present `ffmpeg-free`/`fedora-flathub-remote`, and the missing Flathub files.
- [ ] **Step 3: Write `10-foundation.sh`:** `curl -fsSL https://negativo17.org/repos/fedora-multimedia.repo -o /etc/yum.repos.d/negativo17-fedora-multimedia.repo`; add `priority=90` under the `[fedora-multimedia]` section with `sed`; `dnf5 -y distro-sync --skip-unavailable --repo=fedora-multimedia <override list from Global Constraints>`; `dnf5 -y install --allowerasing ffmpeg ffmpeg-libs libavcodec libfdk-aac fdk-aac ffmpegthumbnailer heif-pixbuf-loader libheif libva-utils pipewire-libs-extra`; `dnf5 -y remove fedora-flathub-remote fedora-third-party gnome-software-rpm-ostree`; download `https://dl.flathub.org/repo/flathub.flatpakrepo` to `/etc/flatpak/remotes.d/flathub.flatpakrepo`; `systemctl enable flatpak-add-flathub-repos.service`; `systemctl disable flatpak-add-fedora-repos.service`.
- [ ] **Step 4: Write `90-cleanup.sh`:** `rm -f /etc/yum.repos.d/negativo17-fedora-multimedia.repo`.
- [ ] **Step 5: Run and watch it pass.** `just build-zest`. Expected: no check failures, lint passes.
- [ ] **Step 6: Verify:** `shellcheck build/zest/*.sh`.
- [ ] **Step 7: Commit** (after the maintainer confirms): `feat: add negativo17 codecs and Flathub to the zest image`

### Task 4: Tools kept from Bluefin — distrobox, just, smartmontools, fastfetch

**Files:**
- Create: `build/zest/20-tools.sh`
- Modify: `build/zest/99-checks.sh` (Task 4 block), `README.md` (`:zest` note gains distrobox, just, smartmontools, fastfetch)

**Interfaces:**
- Consumes: Task 2 helpers.

- [ ] **Step 1: Add checks:** `require_pkg distrobox just smartmontools fastfetch`, `require_enabled smartd.service`.
- [ ] **Step 2: Run and watch it fail.** `just build-zest`. Expected: only the Task 4 failures (four packages, the service).
- [ ] **Step 3: Write `20-tools.sh`:** `dnf5 -y install distrobox just smartmontools fastfetch` (Fedora repos: the maintainer's "keep" items; plain `just` instead of `ujust`; drive health monitoring for the data SSD; fastfetch with its default config, no wrapper or aliases); `systemctl enable smartd.service`.
- [ ] **Step 4: Run and watch it pass.** `just build-zest`.
- [ ] **Step 5: Verify:** `shellcheck build/zest/*.sh`.
- [ ] **Step 6: Commit** (after the maintainer confirms): `feat: add distrobox, just, smartmontools and fastfetch to the zest image`

### Task 5: Boot the image as a libvirt VM

**Prerequisite:** the host runs an image with `libvirt-daemon-config-network` (commit `51bae0f` or later). Check: `sudo virsh net-list --all` shows `default` **active** and **autostart yes**. If not: `sudo bootc upgrade`, reboot, recheck.

**Files:**
- Create: `iso/zest-vm.toml.example` (committed template)
- Create (local only, never committed): `iso/zest-vm.local.toml`, `~/.ssh/greatlem0n-zest_ed25519` (+ `.pub`)
- Modify: `.gitignore` (add `iso/*.local.toml`)
- Modify: `Justfile` (`[group('Zest')]`: `zest-vm-disk`, `zest-vm-create`, `zest-vm-destroy`)
- Modify: `docs/silverblue-migration-plan.md`, memory `plan-silverblue-migration.md` and its AGENTS.md mirror (Step 8)

**Interfaces:**
- Consumes: `localhost/greatlem0n-os:zest` from Tasks 2–4, and the existing private recipe `_build-bib target_image tag type config`.
- Produces:
  - `just zest-vm-disk` → `_build-bib localhost/greatlem0n-os zest qcow2 iso/zest-vm.local.toml` (fails early with a clear message if the local file is missing). Output: `output/qcow2/disk.qcow2`.
  - `just zest-vm-create` → copies the disk to `/var/lib/libvirt/images/greatlem0n-zest.qcow2`, then `virt-install --connect qemu:///system --name greatlem0n-zest --memory 8192 --vcpus 4 --cpu host-passthrough --osinfo fedora-unknown --import --disk /var/lib/libvirt/images/greatlem0n-zest.qcow2,bus=virtio --network network=default,model=virtio,mac=52:54:00:6e:78:45 --boot firmware=efi,firmware.feature0.name=secure-boot,firmware.feature0.enabled=yes,firmware.feature1.name=enrolled-keys,firmware.feature1.enabled=yes --tpm backend.type=emulator,model=tpm-crb --graphics spice --video virtio --autostart --noautoconsole`
  - `just zest-vm-destroy` → `virsh destroy` (ignore "not running") and `virsh undefine greatlem0n-zest --nvram --remove-all-storage`. Used to rebuild the VM from a fresh disk until CI publishes `:zest`.
  - Local config contents: one `[[customizations.user]]` (`name = "isaiahaguilera"`, `password` = SHA-512 hash, `key` = the new public key, `groups = ["wheel"]`) and one `[[customizations.filesystem]]` (`mountpoint = "/"`, `minsize = "60 GiB"`). The `.example` has the same shape with placeholders.

- [ ] **Step 1: Template, gitignore, recipes.** Write the three files above and the recipes. Verify: `just --list` shows the three recipes; `git check-ignore iso/zest-vm.local.toml` prints the path.
- [ ] **Step 2 (maintainer): Local secrets.** `ssh-keygen -t ed25519 -f ~/.ssh/greatlem0n-zest_ed25519 -C greatlem0n-zest`; `openssl passwd -6` (choose the VM login password, used at the GDM login screen); copy `iso/zest-vm.toml.example` to `iso/zest-vm.local.toml` and fill in both.
- [ ] **Step 3 (maintainer): Build the disk.** `just zest-vm-disk` (needs sudo and a terminal). Expected: `output/qcow2/disk.qcow2` exists.
- [ ] **Step 4: Reserve the IP.** `sudo virsh net-update default add ip-dhcp-host "<host mac='52:54:00:6e:78:45' name='greatlem0n-zest' ip='192.168.122.45'/>" --live --config`. Expected: `sudo virsh net-dumpxml default` shows the entry.
- [ ] **Step 5: Create and boot.** `just zest-vm-create`. Expected: `sudo virsh list` shows `greatlem0n-zest` running; `sudo virsh dominfo greatlem0n-zest` shows `Autostart: enable`.
- [ ] **Step 6: Prove it from inside.** `ssh -i ~/.ssh/greatlem0n-zest_ed25519 isaiahaguilera@192.168.122.45` (give it a minute after boot), then run and check:
  - `mokutil --sb-state` → `SecureBoot enabled`
  - `sudo bootc status` → booted image `localhost/greatlem0n-os:zest`
  - `rpm -q --qf '%{VENDOR}\n' mesa-dri-drivers` → `negativo17.org`
  - `systemctl is-active sshd smartd` → `active` twice
  - `flatpak remotes --system` → `flathub` listed
  - `fastfetch` → runs with its stock layout and Fedora logo
  - `systemctl list-unit-files '*preinstall*'` and `flatpak list --app | wc -l` → **record** whether first-boot Flatpaks installed (Review Focus 2). Not fixed in this plan.
- [ ] **Step 7 (maintainer): Look at it.** In virt-manager (inside your RDP session to the host), open `greatlem0n-zest`. Expected: the GDM login screen; logging in with the VM password gives a working GNOME desktop.
- [ ] **Step 8: Docs and memory.** `docs/silverblue-migration-plan.md`: Status line → milestone 1 done; VM section gets the three recipes, the local config file, the reserved IP, and the Step 6 Flatpak finding. Memory `plan-silverblue-migration.md` and its AGENTS.md mirror: milestone 1 done, VM name and IP.
- [ ] **Step 9: Commit** (after the maintainer confirms): `feat: add recipes to build and run the zest image as a libvirt VM`

### Task 6: Remove unused template leftovers (independent; can run any time)

No build uses these files, so neither image changes. The CI-related leftovers (`build-disk.yml`, `iso/rclone/`, `iso/iso.toml`, the artifacthub labels in `build.yml`, unused Justfile recipes) wait for the CI phase, because they involve workflow files.

**Files:**
- Delete: `Containerfile.experimental`, `build/examples/`, `build/00-run-all.sh`, `artifacthub-repo.yml`, `.github/SETUP_CHECKLIST.md`
- Modify: `.github/renovate.json5` (remove the "Ignore Containerfile.experimental" rule), `build/README.md` (remove the `examples/` and `00-run-all.sh` sections), `Containerfile` (remove the template comment blocks "PROJECT NAME CONFIGURATION" and "Other possible base images"; no instruction changes), `AGENTS.md` and `README.md` (any mention of the deleted files)

- [ ] **Step 1: Delete and edit** as listed under Files.
- [ ] **Step 2: Verify nothing still points at them:** `grep -rn -E 'Containerfile.experimental|00-run-all|build/examples|artifacthub-repo|SETUP_CHECKLIST' --exclude-dir=.git --exclude-dir=docs .` prints nothing; the Renovate validator command from Task 2 Step 7 passes; `git diff Containerfile` shows only comment lines removed.
- [ ] **Step 3: Commit** (after the maintainer confirms): `chore: remove unused template files`
- [ ] **Step 4: Push** all milestone commits (after the maintainer confirms). `git pull --rebase` first if Renovate has moved `main`. If Task 6 is skipped, push after Task 5 instead.

---

## After This Plan (separate plans, in this order)

1. **Bluefin inventory and review** (`docs/bluefin-inventory.md`): research, with the maintainer approving each decision.
2. **Fill in the image** from the approved inventory. **First item: RDP into the VM** (system GNOME Remote Desktop with GDM login, TLS certificate, credentials). It's the riskiest piece that depends on the image, and the maintainer's main way of using the machine. Test it **without** the polkit and udev rules parked in `system_files/bluefin/`; move back to `shared/` only the parts the test proves are needed (the udev rule's `block` and `input` lines give `wheel` raw disk and keystroke access without sudo, so those need a specific reason).
3. **CI for `:zest`** (`build-zest.yml`, signing with the existing key and verify step, `paths-ignore` so zest-only changes stop rebuilding `:stable`, and the CI-side template cleanup; needs `gh auth refresh -s workflow`).
4. **Live in the VM:** Tailscale (package + `tailscale up`), a Guacamole connection, the maintainer's SSH keys, a few weeks of daily use. Containers aren't retested: the host already runs Fedora 45 with the same Podman, so quadlets behave the same.
5. **Make it official:** when `Containerfile.zest` becomes `Containerfile`, delete `system_files/bluefin/` and `build/bluefin/`.
