--!strict
-- 0.48 WP04 combat feedback (flag Feedback048; docs/audits/0.48/FEEDBACK.md).
-- Display only, drawn from facts (Shared/Util/FeedbackRules, Util/FeedbackFx):
--   * input acknowledgement: a hollow school ring at your hand the moment
--     SpellController sends a cast (its local cooldown starts). It is NOT a
--     confirmation: the server's SpellCast / SpellFx turns it into a release
--     gesture, a CastRejected turns it into a fizzle with the reason;
--   * wind-up (tier II-IV) and the school release gesture of every caster;
--   * SpellEnded: a confirmed hit draws the school impact; a miss leaves the
--     school's mark where it really landed (or fizzles in the air), a struck
--     body that could not be affected shows "No effect" (no false hit);
--   * near misses close to you, ward absorption (ShieldHP going down),
--     dodges and approved combos (FeedbackFact), practice explanations.
-- Nothing here changes timing, damage or targets.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local Loadout = require(Shared.Util.Loadout)
local MapTags = require(Shared.Util.MapTags)
local Projectile = require(Shared.Util.Projectile)
local FeedbackRules = require(Shared.Util.FeedbackRules)
local FeedbackFx = require(script.Parent.Parent.Parent.Util.FeedbackFx)

local LocalPlayer = Players.LocalPlayer

local CombatFeedbackController = {}

local SettingsController: any
local SpellController: any

local NEAR_MISS_STUDS = 6 -- [DEFAULT] (0.48 autonomous design)
local PRACTICE_STUDS = 80 -- [DEFAULT] a training dummy this close = practice explanations
local PENDING_SECONDS = 1 -- an unanswered acknowledgement fades (never confirms)
local GREY = Color3.fromRGB(170, 170, 170)
local WHITE = Color3.fromRGB(255, 255, 255)

local casts: { [string]: string } = {} -- "userId:seq" -> spellId
local pending: { [string]: { part: BasePart, at: number } } = {}
local lastSaid: { [string]: number } = {}

local function myRoot(): BasePart?
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- One word at a point, at most once per `key` every `gap` seconds.
local function say(key: string, at: Vector3, text: string, color: Color3, gap: number)
	local now = os.clock()
	if now - (lastSaid[key] or -math.huge) < gap then
		return
	end
	lastSaid[key] = now
	FeedbackFx.text(at, text, color, 1.2, 16)
end

local function practicing(): boolean
	local root = myRoot()
	if not root then
		return false
	end
	for _, dummy in CollectionService:GetTagged(MapTags.PracticeDummy) do
		local at = if dummy:IsA("BasePart")
			then dummy.Position
			elseif dummy:IsA("Model") then dummy:GetPivot().Position
			else nil
		if at and (at - root.Position).Magnitude <= PRACTICE_STUDS then
			return true
		end
	end
	return false
end

---------------------------------------------------------------------------
-- Input acknowledgement and release
---------------------------------------------------------------------------

local cooldownsBefore: { [string]: number } = {}

local function acknowledge(spellId: string)
	local look = FeedbackRules.spell(spellId)
	local root = myRoot()
	if not look or not root then
		return
	end
	local origin = Projectile.castOrigin(root)
	-- hollow ring = "sent", not "landed"
	local ring = FeedbackFx.ring(
		origin - Vector3.new(0, 0.2, 0),
		0.9 * look.tierLook.scale,
		look.look.accent,
		PENDING_SECONDS,
		0.55
	)
	pending[spellId] = { part = ring, at = os.clock() }
	if look.tierLook.windup > 0 then
		-- PX03-002: visible energy gathering before a stronger release
		FeedbackFx.motif(
			look.look.motif,
			origin,
			look.look.color,
			0.6 * look.tierLook.scale,
			look.tierLook.count,
			look.tierLook.windup + 0.2
		)
	end
	FeedbackFx.cue("Spell.Windup")
end

local function pollAcknowledgements()
	local ids = Loadout.decode(LocalPlayer:GetAttribute("Loadout") :: string?)
	local now: { [string]: number } = {}
	for _, spellId in ids do
		if spellId ~= "" then
			now[spellId] = SpellController:GetCooldownRemaining(spellId)
		end
	end
	for _, spellId in FeedbackRules.ackEdges(cooldownsBefore, now) do
		acknowledge(spellId)
	end
	cooldownsBefore = now
end

local function settle(spellId: string)
	local entry = pending[spellId]
	if entry then
		entry.part:Destroy()
		pending[spellId] = nil
	end
end

-- PX03-001 / PX03-007: the school gesture at the release point (all casters).
local function release(caster: Player?, spellId: string, origin: Vector3)
	local look = FeedbackRules.spell(spellId)
	if not look then
		return
	end
	if caster == LocalPlayer then
		settle(spellId)
	end
	local t = look.tierLook
	FeedbackFx.motif(look.look.motif, origin, look.look.color, t.scale, t.count, 0.45)
	if t.ring then
		FeedbackFx.motif("Rune", origin, look.look.accent, 0.8 * t.scale, 1, 0.5)
	end
	if t.double then
		FeedbackFx.motif("Seal", origin, look.look.color, 1.2 * t.scale, 1, 0.8)
	end
	FeedbackFx.cue(look.look.sound)
end

local function onRejected(_seq: any, reason: any)
	local root = myRoot()
	for spellId in pending do
		settle(spellId)
	end
	if not root then
		return
	end
	local origin = Projectile.castOrigin(root)
	FeedbackFx.motif("Fizzle", origin, GREY, 1, 3, 0.5)
	local key = if type(reason) == "string" then `Ui.Feedback.Reject.{reason}` else "Ui.Feedback.Reject.Other"
	local text = Text.get(key)
	if text == key then
		text = Text.get("Ui.Feedback.Reject.Other")
	end
	say("reject", origin, text, GREY, 1)
end

---------------------------------------------------------------------------
-- Results
---------------------------------------------------------------------------

local function ended(caster: any, seq: any, endPoint: any, hit: any, _pellet: any, result: any)
	if typeof(endPoint) ~= "Vector3" or typeof(caster) ~= "Instance" or not caster:IsA("Player") then
		return
	end
	local spellId = casts[`{caster.UserId}:{seq}`]
	local look = spellId and FeedbackRules.spell(spellId)
	local outcome = FeedbackRules.outcome(hit, result)
	local mine = caster == LocalPlayer
	if outcome == "hit" and look then
		-- PX03-004 / PX03-005: a confirmed hit (the server says the target was affected)
		FeedbackFx.motif(look.look.impact, endPoint, look.look.color, look.tierLook.scale, look.tierLook.count, 0.5)
		FeedbackFx.cue("Spell.Hit")
	elseif outcome == "blocked" then
		FeedbackFx.motif("Fizzle", endPoint, GREY, 1, 3, 0.5)
		if mine then
			say("blocked", endPoint, Text.get("Ui.Feedback.Blocked"), GREY, 0.8)
		end
	elseif outcome == "surface" and look then
		-- PX03-006: the school's mark where it really landed; nothing reads as a hit or loot
		local ignore: { Instance } = if caster.Character then { caster.Character } else {}
		local ground = FeedbackFx.groundBelow(endPoint, 2, ignore)
		if ground then
			FeedbackFx.motif(look.look.miss, ground, look.look.color, 1, 1, 2.5)
		end
		FeedbackFx.motif("Fizzle", endPoint, look.look.color, 1, 2, 0.4)
		FeedbackFx.cue("Spell.Miss")
		if mine and practicing() then
			say("practiceMiss", endPoint, Text.get("Ui.Feedback.Practice.Miss"), WHITE, 2)
		end
	elseif outcome == "fizzle" then
		FeedbackFx.motif("Fizzle", endPoint, if look then look.look.color else GREY, 1, 3, 0.5)
	elseif outcome == "barrier" then
		FeedbackFx.motif("Glyph", endPoint, WHITE, 1, 1, 0.6)
		if mine then
			say("barrier", endPoint, Text.get("Ui.Feedback.Barrier"), WHITE, 1)
		end
	elseif outcome == "reflect" then
		say(`reflect:{caster.UserId}`, endPoint, Text.get("Ui.Feedback.Reflected"), WHITE, 0.5)
	end
	-- PX03-014: someone else's spell ending close to you, without hitting you
	local root = myRoot()
	if not mine and FeedbackRules.nearMiss(outcome, endPoint, root and root.Position, NEAR_MISS_STUDS) then
		FeedbackFx.motif("Streak", endPoint, WHITE, 1, 3, 0.3)
		say("nearMiss", endPoint, Text.get("Ui.Feedback.NearMiss"), WHITE, 1.5)
	end
end

-- Non-projectile spells: their SpellFx facts are the release / impact.
local function onSpellFx(spellId: any, fx: any, data: any)
	local look = FeedbackRules.spell(spellId)
	if not look or type(data) ~= "table" then
		return
	end
	if fx == "Burst" and typeof(data.position) == "Vector3" then
		FeedbackFx.motif(
			look.look.impact,
			data.position,
			look.look.color,
			look.tierLook.scale,
			look.tierLook.count,
			0.5
		)
	elseif (fx == "Dash" or fx == "Teleport") and typeof(data.from) == "Vector3" then
		FeedbackFx.motif(look.look.motif, data.from, look.look.color, 1, look.tierLook.count, 0.4)
	end
end

local function watchShield(player: Player)
	local before = player:GetAttribute("ShieldHP")
	player:GetAttributeChangedSignal("ShieldHP"):Connect(function()
		local after = player:GetAttribute("ShieldHP")
		local amount = FeedbackRules.absorbed(before, after)
		before = after
		local root = rootOf(player)
		if amount <= 0 or not root then
			return
		end
		-- PX03-008: the ward visibly takes the hit
		FeedbackFx.motif("Absorb", root.Position, Color3.fromRGB(150, 200, 255), 1, 1, 0.35, true)
		FeedbackFx.cue("Spell.Absorb")
		if player == LocalPlayer then
			say(
				"absorb",
				root.Position,
				Text.format("Ui.Feedback.Absorbed", { amount = math.ceil(amount) }),
				Color3.fromRGB(150, 200, 255),
				0.4
			)
		end
	end)
end

local function onFact(fact: any)
	if type(fact) ~= "table" or typeof(fact.at) ~= "Vector3" then
		return
	end
	if fact.kind == "evade" then
		-- PX03-009: the dodge worked (no bonus is added)
		FeedbackFx.motif("Afterimage", fact.at, Color3.fromRGB(200, 220, 255), 1, 1, 0.4, true)
		FeedbackFx.cue("Spell.Dodge")
		say("evade", fact.at, Text.get("Ui.Feedback.Dodged"), Color3.fromRGB(200, 220, 255), 0.4)
	elseif fact.kind == "combo" and type(fact.element) == "string" then
		-- PX03-010: an approved combo (Config/Spells `combo`) really applied
		local look = FeedbackRules.spell(fact.spellId)
		local color = if look then look.look.accent else WHITE
		FeedbackFx.motif("Combo", fact.at, color, 1, 1, 0.6, true)
		FeedbackFx.cue("Spell.Combo")
		say("combo", fact.at, Text.format("Ui.Feedback.Combo", { element = fact.element }), color, 0.4)
	end
end

function CombatFeedbackController:Init(registry)
	SettingsController = registry.SettingsController
	SpellController = registry.SpellController
end

function CombatFeedbackController:Start()
	if not FeedbackFx.enabled() then
		return -- flag off: the 0.47 presentation, unchanged
	end
	FeedbackFx.setPrefs(SettingsController:All())
	SettingsController:Watch(function(prefs)
		FeedbackFx.setPrefs(prefs)
	end)

	Net.get("SpellCast").OnClientEvent:Connect(function(caster: any, spellId: any, origin: any, _dir: any, seq: any)
		if typeof(caster) ~= "Instance" or not caster:IsA("Player") or type(spellId) ~= "string" then
			return
		end
		local key = `{caster.UserId}:{seq}`
		casts[key] = spellId
		task.delay(15, function()
			if casts[key] == spellId then
				casts[key] = nil
			end
		end)
		if typeof(origin) == "Vector3" then
			release(caster, spellId, origin)
		end
	end)
	Net.get("SpellEnded").OnClientEvent:Connect(ended)
	Net.get("CastRejected").OnClientEvent:Connect(onRejected)
	Net.get("SpellFx").OnClientEvent:Connect(function(spellId: any, fx: any, data: any)
		onSpellFx(spellId, fx, data)
		-- a non-projectile cast of mine was accepted: the acknowledgement settles
		if type(spellId) == "string" and pending[spellId] then
			settle(spellId)
		end
	end)
	Net.get("FeedbackFact").OnClientEvent:Connect(onFact)

	for _, player in Players:GetPlayers() do
		watchShield(player)
	end
	Players.PlayerAdded:Connect(watchShield)

	RunService.Heartbeat:Connect(function()
		pollAcknowledgements()
		local now = os.clock()
		for spellId, entry in pending do
			if now - entry.at > PENDING_SECONDS then
				settle(spellId)
			end
		end
	end)
end

return CombatFeedbackController
