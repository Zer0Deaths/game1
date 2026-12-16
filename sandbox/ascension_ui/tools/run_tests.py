#!/usr/bin/env python3
"""Bundle the shared shop modules with small Roblox stubs and run tests/shop_rules.luau
with the `luau` CLI (https://github.com/luau-lang/luau/releases). No Roblox needed.

    python3 sandbox/ascension_ui/tools/run_tests.py [path/to/luau]
"""
import os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SHARED = os.path.join(ROOT, "src", "shared")

STUBS = r"""
Vector3 = { new = function(x, y, z) return { X = x, Y = y, Z = z } end }
CFrame = { new = function(...) return { ... } end }
Random = { new = function(seed)
	math.randomseed(seed or 1)
	return {
		NextNumber = function(_) return math.random() end,
		NextInteger = function(_, a, b) return math.random(a, b) end,
	}
end }
"""

def module(name):
    src = open(os.path.join(SHARED, name + ".luau"), encoding="utf-8").read()
    src = re.sub(r"^--!strict\n", "", src)
    src = src.replace("require(script.Parent.GearManifest) :: any", "__mods.GearManifest")
    # drop type exports/annotations the plain CLI handles fine; keep code as-is
    return f"__mods.{name} = (function()\n{src}\nend)()\n"

def main():
    luau = sys.argv[1] if len(sys.argv) > 1 else "luau"
    server = open(os.path.join(ROOT, "src", "server", "ShopServer.server.luau"), encoding="utf-8").read()
    start = re.search(r"gear = \{(.*?)\n\t\t\},", server, re.S).group(1)
    ids = re.findall(r'\["([^"]+)"\]', start)
    bundle = STUBS + "local __mods = {}\n"
    for name in ("GearManifest", "Catalog", "GearCatalog"):
        bundle += module(name)
    bundle += "Catalog = __mods.Catalog\nGearCatalog = __mods.GearCatalog\n"
    bundle += "STARTING_GEAR = {" + ", ".join(f'"{i}"' for i in ids) + "}\n"
    bundle += open(os.path.join(ROOT, "tests", "shop_rules.luau"), encoding="utf-8").read()
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False) as f:
        f.write(bundle)
        path = f.name
    sys.exit(subprocess.call([luau, path]))

if __name__ == "__main__":
    main()
