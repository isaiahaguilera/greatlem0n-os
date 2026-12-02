# `:next` Image Skeleton and Test VM Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A `greatlem0n-os:next` image built locally from vanilla Fedora Silverblue 45 with negativo17 codecs, booting as a libvirt VM on the mini PC, checked from virt-manager's console and over SSH.

**Architecture:** `Containerfile.next` starts from `quay.io/fedora/fedora-silverblue:45` and runs `build/next/build.sh`. That script runs the next-only scripts in `build/next/` (what `ublue-os/main` used to provide) around the existing shared scripts (`02`, `03`, `04`, `11`, `12`, `13`), which stay untouched. A self-check script (`build/next/99-checks.sh`) runs at the end of every build and fails it if anything the image promises is missing; it's the test suite for this plan. `bootc-image-builder` turns the local image into a qcow2 disk, and `virt-install` imports it as a system VM.

**Tech Stack:** bootc, Podman, dnf5, negativo17 `fedora-multimedia`, bootc-image-builder, libvirt/QEMU/KVM (`virt-install`, `virsh`, virt-manager), just.

**Spec:** [`docs/silverblue-migration-plan.md`](../../silverblue-migration-plan.md) (phase 2 "Skeleton"). Order agreed 2026-12-01: get the image solid first; remote access (RDP into the VM, Tailscale, Guacamole) comes later. See "After This Plan" at the end.

## Global Constraints

- Base image: `quay.io/fedora/fedora-silverblue:45@sha256:2aba9e4ed881cb73ecfdd946350f54311f2c887ad0c9b224ca2b7334fd4d22df` (`45.20261201.0`, kernel `7.3.6-300.fc45`). Renovate bumps the digest afterwards.
- Local image name: `localhost/greatlem0n-os:next`. This plan **never pushes** `:next`, **never touches** `:stable`, and **doesn't edit `.github/workflows/`** (that needs `gh auth refresh -s workflow` and belongs to the CI phase).
- **Shared files are read-only in this plan:** `Containerfile`, `build/0*.sh`, `build/1*.sh`, `system_files/shared/`, `custom/`. Next-only work goes in `build/next/` and `system_files/next/`.
- Build rules (AGENTS.md): `dnf5` only, always `-y`. Third-party repo files are removed after install (same as `11-vscode.sh`). COPRs go through `copr_install_isolated`. Scripts start `#!/usr/bin/bash` + `set -eoux pipefail`, follow the existing header-comment style, and are executable.
- Codecs copy `ublue-os/main` (`build_files/install.sh`, read 2026-12-01): negativo17 repo at priority 90, and `distro-sync` of exactly this override list: `intel-gmmlib intel-mediasdk intel-vpl-gpu-rt libheif libva libva-intel-media-driver mesa-dri-drivers mesa-filesystem mesa-libEGL mesa-libGL mesa-libgbm mesa-va-drivers mesa-vulkan-drivers`.
- VM: name `greatlem0n-next`, 8 GiB RAM, 4 vCPUs, `host-passthrough` CPU, UEFI **Secure Boot with Microsoft keys enrolled**, emulated TPM 2.0, libvirt `default` NAT network, reserved IP `192.168.122.45`, starts with the host.
- **Secrets never enter git:** the VM password hash and keys live only in `iso/next-vm.local.toml` (gitignored).
- Every commit: Conventional Commits; `shellcheck` on changed `.sh`; `just --list` if the Justfile changed; README/AGENTS.md updated where the rules require it; footer `Co-Authored-By: <running model> <noreply@anthropic.com>` + `Claude-Session: <link>`. **The maintainer confirms before each commit and before the single push at the end.**
- Steps marked **(maintainer)** need an interactive terminal, a browser, or a password; Claude prepares the exact command and the maintainer runs it (or types `! <command>`).

## Review Focus

1. **Hardware video codecs can't be tested in the VM.** The VM's virtio GPU has no H.264/HEVC engine, so `vainfo` there proves nothing. The test is the RPM vendor check (`negativo17.org`) in Task 2. Real `vainfo` `EncSlice` lines are checked on the host after the switch (phase 6), not here.
2. **First-boot Flatpaks may not install on vanilla Silverblue.** Bluefin runs the preinstall for us; Fedora may not. Task 4 Step 6 checks this and records the answer for the inventory, without fixing it here.
3. **Shared scripts can change under `:next`.** A future edit to `02`/`04` for `:stable` can break the next image silently. `99-checks.sh` runs every build so that shows up as a failed build (Task 1).
4. **Leftover third-party repo files** would make later `dnf5` runs pull from repos nobody meant to keep. Every task that adds a repo also adds a `forbid_file` check for it.
5. **Host services that only Bluefin provided.** The host runs services vanilla Silverblue lacks (checked 2026-12-01): fail2ban (shared `04`), Tailscale (later plan), smartmontools (kept: Task 3 checks `smartd` is enabled), input-remapper and ZFS (both dropped by the maintainer). Anything missed here would silently stop after the host switch.

Known and accepted for now: every commit to `main` also rebuilds `:stable` (`build.yml` doesn't ignore `Containerfile.next` / `build/next/**`). It's harmless and gets fixed in the CI phase.

---

### Task 1: Skeleton image that builds and checks itself

**Files:**
- Create: `Containerfile.next`
- Create: `build/next/build.sh`
- Create: `build/next/99-checks.sh`
- Modify: `Justfile` (new `build-next` recipe in a new `[group('Next')]`)
- Modify: `.github/renovate.json5` (add `Containerfile.next` to the "Auto-merge digest updates for base image" rule's `matchFileNames`)
- Modify: `AGENTS.md` (repo tree: `Containerfile.next`, `build/next/`, `system_files/next/`), `README.md` (one short "Experimental `:next` image" note under the intro, pointing to the plan doc)

**Interfaces:**
- Produces: `build/next/99-checks.sh` with helpers `require_pkg PKG...`, `forbid_pkg PKG...`, `require_vendor VENDOR PKG...`, `require_enabled UNIT...`, `require_disabled UNIT...`, `require_file PATH...`, `forbid_file PATH...`. Each helper records failures instead of exiting. The script prints every failure and exits 1 at the end if there were any. Later tasks append checks under a `# --- Task N: <name> ---` comment.
- Produces: `build/next/build.sh`, which runs, in order: copy `/ctx/system_files/next/` onto `/` if it exists; seed `/etc/containers/policy.json` from `/usr/share/containers/policy.json` if missing (vanilla F45 has no `/etc` copy, and `03` edits that file); the next-only `build/next/[1-8]*.sh` in numeric order; the shared scripts `02 03 04 11 12 13`; `build/next/9[0-8]*.sh`; then `99-checks.sh`.
- Produces: `just build-next` → `podman build --pull=newer -f Containerfile.next -t localhost/greatlem0n-os:next .`

- [ ] **Step 1: Write the checks first.** Create `build/next/99-checks.sh` with the helpers and this Task 1 block:
  - `require_pkg gdm gnome-shell gnome-remote-desktop openssh-server zsh fish tmux keychain git stow rclone fail2ban gparted ghostty libvirt-daemon-kvm libvirt-daemon-config-network qemu-kvm virt-install code cloudflared claude-desktop`
  - `forbid_pkg firefox`
  - `require_enabled sshd.service podman.socket`
  - `require_file /etc/pki/containers/greatlem0n-os.pub /etc/ssh/sshd_config.d/50-security.conf /etc/polkit-1/rules.d/90-remote-desktop-permissions.rules`
  - `forbid_file /etc/yum.repos.d/vscode.repo /etc/yum.repos.d/cloudflared.repo /etc/yum.repos.d/claude-desktop.repo`
  - Policy check: `jq -e '.transports.docker["ghcr.io/isaiahaguilera/greatlem0n-os"][0].type == "sigstoreSigned"' /etc/containers/policy.json`, recorded as a failure if it isn't true.
- [ ] **Step 2: Wire only the checks.** Create `Containerfile.next` (same `ctx` stage and `RUN --mount` block as `Containerfile`, the pinned base from Global Constraints, `RUN bootc container lint` last) and `build/next/build.sh` with the policy seeding and `99-checks.sh` only. Add the `build-next` recipe.
- [ ] **Step 3: Run it and watch it fail.** `just build-next`. Expected: the build fails in `99-checks.sh`, listing missing packages (zsh, ghostty, code, …), firefox present, and the policy check failing.
- [ ] **Step 4: Wire the rest of `build.sh`** in the order in Interfaces (the next-only globs match nothing yet).
- [ ] **Step 5: Run it and watch it pass.** `just build-next`. Expected: `99-checks.sh` prints no failures, `bootc container lint` passes, the image `localhost/greatlem0n-os:next` exists. If lint fails, stop and report the lint output; don't work around it.
- [ ] **Step 6: Renovate + docs.** Make the Renovate, AGENTS.md and README edits listed under Files.
- [ ] **Step 7: Verify.** `shellcheck build/next/*.sh`; `just --list`; `podman run --rm -v "$PWD":/repo:Z -w /repo ghcr.io/renovatebot/renovate:latest renovate-config-validator .github/renovate.json5` (the image is already on the host). Expected: no shellcheck output, recipes listed, `Config validated successfully`.
- [ ] **Step 8: Commit** (after the maintainer confirms): `feat: add Containerfile.next skeleton on vanilla Silverblue 45`

### Task 2: Foundation — negativo17 codecs and Flathub (copied from `ublue-os/main`)

**Files:**
- Create: `build/next/10-foundation.sh`
- Create: `build/next/90-cleanup.sh`
- Create: `system_files/next/usr/lib/systemd/system/flatpak-add-flathub-repos.service` (copy of `ublue-os/main`'s `sys_files/.../flatpak-add-flathub-repos.service`, with the condition file renamed to `/var/lib/flatpak/.greatlem0n-initialized`)
- Modify: `build/next/99-checks.sh` (Task 2 block)
- Modify: `README.md` (the `:next` note gains "codecs from negativo17, Flathub")

**Interfaces:**
- Consumes: `99-checks.sh` helpers and the `build.sh` ordering from Task 1 (`10-*` runs before the shared scripts, `90-*` after).
- Produces: during the build the repo file `/etc/yum.repos.d/negativo17-fedora-multimedia.repo` (repo id `fedora-multimedia`, `priority=90`) exists, so every later install in the same build prefers negativo17. `90-cleanup.sh` deletes it.

- [ ] **Step 1: Add the Task 2 checks:**
  - `require_vendor negativo17.org mesa-dri-drivers mesa-vulkan-drivers libva ffmpeg ffmpeg-libs libavcodec libfdk-aac x264-libs x265-libs`
  - `require_pkg ffmpegthumbnailer heif-pixbuf-loader libheif libva-utils pipewire-libs-extra fdk-aac`
  - `forbid_pkg ffmpeg-free libavcodec-free fedora-flathub-remote fedora-third-party gnome-software-rpm-ostree`
  - `require_file /etc/flatpak/remotes.d/flathub.flatpakrepo /usr/lib/systemd/system/flatpak-add-flathub-repos.service`
  - `require_enabled flatpak-add-flathub-repos.service`, `require_disabled flatpak-add-fedora-repos.service`
  - `forbid_file /etc/yum.repos.d/negativo17-fedora-multimedia.repo`
- [ ] **Step 2: Run and watch it fail.** `just build-next`. Expected: failures for the vendor checks (`Fedora Project` instead of `negativo17.org`), the missing ffmpeg packages, the present `ffmpeg-free`/`fedora-flathub-remote`, and the missing Flathub files.
- [ ] **Step 3: Write `10-foundation.sh`:** `curl -fsSL https://negativo17.org/repos/fedora-multimedia.repo -o /etc/yum.repos.d/negativo17-fedora-multimedia.repo`; add `priority=90` under the `[fedora-multimedia]` section with `sed`; `dnf5 -y distro-sync --skip-unavailable --repo=fedora-multimedia <override list from Global Constraints>`; `dnf5 -y install --allowerasing ffmpeg ffmpeg-libs libavcodec libfdk-aac fdk-aac ffmpegthumbnailer heif-pixbuf-loader libheif libva-utils pipewire-libs-extra`; `dnf5 -y remove fedora-flathub-remote fedora-third-party gnome-software-rpm-ostree`; download `https://dl.flathub.org/repo/flathub.flatpakrepo` to `/etc/flatpak/remotes.d/flathub.flatpakrepo`; `systemctl enable flatpak-add-flathub-repos.service`; `systemctl disable flatpak-add-fedora-repos.service`.
- [ ] **Step 4: Write `90-cleanup.sh`:** `rm -f /etc/yum.repos.d/negativo17-fedora-multimedia.repo`.
- [ ] **Step 5: Run and watch it pass.** `just build-next`. Expected: no check failures, lint passes.
- [ ] **Step 6: Verify:** `shellcheck build/next/*.sh`.
- [ ] **Step 7: Commit** (after the maintainer confirms): `feat: add negativo17 codecs and Flathub to the next image`

### Task 3: Tools kept from Bluefin — distrobox, just, smartmontools

**Files:**
- Create: `build/next/20-tools.sh`
- Modify: `build/next/99-checks.sh` (Task 3 block), `README.md` (`:next` note gains distrobox, just, smartmontools)

**Interfaces:**
- Consumes: Task 1 helpers.

- [ ] **Step 1: Add checks:** `require_pkg distrobox just smartmontools`, `require_enabled smartd.service`.
- [ ] **Step 2: Run and watch it fail.** `just build-next`. Expected: only the Task 3 failures (three packages, the service).
- [ ] **Step 3: Write `20-tools.sh`:** `dnf5 -y install distrobox just smartmontools` (Fedora repos; the maintainer's "keep" items, plain `just` instead of `ujust`, drive health monitoring for the data SSD); `systemctl enable smartd.service`.
- [ ] **Step 4: Run and watch it pass.** `just build-next`.
- [ ] **Step 5: Verify:** `shellcheck build/next/*.sh`.
- [ ] **Step 6: Commit** (after the maintainer confirms): `feat: add distrobox, just and smartmontools to the next image`

### Task 4: Boot the image as a libvirt VM

**Prerequisite:** the host runs an image with `libvirt-daemon-config-network` (commit `51bae0f` or later). Check: `sudo virsh net-list --all` shows `default` **active** and **autostart yes**. If not: `sudo bootc upgrade`, reboot, recheck.

**Files:**
- Create: `iso/next-vm.toml.example` (committed template)
- Create (local only, never committed): `iso/next-vm.local.toml`, `~/.ssh/greatlem0n-next_ed25519` (+ `.pub`)
- Modify: `.gitignore` (add `iso/*.local.toml`)
- Modify: `Justfile` (`[group('Next')]`: `next-vm-disk`, `next-vm-create`, `next-vm-destroy`)
- Modify: `docs/silverblue-migration-plan.md` (VM section: the three recipes and the local config file)

**Interfaces:**
- Consumes: `localhost/greatlem0n-os:next` from Tasks 1–3, and the existing private recipe `_build-bib target_image tag type config`.
- Produces:
  - `just next-vm-disk` → `_build-bib localhost/greatlem0n-os next qcow2 iso/next-vm.local.toml` (fails early with a clear message if the local file is missing). Output: `output/qcow2/disk.qcow2`.
  - `just next-vm-create` → copies the disk to `/var/lib/libvirt/images/greatlem0n-next.qcow2`, then `virt-install --connect qemu:///system --name greatlem0n-next --memory 8192 --vcpus 4 --cpu host-passthrough --osinfo fedora-unknown --import --disk /var/lib/libvirt/images/greatlem0n-next.qcow2,bus=virtio --network network=default,model=virtio,mac=52:54:00:6e:78:45 --boot firmware=efi,firmware.feature0.name=secure-boot,firmware.feature0.enabled=yes,firmware.feature1.name=enrolled-keys,firmware.feature1.enabled=yes --tpm backend.type=emulator,model=tpm-crb --graphics spice --video virtio --autostart --noautoconsole`
  - `just next-vm-destroy` → `virsh destroy` (ignore "not running") and `virsh undefine greatlem0n-next --nvram --remove-all-storage`. Used to rebuild the VM from a fresh disk until CI publishes `:next`.
  - Local config contents: one `[[customizations.user]]` (`name = "isaiahaguilera"`, `password` = SHA-512 hash, `key` = the new public key, `groups = ["wheel"]`) and one `[[customizations.filesystem]]` (`mountpoint = "/"`, `minsize = "60 GiB"`). The `.example` has the same shape with placeholders.

- [ ] **Step 1: Template, gitignore, recipes.** Write the three files above and the recipes. Verify: `just --list` shows the three recipes; `git check-ignore iso/next-vm.local.toml` prints the path.
- [ ] **Step 2 (maintainer): Local secrets.** `ssh-keygen -t ed25519 -f ~/.ssh/greatlem0n-next_ed25519 -C greatlem0n-next`; `openssl passwd -6` (choose the VM login password, used at the GDM login screen); copy `iso/next-vm.toml.example` to `iso/next-vm.local.toml` and fill in both.
- [ ] **Step 3 (maintainer): Build the disk.** `just next-vm-disk` (needs sudo and a terminal). Expected: `output/qcow2/disk.qcow2` exists.
- [ ] **Step 4: Reserve the IP.** `sudo virsh net-update default add ip-dhcp-host "<host mac='52:54:00:6e:78:45' name='greatlem0n-next' ip='192.168.122.45'/>" --live --config`. Expected: `sudo virsh net-dumpxml default` shows the entry.
- [ ] **Step 5: Create and boot.** `just next-vm-create`. Expected: `sudo virsh list` shows `greatlem0n-next` running; `sudo virsh dominfo greatlem0n-next` shows `Autostart: enable`.
- [ ] **Step 6: Prove it from inside.** `ssh -i ~/.ssh/greatlem0n-next_ed25519 isaiahaguilera@192.168.122.45` (give it a minute after boot), then run and check:
  - `mokutil --sb-state` → `SecureBoot enabled`
  - `sudo bootc status` → booted image `localhost/greatlem0n-os:next`
  - `rpm -q --qf '%{VENDOR}\n' mesa-dri-drivers` → `negativo17.org`
  - `systemctl is-active sshd smartd` → `active` twice
  - `flatpak remotes --system` → `flathub` listed
  - `systemctl list-unit-files '*preinstall*'` and `flatpak list --app | wc -l` → **record** whether first-boot Flatpaks installed (Review Focus 2). Not fixed in this plan.
- [ ] **Step 7 (maintainer): Look at it.** In virt-manager (inside your RDP session to the host), open `greatlem0n-next`. Expected: the GDM login screen; logging in with the VM password gives a working GNOME desktop.
- [ ] **Step 8: Docs and memory.** `docs/silverblue-migration-plan.md`: Status line → milestone 1 done; VM section gets the three recipes, the local config file, the reserved IP, and the Step 6 Flatpak finding. Memory `plan-silverblue-migration.md` and its AGENTS.md mirror: milestone 1 done, VM name and IP.
- [ ] **Step 9: Commit** (after the maintainer confirms): `feat: add recipes to build and run the next image as a libvirt VM`
- [ ] **Step 10: Push** all milestone commits (after the maintainer confirms). `git pull --rebase` first if Renovate has moved `main`.

---

## After This Plan (separate plans, in this order)

1. **Bluefin inventory and review** (`docs/bluefin-inventory.md`): research, with the maintainer approving each decision.
2. **Fill in the image** from the approved inventory. **First item: RDP into the VM** (system GNOME Remote Desktop with GDM login, TLS certificate, credentials). It's the riskiest piece that depends on the image, and the maintainer's main way of using the machine.
3. **CI for `:next`** (`build-next.yml`, signing, `paths-ignore` for `:stable`; needs `gh auth refresh -s workflow`).
4. **Live in the VM:** Tailscale (`tailscale up`), a Guacamole connection, the maintainer's SSH keys, a few weeks of daily use. Containers aren't retested: the host already runs Fedora 45 with the same Podman, so quadlets behave the same.
