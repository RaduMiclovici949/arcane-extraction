--!strict
-- Owns persistence: loads each player's profile with a session lock
-- (ProfileStore), saves it automatically, and releases it on leave.
--
-- Field ownership (rule 1): DataService stores the whole profile, but each
-- field has exactly ONE service that writes it:
--   Gold        -> DataService (AddGold / TrySpendGold below)
--   Stash, StashSlots, Equipped, NewPlayerItemsGiven, ClaimTimes, Packed, Run.Carried, Materials -> InventoryService
--   Run (except Carried), Stats, Trophies, Settlements -> RaidService
--   OwnedBrooms -> BroomService
--   Unlocks, Cosmetics -> UnlockService
--   Level, XP, Grimoire -> ProgressionService
--   Quests -> QuestService
--   House.Tier, House.Furniture -> HouseService, House.Buildings -> BuildingService, Research -> ResearchService
--   (v26, 0.46 WP11) House.Theme, House.Decor -> DecorService, Crafting -> CraftingService,
--   Businesses -> BusinessService, Estate -> EstateService
-- Other services may read via GetData but must not write fields they don't own.
--
-- Replication: Gold is mirrored to the Player attribute "Gold" and
-- "DataLoaded" is set to true once the profile is ready. No remotes needed.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProfileStore = require(script.Parent.Parent.Parent.Packages.ProfileStore)
local Lifecycle = require(ReplicatedStorage.Shared.Util.Lifecycle)
local DataConfig = require(ReplicatedStorage.Shared.Config.Data)
local SaveMigrations = require(script.Parent.Parent.Parent.Util.SaveMigrations)
local SaveGuard = require(script.Parent.Parent.Parent.Util.SaveGuard)

-- bound = true: can never be sold (free starting items). Absent = normal item.
export type ItemInstance = {
	uid: string,
	id: string,
	tier: number,
	bound: boolean?,
	cleansed: boolean?,
	e: number?, -- 0.3: enhancement level (Util/Enhancement)
	ef: number?, -- 0.3: failed attempts toward the next level (pity)
	o: string?, -- 0.48 WP01: origin tag, presentation only ("intro" = first expedition keepsake)
}

-- Present only while the player is inside a map (ARCHITECTURE §6).
export type RunData = {
	MapId: string,
	IsRed: boolean, -- true once the player turned Red: leaving or crashing now counts as death
	Carried: { ItemInstance }, -- the bag: loot picked up this run
	CarriedGold: number, -- coins from merchants, banked only on extraction
	StartedAt: number, -- os.time()
	SquadId: string?, -- set when the run started as a squad (SquadService); members share it
	Role: string?, -- "Police" for a police run (Config/Roles); nil = Wizard
	GhostStartedAt: number?, -- legacy (0.2-0.4 ghost clock); no longer written or read (0.45 F01)
}

export type SaveData = {
	DataVersion: number,
	Gold: number,
	Stash: { ItemInstance },
	StashSlots: number,
	Equipped: {
		Spells: { ItemInstance | false },
		Armor: ItemInstance | false,
		Bag: ItemInstance | false,
		Wand: ItemInstance | false,
		Trinket: ItemInstance | false,
	},
	NewPlayerItemsGiven: boolean,
	ClaimTimes: { [string]: number }, -- free claim id -> os.time() of last claim
	Packed: { ItemInstance }, -- packed in the Tavern for the next run
	OwnedBrooms: { string }, -- BroomService; bought broom ids (never lost)
	House: {
		Tier: number, -- HouseService; 0 = no house
		Buildings: { { Type: string, Level: number, LastCollected: number } }, -- BuildingService
	},
	Research: {
		Done: { string },
		Active: { Id: string, EndsAt: number }?,
		Queue: { { Id: string, Seconds: number } }, -- v26 (M8.27)
	}, -- ResearchService
	Run: RunData?,
	Unlocks: { [string]: boolean }, -- UnlockService
	Materials: { [string]: number }, -- InventoryService
	Trophies: { { id: string, c: string?, value: number } }, -- RaidService
	Level: number, -- ProgressionService
	XP: number, -- ProgressionService
	Grimoire: { [string]: boolean }, -- ProgressionService (0.46: false = Discovered, true = Catalogued; GrimoireService)
	Quests: { Active: { { Id: string, Progress: number } }, Done: { [string]: number } }, -- QuestService
	Settlements: { any }, -- RaidService (pending run settlements)
	Cosmetics: { Hat: string, Dye: string, Trail: string, BroomSkin: string, Aura: string, Title: string }, -- UnlockService
	Stats: {
		Raids: number,
		Extractions: number,
		Deaths: number,
		Arrests: number, -- Red players taken down as police
	},
}

type Profile = ProfileStore.Profile<SaveData>
type Store = ProfileStore.ProfileStore<SaveData>

local KICK_LOAD_FAILED = "Your data couldn't be loaded. Please rejoin in a moment."
local KICK_SESSION_ENDED = "Your data was loaded on another server. Please rejoin."
local KICK_FUTURE_SAVE = "This server is out of date for your save. Please rejoin to get a newer server."
local KICK_BAD_SAVE =
	"There's a problem with your saved data, so it wasn't loaded. Please contact support; nothing was changed."

local DataService = {}

local sessions: Store -- the live store, or its in-memory mock in Studio
local usingMock = false
local profiles: { [Player]: Profile } = {}
local loadedCallbacks: { (Player, SaveData) -> () } = {}
local releasingCallbacks: { (Player, SaveData) -> () } = {}

local function profileKey(player: Player): string
	return `Player_{player.UserId}`
end

-- Upgrades old saves to the current DataVersion (Util/SaveMigrations),
-- all or nothing: on failure the data is unchanged and the reason returned.
local function migrate(data: SaveData): (boolean, string?)
	return SaveMigrations.runAtomic(data)
end

local function replicate(player: Player, data: SaveData)
	player:SetAttribute("Gold", data.Gold)
end

local function isValidAmount(amount: any): boolean
	return typeof(amount) == "number"
		and amount == amount -- not NaN
		and amount > 0
		and amount <= DataConfig.MaxGold
		and amount % 1 == 0 -- whole number (also rejects inf)
end

-- Quarantine store (0.25 corrective H03): a copy of every refused profile, so
-- support can investigate / recover it. The original is never changed.
local QUARANTINE_SUFFIX = "_Quarantine"
local PRE_READ_ATTEMPTS = 3

local function quarantine(player: Player, why: string, value: any)
	if usingMock then
		return -- Studio mock: nothing durable to protect
	end
	local ok, err = pcall(function()
		DataStoreService:GetDataStore(DataConfig.StoreName .. QUARANTINE_SUFFIX)
			:SetAsync(`{profileKey(player)}:{os.time()}`, { reason = why, at = os.time(), value = value })
	end)
	if not ok then
		warn(`[DataService] could not quarantine {player.UserId}: {err}`)
	end
end

-- Reads the stored record BEFORE ProfileStore does: ProfileStore replaces a
-- corrupt record with a fresh template ("Invalid profile was overwritten"),
-- which would silently wipe the player. Returns "new" | "ok" | "corrupt" |
-- "error" (DataStore unavailable: fail closed).
local function preRead(player: Player): (string, any)
	if usingMock then
		return "ok", nil
	end
	local store = DataStoreService:GetDataStore(DataConfig.StoreName)
	for attempt = 1, PRE_READ_ATTEMPTS do
		local ok, raw = pcall(function()
			return store:GetAsync(profileKey(player))
		end)
		if ok then
			return SaveGuard.checkRaw(raw), raw
		end
		warn(`[DataService] pre-read {attempt}/{PRE_READ_ATTEMPTS} failed for {player.UserId}: {raw}`)
		if attempt < PRE_READ_ATTEMPTS then
			task.wait(0.5 * attempt)
		end
	end
	return "error", nil
end

local function loadPlayer(player: Player)
	local raw, rawValue = preRead(player)
	if raw == "error" or raw == "corrupt" then
		if raw == "corrupt" then
			warn(`[DataService] refused corrupt stored profile of {player.UserId} (kept unchanged, quarantined)`)
			quarantine(player, "corrupt stored record", rawValue)
		end
		if player.Parent == Players then
			player:Kick(if raw == "corrupt" then KICK_BAD_SAVE else KICK_LOAD_FAILED)
		end
		return
	end
	-- The record ProfileStore actually acquires (atomically, inside UpdateAsync)
	-- is checked too (0.25 corrective H03 round 2): if it is corrupt at that
	-- moment, ProfileStore refuses it (vendor patch) instead of overwriting it.
	local refused = false
	local refusedValue: any = nil
	local params = {
		-- Stop retrying if the player leaves while we're waiting on a session lock,
		-- or once the acquired record was refused
		Cancel = function(): boolean
			return player.Parent ~= Players or refused
		end,
		RefuseOverwrite = function(acquired: any)
			refused = true
			refusedValue = acquired
		end,
	}
	local profile = sessions:StartSessionAsync(profileKey(player), params :: any)

	if refused then
		warn(
			`[DataService] ProfileStore acquired a corrupt record for {player.UserId}: refused, kept unchanged, quarantined`
		)
		quarantine(player, "corrupt record at session acquisition", refusedValue)
		if profile then
			profile:EndSession()
		end
		if player.Parent == Players then
			player:Kick(KICK_BAD_SAVE)
		end
		return
	end

	if profile == nil then
		if player.Parent == Players then
			player:Kick(KICK_LOAD_FAILED)
		end
		return
	end

	-- 0.25 WP4: refuse saves this server must not touch (a newer version, or
	-- malformed) BEFORE changing anything, so they're saved back unchanged.
	local verdict, why = SaveGuard.check(profile.Data, DataConfig.Template)
	if verdict ~= "ok" then
		warn(`[DataService] refused save of {player.UserId} ({verdict}): {why}`)
		quarantine(player, `{verdict}: {why}`, profile.Data)
		profile:EndSession() -- data untouched
		if player.Parent == Players then
			player:Kick(if verdict == "future" then KICK_FUTURE_SAVE else KICK_BAD_SAVE)
		end
		return
	end
	profile:AddUserId(player.UserId) -- GDPR: links the key to the user for erasure requests
	SaveGuard.normalizeVersion(profile.Data) -- no DataVersion = v1
	-- old shape first (each step sees the save as it was); a failing step
	-- refuses the save unchanged, like a malformed one (0.45 R6.3)
	local migrated, migrateError = migrate(profile.Data)
	if not migrated then
		warn(`[DataService] migration failed for {player.UserId}: {migrateError}`)
		quarantine(player, `migration failed: {migrateError}`, profile.Data)
		profile:EndSession() -- data untouched
		if player.Parent == Players then
			player:Kick(KICK_BAD_SAVE)
		end
		return
	end
	profile:Reconcile() -- then fill in any template fields still missing

	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		-- Another server took the lock (or a shutdown): stop playing on stale data.
		if player.Parent == Players then
			player:Kick(KICK_SESSION_ENDED)
		end
	end)

	if player.Parent ~= Players then
		-- Left during load
		profile:EndSession()
		return
	end

	profiles[player] = profile :: any
	if usingMock and profile.SessionLoadCount <= 1 and DataConfig.StudioStartingGold > 0 then
		profile.Data.Gold = DataConfig.StudioStartingGold -- Studio testing only (mock store)
	end
	-- Studio testing only (mock store): Workspace attribute "StudioStartingLevel"
	-- starts a new mock profile at that wizard level (level-gated features).
	local studioLevel = workspace:GetAttribute("StudioStartingLevel")
	if usingMock and profile.SessionLoadCount <= 1 and typeof(studioLevel) == "number" and studioLevel >= 1 then
		profile.Data.Level = math.clamp(math.floor(studioLevel), 1, 100)
	end
	replicate(player, profile.Data)
	player:SetAttribute("DataLoaded", true)

	for _, callback in loadedCallbacks do
		task.spawn(callback, player, profile.Data)
	end
end

local loadStarted: { [Player]: boolean } = {}

local function loadOnce(player: Player)
	if loadStarted[player] then
		return
	end
	loadStarted[player] = true
	loadPlayer(player)
end

function DataService:Init(_registry: { [string]: any })
	local store: Store = ProfileStore.New(DataConfig.StoreName, DataConfig.Template :: any) :: any
	if RunService:IsStudio() and DataConfig.UseMockInStudio then
		sessions = store.Mock :: any -- same API, writes go to memory only
		usingMock = true
	else
		sessions = store
	end
end

function DataService:Start()
	-- Profiles load only once the whole server booted (0.25 WP2): a failed boot
	-- never touches a save. Each player is loaded exactly once.
	Lifecycle.whenReady(function()
		Players.PlayerAdded:Connect(loadOnce)
		for _, player in Players:GetPlayers() do
			task.spawn(loadOnce, player) -- players who joined while the server booted
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		loadStarted[player] = nil
		local profile = profiles[player]
		if not profile then
			return
		end
		-- Last chance to change data (e.g. leaving while Red = death). Runs
		-- synchronously so the changes are in the final save.
		for _, callback in releasingCallbacks do
			local ok, err = pcall(function()
				callback(player, profile.Data)
			end)
			if not ok then
				warn(`[DataService] OnReleasing callback failed: {err}`)
			end
		end
		profiles[player] = nil
		profile:EndSession() -- final save + release the session lock
	end)
end

-- Runs callback synchronously when a player leaves, right before their final
-- save. The callback must not yield.
function DataService:OnReleasing(callback: (Player, SaveData) -> ())
	table.insert(releasingCallbacks, callback)
end

-- Asks ProfileStore to save now (e.g. right after something important like
-- turning Red). Normal changes are saved by autosave and on leave.
function DataService:SaveNow(player: Player)
	local profile = profiles[player]
	if profile then
		profile:Save()
	end
end

-- Requests a save and waits until ProfileStore reports a write (OnAfterSave)
-- whose saved data passes `accept(savedData)`, or `timeout` seconds pass.
-- true only for a confirmed save of this server's still-active session; an
-- unrelated earlier save finishing meanwhile doesn't count (0.25 corrective H01).
function DataService:SaveAndWait(player: Player, timeout: number, accept: ((any) -> boolean)?): boolean
	local profile: any = profiles[player]
	if not profile or not profile:IsActive() then
		return false
	end
	local saved = false
	local connection = profile.OnAfterSave:Connect(function(savedData: any)
		if accept == nil or (type(savedData) == "table" and accept(savedData)) then
			saved = true
		end
	end)
	profile:Save()
	local started = os.clock()
	while not saved and os.clock() - started < timeout and profiles[player] == profile do
		task.wait(0.1)
	end
	connection:Disconnect()
	return saved and profiles[player] == profile and profile:IsActive()
end

-- Runs callback once per player when their data is ready, including players
-- already loaded when this is called. Safe to call from another service's Start.
function DataService:OnLoaded(callback: (Player, SaveData) -> ())
	table.insert(loadedCallbacks, callback)
	for player, profile in profiles do
		task.spawn(callback, player, profile.Data)
	end
end

function DataService:IsLoaded(player: Player): boolean
	return profiles[player] ~= nil
end

-- True in Studio when saves go to the in-memory mock (never real data).
function DataService:IsUsingMock(): boolean
	return usingMock
end

-- Read access for other services. Only write the fields your service owns.
function DataService:GetData(player: Player): SaveData?
	local profile = profiles[player]
	return profile and profile.Data
end

-- Re-sends the Gold attribute after an owner reset gold directly (Ascension).
function DataService:Refresh(player: Player)
	local data = profiles[player] and profiles[player].Data
	if data then
		replicate(player, data)
	end
end

function DataService:GetGold(player: Player): number
	local profile = profiles[player]
	return if profile then profile.Data.Gold else 0
end

-- Server-side only: call from loot/extraction/vendor logic, never with a client-sent number.
-- Returns (ok, credited): credited is what was actually added after the
-- MaxGold cap (0 when already at the cap). 0.2 callers use only `ok`.
function DataService:AddGold(player: Player, amount: number): (boolean, number)
	local profile = profiles[player]
	if not profile or not isValidAmount(amount) then
		return false, 0
	end
	local data = profile.Data
	local balance, credited = SaveGuard.credit(data.Gold, amount, DataConfig.MaxGold)
	data.Gold = balance
	if credited < amount then
		warn(`[DataService] gold cap: {player.UserId} credited {credited} of {amount}`)
	end
	replicate(player, data)
	return true, credited
end

-- Spends gold if the player can afford it. Returns false (and changes nothing) otherwise.
function DataService:TrySpendGold(player: Player, amount: number): boolean
	local profile = profiles[player]
	if not profile or not isValidAmount(amount) then
		return false
	end
	local data = profile.Data
	if data.Gold < amount then
		return false
	end
	data.Gold -= amount
	replicate(player, data)
	return true
end

return DataService
