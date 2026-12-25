#!/usr/bin/env bash
# =============================================================================
# tests/promote.sh: test .github/scripts/promote.sh against a throwaway registry
# =============================================================================
# What: starts a local registry (registry:2 on 127.0.0.1:5555), pushes a tiny
#   image whose manifest carries a layer annotation (like chunkah's output),
#   and checks that promote.sh:
#     - copies that exact manifest to every tag (byte-identical, annotation
#       kept, one digest), and
#     - refuses a digest the registry doesn't have, or a malformed one,
#       without moving any tag, and
#     - leaves :stable alone when an earlier tag's copy fails.
# Where: run by hand on a machine with podman, skopeo and jq (the PC). Not
#   run in CI (no registry there) and not installed in the image. CI lints
#   it like every script under .github/scripts (validate-shellcheck.yml).
# Plan: docs/superpowers/plans/2026-12-16-make-zest-official.md, Task 3.
#
# Usage: bash .github/scripts/tests/promote.sh
# Exit status: 0 when every check passes, 1 on the first failure.
# Cleans up after itself: the registry container, the test image, its temp
# folder, and the registry:2 image if this run pulled it.
# =============================================================================
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
promote="$here/../promote.sh"
registry_image=docker.io/library/registry:2
repo=localhost:5555/promote-test
T="$(mktemp -d)"
container=""
pulled_registry=no

cleanup() {
    if [[ -n "$container" ]]; then podman stop -t 1 "$container" >/dev/null 2>&1 || true; fi
    podman rmi -f localhost/promote-test-src:1 >/dev/null 2>&1 || true
    if [[ "$pulled_registry" == yes ]]; then podman rmi -f "$registry_image" >/dev/null 2>&1 || true; fi
    rm -rf "$T"
}
trap cleanup EXIT

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

# --- Local HTTP registry, made "insecure" for skopeo through a temporary
# registries.conf, so promote.sh needs no test-only options --------------------
cat >"$T/registries.conf" <<'EOF'
[[registry]]
location = "localhost:5555"
insecure = true
EOF
export CONTAINERS_REGISTRIES_CONF="$T/registries.conf"

podman image exists "$registry_image" || pulled_registry=yes
container="$(podman run -d --rm -p 127.0.0.1:5555:5000 "$registry_image")"
for _ in $(seq 1 30); do
    curl -fsS http://127.0.0.1:5555/v2/ >/dev/null 2>&1 && break
    sleep 0.5
done
curl -fsS http://127.0.0.1:5555/v2/ >/dev/null || fail "the test registry didn't start"

# --- Fixture: a tiny image with a layer annotation in its manifest -----------
echo "promote test" >"$T/file"
printf 'FROM scratch\nCOPY file /file\n' >"$T/Containerfile"
podman build -q -t localhost/promote-test-src:1 "$T" >/dev/null
skopeo copy -q containers-storage:localhost/promote-test-src:1 "oci:$T/img:x"

# Add the annotation to the manifest blob, then point index.json at the new
# blob (digest and size), as chunkah's output carries per-layer annotations
old_digest="$(jq -r '.manifests[0].digest' "$T/img/index.json")"
jq -c '.layers[0].annotations = {"org.chunkah.component": "test/fixture"}' \
    "$T/img/blobs/sha256/${old_digest#sha256:}" >"$T/manifest.json"
new_hex="$(sha256sum "$T/manifest.json" | cut -d' ' -f1)"
new_size="$(stat -c %s "$T/manifest.json")"
mv "$T/manifest.json" "$T/img/blobs/sha256/$new_hex"
jq --arg d "sha256:$new_hex" --argjson s "$new_size" \
    '.manifests[0].digest = $d | .manifests[0].size = $s' "$T/img/index.json" >"$T/index.json"
mv "$T/index.json" "$T/img/index.json"

skopeo copy -q --preserve-digests "oci:$T/img:x" "docker://$repo:candidate"
D="$(skopeo inspect --format '{{.Digest}}' "docker://$repo:candidate")"
[[ "$D" == "sha256:$new_hex" ]] || fail "the pushed candidate's digest changed ($D, expected sha256:$new_hex)"

# --- 1. Promotion copies the exact manifest to every tag ---------------------
bash "$promote" "$repo" "$D" stable.20260101 20260101 stable || fail "promote.sh exited non-zero for a good digest"
skopeo inspect --raw "docker://$repo:candidate" >"$T/candidate.json"
for tag in stable.20260101 20260101 stable; do
    skopeo inspect --raw "docker://$repo:$tag" >"$T/$tag.json"
    cmp -s "$T/candidate.json" "$T/$tag.json" || fail ":$tag's manifest isn't byte-identical to the candidate's"
done
jq -e '.layers[0].annotations["org.chunkah.component"] == "test/fixture"' "$T/stable.json" >/dev/null ||
    fail "the layer annotation was lost"
echo "ok: one manifest on candidate and every release tag, annotation kept"

# --- 2. A digest the registry doesn't have moves no tag ----------------------
if bash "$promote" "$repo" "sha256:$(printf '0%.0s' {1..64})" stable 2>/dev/null; then
    fail "promote.sh accepted a digest the registry doesn't have"
fi
[[ "$(skopeo inspect --format '{{.Digest}}' "docker://$repo:stable")" == "$D" ]] ||
    fail ":stable moved after a failed promotion"
echo "ok: a missing digest is refused and :stable stays"

# --- 3. A malformed digest moves no tag ---------------------------------------
if bash "$promote" "$repo" not-a-digest stable 2>/dev/null; then
    fail "promote.sh accepted a malformed digest"
fi
[[ "$(skopeo inspect --format '{{.Digest}}' "docker://$repo:stable")" == "$D" ]] ||
    fail ":stable moved after a malformed digest"
echo "ok: a malformed digest is refused and :stable stays"

# --- 4. A copy that fails partway leaves :stable, the last tag, alone ---------
# A second image, and a tag name no registry accepts as the second of three
jq -c '.layers[0].annotations = {"org.chunkah.component": "test/newer"}' \
    "$T/candidate.json" >"$T/newer.json"
newer_hex="$(sha256sum "$T/newer.json" | cut -d' ' -f1)"
newer_size="$(stat -c %s "$T/newer.json")"
mv "$T/newer.json" "$T/img/blobs/sha256/$newer_hex"
jq --arg d "sha256:$newer_hex" --argjson s "$newer_size" \
    '.manifests[0].digest = $d | .manifests[0].size = $s' "$T/img/index.json" >"$T/index.json"
mv "$T/index.json" "$T/img/index.json"
skopeo copy -q --preserve-digests "oci:$T/img:x" "docker://$repo:candidate"
if bash "$promote" "$repo" "sha256:$newer_hex" stable.20260102 'not a tag' stable 2>/dev/null; then
    fail "promote.sh exited 0 although a copy failed"
fi
[[ "$(skopeo inspect --format '{{.Digest}}' "docker://$repo:stable.20260102")" == "sha256:$newer_hex" ]] ||
    fail "the first tag didn't move, so this didn't test a partial promotion"
[[ "$(skopeo inspect --format '{{.Digest}}' "docker://$repo:stable")" == "$D" ]] ||
    fail ":stable moved although an earlier copy failed"
bash "$promote" "$repo" "sha256:$newer_hex" stable.20260102 20260102 stable >/dev/null ||
    fail "a second try with the same digest failed"
echo "ok: a failed copy leaves :stable alone, and trying again finishes"

echo "All promote.sh checks passed"
