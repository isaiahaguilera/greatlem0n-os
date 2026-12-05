#!/usr/bin/bash

set -eoux pipefail

###############################################################################
# Zest-Only zest Recipes
###############################################################################
# Appends every custom/zest/zest-only/*.just to /usr/bin/zest, which the
# shared build/02-system-config.sh has just written from custom/zest/*.just.
# These recipes only make sense on :zest (for example `zest update`, which
# runs zest's own update timers), so the :stable image, which reads only
# custom/zest/*.just, never gets them.
#
# Same layout as 02: a "# --- file ---" line before each file. Parsing the
# result fails the build on a syntax error or a recipe name used twice.
###############################################################################

for file in /ctx/custom/zest/zest-only/*.just; do
    [ -e "$file" ] || continue
    printf '\n# --- zest-only/%s ---\n\n' "$(basename "$file")" >>/usr/bin/zest
    cat "$file" >>/usr/bin/zest
done

just --justfile /usr/bin/zest --summary

echo "Zest-only recipes complete!"
