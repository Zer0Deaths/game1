--!strict
-- SaveStore: session-locked player saves on one DataStore key per player.
-- No Instances: the DataStore, clock and wait are passed in, so the Lune tests run it
-- against a fake DataStore with outages, two "servers" and crashes.
--
-- Why each part exists
--   * Session lock. A save record carries meta.lock = {job, session, at}. Only the server
--     (job) and load (session) that hold the lock may write; every write checks it inside
--     UpdateAsync. A second server waits for the lock to be released, and only takes it
--     over when the holder looks dead (no refresh for LOCK_STALE) or after LOCK_WAIT.
--     After a takeover the old server's writes are refused and it is told (onLost), so
--     two servers can never both land progress: no dupes, no rollbacks over newer data.
--   * One record. Wallet, keys, Bag, pity and the open chest reveal are one table, written
--     in one UpdateAsync. A chest open (key spent + item banked) lands whole or not at all.
--   * commit(). Forces a write now and waits for it. Call it after anything worth money
--     (a chest open, a Robux receipt) before telling the player it happened.
--   * Retries with backoff and a request-budget check, so an outage only delays saves.
--   * Versioning. Each record has v = SaveSchema.VERSION. Older ones are migrated on load;
--     a NEWER one (from a later server build) is refused rather than downgraded.
--   * Legacy import. The first load of a player with no record reads the live build's old
--     store once (read-only) and migrates it.
--   * Receipts. The last 100 Robux purchase ids live in the record, so a receipt is
--     granted exactly once even if Roblox retries it.

local SaveSchema = require((script.Parent :: Instance):WaitForChild("SaveSchema")) :: any

local SaveStore = {}
SaveStore.__index = SaveStore

SaveStore.LOCK_STALE = 180 -- s without a refresh before a lock counts as dead (3 autosaves)
SaveStore.LOCK_WAIT = 20 -- s a load waits for a live lock before taking it over
SaveStore.LOCK_RETRY = 2 -- s between load attempts while locked
SaveStore.RETRIES = 5 -- attempts per DataStore call
SaveStore.MAX_RECEIPTS = 100
SaveStore.WARN_BYTES = 3_000_000
SaveStore.MAX_BYTES = 4_000_000 -- Roblox's limit per key is 4 MB

export type Options = {
	store: any, -- DataStore: UpdateAsync, RemoveAsync
	legacy: any?, -- old DataStore to import from once (GetAsync only)
	jobId: string, -- game.JobId ("" in Studio is fine)
	placeId: number?,
	now: () -> number, -- os.time
	wait: (number) -> (), -- task.wait
	session: () -> string, -- unique per load, e.g. HttpService:GenerateGUID(false)
	budget: (() -> number)?, -- DataStoreService:GetRequestBudgetForRequestType(UpdateAsync)
	encode: ((any) -> string)?, -- HttpService:JSONEncode, for the size check
	log: ((string) -> ())?, -- warn
	keyPrefix: string?, -- "p" -> key "p12345" (same as the old store)
	lockWait: number?,
	lockStale: number?,
	lockRetry: number?,
}

export type Profile = {
	userId: number,
	key: string,
	session: string,
	data: { [string]: any }, -- the live table the game edits
	receipts: { string },
	active: boolean, -- false once released or lost
	lost: boolean, -- another server took the lock: stop and kick
	saving: boolean,
	releasing: boolean?, -- a release is in flight
	saves: number,
	lastSaved: number,
	imported: boolean, -- came from the old store this load
	stole: boolean, -- took a lock over from another server
	onLost: ((Profile) -> ())?,
}

function SaveStore.new(opts: Options)
	assert(opts.store, "SaveStore: store required")
	local problems = SaveSchema.validate()
	assert(#problems == 0, "SaveSchema: " .. table.concat(problems, "; "))
	local self = setmetatable({}, SaveStore)
	self.opts = opts
	self.profiles = {} :: { [number]: Profile }
	self.lockWait = opts.lockWait or SaveStore.LOCK_WAIT
	self.lockStale = opts.lockStale or SaveStore.LOCK_STALE
	self.lockRetry = opts.lockRetry or SaveStore.LOCK_RETRY
	return self
end

function SaveStore:_log(msg: string)
	if self.opts.log then
		self.opts.log("[Save] " .. msg)
	end
end

function SaveStore:key(userId: number): string
	local prefix: string = self.opts.keyPrefix or "p"
	return prefix .. tostring(userId)
end

-- Runs one DataStore call with retries, backoff and a budget check.
function SaveStore:_call(what: string, fn: () -> any): (boolean, any)
	local err
	for attempt = 1, SaveStore.RETRIES do
		if self.opts.budget then
			local waited = 0
			while self.opts.budget() <= 0 and waited < 10 do
				self.opts.wait(1)
				waited += 1
			end
		end
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		err = result
		self:_log(`{what} failed (try {attempt}): {result}`)
		if attempt < SaveStore.RETRIES then
			self.opts.wait(math.min(8, 2 ^ (attempt - 1)))
		end
	end
	return false, err
end

-- Loads and locks a player's save. Yields. Returns the profile, or nil and a reason:
--   "error"   DataStore down after retries (kick: "saves are down, rejoin soon")
--   "newer"   saved by a newer server build (kick: "the game updated, rejoin")
--   "corrupt" the record isn't a save table (kick, never overwrite it)
--   "busy"    already loaded on this server
function SaveStore:load(userId: number): (Profile?, string?)
	local opts = self.opts
	-- the same player rejoining this server while their last copy is still being released
	local waited = 0
	while self.profiles[userId] and self.profiles[userId].releasing and waited < self.lockWait do
		opts.wait(0.1)
		waited += 0.1
	end
	if self.profiles[userId] then
		return nil, "busy"
	end
	local key = self:key(userId)
	local session = opts.session()
	local started = opts.now()
	local legacyChecked: boolean, legacySeed: any = opts.legacy == nil, nil
	local imported, stole = false, false
	while true do
		local outcome: string?, record: any = nil, nil
		local ok = self:_call("load " .. key, function()
			return opts.store:UpdateAsync(key, function(old: any): (any, any)
				-- UpdateAsync may run this more than once: only set locals here
				outcome, record, imported, stole = nil, nil, false, false
				local now = opts.now()
				local rec: any = old
				if rec == nil then
					if not legacyChecked then
						outcome = "legacy"
						return nil
					end
					imported = legacySeed ~= nil
					rec = {
						v = if legacySeed then 0 else SaveSchema.VERSION,
						data = legacySeed or {},
						meta = { created = now },
					}
				end
				if type(rec) ~= "table" or type(rec.data) ~= "table" then
					outcome = "corrupt"
					return nil
				end
				local meta: any = if type(rec.meta) == "table" then rec.meta else {}
				local lock = meta.lock
				if type(lock) == "table" and not (lock.job == opts.jobId and lock.session == session) then
					local age = now - (tonumber(lock.at) or 0)
					if age < self.lockStale and now - started < self.lockWait then
						outcome = "locked"
						return nil
					end
					stole = true
				end
				local data, why = SaveSchema.upgrade(rec.data, rec.v)
				if not data then
					outcome = why or "corrupt"
					return nil
				end
				if (data.Created or 0) == 0 then
					data.Created = meta.created or now
				end
				data.LastSeen = now
				meta.lock = { job = opts.jobId, place = opts.placeId, session = session, at = now }
				meta.loads = (tonumber(meta.loads) or 0) + 1
				if type(meta.receipts) ~= "table" then
					meta.receipts = {}
				end
				local out = { v = SaveSchema.VERSION, data = data, meta = meta }
				outcome, record = "ok", out
				return out, { userId }
			end)
		end)
		if not ok then
			return nil, "error"
		end
		if outcome == "legacy" then
			local got, old = self:_call("legacy " .. key, function()
				return opts.legacy:GetAsync(key)
			end)
			if not got then
				-- never start a fresh save over an old one we couldn't read
				return nil, "error"
			end
			legacyChecked = true
			legacySeed = if type(old) == "table" then old else nil
		elseif outcome == "locked" then
			self:_log(`{key} is open on another server, waiting`)
			opts.wait(self.lockRetry)
		elseif outcome == "ok" and record then
			if self.profiles[userId] then
				return nil, "busy"
			end
			local receipts = {}
			for _, id in record.meta.receipts do
				if type(id) == "string" then
					table.insert(receipts, id)
				end
			end
			local profile: Profile = {
				userId = userId,
				key = key,
				session = session,
				data = record.data,
				receipts = receipts,
				active = true,
				lost = false,
				saving = false,
				saves = 0,
				lastSaved = opts.now(),
				imported = imported,
				stole = stole,
				onLost = nil,
			}
			if stole then
				self:_log(`{key}: took the lock over from a server that didn't release it`)
			end
			self.profiles[userId] = profile
			return profile, nil
		else
			return nil, outcome or "error"
		end
	end
end

local function lose(self, profile: Profile)
	if profile.lost then
		return
	end
	profile.lost = true
	profile.active = false
	if self.profiles[profile.userId] == profile then
		self.profiles[profile.userId] = nil
	end
	self:_log(`{profile.key}: lock lost to another server, this copy stops saving`)
	if profile.onLost then
		task.spawn(profile.onLost, profile)
	end
end

-- Writes the profile now. Yields. `release` also frees the lock (player left / shutdown).
-- Returns true once the write has landed. Writes for one profile never overlap: a call
-- made while one is in flight waits for it, then writes the newer state.
function SaveStore:save(profile: Profile, release: boolean?): boolean
	while profile.saving do
		self.opts.wait(0.05)
	end
	if not profile.active then
		return false
	end
	local opts = self.opts
	profile.saving = true
	local snapshot = SaveSchema.plain(profile.data)
	local receipts: { string } = table.clone(profile.receipts :: { string })
	if opts.encode then
		local okEncode, json = pcall(opts.encode, snapshot)
		local size = if okEncode and type(json) == "string" then #json else 0
		if size > SaveStore.MAX_BYTES then
			profile.saving = false
			self:_log(`{profile.key}: save is {size} bytes, over the 4 MB limit; NOT written`)
			return false
		elseif size > SaveStore.WARN_BYTES then
			self:_log(`{profile.key}: save is {size} bytes, close to the 4 MB limit`)
		end
	end
	local outcome: string? = nil
	local ok = self:_call("save " .. profile.key, function()
		return opts.store:UpdateAsync(profile.key, function(old: any): (any, any)
			outcome = nil
			if type(old) ~= "table" or type(old.meta) ~= "table" then
				outcome = "lost"
				return nil
			end
			local lock = old.meta.lock
			if type(lock) ~= "table" or lock.job ~= opts.jobId or lock.session ~= profile.session then
				outcome = "lost"
				return nil
			end
			if (tonumber(old.v) or 0) > SaveSchema.VERSION then
				outcome = "lost"
				return nil
			end
			local now = opts.now()
			snapshot.LastSeen = now
			local meta: any = old.meta
			meta.receipts = receipts
			meta.updated = now
			meta.saves = (tonumber(meta.saves) or 0) + 1
			if release then
				meta.lock = nil
			else
				lock.at = now
			end
			outcome = "ok"
			return { v = SaveSchema.VERSION, data = snapshot, meta = meta }, { profile.userId }
		end)
	end)
	profile.saving = false
	if outcome == "lost" then
		lose(self, profile)
		return false
	end
	if not ok or outcome ~= "ok" then
		return false
	end
	profile.saves += 1
	profile.lastSaved = opts.now()
	if release then
		profile.active = false
		if self.profiles[profile.userId] == profile then
			self.profiles[profile.userId] = nil
		end
	end
	return true
end

-- Saves now and waits. Use after a chest open or a purchase, before answering the client.
function SaveStore:commit(profile: Profile): boolean
	return self:save(profile, false)
end

-- Final save + unlock. If it fails the lock stays, and the next server takes over after
-- LOCK_WAIT with the last good save, so nothing is duplicated.
function SaveStore:release(profile: Profile): boolean
	profile.releasing = true
	local ok = self:save(profile, true)
	if not ok and self.profiles[profile.userId] == profile then
		-- couldn't unlock: drop it here; the next server takes over after LOCK_WAIT
		profile.active = false
		self.profiles[profile.userId] = nil
	end
	profile.releasing = false
	return ok
end

-- Grants a Robux purchase once. `apply(data)` edits the save (looks only). Returns true
-- when the grant is saved: only then return PurchaseGranted to Roblox.
function SaveStore:grant(profile: Profile, purchaseId: string, apply: ({ [string]: any }) -> ()): boolean
	if not profile.active then
		return false
	end
	if not table.find(profile.receipts, purchaseId) then
		apply(profile.data)
		table.insert(profile.receipts, purchaseId)
		while #profile.receipts > SaveStore.MAX_RECEIPTS do
			table.remove(profile.receipts, 1)
		end
	end
	-- already applied (maybe this session, maybe saved before): true once it's on disk
	return self:commit(profile)
end

-- Saves every loaded profile (autosave). Yields until all have finished.
function SaveStore:saveAll(release: boolean?): number
	local pending, saved = 0, 0
	for _, profile in self.profiles do
		pending += 1
		task.spawn(function()
			if self:save(profile, release) then
				saved += 1
			end
			pending -= 1
		end)
	end
	while pending > 0 do
		self.opts.wait(0.05)
	end
	return saved
end

-- Right-to-erasure request: deletes the save (and the old store's copy if it can write).
function SaveStore:erase(userId: number): boolean
	local key = self:key(userId)
	local ok = self:_call("erase " .. key, function()
		return self.opts.store:RemoveAsync(key)
	end)
	if self.opts.legacy and self.opts.legacy.RemoveAsync then
		self:_call("erase legacy " .. key, function()
			return self.opts.legacy:RemoveAsync(key)
		end)
	end
	return ok
end

return SaveStore
