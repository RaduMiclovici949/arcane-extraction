--!strict
-- Neighborhood community (0.46 WP11: CAT.nb.1 noticeboard, WS.18 community
-- activity + showcase, M8.14 recommendations). Keyed by the neighborhood's
-- catalog site id (Config/Housing siteId). Data only; EstateService runs it.
--
-- Activity: hand materials to the Community Hall project. Each hand-in
-- takes `per` of `material` and pays `gold` (less than the materials' salvage
-- worth, Crafting.goldPerMaterial: no salvage-for-gold loop), at most `dailyCap` times a day
-- per player (saved, Estate.Community). Everyone in the server fills one
-- shared progress bar toward `goal` hand-ins (server session only).
-- Noticeboard: only fixed templates with names the server fills in (display
-- names, catalog names, numbers), never text a player typed (M8.14).
-- [DEFAULT] (0.46 autonomous design): every number.

export type Activity = {
	id: string,
	displayName: string,
	description: string,
	material: string, -- Config/Crafting material
	per: number,
	gold: number,
	dailyCap: number,
	goal: number,
}

local activities: { [string]: Activity } = {
	["H.HOME"] = {
		id = "HarvestBasket",
		displayName = "Harvest basket",
		description = "Bring wood for the Willowbrook harvest stalls.",
		material = "Wood",
		per = 3,
		gold = 20,
		dailyCap = 5,
		goal = 40,
	},
	["S.HOME"] = {
		id = "ArcadeLamps",
		displayName = "Arcade lamps",
		description = "Bring metal to rehang the Garden Arcade lamps.",
		material = "Metal",
		per = 3,
		gold = 25,
		dailyCap = 5,
		goal = 40,
	},
	["M.HOME"] = {
		id = "ReadingRoomLenses",
		displayName = "Reading room lenses",
		description = "Bring glass for the Mooncrest reading room lenses.",
		material = "Glass",
		per = 3,
		gold = 25,
		dailyCap = 5,
		goal = 40,
	},
	["A.HOME"] = {
		id = "CharterGallery",
		displayName = "Charter gallery",
		description = "Bring gems to set the public charter gallery.",
		material = "Gem",
		per = 5,
		gold = 45,
		dailyCap = 5,
		goal = 40,
	},
}

for _, activity in activities do
	table.freeze(activity)
end

-- Noticeboard templates: {1}, {2}, {3} are filled by the server.
local notices: { [string]: string } = {
	Showcase = "{1} opened their {2} to visitors.",
	Recommended = "{1}'s estate was recommended by a visitor ({2} recommendations).",
	Business = "{1} opened a {2}.",
	Activity = "{1} helped with the {2} ({3} so far today).",
	Goal = "The {1} is complete! Thank you, neighbors.",
	Home = "{1} came home to the neighborhood.",
}

return table.freeze({
	Activities = table.freeze(activities),
	Notices = table.freeze(notices),
	NoticeLimit = 12, -- newest notices kept on the board (server session)
	RecommendDays = 7, -- a visitor's "recommended" memory is pruned after this many days
	RecommendMemory = 60, -- at most this many owners remembered per visitor
	ShowcaseRefresh = 60, -- seconds between directory refreshes of a showcased estate
})
