--!strict
-- In-map HUD (display only): Ghost/Red badge with the ghost timer, carried
-- coins, bag contents, and the extraction channel progress bar.
-- Reads server-owned Player attributes (RunState, CarriedGold,
-- ExtractEndsAt, ExtractDuration) and the inventory snapshot.
-- 0.46 WP16: an "Unstuck" button (RequestUnstuck, server UnstuckService
-- decides; FD42.41) with its channel bar (UnstuckEndsAt / UnstuckDuration).
-- 0.48 WP08 (Ui048, PX02-67/68/75): the minimal default keeps the state,
-- coins and a one-line bag summary; the bag list opens on "Bag" (this run)
-- or always with the opt-in detailed HUD (Settings HudDetail), which also
-- shows event contributions. The column layout (panel, district line, the
-- Recovery session line) comes from Util/HudLayout. Flag off: unchanged.
-- 0.48 Access (WP09, Access048; PX06-36): Drop needs a second tap within a
-- few seconds ("Tap again to drop"), so a stray tap never throws an item on
-- the ground. Off = one tap, as before.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ItemRules = require(Shared.Util.ItemRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local UiRules = require(Shared.Util.UiRules)
local Text = require(Shared.Util.Text)
local Items = require(Shared.Config.Items)
local RequestUseConsumable = require(Shared.Net).get("RequestUseConsumable")
local RequestUnstuck = require(Shared.Net).get("RequestUnstuck")
local RequestEquip = require(Shared.Net).get("RequestEquip")
local RequestDropItem = require(Shared.Net).get("RequestDropItem")
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local Foreground = require(Util.Foreground)
local ItemUi = require(Util.ItemUi)
local HudLayout = require(Util.HudLayout)
local Handbook = require(Util.Handbook)
local AccessRules = require(Shared.Util.AccessRules)
local Access = require(Shared.Config.Access)

local LocalPlayer = Players.LocalPlayer

local RunHudController = {}
local InventoryController
local SettingsController: any

function RunHudController:Init(registry)
	InventoryController = registry.InventoryController
	SettingsController = registry.SettingsController
end

-- Where the screen center points (aim for spell scrolls used from the bag)
local function centerAim(): Vector3
	local camera = workspace.CurrentCamera
	local ray = camera:ViewportPointToRay(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { LocalPlayer.Character :: Instance }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	return if hit then hit.Position else ray.Origin + ray.Direction * 300
end

function RunHudController:Start()
	local gui = Ui.screen("RunHud", 5)

	-- Top-left: state + coins + bag
	local panel = Ui.panel(gui, UDim2.fromOffset(240, 230), UDim2.fromOffset(12, 60))
	local stateLabel = Ui.label(panel, "", UDim2.new(1, -20, 0, 28), UDim2.fromOffset(10, 8), 22)
	stateLabel.Font = Enum.Font.GothamBlack
	local hintLabel = Ui.label(panel, "", UDim2.new(1, -20, 0, 30), UDim2.fromOffset(10, 36), 12, Ui.Colors.Muted)
	local coinsLabel = Ui.label(panel, "", UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 68), 15, Ui.Colors.Gold)
	local bagLabel = Ui.label(panel, "", UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 92), 14)
	local bagList = Ui.list(panel, UDim2.new(1, -20, 1, -122), UDim2.fromOffset(10, 116))

	local eventLabel = Ui.label(gui, "", UDim2.new(0.52, 0, 0, 64), UDim2.new(0.48, -12, 0, 46), 13)
	eventLabel.TextXAlignment = Enum.TextXAlignment.Right
	eventLabel.TextWrapped = true
	local nextEventUpdate = 0
	local districtLabel = Ui.label(gui, "", UDim2.fromOffset(240, 48), UDim2.fromOffset(12, 292), 12, Ui.Colors.Muted)
	districtLabel.TextWrapped = true

	-- Bottom-center: extraction progress
	local channelBar = Ui.progressBar(
		gui,
		UDim2.fromOffset(300, 26),
		UDim2.new(0.5, 0, 1, -130),
		Vector2.new(0.5, 1),
		Color3.fromRGB(80, 220, 255)
	)
	channelBar.text.Text = Text.get("Ui.RunHud.Extracting")
	local unstuckBar = Ui.progressBar(
		gui,
		UDim2.fromOffset(300, 22),
		UDim2.new(0.5, 0, 1, -164),
		Vector2.new(0.5, 1),
		Color3.fromRGB(200, 200, 120)
	)
	unstuckBar.text.Text = Text.get("Ui.RunHud.GettingUnstuckStandStill")
	local unstuck = Ui.button(panel, Text.get("Ui.RunHud.Unstuck"), UDim2.fromOffset(70, 22), function()
		RequestUnstuck:FireServer()
	end)
	unstuck.Name = "Unstuck"
	unstuck.Position = UDim2.new(1, -78, 0, 10)

	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

	-- 0.48 WP08: minimal / detailed run HUD (Ui048)
	local ui048 = FeatureFlags.isEnabled("Ui048")
	if ui048 then
		-- "?" beside GHOST / RED / WATCH: what the state means (Journal › How it works)
		Handbook.button(panel, "States", 22).Position = UDim2.new(1, -104, 0, 10)
	end
	local hudMode = "Minimal"
	local bagOpen = false
	local function detailed(): boolean
		return ui048 and hudMode == "Detailed"
	end
	if ui048 then
		local bagToggle: TextButton
		local function apply()
			local view = UiRules.hud(hudMode, {
				inRun = true,
				extracting = false,
				red = false,
				event = false,
				expanded = bagOpen,
			})
			HudLayout.setShowBag(view.BagList)
			local layout = HudLayout.layout()
			panel.Size = UDim2.fromOffset(UiRules.RUN_PANEL.width, layout.panelHeight)
			bagList.Visible = view.BagList
			districtLabel.Position = UDim2.fromOffset(UiRules.RUN_PANEL.x, layout.districtY)
			bagToggle.Visible = hudMode ~= "Detailed"
			bagToggle.Text = Text.get(if bagOpen then "Ui.RunHud048.HideBag" else "Ui.RunHud048.ShowBag")
		end
		bagToggle = Ui.button(panel, Text.get("Ui.RunHud048.ShowBag"), UDim2.fromOffset(70, 22), function()
			bagOpen = not bagOpen
			apply()
		end)
		bagToggle.Name = "BagToggle"
		bagToggle.Position = UDim2.new(1, -78, 0, 90)
		bagLabel.Size = UDim2.new(1, -100, 0, 20)
		SettingsController:Watch(function(prefs)
			hudMode = if prefs.HudDetail == "Detailed" then "Detailed" else "Minimal"
			apply()
		end)
		HudLayout.onChanged(apply)
		apply()
	end

	local dropConfirm = AccessRules.newConfirm()
	local refreshBag: (any) -> ()
	refreshBag = function(snapshot: any)
		Ui.clearRows(bagList)
		local carried = snapshot.carried or {}
		local value = 0
		for _, item in carried do
			value += ItemRules.sellPrice(item) or 0
		end
		bagLabel.Text = Text.format(
			"Ui.RunHud.BagWorthG",
			{ slotsUsed = ItemRules.slotsUsed(carried), bagSlots = snapshot.bagSlots, value = value }
		)
		for i, item in carried do
			local template = Items[item.id]
			local actions = {}
			if template and template.kind == "Consumable" then
				table.insert(actions, {
					text = "Use",
					onClick = function()
						RequestUseConsumable:FireServer(item.uid, centerAim())
					end,
				})
			end
			-- 0.46 GC.A.11: looted gear can be equipped out of combat (server decides)
			local kind = template and template.kind
			if kind == "Armor" or kind == "Wand" or kind == "Trinket" or kind == "Bag" or kind == "Spell" then
				table.insert(actions, {
					text = "Equip",
					onClick = function()
						local slot = 1
						if kind == "Spell" then
							local equipped = snapshot.equipped and snapshot.equipped.Spells or {}
							for index = 1, snapshot.spellSlots or 2 do
								if not equipped[index] then
									slot = index
									break
								end
							end
						end
						RequestEquip:FireServer(item.uid, kind, slot)
					end,
				})
			end
			if not item.bound then
				local guarded = FeatureFlags.isEnabled("Access048")
				table.insert(actions, {
					text = if guarded and AccessRules.armed(dropConfirm, item.uid, os.clock())
						then Text.get("Access.Drop.Confirm")
						else "Drop",
					onClick = function()
						if guarded and not AccessRules.confirmTap(dropConfirm, item.uid, os.clock()) then
							refreshBag(snapshot) -- shows "Tap again to drop"
							task.delay(Access.ConfirmWindow + 0.1, function()
								refreshBag(InventoryController:Get() or snapshot)
							end)
							return
						end
						RequestDropItem:FireServer(item.uid) -- M7.3 (anyone can pick it up)
					end,
				})
			end
			ItemUi.row(bagList, i, ItemUi.name(item), ItemUi.colorOf(item), actions, 44)
		end
	end
	InventoryController:OnChanged(refreshBag)

	RunService.RenderStepped:Connect(function()
		local state = LocalPlayer:GetAttribute("RunState")
		local now = workspace:GetServerTimeNow()
		if now >= nextEventUpdate then
			nextEventUpdate = now + 1
			local root = workspace:FindFirstChild("AuthoredEvents")
			local lines = {}
			if root then
				for _, event in root:GetChildren() do
					local endsAt = tonumber(event:GetAttribute("EndsAt")) or now
					local progress = event:GetAttribute("Contributions_" .. LocalPlayer.UserId) or 0
					if ui048 and not detailed() then
						-- minimal: which event and how long (details are opt-in)
						table.insert(lines, `{event.Name} ({Ui.formatDuration(endsAt - now)})`)
						continue
					end
					table.insert(
						lines,
						`{event.Name} ({Ui.formatDuration(endsAt - now)}) · {event:GetAttribute("VariantAction")} · {progress} contributions`
					)
				end
			end
			eventLabel.Text = table.concat(lines, "\n")
			local character = LocalPlayer.Character
			local position = character and character:GetPivot().Position
			local best = nil
			local distance = 80
			if position then
				for _, folder in workspace:GetChildren() do
					if not folder:GetAttribute("AuthoredRegionId") then
						continue
					end
					for _, district in folder:GetChildren() do
						local sign = district:FindFirstChild("District sign")
						if sign and sign:IsA("BasePart") then
							local here = (Vector3.new(sign.Position.X, position.Y, sign.Position.Z) - position).Magnitude
							if here < distance then
								best = district
								distance = here
							end
						end
					end
				end
			end
			districtLabel.Text = if best
				then tostring(best:GetAttribute("DistrictName")) .. "\n" .. tostring(
					best:GetAttribute("DistrictInteraction")
				)
				else ""
		end
		if state == "Ghost" then
			stateLabel.Text = Text.get("Ui.RunHud.GHOST")
			stateLabel.TextColor3 = Ui.Colors.Ghost
			hintLabel.Text = Text.get("Ui.RunHud.SafeUntilYouCommit")
		elseif state == "Red" then
			stateLabel.Text = Text.get("Ui.RunHud.RED")
			stateLabel.TextColor3 = Ui.Colors.Red
			hintLabel.Text = Text.get("Ui.RunHud.YouCanBeAttacked")
		elseif state == "Police" then
			stateLabel.Text = Text.get("Ui.RunHud.POLICE")
			stateLabel.TextColor3 = Color3.fromRGB(110, 160, 255)
			hintLabel.Text = Text.get("Ui.RunHud.TakeDownRedPlayers")
		else
			stateLabel.Text = "..."
			stateLabel.TextColor3 = Ui.Colors.Muted
			hintLabel.Text = ""
		end
		coinsLabel.Text =
			Text.format("Ui.RunHud.CoinsCarried", { value = LocalPlayer:GetAttribute("CarriedGold") or 0 })
		local extracting = Ui.updateTimedBar(channelBar, LocalPlayer, "ExtractEndsAt", "ExtractDuration")
		local unsticking = Ui.updateTimedBar(unstuckBar, LocalPlayer, "UnstuckEndsAt", "UnstuckDuration")
		Foreground.want("Action", extracting or unsticking) -- 0.49 D49-20 (no-op when unchanged)
	end)
end

return RunHudController
