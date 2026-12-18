-- Drives the real game on the real avatar and reports what happened.
--
-- Three parts, chosen by the SelfTestSuite value ("all", "town" or "animations"):
--   menus       the main menu, the leave prompt and the death screen really appear and work
--   animations  every action is performed and each joint's rotation is measured, and every
--               spell is cast at the dummies (training arena, where every skill is on)
--   town        the town is walked end to end and played: starting with no skills, chests,
--               rounds, XP and gold left on the ground, the shop trip, buying, equipping
--               items, the door back, the skills those items give, dying, and the leaderboard
--   saves1/2    two Studio sessions, one after the other: the first ends a run in defeat
--               and saves another at the shop's save door; the second, a fresh Studio,
--               checks both are still there, continues the saved run, and starts a new one
--   boss        boss rounds: taken to the arena at round 11, each attack of both bosses
--               landed and avoided, enraged, defeated, then the shop; the second boss
--               stronger; defeat in the arena
--   arts        the weapon arts and keepsakes: the Lance and Scythe attacks and the two
--               stands (equipment and supplies) in the training arena, then a run in town
--               that breaks boxes of gold and measures what each of those items does
--
-- Lines starting "SELFTEST|shot|" tell the runner to photograph the test window.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local suite = ReplicatedStorage:WaitForChild("SelfTestSuite").Value
local command = ReplicatedStorage:WaitForChild("SelfTestCommand")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Gear = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Gear"))
local Client = script.Parent:WaitForChild("Client")
local Controller = require(Client:WaitForChild("Controller"))
local CommandMenu = require(Client:WaitForChild("CommandMenu"))
local Menus = require(Client:WaitForChild("Menus"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

-- Counts what the server announces, so the test can tell that a message really arrived.
local heard = {}
local lastChest = nil
local lastStop, lastReaped = nil, nil -- how long the last Stop froze for; the last Scythe bonus
local lastBoxGold = nil -- what the last box of gold broken held
local lastTell = nil -- the last boss attack wound up: { kind, windup }
Remotes:WaitForChild("Feedback").OnClientEvent:Connect(function(kind, ...)
	heard[kind] = (heard[kind] or 0) + 1
	if kind == "ChestAppeared" then
		lastChest = (...)
	elseif kind == "Stopped" then
		lastStop = select(2, ...)
	elseif kind == "Reaped" then
		lastReaped = select(2, ...)
	elseif kind == "BoxBroken" then
		lastBoxGold = select(2, ...)
	elseif kind == "BossTell" then
		local args = { ... }
		lastTell = { kind = args[1], windup = args[5] }
	end
end)

local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule")):GetControls()
local camera = Workspace.CurrentCamera

local character, humanoid, root

local function log(text)
	print("SELFTEST|" .. text)
end

local function server(name, ...)
	return command:InvokeServer(name, ...)
end

-- Waits until check() is true. Returns whether it became true, and how long that took.
local function waitFor(check, timeout)
	local started = os.clock()
	while os.clock() - started < timeout do
		if check() then
			return true, os.clock() - started
		end
		task.wait(0.1)
	end
	return false, timeout
end

-- Asks the runner for a photograph and leaves it time to take one.
local function shot(name, note)
	log("shot|" .. name .. (note and "|" .. note or ""))
	task.wait(1.7)
end

local function attribute(name)
	return tostring(player:GetAttribute(name))
end

local function progress()
	return string.format(
		"level=%s xp=%s next=%s kills=%s rounds=%s gold=%s time=%s | round=%s left=%s inShop=%s | maxHP=%s hp=%.0f mp=%s/%s attack=%s potions=%s ethers=%s",
		attribute("Level"), attribute("XP"), attribute("XPToNext"), attribute("Kills"),
		attribute("RoundsCleared"), attribute("Gold"), attribute("RunTime"),
		attribute("Round"), attribute("EnemiesLeft"), attribute("InShop"),
		humanoid and tostring(humanoid.MaxHealth) or "none", humanoid and humanoid.Health or -1,
		attribute("MP"), attribute("MaxMP"), attribute("Attack"),
		attribute("Item_Potion"), attribute("Item_Ether")
	) .. string.format(" | owned=[%s] equipped=[%s] slots=%s", attribute("GearOwned"), attribute("GearEquipped"), attribute("GearSlots"))
end

-- Picks up the freshly spawned character once the server has built it.
local function adopt()
	local ok, took = waitFor(function()
		local model = player.Character
		return model ~= nil
			and model.Parent ~= nil
			and model:FindFirstChild("HumanoidRootPart") ~= nil
			and model:FindFirstChildOfClass("Humanoid") ~= nil
			and model:FindFirstChildOfClass("Humanoid").Health > 0
	end, 25)
	if not ok then
		log("spawn|FAILED no character after 25s")
		return false
	end
	character = player.Character
	humanoid = character:FindFirstChildOfClass("Humanoid")
	root = character.HumanoidRootPart

	local waited = 0
	while not player:HasAppearanceLoaded() and waited < 10 do
		waited += task.wait(0.25)
	end
	task.wait(1)
	log(string.format("spawn|ok after %.1fs|mode=%s", took, attribute("Mode")))
	return true
end

local function number(name)
	return player:GetAttribute(name) or 0
end

-- The player's skills as the game sees them.
local function skills()
	local can = {}
	for _, ability in { "Dodge", "Guard", "DoubleJump", "Glide", "Finisher", "AirFinisher", "Lance", "Scythe" } do
		if Gear.can(player, ability) then
			table.insert(can, ability)
		end
	end
	local keys = {}
	for index = 1, 4 do
		keys[index] = CommandMenu.shortcut(index) or "-"
	end
	return string.format(
		"can=[%s] spells=[%s] keys=[%s] | owned=[%s] equipped=[%s] slots=%s",
		table.concat(can, ","), table.concat(Gear.spells(player), ","), table.concat(keys, ","),
		attribute("GearOwned"), attribute("GearEquipped"), attribute("GearSlots")
	)
end

-- Presses a prompt the way the E key does, with the camera turned to it first: a prompt
-- only answers while it is on screen. Returns whether check() became true.
local function pressPrompt(prompt, check)
	if not prompt then
		return false
	end
	local target = prompt.Parent.Position
	local away = root.Position - target
	local eye = root.Position + Vector3.new(away.X, 0, away.Z).Unit * 9 + Vector3.new(0, 5, 0)
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep("SelfTestPrompt", Enum.RenderPriority.Camera.Value + 5, function()
		camera.CFrame = CFrame.lookAt(eye, target)
	end)
	task.wait(0.7)
	prompt:InputHoldBegin()
	task.wait(0.1)
	prompt:InputHoldEnd()
	local answered = waitFor(check, 2.5)
	RunService:UnbindFromRenderStep("SelfTestPrompt")
	camera.CameraType = Enum.CameraType.Custom
	return answered
end

local function findPrompt(container, name)
	for _, descendant in container:GetDescendants() do
		if descendant:IsA("ProximityPrompt") and descendant.Name == name and descendant.Enabled then
			return descendant
		end
	end
	return nil
end

-- The closest chest prompt to the character.
local function nearestChestPrompt()
	local best, bestDistance = nil, math.huge
	local folder = Workspace:FindFirstChild("Chests")
	for _, descendant in folder and folder:GetDescendants() or {} do
		if descendant:IsA("ProximityPrompt") and descendant.Enabled then
			local distance = (descendant.Parent.Position - root.Position).Magnitude
			if distance < bestDistance then
				best, bestDistance = descendant, distance
			end
		end
	end
	return best
end

-- Where the closest box of gold to the character stands, or nil.
local function nearestBox()
	local best, bestDistance = nil, math.huge
	local folder = Workspace:FindFirstChild("Boxes")
	for _, model in folder and folder:GetChildren() or {} do
		local body = model:IsA("Model") and model.PrimaryPart
		if body and (body.Position - root.Position).Magnitude < bestDistance then
			best, bestDistance = body.Position, (body.Position - root.Position).Magnitude
		end
	end
	return best
end

-- How high a jump goes, with Space pressed again (and held) at the top. Also says how
-- fast the character was falling half a second after the top: a glide falls slowly.
local function jumpProfile()
	local floor = root.Position.Y
	humanoid.Jump = true
	local peak, elapsed = floor, 0
	while elapsed < 0.33 do
		elapsed += task.wait()
		peak = math.max(peak, root.Position.Y)
	end
	Controller.perform("Jump")
	local falling, fallSpeed = 0, 0
	elapsed = 0
	while elapsed < 2.5 do
		local dt = task.wait()
		elapsed += dt
		peak = math.max(peak, root.Position.Y)
		if root.AssemblyLinearVelocity.Y < -1 then
			falling += dt
			if falling >= 0.5 and fallSpeed == 0 then
				fallSpeed = -root.AssemblyLinearVelocity.Y
			end
		end
		if elapsed > 0.5 and humanoid.FloorMaterial ~= Enum.Material.Air then
			break
		end
	end
	Controller.perform("JumpRelease")
	return string.format("rose %.1f studs|falling at %.0f studs/s half a second after the top (0 = already landed)", peak - floor, fallSpeed)
end

-- Mashes attack among the enemies and returns the damage of each blow, in order. A blow
-- can land on several enemies at once; the largest loss is the blow's real damage (an
-- enemy with little HP left loses less). Also returns the seconds between blows.
local function comboDamage(presses)
	local losses, connections = {}, {}
	for _, model in CollectionService:GetTagged("Enemy") do
		local last = model:GetAttribute("HP") or 0
		table.insert(connections, model:GetAttributeChangedSignal("HP"):Connect(function()
			local hp = model:GetAttribute("HP") or 0
			if hp < last then
				table.insert(losses, { at = os.clock(), amount = last - hp })
			end
			last = hp
		end))
	end
	for _ = 1, presses do
		Controller.perform("Attack")
		task.wait(0.1)
	end
	task.wait(0.9)
	for _, connection in connections do
		connection:Disconnect()
	end

	local blows, gaps, started = {}, {}, -1
	for _, loss in losses do
		if loss.at - started > 0.08 then
			if started > 0 then
				table.insert(gaps, string.format("%.2f", loss.at - started))
			end
			started = loss.at
			table.insert(blows, loss.amount)
		else
			blows[#blows] = math.max(blows[#blows], loss.amount)
		end
	end
	for index, amount in blows do
		blows[index] = tostring(amount)
	end
	return table.concat(blows, ","), table.concat(gaps, ",")
end

local function interfaceGuis()
	local found = {}
	for _, gui in player:WaitForChild("PlayerGui"):GetChildren() do
		if gui:IsA("ScreenGui") and gui.Name:find("Emberfall") then
			table.insert(found, gui)
		end
	end
	return found
end

local function describeGuis()
	local parts = {}
	for _, gui in interfaceGuis() do
		table.insert(parts, gui.Name .. "=" .. (gui.Enabled and "on" or "off"))
	end
	table.sort(parts)
	return table.concat(parts, ",")
end

-- Animation measurements (training arena) -----------------------------------------------

local PAIRS = {
	{ "Root", "HumanoidRootPart", "LowerTorso" },
	{ "Waist", "LowerTorso", "UpperTorso" },
	{ "Neck", "UpperTorso", "Head" },
	{ "RShoulder", "UpperTorso", "RightUpperArm" },
	{ "LShoulder", "UpperTorso", "LeftUpperArm" },
	{ "RElbow", "RightUpperArm", "RightLowerArm" },
	{ "LElbow", "LeftUpperArm", "LeftLowerArm" },
	{ "RHip", "LowerTorso", "RightUpperLeg" },
	{ "LHip", "LowerTorso", "LeftUpperLeg" },
	{ "RKnee", "RightUpperLeg", "RightLowerLeg" },
	{ "LKnee", "LeftUpperLeg", "LeftLowerLeg" },
}
local ORDER = { "Root", "Waist", "Neck", "RShoulder", "LShoulder", "RElbow", "LElbow", "RHip", "LHip", "RKnee", "LKnee", "Grip" }

local function weaponHandle()
	local weapon = character:FindFirstChild("Emberbrand")
	return weapon and weapon:FindFirstChild("Handle")
end

local function angleOf(a, b)
	local _, angle = a.CFrame:ToObjectSpace(b.CFrame):ToAxisAngle()
	return math.deg(angle)
end

-- Rotation of each body part relative to the part it hangs from, in degrees.
local function measure()
	local result = {}
	for _, pair in PAIRS do
		local a, b = character:FindFirstChild(pair[2]), character:FindFirstChild(pair[3])
		if a and b then
			result[pair[1]] = angleOf(a, b)
		end
	end
	local hand, handle = character:FindFirstChild("RightHand"), weaponHandle()
	if hand and handle then
		result.Grip = angleOf(hand, handle)
		local tip = handle:FindFirstChild("TrailTip")
		if tip then
			result.Tip = tip.WorldPosition.Y -- the arena floor is at height 0
		end
	end
	return result
end

local function describe(values)
	local parts = {}
	for _, name in ORDER do
		if values[name] then
			table.insert(parts, string.format("%s=%.0f", name, values[name]))
		end
	end
	if values.Tip then
		table.insert(parts, string.format("bladeTipAboveFloor=%.1f", values.Tip))
	end
	return table.concat(parts, ",")
end

local function average(frames)
	local totals = {}
	for _ = 1, frames do
		RunService.PreRender:Wait()
		for name, value in measure() do
			totals[name] = (totals[name] or 0) + value
		end
	end
	for name, total in totals do
		totals[name] = total / frames
	end
	return totals
end

-- Largest rotation each joint reached during the window, and the lowest the blade tip got.
local function watch(seconds)
	local peak = {}
	local elapsed = 0
	while elapsed < seconds do
		elapsed += RunService.PreRender:Wait()
		for name, value in measure() do
			if name == "Tip" then
				peak.Tip = math.min(peak.Tip or math.huge, value)
			elseif value > (peak[name] or 0) then
				peak[name] = value
			end
		end
	end
	return peak
end

local function waitForGround()
	local elapsed = 0
	while humanoid.FloorMaterial == Enum.Material.Air and elapsed < 4 do
		elapsed += task.wait()
	end
end

local function goTo(cframe)
	Controller.perform("JumpRelease")
	character:PivotTo(cframe)
	root.AssemblyLinearVelocity = Vector3.zero
	task.wait(0.2)
	waitForGround()
	task.wait(0.6)
end

local function jump()
	humanoid.Jump = true
	task.wait(0.3)
end

local function act(label, seconds, name, argument)
	local returned = Controller.perform(name, argument)
	log(string.format("action|%s|returned=%s|peak %s", label, tostring(returned), describe(watch(seconds))))
end

local function hideInterface()
	local hidden = {}
	for _, gui in interfaceGuis() do
		if gui.Enabled then
			gui.Enabled = false
			table.insert(hidden, gui)
		end
	end
	return hidden
end

local function showInterface(hidden)
	for _, gui in hidden do
		gui.Enabled = true
	end
end

-- Every spell that touches enemies, cast at the group of three dummies, and Defend.
local function spellSuite()
	local GROUP = Vector3.new(-17, 6, 9)

	local function dummies()
		local found = {}
		for _, model in CollectionService:GetTagged("Enemy") do
			local enemyRoot = model:FindFirstChild("HumanoidRootPart")
			if enemyRoot and (enemyRoot.Position - GROUP).Magnitude < 40 and (model:GetAttribute("HP") or 0) > 0 then
				table.insert(found, model)
			end
		end
		table.sort(found, function(a, b)
			return a.HumanoidRootPart.Position.X < b.HumanoidRootPart.Position.X
		end)
		return found
	end

	local function health(models)
		local values = {}
		for _, model in models do
			table.insert(values, tostring(model:GetAttribute("HP")))
		end
		return table.concat(values, ",")
	end

	local function cast(spell, from, settle)
		task.wait(4.6) -- long enough for the dummies to heal and go back to their spots
		goTo(from)
		server("Magic")
		local targets = dummies()
		local before = health(targets)
		local returned = Controller.perform("Cast", spell)
		task.wait(settle)
		return targets, string.format("returned=%s|dummy HP %s -> %s", tostring(returned), before, health(targets))
	end

	local _, blizzard = cast("Blizzard", CFrame.new(-17, 4, 30), 0.7)
	log("spell|Blizzard, a cone, from 18 to 26 studs back|" .. blizzard)

	local _, thunder = cast("Thunder", CFrame.new(-17, 4, 30), 0.9)
	log("spell|Thunder, on its target only|" .. thunder)

	local _, fire = cast("Fire", CFrame.new(-17, 4, 30), 1.2)
	log("spell|Fire, one bolt|" .. fire)

	local targets, wind = cast("Wind", CFrame.new(-17, 4, 14), 0.5)
	local thrown = {}
	for _, model in targets do
		local enemyRoot = model:FindFirstChild("HumanoidRootPart")
		table.insert(thrown, enemyRoot and string.format("%.0f", (enemyRoot.Position - root.Position).Magnitude) or "gone")
	end
	log(string.format("spell|Wind, all round, standing among them|%s|studs away half a second later: %s", wind, table.concat(thrown, ",")))

	local frozenTargets, stop = cast("Stop", CFrame.new(-17, 4, 30), 0.6)
	local frozen = server("Frozen", "Training")
	shot("menu01d_stop_and_frozen_dummies")
	local held = health(frozenTargets)
	local first = frozenTargets[1]
	local firstRoot = first and first:FindFirstChild("HumanoidRootPart")
	local place = firstRoot and firstRoot.Position
	if firstRoot then
		character:PivotTo(CFrame.lookAt(place + Vector3.new(0, 0, 6), Vector3.new(place.X, place.Y + 0, place.Z)))
		task.wait(0.2)
		Controller.perform("Attack")
		task.wait(0.5)
	end
	log(string.format(
		"spell|Stop, a cone|%s|frozen=%s|struck while frozen: HP %s -> %s, moved %.1f studs",
		stop, tostring(frozen), held, health(frozenTargets),
		firstRoot and firstRoot.Parent and (firstRoot.Position - place).Magnitude or -1
	))
	task.wait(Config.Spells.Stop.Duration)
	log("spell|Stop|frozen after it wears off=" .. tostring(server("Frozen", "Training")))

	-- Defend: the bubble takes the hits, then breaks.
	goTo(CFrame.new(0, 4, 78))
	server("Magic")
	Controller.perform("Cast", "Defend")
	task.wait(0.8)
	local bubble = character:FindFirstChild("ShieldBubble")
	log(string.format("spell|Defend|shield=%s|bubble=%s size=%s", attribute("Shield"), tostring(bubble ~= nil), bubble and tostring(bubble.Size.X) or "-"))
	shot("menu01e_defend_bubble")
	local hp = humanoid.Health
	local results = {}
	for _ = 1, 3 do
		local result = tostring(server("HitMe", 10))
		task.wait(0.3)
		table.insert(results, string.format("%s (shield %s, HP %.0f)", result, attribute("Shield"), humanoid.Health))
		task.wait(0.6)
	end
	log(string.format("spell|Defend|three blows of 10 from HP %.0f|%s|bubble left=%s", hp, table.concat(results, "; "), tostring(character:FindFirstChild("ShieldBubble") ~= nil)))
	task.wait(0.6)
end

local function animationSuite()
	local HOME = CFrame.new(0, 4, 78)

	do
		local handle = weaponHandle()
		local grip = handle and handle:FindFirstChild("WeaponGrip")
		local hand = character:FindFirstChild("RightHand")
		log(string.format(
			"weapon|present=%s|grip=%s|gripPart0=%s|sameBodyAsCharacter=%s|handToHandle=%.2f",
			tostring(handle ~= nil),
			grip and grip.ClassName or "none",
			grip and grip.Part0 and grip.Part0.Name or "none",
			tostring(handle ~= nil and handle.AssemblyRootPart == root.AssemblyRootPart),
			handle and hand and (handle.Position - hand.Position).Magnitude or -1
		))
		local weapon = character:FindFirstChild("Emberbrand")
		log(string.format(
			"avatar|hipHeight=%.2f|rootCentreAboveFloor=%.2f|height=%.1f|weaponScale=%.2f|weaponLength=%.1f",
			humanoid.HipHeight,
			root.Position.Y,
			character:GetExtentsSize().Y,
			weapon and weapon:GetScale() or -1,
			weapon and weapon:GetExtentsSize().Z or -1
		))
	end

	goTo(HOME)
	log("training|skills|" .. skills())

	-- The Magic list: every spell, and changing which four are on the keys.
	CommandMenu.move(1)
	CommandMenu.confirm()
	task.wait(0.4)
	shot("menu01b_magic_list_all_spells")
	CommandMenu.move(2) -- down to Wind
	CommandMenu.castShortcut(2)
	task.wait(0.3)
	log("training|after putting Wind on key 2|" .. skills())
	shot("menu01c_wind_on_key_two")
	CommandMenu.back()
	local before = number("MP")
	CommandMenu.castShortcut(2)
	task.wait(0.9)
	log(string.format("training|key 2 pressed with the list closed|MP %d -> %d (Wind costs %d)", before, number("MP"), Config.Spells.Wind.Cost))
	CommandMenu.move(1)
	CommandMenu.confirm()
	CommandMenu.move(1) -- Blizzard
	CommandMenu.castShortcut(2)
	CommandMenu.back()
	CommandMenu.move(-1)
	log("training|Blizzard put back on key 2|" .. skills())
	server("Magic")
	task.wait(0.5)

	log("idle|expect Root=9,Waist=11,RShoulder=32,RElbow=24,LElbow=32,RHip=8,LHip=34,RKnee=32,LKnee=56,Grip=38")
	log("idle|actual " .. describe(average(30)))

	humanoid:Move(Vector3.new(0, 0, -1), false)
	log("runStart|blending in, peak " .. describe(watch(0.5)))
	log(string.format("run|speed=%.0f|peak %s", root.AssemblyLinearVelocity.Magnitude, describe(watch(0.8))))
	humanoid:Move(Vector3.zero, false)
	log("runStop|blending out, peak " .. describe(watch(0.7)))
	goTo(HOME)

	humanoid:Move(Vector3.new(0, 0, -1), false)
	task.wait(0.5)
	Controller.perform("Attack")
	log("runAttack|peak " .. describe(watch(0.8)))
	humanoid:Move(Vector3.zero, false)
	goTo(HOME)

	jump()
	log("jump|rising peak " .. describe(watch(0.25)))
	act("doubleJump (flip)", 0.45, "Jump")
	log("glide|held peak " .. describe(watch(0.7)))
	Controller.perform("JumpRelease")
	log("fall|peak " .. describe(watch(0.4)))
	waitForGround()
	log("land|peak " .. describe(watch(0.3)))
	goTo(HOME)

	jump()
	log("plainJump|through landing, peak " .. describe(watch(1.6)))
	goTo(HOME)

	-- Mash attack the way a player would, so the whole four-hit combo plays.
	task.spawn(function()
		for _ = 1, 14 do
			Controller.perform("Attack")
			task.wait(0.1)
		end
	end)
	log("groundCombo|4 hits peak " .. describe(watch(2.1)))
	goTo(HOME)

	jump()
	Controller.perform("Attack")
	for _ = 1, 2 do
		task.wait(0.15)
		Controller.perform("Attack")
	end
	log("airCombo|3 hits peak " .. describe(watch(1.2)))
	goTo(HOME)

	act("dodgeRoll and recovery", 1.1, "Dodge")
	goTo(HOME)
	jump()
	act("airDash", 0.35, "Dodge")
	goTo(HOME)

	act("guard", 0.55, "Guard")
	task.wait(0.4)
	Controller.perform("Guard")
	task.wait(0.1)
	Controller.onParry()
	log("parry|peak " .. describe(watch(0.45)))
	task.wait(0.5)

	server("Magic")
	for _, spell in { "Fire", "Blizzard", "Wind", "Thunder", "Stop", "Defend" } do
		act("cast " .. spell, 0.6, "Cast", spell)
		task.wait(0.6)
	end
	server("Magic")
	humanoid.Health = 60
	act("cast Cure", 0.6, "Cast", "Cure")
	task.wait(1)
	humanoid.Health = 60
	act("item Potion", 0.7, "Item", "Potion")
	task.wait(0.8)
	act("item Ether", 0.7, "Item", "Ether")
	task.wait(0.8)

	Controller.onHurt(5, Vector3.new(0, 0, 1))
	log("hurt|peak " .. describe(watch(0.4)))
	task.wait(0.5)

	spellSuite()

	-- Homing: stand 20 studs from the lone dummy and attack once.
	do
		goTo(CFrame.new(18, 4, 30))
		local nearest, nearestDistance = nil, math.huge
		for _, model in CollectionService:GetTagged("Enemy") do
			local enemyRoot = model:FindFirstChild("HumanoidRootPart")
			if enemyRoot then
				local distance = (enemyRoot.Position - root.Position).Magnitude
				if distance < nearestDistance then
					nearest, nearestDistance = model, distance
				end
			end
		end
		if nearest then
			local before = nearest:GetAttribute("HP")
			Controller.perform("Attack")
			task.wait(0.9)
			local after = nearest:GetAttribute("HP")
			local gap = (nearest.HumanoidRootPart.Position - root.Position).Magnitude
			log(string.format(
				"homing|target=%s|startDistance=%.0f|endDistance=%.0f|hp %s -> %s",
				nearest.Name, nearestDistance, gap, tostring(before), tostring(after)
			))
		else
			log("homing|no enemy found")
		end
	end

	-- Gallery: each animation held still in front of a fixed camera.
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep("SelfTestCamera", Enum.RenderPriority.Camera.Value + 5, function()
		local focus = root.Position + Vector3.new(0, 0.2, 0)
		local offset = root.CFrame.LookVector * 10 + root.CFrame.RightVector * 6.5 + Vector3.new(0, 2.5, 0)
		camera.CFrame = CFrame.lookAt(focus + offset, focus)
	end)

	local SHOTS = {
		{ "anim01_idle" },
		{ "anim02_ground1_slash", "Ground1", 0.15 },
		{ "anim03_ground2_backhand", "Ground2", 0.14 },
		{ "anim04_ground3_chop", "Ground3", 0.17 },
		{ "anim05_ground4_spin", "Ground4", 0.2 },
		{ "anim06_air1", "Air1", 0.15 },
		{ "anim07_air2", "Air2", 0.15 },
		{ "anim08_guard", "Guard", 0.07 },
		{ "anim09_parry", "Parry", 0.1 },
		{ "anim09a_lance_couched", "LanceThrust", 0 },
		{ "anim09b_lance_thrust", "LanceThrust", 0.16 },
		{ "anim09c_scythe_start", "ScytheSweep", 0.1 },
		{ "anim09d_scythe_sweep", "ScytheSweep", 0.36 },
		{ "anim10_cast_fire", "CastFire", 0.16 },
		{ "anim11_cast_blizzard", "CastBlizzard", 0.16 },
		{ "anim12_cast_thunder", "CastThunder", 0.16 },
		{ "anim13_cast_cure", "CastCure", 0.16 },
		{ "anim13a_cast_wind_start", "CastWind", 0.02 },
		{ "anim13b_cast_wind", "CastWind", 0.16 },
		{ "anim13c_cast_stop", "CastStop", 0.16 },
		{ "anim13d_cast_defend", "CastDefend", 0.16 },
		{ "anim14_item_drink", "Drink", 0.25 },
		{ "anim15_roll_start", "Roll", 0.04 },
		{ "anim16_roll_middle", "Roll", 0.16 },
		{ "anim17_glide", "Glide", 0.2 },
		{ "anim18_air_dash", "AirDash", 0.1 },
		{ "anim19_hurt", "Flinch", 0 },
	}

	goTo(HOME)
	shot("anim00_with_hud")
	local hidden = hideInterface()
	for _, entry in SHOTS do
		if entry[2] then
			Controller.preview(entry[2], entry[3])
		end
		task.wait(0.5)
		shot(entry[1], string.format("bladeTipAboveFloor=%.1f", measure().Tip or -99))
		Controller.preview(nil)
		task.wait(0.3)
	end

	humanoid:Move(Vector3.new(0, 0, -1), false)
	task.wait(0.4)
	shot("anim20_run")
	humanoid:Move(Vector3.zero, false)

	showInterface(hidden)
	RunService:UnbindFromRenderStep("SelfTestCamera")
	camera.CameraType = Enum.CameraType.Custom
end

-- The town ----------------------------------------------------------------------------

local ORIGIN = Config.Town.Origin

local function town(x, y, z)
	return ORIGIN + Vector3.new(x, y, z)
end

-- Height of the ground under the character, in town coordinates.
local function feetHeight()
	return root.Position.Y - humanoid.HipHeight - root.Size.Y / 2 - ORIGIN.Y
end

local function townEnemies(range)
	local found = {}
	for _, model in CollectionService:GetTagged("Enemy") do
		local enemyRoot = model:FindFirstChild("HumanoidRootPart")
		if enemyRoot and (model:GetAttribute("HP") or 0) > 0 then
			local distance = (enemyRoot.Position - root.Position).Magnitude
			if distance <= range then
				table.insert(found, { model = model, root = enemyRoot, distance = distance })
			end
		end
	end
	table.sort(found, function(a, b)
		return a.distance < b.distance
	end)
	return found
end

-- A few fixed views: { name, eye, look at }, in town coordinates.
local VIEWS = {
	{ "town01_whole_town_from_south", Vector3.new(0, 170, 290), Vector3.new(0, 0, -40) },
	{ "town02_square_toward_the_mill", Vector3.new(0, 9, 58), Vector3.new(0, 16, -70) },
	{ "town03_rooftops", Vector3.new(-84, 36, -34), Vector3.new(40, 14, 16) },
}

-- The same for the shop yard, measured from its middle.
local SHOP_VIEWS = {
	{ "town04_shop_yard", Vector3.new(0, 24, 36), Vector3.new(0, 4, -18) },
	{ "town05_shop_counter", Vector3.new(10, 7, 2), Vector3.new(-2, 5, -19) },
	{ "town05b_outfitter", Vector3.new(24, 8, 6), Vector3.new(31, 5, -14) },
	{ "town06_shop_door_back_to_town", Vector3.new(0, 9, -4), Vector3.new(0, 7, 43) },
	{ "town06b_save_door", Vector3.new(-22, 9, 3), Vector3.new(-47, 9, 0) },
}

-- The walk: { leg, x, z, expected ground height or nil }.
local ROUTE = {
	{ "round the hearth, west side", -30, 20, 0 },
	{ "round the hearth, north side", -24, -40, 0 },
	{ "to the foot of the Rise", 0, -62, 0 },
	{ "up the Rise to Millcrest", 0, -136, 14 },
	{ "across Millcrest", -100, -150, 14 },
	{ "to the top of the yard ramp", -180, -136, 14 },
	{ "down into Coopers' Yard", -180, -52, 0 },
	{ "across the yard", -140, 0, 0 },
	{ "into Tinker's Alley", -116, 0, 0 },
	{ "through the alley to the square", -56, 0, 0 },
	{ "around the hearth", -30, 36, 0 },
	{ "around the hearth", 30, 36, 0 },
	{ "to the arch", 56, 0, 0 },
	{ "through the arch to Quayside", 90, 0, 0 },
	{ "onto the landing", 118, 0, 0 },
	{ "down the north quay ramp", 118, -48, -8 },
	{ "to the north bridge", 136, -46, -8 },
	{ "over the bridge", 180, -46, -8 },
	{ "along the east quay", 180, 46, -8 },
	{ "back over the south bridge", 136, 46, -8 },
	{ "to the foot of the wharf ramp", 128, 76, -8 },
	{ "up the wharf ramp", 128, 133, 0 },
	{ "into Wharf Lane", 110, 150, 0 },
	{ "along Wharf Lane", 66, 148, 0 },
	{ "into the gate plaza", 6, 148, 0 },
	{ "to the wall ramp", 12, 160, 0 },
	{ "up the wall ramp", 56, 160, 18 },
	{ "onto the wall walk", 56, 170, 18 },
	{ "along the wall walk, over the gate", 0, 170, 18 },
	{ "off the wall into the plaza", 0, 146, 0 },
	{ "up Gate Road to the square", 0, 64, 0 },
}

local function walkTo(target, timeout)
	local started = os.clock()
	local issued = 0
	while os.clock() - started < timeout do
		if os.clock() - issued > 1 then
			humanoid:MoveTo(target)
			issued = os.clock()
		end
		local gap = target - root.Position
		if Vector3.new(gap.X, 0, gap.Z).Magnitude < 4 then
			return true, os.clock() - started
		end
		task.wait(0.1)
	end
	return false, timeout
end

-- Photographs a list of views with the interface hidden.
local function photograph(views, centre)
	local hidden = hideInterface()
	local view = CFrame.new()
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep("SelfTestCamera", Enum.RenderPriority.Camera.Value + 5, function()
		camera.CFrame = view
	end)
	for _, entry in views do
		view = CFrame.lookAt(centre + entry[2], centre + entry[3])
		task.wait(0.9)
		shot(entry[1])
	end
	RunService:UnbindFromRenderStep("SelfTestCamera")
	camera.CameraType = Enum.CameraType.Custom
	showInterface(hidden)
end

-- Plays like a player in a hurry: stands beside the nearest enemy and attacks, until
-- check() is true. Standing that close also gathers what the enemies drop.
local function fightUntil(check, timeout)
	local started = os.clock()
	while os.clock() - started < timeout and not check() do
		local target = townEnemies(400)[1]
		if target then
			if target.distance > 9 then
				local beside = target.root.Position + Vector3.new(5, 0, 0)
				if math.abs(target.root.Position.Y - root.Position.Y) > 6 then
					character:PivotTo(CFrame.new(beside + Vector3.new(0, 3, 0)))
				else
					local level = Vector3.new(beside.X, root.Position.Y, beside.Z)
					character:PivotTo(CFrame.lookAt(level, Vector3.new(target.root.Position.X, root.Position.Y, target.root.Position.Z)))
				end
				task.wait(0.15)
			end
			Controller.perform("Attack")
		end
		task.wait(0.12)
	end
	return check(), os.clock() - started
end

local function townSuite()
	server("God", true)
	log(string.format("town|arrived|x=%.0f z=%.0f feet=%.1f", (root.Position - ORIGIN).X, (root.Position - ORIGIN).Z, feetHeight()))
	log("town|start|" .. progress())
	log("town|interface|" .. describeGuis())
	log("town|parts=" .. tostring(server("Parts")))

	-- A run starts with a jump, the basic slashes and lock-on, and nothing else.
	log("locked|start|" .. skills())
	local spot = root.Position
	local dodge = Controller.perform("Dodge")
	task.wait(0.5)
	local guard = Controller.perform("Guard")
	task.wait(0.4)
	local cast = Controller.perform("Cast", "Fire")
	task.wait(0.4)
	log(string.format(
		"locked|Q, F and a Fire cast, as keys|returned %s, %s, %s|moved %.1f studs|server accepted: %s",
		tostring(dodge), tostring(guard), tostring(cast), (root.Position - spot).Magnitude, tostring(server("Accepted"))
	))
	-- The same three asked of the server directly, as a cheating client would.
	local action = Remotes:WaitForChild("Action")
	action:FireServer("Dodge")
	action:FireServer("Guard")
	action:FireServer("Cast", "Fire")
	action:FireServer("Equip", "FireCharm", true)
	task.wait(0.5)
	log("locked|the same sent straight to the server|server accepted: " .. tostring(server("Accepted")) .. "|" .. skills())
	log("locked|jump, Space again at the top and held|" .. jumpProfile())
	task.wait(0.5)

	-- The basic combo, on a big enemy: no finisher yet.
	server("SpawnNear", "Thornback", 9)
	task.wait(1)
	log(string.format("locked|ground combo, attack pressed 12 times|damage per blow: %s|attack x%s", comboDamage(12), attribute("Attack")))

	-- Boxes of gold: the odds. (Breaking one is measured in the arts test, where the town
	-- is kept empty; further down, one that appeared by itself is broken mid-fight.)
	log("box|10,000 boxes of gold rolled|" .. tostring(server("GoldOdds", 10000)))

	local opened = heard.ChestOpened or 0
	server("PlaceChest", "Item", 9)
	task.wait(0.6)
	shot("menu02b_item_chest_prompt")
	local itemViaPrompt = pressPrompt(nearestChestPrompt(), function()
		return (heard.ChestOpened or 0) > opened
	end)
	if not itemViaPrompt then
		server("OpenChest")
	end
	local offered = waitFor(function()
		return Menus.current() == "choice"
	end, 4)
	task.wait(0.6)
	log(string.format(
		"chest|item chest opened by %s|choice on screen=%s|choosing=%s",
		itemViaPrompt and "its E prompt" or "the test command", tostring(offered), attribute("Choosing")
	))
	shot("menu02c_item_chest_choice")
	server("God", false)
	local hpBefore = humanoid.Health
	local whileChoosing = {}
	for _ = 1, 3 do
		table.insert(whileChoosing, tostring(server("HitMe", 10)))
		task.wait(0.5)
	end
	local hpChoosing = humanoid.Health
	Menus.choose(2)
	task.wait(0.3)
	local justAfter = tostring(server("HitMe", 10))
	-- Once the grace is over the next blow lands, whether it is this test's or an enemy's
	-- (an enemy's blow makes the test's own bounce off for a moment, so keep trying).
	task.wait(Config.Chests.ChoiceGrace)
	local later = {}
	for _ = 1, 6 do
		local result = tostring(server("HitMe", 10))
		table.insert(later, result)
		if result == "hit" then
			break
		end
		task.wait(0.4)
	end
	task.wait(0.3)
	server("God", true)
	log(string.format(
		"chest|three blows while choosing: %s (HP %.0f -> %.0f)|just after choosing: %s|once the %.1fs grace is over: %s (HP now %.0f)|screen=%s|%s",
		table.concat(whileChoosing, ","), hpBefore, hpChoosing, justAfter, Config.Chests.ChoiceGrace,
		table.concat(later, ","), humanoid.Health, tostring(Menus.current()), skills()
	))
	log(string.format("items|item 1 found|heard GearGained=%s|owned=[%s] equipped=[%s] of %s slots", tostring(heard.GearGained), attribute("GearOwned"), attribute("GearEquipped"), attribute("GearSlots")))

	-- Three more item chests. Each item goes into an empty slot as it is found; with all
	-- three slots full, the fourth waits in the inventory.
	for count = 2, 4 do
		local already = heard.ChestOpened or 0
		server("PlaceChest", "Item", 9)
		task.wait(0.6)
		local pressed = pressPrompt(nearestChestPrompt(), function()
			return (heard.ChestOpened or 0) > already
		end)
		if not pressed then
			server("OpenChest")
		end
		waitFor(function()
			return Menus.current() == "choice"
		end, 4)
		task.wait(0.5)
		if count == 4 then
			shot("menu02d_fourth_item_choice")
		end
		Menus.choose(1)
		task.wait(0.9)
		log(string.format("items|item %d found|owned=[%s] equipped=[%s] of %s slots", count, attribute("GearOwned"), attribute("GearEquipped"), attribute("GearSlots")))
	end
	log("items|after four item chests|" .. skills())
	shot("menu02e_slots_full_fourth_waits")

	-- Round 1 arrives.
	local appeared, took = waitFor(function()
		return number("Round") == 1 and #townEnemies(400) > 0
	end, 15)
	log(string.format("round|1 started=%s after %.1fs|%s", tostring(appeared), took, tostring(server("Town"))))

	-- XP and gold stay where they fall: defeat an enemy from a distance and nothing is earned.
	local fell, distance = server("DefeatFarthest")
	task.wait(1.3)
	log(string.format("pickups|enemy defeated %.0f studs away|on the ground: %s|%s", distance or -1, tostring(server("Pickups")), progress()))
	shot("menu03_playing_hud")
	if fell then
		photograph({ { "town00_xp_and_gold_on_the_ground", fell + Vector3.new(9, 6, 9), fell } }, Vector3.zero)
		character:PivotTo(CFrame.new(fell + Vector3.new(0, 3, 0)))
		task.wait(1.6)
		log(string.format("pickups|after walking over to them|on the ground: %s|%s", tostring(server("Pickups")), progress()))
	end

	photograph(VIEWS, ORIGIN)

	-- Walk the whole town on foot: every ramp, passage and bridge.
	character:PivotTo(CFrame.new(town(0, 5, 38)))
	task.wait(0.8)
	local failures = 0
	for index, leg in ROUTE do
		local target = town(leg[2], root.Position.Y - ORIGIN.Y, leg[3])
		local gap = (Vector3.new(target.X, 0, target.Z) - Vector3.new(root.Position.X, 0, root.Position.Z)).Magnitude
		local reached, seconds = walkTo(target, gap / 26 * 2.2 + 4)
		task.wait(0.25)
		local feet = feetHeight()
		local levelOk = leg[4] == nil or math.abs(feet - leg[4]) < 2.5
		if not reached or not levelOk then
			failures += 1
			log(string.format(
				"walk|%02d %s|%s in %.1fs|ground height %.1f (expected %s)",
				index, leg[1], reached and "reached" or "DID NOT REACH", seconds, feet, tostring(leg[4])
			))
		end
		if not reached then
			character:PivotTo(CFrame.new(town(leg[2], (leg[4] or 0) + 5, leg[3])))
			task.wait(0.8)
		end
	end
	log(string.format("walk|done|%d of %d legs failed", failures, #ROUTE))

	-- By now item chests and boxes of gold have been turning up on their own.
	log(string.format("chest|item chests announced so far=%s|waiting now: %s", tostring(heard.ChestAppeared), tostring(server("Chests"))))
	if lastChest then
		photograph({ { "town00b_a_chest_that_appeared", lastChest + Vector3.new(12, 9, 12), lastChest + Vector3.new(0, 6, 0) } }, Vector3.zero)
	end
	local box = nearestBox()
	if box then
		photograph({ { "town00c_a_box_of_gold", box + Vector3.new(8, 6, 8), box + Vector3.new(0, 1, 0) } }, Vector3.zero)
		-- Stand on it and swing. An enemy far off can pull a swing away, so try a few times.
		local goldBefore, broke, swings = number("Gold"), heard.BoxBroken or 0, 0
		while swings < 8 and (heard.BoxBroken or 0) == broke do
			swings += 1
			character:PivotTo(CFrame.new(box + Vector3.new(0, 3, 1.5)))
			task.wait(0.25)
			Controller.perform("Attack")
			task.wait(0.5)
		end
		character:PivotTo(CFrame.new(box + Vector3.new(0, 3, 0)))
		task.wait(2.4)
		log(string.format(
			"box|one that appeared by itself, with enemies about|broken=%s after %d swings (held %s gold)|gold %d -> %d|waiting now: %s",
			tostring((heard.BoxBroken or 0) > broke), swings, tostring(lastBoxGold), goldBefore, number("Gold"), tostring(server("Chests"))
		))
	else
		log("box|none was waiting to be broken")
	end

	-- Clear round 1, then watch round 2 arrive.
	local cleared, seconds = fightUntil(function()
		return number("RoundsCleared") >= 1
	end, 90)
	log(string.format("round|1 cleared=%s after %.0fs of fighting|%s", tostring(cleared), seconds, progress()))
	local second = waitFor(function()
		return number("Round") == 2 and #townEnemies(400) > 0
	end, 12)
	task.wait(3)
	log(string.format("round|2 started=%s|%s", tostring(second), tostring(server("Town"))))
	shot("menu04_round_two")

	-- Jump ahead to the round before the shop and clear it.
	-- (Round 15 rather than 10: round 11, after it, is a boss round, tested on its own.)
	log("round|skipping ahead|" .. tostring(server("SkipTo", 15)))
	waitFor(function()
		return number("Round") == 15 and #townEnemies(400) > 0
	end, 12)
	task.wait(4)
	log("round|15 under way|" .. tostring(server("Town")))
	-- Pretend four rounds are behind us, so that clearing this one is the fifth.
	server("SetRounds", 4)
	local before = number("RoundsCleared")
	local slotsBefore = attribute("GearSlots")
	local tenth, tenthSeconds = fightUntil(function()
		return number("RoundsCleared") > before
	end, 200)
	task.wait(0.4)
	log(string.format(
		"slots|fifth round cleared|slots %s -> %s|heard SlotGained=%s|the item that was waiting went into it: equipped=[%s]",
		slotsBefore, attribute("GearSlots"), tostring(heard.SlotGained), attribute("GearEquipped")
	))
	log(string.format("round|15 cleared=%s after %.0fs|%s", tostring(tenth), tenthSeconds, progress()))
	shot("menu05_shop_time_countdown")

	-- The trip to the shop.
	local SHOP = ORIGIN + Config.Town.ShopOffset
	local arrived, wait = waitFor(function()
		return player:GetAttribute("InShop") == true
	end, 12)
	task.wait(1)
	log(string.format(
		"shop|arrived=%s %.1fs after the round|from the middle of the yard x=%.0f z=%.0f feet=%.1f|%s",
		tostring(arrived), wait, (root.Position - SHOP).X, (root.Position - SHOP).Z,
		root.Position.Y - humanoid.HipHeight - root.Size.Y / 2 - SHOP.Y, progress()
	))
	local clock = number("RunTime")
	shot("menu06_shop_yard_hud")
	photograph(SHOP_VIEWS, SHOP)
	log(string.format("shop|run clock on arrival %d, about 8s later %d|%s", clock, number("RunTime"), tostring(server("Town"))))

	-- Buying. Five rounds are cleared, so the shop has Potions, Ethers and two items.
	log("shop|gold given for the test: " .. tostring(server("Gold", 1500)))
	character:PivotTo(CFrame.lookAt(SHOP + Vector3.new(0, 4, -8), SHOP + Vector3.new(0, 4, -19)))
	task.wait(0.8)
	local asked = pressPrompt(findPrompt(Workspace:WaitForChild("Town"), "ShopPrompt"), function()
		return Menus.current() == "shop"
	end)
	if not asked then
		Menus.showShop()
	end
	task.wait(0.6)
	log(string.format("shop|screen=%s, opened by %s|%s", tostring(Menus.current()), asked and "the shopkeeper's E prompt" or "the test", progress()))
	-- Which drinks have a row on the shop screen right now.
	local function stock()
		local found = {}
		for _, name in Config.ItemOrder do
			if Menus.shopRow(name) then
				table.insert(found, name)
			end
		end
		return table.concat(found, ",")
	end
	local function buy(what)
		local row = Menus.shopRow(what)
		if row then
			Menus.choose(row)
		end
		task.wait(0.6)
		return row ~= nil
	end

	local onSale = Gear.onSale(player)
	log(string.format(
		"shop|%s rounds cleared|drinks in stock=[%s]|items on sale=[%s] at %d gold each",
		attribute("RoundsCleared"), stock(), attribute("ShopItems"), Config.Shop.ItemPrice
	))
	shot("menu07_shop_screen")
	local shopItem = onSale[1]
	local goldBeforeItem = number("Gold")
	buy(shopItem)
	log(string.format(
		"shop|bought the first item|gold %d -> %d|sold=[%s]|owned it=%s|equipped it=%s (in the shop, items are equipped by hand)|heard GearGained=%s",
		goldBeforeItem, number("Gold"), attribute("ShopSold"),
		tostring(table.find(Gear.owned(player), shopItem) ~= nil), tostring(table.find(Gear.equipped(player), shopItem) ~= nil),
		tostring(heard.GearGained)
	))
	local goldAfterItem = number("Gold")
	buy(shopItem)
	log(string.format("shop|asked for it again|gold %d -> %d", goldAfterItem, number("Gold")))
	buy(onSale[2])
	log(string.format("shop|asked for the second item with %d gold left|gold now %d|sold=[%s]", goldAfterItem, number("Gold"), attribute("ShopSold")))
	shot("menu07b_shop_item_sold")
	buy("Ether")
	log(string.format("shop|asked for an ether|gold=%s potions=%s ethers=%s", attribute("Gold"), attribute("Item_Potion"), attribute("Item_Ether")))
	for attempt = 1, 8 do
		local gold = number("Gold")
		buy("Potion")
		log(string.format("shop|asked for potion %d|gold=%s potions=%s", attempt, attribute("Gold"), attribute("Item_Potion")))
		if number("Gold") == gold then
			break -- refused: out of gold, or carrying all nine
		end
	end
	shot("menu08_shop_refused")
	Menus.choose(1)
	task.wait(0.4)
	log("shop|screen after Done=" .. tostring(Menus.current()))

	-- Later visits stock more: Mega Potions and Mega Ethers after 10 rounds, Elixirs after 15.
	server("Gold", 700)
	for _, rounds in { 10, 15 } do
		server("SetRounds", rounds)
		task.wait(0.4)
		Menus.hide()
		task.wait(0.2)
		Menus.showShop()
		task.wait(0.5)
		log(string.format("shop|with %d rounds cleared|drinks in stock=[%s]", rounds, stock()))
	end
	shot("menu08c_shop_after_fifteen_rounds")
	local goldBeforeDrinks = number("Gold")
	buy("MegaPotion")
	buy("MegaEther")
	buy("Elixir")
	log(string.format(
		"shop|bought a Mega Potion, a Mega Ether and an Elixir|gold %d -> %d|carrying mega potions=%s mega ethers=%s elixirs=%s",
		goldBeforeDrinks, number("Gold"), attribute("Item_MegaPotion"), attribute("Item_MegaEther"), attribute("Item_Elixir")
	))
	Menus.choose(1)
	task.wait(0.4)
	server("SetRounds", 5)

	-- What they restore, against a Potion and an Ether.
	for _, drink in { "Potion", "MegaPotion", "Ether", "MegaEther", "Elixir" } do
		server("SetHealth", 10)
		server("SetMagic", 0)
		task.wait(0.4)
		local used = Controller.perform("Item", drink)
		task.wait(0.9)
		local hp, mp, maxHP = server("Vitals")
		log(string.format(
			"drink|%s from 10 HP and 0 MP|returned=%s|HP %.0f of %.0f|MP %.0f of %s|left=%s",
			drink, tostring(used), hp, maxHP, mp, attribute("MaxMP"), attribute("Item_" .. drink)
		))
	end
	server("SetHealth", 9999)
	server("Magic")

	-- The outfitter. A few items are handed over so there is more than a slot's worth.
	for _, id in { "FireCharm", "TumblersBoots", "LarkFeather", "KiteCloak", "DuelistsSash", "WindCharm", "CureCharm" } do
		server("GiveGear", id)
	end
	task.wait(0.4)
	character:PivotTo(CFrame.lookAt(SHOP + Vector3.new(30, 4, -1), SHOP + Vector3.new(30, 4, -12)))
	task.wait(0.8)
	local talked = pressPrompt(findPrompt(Workspace:WaitForChild("Town"), "GearPrompt"), function()
		return Menus.current() == "gear"
	end)
	if not talked then
		Menus.showGear()
		task.wait(0.4)
	end
	log(string.format("equip|screen=%s, opened by %s|%s", tostring(Menus.current()), talked and "the outfitter's E prompt" or "the test", skills()))
	shot("menu08a_equip_screen")

	-- An item's place on the screen: Done is first, then the items in the order found.
	local function place(id)
		return (table.find(Gear.owned(player), id) or 0) + 1
	end
	-- The three items the chests equipped are still on. Take them off, to start from nothing.
	for _, id in Gear.equipped(player) do
		Menus.choose(place(id))
		task.wait(0.5)
	end
	log(string.format("equip|took off what the chests had equipped|equipped=[%s] of %s slots", attribute("GearEquipped"), attribute("GearSlots")))
	for _, id in { "FireCharm", "TumblersBoots", "LarkFeather", "KiteCloak", "DuelistsSash" } do
		Menus.choose(place(id))
		task.wait(0.5)
		log(string.format("equip|clicked %s|equipped=[%s] of %s slots", id, attribute("GearEquipped"), attribute("GearSlots")))
	end
	shot("menu08b_equip_slots_full")

	-- With the Lark Feather and the Kite Cloak both on: a second jump, then a glide.
	Menus.choose(1)
	task.wait(0.4)
	character:PivotTo(CFrame.new(SHOP + Vector3.new(0, 4, 12)))
	task.wait(0.8)
	log("equip|jump, Space again at the top and held (Lark Feather and Kite Cloak on)|" .. jumpProfile())
	task.wait(0.6)
	character:PivotTo(CFrame.lookAt(SHOP + Vector3.new(30, 4, -1), SHOP + Vector3.new(30, 4, -12)))
	task.wait(0.8)
	local again = pressPrompt(findPrompt(Workspace:WaitForChild("Town"), "GearPrompt"), function()
		return Menus.current() == "gear"
	end)
	if not again then
		Menus.showGear()
		task.wait(0.4)
	end

	Menus.choose(place("KiteCloak"))
	task.wait(0.5)
	Menus.choose(place("DuelistsSash"))
	task.wait(0.5)
	log("equip|Kite Cloak taken off, Duelist's Sash put on|" .. skills())
	-- Leave one slot empty: it should fill itself on the way back to town.
	Menus.choose(place("DuelistsSash"))
	task.wait(0.5)
	local leftEmpty = attribute("GearEquipped")
	Menus.choose(1)
	task.wait(0.4)
	log("equip|screen after Done=" .. tostring(Menus.current()) .. "|left a slot empty: equipped=[" .. leftEmpty .. "]")

	-- Level up while resting, so the next round shows enemies scaling.
	server("GiveXP", 480)
	task.wait(0.5)
	log("shop|after 480 bonus XP|" .. progress())

	-- Walk out through the door.
	local out = walkTo(SHOP + Vector3.new(0, root.Position.Y - SHOP.Y, 41.5), 14)
	local back, backWait = waitFor(function()
		return player:GetAttribute("InShop") ~= true
	end, 6)
	task.wait(0.5)
	log(string.format(
		"door|walked to it=%s|back in town=%s after %.1fs|x=%.0f z=%.0f|%s",
		tostring(out), tostring(back), backWait, (root.Position - ORIGIN).X, (root.Position - ORIGIN).Z, progress()
	))
	log(string.format("fill|back in town with a slot empty|equipped=[%s] of %s slots|heard AutoEquipped=%s", attribute("GearEquipped"), attribute("GearSlots"), tostring(heard.AutoEquipped)))
	-- Put back the set the checks below expect.
	server("SetEquipped", "FireCharm,TumblersBoots,LarkFeather,DuelistsSash")
	task.wait(0.4)
	local eleventh = waitFor(function()
		return number("Round") == 16 and #townEnemies(400) > 0
	end, 12)
	task.wait(4)
	log(string.format("round|16 started=%s|%s", tostring(eleventh), tostring(server("Town"))))
	shot("menu09_round_sixteen")

	-- What the equipped items give, out in the town.
	Remotes.Action:FireServer("Equip", "CureCharm", true)
	task.wait(0.4)
	log("skills|asked to equip the Cure Charm away from the shop|" .. skills())
	server("Magic")
	local away = root.Position
	local rolled = Controller.perform("Dodge")
	task.wait(0.6)
	local magic = number("MP")
	local fire = Controller.perform("Cast", "Fire")
	task.wait(0.8)
	local cure = Controller.perform("Cast", "Cure")
	task.wait(0.4)
	log(string.format(
		"skills|Q moved %.1f studs (returned %s)|Fire returned %s, MP %d -> %d|Cure (not equipped) returned %s|server accepted: %s",
		(root.Position - away).Magnitude, tostring(rolled), tostring(fire), magic, number("MP"), tostring(cure), tostring(server("Accepted"))
	))
	character:PivotTo(CFrame.new(town(0, 5, 38)))
	task.wait(0.8)
	log("skills|jump, Space again at the top and held (Lark Feather on, Kite Cloak off)|" .. jumpProfile())
	task.wait(0.5)
	server("SpawnNear", "Thornback", 9)
	task.wait(1)
	log(string.format("skills|ground combo with the Duelist's Sash, attack pressed 12 times|damage per blow: %s|attack x%s", comboDamage(12), attribute("Attack")))

	-- Dying: the death screen, and the run on the leaderboard.
	server("God", false)
	task.wait(1.2)
	log("death|before|" .. progress())
	server("Kill")
	local screen = waitFor(function()
		return Menus.current() == "death"
	end, 6)
	log(string.format("death|screen appeared=%s|%s", tostring(screen), describeGuis()))
	task.wait(0.6)
	shot("menu10_death_screen")
	Menus.choose(2)
	local atMenu = waitFor(function()
		return Menus.current() == "main"
	end, 8)
	task.wait(1)
	log(string.format("runs|at main menu=%s|recorded=%s|%s", tostring(atMenu), tostring(server("RunCount")), attribute("Runs")))
	shot("menu11_leaderboard_one_run")

	-- A second, short run: restart from the death screen, and check everything reset.
	Menus.choose(2)
	if not adopt() then
		return
	end
	log("second run|start|" .. progress())
	task.wait(4)
	server("Kill")
	waitFor(function()
		return Menus.current() == "death"
	end, 6)
	task.wait(0.4)
	Menus.choose(1)
	task.wait(0.5)
	if not adopt() then
		return
	end
	log(string.format("restart|screen=%s|%s|%s", tostring(Menus.current()), progress(), tostring(server("Town"))))

	-- Leaving through the prompt does not add a run.
	Menus.askToLeave()
	task.wait(0.5)
	Menus.choose(2)
	local finished = waitFor(function()
		return Menus.current() == "main"
	end, 8)
	task.wait(1)
	log(string.format("runs|finished at main menu=%s|recorded=%s|%s", tostring(finished), tostring(server("RunCount")), attribute("Runs")))
	shot("menu12_leaderboard_two_runs")
end

-- Weapon arts and keepsakes -------------------------------------------------------------

-- Living enemies within `radius` of a point, nearest to it first.
local function enemiesNear(point, radius)
	local found = {}
	for _, model in CollectionService:GetTagged("Enemy") do
		local enemyRoot = model:FindFirstChild("HumanoidRootPart")
		local alive = (model:GetAttribute("HP") or 0) > 0
		if enemyRoot and alive and (enemyRoot.Position - point).Magnitude <= radius then
			table.insert(found, model)
		end
	end
	table.sort(found, function(a, b)
		return (a.HumanoidRootPart.Position - point).Magnitude < (b.HumanoidRootPart.Position - point).Magnitude
	end)
	return found
end

local function healthOf(models)
	local values = {}
	for _, model in models do
		table.insert(values, tostring(model:GetAttribute("HP")))
	end
	return table.concat(values, ",")
end

-- Uses an art on one enemy and reports how it went: how close the character got, when
-- the blow landed, what it did, and whether the art can be used again at once.
local function strikeWith(art, label, enemy, expected)
	local enemyRoot = enemy.HumanoidRootPart
	local startGap = (enemyRoot.Position - root.Position).Magnitude
	local before = enemy:GetAttribute("HP")
	local closest, landed = startGap, nil
	local lowest, lowestAt = math.huge, 0
	local started = os.clock()
	local tracking = RunService.PreRender:Connect(function()
		if enemyRoot.Parent then
			closest = math.min(closest, (enemyRoot.Position - root.Position).Magnitude)
		end
		local tip = measure().Tip
		local feet = root.Position.Y - humanoid.HipHeight - root.Size.Y / 2
		if tip and tip - feet < lowest then
			lowest, lowestAt = tip - feet, os.clock() - started
		end
	end)
	local struck = enemy:GetAttributeChangedSignal("HP"):Connect(function()
		landed = landed or os.clock() - started
	end)

	local returned = Controller.perform("Art", art)
	local peak = watch(1.1)
	local again = Controller.perform("Art", art)
	tracking:Disconnect()
	struck:Disconnect()
	log(string.format(
		"arts|%s|returned=%s|from %.0f studs, closest %.1f|landed after %.2fs|HP %s -> %s (expect -%d)|pressed again at once: returned=%s|blade tip lowest %.1f studs above the character's feet, %.2fs in|peak %s",
		label, tostring(returned), startGap, closest, landed or -1, tostring(before), tostring(enemy:GetAttribute("HP")),
		expected, tostring(again), lowest, lowestAt, describe(peak)
	))
end

-- The Training Arena: both arts on their keys, and the equipment and supplies stands.
local function artsTraining()
	local LONE = Vector3.new(18, 6, 10)
	local GROUP = Vector3.new(-17, 6, 9)
	local HOVER = Vector3.new(0, 18, -14)
	local attack = number("Attack")

	log(string.format("arts|training|%s|attack x%s", skills(), attribute("Attack")))
	shot("arts01_training_art_cells")

	-- Lance: from 56 studs, well past the reach of an ordinary attack.
	goTo(CFrame.lookAt(Vector3.new(18, 4, 66), Vector3.new(18, 4, 10)))
	local lone = enemiesNear(LONE, 12)[1]
	if lone then
		strikeWith("Lance", "Lance at the lone dummy", lone, math.round(26 * attack))
	end

	-- And up at the hover dummy, 14 studs off the ground.
	task.wait(2.6)
	goTo(CFrame.lookAt(Vector3.new(0, 4, 20), Vector3.new(0, 4, -14)))
	local hover = enemiesNear(HOVER, 12)[1]
	if hover then
		strikeWith("Lance", "Lance at the hover dummy", hover, math.round(26 * attack))
	end
	waitForGround()

	-- Scythe: standing among the three dummies.
	task.wait(4.6)
	goTo(CFrame.new(-17, 4, 9))
	local group = enemiesNear(GROUP, 12)
	local held = healthOf(group)
	local swept = Controller.perform("Art", "Scythe")
	local peak = watch(1)
	log(string.format(
		"arts|Scythe among %d dummies|returned=%s|HP %s -> %s (expect -%d each)|peak %s",
		#group, tostring(swept), held, healthOf(group), math.round(16 * attack), describe(peak)
	))

	-- The two stands, seen from the spawn pad.
	photograph({ { "arts01b_training_stands", Vector3.new(0, 8, 66), Vector3.new(0, 4, 96) } }, Vector3.zero)

	-- The equipment stand: any item can be put on or taken off there.
	local arena = Workspace:WaitForChild("Arena")
	goTo(CFrame.lookAt(Vector3.new(-16, 4, 84), Vector3.new(-16, 4, 96)))
	local viaPrompt = pressPrompt(findPrompt(arena, "GearPrompt"), function()
		return Menus.current() == "gear"
	end)
	if not viaPrompt then
		Menus.showGear()
		task.wait(0.4)
	end
	log(string.format(
		"stand|equipment screen=%s, opened by %s|owns %d of %d items|equipped=%d of %s slots",
		tostring(Menus.current()), viaPrompt and "its E prompt" or "the test", #Gear.owned(player), #Gear.Items,
		#Gear.equipped(player), attribute("GearSlots")
	))
	shot("arts02_training_equipment_stand")
	Menus.choose(1)
	task.wait(0.4)

	-- Puts an item on or takes it off at the stand's screen, as clicking it would.
	local function wear(id, on)
		Menus.showGear()
		task.wait(0.4)
		if (table.find(Gear.equipped(player), id) ~= nil) ~= on then
			Menus.choose((table.find(Gear.owned(player), id) or 0) + 1)
			task.wait(0.5)
		end
		Menus.choose(1)
		task.wait(0.3)
		return table.find(Gear.equipped(player), id) ~= nil
	end

	-- A skill taken off stops working, and works again once it is back on.
	wear("FireCharm", false)
	server("Magic")
	local without = Controller.perform("Cast", "Fire")
	local spellsWithout = table.concat(Gear.spells(player), ",")
	wear("FireCharm", true)
	task.wait(0.3)
	local with = Controller.perform("Cast", "Fire")
	task.wait(0.8)
	log(string.format("stand|Fire Charm taken off: cast returned %s, spells=[%s]|put back on: cast returned %s|%s", tostring(without), spellsWithout, tostring(with), skills()))

	-- The passive items work here too, once equipped.
	local costBefore = Gear.spellCost(player, "Fire")
	wear("WandArt", true)
	log(string.format("stand|Wand Art put on|Fire costs %d MP, was %d", Gear.spellCost(player, "Fire"), costBefore))
	wear("WandArt", false)

	-- The two combo arts: the usual combo, then each art, measured on the lone dummy.
	for _, case in { { nil, "no combo art" }, { "DaggerArt", "Dagger Art" }, { "GreatswordArt", "Greatsword Art" } } do
		local note = ""
		if case[1] == "GreatswordArt" then
			-- With the Dagger Art still on, the stand refuses it.
			note = "|clicked with the Dagger Art still on: equipped=" .. tostring(wear("GreatswordArt", true))
			wear("DaggerArt", false)
		end
		if case[1] then
			wear(case[1], true)
		end
		task.wait(4.8) -- long enough for the dummy to heal and go back to its spot
		goTo(CFrame.lookAt(Vector3.new(18, 4, 17), Vector3.new(18, 4, 10)))
		local target = enemiesNear(LONE, 14)[1]
		local before = target and target:GetAttribute("HP")
		local gap = target and (target.HumanoidRootPart.Position - root.Position).Magnitude or -1
		local damage, gaps = comboDamage(14)
		log(string.format(
			"stand|%s|combo art in use=%s|ground combo, damage per blow: %s|seconds between blows: %s|dummy %.1f studs away, HP %s -> %s%s",
			case[2], tostring((Gear.comboArt(player))), damage, gaps, gap, tostring(before),
			tostring(target and target:GetAttribute("HP")), note
		))
	end
	wear("GreatswordArt", false)

	-- Without the Lance Art an attack does not leap up to the hover dummy; with it, it does.
	for _, on in { false, true } do
		wear("LanceArt", on)
		task.wait(4.6) -- long enough for the dummy to heal and go back to its spot
		goTo(CFrame.lookAt(Vector3.new(0, 4, 2), Vector3.new(0, 4, -14)))
		local hover = enemiesNear(HOVER, 12)[1]
		if hover then
			local floor = root.Position.Y
			local highest = floor
			local before = hover:GetAttribute("HP")
			local gap = (hover.HumanoidRootPart.Position - root.Position).Magnitude
			local up = hover.HumanoidRootPart.Position.Y - floor
			local tracking = RunService.PreRender:Connect(function()
				highest = math.max(highest, root.Position.Y)
			end)
			Controller.perform("Attack")
			task.wait(0.9)
			tracking:Disconnect()
			log(string.format(
				"dash|Lance Art %s|one attack at the hover dummy, %.0f studs away and %.0f up|rose %.1f studs|HP %s -> %s",
				on and "on" or "off", gap, up, highest - floor,
				tostring(before), tostring(hover:GetAttribute("HP"))
			))
			waitForGround()
		end
	end

	-- The supplies stand: every drink, free.
	goTo(CFrame.lookAt(Vector3.new(16, 4, 84), Vector3.new(16, 4, 96)))
	local asked = pressPrompt(findPrompt(arena, "ShopPrompt"), function()
		return Menus.current() == "shop"
	end)
	if not asked then
		Menus.showShop()
		task.wait(0.4)
	end
	local rows = {}
	for _, name in Config.ItemOrder do
		table.insert(rows, name .. "=" .. tostring(Menus.shopRow(name) ~= nil))
	end
	log(string.format("stand|supplies screen=%s, opened by %s|on offer: %s", tostring(Menus.current()), asked and "its E prompt" or "the test", table.concat(rows, " ")))
	shot("arts02b_training_supplies_stand")
	for _, name in { "Elixir", "Elixir", "MegaPotion", "MegaEther" } do
		Menus.choose(Menus.shopRow(name) or 1)
		task.wait(0.5)
	end
	Menus.choose(1)
	task.wait(0.4)
	log(string.format(
		"stand|took two Elixirs, a Mega Potion and a Mega Ether|gold=%s|carrying elixirs=%s mega potions=%s mega ethers=%s",
		attribute("Gold"), attribute("Item_Elixir"), attribute("Item_MegaPotion"), attribute("Item_MegaEther")
	))
	server("SetHealth", 10)
	server("SetMagic", 0)
	task.wait(0.4)
	local drank = Controller.perform("Item", "Elixir")
	task.wait(0.9)
	local hpAfter, mpAfter, hpMax = server("Vitals")
	log(string.format("stand|Elixir from 10 HP and 0 MP|returned=%s|HP %.0f of %.0f|MP %.0f of %s|elixirs left=%s", tostring(drank), hpAfter, hpMax, mpAfter, attribute("MaxMP"), attribute("Item_Elixir")))

	-- The two new clips, held still.
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep("SelfTestCamera", Enum.RenderPriority.Camera.Value + 5, function()
		local focus = root.Position + Vector3.new(0, 0.2, 0)
		local offset = root.CFrame.LookVector * 10 + root.CFrame.RightVector * 6.5 + Vector3.new(0, 2.5, 0)
		camera.CFrame = CFrame.lookAt(focus + offset, focus)
	end)
	goTo(CFrame.new(0, 4, 78))
	local hidden = hideInterface()
	for _, entry in {
		{ "anim09a_lance_couched", "LanceThrust", 0 },
		{ "anim09b_lance_thrust", "LanceThrust", 0.16 },
		{ "anim09c_scythe_start", "ScytheSweep", 0.1 },
		{ "anim09d_scythe_sweep", "ScytheSweep", 0.36 },
	} do
		Controller.preview(entry[2], entry[3])
		task.wait(0.5)
		shot(entry[1], string.format("bladeTipAboveFloor=%.1f", measure().Tip or -99))
		Controller.preview(nil)
		task.wait(0.3)
	end
	showInterface(hidden)
	RunService:UnbindFromRenderStep("SelfTestCamera")
	camera.CameraType = Enum.CameraType.Custom
end

-- A run in town: what each of the nine new items does, measured.
local function artsTown()
	local action = Remotes:WaitForChild("Action")

	server("God", true)
	log("arts|town|" .. tostring(server("Quiet", 900)) .. "|" .. skills())
	task.wait(0.5)

	-- A fresh enemy in front of the character, in an otherwise empty town. The character
	-- is put on a clear line across the west side of the square first, so that an enemy 60
	-- studs ahead is still out in the open.
	local ANCHOR = CFrame.lookAt(town(-40, 4, 40), town(-40, 4, -20))
	local function face(kind, distance, settle)
		server("Quiet", 900)
		character:PivotTo(ANCHOR)
		root.AssemblyLinearVelocity = Vector3.zero
		task.wait(0.6)
		server("SpawnNear", kind, distance)
		task.wait(settle)
		return townEnemies(120)[1]
	end

	-- A run starts without the arts: Z and X do nothing, even asked of the server directly.
	local thorn = face("Thornback", 9, 1)
	local z = Controller.perform("Art", "Lance")
	local x = Controller.perform("Art", "Scythe")
	task.wait(0.8)
	local thornHP = thorn and thorn.model:GetAttribute("HP")
	if thorn then
		action:FireServer("Hit", "Lance", 1, { thorn.model })
		task.wait(0.2)
		action:FireServer("Hit", "Scythe", 1, { thorn.model })
		task.wait(0.4)
	end
	log(string.format(
		"arts|no items|Z returned %s, X returned %s|the same sent straight to the server: Thornback HP %s -> %s",
		tostring(z), tostring(x), tostring(thornHP), tostring(thorn and thorn.model:GetAttribute("HP"))
	))

	-- An attack dashes to an enemy 20 studs ahead only with the Lance Art equipped.
	for _, case in { { "", "no items" }, { "LanceArt", "the Lance Art" } } do
		server("SetEquipped", case[1])
		local far = face("Brambling", 20, 0.3)
		server("FreezeAll", 6)
		task.wait(0.3)
		if far then
			local start = root.Position
			local closest = (far.root.Position - start).Magnitude
			local before = far.model:GetAttribute("HP")
			local tracking = RunService.PreRender:Connect(function()
				if far.root.Parent then
					closest = math.min(closest, (far.root.Position - root.Position).Magnitude)
				end
			end)
			Controller.perform("Attack")
			task.wait(0.9)
			tracking:Disconnect()
			log(string.format(
				"dash|%s|one attack, a Brambling %.0f studs ahead|moved %.1f studs|closest %.1f|Brambling HP %s -> %s",
				case[2], (far.root.Position - start).Magnitude, (root.Position - start).Magnitude, closest,
				tostring(before), tostring(far.model:GetAttribute("HP"))
			))
		end
	end

	-- Boxes of gold: a swing breaks one, and so do the Scythe and a spell that covers an area.
	local breakers = {
		{ "a plain swing", "", function()
			return Controller.perform("Attack")
		end },
		{ "the Scythe sweep", "ScytheArt", function()
			return Controller.perform("Art", "Scythe")
		end },
		{ "Wind", "WindCharm", function()
			server("Magic")
			return Controller.perform("Cast", "Wind")
		end },
	}
	for _, case in breakers do
		server("SetEquipped", case[2])
		server("Quiet", 900)
		character:PivotTo(ANCHOR)
		root.AssemblyLinearVelocity = Vector3.zero
		task.wait(0.6)
		local where = server("PlaceBox", 7)
		task.wait(0.5)
		if case[1] == "a plain swing" then
			shot("arts02c_box_of_gold")
		end
		local goldBefore, broke = number("Gold"), heard.BoxBroken or 0
		lastBoxGold = nil
		local returned = case[3]()
		waitFor(function()
			return (heard.BoxBroken or 0) > broke
		end, 2)
		task.wait(0.3)
		local ground = tostring(server("Pickups"))
		if where then
			character:PivotTo(CFrame.new(where + Vector3.new(0, 4, 0)))
		end
		task.wait(2.4)
		log(string.format(
			"box|%s|returned=%s|broken=%s (held %s gold)|on the ground just after: %s|gold %d -> %d|waiting now: %s",
			case[1], tostring(returned), tostring((heard.BoxBroken or 0) > broke), tostring(lastBoxGold), ground,
			goldBefore, number("Gold"), tostring(server("Chests"))
		))
		task.wait(1)
	end

	-- The two combo arts, at level 1: the damage of each blow and the time between blows.
	for _, case in { { "", "no combo art" }, { "DaggerArt", "Dagger Art" }, { "GreatswordArt", "Greatsword Art" } } do
		server("SetEquipped", case[1])
		face("Thornback", 9, 1)
		local damage, gaps = comboDamage(12)
		log(string.format(
			"arts|%s|ground combo, attack pressed 12 times|damage per blow: %s|seconds between blows: %s|attack x%s",
			case[2], damage, gaps, attribute("Attack")
		))
	end

	-- Only one combo art is equipped, however they are found.
	server("SetEquipped", "")
	server("Quiet", 900)
	local first = { server("GiveGear", "DaggerArt") }
	local second = { server("GiveGear", "GreatswordArt") }
	local third = { server("GiveGear", "LanceArt") }
	task.wait(0.3)
	log(string.format(
		"arts|found Dagger Art, Greatsword Art, then Lance Art, with three slots empty|equipped on the spot: %s, %s, %s|equipped=[%s] of %s slots|would the other combo art be equipped next: %s",
		tostring(first[2]), tostring(second[2]), tostring(third[2]), attribute("GearEquipped"), attribute("GearSlots"),
		tostring(Gear.equipsNext(player, "GreatswordArt"))
	))

	-- Lance: an enemy far outside ordinary attack range.
	server("SetEquipped", "LanceArt,ScytheArt")
	task.wait(0.4)
	log("arts|Lance Art and Scythe Art equipped|" .. skills())
	shot("arts03_town_lance_and_scythe_cells")
	local far = face("Brambling", 60, 0.5)
	if far then
		strikeWith("Lance", "Lance at a Brambling", far.model, 26)
	end

	-- Scythe: an enemy it defeats drops more XP. Then the same enemy defeated by a plain
	-- attack, for comparison.
	for _, case in { { "Art", "Scythe", "the Scythe sweep" }, { "Attack", nil, "a plain attack" } } do
		face("Brambling", 8, 0.8)
		server("Weaken", 5)
		local xpBefore, reaped = number("XP"), heard.Reaped or 0
		lastReaped = nil
		local returned = Controller.perform(case[1], case[2])
		waitFor(function()
			return #townEnemies(120) == 0
		end, 2)
		task.wait(0.15)
		local ground = tostring(server("XPOnGround"))
		task.wait(3)
		log(string.format(
			"arts|a Brambling worth 10 XP defeated by %s|returned=%s|on the ground just after: %s|heard Reaped=%d (extra %s)|XP %d -> %d",
			case[3], tostring(returned), ground, (heard.Reaped or 0) - reaped, tostring(lastReaped), xpBefore, number("XP")
		))
	end

	-- Wand: what Fire costs, on the menu and on the server.
	server("Quiet", 900)
	for _, case in { { "FireCharm", "Fire Charm alone" }, { "FireCharm,WandArt", "Fire Charm and Wand Art" } } do
		server("SetEquipped", case[1])
		task.wait(0.4)
		server("Magic")
		task.wait(0.3)
		local _, before = server("Vitals")
		local returned = Controller.perform("Cast", "Fire")
		task.wait(0.35)
		local _, after = server("Vitals")
		log(string.format(
			"arts|%s|the menu says Fire costs %d MP|cast returned %s|MP %.1f -> %.1f",
			case[2], Gear.spellCost(player, "Fire"), tostring(returned), before, after
		))
		task.wait(0.7)
	end
	CommandMenu.move(1)
	CommandMenu.confirm()
	task.wait(0.4)
	shot("arts04_wand_art_magic_list")
	CommandMenu.back()
	CommandMenu.move(-1)

	-- Staff: Fire's damage, Cure's healing, Defend's bubble and how long Stop lasts.
	for _, staff in { false, true } do
		local label = staff and "with the Staff Art" or "without the Staff Art"
		local extra = staff and ",StaffArt" or ""
		server("SetEquipped", "FireCharm" .. extra)
		local target = face("Thornback", 14, 0.8)
		server("Magic")
		local before = target and target.model:GetAttribute("HP")
		Controller.perform("Cast", "Fire")
		task.wait(1.3)
		local after = target and target.model:GetAttribute("HP")

		server("SetEquipped", "CureCharm,DefendCharm,StopCharm" .. extra)
		face("Brambling", 10, 0.5)
		server("Magic")
		server("SetHealth", 20)
		task.wait(0.3)
		Controller.perform("Cast", "Cure")
		task.wait(0.9)
		local healed = server("Vitals")
		server("Magic")
		Controller.perform("Cast", "Defend")
		task.wait(0.9)
		local shield = attribute("Shield")
		server("Magic")
		lastStop = nil
		Controller.perform("Cast", "Stop")
		task.wait(0.9)
		log(string.format(
			"arts|%s|Fire: Thornback HP %s -> %s|Cure from 20 HP: now %.0f|Defend bubble takes %s hits|Stop froze for %s seconds",
			label, tostring(before), tostring(after), healed, shield, tostring(lastStop)
		))
		server("DropShield")
		task.wait(6.2) -- Defend's cooldown
	end

	-- The two regeneration keepsakes: four seconds from 40 HP and no MP.
	server("God", false)
	server("Quiet", 900)
	for _, case in { { "", "no keepsake" }, { "HearthglowLocket", "Hearthglow Locket" }, { "MoonwickLantern", "Moonwick Lantern" } } do
		server("SetEquipped", case[1])
		task.wait(0.3)
		server("SetHealth", 40)
		server("SetMagic", 0)
		task.wait(4)
		local hp, mp, maxHP = server("Vitals")
		log(string.format("arts|%s|four seconds from 40 HP and 0 MP|HP %.1f of %.0f|MP %.1f", case[2], hp, maxHP, mp))
	end

	-- The Last Ember: a blow that would defeat the player uses it up instead.
	for _, id in { "LastEmber", "FireCharm", "CureCharm" } do
		server("GiveGear", id)
	end
	server("SetEquipped", "LastEmber,FireCharm,CureCharm")
	task.wait(0.4)
	server("SetHealth", 30)
	task.wait(0.3)
	local ownedBefore = attribute("GearOwned")
	local blow = tostring(server("HitMe", 9999))
	task.wait(0.5)
	local hp, _, maxHP = server("Vitals")
	local straightAfter = tostring(server("HitMe", 50))
	log(string.format(
		"arts|Last Ember|a blow of 9999 at 30 HP: %s|HP now %.0f of %.0f|heard Revived=%s|a blow of 50 straight after: %s|owned [%s] -> [%s]|equipped=[%s]",
		blow, hp, maxHP, tostring(heard.Revived), straightAfter, ownedBefore, attribute("GearOwned"), attribute("GearEquipped")
	))
	shot("arts05_last_ember_used")
	task.wait(Config.Keepsakes.Revive.Safe + 0.4)

	-- Found again, it also saves a fall out of the town.
	server("GiveGear", "LastEmber")
	server("SetEquipped", "LastEmber")
	task.wait(0.4)
	server("Drop")
	task.wait(1.8)
	local afterFall = server("Vitals")
	local offset = root.Position - ORIGIN
	log(string.format(
		"arts|Last Ember, dropped below the town|alive=%s|now at x=%.0f y=%.0f z=%.0f|HP %.0f|heard Revived=%s|equipped=[%s]|still owned=%s",
		tostring(humanoid.Health > 0), offset.X, offset.Y, offset.Z, afterFall, tostring(heard.Revived),
		attribute("GearEquipped"), tostring(table.find(Gear.owned(player), "LastEmber") ~= nil)
	))

	-- Every item there is, on the outfitter's screen. Getting to the shop means clearing
	-- a round, which is done here with the Greatsword Art.
	server("God", true)
	for _, item in Gear.Items do
		server("GiveGear", item.Id)
	end
	server("SetEquipped", "GreatswordArt,DuelistsSash,ScytheArt")
	server("GiveXP", 300)
	task.wait(0.5)
	server("SkipTo", 5)
	waitFor(function()
		return number("Round") == 5 and #townEnemies(400) > 0
	end, 15)
	task.wait(2)
	server("SetRounds", 4)
	local cleared = number("RoundsCleared")
	local _, fought = fightUntil(function()
		return number("RoundsCleared") > cleared
	end, 200)
	local inShop = waitFor(function()
		return player:GetAttribute("InShop") == true
	end, 14)
	task.wait(1)
	Menus.showGear()
	task.wait(0.5)
	log(string.format(
		"arts|round 5 cleared with the Greatsword Art in %.0fs|in the shop=%s|screen=%s|owns %d of %d items|equipped=[%s] of %s slots",
		fought, tostring(inShop), tostring(Menus.current()), #Gear.owned(player), #Gear.Items, attribute("GearEquipped"), attribute("GearSlots")
	))
	shot("arts06_equip_screen_every_item")

	local function place(id)
		return (table.find(Gear.owned(player), id) or 0) + 1
	end
	for _, id in Gear.equipped(player) do
		Menus.choose(place(id))
		task.wait(0.4)
	end
	Menus.choose(place("DaggerArt"))
	task.wait(0.5)
	Menus.choose(place("GreatswordArt"))
	task.wait(0.5)
	log("arts|equip screen, everything off, then Dagger Art and Greatsword Art clicked|equipped=[" .. attribute("GearEquipped") .. "]")
	shot("arts07_only_one_combo_art")
	action:FireServer("Equip", "GreatswordArt", true)
	task.wait(0.5)
	log("arts|the Greatsword Art asked of the server directly|equipped=[" .. attribute("GearEquipped") .. "]")
	Menus.choose(place("DaggerArt"))
	task.wait(0.5)
	Menus.choose(place("GreatswordArt"))
	task.wait(0.5)
	log("arts|Dagger Art taken off, Greatsword Art clicked|equipped=[" .. attribute("GearEquipped") .. "]")
	Menus.choose(1)
	task.wait(0.4)

	-- Without the Last Ember, the same blow ends the run.
	server("God", false)
	server("SetEquipped", "FireCharm")
	task.wait(0.4)
	local last = tostring(server("HitMe", 9999))
	local screen = waitFor(function()
		return Menus.current() == "death"
	end, 6)
	log(string.format("arts|no Last Ember: a blow of 9999 -> %s|death screen=%s|heard Revived=%s", last, tostring(screen), tostring(heard.Revived)))
	task.wait(0.5)
	Menus.choose(2)
	waitFor(function()
		return Menus.current() == "main"
	end, 8)
	task.wait(1)
end

-- Boss rounds ---------------------------------------------------------------------------

-- The boss on the field, if there is one.
local function bossModel()
	for _, model in CollectionService:GetTagged("Boss") do
		if (model:GetAttribute("HP") or 0) > 0 and model:FindFirstChild("HumanoidRootPart") then
			return model
		end
	end
	return nil
end

local function vitals()
	local hp = server("Vitals")
	return hp
end

-- Waits for a boss round to bring the player to the arena and the boss to appear there.
-- Returns a line saying how that went.
local function enterBossRound(number)
	local ARENA = ORIGIN + Config.Bosses.Offset
	local soon = heard.BossSoon or 0
	server("SkipTo", number)
	local announced, announcedAfter = waitFor(function()
		return (heard.BossSoon or 0) > soon
	end, 10)
	local started = os.clock()
	local arrived = waitFor(function()
		return player:GetAttribute("InBoss") == true
	end, 10)
	local arrivedAfter = os.clock() - started
	task.wait(0.3)
	local offset = root.Position - ARENA
	local feet = root.Position.Y - humanoid.HipHeight - root.Size.Y / 2 - ARENA.Y
	local appeared = waitFor(bossModel, 8)
	local appearedAfter = os.clock() - started
	task.wait(0.8)
	return string.format(
		"round %d announced=%s after %.1fs|in the arena=%s %.1fs after that, at x=%.0f z=%.0f from its middle, feet %.1f above its floor|boss appeared=%s %.1fs after the announcement|round=%s|%s",
		number, tostring(announced), announcedAfter, tostring(arrived), arrivedAfter, offset.X, offset.Z, feet,
		tostring(appeared), appearedAfter, attribute("Round"), tostring(server("Boss"))
	)
end

-- Has the boss land one attack on the player and reports what it did. place: where the
-- player stands, from the boss. during(windup): what the player does while it winds up.
-- Puts the player `distance` from the boss, on its side toward the arena's middle (so never
-- past the wall), facing it. Returns the boss's position.
local function standFromBoss(distance)
	local ARENA = ORIGIN + Config.Bosses.Offset
	local position = server("BossPosition")
	if not position then
		return nil
	end
	local inward = Vector3.new(ARENA.X - position.X, 0, ARENA.Z - position.Z)
	inward = inward.Magnitude > 4 and inward.Unit or Vector3.zAxis
	local spot = position + inward * distance
	character:PivotTo(CFrame.lookAt(Vector3.new(spot.X, root.Position.Y, spot.Z), Vector3.new(position.X, root.Position.Y, position.Z)))
	root.AssemblyLinearVelocity = Vector3.zero
	return position
end

local function bossAttack(name, label, distance, during)
	server("BossHold", 30)
	server("BossClearAdds")
	server("SetHealth", 9999)
	standFromBoss(distance)
	task.wait(0.6)
	local hpBefore = vitals()
	local hurts = heard.Hurt or 0
	local blasts = heard.BossBlast or 0
	lastTell = nil
	server("BossAttack", name)
	waitFor(function()
		return lastTell ~= nil
	end, 3)
	local windup = lastTell and lastTell.windup or 0
	if during then
		during(windup)
	end
	waitFor(function()
		return (heard.BossBlast or 0) > blasts
	end, windup + 1.5)
	task.wait(1.2)
	local hpAfter = vitals()
	log(string.format(
		"bossattack|%s|%s|windup %.2fs|player HP %.0f -> %.0f|hit %d times|%s|%s",
		name, label, windup, hpBefore, hpAfter, (heard.Hurt or 0) - hurts, tostring(server("BossLanded")), tostring(server("Boss"))
	))
	task.wait(0.4)
end

-- Defeats the boss and follows the players to the shop.
local function leaveBossRound(label)
	local cleared, defeated = number("RoundsCleared"), heard.BossDefeated or 0
	local beaten = server("DefeatBoss")
	task.wait(0.8)
	local ground = tostring(server("Pickups"))
	local toShop, took = waitFor(function()
		return player:GetAttribute("InShop") == true
	end, 12)
	task.wait(0.8)
	log(string.format(
		"boss|%s defeated=%s|heard BossDefeated=%s|dropped: %s|at the shop=%s %.1fs later|InBoss=%s|rounds cleared %d -> %d|round=%s|boss fights=%s|left: %s",
		label, tostring(beaten), tostring((heard.BossDefeated or 0) > defeated), ground, tostring(toShop), took,
		attribute("InBoss"), cleared, number("RoundsCleared"), attribute("Round"), attribute("BossFights"), tostring(server("Boss"))
	))
end

-- Walks out of the shop yard, back into town.
local function leaveShop()
	local SHOP = ORIGIN + Config.Town.ShopOffset
	character:PivotTo(CFrame.new(SHOP + Vector3.new(0, 4, 30)))
	task.wait(0.6)
	walkTo(SHOP + Vector3.new(0, root.Position.Y - SHOP.Y, 41.5), 10)
	waitFor(function()
		return player:GetAttribute("InShop") ~= true
	end, 6)
	task.wait(1)
end

local function bossSuite()
	local ARENA = ORIGIN + Config.Bosses.Offset
	server("God", true)
	server("GiveXP", 300)
	for _, id in { "LanceArt", "TumblersBoots", "DuelistsSash", "FireCharm" } do
		server("GiveGear", id)
	end
	task.wait(0.5)
	log("boss|start|" .. progress())

	-- Round 11: the first boss.
	log("boss|first|" .. enterBossRound(11))
	shot("boss01_arrived_boss_bar")
	server("BossHold", 30)
	photograph({ { "boss02_the_arena", Vector3.new(0, 70, 105), Vector3.new(0, 0, -6) } }, ARENA)

	-- Its attacks, one at a time, with the player standing in the way, then getting out of it.
	server("God", false)
	bossAttack("Swipe", "standing 7 studs in front", 7)
	bossAttack("Slam", "standing 14 studs away", 14)
	bossAttack("Slam", "jumping just before it lands", 14, function(windup)
		-- The server sees the character a moment late, so the jump goes a little early.
		task.wait(math.max(0, windup - 0.55))
		humanoid.Jump = true
	end)
	bossAttack("Thorns", "standing still", 20)
	bossAttack("Thorns", "running clear as they show", 20, function()
		task.wait(0.25)
		-- Sideways, well away from every mark round the old spot, and still inside the wall.
		character:PivotTo(root.CFrame * CFrame.new(34, 0, 0))
	end)
	bossAttack("Seedlings", "two Bramblings called up", 20)
	server("God", true)

	-- Pictures of the boss, and of the warnings on the ground.
	server("BossHold", 30)
	server("BossClearAdds")
	local where = standFromBoss(30)
	task.wait(0.8)
	if where then
		photograph({ { "boss03_briarheart", Vector3.new(14, 6, 20), Vector3.new(0, 2, 0) } }, where)
	end
	for _, case in { { "Slam", "boss04_slam_warning" }, { "Thorns", "boss05_thorns_warning" } } do
		server("BossHold", 30)
		standFromBoss(26)
		task.wait(0.5)
		server("BossAttack", case[1])
		task.wait(0.45)
		shot(case[2])
		task.wait(0.5)
	end

	-- Hitting it: a boss is hurt but not shoved about.
	server("BossClearAdds")
	local position = standFromBoss(8)
	if position then
		task.wait(0.4)
		local model = bossModel()
		local before = model and model:GetAttribute("HP")
		server("BossHold", 30)
		local start = server("BossPosition")
		local damage = comboDamage(12)
		local after = server("BossPosition")
		log(string.format(
			"boss|attacked 12 times from beside it|damage per blow: %s|HP %s -> %s|it moved %.1f studs",
			damage, tostring(before), tostring(model and model:GetAttribute("HP")), start and after and (after - start).Magnitude or -1
		))
	end

	-- Below half its health it is enraged, and winds up faster.
	local enraged = heard.BossEnraged or 0
	server("HurtBoss", 0.45)
	local angry = waitFor(function()
		return (heard.BossEnraged or 0) > enraged
	end, 3)
	log("boss|left at 45% of its health|heard BossEnraged=" .. tostring(angry))
	server("God", false)
	bossAttack("Swipe", "enraged, standing 7 studs in front", 7)
	server("God", true)

	leaveBossRound("Briarheart")
	shot("boss06_shop_after_the_boss")

	-- Round 22: the second boss, stronger for being the second.
	leaveShop()
	log("boss|second|" .. enterBossRound(22))
	server("BossHold", 30)
	local lantern = standFromBoss(30)
	task.wait(0.8)
	if lantern then
		photograph({ { "boss07_great_lantern", Vector3.new(14, 4, 20), Vector3.new(0, 1, 0) } }, lantern)
	end
	shot("boss08_great_lantern_bar")
	server("God", false)
	bossAttack("Volley", "standing 24 studs in front", 24)
	bossAttack("Flare", "standing 12 studs away", 12)
	bossAttack("Embers", "standing still", 24)
	server("God", true)
	server("BossHold", 30)
	standFromBoss(24)
	task.wait(0.5)
	server("BossAttack", "Embers")
	task.wait(0.45)
	shot("boss09_embers_warning")
	task.wait(1)
	leaveBossRound("the Great Lantern")

	-- Round 33: Briarheart again, stronger still. This time the player is defeated.
	leaveShop()
	log("boss|third|" .. enterBossRound(33))
	server("God", false)
	server("Kill")
	local screen = waitFor(function()
		return Menus.current() == "death"
	end, 6)
	task.wait(0.6)
	log(string.format("boss|defeated in the arena|death screen=%s|InBoss=%s", tostring(screen), attribute("InBoss")))
	Menus.choose(2)
	waitFor(function()
		return Menus.current() == "main"
	end, 8)
	task.wait(1.2)
	log(string.format("boss|at the main menu|runs=%s|left in the arena: %s|%s", attribute("Runs"), tostring(server("Boss")), tostring(server("Rounds"))))
end

-- Saving, across two Studio sessions ----------------------------------------------------

-- What a saved run should bring back, as one line that can be compared.
local SNAPSHOT = {
	"Level", "XP", "Kills", "RoundsCleared", "Round", "Gold", "RunTime", "Item_Potion", "Item_Ether",
	"GearOwned", "GearEquipped", "GearSlots", "ShopItems", "ShopSold", "BossFights",
}

local function snapshot()
	local parts = {}
	for _, name in SNAPSHOT do
		table.insert(parts, name .. "=" .. tostring(player:GetAttribute(name)))
	end
	return table.concat(parts, " ")
end

local function toMainFromDeath()
	server("Kill")
	waitFor(function()
		return Menus.current() == "death"
	end, 6)
	task.wait(0.4)
	Menus.choose(2) -- Main Menu
	local back = waitFor(function()
		return Menus.current() == "main"
	end, 8)
	task.wait(1)
	return back
end

-- The first session: a run that ends in defeat, then a run saved at the shop's save door.
local function savesFirst()
	local SHOP = ORIGIN + Config.Town.ShopOffset
	log(string.format("saves1|menu|kept in %s|SavedRun=[%s]|runs=%s", attribute("SaveKind"), attribute("SavedRun"), attribute("Runs")))
	shot("save01_menu_nothing_saved")

	Menus.choose(2) -- New Run
	if not adopt() then
		return
	end
	task.wait(2)
	log("saves1|first run ended at the main menu=" .. tostring(toMainFromDeath()) .. "|runs=" .. attribute("Runs"))

	Menus.choose(2)
	if not adopt() then
		return
	end
	server("God", true)
	server("GiveXP", 300)
	server("Gold", 1500)
	for _, id in { "FireCharm", "TumblersBoots", "LarkFeather", "KiteCloak" } do
		server("GiveGear", id)
	end
	task.wait(0.5)
	server("SkipTo", 5)
	waitFor(function()
		return number("Round") == 5 and #townEnemies(400) > 0
	end, 15)
	task.wait(2)
	server("SetRounds", 4)
	local before = number("RoundsCleared")
	fightUntil(function()
		return number("RoundsCleared") > before
	end, 200)
	local inShop = waitFor(function()
		return player:GetAttribute("InShop") == true
	end, 14)
	task.wait(1)
	log(string.format("saves1|reached the shop=%s|%s", tostring(inShop), tostring(server("Town"))))

	-- Buy one of this visit's items and an ether, so the save has more to remember.
	Menus.showShop()
	task.wait(0.5)
	Menus.choose(Menus.shopRow(Gear.onSale(player)[1]) or 1)
	task.wait(0.6)
	Menus.choose(Menus.shopRow("Ether") or 1)
	task.wait(0.6)
	Menus.choose(1)
	task.wait(0.4)

	local expected = snapshot()
	log("saves1|the run before saving|" .. expected)
	server("Remember", "expected", expected)

	character:PivotTo(CFrame.lookAt(SHOP + Vector3.new(-26, 4, 0), SHOP + Vector3.new(-48, 4, 0)))
	task.wait(0.8)
	shot("save02_save_door")
	humanoid:MoveTo(SHOP + Vector3.new(-47.5, root.Position.Y - SHOP.Y, 0))
	local atMenu, took = waitFor(function()
		return Menus.current() == "main" and player:GetAttribute("Mode") == "Menu"
	end, 12)
	task.wait(1.2)
	log(string.format(
		"saves1|walked into the save door|at the main menu=%s after %.1fs|SavedRun=[%s]|runs=%s",
		tostring(atMenu), took, attribute("SavedRun"), attribute("Runs")
	))
	shot("save03_menu_with_saved_run")
end

-- The second session, in a new Studio: is everything still there, and does it work?
local function savesSecond()
	local SHOP = ORIGIN + Config.Town.ShopOffset
	local found = waitFor(function()
		local text = player:GetAttribute("SavedRun")
		return typeof(text) == "string" and text ~= ""
	end, 12)
	task.wait(1)
	log(string.format(
		"saves2|new Studio session|saved run found=%s|kept in %s|SavedRun=[%s]|runs=%s",
		tostring(found), attribute("SaveKind"), attribute("SavedRun"), attribute("Runs")
	))
	shot("save04_menu_in_a_new_session")

	-- Continue Run.
	Menus.choose(1)
	if not adopt() then
		return
	end
	task.wait(1)
	local expected = tostring(server("Recall", "expected"))
	local now = snapshot()
	log(string.format(
		"saves2|continued|in the shop=%s|x=%.0f z=%.0f from the yard's middle|matches what was saved=%s",
		attribute("InShop"), (root.Position - SHOP).X, (root.Position - SHOP).Z, tostring(now == expected)
	))
	if now ~= expected then
		log("saves2|saved   |" .. expected)
		log("saves2|restored|" .. now)
	end
	log("saves2|rounds|" .. tostring(server("Town")))
	log("saves2|skills|" .. skills())
	shot("save05_continued_in_the_shop")

	Menus.askToLeave()
	task.wait(0.6)
	shot("save06_leave_prompt_in_the_shop")
	Menus.choose(1) -- Keep Playing
	task.wait(0.4)

	-- Back into town: the next round is the one after the saved one.
	server("God", true)
	local savedRound = number("Round")
	local out = walkTo(SHOP + Vector3.new(0, root.Position.Y - SHOP.Y, 41.5), 14)
	local nextRound = waitFor(function()
		return number("Round") == savedRound + 1 and #townEnemies(400) > 0
	end, 15)
	log(string.format("saves2|through the town door=%s|round %d began=%s|%s", tostring(out), savedRound + 1, tostring(nextRound), progress()))

	-- Leaving mid-round goes back to the save.
	Menus.askToLeave()
	task.wait(0.6)
	shot("save07_leave_prompt_mid_round")
	Menus.choose(2)
	waitFor(function()
		return Menus.current() == "main"
	end, 8)
	task.wait(1)
	log("saves2|left mid-round|SavedRun=[" .. attribute("SavedRun") .. "]")

	-- New Run asks first, because the saved run would be lost.
	Menus.choose(2)
	task.wait(0.6)
	log("saves2|New Run asked first|screen=" .. tostring(Menus.current()))
	shot("save08_new_run_asks_first")
	Menus.choose(2) -- Keep My Saved Run
	task.wait(0.6)
	log("saves2|kept the saved run|screen=" .. tostring(Menus.current()) .. "|SavedRun=[" .. attribute("SavedRun") .. "]")
	Menus.choose(2)
	task.wait(0.6)
	Menus.choose(1) -- Start a New Run
	if not adopt() then
		return
	end
	log("saves2|new run|SavedRun=[" .. attribute("SavedRun") .. "]|" .. progress())

	-- A defeat in the new run joins the one from the first session.
	log("saves2|second defeat, at the main menu=" .. tostring(toMainFromDeath()) .. "|runs=" .. attribute("Runs"))
	shot("save09_menu_two_runs_kept")
	log("saves2|cleared up=" .. tostring(server("ClearSaves")))
end

-- Run ---------------------------------------------------------------------------------

local ready = waitFor(function()
	return player:FindFirstChild("PlayerGui") ~= nil
		and player.PlayerGui:FindFirstChild("EmberfallScreens") ~= nil
		and Menus.current() == "main"
end, 20)
log(string.format(
	"menu|main menu showing=%s|mode=%s|character=%s|%s",
	tostring(ready), attribute("Mode"), tostring(player.Character), describeGuis()
))
-- Every suite but the second saving session starts with nothing saved.
if suite ~= "saves2" then
	log("saves|kept in " .. tostring(server("ClearSaves")))
end
task.wait(2.5)
shot("menu01_main_menu")

controls:Disable()

if suite == "saves1" then
	savesFirst()
elseif suite == "saves2" then
	savesSecond()
end

if suite == "arts" then
	Menus.choose(3) -- Training Arena
	if adopt() then
		task.wait(2)
		artsTraining()
		Menus.askToLeave()
		task.wait(0.6)
		Menus.choose(2)
		waitFor(function()
			return Menus.current() == "main" and player.Character == nil
		end, 8)
		task.wait(1)
	end
	Menus.choose(2) -- New Run in Kindlewick Town
	if adopt() then
		artsTown()
	end
end

if suite == "all" or suite == "animations" then
	Menus.choose(3) -- Training Arena
	if adopt() then
		log(string.format("menu|chose training|screen=%s|%s|%s", tostring(Menus.current()), describeGuis(), progress()))
		task.wait(2)
		animationSuite()

		-- The leave prompt, then back to the main menu.
		Menus.askToLeave()
		task.wait(0.6)
		log("menu|leave prompt|screen=" .. tostring(Menus.current()))
		shot("menu02_leave_prompt")
		Menus.choose(2)
		local back = waitFor(function()
			return Menus.current() == "main" and player.Character == nil
		end, 8)
		log(string.format("menu|back at main menu=%s|mode=%s|character=%s", tostring(back), attribute("Mode"), tostring(player.Character)))
		task.wait(1)
	end
end

if suite == "all" or suite == "town" then
	Menus.choose(2) -- New Run in Kindlewick Town
	if adopt() then
		townSuite()
	end
end

if suite == "boss" then
	Menus.choose(2) -- New Run in Kindlewick Town
	if adopt() then
		bossSuite()
	end
end

controls:Enable()
ReplicatedStorage:WaitForChild("SelfTestDone"):FireServer("game test complete")
