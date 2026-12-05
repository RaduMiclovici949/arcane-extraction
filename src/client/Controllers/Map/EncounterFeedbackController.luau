--!strict
-- 0.48 WP04 encounter feedback (flag Feedback048; docs/audits/0.48/FEEDBACK.md).
-- Display only, from replicated facts:
--   * enemy hit reactions by behaviour family (health going down; no new
--     crowd control: the model is never moved), PX03-012;
--   * boss phase transitions (the "EncounterPhase" attribute going up) and
--     boss-specific defeat moments (the boss humanoid dying), PX03-018/019;
--   * world event start / stage / close (workspace.AuthoredEvents folders,
--     Events047 + the 0.46 EV1-14 through Events047.Existing);
--   * natural hazard warning / active (workspace.NaturalHazards parts,
--     NaturalHazardService "Phase"), with a caption as the audio alternative.
-- Banners, warnings and phase cues are critical: Effect intensity never
-- removes them (only decorative pieces scale).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local Encounters = require(Shared.Config.Encounters)
local FeedbackRules = require(Shared.Util.FeedbackRules)
local FeedbackFx = require(script.Parent.Parent.Parent.Util.FeedbackFx)

local EncounterFeedbackController = {}

local SettingsController: any

local REACTION_GAP = 0.25 -- [DEFAULT] seconds between two reactions on one enemy
local BANNER_SECONDS = 3
local WARN = Color3.fromRGB(255, 200, 80)
local DANGER = Color3.fromRGB(255, 110, 80)

local watched: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function attrs(model: Instance): { [string]: any }
	return {
		EnemyType = model:GetAttribute("EnemyType"),
		AuthoredEnemyId = model:GetAttribute("AuthoredEnemyId"),
		EncounterId = model:GetAttribute("EncounterId"),
	}
end

local function bossName(model: Model, encounterId: string): string
	local def = (Encounters.ById :: any)[encounterId]
	return if def and type(def.name) == "string" then def.name else model.Name
end

local function centre(model: Model): Vector3
	return model:GetPivot().Position
end

local function watchEnemy(model: Instance)
	if watched[model] or not model:IsA("Model") then
		return
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") or model:WaitForChild("Humanoid", 5)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	watched[model] = true
	local health = humanoid.Health
	local lastReaction = 0
	humanoid.HealthChanged:Connect(function(now: number)
		local lost = health - now
		health = now
		local info = FeedbackRules.encounter(attrs(model))
		if lost <= 0 or now <= 0 or not info then
			return
		end
		local t = os.clock()
		if t - lastReaction < REACTION_GAP then
			return
		end
		lastReaction = t
		FeedbackFx.motif(info.reaction, centre(model), Color3.fromRGB(240, 240, 240), 1, 3, 0.35)
	end)
	-- boss phases
	local phase = model:GetAttribute("EncounterPhase")
	model:GetAttributeChangedSignal("EncounterPhase"):Connect(function()
		local now = model:GetAttribute("EncounterPhase")
		local before = phase
		phase = now
		local encounterId = model:GetAttribute("EncounterId")
		local style = FeedbackRules.bossDefeat(encounterId)
		if not style or not FeedbackRules.phaseUp(before, now) then
			return -- a reset back to phase 1 is not a moment
		end
		local name = bossName(model, encounterId :: string)
		local text = Text.format("Ui.Feedback.BossPhase", { name = name, phase = now })
		FeedbackFx.banner(text, style.color, BANNER_SECONDS)
		FeedbackFx.ring(centre(model) - Vector3.new(0, 2.5, 0), 8, style.color, 1.2, 0.4)
		FeedbackFx.motif(style.style, centre(model), style.color, 1, 4, 1)
		FeedbackFx.flash(centre(model), style.color, 6, os.clock())
		FeedbackFx.cue("Boss.Phase", text)
	end)
	humanoid.Died:Connect(function()
		local encounterId = model:GetAttribute("EncounterId")
		local style = FeedbackRules.bossDefeat(encounterId)
		if not style then
			return
		end
		local name = bossName(model, encounterId :: string)
		local text = Text.format("Ui.Feedback.BossDefeated", { name = name })
		FeedbackFx.banner(text, style.color, BANNER_SECONDS + 1)
		FeedbackFx.motif(style.style, centre(model), style.color, 1.5, 10, 2)
		FeedbackFx.flash(centre(model), style.color, 8, os.clock())
		FeedbackFx.cue("Boss.Defeat", text)
	end)
end

---------------------------------------------------------------------------
-- World events and natural hazards
---------------------------------------------------------------------------

local function watchEvent(folder: Instance)
	if watched[folder] or not folder:IsA("Folder") then
		return
	end
	local event = FeedbackRules.event(folder:GetAttribute("ActivityId"), folder:GetAttribute("District"))
	if not event then
		return
	end
	watched[folder] = true
	local name = folder.Name
	local text = Text.format("Ui.Feedback.EventStarted", { name = name })
	FeedbackFx.banner(text, event.color, BANNER_SECONDS)
	FeedbackFx.cue("Event.Stage", text)
	folder:GetAttributeChangedSignal("Phase"):Connect(function()
		local phase = folder:GetAttribute("Phase")
		if type(phase) == "number" and phase > 1 then
			local stage = Text.format("Ui.Feedback.EventStage", { name = name, phase = phase })
			FeedbackFx.banner(stage, event.color, BANNER_SECONDS)
			FeedbackFx.cue("Event.Stage", stage)
		end
	end)
	folder.AncestryChanged:Connect(function()
		if not folder:IsDescendantOf(workspace) then
			FeedbackFx.banner(Text.format("Ui.Feedback.EventClosed", { name = name }), event.color, BANNER_SECONDS)
		end
	end)
end

local watchHazard: (Instance) -> ()
function watchHazard(part: Instance)
	if watched[part] or not part:IsA("BasePart") then
		return
	end
	local hazard = FeedbackRules.hazard(part:GetAttribute("HazardId"))
	if not hazard then
		if part:GetAttribute("HazardId") == nil then
			-- attributes may replicate a moment after the part: look again once
			local connection: RBXScriptConnection? = nil
			connection = part:GetAttributeChangedSignal("HazardId"):Connect(function()
				if connection then
					connection:Disconnect()
				end
				watchHazard(part)
			end)
		end
		return
	end
	watched[part] = true
	local radius = part.Size.Y / 2
	local outlines: { BasePart } = {}
	local function show()
		for _, outline in outlines do
			outline:Destroy()
		end
		table.clear(outlines)
		local phase = part:GetAttribute("Phase")
		local fx = FeedbackFx.fx()
		local cue = FeedbackRules.cue(hazard.level, fx)
		if phase == "Warning" then
			-- critical: outlines for the whole warning + caption, whatever the effect setting
			for i = 1, cue.outlines do
				table.insert(
					outlines,
					FeedbackFx.ring(part.Position, radius + (i - 1) * 0.6, WARN, 120, 0.35, cue.pulseHz)
				)
			end
			local text = Text.format("Ui.Feedback.HazardWarning", { name = hazard.name })
			FeedbackFx.text(part.Position, `{cue.glyph} {text}`, WARN, 3, 18)
			FeedbackFx.cue("Hazard.Warning", text)
		elseif phase == "Active" then
			FeedbackFx.motif(hazard.motif, part.Position, DANGER, radius / 2, 6, 1.2)
			FeedbackFx.text(
				part.Position,
				Text.format("Ui.Feedback.HazardActive", { name = hazard.name }),
				DANGER,
				2,
				16
			)
		end
	end
	part:GetAttributeChangedSignal("Phase"):Connect(show)
	part.AncestryChanged:Connect(function()
		if not part:IsDescendantOf(workspace) then
			for _, outline in outlines do
				outline:Destroy()
			end
			table.clear(outlines)
		end
	end)
	show()
end

local function watchFolder(name: string, onChild: (Instance) -> ())
	local function hook(folder: Instance)
		for _, child in folder:GetChildren() do
			task.spawn(onChild, child)
		end
		folder.ChildAdded:Connect(function(child)
			task.defer(onChild, child) -- attributes are set before parenting
		end)
	end
	local existing = workspace:FindFirstChild(name)
	if existing then
		hook(existing)
	end
	workspace.ChildAdded:Connect(function(child)
		if child.Name == name then
			hook(child)
		end
	end)
end

function EncounterFeedbackController:Init(registry)
	SettingsController = registry.SettingsController
end

function EncounterFeedbackController:Start()
	if not FeedbackFx.enabled() then
		return -- flag off: unchanged
	end
	FeedbackFx.setPrefs(SettingsController:All())
	-- AIService enemies carry Guard; 0.47 arena bosses (BossArena047) only Npc
	for _, tag in { MapTags.Guard, MapTags.Npc } do
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(model)
			task.spawn(watchEnemy, model)
		end)
		for _, model in CollectionService:GetTagged(tag) do
			task.spawn(watchEnemy, model)
		end
	end
	watchFolder("AuthoredEvents", watchEvent)
	watchFolder("NaturalHazards", watchHazard)
end

return EncounterFeedbackController
