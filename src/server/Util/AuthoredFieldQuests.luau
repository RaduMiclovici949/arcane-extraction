--!strict
-- Physical quest objectives. The active instance owns quest-only parcels and samples.
local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Tags = require(Shared.Util.MapTags)
local Text = require(Shared.Util.Text)
local ItemTemplates = require(Shared.Config.Items)
local PlayerConfig = require(Shared.Config.Player)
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
	["job.claim"] = "Claim work order",
	["watch.qualify"] = "Qualify for the Watch",
	["equipment.compare"] = "Compare training armor",
	["marker.place"] = "Mark exit",
	["marker.clear"] = "Clear exit marker",
	["loadout.equip"] = "Equip free kit",
	["order.settle"] = "Review buyer terms",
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
-- FINAL_BALANCE FB.29: completing the tutorial grants 200 XP once. The
-- authored tutorial is 8 quests (TUTORIAL.001-008), each claimed once per
-- character, so each pays an equal share (0.46 mapping; Lune-tested).
Field.TUTORIAL_XP = 200
Field.TUTORIAL_QUESTS = 8

function Field.reward(def: any): any
	local tier = ({ H = 1, S = 2, M = 3, A = 4 } :: { [string]: number })[def.region] or 1
	local effort = #def.objective.requirements
	return {
		gold = tier * (30 + 15 * effort),
		xp = if def.category == "tutorial"
			then Field.TUTORIAL_XP // Field.TUTORIAL_QUESTS
			else tier * (25 + 10 * effort),
		reputation = reputation[def.reward.progress],
		points = tier + effort,
	}
end

local function supported(def: any): boolean
	if def.service.fallbackProviderId == nil then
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
			and not (def.id == "MERCHANT.020" and (k == "sampleRegions" or k == "recipient"))
			and not (def.id == "MAIN.014" and (k == "sameCycle" or k == "distinctCycleEndpoints"))
			and not (def.id == "CONTRACT.009" and k == "window")
			and not (def.id == "MERCHANT.001" and (k == "order" or k == "requiresBuyerReceipt"))
			and not (def.id == "MERCHANT.010" and k == "completion")
			and not (def.id == "TUTORIAL.005" and (k == "sameMarker" or k == "ordered"))
			and not (def.id == "TUTORIAL.007" and (k == "preset" or k == "source" or k == "eligibleOnly"))
			and not (def.id == "WATCH.001" and (k == "speaker" or k == "qualification"))
			and not (def.id == "WATCH.006" and k == "permission")
			and not (def.id == "HAND.002" and (k == "permission" or k == "occupancy"))
			and not (def.id == "CONTRACT.030" and (k == "sameReport" or k == "reportRevision"))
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
					targets[branch.targetAnchor] = { def = def, req = req, collect = false, branch = branch }
					if branch.path == "legal" then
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
				if def.id == "MERCHANT.001" then
					targets[req.anchorId] = { def = def, req = req, collect = false, authorize = true }
				end
			end
		end
	end
end

function Field.grant(player: Player, data: any, def: any, services: any)
	local amount = Field.reward(def)
	local reward = def.reward
	if def.id == "TUTORIAL.002" then
		local uid = data.Quests.Authored[def.id].trainingBundle
		services.InventoryService:Unpack(player, uid)
		services.InventoryService:TakeFromStash(player, uid)
	end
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
	if not active or active.characterId ~= player.UserId then
		return
	end
	local now = os.time()
	if def.id == "MAIN.014" and active.tideCycle ~= math.floor(now / 180) then
		active.tideCycle = math.floor(now / 180)
		table.clear(active.matched)
		table.clear(active.receipts)
		if services.QuestService.RefreshAuthored then
			services.QuestService:RefreshAuthored(player)
		end
	end
	if active.matched[req.id] then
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
		services.RaidService:IsPolice(player)
		and def.id ~= "WATCH.006"
		and (req.source == "quest_item.acquire" or req.source == "gather.commit")
	then
		return
	end
	local constraints = def.objective.constraints
	local verified: { [string]: boolean } = {}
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
		elseif def.id == "TUTORIAL.005" then
			verified[key] = req.source == "marker.place"
				or active.markerReceipt ~= nil and player:GetAttribute("QuestExitMarker") ~= nil
		elseif def.id == "TUTORIAL.007" then
			verified[key] = not services.RaidService:IsInRun(player)
		elseif def.id == "WATCH.001" then
			verified[key] = def.service.primary == "T.N6"
				and data.Level >= 20
				and data.Quests.Done["TUTORIAL.001"] ~= nil
		elseif def.id == "WATCH.006" then
			verified[key] = active.warrant == req.anchorId and services.RaidService:IsPolice(player)
		elseif def.id == "HAND.002" then
			if key == "permission" then
				local building = services.BreakInService and services.BreakInService:GetBuildingOf(part)
				verified[key] = building ~= nil
					and services.BreakInService:IsOpen(building)
					and services.StateService
					and services.StateService:IsRed(player)
			else
				verified[key] = true
				for _, actor in CollectionService:GetTagged(Tags.Npc) do
					if
						actor:IsA("Model")
						and actor:GetAttribute("NpcId") == "H.N01"
						and actor.PrimaryPart
						and (actor.PrimaryPart.Position - part.Position).Magnitude < 21
					then
						verified[key] = false
						break
					end
				end
			end
		elseif def.id == "MERCHANT.001" or def.id == "MERCHANT.010" then
			verified[key] = not services.RaidService:IsPolice(player)
		elseif def.id == "CONTRACT.009" then
			verified[key] = now % 120 < 75
		elseif def.id == "CONTRACT.030" then
			verified[key] = active.expiresAt ~= nil and now < active.expiresAt and active.targets[req.anchorId] == true
		elseif def.id == "MAIN.014" then
			local ebb = req.id == "MAIN.014.V1"
			verified[key] = if ebb then now % 180 < 75 else now % 180 >= 105
		elseif def.id == "MERCHANT.020" then
			verified[key] = req.handoff ~= nil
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
					Text.format(
						"AuthoredFieldQuests.NextEclipseInMinutes",
						{ value = tostring(math.max(0, math.ceil((eclipse.startsAt - now) / 60))) }
					),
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
			services.Notify:FireClient(
				player,
				Text.format("AuthoredFieldQuests.AuthorityRecorded", { method = branch.method }),
				"info"
			)
			return
		end
		if branch.path == "alternative" then
			if branch.id == "pip_deposition" then
				if not data.Quests.Done["HAND.001"] then
					return
				end
				authorization = custody.pipDeposition
				if not authorization then
					services.Notify:FireClient(
						player,
						Text.get("AuthoredFieldQuests.RequestTheConfidentialDeposition"),
						"info"
					)
					return
				end
			elseif branch.id == "cloister_copy" then
				local fragments = custody.cloisterFragments
				if not fragments or not fragments[1] or not fragments[2] then
					services.Notify:FireClient(player, Text.get("AuthoredFieldQuests.FindBothMarkedCloister"), "info")
					return
				end
				authorization = { uid = uid }
			else
				local building = services.BreakInService and services.BreakInService:GetBuildingOf(part)
				if
					not building
					or not services.BreakInService:IsOpen(building)
					or not services.StateService:IsRed(player)
				then
					return
				end
				if branch.id == "hand_tunnel" and not data.Quests.Done["HAND.001"] then
					return
				end
				authorization = { uid = uid }
			end
		elseif not authorization or authorization.origin ~= req.anchorId then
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
			services.Notify:FireClient(
				player,
				Text.format("AuthoredFieldQuests.CollectedUseTheMarked", { input = input }),
				"info"
			)
			return
		end
		local output = services.CraftingService:FinishFieldRecipe(active, req, input)
		if not output then
			services.Notify:FireClient(
				player,
				Text.format("AuthoredFieldQuests.FetchForThisJob", { input = input }),
				"info"
			)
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
	elseif def.id == "MERCHANT.020" and target.collect then
		local ordinal = tonumber(string.match(req.id, "(%d+)$")) or 0
		local regions = constraints.sampleRegions
		local region = regions[ordinal]
		if not region or custody[req.handoff.item] then
			return
		end
		local sample = services.InventoryService:TakeFromBagWhere(player, function(template)
			return template.id == region .. ".I4" or template.id == region .. ".I1"
		end)
		if not sample then
			services.Notify:FireClient(player, Text.get("AuthoredFieldQuests.BringTheMatchingRegional"), "info")
			return
		end
		custody[req.handoff.item] = { uid = sample.uid, origin = req.handoff.item, label = req.label }
		services.Notify:FireClient(player, Text.get("AuthoredFieldQuests.SampleLoggedSubmitIt"), "good")
		return
	elseif def.id == "MERCHANT.001" and target.authorize then
		if not custody.buyerOrder then
			custody.buyerOrder = { receipt = uid, template = "bread" }
			services.Notify:FireClient(player, Text.get("AuthoredFieldQuests.TheBuyerHasSigned"), "info")
		end
		return
	elseif def.id == "MERCHANT.010" then
		if not custody.buyerOrder then
			custody.buyerOrder = { id = uid, revision = 1, item = "S.I1" }
			services.Notify:FireClient(player, Text.get("AuthoredFieldQuests.TheOriginalOrderIs"), "info")
			return
		end
		local order = custody.buyerOrder
		if order.revision == 1 then
			order.item, order.revision, order.approval = "S.I4", 2, uid
			services.Notify:FireClient(player, Text.get("AuthoredFieldQuests.TheBuyerHasApproved"), "info")
			return
		end
		local sample = services.InventoryService:TakeFromBagWhere(player, function(template)
			return template.id == order.item
		end)
		if not sample then
			return
		end
		fields.orderId, fields.buyerApprovalRevision = order.id, tostring(order.revision) .. ":" .. order.approval
	elseif req.source == "equipment.compare" then
		local inventory = services.InventoryService
		local equipped = inventory:GetEquipped(player)
		local armor = equipped and equipped.Armor and ItemTemplates[equipped.Armor.id]
		if not armor or services.RaidService:IsInRun(player) then
			return
		end
		if not custody.comparison or custody.comparison.armor ~= armor.id then
			local speed = PlayerConfig.BaseWalkSpeed * services.GearService:Get(player, "walkSpeed")
			custody.comparison = { armor = armor.id, snapshot = uid }
			services.Notify:FireClient(
				player,
				Text.format("AuthoredFieldQuests.PlatesMovementVsUnmodified", {
					displayName = armor.displayName,
					value = tostring(armor.plates or 0),
					format = string.format("%.1f", speed),
					BaseWalkSpeed = PlayerConfig.BaseWalkSpeed,
				}),
				"info"
			)
			return
		end
		fields.equipmentId, fields.derivedStatSnapshotId, fields.acknowledgedMovement =
			armor.id, custody.comparison.snapshot, true
	elseif req.source == "marker.place" then
		local marker: BasePart?
		for _, station in CollectionService:GetTagged(Tags.Station) do
			if
				station:IsA("BasePart")
				and station:IsDescendantOf(workspace)
				and station:GetAttribute("Station") == "TravelNeighborhood"
			then
				marker = station
				break
			end
		end
		if not marker then
			return
		end
		player:SetAttribute("QuestExitMarker", marker.Position)
		active.markerReceipt = uid
		fields.priorReceiptId = uid
	elseif req.source == "marker.clear" then
		if not active.receipts[active.markerReceipt] then
			return
		end
		player:SetAttribute("QuestExitMarker", nil)
		fields.priorReceiptId = active.markerReceipt
	elseif req.source == "loadout.equip" then
		local items = services.InventoryService:EquipTutorialKit(player)
		if not items then
			services.Notify:FireClient(player, Text.get("AuthoredFieldQuests.MakeRoomForThe"), "info")
			return
		end
		fields.presetId, fields.equippedUids, fields.eligible = "StarterKit", items, true
	elseif req.source == "watch.qualify" then
		if data.Quests.WatchLicense then
			fields.qualificationReceiptId = data.Quests.WatchLicense
		else
			data.Quests.WatchLicense = uid
			fields.qualificationReceiptId = uid
		end
		fields.roleId = "Police"
	elseif target.collect then
		if def.id == "MERCHANT.001" and not custody.buyerOrder then
			services.Notify:FireClient(player, Text.get("AuthoredFieldQuests.GetTheBuyersSigned"), "info")
			return
		end
		if not custody[req.handoff.item] then
			custody[req.handoff.item] = { uid = uid, origin = part:GetAttribute("Anchor"), label = req.label }
			services.Notify:FireClient(
				player,
				Text.format("AuthoredFieldQuests.CollectedTakeItTo", { label = req.label }),
				"good"
			)
		end
		return
	elseif req.source == "handoff.commit" then
		local item = custody[req.handoff.item]
		if not item or item.origin ~= req.handoff.item then
			services.Notify:FireClient(player, Text.get("AuthoredFieldQuests.CollectTheAssignedParcel"), "info")
			return
		end
		fields.itemUid, fields.provenance =
			item.uid, if def.id == "MERCHANT.001" then custody.buyerOrder.receipt else item.origin
		fields.recipientId = part:GetAttribute("Anchor")
		fields.itemBinding, fields.recipientBinding = item.origin, fields.recipientId
	elseif req.source == "survey.record" then
		fields.surveyPointId, fields.observationState = part:GetAttribute("Anchor"), part:GetAttribute("Observation")
	elseif req.source == "inspection.confirm" then
		fields.recordId, fields.observedState = part:GetAttribute("Anchor"), part:GetAttribute("Observation")
		if def.id == "MERCHANT.015" then
			custody.workOrder = custody.workOrder or { job = HttpService:GenerateGUID(false), review = uid }
		end
	elseif req.source == "job.claim" then
		local work = custody.workOrder
		if not work or not active.receipts[work.review] then
			return
		end
		fields.priorReceiptId = work.review
	elseif def.id == "HIDDEN.005" then
		local manifest = custody[req.id]
		if not manifest then
			if part:GetAttribute("ManifestSerial") then
				custody[req.id] = { serial = part:GetAttribute("ManifestSerial"), uid = uid }
				services.Notify:FireClient(player, Text.get("AuthoredFieldQuests.CancelledManifest17Find"), "info")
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
		fields.socketId, fields.itemUid, fields.accessState =
			id, uid, if def.id == "HAND.002" then "intrusion" else "authorized quest custody"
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
				or def.id == "HAND.009"
				or def.id == "TUTORIAL.001"
				or def.id == "TUTORIAL.002"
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
					if
						(def.id == "CONTRACT.029" or def.id == "CONTRACT.026" or def.id == "HAND.009")
						and not services.eventsEnabled
					then
						return false
					end
					if def.objective.kind == "defeat" and not services.encountersEnabled then
						return false
					end
					if def.id == "WATCH.001" and (data.Level < 20 or not data.Quests.Done["TUTORIAL.001"]) then
						return false
					end
					if def.id == "HAND.002" and not services.occupancyEnabled then
						return false
					end
					if def.category == "hand" and def.id ~= "HAND.001" and not data.Quests.Done["HAND.001"] then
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
		if target.branch and target.branch.id == "cloister_copy" then
			for i = 1, 2 do
				local fragment = Instance.new("Part")
				fragment.Name, fragment.Anchored, fragment.Size = "Cloister fragment " .. i, true, Vector3.new(2, 1, 2)
				fragment.Position = instance.Position + Vector3.new(if i == 1 then 9 else -9, 1, 9)
				fragment.Parent = instance
				local prompt = Prompts.create(
					fragment,
					{ actionText = "Record fragment", objectText = fragment.Name, maxDistance = 6, holdDuration = 0.6 }
				)
				prompt:SetAttribute("QuestId", target.def.id)
				prompt:SetAttribute("RequirementId", req.id)
				CollectionService:AddTag(prompt, "AuthoredQuestPrompt")
				Prompts.onTriggered(prompt, function(player)
					local data = services.DataService:GetData(player)
					local active = data and data.Quests.Authored and data.Quests.Authored[target.def.id]
					if not active or active.matched[req.id] then
						return
					end
					active.custody = active.custody or {}
					active.custody.cloisterFragments = active.custody.cloisterFragments or {}
					active.custody.cloisterFragments[i] = true
					services.Notify:FireClient(
						player,
						Text.format("AuthoredFieldQuests.Recorded", { Name = fragment.Name }),
						"good"
					)
				end)
			end
		end
		if target.def.id == "HAND.002" then
			for _, building in CollectionService:GetTagged(Tags.Building) do
				if building:IsA("Model") and building:GetAttribute("BuildingType") == "MayorsHouse" then
					local door = building:FindFirstChild("Door")
					if door and door:IsA("BasePart") then
						local inside = building:GetPivot().Position
						instance.Position = Vector3.new(inside.X, door.Position.Y - 1, inside.Z)
						instance.Parent = building
					end
					break
				end
			end
		end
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
				elseif target.authorize then "Request buyer order"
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
	local function registerContact(instance: Instance)
		if not instance:IsA("Model") or instance:GetAttribute("NpcId") ~= "H.N03" or not instance.PrimaryPart then
			return
		end
		local prompt = Prompts.create(instance.PrimaryPart, {
			actionText = "Request deposition",
			objectText = "Pip",
			maxDistance = 8,
			holdDuration = 1,
			keyCode = Enum.KeyCode.F,
		})
		prompt:SetAttribute("QuestId", "MAIN.011")
		prompt:SetAttribute("RequirementId", "MAIN.011.V1")
		CollectionService:AddTag(prompt, "AuthoredQuestPrompt")
		Prompts.onTriggered(prompt, function(player)
			local data = services.DataService:GetData(player)
			local active = data and data.Quests.Authored and data.Quests.Authored["MAIN.011"]
			if
				not active
				or active.matched["MAIN.011.V1"]
				or not data.Quests.Done["HAND.001"]
				or instance:GetAttribute("Activity") ~= "work"
			then
				return
			end
			active.custody = active.custody or {}
			active.custody.pipDeposition = active.custody.pipDeposition or { uid = HttpService:GenerateGUID(false) }
			services.Notify:FireClient(player, Text.get("AuthoredFieldQuests.DepositionAuthorizedTakeIt"), "good")
		end)
	end
	CollectionService:GetInstanceAddedSignal(Tags.Npc):Connect(registerContact)
	for _, actor in CollectionService:GetTagged(Tags.Npc) do
		registerContact(actor)
	end
	CollectionService:GetInstanceAddedSignal(Tags.Anchor):Connect(bind)
	for _, part in CollectionService:GetTagged(Tags.Anchor) do
		bind(part)
	end
end
return table.freeze(Field)
