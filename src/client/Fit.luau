-- Keeps the interface the same shape on every screen. Everything is laid out for a
-- 1280 x 720 view and shrunk or grown to fit, so a small window never makes panels overlap.

local Workspace = game:GetService("Workspace")

local Fit = {}

local REFERENCE = Vector2.new(1280, 720)
local SMALLEST, LARGEST = 0.6, 1.15

local canvases = {}

local function apply()
	local camera = Workspace.CurrentCamera
	local view = camera and camera.ViewportSize or REFERENCE
	local factor = math.clamp(math.min(view.X / REFERENCE.X, view.Y / REFERENCE.Y), SMALLEST, LARGEST)
	for _, canvas in canvases do
		canvas.scale.Scale = factor
		-- The frame is made larger by the same amount it is shrunk, so it still covers the screen.
		canvas.frame.Size = UDim2.fromScale(1 / factor, 1 / factor)
	end
end

-- Returns a full-screen frame inside the given ScreenGui. Parent interface pieces to it
-- instead of to the ScreenGui and they scale together.
function Fit.canvas(gui)
	local frame = Instance.new("Frame")
	frame.Name = "Canvas"
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromScale(1, 1)

	local scale = Instance.new("UIScale")
	scale.Parent = frame
	frame.Parent = gui

	table.insert(canvases, { frame = frame, scale = scale })
	apply()
	return frame
end

local function watch(camera)
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(apply)
		apply()
	end
end

watch(Workspace.CurrentCamera)
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	watch(Workspace.CurrentCamera)
end)

return Fit
