--!strict
-- Physical quest objectives. The active instance owns quest-only parcels and samples.
local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Tags = require(Shared.Util.MapTags)
local Catalog = require(script.Parent.AuthoredCatalog)
local Prompts = require(script.Parent.Prompts)
local Field = {}
local verbs: { [string]: string } = {
	["inspection.confirm"] = "Inspect",
	["survey.record"] = "Survey",
	["fixture.restore"] = "Repair",
	["gather.commit"] = "Gather",
	["quest_item.acquire"] = "Recover",
	["handoff.commit"] = "Deliver",
	["dialogue.choice_commit"] = "Discuss",
}
local colors: { [string]: Color3 } = {
	["gather.commit"] = Color3.fromRGB(85, 145, 73),
	["fixture.restore"] = Color3.fromRGB(157, 93, 61),
	["survey.record"] = Color3.fromRGB(86, 127, 148),
}
local reputation: { [string]: string } = {
	["trade reputation"] = "Merchant",
	["Watch reputation"] = "Watch",
	["Hollow Hand reputation"] = "Criminal",
}
-- Provisional rewards follow the existing quest gold and XP curve and scale once per issued quest.
function Field.reward(def: any): any
	local tier = ({ H = 1, S = 2, M = 3, A = 4 } :: { [string]: number })[def.region] or 1
	local effort = #def.objective.requirements
	return {
		gold = tier * (30 + 15 * effort),
		xp = tier * (25 + 10 * effort),
		reputation = reputation[def.reward.progress],
		points = tier + effort,
	}
end

local function supported(def: any): boolean
	if def["repeat"] or def.service.fallbackProviderId == nil then
		return false
	end
	if def.category == "watch" or def.category == "hand" then
		return false
	end
	for k in def.objective.constraints do
		if
			k ~= "erasedSignatureCount"
			and k ~= "minimumWizardLevel"
			and k ~= "minimumAscensionRank"
			and not (def.secret and (k == "discoveryId" or k == "revealRequired"))
		then
			return false
		end
	end
	for _, req in def.objective.requirements do
		if
			(not verbs[req.source] and def.id ~= "HIDDEN.005")
			or req.targetMatch ~= "exact_authoring_binding"
			or not Catalog.Anchors[req.anchorId]
		then
			return false
		end
	end
	return true
end
Field.supported = supported

type Target = { def: any, req: any, collect: boolean }
local targets: { [string]: Target } = {}
for _, def in Catalog.Quests do
	if supported(def) then
		for _, req in def.objective.requirements do
			local primary = if req.handoff then req.handoff.recipient else req.speakerBinding or req.anchorId
			targets[primary] = { def = def, req = req, collect = false }
			if req.handoff then
				targets[req.handoff.item] = { def = def, req = req, collect = true }
			end
		end
	end
end

function Field.grant(player: Player, data: any, def: any, services: any)
	local amount = Field.reward(def)
	local reward = def.reward
	if reward.itemQuantity > 0 then
		data.Quests.ItemClaims = data.Quests.ItemClaims or {}
		if not data.Quests.ItemClaims[reward.itemClaimKey] then
			local item = assert(services.InventoryService:CreateItem(reward.item), "Unknown quest reward")
			assert(services.InventoryService:AddToStash(player, item, true), "Quest item delivery failed")
			data.Quests.ItemClaims[reward.itemClaimKey] = true
		end
	end
	assert(services.DataService:AddGold(player, amount.gold), "Quest gold refused")
	if amount.reputation then
		assert(
			services.ProgressExtrasService:AddReputation(player, amount.reputation, amount.points),
			"Quest reputation refused"
		)
	else
		services.ProgressionService:AddXP(player, amount.xp, "AuthoredQuest")
	end
end

local function record(player: Player, part: BasePart, target: Target, services: any)
	local def, req = target.def, target.req
	local data = services.DataService:GetData(player)
	local active = data and data.Quests.Authored and data.Quests.Authored[def.id]
	if not active or active.characterId ~= player.UserId or active.matched[req.id] then
		return
	end
	if def.objective.aggregate == "ordered_all" then
		for _, earlier in def.objective.requirements do
			if earlier.id == req.id then
				break
			end
			if not active.matched[earlier.id] then
				return
			end
		end
	end
	if
		services.RaidService:IsPolice(player) and (req.source == "quest_item.acquire" or req.source == "gather.commit")
	then
		return
	end
	local constraints = def.objective.constraints
	local verified: { [string]: boolean } = {}
	for key, value in constraints do
		if key == "erasedSignatureCount" then
			verified[key] = part:GetAttribute("ErasedSignatures") == value
		elseif key == "discoveryId" or key == "revealRequired" then
			verified[key] = data.Progress.Puzzles
				and data.Progress.Puzzles[def.secret]
				and data.Progress.Puzzles[def.secret].revealed == true
		elseif key == "minimumWizardLevel" then
			verified[key] = data.Level >= value
		elseif key == "minimumAscensionRank" then
			verified[key] = data.Ascension.Rank >= value
		end
		if not verified[key] then
			return
		end
	end
	active.custody = active.custody or {}
	local custody = active.custody
	local uid = HttpService:GenerateGUID(false)
	local fields: { [string]: any } = {}
	if target.collect then
		if not custody[req.handoff.item] then
			custody[req.handoff.item] = { uid = uid, origin = part:GetAttribute("Anchor"), label = req.label }
			services.Notify:FireClient(player, "Collected " .. req.label .. ". Take it to the recipient.", "good")
		end
		return
	elseif req.source == "handoff.commit" then
		local item = custody[req.handoff.item]
		if not item or item.origin ~= req.handoff.item then
			services.Notify:FireClient(player, "Collect the assigned parcel first.", "info")
			return
		end
		fields.itemUid, fields.provenance = item.uid, item.origin
		fields.recipientId = part:GetAttribute("Anchor")
		fields.itemBinding, fields.recipientBinding = item.origin, fields.recipientId
	elseif req.source == "survey.record" then
		fields.surveyPointId, fields.observationState = part:GetAttribute("Anchor"), part:GetAttribute("Observation")
	elseif req.source == "inspection.confirm" then
		fields.recordId, fields.observedState = part:GetAttribute("Anchor"), part:GetAttribute("Observation")
	elseif def.id == "HIDDEN.005" then
		local manifest = custody[req.id]
		if not manifest then
			if part:GetAttribute("ManifestSerial") then
				custody[req.id] = { serial = part:GetAttribute("ManifestSerial"), uid = uid }
				services.Notify:FireClient(player, "Cancelled manifest 17. Find its empty crate.", "info")
			end
			return
		end
		if part:GetAttribute("CrateSerial") ~= manifest.serial or part:GetAttribute("Contents") ~= 0 then
			return
		end
		fields.puzzleId, fields.stepId, fields.solvedState = def.secret, req.id, true
	elseif req.source == "fixture.restore" then
		if part:GetAttribute("Operational") then
			return
		end
		local revision = tonumber(part:GetAttribute("Revision")) or 0
		fields.fixtureId, fields.priorRevision, fields.completedRevision =
			part:GetAttribute("Anchor"), revision, revision + 1
		part:SetAttribute("Operational", true)
		part:SetAttribute("Revision", revision + 1)
		part.Color = Color3.fromRGB(87, 151, 108)
		task.delay(60, function()
			if part.Parent then
				part:SetAttribute("Operational", false)
				part.Color = colors["fixture.restore"]
			end
		end)
	elseif req.source == "dialogue.choice_commit" then
		fields.speakerId, fields.speakerBinding = part:GetAttribute("Anchor"), part:GetAttribute("Anchor")
		fields.choiceId = part:GetAttribute("DialogueChoice")
	elseif req.source == "quest_item.acquire" or req.source == "gather.commit" then
		local id = req.anchorId
		custody[id] = { uid = uid, origin = id, label = req.label }
		fields.socketId, fields.itemUid, fields.accessState = id, uid, "authorized quest custody"
		fields.nodeId, fields.legalAccess, fields.itemId = id, true, id
	else
		return
	end
	local ok = services.QuestService:RecordAuthored(player, def.id, {
		characterId = player.UserId,
		questInstanceId = active.id,
		targetId = req.bindings.targetId,
		source = req.source,
		receiptId = uid,
		at = os.time(),
		fields = fields,
		verifiedConstraints = verified,
	})
	if ok then
		if req.handoff then
			custody[req.handoff.item] = nil
		end
		services.Notify:FireClient(player, if req.speakerBinding then def.dialogue.turnIn else req.label, "good")
	end
end

function Field.start(services: any)
	for _, def in Catalog.Quests do
		if
			supported(def)
			or def.objective.kind == "extract" and def.objective.requirements[1].source == "expedition.settle"
			or def.secret
				and (def.objective.requirements[1].source == "discovery.reveal" or def.objective.requirements[1].source == "puzzle.step_commit" and def.id ~= "HIDDEN.005")
		then
			services.QuestService:BindAuthored(def.id, {
				intake = function(_player, data)
					if def.secret then
						local puzzles = data.Progress.Puzzles
						return services.secretsEnabled
								and puzzles
								and puzzles[def.secret]
								and puzzles[def.secret].revealed == true
							or false
					end
					return not reputation[def.reward.progress] or services.reputationEnabled
				end,
				grant = function(player, data)
					Field.grant(player, data, def, services)
				end,
			})
		end
	end
	local function bind(instance: Instance)
		if not instance:IsA("BasePart") or not instance:IsDescendantOf(workspace) then
			return
		end
		local anchor = instance:GetAttribute("Anchor")
		local target = if typeof(anchor) == "string" then targets[anchor] else nil
		if not target then
			return
		end
		local req = target.req
		if target.def.id == "HIDDEN.005" then
			instance:SetAttribute("ManifestSerial", 17)
			for i = 1, 3 do
				local label = if i == 1 then "Full crate 17" elseif i == 2 then "Empty crate 31" else "Empty crate 17"
				local crate = Instance.new("Part")
				crate.Name, crate.Anchored, crate.Size = label, true, Vector3.new(3, 2, 3)
				crate.Position = instance.Position + Vector3.new(i * 5, 1, 7)
				crate:SetAttribute("CrateSerial", if i == 2 then 31 else 17)
				crate:SetAttribute("Contents", if i == 1 then 1 else 0)
				crate.Parent = instance
				local inspect =
					Prompts.create(crate, { actionText = "Compare manifest", objectText = label, maxDistance = 7 })
				inspect:SetAttribute("QuestId", target.def.id)
				inspect:SetAttribute("RequirementId", req.id)
				CollectionService:AddTag(inspect, "AuthoredQuestPrompt")
				Prompts.onTriggered(inspect, function(player)
					record(player, crate, target, services)
				end)
			end
		end
		instance.Color = colors[req.source] or Color3.fromRGB(148, 130, 100)
		instance.Size = if req.source == "survey.record" then Vector3.new(1, 4, 1) else Vector3.new(2, 1.5, 2)
		instance.Transparency = 0
		instance:SetAttribute("Observation", req.label)
		if target.def.objective.constraints.erasedSignatureCount then
			instance:SetAttribute("ErasedSignatures", target.def.objective.constraints.erasedSignatureCount)
		end
		if req.speakerBinding then
			instance:SetAttribute("DialogueChoice", req.bindings.choiceId)
		end
		local prompt = Prompts.create(instance, {
			actionText = if target.collect then "Collect parcel" else verbs[req.source] or "Read manifest",
			objectText = req.label,
			maxDistance = 9,
			holdDuration = if req.source == "fixture.restore" then 3 else 0.6,
		})
		prompt:SetAttribute("QuestId", target.def.id)
		prompt:SetAttribute("RequirementId", req.id)
		CollectionService:AddTag(prompt, "AuthoredQuestPrompt")
		Prompts.onTriggered(prompt, function(player)
			record(player, instance, target, services)
		end)
	end
	CollectionService:GetInstanceAddedSignal(Tags.Anchor):Connect(bind)
	for _, part in CollectionService:GetTagged(Tags.Anchor) do
		bind(part)
	end
end
return table.freeze(Field)
