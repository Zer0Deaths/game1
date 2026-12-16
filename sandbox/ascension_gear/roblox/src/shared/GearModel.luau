--!nonstrict
-- Assemble one gear item from the forged templates (v2 toon look, 16 Dec).
-- Same job as Astra's GearModel.luau; the changes are marked "v2".
--
--   GearModel.mount(parent, item, options) -> Model
--   item    = { tower = "norse", kit = "sword", variant = "long-bar-wrap-lobed", rarity = "legendary" }
--   options = { pose = CFrame, width = studs (fit the longest side, for displays),
--               hand = BasePart (weld into a hand; pose is then the grip offset) }

local Rep = game:GetService("ReplicatedStorage")
local shared = Rep:WaitForChild("AscensionGear")
local manifest = require(shared:WaitForChild("GearManifest"))
local library = Rep:WaitForChild("GearModels")
local C = CFrame.new
local G = {}

-- v2: every paint entry maps to SmoothPlastic, Foil or Neon. The shading lives in
-- the mesh's vertex colours now, so materials stay simple and read the same in a
-- ViewportFrame (no reflections) as in the world.
local function material(paint)
	if paint[5] > 1 then
		return Enum.Material.Neon
	end
	return Enum.Material[paint[1]] or Enum.Material.SmoothPlastic
end

local function assemble(owner, options)
	local item = owner.item
	local tower = manifest.towers[item.tower]
	local kit = tower.kits[item.kit]
	local palette = manifest.paint[item.tower][item.rarity]
	local names = table.clone(kit.variants[item.variant])
	if kit.flair and (item.rarity == "legendary" or item.rarity == "mythic") then
		table.insert(names, "flair_ring")
		if item.rarity == "mythic" then
			table.insert(names, "flair_orbit")
		end
	end
	local model = owner.model
	local pieces = {}
	for _, name in names do
		local info = tower.parts[name]
		local template = library:FindFirstChild(info.mesh)
		local deadline = os.clock() + 60
		while not template and not owner.dead and os.clock() < deadline do
			task.wait(0.1)
			template = library:FindFirstChild(info.mesh)
		end
		if owner.dead then
			return
		end
		if not template then
			model:SetAttribute("Failed", true)
			return
		end
		local part = template:Clone()
		local paint = palette[info.role]
		part.Color = Color3.fromRGB(table.unpack(paint[2]))
		part.Material = material(paint)
		part.CastShadow = not options.noShadow
		local centre = template:GetAttribute("Centre")
		local offset = C(centre)
		if string.sub(name, 1, 6) == "flair_" then
			-- The manifest stores a uniformly scaled basis; parts need scale apart from rotation.
			local basis = kit.flair
			local size = basis.RightVector.Magnitude
			local rotation = CFrame.fromMatrix(basis.Position, basis.RightVector.Unit, basis.UpVector.Unit)
			offset = rotation * C(centre * size)
			part.Size *= size
		end
		part.CFrame = offset
		pieces[#pieces + 1] = part
	end
	for _, part in pieces do
		part.Parent = model
	end
	model.WorldPivot = C()
	if options.hand then
		local hand = options.hand
		for _, part in pieces do
			local offset = options.pose * part.CFrame
			part.CFrame = hand.CFrame * offset
			part.Anchored = false
			local weld = Instance.new("Weld")
			weld.Name = "Grip"
			weld.Part0 = hand
			weld.Part1 = part
			weld.C0 = offset
			weld.Parent = part
		end
	else
		local bounds, extent = model:GetBoundingBox()
		if options.width then
			local factor = options.width / math.max(extent.X, extent.Y, extent.Z)
			model:ScaleTo(factor)
			model:PivotTo(options.pose * C(-bounds.Position * factor))
		else
			model:PivotTo(options.pose * C(-bounds.Position))
		end
	end
	model:SetAttribute("Ready", true)
end

function G.mount(parent, item, options)
	options = options or {}
	local model = Instance.new("Model")
	model.Name = ("%s:%s:%s:%s"):format(item.tower, item.kit, item.variant, item.rarity)
	local owner = { item = item, model = model }
	model.Destroying:Connect(function()
		owner.dead = true
	end)
	model.Parent = parent
	task.defer(function()
		local ok, err = pcall(assemble, owner, options)
		if not ok and not owner.dead then
			model:SetAttribute("Failed", true)
			warn("ASCENSION gear assembly failed", model.Name, err)
		end
	end)
	return model
end

-- Every variant id of a kit, in manifest order where possible.
function G.variants(towerKey, kit)
	local out = {}
	for id in manifest.towers[towerKey].kits[kit].variants do
		table.insert(out, id)
	end
	table.sort(out)
	return out
end

G.manifest = manifest
return G
