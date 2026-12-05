--!strict
-- 0.48 WP10 home personality (Social048; docs/audits/0.48/SOCIAL.md).
-- Display only, from what is already in the world (no remote, no grant):
--   * PX03-095 home arrival: stepping onto your own lot (HomePlot with your
--     OwnerUserId) shows a warm welcome and lantern glow, at most once a minute;
--   * PX03-096 furniture feedback: walking up to a placed piece (DecorId)
--     makes it answer with a small glow and a caption (the sound slot
--     "Social.Furniture" stays silent until 0.5 audio);
--   * PX03-097 trophy placement: a display that newly shows one of your items
--     (ItemUid) on your lot gets a crown burst and "On display" text.
-- FeedbackFx applies effect intensity, reduced motion and photosensitivity.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local ClientUtil = script.Parent.Parent.Parent.Util
local FeedbackFx = require(ClientUtil.FeedbackFx)

local LocalPlayer = Players.LocalPlayer

local HomeFeelController = {}

-- [DEFAULT] (0.48 autonomous design)
local WELCOME_GAP = 60
local FURNITURE_REACH = 7
local FURNITURE_GAP = 30
local WARMUP = 3 -- seconds after start before displays count as "new"

local WARM = Color3.fromRGB(255, 200, 130)

local insideHome = false
local lastWelcome = -math.huge
local lastPiece: { [Instance]: number } = {}
local seenUids: { [string]: boolean } = {}
local pieces: { [Model]: boolean } = {} -- placed furniture (DecorId) in the world
local started = os.clock()

local function rootOf(): BasePart?
	local character = LocalPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function onLot(plot: BasePart, position: Vector3): boolean
	local localPos = plot.CFrame:PointToObjectSpace(position)
	return math.abs(localPos.X) <= plot.Size.X / 2 and math.abs(localPos.Z) <= plot.Size.Z / 2
end

local function myPlot(): BasePart?
	for _, plot in CollectionService:GetTagged(MapTags.HomePlot) do
		if plot:IsA("BasePart") and plot:GetAttribute("OwnerUserId") == LocalPlayer.UserId then
			return plot
		end
	end
	return nil
end

local function pivotOf(model: Instance): Vector3?
	if model:IsA("Model") then
		return model:GetPivot().Position
	end
	return nil
end

local function arrival(root: BasePart)
	local plot = myPlot()
	local inside = plot ~= nil and onLot(plot :: BasePart, root.Position)
	if inside and not insideHome and os.clock() - lastWelcome >= WELCOME_GAP then
		lastWelcome = os.clock()
		FeedbackFx.motif("Lantern", (plot :: BasePart).Position + Vector3.new(0, 4, 0), WARM, 1.5, 4, 2)
		FeedbackFx.text(root.Position + Vector3.new(0, 3, 0), Text.get("Ui.HomeFeel.Welcome"), WARM, 3, 18)
		FeedbackFx.cue("Social.Home", Text.get("Ui.HomeFeel.Welcome"))
	end
	insideHome = inside
end

local function furniture(root: BasePart)
	for holder in pieces do
		if holder.Parent == nil then
			pieces[holder] = nil
			lastPiece[holder] = nil
			continue
		end
		do
			local at = pivotOf(holder)
			if at and (at - root.Position).Magnitude <= FURNITURE_REACH then
				local last = lastPiece[holder]
				if not last or os.clock() - last >= FURNITURE_GAP then
					lastPiece[holder] = os.clock()
					FeedbackFx.motif("Glow", at + Vector3.new(0, 2, 0), WARM, 0.8, 3, 1)
					FeedbackFx.cue("Social.Furniture", Text.format("Ui.HomeFeel.Furniture", { name = holder.Name }))
				end
			end
		end
	end
end

local function onAdded(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	if instance:GetAttribute("DecorId") then
		pieces[instance] = true
	end
	local uid = instance:GetAttribute("ItemUid")
	if typeof(uid) ~= "string" or seenUids[uid] then
		return
	end
	seenUids[uid] = true
	if os.clock() - started < WARMUP then
		return -- already on display when you arrived
	end
	local plot = myPlot()
	local at = pivotOf(instance)
	if plot and at and onLot(plot, at) then
		FeedbackFx.motif("Crown", at + Vector3.new(0, 3, 0), Color3.fromRGB(255, 215, 90), 1.2, 5, 1.5)
		FeedbackFx.text(
			at,
			Text.format("Ui.HomeFeel.OnDisplay", { name = instance.Name }),
			Color3.fromRGB(255, 215, 90),
			3,
			16
		)
	end
end

function HomeFeelController:Init(_registry) end

function HomeFeelController:Start()
	if not FeatureFlags.isEnabled("Social048") then
		return
	end
	started = os.clock()
	for _, instance in workspace:GetDescendants() do
		onAdded(instance)
	end
	workspace.DescendantAdded:Connect(function(instance)
		task.defer(onAdded, instance) -- attributes are set before the model is parented
	end)
	task.spawn(function()
		while true do
			local root = rootOf()
			if root then
				arrival(root)
				furniture(root)
			end
			task.wait(1)
		end
	end)
end

return HomeFeelController
