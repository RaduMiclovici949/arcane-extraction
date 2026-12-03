--!strict
-- Gameplay and economy telemetry (0.46 D.R13). A thin, never-failing wrapper
-- around Roblox AnalyticsService: custom events (runs, extractions, deaths,
-- arrests, crimes, trades, collusion flags) and economy events (gold sources
-- and sinks). Nothing here changes gameplay or punishes anyone (GC.F.11:
-- heuristics are telemetry only). Every call is also kept in a short ring
-- buffer (Analytics.recent) so tests and Studio checks can see what was sent.
-- Never send personal data: player ids are handled by Roblox; fields are
-- game facts only.

local Analytics = {}

Analytics.BufferSize = 200
Analytics.recent = {} :: { { kind: string, name: string, value: number, fields: { [string]: any }? } }

local service: any = nil
local function analytics(): any
	if service == nil then
		local ok, found = pcall(function()
			return game:GetService("AnalyticsService")
		end)
		service = if ok then found else false
	end
	return service or nil
end

local function remember(kind: string, name: string, value: number, fields: { [string]: any }?)
	table.insert(Analytics.recent, { kind = kind, name = name, value = value, fields = fields })
	while #Analytics.recent > Analytics.BufferSize do
		table.remove(Analytics.recent, 1)
	end
end

local function clean(fields: { [string]: any }?): { [string]: any }?
	if not fields then
		return nil
	end
	-- AnalyticsService accepts at most three custom fields, strings only
	local out: { [string]: any } = {}
	local names = { "CustomField01", "CustomField02", "CustomField03" } -- Enum.AnalyticsCustomFieldKeys names
	local i = 0
	for key, value in fields do
		i += 1
		if i > 3 then
			break
		end
		out[names[i]] = `{key}:{value}`
	end
	return out
end

-- A gameplay event ("RunStarted", "Extracted", "Died", "Arrested", ...).
function Analytics.event(player: Player?, name: string, value: number?, fields: { [string]: any }?)
	remember("event", name, value or 1, fields)
	local svc = analytics()
	if svc and player then
		pcall(function()
			svc:LogCustomEvent(player, name, value or 1, clean(fields))
		end)
	end
end

-- Gold flowing in ("Source") or out ("Sink") of a player's balance.
function Analytics.economy(player: Player?, flow: "Source" | "Sink", amount: number, how: string, sku: string?)
	if amount <= 0 or amount ~= amount then
		return
	end
	remember("economy", `{flow}:{how}`, amount, if sku then { sku = sku } else nil)
	local svc = analytics()
	if svc and player then
		pcall(function()
			local balance = player:GetAttribute("Gold")
			svc:LogEconomyEvent(
				player,
				if flow == "Source" then Enum.AnalyticsEconomyFlowType.Source else Enum.AnalyticsEconomyFlowType.Sink,
				"Gold",
				amount,
				if typeof(balance) == "number" then balance else 0,
				how,
				sku
			)
		end)
	end
end

return Analytics
