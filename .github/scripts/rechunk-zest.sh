#!/usr/bin/env bash
# =============================================================================
# rechunk-zest.sh: rechunk one local :zest image with chunkah, or leave it alone
# =============================================================================
# What: re-splits a built image into content-based layers (one group per
#   package, fixed timestamps), so a nightly update downloads only the layers
#   whose content changed instead of our whole 1.6 GB layer every time.
#   Follows Aurora's `rechunk` recipe: inspect -> chunkah -> pull -> retag.
# Where: runs on the GitHub runner, called by the "Rechunk with chunkah" step
#   in .github/workflows/build-zest.yml. Also runnable on the PC for testing.
#   Not installed in the image.
# Design: docs/superpowers/specs/2026-12-09-zest-ci-chunk-4-design.md (part A)
#
# Usage: rechunk-zest.sh IMAGE CHUNKAH_IMAGE WORKDIR
#   IMAGE          local image reference, e.g. greatlem0n-os:zest
#   CHUNKAH_IMAGE  pinned chunkah image (quay.io/coreos/chunkah:vX@sha256:...)
#   WORKDIR        folder with room for chunkah's OCI output (~5 GB)
#
# Result: the last line on stdout is `rechunked=yes` or `rechunked=no`.
#   yes: IMAGE now points at the rechunked image; the plain one is removed.
#   no:  IMAGE is untouched (the plain image gets published), and a
#        `::warning::` line says why. A chunkah failure never fails the build.
# Exit status: always 0, except 2 for wrong arguments.
# Test hook: CHUNKAH_EXTRA_ARGS (word-split) is appended to chunkah's options;
#   the scratch test passes a bad option to force the fallback.
# =============================================================================
set -u

if [ "$#" -ne 3 ]; then
    echo "usage: $0 IMAGE CHUNKAH_IMAGE WORKDIR" >&2
    exit 2
fi
IMAGE=$1
CHUNKAH_IMAGE=$2
WORKDIR=$3
OUT="$WORKDIR/out"
CONFIG="$WORKDIR/chunkah-config.json"
NEW_ID=""

# --- Fallback: keep the plain image, warn, and report "no" -------------------
# Removes anything this run made (the OCI folder, a loaded-but-rejected image)
# so a retry or the next steps start clean.
fallback() {
    echo "::warning::chunkah rechunk skipped, publishing the plain image: $1"
    if [ -n "$NEW_ID" ]; then
        podman rmi "$NEW_ID" >/dev/null 2>&1 || true
    fi
    rm -rf "$OUT" "$CONFIG"
    echo "rechunked=no"
    exit 0
}

# --- Disk check (Review Focus 1: the runner can run out of room) -------------
# Printed for the log only; a full disk shows up later as a chunkah or pull
# failure and goes to the fallback.
mkdir -p "$WORKDIR" || fallback "cannot create $WORKDIR"
echo "== Free space before rechunking =="
df -h "$WORKDIR" "$(podman info --format '{{.Store.GraphRoot}}' 2>/dev/null || echo /)" || true

# --- 1. Read the image's config, so its labels carry over --------------------
OLD_ID=$(podman image inspect "$IMAGE" --format '{{.Id}}' 2>/dev/null) ||
    fallback "image $IMAGE not found"
VERSION=$(podman image inspect "$IMAGE" \
    --format '{{index .Config.Labels "org.opencontainers.image.version"}}')
rm -rf "$OUT"
mkdir -p "$OUT" || fallback "cannot create $OUT"
podman image inspect "$IMAGE" | jq '.[0].Config' > "$CONFIG" ||
    fallback "cannot read the config of $IMAGE"

# --- 2. Run chunkah with the image mounted read-only at /chunkah -------------
# Options are fixed by the design: 128 layers is chunkah's advice for bootc
# images; /sysroot and /run are emptied (bootc fills them at deploy time);
# the ostree labels from Fedora's base no longer describe the new layers.
# SELinux labels are off for this container so the workspace mounts need no
# relabeling on the PC (the runner has no SELinux). No network: chunkah only
# reads the mounted image and writes the output folder.
echo "== Running chunkah ($CHUNKAH_IMAGE) =="
start=$(date +%s)
# shellcheck disable=SC2086 # CHUNKAH_EXTRA_ARGS is word-split on purpose
podman run --rm --network=none --security-opt label=disable \
    --mount=type=image,src="$OLD_ID",target=/chunkah \
    -v "$CONFIG":/run/chunkah-config.json:ro \
    -v "$OUT":/run/out \
    "$CHUNKAH_IMAGE" build \
    --compressed --max-layers 128 \
    --prune /sysroot/ --prune /run/ \
    --label ostree.commit- --label ostree.final-diffid- \
    --config /run/chunkah-config.json \
    --output oci:/run/out/chunked \
    ${CHUNKAH_EXTRA_ARGS:-} ||
    fallback "chunkah exited with an error"
echo "chunkah took $(( $(date +%s) - start ))s"

# --- 3. Load the result and check it before it replaces anything -------------
NEW_ID=$(podman pull -q "oci:$OUT/chunked") || fallback "cannot load chunkah's output"
rm -rf "$OUT" "$CONFIG"
bootc_label=$(podman image inspect "$NEW_ID" \
    --format '{{index .Config.Labels "containers.bootc"}}')
[ "$bootc_label" = "1" ] || fallback "label containers.bootc is '$bootc_label', want 1"
new_version=$(podman image inspect "$NEW_ID" \
    --format '{{index .Config.Labels "org.opencontainers.image.version"}}')
[ "$new_version" = "$VERSION" ] ||
    fallback "version label changed from '$VERSION' to '$new_version'"
podman run --rm --network=none "$NEW_ID" bootc container lint --fatal-warnings ||
    fallback "bootc container lint failed on the rechunked image"
echo "Rechunked image: $(podman image inspect "$NEW_ID" --format '{{len .RootFS.Layers}}') layers"

# --- 4. Swap the tag; removing the plain image is only nice-to-have ----------
podman tag "$NEW_ID" "$IMAGE" || fallback "cannot tag the rechunked image as $IMAGE"
# `podman pull oci:` names the image after the folder; drop that extra name.
podman untag "$NEW_ID" "localhost/chunked:latest" >/dev/null 2>&1 || true
podman rmi "$OLD_ID" >/dev/null 2>&1 ||
    echo "::warning::rechunked fine, but could not remove the plain image $OLD_ID"
echo "rechunked=yes"
