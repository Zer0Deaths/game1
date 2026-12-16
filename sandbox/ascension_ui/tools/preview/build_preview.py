#!/usr/bin/env python3
"""Run the real shop Luau against small Roblox stand-ins and write the GUI trees as JSON.
    python3 tools/preview/build_preview.py  ->  tools/preview/out/screens.json
Then: node tools/preview/render.js  ->  docs/mockups/shop_*.png
"""
import os, re, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SRC = {"Theme": "src/shared", "Catalog": "src/shared", "GearCatalog": "src/shared", "GearManifest": "src/shared",
       "Widgets": "src/client/UI", "ShopArt": "src/client/UI", "Shop": "src/client/UI"}

def loader(name):
    src = open(os.path.join(ROOT, SRC[name], name + ".luau"), encoding="utf-8").read()
    src = re.sub(r"^--!\w+\n", "", src)
    return f"__loaders.{name} = function(script)\n{src}\nend\n"

def main():
    luau = sys.argv[1] if len(sys.argv) > 1 else "luau"
    server = open(os.path.join(ROOT, "src/server/ShopServer.server.luau"), encoding="utf-8").read()
    ids = re.findall(r'\["([^"]+)"\]', re.search(r"gear = \{(.*?)\n\t\t\},", server, re.S).group(1))
    bundle = open(os.path.join(HERE, "stubs.luau"), encoding="utf-8").read() + "\n"
    for name in SRC:
        bundle += loader(name)
    bundle += "STARTING_GEAR = {" + ", ".join(f'"{i}"' for i in ids) + "}\n"
    bundle += open(os.path.join(HERE, "driver.luau"), encoding="utf-8").read()
    os.makedirs(os.path.join(HERE, "out"), exist_ok=True)
    path = os.path.join(HERE, "out", "bundle.luau")
    open(path, "w", encoding="utf-8").write(bundle)
    res = subprocess.run([luau, path], capture_output=True, text=True)
    if res.returncode != 0:
        sys.stderr.write(res.stdout[-2000:] + res.stderr)
        sys.exit(1)
    open(os.path.join(HERE, "out", "screens.json"), "w", encoding="utf-8").write(res.stdout.strip().splitlines()[-1])
    print("wrote tools/preview/out/screens.json")

if __name__ == "__main__":
    main()
