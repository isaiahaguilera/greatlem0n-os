#!/usr/bin/env bash
# =============================================================================
# lint-shell.sh: run ShellCheck on every shell script in the repo
# =============================================================================
# What: checks each *.sh file plus each script without that ending whose first
#   line names bash or sh (such as system_files/usr/libexec/greatlem0n-*).
#   Files come from git, new uncommitted ones included, ignored ones not.
# Where: called by `just lint` (Justfile) and by
#   .github/workflows/validate-shellcheck.yml, so both check the same files.
#   Not installed in the image.
# Usage: bash .github/scripts/lint-shell.sh
# Exit status: 0 when every script passes; 1 when any fails, or when no
#   script is found (a moved folder can't make it pass by checking nothing).
# =============================================================================
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

if ! command -v shellcheck >/dev/null; then
    echo "shellcheck isn't installed" >&2
    exit 1
fi

# --- Collect the scripts -----------------------------------------------------
listed="$(mktemp)"
trap 'rm -f "$listed"' EXIT
git ls-files -z --cached --others --exclude-standard >"$listed"

scripts=()
while IFS= read -r -d '' file; do
    [[ -f "$file" ]] || continue
    if [[ "$file" == *.sh ]] || head -n 1 -- "$file" | grep -aqE '^#!.*[/ ](ba)?sh( |$)'; then
        scripts+=("$file")
    fi
done <"$listed"

if (( ${#scripts[@]} == 0 )); then
    echo "No shell scripts found" >&2
    exit 1
fi

# --- Check them all, then report ---------------------------------------------
failed=()
for script in "${scripts[@]}"; do
    shellcheck -x -- "$script" || failed+=("$script")
done

if (( ${#failed[@]} > 0 )); then
    echo "ShellCheck failed on ${#failed[@]} of ${#scripts[@]} scripts:" >&2
    printf '  %s\n' "${failed[@]}" >&2
    exit 1
fi
echo "All ${#scripts[@]} shell scripts passed ShellCheck"
