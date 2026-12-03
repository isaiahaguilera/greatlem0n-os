# Milestone 2 Design: The Bluefin Inventory and the finpilot Review

Date: 2026-12-03. Part of [docs/silverblue-migration-plan.md](../../silverblue-migration-plan.md)
(phase 1, "Inventory and review").

## Intent

greatlem0n-os is moving from Bluefin to its own image, `:zest`, on vanilla
Fedora Silverblue 45. Milestone 1 built a skeleton that boots in the VM. Before
anything more is built on it, the maintainer wants to be sure nothing they rely
on from Bluefin gets left behind: "make sure we aren't leaving anything out from
bluefin that we needed." Look-and-feel tweaks wait until this is done.

Alongside it: a look at `projectbluefin/finpilot` (Bluefin's template for
custom images) for build and CI techniques worth borrowing. Earlier research
only covered its base layers and keyless signing.

## Goals

- A complete list of what Bluefin adds to or removes from Silverblue, with
  proof that nothing was missed (source lists cross-checked against an image
  comparison).
- A decision on every item: Keep, Replace, Drop or Undecided, proposed by
  Claude with reasons and signed off by the maintainer.
- A finpilot section: each technique marked adopt, skip or later.
- An order for milestone 3 to build the Keep and Replace items in.

## Non-goals

- **Building anything.** Milestone 2 ends with decisions (maintainer's choice,
  2026-12-03). The image, build scripts and `system_files/` don't change.
  The only repo changes are documents.
- greatlem0n-os's own additions (packages, VS Code, cloudflared, Claude
  Desktop, fail2ban, libvirt and so on). They're already ours and don't come
  from Bluefin. The plan reviews them separately.
- Parked work: SSH post-quantum hardening, Proton apps, the Flatseal
  overrides script.
- Bluefin's developer edition (`bluefin-dx`, `build_files/dx/`): the host
  runs plain `bluefin:stable`, so only what that image contains counts.

## Anti-goals (would make this a failure even if it's finished)

- An item the maintainer relies on turns up missing after the host switch
  because it was never listed. Completeness comes before speed.
- Hundreds of dependency packages listed one by one, burying the real
  decisions.
- A decision recorded that the maintainer never actually made.
- Explanations they can't follow quickly (see the TL;DR rule below).

## Constraints

- **Claude proposes, the maintainer decides.** Nothing is marked Keep, Drop
  or Replace without their sign-off. Decisions they've already made are
  filled in with their date and source, not asked again.
- **TL;DR rule (maintainer, 2026-12-03):** every recommendation or finding,
  in chat and in the document, ends with a short plain summary of what was
  found, what's recommended, and what they need to decide. Normal detail
  above it is fine.
- Read-only toward the host and the running system. Images are pulled and
  inspected in containers.
- Bluefin changes over time: record the image digests and the date the
  comparison was taken from.
- Answer-first rule: research and documents only, no other repo edits.

## Approaches considered

1. **Everything first, then review.** Research all ten categories and propose
   every item, then go through the whole document. Shows everything at once,
   but it's a big read, and later proposals can't use earlier answers (the
   update decision changes several services).
2. **One category at a time.** Research, propose, decide, next. Small chunks,
   but the "did we miss anything?" check only comes at the very end.
3. **Full list first, then review one category at a time.** Picked by the
   maintainer (2026-12-03). The completeness check comes first, the review
   comes in small chunks, and each answer can shape the next category.

## The design

### Stage 1: the raw list (no proposals yet)

Build the complete list of Bluefin's changes. Each item gets one line saying
what it is and where it comes from. No decisions.

**Sources, in this order:**

1. Bluefin's own source, which lists its changes on purpose and usually says
   why:
   - `ublue-os/main`: codecs (negativo17), Flathub, removed packages, akmods.
     Built from `quay.io/fedora-ostree-desktops/silverblue:45`. Milestone 1
     already copied parts of it into zest.
   - `ublue-os/bluefin`: `build_files/` (base, shared), `system_files/`, the
     Containerfile's extra layers (wallpapers, brew, chairlift), `image-versions.yml`.
   - `projectbluefin/common`: config shared by Bluefin images (ujust recipes,
     settings, scripts).
   - `ublue-os/packages`: the COPR packages Bluefin installs (for example
     `uupd` and the `ublue-os-*` packages). For each one, list the files it
     ships, since one package can hold several separate items (udev rules,
     update services, just recipes).
2. **Cross-check by comparing images:** `ghcr.io/ublue-os/bluefin:stable` at
   the digest `Containerfile` pins (what the host runs today) against
   `quay.io/fedora-ostree-desktops/silverblue:45` from the same Fedora
   build, in both directions:
   - Packages: show the ones nothing else requires; group their dependencies
     under them instead of listing each.
   - Services and timers: enabled, disabled and masked, plus systemd presets.
   - Files no package owns, in `/etc`, `/usr/share/ublue-os`, `/usr/libexec`,
     udev, polkit, sysctl, `profile.d`, tmpfiles, systemd units, gschema
     overrides and dconf.
   - Anything found here but missing from the source lists gets added and
     marked "found only by comparison."
3. **One extra check:** zest is built from `quay.io/fedora/fedora-silverblue:45`,
   not from `fedora-ostree-desktops`. Note any difference between those two
   bases, so it isn't mistaken for a Bluefin change.

**Pre-filled:** items already decided go in with their decision, date and
where it was made: Bazaar, GNOME Software, the three GNOME extensions and
GNOME's Extensions app, ujust (replaced by the `zest` command), the Flatpak
approach, Tailscale (keep), distrobox (keep), smartmontools (keep), MOTD
(drop), fastfetch (stock, Fedora logo later), input-remapper (drop), ZFS
(drop), Dev Containers (drop), and the codecs and Flathub setup from
`ublue-os/main`.

**Stage 1 ends** with the raw list shown to the maintainer, item counts per
category, and a TL;DR. Their check here is "is anything I use missing?"

### Stage 2: review, one category at a time

Order, foundation first:

1. Repos and keys (COPRs, negativo17, akmods and Secure Boot, signing keys),
   including the "builds blocked by third-party sites" foundation item
2. Services and timers, including how updates work (uupd or our own timers;
   staged, reboot when the maintainer chooses)
3. Packages added
4. Packages removed
5. Configuration files and scripts (including the RDP polkit and udev rules
   parked in `system_files/bluefin/`)
6. Homebrew and Brewfiles
7. Flatpaks installed on first boot
8. `ujust` recipes (most are already covered by the `zest` command decision)
9. GNOME extensions and default settings (dconf)
10. Branding and artwork

For each category:

- Claude proposes a decision per item, with its reason, based on how this
  box is actually used (see the plan's "Requirements" and "Observed on the
  host").
- Obvious items come as one batch with one reason ("these 15 are Bluefin
  branding: drop all"). Items that need the maintainer's judgment come one
  at a time, most important first.
- Every proposal ends with a TL;DR.
- The maintainer approves or overrides. Decisions are written to the
  document with the date. Undecided items say what would decide them
  (usually "after living in the VM").

### Stage 3: finpilot

A last section reads `projectbluefin/finpilot` (Containerfile, `build/`,
`.github/` workflows, Justfile, `tests/`, `iso/`) and lists the techniques
it uses that this repo doesn't. Each one is marked adopt, skip or later, with
a reason and a TL;DR. Anything adopted becomes an item for milestone 3 or for
the CI milestone (phase 4).

### The document

`docs/bluefin-inventory.md`:

- Header: date, the image digests compared, the source repos and their
  commits.
- One table per category: Item, What it does, Bluefin adds/removes, Source
  (repo or "comparison only"), Decision (with date), Notes. Each category
  ends with its TL;DR.
- The plan's "Taste items waiting for the inventory" and "Foundation items
  waiting for the inventory" tables move into the matching categories, and
  the plan points to the inventory instead.
- A finpilot section.
- A final "Build order for milestone 3" list: Keep and Replace items in the
  order to build them, foundation first.

### Done when

- Every item in the raw list has a decision signed off by the maintainer (or
  is Undecided, with what would decide it).
- The finpilot section is complete.
- The build order is written.
- The plan marks milestone 2 done and points to the inventory. AGENTS.md
  and memory are updated.

## Left to the builder

- The exact commands for the image comparison, and how to group dependencies.
- How to split Stage 1 into sittings and how many items go in a batch.
- Wording of each item's one-line description.
- How often to commit the document (it's documentation, so commits don't
  need to be confirmed first; pushes do).
