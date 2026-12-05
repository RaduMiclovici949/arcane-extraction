--!strict
-- 0.48 founder amendment, Inventory lane (Ui048; docs/audits/0.48/INVENTORY.md).
-- Supplies two pages of the menu book through Util/MenuPages:
--   Items › Inventory  (Util/InventoryScreen: equipment doll, inspector, grids)
--   Spells › Spellbook (Util/SpellScreen: hotbar, learned / locked / mastered)
-- Keeps the snapshots those pages read (InventoryController, StorageSnapshot,
-- SpellbookSnapshot, MasterySnapshot, EquipPreview) and the selection, and
-- binds the [DEFAULT] (0.48 autonomous design) keyboard shortcut I (a free
-- key: not bound by any controller nor a Settings default) to open / close
-- the inventory; touch players use the HUD dock's Items button. Display +
-- intent only: every action is an existing request the server re-checks.
-- Flag off: nothing registers and the old menu is unchanged.

local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Util = script.Parent.Parent.Parent.Util
local MenuPages = require(Util.MenuPages)
local MenuKit = require(Util.MenuKit)
local Nav = require(Util.Nav)
local ItemCardView = require(Util.ItemCardView)
local InventoryScreen = require(Util.InventoryScreen)
local SpellScreen = require(Util.SpellScreen)

local InventoryScreenController = {}

local InventoryController: any

local inventoryState: InventoryScreen.State
local spellState: SpellScreen.State
local shown: { [string]: GuiObject } = {} -- page id -> a frame of its last draw
local asked: { [string]: number } = {} -- request name -> os.clock() of the last ask

local INVENTORY = "Inventory"
local SPELLBOOK = "Spellbook"
local ASK_AGAIN = 10 -- seconds between read-only refresh requests

local function onScreen(gui: GuiObject?): boolean
	local node: Instance? = gui
	if not gui or not gui.Parent then
		return false
	end
	while node do
		if node:IsA("GuiObject") and not node.Visible then
			return false
		elseif node:IsA("ScreenGui") then
			return node.Enabled
		end
		node = node.Parent
	end
	return false
end

local function ask(remote: string)
	local now = os.clock()
	if asked[remote] and now - asked[remote] < ASK_AGAIN then
		return
	end
	asked[remote] = now
	Net.get(remote):FireServer()
end

-- The read-only snapshots a page needs that may not have arrived yet.
local function refresh(page: string)
	local hub = PlaceInfo.kind() ~= "Map"
	if page == SPELLBOOK or page == INVENTORY then
		if hub and spellState.spellbook == nil then
			ask("RequestSpellbook")
		end
	end
	if page == SPELLBOOK and spellState.mastery == nil then
		ask("RequestMasterySnapshot")
	end
end

-- Remembers a frame of the page being drawn, to know whether it is on screen.
local function track(page: string, kit: MenuKit.Kit)
	shown[page] = kit.canvas(0)
end

local function changed(page: string)
	MenuPages.changed(page)
end

function InventoryScreenController:Init(registry)
	InventoryController = registry.InventoryController
end

function InventoryScreenController:Start()
	if not FeatureFlags.isEnabled("Ui048") then
		return
	end
	inventoryState = {
		inventory = nil,
		storage = nil,
		spellbook = nil,
		preview = nil,
		selection = nil,
		filter = 1,
		confirm = nil,
		inventoryController = InventoryController,
		changed = function()
			changed(INVENTORY)
		end,
	}
	spellState = {
		inventory = nil,
		spellbook = nil,
		mastery = nil,
		selected = nil,
		changed = function()
			changed(SPELLBOOK)
		end,
		focusItem = function(uid: string)
			InventoryScreen.focus(inventoryState, uid)
		end,
	}

	-- the snapshot is sent once at load, often before this Start(): read the cached one
	inventoryState.inventory = InventoryController:Get()
	spellState.inventory = inventoryState.inventory
	InventoryController:OnChanged(function(snapshot: any)
		inventoryState.inventory = snapshot
		spellState.inventory = snapshot
		InventoryScreen.prune(inventoryState)
		changed(INVENTORY)
		changed(SPELLBOOK)
	end)
	Net.get("StorageSnapshot").OnClientEvent:Connect(function(snapshot: any)
		if type(snapshot) == "table" then
			inventoryState.storage = snapshot
			InventoryScreen.prune(inventoryState)
			changed(INVENTORY)
		end
	end)
	Net.get("SpellbookSnapshot").OnClientEvent:Connect(function(snapshot: any)
		if type(snapshot) == "table" then
			inventoryState.spellbook = snapshot
			spellState.spellbook = snapshot
			changed(SPELLBOOK)
			changed(INVENTORY)
		end
	end)
	Net.get("MasterySnapshot").OnClientEvent:Connect(function(snapshot: any)
		if type(snapshot) == "table" then
			spellState.mastery = snapshot
			changed(SPELLBOOK)
		end
	end)
	Net.get("EquipPreview").OnClientEvent:Connect(function(preview: any)
		if type(preview) == "table" then
			inventoryState.preview = preview
			changed(INVENTORY)
		end
	end)
	ItemCardView.onChanged(function()
		changed(INVENTORY)
	end)
	-- the risk marks follow the run state and an armed Restoration Sigil
	local LocalPlayer = game:GetService("Players").LocalPlayer
	for _, attribute in { "RunState", "SigilArmed", "SigilCredits", "MaxMana" } do
		LocalPlayer:GetAttributeChangedSignal(attribute):Connect(function()
			changed(INVENTORY)
		end)
	end

	MenuPages.register("Inventory", {
		draw = function(kit: MenuKit.Kit)
			refresh(INVENTORY)
			InventoryScreen.draw(kit, inventoryState)
			track(INVENTORY, kit)
		end,
		ready = function()
			return inventoryState.inventory ~= nil
		end,
	})
	MenuPages.register("Spellbook", {
		draw = function(kit: MenuKit.Kit)
			refresh(SPELLBOOK)
			SpellScreen.draw(kit, spellState)
			track(SPELLBOOK, kit)
		end,
		ready = function()
			return spellState.inventory ~= nil
		end,
	})

	-- [DEFAULT] keyboard: I opens the inventory, and closes the book while it shows it
	ContextActionService:BindAction("InventoryScreen", function(_, inputState: Enum.UserInputState)
		if inputState ~= Enum.UserInputState.Begin or UserInputService:GetFocusedTextBox() then
			return Enum.ContextActionResult.Pass
		end
		if onScreen(shown[INVENTORY]) then
			Nav.close()
		else
			Nav.open("Items", INVENTORY)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.I)
end

return InventoryScreenController
