-- Builds and updates the on-screen interface from code.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Format = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Format"))
local Gear = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Gear"))
local ControlsInfo = require(script.Parent.ControlsInfo)
local Fit = require(script.Parent.Fit)
local Targeting = require(script.Parent.Targeting)

local HUD = {}

local PANEL = Color3.fromRGB(24, 20, 30)
local TEXT = Color3.fromRGB(250, 244, 232)
local HEALTH = Color3.fromRGB(255, 142, 58)
local MAGIC = Color3.fromRGB(70, 196, 214)
local ENEMY = Color3.fromRGB(226, 76, 84)
local ACCENT = Color3.fromRGB(255, 208, 120)
local XP = Color3.fromRGB(80, 146, 255) -- the same blue as the orbs
local GOLD = Color3.fromRGB(255, 204, 70)
local BOSS = Color3.fromRGB(214, 54, 64)

local TARGET_LINGER = 4
local COMBO_LINGER = 2.5
local AREA_LINGER = 2.6

local controlLines = { Config.Title .. " " .. Config.Version }
for _, entry in ControlsInfo do
	table.insert(controlLines, entry[1] .. "   " .. entry[2])
end
local CONTROLS_TEXT = table.concat(controlLines, "\n")

local player = Players.LocalPlayer

local gui, healthBar, magicBar, targetPanel, targetBar, targetName
local comboLabel, comboCaption, banner, notice, vignette, controls
local healthText, magicText, areaLabel, areaRule
local progressPanel, levelLabel, xpBar, xpLabel, killsLabel
local roundLabel, roundsLabel, timeLabel, goldLabel, itemsLabel
local bossPanel, bossName, bossBar

local shownHealth, shownMagic, shownTarget, shownXP, shownBoss = 1, 1, 1, 0, 1
local target, targetExpires = nil, 0
local comboCount, comboExpires = 0, 0
local areaShown, areaExpires = nil, 0

local function make(class, properties, parent)
	local instance = Instance.new(class)
	for key, value in properties do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function tween(instance, duration, goal)
	TweenService:Create(instance, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
end

local function makeBar(parent, position, size, color)
	local back = make("Frame", {
		Position = position,
		Size = size,
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
	}, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, back)
	make("UIStroke", { Color = TEXT, Transparency = 0.7, Thickness = 1 }, back)

	local fill = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
	}, back)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, fill)
	return fill
end

local function makeText(parent, properties)
	local merged = {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextColor3 = TEXT,
		TextStrokeTransparency = 0.55,
	}
	for key, value in properties do
		merged[key] = value
	end
	return make("TextLabel", merged, parent)
end

function HUD.init()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)

	gui = make("ScreenGui", {
		Name = "EmberfallHUD",
		Enabled = false, -- shown once a map is being played
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))
	local canvas = Fit.canvas(gui)

	vignette = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(200, 30, 30),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, canvas)

	local vitals = make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 28, 1, -28),
		Size = UDim2.fromOffset(340, 56),
		BackgroundTransparency = 1,
	}, canvas)
	healthBar = makeBar(vitals, UDim2.fromOffset(0, 0), UDim2.fromOffset(340, 26), HEALTH)
	magicBar = makeBar(vitals, UDim2.fromOffset(0, 34), UDim2.fromOffset(250, 16), MAGIC)
	healthText = makeText(vitals, {
		Position = UDim2.fromOffset(350, 0),
		Size = UDim2.fromOffset(150, 26),
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})
	magicText = makeText(vitals, {
		Position = UDim2.fromOffset(260, 34),
		Size = UDim2.fromOffset(150, 16),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})

	-- The run so far, top left: level, XP, the round, kills, rounds cleared, time, gold
	-- and items.
	-- Only shown on maps where enemies give XP.
	progressPanel = make("Frame", {
		Position = UDim2.fromOffset(28, 84), -- clear of Roblox's own buttons in the corner
		Size = UDim2.fromOffset(330, 174),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Visible = false,
	}, canvas)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, progressPanel)
	make("UIStroke", { Color = TEXT, Transparency = 0.75, Thickness = 1 }, progressPanel)
	makeText(progressPanel, {
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.fromOffset(84, 16),
		TextSize = 13,
		TextColor3 = ACCENT,
		Text = "LEVEL",
	})
	levelLabel = makeText(progressPanel, {
		Position = UDim2.fromOffset(12, 22),
		Size = UDim2.fromOffset(84, 48),
		Font = Enum.Font.GothamBlack,
		TextSize = 44,
		Text = "1",
	})
	xpBar = makeBar(progressPanel, UDim2.fromOffset(108, 14), UDim2.fromOffset(208, 10), XP)
	xpLabel = makeText(progressPanel, {
		Position = UDim2.fromOffset(108, 30),
		Size = UDim2.fromOffset(208, 18),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})
	roundLabel = makeText(progressPanel, {
		Position = UDim2.fromOffset(12, 78),
		Size = UDim2.fromOffset(306, 20),
		TextSize = 15,
		TextColor3 = ACCENT,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})

	local function stat(x, y, color)
		return makeText(progressPanel, {
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(150, 18),
			TextSize = 14,
			TextColor3 = color or TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "",
		})
	end
	killsLabel = stat(12, 102)
	roundsLabel = stat(174, 102)
	timeLabel = stat(12, 124)
	goldLabel = stat(174, 124, GOLD)
	itemsLabel = stat(12, 146)
	itemsLabel.Size = UDim2.fromOffset(306, 18)

	-- The name of the district you have just walked into, top right.
	areaLabel = makeText(canvas, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -32, 0, 56),
		Size = UDim2.fromOffset(420, 40),
		Font = Enum.Font.GothamBlack,
		TextSize = 30,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		Text = "",
	})
	areaRule = make("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -32, 0, 98),
		Size = UDim2.fromOffset(260, 2),
		BackgroundColor3 = ACCENT,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, canvas)

	targetPanel = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 56),
		Size = UDim2.fromOffset(340, 46),
		BackgroundTransparency = 1,
		Visible = false,
	}, canvas)
	targetName = makeText(targetPanel, {
		Size = UDim2.new(1, 0, 0, 22),
		TextSize = 18,
		Text = "",
	})
	targetBar = makeBar(targetPanel, UDim2.fromOffset(0, 26), UDim2.fromOffset(340, 12), ENEMY)

	-- A boss's name and health, wide across the top while it is fought. The target panel
	-- moves down out of its way.
	bossPanel = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 50),
		Size = UDim2.fromOffset(640, 52),
		BackgroundTransparency = 1,
		Visible = false,
	}, canvas)
	bossName = makeText(bossPanel, {
		Size = UDim2.new(1, 0, 0, 26),
		Font = Enum.Font.GothamBlack,
		TextSize = 22,
		TextColor3 = ACCENT,
		Text = "",
	})
	bossBar = makeBar(bossPanel, UDim2.fromOffset(0, 30), UDim2.fromOffset(640, 18), BOSS)

	comboLabel = makeText(canvas, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -48, 0.42, 0),
		Size = UDim2.fromOffset(220, 72),
		Font = Enum.Font.GothamBlack,
		TextSize = 64,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = ACCENT,
		Text = "",
	})
	comboCaption = makeText(canvas, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -48, 0.42, 34),
		Size = UDim2.fromOffset(220, 24),
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})

	banner = makeText(canvas, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.26),
		Size = UDim2.fromOffset(600, 80),
		Font = Enum.Font.GothamBlack,
		TextSize = 54,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		Text = "",
	})

	notice = makeText(canvas, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.64),
		Size = UDim2.fromOffset(500, 40),
		Font = Enum.Font.GothamBlack,
		TextSize = 30,
		TextColor3 = ACCENT,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		Text = "",
	})

	controls = makeText(canvas, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -24),
		Size = UDim2.fromOffset(420, 290),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextTransparency = 0.15,
		Text = CONTROLS_TEXT,
	})

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.H then
			controls.Visible = not controls.Visible
		end
	end)
end

-- The whole interface: hidden on the main menu.
function HUD.setVisible(visible)
	gui.Enabled = visible
end

-- The level, XP and kill panel.
function HUD.setProgressVisible(visible)
	progressPanel.Visible = visible
end

-- Fades in the name of an area, then lets it fade out again.
function HUD.area(name)
	if name == areaShown then
		return
	end
	areaShown = name
	if not name then
		return
	end
	areaLabel.Text = name
	areaExpires = os.clock() + AREA_LINGER
	tween(areaLabel, 0.35, { TextTransparency = 0, TextStrokeTransparency = 0.4 })
	tween(areaRule, 0.35, { BackgroundTransparency = 0.1 })
end

function HUD.setTarget(model)
	target = model
	targetExpires = os.clock() + TARGET_LINGER
end

function HUD.addCombo(count)
	comboCount += count
	comboExpires = os.clock() + COMBO_LINGER
	comboLabel.Text = tostring(comboCount)
	comboCaption.Text = comboCount == 1 and "HIT" or "HITS"
	comboLabel.TextSize = 84
	tween(comboLabel, 0.14, { TextSize = 64 })
end

local function flashText(label, text, hold)
	label.Text = text
	label.TextTransparency = 0
	label.TextStrokeTransparency = 0.4
	task.delay(hold, function()
		if label.Text == text then
			tween(label, 0.4, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end
	end)
end

function HUD.banner(text)
	flashText(banner, text, 1.2)
end

-- hold: seconds the line stays up before fading (short by default).
function HUD.notice(text, hold)
	flashText(notice, text, hold or 0.5)
end

function HUD.damageFlash()
	vignette.BackgroundTransparency = 0.72
	tween(vignette, 0.35, { BackgroundTransparency = 1 })
end

local function approach(current, goal, dt)
	return current + (goal - current) * (1 - math.exp(-14 * dt))
end

-- lockedTarget always keeps the target panel open.
function HUD.update(dt, humanoid, lockedTarget)
	local healthRatio = 0
	if humanoid and humanoid.MaxHealth > 0 then
		healthRatio = math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
	end
	shownHealth = approach(shownHealth, healthRatio, dt)
	healthBar.Size = UDim2.fromScale(shownHealth, 1)
	if humanoid then
		healthText.Text = string.format("HP  %d / %d", math.ceil(humanoid.Health), humanoid.MaxHealth)
	end

	local maxMagic = player:GetAttribute("MaxMP") or 100
	local magic = player:GetAttribute("MP") or 0
	shownMagic = approach(shownMagic, math.clamp(magic / maxMagic, 0, 1), dt)
	magicBar.Size = UDim2.fromScale(shownMagic, 1)
	magicText.Text = string.format("MP  %d / %d", math.floor(magic), maxMagic)

	if progressPanel.Visible then
		local xp = player:GetAttribute("XP") or 0
		local needed = player:GetAttribute("XPToNext") or 1
		shownXP = approach(shownXP, math.clamp(xp / needed, 0, 1), dt)
		xpBar.Size = UDim2.fromScale(shownXP, 1)
		levelLabel.Text = tostring(player:GetAttribute("Level") or 1)
		xpLabel.Text = string.format("Next level in %d XP", math.max(0, needed - xp))
		killsLabel.Text = string.format("Enemies defeated  %d", player:GetAttribute("Kills") or 0)
		roundsLabel.Text = string.format("Rounds cleared  %d", player:GetAttribute("RoundsCleared") or 0)
		timeLabel.Text = "Time alive  " .. Format.clock(player:GetAttribute("RunTime") or 0)
		goldLabel.Text = string.format("Gold  %d", player:GetAttribute("Gold") or 0)
		itemsLabel.Text = string.format(
			"Items  %d found,  %d of %d equipped",
			#Gear.owned(player),
			#Gear.equipped(player),
			Gear.slots(player)
		)

		local round = player:GetAttribute("Round") or 0
		local left = player:GetAttribute("EnemiesLeft") or 0
		if player:GetAttribute("InShop") then
			roundLabel.Text = "AT THE SHOP"
		elseif player:GetAttribute("InBoss") then
			roundLabel.Text = string.format("BOSS ROUND %d", round)
		elseif round == 0 then
			roundLabel.Text = "GET READY"
		elseif left > 0 then
			roundLabel.Text = string.format("ROUND %d     %d %s left", round, left, left == 1 and "enemy" or "enemies")
		else
			roundLabel.Text = string.format("ROUND %d CLEARED", round)
		end
	end

	local now = os.clock()
	if areaExpires > 0 and now > areaExpires then
		areaExpires = 0
		tween(areaLabel, 0.6, { TextTransparency = 1, TextStrokeTransparency = 1 })
		tween(areaRule, 0.6, { BackgroundTransparency = 1 })
	end
	-- The boss being fought, if the player is in the arena with one.
	local boss = nil
	if player:GetAttribute("InBoss") then
		for _, model in CollectionService:GetTagged("Boss") do
			if Targeting.isAlive(model) then
				boss = model
				break
			end
		end
	end
	bossPanel.Visible = boss ~= nil
	if boss then
		bossName.Text = string.upper(boss:GetAttribute("DisplayName") or boss.Name)
		local ratio = math.clamp(boss:GetAttribute("HP") / (boss:GetAttribute("MaxHP") or 1), 0, 1)
		shownBoss = approach(shownBoss, ratio, dt)
		bossBar.Size = UDim2.fromScale(shownBoss, 1)
	else
		shownBoss = 1
	end
	targetPanel.Position = UDim2.new(0.5, 0, 0, boss and 112 or 56)

	local showing = lockedTarget
	if not showing and now < targetExpires then
		showing = target
	end
	if showing == boss then
		showing = nil -- its bar is already up
	end

	if Targeting.isAlive(showing) then
		targetPanel.Visible = true
		targetName.Text = showing:GetAttribute("DisplayName") or showing.Name
		local ratio = math.clamp(showing:GetAttribute("HP") / (showing:GetAttribute("MaxHP") or 1), 0, 1)
		shownTarget = approach(shownTarget, ratio, dt)
		targetBar.Size = UDim2.fromScale(shownTarget, 1)
	else
		targetPanel.Visible = false
		shownTarget = 1
	end

	if comboCount > 0 and now > comboExpires then
		comboCount = 0
		comboLabel.Text = ""
		comboCaption.Text = ""
	end
end

return HUD
