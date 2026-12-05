--!strict
-- 0.48 player-experience reassessment (Language lane): what a contract says
-- on screen. For a Config/Contracts template, a template id, or an authored
-- offer from the contract board ({ id, title, tier, gold? }):
--   title      "Monster hunter"            (config title, never the id)
--   objective  "Defeat 60 enemies on expeditions"
--   reward     "600 gold · 400 XP"
--   difficulty "Apprentice" | "Adept" | "Master" | "Archmage" (tier 1-4)
-- Pure; text in Config/Strings048/Language ("Language.Contract.*").

local Contracts = require(script.Parent.Parent.Config.Contracts)
local Text = require(script.Parent.Text)
local DisplayNames = require(script.Parent.DisplayNames)

local ContractText = {}

local function templateOf(subject: any): any
	if typeof(subject) == "string" then
		return Contracts.ById[subject]
	end
	if typeof(subject) == "table" then
		if subject.kind and subject.count and subject.reward then
			return subject
		end
		return subject.id and Contracts.ById[subject.id] or subject.Template and Contracts.ById[subject.Template]
	end
	return nil
end

-- The readable title of a template, a template id or an authored offer.
function ContractText.title(subject: any): string
	local template = templateOf(subject)
	if template then
		return DisplayNames.contract(template.id)
	end
	if typeof(subject) == "table" then
		local title = subject.title or subject.Title
		if typeof(title) == "string" and title ~= "" and not DisplayNames.isIdShaped(title) then
			return title
		end
		local id = subject.id or subject.Template
		if typeof(id) == "string" then
			return DisplayNames.contract(id)
		end
		return Text.get("Language.Fallback.Contract")
	end
	return DisplayNames.contract(if typeof(subject) == "string" then subject else nil)
end

-- "Defeat 60 enemies on expeditions", "Extract from 12 expeditions in
-- Silverport", "Extract from an expedition: legally, wearing gear below ...".
-- nil for an authored offer that is not a template (its quest text applies).
function ContractText.objective(subject: any): string?
	local template = templateOf(subject)
	if not template then
		-- an authored offer carries its own player text and place
		if typeof(subject) == "table" and typeof(subject.objective) == "string" then
			if typeof(subject.where) == "string" and subject.where ~= "" then
				return Text.format("Language.Contract.At", { objective = subject.objective, where = subject.where })
			end
			return subject.objective
		end
		return nil
	end
	local kind = template.kind
	local key = if template.count == 1 then `Language.Contract.{kind}One` else `Language.Contract.{kind}`
	local objective = Text.format(key, { count = template.count })
	if template.mapId then
		objective = Text.format("Language.Contract.In", {
			objective = objective,
			region = DisplayNames.region(template.mapId),
		})
	end
	if template.condition then
		objective = Text.format("Language.Contract.Condition", {
			objective = objective,
			condition = Text.get(`Language.Contract.Cond.{template.condition}`),
		})
	end
	return objective
end

-- "600 gold · 400 XP"; a Career contract pays a title.
function ContractText.reward(subject: any): string
	local template = templateOf(subject)
	local gold, xp = 0, 0
	if template then
		if template.unlock then
			return Text.get("Language.Contract.RewardTitle")
		end
		gold, xp = template.reward.gold, template.reward.xp
	elseif typeof(subject) == "table" then
		if typeof(subject.rewardText) == "string" then
			return subject.rewardText
		end
		gold = tonumber(subject.gold) or 0
		xp = tonumber(subject.xp) or 0
	end
	if gold > 0 and xp > 0 then
		return Text.format("Language.Contract.Reward", { gold = gold, xp = xp })
	elseif gold > 0 then
		return Text.format("Language.Contract.RewardGold", { gold = gold })
	elseif xp > 0 then
		return Text.format("Language.Contract.RewardXP", { xp = xp })
	end
	return Text.get("Language.Contract.RewardNone")
end

-- The approved tier names (DESIGN: Apprentice, Adept, Master, Archmage).
function ContractText.difficulty(subject: any): string
	local tier: any = subject
	if typeof(subject) ~= "number" then
		local template = templateOf(subject)
		tier = if template then template.tier elseif typeof(subject) == "table" then subject.tier else nil
	end
	local n = if typeof(tier) == "number" then math.clamp(math.floor(tier), 1, 4) else 1
	return Text.get(`Language.Contract.Tier{n}`)
end

-- "Monster hunter: 12/60" for an active contract entry ({ Template, Title,
-- Progress }); count unknown for authored quest contracts ("?").
function ContractText.progress(active: any): string
	local template = templateOf(active)
	return Text.format("Language.Contract.Progress", {
		title = ContractText.title(active),
		progress = tonumber(active.Progress) or 0,
		count = if template then template.count else "?",
	})
end

return ContractText
