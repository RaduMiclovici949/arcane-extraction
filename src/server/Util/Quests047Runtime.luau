--!strict
-- 0.47 D02: the 180 new authored quests on the save QuestService owns
-- (Quests.Authored[id] = instance, Quests.Done[id] = completion time, the
-- same records the 220 catalog quests use; no new save field). Rules are
-- pure in Shared/Util/QuestRules047; evidence comes from DistrictQuestService
-- through QuestService:RecordQuest047. Behind the Quests047 flag.
--
-- Turn-in: every step committed, every permit a step handed out still held
-- (a lost permit reopens its step instead), then ONE receipt claim
-- "quest047:<id>" (ReceiptService, family AuthoredQuest) grants gold + XP,
-- consumes the permits and moves the quest to Quests.Done atomically. The
-- branch used gets a reward-free "quest047:<id>:via:<branch>" receipt (journal).

local Shared = game:GetService("ReplicatedStorage").Shared
local DisplayNames = require(Shared.Util.DisplayNames)
local Rules = require(Shared.Util.QuestRules047)
local Quests047 = require(Shared.Config.Quests047)
local AuthoredJournal = require(script.Parent.AuthoredJournal)

export type Hooks = {
	-- the permit is still held (bag, packed or stash)
	holds: (Player, string) -> boolean,
	-- inside the receipt claim, no yields: remove the permits, pay gold and XP
	grant: (Player, any, any, { string }) -> (),
}

local Runtime = {}

function Runtime.new(receipts: any, hooks: Hooks)
	local runtime = {}

	-- Journal rows: active instances everywhere, open quests where `near(def)`.
	-- `turnIn(def)`: the anchor of whoever takes the finished quest (waypoint).
	-- 0.49 (F11): with `region`, every open quest of that region is listed too
	-- (not only the one whose giver stands next to you), marked `here` when it
	-- can be accepted where the player stands, with `startAnchor` = whoever
	-- offers it (the giver NPC's id or the intake desk) for the pointer.
	-- `options` = the branch ids this player is offered at the current step.
	function runtime.list(
		player: Player,
		data: any,
		ctx: Rules.Context,
		near: (any) -> boolean,
		turnIn: ((any) -> string?)?,
		region: string?
	): { any }
		local out = {}
		for _, def in Quests047.List do
			local instance = data.Quests.Authored and data.Quests.Authored[def.id]
			local active = if instance and instance.q047 then instance else nil
			local here = false
			local listed = active ~= nil
			if not active and Rules.available(def, data, ctx) then
				here = near(def)
				listed = here or (region ~= nil and def.region == region)
			end
			if listed then
				local anchor = if active and turnIn and Rules.ready(def, active) then turnIn(def) else nil
				local row = Rules.row(def, active, player.UserId, anchor)
				row.where = AuthoredJournal.Sites[def.district] or DisplayNames.district(def.district)
				if active then
					local _, step = Rules.current(def, active)
					if step then
						local options = {}
						for _, branch in Rules.branches(def, step, ctx) do
							table.insert(options, branch.id)
						end
						row.options = options
						local district = Rules.districtOfSite(step.site or "")
						row.stepPlace = if district then AuthoredJournal.Sites[district] else nil
					end
				else
					row.here = here
					row.startAnchor = if turnIn then turnIn(def) else nil
				end
				table.insert(out, row)
			end
		end
		return out
	end

	function runtime.issue(player: Player, data: any, id: string, instanceId: string, ctx: Rules.Context): boolean
		local def = Rules.def(id)
		if not def or not Rules.available(def, data, ctx) then
			return false
		end
		data.Quests.Authored = data.Quests.Authored or {}
		data.Quests.Authored[id] = Rules.new(player.UserId, def, instanceId, os.time())
		return true
	end

	function runtime.instance(data: any, id: string): any?
		local active = data.Quests.Authored and data.Quests.Authored[id]
		return if active and active.q047 and Rules.isQuest(id) then active else nil
	end

	function runtime.record(data: any, id: string, proof: Rules.Proof, ctx: Rules.Context?): boolean
		local def = Rules.def(id)
		local active = runtime.instance(data, id)
		return def ~= nil and active ~= nil and Rules.record(def, active, proof, ctx)
	end

	-- A step's permit, created by the caller, belongs to the step from now on.
	function runtime.holdEvidence(data: any, id: string, stepId: string, uid: string)
		local active = runtime.instance(data, id)
		if active then
			active.evidence[stepId] = uid
		end
	end

	-- Abandon: the instance goes; returns the permit uids the caller removes.
	function runtime.abandon(data: any, id: string): { string }?
		local active = runtime.instance(data, id)
		if not active then
			return nil
		end
		local uids = {}
		for _, uid in active.evidence do
			table.insert(uids, uid)
		end
		data.Quests.Authored[id] = nil
		return uids
	end

	-- A carried permit was lost: reopen its step. Returns the quest + step.
	function runtime.lost(data: any, uid: string): (string?, string?)
		for id, active in data.Quests.Authored or {} do
			local def = active.q047 and Rules.def(id)
			if def then
				local stepId = Rules.reopen(def, active, uid)
				if stepId then
					return id, stepId
				end
			end
		end
		return nil, nil
	end

	-- "committed" | "duplicate" | "missing" (permit lost, step reopened) | "rejected"
	function runtime.turnIn(player: Player, data: any, id: string): string
		local def = Rules.def(id)
		local active = runtime.instance(data, id)
		if not def or not active or data.Quests.Done[id] or active.characterId ~= player.UserId then
			return "rejected"
		end
		if not Rules.ready(def, active) then
			return "rejected"
		end
		local missing = Rules.missing(def, active, function(uid)
			return hooks.holds(player, uid)
		end)
		if #missing > 0 then
			for _, stepId in missing do
				active.evidence[stepId] = nil
				active.matched[stepId] = nil
			end
			return "missing"
		end
		local uids = {}
		for _, uid in active.evidence do
			table.insert(uids, uid)
		end
		local methods = Rules.methods(def, active)
		local result = receipts:Claim(player, Rules.claimKey(id), "AuthoredQuest", function(save: any)
			hooks.grant(player, save, def, uids)
			save.Quests.Done[id] = os.time()
			save.Quests.Authored[id] = nil
		end)
		if result == "duplicate" then
			-- the reward was already granted: repair the record, never pay again
			data.Quests.Done[id] = data.Quests.Done[id] or os.time()
			data.Quests.Authored[id] = nil
		elseif result == "committed" then
			for _, branchId in methods do
				receipts:Claim(player, Rules.methodKey(id, branchId), "AuthoredQuest", function() end)
			end
		end
		return result
	end

	return runtime
end

return table.freeze(Runtime)
