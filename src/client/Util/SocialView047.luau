--!strict
-- 0.47 H02 rows of the menu's Social tab (display + intent only; the server
-- decides everything): unranked cups with the wizards standing near you
-- (RequestTournament, accept = challenge back), the property exhibition
-- list (ExhibitionList: Visit / Hide / Report with a fixed reason, Open /
-- Close your own gallery, Neighborhood only) and the four community
-- restorations (CommunityStatus047). Shown while the Social047 flag is on.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Social = require(Shared.Config.Social047)
local Items = require(Shared.Config.Items)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)

local LocalPlayer = Players.LocalPlayer

local SocialView047 = {}

local CUP_RANGE = 30 -- DuelService.ChallengeRange
local reporting: number? = nil -- the listing whose report reasons are open

local function displayName(id: string): string
	local template = Items[id]
	return if template then template.displayName else id
end

function SocialView047.rows(row: (string, string?, (() -> ())?) -> (), snapshots: { [string]: any }, rerender: () -> ())
	if not FeatureFlags.isEnabled("Social047") then
		return
	end
	local kind = PlaceInfo.kind()
	-- cups: the wizards close enough to challenge
	if kind == "Tavern" or kind == "Neighborhood" then
		row(Text.get("Ui.Social047.CupsHeader"))
		for _, cup in Social.Cups do
			row(Text.format("Ui.Social047.CupRow", { name = cup.name, bestOf = cup.bestOf }))
		end
		local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		for _, other in Players:GetPlayers() do
			local theirs = other.Character and other.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if
				other ~= LocalPlayer
				and root
				and theirs
				and (root.Position - theirs.Position).Magnitude <= CUP_RANGE
			then
				for _, cup in Social.Cups do
					row(
						Text.format("Ui.Social047.CupChallenge", { name = other.DisplayName, cup = cup.name }),
						Text.get("Ui.Social047.Challenge"),
						function()
							Net.get("RequestTournament"):FireServer(cup.id, other.UserId)
						end
					)
				end
			end
		end
	end
	-- exhibitions (Neighborhood: where the galleries stand)
	if kind == "Neighborhood" then
		local list = snapshots.ExhibitionList
		row(Text.get("Ui.Social047.ExhibitHeader"), Text.get("Ui.Social047.Refresh"), function()
			Net.get("RequestExhibition"):FireServer("List")
		end)
		local listed = list and list.listed == true
		row(
			if listed then Text.get("Ui.Social047.MineListed") else Text.get("Ui.Social047.MineUnlisted"),
			if listed then Text.get("Ui.Social047.Close") else Text.get("Ui.Social047.Open"),
			function()
				Net.get("RequestExhibition"):FireServer(if listed then "Close" else "Open")
			end
		)
		if not list then
			Net.get("RequestExhibition"):FireServer("List")
		else
			for _, entry in list.rows do
				local names = {}
				for _, id in entry.displays do
					table.insert(names, displayName(id))
				end
				local here = list.here[tostring(entry.userId)] == true
				row(Text.format("Ui.Social047.ExhibitRow", {
					name = entry.name,
					count = #entry.displays,
					items = table.concat(names, ", "),
				}))
				if here then
					row("", Text.get("Ui.Social047.Visit"), function()
						Net.get("RequestExhibition"):FireServer("Visit", entry.userId)
					end)
				end
				row("", Text.get("Ui.Social047.Hide"), function()
					Net.get("RequestExhibition"):FireServer("Hide", entry.userId)
				end)
				row("", Text.get("Ui.Social047.Report"), function()
					reporting = if reporting == entry.userId then nil else entry.userId
					rerender()
				end)
				if reporting == entry.userId then
					for _, reason in Social.Exhibition.ReportReasons do
						row(`  {Text.get(`Ui.Social047.Reason{reason}`)}`, Text.get("Ui.Social047.Send"), function()
							reporting = nil
							Net.get("RequestExhibition"):FireServer("Report", entry.userId, reason)
						end)
					end
				end
			end
		end
	end
	-- community restorations
	local status = snapshots.CommunityStatus047
	row(Text.get("Ui.Social047.CommunityHeader"), Text.get("Ui.Social047.Refresh"), function()
		Net.get("RequestCommunity047"):FireServer("Status")
	end)
	if not status then
		Net.get("RequestCommunity047"):FireServer("Status")
		return
	end
	for _, region in status.regions do
		if region.unavailable then
			row(Text.format("Ui.Social047.CommunityUnavailable", { name = region.name }))
		else
			row(Text.format("Ui.Social047.CommunityRow", {
				name = region.name,
				total = region.total,
				required = region.required,
				mine = region.mine,
				cap = region.cap,
				done = if region.reached then Text.get("Ui.Social047.Reached") else "",
			}))
		end
	end
end

return SocialView047
