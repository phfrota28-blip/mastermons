-- Area ambience on the client:
--  * Echo Cave (the mountain at the top of Route 4): darker, bluish screen.
--  * Redbrook City (the brick city past the cave): its own sky cycle. Most of the time it is
--    late afternoon; now and then it gets dark, turns into night, dawns, and goes back to afternoon.
--    The cycle runs on server time, so every player sees the same sky.
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

local function inBox(pos: Vector3, min: Vector3, max: Vector3): boolean
	return pos.X >= min.X and pos.X <= max.X and pos.Y >= min.Y and pos.Y <= max.Y and pos.Z >= min.Z and pos.Z <= max.Z
end

-- box around the cave tunnels (floor is at y ~48)
local CAVE_MIN, CAVE_MAX = Vector3.new(358, 38, -1262), Vector3.new(588, 90, -1066)
-- the whole city hill
local CITY_MIN, CITY_MAX = Vector3.new(588, -20, -1310), Vector3.new(906, 260, -1042)

-- Redbrook sky: { seconds into the cycle, clock time }. Clock keeps growing (past 24 = next day).
local CITY_KEYS = {
	{ 0, 17.3 }, -- golden late afternoon
	{ 480, 17.85 }, -- still afternoon (8 minutes)
	{ 570, 18.4 }, -- getting dark
	{ 660, 20.5 }, -- night falls
	{ 780, 28.5 }, -- night (04:30)
	{ 870, 30.5 }, -- dawn (06:30)
	{ 960, 41.3 }, -- morning passes fast, back to 17:18
}
local CYCLE = CITY_KEYS[#CITY_KEYS][1]

local function cityClock(): number
	local t = workspace:GetServerTimeNow() % CYCLE
	for i = 1, #CITY_KEYS - 1 do
		local a, b = CITY_KEYS[i], CITY_KEYS[i + 1]
		if t <= b[1] then
			local k = (t - a[1]) / (b[1] - a[1])
			return (a[2] + (b[2] - a[2]) * k) % 24
		end
	end
	return CITY_KEYS[1][2]
end

-- blend two clock times the short way around midnight
local function clockLerp(from: number, to: number, k: number): number
	local d = (to - from + 12) % 24 - 12
	return (from + d * k) % 24
end

local cc = Instance.new("ColorCorrectionEffect")
cc.Name = "AreaCC"
cc.Enabled = true
cc.Parent = Lighting

local LOOKS = {
	none = { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = Color3.new(1, 1, 1) },
	cave = { Brightness = -0.18, Contrast = 0.12, Saturation = -0.1, TintColor = Color3.fromRGB(190, 190, 230) },
	city = { Brightness = 0.02, Contrast = 0.08, Saturation = 0.15, TintColor = Color3.fromRGB(255, 222, 190) },
}

local dayClock = Lighting.ClockTime
local blend = 0 -- 0 = normal sky, 1 = Redbrook sky
local state = "none"

RunService.RenderStepped:Connect(function(dt)
	local target = state == "city" and 1 or 0
	if blend ~= target then
		blend = math.clamp(blend + (target == 1 and dt or -dt) / 2.5, 0, 1)
	end
	if blend > 0 then
		Lighting.ClockTime = clockLerp(dayClock, cityClock(), blend)
	end
end)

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
		if state == "none" and blend == 0 then
			dayClock = Lighting.ClockTime
		end
		state = now
		TweenService:Create(cc, TweenInfo.new(0.8, Enum.EasingStyle.Sine), LOOKS[now]):Play()
	end
end
