--!nonstrict
-- ASCENSION gear forge, v2 toon look (16 Dec). Drop-in for Astra's forge.server.luau.
--
-- Builds one MeshPart template per gear part from the Luau geometry modules in
-- ServerStorage.GearGeometry, into ReplicatedStorage.GearModels, exactly like
-- Astra's forge, plus three things the first import lost:
--   c   baked shade per vertex (AO, dark creases, bright bevels). Roblox multiplies
--       vertex colours by Part.Color, so one mesh still serves all five rarities.
--   uv  box-projected UVs (1 tile = 4 studs), so materials have something to map onto.
--   o   outline width. The forge adds an inverted hull: a copy pushed out along the
--       smoothed normals, faces flipped, painted near-black. Back faces are culled,
--       so only a dark rim around the silhouette shows, in ViewportFrames too.
-- The manifest's tris, size and centre already include the hull.
-- No assets are uploaded: everything is built in memory at run time.

local Rep = game:GetService("ReplicatedStorage")
local assets = game:GetService("AssetService")
local geometry = game:GetService("ServerStorage"):WaitForChild("GearGeometry")
local shared = Rep:WaitForChild("AscensionGear")
local manifest = require(shared:WaitForChild("GearManifest"))
local V = Vector3.new

local library = Instance.new("Folder")
library.Name = "GearModels"
library.Parent = Rep

local OUTLINE = Color3.fromRGB(13, 10, 15)

local function key(p: Vector3)
	return string.format("%.3f,%.3f,%.3f", p.X, p.Y, p.Z)
end

local function bake(data, mesh, info)
	local v, n, f, c, uv = data.v, data.n, data.f, data.c, data.uv
	local normals, points, vertices, corner, colours, uvs = {}, {}, {}, {}, {}, {}
	local shades = {}
	for i = 1, #n, 3 do
		normals[#normals + 1] = mesh:AddNormal(V(n[i], n[i + 1], n[i + 2]))
	end
	local count = #v // 4
	for i = 1, count do
		local j = (i - 1) * 4
		local p = V(v[j + 1], v[j + 2], v[j + 3])
		points[i] = p
		vertices[i] = mesh:AddVertex(p)
		corner[i] = normals[v[j + 4]]
		local s = c and c[i] or 255
		local id = shades[s]
		if not id then
			id = mesh:AddColor(Color3.fromRGB(s, s, s), 1)
			shades[s] = id
		end
		colours[i] = id
		uvs[i] = mesh:AddUV(uv and Vector2.new(uv[(i - 1) * 2 + 1], uv[(i - 1) * 2 + 2]) or Vector2.zero)
	end
	for i = 1, #f, 3 do
		local a, b, d = f[i], f[i + 1], f[i + 2]
		local face = mesh:AddTriangle(vertices[a], vertices[b], vertices[d])
		mesh:SetFaceNormals(face, { corner[a], corner[b], corner[d] })
		mesh:SetFaceColors(face, { colours[a], colours[b], colours[d] })
		mesh:SetFaceUVs(face, { uvs[a], uvs[b], uvs[d] })
	end

	local width = data.o or 0
	if width > 0 then
		-- Smooth normal per position: area-weighted face normals of every vertex that
		-- shares the spot, so hard edges and seams never split the hull open.
		local sum = {}
		for i = 1, #f, 3 do
			local a, b, d = points[f[i]], points[f[i + 1]], points[f[i + 2]]
			local w = (b - a):Cross(d - a) -- length = 2 x area, direction = face normal
			for _, idx in { f[i], f[i + 1], f[i + 2] } do
				local k = key(points[idx])
				sum[k] = (sum[k] or Vector3.zero) + w
			end
		end
		local black = mesh:AddColor(OUTLINE, 1)
		local flat = mesh:AddUV(Vector2.zero)
		local hull, inward = {}, {}
		local function copy(idx)
			if not hull[idx] then
				local s = sum[key(points[idx])]
				local dir = (s and s.Magnitude > 1e-9) and s.Unit or Vector3.yAxis
				hull[idx] = mesh:AddVertex(points[idx] + dir * width)
				inward[idx] = mesh:AddNormal(-dir)
			end
			return hull[idx]
		end
		for i = 1, #f, 3 do
			local a, b, d = f[i], f[i + 1], f[i + 2]
			-- Reversed winding: the hull faces inward, so only its far side draws.
			local face = mesh:AddTriangle(copy(d), copy(b), copy(a))
			mesh:SetFaceNormals(face, { inward[d], inward[b], inward[a] })
			mesh:SetFaceColors(face, { black, black, black })
			mesh:SetFaceUVs(face, { flat, flat, flat })
		end
	end

	mesh:RemoveUnused()
	local faces = #mesh:GetFaces()
	if faces ~= info.tris then
		warn("ASCENSION gear", info.mesh, "has", faces, "triangles, manifest says", info.tris)
	end
	local status, content = assets:CreateDataModelContentAsync(Content.fromObject(mesh))
	assert(status == Enum.CreateContentResult.Success, tostring(status))
	local template = assets:CreateMeshPartAsync(content, { CollisionFidelity = Enum.CollisionFidelity.Box })
	template.Name = info.mesh
	template.Anchored = true
	template.Massless = true
	template.CanCollide = false
	template.CanQuery = false
	template.CanTouch = false
	template.CastShadow = true
	template.Color = Color3.new(1, 1, 1)
	template:SetAttribute("Triangles", faces)
	template:SetAttribute("Centre", data.centre)
	if (template.MeshSize - info.size).Magnitude > 0.02 then
		warn("ASCENSION gear", info.mesh, "size", template.MeshSize, "manifest", info.size)
	end
	template.Parent = library
end

local jobs = {}
for towerKey, tower in manifest.towers do
	for name, info in tower.parts do
		local folder = geometry:FindFirstChild(towerKey)
		local src = folder and folder:FindFirstChild(name)
		if src then
			table.insert(jobs, { source = src, info = info })
		else
			warn("ASCENSION gear: no geometry for", towerKey, name)
		end
	end
end
library:SetAttribute("Total", #jobs)
local cursor, finished, failures = 0, 0, 0
local function worker()
	while cursor < #jobs do
		cursor += 1
		local job = jobs[cursor]
		local mesh
		local ok, err = pcall(function()
			mesh = assert(assets:CreateEditableMesh(), "Mesh budget unavailable")
			bake(require(job.source), mesh, job.info)
		end)
		if mesh then
			mesh:Destroy()
		end
		if not ok then
			failures += 1
			if failures <= 5 then
				warn("ASCENSION gear forge", job.info.mesh, err)
			end
		end
		finished += 1
		library:SetAttribute("Done", finished)
		if finished == #jobs then
			library:SetAttribute("Failed", failures)
			library:SetAttribute("Complete", true)
			print(("ASCENSION gear forge: %d parts, %d failed"):format(#jobs, failures))
		end
		task.wait()
	end
end
for _ = 1, 4 do
	task.spawn(worker)
end
