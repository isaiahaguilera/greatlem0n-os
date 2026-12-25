#!/usr/bin/env bash
# =============================================================================
# promote.sh: point release tags at one signed image digest
# =============================================================================
# What: copies the manifest of REPO@DIGEST, unchanged, to each TAG in REPO,
#   then checks that every TAG now has exactly that DIGEST.
#   Why one digest matters:
#     - cosign signs by digest, so one signature covers every tag;
#     - machines switching tags (:zest -> :stable) see the same image, not a
#       new one;
#     - the build summary and the VM and PC checks compare one value.
#   Pushing each tag separately (the old way) gave every tag its own
#   manifest: same layers, different digests (checked 2026-12-16).
# Where: called by the "Promote" step in .github/workflows/build.yml, after
#   the candidate digest is signed and has passed the containers policy.
#   Tested by .github/scripts/tests/promote.sh. Not installed in the image.
# Plan: docs/superpowers/plans/2026-12-16-make-zest-official.md, Task 3.
#
# Usage: promote.sh REPO DIGEST TAG...
#   REPO    registry/repository, e.g. ghcr.io/isaiahaguilera/greatlem0n-os
#   DIGEST  sha256:<64 hex>, the digest that was signed and verified
#   TAG     one or more tags to point at DIGEST, moved in this order: put the
#           tag machines follow (stable) last, so a failed copy leaves it alone
# Prints: `promoted DIGEST to TAG...`
# Exit status: 0 when every TAG has DIGEST; 1 on a bad argument, a DIGEST the
#   registry doesn't have (no tag moves), a failed copy, or a tag whose digest
#   doesn't match afterwards; 2 for wrong usage.
#   If a copy fails partway, the tags already moved point at the signed
#   DIGEST and the later ones haven't moved. What to do next: the top of
#   .github/workflows/build.yml.
# =============================================================================
set -euo pipefail

if [[ "$#" -lt 3 ]]; then
    echo "usage: $0 REPO DIGEST TAG..." >&2
    exit 2
fi
repo=$1
digest=$2
shift 2

if [[ ! "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]; then
    echo "::error::promote.sh: '$digest' is not a sha256 digest" >&2
    exit 1
fi

# The digest must exist before any tag moves
if ! skopeo inspect --raw "docker://${repo}@${digest}" >/dev/null; then
    echo "::error::promote.sh: ${repo}@${digest} isn't in the registry; no tag moved" >&2
    exit 1
fi

# --preserve-digests: fail instead of re-encoding the manifest, which would
# give the tag a new, unsigned digest. --remove-signatures: the signature is
# attached to the digest, not the tag, so there's nothing to copy.
for tag in "$@"; do
    skopeo copy --quiet --preserve-digests --remove-signatures \
        "docker://${repo}@${digest}" "docker://${repo}:${tag}"
done

# Every tag must now have exactly this digest
for tag in "$@"; do
    got="$(skopeo inspect --format '{{.Digest}}' "docker://${repo}:${tag}")"
    if [[ "$got" != "$digest" ]]; then
        echo "::error::promote.sh: ${repo}:${tag} has ${got}, expected ${digest}" >&2
        exit 1
    fi
done

echo "promoted ${digest} to $*"
