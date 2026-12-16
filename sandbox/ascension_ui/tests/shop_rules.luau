-- shop_rules: offline checks for the shop's hard rules. Run with
--   python3 sandbox/ascension_ui/tools/run_tests.py
-- which bundles the shared modules with tiny Roblox stubs and runs this with `luau`.
-- `Catalog`, `GearCatalog` and `STARTING_GEAR` are provided by the bundler.

local failed = 0
local function check(ok: boolean, what: string)
	if ok then
		print("PASS  " .. what)
	else
		failed += 1
		print("FAIL  " .. what)
	end
end

-- 1. The shipped catalog obeys the no-Robux-for-chests rule.
local problems = Catalog.validate()
for _, p in problems do
	print("      " .. p)
end
check(#problems == 0, "catalog: no Robux item grants Marks, keys, shards, chests or gear")

-- 2. The validator actually catches a breach (so check 1 means something).
table.insert(Catalog.robuxFeatured, { id = "bad_mark_pack", name = "1,000 Marks", kind = "marks", price = 99, blurb = "" })
check(#Catalog.validate() > 0, "validator refuses a Robux pack of Marks")
table.remove(Catalog.robuxFeatured)
-- Bundles: one bad item hidden inside a bundle of good ones is still refused.
table.insert(Catalog.bundles[1].contents, { kind = "keys", name = "3 Gilded keys" })
check(#Catalog.validate() > 0, "validator refuses a chest key hidden inside a Robux bundle")
table.remove(Catalog.bundles[1].contents)
table.insert(Catalog.bundles[1].contents, { kind = "gear", name = "Mythic Khopesh" })
check(#Catalog.validate() > 0, "validator refuses gear hidden inside a Robux bundle")
table.remove(Catalog.bundles[1].contents)
check(#Catalog.validate() == 0, "catalog is clean again after the breach tests")
Catalog.chests[1].robux = 49
check(#Catalog.validate() > 0, "validator refuses a Robux price on a chest")
Catalog.chests[1].robux = nil
local saved = Catalog.ascentPass.preview[1].premium
Catalog.ascentPass.preview[1].premium = "Gilded chest key"
check(#Catalog.validate() > 0, "validator refuses a chest key in the Ascent Pass")
Catalog.ascentPass.preview[1].premium = saved

-- 2b. Chest cards: odds add up to 100%, and the Mythic chest takes keys only.
for _, chest in Catalog.chests do
	local sum = 0
	for _, p in chest.odds do
		sum += p
	end
	check(math.abs(sum - 1) < 1e-6, string.format("%s odds add up to 100%% (%.4f)", chest.id, sum * 100))
end
local mythic = Catalog.chest("mythic")
check(mythic ~= nil and mythic.marks == nil and mythic.mythicKeys == 1, "Mythic chest opens with a Mythic key only, never Marks")
check(Catalog.season.endsAt > 1765843200, "season end date is set (shown on every offer card)")

-- 3. Every starting item in the sandbox profile exists in the gear manifest.
for _, id in STARTING_GEAR do
	check(GearCatalog.parse(id) ~= nil, "starting gear parses: " .. id)
end

-- 4. Rolls match the odds shown on the card (within 1 percentage point over 50k pulls).
local rng = Random.new(7)
for _, chest in Catalog.chests do
	local counts = {}
	local N = 50000
	for _ = 1, N do
		local item = GearCatalog.parse(GearCatalog.roll(rng, chest.odds, nil))
		counts[item.rarity] = (counts[item.rarity] or 0) + 1
	end
	local worst = 0
	for rarity, p in chest.odds do
		worst = math.max(worst, math.abs((counts[rarity] or 0) / N - p))
	end
	check(worst < 0.01, string.format("%s rolls match shown odds (worst gap %.2f pts)", chest.id, worst * 100))
end

-- 5. Role bias: about half of a Healer's drops are Healer staffs or armour... at least.
local healer = 0
for _ = 1, 20000 do
	local item = GearCatalog.parse(GearCatalog.roll(rng, Catalog.chests[1].odds, "Healer"))
	if item.role == "Healer" or item.role == nil then
		healer += 1
	end
end
check(healer / 20000 > 0.5, string.format("role bias: %.0f%% of Healer drops are usable by a Healer", healer / 200))

print(string.format("gear bases in manifest: %d (x5 rarities = %d items)", #GearCatalog.bases(), #GearCatalog.bases() * 5))
if failed > 0 then
	error(failed .. " check(s) failed")
end
print("all checks passed")
