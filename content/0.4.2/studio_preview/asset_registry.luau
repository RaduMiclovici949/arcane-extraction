--!strict
-- Presentation-only IDs. Gameplay identities remain on separate anchors.
local definitions = table.freeze({
	["building.floor"] = "BasePart",
	["building.wall"] = "BasePart",
	["building.roof"] = "BasePart",
	["world.road"] = "BasePart",
	["world.terrain"] = "BasePart",
	["world.bridge"] = "BasePart",
	["world.stair"] = "BasePart",
	["prop.container"] = "BasePart",
	["actor.npc"] = "BasePart",
	["actor.enemy"] = "BasePart",
	["marker.gate"] = "BasePart",
	["marker.anchor"] = "BasePart",
	["marker.secret"] = "BasePart",
	["equipment.wand"] = "Model",
	["spell.origin"] = "Attachment",
	["spell.impact"] = "Attachment",
})
local Registry = { definitions = definitions }

function Registry.validate(id: string, visual: Instance)
	local class = (definitions :: { [string]: string })[id]
	assert(class, "Unregistered visual: " .. id)
	assert(visual:IsA(class), "Wrong class for visual: " .. id)
end

function Registry.assign(id: string, visual: Instance)
	Registry.validate(id, visual)
	visual:SetAttribute("VisualAssetId", id)
end

-- Mount approved presentation clones below an existing identity anchor.
-- The caller keeps the original collision, prompts, tags, and authored IDs.
function Registry.cloneVisual(id: string, source: Instance): Instance
	Registry.validate(id, source)
	for _, child in source:GetDescendants() do
		assert(
			child:IsA("BasePart")
				or child:IsA("Model")
				or child:IsA("Attachment")
				or child:IsA("Decal")
				or child:IsA("Texture")
				or child:IsA("SurfaceAppearance"),
			"Unsupported visual descendant: " .. child.ClassName
		)
	end
	local visual = source:Clone()
	Registry.assign(id, visual)
	local instances = visual:GetDescendants()
	table.insert(instances, visual)
	for _, instance in instances do
		if instance:IsA("BasePart") then
			instance.Anchored = true
			instance.CanCollide = false
			instance.CanTouch = false
			instance.CanQuery = false
		end
	end
	return visual
end

return Registry
