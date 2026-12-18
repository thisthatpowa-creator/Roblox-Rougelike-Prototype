-- Purely local hit feedback: sparks, shockwaves, damage numbers, flashes and sounds.

local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Effects = {}

local EMBER = Color3.fromRGB(255, 150, 60)
local GOLD = Color3.fromRGB(255, 226, 140)
local WHITE = Color3.fromRGB(255, 255, 255)
local TEAL = Color3.fromRGB(120, 240, 220)
local GREEN = Color3.fromRGB(120, 255, 130)
local RED = Color3.fromRGB(255, 90, 80)
local BLUE = Color3.fromRGB(110, 170, 255)
local THUNDER = Color3.fromRGB(226, 214, 255)
local ICE = Color3.fromRGB(150, 225, 255)
local WIND = Color3.fromRGB(190, 245, 210)
local VIOLET = Color3.fromRGB(190, 150, 240)
local SHIELD = Color3.fromRGB(120, 200, 255)

-- These ship with the Roblox client, so no uploaded audio is needed.
local SOUND_IMPACT = "rbxasset://sounds/impact_explosion_03.mp3"
local SOUND_JUMP = "rbxasset://sounds/action_jump.mp3"
local SOUND_HURT = "rbxasset://sounds/ouch.ogg"
local SOUND_TICK = "rbxasset://sounds/volume_slider.ogg"

local folder = Instance.new("Folder")
folder.Name = "LocalEffects"
folder.Parent = Workspace

local function fxPart(shape, size, cframe, color)
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = folder
	return part
end

local function tween(instance, duration, goal, style)
	local info = TweenInfo.new(duration, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(instance, info, goal):Play()
end

local function playSound(id, speed, volume)
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.PlaybackSpeed = speed
	sound.Volume = volume
	sound.Parent = SoundService
	sound:Play()
	Debris:AddItem(sound, 3)
end

local function burst(position, color, shardCount, reach)
	local core = fxPart(Enum.PartType.Ball, Vector3.one * 1.2, CFrame.new(position), color)
	tween(core, 0.16, { Size = Vector3.one * (reach * 0.7), Transparency = 1 })
	Debris:AddItem(core, 0.2)

	for _ = 1, shardCount do
		local rotation = CFrame.Angles(
			math.random() * math.pi * 2,
			math.random() * math.pi * 2,
			math.random() * math.pi * 2
		)
		local start = CFrame.new(position) * rotation
		local shard = fxPart(Enum.PartType.Block, Vector3.new(0.18, 0.18, 2.2), start, GOLD)
		tween(shard, 0.2, {
			CFrame = start * CFrame.new(0, 0, -reach),
			Size = Vector3.new(0.04, 0.04, 0.4),
			Transparency = 1,
		})
		Debris:AddItem(shard, 0.25)
	end
end

function Effects.hit(position, big)
	burst(position, big and GOLD or WHITE, big and 9 or 5, big and 8 or 5)
	playSound(SOUND_IMPACT, big and 1.2 or 2.4, big and 0.7 or 0.3)
end

function Effects.shockwave(position)
	local flat = CFrame.new(position.X, position.Y - 2.5, position.Z) * CFrame.Angles(0, 0, math.rad(90))
	local ring = fxPart(Enum.PartType.Cylinder, Vector3.new(0.3, 4, 4), flat, EMBER)
	tween(ring, 0.3, { Size = Vector3.new(0.05, 34, 34), Transparency = 1 })
	Debris:AddItem(ring, 0.35)
end

-- The Lance Art: a streak of light out along the thrust.
function Effects.thrust(position, direction, range)
	local from = CFrame.lookAt(position + direction * 2, position + direction * 3)
	local streak = fxPart(Enum.PartType.Block, Vector3.new(0.9, 0.9, 4), from, GOLD)
	tween(streak, 0.22, {
		CFrame = from * CFrame.new(0, 0, -(range - 2)),
		Size = Vector3.new(0.12, 0.12, range * 1.6),
		Transparency = 1,
	})
	Debris:AddItem(streak, 0.26)
	playSound(SOUND_JUMP, 2.2, 0.5)
end

-- The Scythe Art: a thin ring at shin height, out to the sweep's reach.
function Effects.sweep(position, range)
	local flat = CFrame.new(position.X, position.Y - 1.6, position.Z) * CFrame.Angles(0, 0, math.rad(90))
	local ring = fxPart(Enum.PartType.Cylinder, Vector3.new(0.25, 6, 6), flat, VIOLET)
	ring.Transparency = 0.25
	tween(ring, 0.28, { Size = Vector3.new(0.05, range * 2, range * 2), Transparency = 1 })
	Debris:AddItem(ring, 0.32)
	playSound(SOUND_JUMP, 0.9, 0.5)
end

-- The Last Ember going out as it saves the player: a column of ember light and a ring.
function Effects.revived(position)
	local upright = CFrame.Angles(0, 0, math.rad(90))
	local column = fxPart(Enum.PartType.Cylinder, Vector3.new(60, 7, 7), CFrame.new(position + Vector3.new(0, 26, 0)) * upright, EMBER)
	column.Transparency = 0.3
	tween(column, 0.9, { Size = Vector3.new(60, 0.3, 0.3), Transparency = 1 })
	Debris:AddItem(column, 1)

	local ring = fxPart(Enum.PartType.Cylinder, Vector3.new(0.3, 4, 4), CFrame.new(position - Vector3.new(0, 2.5, 0)) * upright, EMBER)
	tween(ring, 0.6, { Size = Vector3.new(0.05, 40, 40), Transparency = 1 })
	Debris:AddItem(ring, 0.7)

	burst(position, EMBER, 16, 13)
	playSound(SOUND_JUMP, 0.8, 0.7)
	playSound(SOUND_TICK, 0.6, 0.7)
end

function Effects.parry(position)
	burst(position, TEAL, 12, 11)
	playSound(SOUND_IMPACT, 3, 0.6)
end

function Effects.guard(position)
	local shell = fxPart(Enum.PartType.Ball, Vector3.one * 7, CFrame.new(position), TEAL)
	shell.Material = Enum.Material.ForceField
	tween(shell, 0.4, { Transparency = 1 })
	Debris:AddItem(shell, 0.45)
end

function Effects.heal(position)
	burst(position, GREEN, 8, 7)
end

function Effects.magicRestore(position)
	burst(position, BLUE, 8, 7)
end

function Effects.menuTick()
	playSound(SOUND_TICK, 1.4, 0.25)
end

function Effects.xpPickup()
	playSound(SOUND_TICK, 2.3, 0.18)
end

function Effects.goldPickup()
	playSound(SOUND_TICK, 3.1, 0.2)
end

function Effects.purchase()
	playSound(SOUND_TICK, 1.1, 0.5)
	playSound(SOUND_TICK, 1.7, 0.4)
end

-- A widening ring and a column of light around the player.
function Effects.levelUp(position)
	local upright = CFrame.Angles(0, 0, math.rad(90))
	local ring = fxPart(Enum.PartType.Cylinder, Vector3.new(0.3, 4, 4), CFrame.new(position - Vector3.new(0, 2.5, 0)) * upright, GOLD)
	tween(ring, 0.6, { Size = Vector3.new(0.05, 44, 44), Transparency = 1 })
	Debris:AddItem(ring, 0.7)

	local column = fxPart(Enum.PartType.Cylinder, Vector3.new(70, 6, 6), CFrame.new(position + Vector3.new(0, 30, 0)) * upright, GOLD)
	column.Transparency = 0.35
	tween(column, 0.8, { Size = Vector3.new(70, 0.3, 0.3), Transparency = 1 })
	Debris:AddItem(column, 0.9)

	burst(position, GOLD, 14, 12)
	playSound(SOUND_JUMP, 1.7, 0.6)
	playSound(SOUND_TICK, 0.8, 0.7)
end

function Effects.lightning(position)
	local top = position + Vector3.new(0, 70, 0)
	local previous = top
	local segments = 6

	for index = 1, segments do
		local point = top:Lerp(position, index / segments)
		if index < segments then
			point += Vector3.new((math.random() - 0.5) * 7, 0, (math.random() - 0.5) * 7)
		end

		local length = (point - previous).Magnitude
		local bolt = fxPart(Enum.PartType.Block, Vector3.new(0.55, 0.55, length), CFrame.lookAt((previous + point) / 2, point), THUNDER)
		tween(bolt, 0.24, { Size = Vector3.new(0.05, 0.05, length), Transparency = 1 })
		Debris:AddItem(bolt, 0.28)
		previous = point
	end

	burst(position, THUNDER, 8, 10)
	playSound(SOUND_IMPACT, 1.6, 0.7)
end

-- A fan of streaks for the cone spells ("Blizzard" or "Stop"). direction is flat.
function Effects.cone(kind, origin, direction, range, angle)
	local color = kind == "Stop" and VIOLET or ICE
	local count = 11
	local start = origin + Vector3.new(0, 0.5, 0)

	for index = 1, count do
		local turn = math.rad((index - (count + 1) / 2) / (count - 1) * angle)
		local way = CFrame.Angles(0, turn, 0):VectorToWorldSpace(direction)
		local from = CFrame.lookAt(start + way * 3, start + way * 4)
		local streak = fxPart(Enum.PartType.Block, Vector3.new(0.55, 0.55, 5), from, color)
		tween(streak, 0.3, {
			CFrame = from * CFrame.new(0, 0, -(range - 5)),
			Size = Vector3.new(0.12, 0.12, 2),
			Transparency = 1,
		})
		Debris:AddItem(streak, 0.34)
	end

	if kind == "Stop" then
		-- A slow ring, like a clock face, where the spell began.
		local ring = fxPart(Enum.PartType.Cylinder, Vector3.new(0.2, 3, 3), CFrame.new(origin - Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), VIOLET)
		ring.Transparency = 0.3
		tween(ring, 0.7, { Size = Vector3.new(0.05, 20, 20), Transparency = 1 })
		Debris:AddItem(ring, 0.75)
		playSound(SOUND_TICK, 0.5, 0.7)
	else
		playSound(SOUND_IMPACT, 2.6, 0.35)
	end
end

-- Rings of wind spreading out from the caster.
function Effects.wind(position, radius)
	local upright = CFrame.Angles(0, 0, math.rad(90))
	for index = 0, 2 do
		local ring = fxPart(Enum.PartType.Cylinder, Vector3.new(0.25, 4, 4), CFrame.new(position + Vector3.new(0, index * 2.6 - 2.4, 0)) * upright, WIND)
		ring.Transparency = 0.35
		tween(ring, 0.32 + index * 0.06, { Size = Vector3.new(0.05, radius * 2, radius * 2), Transparency = 1 })
		Debris:AddItem(ring, 0.5)
	end
	burst(position, WIND, 10, 14)
	playSound(SOUND_JUMP, 0.7, 0.6)
end

-- Marks an enemy frozen by Stop for as long as it lasts.
function Effects.stopped(model, duration)
	if typeof(model) ~= "Instance" or not model.Parent then
		return
	end
	local mark = Instance.new("Highlight")
	mark.Name = "StopMark"
	mark.FillColor = VIOLET
	mark.OutlineColor = WHITE
	mark.FillTransparency = 0.35
	mark.OutlineTransparency = 0.2
	mark.DepthMode = Enum.HighlightDepthMode.Occluded
	mark.Parent = model
	Debris:AddItem(mark, duration)
end

function Effects.shieldUp(position)
	local shell = fxPart(Enum.PartType.Ball, Vector3.one * 3, CFrame.new(position), SHIELD)
	shell.Material = Enum.Material.ForceField
	tween(shell, 0.35, { Size = Vector3.one * 12, Transparency = 1 })
	Debris:AddItem(shell, 0.4)
	playSound(SOUND_TICK, 0.7, 0.5)
end

function Effects.shieldHit(position)
	burst(position, SHIELD, 6, 7)
	playSound(SOUND_IMPACT, 2.8, 0.45)
end

function Effects.shieldBroken(position)
	burst(position, SHIELD, 14, 13)
	playSound(SOUND_IMPACT, 0.9, 0.6)
end

function Effects.chestOpened(position, isItem)
	burst(position + Vector3.new(0, 3, 0), isItem and BLUE or GOLD, 12, 10)
	playSound(SOUND_TICK, 0.9, 0.6)
	playSound(SOUND_TICK, 1.5, 0.5)
end

-- Bosses ------------------------------------------------------------------------------

-- Colors for each boss: the warning on the ground, and what bursts out of it.
local BOSS_LOOKS = {
	Briarheart = { warn = Color3.fromRGB(255, 84, 60), blast = Color3.fromRGB(150, 210, 90), spike = Color3.fromRGB(84, 54, 38) },
	GreatLantern = { warn = Color3.fromRGB(255, 140, 40), blast = Color3.fromRGB(255, 196, 90), spike = Color3.fromRGB(255, 120, 40) },
}
local BOSS_DEFAULT = BOSS_LOOKS.Briarheart

local function flatDisc(center, radius, height, color)
	local cframe = CFrame.new(center + Vector3.new(0, height, 0)) * CFrame.Angles(0, 0, math.rad(90))
	return fxPart(Enum.PartType.Cylinder, Vector3.new(0.1, radius * 2, radius * 2), cframe, color)
end

-- Where a boss's attack will land: a faint disc on the ground, and a brighter one growing
-- inside it, full size at the moment it lands.
local function groundMark(center, radius, duration, color)
	local outer = flatDisc(center, radius, 0.14, color)
	outer.Transparency = 0.72
	local inner = flatDisc(center, 0.3, 0.18, color)
	inner.Transparency = 0.45
	tween(inner, duration, { Size = Vector3.new(0.1, radius * 2, radius * 2) }, Enum.EasingStyle.Linear)
	Debris:AddItem(outer, duration + 0.05)
	Debris:AddItem(inner, duration + 0.05)
end

-- A boss winding up an attack. kind: the attack's type. bossKind: which boss.
-- where: a point on the ground (or, for Circles, a list of them).
function Effects.bossTell(kind, bossKind, where, radius, windup)
	local look = BOSS_LOOKS[bossKind] or BOSS_DEFAULT
	if kind == "Circles" then
		for _, spot in where do
			groundMark(spot, radius, windup, look.warn)
		end
	elseif kind == "Ring" or kind == "Swipe" then
		groundMark(where, radius, windup, look.warn)
	end
	playSound(SOUND_TICK, kind == "Ring" and 0.5 or 0.8, 0.5)
end

-- What comes up out of the ground where Circles land: thorns, or a column of flame.
local function eruption(spot, radius, look, thorns)
	if thorns then
		for index = 1, 6 do
			local angle = (index / 6) * math.pi * 2
			local base = spot + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius * 0.45
			local lean = CFrame.new(base) * CFrame.Angles(0, -angle, 0) * CFrame.Angles(0, 0, math.rad(-18))
			local spike = fxPart(Enum.PartType.Block, Vector3.new(0.9, 0.5, 0.9), lean, look.spike)
			spike.Material = Enum.Material.Wood
			tween(spike, 0.12, { Size = Vector3.new(0.9, 7, 0.9), CFrame = lean * CFrame.new(0, 3.5, 0) })
			task.delay(0.5, function()
				tween(spike, 0.3, { Transparency = 1 })
			end)
			Debris:AddItem(spike, 0.85)
		end
	else
		local column = fxPart(Enum.PartType.Cylinder, Vector3.new(16, radius * 1.4, radius * 1.4), CFrame.new(spot + Vector3.new(0, 8, 0)) * CFrame.Angles(0, 0, math.rad(90)), look.spike)
		column.Transparency = 0.25
		tween(column, 0.45, { Size = Vector3.new(16, 0.4, 0.4), Transparency = 1 })
		Debris:AddItem(column, 0.5)
	end
	burst(spot + Vector3.new(0, 1.5, 0), look.blast, 8, radius * 1.4)
end

-- A boss's attack landing.
function Effects.bossBlast(kind, bossKind, where, radius)
	local look = BOSS_LOOKS[bossKind] or BOSS_DEFAULT
	if kind == "Circles" then
		for _, spot in where do
			eruption(spot, radius, look, bossKind == "Briarheart")
		end
		playSound(SOUND_IMPACT, 1.1, 0.7)
	elseif kind == "Ring" then
		local ring = flatDisc(where, 3, 0.3, look.blast)
		ring.Transparency = 0.15
		tween(ring, 0.35, { Size = Vector3.new(0.05, radius * 2, radius * 2), Transparency = 1 })
		Debris:AddItem(ring, 0.4)
		local wall = fxPart(Enum.PartType.Cylinder, Vector3.new(3, 4, 4), CFrame.new(where + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), look.blast)
		wall.Material = Enum.Material.ForceField
		tween(wall, 0.35, { Size = Vector3.new(3, radius * 2, radius * 2), Transparency = 1 })
		Debris:AddItem(wall, 0.4)
		playSound(SOUND_IMPACT, 0.7, 0.9)
	elseif kind == "Swipe" then
		local ring = flatDisc(where, radius * 0.4, 0.3, look.blast)
		ring.Transparency = 0.3
		tween(ring, 0.2, { Size = Vector3.new(0.05, radius * 2, radius * 2), Transparency = 1 })
		Debris:AddItem(ring, 0.25)
		playSound(SOUND_IMPACT, 1, 0.7)
	elseif kind == "Summon" then
		burst(where, look.blast, 14, radius)
		playSound(SOUND_JUMP, 0.6, 0.6)
	elseif kind == "Volley" then
		burst(where, look.blast, 8, radius * 2)
		playSound(SOUND_IMPACT, 2, 0.5)
	end
end

-- A box of gold breaking: splinters, and what it held.
function Effects.boxBroken(position, amount)
	burst(position, GOLD, 10, 9)
	for _ = 1, 6 do
		local start = CFrame.new(position) * CFrame.Angles(math.random() * math.pi * 2, math.random() * math.pi * 2, 0)
		local plank = fxPart(Enum.PartType.Block, Vector3.new(0.5, 0.25, 1.8), start, Color3.fromRGB(150, 104, 62))
		plank.Material = Enum.Material.WoodPlanks
		tween(plank, 0.45, { CFrame = start * CFrame.new(0, 2, -6) * CFrame.Angles(2, 1, 0), Transparency = 1 })
		Debris:AddItem(plank, 0.5)
	end
	Effects.number(position, amount .. " gold", false, GOLD)
	playSound(SOUND_IMPACT, 1.5, 0.5)
	playSound(SOUND_TICK, 1.3, 0.5)
end

function Effects.gearGained(position)
	burst(position, BLUE, 12, 11)
	playSound(SOUND_JUMP, 1.9, 0.5)
	playSound(SOUND_TICK, 1.2, 0.6)
end

function Effects.enemyDied(position)
	burst(position, EMBER, 14, 12)
end

function Effects.enemySpawned(position)
	burst(position, TEAL, 6, 8)
end

function Effects.doubleJump(position)
	burst(position - Vector3.new(0, 3, 0), WHITE, 4, 5)
	playSound(SOUND_JUMP, 1.3, 0.4)
end

function Effects.hurt()
	playSound(SOUND_HURT, 1, 0.5)
end

function Effects.flash(model)
	local highlight = Instance.new("Highlight")
	highlight.FillColor = WHITE
	highlight.OutlineColor = WHITE
	highlight.FillTransparency = 0.1
	highlight.OutlineTransparency = 0.4
	highlight.Parent = model
	tween(highlight, 0.14, { FillTransparency = 1, OutlineTransparency = 1 })
	Debris:AddItem(highlight, 0.16)
end

-- A number that floats up from a spot and fades. amount can also be text, such as "+6 XP".
function Effects.number(position, amount, big, color)
	local anchor = fxPart(Enum.PartType.Block, Vector3.one * 0.1, CFrame.new(position + Vector3.new(0, 3, 0)), WHITE)
	anchor.Transparency = 1

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 50)
	gui.AlwaysOnTop = true
	gui.Adornee = anchor
	gui.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.Text = typeof(amount) == "string" and amount or tostring(math.floor(amount + 0.5))
	label.TextSize = big and 38 or 26
	label.TextColor3 = color or (big and GOLD or WHITE)
	label.TextStrokeTransparency = 0.3
	label.Parent = gui

	local drift = Vector3.new((math.random() - 0.5) * 3, 5, (math.random() - 0.5) * 3)
	tween(anchor, 0.6, { CFrame = anchor.CFrame + drift })
	tween(label, 0.6, { TextTransparency = 1, TextStrokeTransparency = 1 }, Enum.EasingStyle.Quint)
	Debris:AddItem(anchor, 0.65)
end

Effects.DAMAGE_TAKEN_COLOR = RED
Effects.HEAL_COLOR = GREEN
Effects.MAGIC_COLOR = BLUE
Effects.XP_COLOR = BLUE

return Effects
