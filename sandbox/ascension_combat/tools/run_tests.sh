#!/bin/sh
# Runs the combat rule tests and the Sobek boss tests headless. Needs Lune
# (https://github.com/lune-org/lune), e.g. `rokit add lune-org/lune`. Run from anywhere.
# The Sobek fight simulation is slower and separate:
#   lune run sandbox/ascension_combat/tests/sobek.sim.luau [-- quick]
#   lune run sandbox/ascension_combat/tests/sobek.sim.luau -- gear   (chest gear balance, docs/GEAR_STATS.md)
#   lune run sandbox/ascension_combat/tests/chests.sim.luau   (chest odds + hours to Legendary/Mythic, docs/CHESTS.md)
#   lune run sandbox/ascension_combat/tests/roles.ladder.luau  (role damage ladder, Warrior = 100)
cd "$(dirname "$0")/../../.." || exit 1
lune run sandbox/ascension_combat/tests/combat.test.luau && lune run sandbox/ascension_combat/tests/gear.test.luau && lune run sandbox/ascension_combat/tests/sobek.test.luau && lune run sandbox/ascension_combat/tests/godmoves.test.luau && lune run sandbox/ascension_combat/tests/chests.test.luau && lune run sandbox/ascension_combat/tests/save.test.luau
