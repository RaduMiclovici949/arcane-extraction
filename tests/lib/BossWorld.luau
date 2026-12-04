--!strict
-- 0.47 E boss-gear test world (shared by BossGear047.spec and
-- Telegraph047E.spec): the REAL Spells/Context.hit, CombatService and
-- BossGearService wired together; StatusService, PlayerStateService,
-- InventoryService, RaidService, SpellService, StateService and GearService
-- are small recording fakes. `w.net.sent` records every remote fired.

local Services = require("./Services")

return function(Runtime: any): any
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Items = Runtime.require(Shared .. "Config/Items")
	local BossGear = Runtime.require(Shared .. "Config/BossGear047")
	local StatCaps = Runtime.require(Shared .. "Config/StatCaps")
	local Statuses = Runtime.require(Shared .. "Config/Statuses")
	local SpellsConfig = Runtime.require(Shared .. "Config/Spells")
	local SpellBalance = Runtime.require(Shared .. "Config/SpellBalance")
	local PlayerConfig = Runtime.require(Shared .. "Config/Player")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Text = Runtime.require(Shared .. "Util/Text")
	local Rules = Runtime.require(Shared .. "Util/BossGearRules")
	local Vector3, CFrame = Runtime.Vector3, Runtime.CFrame
	-- key -> { Focus = item id, Wardcoat = item id }
	local PIECE: { [string]: { [string]: string } } = {}
	for id, t in Items do
		local def = type(t) == "table" and t.trait and BossGear.Traits[t.trait]
		if def and not def.witnessed then
			PIECE[def.key] = PIECE[def.key] or {}
			PIECE[def.key][if def.slot == "Wand" then "Focus" else "Wardcoat"] = id
		end
	end

	local uidCounter = 0
	local function piece(key: string, part: string, witnessed: boolean?): any
		uidCounter += 1
		local id = PIECE[key][part]
		local item: any = { uid = `bg{uidCounter}`, id = id, tier = Items[id].tier }
		if witnessed then
			item.trait = BossGear.Traits[Items[id].trait].witnessedId
		end
		return item
	end

	local function spell(element: string, damage: number?): any
		return { id = `Test{element}`, element = element, damage = damage or 20, kind = "Projectile" }
	end

	local function fakeInstance(className: string): any
		return {
			ClassName = className,
			Destroy = function(self)
				self.destroyed = true
			end,
		}
	end

	---------------------------------------------------------------------------
	-- the world: real Context + CombatService + BossGearService
	---------------------------------------------------------------------------
	local function world(opts: { flag: boolean? }?): any
		local o = opts or {}
		local w: any = {
			T = 100,
			npcModels = {},
			deferred = {},
			delayed = {},
			impulses = {},
			manaGiven = {},
			cuts = {},
			parts = {},
			equipCbs = {},
			runCbs = {},
			castCbs = {},
			applied = {},
			interrupted = {},
		}
		local env, fakes = Services.engine(Runtime, {
			CollectionService = {
				GetTagged = function()
					return w.npcModels
				end,
				AddTag = function() end,
				HasTag = function()
					return false
				end,
				GetInstanceAddedSignal = function()
					return Services.signal()
				end,
			},
			PhysicsService = {},
		})
		w.fakes = fakes
		local flags = { Bosses047 = o.flag ~= false }
		local fakeTask = {
			spawn = function(fn, ...)
				fn(...)
			end,
			defer = function(fn, ...)
				table.insert(w.deferred, { fn = fn, args = table.pack(...) })
			end,
			delay = function(seconds, fn, ...)
				table.insert(w.delayed, { at = w.T + seconds, fn = fn, args = table.pack(...) })
			end,
			wait = function(seconds)
				w.T += seconds or 0
			end,
		}
		local fakeOs = setmetatable({
			clock = function()
				return w.T
			end,
		}, { __index = os })
		local net = Services.net()
		w.net = net
		local modules: { [string]: any } = {
			Net = net,
			FeatureFlags = {
				isEnabled = function(name: string)
					return flags[name] == true
				end,
			},
			Items = Items,
			BossGear047 = BossGear,
			BossGearRules = Rules,
			StatCaps = StatCaps,
			Statuses = Statuses,
			Spells = SpellsConfig,
			SpellBalance = SpellBalance,
			Player = PlayerConfig,
			Strings = Strings,
			Text = Text,
		}
		local overrides = {
			game = env.game,
			workspace = env.workspace,
			Instance = { new = fakeInstance },
			task = fakeTask,
			os = fakeOs,
			warn = function() end,
			__modules = modules,
		}
		local Context = Runtime.loadFresh(Server .. "Spells/Context", overrides)
		w.Context = Context
		modules.Context = setmetatable({
			visualPart = function(name: string, size: any, cframe: any)
				local part = fakeInstance("Part")
				part.Name, part.Size, part.CFrame = name, size, cframe
				table.insert(w.parts, part)
				return part
			end,
		}, { __index = Context })

		-- fakes: StatusService (records, Frailty math as Config/Statuses)
		local active: { [any]: { [string]: { magnitude: number?, expires: number } } } = {}
		local status: any = {}
		function status:Apply(h, id, options)
			table.insert(w.applied, { h = h, id = id, options = options })
			active[h] = active[h] or {}
			active[h][id] = { magnitude = options.magnitude, expires = w.T + (options.duration or 0) }
			return true
		end
		function status:Has(h, id)
			local s = active[h] and active[h][id]
			return s ~= nil and s.expires > w.T
		end
		function status:Remove(h, id)
			if active[h] then
				active[h][id] = nil
			end
		end
		function status:Interrupt(h)
			table.insert(w.interrupted, h)
		end
		function status:HasElement()
			return false
		end
		function status:GetSource()
			return nil
		end
		function status:IsInvulnerable(h)
			return status:Has(h, "Invulnerable")
		end
		function status:DamageTakenMultiplier(h)
			local m = 1
			for id, s in active[h] or {} do
				local def = Statuses[id]
				if def and def.damageTaken == "magnitude" and s.expires > w.T then
					m *= 1 + (s.magnitude or 0)
				end
			end
			return m
		end
		function status:BreakOn() end
		function status:HealMultiplier()
			return 1
		end
		w.status = status
		local gear = {
			Get = function(_, _, stat)
				return if stat == "spellDamage" then 1 else 0
			end,
			ConsumeAmbush = function()
				return 1
			end,
			GetAll = function()
				return {}
			end,
			WandMultiplier = function()
				return 1
			end,
			DamageTakenMultiplier = function()
				return 1
			end,
		}
		local inventory = {
			GetEquipped = function(_, p)
				return p.equipped
			end,
			GetArmorPlates = function(_, p)
				local armor = p.equipped and p.equipped.Armor
				local t = type(armor) == "table" and Items[armor.id]
				return t and t.plates or 0
			end,
			OnEquippedChanged = function(_, cb)
				table.insert(w.equipCbs, cb)
			end,
		}
		local raid = {
			IsPolice = function(_, p)
				return p.police == true
			end,
			OnRunStarted = function(_, cb)
				table.insert(w.runCbs, cb)
			end,
			IsInRun = function()
				return true
			end,
		}
		local playerState = {
			ReduceCooldowns = function(_, p, seconds, except)
				table.insert(w.cuts, { p = p, seconds = seconds, except = except })
			end,
			DrainMana = function(_, p, amount)
				local mana = p:GetAttribute("Mana") or 0
				local taken = math.min(mana, amount)
				p:SetAttribute("Mana", mana - taken)
				return taken
			end,
			GiveMana = function(_, p, amount)
				table.insert(w.manaGiven, { p = p, amount = amount })
				p:SetAttribute("Mana", (p:GetAttribute("Mana") or 0) + amount)
			end,
		}
		local spellService = {
			OnCastAccepted = function(_, cb)
				table.insert(w.castCbs, cb)
			end,
			Impulse = function(_, h, v)
				table.insert(w.impulses, { h = h, v = v })
			end,
		}
		local state = {
			IsGhost = function(_, p)
				return p.ghost == true
			end,
			CanFight = function()
				return true
			end,
			CanAttack = function()
				return true
			end,
			CanBeHurt = function()
				return true
			end,
			IsRed = function(_, v)
				return v.red == true
			end,
			GhostMayAttack = function()
				return true
			end,
		}
		local Combat = Runtime.loadFresh(Server .. "Services/Common/CombatService", overrides)
		Combat:Init({
			StateService = state,
			StatusService = status,
			GearService = gear,
			InventoryService = inventory,
			RaidService = raid,
		})
		Combat:Start()
		local BossGearService = Runtime.loadFresh(Server .. "Services/Common/BossGearService", overrides)
		BossGearService:Init({
			CombatService = Combat,
			StatusService = status,
			PlayerStateService = playerState,
			InventoryService = inventory,
			RaidService = raid,
			SpellService = spellService,
			StateService = state,
		})
		BossGearService:Start()
		w.Combat, w.BossGear = Combat, BossGearService
		w.ctx = { Combat = Combat, Status = status, Gear = gear, BossGear = BossGearService, impulse = function() end }

		local function body(pos: any, health: number?, maxHealth: number?): (any, any)
			local attrs: { [string]: any } = {}
			local humanoid: any = { ClassName = "Humanoid", Health = health or 100, MaxHealth = maxHealth or 100 }
			local root = { Name = "HumanoidRootPart", Position = pos, CFrame = CFrame.new(pos) }
			local model: any = { Name = "Body" }
			function model:FindFirstChild(name)
				return if name == "HumanoidRootPart" then root else nil
			end
			function model:FindFirstChildOfClass(className)
				return if className == "Humanoid" then humanoid else nil
			end
			function model:GetAttribute(name)
				return attrs[name]
			end
			function model:SetAttribute(name, value)
				attrs[name] = value
			end
			humanoid.Parent = model
			function humanoid:TakeDamage(n)
				humanoid.Health = math.max(0, humanoid.Health - n)
			end
			function humanoid:GetAttribute()
				return nil
			end
			function humanoid:SetAttribute() end
			return humanoid, model
		end
		-- a creature (legal prey) or, with legal = false, a townsperson
		function w.npc(pos: any, health: number?, maxHealth: number?, legal: boolean?): any
			local humanoid, model = body(pos, health, maxHealth)
			model:SetAttribute("LegalHunt", legal ~= false)
			table.insert(w.npcModels, model)
			return humanoid
		end
		local nextId = 0
		function w.wizard(pos: any, equipped: { [string]: any }?): (any, any)
			nextId += 1
			local player = Services.player(nextId, fakes.Players)
			local humanoid, model = body(pos)
			player.Character = model
			player.equipped = { Wand = false, Armor = false, Bag = false, Trinket = false }
			for slot, item in equipped or {} do
				player.equipped[slot] = item
			end
			table.insert(fakes.Players.list, player)
			for _, cb in w.equipCbs do
				cb(player)
			end
			return player, humanoid
		end
		function w.flush()
			while #w.deferred > 0 do
				local job = table.remove(w.deferred, 1)
				job.fn(table.unpack(job.args, 1, job.args.n))
			end
		end
		function w.hit(caster: any, humanoid: any, s: any): number
			local dealt = Context.hit(w.ctx, caster, s, humanoid, { direct = true })
			w.flush()
			return dealt
		end
		function w.take(humanoid: any, info: any): number
			local dealt = Combat:ApplyDamage(humanoid, info)
			w.flush()
			return dealt
		end
		function w.cast(player: any, spellId: string)
			for _, cb in w.castCbs do
				cb(player, spellId)
			end
		end
		function w.runDelayed()
			local jobs = w.delayed
			w.delayed = {}
			for _, job in jobs do
				w.T = math.max(w.T, job.at)
				job.fn(table.unpack(job.args, 1, job.args.n))
			end
		end
		function w.newRun(player: any)
			for _, cb in w.runCbs do
				cb(player)
			end
		end
		function w.statusOn(h: any, id: string): any
			local found = nil
			for _, a in w.applied do
				if a.h == h and a.id == id then
					found = a
				end
			end
			return found
		end
		function w.count(list: { any }, h: any): number
			local n = 0
			for _, entry in list do
				if (entry.h or entry) == h then
					n += 1
				end
			end
			return n
		end
		-- a wearer with no plates (so `dealt` is health only)
		function w.wearer(key: string, witnessed: boolean?): (any, any)
			local p, h = w.wizard(Vector3.new(0, 0, 0), { Armor = piece(key, "Wardcoat", witnessed) })
			Combat:SetPlateOverride(p, 0)
			return p, h
		end
		function w.wielder(key: string, witnessed: boolean?): (any, any)
			return w.wizard(Vector3.new(0, 0, 0), { Wand = piece(key, "Focus", witnessed) })
		end
		return w
	end

	return { world = world, piece = piece, spell = spell, PIECE = PIECE }
end
