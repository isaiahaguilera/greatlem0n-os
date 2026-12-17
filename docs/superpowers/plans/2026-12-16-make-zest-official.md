# Make zest Official Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make zest the repo's only image, published as `:stable`:
- delete the Bluefin build;
- fold the zest and shared folders together;
- do the queued cleanups;
- later, move the VM and the PC to `:stable`.

**Architecture:** The work comes in three parts:

- **Step 1** (Tasks 1 to 6): one push that changes the repo.
  - CI publishes each build once, signs it, checks it with the containers
    policy, and only then copies that exact manifest to the other tags. All
    five tags end up on one signed digest.
  - No machine changes tag.
- **Step 1b** (Task 7): the VM host packages are slimmed in their own push
  after step 1, so a VM-host problem stays separate from the rest of the
  cleanup.
- **Step 2** (Task 8): the VM, then the PC, switch to `:stable`. This only
  happens on the maintainer's separate go.

**Tech Stack:** Containerfile/buildah, bash, `just`, GitHub Actions, skopeo,
cosign v2, Renovate, bootc/ostree, libvirt/QEMU.

**Spec:** [docs/superpowers/specs/2026-12-16-make-zest-official-design.md](../specs/2026-12-16-make-zest-official-design.md),
amended after [Codex's review](../../2026-12-16-make-zest-official-review.md)
(see "Changes after review" at the end).

## Global Constraints

**What stays the same:**
- The image name stays `greatlem0n-os`.
- The command stays `zest` (`/usr/bin/zest`), with its recipes in
  `custom/zest/`.
- The VM stays `greatlem0n-zest` at `192.168.122.45`, with its `zest-vm-*`
  recipes.
- Stay on Fedora 45.
- Claude Desktop stays an RPM.
- Cosign stays pinned to v2 (`cosign-release: 'v2.6.6'`).

**CI:**
- The required GitHub check is the job named exactly
  **`Build and push image`**.
- Tags: `stable`, `stable.YYYYMMDD` and `YYYYMMDD`, plus `zest` and
  `zest.YYYYMMDD` until Task 8.
- All of them point at **one digest**.
- A fixed staging tag `candidate` is pushed first.
- No release tag moves before that digest is signed and passes the
  containers policy. Promotion works by digest, never by re-reading a tag.
- One `RELEASE_TAGS` list in the workflow drives both promotion and the
  digest check.
- No daily schedule.

**Never:**
- Push without the maintainer's OK. Run `git pull --rebase` first.
- Read `iso/zest-vm.local.toml`, not even with grep (every search excludes
  `iso/*.local.toml`).
- Read root-only secret files.
- Print token values.
- Run `just zest-vm-update`. Update the VM with
  `ssh -i ~/.ssh/greatlem0n-zest_ed25519 isaiahaguilera@192.168.122.45 'sudo -n bootc upgrade'`
  plus a reboot. The maintainer runs `ssh-add` for that key first.
- Rewrite history docs:
  - `docs/bluefin-inventory.md`
  - `docs/next-base-image.md`
  - `docs/silverblue-migration-plan.md`, except its status notes
  - `docs/superpowers/**`
  - `docs/proton-apps-plan.md`
  - `docs/ai-integration-research.md`
  - `docs/2026-12-16-make-zest-official-review.md`

**Always:**
- Every moved or edited file keeps its header comment (what it is, where it's
  installed, what wires it up), updated to the new paths.
- Move files with `git mv`.
- Every commit leaves the Justfile parsing (`just --list`).
- Every commit leaves `just build` able to build zest.
- Commit each task without asking once its checks pass. Use a conventional
  title and the CLAUDE.md attribution lines.
- Temporary files go in `T="$(mktemp -d)"`. Remove it at the end of the task.
- Every syntax check runs once per file:
  `for f in …; do bash -n "$f" || echo "FAIL $f"; done`.
  `bash -n a b` only parses `a`.

## Review Focus

1. **Tags that disagree, or a release tag on an unsigned image.** Pinned by
   Task 3: the promote script test, plus the digest and policy check on every
   tag in CI.
2. **A required check that never reports.** A Renovate PR that only touches a
   workflow must still run "Build and push image". Pinned by Task 3, step 1:
   the PR trigger has no paths filter.
3. **The build order changes when the folders merge.** `build/[1-3]*.sh`
   would also catch `11`, `12` and `13`. Pinned by Task 2, step 1: explicit
   script lists.
4. **A former `shared` file overwrites a Fedora file, or a README lands in
   `/`.** Pinned by Task 2 (copy and collision check over `etc/` and `usr/`
   only) and Task 4 (the full build).
5. **The PC reboots onto a digest nobody tested.** Renovate can build between
   the VM check and the PC's 04:00 staging. Pinned by Task 6, step 6: compare
   the PC's staged digest with the VM's booted digest.

---

## File Structure (after Step 1)

```
Containerfile                 # was Containerfile.zest
build/build.sh                # was build/zest/build.sh; phases list scripts explicitly
build/02-system-config.sh     # builds /usr/bin/zest from all of custom/zest/*.just
build/04-packages.sh          # unchanged in step 1 (slimmed in Task 7)
build/10…99-*.sh              # from build/zest/ (45-zest-recipes.sh merged into 02)
build/11/12/13-*.sh, copr-helpers.sh   # unchanged
build/tests/update-check.sh   # was build/zest/tests/
system_files/{etc,usr}/       # zest/ + shared/ merged; system_files/README.md stays in the repo only
custom/zest/*.just            # zest-only/*.just merged in; one system.just
custom/flatpaks/              # unchanged
.github/workflows/build.yml   # was build-zest.yml
.github/scripts/rechunk.sh    # was rechunk-zest.sh
.github/scripts/promote.sh    # new: copies one signed digest's manifest to every release tag
.github/scripts/tests/promote.sh   # new: tests promote.sh against a local throwaway registry
```

**Stale-path check** (run from the repo root):

```bash
git grep -nE 'build/zest|system_files/(zest|shared|bluefin)|zest-only|Containerfile\.zest|build-zest|rechunk-zest|45-zest-recipes|custom/brew|validate-brewfiles|build/bluefin|03-patch-containers|10-sata-max-performance' \
  -- . ':!docs' ':!iso/*.local.toml'
```

When step 1 is done, this prints nothing once lines citing upstream repos
and `git show` commands are filtered out
(`| grep -vE 'ublue-|os/bluefin|projectbluefin|git show'`).

Ruling (Task 2, 2026-12-16): files copied from Bluefin or projectbluefin/common
cite the upstream path, such as `ublue-os/bluefin (system_files/shared/usr/…`.
Those name the other repo's layout, not ours, so they stay, and the check
skips them. The same goes for `git show <commit>:<old path>` commands that
point at a deleted file's history (Task 3).

---

### Task 1: Delete the Bluefin build, and give `just build` to zest

Removing the Bluefin build and its runner, and replacing the Justfile's
`build` recipe, all happen in one commit. That keeps `_rebuild-bib`'s
`(build target_image tag)` dependency working (Justfile, about line 325).

**Files:**
- Delete:
  - `Containerfile` (Bluefin), `build/build.sh` (Bluefin), `build/bluefin/`,
    `build/03-patch-containers-policy.sh`, `system_files/bluefin/`
  - `custom/brew/`, `build/validate-brewfiles.sh`,
    `.github/workflows/validate-brewfiles.yml`
  - `system_files/shared/usr/lib/bootc/kargs.d/10-sata-max-performance.toml`
- Modify:
  - `.pre-commit-config.yaml`: drop the `validate-brewfiles` hook.
  - `Justfile`: drop `audit-brew-dump`, and replace `build` and `build-zest`
    (see step 2).
  - `build/zest/99-checks.sh`: drop the block "Nothing from
    system_files/bluefin/ or build/bluefin/ came along" (about line 133). It
    only guarded against files the repo no longer has, and it would block a
    future `/usr/share/greatlem0n-os/`.

**Interfaces:**
- Produces: `just build [target_image] [tag]`, with defaults `image_name` and
  `default_tag` (`greatlem0n-os`, `stable`). It builds `Containerfile.zest`
  (`Containerfile` after Task 2) as `${target_image}:${tag}`. After a
  successful build, it removes the image that tag pointed to before.
- Produces: the `zest-vm-*` recipes use `localhost/greatlem0n-os:stable`.
  `zest-vm-disk` calls `_build-bib localhost/greatlem0n-os stable qcow2 …`.

- [ ] **Step 1: Write the checks, and see them fail**

```bash
for p in Containerfile build/build.sh build/bluefin system_files/bluefin custom/brew \
  build/validate-brewfiles.sh .github/workflows/validate-brewfiles.yml build/03-patch-containers-policy.sh \
  system_files/shared/usr/lib/bootc/kargs.d/10-sata-max-performance.toml; do
  test ! -e "$p" || echo "STILL THERE: $p"; done
grep -q validate-brewfiles .pre-commit-config.yaml && echo "STILL THERE: hook"
grep -qE '^(audit-brew-dump|build-zest)' Justfile && echo "STILL THERE: recipe"
grep -q 'Nothing from system_files/bluefin' build/zest/99-checks.sh && echo "STILL THERE: guard"
grep -nE 'greatlem0n-os:zest|_build-bib localhost/greatlem0n-os zest' Justfile
```

Expected: 12 `STILL THERE` lines, then the `:zest` lines in the Justfile.

- [ ] **Step 2: Make the changes**

Delete everything with `git rm -r`.

Replace the `build` recipe:
- Signature: `build $target_image=image_name $tag=default_tag:`.
- Body: build-zest's body, with `image="${target_image}:${tag}"` and
  `-f Containerfile.zest`.
- Keep the old-image cleanup, keyed on `$image`.

Then delete `build-zest`.

Update the `zest-vm-*` recipes:
- Every `localhost/greatlem0n-os:zest` becomes `localhost/greatlem0n-os:stable`.
- The `zest` argument in `zest-vm-disk`'s `_build-bib` call becomes `stable`.
- "run 'just build-zest'" becomes "run 'just build'".

Keep the comments next to each edit accurate.

- [ ] **Step 3: Run the checks again**

Expected: no output from step 1's checks. Also:

```bash
just --list >/dev/null && just --summary
just --dry-run rebuild-qcow2 2>&1 | head -5      # resolves build + _build-bib
just --dry-run zest-vm-disk 2>&1 | grep -c stable  # ≥1 (the dry run doesn't read the local toml)
python3 -c 'import yaml; yaml.safe_load(open(".pre-commit-config.yaml"))'
```

Expected:
- the summary prints without errors;
- the `rebuild-qcow2` dry run shows the `podman build` line with
  `-f Containerfile.zest` and `localhost/greatlem0n-os:stable`;
- the count is at least 1.

- [ ] **Step 4: Commit**

Title: `chore: delete the Bluefin build; just build now builds zest`.

---

### Task 2: Fold the folders together

**Files:**
- `git mv Containerfile.zest Containerfile`
- Move everything in `build/zest/` (including `tests/` and `build.sh`) into
  `build/`.
- Move `system_files/zest/{etc,usr}` and `system_files/shared/{etc,usr}` into
  `system_files/{etc,usr}`.
- Merge `custom/zest/zest-only/*.just` into `custom/zest/`: `updates.just`
  moves, and the two `system.just` files become one.
- `git rm build/zest/45-zest-recipes.sh`.
- Modify: `build/build.sh`, `build/02-system-config.sh`, `build/99-checks.sh`,
  `build/tests/update-check.sh`, `Containerfile`, `Justfile` (`-f
  Containerfile`), `validate-flatpaks.yml`, `validate-justfiles.yml`, the
  `build/` regex in `.github/renovate.json5`, and every header comment that
  names an old path.

**Interfaces:**
- Consumes: Task 1's `just build`.
- Produces for Task 3: `Containerfile`, and `build/build.sh` with the phases
  `packages`, `config` and `check`.

- [ ] **Step 1: Write the checks, and see them fail**

```bash
T="$(mktemp -d)"
# a) stale paths outside docs, AGENTS.md and READMEs
git grep -nE 'build/zest|system_files/(zest|shared)|zest-only|Containerfile\.zest|45-zest-recipes' \
  -- . ':!docs' ':!iso/*.local.toml' ':!AGENTS.md' ':!*README.md'
# b) explicit script lists, no globs
grep -nE '\[[0-9]-[0-9]\]\*\.sh' build/build.sh
# c) copy and collision check use only etc/ and usr/
grep -nE 'cp -R /ctx/system_files/\* /' build/build.sh
# d) the zest command still parses with every recipe
{ printf '[private]\ndefault:\n    @true\n'; cat custom/zest/*.just; } > "$T/zest.just" \
  && just --justfile "$T/zest.just" --summary
```

Expected:
- a) prints many lines;
- b) and c) fail, because `build/build.sh` doesn't exist yet;
- d) is missing the `updates.just` recipes.

- [ ] **Step 2: Move the files**

Use `git mv`. If a target already exists, stop and report it. There were no
collisions on 2026-12-16.

- [ ] **Step 3: Rewrite `build/build.sh`**

Keep today's order exactly.

**`packages`:**
1. `10-foundation`, `20-tools`, `22-nerd-font-symbols`, `24-starship`,
   `30-gnome-extensions`, `35-tailscale`;
2. then `04-packages`, `11-vscode`, `12-cloudflared`, `13-claude-desktop`;
3. then `90-cleanup`.

**`config`:**
1. Run the collision check over `/ctx/system_files/etc` and
   `/ctx/system_files/usr` only.
2. `cp -R /ctx/system_files/etc /ctx/system_files/usr /`.
3. Run `02-system-config`.
4. Run `40-flatpaks`, `50-hidden-entries`, `60-services`.
5. `glib-compile-schemas --strict`.
6. `dconf update`, last.

Keep the comments on both compile steps.

**`check`:** `99-checks`.

**`02-system-config.sh`:**
- Drop the `system_files/shared` copy.
- Keep building `/usr/bin/zest` from `custom/zest/*.just`.

**`99-checks.sh`:** change `/ctx/build/zest/` to `/ctx/build/`, in two
places.

- [ ] **Step 4: Update the rest**

**Path rewrites:**
- `build/zest/` → `build/`
- `system_files/zest/` and `system_files/shared/` → `system_files/`
- `custom/zest/zest-only/` → `custom/zest/`
- `Containerfile.zest` → `Containerfile`

Reread each header comment after the rewrite.

**Justfile:** `build` uses `-f Containerfile`.

**Workflow paths:**
- `validate-flatpaks.yml` and `validate-justfiles.yml` follow the move.
- So do the old path strings in `build-zest.yml`: `Containerfile.zest`,
  `system_files/shared|zest`, `build/zest`. Task 3 renames and restructures
  that file.

**Renovate:**
- `'/^build/zest/.+\\.sh$/'` → `'/^build/.+\\.sh$/'`.
- Drop `Containerfile.zest` from `matchFileNames`, so the stale-path check
  passes.

- [ ] **Step 5: Run the checks again**

Expected:
- a), b) and c) print nothing;
- d) lists every recipe, including the updates recipes, with no duplicate
  error.

Also:

```bash
for f in build/*.sh build/tests/*.sh; do bash -n "$f" || echo "FAIL $f"; done
shellcheck build/*.sh build/tests/*.sh   # only the two known SC2016 notes (99-checks.sh)
just --list >/dev/null && just --dry-run rebuild-qcow2 2>&1 | grep -q 'Containerfile' && echo ok
rm -rf "$T"
```

The two SC2016 notes delay expansion to a child shell on purpose. Leave them
as they are.

- [ ] **Step 6: Commit**

Title: `refactor: fold the zest and shared folders into one layout`.

---

### Task 3: One image workflow that publishes one signed digest

**Files:**
- `git rm .github/workflows/build.yml` (Bluefin), then
  `git mv .github/workflows/build-zest.yml .github/workflows/build.yml`
- `git mv .github/scripts/rechunk-zest.sh .github/scripts/rechunk.sh`
- Create: `.github/scripts/promote.sh` and `.github/scripts/tests/promote.sh`
- Modify: `.github/workflows/build.yml`, `.github/renovate.json5`, and
  `validate-shellcheck.yml` (if its path list needs the new test folder)

**Interfaces:**
- Consumes: `Containerfile` and `build/build.sh` from Task 2.
- Produces:
  `.github/scripts/promote.sh <repo> <digest> <tag>...`
  - The digest must be `sha256:` plus 64 hex characters; anything else exits
    1 before touching a tag.
  - For each tag it runs
    `skopeo copy --preserve-digests docker://<repo>@<digest> docker://<repo>:<tag>`,
    then checks that every tag's digest equals `<digest>`.
  - Exit codes: 0 when all match; 1 when a copy fails or a digest differs.
  - It prints `promoted <digest> to <tags>`.
  - It has no test-only options: the test makes its local HTTP registry
    insecure through a temporary `CONTAINERS_REGISTRIES_CONF` (skopeo 1.25
    honors it; checked 2026-12-16).
- Produces for Task 6: a CI summary with the commit SHA, the UTC date used for
  the tags (`DATE`), and `stable digest: sha256:…`.

**Today's behavior (verified 2026-12-16):** each tag is pushed separately.
`:zest` and `zest.20261215` have the same config and all 128 layers, but
different manifests (one keeps chunkah's layer annotations, the other
doesn't), so their digests differ. Each is signed, so nothing is unsigned.
But "same digest" can't be checked, and a tag switch would be seen as a new
image.

- [ ] **Step 1: Write the tests, and see them fail**

**a) `.github/scripts/tests/promote.sh`:**
1. It starts a throwaway registry,
   `podman run -d --rm -p 127.0.0.1:5555:5000 docker.io/library/registry:2`,
   and stops it on exit (`trap`). Remove the registry image afterwards if it
   wasn't there before.
2. It writes a temporary `registries.conf` (`[[registry]]
   location="localhost:5555"`, `insecure=true`) and exports
   `CONTAINERS_REGISTRIES_CONF`.
3. It builds a fixture that stands in for chunkah's output:
   - a tiny image (`FROM scratch` plus one file), copied to an OCI layout
     (`skopeo copy … oci:$T/img`);
   - a layer annotation added with `jq` to its manifest blob, with the
     manifest's new digest and size written into `index.json`, and the blob
     renamed to match;
   - pushed with `skopeo copy --preserve-digests oci:$T/img
     docker://localhost:5555/t:candidate`.

   Save its digest as `D`.
4. It runs `promote.sh localhost:5555/t "$D" stable zest`.
5. It asserts:
   - exit 0;
   - the raw manifests (`skopeo inspect --raw`) of `candidate`, `stable` and
     `zest` are byte-identical;
   - they include the annotation.
6. It runs `promote.sh localhost:5555/t sha256:<64 zeros> stable` and
   `promote.sh localhost:5555/t not-a-digest stable`. Both must exit non-zero,
   and `stable`'s digest must still be `D`.

**b) Workflow assertions:**

```bash
python3 - .github/workflows/build.yml <<'EOF'
import sys, yaml
w = yaml.safe_load(open(sys.argv[1])); on = w.get(True) or w.get("on")
assert "schedule" not in on and "workflow_dispatch" in on
assert "paths" not in (on["pull_request"] or {}), "PRs must always run the required check"
assert "paths-ignore" in on["push"]
assert "Build and push image" in [j.get("name") for j in w["jobs"].values()]
assert w["env"]["DEFAULT_TAG"] == "stable"
steps = [s.get("name","") for j in w["jobs"].values() for s in j["steps"]]
order = [next(i for i,n in enumerate(steps) if k in n) for k in
         ("Push candidate", "Sign", "Verify signature", "Promote", "Verify all tags")]
assert order == sorted(order), order
assert "RELEASE_TAGS" in open(sys.argv[1]).read()
print("ok")
EOF
grep -nE 'Containerfile\.zest|rechunk-zest|build-zest|system_files/shared' .github/workflows/build.yml
```

Expected: test a) fails (no `promote.sh`), and b) fails on the old
`build.yml`.

- [ ] **Step 2: Write `promote.sh`**

Use `set -euo pipefail`. Pass `skopeo copy --preserve-digests` with no
`--format` option. Read digests with `skopeo inspect --format
'{{.Digest}}'`. Add a header comment: what it does, who calls it
(`build.yml`), and why one digest matters (Task 8's switch, the signature,
the summary).

- [ ] **Step 3: Rewrite the workflow**

**Triggers:**
- `pull_request: branches: [main]`, with no paths filter.
- `push: branches: [main]` with the old Bluefin `build.yml`'s `paths-ignore`
  list, verbatim: `**.md`, `.github/renovate.*`,
  `.github/workflows/renovate.yml`, `.github/workflows/validate-*.yml`,
  `.github/workflows/clean.yml`, `LICENSE`, `.gitignore`.
- `workflow_dispatch`.

**Job:** name it `Build and push image`. Set `DEFAULT_TAG: "stable"`.

**Main-branch publishing sequence.** Replace the "Tag for registry", "Push To
GHCR", "Sign" and "Verify" steps with these, all under the existing
`if: github.event_name != 'pull_request' && …default branch` guard:

1. **Read previous manifest:** reads `:stable`, for the summary. On the first
   run, `:stable` is still Bluefin's, so everything shows as new. That's
   expected.
2. **Push candidate:**
   - `DATE` is set once per run (UTC), and
     `RELEASE_TAGS="stable stable.$DATE $DATE zest zest.$DATE"`.
   - `podman push --digestfile "$RUNNER_TEMP/digest" … docker://$IMAGE_FULL:candidate`,
     with the same login as today.
   - The digest file's content is saved as `CANDIDATE_DIGEST` in `$GITHUB_ENV`.
   - Replace the push-to-registry action with this step, so there's no doubt
     about which tag's digest the action outputs.
3. **Install Cosign:** unchanged, v2.6.6.
4. **Sign:** runs once,
   `cosign sign -y --key env://COSIGN_PRIVATE_KEY "$IMAGE_FULL@$CANDIDATE_DIGEST"`.
5. **Verify signature with containers policy:** checks
   `docker://$IMAGE_FULL@$CANDIDATE_DIGEST` once, with:
   - the same policy file as today (`matchRepository`, so the result holds for
     every tag in the repo);
   - the paths `system_files/etc/pki/containers/…` and
     `--registries.d system_files/etc/containers/registries.d`.
6. **Promote:** `bash .github/scripts/promote.sh "$IMAGE_FULL"
   "$CANDIDATE_DIGEST" $RELEASE_TAGS`.
7. **Verify all tags:** for each tag in `$RELEASE_TAGS`, checks that
   `skopeo inspect --format '{{.Digest}}'` equals `$CANDIDATE_DIGEST`. No
   second full-image policy check: one check by digest covers every tag
   carrying that digest.
8. **Build summary:** reads `:stable`. Adds the commit SHA, `DATE`, and
   `stable digest: $CANDIDATE_DIGEST`.

**Failure cases** (say so in a comment above the steps):
- If a run fails after step 2, only `candidate` has moved, and nothing follows
  it.
- If it fails between promote copies, every moved tag is still the signed
  digest.
- Rerunning the workflow finishes the job.
- A failed build can leave one extra version tagged only `candidate`;
  `clean.yml` handles it.

**The rest of the workflow:**
- `org.opencontainers.image.source` → `…/Containerfile`
- version label → `stable.{{date 'YYYYMMDD'}}`
- `-f ./Containerfile`
- `.github/scripts/rechunk.sh`
- Drop "zest:" comments that only explain differences from the old
  `:stable`.
- Keep the queue rule: main runs queue; PR runs cancel older ones. The group
  name changes with the file. Task 6 handles runs of the old workflows that
  are still going.

**Renovate:**
- The chunkah regex's file name → `build\\.yml`.
- `matchFileNames: ['Containerfile']`.
- Update the descriptions.

**Shellcheck in CI:** make sure `validate-shellcheck.yml` covers
`.github/scripts/**`, including the tests folder.

- [ ] **Step 4: Run the tests again**

Expected:
- a) passes;
- b) prints `ok`, and the grep prints nothing.

Also run these on the three scripts:
- `bash -n`, once per file;
- `shellcheck .github/scripts/*.sh .github/scripts/tests/*.sh`, which must
  be clean.

- [ ] **Step 5: Commit**

Title: `ci: build zest as :stable; sign one digest, then promote it to every tag`.

---

### Task 4: Full local build

**Files:** fix whatever the build turns up. Most likely:
- collision-check hits from former `shared` files: add them to
  `intended_overrides` with a comment, or drop our copy if Fedora's file is now
  the same.

**Interfaces:** consumes Tasks 1 to 3. Produces `localhost/greatlem0n-os:stable`.

- [ ] **Step 1: Build**

```bash
T="$(mktemp -d)"; set -o pipefail
just build 2>&1 | tee "$T/build.log" | tail -30; echo "build exit: ${PIPESTATUS[0]}"
```

Expected:
- `build exit: 0`;
- 99-checks passes;
- `bootc container lint --fatal-warnings` passes.

If the build fails, fix the cause (not the check) and rebuild.

- [ ] **Step 2: Check the built image**

```bash
podman run --rm localhost/greatlem0n-os:stable bash -c '
  just --justfile /usr/bin/zest --summary
  test ! -e /README.md && echo no-readme-in-root
  test ! -e /usr/lib/bootc/kargs.d/10-sata-max-performance.toml && echo karg-gone
  test -s /etc/pki/containers/greatlem0n-os.pub && echo key-ok'
cmp cosign.pub system_files/etc/pki/containers/greatlem0n-os.pub && echo repo-key-same
```

Expected:
- the summary includes the updates recipes;
- `no-readme-in-root`, `karg-gone`, `key-ok` and `repo-key-same` all print.

- [ ] **Step 3: Commit any fixes**

Title: `fix: <what the build found>`.

---

### Task 5: Docs for zest alone

**Files:**
- Modify: `AGENTS.md` (rewrite), `README.md`, `build/README.md`,
  `system_files/README.md`, `custom/flatpaks/README.md`,
  `.github/copilot-instructions.md`.

**Interfaces:** none.

- [ ] **Step 1: Write the checks, and see them fail**

```bash
test "$(wc -l < AGENTS.md)" -lt 400 || echo "AGENTS.md too long: $(wc -l < AGENTS.md)"
for h in 'Working With the Maintainer' 'Standing rules' 'Renovate' 'Data SSD' 'cosign' 'Mirror'; do
  grep -qi "$h" AGENTS.md || echo "MISSING: $h"; done
git grep -nE 'build/zest|system_files/(zest|shared|bluefin)|zest-only|Containerfile\.zest|build-zest|rechunk-zest|custom/brew|validate-brewfiles|build/bluefin|ublue-os/bluefin' \
  -- AGENTS.md '*README.md' .github/copilot-instructions.md
```

Expected: "too long" (about 1,140 lines), plus the stale-path lines.

- [ ] **Step 2: Rewrite**

**What AGENTS.md describes:** zest only, as it works now:
- the layout from "File Structure";
- the build phases;
- the `zest` command;
- CI: one signed digest, promoted to all tags, with `:zest` until Task 8;
- updates and signing;
- Renovate.

**Keep, shortened but with their reasons:**
- "Working With the Maintainer", including the Standing rules;
- the memory-mirror notes;
- the cosign v2 pin and why;
- how OSTree merges `/etc`;
- remote access (RDP polkit rule, GDM 51.2);
- update recovery and the staleness warning;
- the data-SSD NCQ facts;
- Flatpak opt-in and FlatPark.

**Add a short recovery procedure** for a build that fails pulling the base
image, or Renovate going quiet for hours:
1. Confirm the registry no longer has the pinned digest:
   `skopeo inspect docker://quay.io/fedora/fedora-silverblue:45@<pinned>`
   fails. Exit 125 alone isn't proof.
2. Read the current digest:
   `skopeo inspect --format '{{.Digest}}' docker://quay.io/fedora/fedora-silverblue:45`.
3. Bump the pin in `Containerfile` and commit.
4. Push with the maintainer's OK, and check the build (2026-12-15 precedent:
   ecd9ae2).

**History:** link to the plan, inventory and specs instead. Keep the short
dated-note style. No topic files (the AI ideas are parked).

**Pronouns:** use they/them in rewritten text about the maintainer.

**README:**
- describe the new layout and `just build`;
- fix "zest is local only" (CI publishes it);
- add Brave to the always-installed apps;
- check the README against `40-flatpaks.sh` and the workflow.

The migration plan's status, the memory note and the AGENTS.md status line
are updated in Task 6 after the push is verified, not here.

- [ ] **Step 3: Run the checks again**

Expected: no output. Then check the links:

```bash
for doc in AGENTS.md README.md build/README.md system_files/README.md custom/flatpaks/README.md; do
  d="$(dirname "$doc")"
  grep -oE '\]\([^)#]+' "$doc" | sed -E 's/^\]\(//' | grep -v '^http' | while read -r l; do
    test -e "$d/$l" || echo "BROKEN in $doc: $l"; done; done
```

Expected: no `BROKEN` lines.

- [ ] **Step 4: Commit**

Title: `docs: rewrite AGENTS.md and READMEs for zest alone`.

---

### Task 6: Push and check (step 1 ends here)

**Interfaces:** consumes Tasks 1 to 5. Produces:
- `TESTED_DIGEST`: the digest the VM booted and passed;
- the status notes.

- [ ] **Step 1: Run the stale-path check**

Use the check from "File Structure". Expected: no output.

- [ ] **Step 2: Ask for the push**

Show the maintainer `git log --oneline origin/main..`, and wait for their OK.

- [ ] **Step 3: Make sure no old publishing run is still going, then push**

An unfinished run of the old `build.yml` (Bluefin) or `build-zest.yml` could
publish after the new workflow and move `:stable` or `:zest` back. Pushes
after ours can't start the old workflows: their files are gone from HEAD,
and schedules use HEAD's files.

```bash
for st in queued in_progress waiting pending requested; do
  curl -fsSL "https://api.github.com/repos/isaiahaguilera/greatlem0n-os/actions/runs?branch=main&status=$st" \
    | python3 -I -c 'import json,sys; [print(r["id"], r["name"], r["status"]) for r in json.load(sys.stdin)["workflow_runs"]]'
done
```

Expected: no line naming `Build Stable Image` or `Build Zest Image`. The runs
API lists workflow names, and those are the old workflows' names. If there is
one, wait for it to finish.
Then:

```bash
git pull --rebase && git push
```

Run the same check again right after the push. The only publishing run
should be the new workflow's for our commit. Use the new file's `name:`, which
Task 3 sets, for example `Build Image`; the job name stays `Build and push
image`. Don't rerun old workflows' runs
afterwards.

- [ ] **Step 4: Watch CI for the pushed commit**

```bash
sha="$(git rev-parse HEAD)"
curl -fsSL "https://api.github.com/repos/isaiahaguilera/greatlem0n-os/actions/runs?head_sha=$sha" \
  | python3 -I -c 'import json,sys; [print(r["id"], r["name"], r["status"], r["conclusion"]) for r in json.load(sys.stdin)["workflow_runs"]]'
curl -fsSL "https://api.github.com/repos/isaiahaguilera/greatlem0n-os/actions/runs/<id>/jobs" \
  | python3 -I -c 'import json,sys; [print(j["name"], j["status"], j["conclusion"]) for j in json.load(sys.stdin)["jobs"]]'
```

Expected: a job named exactly `Build and push image` with `completed
success`, and no other image build.

Then check the tags. Take `DATE` from the run summary; don't work it out
locally, because the run may cross midnight UTC:

```bash
DATE=<from the run summary>
for t in stable stable.$DATE $DATE zest zest.$DATE; do
  printf '%-18s %s\n' "$t" "$(skopeo inspect --format '{{.Digest}}' docker://ghcr.io/isaiahaguilera/greatlem0n-os:$t)"; done
```

Expected: one digest on all five lines, matching the run summary's
`stable digest:`. Note it as `PUBLISHED_DIGEST`.

- [ ] **Step 5: Check the VM**

The maintainer runs `ssh-add` first. Then update the VM with the `ssh … 'sudo
-n bootc upgrade'` command and reboot it. Checklist (there's no tracked
vm-check script; these are its checks):

- `sudo bootc status --format=json` shows:
  - `spec.image.image` = `ghcr.io/isaiahaguilera/greatlem0n-os:zest`;
  - `spec.image.signature` = `containerPolicy`;
  - the booted image digest = `PUBLISHED_DIGEST`.

  Note that digest as `TESTED_DIGEST`.
- `systemctl --failed`: nothing new.
- `zest` lists its recipes, including the updates recipes.
- `systemctl is-active sshd gnome-remote-desktop`.
- `systemctl list-timers 'greatlem0n-update-*'` shows all three timers.
- The maintainer logs in over RDP.

- [ ] **Step 5b: Test Fedora's RDP login rule alone in the VM** (added
  2026-12-16, maintainer's yes)

gnome-remote-desktop 51.1 ships `20-gnome-remote-desktop.rules`, which
grants the RDP login action only when `subject.system_unit` is
`gnome-remote-desktop.service`, a condition that didn't match on the PC on
2026-12-14. Ours (`40-greatlem0n-grd-remote-login.rules`) stays until this
test passes:
1. In the VM: `sudo touch /etc/polkit-1/rules.d/40-greatlem0n-grd-remote-login.rules`
   (an empty file there overrides ours), then `sudo systemctl reload polkit`.
2. The maintainer logs in to the VM over RDP.
3. Remove the empty file in either case:
   `sudo rm /etc/polkit-1/rules.d/40-greatlem0n-grd-remote-login.rules && sudo systemctl reload polkit`.
4. **If the login worked:** a later small change deletes our rule and its
   99-checks lines (on the maintainer's go). **If it was refused**
   ("Not authorized … manage-user-displays" in `journalctl -u gdm`): ours
   stays. Record the result in the plan and AGENTS.md.

**Result (2026-12-16, VM on `stable.20261216`, `sha256:c2e04c53…`):** passed.
Remote Login was turned on in the VM for the test (it had never been on in
the VM's logged boots). A baseline RDP login worked with both rules. With our
rule overridden (22:29 UTC), `pkcheck` for the gnome-remote-desktop process
answered yes, and the maintainer's RDP login at 22:30 worked: no "Not
authorized" from GDM or polkit. The override was removed afterwards. So on
this image polkit does fill in `subject.system_unit`, unlike the PC's
pkcheck test on 2026-12-14 (an older image). Removing our rule is a later
small change, on the maintainer's go. **Done 2026-12-16** (maintainer's go):
the rule is deleted, and 99-checks.sh now loads Fedora's rule and checks it
grants the service and nothing else.

**Correction and second test (2026-12-17, VM on `stable.20261217`,
`sha256:dc38f61e…`, our rule gone from the image):** `pkcheck --process
<gnome-remote-desktop PID>` answers `auth_admin`. A temporary probe rule in
the VM showed why: for a subject given by PID, polkit leaves
`subject.system_unit` empty, so Fedora's rule can't match in a pkcheck test.
GDM's real check comes over D-Bus, where polkit fills it in. The "pkcheck
answered yes" above can't have come from Fedora's rule, and the 2026-12-14
pkcheck on the PC was the same false negative. The maintainer's real RDP
login worked, with no "Not authorized" in the journal: an RDP login is the
only valid test of this rule. The probe was removed.

- [ ] **Step 6: Before the PC reboots**

Compare the PC's staged digest (`sudo bootc status --format=json`,
`status.staged`) with `TESTED_DIGEST`:
- **They're the same:** fine to reboot.
- **They differ:** a newer build arrived. Test that one in the VM first.
- **Nothing is staged:** wait for 04:00, or run `sudo bootc upgrade`
  deliberately. Then compare again.

After the reboot, run the usual checks:
- signature `containerPolicy`, services, timers, RDP, Tailscale, quadlets
  (Minecraft being off is expected);
- the VM `greatlem0n-zest` is running.

- [ ] **Step 7: Record it**

Add a status line to the migration plan ("step 1 done" with the date,
commit range and `TESTED_DIGEST`). Update the memory note
`plan-silverblue-migration.md` and its `MEMORY.md` line, and AGENTS.md's
status line. Commit; that change is docs only, so it starts no build. Ask
before pushing it.

---

## Step 1b (separate push after Task 6)

### Task 7: Slim the VM host packages

**Dropped 2026-12-16 (maintainer: "keep it").** It was built and passed
locally, then dropped before pushing: the packages are only used on the PC
(the VM doesn't host VMs), so the test VM can't check this change and the
first real test would be the headless PC. The gain was small: on the
Silverblue 45 base, with `stow`, 219 packages / 290 MiB before, 136 / 237 MiB
after. Keeping them costs two local-only iSCSI sockets and a setuid
`fusermount-glusterfs`. The attempt is commit 475ca42 (never pushed).

This is its own push, and it only starts on the maintainer's separate go
after Task 6 has run cleanly. The first real test of new libvirt and QEMU
packages on the host is the PC reboot. Keeping it apart means a problem only
needs this one change rolled back or reverted.

**Files:**
- Modify: `build/04-packages.sh` and `build/99-checks.sh` (the
  `require_pkg` list near the old line 125, plus a new block).

**Interfaces:** the image must still host `greatlem0n-zest`. Its devices
(from `virsh dumpxml`, 2026-12-16):
- spice graphics, with spice audio and a spicevmc channel;
- virtio-vga;
- 2 spicevmc USB redirect devices;
- ich9 sound;
- qemu-xhci;
- virtio disk, network, RNG and balloon;
- tpm-crb (emulator);
- itco watchdog;
- Secure Boot OVMF.

The PC hosts no other VM.

- [ ] **Step 1: Write the checks in `99-checks.sh`**

Add `require_pkg`:
- `libvirt-daemon-driver-qemu`, `-network`, `-nodedev`, `-nwfilter`,
  `-secret`, `-interface`, `-storage-core`;
- `libvirt-daemon-config-network`, `libvirt-client`;
- `qemu-kvm-core`, `qemu-ui-spice-core`, `qemu-char-spice`,
  `qemu-audio-spice`;
- `qemu-device-display-virtio-vga`, `qemu-device-display-virtio-gpu`,
  `qemu-device-usb-redirect`;
- `edk2-ovmf`, `swtpm`, `swtpm-tools`, `virt-install`, `git-core`.

Add `forbid_pkg`:
- `libvirt-daemon-kvm`, `qemu-kvm`;
- the gluster, rbd, iscsi, iscsi-direct and mpath storage drivers;
- `qemu-ui-gtk`, `qemu-ui-sdl`, `qemu-audio-pa`;
- `git`.

Add a QEMU device check:

```bash
command -v qemu-kvm >/dev/null || fail "qemu-kvm is missing (qemu-system-x86-core)"
qemu_devices="$(qemu-kvm -device help 2>&1)" || fail "qemu-kvm -device help failed"
for dev in virtio-vga usb-redir ich9-intel-hda qemu-xhci tpm-crb virtio-rng-pci virtio-balloon-pci; do
    grep -q "\"$dev\"" <<<"$qemu_devices" || fail "qemu-kvm has no $dev device (VM greatlem0n-zest uses it)"
done
```

In the old `require_pkg` list (Task 2 skeleton block, about line 124):
- remove `libvirt-daemon-kvm` and `qemu-kvm`;
- change `git` to `git-core`.

Otherwise `require_pkg git` and `forbid_pkg git` contradict each other.

The `require_tmpfiles` libvirt list can pass even with a driver missing,
because our own tmpfiles file creates those folders. The package checks
cover drivers, so add a comment saying so there.

Baseline (expected failing state): `rpm -q libvirt-daemon-kvm qemu-kvm` on the
PC prints both packages, so the new `forbid_pkg` line would fail there.
`qemu-kvm -device help` on the PC lists all 7 devices (checked 2026-12-16).

- [ ] **Step 2: Change `build/04-packages.sh`**

Replace `git`, `libvirt-daemon-kvm` and `qemu-kvm` with the `require_pkg`
list. Add a comment naming which VM device each QEMU module serves.
`stow` needs Perl anyway, so say so in the commit body.

- [ ] **Step 3: Measure, then build**

```bash
podman run --rm quay.io/fedora/fedora:45 bash -c \
  'dnf5 install -y --assumeno <old list> | grep -E "^Install|Total size"; dnf5 install -y --assumeno <new list> | grep -E "^Install|Total size"'
```

Note both package counts and sizes for the commit body. Remove the Fedora
image afterwards if it wasn't there before. Then run Task 4, step 1 (the full
build, with `pipefail`).

Expected: `build exit: 0`, and the device check passes inside the image.

- [ ] **Step 4: Commit, push and check**

Commit title: `feat: slim the VM host packages to what greatlem0n-zest uses`.

Ask the maintainer before pushing. After the push, run Task 6, steps 4 to 6.
The real test comes after the PC reboots:
- `sudo virsh -c qemu:///system start greatlem0n-zest` (or it's already
  running);
- `virsh domstate` shows `running`;
- SSH and RDP into the VM work;
- `systemctl --failed` lists nothing new.

If the VM won't start, run `sudo bootc rollback`, reboot, and revert this
commit.

A nested test guest inside the VM isn't used, even though nested
virtualization is on. The only thing the PC hosts is this test VM, and
rollback brings the old packages back.

---

## Step 2 (only on the maintainer's go)

### Task 8: Move the machines to `:stable`, then retire `:zest`

**Steps 1–2 done 2026-12-16 (maintainer's go):** both tags had
`sha256:c2e04c53…`. The VM switched, rebooted and passed (`:stable`,
`containerPolicy`, no failed units). Afterwards its autostart was turned
off and it was shut down: it's an on-demand test bench now (see AGENTS.md,
"Testing"). The PC switched with the same digest staged, rebooted onto `:stable` the
same day and passed its checks (only the two known failed units).

- [ ] **Step 1: The VM**

Run
`sudo bootc switch --enforce-container-sigpolicy ghcr.io/isaiahaguilera/greatlem0n-os:stable`.
The switch reads the tag at that moment, so before rebooting, check that the
staged deployment's digest (`bootc status --format=json`, `status.staged`)
is the digest you meant to switch to. Then reboot. Check it against Task 6,
step 5's checklist, with `spec.image.image` now ending in `:stable`. That
booted digest is the VM's new tested digest.

- [ ] **Step 2: The PC**

Run these checks first:
- `:stable` and `:zest` have the same digest;
- that digest is the PC's booted digest, or one the VM has passed;
- nothing different is staged.

Then run the same switch on the PC. Before rebooting, the staged digest
must equal the VM's booted and tested digest; if it doesn't, test that one
in the VM first. Reboot, and do the usual checks.

- [ ] **Step 3: About a week later, on the maintainer's go**

Before this step, it's worth seeing:
- a kernel update booted;
- a Sunday's weekly jobs run;
- fresh backups;
- remote access working;
- automatic updates working under `:stable`.

These are suggestions; the maintainer decides.

Then:
1. Drop `zest zest.$DATE` from `RELEASE_TAGS`, which removes them from both
   promotion and the digest check. Update AGENTS.md's CI section.
2. `sudo ostree admin pin --unpin <index>` for Bluefin. Check
   `rpm-ostree status` for the index first.
3. Commit, and ask before pushing.

---

## Changes after review (2026-12-16)

[Codex's review](../../2026-12-16-make-zest-official-review.md) checked against
the repo:

- **Separate manifests per tag:** confirmed on GHCR. Fixed by "sign once,
  verify, then promote with `--preserve-digests`" (Task 3).
- **Tags moving before signing:** confirmed. Fixed by the same sequence.
- **Justfile `build` dependency:** confirmed, along with the `zest` argument
  in `zest-vm-disk`. Fixed by Task 1, which replaces both in one commit.
- **QEMU path:** confirmed. `/usr/libexec/qemu-kvm` doesn't exist; it's
  `/usr/bin/qemu-kvm`. Fixed in Task 7.
- **VM host test only after the PC reboot:** VM slimming moved to its own
  push (Task 7). Not done: the nested-guest test.
- **The PC could boot an untested digest:** fixed by Task 6, step 6.
- **Smaller fixes:**
  - copy only `etc/` and `usr/` (or `system_files/README.md` lands in `/`);
  - `dconf update` stays last;
  - `mktemp`;
  - one `bash -n` per file;
  - `pipefail`;
  - status recorded after the push;
  - CI job-name check;
  - an explicit VM checklist;
  - the README fixes.
- **Not taken now:** splitting `99-checks.sh` into topic files (after the
  migration, if ever).

**Discussion with Codex, 2026-12-16 (gpt-6.3-astra, high effort; 2 rounds,
no disagreement left).** Agreed changes:

- **Publishing (Task 3):**
  - Promotion takes the verified digest rather than re-reading a tag.
  - The digest comes from `podman push --digestfile`.
  - The candidate is a fixed `candidate` tag, so no release tag is ever
    unsigned.
  - One policy check by digest, then a digest check per tag.
  - One `RELEASE_TAGS` list.
  - The promote test uses an annotated OCI fixture and a temporary
    `registries.conf`.
- **Task 2:** also rewrites the old path strings in `build-zest.yml` and
  `renovate.json5`.
- **Task 5:** AGENTS.md gets a recovery procedure for a base digest Fedora has
  deleted.
- **Task 6:**
  - Before pushing, check that no old publishing run is still going.
  - Check again after the push.
  - Take `DATE` from the run summary.
- **Task 7:** only on a separate go. `git` becomes `git-core` in the old
  requirement too.
- **Task 8:** compare the staged digest after `bootc switch` and before the
  reboot.

**Kept, as Codex also recommends:**
- the three build phases;
- Renovate-driven builds with no schedule;
- chunkah with its exit rule;
- staging without automatic reboot;
- the staleness warning;
- the folder fold.

**Not verified in a read-only review:** live GHCR behavior, and the cleanup
action's counting of a version tagged only `candidate`.
