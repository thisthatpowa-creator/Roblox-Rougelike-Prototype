-- Server-side truth about each player: magic, cooldowns, invulnerability, guard windows,
-- the Defend bubble, and being saved from defeat.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(script.Parent.Net)

local PlayerState = {}

local SHIELD_COLOR = Color3.fromRGB(120, 200, 255)
local SHIELD_SIZE = 9.5
local SHIELD_GRACE = 0.35 -- after the bubble takes a hit, so one blow never counts twice

local states = {}

local function blank()
	return {
		lastHit = 0,
		invulnerableUntil = 0,
		safe = false, -- true while choosing from an item chest: nothing can hurt the player
		shield = 0, -- hits the Defend bubble can still take
		shieldToken = 0,
		guardUntil = 0,
		dodgeReady = 0,
		guardReady = 0,
		spellReady = {},
		itemReady = {},
		artReady = {}, -- the Lance and Scythe arts
	}
end

-- MaxMP grows with level; Progress sets it.
function PlayerState.maxMagic(player)
	return player:GetAttribute("MaxMP") or Config.Player.MaxMagic
end

function PlayerState.reset(player)
	states[player] = blank()
	player:SetAttribute("MaxMP", PlayerState.maxMagic(player))
	player:SetAttribute("MP", PlayerState.maxMagic(player))
	player:SetAttribute("Shield", 0)
	player:SetAttribute("Choosing", false)
	for item, def in Config.Items do
		player:SetAttribute("Item_" .. item, def.Start)
	end
end

function PlayerState.getItemCount(player, item)
	return player:GetAttribute("Item_" .. item) or 0
end

-- Sets how many of an item (a Potion or an Ether) the player carries.
function PlayerState.setItemCount(player, item, count)
	local def = Config.Items[item]
	if def and typeof(count) == "number" then
		player:SetAttribute("Item_" .. item, math.clamp(math.floor(count), 0, def.Max))
	end
end

function PlayerState.takeItem(player, item)
	player:SetAttribute("Item_" .. item, PlayerState.getItemCount(player, item) - 1)
end

function PlayerState.remove(player)
	states[player] = nil
end

function PlayerState.get(player)
	return states[player]
end

-- Returns the root part and humanoid of a living character, or nil.
function PlayerState.rootOf(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		local root = character:FindFirstChild("HumanoidRootPart")
		if root then
			return root, humanoid
		end
	end
	return nil, nil
end

-- Which map the player is on: "Town", "Training", or "Menu" while choosing.
function PlayerState.modeOf(player)
	return player:GetAttribute("Mode") or "Menu"
end

-- Root parts of living players. Pass a map name to count only players on that map.
function PlayerState.liveRoots(mode)
	local roots = {}
	for _, player in Players:GetPlayers() do
		if not mode or PlayerState.modeOf(player) == mode then
			local root = PlayerState.rootOf(player)
			if root then
				table.insert(roots, root)
			end
		end
	end
	return roots
end

function PlayerState.getMagic(player)
	return player:GetAttribute("MP") or 0
end

function PlayerState.addMagic(player, amount)
	local value = math.clamp(PlayerState.getMagic(player) + amount, 0, PlayerState.maxMagic(player))
	player:SetAttribute("MP", value)
end

function PlayerState.heal(player, amount)
	local _, humanoid = PlayerState.rootOf(player)
	if humanoid then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + amount)
	end
end

local function removeBubble(player)
	local character = player.Character
	local bubble = character and character:FindFirstChild("ShieldBubble")
	if bubble then
		bubble:Destroy()
	end
end

-- Takes the Defend bubble away. why ("broken" or "faded") is passed on to the client.
function PlayerState.dropShield(player, why)
	local state = states[player]
	if state then
		state.shield = 0
	end
	player:SetAttribute("Shield", 0)
	removeBubble(player)
	if why then
		Net.Feedback:FireClient(player, "ShieldDown", why)
	end
end

-- The Defend spell: a bubble around the character that takes the next `hits` blows.
function PlayerState.raiseShield(player, hits, duration)
	local state = states[player]
	local root = PlayerState.rootOf(player)
	if not state or not root then
		return
	end

	state.shield = hits
	state.shieldToken += 1
	local token = state.shieldToken
	player:SetAttribute("Shield", hits)

	removeBubble(player)
	local bubble = Instance.new("Part")
	bubble.Name = "ShieldBubble"
	bubble.Shape = Enum.PartType.Ball
	bubble.Size = Vector3.one * SHIELD_SIZE
	bubble.Material = Enum.Material.ForceField
	bubble.Color = SHIELD_COLOR
	bubble.CanCollide = false
	bubble.CanQuery = false
	bubble.CanTouch = false
	bubble.Massless = true
	bubble.CastShadow = false
	bubble.CFrame = root.CFrame

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = bubble
	weld.Parent = bubble
	bubble.Parent = root.Parent

	task.delay(duration, function()
		if states[player] == state and state.shieldToken == token and state.shield > 0 then
			PlayerState.dropShield(player, "faded")
		end
	end)
end

-- While safe, nothing can hurt the player. grace: seconds of safety left once it ends.
function PlayerState.setSafe(player, safe, grace)
	local state = states[player]
	if state then
		state.safe = safe
		if not safe and grace then
			state.invulnerableUntil = math.max(state.invulnerableUntil, os.clock() + grace)
		end
	end
	player:SetAttribute("Choosing", safe)
end

-- Set by the server entry point: asked when the player is about to be defeated. Returns
-- true if something (the Last Ember) is used up to save them.
PlayerState.onLethal = nil

-- Saves a player who is about to be defeated, if they have the means: they are left with
-- part of their HP and nothing can hurt them for a moment. Returns whether it did.
function PlayerState.rescue(player)
	local state = states[player]
	local _, humanoid = PlayerState.rootOf(player)
	if not state or not humanoid or not PlayerState.onLethal or not PlayerState.onLethal(player) then
		return false
	end

	local rules = Config.Keepsakes.Revive
	humanoid.Health = math.max(humanoid.Health, humanoid.MaxHealth * rules.Health)
	state.invulnerableUntil = math.max(state.invulnerableUntil, os.clock() + rules.Safe)
	return true
end

-- Returns "parry", "dodged", "blocked" (the Defend bubble took it), "revived" (it would
-- have defeated the player, and the Last Ember was used up instead), "hit", or "none".
function PlayerState.damage(player, amount, direction)
	local state = states[player]
	local root, humanoid = PlayerState.rootOf(player)
	if not state or not root then
		return "none"
	end

	local now = os.clock()
	if now < state.guardUntil then
		Net.Feedback:FireClient(player, "Parry")
		return "parry"
	end
	if state.safe or now < state.invulnerableUntil then
		return "dodged"
	end
	if state.shield > 0 then
		state.shield -= 1
		state.invulnerableUntil = now + SHIELD_GRACE
		if state.shield == 0 then
			PlayerState.dropShield(player, "broken")
		else
			player:SetAttribute("Shield", state.shield)
			Net.Feedback:FireClient(player, "ShieldHit", state.shield)
		end
		return "blocked"
	end

	if amount >= humanoid.Health and PlayerState.rescue(player) then
		return "revived"
	end

	state.invulnerableUntil = now + Config.Player.HurtInvulnerable
	humanoid:TakeDamage(amount)
	Net.Feedback:FireClient(player, "Hurt", amount, direction)
	return "hit"
end

return PlayerState
