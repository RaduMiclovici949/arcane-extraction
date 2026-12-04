--!strict
-- 0.47 F housing, OB-F-02: builds the neighborhood site briefs of one hub
-- (Config/HomeSites047) and the quiet-zone check DuelService asks.
-- Each built site is a 24 x 24 greybox building on the hub's site row with
-- its bible name, attributes SiteId / SiteKind / ServiceArea / AuthoredSiteId,
-- and the station booths that do its function (tag Station, attribute
-- Station; public station booths also carry PublicStation = the
-- SP.Public.<R>.<Kind> id, the anchor CraftingService measures the distance
-- to). The quiet pavilion has seats and a QuietZone part (no duel starts
-- inside). Sites with `built = false` are not placed (their OPEN row).
-- Layout [DEFAULT] (0.47 autonomous design): one row south of the square.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local MapTags = require(Shared.Util.MapTags)
local Text = require(Shared.Util.Text)
local Sites = require(Shared.Config.HomeSites047)
local Build = require(script.Parent.Build)

local HomeSites = {}

local ROW_Z = 100 -- site row center, south of the square and the authored service areas
local GAP = 6
local FLOOR = Color3.fromRGB(150, 140, 125)
local WALL = Color3.fromRGB(175, 165, 150)
local KIND_COLOR: { [string]: Color3 } = {
	["Arrival lodge"] = Color3.fromRGB(120, 200, 160),
	["Property registry"] = Color3.fromRGB(120, 100, 160),
	["Community workshop"] = Color3.fromRGB(150, 110, 70),
	["Reading room"] = Color3.fromRGB(100, 80, 170),
	["Furnishing showroom"] = Color3.fromRGB(170, 110, 140),
	["Guest gallery"] = Color3.fromRGB(200, 170, 90),
	["Courier kiosk"] = Color3.fromRGB(140, 95, 40),
	["Quiet pavilion"] = Color3.fromRGB(110, 150, 140),
	["Public garden"] = Color3.fromRGB(90, 150, 90),
	["Maintenance court"] = Color3.fromRGB(120, 100, 150),
}
local BOOTH_LABEL: { [string]: string } = {
	TravelTavern = "Ui.HomeSites.BoothTravel",
	PropertyRow = "Ui.HomeSites.BoothPropertyRow",
	PublicWorkshop = "Ui.HomeSites.BoothWorkshop",
	PublicCauldron = "Ui.HomeSites.BoothCauldron",
	PublicResearch = "Ui.HomeSites.BoothResearch",
	Showroom = "Ui.HomeSites.BoothShowroom",
	Stash = "Ui.HomeSites.BoothCourier",
	PublicGarden = "Ui.HomeSites.BoothGarden",
	MaintenanceCourt = "Ui.HomeSites.BoothCourt",
}

-- Center of a site on the row (pure: the same for every hub).
function HomeSites.position(index: number): Vector3
	local step = Sites.Footprint + GAP
	return Vector3.new((index - 5.5) * step, 0, ROW_Z)
end

local function buildSite(parent: Instance, site: Sites.Site)
	local size = Sites.Footprint
	local at = HomeSites.position(site.index)
	local model = Instance.new("Model")
	model.Name = site.name
	model:SetAttribute("SiteId", site.id)
	model:SetAttribute("SiteKind", site.kind)
	model:SetAttribute("ServiceArea", site.area)
	model:SetAttribute("AuthoredSiteId", site.hub)
	local floor = Build.part(
		model,
		"Floor",
		Vector3.new(size, 0.4, size),
		CFrame.new(at + Vector3.new(0, 0.2, 0)),
		FLOOR,
		Enum.Material.Cobblestone
	)
	floor:SetAttribute("SiteId", site.id)
	-- back and side walls; the front (toward the square, -Z) is the public entrance
	local color = KIND_COLOR[site.kind] or WALL
	Build.part(model, "BackWall", Vector3.new(size, 6, 1), CFrame.new(at + Vector3.new(0, 3, size / 2 - 0.5)), color)
	Build.part(model, "LeftWall", Vector3.new(1, 6, size), CFrame.new(at + Vector3.new(-size / 2 + 0.5, 3, 0)), WALL)
	Build.part(model, "RightWall", Vector3.new(1, 6, size), CFrame.new(at + Vector3.new(size / 2 - 0.5, 3, 0)), WALL)
	local sign = Build.part(
		model,
		"Sign",
		Vector3.new(8, 2, 0.4),
		CFrame.new(at + Vector3.new(0, 7, size / 2 - 1)),
		color,
		Enum.Material.Wood
	)
	Build.sign(sign, site.name, Color3.new(1, 1, 1), { width = 240, height = 40, maxDistance = 120 })
	for index, booth in site.booths do
		local part = Build.part(
			model,
			booth.station,
			Vector3.new(5, 4, 3),
			CFrame.new(at + Vector3.new(-6 + (index - 1) * 12 / math.max(#site.booths - 1, 1), 2, 4)),
			color,
			Enum.Material.Wood
		)
		part:SetAttribute("Station", booth.station)
		part:SetAttribute("SiteId", site.id)
		if booth.publicStation then
			part:SetAttribute("PublicStation", booth.publicStation)
		end
		Build.sign(part, Text.get(BOOTH_LABEL[booth.station] or "Ui.HomeSites.Booth"), Color3.new(1, 1, 1))
		CollectionService:AddTag(part, MapTags.Station)
	end
	if site.quiet then
		for i = 1, 3 do
			local seat = Instance.new("Seat")
			seat.Name = "Bench"
			seat.Anchored = true
			seat.Size = Vector3.new(4, 1, 2)
			seat.CFrame = CFrame.new(at + Vector3.new(-8 + (i - 1) * 8, 0.9, 4))
			seat.Color = Color3.fromRGB(123, 92, 63)
			seat.Material = Enum.Material.Wood
			seat.Parent = model
		end
		local zone =
			Build.part(model, "QuietZone", Vector3.new(size, 10, size), CFrame.new(at + Vector3.new(0, 5, 0)), color)
		zone.Transparency = 1
		zone.CanCollide = false
		zone.CanQuery = false
		zone.CanTouch = false
		CollectionService:AddTag(zone, Sites.QuietTag)
	end
	model.Parent = parent
end

-- Builds every built site of `hubId` under `parent`. Returns how many.
function HomeSites.build(parent: Instance, hubId: string): number
	local count = 0
	for _, site in Sites.List do
		if site.hub == hubId and site.built then
			buildSite(parent, site)
			count += 1
		end
	end
	return count
end

-- Is this point inside a quiet zone (the quiet pavilion)?
function HomeSites.inQuietZone(position: Vector3): boolean
	for _, zone in CollectionService:GetTagged(Sites.QuietTag) do
		if zone:IsA("BasePart") then
			local localPoint = zone.CFrame:PointToObjectSpace(position)
			local half = zone.Size / 2
			if
				math.abs(localPoint.X) <= half.X
				and math.abs(localPoint.Y) <= half.Y
				and math.abs(localPoint.Z) <= half.Z
			then
				return true
			end
		end
	end
	return false
end

return HomeSites
