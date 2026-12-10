# CI Phase Design: Publishing a Signed :zest

Part of [docs/silverblue-migration-plan.md](../../silverblue-migration-plan.md)
(phase 4, "CI"). Works from the plan's "CI" section, the inventory's
"After milestone 3: the CI phase" (steps 27 and 28) and its finpilot table.
Same format and lean rules as the
[milestone 3 design](2026-12-04-zest-fill-in-design.md). Drafted overnight on
2026-12-06; the seven open questions were settled on 2026-12-07, when the
maintainer took Claude's pick on each ("do your pick"). The same day the
maintainer dropped the Renovate gate (decision 2) as too much for a
temporary setup.

## Intent

Milestone 3 made `:zest` work in the VM, built on this PC and copied in over
SSH. The PC can't switch until GitHub builds `:zest`, signs it with the
existing key and publishes it as `ghcr.io/isaiahaguilera/greatlem0n-os:zest`
(switch-day audit, "Must fix before the switch"). This phase builds that,
plus the small CI fixes that were parked for it, and proves the one path the
VM never tested: pulling from the registry with the signature check on.

## Goals

- CI builds `:zest` daily, on every change to its inputs and by hand, then
  pushes, signs and verifies it with the same steps `:stable` uses.
- The parked fixes are done: the two validation workflows, the `:stable`
  sanity check, and the finpilot items (retries, a 3-day wait for new
  GitHub Actions, Fedora majors on approval, the pre-commit Brewfile hook,
  a build summary).
- The VM updates itself from the registry with the signature check on, for
  a few days, before the PC switches.
- We know the real download size of a `:zest` update, measured, not guessed.
- Lean: `build-zest.yml` is a copy of `build.yml` that differs in roughly
  40 lines or fewer, each difference commented. That keeps it easy to fold
  back into `build.yml` at "Making it official".

## Non-goals

- **Switching the PC** (phase 6). This phase ends with the switch-day
  checklist up to date, not the switch.
- **Making it official** (phase 7): renaming `Containerfile.zest`, deleting
  the Bluefin parts, the AGENTS.md rewrite.
- **Testing-to-stable promotion, CI package cache, SBOMs, alert issues,
  keyless signing, Bluefin's shared actions**: decided later or skipped in
  the finpilot review.
- **Rechunking and the CI layer cache**, unless the measurement calls for
  them (decision 3).
- **The milestone 3 leftovers** (the plan's "Left over from milestone 3"):
  they stay on that list. The browser is decided (2026-12-07: Brave always
  installed) and goes in the next image build round, not in this phase.
- **Gating Renovate's zest bumps on a zest build** (decision 2).

## Anti-goals (would make this a failure even if it works)

- **A zest build that touches `:stable`**: overwriting one of its tags,
  changing what it ships, or delaying its build.
- **An unsigned `:zest` in the registry**, or one the PC's `policy.json`
  would reject.
- **A new third-party action in the job that holds the signing key**, where
  a few lines of shell do the job.
- **Workflow machinery**: reusable workflows, composite actions, a release
  flow. Two plain workflow files.

## Constraints

- Every push needs the maintainer's OK. Pushing any change under
  `.github/workflows/` needs `gh auth refresh -s workflow` first.
- The branch ruleset ("Main Branch Protection") requires the check
  "Build and push image". This phase doesn't change it.
- cosign stays on v2 (`v2.6.6` today, Renovate holds `<3`). Signing stays
  key-based: `policy.json` can't verify keyless signatures.
- GitHub runners: the zest image is about 10 GB unpacked (3.7 GB of it the
  package step), so the build needs the same BTRFS storage step `build.yml`
  uses, and maybe the "Maximize build space" step it has commented out.
- Never merge #220 (Fedora 46). The new base never arrives through an
  automatic update.
- Plain words, conventional commits, a TL;DR at the end of each report.

## Facts that shape it (checked 2026-12-06 and 2026-12-07)

1. **Three zest digest bumps slipped through unguarded:** #224 (brew) and
   #225 (Fedora base) on 2026-12-06, #227 (Fedora base) on 2026-12-07, all
   auto-merged on a check that only builds `:stable`. Nothing broke, but it
   is the gap the plan describes. #226 (starship, `build/zest/24-starship.sh`)
   is open and would get the same treatment.
2. **A Fedora 46 PR is open** (#220, since 2026-12-02), months before
   Fedora 46's release.
3. **Tag clash:** `build.yml` pushes `stable`, `stable.YYYYMMDD` and a bare
   `YYYYMMDD`. Copied as is, zest's bare date tag would overwrite
   `:stable`'s. Zest's tags are `zest` and `zest.YYYYMMDD` only.
4. **The plan's trigger list is incomplete.** Zest also reads
   `system_files/zest/`, `system_files/shared/`, the shared `build/0*.sh` and
   `build/1*.sh`, `custom/zest/` and `custom/flatpaks/`.
5. **Today's update size:** `:stable`'s own layers on top of Bluefin are
   about 935 MB and 209 MB compressed, rebuilt daily, so the PC already
   downloads about 1.1 GB most nights. Fedora's base comes in 65 chunks
   (2.7 GB), so a base update downloads only changed chunks. Zest's package
   step is one 3.7 GB layer unpacked, probably 1 to 1.5 GB compressed, rerun
   whenever the base moves (almost daily). Estimate: close to today's.
6. **Both validation fixes pass today.** `just --fmt --check` passes on all
   the zest `.just` files. `default.preinstall` is an INI file
   (`[Flatpak Preinstall com.brave.Browser]`), not one ID per line, so the
   Flatpak check must read the IDs from the section headers.
7. **Cleanup:** `clean.yml` (Sundays 00:00 UTC) deletes images older than
   90 days, keeping the newest 7 tagged, across the whole package. A daily
   `:zest` is never that old.
8. **Timing:** `:stable` builds at 10:05 UTC (02:05 PST), ahead of the PC's
   4 am (12:00 UTC) update.

## Approaches considered

### A. How `build-zest.yml` builds

| Approach | Trade-off |
|---|---|
| **Copy `build.yml`, build with a shell step in a 3-try loop (chosen)** | Retries with no new action in the signing job. Easy to compare with `build.yml` line by line |
| Copy `build.yml`, wrap in `nick-fields/retry` (finpilot) | An action can't be wrapped in a retry action, so the build step changes anyway, plus one more outside dependency |
| One workflow for both images (a matrix) | Every zest change edits the workflow that publishes `:stable` (anti-goal); the plan already chose a separate file |

### B. Gating Renovate's zest bumps

| Approach | Trade-off |
|---|---|
| **No gate (chosen)** | A bad bump can merge, but the nightly zest build then fails and publishes nothing, so no machine gets it; the failed run shows it. The gap closes by itself at "Making it official", when the required check builds zest |
| Zest build as a second required check | Keeps a broken commit off `main`, but needs a ruleset change and a check that always reports, for a few weeks' use |
| No auto-merge for `Containerfile.zest` digests | The maintainer merges a PR nearly every day |

### C. Keeping updates small for the PC

| Approach | Trade-off |
|---|---|
| **Measure first; rechunk only if the numbers call for it (chosen)** | Matches the earlier decision ("once zest's update size is measured") |
| Registry layer cache (finpilot) | Helps only when the base didn't move, which is rare (fact 5) |
| Rechunk from the start | The real fix if updates are big, but changes the image's shape and adds build time before we know it's needed |

### D. When `:zest` builds

| Approach | Trade-off |
|---|---|
| On change only (finpilot) | Third-party packages (VS Code, codecs, Claude Desktop, cloudflared, Tailscale) update only when something else changes; a quiet 90 days lets `clean.yml` delete `:zest` |
| **Daily plus on change (chosen)** | Packages stay current like today; a full package layer every night until rechunking |
| Weekly plus on change | Third-party security fixes wait up to a week |

## Decisions

From the plan, the inventory and AGENTS.md (already decided):

- **Separate `build-zest.yml`**, publishing only `:zest` under the existing
  image name, so the PC's `policy.json` already trusts it.
- **Same signing step and the same "Verify signature with containers
  policy" step** as `build.yml`. cosign v2, key in `SIGNING_SECRET`.
- **Fix `validate-justfiles.yml`** (check `custom/zest/*.just` and
  `custom/zest/zest-only/*.just`) and **`validate-flatpaks.yml`** (folder
  `custom/flatpaks/`, `.preinstall` files).
- **A small `:stable` sanity check** in `build.yml`: `/usr/bin/zest` parses,
  `/etc/flatpak/preinstall.d/default.preinstall` exists.
- **From finpilot:** retry (3 tries, a wait between); third-party Actions
  updates wait 3 days; Fedora majors wait for approval on the dependency
  dashboard (`dependencyDashboardApproval`, not turned off); the pre-commit
  Brewfile hook looks in `custom/brew/`, checks without running the
  Brewfile, and Renovate updates it (`:enablePreCommit`); an image size
  summary per build.
- **The switch:** on purpose, never through `:stable`; `bootc switch` to the
  registry tag with `--enforce-container-sigpolicy`; the Bluefin deployment
  is the rollback, pinned (`ostree admin pin 0`).

Settled 2026-12-07 (maintainer took Claude's picks):

1. **Schedule:** daily at 10:35 UTC, 30 minutes after `:stable`, plus on a
   push or PR to `main` that changes zest's inputs, and by hand.
2. **No gate** (maintainer, 2026-12-07: keep the temporary setup simple).
   Renovate's zest bumps keep auto-merging. A PR that changes zest's inputs
   still gets a zest build (not required), and only a build that passes is
   published, so a bad bump never reaches a machine. The one Renovate rule
   that matters: Fedora majors wait for approval.
3. **Rechunking:** not now. If a typical nightly update in the VM measures
   well above today's ~1.1 GB, add it as chunk 4, trying Fedora's own
   `rpm-ostree compose build-chunked-oci` first and chunkah only if that
   doesn't fit.
   **Replaced 2026-12-09:** chunk 3 measured 3.1 GB, and chunk 4 uses
   chunkah directly (the projects we follow have moved off rpm-ostree's
   rechunker): [chunk 4 design](2026-12-09-zest-ci-chunk-4-design.md).
4. **Registry test:** the VM switches to
   `ghcr.io/isaiahaguilera/greatlem0n-os:zest` with
   `--enforce-container-sigpolicy` and updates itself for a few days. The
   first pull is about 4 to 5 GB. Zest's `greatlem0n-update-system.timer`
   downloads and stages the update at 4 am but never reboots, so the
   download size is read from that night's fetch, and the VM is rebooted
   by hand now and then to run what it staged.
5. **Retry:** a shell loop around the build only, 3 tries with a 5-minute
   wait. A failed push or sign fails the run; the PC keeps the last image.
6. **Build summary:** image size and layer count (finpilot), plus the
   compressed size of the layers that are new against the previous `:zest`,
   from the registry manifests (`skopeo inspect --raw`). Main-branch runs
   only, since a PR build has no pushed manifest.
7. **Signing:** copied from `build.yml` as is (each tag signed); change both
   together later, if ever.

### Zest's inputs (the `paths` list on both the push and the PR trigger)

`Containerfile.zest`, `build/**`, `system_files/**`, `custom/**`,
`.github/workflows/build-zest.yml`. A few Bluefin-only changes build zest
for nothing; a shorter list risks missing a real input.

### What `build-zest.yml` changes from `build.yml`

- `name`, triggers (above), `DEFAULT_TAG: zest`.
- Tags: `zest`, `zest.YYYYMMDD`, and the PR-only `sha`/`pr` tags. No bare
  date tag.
- Labels: description, version `zest.YYYYMMDD`, source pointing at
  `Containerfile.zest`.
- Build: a shell `buildah bud -f Containerfile.zest` in the retry loop
  instead of `redhat-actions/buildah-build`.
- The summary step.
- Everything else (checkout, storage, login, push, cosign install, sign,
  policy verify) is byte-for-byte the same.

## Order of work

Each chunk ends with a one-line summary per commit and a question about
pushing. One implementation plan per chunk, written when it starts.

| Chunk | What | Maintainer's part |
|---|---|---|
| 1. Small fixes | `validate-justfiles.yml`, `validate-flatpaks.yml`, the Renovate rules (3-day wait for Actions, Fedora majors on approval, `:enablePreCommit`), the pre-commit Brewfile hook, the `:stable` sanity check in `build.yml`. No image changes | `gh auth refresh -s workflow`; OK the push; merge #217; close #220 if the new rule doesn't move it to the dashboard |
| 2. `build-zest.yml` | Everything above | OK the push; look at the first run's summary; the `skopeo` policy check of `:zest` from this PC (AGENTS.md "How to test any cosign change") |
| 3. Registry test in the VM | Switch the VM; record each nightly update's download size for a few days | Decide chunk 4 from the numbers |
| 4. (Only if the numbers say so) Rechunking | The rechunk step in `build-zest.yml`; one update tested in the VM | Look at the new download sizes |

Then the switch itself (phase 6, its own day), from the checklist in
`.superpowers/reports/switch-day-audit.md`, section 2.

## Left to the builder (Claude's calls, marked as such)

- **Job name:** `Build and push zest image`.
- **Disk space:** start with the BTRFS step only; turn on "Maximize build
  space" if the first run runs out of room.
- **Labels:** keep `docker/metadata-action`, as `build.yml` does, so the
  copy stays close.
- **The Flatpak check:** reads `[Flatpak Preinstall <id>]` headers from
  `custom/flatpaks/*.preinstall` and
  `system_files/zest/usr/share/flatpak/preinstall.d/*.preinstall`, and checks
  each ID exists on Flathub.
- **`build.yml`'s push trigger:** left as it is. A zest-only push still
  rebuilds `:stable`; that costs CI minutes only, and a `paths-ignore` there
  is one more change to the workflow that publishes `:stable`.
- **Timing on a bad day:** three tries can run past 12:00 UTC; then the PC
  or VM simply gets that day's image the next night.

## TL;DR

GitHub builds, signs and publishes `:zest` daily (10:35 UTC) and on every
change, from a near-copy of `build.yml` with zest's own tags (never the bare
date tag, which would overwrite `:stable`'s), a shell retry loop and a
summary that reports the real download size. No Renovate gate: a bad zest
bump fails the nightly build and publishes nothing, and the gap closes when
zest becomes `:stable`; new Fedora versions wait for your OK. Then the VM
updates from the registry with the signature check on for a few days;
rechunking only if those sizes come out well above today's ~1.1 GB. Four
chunks, each pushed only with your OK.
