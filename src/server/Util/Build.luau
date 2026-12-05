--!strict
-- Tiny part helpers for server-built placeholders (MapBuilderService,
-- TavernBuilderService, NeighborhoodBuilderService, house plots, broom and
-- guard visuals): anchored parts, parts welded onto a moving root, and
-- floating name signs. Real art replaces these later; this only keeps the
-- generated placeholders consistent.

local Build = {}

function Build.part(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A visual part riding on `root` at `offset`: welded, massless, no collision.
-- It can still be hit by raycasts (CanQuery); callers turn that off if needed.
function Build.attached(
	parent: Instance,
	root: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Build.part(parent, name, size, root.CFrame * offset, color, material)
	p.Anchored = false
	p.CanCollide = false
	p.Massless = true
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = p
	weld.Parent = p
	return p
end

export type SignOptions = {
	width: number?, -- pixels (default 160, at most 180 unless alwaysOnTop)
	height: number?, -- pixels (default 28, at most 30 unless alwaysOnTop)
	maxDistance: number?, -- studs (default 50, at most SIGN_MAX_DISTANCE unless alwaysOnTop)
	alwaysOnTop: boolean?, -- a far marker seen through walls (Waygates, live events); default false
}

-- 0.49 CH05 F15 (founder: "the world reads like dev markers"): one rule for
-- every floating sign the server builds.
--   * Place names and functional labels are small and read only near the
--     player (at most SIGN_MAX_DISTANCE studs, never through walls).
--   * Only a far marker (alwaysOnTop: a Waygate, a live event) keeps its own
--     distance and size.
--   * No ALL-CAPS marker: an all-capitals text reads in title case.
--   * No dev id: an id-shaped text ("H.D03", "GDE.Site.x", "hand_tunnel")
--     builds no sign at all; the part itself is the cue.
-- Places stay nameable: the map and the Guide name them, not floating text.
Build.SIGN_MAX_DISTANCE = 60
Build.SIGN_DEFAULT_DISTANCE = 50

-- True for text that is a developer id rather than words.
function Build.isDevText(text: string): boolean
	if string.find(text, "%u%.%u+%d") or string.find(text, "GDE%.") or string.find(text, "%a%.%a+%.%a") then
		return true
	end
	-- snake_case or a single token with an underscore
	return string.find(text, "%w_%w") ~= nil
end

-- "THE CROOKED INN" -> "The Crooked Inn"; text with any lower-case letter or
-- no capital word of four letters or more (an acronym: "DPS: 0") is kept.
function Build.signText(text: string): string?
	if Build.isDevText(text) then
		return nil
	end
	if string.find(text, "%l") or not string.find(text, "%u%u%u%u") then
		return text
	end
	return (
		string.gsub(text, "%a[%a']*", function(word: string): string
			return string.sub(word, 1, 1) .. string.lower(string.sub(word, 2))
		end)
	)
end

-- 0.49 CH05 F12: the blue seal on a permit crate (AuthoredLootAccess
-- "permit or public commission"): a non-text cue that it opens with the
-- district permit sold at the desk wearing the same seal.
Build.PERMIT_SEAL = Color3.fromRGB(70, 110, 200)
function Build.permitSeal(chest: BasePart): Part
	local top = chest.CFrame.Position + Vector3.new(0, chest.Size.Y / 2 + 0.05, 0)
	local seal = Build.part(chest, "PermitSeal", Vector3.new(1.2, 0.1, 1.2), CFrame.new(top), Build.PERMIT_SEAL)
	seal.CanCollide, seal.CanQuery, seal.CanTouch = false, false, false
	return seal
end

-- A floating label above a part (see the rule above). Returns the label, or
-- nil when the text is a dev id (no sign is built).
function Build.sign(adornee: BasePart, text: string, color: Color3, options: SignOptions?): TextLabel?
	local o: SignOptions = options or {}
	local shown = Build.signText(text)
	if shown == nil then
		return nil
	end
	local marker = o.alwaysOnTop == true
	local width, height = o.width or 160, o.height or 28
	local distance = o.maxDistance or Build.SIGN_DEFAULT_DISTANCE
	if not marker then
		width, height = math.min(width, 180), math.min(height, 30)
		distance = math.min(distance, Build.SIGN_MAX_DISTANCE)
	end
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(width, height)
	gui.StudsOffset = Vector3.new(0, adornee.Size.Y / 2 + (if marker then 3.5 else 2), 0)
	gui.MaxDistance = distance
	gui.AlwaysOnTop = marker
	gui.Parent = adornee
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = if marker then Enum.Font.GothamBlack else Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeTransparency = if marker then 0.2 else 0.45
	label.Text = shown
	label.Parent = gui
	return label
end

return Build
