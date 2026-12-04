--!strict
-- Owns every status effect on every humanoid (players, guards, decoys):
-- slow, root, burn, frog, silence, mark, frailty, invisibility, regen...
-- Definitions are data in Config/Statuses. UPDATE_0.2 WP1.
--
-- Also owns walk speed / jump while statuses change them: the humanoid's
-- normal values are remembered when the first speed status starts and put
-- back when the last one ends (players and guards have different speeds).
--
-- Other services ASK this one instead of storing their own flags:
--   CanCast, CanLoot, CanUseMovement, IsInvulnerable, IsHiddenFromGuards,
--   DamageTakenMultiplier, HealMultiplier, HasElement, Has.
-- CombatService applies burn ticks and regen heals (health has one owner).
--
-- Replicates the Humanoid attributes "Status" (comma list of active ids)
-- and "MarkedBy" (userId of whoever marked it), for client visuals.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Statuses = require(ReplicatedStorage.Shared.Config.Statuses)
local PlayerConfig = require(ReplicatedStorage.Shared.Config.Player)
local CombatRules = require(script.Parent.Parent.Parent.Util.CombatRules)

export type ApplyOptions = {
	duration: number,
	magnitude: number?,
	source: Player?,
	element: string?, -- element of the spell that applied it (combos)
	healTaken: number?, -- 0.47 G02 mastery: this application's healing multiplier (else the def's)
}

type Active = {
	id: string,
	def: Statuses.StatusDef,
	expires: number,
	magnitude: number,
	source: Player?,
	element: string?,
	healTaken: number?,
}

type Saved = { walkSpeed: number?, jumpHeight: number?, jumpPower: number?, scale: number? }

local StatusService = {}

local CombatService
local GearService: any

local TICK = 0.25
local INVISIBLE_TRANSPARENCY = 0.92 -- "faint shimmer"

local active: { [Humanoid]: { [string]: Active } } = setmetatable({}, { __mode = "k" }) :: any
local saved: { [Humanoid]: Saved } = setmetatable({}, { __mode = "k" }) :: any
local hiddenParts: { [Humanoid]: { [Instance]: number } } = setmetatable({}, { __mode = "k" }) :: any
local changedCallbacks: { (Humanoid) -> () } = {}
local interruptCallbacks: { (Humanoid) -> () } = {}
-- 0.46 M5.10: hard crowd control history per target (diminishing returns)
local ccHistory: { [Humanoid]: CombatRules.CcState } = {}
local controlledCallbacks: { (Humanoid) -> () } = {}

local function fire(callbacks: { (Humanoid) -> () }, humanoid: Humanoid)
	for _, callback in callbacks do
		task.spawn(callback, humanoid)
	end
end

local function anyWith(humanoid: Humanoid, test: (Active) -> boolean): boolean
	local list = active[humanoid]
	if list then
		for _, entry in list do
			if test(entry) then
				return true
			end
		end
	end
	return false
end

---------------------------------------------------------------------------
-- Applying the effects of the current statuses to the humanoid
---------------------------------------------------------------------------

local function speedMultiplier(humanoid: Humanoid): number?
	local list = active[humanoid]
	if not list then
		return nil
	end
	local multiplier: number? = nil
	for _, entry in list do
		local speed = entry.def.speed
		if speed ~= nil then
			local value = if speed == "magnitude" then entry.magnitude else speed :: number
			multiplier = (multiplier or 1) * value
		end
	end
	return multiplier
end

local function scaleOf(humanoid: Humanoid): number?
	local list = active[humanoid]
	local result: number? = nil
	if list then
		for _, entry in list do
			if entry.def.scale then
				result = math.min(result or 1, entry.def.scale)
			end
		end
	end
	return result
end

local function setInvisible(humanoid: Humanoid, invisible: boolean)
	local character = humanoid.Parent
	if not character then
		return
	end
	local hidden = hiddenParts[humanoid]
	if invisible and not hidden then
		local parts: { [Instance]: number } = {}
		for _, descendant in character:GetDescendants() do
			if descendant:IsA("BasePart") or descendant:IsA("Decal") then
				local visual = descendant :: any -- BasePart and Decal both have Transparency
				parts[descendant] = visual.Transparency
				visual.Transparency = math.max(visual.Transparency, INVISIBLE_TRANSPARENCY)
			end
		end
		hiddenParts[humanoid] = parts
	elseif not invisible and hidden then
		hiddenParts[humanoid] = nil
		for instance, transparency in hidden do
			if instance.Parent and (instance:IsA("BasePart") or instance:IsA("Decal")) then
				(instance :: any).Transparency = transparency
			end
		end
	end
end

local function refresh(humanoid: Humanoid)
	local list = active[humanoid]
	local store: Saved = saved[humanoid] or {}
	saved[humanoid] = store

	-- Walk speed. Players: Config/Player.BaseWalkSpeed x gear (Runner's
	-- Anklet, heavy armor) x statuses. NPCs: their own speed x statuses.
	local multiplier = speedMultiplier(humanoid)
	local owner = Players:GetPlayerFromCharacter(humanoid.Parent)
	if owner and GearService then
		humanoid.WalkSpeed = PlayerConfig.BaseWalkSpeed
			* GearService:Get(owner, "walkSpeed")
			* (1 + GearService:Get(owner, "groundSpeed")) -- 0.3 identity (capped; 0 when off)
			* (multiplier or 1)
	elseif multiplier then
		store.walkSpeed = store.walkSpeed or humanoid.WalkSpeed
		humanoid.WalkSpeed = (store.walkSpeed :: number) * multiplier
	elseif store.walkSpeed then
		humanoid.WalkSpeed = store.walkSpeed
		store.walkSpeed = nil
	end

	-- Jump
	local noJump = anyWith(humanoid, function(entry)
		return entry.def.noJump == true
	end)
	if noJump then
		store.jumpHeight = store.jumpHeight or humanoid.JumpHeight
		store.jumpPower = store.jumpPower or humanoid.JumpPower
		humanoid.JumpHeight = 0
		humanoid.JumpPower = 0
	elseif store.jumpHeight then
		humanoid.JumpHeight = store.jumpHeight
		humanoid.JumpPower = store.jumpPower or humanoid.JumpPower
		store.jumpHeight = nil
		store.jumpPower = nil
	end

	-- Size (Frog, Cat Form)
	local character = humanoid.Parent
	if character and character:IsA("Model") then
		local scale = scaleOf(humanoid)
		if scale then
			store.scale = store.scale or character:GetScale()
			if character:GetScale() ~= scale then
				pcall(character.ScaleTo, character, scale)
			end
		elseif store.scale then
			pcall(character.ScaleTo, character, store.scale)
			store.scale = nil
		end
	end

	setInvisible(humanoid, StatusService:Has(humanoid, "Invisible"))

	-- Replication
	local ids: { string } = {}
	local markedBy: number? = nil
	if list then
		for id, entry in list do
			table.insert(ids, id)
			if id == "Mark" and entry.source then
				markedBy = entry.source.UserId
			elseif Statuses[id] and Statuses[id].mark and entry.source then
				humanoid:SetAttribute(`{id}By`, entry.source.UserId) -- 0.47A visible caster-specific mark
			end
		end
	end
	table.sort(ids)
	humanoid:SetAttribute("Status", if #ids > 0 then table.concat(ids, ",") else nil)
	humanoid:SetAttribute("MarkedBy", markedBy)
	for id, def in Statuses do
		if def.mark and not (list and list[id]) then
			humanoid:SetAttribute(`{id}By`, nil)
		end
	end

	fire(changedCallbacks, humanoid)
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

-- Applies (or refreshes) a status. Returns false if it can't apply (dead,
-- unknown id, or a debuff on an invulnerable target).
function StatusService:Apply(humanoid: Humanoid, id: string, options: ApplyOptions): boolean
	local def = Statuses[id]
	if not def or humanoid.Health <= 0 or options.duration <= 0 then
		return false
	end
	if def.negative and self:IsInvulnerable(humanoid) then
		return false
	end
	if def.negative and def.speed ~= nil and humanoid.Parent and humanoid.Parent:GetAttribute("SlowImmune") then
		return false -- Mine Golem (Config/Guards slowImmune)
	end
	if id == "Slow" and options.magnitude then
		-- Frostweave Robe: slows on you are weaker
		local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
		local resist = if victim and GearService then GearService:Get(victim, "slowResist") else 0
		options = table.clone(options)
		options.magnitude = 1 - (1 - (options.magnitude :: number)) * (1 - math.min(resist, 1))
	end
	local now = os.clock()
	if def.hardCC then
		-- M5.10: repeated hard CC is shorter each time, then briefly impossible
		local state = ccHistory[humanoid]
		if not state then
			state = CombatRules.newCc()
			ccHistory[humanoid] = state
			humanoid.Destroying:Once(function()
				ccHistory[humanoid] = nil
			end)
		end
		local duration = CombatRules.diminish(state, now, options.duration)
		if duration <= 0 then
			humanoid:SetAttribute("CcImmune", true)
			task.delay(0.5, function()
				humanoid:SetAttribute("CcImmune", nil)
			end)
			return false
		end
		options = table.clone(options)
		options.duration = duration
	end
	local list = active[humanoid]
	if not list then
		list = {}
		active[humanoid] = list
		humanoid.Died:Once(function()
			self:Clear(humanoid)
		end)
	end
	local magnitude = options.magnitude or 1
	local existing = list[id]
	if existing and def.stacking == "Strongest" and existing.expires > now and existing.magnitude < magnitude then
		-- A stronger one (lower magnitude, e.g. a deeper slow) is running: just extend it
		existing.expires = math.max(existing.expires, now + options.duration)
		return true
	end
	list[id] = {
		id = id,
		def = def,
		expires = now + options.duration,
		magnitude = magnitude,
		source = options.source,
		element = options.element or def.element,
		healTaken = options.healTaken,
	}
	refresh(humanoid)
	if def.interrupts then
		fire(controlledCallbacks, humanoid) -- M5.8: interrupt-type effects break casts
	end
	return true
end

function StatusService:Remove(humanoid: Humanoid, id: string)
	local list = active[humanoid]
	if list and list[id] then
		list[id] = nil
		refresh(humanoid)
	end
end

-- Removes every status matching `filter` (all of them when nil).
function StatusService:Clear(humanoid: Humanoid, filter: ((id: string, def: Statuses.StatusDef) -> boolean)?)
	local list = active[humanoid]
	if not list then
		return
	end
	local changed = false
	for id, entry in list do
		if not filter or filter(id, entry.def) then
			list[id] = nil
			changed = true
		end
	end
	if changed then
		refresh(humanoid)
	end
end

-- Ends statuses that break on this action ("Cast" or "Hit").
function StatusService:BreakOn(humanoid: Humanoid, action: "Cast" | "Hit")
	self:Clear(humanoid, function(_, def)
		return (action == "Cast" and def.breakOnCast == true) or (action == "Hit" and def.breakOnHit == true)
	end)
end

function StatusService:Has(humanoid: Humanoid, id: string): boolean
	local list = active[humanoid]
	local entry = list and list[id]
	return entry ~= nil and entry.expires > os.clock()
end

-- 0.47 E closure: the magnitude of an active status (nil = not active).
function StatusService:MagnitudeOf(humanoid: Humanoid, id: string): number?
	local list = active[humanoid]
	local entry = list and list[id]
	return if entry and entry.expires > os.clock() then entry.magnitude else nil
end

function StatusService:GetSource(humanoid: Humanoid, id: string): Player?
	local list = active[humanoid]
	local entry = list and list[id]
	return entry and entry.source
end

-- 0.47A: element tag of an active status (Shatter Orb cashes in Frost slows only).
function StatusService:ElementOf(humanoid: Humanoid, id: string): string?
	local list = active[humanoid]
	local entry = list and list[id]
	return if entry and entry.expires > os.clock() then entry.element else nil
end

function StatusService:CanCast(humanoid: Humanoid): boolean
	return not anyWith(humanoid, function(entry)
		return entry.def.noCast == true
	end)
end

function StatusService:CanLoot(humanoid: Humanoid): boolean
	return not anyWith(humanoid, function(entry)
		return entry.def.noLoot == true
	end)
end

-- Dashes and teleports are blocked while rooted.
function StatusService:CanUseMovement(humanoid: Humanoid): boolean
	return not anyWith(humanoid, function(entry)
		return entry.def.noMoveSpells == true
	end)
end

function StatusService:IsInvulnerable(humanoid: Humanoid): boolean
	return anyWith(humanoid, function(entry)
		return entry.def.invulnerable == true
	end)
end

function StatusService:IsHiddenFromGuards(humanoid: Humanoid): boolean
	return anyWith(humanoid, function(entry)
		return entry.def.hiddenFromGuards == true
	end)
end

-- Re-applies walk speed etc. (e.g. after gear changed).
function StatusService:Refresh(humanoid: Humanoid)
	refresh(humanoid)
end

-- Has a status tagged with this element (e.g. "Frost" = frozen for combos).
function StatusService:HasElement(humanoid: Humanoid, element: string): boolean
	return anyWith(humanoid, function(entry)
		return entry.element == element
	end)
end

function StatusService:DamageTakenMultiplier(humanoid: Humanoid): number
	local multiplier = 1
	local list = active[humanoid]
	if list then
		for _, entry in list do
			if entry.def.damageTaken == "magnitude" then
				multiplier *= 1 + entry.magnitude
			end
		end
	end
	return multiplier
end

function StatusService:HealMultiplier(humanoid: Humanoid): number
	local multiplier = 1
	local list = active[humanoid]
	if list then
		for _, entry in list do
			local healTaken = entry.healTaken or entry.def.healTaken
			if healTaken then
				multiplier *= healTaken
			end
		end
	end
	return multiplier
end

-- Breaks whatever this humanoid is channeling (extraction, scrolls, beams,
-- Recall). Listeners decide what that means for them.
-- 0.46 M5.8: fires when an interrupt-type status (root, frog, silence)
-- lands; spell casts, wind-ups and consumables listen (extraction does not).
function StatusService:OnControlled(callback: (Humanoid) -> ())
	table.insert(controlledCallbacks, callback)
end

function StatusService:Interrupt(humanoid: Humanoid)
	fire(interruptCallbacks, humanoid)
end

function StatusService:OnInterrupted(callback: (Humanoid) -> ())
	table.insert(interruptCallbacks, callback)
end

-- Fires whenever a humanoid's statuses change (StateService redraws its glow).
function StatusService:OnChanged(callback: (Humanoid) -> ())
	table.insert(changedCallbacks, callback)
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local function tick()
	local now = os.clock()
	for humanoid, list in active do
		if not humanoid.Parent then
			active[humanoid] = nil
			continue
		end
		local expired = false
		for id, entry in list do
			if entry.expires <= now then
				list[id] = nil
				expired = true
			elseif humanoid.Health > 0 then
				if entry.def.dps == "magnitude" then
					CombatService:ApplyDamage(humanoid, {
						amount = entry.magnitude * TICK,
						source = entry.source,
						element = entry.element,
						isTick = true,
						cause = string.lower(id),
					})
				end
				if entry.def.hps == "magnitude" then
					CombatService:Heal(humanoid, entry.magnitude * TICK, entry.source)
				end
			end
		end
		if expired then
			refresh(humanoid)
		end
	end
end

function StatusService:Init(registry)
	CombatService = registry.CombatService
	GearService = registry.GearService
end

function StatusService:Start()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= TICK then
			elapsed -= TICK
			tick()
		end
	end)
	-- A new character is a new humanoid: no statuses carry over, but its
	-- walk speed must include the player's gear.
	local function onCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 5)
		if humanoid and humanoid:IsA("Humanoid") then
			refresh(humanoid)
		end
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			task.spawn(onCharacter, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	GearService:OnChanged(function(player)
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			refresh(humanoid)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			active[humanoid] = nil
		end
	end)
end

return StatusService
