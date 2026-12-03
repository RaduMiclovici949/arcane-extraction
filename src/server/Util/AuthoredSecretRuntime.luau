--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Tags = require(Shared.Util.MapTags)
local Text = require(Shared.Util.Text)
local Catalog = require(script.Parent.AuthoredCatalog)
local Puzzles = require(script.Parent.SecretPuzzles)
local Prompts = require(script.Parent.Prompts)
local Build = require(script.Parent.Build)
local Secrets = {}
local bySite: { [string]: { any } } = {}
for id, stages in Puzzles.layouts do
	local def = assert(Catalog.Secrets[id], "Missing secret definition " .. id)
	for index, spec in stages do
		local site = spec.site or def.at
		bySite[site] = bySite[site] or {}
		table.insert(bySite[site], { def = def, step = index, spec = spec })
	end
end
for _, rows in bySite do
	table.sort(rows, function(a, b)
		return a.def.id < b.def.id or a.def.id == b.def.id and a.step < b.step
	end)
end

local function progress(player: Player, data: any, id: string, step: number, services: any)
	for questId, active in data.Quests.Authored or {} do
		local quest = Catalog.Quests[questId]
		if not quest or quest.secret ~= id then
			continue
		end
		for i, req in quest.objective.requirements do
			local discovery = req.source == "discovery.reveal" and step == 3
			local puzzle = req.source == "puzzle.step_commit" and step == 2 and questId ~= "HIDDEN.005"
			if not active.matched[req.id] and (puzzle or discovery) then
				services.QuestService:RecordAuthored(player, questId, {
					characterId = player.UserId,
					questInstanceId = active.id,
					targetId = req.bindings.targetId,
					source = req.source,
					receiptId = HttpService:GenerateGUID(false),
					at = os.time(),
					verifiedConstraints = { discoveryId = true, revealRequired = true },
					fields = {
						discoveryId = id,
						revealState = "discovered",
						puzzleId = id,
						stepId = id .. ".step." .. step .. "." .. i,
						solvedState = true,
					},
				})
			end
		end
	end
end

local function grant(player: Player, def: any, services: any): boolean
	local claim = services.ReceiptService:Claim(player, "discovery:" .. def.id, "Secret", function(data: any)
		data.Quests.ItemClaims = data.Quests.ItemClaims or {}
		if not data.Quests.ItemClaims[def.claim.key] then
			local item = assert(services.InventoryService:CreateItem(def.reward))
			assert(services.InventoryService:AddToStash(player, item, true))
			data.Quests.ItemClaims[def.claim.key] = true
		end
		data.Grimoire[def.reward] = true -- Catalogued (0.46 M9.7: an upgrade, never a downgrade)
		if not data.Progress.Atlas[def.id] then
			assert(services.AchievementService:Discover(player, def.id))
		end
	end)
	return claim == "committed" or claim == "duplicate"
end

local function use(player: Player, row: any, control: number, services: any)
	local data = services.DataService:GetData(player)
	if not data or not services.RaidService:IsInRun(player) then
		return
	end
	local def = row.def
	data.Progress.Puzzles = data.Progress.Puzzles or {}
	local all = data.Progress.Puzzles
	local state = all[def.id] or { step = 1 }
	all[def.id] = state
	local phaseKey = "Puzzle_" .. string.gsub(def.id, "%.", "_")
	if state.step == 4 and row.step == 1 then
		state.step, state.sequence, state.inputs, state.token = 1, nil, nil, nil
	end
	if state.step ~= row.step then
		return
	end
	local finished, message = Puzzles.input(state, def.id, row.step, control, os.time() % 120 < 60)
	if finished and row.step == 3 and not grant(player, def, services) then
		-- A rejected receipt may have restored the entire profile tree.
		-- D11: keep only what was already saved; a failed grant must not mark
		-- the secret revealed (that alone opens hidden-quest intake)
		local restored = services.DataService:GetData(player)
		if restored and restored.Progress then
			restored.Progress.Puzzles = restored.Progress.Puzzles or {}
			local prior = restored.Progress.Puzzles[def.id]
			restored.Progress.Puzzles[def.id] =
				{ step = 1, revealed = if type(prior) == "table" and prior.revealed == true then true else nil }
		end
		player:SetAttribute(phaseKey, 1)
		services.Notify:FireClient(player, Text.get("AuthoredSecretRuntime.TheDiscoveryCouldNot"), "bad")
		return
	end
	if finished then
		state.revealed = true
		player:SetAttribute(phaseKey, state.step)
		progress(player, data, def.id, row.step, services)
		if row.step < 3 then
			message ..= " " .. def.steps[row.step + 1]
			local nextStage = Puzzles.layouts[def.id][row.step + 1]
			if nextStage.clue then
				message ..= " " .. nextStage.clue
			end
		else
			message = def.name .. " recorded in your Atlas."
		end
	elseif row.spec.clue and not state.revealed then
		message ..= " " .. row.spec.clue
	end
	services.Notify:FireClient(player, message, if finished then "good" else "info")
end

local verbs: { [string]: string } = {
	read = "Read",
	inspect = "Examine",
	sequence = "Activate",
	fit = "Match",
	take = "Collect",
	give = "Place marked item",
	dials = "Adjust",
	enter = "Explore",
}
function Secrets.start(services: any)
	services.DataService:OnLoaded(function(player: Player, data: any)
		for id, state in data.Progress.Puzzles or {} do
			player:SetAttribute("Puzzle_" .. string.gsub(id, "%.", "_"), state.step)
		end
	end)
	local function register(instance: Instance)
		if not instance:IsA("BasePart") or not instance:IsDescendantOf(workspace) then
			return
		end
		local site = instance:GetAttribute("AuthoredSiteId")
		if typeof(site) ~= "string" or instance:GetAttribute("Anchor") ~= site .. ".route" then
			return
		end
		local rows = bySite[site]
		if not rows then
			return
		end
		for index, row in rows do
			local spec = row.spec
			local controls = table.clone(spec.controls)
			if spec.kind == "dials" then
				table.insert(controls, "Check alignment")
			end
			for i, label in controls do
				local position = instance.Position + Vector3.new(-49 + i * 6, 1.4, -54 + index * 6)
				local part = Build.part(
					instance,
					label,
					if spec.kind == "enter" then Vector3.new(6, 0.5, 6) else Vector3.new(2.5, 2, 2.5),
					CFrame.new(position),
					if spec.kind == "dials" then Color3.fromRGB(153, 129, 69) else Color3.fromRGB(115, 133, 131)
				)
				part.CanCollide = false
				local prompt = Prompts.create(part, {
					actionText = if i > #spec.controls then "Test" else verbs[spec.kind],
					objectText = label,
					maxDistance = 7,
					holdDuration = 0.45,
				})
				prompt:SetAttribute("PuzzleKey", "Puzzle_" .. string.gsub(row.def.id, "%.", "_"))
				prompt:SetAttribute("PuzzleStage", row.step)
				CollectionService:AddTag(prompt, "SecretPuzzleControl")
				Prompts.onTriggered(prompt, function(player)
					use(player, row, i, services)
				end)
			end
		end
	end
	CollectionService:GetInstanceAddedSignal(Tags.Anchor):Connect(register)
	for _, marker in CollectionService:GetTagged(Tags.Anchor) do
		register(marker)
	end
end
return table.freeze(Secrets)
