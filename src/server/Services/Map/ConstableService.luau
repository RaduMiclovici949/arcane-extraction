--!strict
-- Alarms and NPC constables (UPDATE_0.2 §7.1, §7.2).
--
-- An alarm is raised by a loud break-in (Breach Charge: EntryService), a
-- Patrol Captain spotting a thief (AIService) or a villager who saw a crime
-- (TownsfolkService).
--   * Player police in the server: they get a message; an officer who gets
--     within ANSWER_RADIUS of the alarm in ANSWER_SECONDS "answers" it
--     (OnAlarmAnswered: quests).
--   * No player police: 2 constables come out of the nearest Constable Post
--     (tagged part, else from the village center) after the thief. Their
--     rank follows the map's tier (Config/Guards ConstableT1-T4). At most
--     MAX_ALIVE at a time; they leave after their lifetime.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Maps = require(Shared.Config.Maps)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Net = require(Shared.Net)

local ConstableService = {}

local AIService: any
local StateService: any
local PoliceService: any

local Notify = Net.get("Notify")

local COOLDOWN = 20 -- seconds between alarms (server-wide)
local PER_ALARM = 2
local MAX_ALIVE = 4
local ANSWER_RADIUS = 40
local ANSWER_SECONDS = 90

type Alarm = { position: Vector3, at: number, answered: { [Player]: boolean } }

local alarms: { Alarm } = {}
local lastAlarm = -math.huge
local answeredCallbacks: { (Player) -> () } = {}

local function constableType(): string
	local tier = table.find(Maps.Order, PlaceInfo.mapId() or "") or 1
	return `ConstableT{math.clamp(tier, 1, 4)}`
end

local function postNear(position: Vector3): Vector3
	local best: Vector3? = nil
	for _, part in CollectionService:GetTagged(MapTags.ConstablePost) do
		if
			part:IsA("BasePart") and (not best or (part.Position - position).Magnitude < (best - position).Magnitude)
		then
			best = part.Position
		end
	end
	if best then
		return best
	end
	local toCenter = Vector3.new(-position.X, 0, -position.Z)
	return position + (if toCenter.Magnitude > 1 then toCenter.Unit else Vector3.zAxis) * 60
end

-- Where constables come out nearest to `position` (villagers run here).
function ConstableService:GetPostNear(position: Vector3): Vector3
	return postNear(position)
end

-- Raises an alarm about `player` at `position` (see the header).
function ConstableService:Alarm(position: Vector3, player: Player, reason: string)
	local now = os.clock()
	if now - lastAlarm < COOLDOWN then
		return
	end
	lastAlarm = now
	if PoliceService and PoliceService:GetPoliceCount() > 0 then
		table.insert(alarms, { position = position, at = now, answered = {} })
		for _, officer in Players:GetPlayers() do
			if StateService:IsPolice(officer) then
				Notify:FireClient(
					officer,
					Text.format("Constable.ALARMThief", { reason = reason, DisplayName = player.DisplayName }),
					"bad"
				)
			end
		end
		return
	end
	local count = math.min(PER_ALARM, MAX_ALIVE - AIService:CountOf("Constable"))
	if count <= 0 then
		return
	end
	local post = postNear(position)
	for i = 1, count do
		AIService:Spawn(
			constableType(),
			post + Vector3.new(i * 3, 0, 0),
			{ target = player, leash = 400, lawful = true }
		)
	end
	Notify:FireClient(player, Text.get("Constable.ConstablesAreComingFor"), "bad")
end

-- Fires when a police officer reaches an alarm in time (quests).
function ConstableService:OnAlarmAnswered(callback: (Player) -> ())
	table.insert(answeredCallbacks, callback)
end

function ConstableService:Init(registry)
	AIService = registry.AIService
	StateService = registry.StateService
	PoliceService = registry.PoliceService
end

function ConstableService:Start()
	task.spawn(function()
		while true do
			task.wait(1)
			local now = os.clock()
			for i = #alarms, 1, -1 do
				local alarm = alarms[i]
				if now - alarm.at > ANSWER_SECONDS then
					table.remove(alarms, i)
				else
					for _, officer in Players:GetPlayers() do
						local root = officer.Character
							and officer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
						if
							root
							and not alarm.answered[officer]
							and StateService:IsPolice(officer)
							and (root.Position - alarm.position).Magnitude <= ANSWER_RADIUS
						then
							alarm.answered[officer] = true
							Notify:FireClient(officer, Text.get("Constable.AlarmAnswered"), "good")
							for _, callback in answeredCallbacks do
								task.spawn(callback, officer)
							end
						end
					end
				end
			end
		end
	end)
end

return ConstableService
