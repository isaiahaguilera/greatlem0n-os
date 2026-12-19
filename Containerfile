###############################################################################
# greatlem0n-os
###############################################################################
# Our own image on vanilla Fedora Silverblue 45 (the Bluefin-based build was
# removed 2026-12-16). Plan: docs/silverblue-migration-plan.md
#
# Build scripts: build/ (run by build/build.sh, one RUN step per phase).
# Files copied onto the image: system_files/etc and system_files/usr.
# Recipes for the zest command: custom/zest/. Flatpak lists: custom/flatpaks/.
###############################################################################

# Allow build scripts to be referenced without being copied into the final image
FROM scratch AS ctx
COPY build /build
COPY custom /custom
COPY system_files /system_files

# Homebrew, from Universal Blue's brew image, the way finpilot does it
# (decided 2026-12-05, inventory section 6). Pinned by digest; Renovate
# updates it. Only the setup pieces are copied, in step 1b below.
FROM ghcr.io/ublue-os/brew:latest@sha256:76e03a8e391b7a333fa9a857ba930e9b8d95c674418db3d09888ce972382db88 AS brew

###############################################################################
# Base Image
###############################################################################
FROM quay.io/fedora/fedora-silverblue:45@sha256:962549b4542521e44961c3f211fb6cf34c64d659b63946e3848aaf5a38f2aaf8

# The build runs in three steps (build/build.sh explains each), so a
# change to config files reuses the cached package step.

# 1. Packages: codecs, tools, extensions, VS Code, cloudflared, Claude Desktop.
#    Mounts only build/ (straight from the repo, not the ctx stage), so edits
#    to system_files/ or custom/ don't redo this step.
RUN --mount=type=bind,source=build,target=/ctx/build \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build/build.sh packages

# 1b. Homebrew's setup pieces from the brew stage: the Homebrew tarball,
#     brew-setup.service (unpacks it into /home/linuxbrew at first boot;
#     enabled in build/60-services.sh), the bash and zsh setup and the
#     open-files limit. Left out: brew-update/brew-upgrade units (zest's
#     greatlem0n-update-brew.timer replaces them), 01-homebrew.preset (systemd
#     would apply it at a fresh install's first boot and turn those timers on)
#     and ublue-brew.fish (zest has its own greatlem0n-brew.fish). Before the
#     config step, so a config change reuses these layers.
COPY --from=brew /system_files/usr/share/homebrew.tar.zst /usr/share/homebrew.tar.zst
COPY --from=brew /system_files/usr/lib/systemd/system/brew-setup.service /usr/lib/systemd/system/brew-setup.service
COPY --from=brew /system_files/etc/profile.d/brew.sh /etc/profile.d/brew.sh
COPY --from=brew /system_files/etc/profile.d/brew-bash-completion.sh /etc/profile.d/brew-bash-completion.sh
COPY --from=brew /system_files/etc/security/limits.d/30-brew-limits.conf /etc/security/limits.d/30-brew-limits.conf

# 2. Config: system_files, the zest command, services
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build/build.sh config

# 3. Self-checks: fail the build if anything the image promises is missing
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build/build.sh check

### LINTING
## Verify final image and contents are correct; warnings fail the build too.
RUN bootc container lint --fatal-warnings
