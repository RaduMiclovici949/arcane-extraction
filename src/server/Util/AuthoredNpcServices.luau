--!strict
local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Tags = require(Shared.Util.MapTags)
local Items = require(Shared.Config.Items)
local Prompts = require(script.Parent.Prompts)
local NpcDuties = require(script.Parent.NpcDuties)
local Net = require(Shared.Net)
local Notify = Net.get("Notify")
local Services = {}
local stations: { [string]: string } = {
	["tavern keeper"] = "TravelNeighborhood",
	researcher = "LoreBook",
	blacksmith = "Workbench",
	merchant = "Shop",
	wandmaker = "Workbench",
	["expedition coordinator"] = "MapBoard",
	["Exchange clerk"] = "MarketDesk",
	["property agent"] = "TravelNeighborhood",
	["property clerk"] = "HouseOffice",
	["facility keeper"] = "Library",
	["Watch archivist"] = "JournalDesk",
}
local buyers: { [string]: boolean } = {
	merchant = true,
	["lumber merchant"] = true,
	jeweler = true,
	["salvage broker"] = true,
	assayer = true,
	weighmaster = true,
	cooper = true,
	tailor = true,
	baker = true,
	-- 0.45 D13: Moonspire and the Astral Dominion had no buyer, so once
	-- ordinary loot sold only to expedition merchants (F02) T3 / T4 loot had
	-- no outlet. Relic and archive roles buy valuables there.
	conservator = true,
	cataloguer = true,
	curator = true,
	["record keeper"] = true,
}
local smiths: { [string]: boolean } = {
	blacksmith = true,
	wright = true,
	technician = true,
	["anchor smith"] = true,
	["foundry tester"] = true,
}
local healers: { [string]: boolean } = {
	healer = true,
	witch = true,
	["chapel keeper"] = true,
	alchemist = true,
	herbalist = true,
}
-- Scheduled vendors (role -> stock kind) and Watch standing desks.
local vendors: { [string]: string } = {
	["traveling merchant"] = "stock",
	["Black Market trader"] = "veiled stock",
}
local watch: { [string]: boolean } = {
	["Watch commander"] = true,
	["patrol lead"] = true,
	["patrol supervisor"] = true,
}
local veiledStock = {
	{ id = "Tool_Lockpick", price = 38 },
	{ id = "Scroll_MendPlate", price = 32 },
	{ id = "Draught_Mana", price = 23 },
}
local stock = {
	{ id = "Scroll_MinorHeal", price = 24 },
	{ id = "Scroll_MendPlate", price = 28 },
	{ id = "Draught_Mana", price = 20 },
}

function Services.bind(model: Model, role: string, registry: any)
	local root = model.PrimaryPart
	if not root then
		return
	end
	local active = function()
		return model:IsDescendantOf(workspace) and model:GetAttribute("Activity") == "work"
	end
	local station = stations[role]
	if station then
		local pad = Instance.new("Part")
		pad.Name = role .. " service"
		pad.Size = Vector3.one
		pad.CFrame = root.CFrame * CFrame.new(2.5, 0, 0)
		pad.Transparency, pad.Massless = 1, true
		pad.CanTouch, pad.CanCollide, pad.CanQuery = false, false, false
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1, weld.Parent = root, pad, pad
		pad:SetAttribute("Station", station)
		pad:SetAttribute("ScheduledService", true)
		pad:SetAttribute("ServiceOpen", active())
		pad.Parent = model
		CollectionService:AddTag(pad, Tags.Station)
		model:GetAttributeChangedSignal("Activity"):Connect(function()
			pad:SetAttribute("ServiceOpen", active())
		end)
	end
	local function action(verb: string, object: string, fn: (Player) -> ())
		local prompt = Prompts.create(
			root,
			{ actionText = verb, objectText = object, maxDistance = 8, holdDuration = 0.8, keyCode = Enum.KeyCode.F }
		)
		local function refresh()
			prompt.Enabled = active()
		end
		model:GetAttributeChangedSignal("Activity"):Connect(refresh)
		refresh()
		Prompts.onTriggered(prompt, function(player)
			if active() and not registry.raid:IsPolice(player) and registry.data:IsLoaded(player) then
				fn(player)
			end
		end)
		return prompt
	end
	if registry.merchant and buyers[role] then
		registry.merchant:BindScheduled(model)
	end
	if smiths[role] then
		action("Repair armor", "10 gold per plate", function(player)
			local hp, max = registry.combat:GetPlates(player)
			if hp >= max then
				Notify:FireClient(player, "Your armor plates are intact.", "info")
				return
			end
			if registry.data:TrySpendGold(player, 10) then
				registry.combat:RestorePlates(player, 1)
			else
				Notify:FireClient(player, "You need 10 gold to repair a plate.", "bad")
			end
		end)
	elseif healers[role] then
		action("Cleanse cursed item", "25 gold", function(player)
			local ok, reason = registry.inventory:CleanseAtService(player, 25)
			Notify:FireClient(player, reason, if ok then "good" else "info")
		end)
	elseif vendors[role] then
		local restricted = vendors[role] == "veiled stock"
		local offers = if restricted then veiledStock else stock
		local function offer()
			return offers[math.floor(os.time() / 1200) % #offers + 1]
		end
		local function label()
			local item = offer()
			return Items[item.id].displayName .. " · " .. item.price .. " gold"
		end
		local shown = offer()
		local quoted: { [number]: any } = {}
		local prompt = action(
			if restricted then "Check / confirm stock" else "Buy current stock",
			if restricted then "Veiled contact" else label(),
			function(player)
				local item = offer()
				if restricted then
					local data = registry.data:GetData(player)
					if
						not data.Quests.Done["HAND.001"]
						or not registry.merchant
						or not registry.raid:IsInRun(player)
					then
						return
					end
					if quoted[player.UserId] ~= item or shown ~= item then
						quoted[player.UserId] = item
						Notify:FireClient(player, label() .. ". Hold again to confirm.", "info")
						return
					end
					quoted[player.UserId] = nil
					registry.merchant:BuyVeiledStock(player, item.id, item.price)
					return
				end
				if shown ~= item then
					Notify:FireClient(player, "Stock changed. Check the new offer.", "info")
					return
				end
				if registry.raid:IsInRun(player) then
					return
				end
				local ok = registry.inventory:Transact(player, {
					reason = "ScheduledStock:" .. item.id,
					spendGold = item.price,
					grantToStash = { { templateId = item.id } },
				})
				Notify:FireClient(
					player,
					if ok then "Purchase delivered to your stash." else "Check your gold and stash space.",
					if ok then "good" else "bad"
				)
			end
		)
		task.spawn(function()
			while model.Parent do
				shown = offer()
				prompt.ObjectText = if restricted then "Ask the contact" else label()
				task.wait(2)
			end
		end)
	elseif NpcDuties.Roles[role] and registry.duties then
		-- 0.46 FD46-06: investigator, gate guard, duel instructor (NpcDutyService)
		registry.duties:Bind(model, role, action)
	elseif watch[role] then
		action("Check Watch standing", "Arcane Watch", function(player)
			local data = registry.data:GetData(player)
			local qualified = data.Quests.WatchLicense ~= nil
			local rep = data.Extras and data.Extras.Reputation.Watch or 0
			Notify:FireClient(
				player,
				`Watch reputation {rep}. {if qualified
					then "Qualified for Watch assignments."
					else "See Brann after training at level 20."}`,
				"info"
			)
		end)
	end
end

-- Read-only view of the role -> service mapping above, for completeness
-- checks (tests, tools/audit): which authored roles offer which service.
Services.Roles = table.freeze({
	stations = table.freeze(table.clone(stations)),
	buyers = table.freeze(table.clone(buyers)),
	smiths = table.freeze(table.clone(smiths)),
	healers = table.freeze(table.clone(healers)),
	vendors = table.freeze(table.clone(vendors)),
	watch = table.freeze(table.clone(watch)),
	duties = NpcDuties.Roles,
})

return table.freeze(Services)
