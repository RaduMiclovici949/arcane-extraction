--!strict
-- Quick-use for consumable spells in the bag (display + intent only):
--   F = Heal  (uses a heal scroll from the bag)
--   G = Mend  (uses a Mend Plate scroll)
-- On touch devices these become on-screen buttons. Shows a cast bar while
-- the server says we're casting ("UsingEndsAt"/"UsingDuration"/"UsingName").
-- The server checks the scroll is really in our bag and applies the effect.
-- 0.48 Access (WP09, Access048; PX06-34): four item quick slots, separate
-- from spell slots. Each holds a consumable effect (Settings QuickSlot1-4,
-- keys Key_Quick1-4: F / G / unbound / unbound); pressing one uses the
-- weakest matching scroll in the bag exactly like Heal / Mend did (the
-- server checks everything). Nothing is equipped or granted by a quick slot.
-- Flag off: the 0.46 Heal (F) / Mend (G) pair.

local TouchActions = require(script.Parent.Parent.Parent.Util.TouchActions)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local PlayerConfig = require(Shared.Config.Player)
local Net = require(Shared.Net)
local AccessRules = require(Shared.Util.AccessRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Access = require(Shared.Config.Access)
local Ui = require(script.Parent.Parent.Parent.Util.Ui)

local LocalPlayer = Players.LocalPlayer

local ConsumableController = {}
local InventoryController
local SettingsController: any

local RequestUseConsumable = Net.get("RequestUseConsumable")

function ConsumableController:Init(registry)
	InventoryController = registry.InventoryController
	SettingsController = registry.SettingsController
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

local function keyCode(name: any): Enum.KeyCode?
	if typeof(name) ~= "string" or name == "None" then
		return nil
	end
	local ok, code = pcall(function()
		return (Enum.KeyCode :: any)[name]
	end)
	return if ok then code else nil
end

-- 0.48 Access: the four quick slots (bound and re-bound from the settings).
local function quickSlots(refreshCounts: () -> ())
	local function bindAll(prefs: { [string]: any })
		for slot = 1, Access.QuickSlots do
			local name = `Quick{slot}`
			local key = keyCode(prefs[`Key_Quick{slot}`])
			local handler = function(_: string, state: Enum.UserInputState): Enum.ContextActionResult?
				local effect = AccessRules.quickEffect(SettingsController:All(), slot)
				if state == Enum.UserInputState.Begin and effect then
					use(effect)
				end
				return Enum.ContextActionResult.Pass
			end
			game:GetService("ContextActionService"):UnbindAction(name)
			if key then
				TouchActions.bind(name, name, 9 + slot, handler, key)
			else
				TouchActions.bind(name, name, 9 + slot, handler)
			end
			TouchActions.setVisible(name, AccessRules.quickEffect(prefs, slot) ~= nil)
		end
		-- the tutorial still points at "Heal" / "Mend": the quick slot holding it
		local legacyNames: { [string]: string } = { Heal = "UseHeal", Plate = "UseMend" }
		for effect, legacy in legacyNames do
			local holder: string? = nil
			for slot = Access.QuickSlots, 1, -1 do
				if AccessRules.quickEffect(prefs, slot) == effect then
					holder = `Quick{slot}`
				end
			end
			TouchActions.alias(legacy, holder)
		end
		refreshCounts()
	end
	SettingsController:Watch(bindAll)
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

	local quick = FeatureFlags.isEnabled("Access048")
	local function refreshCounts()
		healLabel.Text = Text.format("Ui.Consumable.FHealX", { value = #scrollsFor("Heal") })
		mendLabel.Text = Text.format("Ui.Consumable.GMendX", { value = #scrollsFor("Plate") })
		TouchActions.setTitle("UseHeal", `Heal {#scrollsFor("Heal")}`)
		TouchActions.setTitle("UseMend", `Mend {#scrollsFor("Plate")}`)
		if quick then
			-- PC panel: one line per filled quick slot; touch: the count on its button
			local lines = {}
			for slot = 1, Access.QuickSlots do
				local effect = AccessRules.quickEffect(SettingsController:All(), slot)
				if effect then
					local count = #scrollsFor(effect)
					local label = Text.format("Access.Quick.Label", {
						name = Text.get(`Access.Quick.{effect}`),
						count = count,
					})
					TouchActions.setTitle(`Quick{slot}`, label)
					local key = SettingsController:Get(`Key_Quick{slot}`)
					-- 0.49 D49-11: an unbound slot shows only while you carry some
					-- ("-: Mana 0" rows were noise); a bound one always shows its key
					if key ~= "None" then
						table.insert(lines, Text.format("Access.Quick.Line", { key = key, label = label }))
					elseif count > 0 then
						table.insert(lines, label)
					end
				end
			end
			healLabel.Text = table.concat(lines, string.char(10))
			mendLabel.Text = ""
			panel.Visible = #lines > 0 and not TouchActions.enabled()
		end
	end
	InventoryController:OnChanged(refreshCounts)
	refreshCounts()
	if quick then
		panel.Size = UDim2.fromOffset(170, 0)
		panel.AutomaticSize = Enum.AutomaticSize.Y
		healLabel.Size = UDim2.new(1, -16, 0, 0)
		healLabel.AutomaticSize = Enum.AutomaticSize.Y
		quickSlots(refreshCounts)
	end

	if quick then
		RunService.RenderStepped:Connect(function()
			if Ui.updateTimedBar(castBar, LocalPlayer, "UsingEndsAt", "UsingDuration") then
				castBar.text.Text =
					Text.format("Ui.Consumable.Casting", { value = LocalPlayer:GetAttribute("UsingName") or "" })
			end
		end)
		return
	end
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
