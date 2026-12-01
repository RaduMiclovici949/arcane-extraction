--!strict
-- Physical quest objectives. The active instance owns quest-only parcels and samples.
local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Tags = require(Shared.Util.MapTags)
local Catalog = require(script.Parent.AuthoredCatalog)
local Prompts = require(script.Parent.Prompts)
local WorldClock = require(Shared.Util.WorldClock)
local Escort = require(script.Parent.QuestEscort)
local Field = {}
local ingredients: { [string]: string } = {
	["SIDE.007"] = "chapel wax",
	["SIDE.014"] = "waxed cloth",
	["SIDE.029"] = "axle sleeve blank",
	["SIDE.035"] = "tinted harbor glass",
	["SIDE.045"] = "insulating lens cloth",
	["SIDE.056"] = "folio paper",
	["SIDE.065"] = "ceramic test blank",
	["SIDE.075"] = "anchor brass",
	["TUTORIAL.004"] = "lesson herbs",
	["HAND.012"] = "practice wax",
	["MERCHANT.002"] = "clean reed tips",
	["MERCHANT.003"] = "travel cloth",
	["MERCHANT.007"] = "gasket stock",
	["MERCHANT.009"] = "bridge glass",
	["MERCHANT.011"] = "frostproof binding",
	["MERCHANT.012"] = "frost ink",
	["MERCHANT.016"] = "anchor brass",
	["MERCHANT.019"] = "crown ceramic",
	["CONTRACT.010"] = "seal ring blank",
	["CONTRACT.021"] = "foundry blank",
	["CONTRACT.028"] = "maintenance stock",
}
local routeEnds: { [string]: BasePart? } = {}
local verbs: { [string]: string } = {
	["inspection.confirm"] = "Inspect",
	["craft.complete"] = "Craft",
	["escort.arrive"] = "Start escort",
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
	if def.service.fallbackProviderId == nil then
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
			and not (def.id == "SIDE.016" and k == "arrival")
			and not (def.id == "SIDE.022" and k == "window")
			and not (def.id == "SIDE.044" and k == "access")
			and not (def.id == "SIDE.079" and (k == "scheduleId" or k == "window"))
			and not (def.id == "MAIN.040" and (k == "recipient" or k == "item"))
			and not (def.id == "MERCHANT.017" and k == "requiresProvenance")
		then
			return false
		end
	end
	for _, req in def.objective.requirements do
		if req.source == "quest_branch.commit" then
			continue
		end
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

type Target = { def: any, req: any, collect: boolean, branch: any?, authorize: boolean? }
local targets: { [string]: Target } = {}
for _, def in Catalog.Quests do
	if supported(def) then
		for _, req in def.objective.requirements do
			if req.source == "quest_branch.commit" then
				for _, branch in def.branches do
					if branch.path == "legal" then
						targets[branch.targetAnchor] = { def = def, req = req, collect = false, branch = branch }
						targets[req.anchorId] =
							{ def = def, req = req, collect = false, branch = branch, authorize = true }
					end
				end
				continue
			end
			local primary = if req.handoff
				then req.handoff.recipient
				elseif req.route then req.route.start
				else req.speakerBinding or req.anchorId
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
		local claimKey = if def["repeat"] then data.Quests.Authored[def.id].id else reward.itemClaimKey
		if not data.Quests.ItemClaims[claimKey] then
			local item = assert(services.InventoryService:CreateItem(reward.item), "Unknown quest reward")
			assert(services.InventoryService:AddToStash(player, item, true), "Quest item delivery failed")
			data.Quests.ItemClaims[claimKey] = true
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
	local now = os.time()
	local eclipse = WorldClock.eclipse(now)
	for key, value in constraints do
		if key == "erasedSignatureCount" then
			verified[key] = part:GetAttribute("ErasedSignatures") == value
		elseif key == "discoveryId" or key == "revealRequired" then
			verified[key] = data.Progress.Puzzles
				and data.Progress.Puzzles[def.secret]
				and data.Progress.Puzzles[def.secret].revealed == true
		elseif key == "arrival" and req.route then
			verified[key] = routeEnds[req.route.arrival] ~= nil
		elseif def.id == "SIDE.022" and key == "window" then
			verified[key] = now % 120 < 60
		elseif def.id == "SIDE.044" and key == "access" then
			verified[key] = part:GetAttribute("BoundarySurvey") == true
		elseif def.id == "MAIN.040" then
			verified[key] = data.Quests.Done["MAIN.039"] ~= nil
		elseif def.id == "MERCHANT.017" then
			verified[key] = target.collect or active.custody and active.custody[req.handoff.item] ~= nil
		elseif def.id == "SIDE.079" then
			verified[key] = eclipse.open and data.Quests.EclipseClue ~= nil
		elseif key == "minimumWizardLevel" then
			verified[key] = data.Level >= value
		elseif key == "minimumAscensionRank" then
			verified[key] = data.Ascension.Rank >= value
		end
		if not verified[key] then
			if def.id == "SIDE.079" then
				services.Notify:FireClient(
					player,
					"Next eclipse in " .. tostring(math.max(0, math.ceil((eclipse.startsAt - now) / 60))) .. " minutes.",
					"info"
				)
			end
			return
		end
	end
	active.custody = active.custody or {}
	local custody = active.custody
	local uid = HttpService:GenerateGUID(false)
	local fields: { [string]: any } = {}
	if target.branch then
		local branch = target.branch
		local authorization = custody[branch.id]
		if target.authorize then
			custody[branch.id] = { uid = uid, origin = req.anchorId }
			services.Notify:FireClient(player, "Authority recorded. " .. branch.method .. ".", "info")
			return
		end
		if not authorization or authorization.origin ~= req.anchorId then
			return
		end
		fields.branchId, fields.authorizationReceiptId, fields.convergenceId =
			branch.id, authorization.uid, branch.convergesTo
	elseif req.source == "craft.complete" then
		local input = ingredients[def.id]
		if not input then
			return
		end
		if part:GetAttribute("Ingredient") == input then
			local key = req.id .. ".material"
			custody[key] = custody[key] or { recipe = req.recipeBinding, label = input, uid = uid }
			services.Notify:FireClient(player, "Collected " .. input .. ". Use the marked workbench.", "info")
			return
		end
		local output = services.CraftingService:FinishFieldRecipe(active, req, input)
		if not output then
			services.Notify:FireClient(player, "Fetch " .. input .. " for this job.", "info")
			return
		end
		fields.recipeId, fields.jobId, fields.outputUid = output.recipe, output.job, output.uid
	elseif req.route then
		local arrival = routeEnds[req.route.arrival]
		if not arrival then
			return
		end
		Escort.start(player, active.id, req, part, arrival, function()
			return services.QuestService:AuthoredInstanceId(player, def.id) == active.id
		end, function()
			services.QuestService:RecordAuthored(player, def.id, {
				characterId = player.UserId,
				questInstanceId = active.id,
				targetId = req.anchorId,
				receiptId = uid,
				at = os.time(),
				source = req.source,
				verifiedConstraints = verified,
				fields = {
					actorBinding = req.route.actor,
					startBinding = req.route.start,
					arrivalBinding = req.route.arrival,
					actorId = req.route.actor,
					startId = part:GetAttribute("Anchor"),
					arrivalId = arrival:GetAttribute("Anchor"),
					escortOutcome = "arrived",
				},
			})
		end)
		return
	elseif target.collect then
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
		if def.id == "SIDE.079" then
			fields.scheduleId, fields.windowId, fields.committedAt = "A.eclipse", eclipse.id, now
		end
	else
		return
	end
	local ok = services.QuestService:RecordAuthored(player, def.id, {
		characterId = player.UserId,
		questInstanceId = active.id,
		targetId = if target.branch then target.branch.targetAnchor else req.bindings.targetId,
		authorizedBranch = target.branch ~= nil,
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
			(not def["repeat"] or services.contractsEnabled)
			and (
				supported(def)
				or def.objective.kind == "extract" and def.objective.requirements[1].source == "expedition.settle"
				or def.objective.requirements[1].encounterId and (Catalog.Bosses[def.objective.requirements[1].encounterId] or Catalog.QuestEncounters[def.objective.requirements[1].encounterId] or Catalog.Enemies[def.objective.requirements[1].encounterId])
				or def.id == "CONTRACT.029"
				or def.id == "CONTRACT.026"
				or def.secret
					and (def.objective.requirements[1].source == "discovery.reveal" or def.objective.requirements[1].source == "puzzle.step_commit" and def.id ~= "HIDDEN.005")
			)
		then
			services.QuestService:BindAuthored(def.id, {
				offer = function()
					return (def.objective.kind ~= "defeat" or services.encountersEnabled)
						and ((def.id ~= "CONTRACT.029" and def.id ~= "CONTRACT.026") or services.eventsEnabled)
				end,
				intake = function(_player, data)
					if (def.id == "CONTRACT.029" or def.id == "CONTRACT.026") and not services.eventsEnabled then
						return false
					end
					if def.objective.kind == "defeat" and not services.encountersEnabled then
						return false
					end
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
		if typeof(anchor) == "string" and string.sub(anchor, -8) == ".arrival" then
			routeEnds[anchor] = instance
			instance.Position += Vector3.new(0, 0, 26)
			instance.Transparency = 0.35
			instance.Color = Color3.fromRGB(110, 173, 139)
		end
		local target = if typeof(anchor) == "string" then targets[anchor] else nil
		if not target then
			return
		end
		local req = target.req
		if target.def.id == "SIDE.044" then
			instance:SetAttribute("BoundarySurvey", true)
		end
		if req.source == "craft.complete" then
			local label = assert(ingredients[target.def.id], "Missing field recipe ingredient")
			local tray = Instance.new("Part")
			tray.Anchored, tray.Name, tray.Size = true, label, Vector3.new(3, 1, 2)
			tray.Position = instance.Position + Vector3.new(0, 1, 9)
			tray:SetAttribute("Ingredient", label)
			tray.Parent = instance
			local pick = Prompts.create(
				tray,
				{ actionText = "Collect ingredient", objectText = label, maxDistance = 6, holdDuration = 0.6 }
			)
			pick:SetAttribute("QuestId", target.def.id)
			pick:SetAttribute("RequirementId", req.id)
			CollectionService:AddTag(pick, "AuthoredQuestPrompt")
			Prompts.onTriggered(pick, function(player)
				record(player, tray, target, services)
			end)
		end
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
			actionText = if target.branch
				then (if target.authorize then "Request authorization" else target.branch.method)
				elseif target.collect then "Collect parcel"
				else verbs[req.source] or "Read manifest",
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
