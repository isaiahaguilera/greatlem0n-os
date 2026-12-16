# Make zest Official Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make zest the repo's only image, published as `:stable`:
- delete the Bluefin build;
- fold the zest/shared folders together;
- do the queued cleanups;
- later, move the VM and the PC to `:stable`.

**Architecture:** Step 1 (Tasks 1 to 7) is one round of repo changes, pushed
together once a full local build passes. The repo's only workflow then
publishes each image as both `:stable` and `:zest`, so no machine changes tag.
Step 2 (Task 8) switches the VM and then the PC to `:stable`. It only runs on
the maintainer's separate go.

**Tech Stack:** Containerfile/buildah, bash build scripts, `just`, GitHub
Actions, Renovate, bootc/ostree, libvirt/QEMU.

**Spec:** [docs/superpowers/specs/2026-12-16-make-zest-official-design.md](../specs/2026-12-16-make-zest-official-design.md)

## Global Constraints

**Kept as they are:**
- The image name stays `greatlem0n-os`.
- The command stays `zest` (`/usr/bin/zest`), and its recipes live in
  `custom/zest/`.
- The VM stays `greatlem0n-zest` at `192.168.122.45`, and its recipes stay
  `zest-vm-*`.
- Stay on Fedora 45. Claude Desktop stays an RPM.

**CI:**
- The required GitHub check is the job named exactly **`Build and push image`**.
- Tags: `stable`, `stable.YYYYMMDD` and `YYYYMMDD`, plus `zest` and
  `zest.YYYYMMDD` until Task 8.
- No daily schedule.

**Never:**
- Push without the maintainer's OK, and run `git pull --rebase` first.
- Read `iso/zest-vm.local.toml` (even with grep, so exclude `iso/*.local.toml`
  from every search), root-only secret files, or token values.
- Run `just zest-vm-update`. Update the VM with
  `ssh -i ~/.ssh/greatlem0n-zest_ed25519 isaiahaguilera@192.168.122.45 'sudo -n bootc upgrade'`
  plus a reboot. The maintainer must `ssh-add` the key first.
- Rewrite history docs: `docs/bluefin-inventory.md`,
  `docs/next-base-image.md`, `docs/silverblue-migration-plan.md` (except its
  status notes), `docs/superpowers/**`, `docs/proton-apps-plan.md` and
  `docs/ai-integration-research.md`.

**Always:**
- Every moved or edited file keeps a header comment (what it is, where it's
  installed, what wires it up), with its new paths.
- Use `git mv` for moves.
- Commit each task without asking once its checks pass. Use conventional
  commit titles and the attribution lines from CLAUDE.md.

## Review Focus

1. **A required check that never reports.** A Renovate PR that only touches a
   workflow or `renovate.json5` must still run "Build and push image", or
   auto-merge waits forever. Pinned by Task 3, step 1 (PR trigger has no paths
   filter).
2. **Build-script order changes when the folders merge.** `build/[1-3]*.sh`
   would now also catch `11`, `12` and `13`, and run them before `04`. Pinned
   by Task 2, step 1 (explicit script lists, in today's order).
3. **A former `shared` file overwriting a Fedora file.** It slipped past the
   collision check before. Pinned by Task 5 (the full build runs the check over
   all of `system_files/`).
4. **The slimmed VM packages can't run the existing VM** (spice, virtio-vga,
   USB redirect, ich9 sound, TPM, Secure Boot firmware). Pinned by Task 4,
   step 1 (99-checks asks QEMU for each device), and for real by Task 7,
   step 6 (VM start on the PC).
5. **A push reaching the PC before it's checked.** Every image push lands in
   the PC's 04:00 staged update. Pinned by Task 7, step 5 (VM checked before the
   PC reboots).

---

## File Structure (after Step 1)

```
Containerfile                 # was Containerfile.zest (the Bluefin one is deleted)
build/build.sh                # was build/zest/build.sh; phases list scripts explicitly
build/02-system-config.sh     # builds /usr/bin/zest from custom/zest/*.just (all of it)
build/04-packages.sh          # slimmed VM packages (Task 4)
build/10…99-*.sh              # from build/zest/ (45-zest-recipes.sh deleted, merged into 02)
build/11/12/13-*.sh, copr-helpers.sh   # unchanged
build/tests/update-check.sh   # was build/zest/tests/
system_files/                 # zest/ + shared/ merged (bluefin/ deleted)
custom/zest/*.just            # zest-only/*.just merged in; one system.just
custom/flatpaks/              # unchanged
.github/workflows/build.yml   # was build-zest.yml (the Bluefin build.yml is deleted)
.github/scripts/rechunk.sh    # was rechunk-zest.sh
```

**Deleted:**
- `Containerfile` (Bluefin), `build/build.sh` (Bluefin), `build/bluefin/`,
  `build/03-patch-containers-policy.sh`, `build/zest/45-zest-recipes.sh`;
- `system_files/bluefin/`,
  `system_files/shared/usr/lib/bootc/kargs.d/10-sata-max-performance.toml`;
- `custom/brew/`, `build/validate-brewfiles.sh`,
  `.github/workflows/validate-brewfiles.yml`;
- the Brewfile hook in `.pre-commit-config.yaml`;
- in the Justfile: `audit-brew-dump` and the old `build` recipe.

**Stale-path check** (used by several tasks; run from the repo root):

```bash
git grep -nE 'build/zest|system_files/(zest|shared|bluefin)|zest-only|Containerfile\.zest|build-zest|rechunk-zest|45-zest-recipes|custom/brew|validate-brewfiles|build/bluefin|03-patch-containers|10-sata-max-performance' \
  -- . ':!docs' ':!iso/*.local.toml'
```

When Step 1 is done this prints nothing. `AGENTS.md` and the READMEs are
cleared in Task 6.

---

### Task 1: Delete the Bluefin-only files

**Files:**
- Delete: `Containerfile`, `build/build.sh`, `build/bluefin/`,
  `build/03-patch-containers-policy.sh`, `system_files/bluefin/`,
  `custom/brew/`, `build/validate-brewfiles.sh`,
  `.github/workflows/validate-brewfiles.yml`,
  `system_files/shared/usr/lib/bootc/kargs.d/10-sata-max-performance.toml`
- Modify:
  - `.pre-commit-config.yaml`: remove the `validate-brewfiles` hook.
  - `Justfile`: remove `audit-brew-dump` and the old `build` recipe.
  - `build/zest/99-checks.sh`: remove the block "Nothing from
    system_files/bluefin/ or build/bluefin/ came along" (the `forbid_file`
    list at about line 133). It only guarded against Bluefin files the repo
    no longer has, and it would block a future `/usr/share/greatlem0n-os/`.

**Interfaces:**
- Produces: the `Containerfile` name is free for Task 2. The Justfile has no
  `build` recipe until Task 2 adds it.

- [ ] **Step 1: Write the check, and see it fail**

```bash
for p in build/bluefin system_files/bluefin custom/brew build/validate-brewfiles.sh \
  .github/workflows/validate-brewfiles.yml build/03-patch-containers-policy.sh \
  system_files/shared/usr/lib/bootc/kargs.d/10-sata-max-performance.toml; do
  test ! -e "$p" || echo "STILL THERE: $p"; done
grep -q validate-brewfiles .pre-commit-config.yaml && echo "STILL THERE: pre-commit hook"
grep -qE '^audit-brew-dump' Justfile && echo "STILL THERE: audit-brew-dump"
grep -q 'Nothing from system_files/bluefin' build/zest/99-checks.sh && echo "STILL THERE: bluefin guard"
```

Expected: one `STILL THERE` line per item (10 lines).

- [ ] **Step 2: Delete them**

Use `git rm -r` for the files. Edit `.pre-commit-config.yaml` and `Justfile`
by hand, and keep the comments around the edits accurate. Don't delete
`Containerfile` yet; Task 2 replaces it with `git rm Containerfile && git mv
Containerfile.zest Containerfile` in one go.

- [ ] **Step 3: Run the check again**

Expected: no output.

`python3 -c 'import yaml,sys; yaml.safe_load(open(".pre-commit-config.yaml"))'`
must exit 0, and `just --summary` must list recipes without errors.

- [ ] **Step 4: Commit**

```bash
git commit -m "chore: delete the Bluefin-only build, Brewfiles and SATA setting"
```

---

### Task 2: Fold the folders together

**Files:**
- `git rm Containerfile` and `git mv Containerfile.zest Containerfile`
- Move everything under `build/zest/` into `build/`, including `tests/` and
  `build.sh`.
- Move `system_files/zest/*` and `system_files/shared/*` into
  `system_files/`.
- Merge `custom/zest/zest-only/*.just` into `custom/zest/`:
  - `updates.just` moves;
  - the two `system.just` files become one;
  - remove the `zest-only/` folder.
- `git rm build/zest/45-zest-recipes.sh`
- Modify:
  - `build/build.sh`, `build/02-system-config.sh` and `build/99-checks.sh`;
  - `build/tests/update-check.sh` and `Containerfile`;
  - `Justfile`;
  - `.github/workflows/validate-flatpaks.yml` and `validate-justfiles.yml`;
  - `.github/renovate.json5` (the build-script regex);
  - every header comment that names an old path.

**Interfaces:**
- Consumes: Task 1's free `Containerfile` name.
- Produces for Task 3: `Containerfile` and `build/build.sh` with phases
  `packages`, `config` and `check`.
- Produces for Tasks 5 and 7: `just build`, which builds
  `localhost/greatlem0n-os:stable` and removes the previous build's image.
- Produces for Task 7: the `zest-vm-*` recipes use
  `localhost/greatlem0n-os:stable`.

- [ ] **Step 1: Write the checks, and see them fail**

```bash
# a) No stale paths outside docs (the File Structure check, without AGENTS.md
#    and READMEs)
git grep -nE 'build/zest|system_files/(zest|shared)|zest-only|Containerfile\.zest|45-zest-recipes' \
  -- . ':!docs' ':!iso/*.local.toml' ':!AGENTS.md' ':!*README.md'
# b) build.sh lists scripts explicitly (no globs), in today's order
grep -nE '\[[0-9]-[0-9]\]\*\.sh' build/build.sh
# c) The zest command is still valid when built from the merged folder
{ printf '[private]\ndefault:\n    @true\n'; cat custom/zest/*.just; } > /tmp/claude-1000/s/234721161889/scratchpad/zest.just \
  && just --justfile /tmp/claude-1000/s/234721161889/scratchpad/zest.just --summary
```

Expected:
- a) prints many lines;
- b) fails, because `build/build.sh` doesn't exist yet;
- c) prints the summary, but without the `zest-only` recipes (for example,
  `updates.just`'s recipes are missing).

- [ ] **Step 2: Move the files**

Use `git mv` for every move. If a target name already exists, stop and
report it. Today there are no collisions (checked 2026-12-16).

- [ ] **Step 3: Rewrite `build/build.sh` with explicit script lists**

Keep today's order exactly.

**`packages`:**
- `10-foundation`, `20-tools`, `22-nerd-font-symbols`, `24-starship`,
  `30-gnome-extensions`, `35-tailscale`;
- then `04-packages`, `11-vscode`, `12-cloudflared`, `13-claude-desktop`,
  `90-cleanup`.

**`config`:**
1. The collision check, over all of `/ctx/system_files/`.
2. `cp -R /ctx/system_files/* /`.
3. `02-system-config`.
4. `40-flatpaks`, `50-hidden-entries`, `60-services`.
5. The schema compile with `--strict`, kept as is.

**`check`:** `99-checks`.

**`02-system-config.sh`:**
- Drop its `system_files/shared` copy, because `build.sh` copies everything
  now.
- Keep building `/usr/bin/zest` from `custom/zest/*.just` (now the whole
  command).

**`99-checks.sh`:** update the paths `/ctx/build/zest/build.sh` and
`/ctx/build/zest/tests/update-check.sh` to `/ctx/build/...`.

- [ ] **Step 4: Update the rest**

**Path references:** replace the old paths in every file the check found:
- `build/zest/` becomes `build/`;
- `system_files/zest/` and `system_files/shared/` become `system_files/`;
- `custom/zest/zest-only/` becomes `custom/zest/`;
- `Containerfile.zest` becomes `Containerfile`.

Reread each header comment so it still reads right. Don't reword anything
else.

**Justfile:**
- `build-zest` becomes `build`. Its body stays the same except
  `-f Containerfile` and `image=localhost/greatlem0n-os:stable`.
- Its `[group('Zest')]` attribute changes to `[group('Build')]`, or whichever
  group the file uses for builds.
- In the `zest-vm-*` recipes, `localhost/greatlem0n-os:zest` becomes
  `localhost/greatlem0n-os:stable`, and "run 'just build-zest'" becomes
  "run 'just build'".

**Workflows and Renovate:**
- The paths in `validate-flatpaks.yml` and `validate-justfiles.yml` follow the
  move.
- Renovate: `'/^build/zest/.+\\.sh$/'` becomes `'/^build/.+\\.sh$/'`.

- [ ] **Step 5: Run the checks again**

Expected:
- a) and b) print nothing;
- c) lists every recipe, including `updates.just`'s, with no duplicate-recipe
  error.

These must also pass:
- `bash -n build/*.sh build/tests/*.sh`
- `shellcheck build/*.sh build/tests/*.sh`, with no new warnings compared with
  before the move
- `just --summary`

Check the regex change in `.github/renovate.json5` by eye. The
`validate-renovate` workflow checks the whole file after the push.

- [ ] **Step 6: Commit**

```bash
git commit -m "refactor: fold the zest and shared folders into one layout"
```

---

### Task 3: One image workflow

**Files:**
- `git rm .github/workflows/build.yml` (Bluefin), then
  `git mv .github/workflows/build-zest.yml .github/workflows/build.yml`
- `git mv .github/scripts/rechunk-zest.sh .github/scripts/rechunk.sh`
- Modify: `.github/workflows/build.yml` and `.github/renovate.json5` (the
  chunkah regex's file name, and the `matchFileNames` that list both
  Containerfiles)

**Interfaces:**
- Consumes: `Containerfile` and `build/build.sh` (Task 2).
- Produces for Task 7: CI publishes signed tags `stable`, `stable.YYYYMMDD`,
  `YYYYMMDD`, `zest` and `zest.YYYYMMDD` with one digest.

- [ ] **Step 1: Write the check, and see it fail**

```bash
f=.github/workflows/build.yml
python3 - "$f" <<'EOF'
import sys, yaml
w = yaml.safe_load(open(sys.argv[1]))
on = w.get(True) or w.get("on")                     # yaml reads "on" as True
assert "schedule" not in on, "no daily schedule"
assert "paths" not in (on["pull_request"] or {}), "PRs must always run the required check"
assert "paths-ignore" in on["push"], "docs-only pushes are skipped"
assert "workflow_dispatch" in on
jobs = w["jobs"]; names = [j.get("name") for j in jobs.values()]
assert "Build and push image" in names, names
assert w["env"]["DEFAULT_TAG"] == "stable"
print("ok")
EOF
grep -q "type=raw,value=zest" "$f" && grep -q "Containerfile\b" "$f" && ! grep -q "Containerfile.zest\|rechunk-zest\|build-zest" "$f" && echo tags-ok
```

Expected: FAIL on the old Bluefin `build.yml`. It has a schedule, or it fails
the `DEFAULT_TAG` assertion. It doesn't print `tags-ok`.

- [ ] **Step 2: Move the files and make the changes**

**Triggers:**
- `pull_request: branches: [main]`, with no paths filter.
- `push: branches: [main]` with the old Bluefin `build.yml`'s `paths-ignore`
  list, verbatim: `**.md`, `.github/renovate.*`,
  `.github/workflows/renovate.yml`, `.github/workflows/validate-*.yml`,
  `.github/workflows/clean.yml`, `LICENSE`, `.gitignore`.
- `workflow_dispatch`.

**Job:** name it `Build and push image`.

**Env:** `DEFAULT_TAG: "stable"`.

**Tags:**
```
type=raw,value=stable
type=raw,value=stable.{{date 'YYYYMMDD'}}
type=raw,value={{date 'YYYYMMDD'}}
type=raw,value=zest
type=raw,value=zest.{{date 'YYYYMMDD'}}
```

Add a comment that the two `zest` lines go in Task 8.

**Other changes:**
- `org.opencontainers.image.source` points at `.../Containerfile`.
- The version label is `stable.{{date 'YYYYMMDD'}}`.
- `-f ./Containerfile`.
- The rechunk step calls `.github/scripts/rechunk.sh`.
- Remove every "zest:" comment that only explained a difference from
  `:stable`. Keep the comments that explain how things work.
- The concurrency group gets a new name, keeping the same queue rule.

**Signing:** keep it exactly as it is. Every tag points at the same digest,
and cosign signs by digest.

**Renovate:**
- The chunkah regex's `'/^\\.github/workflows/build-zest\\.yml$/'` becomes
  `'/^\\.github/workflows/build\\.yml$/'`.
- `matchFileNames: ['Containerfile']`.
- Update the descriptions that name the old files.

- [ ] **Step 3: Run the check again**

Expected: `ok` and `tags-ok`.

`bash -n .github/scripts/rechunk.sh` and `shellcheck .github/scripts/rechunk.sh`
must pass. `grep -rn 'rechunk-zest\|build-zest' .github` must print nothing.

- [ ] **Step 4: Commit**

```bash
git commit -m "ci: build zest as :stable (and :zest for now) from one workflow"
```

---

### Task 4: Slim the VM packages

**Files:**
- Modify: `build/04-packages.sh` and `build/99-checks.sh` (the `require_pkg`
  list at about line 125, plus new checks)

**Interfaces:**
- Consumes: the `require_pkg`, `forbid_pkg`, `require_enabled` and `fail`
  helpers in `build/99-checks.sh`.
- Produces: an image that can still run the VM `greatlem0n-zest`, whose
  devices are: spice graphics with spice audio, virtio-vga video, two
  spicevmc USB redirect devices, ich9 sound, qemu-xhci, a virtio disk, NIC,
  RNG and balloon, a tpm-crb emulator, the itco watchdog, and Secure Boot
  OVMF.

- [ ] **Step 1: Write the checks in `99-checks.sh`, before changing packages**

```bash
# --- VM host packages (slimmed 2026-12-16, plan Task 4) ---
# The VM greatlem0n-zest needs these; the libvirt/QEMU bundles they replace pulled in
# every storage driver (Gluster, Ceph, iSCSI, multipath) and every QEMU UI/audio module.
require_pkg libvirt-daemon-driver-qemu libvirt-daemon-driver-network \
    libvirt-daemon-driver-nodedev libvirt-daemon-driver-nwfilter \
    libvirt-daemon-driver-secret libvirt-daemon-driver-interface \
    libvirt-daemon-driver-storage-core libvirt-daemon-config-network libvirt-client \
    qemu-kvm-core qemu-ui-spice-core qemu-char-spice qemu-audio-spice \
    qemu-device-display-virtio-vga qemu-device-display-virtio-gpu \
    qemu-device-usb-redirect edk2-ovmf swtpm swtpm-tools virt-install git-core
forbid_pkg libvirt-daemon-kvm qemu-kvm libvirt-daemon-driver-storage-gluster \
    libvirt-daemon-driver-storage-rbd libvirt-daemon-driver-storage-iscsi \
    libvirt-daemon-driver-storage-iscsi-direct libvirt-daemon-driver-storage-mpath \
    qemu-ui-gtk qemu-ui-sdl qemu-audio-pa git
# QEMU must still offer every device the VM's XML uses
qemu_devices="$(/usr/libexec/qemu-kvm -device help 2>&1)"
for dev in virtio-vga usb-redir ich9-intel-hda qemu-xhci tpm-crb virtio-rng-pci virtio-balloon-pci; do
    grep -q "\"$dev\"" <<<"$qemu_devices" || fail "qemu-kvm has no $dev device (VM greatlem0n-zest uses it)"
done
```

Remove `libvirt-daemon-kvm` and `qemu-kvm` from the existing `require_pkg`
list at about line 125, and keep `libvirt-daemon-config-network` and
`virt-install` there. If `git` is in that list, change it to `git-core`.

Expected: `bash -n build/99-checks.sh` passes, and `rpm -q
libvirt-daemon-kvm qemu-kvm` on the PC prints both packages. The PC runs
today's package set, so the new `forbid_pkg` line would fail on it. That's
the failing state. The full build in Task 5 is the run that must pass.
Ruling: no separate failing image build, because a build takes long and the
PC already shows the old state.

- [ ] **Step 2: Change `build/04-packages.sh`**

In `FEDORA_PACKAGES`, replace `git`, `libvirt-daemon-kvm` and `qemu-kvm` with
the `require_pkg` list from step 1, keeping `libvirt-daemon-config-network`
and `virt-install`. Put a comment above the list naming the VM devices that
each QEMU module serves.

Leave `stow` alone. It needs Perl anyway, so `git-core` saves less than
planned; mention that in the commit body.

- [ ] **Step 3: Check the package set resolves**

```bash
podman run --rm quay.io/fedora/fedora:45 dnf5 install -y --assumeno <the new list> 2>&1 | tail -5
```

Expected: a transaction summary and no "No match" errors. Note the package
count against today's (`dnf5 install --assumeno libvirt-daemon-kvm qemu-kvm
git …`) for the commit body. Afterwards remove the pulled
`quay.io/fedora/fedora:45` image if it wasn't there before.

- [ ] **Step 4: Commit**

```bash
git commit -m "feat: slim the VM host packages to what greatlem0n-zest uses"
```

---

### Task 5: Full local build

**Files:** fix whatever the build turns up, mainly:
- collision-check hits from former `shared` files: list them in
  `intended_overrides` with a reason comment, or drop the copy if Fedora's
  file is now the same;
- libvirt tmpfiles paths that a dropped package used to own.

**Interfaces:**
- Consumes: Tasks 1 to 4.
- Produces for Task 7: `localhost/greatlem0n-os:stable`, built locally.

- [ ] **Step 1: Build**

```bash
just build 2>&1 | tee /tmp/claude-1000/s/234721161889/scratchpad/build.log | tail -30
```

Expected: `99-checks` ends without failure and `bootc container lint
--fatal-warnings` passes. If it fails, read the log, fix the cause (not the
check), and rebuild. The libvirt `require_tmpfiles` list may fail if a
dropped driver owned one of the folders. If so, check whether the VM needs
that folder before deciding: keep a package, or remove the path from the
check with a comment.

- [ ] **Step 2: Spot-check the built image**

```bash
podman run --rm localhost/greatlem0n-os:stable bash -c \
  'just --justfile /usr/bin/zest --summary; test ! -e /usr/lib/bootc/kargs.d/10-sata-max-performance.toml && echo karg-gone; test -f /etc/pki/containers/greatlem0n-os.pub && echo key-ok'
```

Expected: the summary includes the updates recipes, plus `karg-gone` and
`key-ok`.

- [ ] **Step 3: Commit any fixes**

```bash
git commit -m "fix: <what the build found>"
```

---

### Task 6: Docs for zest alone

**Files:**
- Modify: `AGENTS.md` (rewrite), `README.md`, `build/README.md`,
  `system_files/README.md`, `custom/flatpaks/README.md` and
  `.github/copilot-instructions.md`
- Modify: `docs/silverblue-migration-plan.md` (a status note only)

**Interfaces:** none.

- [ ] **Step 1: Write the checks, and see them fail**

```bash
test "$(wc -l < AGENTS.md)" -lt 400 || echo "AGENTS.md too long: $(wc -l < AGENTS.md)"
for h in 'Working With the Maintainer' 'Standing rules' 'Renovate' 'Data SSD' 'cosign' 'Mirror' ; do
  grep -qi "$h" AGENTS.md || echo "MISSING: $h"; done
git grep -nE 'build/zest|system_files/(zest|shared|bluefin)|zest-only|Containerfile\.zest|build-zest|rechunk-zest|custom/brew|validate-brewfiles|build/bluefin|ublue-os/bluefin' \
  -- AGENTS.md '*README.md' .github/copilot-instructions.md
```

Expected: "too long" (about 1,140 lines), and many stale-path lines.

- [ ] **Step 2: Rewrite**

**What AGENTS.md describes:** zest only, as it works now:
- the layout from "File Structure" above;
- the build phases;
- the `zest` command;
- CI and its tags (including the two-tag period until Task 8);
- updates;
- signing;
- Renovate.

**Keep, shortened, not dropped:**
- "Working With the Maintainer", including the Standing rules;
- the memory-mirror notes;
- the cosign v2 pin;
- the data-SSD NCQ facts;
- the RDP polkit rule;
- Flatpak opt-in;
- FlatPark.

**History:** goes to links pointing at the plan, inventory and specs. Keep
the current style of short dated decision notes. Don't add topic files (the
AI ideas are parked).

**Pronouns:** where text about the maintainer is rewritten, use they/them.

**READMEs:** describe the new layout and the `just build` recipe.

**Migration plan:** add one status line that step 1 is done, with the date
and commit range. Leave Task 8 open.

- [ ] **Step 3: Run the checks again**

Expected: no output.

Also follow every relative link in `AGENTS.md` and the READMEs, and check
that each target exists:

```bash
grep -oE '\]\(([^)#]+)' AGENTS.md README.md build/README.md system_files/README.md | sed -E 's/.*\]\(//' | grep -v '^http' | sort -u | while read l; do test -e "$l" || echo "BROKEN: $l"; done
```

Expected: no `BROKEN` lines. Paths in subfolder READMEs are relative to their
own folder, so check those by hand.

- [ ] **Step 4: Update memory**

Update the memory file `plan-silverblue-migration.md` (step 1 done; Task 8
waits for the maintainer) and its `MEMORY.md` line. Mirror that into
AGENTS.md's status line.

- [ ] **Step 5: Commit**

```bash
git commit -m "docs: rewrite AGENTS.md and READMEs for zest alone"
```

---

### Task 7: Push and check (step 1 ends here)

**Interfaces:**
- Consumes: Tasks 1 to 6 committed.
- Produces: GHCR `:stable` = `:zest` (one signed digest). The VM is updated
  and checked.

- [ ] **Step 1: Run the stale-path check from "File Structure"**

Expected: no output.

- [ ] **Step 2: Ask the maintainer to approve the push**

Show them the commit list (`git log --oneline origin/main..`). Don't go on
without their OK.

- [ ] **Step 3: Push**

```bash
git pull --rebase && git push
```

Expected: the usual bypass notice for "Build and push image".

- [ ] **Step 4: Watch CI**

Use the public API, because `gh` may be locked out until a desktop login:

```bash
curl -fsSL "https://api.github.com/repos/isaiahaguilera/greatlem0n-os/actions/runs?branch=main&per_page=5" | python3 -I -c 'import json,sys; [print(r["name"], r["status"], r["conclusion"], r["head_sha"][:7]) for r in json.load(sys.stdin)["workflow_runs"]]'
```

Expected: `Build and push image` → `completed success` for the new HEAD. No
"Build and push zest image" run, and no Bluefin build.

Then check the tags:

```bash
skopeo inspect docker://ghcr.io/isaiahaguilera/greatlem0n-os:stable --format '{{.Digest}}'
skopeo inspect docker://ghcr.io/isaiahaguilera/greatlem0n-os:zest --format '{{.Digest}}'
cosign verify --key cosign.pub ghcr.io/isaiahaguilera/greatlem0n-os:stable >/dev/null && echo signed
```

Expected: the same digest twice, then `signed`.

- [ ] **Step 5: Update and check the VM before the PC reboots**

The maintainer runs `ssh-add ~/.ssh/greatlem0n-zest_ed25519` first. Then
update the VM with the `ssh … 'sudo -n bootc upgrade'` command from Global
Constraints, and reboot it.

Expected after the reboot:
- `bootc status` shows the new digest;
- `systemctl --failed` lists nothing new;
- vm-check passes;
- RDP and SSH work.

Tell the maintainer that the PC's 04:00 update will stage this image, and
that it's fine to reboot onto it now.

- [ ] **Step 6: After the PC's reboot (when the maintainer does it)**

Run the usual checks:
- signature `containerPolicy`, services, timers, RDP, Tailscale, quadlets
  (Minecraft off is expected);
- `sudo virsh -c qemu:///system start greatlem0n-zest` (or it's already
  running): the VM boots and SSH works. This is the real test of Task 4.

If the VM won't start, `sudo bootc rollback` and a reboot brings the old
packages back. Then fix Task 4 and push again.

---

## Step 2 (separate; only on the maintainer's go)

### Task 8: Move the machines to `:stable`, then retire `:zest`

- [ ] **Step 1: The VM**

Run `sudo bootc switch --enforce-container-sigpolicy ghcr.io/isaiahaguilera/greatlem0n-os:stable`
in the VM, then reboot.

Expected: `bootc status` shows `:stable` with signature `containerPolicy`,
and vm-check passes.

- [ ] **Step 2: The PC**

First confirm `:stable` and `:zest` have the same digest (Task 7, step 4).
Then run the same switch on the PC and reboot.

Expected: the same as step 1, plus the usual post-reboot checks.

- [ ] **Step 3: About a week later, on the maintainer's go**

- Delete the two `zest` tag lines from `.github/workflows/build.yml`, and
  update AGENTS.md's CI section.
- `sudo ostree admin pin --unpin <index>` for the Bluefin deployment. Check
  `rpm-ostree status` for the index first.
- Commit, then push with the maintainer's OK.

Old `:zest` images age out through `clean.yml`.
