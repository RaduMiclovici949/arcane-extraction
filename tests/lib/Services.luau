--!strict
-- Service-level test harness (0.25 corrective batch). Loads a REAL server
-- service (and everything it requires, fresh) under Lune with fake engine
-- services, fake players and a fake Net, so failure injection can drive the
-- actual service code. Only what the services touch is faked.

local Services = {}

export type Signal = { Connect: (any, (...any) -> ()) -> any, Fire: (any, ...any) -> (), listeners: { (...any) -> () } }

function Services.signal(): Signal
	local self: any = { listeners = {} }
	function self:Connect(fn)
		table.insert(self.listeners, fn)
		return {
			Disconnect = function() end,
		}
	end
	function self:Once(fn)
		return self:Connect(fn)
	end
	function self:Fire(...)
		for _, fn in table.clone(self.listeners) do
			fn(...)
		end
	end
	function self:Wait()
		return nil
	end
	return self
end

local guidCounter = 0

-- A fake Player with attributes, Kick and a log.
function Services.player(userId: number, players: any): any
	local attributes: { [string]: any } = {}
	local player: any = {
		UserId = userId,
		Name = `Player{userId}`,
		DisplayName = `Player{userId}`,
		Parent = players,
		Character = nil,
		kicked = nil :: string?,
		CharacterAdded = Services.signal(),
	}
	function player:GetAttribute(name: string)
		return attributes[name]
	end
	function player:SetAttribute(name: string, value: any)
		attributes[name] = value
	end
	function player:GetAttributeChangedSignal()
		return Services.signal()
	end
	function player:Kick(message: string)
		player.kicked = message
		player.Parent = nil
	end
	return player
end

-- Fake engine. `extra` adds / replaces services by name.
function Services.engine(Runtime: any, extra: { [string]: any }?): (any, any)
	local players: any = {
		PlayerAdded = Services.signal(),
		PlayerRemoving = Services.signal(),
		list = {},
	}
	function players:GetPlayers()
		return table.clone(players.list)
	end
	function players:GetPlayerFromCharacter(character: any)
		for _, p in players.list do
			if p.Character == character then
				return p
			end
		end
		return nil
	end
	function players:GetPlayerByUserId(id: number)
		for _, p in players.list do
			if p.UserId == id then
				return p
			end
		end
		return nil
	end
	local fakes: { [string]: any } = {
		Players = players,
		RunService = {
			IsStudio = function()
				return false
			end,
			IsServer = function()
				return true
			end,
			IsClient = function()
				return false
			end,
			Heartbeat = Services.signal(),
		},
		HttpService = {
			GenerateGUID = function()
				guidCounter += 1
				return `guid-{guidCounter}`
			end,
		},
		TeleportService = {},
		CollectionService = {
			GetTagged = function()
				return {}
			end,
			GetInstanceAddedSignal = function()
				return Services.signal()
			end,
			AddTag = function() end,
			HasTag = function()
				return false
			end,
		},
	}
	for name, value in extra or {} do
		fakes[name] = value
	end
	local realGameNode = Runtime.require -- keep a reference for the root proxy below
	local _ = realGameNode
	local workspaceFake = {
		GetAttribute = function()
			return nil
		end,
		GetServerTimeNow = function()
			return os.clock()
		end,
	}
	local game = setmetatable({
		PlaceId = 0,
		JobId = "test-job",
		BindToClose = function() end,
	}, {
		__index = function(_, key)
			if key == "GetService" then
				return function(_, name: string)
					if fakes[name] ~= nil then
						return fakes[name]
					end
					return Runtime.rootChild(name)
				end
			end
			return Runtime.rootChild(key)
		end,
	})
	return { game = game, workspace = workspaceFake }, fakes
end

-- A fake Net: every remote records what was sent.
function Services.net(): any
	local remotes: { [string]: any } = {}
	local net = { sent = {} :: { any } }
	function net.get(name: string)
		local remote = remotes[name]
		if not remote then
			remote = {
				OnServerEvent = Services.signal(),
				OnClientEvent = Services.signal(),
				FireClient = function(_, player, ...)
					table.insert(net.sent, { remote = name, player = player, args = { ... } })
				end,
				FireAllClients = function(_, ...)
					table.insert(net.sent, { remote = name, args = { ... } })
				end,
			}
			remotes[name] = remote
		end
		return remote
	end
	return net
end

-- Loads a real module at `path` with the fake engine. `modules` substitutes
-- modules by name (e.g. { Net = fakeNet, ProfileStore = fakeStore }).
function Services.load(Runtime: any, path: string, env: any, modules: { [string]: any }?): any
	local task = require("@lune/task")
	local warnings: { string } = {}
	local overrides = {
		game = env.game,
		workspace = env.workspace,
		Instance = { -- only what vendored code creates (ProfileStore: DataStoreOptions)
			new = function(className: string)
				return { ClassName = className, SetExperimentalFeatures = function() end }
			end,
		},
		task = task,
		warn = function(...)
			local parts = {}
			for _, v in { ... } do
				table.insert(parts, tostring(v))
			end
			table.insert(warnings, table.concat(parts, " "))
		end,
		__modules = modules or {},
	}
	env.warnings = warnings
	return Runtime.loadFresh(path, overrides)
end

return Services
