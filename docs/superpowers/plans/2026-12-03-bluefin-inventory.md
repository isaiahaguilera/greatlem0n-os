# Bluefin Inventory and finpilot Review Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `docs/bluefin-inventory.md`: every change Bluefin makes to Silverblue, each with a decision the maintainer signed off, a finpilot section, and the build order for milestone 3.

**Architecture:** Three stages. Stage 1 gathers raw data (an image comparison plus Bluefin's source) into a scratch folder, then writes the raw list into the inventory and proves every compared item is in it. The maintainer checks the list for gaps. Stage 2 reviews the ten categories one at a time with the maintainer, foundation first. Stage 3 reviews finpilot. Last, the build order is written and milestone 2 is closed. Nothing in the image, the build scripts or `system_files/` changes.

**Tech Stack:** Podman (run images read-only), `rpm`, `systemctl`, `gh api` (read Bluefin's repos), `comm`/`sort`/`grep` for the comparison and the coverage checks.

**Spec:** [`docs/superpowers/specs/2026-12-03-bluefin-inventory-design.md`](../specs/2026-12-03-bluefin-inventory-design.md), inside phase 1 of [`docs/silverblue-migration-plan.md`](../../silverblue-migration-plan.md) (its "Phase 1 in detail" section holds the categories and the table format).

## Global Constraints

- **Claude proposes, the maintainer decides.** No row gets Keep, Replace or Drop without the maintainer's sign-off in chat; record the date. Pre-filled rows cite where the decision was made.
- **TL;DR rule:** every recommendation or finding, in chat and in the document, ends with a short plain summary: what was found, what's recommended, what the maintainer needs to decide.
- **Read-only:** no changes to `Containerfile*`, `build/`, `system_files/`, `custom/`, the host or the VM. Images run with `podman run --rm --network none`.
- **Bluefin compared:** `ghcr.io/ublue-os/bluefin:stable@sha256:b2230a7880550c5fd8c873484240b1bc45656f19d231659cf10585ee05707b83` (the digest `Containerfile` pins; if Renovate has moved it, use the new one and say so).
- **Baseline:** `quay.io/fedora-ostree-desktops/silverblue:45`, the build closest to Bluefin's base (match on the `org.opencontainers.image.version` labels; record both). Zest's own base, `quay.io/fedora/fedora-silverblue:45@sha256:68d7b696a265a7de83cacc3e8e43217f39e74980bd6fbe44928bf91ddd745196`, is compared once (Task 1) for differences that aren't Bluefin's.
- **Out of scope:** `bluefin-dx`, greatlem0n-os's own additions (anything `build/04-packages.sh`, `11`, `12`, `13` or `system_files/shared/` adds), and parked work (SSH post-quantum, Proton apps, Flatseal overrides).
- **Raw data** lives in `.superpowers/inventory/` (ignored by git). Only `docs/` files are committed.
- **Commits:** documentation only, so commit without asking once a task's verification passes; report each in one line. **Confirm before every push.** Conventional Commits with the session's `Co-Authored-By` and `Claude-Session` footer.
- **Decision values:** exactly `Keep`, `Replace`, `Drop`, `Undecided`. Undecided rows say what would decide them.

## Review Focus

1. **Owned files that Bluefin edits** (a `sed` on a Fedora config file) don't show up as new packages or unowned files. Expected: they're listed. Task 1 runs `rpm -Va` in both images and Task 3's coverage check includes its output.
2. **Same package name, different build** (negativo17's Mesa, a pinned kernel, akmods). A name-only diff calls them unchanged. Expected: they're listed under Repos and keys. Task 1 compares vendor and version for packages in both images.
3. **Items shipped inside a package rather than a script** (`ublue-os-udev-rules`, `uupd`, `ublue-os-just`). Expected: each file group in them is its own row. Task 2 lists those packages' files and Task 3's coverage check requires every one.
4. **Per-user defaults** (`/etc/skel`, `/usr/lib/systemd/user`, user presets, gschema overrides, dconf profiles) are easy to skip because nothing runs as root. Expected: they're compared like system files. Task 1's file sweep includes those paths.
5. **A decision the maintainer never made** ends up in the document (for example after a batch with one item they hesitated on). Expected: only rows they approved say Keep, Replace or Drop. Task 4's procedure re-reads the batch's rows against the chat reply before committing.

---

### Task 1: Image comparison data

**Files:**
- Create (ignored): `.superpowers/inventory/compare/` with the files listed under Produces

**Interfaces:**
- Produces, one sorted item per line:
  - `images.txt`: the three image references with digests and `org.opencontainers.image.version` labels
  - `pkgs-added-leaves.txt` and `pkgs-added-deps.txt` (packages only in Bluefin: those nothing else in Bluefin requires, then the rest as `dep<TAB>required-by-leaf`)
  - `pkgs-removed.txt` (only in the baseline)
  - `pkgs-swapped.txt` (`name<TAB>baseline vendor/version<TAB>bluefin vendor/version` where vendor or version differs)
  - `units.txt` (`unit<TAB>baseline state<TAB>bluefin state` for every system and user unit whose enablement differs, from `systemctl list-unit-files` and `systemctl --global list-unit-files`)
  - `files-unowned.txt` (files in Bluefin no package owns and that aren't in the baseline, under `/etc /usr/share/ublue-os /usr/libexec /usr/lib/udev /usr/lib/systemd /usr/share/polkit-1 /etc/polkit-1 /usr/lib/sysctl.d /usr/lib/tmpfiles.d /etc/profile.d /etc/skel /usr/share/glib-2.0/schemas /etc/dconf /usr/share/gnome-shell/extensions /usr/share/flatpak /etc/flatpak /usr/bin /usr/share/backgrounds /usr/share/pixmaps`)
  - `files-modified.txt` (from `rpm -Va --nomtime --nodeps --noscripts` in Bluefin, minus lines that also appear in the baseline's run)
  - `zest-base-diff.txt` (package and unit differences between the baseline and zest's base, for the note in Task 3)

- [ ] **Step 1: Pull the images and record them in `images.txt`**

Run: `podman pull` each reference from Global Constraints, then `podman inspect --format '{{index .Labels "org.opencontainers.image.version"}}'`.
Expected: three lines, each with a digest and a version label. If the baseline's version date is more than 3 days from Bluefin's base, pick the closest available tag by digest and note the gap.

- [ ] **Step 2: Generate the package, unit, file and `rpm -Va` lists listed under Produces**

Run each list's command inside `podman run --rm --network none <image>` for both images and diff with `comm`. Leaves: packages in the added set for which `rpm -q --whatrequires` (and `--whatrecommends`) finds nothing in the added set.

- [ ] **Step 3: Sanity-check the data**

Run: `wc -l .superpowers/inventory/compare/*.txt`, then `grep -c . pkgs-added-leaves.txt`.
Expected: no empty file except possibly `files-modified.txt` and `zest-base-diff.txt`. `pkgs-added-leaves.txt` must include `uupd` and `tailscale`; `units.txt` must include a line for `uupd.timer`; `pkgs-swapped.txt` must include `mesa-dri-drivers` (negativo17). If any is missing, the method is wrong: fix it before going on.

### Task 2: Bluefin's source notes

**Files:**
- Create (ignored): `.superpowers/inventory/sources.md`

**Interfaces:**
- Consumes: `pkgs-added-leaves.txt` (Task 1)
- Produces: `sources.md` with a header listing each repo and the commit SHA read (`gh api repos/<repo>/commits/main --jq .sha`), then one bullet per intentional change: `category | item | what the source says it does / why | repo:path`. Plus a section `## Files in Universal Blue packages`: for every installed package whose name starts with `ublue-`, `bluefin` or `uupd` (or that comes from the `ublue-os` COPR or `projectbluefin`), its `rpm -ql` output grouped by purpose.

- [ ] **Step 1: Read the four repos and write their bullets**

Repos and paths: `ublue-os/main` (`build_files/`, `packages.json`, Containerfile), `ublue-os/bluefin` (`build_files/base`, `build_files/shared`, `system_files/`, Containerfile layers, `image-versions.yml`; skip `build_files/dx`), `projectbluefin/common` (`system_files/`, just recipes, schemas), `ublue-os/packages` (spec files of the packages found in Step 2).

- [ ] **Step 2: List the files of the Universal Blue packages**

Run in the Bluefin image: `rpm -qa --qf '%{NAME}\t%{VENDOR}\t%{PACKAGER}\n'` to find them, then `rpm -ql` for each.
Expected: at least `uupd`, the `ublue-os-*` packages and Bluefin's branding packages appear with their files.

- [ ] **Step 3: Check every added leaf package is explained**

Run: for each line of `pkgs-added-leaves.txt`, `grep -qw` it in `sources.md`; print the ones not found.
Expected: the printed ones are the "found only by comparison" items. Count them for Task 3. This isn't a failure.

### Task 3: The raw list in `docs/bluefin-inventory.md` (Stage 1)

**Files:**
- Create: `docs/bluefin-inventory.md`
- Create (ignored): `.superpowers/inventory/coverage.sh`

**Interfaces:**
- Consumes: Task 1's files, `sources.md` (Task 2)
- Produces: `docs/bluefin-inventory.md` with:
  - header: date, `images.txt` contents, repo SHAs, a short "how this was built", the zest-base note (from `zest-base-diff.txt`)
  - ten sections in the spec's order, titled `## 1. Repos and keys` … `## 10. Branding and artwork`, each a table with columns `Item | What it does | Bluefin adds / removes / changes | Source | Decision | Notes`, and a `**TL;DR:**` line under each
  - Source is a `repo:path` or `comparison only`
  - Decision is empty except pre-filled rows, written as `Keep (2026-12-02, milestone 1)` and so on
  - `## finpilot` and `## Build order for milestone 3` sections, both headed "Not started"
- `coverage.sh`: exits 0 only when every non-blank line of `pkgs-added-leaves.txt`, `pkgs-removed.txt`, `pkgs-swapped.txt` (first field), `units.txt` (first field), `files-unowned.txt` and `files-modified.txt` (path) appears in the inventory, either as its own row or named in a group row's Notes; prints each missing item otherwise

- [ ] **Step 1: Write `coverage.sh` and run it before the inventory exists**

Run: `bash .superpowers/inventory/coverage.sh`
Expected: FAIL, printing every item (the file doesn't exist yet).

- [ ] **Step 2: Write the inventory with every item and the pre-filled rows**

Group rows where items only make sense together (one row for "Bluefin wallpapers" naming the files in Notes). Pre-fill from the spec's list: Bazaar, GNOME Software, Dash to Dock, Blur my Shell, Logo Menu, GNOME's Extensions app, ujust → `zest` command, Flatpak approach, Tailscale, distrobox, smartmontools, MOTD, fastfetch, input-remapper, ZFS, Dev Containers, codecs and Flathub from `ublue-os/main`. Move the plan's "Taste items waiting for the inventory" and "Foundation items waiting for the inventory" rows into their categories, and replace those plan sections with a pointer to the inventory.

- [ ] **Step 3: Run the coverage check**

Run: `bash .superpowers/inventory/coverage.sh`
Expected: exit 0, nothing printed.

- [ ] **Step 4: Check the pre-filled rows against their sources**

Run: `grep -nE '\| (Keep|Replace|Drop|Undecided) \(' docs/bluefin-inventory.md`
Expected: every printed row's date and source match `docs/silverblue-migration-plan.md` or AGENTS.md "Decided for zest". No row has a decision without a date.

- [ ] **Step 5: Commit**

```bash
git add docs/bluefin-inventory.md docs/silverblue-migration-plan.md
git commit -m "docs: add the Bluefin inventory's raw list"
```

- [ ] **Step 6: Checkpoint with the maintainer (Stage 1 sign-off)**

In chat: item counts per category, the "found only by comparison" items, the zest-base note, and a TL;DR. Ask one thing: is anything they use missing? Add any item they name (as a row with Source `maintainer`), rerun Step 3, commit. Don't start Task 4 until they say the list is complete.

### Task 4: Review the ten categories (Stage 2)

**Files:**
- Modify: `docs/bluefin-inventory.md` (one section per pass)

**Interfaces:**
- Consumes: the inventory from Task 3, the plan's "Requirements" and "Observed on the host" sections, AGENTS.md "Decided for zest"
- Produces: every row's Decision filled (with date), each section's TL;DR rewritten to summarize its decisions, and an `Undecided` row's Notes saying what would decide it

Do this procedure once per category, in this order: 1 Repos and keys, 2 Services and timers, 3 Packages added, 4 Packages removed, 5 Configuration files and scripts, 6 Homebrew, 7 Flatpaks, 8 ujust, 9 GNOME extensions and settings, 10 Branding.

- [ ] **Step 1: Research the category's open rows**

For each row without a decision: what it does on this box, whether the host uses it (read-only checks on the host are allowed: `systemctl status`, `rpm -q`, `flatpak list`), and what zest would need to keep it.

- [ ] **Step 2: Propose in chat**

Obvious rows as one batch with one reason; judgment calls one at a time, most important first. Each proposal names Keep, Replace, Drop or Undecided, gives the reason in plain words, and ends with a TL;DR. Category-specific questions that must be put to the maintainer:
  - 1: negativo17 vs RPM Fusion vs a `silverblue-main` base, and the third-party-site foundation item; akmods (ZFS and v4l2loopback are already dropped; anything else signed with the Universal Blue key won't load under Secure Boot)
  - 2: updates: keep `uupd` or three timers of our own (requirement: download automatically, reboot only when the maintainer chooses; system, Flatpak, Homebrew, distrobox)
  - 5: the RDP polkit and udev rules in `system_files/bluefin/` (parked until the RDP test; propose Undecided unless the review shows otherwise)
  - 6: Homebrew stays (requirement), with automatic updates: how it gets into zest
  - 9: AppIndicator, Tailscale, Search Light and Alphabetical App Grid (the host uses them; AppIndicator was left out of milestone 1)

- [ ] **Step 3: Record what the maintainer approved**

Write each decision with today's date. Then re-read every changed row against their reply: a row they questioned or skipped stays empty or Undecided.
Run: `grep -c '| Keep\|| Replace\|| Drop\|| Undecided' docs/bluefin-inventory.md` before and after; the difference must equal the number of rows they decided.

- [ ] **Step 4: Commit**

```bash
git add docs/bluefin-inventory.md
git commit -m "docs: record inventory decisions for <category>"
```

- [ ] **Step 5: After category 10, check nothing is left open**

Run: `awk -F'|' 'NF>6 && $6 ~ /^ *$/' docs/bluefin-inventory.md` on the category tables.
Expected: no rows (every Decision cell filled).

### Task 5: finpilot (Stage 3)

**Files:**
- Modify: `docs/bluefin-inventory.md` (`## finpilot`)

**Interfaces:**
- Produces: a table `Technique | What it does | Where in finpilot | This repo today | Recommendation | Decision`, recommendation one of `adopt`, `skip`, `later`, with a TL;DR under it. Adopted ones name their milestone (3, or phase 4 CI).

- [ ] **Step 1: Read finpilot at a pinned commit**

Paths: `Containerfile`, `build/`, `.github/` (workflows, Renovate, dependabot), `Justfile`, `tests/`, `iso/`, `.pre-commit-config.yaml`, `AGENTS.md`. Record the commit SHA in the section.

- [ ] **Step 2: List each technique this repo doesn't use, or uses differently, with a recommendation and TL;DR, and present them in chat**

Known overlaps to check rather than assume: keyless signing (already researched), `tests/` (this repo has `build/zest/99-checks.sh`), CI build of a second image (the CI milestone's zest workflow), pre-commit hooks.

- [ ] **Step 3: Record the maintainer's decisions and commit**

```bash
git add docs/bluefin-inventory.md
git commit -m "docs: add the finpilot review to the inventory"
```

### Task 6: Build order and closing milestone 2

**Files:**
- Modify: `docs/bluefin-inventory.md` (`## Build order for milestone 3`), `docs/silverblue-migration-plan.md`, `AGENTS.md`
- Modify (outside the repo): memory `plan-silverblue-migration.md`; ledger under `.superpowers/sdd/`

**Interfaces:**
- Consumes: every decision from Tasks 4 and 5
- Produces: a numbered build order of every Keep and Replace row and every adopted technique, grouped foundation → services and updates → packages → config → apps → look and feel, each with one line on why it's in that position; milestone 2 marked done in the plan

- [ ] **Step 1: Write the build order and present it with a TL;DR**

- [ ] **Step 2: Check every Keep and Replace row and adopted technique appears in the order**

Run: extract the Item cells of rows whose Decision starts with `Keep` or `Replace`, plus `adopt` rows, and `grep -F` each in the build order section.
Expected: nothing missing.

- [ ] **Step 3: Close the milestone in the docs**

Plan: milestone 2 done with the date, a pointer to the inventory, the next milestone named. AGENTS.md: the "Next" note updated to the same. Memory and ledger updated.

- [ ] **Step 4: Commit, then ask before pushing**

```bash
git add docs/bluefin-inventory.md docs/silverblue-migration-plan.md AGENTS.md
git commit -m "docs: finish the Bluefin inventory and close milestone 2"
```
