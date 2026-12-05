--!strict
-- Owner of the save's `Conduct` record (v22, 0.46; rules in Util/CrimeConsent).
--   Conduct.Confirmed[category] = when the player confirmed that crime kind
-- Every Ghost crime goes through :Commit(player, category, reason) BEFORE its
-- effect: a confirmed category turns the Ghost Red (StateService:MakeRed) and
-- returns true; an unconfirmed one sends CrimeWarning and returns false, so
-- the action doesn't happen. Red players and legal actions never ask; police
-- never commit crimes here (their rules are in CrimePolicy).
-- Remote: RequestCrimeConsent(category) (in a run).
-- 0.49 D49-13: a caller may pass `retry` (re-runs its own server handler,
-- which re-checks range, state and rules). Confirming within RETRY_SECONDS
-- runs it once, so "Do it" does it: no second 4 s hold for the first crime.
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
local RETRY_SECONDS = 20 -- [DEFAULT] (0.49 autonomous design): how long "Do it" still acts on the warned attempt
type Pending = { category: string, retry: () -> boolean, at: number }
local pending: { [Player]: Pending } = {}

function CrimeConsentService:IsConfirmed(player: Player, category: string): boolean
	local data = DataService:GetData(player)
	return data ~= nil and CrimeConsent.confirmed(data, category)
end

-- True when the crime may happen now (the player is Red after this call).
function CrimeConsentService:Commit(player: Player, category: string, reason: string, retry: (() -> boolean)?): boolean
	if StateService:IsRed(player) then
		return true
	end
	if not StateService:IsGhost(player) then
		return false
	end
	if TutorialService and TutorialService:CrimeLocked(player) then
		-- the tutorial decision comes first; "I understand Red" resumes this
		if retry then
			pending[player] = { category = category, retry = retry, at = os.clock() }
		end
		return false
	end
	if self:IsConfirmed(player, category) then
		StateService:MakeRed(player, reason)
		return StateService:IsRed(player)
	end
	local now = os.clock()
	if retry then
		pending[player] = { category = category, retry = retry, at = now }
	end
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
		local attempt = pending[player]
		pending[player] = nil
		if attempt and attempt.category == category and os.clock() - attempt.at <= RETRY_SECONDS then
			-- the original handler runs again with every server check;
			-- false = it can't (moved away): the player does it again
			if attempt.retry() then
				return
			end
		end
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
	if TutorialService then
		-- 0.49 D49-13: after "I understand Red" the attempt that brought the
		-- decision up runs again (the consent dialog shows at once); after
		-- "Stay a Ghost" it is forgotten
		TutorialService:OnDecided(function(player: Player, choice: string)
			local attempt = pending[player]
			if not attempt then
				return
			end
			if choice ~= "Red" or os.clock() - attempt.at > RETRY_SECONDS then
				pending[player] = nil
				return
			end
			attempt.retry()
		end)
	end
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastWarned[player] = nil
		pending[player] = nil
	end)
end

return CrimeConsentService
