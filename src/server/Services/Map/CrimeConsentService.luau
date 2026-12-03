--!strict
-- Owner of the save's `Conduct` record (v22, 0.46; rules in Util/CrimeConsent).
--   Conduct.Confirmed[category] = when the player confirmed that crime kind
-- Every Ghost crime goes through :Commit(player, category, reason) BEFORE its
-- effect: a confirmed category turns the Ghost Red (StateService:MakeRed) and
-- returns true; an unconfirmed one sends CrimeWarning and returns false, so
-- the action doesn't happen. Red players and legal actions never ask; police
-- never commit crimes here (their rules are in CrimePolicy).
-- Remote: RequestCrimeConsent(category) (in a run).
-- 0.46 WP16: during the staged tutorial no crime happens before the explicit
-- Ghost-or-Red decision (TutorialService:CrimeLocked shows it instead).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Text = require(ReplicatedStorage.Shared.Util.Text)

local Net = require(ReplicatedStorage.Shared.Net)
local CrimeConsent = require(script.Parent.Parent.Parent.Util.CrimeConsent)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)
local Clock = require(script.Parent.Parent.Parent.Util.Clock)

local CrimeConsentService = {}

local DataService: any
local StateService: any
local RaidService: any
local TutorialService: any

local Warning = Net.get("CrimeWarning")
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.3)
local lastWarned: { [Player]: { [string]: number } } = {}

function CrimeConsentService:IsConfirmed(player: Player, category: string): boolean
	local data = DataService:GetData(player)
	return data ~= nil and CrimeConsent.confirmed(data, category)
end

-- True when the crime may happen now (the player is Red after this call).
function CrimeConsentService:Commit(player: Player, category: string, reason: string): boolean
	if StateService:IsRed(player) then
		return true
	end
	if not StateService:IsGhost(player) then
		return false
	end
	if TutorialService and TutorialService:CrimeLocked(player) then
		return false
	end
	if self:IsConfirmed(player, category) then
		StateService:MakeRed(player, reason)
		return StateService:IsRed(player)
	end
	local now = os.clock()
	local warned = lastWarned[player] or {}
	lastWarned[player] = warned
	if not warned[category] or now - warned[category] > 3 then
		warned[category] = now
		local def = CrimeConsent.Categories[category]
		if def then
			Warning:FireClient(player, category, def.title, def.text)
		end
	end
	return false
end

local function onConsent(player: Player, category: unknown)
	if not CrimeConsent.valid(category) or not canRequest(player) or not RaidService:IsInRun(player) then
		return
	end
	local data = DataService:GetData(player)
	if data and CrimeConsent.confirm(data, category :: string, Clock.now()) then
		Notify:FireClient(player, Text.get("CrimeConsent.UnderstoodDoItAgain"), "info")
	end
end

function CrimeConsentService:Init(registry)
	DataService = registry.DataService
	StateService = registry.StateService
	RaidService = registry.RaidService
	TutorialService = registry.TutorialService
end

function CrimeConsentService:Start()
	Net.get("RequestCrimeConsent").OnServerEvent:Connect(onConsent)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastWarned[player] = nil
	end)
end

return CrimeConsentService
