-- The real-time command menu. Left click (or Enter) runs whatever the cursor is on, and
-- the cursor rests on Attack, so attacking is still just clicking. Spells and items sit
-- one level down, and the four spell shortcuts are always visible and always one key away.
--
-- The Magic list holds every spell the player can cast right now. Only four fit on the
-- shortcut keys: to change which, open Magic, move to a spell and press 1, 2, 3 or 4.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Gear = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Gear"))
local Effects = require(script.Parent.Effects)
local Fit = require(script.Parent.Fit)
local HUD = require(script.Parent.HUD)

local CommandMenu = {}

local PANEL = Color3.fromRGB(24, 20, 30)
local TEXT = Color3.fromRGB(250, 244, 232)
local MUTED = Color3.fromRGB(130, 122, 130)
local EMBER = Color3.fromRGB(255, 142, 58)
local INK = Color3.fromRGB(34, 20, 14)
local ACCENT = Color3.fromRGB(255, 208, 120)

local LEFT_MARGIN = 28
local ROW_WIDTH = 190
local ROW_HEIGHT = 34
local ROW_GAP = 4
local SELECTED_SHIFT = 12

local SHORTCUT_COUNT = 4
local SHORTCUT_BOTTOM = 96
local SHORTCUT_WIDTH = 82
local SHORTCUT_HEIGHT = 40
local SHORTCUT_GAP = 4
local LIST_BOTTOM = 160

-- The Lance and Scythe arts sit to the right of the spell keys while they are equipped.
local ART_LEFT = LEFT_MARGIN + SHORTCUT_COUNT * (SHORTCUT_WIDTH + SHORTCUT_GAP) + 14
local ART_WIDTH = 96
local ART_CELLS = {
	{ key = "Z", art = "Lance" },
	{ key = "X", art = "Scythe" },
}

local ACTION_MOVE = "EmberfallMenuMove"

local ROOT_ROWS = {
	{ label = "Attack", kind = "attack" },
	{ label = "Magic", kind = "open", target = "Magic" },
	{ label = "Items", kind = "open", target = "Items" },
}

local BACK_ROW = { label = "Back", kind = "back" }

-- The Magic rows are rebuilt whenever the spells the player knows change, and the Items
-- rows whenever what they carry does.
local SUB_ROWS = { Magic = { BACK_ROW }, Items = { BACK_ROW } }

local player = Players.LocalPlayer

local handlers = nil
local gui = nil
local active = false -- hidden until a map is being played
local rootWidgets, subWidgets, shortcutWidgets, artWidgets = {}, {}, {}, {}
local subPanel = nil
local artsHeading = nil

local rootIndex = 1
local openName = nil
local subIndex = 1

local known = {} -- spells the player can cast right now
local shortcuts = {} -- key number -> spell, or nil for an empty key
local hint = nil

local function make(class, properties, parent)
	local instance = Instance.new(class)
	for key, value in properties do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function resetCursor()
	rootIndex = 1
	openName = nil
	subIndex = 1
end

-- Which shortcut key a spell is on, or nil.
local function keyOf(spell)
	for index = 1, SHORTCUT_COUNT do
		if shortcuts[index] == spell then
			return index
		end
	end
	return nil
end

-- Brings the Magic list and the shortcut keys in line with the spells the player knows.
local function refreshSpells()
	known = Gear.spells(player)

	-- A spell that is no longer known comes off its key.
	for index = 1, SHORTCUT_COUNT do
		if shortcuts[index] and not table.find(known, shortcuts[index]) then
			shortcuts[index] = nil
		end
	end

	-- Empty keys take known spells that have no key: the usual four first.
	local waiting = {}
	local function consider(spell)
		if table.find(known, spell) and not keyOf(spell) and not table.find(waiting, spell) then
			table.insert(waiting, spell)
		end
	end
	for _, spell in Config.Shortcuts do
		consider(spell)
	end
	for _, spell in known do
		consider(spell)
	end
	for index = 1, SHORTCUT_COUNT do
		if not shortcuts[index] and #waiting > 0 then
			shortcuts[index] = table.remove(waiting, 1)
		end
	end

	local rows = {}
	for _, spell in Config.SpellOrder do
		if table.find(known, spell) then
			table.insert(rows, { label = spell, kind = "spell", id = spell })
		end
	end
	if #rows == 0 then
		table.insert(rows, { label = "No spells yet", kind = "none" })
	end
	table.insert(rows, BACK_ROW)
	SUB_ROWS.Magic = rows
	if openName == "Magic" then
		subIndex = math.min(subIndex, #rows)
	end
end

-- The Items list: Potions and Ethers always, and the rarer drinks while any are carried.
local function refreshItems()
	local rows = {}
	for _, item in Config.ItemOrder do
		local def = Config.Items[item]
		if def.Start > 0 or (player:GetAttribute("Item_" .. item) or 0) > 0 then
			table.insert(rows, { label = def.Name, kind = "item", id = item })
		end
	end
	table.insert(rows, BACK_ROW)
	SUB_ROWS.Items = rows
	if openName == "Items" then
		subIndex = math.min(subIndex, #rows)
	end
end

-- Puts a spell on a shortcut key. If it was on another key, the two swap.
local function assign(index, spell)
	local from = keyOf(spell)
	if from == index then
		return
	end
	if from then
		shortcuts[from] = shortcuts[index]
	end
	shortcuts[index] = spell
	Effects.menuTick()
	HUD.notice(spell .. " is now on key " .. index, 1.4)
end

local function perform(row)
	if row.kind == "attack" then
		handlers.attack()
	elseif row.kind == "open" then
		openName = row.target
		subIndex = 1
		Effects.menuTick()
	elseif row.kind == "back" then
		openName = nil
		Effects.menuTick()
	elseif row.kind == "spell" then
		if handlers.cast(row.id) then
			resetCursor()
		end
	elseif row.kind == "item" then
		if handlers.useItem(row.id) then
			resetCursor()
		end
	end
end

local function move(delta)
	if openName then
		subIndex = (subIndex - 1 + delta) % #SUB_ROWS[openName] + 1
	else
		rootIndex = (rootIndex - 1 + delta) % #ROOT_ROWS + 1
	end
	Effects.menuTick()
end

local function makeRow(parent, index, onHover, onClick)
	local button = make("TextButton", {
		Position = UDim2.fromOffset(0, (index - 1) * (ROW_HEIGHT + ROW_GAP)),
		Size = UDim2.fromOffset(ROW_WIDTH, ROW_HEIGHT),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
	}, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 3) }, button)

	local marker = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
		Size = UDim2.fromOffset(8, 8),
		Rotation = 45,
		BackgroundColor3 = INK,
		BorderSizePixel = 0,
		Visible = false,
	}, button)

	local label = make("TextLabel", {
		Position = UDim2.fromOffset(28, 0),
		Size = UDim2.new(0.62, 0, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = TEXT,
		Text = "",
	}, button)

	local detail = make("TextLabel", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 0),
		Size = UDim2.new(0.34, 0, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = ACCENT,
		Text = "",
	}, button)

	button.MouseEnter:Connect(onHover)
	button.Activated:Connect(onClick)

	return { button = button, marker = marker, label = label, detail = detail, index = index }
end

local function paintRow(widget, selected, enabled)
	widget.button.BackgroundColor3 = selected and EMBER or PANEL
	widget.button.BackgroundTransparency = selected and 0.05 or 0.2
	widget.button.Position = UDim2.fromOffset(selected and SELECTED_SHIFT or 0, (widget.index - 1) * (ROW_HEIGHT + ROW_GAP))
	widget.marker.Visible = selected
	widget.label.TextColor3 = selected and INK or (enabled and TEXT or MUTED)
	widget.detail.TextColor3 = selected and INK or (enabled and ACCENT or MUTED)
end

local function buildShortcuts(gui)
	make("TextLabel", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, LEFT_MARGIN, 1, -(SHORTCUT_BOTTOM + SHORTCUT_HEIGHT + 2)),
		Size = UDim2.fromOffset(200, 16),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = ACCENT,
		TextStrokeTransparency = 0.5,
		Text = "SHORTCUTS",
	}, gui)

	for index = 1, SHORTCUT_COUNT do
		local cell = make("TextButton", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, LEFT_MARGIN + (index - 1) * (SHORTCUT_WIDTH + SHORTCUT_GAP), 1, -SHORTCUT_BOTTOM),
			Size = UDim2.fromOffset(SHORTCUT_WIDTH, SHORTCUT_HEIGHT),
			BackgroundColor3 = PANEL,
			BackgroundTransparency = 0.2,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
		}, gui)
		make("UICorner", { CornerRadius = UDim.new(0, 3) }, cell)

		local key = make("TextLabel", {
			Position = UDim2.fromOffset(6, 3),
			Size = UDim2.fromOffset(16, 16),
			BackgroundColor3 = ACCENT,
			BorderSizePixel = 0,
			Font = Enum.Font.GothamBlack,
			TextSize = 12,
			TextColor3 = INK,
			Text = tostring(index),
		}, cell)
		make("UICorner", { CornerRadius = UDim.new(0, 3) }, key)

		local cost = make("TextLabel", {
			Position = UDim2.fromOffset(26, 3),
			Size = UDim2.new(1, -30, 0, 16),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = ACCENT,
			Text = "",
		}, cell)

		local name = make("TextLabel", {
			Position = UDim2.fromOffset(6, 21),
			Size = UDim2.new(1, -8, 0, 16),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = TEXT,
			Text = "",
		}, cell)

		cell.Activated:Connect(function()
			CommandMenu.castShortcut(index)
		end)

		shortcutWidgets[index] = { cell = cell, name = name, cost = cost }
	end

	-- Shown beside the SHORTCUTS heading while the Magic list is open.
	hint = make("TextLabel", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, LEFT_MARGIN + 96, 1, -(SHORTCUT_BOTTOM + SHORTCUT_HEIGHT + 2)),
		Size = UDim2.fromOffset(320, 16),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = TEXT,
		TextStrokeTransparency = 0.5,
		Text = "Press 1 - 4 to put the highlighted spell on that key",
		Visible = false,
	}, gui)

	artsHeading = make("TextLabel", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, ART_LEFT, 1, -(SHORTCUT_BOTTOM + SHORTCUT_HEIGHT + 2)),
		Size = UDim2.fromOffset(120, 16),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = ACCENT,
		TextStrokeTransparency = 0.5,
		Text = "ARTS",
		Visible = false,
	}, gui)

	for index, entry in ART_CELLS do
		local cell = make("TextButton", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, ART_LEFT, 1, -SHORTCUT_BOTTOM),
			Size = UDim2.fromOffset(ART_WIDTH, SHORTCUT_HEIGHT),
			BackgroundColor3 = PANEL,
			BackgroundTransparency = 0.2,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			Visible = false,
		}, gui)
		make("UICorner", { CornerRadius = UDim.new(0, 3) }, cell)

		local key = make("TextLabel", {
			Position = UDim2.fromOffset(6, 3),
			Size = UDim2.fromOffset(16, 16),
			BackgroundColor3 = ACCENT,
			BorderSizePixel = 0,
			Font = Enum.Font.GothamBlack,
			TextSize = 12,
			TextColor3 = INK,
			Text = entry.key,
		}, cell)
		make("UICorner", { CornerRadius = UDim.new(0, 3) }, key)

		local state = make("TextLabel", {
			Position = UDim2.fromOffset(26, 3),
			Size = UDim2.new(1, -30, 0, 16),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = ACCENT,
			Text = "",
		}, cell)

		local name = make("TextLabel", {
			Position = UDim2.fromOffset(6, 21),
			Size = UDim2.new(1, -8, 0, 16),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = TEXT,
			Text = "",
		}, cell)

		cell.Activated:Connect(function()
			handlers.art(entry.art)
		end)

		artWidgets[index] = { cell = cell, name = name, state = state, entry = entry }
	end
end

-- Lays out the art cells that apply right now, left to right. Returns how many there are.
local function paintArts()
	local shown = 0
	for _, widget in artWidgets do
		local entry = widget.entry
		local visible = Gear.can(player, entry.art)
		widget.cell.Visible = visible
		if visible then
			local wait = handlers.artWait(entry.art)
			widget.cell.Position = UDim2.new(0, ART_LEFT + shown * (ART_WIDTH + SHORTCUT_GAP), 1, -SHORTCUT_BOTTOM)
			widget.name.Text = entry.art
			widget.state.Text = wait <= 0 and "ready" or string.format("%.1fs", wait)
			widget.name.TextColor3 = wait <= 0 and TEXT or MUTED
			shown += 1
		end
	end
	return shown
end

local function onMoveInput(_, state, input)
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		if input.Position.Z ~= 0 then
			move(input.Position.Z > 0 and -1 or 1)
		end
	elseif state == Enum.UserInputState.Begin then
		local up = input.KeyCode == Enum.KeyCode.Up or input.KeyCode == Enum.KeyCode.DPadUp
		move(up and -1 or 1)
	end
	return Enum.ContextActionResult.Sink
end

-- Shows or hides the whole menu. While hidden it also lets go of the mouse wheel and
-- arrow keys, so the main menu and other screens can use them.
function CommandMenu.setEnabled(enabled)
	if enabled == active then
		return
	end
	active = enabled
	gui.Enabled = enabled

	if enabled then
		resetCursor()
		ContextActionService:BindActionAtPriority(
			ACTION_MOVE,
			onMoveInput,
			false,
			Enum.ContextActionPriority.High.Value,
			Enum.UserInputType.MouseWheel,
			Enum.KeyCode.Up,
			Enum.KeyCode.Down,
			Enum.KeyCode.DPadUp,
			Enum.KeyCode.DPadDown
		)
	else
		ContextActionService:UnbindAction(ACTION_MOVE)
	end
end

function CommandMenu.init(callbacks)
	handlers = callbacks

	gui = make("ScreenGui", {
		Name = "EmberfallMenu",
		Enabled = false,
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))
	local canvas = Fit.canvas(gui)

	local rootPanel = make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, LEFT_MARGIN, 1, -LIST_BOTTOM),
		Size = UDim2.fromOffset(ROW_WIDTH + SELECTED_SHIFT, #ROOT_ROWS * (ROW_HEIGHT + ROW_GAP)),
		BackgroundTransparency = 1,
	}, canvas)

	for index, row in ROOT_ROWS do
		local widget = makeRow(rootPanel, index, function()
			if not openName then
				rootIndex = index
			end
		end, function()
			openName = nil
			rootIndex = index
			perform(row)
		end)
		widget.label.Text = row.label
		widget.detail.Text = row.kind == "open" and ">" or ""
		rootWidgets[index] = widget
	end

	subPanel = make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, LEFT_MARGIN + ROW_WIDTH + SELECTED_SHIFT + 12, 1, -LIST_BOTTOM),
		Size = UDim2.fromOffset(ROW_WIDTH + SELECTED_SHIFT, 0),
		BackgroundTransparency = 1,
		Visible = false,
	}, canvas)

	local largest = math.max(#Config.SpellOrder, #Config.ItemOrder) + 1
	for index = 1, largest do
		subWidgets[index] = makeRow(subPanel, index, function()
			if openName and SUB_ROWS[openName][index] then
				subIndex = index
			end
		end, function()
			local row = openName and SUB_ROWS[openName][index]
			if row then
				subIndex = index
				perform(row)
			end
		end)
	end

	buildShortcuts(canvas)

	player:GetAttributeChangedSignal("GearEquipped"):Connect(refreshSpells)
	for _, item in Config.ItemOrder do
		player:GetAttributeChangedSignal("Item_" .. item):Connect(refreshItems)
	end
	refreshItems()
	-- A new map starts from the usual keys again.
	player:GetAttributeChangedSignal("Mode"):Connect(function()
		table.clear(shortcuts)
		refreshSpells()
	end)
	refreshSpells()
end

-- Moves the cursor one row, as the mouse wheel does: -1 is up, 1 is down.
function CommandMenu.move(delta)
	move(delta)
end

function CommandMenu.confirm()
	if openName then
		perform(SUB_ROWS[openName][subIndex])
	else
		perform(ROOT_ROWS[rootIndex])
	end
end

function CommandMenu.back()
	if openName then
		openName = nil
		Effects.menuTick()
	end
end

function CommandMenu.inSubmenu()
	return openName ~= nil
end

-- The spell on a shortcut key, or nil if the key is empty.
function CommandMenu.shortcut(index)
	return shortcuts[index]
end

function CommandMenu.castShortcut(index)
	local widget = shortcutWidgets[index]
	if not widget then
		return
	end

	-- With the Magic list open, a number key takes the highlighted spell instead of casting.
	local row = openName == "Magic" and SUB_ROWS.Magic[subIndex] or nil
	if row and row.kind == "spell" then
		assign(index, row.id)
		return
	end

	local spell = shortcuts[index]
	if spell and handlers.cast(spell) then
		resetCursor()
		widget.cell.BackgroundColor3 = EMBER
		widget.cell.BackgroundTransparency = 0
		TweenService:Create(widget.cell, TweenInfo.new(0.3), {
			BackgroundColor3 = PANEL,
			BackgroundTransparency = 0.2,
		}):Play()
	end
end

local function rowDetails(row, magic)
	if row.kind == "spell" then
		local cost = Gear.spellCost(player, row.id)
		return cost .. " MP", magic >= cost
	elseif row.kind == "none" then
		return "", false
	elseif row.kind == "item" then
		local count = player:GetAttribute("Item_" .. row.id) or 0
		return "x" .. count, count > 0
	end
	return "", true
end

function CommandMenu.update()
	local magic = player:GetAttribute("MP") or 0

	for index, widget in rootWidgets do
		local empty = ROOT_ROWS[index].target == "Magic" and #known == 0
		paintRow(widget, index == rootIndex, not empty)
	end

	subPanel.Visible = openName ~= nil
	if openName then
		local rows = SUB_ROWS[openName]
		subPanel.Size = UDim2.fromOffset(ROW_WIDTH + SELECTED_SHIFT, #rows * (ROW_HEIGHT + ROW_GAP))
		for index, widget in subWidgets do
			local row = rows[index]
			widget.button.Visible = row ~= nil
			if row then
				local detail, enabled = rowDetails(row, magic)
				local key = row.kind == "spell" and keyOf(row.id) or nil
				widget.label.Text = key and string.format("%s  [%d]", row.label, key) or row.label
				widget.detail.Text = detail
				paintRow(widget, index == subIndex, enabled)
			end
		end
	end

	hint.Visible = openName == "Magic" and #known > 0
	-- The hint runs along the same line as the heading, so they take turns.
	artsHeading.Visible = paintArts() > 0 and not hint.Visible

	for index, widget in shortcutWidgets do
		local spell = shortcuts[index]
		local cost = spell and Gear.spellCost(player, spell) or 0
		widget.name.Text = spell or "Empty"
		widget.cost.Text = spell and cost .. " MP" or ""
		widget.name.TextColor3 = spell and magic >= cost and TEXT or MUTED
	end
end

return CommandMenu
