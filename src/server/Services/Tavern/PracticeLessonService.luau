--!strict
-- 0.48 WP01 practice lessons at the Tavern training corner (flag Prologue048,
-- inert while off). Owns nothing saved: every fact goes to its owner.
--   Ward lesson (ED-0.48-07, FE11): a marked lane next to the training dummy.
--     Starting it grants the bound introductory Arcane Ward through the free
--     claim rules (InventoryService:GrantLessonClaim "WardLesson"), unless the
--     wizard already owns one. While they stand in the lane a harmless
--     practice pulse arrives every few seconds: CombatService:AbsorbPractice
--     lets only a real active shield take it (health / plates never change).
--     Caught = the tutorial's optional Ward step (TutorialService:Signal
--     "WardCaught"); unshielded = a readout of what it would have dealt.
--   Wand trial (ED-0.48-06): a same-target comparison at the dummy with two
--     LOANERS (Oak Wand, Oak Wand +1) that are never items: GearService lends
--     the wand multiplier against the trial dummy only. The server records the
--     real damage of one hit per loaner with the same spell and sends the
--     readout. Leaving the corner, the time limit or the session ends the loan.
--   The "Replay a lesson" board (ED-0.48-08): opens the lesson list; replays
--     pay nothing (no claim, no receipt, no item, no XP).
-- Config/Prologue048 (Ward, WandTrial), text Config/Strings048/Prologue.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Prologue = require(Shared.Config.Prologue048)
local Items = require(Shared.Config.Items)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Build = require(Util.Build)
local Prompts = require(Util.Prompts)
local MovementGuard = require(Util.MovementGuard)

local PracticeLessonService = {}

local TutorialService: any
local InventoryService: any
local CombatService: any
local GearService: any
local PrologueService: any

local Event = Net.get("PrologueEvent")
local Notify = Net.get("Notify")

type WardSession = { replay: boolean, endsAt: number, nextPulseAt: number, caught: boolean, hits: number }
type TrialSession = {
	phase: string, -- "Oak" | "OakPlus"
	spellId: string?,
	a: number?,
	endsAt: number,
	ma: number,
	mb: number,
}

local wards: { [Player]: WardSession } = {}
local trials: { [Player]: TrialSession } = {}

local stand: BasePart? = nil
local lane: BasePart? = nil
local emitter: BasePart? = nil
local dummy: Model? = nil

local function enabled(): boolean
	return FeatureFlags.isEnabled("Prologue048") and FeatureFlags.isEnabled("Onboarding")
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function near(player: Player, part: BasePart?, range: number): boolean
	return part ~= nil and MovementGuard.withinRange(player, part.Position, range)
end

local function inLane(player: Player): boolean
	local root = rootOf(player)
	if not root or not lane then
		return false
	end
	local localPos = lane.CFrame:PointToObjectSpace(root.Position)
	local half = lane.Size / 2
	return math.abs(localPos.X) <= half.X + 1 and math.abs(localPos.Z) <= half.Z + 1 and math.abs(localPos.Y) < 10
end

local function ownsWard(player: Player): boolean
	local spellId = Prologue.Ward.spell
	if table.find(InventoryService:GetEquippedSpellIds(player), spellId) then
		return true
	end
	return InventoryService:CountInStash(player, `Spell_{spellId}`) > 0
end

---------------------------------------------------------------------------
-- Ward lesson

local function stopWard(player: Player, why: string?)
	if wards[player] then
		wards[player] = nil
		Event:FireClient(player, { kind = "Ward", active = false })
		if why then
			Notify:FireClient(player, Text.get("Prologue.Ward.Ended"), "info")
		end
	end
end

local function startWard(player: Player, replay: boolean)
	if not replay then
		if ownsWard(player) then
			Notify:FireClient(player, Text.get("Prologue.Ward.Owned"), "info")
		else
			local given, reason = InventoryService:GrantLessonClaim(player, Prologue.Ward.claim)
			if given and #given > 0 then
				Notify:FireClient(
					player,
					Text.format("Prologue.Ward.Granted", { names = table.concat(given, ", ") }),
					"good"
				)
			elseif reason then
				Notify:FireClient(player, Text.get(reason), "info")
			end
		end
	end
	local now = os.clock()
	wards[player] = {
		replay = replay,
		endsAt = now + Prologue.Ward.lessonSeconds,
		nextPulseAt = now + Prologue.Ward.pulseEvery,
		caught = false,
		hits = 0,
	}
	Event:FireClient(player, { kind = "Ward", active = true, replay = replay })
	Notify:FireClient(player, Text.get("Prologue.Ward.Started"), "info")
end

local function landPulse(player: Player)
	local session = wards[player]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not session or not humanoid then
		return
	end
	local amount = Prologue.Ward.pulseDamage
	local absorbed = CombatService:AbsorbPractice(humanoid, { amount = amount, cause = "practice pulse" })
	if absorbed > 0 then
		Event:FireClient(player, { kind = "Pulse", caught = true, absorbed = absorbed })
		if not session.caught then
			session.caught = true
			Notify:FireClient(player, Text.get("Prologue.Ward.Caught"), "good")
		end
		if not session.replay then
			TutorialService:Signal(player, "WardCaught")
		end
	else
		session.hits += 1
		Event:FireClient(player, { kind = "Pulse", caught = false, amount = amount })
		if session.hits <= 2 then
			Notify:FireClient(player, Text.format("Prologue.Ward.Hit", { amount = amount }), "info")
		end
	end
end

local function firePulse(player: Player)
	local root = rootOf(player)
	if not root or not emitter then
		return
	end
	local orb = Build.part(
		workspace,
		"PracticePulse",
		Vector3.new(1.2, 1.2, 1.2),
		emitter.CFrame,
		Color3.fromRGB(170, 140, 255),
		Enum.Material.Neon
	)
	orb.Shape = Enum.PartType.Ball
	orb.CanCollide = false
	orb.CanQuery = false
	local tween = TweenService:Create(
		orb,
		TweenInfo.new(Prologue.Ward.pulseTravel, Enum.EasingStyle.Linear),
		{ CFrame = CFrame.new(root.Position) }
	)
	tween.Completed:Connect(function()
		orb:Destroy()
		if wards[player] then
			landPulse(player)
		end
	end)
	tween:Play()
end

---------------------------------------------------------------------------
-- Wand trial

-- The dummy on the corner stand (Util/TrainingDummy, spawned at the Tavern
-- builder's Start, so found lazily). The only target a loaner counts against.
local function trialDummy(): Model?
	if dummy and dummy.Parent then
		return dummy
	end
	local base = stand
	if not base then
		return nil
	end
	local best: Model? = nil
	local bestDistance = 12
	for _, model in workspace:GetChildren() do
		if model:IsA("Model") and model.Name == "Training Dummy" and model.PrimaryPart then
			local distance = (model.PrimaryPart.Position - base.Position).Magnitude
			if distance < bestDistance then
				best, bestDistance = model, distance
			end
		end
	end
	dummy = best
	if best then
		best:SetAttribute("WandTrialTarget", true)
	end
	return best
end

local function loaner(index: number): { tier: number, e: number }
	local def = Prologue.WandTrial.loaners[index]
	local template = Items[def.item]
	return { tier = if template then template.tier else 1, e = def.e }
end

local function stopTrial(player: Player, why: string?)
	if trials[player] then
		trials[player] = nil
		GearService:SetLoanerWand(player, nil)
		Event:FireClient(player, { kind = "Trial", phase = "Ended" })
		if why then
			Notify:FireClient(player, Text.get("Prologue.Trial.Ended"), "info")
		end
	end
end

local function startTrial(player: Player)
	trialDummy()
	local first, second = loaner(1), loaner(2)
	trials[player] = {
		phase = "Oak",
		endsAt = os.clock() + Prologue.WandTrial.seconds,
		ma = GearService:WandMultiplierOf(first),
		mb = GearService:WandMultiplierOf(second),
	}
	GearService:SetLoanerWand(player, first)
	Event:FireClient(player, { kind = "Trial", phase = "Oak" })
	Notify:FireClient(player, Text.get("Prologue.Trial.Start"), "info")
end

local function onTrialHit(player: Player, session: TrialSession, info: any)
	local dealt = math.floor((info.effective or info.amount or 0) + 0.5)
	if dealt <= 0 or type(info.spellId) ~= "string" then
		return
	end
	if session.phase == "Oak" then
		session.spellId = info.spellId
		session.a = dealt
		session.phase = "OakPlus"
		GearService:SetLoanerWand(player, loaner(2))
		Event:FireClient(player, { kind = "Trial", phase = "OakPlus", a = dealt })
		Notify:FireClient(player, Text.get("Prologue.Trial.Next"), "info")
	elseif session.phase == "OakPlus" then
		if info.spellId ~= session.spellId then
			Notify:FireClient(player, Text.get("Prologue.Trial.SameSpell"), "info")
			return
		end
		local a = session.a or 0
		trials[player] = nil
		GearService:SetLoanerWand(player, nil)
		local function fmt(value: number): string
			return string.format("%.2f", value)
		end
		Event:FireClient(player, {
			kind = "Trial",
			phase = "Done",
			a = a,
			b = dealt,
			ma = session.ma,
			mb = session.mb,
		})
		Notify:FireClient(
			player,
			Text.format("Prologue.Trial.Result", { a = a, b = dealt, ma = fmt(session.ma), mb = fmt(session.mb) }),
			"good"
		)
	end
end

---------------------------------------------------------------------------
-- Public API (PrologueService: lesson replays and "Leave")

function PracticeLessonService:IsBusy(player: Player): boolean
	return wards[player] ~= nil or trials[player] ~= nil
end

-- kind = "Ward" | "WandTrial"; replay = a lesson replay (pays nothing).
-- The wizard is moved to the corner when they started it from elsewhere.
function PracticeLessonService:Begin(player: Player, kind: string, replay: boolean): boolean
	if not enabled() or PracticeLessonService:IsBusy(player) or not stand then
		return false
	end
	local root = rootOf(player)
	if root and stand and not near(player, stand, Prologue.Ward.leaveRange) then
		local destination = stand.Position + Prologue.Ward.laneOffset + Vector3.new(0, 3, 0)
		MovementGuard.teleported(player, destination)
		root.CFrame = CFrame.new(destination)
	end
	if kind == "Ward" then
		startWard(player, replay)
	elseif kind == "WandTrial" then
		startTrial(player)
	else
		return false
	end
	if replay then
		Notify:FireClient(player, Text.get("Prologue.Replay.Started"), "info")
	end
	return true
end

function PracticeLessonService:Stop(player: Player, why: string?)
	stopWard(player, why)
	stopTrial(player, why)
end

---------------------------------------------------------------------------

local function findCorner()
	for _, part in CollectionService:GetTagged(MapTags.PracticeDummy) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			stand = part
			break
		end
	end
	local base = stand
	if not base then
		return
	end
	local folder = Instance.new("Model")
	folder.Name = "PracticeLessons"
	local laneCf = base.CFrame * CFrame.new(Prologue.Ward.laneOffset)
	local strip = Build.part(
		folder,
		"WardLane",
		Prologue.Ward.laneSize,
		CFrame.new(laneCf.Position.X, base.Position.Y - base.Size.Y / 2 + 0.1, laneCf.Position.Z),
		Color3.fromRGB(150, 130, 230),
		Enum.Material.Neon
	)
	strip.Transparency = 0.6
	strip.CanCollide = false
	strip:SetAttribute("WardLane", true)
	Build.sign(strip, Text.get("Prologue.Sign.Lane"), Color3.fromRGB(210, 200, 255), { maxDistance = 60 })
	lane = strip
	local crystal = Build.part(
		folder,
		"PulseEmitter",
		Vector3.new(1.4, 2.4, 1.4),
		CFrame.new(strip.Position + Vector3.new(0, 3, Prologue.Ward.laneSize.Z / 2 + 2)),
		Color3.fromRGB(170, 140, 255),
		Enum.Material.Neon
	)
	crystal.CanCollide = false
	emitter = crystal
	local wardPrompt = Prompts.create(
		crystal,
		{ actionText = Text.get("Prologue.Prompt.Ward"), objectText = Text.get("Prologue.Sign.Lane"), maxDistance = 14 }
	)
	Prompts.onTriggered(wardPrompt, function(player: Player)
		if wards[player] then
			stopWard(player, "left")
		else
			stopTrial(player)
			PracticeLessonService:Begin(player, "Ward", false)
		end
	end)
	local rack = Build.part(
		folder,
		"LoanerRack",
		Vector3.new(1, 3, 3),
		base.CFrame * CFrame.new(-4, 1.5, 0),
		Color3.fromRGB(110, 80, 50),
		Enum.Material.Wood
	)
	local trialPrompt = Prompts.create(rack, {
		actionText = Text.get("Prologue.Prompt.Trial"),
		objectText = Text.get("Prologue.Prompt.Corner"),
		maxDistance = 12,
	})
	Prompts.onTriggered(trialPrompt, function(player: Player)
		if trials[player] then
			stopTrial(player, "left")
		else
			stopWard(player)
			PracticeLessonService:Begin(player, "WandTrial", false)
		end
	end)
	local board = Build.part(
		folder,
		"LessonBoard",
		Vector3.new(4, 3, 0.4),
		base.CFrame * CFrame.new(4, 2.5, 0),
		Color3.fromRGB(90, 70, 50),
		Enum.Material.Wood
	)
	local boardPrompt = Prompts.create(board, {
		actionText = Text.get("Prologue.Prompt.Lessons"),
		objectText = Text.get("Prologue.Prompt.Corner"),
		maxDistance = 12,
		keyCode = Enum.KeyCode.F,
	})
	Prompts.onTriggered(boardPrompt, function(player: Player)
		if PrologueService then
			PrologueService:SendLessons(player)
		end
	end)
	folder.Parent = workspace
end

function PracticeLessonService:Init(registry)
	TutorialService = registry.TutorialService
	InventoryService = registry.InventoryService
	CombatService = registry.CombatService
	GearService = registry.GearService
	PrologueService = registry.PrologueService
end

function PracticeLessonService:Start()
	if not enabled() then
		return -- Release: no lane, no rack, no board
	end
	findCorner()
	CombatService:OnDamaged(function(humanoid: Humanoid, info: any)
		local source = info.source
		local session = source and trials[source]
		if session and humanoid.Parent ~= nil and humanoid.Parent == trialDummy() then
			onTrialHit(source, session, info)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		wards[player] = nil
		trials[player] = nil
		GearService:SetLoanerWand(player, nil)
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acc += dt
		if acc < 0.2 then
			return
		end
		acc = 0
		local now = os.clock()
		for player, session in wards do
			if now >= session.endsAt or not near(player, lane, Prologue.Ward.leaveRange) then
				stopWard(player, "left")
			elseif now >= session.nextPulseAt and inLane(player) then
				session.nextPulseAt = now + Prologue.Ward.pulseEvery
				firePulse(player)
			end
		end
		for player, session in trials do
			if now >= session.endsAt or not near(player, stand, Prologue.WandTrial.leaveRange) then
				stopTrial(player, "left")
			end
		end
	end)
end

return PracticeLessonService
