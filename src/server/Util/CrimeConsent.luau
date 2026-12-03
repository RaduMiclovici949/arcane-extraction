--!strict
-- First-crime confirmation (0.3 GC B.1 / B.8, M4.3; built in 0.46). Pure.
-- The first time a Ghost would commit a crime of a category, the action is
-- refused and the player sees what it means (turns Red, can be attacked,
-- arrest takes the loot). Once confirmed, the choice is saved on the account
-- (`Conduct.Confirmed[category]`) and later crimes of that category apply at
-- once: the player turns Red BEFORE the effect lands. Legal actions (hunting
-- hostile creatures, public loot, legal events) never ask and never turn Red.

local CrimeConsent = {}

CrimeConsent.Categories = table.freeze({
	attack = {
		title = "Attack a wizard?",
		text = "Attacking another wizard is a crime. You turn RED first: other wizards and the Arcane Watch may attack you, and an arrest takes your expedition loot.",
	},
	npc = {
		title = "Attack a townsperson or guard?",
		text = "Hurting villagers, guards or the Watch's constables is a crime. You turn RED first and guards will fight back. Hunting wild creatures stays legal.",
	},
	burglary = {
		title = "Break in?",
		text = "Breaking into a building is burglary. You turn RED: you can loot inside, but you can be attacked and arrested until you extract.",
	},
	theft = {
		title = "Take from a private container?",
		text = "Taking from a private or restricted container is theft. You turn RED before you take anything.",
	},
	restricted = {
		title = "Enter a restricted area?",
		text = "This area is restricted. Entering it turns you RED. Turn back to stay a protected Ghost.",
	},
})

function CrimeConsent.valid(category: unknown): boolean
	return typeof(category) == "string" and CrimeConsent.Categories[category :: string] ~= nil
end

local function ledger(data: any): { [string]: number }
	if type(data.Conduct) ~= "table" then
		data.Conduct = { Confirmed = {} }
	end
	if type(data.Conduct.Confirmed) ~= "table" then
		data.Conduct.Confirmed = {}
	end
	return data.Conduct.Confirmed
end

function CrimeConsent.confirmed(data: any, category: string): boolean
	return type(data.Conduct) == "table"
		and type(data.Conduct.Confirmed) == "table"
		and data.Conduct.Confirmed[category] ~= nil
end

-- Records the confirmation (first time wins). Returns false for unknown categories.
function CrimeConsent.confirm(data: any, category: string, at: number): boolean
	if not CrimeConsent.valid(category) then
		return false
	end
	local confirmed = ledger(data)
	if confirmed[category] == nil then
		confirmed[category] = at
	end
	return true
end

return CrimeConsent
