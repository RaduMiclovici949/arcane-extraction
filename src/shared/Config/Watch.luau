--!strict
-- 0.46 WP16 Arcane Watch law data (A16, GC.B.18, GC.B.20, GC.B.22, GC.B.23,
-- GC.B.25, M4.6, M4.15). [DEFAULT] numbers (autonomous design) except the
-- approved rank thresholds 0/100/400/1000/2500/5000 and -100 corruption.

export type Rank = { threshold: number, title: string, cosmetic: string }
-- GC.B.23 issued kit: welded look-only parts on an on-duty officer (client
-- WatchKitController). No field here is a stat; nothing in combat reads it.
export type KitPiece = {
	name: string,
	attach: "Torso" | "Head" | "LeftArm",
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: ("Block" | "Ball" | "Cylinder")?,
}

local NAVY = Color3.fromRGB(30, 45, 95)
local BRASS = Color3.fromRGB(205, 165, 70)
local SILVER = Color3.fromRGB(200, 205, 215)
local GOLD = Color3.fromRGB(240, 195, 60)

-- [DEFAULT] (0.46 autonomous design): each rank adds its piece to the
-- pieces of every rank below (Recruit armband ... Commander epaulettes).
local KIT_STEPS: { { KitPiece } } = {
	{ -- Recruit
		{
			name = "Armband",
			attach = "LeftArm",
			size = Vector3.new(1.15, 0.35, 1.15),
			offset = CFrame.new(0, 0.15, 0),
			color = NAVY,
			material = Enum.Material.Fabric,
		},
	},
	{ -- Constable
		{
			name = "Badge",
			attach = "Torso",
			size = Vector3.new(0.4, 0.5, 0.12),
			offset = CFrame.new(0.45, 0.3, -0.55),
			color = BRASS,
			material = Enum.Material.Metal,
		},
	},
	{ -- Sergeant
		{
			name = "Cap",
			attach = "Head",
			size = Vector3.new(1.3, 0.4, 1.3),
			offset = CFrame.new(0, 0.7, 0),
			color = NAVY,
			material = Enum.Material.Fabric,
			shape = "Block",
		},
		{
			name = "CapBrim",
			attach = "Head",
			size = Vector3.new(1.3, 0.1, 0.5),
			offset = CFrame.new(0, 0.5, -0.7),
			color = Color3.fromRGB(20, 20, 25),
			material = Enum.Material.SmoothPlastic,
		},
	},
	{ -- Inspector
		{
			name = "Sash",
			attach = "Torso",
			size = Vector3.new(0.35, 2.3, 0.1),
			offset = CFrame.new(0, 0, -0.56) * CFrame.Angles(0, 0, math.rad(35)),
			color = SILVER,
			material = Enum.Material.Fabric,
		},
	},
	{ -- Captain
		{
			name = "Cape",
			attach = "Torso",
			size = Vector3.new(1.9, 2.8, 0.1),
			offset = CFrame.new(0, -0.7, 0.58),
			color = NAVY,
			material = Enum.Material.Fabric,
		},
	},
	{ -- Commander
		{
			name = "EpauletteLeft",
			attach = "Torso",
			size = Vector3.new(0.6, 0.18, 0.8),
			offset = CFrame.new(-0.85, 0.8, 0),
			color = GOLD,
			material = Enum.Material.Metal,
		},
		{
			name = "EpauletteRight",
			attach = "Torso",
			size = Vector3.new(0.6, 0.18, 0.8),
			offset = CFrame.new(0.85, 0.8, 0),
			color = GOLD,
			material = Enum.Material.Metal,
		},
		{
			name = "CapBand",
			attach = "Head",
			size = Vector3.new(1.35, 0.12, 1.35),
			offset = CFrame.new(0, 0.55, 0),
			color = GOLD,
			material = Enum.Material.Metal,
		},
	},
}

local COSMETICS = {
	"TitleWatchRecruit",
	"TitleWatchConstable",
	"TitleWatchSergeant",
	"TitleWatchInspector",
	"TitleWatchCaptain",
	"TitleWatchCommander",
}

local issuedKit: { [string]: { KitPiece } } = {}
for rank, cosmetic in COSMETICS do
	local pieces: { KitPiece } = {}
	for step = 1, rank do
		for _, piece in KIT_STEPS[step] do
			table.insert(pieces, piece)
		end
	end
	issuedKit[cosmetic] = table.freeze(pieces)
end

return table.freeze({
	-- GC.B.23: Watch reputation thresholds -> rank titles (cosmetic only, no bonus)
	Ranks = table.freeze({
		{ threshold = 0, title = "Recruit", cosmetic = "TitleWatchRecruit" },
		{ threshold = 100, title = "Constable", cosmetic = "TitleWatchConstable" },
		{ threshold = 400, title = "Sergeant", cosmetic = "TitleWatchSergeant" },
		{ threshold = 1000, title = "Inspector", cosmetic = "TitleWatchInspector" },
		{ threshold = 2500, title = "Captain", cosmetic = "TitleWatchCaptain" },
		{ threshold = 5000, title = "Commander", cosmetic = "TitleWatchCommander" },
	} :: { Rank }),
	-- GC.B.23: the kit each rank's cosmetic id renders on an on-duty officer
	IssuedKit = table.freeze(issuedKit),
	-- GC.B.20 / A16 corruption
	CorruptionReputation = -100,
	BribeRange = 12,
	BribeShare = 0.5, -- the server offers this share of the briber's carried coins (never a client number)
	BribeSeconds = 15, -- an offer lapses after this
	RemediationQuest = "WatchRemediation",
	-- M4.6 the district marker fades without fresh evidence
	MarkerSeconds = 30,
	SightingInterval = 2,
	-- GC.B.22 / GC.B.25
	SurrenderHoldSeconds = 3,
	SurrenderRange = 40, -- an on-duty officer must be this close
	SurrenderMoveTolerance = 4,
	FinishHoldSeconds = 2,
	-- M4.15 remains
	CorpseSeconds = 300,
	CorpseRange = 10,
})
