--!strict
-- Wear unlocked cosmetics (display + intent only, UnlockService decides).
-- Lists the cosmetics you own ("OwnedCosmetics" attribute) for the given
-- slots, with Wear / Remove. Tavern wardrobe: Hat, Dye, Title, Aura; home
-- Broom Shed: Trail, BroomSkin.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cosmetics = require(Shared.Config.Cosmetics)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Ui)
local ItemUi = require(script.Parent.ItemUi)

local LocalPlayer = Players.LocalPlayer

local WardrobeWindow = {}

function WardrobeWindow.build(stations: any, stationType: string, title: string, slots: { string })
	local body = stations:window(stationType, title, Vector2.new(460, 380))
	local list = Ui.list(body, UDim2.fromScale(1, 1), UDim2.new())
	local function refresh()
		Ui.clearRows(list)
		local owned = string.split((LocalPlayer:GetAttribute("OwnedCosmetics") :: string?) or "", ",")
		local order = 0
		for _, slot in slots do
			order += 1
			local worn = LocalPlayer:GetAttribute(`Cosmetic{slot}`)
			ItemUi.row(
				list,
				order,
				`{slot}: {if worn then Cosmetics[worn :: string].displayName else "none"}`,
				Ui.Colors.Gold,
				{
					{
						text = "Remove",
						onClick = function()
							Net.get("RequestEquipCosmetic"):FireServer(slot, "")
						end,
					},
				},
				64
			)
			for _, id in owned do
				local def = Cosmetics[id]
				if def and def.slot == slot then
					order += 1
					ItemUi.row(list, order, `   {def.displayName}`, def.color or Ui.Colors.Text, {
						{
							text = if worn == id then "Worn" else "Wear",
							onClick = function()
								Net.get("RequestEquipCosmetic"):FireServer(slot, id)
							end,
						},
					}, 64)
				end
			end
		end
		if order == #slots then
			Ui.label(
				list,
				Text.get("Ui.WardrobeWindow.FindCosmeticsAsRare"),
				UDim2.new(1, -8, 0, 24),
				nil,
				12,
				Ui.Colors.Muted
			).LayoutOrder =
				999
		end
	end
	LocalPlayer:GetAttributeChangedSignal("OwnedCosmetics"):Connect(refresh)
	for _, slot in slots do
		LocalPlayer:GetAttributeChangedSignal(`Cosmetic{slot}`):Connect(refresh)
	end
	refresh()
end

return WardrobeWindow
