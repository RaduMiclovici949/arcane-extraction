--!strict
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local Catalog = require(script.Parent.AuthoredCatalog)
local Contribution = require(script.Parent.Contribution)
local Crime = require(script.Parent.CrimePolicy)
local Prompts = require(script.Parent.Prompts)
local Build = require(script.Parent.Build)
local MovementGuard = require(script.Parent.MovementGuard)
local EscortControl = require(script.Parent.EscortControl)
local EventsConfig = require(game:GetService("ReplicatedStorage").Shared.Config.Events)
local FeatureFlags = require(game:GetService("ReplicatedStorage").Shared.Util.FeatureFlags)
local SpecialLoot = require(script.Parent.SpecialLoot047)
local FieldEvents = {}
local STAR_SHARD = "Val_StarShard" -- 0.46 FD46-04: Starfall (EV3) exclusive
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
		if services.onClosed then
			services.onClosed(instance.id) -- 0.47 E03 lifecycle signal (WorldService)
		end
		if not variant.encounter then
			Contribution.close(ledger, true)
			local eligible = Contribution.eligible(ledger, true)
			-- 0.46 FD46-04: a Star Shard for every eligible Starfall contributor (its only source)
			local bonus: { [string]: string }? = nil
			if event.id == "EV3" then
				local shards: { [string]: string } = {}
				for _, userId in eligible do
					shards[tostring(userId)] = STAR_SHARD
				end
				bonus = shards
			end
			-- 0.47 E special loot (FA-0.47-05): a named relic of this event source
			-- (the First Phoenix Feather at EV1:H) is one exceptional roll per
			-- eligible contributor (Util/SpecialLoot047), delivered in the same claim
			if FeatureFlags.isEnabled("SpecialLoot047") then
				local relics = SpecialLoot.eventRelics(`{event.id}:{variant.region}`, eligible, Random.new())
				if next(relics) then
					local merged: { [string]: string } = bonus or {}
					for userId, id in relics do
						merged[userId] = id
					end
					bonus = merged
				end
			end
			services.awards:Close(guid, 1, event.id, "WorldEvent", eligible, pool, 0, bonus)
		end
	end
	task.delay(math.max(0, instance.endsAt - os.time()), close)
	if variant.encounter then
		local defeated = false
		local function bonusLoot(at: Vector3)
			defeated = true
			services.state:SetTruce(guid, nil, 0, 0)
			if not pool or not live() then
				return
			end
			local crate = Build.part(
				folder,
				"Contested reliquary",
				Vector3.new(4, 3, 4),
				CFrame.new(at),
				Color3.fromRGB(178, 132, 67)
			)
			local prompt = Prompts.create(
				crate,
				{ actionText = "Claim (crime)", objectText = crate.Name, maxDistance = 8, holdDuration = 1.5 }
			)
			Prompts.onTriggered(prompt, function(player)
				if
					not live()
					or not crate.Parent
					or not services.raid:IsInRun(player)
					or services.state:IsPolice(player)
				then
					return
				end
				if services.inventory:CreateIntoBag(player, pool) then
					services.state:MakeRed(player, "claimed contested boss treasure")
					crate:Destroy()
					close()
				end
			end)
			task.delay(35, close)
		end
		local model = services.encounter:Start_(
			variant.encounter.id,
			center,
			{ guid = guid, endsAt = instance.endsAt, setGate = gate, onSuccess = bonusLoot }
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
			if not defeated then
				close()
			end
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
	local region = variant.region
	local function districtRoute(id: string): Vector3?
		for _, marker in CollectionService:GetTagged("Anchor") do
			if
				marker:IsA("BasePart")
				and marker:IsDescendantOf(workspace)
				and marker:GetAttribute("Anchor") == id .. ".route"
			then
				return marker.Position
			end
		end
		return nil
	end
	local function hazard(name: string, offset: Vector3, size: Vector3, period: number, warning: number, hot: number)
		local part = Build.part(
			folder,
			name,
			size,
			CFrame.new(center + offset),
			Color3.fromRGB(246, 175, 79),
			Enum.Material.Neon
		)
		part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
		local function safe(): boolean
			return (os.time() - math.floor(instance.startsAt)) % period >= warning + hot
		end
		task.spawn(function()
			local last: { [Player]: number } = {}
			while live() do
				local elapsed = (os.time() - math.floor(instance.startsAt)) % period
				part.Transparency = if elapsed < warning then 0.55 elseif elapsed < warning + hot then 0.12 else 0.9
				if elapsed >= warning and elapsed < warning + hot then
					for _, player in Players:GetPlayers() do
						local char = player.Character
						local h = char and char:FindFirstChildOfClass("Humanoid")
						if
							h
							and services.raid:IsInRun(player)
							and MovementGuard.withinRange(player, part.Position, size.X / 2)
							and (last[player] or 0) < os.time()
						then
							last[player] = os.time()
							services.combat:ApplyDamage(h, { amount = 8, cause = "an event hazard" })
						end
					end
				end
				task.wait(0.35)
			end
		end)
		return safe
	end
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
		-- F05: control belongs to one eligible participant at a time and is
		-- released / reassigned by EscortControl; a released cart holds position.
		local escort = EventsConfig.Escort
		local control = EscortControl.new()
		local controlConfig = { inactiveSeconds = escort.InactiveSeconds }
		local moving = false
		local function candidate(player: Player, cartPosition: Vector3, withReady: boolean): EscortControl.Candidate
			local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			local eligible = services.raid:IsInRun(player) and h ~= nil and h.Health > 0
			return {
				eligible = eligible,
				ready = eligible and withReady and ready(player),
				near = eligible and MovementGuard.withinRange(player, cartPosition, escort.ControlRange),
				inArea = eligible and MovementGuard.withinRange(player, cartPosition, escort.AreaRadius),
			}
		end
		local function resolve(cart: BasePart): Player?
			local candidates: { [number]: EscortControl.Candidate } = {}
			for _, player in Players:GetPlayers() do
				-- event readiness only matters for whoever may take control
				candidates[player.UserId] =
					candidate(player, cart.Position, control.driver == nil or control.driver == player.UserId)
			end
			local before = control.driver
			local driver, released = EscortControl.update(control, candidates, os.clock(), controlConfig)
			if released and before then
				local old = Players:GetPlayerByUserId(before)
				if old then
					services.notify:FireClient(old, "You lost control of the escort.", "info")
				end
			end
			local player = if driver then Players:GetPlayerByUserId(driver) else nil
			if player and driver ~= before then
				services.notify:FireClient(player, "You are escorting the cart. Stay close.", "info")
			end
			return player
		end
		fixture("Signed escort route", near, "Escort", 1, function(player, cart)
			if not EscortControl.claim(control, player.UserId, candidate(player, cart.Position, true), os.clock()) then
				if control.driver and control.driver ~= player.UserId then
					services.notify:FireClient(player, "Someone else is escorting this cart.", "info")
				end
				return
			end
			if moving then
				return
			end
			moving = true
			task.spawn(function()
				local start = cart.Position
				local goals = { center + far + Vector3.yAxis }
				if event.id == "EV2" then
					local routeIds: { string }
					if region == "H" then
						routeIds = { "H.D04", "H.D05" }
					else
						routeIds = { "S.D06", "S.D07", "S.D08", "S.D09" }
					end
					for _, id in routeIds do
						local route = districtRoute(id)
						if route then
							table.insert(goals, route + Vector3.yAxis * 1.5)
						end
					end
				end
				local waypoint = start
				local driver: Player? = nil
				for _, goal in goals do
					local steps = math.max(1, math.ceil((goal - waypoint).Magnitude / 5))
					for point = 1, steps do
						-- the cart only moves with a present driver; otherwise it waits
						driver = resolve(cart)
						while
							live()
							and not (driver and MovementGuard.withinRange(driver, cart.Position, escort.ControlRange))
						do
							task.wait(0.25)
							driver = resolve(cart)
						end
						if not live() then
							return
						end
						cart.Position = waypoint:Lerp(goal, point / steps)
						task.wait(0.65)
					end
					waypoint = goal
				end
				driver = resolve(cart)
				if
					live()
					and driver
					and MovementGuard.withinRange(driver, cart.Position, escort.ControlRange)
					and (event.id ~= "EV9" or ready(driver))
				then
					arrived(driver)
				end
				if cart.Parent then
					cart.Position = start
				end
				control.driver = nil
				moving = false
			end)
		end)
	end
	local id = event.id
	if id == "EV1" or id == "EV12" then
		local calm = hazard(
			if id == "EV1" then "Storm discharge" else "Portal surge",
			Vector3.new(3, 0.2, 0),
			Vector3.new(18, 0.3, 18),
			16,
			4,
			3
		)
		local nameSet: { string }
		if id == "EV1" then
			nameSet = if region == "H"
				then { "Logging cut ground rod", "Road ground rod" }
				else { "Dry spur ground rod", "Relay ground rod" }
		elseif region == "M" then
			nameSet = { "First relay", "Second relay" }
		else
			nameSet = { "Reflected portal", "Public return lever" }
		end
		local first: { [number]: number } = {}
		for i, offset in { near, far } do
			local name = nameSet[i]
			fixture(name, offset, if id == "EV1" then "Recharge" else "Seal portal", 2, function(player)
				if not calm() then
					services.notify:FireClient(player, "Surge active. Wait for the calm pocket.", "info")
					return
				end
				if i == 1 then
					first[player.UserId] = os.time()
				elseif
					first[player.UserId] and (id ~= "EV12" or region ~= "M" or os.time() - first[player.UserId] < 30)
				then
					credit(player, 1, "paired-controls")
					gate(true)
				end
			end)
		end
	elseif id == "EV2" or id == "EV9" or id == "EV13" then
		local cleared: { [number]: boolean } = {}
		local routeReady: { [number]: boolean } = {}
		local cargoSerial = (math.floor(instance.startsAt) % 73) + 21
		local verifiedSerial: { [number]: number } = {}
		local dispatch: { [number]: number } = {}
		local function seal(): number
			return if region == "S" then cargoSerial + math.floor(os.time() / 30) % 3 else cargoSerial
		end
		if id == "EV2" and region == "S" then
			fixture(
				"Blocked towpath detour",
				near + Vector3.new(-5, 0, -8),
				"Clear dry bypass",
				3,
				function(player, part)
					routeReady[player.UserId] = true
					part.Color = Color3.fromRGB(72, 152, 85)
				end
			)
		elseif id == "EV9" then
			fixture(
				if region == "S" then "Tide-bell seal guide" else "Cargo dispatch and decoy manifest",
				near + Vector3.new(-7, 0, 6),
				"Check proper seal",
				1,
				function(player)
					local current = seal()
					dispatch[player.UserId] = current
					services.notify:FireClient(
						player,
						`Valid cargo serial {current}. Ignore the decoy marked {current + 3}.`,
						"info"
					)
				end
			)
			for i = 0, 3 do
				local serial = cargoSerial + i
				fixture("Cargo seal " .. serial, near + Vector3.new(4 * i, 0, 10), "Verify seal", 0.7, function(player)
					if dispatch[player.UserId] == serial and seal() == serial then
						verifiedSerial[player.UserId] = serial
						services.notify:FireClient(player, "Cargo verified. Escort it to the custody desk.", "good")
					else
						services.notify:FireClient(
							player,
							"Seal differs from the active dispatch. Check it again.",
							"info"
						)
					end
				end)
			end
			fixture("Custody handoff desk", far, "Transfer custody", 1, function(player)
				if deliver(player, 1, "custody") then
					gate(true)
				end
			end)
		end
		if id == "EV13" then
			fixture(
				if region == "S" then "Failed canal lamp" else "Public petition bench",
				far,
				if region == "S" then "Replace lamp" else "Review seals and clear bench",
				2,
				function(player, part)
					cleared[player.UserId] = true
					part.Color = Color3.fromRGB(72, 152, 85)
				end
			)
			fixture("Sealed route writ", near + Vector3.new(4, 0, 0), "Collect writ", 0.6, function(player)
				collect(player)
			end)
			fixture("Writ desk", far + Vector3.new(4, 0, 0), "Deliver writ", 1, function(player)
				deliver(player, 1, "writ")
			end)
		end
		travel(function(player)
			if id == "EV13" then
				return cleared[player.UserId] == true
			end
			if id == "EV2" and region == "S" then
				return routeReady[player.UserId] == true
			end
			if id == "EV9" then
				local current = if region == "S" then cargoSerial + math.floor(os.time() / 30) % 3 else cargoSerial
				return verifiedSerial[player.UserId] == current
			end
			return true
		end, function(player)
			if id == "EV9" then
				collect(player)
				return
			end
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
			local destination = districtRoute(if region == "H" then "H.D05" else "S.D09")
			fixture(
				if region == "H" then "Salt Harbor salve desk" else "Dry Dock glass desk",
				if destination then destination - center else far,
				"Deliver voucher",
				1,
				function(player)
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
				end
			)
		elseif id == "EV9" then
			enemies(2, "ManorGuard", function()
				fixture("Guarded cargo seal", far, "Intercept cargo (crime)", 2, function(player, p)
					local current = if region == "S" then cargoSerial + math.floor(os.time() / 30) % 3 else cargoSerial
					if verifiedSerial[player.UserId] == current and claim(player, p, true) then
						credit(player, 2, "intercept")
						gate(true)
					end
				end)
			end)
		end
	elseif id == "EV3" or id == "EV6" then
		local function safe()
			return true
		end
		if id == "EV3" then
			safe = hazard(
				if region == "H" then "Furrow impact ring" else "Loaded berth impact ring",
				if region == "H" then Vector3.new(3, 0.2, -4) else Vector3.new(8, 0.2, 7),
				Vector3.new(24, 0.25, 24),
				17,
				4,
				5
			)
		end
		for i = 1, 5 do
			local contested = id == "EV3" and i == 5
			local perch = id == "EV6" and i % 2 == 0
			fixture(
				if perch
					then (if region == "H" then "Chapel shadow perch " else "Public garden marker ") .. i
					elseif contested then "Central restricted claim"
					else "Shed sample",
				Vector3.new(i * 6 - 18, 0, if i % 2 == 0 then 13 else -8),
				if perch then "Survey" elseif contested then "Claim (crime)" else "Collect",
				1,
				function(player, p)
					if not safe() then
						return
					end
					if perch or claim(player, p, contested) then
						credit(player, if perch or id == "EV3" and not contested then 1 else 2, "sample-" .. i)
					end
				end
			)
		end
	elseif id == "EV4" or id == "EV7" then
		local known: { [number]: boolean } = {}
		fixture(
			if id == "EV7"
				then (if region == "S" then "Numbered dry hook" else "Spare pennant")
				else (if region == "H" then "Clean reed tips" else "Cold control sample"),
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
			if id == "EV7"
				then (if region == "S" then "Dry-hook broker" else "Empty-berth broker")
				else (if region == "H" then "Salve exchange" else "Sheltered stair exchange"),
			far,
			if id == "EV7" then "Sell valuables (crime)" else "Exchange ingredient",
			1,
			function(player)
				if not known[player.UserId] then
					return
				end
				if id == "EV4" then
					if parcel[player.UserId] and not used[tostring(player.UserId) .. ":ingredient"] then
						local product = if region == "H" then "Scroll_MinorHeal" else "Draught_Mana"
						if services.inventory:CreateIntoBag(player, product) then
							deliver(player, 1, "ingredient")
						end
					end
				else
					local data = services.data:GetData(player)
					if
						data
						and data.Quests.Done["HAND.001"]
						and services.merchant:SellAtWindow(player, guid, region)
					then
						credit(player, 1, "sale")
					end
				end
			end
		)
	elseif id == "EV5" then
		local opened: { [number]: boolean } = {}
		local prepared: { [number]: boolean } = {}
		fixture(
			if region == "S" then "Retracted ladder catch" else "Lower emergency rope",
			near + Vector3.new(-10, 0, 6),
			if region == "S" then "Lower ladder" else "Tag rope start",
			1,
			function(player, part)
				prepared[player.UserId] = true
				part.Color = Color3.fromRGB(71, 146, 101)
			end
		)
		fixture(
			if variant.region == "S" then "Dry ladder latch" else "Upper emergency rope",
			near,
			"Secure route",
			1,
			function(player)
				if prepared[player.UserId] then
					opened[player.UserId] = true
				end
			end
		)
		fixture(
			if region == "S" then "Lowwater marked pack" else "Snow survey control case",
			near + Vector3.new(-6, 0, -9),
			"Recover bundle",
			1,
			function(player)
				if opened[player.UserId] then
					collect(player)
				end
			end
		)
		fixture("Public refuge", far, "Deliver supplies", 1, function(player)
			deliver(player, 1, "refuge")
		end)
	elseif id == "EV8" or id == "EV10" then
		local clear = false
		local firstLanding: { [number]: boolean } = {}
		local wardReached: { [number]: boolean } = {}
		if id == "EV8" and region == "M" then
			fixture("Academy ward brazier", near, "Light the relief ward", 2, function(player, part)
				wardReached[player.UserId] = true
				part.Material = Enum.Material.Neon
			end)
		end
		if id == "EV10" and region == "S" then
			fixture("Wharf first landing", near, "Scout escape lane", 1, function(player)
				firstLanding[player.UserId] = true
			end)
		end
		enemies(3, if id == "EV8" then (if region == "H" then "RestlessBones" else "Warden") else "Bandit", function()
			clear = true
		end)
		fixture(
			if id == "EV8"
				then (if region == "H" then "Logging cut relief station" else "Academy Court relief station")
				else (if region == "H" then "Mill dry wheel" else "Wharf second landing"),
			far,
			"Secure route",
			3,
			function(player)
				if
					not clear
					or id == "EV10" and region == "S" and not firstLanding[player.UserId]
					or id == "EV8" and region == "M" and not wardReached[player.UserId]
				then
					return
				end
				credit(player, if id == "EV8" then 2 else 1, "route")
				gate(true)
			end
		)
		if id == "EV10" then
			fixture("Marked restricted cache", near, "Claim (crime)", 2, function(player, p)
				if clear and claim(player, p, true) then
					credit(player, 2, "cache")
				end
			end)
		end
	end
	-- 0.46 (M10.6): everyone hears the approximate district, never a position
	services.announce(`{variant.name} near {FieldEvents.districtName(variant.district)} · {event.objective}`, "info")
end

function FieldEvents.districtName(districtId: string): string
	for _, region in Catalog.Regions do
		for _, district in region.districts or {} do
			if district.id == districtId then
				return `{district.name} ({region.name})`
			end
		end
	end
	return "the region"
end
return table.freeze(FieldEvents)
