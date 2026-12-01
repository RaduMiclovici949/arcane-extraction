--!strict
local HttpService = game:GetService("HttpService")
local Catalog = require(script.Parent.AuthoredCatalog)
local Contribution = require(script.Parent.Contribution)
local Crime = require(script.Parent.CrimePolicy)
local Prompts = require(script.Parent.Prompts)
local Build = require(script.Parent.Build)
local MovementGuard = require(script.Parent.MovementGuard)
local FieldEvents = {}
local activities: { [string]: any } = {}
local kills: { [Humanoid]: (Player) -> () } = {}
function FieldEvents.killed(h: Humanoid, killer: Player?)
	local handler = kills[h]
	if handler and killer then
		kills[h] = nil
		handler(killer)
	end
end

function FieldEvents.start(event: any, variant: any, instance: any, center: Vector3, services: any)
	if activities[instance.id] or os.time() >= instance.endsAt then
		return
	end
	local guid = HttpService:GenerateGUID(false)
	local gate = services.extraction:EventWindow(variant, guid, instance.endsAt)
	local folder = Instance.new("Folder")
	folder.Name = variant.name
	folder:SetAttribute("ActivityId", event.id)
	folder:SetAttribute("ActivityGuid", guid)
	folder:SetAttribute("District", variant.district)
	folder:SetAttribute("Objective", event.objective)
	folder:SetAttribute("VariantAction", variant.mechanic)
	folder:SetAttribute("EndsAt", instance.endsAt)
	local root = workspace:FindFirstChild("AuthoredEvents")
	if not root then
		local f = Instance.new("Folder")
		f.Name = "AuthoredEvents"
		f.Parent = workspace
		root = f
	end
	folder.Parent = root
	activities[instance.id] = folder
	local ledger = Contribution.new(guid)
	local pool: string? = nil
	for _, p in Catalog.Regions[variant.region].lootPools do
		if p.id == variant.reward then
			pool = p.localItem
		end
	end
	local function live()
		return folder.Parent ~= nil and os.time() < instance.endsAt
	end
	local npcs: { Model } = {}
	local targets: { Humanoid } = {}
	local function close()
		if not folder.Parent then
			return
		end
		gate(false)
		for _, h in targets do
			kills[h] = nil
		end
		for _, m in npcs do
			if m.Parent then
				m:Destroy()
			end
		end
		folder:Destroy()
		activities[instance.id] = nil
		if not variant.encounter then
			Contribution.close(ledger, true)
			services.awards:Close(guid, 1, event.id, "WorldEvent", Contribution.eligible(ledger, true), pool, 0)
		end
	end
	task.delay(math.max(0, instance.endsAt - os.time()), close)
	if variant.encounter then
		local model = services.encounter:Start_(
			variant.encounter.id,
			center,
			{ guid = guid, endsAt = instance.endsAt, setGate = gate }
		)
		if not model then
			close()
			return
		end
		if event.id == "EV14" then
			services.state:SetTruce(guid, center, 50, instance.endsAt)
		end
		model.Destroying:Connect(function()
			services.state:SetTruce(guid, nil, 0, 0)
			close()
		end)
		return
	end
	local actions = event.personalSettlement.qualifyingActions
	local used: { [string]: boolean } = {}
	local function credit(player: Player, index: number, target: string)
		local key = tostring(player.UserId) .. ":" .. target
		if not live() or used[key] or not actions[index] or not services.raid:IsInRun(player) then
			return
		end
		used[key] = true
		Contribution.record(ledger, player.UserId)
		services.awards:Track(player, guid, 1, event.id)
		folder:SetAttribute("Contributions_" .. player.UserId, ledger.actions[player.UserId])
		services.notify:FireClient(player, variant.name .. " · " .. string.gsub(actions[index], "_", " "), "good")
	end
	local function fixture(
		name: string,
		offset: Vector3,
		verb: string,
		hold: number,
		fn: (Player, BasePart) -> ()
	): BasePart
		local p = Build.part(
			folder,
			name,
			Vector3.new(3, 2, 3),
			CFrame.new(center + offset + Vector3.yAxis),
			Color3.fromRGB(105, 151, 154)
		)
		local prompt = Prompts.create(p, { actionText = verb, objectText = name, maxDistance = 8, holdDuration = hold })
		Prompts.onTriggered(prompt, function(player)
			if live() and services.raid:IsInRun(player) then
				fn(player, p)
			end
		end)
		return p
	end
	local near = Vector3.new(-12, 0, 4)
	local far = Vector3.new(18, 0, 12)
	local parcel: { [number]: string } = {}
	local function collect(player: Player)
		if not parcel[player.UserId] then
			parcel[player.UserId] = HttpService:GenerateGUID(false)
		end
	end
	local function deliver(player: Player, action: number, target: string): boolean
		if not parcel[player.UserId] then
			return false
		end
		parcel[player.UserId] = nil
		credit(player, action, target)
		return true
	end
	local function claim(player: Player, part: BasePart, contested: boolean): boolean
		if not part.Parent or services.state:IsPolice(player) or not pool then
			return false
		end
		local verdict =
			Crime.classify("PickUpItem", { actorState = services.state:GetState(player), restricted = contested })
		if not verdict.allowed or not services.inventory:CreateIntoBag(player, pool) then
			return false
		end
		if verdict.crime then
			services.state:MakeRed(player, "claimed restricted event property")
		end
		part:Destroy()
		return true
	end
	local function enemies(count: number, kind: string, onClear: (Player) -> ())
		local remaining = count
		for i = 1, count do
			local mob = services.ai:Spawn(kind, center + Vector3.new(i * 5, 0, -12))
			local h = mob and mob:FindFirstChildOfClass("Humanoid")
			if mob and h then
				table.insert(npcs, mob)
				table.insert(targets, h)
				kills[h] = function(player)
					if not live() or not services.raid:IsInRun(player) then
						return
					end
					remaining -= 1
					if event.id == "EV8" then
						credit(player, 1, "undead-" .. i)
					end
					if remaining == 0 then
						onClear(player)
					end
				end
			end
		end
	end
	local function travel(ready: (Player) -> boolean, arrived: (Player) -> ())
		local moving = false
		fixture("Signed escort route", near, "Escort", 1, function(player, cart)
			if moving or not ready(player) then
				return
			end
			moving = true
			task.spawn(function()
				local start = cart.Position
				local goal = center + far + Vector3.yAxis
				for point = 1, 20 do
					local deadline = os.clock() + 12
					while
						live()
						and not MovementGuard.withinRange(player, cart.Position, 12)
						and os.clock() < deadline
					do
						task.wait(0.25)
					end
					if not live() then
						return
					end
					if
						not services.raid:IsInRun(player) or not MovementGuard.withinRange(player, cart.Position, 12)
					then
						cart.Position = start
						moving = false
						return
					end
					cart.Position = start:Lerp(goal, point / 20)
					task.wait(0.5)
				end
				if live() and MovementGuard.withinRange(player, cart.Position, 12) then
					arrived(player)
				end
				if cart.Parent then
					cart.Position = start
				end
				moving = false
			end)
		end)
	end
	local id = event.id
	if id == "EV1" or id == "EV12" then
		local first: { [number]: boolean } = {}
		for i, offset in { near, far } do
			local name = if id == "EV1" then "Ground rod " .. i else "Rift portal " .. i
			fixture(name, offset, if id == "EV1" then "Recharge" else "Seal portal", 2, function(player)
				if os.time() % 12 >= 8 then
					services.notify:FireClient(player, "Surge active. Wait for the calm pocket.", "info")
					return
				end
				if i == 1 then
					first[player.UserId] = true
				elseif first[player.UserId] then
					credit(player, 1, "paired-controls")
					gate(true)
				end
			end)
		end
	elseif id == "EV2" or id == "EV9" or id == "EV13" then
		local cleared: { [number]: boolean } = {}
		if id == "EV13" then
			fixture("Public route lamp", far, "Repair lamp", 2, function(player)
				cleared[player.UserId] = true
			end)
			fixture("Sealed route writ", near + Vector3.new(4, 0, 0), "Collect writ", 0.6, function(player)
				collect(player)
			end)
			fixture("Writ desk", far + Vector3.new(4, 0, 0), "Deliver writ", 1, function(player)
				deliver(player, 1, "writ")
			end)
		end
		travel(function(player)
			return id ~= "EV13" or cleared[player.UserId] == true
		end, function(player)
			credit(player, if id == "EV13" then 2 else 1, "escorted")
			if id == "EV2" then
				collect(player)
			else
				gate(true)
			end
		end)
		if id == "EV2" then
			if variant.region == "H" then
				fixture(
					"Caravan stock agent",
					near + Vector3.new(-5, 0, 8),
					"Buy contract stock · 12 gold",
					1,
					function(player)
						local data = services.data:GetData(player)
						local active = data and data.Quests.Authored and data.Quests.Authored["CONTRACT.026"]
						if
							not active
							or not active.event
							or active.event.guid ~= guid
							or active.paidOrder
							or active.matched["CONTRACT.026.V1"]
						then
							return
						end
						local receipt = "order:" .. active.id
						services.receipts:Claim(player, receipt, "CaravanStock", function(save: any)
							assert(services.data:TrySpendGold(player, 12), "Stock needs 12 gold")
							save.Quests.Authored["CONTRACT.026"].paidOrder =
								{ receipt = receipt, uid = HttpService:GenerateGUID(false), instance = active.id }
						end)
					end
				)
			end
			fixture("Cargo voucher desk", far, "Deliver voucher", 1, function(player)
				if not deliver(player, 2, "voucher") then
					return
				end
				local data = services.data:GetData(player)
				local active = data and data.Quests.Authored and data.Quests.Authored["CONTRACT.026"]
				local order = active and active.event and active.event.guid == guid and active.paidOrder
				if order then
					local def = Catalog.Quests["CONTRACT.026"]
					local req = def.objective.requirements[1]
					local accepted = services.quests:RecordAuthored(player, def.id, {
						characterId = player.UserId,
						questInstanceId = order.instance,
						targetId = req.bindings.targetId,
						source = req.source,
						receiptId = order.uid,
						at = os.time(),
						verifiedConstraints = { eventId = true, window = true, requiresPaidOrderReceipt = true },
						fields = {
							itemBinding = req.handoff.item,
							recipientBinding = req.handoff.recipient,
							itemUid = order.uid,
							recipientId = req.handoff.recipient,
							provenance = order.receipt,
							eventId = id,
							eventInstanceId = guid,
							phaseId = "delivery",
							paidOrderReceiptId = order.receipt,
						},
					})
					if accepted then
						active.paidOrder = nil
					end
				end
			end)
		elseif id == "EV9" then
			enemies(2, "ManorGuard", function()
				fixture("Guarded cargo seal", far, "Intercept cargo (crime)", 2, function(player, p)
					if claim(player, p, true) then
						credit(player, 2, "intercept")
						gate(true)
					end
				end)
			end)
		end
	elseif id == "EV3" or id == "EV6" then
		for i = 1, 5 do
			local contested = id == "EV3" and i == 5
			local perch = id == "EV6" and i % 2 == 0
			fixture(
				if perch then "Marked perch" elseif contested then "Central restricted claim" else "Shed sample",
				Vector3.new(i * 6 - 18, 0, if i % 2 == 0 then 13 else -8),
				if perch then "Survey" elseif contested then "Claim (crime)" else "Collect",
				1,
				function(player, p)
					if perch or claim(player, p, contested) then
						credit(player, if perch or id == "EV3" and not contested then 1 else 2, "sample-" .. i)
					end
				end
			)
		end
	elseif id == "EV4" or id == "EV7" then
		local known: { [number]: boolean } = {}
		fixture(
			if id == "EV7" then "Whispered berth clue" else "Sheltered ingredient tray",
			near,
			"Inspect",
			1,
			function(player)
				known[player.UserId] = true
				if id == "EV4" then
					collect(player)
				end
				services.notify:FireClient(player, variant.mechanic, "info")
			end
		)
		fixture(
			if id == "EV7" then "Veiled Exchange" else "Witch exchange",
			far,
			if id == "EV7" then "Sell valuables (crime)" else "Exchange ingredient",
			1,
			function(player)
				if not known[player.UserId] then
					return
				end
				if id == "EV4" then
					deliver(player, 1, "ingredient")
				elseif services.merchant:SellAtWindow(player, guid, variant.region) then
					credit(player, 1, "sale")
				end
			end
		)
	elseif id == "EV5" then
		local opened: { [number]: boolean } = {}
		fixture(
			if variant.region == "S" then "Dry ladder" else "Emergency rope",
			near,
			"Secure route",
			1,
			function(player)
				opened[player.UserId] = true
			end
		)
		fixture("Marked supplies", near + Vector3.new(-6, 0, -9), "Recover bundle", 1, function(player)
			if opened[player.UserId] then
				collect(player)
			end
		end)
		fixture("Public refuge", far, "Deliver supplies", 1, function(player)
			deliver(player, 1, "refuge")
		end)
	elseif id == "EV8" or id == "EV10" then
		local clear = false
		enemies(3, if id == "EV8" then "RestlessBones" else "Bandit", function()
			clear = true
		end)
		fixture(if id == "EV8" then "Relief station" else "Supply lane wheel", far, "Secure route", 3, function(player)
			if not clear then
				return
			end
			credit(player, if id == "EV8" then 2 else 1, "route")
			gate(true)
		end)
		if id == "EV10" then
			fixture("Marked restricted cache", near, "Claim (crime)", 2, function(player, p)
				if clear and claim(player, p, true) then
					credit(player, 2, "cache")
				end
			end)
		end
	end
	services.announce(variant.name .. " · " .. event.objective, "info")
end
return table.freeze(FieldEvents)
