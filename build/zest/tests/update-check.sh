#!/usr/bin/bash
###############################################################################
# Tests for the staleness warning (CI chunk 4)
###############################################################################
# Checks /usr/libexec/greatlem0n-update-check (system_files/zest/usr/libexec/)
# and, when given, its terminal hook /etc/profile.d/greatlem0n-update-check.sh
# against made-up `rpm-ostree status --json` output, so nothing waits a week.
#
# Usage: update-check.sh SCRIPT [HOOK]
#   On the PC: bash build/zest/tests/update-check.sh \
#     system_files/zest/usr/libexec/greatlem0n-update-check \
#     system_files/zest/etc/profile.d/greatlem0n-update-check.sh
#   In every image build: build/zest/99-checks.sh, "Staleness warning".
# Prints PASS/FAIL per test; exits 1 and lists the failures if any fail.
# Not installed in the image (build/ is only mounted during the build).
###############################################################################
set -u

SCRIPT=${1:?usage: update-check.sh SCRIPT [HOOK]}
HOOK=${2-}
NOW=1800000000
DAY=86400
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
FAILED=()

# The exact messages (plan: docs/superpowers/plans/2026-12-09-ci-chunk-4.md)
msg_off() { echo "greatlem0n-os: automatic updates are off, and the system image is $1 days old. 'zest toggle-updates' turns them back on."; }
msg_stopped() { echo "greatlem0n-os: system updates seem to have stopped. The newest system image is $1 days old. Check: systemctl status greatlem0n-update-system"; }
msg_reboot() { echo "greatlem0n-os: an update is downloaded and waiting. Reboot when convenient (the running image is $1 days old)."; }

# status FILE DEPLOYMENT... : writes a status file; each DEPLOYMENT is
# KIND:AGE_IN_DAYS, KIND being booted, staged or rollback; a negative age is
# in the future
status() {
    local file=$1 kind age items=()
    shift
    for d in "$@"; do
        kind=${d%%:*} age=${d#*:}
        items+=("{\"booted\": $([ "$kind" = booted ] && echo true || echo false),
                 \"staged\": $([ "$kind" = staged ] && echo true || echo false),
                 \"timestamp\": $((NOW - age * DAY))}")
    done
    (IFS=,; echo "{\"deployments\": [${items[*]}]}") > "$file"
}

# expect NAME EXPECTED ACTUAL RC
expect() {
    if [ "$3" = "$2" ] && [ "$4" -eq 0 ]; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"
        echo "  expected: '$2' (exit 0)"
        echo "  got:      '$3' (exit $4)"
        FAILED+=("$1")
    fi
}

# check NAME EXPECTED DEPLOYMENT... : runs the script on a status file
check() {
    local name=$1 want=$2 out rc
    shift 2
    status "$TMP/$name.json" "$@"
    out=$(GREATLEM0N_STATUS_JSON="$TMP/$name.json" GREATLEM0N_NOW=$NOW \
        GREATLEM0N_UPDATES_OFF_MARKER="$TMP/no-marker" "$SCRIPT" 2>&1)
    rc=$?
    expect "$name" "$want" "$out" "$rc"
}

# --- The script --------------------------------------------------------------
check fresh "" booted:1
check boundary_7_days "" booted:7
check stale "$(msg_stopped 8)" booted:8
check reboot_waiting "$(msg_reboot 15)" booted:15 staged:1
check reboot_not_yet "" booted:10 staged:1
check rollback_ignored "$(msg_stopped 8)" booted:8 rollback:1
check future_timestamp "" booted:-2

# updates switched off with `zest toggle-updates` (the marker file exists)
status "$TMP/off.json" booted:8
touch "$TMP/marker"
out=$(GREATLEM0N_STATUS_JSON="$TMP/off.json" GREATLEM0N_NOW=$NOW \
    GREATLEM0N_UPDATES_OFF_MARKER="$TMP/marker" "$SCRIPT" 2>&1)
expect stale_updates_off "$(msg_off 8)" "$out" $?

# broken input: no output, exit 0, never an error on a login or terminal
out=$(GREATLEM0N_STATUS_JSON="$TMP/does-not-exist.json" GREATLEM0N_NOW=$NOW "$SCRIPT" 2>&1)
expect missing_status "" "$out" $?
echo "not json" > "$TMP/bad.json"
out=$(GREATLEM0N_STATUS_JSON="$TMP/bad.json" GREATLEM0N_NOW=$NOW "$SCRIPT" 2>&1)
expect bad_json "" "$out" $?
# No rpm-ostree on PATH, only the tools the script may use besides it
mkdir "$TMP/bin"
for tool in jq date timeout cat; do
    ln -s "$(command -v "$tool")" "$TMP/bin/$tool"
done
out=$(PATH="$TMP/bin" GREATLEM0N_NOW=$NOW "$SCRIPT" 2>&1)
expect no_rpm_ostree "" "$out" $?

# --notify: a stub notification command records what it was given
cat > "$TMP/notify" <<EOF
#!/usr/bin/bash
printf '%s\n' "\$@" > "$TMP/notified"
EOF
chmod +x "$TMP/notify"
GREATLEM0N_STATUS_JSON="$TMP/stale.json" GREATLEM0N_NOW=$NOW GREATLEM0N_NOTIFY_CMD="$TMP/notify" \
    GREATLEM0N_UPDATES_OFF_MARKER="$TMP/no-marker" "$SCRIPT" --notify >/dev/null 2>&1
rc=$?
expect notify_sends "--app-name=greatlem0n-os
System updates
$(msg_stopped 8)" "$(cat "$TMP/notified" 2>/dev/null)" $rc
rm -f "$TMP/notified"
GREATLEM0N_STATUS_JSON="$TMP/fresh.json" GREATLEM0N_NOW=$NOW GREATLEM0N_NOTIFY_CMD="$TMP/notify" \
    "$SCRIPT" --notify >/dev/null 2>&1
rc=$?
expect notify_quiet "no call" "$([ -e "$TMP/notified" ] && echo called || echo "no call")" $rc

# --- The terminal hook -------------------------------------------------------
if [ -n "$HOOK" ]; then
    # Each run gets the stale status, a session folder, this SCRIPT and an
    # ordinary user's ID (the image build runs as root, which the hook skips
    # on purpose; hook_root sets 0 itself). --norc/--noprofile keep the
    # tester's own shell setup out of it; stderr is dropped because a bash -i
    # without a terminal warns about job control.
    mkdir "$TMP/run"
    hook_env=(env GREATLEM0N_UID=1000 GREATLEM0N_UPDATE_CHECK="$SCRIPT" XDG_RUNTIME_DIR="$TMP/run"
        GREATLEM0N_STATUS_JSON="$TMP/stale.json" "GREATLEM0N_NOW=$NOW"
        GREATLEM0N_UPDATES_OFF_MARKER="$TMP/no-marker")

    out=$("${hook_env[@]}" bash --norc --noprofile -c ". '$HOOK'" 2>&1)
    expect hook_silent_noninteractive "" "$out" $?

    out=$("${hook_env[@]}" GREATLEM0N_UID=0 bash --norc --noprofile -i -c ". '$HOOK'" 2>/dev/null)
    expect hook_root "" "$out" $?

    out=$("${hook_env[@]}" bash --norc --noprofile -i -c ". '$HOOK'" 2>/dev/null)
    expect hook_interactive "$(msg_stopped 8)" "$out" $?

    # The second terminal reuses the first one's result: with the status
    # file gone, only the cache can still give the line
    rm -f "$TMP/stale.json"
    out=$("${hook_env[@]}" bash --norc --noprofile -i -c ". '$HOOK'" 2>/dev/null)
    expect hook_cached "$(msg_stopped 8)" "$out" $?
fi

# --- Result ------------------------------------------------------------------
if [ "${#FAILED[@]}" -gt 0 ]; then
    echo "update-check tests failed: ${FAILED[*]}"
    exit 1
fi
echo "All update-check tests passed."
