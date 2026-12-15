#!/bin/sh
# Runs the combat rule tests headless. Needs Lune (https://github.com/lune-org/lune),
# e.g. `rokit add lune-org/lune`. Run from anywhere; it cds to the repo root.
cd "$(dirname "$0")/../../.." && lune run sandbox/ascension_combat/tests/combat.test.luau
