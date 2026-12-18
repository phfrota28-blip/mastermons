-- Darkens the screen while the player walks inside Echo Cave (the mountain at the top of Route 4).
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

-- box around the cave tunnels (floor is at y ~48)
local CAVES = {
	{ min = Vector3.new(358, 38, -1262), max = Vector3.new(590, 90, -1066) },
}

local cc = Instance.new("ColorCorrectionEffect")
cc.Name = "CaveCC"
cc.Enabled = true
cc.Parent = Lighting

local INSIDE = { Brightness = -0.18, Contrast = 0.12, Saturation = -0.1, TintColor = Color3.fromRGB(190, 190, 230) }
local OUTSIDE = { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = Color3.new(1, 1, 1) }

local function inCave(pos: Vector3): boolean
	for _, c in CAVES do
		if pos.X >= c.min.X and pos.X <= c.max.X and pos.Y >= c.min.Y and pos.Y <= c.max.Y and pos.Z >= c.min.Z and pos.Z <= c.max.Z then
			return true
		end
	end
	return false
end

local state = false
while true do
	task.wait(0.25)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local now = root ~= nil and inCave(root.Position)
	if now ~= state then
		state = now
		TweenService:Create(cc, TweenInfo.new(0.8, Enum.EasingStyle.Sine), now and INSIDE or OUTSIDE):Play()
	end
end
