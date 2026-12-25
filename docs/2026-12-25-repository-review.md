# Repository review for Claude

Reviewed 2026-12-25 at `4e8519d`. All line numbers refer to that commit.
These are recommendations for review. No changes to the image, release
process or machines have been approved by this document.

## Outcome (2026-12-25)

Checked against the code and decided with the maintainer. Every failure we tried
to reproduce was real.

- **Done:** 2 (policy), 5 (local checks and ShellCheck coverage), 7 (both
  Flatpak cases), the VM and README parts of 1, and the documentation fixes.
- **Done, but smaller:** 3 (`stable` is promoted last, plus recovery notes; no
  guard against old runs and no test registry in pull requests), 4 and 6 (the
  clean-up recipes and the disk image workflow were unused, so they were
  deleted), 8 (`toggle-sudo` stops on errors; nothing for several administrators).
- **Not done, on purpose:** more SSH settings checks (the PC offers no password
  login), keeping an existing masquerade rule in the exit-node recipe, and
  splitting up `99-checks.sh`. Don't propose these again without a new reason.

## Verdict

**Keep the design. Claude has stayed on track.** The [original goals](silverblue-migration-plan.md#requirements-from-the-maintainer-2026-12-01)
were a daily GNOME desktop that also runs a home server, reliable remote
access, little routine maintenance and control over when it reboots.
The biggest remaining risk is relying on a successful check or a failed
release to tell you what the headless machine will actually boot.

| Goal | What to keep |
| --- | --- |
| A manageable Fedora image | One Silverblue 45 base, explicit package and config phases, the file collision check and strict schema compilation. The [Bluefin inventory](bluefin-inventory.md) explains why the retained pieces are here. |
| Remote access and recovery | The separate GDM and desktop power defaults, exact polkit action matches, simulated sessions and a real RDP login on the VM. Keep the full virtualization packages. A guest cannot prove the host will run it. |
| Low maintenance | Renovate for routine updates, manual Fedora major upgrades, the three 4 am timers, staging without reboot and the staleness warning. Keep firmware installs manual. |
| Trustworthy releases | The [previous review](2026-12-16-make-zest-official-review.md) led to one signed candidate digest, verification before promotion, and comparison of the VM's booted digest with the PC's staged digest. Keep all three, including the Cosign v2 hold. |
| Personal desktop without host-specific automation | Seven small `zest` commands, opt-in Flatpaks, user-overridable defaults and pinned Proton programs. Keep account setup, workloads, credentials and sync logic outside the public image. |

## Address first

### 1. Make the headless switch and VM instructions safe to follow

[README lines 40–61](../README.md#L40) go straight from switching to
rebooting. The image enables SSH and ships a drop-in to disable SSH password
and root login. The maintainer sets Remote Login credentials. Someone relying on
a password or assuming RDP is ready could lose their only way back.

The [Justfile](../Justfile#L141) also recreates the VM with `--autostart`.
Its public `zest-vm-update` recipe loads a local image, can switch the guest
to `containers-storage`, prunes images and reboots. That was useful during
the migration. It contradicts the [current test procedure](../AGENTS.md#testing)
for the on-demand VM following the signed registry tag.

- Put the prerequisites before the reboot. Verify a second, key-authenticated
  SSH login as an administrator, confirm a recovery route and inspect the
  staged image and digest. Separate first-time setup from updating a machine
  that already trusts this repository. Explain how to establish trust first
  or explicitly identify the first pull as relying on the old system's
  [containers policy](https://bootc.dev/bootc/security.html). A key delivered
  in the new image cannot authenticate that first download retroactively.
- Make the normal VM path follow registry `:stable` with autostart off.
  Separate any local-image experiment behind an explicit choice. Have the
  routine path stop on an unexpected transport or image. Document how a new
  locally built guest becomes a registry subscriber.
- **Acceptance test** — Inspect the effective SSH settings in the VM and
  verify a real key login. The build currently checks the drop-in's existence
  at [lines 129–131](../build/99-checks.sh#L129). [OpenSSH reads the first
  value for most options](https://man.openbsd.org/sshd_config.5), and
  keyboard-interactive is separate from password authentication. Confirm
  `containerPolicy`, the registry reference, SSH, a complete RDP login,
  `zest`, failed units and timers after reboot. Compare the tested digest
  against the PC's staged digest immediately before the PC reboots. Shut
  the VM down after testing.

### 2. Test the policy that will ship

The [shipped policy](../system_files/etc/containers/policy.json) has the
expected repository, key path and `matchRepository` identity today. The
two public key files match. However, [build.yml lines 269–284](../.github/workflows/build.yml#L269)
construct a separate policy. The [image assertions](../build/99-checks.sh#L141)
check the rule type, default and transport fallbacks. I ran those assertions
on temporary copies with a nonexistent key path and, separately, a changed
identity rule. Both passed. A future edit could leave CI green and the
installed machine unable to accept its next update.

- Assert the complete repository rule and compare the public keys in CI.
  Build the verification policy from the checked-in rule, changing only
  the validated key path for the runner. Keep the CI default restrictive
  and the existing machine policy for unrelated containers intact.
- **Acceptance test** — Both altered copies must fail before publication.
  Keep the actual Skopeo check with the shipped registries configuration.
  Test any signing change separately under the existing approval rules.

### 3. Make release failures recoverable without guessing

[The workflow header](../.github/workflows/build.yml#L7) and AGENTS.md say
a failed run leaves release tags alone. The later workflow comment is more
accurate. [Promotion](../.github/scripts/promote.sh#L54) copies one tag at a
time, with `stable` first. With a stand-in for Skopeo I let that copy succeed
and failed the second. The script exited 1 before the third copy. A summary
failure can also turn a fully published run red. The signature check still
precedes every release copy.

| Where it failed | What to check before trying again |
| --- | --- |
| Before promotion | Release tags are unchanged by this run. Diagnose the build, candidate push or verification failure. |
| During promotion | Compare all three remote digests with the verified candidate digest recorded in the run. Check what the PC already staged. |
| Final verification or summary | Inspect remote digests first. The release may already be complete. |

Promote the dated tags first and `stable` last to reduce exposure. Record the
previous and candidate digests before copying. A full rerun rebuilds the
image and can produce a different digest or UTC date. [GitHub also reuses
the original commit and ref](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs).
Queueing serializes runs, but an old rerun can still replace a newer release
if it builds. Prefer a fresh run from current main for a replacement build.
Guard against superseded image inputs while allowing intervening docs-only
commits. Never assume the mutable `:candidate` still names the failed run.

**Acceptance test** — Extend the [promotion tests](../.github/scripts/tests/promote.sh#L84)
to cover today's three tags, a second-copy failure, retrying the same verified
digest and an obsolete run. Exercise promotion in PRs with a disposable
registry and no publishing credentials. Keep the required job name.

### 4. Limit what local cleanup can delete

[Justfile lines 35–51](../Justfile#L35) recursively remove anything matching
`*_build*`. In a temporary directory that pattern selected both
`_build-bib.scratch` and an unrelated `my_build_notes.md`. I tested the expansion only.
The final `rm -f output/` also fails when `output` is a directory.

Restrict cleanup to known generated paths. Preserve disk images by default
and make their removal explicit. Test with unrelated files, a populated
output directory and no build artifacts. A second cleanup should succeed
without changing anything.

## Fix next

### 5. Return failure when local checks report errors

In temporary copies, [`just check`](../Justfile#L15) reported a malformed
recipe and [`just lint`](../Justfile#L397) reported ShellCheck errors.
**Both exited 0.** The final root check hides the earlier failure, and
`find -exec … \;` does not propagate individual failures. Collect files
explicitly, quote paths and propagate failures. Include extensionless runtime
helpers and profile scripts in [CI](../.github/workflows/validate-shellcheck.yml#L6).
The current loop also passes on zero matches, contrary to AGENTS.md.
Test a bad file, an empty list and a clean tree.

### 6. Use the same verified inputs for both disk formats

[Both jobs](../.github/workflows/build-disk.yml#L52) independently pull a
mutable tag and use an unpinned privileged builder despite the
[local pin](../Justfile#L3). Resolve and verify one source digest for both
outputs, share the builder pin and record both digests. Pass the tag through
[an environment variable](https://docs.github.com/en/actions/reference/security/secure-use),
validate it and quote arguments. Test rejection of invalid input and
agreement of both artifacts even if the source tag advances. Check the
[ISO's fixed stable target](../iso/iso.toml) when requesting a dated build.

### 7. Cover two Flatpak edge cases

- [The preinstall service](../system_files/usr/lib/systemd/system/flatpak-preinstall.service#L23)
  retries after failure but has no start timeout.
  [Oneshot services default to no timeout](https://www.freedesktop.org/software/systemd/man/255/systemd.service.html#TimeoutStartSec=).
  A hung download may never reach retry. Allow ample time for a large first
  install and test a stalled download and recovery. Keep this separate from
  the 4 am update toggle.
- A test section without `Branch` produced `stable` in
  [the workflow](../.github/workflows/validate-flatpaks.yml#L40). The
  [Flatpak reference](https://docs.flatpak.org/en/latest/flatpak-command-reference.html#flatpak-preinstall)
  and local manual specify `master`. All current entries are explicit.
  Require a branch or match Flatpak's default, then test an omitted branch
  and a versioned runtime.

### 8. Preserve settings the recipes did not create

[`toggle-sudo`](../system_files/usr/bin/toggle-passwordless-sudo#L17)
removes one shared file regardless of who owns the rule and can report
success after a failed write. [The exit-node recipe](../custom/zest/tailscale.just#L13)
removes masquerading even if it was already enabled. Preserve existing
state, check errors and test two administrators and a preconfigured firewall
with fixtures. Avoid live changes during these tests.

## Keep the maintenance work small

- Keep public notes focused on image decisions. The instruction in
  [Maintainer Notes](../AGENTS.md#maintainer-notes) to mirror every memory
  is broader than the [privacy rule](../AGENTS.md#companion-repo-dotfiles).
  Limit it to publishable project decisions. Review the existing machine
  notes with the maintainer before moving or deleting anything.
- Correct the README's retired `:zest` tag, ignored pushes and optional
  rechunking fallback. Label the [migration plan](silverblue-migration-plan.md)
  as historical and point to the [completed rollout](superpowers/plans/2026-12-16-make-zest-official.md#L946).
  The reboot reminder measures the running image's age while an update is
  staged. It does not measure time since staging. Keep that behavior and
  correct AGENTS.md.
- Keep the [Proton plan](proton-apps-plan.md) open for real sign-in and
  connector tests. A version-feed failure can leave one app stale while
  fresh Fedora builds keep the image warning quiet. A pinned download
  outage can still stop the build. Preserve automatic updates and keep
  private compatibility tests with the scripts that consume the CLI.
- Extract checks from the 1,100-line build script as those areas change,
  following [the update tests](../build/tests/update-check.sh). Keep one
  runner and one failure report. Avoid a broad rewrite or revisiting
  parked projects.

## Evidence and limits

Reviewed the 139 tracked paths across the image, runtime files, recipes,
disk templates, workflows, dependency rules, tests and documentation.
Used the dated plans as history and [AGENTS.md](../AGENTS.md) for current
decisions. The last image-changing commit was `4db4bff`. Its [Build Image
run](https://github.com/isaiahaguilera/greatlem0n-os/actions/runs/51729332079)
passed. The four subsequent local commits were documentation only.

- 31 update and notification tests and 21 simulated cases for the repo's
  polkit rules passed. The combined `zest` recipes parsed. Just formatting,
  fish syntax, separate Bash syntax checks on 34 files and verification of
  the tracked system services, paths and timers passed.
- ShellCheck passed on CI's current scope. Wider checking flagged SC2086 at
  [generator line 67](../system_files/usr/lib/systemd/system-generators/coreos-sulogin-force-generator#L67).
  Quote the argument when expanding CI coverage.
- Parsed the YAML, tracked TOML and example, policy JSON, fastfetch JSONC,
  wallpaper XML and Flatpak lists. The four custom Renovate patterns
  matched seven expected declarations locally. This does not test feeds.
- No fresh image build, real registry promotion, disk creation, VM boot,
  remote login or PC change was performed. The failure tests used temporary
  files and stand-ins. No private configuration is included here.

## TL;DR

Keep the architecture. Start with the remote recovery instructions, policy
tests, release failure handling and cleanup scope. Fix the local checks
before relying on them to validate the remaining changes.

**What I need from you:** Nothing for the review. Existing approval and VM
rules apply to implementation.
