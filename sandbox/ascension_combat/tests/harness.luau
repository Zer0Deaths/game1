-- Headless harness: runs the combat ModuleScripts in Lune with just enough of the
-- Roblox API faked (script, game:GetService, WaitForChild, require by Instance).
-- Vector3 comes from Lune's own Roblox library, so the maths is the real thing.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local Harness = {}

local ROOT = "sandbox/ascension_combat/src"
-- Roblox name -> folder on disk
local MOUNTS = {
	ReplicatedStorage = ROOT .. "/shared",
	ServerScriptService = ROOT .. "/server",
}

local cache = {}
local nodeMeta = {}

-- fs yields, and yielding inside __index is not allowed, so index every file up front
local files, dirs = {}, {}
local function walk(dir: string)
	dirs[dir] = true
	for _, name in fs.readDir(dir) do
		local p = dir .. "/" .. name
		if fs.isDir(p) then
			walk(p)
		elseif string.sub(name, -5) == ".luau" then
			files[p] = fs.readFile(p)
		end
	end
end
walk(ROOT)

local function node(path: string, parent: any?)
	return setmetatable({ __path = path, __parent = parent }, nodeMeta)
end

local function childPath(path: string, name: string): string?
	if files[path .. "/" .. name .. ".luau"] then
		return path .. "/" .. name .. ".luau"
	elseif dirs[path .. "/" .. name] then
		return path .. "/" .. name
	end
	return nil
end

nodeMeta.__index = function(self, key)
	if key == "Parent" then
		return rawget(self, "__parent")
	elseif key == "WaitForChild" or key == "FindFirstChild" then
		return function(me, name)
			local base = rawget(me, "__path")
			local dir = if string.sub(base, -5) == ".luau" then nil else base
			local p = dir and childPath(dir, name)
			if not p then
				if key == "WaitForChild" then
					error("harness: no child " .. name .. " under " .. base)
				end
				return nil
			end
			return node(p, me)
		end
	elseif key == "Name" then
		return string.match(rawget(self, "__path"), "([^/]+)$")
	end
	local base = rawget(self, "__path")
	local p = childPath(base, key)
	if p then
		return node(p, self)
	end
	error("harness: no member " .. tostring(key) .. " on " .. base)
end

local fakeGame = {
	GetService = function(_, name)
		local path = MOUNTS[name]
		assert(path, "harness: no service " .. name)
		return node(path, nil)
	end,
}

local function requireNode(n)
	local path = rawget(n, "__path")
	if cache[path] ~= nil then
		return cache[path]
	end
	local file = path
	if dirs[path] then
		file = path .. "/init.luau"
	end
	local src = files[file]
	assert(src, "harness: no file " .. file)
	-- the parent node of a module file is its directory
	local dir = string.match(file, "^(.*)/[^/]+$")
	-- parents go up to the mounted folder (script.Parent.Parent works like in Studio)
	local function up(d: string): any
		local above = string.match(d, "^(.*)/[^/]+$")
		local mounted = false
		for _, m in MOUNTS do
			mounted = mounted or d == m
		end
		return node(d, if mounted or not above then nil else up(above))
	end
	local parent = up(dir)
	local selfNode = node(path, parent)
	local env = setmetatable({
		script = selfNode,
		game = fakeGame,
		require = function(x)
			if type(x) == "table" and rawget(x, "__path") then
				return requireNode(x)
			end
			return require(x)
		end,
		Vector3 = roblox.Vector3,
		CFrame = roblox.CFrame,
		task = task,
	}, { __index = _G })
	local fn = luau.load(src, { debugName = file, environment = env })
	local result = fn()
	cache[path] = result
	return result
end

function Harness.require(path: string)
	return requireNode(node(path, nil))
end

Harness.shared = function(name)
	return Harness.require(ROOT .. "/shared/Combat/" .. name .. ".luau")
end
Harness.server = function(name)
	return Harness.require(ROOT .. "/server/Combat/" .. name .. ".luau")
end
Harness.Vector3 = roblox.Vector3

return Harness
