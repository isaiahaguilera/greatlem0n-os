# What Comes After Bluefin Classic? Choosing the Next Base Image

**Researched:** 2026-11-25. **Status:** Research snapshot.

> **Update 2026-12-01: direction chosen.** After more discussion, the plan is to
> build our own image on **Silverblue 45** (`quay.io/fedora/fedora-silverblue:45`),
> grown in a VM first. See [silverblue-migration-plan.md](silverblue-migration-plan.md).
> The recommendation below is the earlier view, kept for context. Also: Bluefin
> Classic moved to Fedora 45 on 2026-12-01.

The bootc and Bluefin world changed a lot in 2026. This page records what the
options are, how they differ, and what each one would mean for greatlem0n-os,
so the next decision starts from facts instead of from scratch.

---

## TL;DR

- **Today:** stay on `ghcr.io/ublue-os/bluefin:stable`, now called **Bluefin
  Classic**. It still ships on time and nothing is urgent.
- **Long term:** Classic is no longer the main effort. Bluefin's maintainers
  are focused on **Dakota**, which is built on GNOME OS and has no RPMs or dnf.
  **Utah** is the RPM-based follow-up, built on Fedora Hummingbird, but it's
  pre-alpha.
- **The deciding question:** can the RPM-installed half of this image (VS Code,
  Claude Desktop, fail2ban, cloudflared, shells, Ghostty) move to Flatpak,
  Homebrew, or containers?
  - **Yes:** Dakota is the likely long-term home.
  - **No:** stay RPM-based. That means Classic, then Silverblue plus Bluefin's
    OCI parts, then Utah once it's mature.

---

## The Options (as of 2026-11-25)

| Option | Image | What it is | Status | `dnf install` in Containerfile? |
|---|---|---|---|---|
| **Bluefin Classic** | `ghcr.io/ublue-os/bluefin:stable` | Fedora-based Bluefin: the image this repo uses today | Handed to new volunteer maintainers in Sept 2026. Still shipping (`stable-20261124`, Fedora 44, GNOME 51.1, kernel 7.2.11). Described as "Silverblue Plus" for people who want package layering. | Yes |
| **Dakota** | `ghcr.io/projectbluefin/dakota:stable` | Bluefin built on GNOME OS with BuildStream, compiled from source. No Fedora. | Flagship, and where the maintainers spend most of their effort. Stable tags since Sept 2026 (latest seen: `stable-20261106`, kernel 7.3.1, GNOME 51.1, bootc 1.17.3). | **No** |
| **Utah** | `ghcr.io/projectbluefin/utah:testing` / `:stable` | Bluefin on Fedora Hummingbird, with GNOME 51 built from source in `projectbluefin/utah-packages` | "Experimental pre-alpha." Secure Boot must be off. Aims to match Dakota feature for feature. | Yes (Fedora repos can be added) |
| **Silverblue + Bluefin parts** | `quay.io/fedora-ostree-desktops/silverblue:44` + `ghcr.io/projectbluefin/common` + `ghcr.io/ublue-os/brew` | The modular build shown in `projectbluefin/finpilot` ("Build your own custom Bluefin") | Active. This is the "modular migration" AGENTS.md has listed as the long-term goal. | Yes |

Also out there, but not desktop options for this repo: **Bluefin Server**
(`projectbluefin/server`, built on freedesktop-sdk) and the "Bluefin Factory"
plans.

### How the maintainers frame it

From the lead maintainer's blog draft (ublue-os/bluefin discussion #4905) and
the hand-off post (#4951):

- "Our main effort is shipping Bluefin (Dakota) and Bluefin Server."
- Utah is "the natural fit for those of you that come from RPM land," and
  Hummingbird "will offer what Dakota never will."
- On moving Classic users to Hummingbird: "There's no way we can guarantee that
  a Fedora -> Hummingbird migration will work."
- Rebase status as of Aug 2026: Classic to Dakota, "people have done it, needs
  fixing." Classic to Utah, "may or may not work."

---

## Hummingbird vs Silverblue

Both use bootc and OSTree underneath. Almost everything else differs.

| | Fedora Silverblue | Fedora Hummingbird |
|---|---|---|
| Who builds it | Fedora (Workstation / Atomic Desktops) | Red Hat's Hummingbird team, on the Konflux pipeline |
| Release model | Fixed Fedora releases (F44, F45, ...) | **Rolling.** Over 95% of packages come unmodified from **Rawhide**, rebuilt several times a day |
| Desktop | GNOME included | **None.** It's a minimal server/bootc base, so Utah has to bring the whole desktop |
| Package repo | Full Fedora repos | Only the Hummingbird repo (~3.5k packages) by default. Add Fedora repos for more |
| Focus | General desktop | Hardening and "as close to zero CVEs as possible" |
| Maturity | Official Fedora edition | "An experiment" and "proof of concept, not suitable for production" (announced May 2026) |
| Images | `quay.io/fedora-ostree-desktops/silverblue:<ver>` | `quay.io/hummingbird-community/bootc-os`, `.../os-minimal` |

One hands-on review (Computing for Geeks, Oct 2026) measured Hummingbird at 265
packages and 35 CVEs, against `fedora-bootc:45` at 540 packages and 98 CVEs.
That's one blog's measurement and wasn't checked independently.

**What this means here:** Utah gets you to "Bluefin with dnf" through a lean,
rolling, Rawhide-based base. That's promising, but riskier for a daily driver
than a fixed Fedora release.

---

## How This Image Maps to Each Option

greatlem0n-os is two halves.

### Half 1: system config (works on any base)

These are plain files and settings. They carry over to Dakota, Utah, Silverblue
or Classic with little or no change:

- RDP polkit rules and udev rules (`system_files/shared/etc/polkit-1`, `udev`)
- SATA/NCQ fixes: the udev `queue_depth` rule and `kargs.d` power settings
  (a Dakota-based image, `PlainTofu/dakota-prime`, uses `kargs.d` the same way)
- sysctl, sshd, `profile.d`
- fail2ban `jail.local` (the config only; the fail2ban program is in half 2)
- fastfetch branding
- Container signature policy (`policy.json`, `registries.d`, public key)

### Half 2: RPM installs (only work on RPM bases)

| Item | Source today | On Dakota (no dnf) |
|---|---|---|
| zsh, fish, tmux, keychain, git, stow, rclone | Fedora repos (`04-packages.sh`) | Homebrew. Using a Homebrew shell as your login shell is awkward; check what Dakota ships |
| Ghostty | COPR `scottames/ghostty` | **Already included in Dakota** |
| cloudflared | Cloudflare RPM repo | Homebrew, static binary, or container |
| VS Code | Microsoft RPM repo | Flatpak (awkward for development work) or a dev container. **Hard** |
| Claude Desktop | Third-party RPM repo | Needs a non-RPM build. **Hard** |
| fail2ban | Fedora repos | Run as a container (quadlet with host networking). **Hard** |

On Utah or Silverblue plus parts, half 2 works much as it does today. Note
that Hummingbird needs Fedora repos added for most of these packages.

### Other things that change with any move off Classic

- **Bootloader:** Dakota and Utah use systemd-boot, not GRUB. **Plan for a
  reinstall, not a `bootc switch`.**
- **Secure Boot:** Dakota has its own key (`ujust enroll-secure-boot-key`).
  Utah doesn't support Secure Boot yet.
- **Signing:** the new projects use `bootc switch
  --enforce-container-sigpolicy` and keyless signing. Expect to revisit the
  deferred cosign v2/v3 decision (see AGENTS.md, "Deferred: Cosign v3
  Migration") as part of any move.
- **Hardware:** Dakota is built for x86-64-v3 CPUs. The Ryzen 7 5700U (Zen 2,
  AVX2) supports that.

---

## Recommendation

1. **Now:** stay on Bluefin Classic. No action needed.
2. **If Classic falls behind** (late Fedora version bumps, unanswered issues),
   the lowest-risk RPM move is **Silverblue + `common` + `brew`**, following
   `projectbluefin/finpilot`. It's Fedora-official and not rolling.
3. **Long term:** choose between **Dakota** and **Utah** based on the deciding
   question in the TL;DR. Don't move a daily driver to Utah while it's
   pre-alpha or needs Secure Boot off.

## Preparation (whenever convenient)

- [ ] Try Dakota in a VM with the real workflow: install VS Code, Claude
      Desktop, cloudflared and the shells using Flatpak or Homebrew. Note what
      breaks. This answers the deciding question.
- [ ] Watch Utah for leaving pre-alpha and for Secure Boot support
      (utah#1225, #1379, #1380, #1381).
- [ ] Watch Classic's pace on Fedora 45.
- [ ] Before any move: back up `/var/home` and the data SSD, and plan a fresh
      install.

## Re-check checklist (things that go stale)

- Dakota latest stable tag and known gaps: https://github.com/projectbluefin/dakota
- Utah status line ("pre-alpha") and Secure Boot gap: https://github.com/projectbluefin/utah
- Classic maintainers and release pace: https://github.com/ublue-os/bluefin
- finpilot's base image (`FROM` line): https://github.com/projectbluefin/finpilot

---

## Sources

- [projectbluefin/dakota](https://github.com/projectbluefin/dakota) · [Dakota docs](https://docs.projectbluefin.io/dakota/)
- [projectbluefin/utah](https://github.com/projectbluefin/utah) · [projectbluefin/utah-packages](https://github.com/projectbluefin/utah-packages)
- [Handing off ublue-os/bluefin ("Bluefin Classic"), discussion #4951](https://github.com/ublue-os/bluefin/discussions/4951)
- [Blog draft: Bluefin Server/Dakota/Utah, discussion #4905](https://github.com/ublue-os/bluefin/discussions/4905)
- [Bluefin Classic docs](https://docs.projectbluefin.io/classic/)
- [Fedora Magazine: Fedora Hummingbird (May 2026)](https://fedoramagazine.org/fedora-hummingbird-linux-taking-the-hummingbird-model-to-the-full-os/)
- [Computing for Geeks: Fedora Hummingbird hands-on](https://computingforgeeks.com/fedora-hummingbird/)
- [Dakota Alpha 2 post](https://docs.projectbluefin.io/blog/making-our-own-fate/) · [Bluefin 2025 wrap-up](https://docs.projectbluefin.io/blog/bluefin-2025/)
- [projectbluefin/finpilot](https://github.com/projectbluefin/finpilot)
- Dakota-based custom images: [PlainTofu/dakota-prime](https://github.com/PlainTofu/dakota-prime) (Containerfile + `kargs.d`), [rsc3/bluefin-dakota-apple](https://github.com/rsc3/bluefin-dakota-apple) (systemd-sysext drivers)
