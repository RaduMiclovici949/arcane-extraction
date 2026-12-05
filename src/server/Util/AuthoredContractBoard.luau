--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Contracts = require(Shared.Config.Contracts)
local Regions = require(Shared.Config.Regions)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local ContractText = require(Shared.Util.ContractText)
local DisplayNames = require(Shared.Util.DisplayNames)
local Text = require(Shared.Util.Text)
local Catalog = require(script.Parent.AuthoredCatalog)
local EndgameRules = require(script.Parent.EndgameRules)
local FieldBoard = {}

function FieldBoard.prune(data: any, now: number)
	for i = #data.Contracts.Active, 1, -1 do
		local item = data.Contracts.Active[i]
		if item.Authored and now >= item.Expires then
			local active = data.Quests.Authored and data.Quests.Authored[item.Template]
			if active and active.id == item.Id then
				data.Quests.Authored[item.Template] = nil
			end
			table.remove(data.Contracts.Active, i)
		end
	end
end

local function liveEvent(id: string): any?
	local root = workspace:FindFirstChild("AuthoredEvents")
	if not root then
		return nil
	end
	local constraints = Catalog.Quests[id].objective.constraints
	for _, event in root:GetChildren() do
		local site = event:GetAttribute("District")
		local code = event:GetAttribute("ActivityId")
		if
			typeof(site) == "string"
			and string.sub(site, 1, 1) == "H"
			and typeof(code) == "string"
			and (
				(constraints.eventId and constraints.eventId == code)
				or (constraints.supportedEventIds and table.find(constraints.supportedEventIds, code))
			)
		then
			return {
				guid = event:GetAttribute("ActivityGuid"),
				site = site,
				code = code,
				ends = event:GetAttribute("EndsAt"),
			}
		end
	end
	return nil
end

FieldBoard.categories = table.freeze({ "Daily", "Weekly", "Grand", "Career" })

-- FB.32: an Ascension trial is offered from its rank on.
function FieldBoard.rankAllows(data: any, template: any): boolean
	local rank = if type(data.Ascension) == "table" then data.Ascension.Rank or 0 else 0
	return not template.minAscension or rank >= template.minAscension
end

-- 0.47 G04: a veteran variant is offered only with Endgame047 on, to a
-- veteran wizard (Util/EndgameRules); every other template is unaffected.
function FieldBoard.veteranAllows(data: any, template: any): boolean
	if not template.veteran then
		return true
	end
	return FeatureFlags.isEnabled("Endgame047") and EndgameRules.veteranEligible(data)
end

local function eligible(data: any, mapId: string?): boolean
	if not mapId then
		return true
	end
	local region = Regions.ByMapId[mapId]
	return region ~= nil and data.Level >= region.minLevel and (not region.flag or FeatureFlags.isEnabled(region.flag))
end

function FieldBoard.board(player: Player, data: any, category: string, now: number, quests: any, reroll: boolean?): any
	local state = data.Contracts
	state.FieldBoards = state.FieldBoards or {}
	if category == "Career" then
		local offers = {}
		for _, template in Contracts.List do
			if template.category ~= "Career" or not eligible(data, template.mapId) then
				continue
			end
			if state.CareerDone and state.CareerDone[template.id] then
				continue
			end
			if not FieldBoard.rankAllows(data, template) then
				continue
			end
			local key = "Career." .. template.id
			local active = false
			for _, entry in state.Active do
				if entry.Id == key then
					active = true
					break
				end
			end
			if not active then
				table.insert(offers, {
					id = template.id,
					key = key,
					title = template.title,
					category = "Career",
					cycle = 0,
					version = 0,
					tier = template.tier,
				})
			end
		end
		return { offers = offers }
	end
	local cycle = math.floor(now / Contracts.CycleSeconds[category])
	local board = state.FieldBoards[category]
	if board and board.cycle == cycle and not reroll then
		return board
	end
	if not board or board.cycle ~= cycle then
		board = { cycle = cycle, version = 0, accepted = {}, offers = {} }
	else
		board.version += 1
	end
	state.FieldBoards[category] = board
	local pool: { any } = {}
	for _, template in Contracts.List do
		if
			template.category == category
			and eligible(data, template.mapId)
			and FieldBoard.veteranAllows(data, template)
		then
			table.insert(pool, {
				id = template.id,
				title = ContractText.title(template),
				gold = template.reward.gold,
				tier = template.tier,
			})
		end
	end
	for id, def in Catalog.Quests do
		local region = Regions.ById[def.region]
		if
			(category == "Daily" or category == "Weekly")
			and def["repeat"]
			and quests:SupportsOffer(id, player)
			and region
			and (not region.flag or FeatureFlags.isEnabled(region.flag))
			and data.Level >= region.minLevel
		then
			local event = if id == "CONTRACT.029" or id == "CONTRACT.026" then liveEvent(id) else nil
			if (id ~= "CONTRACT.029" and id ~= "CONTRACT.026") or event then
				local targets = {}
				for _, req in def.objective.requirements do
					targets[req.bindings.targetId] = true
				end
				-- 0.48 reassessment: what the card says (the authored player text,
				-- where, and the reward kind; amounts are server-owned)
				local reward = def.reward or {}
				table.insert(pool, {
					id = id,
					title = def.title,
					objective = if typeof(def.playerText) == "string" then def.playerText else nil,
					where = DisplayNames.district(def.location),
					rewardText = if reward.item
						then Text.format("Language.Contract.RewardXPItem", { item = DisplayNames.item(reward.item) })
						elseif reward.progress then Text.get("Language.Contract.RewardXPOnly")
						else nil,
					targets = targets,
					site = def.location,
					event = event,
					tier = region.tier,
				})
			end
		end
	end
	table.sort(pool, function(a, b)
		return a.id < b.id
	end)
	local rng = Random.new(player.UserId + cycle * 137 + board.version * 11 + #category)
	for i = #pool, 2, -1 do
		local j = rng:NextInteger(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end
	board.offers = {}
	local count = 0
	for _ in board.accepted do
		count += 1
	end
	for _, offer in pool do
		if count >= Contracts.Offers[category] then
			break
		end
		if not board.accepted[offer.id] then
			offer.key = category .. "." .. cycle .. "." .. board.version .. "." .. offer.id
			offer.expiresAt = (cycle + 1) * Contracts.CycleSeconds[category]
			offer.category = category
			offer.version = board.version
			offer.cycle = cycle
			table.insert(board.offers, offer)
			count += 1
		end
	end
	return board
end

function FieldBoard.accept(player: Player, data: any, key: string, now: number, quests: any): boolean
	FieldBoard.prune(data, now)
	if #data.Contracts.Active >= Contracts.MaxActive then
		return false
	end
	for _, category in FieldBoard.categories do
		local board = FieldBoard.board(player, data, category, now, quests)
		for index, offer in board.offers do
			if offer.key ~= key then
				continue
			end
			local id = offer.id
			local template = Contracts.ById[id]
			if template and not eligible(data, template.mapId) then
				return false
			end
			if template and template.mapId then
				for _, entry in data.Contracts.Active do
					local previous = Contracts.ById[entry.Template]
					if previous and previous.mapId == template.mapId and (not entry.Expires or now < entry.Expires) then
						return false
					end
				end
			end
			local active = {
				Id = offer.key,
				Template = id,
				Expires = offer.expiresAt,
				Progress = 0,
				Title = offer.title,
				Category = category,
				Version = offer.version,
				Cycle = offer.cycle,
			}
			if offer.targets then
				local def = Catalog.Quests[id]
				if data.Quests.Authored and data.Quests.Authored[id] or (offer.event and now >= offer.event.ends) then
					return false
				end
				for _, prereq in def.activation.completedQuestIds do
					if not data.Quests.Done[prereq] then
						return false
					end
				end
				if not quests:IssueOffer(player, offer) then
					return false
				end
				active.Authored = true
			end
			table.insert(data.Contracts.Active, active)
			if board.accepted then
				board.accepted[id] = true
			end
			table.remove(board.offers, index)
			return true
		end
	end
	return false
end

return table.freeze(FieldBoard)
