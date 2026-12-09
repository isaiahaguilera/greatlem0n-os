# Design: CI Chunk 4 (Rechunking, No Schedule, Staleness Warning)

**Date:** 2026-12-09. **Status:** approved by the maintainer, 2026-12-09.
**Extends:** [the CI design](2026-12-07-zest-ci-design.md), whose decision 3
said "rpm-ostree first, chunkah only if that doesn't fit". This design
replaces that line (see Approaches).

## Why

Chunk 3 measured one day's `:zest` update at **3.1 GB** (29 of 66 layers):
Fedora's daily changes plus our whole 1.6 GB layer, which is new on every
build. `:stable` downloads about 1.1 GB. The maintainer has no data cap, but
wants the image to be sustainable and to follow what the industry does, and
would rather take this on now, while the VM absorbs the risk, than reopen a
settled build after the PC switches. Two more things from chunk 3 join this
round: GitHub runs schedules hours late (which races Fedora deleting old
base images), and nothing tells the maintainer when updates quietly stop.

## Goals

- Nightly downloads shrink to roughly what actually changed.
- A chunkah failure never stops an update: the plain image is published
  instead, and the build summary says so.
- `:zest` builds only on real changes (Renovate's daily Fedora update, repo
  changes, or by hand), so it has no race and no meaningless failed runs.
- The PC tells the maintainer when updates have stopped, or when a
  downloaded update has waited long for a reboot.

**Non-goals:**
- Tuning chunkah: the defaults stay, apart from what bootc images need.
- Rechunking `:stable` or local builds (`just build-zest`, the VM's local
  copy).
- Tagging individual non-package files into their own layers, as Bazzite
  does.

**Anti-goals:** a CI that breaks often or needs regular attention, and
third-party code with access to the signing key beyond what we already run.

## Approaches

| Approach | Trade-off | Verdict |
|---|---|---|
| **chunkah, run as a step after the build (chosen)** | CoreOS's tool, used by Aurora (since 2026-06) and Bazzite (since 2026-10); about 20 lines of shell; doesn't need root | Chosen by the maintainer, 2026-12-09 |
| `rpm-ostree compose build-chunked-oci` | Fedora's older tool; Aurora deleted its rpm-ostree rechunker in 2026-10, ublue's image-template calls chunkah the coming default | The projects we follow have moved off it |
| Bluefin's `projectbluefin/actions` chunkah action (finpilot) | Fewest lines | Third-party code in the build that holds the signing key; we call chunkah directly instead |
| chunkah inside `Containerfile.zest` (the `FROM oci:` trick) | Local builds would rechunk too | Needs `--skip-unused-stages=false`, loses labels, and slows every local VM build |

## Design

### A. The rechunk step (`build-zest.yml`)

It runs after "Build Image", on PRs and on `main`, so a PR also shows
whether chunkah works. Following Aurora's `rechunk` recipe:

1. `podman inspect` the built image into a config file, so labels carry
   over.
2. Run the pinned `quay.io/coreos/chunkah` image with the built image
   mounted (`--mount=type=image`), with these options:
   - `build --compressed --max-layers 128`: 128 is chunkah's own advice for
     bootc images, and finpilot's default;
   - `--prune /sysroot/ --prune /run/`;
   - `--label ostree.commit- --label ostree.final-diffid-`;
   - `--config <file>`, output to an OCI folder on the runner disk with
     the most room.
3. Load the result and check it:
   - `containers.bootc` is `1`;
   - `org.opencontainers.image.version` is unchanged;
   - `bootc container lint` passes inside it.
4. If all pass, the rechunked image takes the `${IMAGE_NAME}:${DEFAULT_TAG}`
   tag, and everything after (tags, push, sign, verify, summary) is
   unchanged.

**Fallback:** if any part of steps 2 and 3 fails, the step keeps the plain
image, prints a `::warning::`, and the build goes on. The build summary
gets a row, "Rechunked: yes", or "no (chunkah failed: plain image
published)".

**Pin:** chunkah's image is pinned by digest in the workflow, and Renovate
keeps it current through a `# renovate:` comment with a regex manager. It
gets the same 3-day wait as third-party Actions, if Renovate can see its
release dates; the plan checks this, and without dates there is no wait
rather than a stuck PR.

**Disk:** the runner already holds the plain image (9.9 GB unpacked), and
rechunking adds an OCI copy plus the loaded result. The plan measures free
space in the first run. If the step runs out of room, the fallback still
publishes the plain image.

### B. No schedule (`build-zest.yml`)

Remove the `schedule:` trigger; `push` (with the paths list),
`pull_request` and `workflow_dispatch` stay. Renovate's daily Fedora digest
update changes `Containerfile.zest`, so it starts a build most days. If
Renovate stops, part C notices.

### C. The staleness warning (image, `system_files/zest`)

One script, `/usr/libexec/greatlem0n-update-check`. It reads
`rpm-ostree status --json`, which works without root and gives each
deployment's image build time, and prints one line or nothing:

| Condition (first match wins) | Message, in plain words |
|---|---|
| The newest booted or staged image is over **7 days** old and updates are off (`/etc/greatlem0n-os/updates-off`) | Softer: system updates are off; the system image is N days old; `zest toggle-updates` turns them back on |
| The newest booted or staged image is over **7 days** old | System updates seem to have stopped: newest image N days old; check `systemctl status greatlem0n-update-system` |
| A staged update exists and the booted image is over **14 days** old | Gentle: an update is downloaded and waiting; reboot when convenient |

Where it shows:
- **Login:** an XDG autostart entry runs it with `--notify`, sending one
  GNOME notification per login. It works over RDP too.
- **Terminal:** a `/etc/profile.d/` file prints the line in interactive
  shells. It sorts before `zz-greatlem0n-fish.sh`, so it runs in bash just
  before the hand-off to fish, and one hook covers both shells. The result
  is cached per login session, so opening a terminal stays instant.

It is testable without waiting a week: the script accepts a status JSON
file and a "now" time from environment variables, for tests and a live
check on the VM.

### D. Docs

- The plan doc's CI section: chunk 4 marked done, with before-and-after
  sizes.
- AGENTS.md: the workflow description (no schedule, the rechunk step and
  its fallback), the staleness script in the zest file lists, and the
  status.
- The CI design gets a pointer to this design.

## Testing

1. **Locally, before any push:** run the chunkah step's script against
   `localhost/greatlem0n-os:zest` on the PC. Check the labels, the lint,
   and the layer count. Also force a failure (a bad option) and confirm
   the fallback keeps the plain image.
2. **The staleness script:** tests with status fixtures covering each row,
   no row, updates off, and a missing `rpm-ostree`.
3. **CI:** the first `main` build shows "Rechunked: yes" and passes the
   signature check.
4. **VM, before and after:**
   - the first update after rechunking is a full download (about 4.3 GB,
     expected once);
   - the next Renovate-triggered build gives the real reading, to compare
     with 3.1 GB;
   - reboot, then `vm-check`;
   - the staleness script shown live on the VM with a faked "now".

## Exit rule

If chunkah needs fixing by us more than about twice in its first month,
turn the step off. That's one `if:`, and because of the fallback the build
works either way.

## Left to the builder

The exact file names of the autostart entry and the shell hooks, the
message wording within the meanings above, the cache mechanism, and where
on the runner the OCI folder goes.
