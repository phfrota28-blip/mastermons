-- Area ambience on the client:
--  * Echo Cave (the mountain at the top of Route 4): darker, bluish screen.
--  * Redbrook City (the brick city past the cave): evening falls so the windows glow.
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

local function inBox(pos: Vector3, min: Vector3, max: Vector3): boolean
	return pos.X >= min.X and pos.X <= max.X and pos.Y >= min.Y and pos.Y <= max.Y and pos.Z >= min.Z and pos.Z <= max.Z
end

-- box around the cave tunnels (floor is at y ~48)
local CAVE_MIN, CAVE_MAX = Vector3.new(358, 38, -1262), Vector3.new(588, 90, -1066)
-- the whole city hill
local CITY_MIN, CITY_MAX = Vector3.new(588, -20, -1310), Vector3.new(906, 260, -1042)

local cc = Instance.new("ColorCorrectionEffect")
cc.Name = "AreaCC"
cc.Enabled = true
cc.Parent = Lighting

local DAY_CLOCK = Lighting.ClockTime
local NIGHT_CLOCK = 19.9

local LOOKS = {
	none = { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = Color3.new(1, 1, 1) },
	cave = { Brightness = -0.18, Contrast = 0.12, Saturation = -0.1, TintColor = Color3.fromRGB(190, 190, 230) },
	city = { Brightness = 0.02, Contrast = 0.08, Saturation = 0.12, TintColor = Color3.fromRGB(255, 236, 220) },
}

local state = "none"
while true do
	task.wait(0.25)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local now = "none"
	if root then
		if inBox(root.Position, CAVE_MIN, CAVE_MAX) then
			now = "cave"
		elseif inBox(root.Position, CITY_MIN, CITY_MAX) then
			now = "city"
		end
	end
	if now ~= state then
		if state == "none" then
			DAY_CLOCK = Lighting.ClockTime
		end
		state = now
		TweenService:Create(cc, TweenInfo.new(0.8, Enum.EasingStyle.Sine), LOOKS[now]):Play()
		TweenService:Create(Lighting, TweenInfo.new(2.5, Enum.EasingStyle.Sine), { ClockTime = now == "city" and NIGHT_CLOCK or DAY_CLOCK }):Play()
	end
end
