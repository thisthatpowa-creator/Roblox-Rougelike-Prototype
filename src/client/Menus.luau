-- The full-screen menus: the main menu (title, map choice, controls), the screen shown
-- when you die, the "leave?" prompt on M, the shop, the outfitter's equip screen and the
-- choice an item chest offers.
--
-- Every screen is a list of options. Click one, or move with Up/Down (W/S also work when
-- you have no character to steer) and press Enter. On a gamepad: D-pad and A.

local ContextActionService = game:GetService("ContextActionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Format = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Format"))
local Gear = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Gear"))
local ControlsInfo = require(script.Parent.ControlsInfo)
local Effects = require(script.Parent.Effects)
local Fit = require(script.Parent.Fit)

local Menus = {}

local PANEL = Color3.fromRGB(24, 20, 30)
local TEXT = Color3.fromRGB(250, 244, 232)
local MUTED = Color3.fromRGB(190, 180, 176)
local EMBER = Color3.fromRGB(255, 142, 58)
local INK = Color3.fromRGB(34, 20, 14)
local ACCENT = Color3.fromRGB(255, 208, 120)
local RAISED = Color3.fromRGB(50, 43, 62) -- buttons that sit on a panel of their own
local GOLD = Color3.fromRGB(255, 204, 70)

local ACTION_NAVIGATE = "EmberfallMenuNavigate"
local ACTION_LEAVE = "EmberfallLeavePrompt"
local CAMERA_STEP = "EmberfallMenuCamera"
local DEATH_DELAY = 0.9 -- lets the fall register before the screen comes up

local player = Players.LocalPlayer

local handlers = nil
local gui, canvas, mainFrame, promptFrame, promptTitle, promptDetail, statusLabel
local promptColumn, choiceColumn, gearFrame, gearSlots, gearDetail
local shopFrame, shopTitle, shopGold, shopDetail
local mainOptions, promptOptions, choiceOptions, gearOptions, shopOptions = {}, {}, {}, {}, {}
local shopRows = {} -- what is on each row of the shop screen: a drink's name or an item's id
local runRows, runsEmpty = {}, nil

local current = nil -- nil, "main", "newrun", "death", "leave", "shop", "gear" or "choice"
local continueOption = nil -- the main menu's Continue Run button
local saveNote = nil -- where runs are kept, in the corner of the runs panel
local pendingStatus = nil -- a line for the main menu, held until it is shown
local options = {} -- the buttons of whichever screen is up
local optionCount = 0 -- how many of them this screen uses
local shopNote = nil -- what the shopkeeper last said, shown on the shop screen
local gearNote = nil -- the same for the outfitter
local selected = 1
local waiting = false -- a choice has been sent to the server and nothing has come back yet
local screenCount = 0 -- goes up every time a screen opens or closes
local orbiting = false
local deathToken = 0

local function make(class, properties, parent)
	local instance = Instance.new(class)
	for key, value in properties do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function label(parent, properties)
	local merged = {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextColor3 = TEXT,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	for key, value in properties do
		merged[key] = value
	end
	return make("TextLabel", merged, parent)
end

-- Option buttons -----------------------------------------------------------------------

local function paint()
	for index, option in options do
		local chosen = index == selected
		option.button.Visible = index <= optionCount
		option.button.BackgroundColor3 = chosen and EMBER or (option.idle or PANEL)
		option.button.BackgroundTransparency = (chosen or option.idle) and 0 or 0.25
		option.title.TextColor3 = chosen and INK or (option.disabled and MUTED or TEXT)
		option.detail.TextColor3 = chosen and INK or MUTED
		if option.disabled and not chosen then
			option.button.BackgroundTransparency = 0.6
		end
		option.marker.Visible = chosen
		if option.tag then
			option.tag.TextColor3 = chosen and INK or ACCENT
		end
	end
end

local function highlight(index)
	if index ~= selected then
		selected = index
		Effects.menuTick()
		paint()
	end
end

local function activate(index)
	local option = options[index]
	if option and index <= optionCount and not waiting then
		selected = index
		paint()
		Effects.menuTick()
		option.run()
	end
end

local function makeOption(parent, list, order, height)
	local index = #list + 1
	local button = make("TextButton", {
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
	}, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, button)

	local option = {
		button = button,
		stroke = make("UIStroke", { Color = TEXT, Transparency = 0.7, Thickness = 1 }, button),
		marker = make("Frame", {
			Position = UDim2.fromOffset(0, 0),
			Size = UDim2.new(0, 6, 1, 0),
			BackgroundColor3 = INK,
			BorderSizePixel = 0,
			Visible = false,
		}, button),
		title = label(button, {
			Position = UDim2.fromOffset(22, height > 50 and 10 or 0),
			Size = UDim2.new(1, -30, 0, height > 50 and 28 or height),
			Font = Enum.Font.GothamBlack,
			TextSize = 22,
			Text = "",
		}),
		detail = label(button, {
			Position = UDim2.fromOffset(22, 38),
			Size = UDim2.new(1, -30, 0, 34),
			Font = Enum.Font.Gotham,
			TextSize = 14,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextColor3 = MUTED,
			Visible = height > 50,
			Text = "",
		}),
		run = function() end,
	}
	list[index] = option

	button.MouseEnter:Connect(function()
		if options == list then
			highlight(index)
		end
	end)
	button.Activated:Connect(function()
		if options == list then
			activate(index)
		end
	end)
	return option
end

-- Sends a choice to the server and holds the buttons until the screen changes. If the
-- server never answers, the buttons come back after a few seconds.
local function send(request)
	waiting = true
	local sentFrom = screenCount
	request()
	task.delay(6, function()
		if screenCount == sentFrom then
			waiting = false
			statusLabel.Text = ""
		end
	end)
end

-- The saved run's summary (see src/server/Saves.luau), or nil when there is none.
local function savedRun()
	local text = player:GetAttribute("SavedRun")
	if typeof(text) ~= "string" or text == "" then
		return nil
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(text)
	end)
	return ok and typeof(data) == "table" and data or nil
end

local SAVE_PLACES = {
	roblox = "Runs are kept on Roblox",
	studio = "Runs are kept on this computer",
	memory = "Runs are not kept after you leave (see README)",
}

-- Brings the Continue Run button and the note on where runs are kept up to date.
local function refreshSave()
	if not continueOption then
		return
	end
	local saved = savedRun()
	continueOption.disabled = saved == nil
	if saved then
		continueOption.detail.Text = string.format(
			"Level %d,  %d rounds cleared,  %d gold,  %d items,  %s.  You pick up in the shop.",
			saved.level or 1,
			saved.rounds or 0,
			saved.gold or 0,
			saved.items or 0,
			Format.clock(saved.seconds or 0)
		)
	else
		continueOption.detail.Text = "No saved run. The save door in the shop keeps a run for later."
	end
	saveNote.Text = SAVE_PLACES[player:GetAttribute("SaveKind") or ""] or ""
end

-- Building the screens -----------------------------------------------------------------

local function buildMain()
	mainFrame = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
	}, canvas)

	-- Darkens the left of the view so the text reads over the town behind it.
	local shade = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(12, 10, 18),
		BorderSizePixel = 0,
	}, mainFrame)
	make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.3),
			NumberSequenceKeypoint.new(0.45, 0.7),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, shade)

	label(mainFrame, {
		Position = UDim2.new(0, 64, 0.1, 0),
		Size = UDim2.fromOffset(640, 92),
		Font = Enum.Font.GothamBlack,
		TextSize = 88,
		TextColor3 = ACCENT,
		Text = Config.Title,
	})
	label(mainFrame, {
		Position = UDim2.new(0, 68, 0.1, 96),
		Size = UDim2.fromOffset(640, 24),
		TextSize = 18,
		TextColor3 = MUTED,
		Text = "Combat prototype   v" .. Config.Version,
	})

	local column = make("Frame", {
		Position = UDim2.new(0, 64, 0.1, 168),
		Size = UDim2.fromOffset(440, 400),
		BackgroundTransparency = 1,
	}, mainFrame)
	make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, column)
	label(column, {
		LayoutOrder = 0,
		Size = UDim2.new(1, 0, 0, 22),
		TextSize = 15,
		TextColor3 = ACCENT,
		Text = "CHOOSE WHAT TO PLAY",
	})

	-- 1: pick a saved run up again, in the shop yard where it was saved.
	continueOption = makeOption(column, mainOptions, 1, 84)
	continueOption.title.Text = "Continue Run"
	continueOption.run = function()
		if not savedRun() then
			statusLabel.Text = "No saved run. Walk through the save door in the shop to keep one."
			return
		end
		statusLabel.Text = "Picking up your run..."
		send(handlers.continue)
	end

	-- 2: a new run in town. With a run saved, it asks first, because that save is replaced.
	local newRun = makeOption(column, mainOptions, 2, 84)
	newRun.title.Text = "New Run:  " .. Config.Maps.Town.Name
	newRun.detail.Text = Config.Maps.Town.Blurb
	newRun.run = function()
		local saved = savedRun()
		if saved then
			Menus.confirmNewRun(saved)
		else
			statusLabel.Text = "Entering " .. Config.Maps.Town.Name .. "..."
			send(function()
				handlers.play("Town")
			end)
		end
	end

	-- 3: the training arena.
	local training = makeOption(column, mainOptions, 3, 84)
	training.title.Text = Config.Maps.Training.Name
	training.detail.Text = Config.Maps.Training.Blurb
	training.run = function()
		statusLabel.Text = "Entering " .. Config.Maps.Training.Name .. "..."
		send(function()
			handlers.play("Training")
		end)
	end
	statusLabel = label(column, {
		LayoutOrder = 50,
		Size = UDim2.new(1, 0, 0, 22),
		Font = Enum.Font.Gotham,
		TextSize = 14,
		TextColor3 = MUTED,
		Text = "",
	})

	-- The controls, always on the main menu.
	local rowHeight = 21
	local controls = make("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -64, 0.1, 8),
		Size = UDim2.fromOffset(500, 58 + #ControlsInfo * rowHeight),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
	}, mainFrame)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, controls)
	make("UIStroke", { Color = TEXT, Transparency = 0.7, Thickness = 1 }, controls)
	label(controls, {
		Position = UDim2.fromOffset(22, 14),
		Size = UDim2.new(1, -44, 0, 24),
		Font = Enum.Font.GothamBlack,
		TextSize = 20,
		TextColor3 = ACCENT,
		Text = "CONTROLS",
	})
	for index, entry in ControlsInfo do
		local y = 46 + (index - 1) * rowHeight
		label(controls, {
			Position = UDim2.fromOffset(22, y),
			Size = UDim2.fromOffset(170, rowHeight),
			TextSize = 15,
			Text = entry[1],
		})
		label(controls, {
			Position = UDim2.fromOffset(196, y),
			Size = UDim2.new(1, -212, 0, rowHeight),
			Font = Enum.Font.Gotham,
			TextSize = 15,
			TextColor3 = MUTED,
			Text = entry[2],
		})
	end

	-- Past runs, best first.
	local runsTop = 8 + 58 + #ControlsInfo * rowHeight + 14
	local runs = make("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -64, 0.1, runsTop),
		Size = UDim2.fromOffset(500, 78 + Config.Runs.Shown * rowHeight),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
	}, mainFrame)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, runs)
	make("UIStroke", { Color = TEXT, Transparency = 0.7, Thickness = 1 }, runs)
	label(runs, {
		Position = UDim2.fromOffset(22, 12),
		Size = UDim2.new(1, -44, 0, 24),
		Font = Enum.Font.GothamBlack,
		TextSize = 20,
		TextColor3 = ACCENT,
		Text = "YOUR RUNS",
	})
	saveNote = label(runs, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -22, 0, 17),
		Size = UDim2.fromOffset(300, 18),
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = MUTED,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})

	local columns = {
		{ "rank", "#", 22, 34 },
		{ "level", "LEVEL", 62, 70 },
		{ "kills", "ENEMIES", 140, 90 },
		{ "rounds", "ROUNDS", 238, 80 },
		{ "time", "TIME", 326, 70 },
		{ "tag", "", 400, 90 },
	}
	for _, column in columns do
		label(runs, {
			Position = UDim2.fromOffset(column[3], 42),
			Size = UDim2.fromOffset(column[4], rowHeight),
			TextSize = 13,
			TextColor3 = MUTED,
			Text = column[2],
		})
	end
	for index = 1, Config.Runs.Shown do
		local row = {}
		for _, column in columns do
			row[column[1]] = label(runs, {
				Position = UDim2.fromOffset(column[3], 42 + index * rowHeight),
				Size = UDim2.fromOffset(column[4], rowHeight),
				TextSize = column[1] == "tag" and 12 or 15,
				Visible = false,
				Text = "",
			})
		end
		runRows[index] = row
	end
	runsEmpty = label(runs, {
		Position = UDim2.fromOffset(22, 42 + rowHeight),
		Size = UDim2.new(1, -44, 0, 44),
		Font = Enum.Font.Gotham,
		TextSize = 15,
		TextColor3 = MUTED,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = "No runs yet. When a run in " .. Config.Maps.Town.Name .. " ends, it is listed here.",
	})

	label(mainFrame, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 64, 1, -36),
		Size = UDim2.fromOffset(700, 20),
		Font = Enum.Font.Gotham,
		TextSize = 14,
		TextColor3 = MUTED,
		Text = "Click a choice, or use W / S and Enter.",
	})
end

local function buildPrompt()
	promptFrame = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(16, 6, 8),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
	}, canvas)

	local card = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromOffset(600, 410),
		BackgroundTransparency = 1,
	}, promptFrame)
	promptTitle = label(card, {
		Size = UDim2.new(1, 0, 0, 72),
		Font = Enum.Font.GothamBlack,
		TextSize = 64,
		TextColor3 = ACCENT,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.5,
		Text = "",
	})
	promptDetail = label(card, {
		Position = UDim2.fromOffset(0, 78),
		Size = UDim2.new(1, 0, 0, 48), -- room for two lines
		TextSize = 19,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.5,
		Text = "",
	})

	promptColumn = make("Frame", {
		Position = UDim2.fromOffset(60, 130),
		Size = UDim2.new(1, -120, 0, 250),
		BackgroundTransparency = 1,
	}, card)
	make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, promptColumn)
	for order = 1, 4 do
		makeOption(promptColumn, promptOptions, order, 50)
	end

	-- What an item chest offers: taller rows, with room to say what each item does.
	choiceColumn = make("Frame", {
		Position = UDim2.fromOffset(20, 124),
		Size = UDim2.new(1, -40, 0, 280),
		BackgroundTransparency = 1,
		Visible = false,
	}, card)
	make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, choiceColumn)
	for order = 1, Config.Chests.Choices do
		local option = makeOption(choiceColumn, choiceOptions, order, 78)
		option.tag = label(option.button, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -16, 0, 14),
			Size = UDim2.fromOffset(140, 18),
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = ACCENT,
			Text = "",
		})
	end
end

-- The outfitter's screen: every item found this run, three to a row. Click one to equip
-- it or take it off.
local function buildGear()
	gearFrame = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(12, 10, 18),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Visible = false,
	}, canvas)

	local card = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(1220, 650),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
	}, gearFrame)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, card)
	make("UIStroke", { Color = TEXT, Transparency = 0.7, Thickness = 1 }, card)

	label(card, {
		Position = UDim2.fromOffset(28, 18),
		Size = UDim2.fromOffset(420, 40),
		Font = Enum.Font.GothamBlack,
		TextSize = 34,
		TextColor3 = ACCENT,
		Text = "EQUIP ITEMS",
	})
	gearSlots = label(card, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -28, 0, 24),
		Size = UDim2.fromOffset(360, 30),
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	gearDetail = label(card, {
		Position = UDim2.fromOffset(28, 62),
		Size = UDim2.new(1, -56, 0, 22),
		Font = Enum.Font.Gotham,
		TextSize = 15,
		TextColor3 = MUTED,
		Text = "",
	})

	-- Done is the first option so that the items, however many there are, follow it in
	-- one unbroken run for the Up and Down keys. It sits at the bottom of the card.
	local doneHolder = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -20),
		Size = UDim2.fromOffset(240, 46),
		BackgroundTransparency = 1,
	}, card)
	local done = makeOption(doneHolder, gearOptions, 1, 46)
	done.title.Text = "Done"
	done.idle = RAISED
	done.run = function()
		Menus.hide()
	end

	-- Room for every item there is: three columns, and as many rows as that takes.
	local columns, rowHeight, rowGap = 3, 52, 6
	local rows = math.ceil(#Gear.Items / columns)
	local grid = make("Frame", {
		Position = UDim2.fromOffset(28, 96),
		Size = UDim2.new(1, -56, 0, rows * (rowHeight + rowGap)),
		BackgroundTransparency = 1,
	}, card)
	make("UIGridLayout", {
		CellSize = UDim2.new(1 / columns, -7, 0, rowHeight),
		CellPadding = UDim2.fromOffset(10, rowGap),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)
	for order = 1, #Gear.Items do
		local option = makeOption(grid, gearOptions, order, 58)
		option.idle = RAISED
		option.title.Position = UDim2.fromOffset(18, 4)
		option.title.Size = UDim2.new(1, -124, 0, 22)
		option.title.TextSize = 17
		option.detail.Position = UDim2.fromOffset(18, 28)
		option.detail.Size = UDim2.new(1, -28, 0, 18)
		option.detail.TextSize = 12
		option.detail.TextWrapped = false
		option.detail.TextTruncate = Enum.TextTruncate.AtEnd
		option.tag = label(option.button, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12, 0, 6),
			Size = UDim2.fromOffset(100, 18),
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = ACCENT,
			Text = "",
		})
	end
end

-- The shop's screen: one row for each thing on sale. Used by Tallow in the shop yard and
-- by the supplies stand in the Training Arena.
local function buildShop()
	shopFrame = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(12, 10, 18),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Visible = false,
	}, canvas)

	-- Room for every drink and both of the visit's items.
	local rowHeight, rowGap = 52, 6
	local rows = #Config.ItemOrder + Config.Shop.ItemCount
	local card = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(760, 96 + rows * (rowHeight + rowGap) + 80),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
	}, shopFrame)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, card)
	make("UIStroke", { Color = TEXT, Transparency = 0.7, Thickness = 1 }, card)

	shopTitle = label(card, {
		Position = UDim2.fromOffset(28, 18),
		Size = UDim2.fromOffset(420, 40),
		Font = Enum.Font.GothamBlack,
		TextSize = 34,
		TextColor3 = ACCENT,
		Text = "SHOP",
	})
	shopGold = label(card, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -28, 0, 24),
		Size = UDim2.fromOffset(280, 30),
		TextSize = 20,
		TextColor3 = GOLD,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	shopDetail = label(card, {
		Position = UDim2.fromOffset(28, 62),
		Size = UDim2.new(1, -56, 0, 22),
		Font = Enum.Font.Gotham,
		TextSize = 15,
		TextColor3 = MUTED,
		Text = "",
	})

	-- Done is the first option, as on the equip screen, and sits at the bottom of the card.
	local doneHolder = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -20),
		Size = UDim2.fromOffset(240, 46),
		BackgroundTransparency = 1,
	}, card)
	local done = makeOption(doneHolder, shopOptions, 1, 46)
	done.title.Text = "Done"
	done.idle = RAISED
	done.run = function()
		Menus.hide()
	end

	local list = make("Frame", {
		Position = UDim2.fromOffset(28, 96),
		Size = UDim2.new(1, -56, 0, rows * (rowHeight + rowGap)),
		BackgroundTransparency = 1,
	}, card)
	make("UIListLayout", { Padding = UDim.new(0, rowGap), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	for order = 1, rows do
		local option = makeOption(list, shopOptions, order, rowHeight)
		option.idle = RAISED
		option.title.Position = UDim2.fromOffset(18, 4)
		option.title.Size = UDim2.new(1, -180, 0, 22)
		option.title.TextSize = 17
		option.detail.Position = UDim2.fromOffset(18, 28)
		option.detail.Size = UDim2.new(1, -28, 0, 18)
		option.detail.TextSize = 12
		option.detail.TextWrapped = false
		option.detail.TextTruncate = Enum.TextTruncate.AtEnd
		option.tag = label(option.button, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -14, 0, 6),
			Size = UDim2.fromOffset(150, 18),
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = ACCENT,
			Text = "",
		})
	end
end

-- Input --------------------------------------------------------------------------------

local function onNavigate(_, state, input)
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Sink
	end

	local key = input.KeyCode
	if key == Enum.KeyCode.Up or key == Enum.KeyCode.W or key == Enum.KeyCode.DPadUp then
		highlight((selected - 2) % optionCount + 1)
	elseif key == Enum.KeyCode.Down or key == Enum.KeyCode.S or key == Enum.KeyCode.DPadDown then
		highlight(selected % optionCount + 1)
	else
		activate(selected)
	end
	return Enum.ContextActionResult.Sink
end

local function bindNavigation(steering)
	local keys = {
		Enum.KeyCode.Up,
		Enum.KeyCode.Down,
		Enum.KeyCode.DPadUp,
		Enum.KeyCode.DPadDown,
		Enum.KeyCode.Return,
		Enum.KeyCode.KeypadEnter,
		Enum.KeyCode.ButtonA,
	}
	if not steering then
		-- W and S are free to move the cursor when there is no character to walk.
		table.insert(keys, Enum.KeyCode.W)
		table.insert(keys, Enum.KeyCode.S)
	end
	ContextActionService:BindActionAtPriority(
		ACTION_NAVIGATE,
		onNavigate,
		false,
		Enum.ContextActionPriority.High.Value + 10,
		table.unpack(keys)
	)
end

-- The main menu's backdrop: a slow circle above the town.
local function orbit()
	local view = Config.Town.MenuCamera
	local focus = Config.Town.Origin + view.Focus
	local angle = os.clock() / view.SecondsPerLap * math.pi * 2
	local eye = focus + Vector3.new(math.cos(angle) * view.Radius, view.Height, math.sin(angle) * view.Radius)

	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(eye, focus)
end

-- Showing and hiding -------------------------------------------------------------------

local function open(name, list, steering, count)
	if orbiting and name ~= "main" and name ~= "newrun" then
		orbiting = false
		RunService:UnbindFromRenderStep(CAMERA_STEP)
		Workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	end
	ContextActionService:UnbindAction(ACTION_NAVIGATE)

	screenCount += 1
	current = name
	options = list or {}
	optionCount = count or #options
	selected = 1
	waiting = false
	mainFrame.Visible = name == "main"
	gearFrame.Visible = name == "gear"
	shopFrame.Visible = name == "shop"
	promptFrame.Visible = name ~= nil and name ~= "main" and name ~= "gear" and name ~= "shop"
	promptColumn.Visible = options == promptOptions
	choiceColumn.Visible = options == choiceOptions

	if name then
		paint()
		bindNavigation(steering)
	end
	handlers.changed()
end

-- Fills in the card: a title, one line under it, and up to four choices of { text, action }.
local function writePrompt(title, detail, choices)
	promptTitle.Text = title
	promptDetail.Text = detail
	for index, choice in choices do
		promptOptions[index].title.Text = choice[1]
		promptOptions[index].run = choice[2]
	end
end

-- Shows the card over a dimmed view. tint is how see-through the dimming is.
local function showPrompt(name, title, detail, tint, choices, steering)
	writePrompt(title, detail, choices)
	promptFrame.BackgroundTransparency = 1
	TweenService:Create(promptFrame, TweenInfo.new(0.4), { BackgroundTransparency = tint }):Play()
	open(name, promptOptions, steering, #choices)
end

-- The leaderboard --------------------------------------------------------------------

local function refreshRuns()
	local ok, runs = pcall(function()
		return HttpService:JSONDecode(player:GetAttribute("Runs") or "[]")
	end)
	if not ok or typeof(runs) ~= "table" then
		runs = {}
	end

	runsEmpty.Visible = #runs == 0
	for index, row in runRows do
		local run = runs[index]
		for _, cell in row do
			cell.Visible = run ~= nil
			cell.TextColor3 = run and run.latest and ACCENT or TEXT
		end
		if run then
			row.rank.Text = tostring(index)
			row.level.Text = tostring(run.level)
			row.kills.Text = tostring(run.kills)
			row.rounds.Text = tostring(run.rounds)
			row.time.Text = Format.clock(run.seconds)
			row.tag.Text = run.latest and "LAST RUN" or ""
		end
	end
end

-- The shop ---------------------------------------------------------------------------

local function inTraining()
	return player:GetAttribute("Mode") == "Training"
end

-- Whether a shop or a stand is in reach: the shop yard, or anywhere in the Training Arena.
local function atStand()
	return player:GetAttribute("InShop") == true or inTraining()
end

-- What a drink does, in a few words.
local function drinkText(def)
	if def.Heals == math.huge and def.Magic == math.huge then
		return "Restores all your HP and MP."
	elseif def.Heals then
		return string.format("Restores %d HP.", def.Heals)
	end
	return string.format("Restores %d MP.", def.Magic)
end

-- Fills in the shop screen: the drinks in stock, then this visit's items. Everything at
-- the Training Arena's stand is free. Returns how many options it uses.
local function writeShop()
	local training = inTraining()
	local gold = player:GetAttribute("Gold") or 0
	local index = 1
	table.clear(shopRows)
	shopRows[1] = "Done"

	local function row(id)
		index += 1
		shopRows[index] = id
		return shopOptions[index]
	end

	for _, name in Config.ItemOrder do
		if Gear.stocked(player, name) then
			local def = Config.Items[name]
			local price = training and 0 or Config.Shop.Prices[name]
			local carried = player:GetAttribute("Item_" .. name) or 0
			local option = row(name)
			option.title.Text = def.Name
			option.detail.Text = string.format("%s  You carry %d of %d.", drinkText(def), carried, def.Max)
			option.tag.Text = training and "FREE" or price .. " gold"
			option.disabled = carried >= def.Max or gold < price
			option.run = function()
				if (player:GetAttribute("Item_" .. name) or 0) >= def.Max then
					shopNote = "You cannot carry any more of those."
				elseif (player:GetAttribute("Gold") or 0) < price then
					shopNote = "Not enough gold for that."
				else
					shopNote = training and "One " .. string.lower(def.Name) .. "." or "One " .. string.lower(def.Name) .. ". Thank you!"
					handlers.buy(name)
				end
				Menus.refreshShop()
			end
		end
	end

	-- A couple of items a visit, chosen when the player arrived. One of each.
	if not training then
		local price = Config.Shop.ItemPrice
		local sold = Gear.sold(player)
		for _, id in Gear.onSale(player) do
			local item = Gear.ById[id]
			local gone = table.find(sold, id) ~= nil
			local option = row(id)
			option.title.Text = item.Name
			option.detail.Text = item.Text
			option.tag.Text = gone and "SOLD" or price .. " gold"
			option.disabled = gone or gold < price
			option.run = function()
				if table.find(Gear.sold(player), id) then
					shopNote = "That was my only one. I will have something new next time."
				elseif (player:GetAttribute("Gold") or 0) < price then
					shopNote = "Not enough gold for the " .. item.Name .. "."
				else
					shopNote = "The " .. item.Name .. " is yours. Wick, over there, can equip it."
					handlers.buy("Gear", id)
				end
				Menus.refreshShop()
			end
		end
	end

	shopTitle.Text = training and "SUPPLIES" or "SHOP"
	shopGold.Text = training and "" or gold .. " gold"
	shopDetail.Text = shopNote or ""
	return index
end

-- What the shopkeeper says first: what is new today, or what is still to come.
local function shopGreeting()
	if inTraining() then
		return "Everything here is free. Take what you need."
	end
	local rounds = player:GetAttribute("RoundsCleared") or 0
	local later = Config.Shop.FromRounds
	if rounds < later.MegaPotion then
		return string.format("Mega Potions and Mega Ethers once you have cleared %d rounds.", later.MegaPotion)
	elseif rounds < later.Elixir then
		return string.format("Elixirs once you have cleared %d rounds.", later.Elixir)
	end
	return "What will it be?"
end

-- Keeps the shop screen's prices, counts and gold current while it is open.
function Menus.refreshShop()
	if current == "shop" then
		optionCount = writeShop()
		selected = math.min(selected, optionCount)
		paint()
	end
end

-- Opened by talking to the shopkeeper, or at the supplies stand in the Training Arena.
function Menus.showShop()
	if current == nil and atStand() then
		shopNote = shopGreeting()
		local count = writeShop()
		open("shop", shopOptions, true, count)
		selected = math.min(2, count) -- the first thing on sale rather than Done
		paint()
	end
end

-- Which option on the shop screen sells a drink (by name) or an item (by id), or nil.
-- The automated play test finds its way round the shop with this.
function Menus.shopRow(id)
	return table.find(shopRows, id)
end

-- The outfitter ----------------------------------------------------------------------

-- Fills in the equip screen from the player's inventory. Returns how many options it uses.
local function writeGear()
	local owned = Gear.owned(player)
	local equipped = Gear.equipped(player)

	for index, id in owned do
		local option = gearOptions[index + 1]
		local item = Gear.ById[id]
		local on = table.find(equipped, id) ~= nil
		option.title.Text = item.Name
		option.detail.Text = item.Text
		option.tag.Text = on and "EQUIPPED" or ""
		option.stroke.Color = on and ACCENT or TEXT
		option.stroke.Transparency = on and 0 or 0.7
		option.stroke.Thickness = on and 2 or 1
		option.run = function()
			local worn = Gear.equipped(player)
			local blocker = Gear.blocker(worn, id)
			if table.find(worn, id) then
				gearNote = item.Name .. " taken off."
				handlers.equip(id, false)
			elseif blocker then
				gearNote = "Only one combo art at a time. Take off the " .. blocker.Name .. " first."
			elseif #worn >= Gear.slots(player) then
				gearNote = "Every slot is in use. Take something off first."
			else
				gearNote = item.Name .. " equipped."
				handlers.equip(id, true)
			end
			Menus.refreshGear()
		end
	end

	if inTraining() then
		gearSlots.Text = string.format("%d of %d items equipped", #equipped, #owned)
	else
		gearSlots.Text = string.format("%d of %d slots in use", #equipped, Gear.slots(player))
	end
	if #owned == 0 then
		gearDetail.Text = "You have no items yet. Item chests in town hold them."
	else
		gearDetail.Text = gearNote or "Click an item to equip it or take it off. Only equipped items give their skill."
	end
	return #owned + 1
end

-- Keeps the equip screen current while it is open.
function Menus.refreshGear()
	if current == "gear" then
		optionCount = writeGear()
		selected = math.min(selected, optionCount)
		paint()
	end
end

-- Opened by talking to the outfitter, or at the equipment stand in the Training Arena.
function Menus.showGear()
	if current == nil and atStand() then
		gearNote = nil
		local count = writeGear()
		open("gear", gearOptions, true, count)
		selected = math.min(2, count) -- the first item, if there is one, rather than Done
		paint()
	end
end

-- An item chest ------------------------------------------------------------------------

-- Offers the items in an opened chest. One must be picked; there is no way to back out.
function Menus.showChoice(ids)
	if current == "main" or current == "death" then
		return
	end

	local count = math.min(#ids, #choiceOptions)
	local worn = Gear.equipped(player)
	for index = 1, count do
		local item = Gear.ById[ids[index]]
		local option = choiceOptions[index]
		local blocker = Gear.blocker(worn, item.Id)
		option.title.Text = item.Name
		option.detail.Text = item.Text
		if blocker then
			-- A second combo art waits in the inventory, whatever the line above says.
			option.detail.Text = item.Text .. " Not equipped while you have the " .. blocker.Name .. " on."
		end
		option.tag.Text = string.upper(item.Kind)
		option.run = function()
			handlers.pickGear(item.Id)
			Menus.hide()
		end
	end

	promptTitle.Text = "ITEM CHEST"
	if Gear.equipsNext(player) then
		promptDetail.Text = "Choose one. It goes into an empty slot, ready to use. You are safe while you choose."
	else
		promptDetail.Text = "Choose one to keep. Every slot is full: swap items at the shop. You are safe while you choose."
	end
	promptFrame.BackgroundTransparency = 1
	TweenService:Create(promptFrame, TweenInfo.new(0.4), { BackgroundTransparency = 0.5 }):Play()
	open("choice", choiceOptions, true, count)
end

-- Shows a line on the main menu: now if it is up, otherwise the next time it opens.
function Menus.flash(text)
	if current == "main" then
		statusLabel.Text = text
	else
		pendingStatus = text
	end
end

-- With a run saved, a new run would replace it, so this asks first.
function Menus.confirmNewRun(saved)
	local detail = string.format(
		"Your saved run (level %d, %d rounds cleared) will be lost.",
		saved.level or 1,
		saved.rounds or 0
	)
	showPrompt("newrun", "NEW RUN?", detail, 0.55, {
		{
			"Start a New Run",
			function()
				send(function()
					handlers.play("Town")
				end)
			end,
		},
		{ "Keep My Saved Run", Menus.showMain },
	}, false)
end

function Menus.showMain()
	deathToken += 1
	statusLabel.Text = pendingStatus or ""
	pendingStatus = nil
	refreshRuns()
	refreshSave()
	open("main", mainOptions, false)
	if continueOption.disabled then
		selected = 2 -- with nothing to continue, the cursor starts on New Run
		paint()
	end
	if not orbiting then
		orbiting = true
		RunService:BindToRenderStep(CAMERA_STEP, Enum.RenderPriority.Camera.Value + 2, orbit)
	end
end

-- Shown a moment after the character dies.
function Menus.showDeath()
	deathToken += 1
	local token = deathToken
	task.delay(DEATH_DELAY, function()
		if token ~= deathToken or current == "main" then
			return
		end

		local inTown = player:GetAttribute("Mode") == "Town"
		local detail = "The dummies win this round."
		if inTown then
			detail = string.format(
				"Level %d,  %d enemies defeated,  %d rounds cleared,  %s alive.",
				player:GetAttribute("Level") or 1,
				player:GetAttribute("Kills") or 0,
				player:GetAttribute("RoundsCleared") or 0,
				Format.clock(player:GetAttribute("RunTime") or 0)
			)
		end
		showPrompt("death", "DEFEATED", detail, 0.4, {
			{
				inTown and "Restart from Level 1" or "Try Again",
				function()
					send(handlers.restart)
				end,
			},
			{
				"Main Menu",
				function()
					send(handlers.mainMenu)
				end,
			},
		}, false)
	end)
end

-- Asks whether to leave for the main menu. In the shop yard, leaving saves the run.
function Menus.askToLeave()
	local inTown = player:GetAttribute("Mode") == "Town"
	if inTown and player:GetAttribute("InShop") then
		showPrompt("leave", "LEAVE?", "Your run will be saved here, ready to continue from the main menu.", 0.55, {
			{ "Keep Playing", Menus.hide },
			{
				"Save and Quit",
				function()
					send(handlers.saveAndQuit)
				end,
			},
		}, true)
		return
	end

	local detail = "Back to the main menu."
	if inTown and savedRun() then
		detail = "You can continue from your last save in the shop. What you earned since is lost."
	elseif inTown then
		detail = "This run will end here and will not be listed."
	end
	showPrompt("leave", "LEAVE?", detail, 0.55, {
		{ "Keep Playing", Menus.hide },
		{
			"Main Menu",
			function()
				send(handlers.mainMenu)
			end,
		},
	}, true)
end

function Menus.hide()
	deathToken += 1
	if current then
		open(nil)
	end
end

-- Which screen is up: "main", "newrun", "death", "leave", "shop", "gear", "choice", or nil.
function Menus.current()
	return current
end

-- Picks an option on the current screen by its position, as a click would.
-- The automated play test drives the menus through this.
function Menus.choose(index)
	activate(index)
end

-- callbacks: play(mode), continue(), restart(), mainMenu(), saveAndQuit(), buy(item, id),
-- equip(id, on), pickGear(id), canLeave() and changed().
function Menus.init(callbacks)
	handlers = callbacks

	gui = make("ScreenGui", {
		Name = "EmberfallScreens",
		DisplayOrder = 10,
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))
	canvas = Fit.canvas(gui)
	buildMain()
	buildPrompt()
	buildGear()
	buildShop()

	player:GetAttributeChangedSignal("Runs"):Connect(refreshRuns)
	for _, name in { "SavedRun", "SaveKind" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			refreshSave()
			if current == "main" then
				paint()
			end
		end)
	end
	player:GetAttributeChangedSignal("Gold"):Connect(Menus.refreshShop)
	for item in Config.Shop.Prices do
		player:GetAttributeChangedSignal("Item_" .. item):Connect(Menus.refreshShop)
	end
	for _, name in { "GearOwned", "GearEquipped", "GearSlots" } do
		player:GetAttributeChangedSignal(name):Connect(Menus.refreshGear)
	end
	for _, name in { "ShopItems", "ShopSold" } do
		player:GetAttributeChangedSignal(name):Connect(Menus.refreshShop)
	end
	-- Walking out through the door closes the shop and equip screens.
	player:GetAttributeChangedSignal("InShop"):Connect(function()
		if (current == "shop" or current == "gear") and not atStand() then
			Menus.hide()
		end
	end)

	-- M (or the gamepad's Select button) asks whether to leave for the main menu.
	ContextActionService:BindAction(ACTION_LEAVE, function(_, state)
		if state == Enum.UserInputState.Begin and not UserInputService:GetFocusedTextBox() then
			if current == "leave" then
				Menus.hide()
			elseif current == nil and handlers.canLeave() then
				Menus.askToLeave()
			end
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.M, Enum.KeyCode.ButtonSelect)
end

return Menus
