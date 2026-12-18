-- The character controller: input, the action state machine, movement and combos.
--
-- Only one "action" runs at a time (attack, dodge, guard, cast, item, stun, glide). While
-- one runs, a LinearVelocity on the root part owns the character's motion, which is what
-- lets attacks snap toward enemies and hang in the air regardless of what Roblox's
-- walking controller wants to do.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Config = require(Shared:WaitForChild("Config"))
local Gear = require(Shared:WaitForChild("Gear"))
local Moves = require(Shared:WaitForChild("Moves"))
local PoseAnimator = require(script.Parent.PoseAnimator)
local Locomotion = require(script.Parent.Locomotion)
local Targeting = require(script.Parent.Targeting)
local LockOn = require(script.Parent.LockOn)
local Effects = require(script.Parent.Effects)
local HUD = require(script.Parent.HUD)
local CommandMenu = require(script.Parent.CommandMenu)

local ActionRemote = Remotes:WaitForChild("Action")

local Controller = {}

local FORCE = 1e7

local BINDINGS = {
	[Enum.UserInputType.MouseButton1] = "Confirm",
	[Enum.KeyCode.Return] = "Confirm",
	[Enum.KeyCode.ButtonX] = "Confirm",
	[Enum.KeyCode.Backspace] = "Back",
	[Enum.KeyCode.Q] = "Dodge",
	[Enum.KeyCode.ButtonB] = "Dodge",
	[Enum.KeyCode.F] = "Guard",
	[Enum.KeyCode.ButtonL1] = "Guard",
	[Enum.KeyCode.R] = "Lock",
	[Enum.KeyCode.ButtonR3] = "Lock",
	[Enum.KeyCode.Z] = "Lance",
	[Enum.KeyCode.ButtonR1] = "Lance", -- Y is taken: it opens chests and talks in the shop
	[Enum.KeyCode.X] = "Scythe",
	[Enum.KeyCode.ButtonR2] = "Scythe",
	[Enum.KeyCode.One] = "Shortcut1",
	[Enum.KeyCode.Two] = "Shortcut2",
	[Enum.KeyCode.Three] = "Shortcut3",
	[Enum.KeyCode.Four] = "Shortcut4",
	[Enum.KeyCode.Space] = "Jump",
	[Enum.KeyCode.ButtonA] = "Jump",
}

-- While the left trigger is held, these buttons cast the four shortcut spells.
local GAMEPAD_SHORTCUTS = {
	[Enum.KeyCode.ButtonX] = 1,
	[Enum.KeyCode.ButtonY] = 2,
	[Enum.KeyCode.ButtonB] = 3,
	[Enum.KeyCode.ButtonR1] = 4,
}

local player = Players.LocalPlayer
local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule")):GetControls()

local ctx = nil -- character, humanoid, root, driver, animator and locomotion for the current life
local blocked = false -- true while a full-screen menu is up, so keys meant for it do nothing here
local action = nil
local hitStop = 0
local jumpHeld = false
local shortcutHeld = false
local bufferUntil = 0
local queued = nil -- a spell or item waiting for the current action to become interruptible
local air = { double = true, dash = true, comboSpent = false, pressed = false }
local combo = { set = nil, index = 0, expires = 0, lockout = 0 }
local cooldowns = { dodge = 0, guard = 0 }

-- Helpers ----------------------------------------------------------------------------

local function flat(vector)
	return Vector3.new(vector.X, 0, vector.Z)
end

local function flatLook()
	return flat(ctx.root.CFrame.LookVector).Unit
end

-- World-space direction the player is pushing, or nil when idle.
local function moveIntent()
	local stick = controls:GetMoveVector()
	if stick.Magnitude < 0.1 then
		return nil
	end
	local world = flat(Workspace.CurrentCamera.CFrame:VectorToWorldSpace(stick))
	if world.Magnitude < 0.01 then
		return nil
	end
	return world.Unit
end

local function isGrounded()
	return ctx.humanoid.FloorMaterial ~= Enum.Material.Air
end

local function isAlive()
	return ctx ~= nil and ctx.humanoid.Health > 0
end

local function healthIsFull()
	return ctx.humanoid.Health >= ctx.humanoid.MaxHealth
end

local function currentMagic()
	return player:GetAttribute("MP") or 0
end

local function face(direction)
	local horizontal = flat(direction)
	if horizontal.Magnitude > 0.05 then
		local position = ctx.root.Position
		ctx.root.CFrame = CFrame.lookAt(position, position + horizontal.Unit)
	end
end

local function drive(velocity, useY)
	local driver = ctx.driver
	driver.MaxAxesForce = useY and Vector3.new(FORCE, FORCE, FORCE) or Vector3.new(FORCE, 0, FORCE)
	driver.VectorVelocity = velocity
	driver.Enabled = true
end

local function setTrail(enabled)
	local weapon = ctx.character:FindFirstChild("Emberbrand")
	local trail = weapon and weapon:FindFirstChild("SwingTrail", true)
	if trail then
		trail.Enabled = enabled
	end
end

-- Skills ------------------------------------------------------------------------------

-- Dodging, guarding, the second jump, gliding, the combo finishers, the Lance and Scythe
-- arts, and an attack's dash to a far enemy each need their item equipped. The Training
-- Arena starts with them all on.
local function can(ability)
	return Gear.can(player, ability)
end

-- How many moves of a combo the player can use: it ends before the first one they lack.
local function chainLength(setName)
	local length = 0
	for _, move in Moves[setName] do
		if move.needs and not can(move.needs) then
			break
		end
		length += 1
	end
	return length
end

local lastLockedNotice = 0

-- Says which item a key needs, without repeating itself every press.
local function needsItem(skill)
	local now = os.clock()
	local item = Gear.itemFor(skill)
	if item and now - lastLockedNotice > 2 then
		lastLockedNotice = now
		HUD.notice("Needs the " .. item.Name, 1.4)
	end
end

-- Action lifecycle --------------------------------------------------------------------

local function endAction()
	if not action then
		return
	end
	action = nil
	ctx.driver.Enabled = false
	ctx.humanoid.AutoRotate = true
	ctx.humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
	setTrail(false)
end

local function beginAction(data)
	endAction()
	data.t = 0
	action = data
	ctx.humanoid.AutoRotate = data.kind == "glide"
	ctx.humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
end

local function canInterrupt()
	if not action then
		return true
	end
	if action.kind == "glide" then
		return true
	end
	return action.kind == "attack" and action.zip <= 0 and action.t >= action.move.hitTime
end

local function runOrQueue(perform)
	if canInterrupt() then
		perform()
	else
		queued = { run = perform, expires = os.clock() + Config.Combo.InputBuffer }
	end
end

-- Attacks -----------------------------------------------------------------------------

-- Where an attack is aimed: the enemy, and whether it is far enough above to go up to.
-- With the Lance Art, an attack dashes to an enemy up to SoftRange away and leaps up to one
-- overhead. Without it, an attack only turns toward an enemy within NearRange and steps
-- in. reach: how far to look instead (the Lance strike's own reach).
local function aim(reach)
	local root = ctx.root
	local dashes = can("Lance")
	local range = reach or (dashes and Config.Targeting.SoftRange or Config.Targeting.NearRange)
	local target = Targeting.forAttack(root, moveIntent() or flatLook(), LockOn.get(), range)
	local targetRoot = Targeting.rootOf(target)
	local above = dashes and targetRoot ~= nil and targetRoot.Position.Y - root.Position.Y > Config.Targeting.AirLiftHeight
	return target, above
end

-- Starts one move of a set: turns to the target and closes the gap (a zip when it is far,
-- a short lunge when it is near), then stepAttack plays the swing. ender: nothing chains
-- on from this move. Returns the action, so the caller can read how long the zip will be.
local function beginMove(setName, step, target, useAir, ender)
	local root = ctx.root
	local move = Moves[setName][step]
	-- The Dagger and Greatsword combo arts play the basic combos faster or slower.
	local _, pace = Gear.strike(player, move)
	-- The Lance Art has a dash of its own: faster, and from much farther away.
	local art = move.art and Config.Arts[setName] or nil

	local data = {
		kind = "attack",
		air = useAir,
		set = setName,
		step = step,
		move = move,
		pace = pace,
		ender = ender,
		target = target,
		zip = 0,
		zipSpeed = art and art.DashSpeed or Config.Targeting.ZipSpeed,
		lunge = Vector3.zero,
		hitDone = false,
	}

	local targetRoot = Targeting.rootOf(target)
	if targetRoot then
		local to = targetRoot.Position - root.Position
		if not useAir then
			to = flat(to)
		end
		face(to)

		-- A long gap is crossed in a dash, with the Lance Art; otherwise only a step is taken.
		local gap = to.Magnitude - Config.Targeting.StopDistance
		local dashes = art ~= nil or can("Lance")
		if gap > Config.Targeting.ZipThreshold and dashes then
			data.zip = math.min(gap / data.zipSpeed, art and art.MaxDashTime or Config.Targeting.MaxZipTime)
		elseif gap > 0 then
			local step = math.min(gap, Config.Targeting.ZipThreshold)
			data.lunge = to.Unit * (step / move.lungeTime) * pace
		end
	else
		local intent = moveIntent()
		if intent then
			face(intent)
		end
		data.lunge = flatLook() * move.idleLunge * pace
	end

	beginAction(data)
	setTrail(true)
	ctx.animator:play(move.clip)
	return data
end

local function startAttack()
	local now = os.clock()
	if now < combo.lockout then
		return
	end

	-- Attacking an enemy well above you leaps up to it and uses the air combo.
	local target, above = aim()
	local useAir = above or not isGrounded()
	if useAir and air.comboSpent then
		return
	end

	local setName = useAir and "Air" or "Ground"
	local length = chainLength(setName)
	if combo.set ~= setName or now > combo.expires then
		combo.index = 0
	end
	combo.set = setName
	combo.index += 1
	if combo.index > length then
		combo.index = 1 -- a dodge can cancel a finisher before it resets the chain
	end

	local ender = combo.index == length -- the last move this player can chain to
	local data = beginMove(setName, combo.index, target, useAir, ender)
	combo.expires = now + data.zip + data.move.duration / data.pace + Config.Combo.ResetWindow
	if ender and useAir then
		air.comboSpent = true
	end
end

local function landHit(a)
	local move = a.move
	local big = move.finisher == true
	local root = ctx.root

	if move.effect == "thrust" then
		Effects.thrust(root.Position, flatLook(), move.range)
	elseif move.effect == "sweep" then
		Effects.sweep(root.Position, move.range)
	elseif big and not a.air then
		Effects.shockwave(root.Position)
	end

	-- Boxes of gold break at any blow. They are reported with the enemies; the server
	-- tells them apart.
	local hits = Targeting.collectHits(root, move)
	local boxes = Targeting.collectBoxes(root, move)
	if #hits == 0 and #boxes == 0 then
		return
	end

	local struck = table.clone(hits)
	table.move(boxes, 1, #boxes, #struck + 1, struck)
	ActionRemote:FireServer("Hit", a.set, a.step, struck)
	hitStop = big and Config.Combo.FinisherHitStop or Config.Combo.HitStop
	if #hits == 0 then
		LockOn.shake(0.5)
		return
	end

	-- The server works out the real damage; this mirrors it so the number appears at once.
	local damage = math.round(Gear.strike(player, move).damage * (player:GetAttribute("Attack") or 1))
	for _, model in hits do
		local position = Targeting.rootOf(model).Position
		Effects.hit(position, big)
		Effects.number(position, damage, big)
		Effects.flash(model)
	end

	HUD.addCombo(#hits)
	HUD.setTarget(hits[1])
	LockOn.shake(big and 1.6 or 0.5)
end

local function stepZip(a, realDt)
	a.zip -= realDt

	local targetRoot = Targeting.isAlive(a.target) and Targeting.rootOf(a.target) or nil
	if not targetRoot then
		a.zip = 0
		return
	end

	local to = targetRoot.Position - ctx.root.Position
	if not a.air then
		to = flat(to)
	end

	if to.Magnitude <= Config.Targeting.StopDistance then
		a.zip = 0
		drive(Vector3.zero, a.air)
		return
	end

	face(to)
	drive(to.Unit * a.zipSpeed, a.air)
end

local function stepAttack(a, simDt, realDt)
	if a.zip > 0 then
		stepZip(a, realDt)
		return
	end

	local move = a.move
	if simDt == 0 then
		drive(Vector3.zero, a.air) -- hit-stop holds the character in place
		return
	end

	-- The move's own clock: a combo art makes it run fast or slow, and every time in the
	-- move (when it lands, when it can chain, when it ends) follows.
	a.t += simDt * a.pace
	if a.t < move.lungeTime then
		drive(a.lunge, a.air)
	elseif a.air then
		drive(Vector3.new(0, -move.hangFall, 0), true)
	else
		drive(Vector3.zero, false)
	end

	if not a.hitDone and a.t >= move.hitTime then
		a.hitDone = true
		landHit(a)
	end

	if a.t >= move.hitTime + 0.1 then
		setTrail(false)
	end

	if not a.ender and a.t >= move.cancelTime and os.clock() <= bufferUntil then
		bufferUntil = 0
		startAttack()
		return
	end

	if a.t >= move.duration then
		if a.ender then
			combo.index = 0
			combo.lockout = os.clock() + Config.Combo.FinisherLockout
		end
		endAction()
	end
end

-- Other actions -----------------------------------------------------------------------

local function requestAttack()
	if not isAlive() then
		return
	end
	if action and not canInterrupt() or (action and action.kind == "attack") then
		bufferUntil = os.clock() + Config.Combo.InputBuffer
		return
	end
	startAttack()
end

-- The Lance and Scythe arts: one move each, on a key of its own, with a cooldown.
local function performArt(name)
	cooldowns[name] = os.clock() + Config.Arts[name].Cooldown

	local target, above = aim(Config.Arts[name].Reach)
	beginMove(name, 1, target, above or not isGrounded(), true)
	combo.index = 0 -- an art ends whatever combo was running
end

-- Returns true when the art was used or queued.
local function requestArt(name)
	if not isAlive() then
		return false
	end
	if not can(name) then
		needsItem(name)
		return false
	end
	if os.clock() < (cooldowns[name] or 0) then
		return false
	end

	runOrQueue(function()
		performArt(name)
	end)
	return true
end

-- Seconds until an art can be used again (0 when it is ready), for the interface.
local function artWait(name)
	return math.max(0, (cooldowns[name] or 0) - os.clock())
end

local function requestDodge()
	if not can("Dodge") then
		needsItem("Dodge")
		return
	end

	local now = os.clock()
	if now < cooldowns.dodge or not canInterrupt() then
		return
	end

	local grounded = isGrounded()
	if not grounded and not air.dash then
		return
	end

	local direction = moveIntent() or flatLook()
	face(direction)
	cooldowns.dodge = now + Config.Dodge.Cooldown
	ActionRemote:FireServer("Dodge")

	if grounded then
		beginAction({
			kind = "dodge",
			duration = Config.Dodge.RollTime,
			velocity = direction * Config.Dodge.RollSpeed,
		})
		ctx.animator:play("Roll")
	else
		air.dash = false
		beginAction({
			kind = "dodge",
			duration = Config.Dodge.AirDashTime,
			velocity = direction * Config.Dodge.AirDashSpeed,
		})
		ctx.animator:play("AirDash")
	end
end

local function requestGuard()
	if not can("Guard") then
		needsItem("Guard")
		return
	end

	local now = os.clock()
	if now < cooldowns.guard or not canInterrupt() then
		return
	end

	cooldowns.guard = now + Config.Guard.Cooldown
	ActionRemote:FireServer("Guard")
	beginAction({
		kind = "guard",
		duration = Config.Guard.Window + 0.1,
		air = not isGrounded(),
	})
	ctx.animator:play("Guard")
	Effects.guard(ctx.root.Position)
end

local function performCast(spell)
	cooldowns[spell] = os.clock() + Config.Spells[spell].Cooldown

	local target = nil
	if not Config.Spells[spell].Self then
		local root = ctx.root
		target = Targeting.forAttack(root, moveIntent() or flatLook(), LockOn.get())
		local targetRoot = Targeting.rootOf(target)
		if targetRoot then
			face(targetRoot.Position - root.Position)
		end
	end

	beginAction({
		kind = "cast",
		duration = 0.42,
		release = 0.16,
		released = false,
		remote = "Cast",
		payload = spell,
		target = target,
		air = not isGrounded(),
	})
	ctx.animator:play(Config.Spells[spell].Clip)
end

-- Returns true when the spell was cast or queued, so the menu knows to close.
local function requestCast(spell)
	if not isAlive() or not Gear.knows(player, spell) then
		return false
	end

	if currentMagic() < Gear.spellCost(player, spell) then
		HUD.notice("Not enough magic")
		return false
	end
	if spell == "Cure" and healthIsFull() then
		HUD.notice("HP is full")
		return false
	end
	if os.clock() < (cooldowns[spell] or 0) then
		return false
	end

	runOrQueue(function()
		performCast(spell)
	end)
	return true
end

local function performItem(item)
	cooldowns[item] = os.clock() + Config.Items[item].Cooldown
	beginAction({
		kind = "item",
		duration = 0.5,
		release = 0.22,
		released = false,
		remote = "UseItem",
		payload = item,
		air = not isGrounded(),
	})
	ctx.animator:play(Config.Items[item].Clip)
end

-- Returns true when the item was used or queued, so the menu knows to close.
local function requestItem(item)
	if not isAlive() then
		return false
	end

	local def = Config.Items[item]
	if (player:GetAttribute("Item_" .. item) or 0) <= 0 then
		HUD.notice("None left")
		return false
	end
	-- A drink is only used if it would restore something. The Elixir restores both.
	local wantsHealth = def.Heals ~= nil and not healthIsFull()
	local wantsMagic = def.Magic ~= nil and currentMagic() < (player:GetAttribute("MaxMP") or Config.Player.MaxMagic)
	if not wantsHealth and not wantsMagic then
		HUD.notice(def.Heals and def.Magic and "HP and MP are full" or def.Heals and "HP is full" or "MP is full")
		return false
	end
	if os.clock() < (cooldowns[item] or 0) then
		return false
	end

	runOrQueue(function()
		performItem(item)
	end)
	return true
end

local function startGlide()
	beginAction({ kind = "glide" })
	ctx.animator:play("Glide", true)
end

local function doubleJump()
	air.double = false
	endAction()

	local velocity = ctx.root.AssemblyLinearVelocity
	ctx.root.AssemblyLinearVelocity = Vector3.new(velocity.X, Config.Air.DoubleJumpVelocity, velocity.Z)
	ctx.animator:play("Flip")
	Effects.doubleJump(ctx.root.Position)
end

local function onJumpPressed()
	jumpHeld = true
	if not canInterrupt() then
		return
	end

	if isGrounded() then
		-- With no action running, Roblox's default controls perform the jump.
		if action then
			endAction()
			ctx.humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	else
		air.pressed = true -- gliding needs a press made in the air, held
		if air.double and can("DoubleJump") then
			doubleJump()
		end
	end
end

local function toggleLock()
	local target = LockOn.toggle()
	if target then
		HUD.setTarget(target)
	end
end

local INPUT_HANDLERS = {
	Confirm = CommandMenu.confirm,
	Back = CommandMenu.back,
	Dodge = requestDodge,
	Guard = requestGuard,
	Lock = toggleLock,
	Lance = function()
		requestArt("Lance")
	end,
	Scythe = function()
		requestArt("Scythe")
	end,
	Shortcut1 = function()
		CommandMenu.castShortcut(1)
	end,
	Shortcut2 = function()
		CommandMenu.castShortcut(2)
	end,
	Shortcut3 = function()
		CommandMenu.castShortcut(3)
	end,
	Shortcut4 = function()
		CommandMenu.castShortcut(4)
	end,
}

local PERFORM = {
	Attack = requestAttack,
	Dodge = requestDodge,
	Guard = requestGuard,
	Lock = toggleLock,
	Jump = onJumpPressed,
	JumpRelease = function()
		jumpHeld = false
	end,
	Cast = requestCast,
	Item = requestItem,
	Art = requestArt,
}

-- Runs an action by name, exactly as its key would: Controller.perform("Cast", "Fire"),
-- Controller.perform("Art", "Lance").
-- This is the hook for touch buttons, and what the automated play test drives.
function Controller.perform(name, argument)
	local handler = PERFORM[name]
	if handler and isAlive() then
		return handler(argument)
	end
	return nil
end

-- Set by the client entry point: called once each time the character dies.
Controller.onDeath = nil

-- While blocked, key presses are left to whatever menu is on screen.
function Controller.setBlocked(value)
	blocked = value
end

function Controller.alive()
	return isAlive()
end

-- Where the character is standing, or nil when there is none.
function Controller.position()
	return ctx and ctx.root.Position or nil
end

-- Holds one frozen moment of a clip (or releases it when clipName is nil), for the test gallery.
function Controller.preview(clipName, time)
	if not ctx then
		return
	end
	if clipName then
		ctx.animator:freeze(clipName, time)
	else
		ctx.animator:stop()
	end
end

-- Per-frame update --------------------------------------------------------------------

local function stepAction(simDt, realDt, grounded)
	local a = action

	if a.kind == "attack" then
		if a.air and grounded and a.zip <= 0 and a.t >= a.move.hitTime then
			endAction()
		else
			stepAttack(a, simDt, realDt)
		end
	elseif a.kind == "glide" then
		if grounded or not jumpHeld then
			endAction()
			ctx.animator:stop()
			return
		end
		local direction = moveIntent() or flatLook()
		drive(direction * Config.Air.GlideSpeed + Vector3.new(0, -Config.Air.GlideFallSpeed, 0), true)
	else
		a.t += realDt
		if a.kind == "dodge" then
			drive(a.velocity, true) -- the Y lock stops the tumbling body bumping the floor
		elseif a.kind == "stun" then
			drive(a.velocity * (1 - a.t / a.duration), false)
		else
			drive(Vector3.zero, a.air)
		end

		if a.release and not a.released and a.t >= a.release then
			a.released = true
			ActionRemote:FireServer(a.remote, a.payload, a.target)
		end

		if a.t >= a.duration then
			endAction()
		end
	end
end

-- Roblox's own animations stay in charge for states this game doesn't animate.
local function usesLocomotion(state)
	return state ~= Enum.HumanoidStateType.Climbing
		and state ~= Enum.HumanoidStateType.Seated
		and state ~= Enum.HumanoidStateType.Swimming
end

local function update(dt)
	if not ctx then
		return
	end

	HUD.update(dt, ctx.humanoid, LockOn.get())
	CommandMenu.update()

	if ctx.humanoid.Health <= 0 then
		endAction()
		return
	end

	local grounded = isGrounded()
	if grounded then
		air.double = true
		air.dash = true
		air.comboSpent = false
		air.pressed = false
	end

	local simDt = dt
	if hitStop > 0 then
		hitStop -= dt
		simDt = 0
	end

	if action then
		stepAction(simDt, dt, grounded)
	end

	if queued then
		if os.clock() > queued.expires then
			queued = nil
		elseif canInterrupt() then
			local run = queued.run
			queued = nil
			run()
		end
	end

	if not action then
		if os.clock() <= bufferUntil then
			bufferUntil = 0
			startAttack()
		elseif not grounded and jumpHeld and air.pressed and can("Glide") then
			-- With a second jump still in hand, Space is that jump rather than a glide.
			local jumpLeft = air.double and can("DoubleJump")
			if not jumpLeft and ctx.root.AssemblyLinearVelocity.Y < 0 then
				startGlide()
			end
		end
	end

	local velocity = ctx.root.AssemblyLinearVelocity
	local runSpeed = action and 0 or flat(velocity).Magnitude
	local pose = ctx.locomotion:step(dt, runSpeed, grounded, velocity.Y)

	-- The pose holds still during a zip, and keeps time with the move when a combo art
	-- makes it run fast or slow.
	local attacking = action and action.kind == "attack"
	local poseDt = simDt * (attacking and action.pace or 1)
	if attacking and action.zip > 0 then
		poseDt = 0
	end
	ctx.animator:step(poseDt, dt, usesLocomotion(ctx.humanoid:GetState()) and pose or nil)
end

-- Server feedback ---------------------------------------------------------------------

function Controller.onHurt(amount, direction)
	if not ctx then
		return
	end

	queued = nil
	beginAction({
		kind = "stun",
		duration = Config.Player.HurtStun,
		velocity = direction * Config.Player.HurtKnockback,
	})
	ctx.animator:play("Flinch")
	Effects.number(ctx.root.Position, amount, false, Effects.DAMAGE_TAKEN_COLOR)
	Effects.hurt()
	HUD.damageFlash()
	LockOn.shake(1.2)
end

function Controller.onParry()
	if not ctx then
		return
	end

	if action and action.kind == "guard" then
		endAction()
	end
	cooldowns.guard = 0
	hitStop = 0.12
	ctx.animator:play("Parry")
	Effects.parry(ctx.root.Position + flatLook() * 3)
	HUD.notice("PARRY!")
	LockOn.shake(1)
end

function Controller.onHealed(amount)
	if ctx then
		Effects.heal(ctx.root.Position)
		Effects.number(ctx.root.Position, amount, true, Effects.HEAL_COLOR)
	end
end

function Controller.onMagicRestored(amount)
	if ctx then
		Effects.magicRestore(ctx.root.Position)
		Effects.number(ctx.root.Position, amount, true, Effects.MAGIC_COLOR)
	end
end

-- Character binding -------------------------------------------------------------------

local function unbind()
	if ctx then
		ctx.animator:destroy()
	end
	ctx = nil
	action = nil
	queued = nil
	hitStop = 0
	bufferUntil = 0
	LockOn.setRoot(nil)
end

local function bind(character)
	unbind()

	local humanoid = character:WaitForChild("Humanoid")
	local root = character:WaitForChild("HumanoidRootPart")

	local attachment = Instance.new("Attachment")
	attachment.Name = "MoveAttachment"
	attachment.Parent = root

	local driver = Instance.new("LinearVelocity")
	driver.Name = "MoveDriver"
	driver.Attachment0 = attachment
	driver.RelativeTo = Enum.ActuatorRelativeTo.World
	driver.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	driver.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	driver.MaxAxesForce = Vector3.zero
	driver.VectorVelocity = Vector3.zero
	driver.Enabled = false
	driver.Parent = root

	ctx = {
		character = character,
		humanoid = humanoid,
		root = root,
		driver = driver,
		animator = PoseAnimator.new(character),
		locomotion = Locomotion.new(),
	}
	air.double, air.dash, air.comboSpent, air.pressed = true, true, false, false
	combo.index = 0
	LockOn.setRoot(root)

	-- The main menu borrows the camera, so hand it back to this character.
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	camera.CameraSubject = humanoid

	humanoid.Died:Once(function()
		if ctx and ctx.humanoid == humanoid and Controller.onDeath then
			Controller.onDeath()
		end
	end)

	-- One line in Studio's Output per spawn, so a broken rig is obvious at a glance.
	local animator = ctx.animator
	task.delay(3, function()
		if ctx and ctx.animator == animator then
			print("Emberfall " .. Config.Version .. ": posing " .. animator:describe())
		end
	end)
end

function Controller.start()
	CommandMenu.init({
		attack = requestAttack,
		cast = requestCast,
		useItem = requestItem,
		art = requestArt,
		artWait = artWait,
	})

	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == Enum.KeyCode.ButtonL2 then
			shortcutHeld = true
			return
		end

		local name = BINDINGS[input.KeyCode] or BINDINGS[input.UserInputType]
		if blocked or not isAlive() then
			return
		end

		local shortcut = shortcutHeld and GAMEPAD_SHORTCUTS[input.KeyCode]
		if shortcut then
			CommandMenu.castShortcut(shortcut)
			return
		end

		if not name then
			return
		end

		if name == "Jump" then
			-- Roblox binds jump itself, which marks the input as processed; only skip
			-- it when the player is typing.
			if not UserInputService:GetFocusedTextBox() then
				onJumpPressed()
			end
		elseif not processed then
			if name == "Dodge" and input.KeyCode == Enum.KeyCode.ButtonB and CommandMenu.inSubmenu() then
				name = "Back"
			end
			INPUT_HANDLERS[name]()
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonL2 then
			shortcutHeld = false
		elseif BINDINGS[input.KeyCode] == "Jump" then
			jumpHeld = false
		end
	end)

	player.CharacterAdded:Connect(bind)
	player.CharacterRemoving:Connect(function(character)
		if ctx and ctx.character == character then
			unbind()
		end
	end)
	if player.Character then
		bind(player.Character)
	end

	RunService.PreSimulation:Connect(update)
end

return Controller
