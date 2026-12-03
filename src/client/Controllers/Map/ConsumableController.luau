--!strict
-- Quick-use for consumable spells in the bag (display + intent only):
--   F = Heal  (uses a heal scroll from the bag)
--   G = Mend  (uses a Mend Plate scroll)
-- On touch devices these become on-screen buttons. Shows a cast bar while
-- the server says we're casting ("UsingEndsAt"/"UsingDuration"/"UsingName").
-- The server checks the scroll is really in our bag and applies the effect.

local TouchActions = require(script.Parent.Parent.Parent.Util.TouchActions)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local PlayerConfig = require(Shared.Config.Player)
local Net = require(Shared.Net)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local ConsumableController = {}
local InventoryController

local RequestUseConsumable = Net.get("RequestUseConsumable")

function ConsumableController:Init(registry)
	InventoryController = registry.InventoryController
end

-- Scrolls in the bag with this effect, weakest first (save the big ones).
local function scrollsFor(effect: string): { any }
	local snapshot = InventoryController:Get()
	local result = {}
	if not snapshot then
		return result
	end
	for _, item in snapshot.carried do
		local template = Items[item.id]
		if template and template.consumable and template.consumable.effect == effect then
			table.insert(result, item)
		end
	end
	table.sort(result, function(a, b)
		local ca = (Items[a.id] :: any).consumable.amount
		local cb = (Items[b.id] :: any).consumable.amount
		return ca < cb
	end)
	return result
end

local function use(effect: string)
	local scroll = scrollsFor(effect)[1]
	if scroll then
		RequestUseConsumable:FireServer(scroll.uid)
	end
end

function ConsumableController:Start()
	local gui = Ui.screen("Consumables", 5)

	-- Quick-use counters to the right of the hotbar (PC); on touch the counts
	-- are on the Heal / Mend bar buttons instead (the panel would cover Cast)
	local panel = Ui.panel(
		gui,
		UDim2.fromOffset(150, 64),
		UDim2.new(0.5, Ui.hotbarHalfWidth(PlayerConfig.MaxSpellSlots) + 12, 1, -76),
		Vector2.new(0, 1)
	)
	local healLabel =
		Ui.label(panel, "", UDim2.new(1, -16, 0, 26), UDim2.fromOffset(8, 6), 14, Color3.fromRGB(255, 130, 130))
	local mendLabel =
		Ui.label(panel, "", UDim2.new(1, -16, 0, 26), UDim2.fromOffset(8, 32), 14, Color3.fromRGB(170, 200, 255))
	panel.Visible = not TouchActions.enabled()

	local castBar = Ui.progressBar(
		gui,
		UDim2.fromOffset(240, 22),
		UDim2.new(0.5, 0, 1, -160),
		Vector2.new(0.5, 1),
		Color3.fromRGB(140, 255, 160),
		12
	)

	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	local function refreshCounts()
		healLabel.Text = Text.format("Ui.Consumable.FHealX", { value = #scrollsFor("Heal") })
		mendLabel.Text = Text.format("Ui.Consumable.GMendX", { value = #scrollsFor("Plate") })
		TouchActions.setTitle("UseHeal", `Heal {#scrollsFor("Heal")}`)
		TouchActions.setTitle("UseMend", `Mend {#scrollsFor("Plate")}`)
	end
	InventoryController:OnChanged(refreshCounts)
	refreshCounts()

	TouchActions.bind("UseHeal", "Heal", 10, function(_, state)
		if state == Enum.UserInputState.Begin then
			use("Heal")
		end
		return Enum.ContextActionResult.Pass
	end, Enum.KeyCode.F)
	TouchActions.bind("UseMend", "Mend", 11, function(_, state)
		if state == Enum.UserInputState.Begin then
			use("Plate")
		end
		return Enum.ContextActionResult.Pass
	end, Enum.KeyCode.G)
	refreshCounts() -- the touch buttons exist now

	RunService.RenderStepped:Connect(function()
		if Ui.updateTimedBar(castBar, LocalPlayer, "UsingEndsAt", "UsingDuration") then
			castBar.text.Text =
				Text.format("Ui.Consumable.Casting", { value = LocalPlayer:GetAttribute("UsingName") or "" })
		end
	end)
end

return ConsumableController
