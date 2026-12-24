#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Install Proton Mail Bridge, Lumo and the Proton Drive CLI from Proton
###############################################################################
# Bridge gives mail programs access to Proton Mail on this machine only. Lumo
# is Proton's AI assistant; its Proton Mail connector reads mail through
# Bridge. The Drive CLI copies files to and from Proton Drive (the
# maintainer's own sync scripts run it). Proton has no package repo, only
# downloads, so this script downloads one pinned version of each, checks it
# (Proton's signature for the two RPMs, a pinned checksum for the Drive CLI)
# and installs them into /usr. Design: docs/proton-apps-plan.md
#
# Installs /usr/bin/protonmail-bridge (the program is in /usr/lib/protonmail/),
# /usr/bin/lumo-desktop and /usr/bin/proton-drive. The image starts none of
# them by itself (maintainer's choice).
#
# Run by build/build.sh (packages phase). Renovate updates the versions
# (.github/renovate.json5: customDatasources and the regex manager for
# Proton). Checked in build/99-checks.sh.
#
# The build never reads Proton's "latest version" files, only Renovate does:
# if Proton changes them, these apps stop getting updates, but Fedora's
# updates keep building.
###############################################################################

# renovate: datasource=custom.proton-bridge depName=protonmail-bridge
BRIDGE_VERSION=3.27.2
# renovate: datasource=custom.proton-lumo depName=lumo
LUMO_VERSION=0.5.12
# renovate: datasource=custom.proton-drive-cli depName=proton-drive-cli
DRIVE_CLI_VERSION=0.9.0
DRIVE_CLI_SHA512=3533025ba69ae112b64e3e01fbcc1ad0688136a4043f6cf6a72886967d85fdcd9ec235479c2e113171614be5225bfba93427509a05ca5aa6071d924fa7e91ca8

# Bridge's RPMs are signed with this OpenPGP key (build/keys/proton-bridge.asc,
# from https://proton.me/download/bridge/bridge_pubkey.gpg)
BRIDGE_KEY_FILE=/ctx/build/keys/proton-bridge.asc
BRIDGE_KEY_FINGERPRINT=d51e64d3e63edc3eef7864cee2c75d68e6234b07

# Lumo's RPM has no signature inside. Proton signs it with minisign for Lumo's
# own updater instead, in a .sig file next to each RPM. This is the public key
# built into the app (the same in 0.5.9 and 0.5.12, compared 2026-12-23)
LUMO_MINISIGN_KEY='RWThJY+I2ZDqA0+vVEUTfYz/I98lOTRqJm/1Bhmz35f/WMyNp1+n/f8z'

bridge_rpm="protonmail-bridge-${BRIDGE_VERSION}-1.x86_64.rpm"
lumo_rpm="Lumo-${LUMO_VERSION}-1.x86_64.rpm"
work="$(mktemp -d)"

die() {
    echo "::error:: $*" >&2
    exit 1
}

# check_contents FILE NAME VERSION: the RPM is the package we asked for, runs
# no scripts at install, and only puts files in /usr (/opt and /var don't
# reach a bootc machine the way a package expects). Both are true of the
# versions checked 2026-12-23; a later one that differs needs a person to look
check_contents() {
    local file="$1" want="$2 $3 x86_64" got scripts outside
    got="$(rpm -qp --nosignature --qf '%{NAME} %{VERSION} %{ARCH}' "$file")"
    [[ "$got" == "$want" ]] || die "$file is '$got', want '$want'"
    scripts="$(rpm -qp --nosignature --scripts --triggers --filetriggers "$file")"
    [[ -z "$scripts" ]] || die "$file runs scripts at install: $scripts"
    outside="$(rpm -qlp --nosignature "$file" | grep -v '^/usr/' || true)"
    [[ -z "$outside" ]] || die "$file has files outside /usr: $outside"
}

###############################################################################
# Bridge: download, check the RPM's own signature
###############################################################################
curl -fsSL --retry 3 -o "$work/$bridge_rpm" \
    "https://proton.me/download/bridge/$bridge_rpm"

# The key goes into a throwaway database, so the image itself doesn't trust it
# (99-checks.sh allows only the keys of the repos we use). Fedora 45's
# rpmkeys refuses unsigned packages, but that depends on RPM's settings, so
# also look for the good signature by this exact key in its answer
mkdir "$work/keys"
rpmkeys --dbpath "$work/keys" --import "$BRIDGE_KEY_FILE"
bridge_check="$(rpmkeys --dbpath "$work/keys" --checksig --verbose "$work/$bridge_rpm")" ||
    die "$bridge_rpm failed its signature check: $bridge_check"
grep -Eq "signature, key fingerprint: ${BRIDGE_KEY_FINGERPRINT}: OK\$" <<<"$bridge_check" ||
    die "$bridge_rpm isn't signed with Proton's Bridge key: $bridge_check"
check_contents "$work/$bridge_rpm" protonmail-bridge "$BRIDGE_VERSION"

###############################################################################
# Lumo: download, check the minisign signature
###############################################################################
curl -fsSL --retry 3 -o "$work/$lumo_rpm" \
    "https://lumo.protondownload.com/linux/${LUMO_VERSION}/$lumo_rpm"
# The .sig file is a minisign signature wrapped in base64
curl -fsSL --retry 3 -o "$work/$lumo_rpm.sig" \
    "https://lumo.protondownload.com/linux/${LUMO_VERSION}/$lumo_rpm.sig"
base64 -d "$work/$lumo_rpm.sig" >"$work/$lumo_rpm.minisig"

# minisign is only needed here, so it's removed again below
dnf5 install -y minisign
# -Q prints the signed comment, which names the file: an older Lumo, also
# signed by Proton, can't be passed off as this version
lumo_check="$(minisign -V -Q -P "$LUMO_MINISIGN_KEY" -m "$work/$lumo_rpm" -x "$work/$lumo_rpm.minisig")" ||
    die "$lumo_rpm failed its signature check"
[[ "$lumo_check" == *$'\t'"file:$lumo_rpm" ]] ||
    die "the signature is for another file: $lumo_check"
check_contents "$work/$lumo_rpm" lumo "$LUMO_VERSION"
dnf5 remove -y minisign

###############################################################################
# Install Bridge and Lumo
###############################################################################
# No weak dependencies: Bridge recommends gnome-keyring, a second keyring that
# would take over saved passwords from oo7, the one Fedora 45 uses (seen in
# the first test build, 2026-12-23). Bridge supports oo7 since 3.27.2
dnf5 install -y --setopt=install_weak_deps=False "$work/$bridge_rpm" "$work/$lumo_rpm"

# Lumo's RPM ships its icons writable by everyone
chmod 0644 /usr/share/icons/hicolor/*/apps/lumo-desktop.png

###############################################################################
# Drive CLI: download, check the pinned checksum, install
###############################################################################
# One program file, not an RPM. Proton doesn't sign it, only lists a SHA-512
# in its version file, which Renovate copies here with the version. So a file
# that changes after Renovate read it is refused, but nothing proves it's
# Proton's beyond coming from their server
curl -fsSL --retry 3 -o "$work/proton-drive" \
    "https://proton.me/download/drive/cli/${DRIVE_CLI_VERSION}/linux-x64/proton-drive"
echo "${DRIVE_CLI_SHA512}  $work/proton-drive" | sha512sum -c - ||
    die "proton-drive ${DRIVE_CLI_VERSION} doesn't match its pinned checksum"
install -Dm0755 "$work/proton-drive" /usr/bin/proton-drive

rm -rf "$work"

echo "Proton Mail Bridge, Lumo and the Drive CLI installed successfully"
