# Review of the plan to make Zest official

Reviewed on 2026-12-16 at commit `54ef52c`. This is an independent review of the
[implementation plan](superpowers/plans/2026-12-16-make-zest-official.md)
and its [approved design](superpowers/specs/2026-12-16-make-zest-official-design.md).
The recommendations below are open for review. The maintainer has not approved
changes to the design, release process or timing of the VM package work.

## Assessment

Proceed with the Silverblue consolidation after correcting the plan. The PC
has already switched to Zest. Keeping two tags temporarily lets the repository
cleanup and the machine switches happen independently. Keep the separate
approval for Step 2 and the pinned Bluefin fallback.

The strongest parts of the repo are the checks for actual desktop and shell
behavior, the tests added after OSTree and SELinux failures, signature
verification with the policy the machines use, and automatic staging without
automatic reboots. Preserve those protections through the move. The explicit
build order, unfiltered required PR check and expanded file collision check
are good choices. Keep unrelated features parked.

The main risks are publishing the wrong manifest, breaking local build recipes
and discovering a VM host regression only after rebooting the daily driver.
File paths and line numbers below refer to the reviewed commit. After the
move, use `git show 54ef52c:path/to/file` to inspect the original files.

## 1. One build does not guarantee one published digest

[Task 3](superpowers/plans/2026-12-16-make-zest-official.md#L378) assumes
all five tags will have one digest. Tasks 7 and 8 depend on that assumption.
The current workflow documents the opposite in
`.github/workflows/build-zest.yml` lines 268–272. After rechunking, the
separate pushes for `:zest` and its dated tag produced different manifests.
Commit `8c6ade3` fixed verification by checking each tag individually.
It did not change how those manifests were published.

Publish one candidate in the same GHCR repository. Capture its registry
digest, sign it, verify it and promote that exact manifest to the release
tags. [Skopeo's `--preserve-digests` option](https://github.com/podman-container-tools/skopeo/blob/main/docs/skopeo-copy.1.md)
fails a copy if the digest would change. Test the promotion method with
rechunked output and the plain-image fallback. After promotion, assert that
all five remote digests equal the candidate digest and retain the signature
checks by tag. Record the commit and digest in the build summary.

**Review decision.** Require digest equality in CI. The present push loop
doesn't guarantee the equality the machine switch depends on.

## 2. The current push order can leave unsigned release tags

The workflow pushes production tags at line 232, installs Cosign at 247,
signs at 253 and verifies at 272. A failure between these steps can move a
tag even when the run ends red. Queueing main runs prevents cancellation by
a newer push, but installation and signing can still fail. A machine
enforcing the policy should reject that update.

Use the candidate from finding 1. Verify the signed digest with the
containers policy before moving either live tag. Keep the Cosign v2 pin and
update both the public key and `registries.d` paths when `shared/` disappears
(workflow lines 278 and 287). A successful `cosign verify` alone does not
exercise the policy used by bootc.

Test failure before promotion with disposable tags. Both old release tags
should stay unchanged. Updating several tags takes separate operations, so
also define how to finish or reverse a partial promotion. Record the previous
digests and block the machine switch while the two live tags disagree.

**Review decision.** Approve a change to the publishing sequence if the
design's requirement that `:stable` never point at an unsigned image stands.

## 3. Tasks 1 and 2 both break the Justfile

`Justfile` line 325 declares `(build target_image tag)` as a dependency of
`_rebuild-bib`. I reproduced both failures with just 1.59.0 by feeding an
edited copy to the parser in memory.

| Proposed state | Parser result |
| --- | --- |
| Task 1 removes `build` | Unknown dependency `build` |
| Task 2 renames the zero-argument `build-zest` to `build` | Dependency passes two arguments to a recipe accepting zero |
| Replacement keeps the existing parameters | Parses successfully |

Replace both recipes in one commit. Keep
`build $target_image=image_name $tag=default_tag:` and use those arguments
for the image being built, inspected and cleaned up. Check the default
local tag and the explicit arguments used by the disk rebuild recipes.
At line 133, `zest-vm-disk` supplies `zest` as a separate argument to
`_build-bib`. Replacing only strings containing `:zest` misses it.

The design also asks for buildable commits. Task 1 retains the Bluefin
Containerfile while removing its runner. Move that removal into the same
commit as its replacement, or reorder the work to keep a working build.

**Recommendation.** Make the replacement atomic in Git. Check `just --list`,
`just --summary` and the dry runs of the disk recipes at each commit.

## 4. The QEMU device check calls a missing executable

[Task 4](superpowers/plans/2026-12-16-make-zest-official.md#L435) calls
`/usr/libexec/qemu-kvm`. That path is absent on the Fedora 45 host.
`/usr/bin/qemu-kvm` exists and lists all seven devices from the proposed
test. Fedora's [x86 core package](https://packages.fedoraproject.org/pkgs/qemu/qemu-system-x86-core/fedora-45.html)
owns the executable. The proposed [qemu-kvm-core metapackage](https://packages.fedoraproject.org/pkgs/qemu/qemu-kvm-core/)
is valid and pulls in that architecture-specific package.

The following checks only inspect the installed package and device list.

```bash
command -v qemu-kvm
rpm -qf /usr/bin/qemu-kvm
qemu-kvm -device help
```

**Recommendation.** Use `qemu-kvm -device help` and report a failed invocation
explicitly. Repeat the device assertions inside the slimmed image. The host
result is a baseline for the current package set.

## 5. The first real VM host test comes after the PC reboot

Task 7 step 5 tests the new image as a guest while the PC still provides the
old libvirt and QEMU packages. Step 6 is the first time the new packages
actually host the VM. Device enumeration cannot show whether the default
network, storage, libvirt sockets, Secure Boot firmware, TPM or SPICE work
together. The repo's own tmpfiles entries also supply the directories
checked by `require_tmpfiles`, so that check can pass with a driver missing.

Prefer a separate package change after consolidation. If the work stays in
this round and nested virtualization is available, start a disposable guest
from the updated VM before rebooting the PC. Exercise a comparable machine
configuration, including networking and a real disk. Keep the final check
of the existing VM on the PC, including SSH and RDP, and retain rollback.

**Maintainer decision.** Keep the package savings in this round or isolate
the host change. I favor isolating it. The estimated 70 MB saving in the
[migration plan](silverblue-migration-plan.md#making-it-official) has not
been measured against the proposed image.

## 6. Check the digest the PC will actually boot

Task 7 allows the PC to reboot after testing the VM. Renovate runs every
six hours and also on changes to `.github/renovate.json5`, which this work
edits. Another build could move both tags together between the VM test and
the PC's 04:00 staging run. The tags could still match each other.

1. Record the successful CI commit and published digest.
2. Confirm that the VM booted that digest with the expected registry
   reference and `containerPolicy`. Run the service, SSH and RDP checks.
3. Immediately before rebooting the PC, compare its staged digest to the
   VM's tested digest. If it differs, test the new digest first. If nothing
   is staged, wait for staging or deliberately stage the tested update.
4. Repeat the comparison for Task 8. If the switch is intended to change
   only the tracked tag, compare the PC's booted digest as well.

The existing `zest toggle-updates` recipe can help control timing. It also
pauses automatic Flatpak and Homebrew updates. If used, record the original
state and restore it after verification.

**Recommendation.** Use the VM's booted digest as the reference for the
PC reboot. Comparing two moving registry tags alone leaves a gap.

## Smaller corrections to the plan

| Location | Finding and recommended correction |
| --- | --- |
| Task 2, config copy | `cp -R /ctx/system_files/* /` would install `system_files/README.md` as `/README.md`. Use the same explicit roots for copying and collision detection, currently `etc/` and `usr/`. |
| Task 2, config order | Preserve `dconf update` after the strict schema compilation. See `build/zest/build.sh` lines 92–96 and the compiled database checks in `99-checks.sh`. |
| Tasks 2 and 5 | Replace the hardcoded Claude session scratch paths with a fresh temporary directory for the run. |
| Task 2, syntax check | `bash -n build/*.sh build/tests/*.sh` parses only the first file. Invoke Bash separately for each script. |
| Task 5, build log | Enable `pipefail` and check the pipeline status before accepting `just build ... \| tee ... \| tail`. A successful `tail` can hide a failed build. |
| Task 6, status | Record Step 1 as complete only after Task 7 publishes and verifies it. Leave the machine switch pending until separately approved. |
| Task 7, CI monitoring | The runs API returns workflow names. Check the run for the pushed SHA and inspect its jobs for the exact required name `Build and push image`. |
| Tasks 7 and 8, VM checks | The [earlier procedure](superpowers/plans/2026-12-08-ci-chunk-3.md#L76) describes a scratch `vm-check.sh` tied to `:zest`. No tracked script was found. Provide a reproducible checklist or script accepting the expected tag and digest. |

**Recommendation.** Correct these details in the execution instructions
before relying on the checks. They do not require a new OS feature.

## Rollout and maintenance

My preferred sequence is to correct the plan, consolidate the repository,
verify signed dual-tag publishing, test the same digest on the VM and PC,
then switch both machines on the maintainer's separate approval. Follow
with the isolated VM package change if approved.

Before retiring `:zest` and unpinning Bluefin, look for a successful kernel
update and reboot, a Sunday maintenance cycle, fresh backups, working remote
access and successful automatic updates under `:stable`. These are proposed
confidence checks for removing the fallback. The maintainer already chose
to start the cleanup early.

Keep the planned shorter `AGENTS.md` and preserve the reasoning behind
signing compatibility, OSTree merge behavior, remote access, update recovery
and the SSD workaround. The current README still describes Zest as local
only and omits Brave from the always-installed apps. Reconcile that with
the actual workflow and image checks during Task 6.

Longer term, consider splitting the 1,018-line `build/zest/99-checks.sh`
into topical tests while keeping shared helpers and failure reporting in
one runner. The existing `tests/update-check.sh` is a useful precedent.
This can wait until after the migration.

## Evidence and limits

| Read-only check at `54ef52c` | Result |
| --- | --- |
| Bash syntax, each of 25 build and CI scripts | Passed |
| YAML parsing, 12 files | Passed |
| Current Justfile parsing and formatting of the Justfile and Zest recipes | Passed |
| Combined Zest recipe parsing | Passed, seven public recipes |
| Relative file paths shared by the two system file trees | No duplicates. Fedora image collisions still need a full build. |
| `cosign.pub` and the public key in `system_files/shared/etc/pki/containers/` | Identical |
| Existing host QEMU device list | All seven proposed names present |
| ShellCheck 0.11.0 | Two SC2016 findings at `build/zest/99-checks.sh` lines 572 and 961. Both appear to defer expansion intentionally to a child shell. Preserve that behavior when addressing them. |

The review did not build an image, resolve the slimmed package transaction,
publish to GHCR, switch a deployment or start a VM. The manifest behavior
comes from the repo's workflow and commit history. The proposed publication
method still needs a live test.

## Bottom line

Keep the consolidation and two-stage rollout. Correct the Justfile and
QEMU checks, verify one signed manifest before moving production tags,
and compare the PC's staged digest with the VM's tested digest. The main
decisions for the maintainer are whether to change the publishing sequence
and whether to defer VM package slimming.
