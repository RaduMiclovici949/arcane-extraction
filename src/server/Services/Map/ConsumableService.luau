--!strict
-- Owns using consumable spells from the bag (DESIGN §6): heal scrolls and
-- Mend Plate scrolls.
--
-- RequestUseConsumable(uid): the uid must be a Consumable in this player's
-- own bag. Using takes the item's castTime; a heavy hit (0.46 M5.8), dying or the run
-- ending interrupts it and the scroll is NOT used up. The scroll is removed
-- from the bag only at the moment its effect is applied.
--
-- Replicates Player attributes "UsingEndsAt", "UsingDuration", "UsingName"
-- while casting, for the client progress bar.
--
-- 0.47 E closure: the field kit effects (NaturalWard, NaturalCleanse,
-- RouteMark; Config/FieldKit047) are decided by FieldKitService.
-- 0.47 F: the crafted restore kit (Heal / Mana / Plate items with a bible
-- category cooldown, Config/Items/Crafted047F) by CraftedKitService. Route marks
-- place right away at the aim point, like spell scrolls.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local Projectile = require(Shared.Util.Projectile)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)
local CombatRules = require(script.Parent.Parent.Parent.Util.CombatRules)

type Casting = { uid: string, endsAt: number }

local ConsumableService = {}

local InventoryService
local GearService: any
local SpellService: any
local PlayerStateService: any
local CombatService
local StatusService
local RaidService
local FieldKitService: any
local CraftedKitService: any
local casting: { [Player]: Casting } = {}

local RequestUseConsumable = Net.get("RequestUseConsumable")
local Notify = Net.get("Notify")
local canRequestUse = RateLimit.new(0.25)

local function clear(player: Player)
	casting[player] = nil
	player:SetAttribute("UsingEndsAt", nil)
	player:SetAttribute("UsingDuration", nil)
	player:SetAttribute("UsingName", nil)
end

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 then humanoid else nil
end

-- Would using this right now do anything? Returns a reason if not.
local function blockedReason(player: Player, def: Items.ConsumableDef): string?
	local humanoid = getHumanoid(player)
	if not humanoid then
		return "You're dead."
	end
	-- 0.47 F: crafted restore kit (a Heal / Mana / Plate item with a cooldown)
	if CraftedKitService:Handles(def) then
		return CraftedKitService:Blocked(player, def)
	end
	if def.effect == "Heal" then
		if humanoid.Health >= humanoid.MaxHealth then
			return "Your health is already full."
		end
	elseif def.effect == "Mana" or def.effect == "Haste" or def.effect == "Spell" then
		return nil
	elseif FieldKitService:Handles(def.effect) then
		return FieldKitService:Blocked(player, def)
	else
		local hp, max = CombatService:GetPlates(player)
		if max <= 0 then
			return "You have no armor to mend."
		elseif hp >= max then
			return "Your armor plates are already full."
		end
	end
	return nil
end

local function apply(player: Player, uid: string)
	local item = InventoryService:FindInBag(player, uid)
	local template = item and Items[item.id]
	local def = template and template.consumable
	if not def then
		return
	end
	local reason = blockedReason(player, def)
	if reason then
		Notify:FireClient(player, reason, "info")
		return
	end
	-- Remove first, then apply: the scroll can only ever be used once
	if not InventoryService:TakeFromBag(player, uid) then
		return
	end
	if CraftedKitService:Handles(def) then
		if not CraftedKitService:Apply(player, def, (template :: Items.ItemTemplate).displayName) then
			return
		end
	elseif def.effect == "Heal" then
		local humanoid = getHumanoid(player)
		if humanoid then
			local amount = def.amount * GearService:Get(player, "healPower") -- Healer's Branch
			if def.overTime then
				-- 0.46 M5.13: heal over time; you keep moving and fighting
				local perSecond, seconds = CombatRules.healPerSecond(amount)
				StatusService:Apply(humanoid, "Mending", { duration = seconds, magnitude = perSecond })
			else
				CombatService:Heal(humanoid, amount)
			end
		end
	elseif def.effect == "Mana" then
		PlayerStateService:GiveMana(player, def.amount)
	elseif def.effect == "Haste" then
		local humanoid = getHumanoid(player)
		if humanoid then
			StatusService:Apply(humanoid, "Haste", { duration = def.duration or 8, magnitude = def.amount })
		end
	elseif FieldKitService:Handles(def.effect) then
		if not FieldKitService:Apply(player, def) then
			return
		end
	else
		CombatService:RestorePlates(player, def.amount)
	end
	Notify:FireClient(
		player,
		Text.format("Consumable.Used", { value = (template :: Items.ItemTemplate).displayName }),
		"good"
	)
end

local function onRequestUse(player: Player, uid: unknown, aimPoint: unknown)
	-- types -> range -> rate limit -> state -> rules
	if typeof(uid) ~= "string" or #(uid :: string) > 64 then
		return
	end
	if aimPoint ~= nil and (typeof(aimPoint) ~= "Vector3" or not Projectile.isFiniteVector(aimPoint :: Vector3)) then
		return -- NaN / inf / huge aim (0.25 WP5: checked before the rate limit)
	end
	if not canRequestUse(player) then
		return
	end
	if casting[player] or not RaidService:IsInRun(player) then
		return
	end
	local item = InventoryService:FindInBag(player, uid :: string)
	local template = item and Items[item.id]
	local def = template and template.consumable
	if not template or not def then
		return
	end
	-- 0.47 E closure: a route mark goes down right away at your aim; FieldKitService
	-- checks range -> cooldown -> state -> rules
	if def.effect == "RouteMark" then
		FieldKitService:PlaceMark(player, uid :: string, aimPoint :: Vector3?)
		return
	end
	local reason = blockedReason(player, def)
	if reason then
		Notify:FireClient(player, reason, "info")
		return
	end
	-- Spell scrolls cast right away at your aim; the scroll is used only if it worked
	if def.effect == "Spell" then
		local aim = (aimPoint :: Vector3?)
			or (player.Character and player.Character:GetPivot().Position)
			or Vector3.zero
		local ok, why = SpellService:CastScroll(player, def.spellId or "", aim)
		if ok then
			InventoryService:TakeFromBag(player, uid :: string)
		else
			Notify:FireClient(player, Text.format("Consumable.CantCastThatNow", { value = why or "?" }), "info")
		end
		return
	end
	local endsAt = workspace:GetServerTimeNow() + def.castTime
	casting[player] = { uid = uid :: string, endsAt = endsAt }
	player:SetAttribute("UsingEndsAt", endsAt)
	player:SetAttribute("UsingDuration", def.castTime)
	player:SetAttribute("UsingName", template.displayName)
end

function ConsumableService:IsCasting(player: Player): boolean
	return casting[player] ~= nil
end

function ConsumableService:Init(registry)
	InventoryService = registry.InventoryService
	GearService = registry.GearService
	SpellService = registry.SpellService
	PlayerStateService = registry.PlayerStateService
	CombatService = registry.CombatService
	StatusService = registry.StatusService
	RaidService = registry.RaidService
	FieldKitService = registry.FieldKitService
	CraftedKitService = registry.CraftedKitService
end

function ConsumableService:Start()
	RequestUseConsumable.OnServerEvent:Connect(onRequestUse)

	CombatService:OnDamaged(function(humanoid, fact)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		-- 0.46 M5.8: only a heavy hit interrupts using a scroll
		if player and casting[player] and CombatRules.interrupts(fact.effective, humanoid.MaxHealth, fact) then
			clear(player)
			Notify:FireClient(player, Text.get("Consumable.InterruptedYouTookDamage"), "bad")
		end
	end)
	local function interrupted(humanoid: Humanoid)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		if player and casting[player] then
			clear(player)
			Notify:FireClient(player, Text.get("Consumable.InterruptedByASpell"), "bad")
		end
	end
	StatusService:OnInterrupted(interrupted)
	StatusService:OnControlled(interrupted)
	RaidService:OnRunEnded(function(player)
		clear(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		casting[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(0.1)
			local now = workspace:GetServerTimeNow()
			for player, entry in casting do
				if not getHumanoid(player) then
					clear(player)
				elseif now >= entry.endsAt then
					clear(player)
					apply(player, entry.uid)
				end
			end
		end
	end)
end

return ConsumableService
