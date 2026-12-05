--!strict
-- 0.46 M7.9: universe-wide announcements of Mythical / Divine finds after a
-- committed extraction (rules: Util/Announce). The settle step only queues
-- the message; publishing happens outside the settlement (MessagingService,
-- topic "AE_GreatFinds"). Every server shows messages from other servers to
-- its players; the finder's own server already announced the find locally
-- (LootService) when it was claimed. No location is ever shared. In Studio
-- (no published universe) MessagingService calls fail quietly.

local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local DisplayNames = require(Shared.Util.DisplayNames)
local Net = require(Shared.Net)
local Rarity = require(Shared.Config.Rarity)
local ItemRules = require(Shared.Util.ItemRules)
local Announce = require(script.Parent.Parent.Parent.Util.Announce)

local AnnounceService = {}

local TOPIC = "AE_GreatFinds"

local RaidService: any
local SettingsService: any
local Notify = Net.get("Notify")
local lastAt: { [number]: number } = {}

local function publish(text: string)
	pcall(function()
		MessagingService:PublishAsync(TOPIC, { text = text, job = game.JobId })
	end)
end

-- Text that would be sent for this settled run (tests, Studio inspection).
function AnnounceService:Message(player: Player, summary: any, now: number): string?
	local items = {}
	for _, item in summary.items or {} do
		-- 0.47 E OB-E-22: item.name of an unidentified find is its teaser
		table.insert(
			items,
			{ name = item.name or DisplayNames.item(item.id), rarity = ItemRules.rarityOf({ id = item.id }) }
		)
	end
	-- 0.47 C03: the finder's AnnounceFinds pref (Name / Anonymous / Off)
	local who =
		Announce.who(if SettingsService then SettingsService:Get(player).AnnounceFinds else nil, player.DisplayName)
	if not who then
		return nil
	end
	return Announce.universe(summary.outcome, who, items, Rarity.Order, now, lastAt[player.UserId])
end

function AnnounceService:Init(registry)
	RaidService = registry.RaidService
	SettingsService = registry.SettingsService
end

function AnnounceService:Start()
	RaidService:OnSettle("Announce", function(player: Player, _data: any, summary: any)
		local now = os.time()
		local text = AnnounceService:Message(player, summary, now)
		if text then
			lastAt[player.UserId] = now
			task.spawn(publish, text)
		end
	end)
	task.spawn(function()
		pcall(function()
			MessagingService:SubscribeAsync(TOPIC, function(message)
				local body = message.Data
				if type(body) ~= "table" or type(body.text) ~= "string" or #body.text > 200 then
					return
				end
				if body.job == game.JobId then
					return -- this server announced it when it was found
				end
				for _, player in Players:GetPlayers() do
					Notify:FireClient(player, body.text, "legendary")
				end
			end)
		end)
	end)
end

return AnnounceService
