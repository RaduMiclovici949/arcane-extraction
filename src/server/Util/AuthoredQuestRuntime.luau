--!strict
-- QuestService owns this state. Domain services can bind authored quests once
-- they can verify intake permissions, each evidence source, and the reward.
local Catalog = require(script.Parent.AuthoredCatalog)
local Evidence = require(script.Parent.AuthoredQuestEvidence)
local ExtractionProof = require(script.Parent.AuthoredExtractionProof)

export type Binding = {
	offer: ((Player, any) -> boolean)?,
	intake: (Player, any) -> boolean,
	-- This grant runs under ReceiptService:Claim, with no yields.
	grant: (Player, any, any) -> (),
}
local WorldClock = require(game:GetService("ReplicatedStorage").Shared.Util.WorldClock)
local QuestJournal = require(script.Parent.QuestJournal)
local Runtime = {}

local function prerequisiteTitles(def: any): { string }
	local out: { string } = {}
	for _, id in def.prerequisites or {} do
		local p = Catalog.Quests[id]
		table.insert(out, if p then p.title else id)
	end
	return out
end

function Runtime.new(receipts: any)
	local bindings: { [string]: Binding } = {}
	local runtime = {}

	function runtime.bind(id: string, binding: Binding)
		assert(Catalog.Quests[id] and not bindings[id], "Unknown or already bound quest " .. id)
		bindings[id] = binding
	end

	function runtime.available(player: Player, data: any, id: string): boolean
		local def = Catalog.Quests[id]
		local binding = bindings[id]
		return binding ~= nil
			and def ~= nil
			and not (data.Quests.Authored and data.Quests.Authored[id])
			and Evidence.available(
				def,
				data.Quests.Done,
				data.Level or 1,
				(data.Ascension and data.Ascension.Rank) or 0
			)
			and binding.intake(player, data)
	end

	function runtime.list(player: Player, data: any): { any }
		local list: { any } = {}
		for id in bindings do
			local active = data.Quests.Authored and data.Quests.Authored[id]
			if active or runtime.available(player, data, id) then
				local progress, required = 0, #Catalog.Quests[id].objective.requirements
				if active then
					progress, required = Evidence.progress(active)
				end
				local def = Catalog.Quests[id]
				local remaining: { [string]: string } = {}
				local nextLabel = nil
				local nextAnchor = nil
				for _, requirement in def.objective.requirements do
					if not active or not active.matched[requirement.id] then
						remaining[requirement.id] = requirement.label
						nextLabel = nextLabel or requirement.label
						nextAnchor = nextAnchor or requirement.anchorId
						if def.objective.aggregate == "ordered_all" then
							break
						end
					end
				end
				local giverName, where = QuestJournal.giverOf(def)
				table.insert(list, {
					id = id,
					title = def.title,
					category = def.category,
					giver = giverName, -- 0.46 QOL.36: where to start it
					where = where,
					detail = def.playerText,
					remaining = remaining,
					nextLabel = nextLabel,
					nextAnchor = nextAnchor, -- 0.46: opt-in waypoint (QuestController)
					prerequisites = prerequisiteTitles(def), -- 0.46 QOL.37
					hint = def.hint,
					eclipse = if id == "SIDE.079" and data.Quests.EclipseClue
						then WorldClock.eclipse(os.time())
						else nil,
					active = active ~= nil,
					progress = progress,
					required = required,
				})
			end
		end
		table.sort(list, function(a, b)
			return a.id < b.id
		end)
		return list
	end

	function runtime.issue(player: Player, data: any, id: string, instanceId: string): boolean
		if not runtime.available(player, data, id) then
			return false
		end
		local instance = Evidence.new(player.UserId, id, instanceId, os.time())
		if not instance then
			return false
		end
		data.Quests.Authored = data.Quests.Authored or {}
		data.Quests.Authored[id] = instance
		if id == "MAIN.038" then
			ExtractionProof.attach(instance, data)
		end
		return true
	end

	function runtime.supportsOffer(id: string, player: Player, data: any): boolean
		local binding = bindings[id]
		return binding ~= nil and (not binding.offer or binding.offer(player, data))
	end

	function runtime.issueOffer(player: Player, data: any, offer: any): boolean
		local id = offer.id
		local binding = bindings[id]
		if not binding or (data.Quests.Authored and data.Quests.Authored[id]) then
			return false
		end
		local instance = Evidence.new(player.UserId, id, offer.key, os.time(), offer.targets)
		if not instance then
			return false
		end
		local issued: any = instance
		issued.expiresAt, issued.event = offer.expiresAt, offer.event
		data.Quests.Authored = data.Quests.Authored or {}
		data.Quests.Authored[id] = issued
		return true
	end

	function runtime.instanceId(data: any, id: string): string?
		local active = data.Quests.Authored and data.Quests.Authored[id]
		return if bindings[id]
				and active
				and (not active.expiresAt or os.time() < active.expiresAt)
			then active.id
			else nil
	end

	function runtime.record(data: any, id: string, proof: Evidence.Evidence): boolean
		local active = data.Quests.Authored and data.Quests.Authored[id]
		return active ~= nil
			and bindings[id] ~= nil
			and (not active.expiresAt or os.time() < active.expiresAt)
			and Evidence.record(active, proof)
	end

	function runtime.abandon(data: any, id: string): boolean
		if not data.Quests.Authored or not data.Quests.Authored[id] then
			return false
		end
		local abandoned = data.Quests.Authored[id]
		if abandoned.expiresAt then
			for i, entry in data.Contracts.Active do
				if entry.Id == abandoned.id then
					table.remove(data.Contracts.Active, i)
					break
				end
			end
		end
		data.Quests.Authored[id] = nil
		return true
	end

	function runtime.turnIn(player: Player, data: any, id: string): boolean
		local active = data.Quests.Authored and data.Quests.Authored[id]
		local binding = bindings[id]
		local def = Catalog.Quests[id]
		if
			not active
			or not binding
			or not def
			or (not active.expiresAt and data.Quests.Done[id])
			or (active.expiresAt and os.time() >= active.expiresAt)
			or active.characterId ~= player.UserId
			or not binding.intake(player, data)
		then
			return false
		end
		local progress, required = Evidence.progress(active)
		if progress ~= required or required == 0 then
			return false
		end
		local claimKey = if active.expiresAt then "contract:" .. active.id else def.reward.claimKey
		local result = receipts:Claim(player, claimKey, "AuthoredQuest", function(save: any)
			binding.grant(player, save, def.reward)
			if active.expiresAt then
				for i, entry in save.Contracts.Active do
					if entry.Id == active.id then
						table.remove(save.Contracts.Active, i)
						break
					end
				end
			else
				save.Quests.Done[id] = os.time()
			end
			save.Quests.Authored[id] = nil
		end)
		return result == "committed"
	end

	return runtime
end

return table.freeze(Runtime)
