# Design: Make zest Official

**Date:** 2026-12-16. **Status:** approved by the maintainer 2026-12-16 ("fold
them together, write up the plan"). **Amended the same day** after
[Codex's review](../../2026-12-16-make-zest-official-review.md), at the
maintainer's request ("give me your take and make adjustments if needed"):

- CI publishes one signed digest and promotes it to every tag.
- VM package slimming is its own push after the cleanup.
- Before the PC reboots, its staged digest must equal the one the VM passed.

Details are in the plan's "Changes after review".
**Plan it belongs to:** [docs/silverblue-migration-plan.md](../../silverblue-migration-plan.md),
"Making it official".

## Intent

The PC has run `:zest` since 2026-12-14 and the maintainer isn't going back to
Bluefin. Finish the move: zest becomes the repo's only image, published as
`:stable`. Everything that exists only for the Bluefin build goes, along with
the split between "shared" and "zest" folders. The maintainer wants the
repo stripped of clutter now, not after the week's wait first planned
(decided 2026-12-16, replacing the 2026-12-15 "revisit around 2026-12-22").

**Success:**
- One `Containerfile` and one image build.
- One set of folders.
- An AGENTS.md that describes only zest.
- The PC and the VM both follow `:stable`.
- Nothing broke along the way.

## Goals

1. Repo cleanup, done in one round. The PC is untouched apart from its normal
   `:zest` updates.
2. The machines switch to `:stable`, as a separate, deliberate step afterwards.

## Non-goals

- **No new features.** The AI ideas stay parked
  ([docs/ai-integration-research.md](../../ai-integration-research.md)), and
  that includes splitting AGENTS.md into topic files.
- **No renaming of the image** (`greatlem0n-os`), **the `zest` command**, or
  **the VM** (`greatlem0n-zest`).
- **No rewriting of history docs.** `docs/bluefin-inventory.md`,
  `docs/next-base-image.md`, the migration plan and the old specs and plans
  keep their old paths and wording. Only add notes where needed.

## Anti-goals (a failure even if it "works")

- **A push that changes what the PC runs without a check.** The PC follows
  `:zest`, so every push that builds the image reaches its 04:00 update. That
  update stages the image but never reboots. Check the VM on the new image
  before the PC reboots.
- **GitHub's required check stops reporting.** That would leave Renovate's
  auto-merge waiting forever.
- **`:stable` is published unsigned, or the switch accepts an unsigned
  image.**

## Approach (picked)

**Considered:**
- **(A) Two tags for a while (picked).** The new build tags each image both
  `:stable` and `:zest`. Machines move to `:stable` when it suits, and `:zest`
  stops later.
- **(B) Hard cut.** Publish only `:stable` from the start. `:zest` stops
  updating at once, so the PC and the VM have to switch the same day or go
  stale.

(A) was picked because it splits the repo work from the machine switch, and
nothing follows `:stable` today, so publishing zest under that tag changes no
machine.

**Folder names: fold them together** (maintainer, 2026-12-16). The `zest`
command stays.

## The work

### Step 1: Repo cleanup (one push, after a local build passes)

**CI:**
- **Workflow:** `build-zest.yml` becomes the only image workflow,
  `build.yml`. The old Bluefin `build.yml` is deleted. The job's name must be
  **"Build and push image"**, which is the name of GitHub's required check.
- **Triggers:**
  - Every pull request, with no paths filter, so the required check always
    reports.
  - Pushes to `main` except docs-only ones: the current `:stable`
    `paths-ignore` list.
  - Run by hand (`workflow_dispatch`).
  - **No daily schedule.** CI chunk 4 decided that Renovate's digest updates
    trigger builds, and the PC warns when its image is over 7 days old.
- **Tags:** `stable`, `stable.YYYYMMDD` and the bare `YYYYMMDD` (`:stable`'s
  tags today), plus `zest` and `zest.YYYYMMDD` until step 2 is done.
- **One digest, signed before any tag moves (amended 2026-12-16):**
  1. Push only `stable.YYYYMMDD`.
  2. Sign that digest once, and check it with the containers policy.
  3. Copy that exact manifest to the other tags with `skopeo copy
     --preserve-digests` (`.github/scripts/promote.sh`, which gets a test).
  4. Check that every tag has the same digest.

  Today each tag is pushed on its own, so `:zest` and `zest.YYYYMMDD` have
  the same layers but different manifests (checked on GHCR).
- **The rest of zest's workflow stays as it is:** signing, chunkah
  rechunking, the size summary, and the build retry.
- **Drop:** `:stable`'s small "zest command" check step. `99-checks.sh`
  covers it.
- **Other CI files:** update the paths that `validate-*.yml`, `clean.yml` and
  `.github/renovate.json5` refer to.
  - **Renovate's regexes:** `build/zest/*.sh` becomes `build/*.sh`, and
    `build-zest.yml` becomes `build.yml`.
  - **Renovate's Bluefin digest rule:** goes. Only Fedora Silverblue and
    `ghcr.io/ublue-os/brew` stay.

**Deleted (Bluefin only):**
- `Containerfile` (Bluefin's).
- `build/build.sh`, `build/bluefin/`, `build/03-patch-containers-policy.sh`
  (zest ships its own `policy.json`), and `system_files/bluefin/`.
- `custom/brew/`, `.github/workflows/validate-brewfiles.yml`,
  `build/validate-brewfiles.sh`, the Brewfile hook in
  `.pre-commit-config.yaml`, and the Justfile recipes and README mentions
  that exist only for them, such as `audit-brew-dump` if it only serves
  Brewfiles.

**Folded together** (use `git mv` so the history follows):
- **Containerfile:** `Containerfile.zest` becomes `Containerfile`.
- **Build scripts:** `build/zest/*` (scripts, `tests/`, `build.sh`) moves into
  `build/`, next to the scripts that were shared (`04-packages.sh`,
  `11`/`12`/`13`, `copr-helpers.sh`). `02-system-config.sh` merges with the
  zest config phase. Keep the number order; if two scripts end up sharing a
  number, renumber.
- **System files:** `system_files/zest/` and `system_files/shared/` both
  become plain `system_files/`. They share no file today (checked
  2026-12-16).
  - **Collision check:** zest's build has a check that refuses files which
    would overwrite something the image already has (`build/zest/build.sh`,
    `intended_overrides`). Today it only sees `system_files/zest/`, because
    `02-system-config.sh` copies `shared/` without it. After the merge it
    sees everything. A former shared file that overwrites a Fedora file
    either goes on the `intended_overrides` list (with a comment saying why)
    or loses its copy if Fedora's file is now the same. Find out with the
    local build, not by guessing.
- **The `zest` command:** `custom/zest/zest-only/*.just` merges into
  `custom/zest/`. Its two `system.just` files become one.
  - **Claude's call:** the folder keeps the name `zest` because it's the
    source of the `zest` command, as `custom/flatpaks/` is named after what it
    holds. Correct this if "fold" was meant to cover it too.
- **"zest" in file names:**
  - Drop it where it only marked zest-vs-Bluefin: `build-zest.yml`,
    `rechunk-zest.sh`, `45-zest-recipes.sh`, and recipes like `just
    build-zest`, which becomes `just build`.
  - Keep it where it names the command or the VM: `custom/zest/`, the
    `zest-vm-*` recipes, and `iso/zest-vm.toml.example`.

**Checks:**
- Every path in `99-checks.sh`, its tests, the Containerfile, the Justfile,
  the workflows and the READMEs follows the move.
- Checks that exist only to keep zest apart from Bluefin go, such as the
  "`custom/brew` must not be used" guard. Checks that protect the image stay.

**Queued items:**
- **Slim the VM packages** in `build/04-packages.sh`. Amended 2026-12-16: this
  is its own push after the cleanup, because new host packages are first
  tested for real when the PC reboots. The change:
  - libvirt's QEMU, network and disk-storage drivers instead of the whole of
    `libvirt-daemon-kvm`;
  - `qemu-kvm-core` plus the display parts the VM uses, instead of
    `qemu-kvm`;
  - `git-core` instead of `git`.

  Details are in the plan's "Making it official".
- **Remove** `usr/lib/bootc/kargs.d/10-sata-max-performance.toml`. Keep the
  Fanxiang NCQ udev rule.

**Docs:**
- **AGENTS.md** is rewritten for zest alone, under about 400 lines (about
  1,140 today). Keep:
  - "Working With the Maintainer", with the standing rules;
  - the memory-mirror sections;
  - the signing, Renovate and data-SSD facts.

  History stays in the plan, inventory and specs. Keep the current style
  (short dated decision notes).
- **`README.md`, `build/README.md`, `system_files/README.md`** and
  `.github/copilot-instructions.md` describe the new layout.

**Before the push:**
- `just build` (the renamed `build-zest`) passes locally, `99-checks.sh`
  included.
- `bash -n` and shellcheck pass on the changed scripts, and
  `just --fmt --check` passes where the Justfile changed.
- Every validate workflow's paths point at files that exist.

**After the push, same day:**
- CI publishes `:stable` and `:zest` with the same digest, and the cosign
  signature checks out.
- Update the VM (`ssh … 'sudo -n bootc upgrade'` plus a reboot). Then check:
  - vm-check passes;
  - no failed units;
  - the VM it runs starts;
  - RDP and SSH work.

  Only then can the PC reboot onto its staged update, and only if its staged
  digest is the one the VM passed (amended 2026-12-16: Renovate can build in
  between).

### Step 2: Move the machines to `:stable` (separate, when the maintainer says go)

1. **VM first:**
   `sudo bootc switch --enforce-container-sigpolicy ghcr.io/isaiahaguilera/greatlem0n-os:stable`,
   then reboot and check.
2. **Then the PC:** the same command, run when `:stable` and `:zest` point at
   the same digest, so the switch only changes which tag the PC follows.
   Reboot and run the usual checks: signature, services, RDP, Tailscale,
   quadlets, timers.
3. **About a week later:** drop the `zest` tags from the workflow, and unpin
   Bluefin (`sudo ostree admin pin --unpin <index>`). Old `:zest` images age
   out through `clean.yml`.

## Constraints

- **Pushes:** confirm every push with the maintainer, and run `git pull
  --rebase` first.
- **Workflow edits** need `gh auth refresh -s workflow` if a PR route is used.
  Direct pushes to `main` work.
- Stay on Fedora 45. Claude Desktop stays an RPM.
- **Comment every logical piece:** moved files keep their header comments,
  updated with their new paths.
- **Old images:** GHCR keeps Bluefin's old `:stable` images until
  `clean.yml` ages them out (90 days, keeping 7 tagged). Nothing extra to do.
- **eaglesnest-os** doesn't build from this image, so it isn't affected.

## Left to the builder

- **Commits:** how to split step 1 into commits. Suggested order: CI, then
  delete, then fold, then queued items, then docs. Each commit should build
  locally, and it's all pushed together.
- **Merging:** exactly how `02-system-config.sh` merges into the zest build
  phases.
- **Renumbering** build scripts, if two end up sharing a number.
- **Wording** of the rewritten docs, inside the limits above.

**TL;DR:**
- **Step 1, one push:**
  - Zest's workflow becomes the only build. It publishes `:stable` and keeps
    `:zest` for now.
  - The Bluefin files and `custom/brew` go, and the folders are folded
    together.
  - The VM packages are slimmed and the SATA setting is dropped.
  - AGENTS.md is rewritten to under 400 lines.
  - Check the VM before the PC reboots.
- **Step 2, on your go:** the VM, then the PC, switch to `:stable`. A week
  later, drop `:zest` and unpin Bluefin.
