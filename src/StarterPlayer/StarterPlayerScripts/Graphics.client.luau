--[[
	GRAPHICS: the game's look, built on the client.
	Inspired by modern anime monster RPGs on Roblox: soft bright sky, warm sun, gentle bloom,
	saturated colors, light haze in the distance and floating ambience (petals, fireflies, embers).

	- Post-processing (Bloom, ColorCorrection, SunRays, DepthOfField) and an Atmosphere are created
	  here, so they don't depend on anything saved in the place.
	- Every area gets its own color grade, blended smoothly as the player walks between areas
	  (areas are the same boxes as the music in Data.Audio).
	- Respects Settings.vfx: 2 = full, 1 = reduced (no DoF / sun rays / ambience), 0 = minimal.
	- During battles the grade gets a little more contrast and the ambience follows the camera.
]]
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = ReplicatedStorage:WaitForChild("Mastermons")
local Audio = require(M.Data.Audio)
local Settings = require(M.Shared.Settings)

local player = Players.LocalPlayer

---------------------------------------------------------------------------
-- Area looks
---------------------------------------------------------------------------
type Look = {
	tint: Color3, sat: number, contrast: number, bright: number,
	haze: number, hazeColor: Color3, density: number,
	bloom: number, ambient: Color3, fx: string?,
}

local DEFAULT: Look = {
	tint = Color3.fromRGB(255, 250, 242), sat = 0.18, contrast = 0.08, bright = 0.02,
	haze = 1.2, hazeColor = Color3.fromRGB(200, 222, 255), density = 0.24,
	bloom = 0.55, ambient = Color3.fromRGB(120, 128, 150), fx = "petals",
}

local LOOKS: { [string]: Look } = {
	village = DEFAULT,
	route1 = { tint = Color3.fromRGB(255, 252, 236), sat = 0.22, contrast = 0.08, bright = 0.03, haze = 1.0, hazeColor = Color3.fromRGB(210, 230, 255), density = 0.22, bloom = 0.55, ambient = Color3.fromRGB(120, 130, 140), fx = "leaves" },
	forest = { tint = Color3.fromRGB(236, 255, 230), sat = 0.2, contrast = 0.12, bright = -0.01, haze = 2.0, hazeColor = Color3.fromRGB(170, 215, 190), density = 0.34, bloom = 0.6, ambient = Color3.fromRGB(100, 130, 110), fx = "fireflies" },
	route2 = { tint = Color3.fromRGB(255, 248, 232), sat = 0.2, contrast = 0.1, bright = 0.02, haze = 1.2, hazeColor = Color3.fromRGB(215, 225, 245), density = 0.24, bloom = 0.55, ambient = Color3.fromRGB(125, 125, 140), fx = "leaves" },
	dojo = { tint = Color3.fromRGB(255, 240, 225), sat = 0.15, contrast = 0.12, bright = 0, haze = 1.2, hazeColor = Color3.fromRGB(235, 215, 200), density = 0.26, bloom = 0.5, ambient = Color3.fromRGB(135, 120, 115), fx = "petals" },
	island = { tint = Color3.fromRGB(240, 252, 255), sat = 0.28, contrast = 0.06, bright = 0.05, haze = 0.8, hazeColor = Color3.fromRGB(180, 230, 255), density = 0.2, bloom = 0.7, ambient = Color3.fromRGB(120, 140, 160), fx = "sparkles" },
	cavern = { tint = Color3.fromRGB(215, 200, 255), sat = 0.1, contrast = 0.18, bright = -0.04, haze = 2.6, hazeColor = Color3.fromRGB(110, 80, 160), density = 0.42, bloom = 0.8, ambient = Color3.fromRGB(110, 90, 140), fx = "spores" },
	ember = { tint = Color3.fromRGB(255, 228, 205), sat = 0.22, contrast = 0.14, bright = 0, haze = 1.8, hazeColor = Color3.fromRGB(255, 180, 140), density = 0.3, bloom = 0.7, ambient = Color3.fromRGB(150, 110, 100), fx = "embers" },
	route3 = { tint = Color3.fromRGB(255, 246, 236), sat = 0.2, contrast = 0.1, bright = 0.02, haze = 1.3, hazeColor = Color3.fromRGB(220, 220, 250), density = 0.25, bloom = 0.55, ambient = Color3.fromRGB(125, 125, 145), fx = "petals" },
	kaze = { tint = Color3.fromRGB(255, 236, 244), sat = 0.24, contrast = 0.08, bright = 0.03, haze = 1.4, hazeColor = Color3.fromRGB(255, 215, 235), density = 0.26, bloom = 0.65, ambient = Color3.fromRGB(140, 120, 140), fx = "petals" },
	-- Amazon Trail: humid green light, mist between the trees, fireflies
	amazon = { tint = Color3.fromRGB(238, 255, 226), sat = 0.24, contrast = 0.14, bright = 0, haze = 2.2, hazeColor = Color3.fromRGB(180, 225, 190), density = 0.33, bloom = 0.6, ambient = Color3.fromRGB(100, 132, 108), fx = "fireflies" },
}

-- used while the starter ceremony plays in its cosmic void (player attribute "CosmicScene")
local COSMIC: Look = {
	tint = Color3.fromRGB(236, 226, 255), sat = 0.32, contrast = 0.16, bright = 0.02,
	haze = 0, hazeColor = Color3.fromRGB(90, 60, 160), density = 0,
	bloom = 0.4, ambient = Color3.fromRGB(120, 100, 170), fx = "sparkles",
}

local function areaAt(pos: Vector3): string
	for _, a in Audio.Areas do
		if pos.X >= a[2].X and pos.X <= a[3].X and pos.Z >= a[2].Y and pos.Z <= a[3].Y then
			return a[1]
		end
	end
	return Audio.DefaultArea
end

---------------------------------------------------------------------------
-- Effects (created once, owned by this script)
---------------------------------------------------------------------------
local function effect(class: string, name: string): any
	local e = Lighting:FindFirstChild(name)
	if not e then
		e = Instance.new(class)
		e.Name = name
		e.Parent = Lighting
	end
	return e
end

-- turn off older copies of the same effects saved in the place, so they don't stack
-- (AreaCC belongs to CaveAmbience: cave / Redbrook tint, keep it)
for _, c in Lighting:GetChildren() do
	if (c:IsA("BloomEffect") or c:IsA("ColorCorrectionEffect") or c:IsA("SunRaysEffect") or c:IsA("DepthOfFieldEffect"))
		and not string.match(c.Name, "^MM_") and c.Name ~= "TimeStopCC" and c.Name ~= "AreaCC" then
		(c :: any).Enabled = false
	end
end

local bloom = effect("BloomEffect", "MM_Bloom")
bloom.Threshold = 0.92
bloom.Size = 28

local grade = effect("ColorCorrectionEffect", "MM_Grade")
local rays = effect("SunRaysEffect", "MM_SunRays")
rays.Intensity = 0.06
rays.Spread = 0.6

local dof = effect("DepthOfFieldEffect", "MM_DoF")
dof.FocusDistance = 60
dof.InFocusRadius = 80
dof.NearIntensity = 0
dof.FarIntensity = 0.12

local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
if not atmo then
	atmo = Instance.new("Atmosphere")
	atmo.Parent = Lighting
end
atmo.Offset = 0.12
atmo.Color = Color3.fromRGB(200, 222, 255)
atmo.Decay = Color3.fromRGB(120, 150, 210)
atmo.Glare = 0.25
atmo.Haze = 1.2
atmo.Density = 0.24

-- base light: bright, warm sun, soft colored shadows
pcall(function()
	Lighting.Brightness = 2.6
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.6
	Lighting.ExposureCompensation = 0.1
	Lighting.ShadowSoftness = 0.25
	Lighting.GeographicLatitude = 35
	if Lighting.ClockTime < 9 or Lighting.ClockTime > 16.5 then
		Lighting.ClockTime = 14.2
	end
	Lighting.ColorShift_Top = Color3.fromRGB(255, 236, 205)
	Lighting.ColorShift_Bottom = Color3.fromRGB(120, 140, 200)
end)

-- soft clouds overhead
pcall(function()
	local terrain = workspace:FindFirstChildOfClass("Terrain")
	if terrain and not terrain:FindFirstChildOfClass("Clouds") then
		local clouds = Instance.new("Clouds")
		clouds.Cover = 0.55
		clouds.Density = 0.45
		clouds.Color = Color3.fromRGB(255, 255, 255)
		clouds.Parent = terrain
	end
end)

---------------------------------------------------------------------------
-- Ambience: particles around the camera, one style per area
---------------------------------------------------------------------------
local ambiencePart = Instance.new("Part")
ambiencePart.Name = "MM_Ambience"
ambiencePart.Anchored = true
ambiencePart.CanCollide = false
ambiencePart.CanQuery = false
ambiencePart.CanTouch = false
ambiencePart.CastShadow = false
ambiencePart.Transparency = 1
ambiencePart.Size = Vector3.new(90, 30, 90)
ambiencePart.Parent = workspace.CurrentCamera

local STYLES: { [string]: { [string]: any } } = {
	petals = { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(255, 190, 215), Color3.fromRGB(255, 235, 245)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.1, 0.35), NumberSequenceKeypoint.new(1, 0.25) }),
		Rate = 18, Lifetime = NumberRange.new(6, 9), Speed = NumberRange.new(2, 4), Acceleration = Vector3.new(1.5, -1.2, 0.6),
		RotSpeed = NumberRange.new(-90, 90), LightEmission = 0.3, Drag = 0.4 },
	leaves = { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(150, 220, 110), Color3.fromRGB(240, 230, 120)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.1, 0.3), NumberSequenceKeypoint.new(1, 0.2) }),
		Rate = 10, Lifetime = NumberRange.new(6, 9), Speed = NumberRange.new(1.5, 3), Acceleration = Vector3.new(1.2, -1, 0.4),
		RotSpeed = NumberRange.new(-120, 120), LightEmission = 0.15, Drag = 0.4 },
	fireflies = { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(220, 255, 140)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.45), NumberSequenceKeypoint.new(1, 0) }),
		Rate = 14, Lifetime = NumberRange.new(4, 7), Speed = NumberRange.new(0.5, 1.5), Acceleration = Vector3.new(0, 0.2, 0),
		RotSpeed = NumberRange.new(0, 0), LightEmission = 1, Drag = 1 },
	sparkles = { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(200, 240, 255)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.3), NumberSequenceKeypoint.new(1, 0) }),
		Rate = 10, Lifetime = NumberRange.new(3, 5), Speed = NumberRange.new(0.3, 1), Acceleration = Vector3.new(0, 0.3, 0),
		RotSpeed = NumberRange.new(0, 0), LightEmission = 1, Drag = 1 },
	spores = { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(190, 140, 255), Color3.fromRGB(120, 230, 255)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.4), NumberSequenceKeypoint.new(1, 0) }),
		Rate = 16, Lifetime = NumberRange.new(5, 8), Speed = NumberRange.new(0.3, 1), Acceleration = Vector3.new(0, 0.35, 0),
		RotSpeed = NumberRange.new(0, 0), LightEmission = 1, Drag = 1 },
	embers = { Texture = "rbxasset://textures/particles/fire_sparks_main.dds", Color = ColorSequence.new(Color3.fromRGB(255, 200, 90), Color3.fromRGB(255, 90, 40)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.3), NumberSequenceKeypoint.new(1, 0) }),
		Rate = 16, Lifetime = NumberRange.new(3, 6), Speed = NumberRange.new(1, 3), Acceleration = Vector3.new(0.5, 1.5, 0),
		RotSpeed = NumberRange.new(-45, 45), LightEmission = 1, Drag = 0.6 },
}

local emitters: { [string]: ParticleEmitter } = {}
for name, props in STYLES do
	local pe = Instance.new("ParticleEmitter")
	pe.Name = name
	pe.EmissionDirection = Enum.NormalId.Top
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Rotation = NumberRange.new(0, 360)
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0.1), NumberSequenceKeypoint.new(0.85, 0.2), NumberSequenceKeypoint.new(1, 1) })
	pe.LockedToPart = false
	for k, v in props do
		(pe :: any)[k] = v
	end
	pe.Enabled = false
	pe.Parent = ambiencePart
	emitters[name] = pe
end

---------------------------------------------------------------------------
-- Blending
---------------------------------------------------------------------------
local cur = table.clone(DEFAULT)
local target: Look = DEFAULT
local currentFx: string? = nil

local function lerpN(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function setAmbience(style: string?)
	if Settings.vfx < 2 then
		style = nil
	end
	if style == currentFx then
		return
	end
	currentFx = style
	for name, pe in emitters do
		pe.Enabled = name == style
	end
end

local function applyQuality()
	local q = Settings.vfx
	bloom.Enabled = q >= 1
	rays.Enabled = q >= 2
	-- depth of field blurred the ground under the high top-down camera: kept off
	dof.Enabled = false
	grade.Enabled = true
	setAmbience(q >= 2 and target.fx or nil)
end
applyQuality()
Settings.Changed:Connect(function(k)
	if k == "vfx" then
		applyQuality()
	end
end)

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	-- keep the ambience box just in front of the camera
	if ambiencePart.Parent ~= cam then
		ambiencePart.Parent = cam
	end
	local look = cam.CFrame.LookVector
	ambiencePart.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(look.X, 0, look.Z) * 30 - Vector3.new(0, 8, 0))

	acc += dt
	if acc > 0.5 then
		acc = 0
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local inBattle = player:GetAttribute("InBattle") == true
		if player:GetAttribute("CosmicScene") then
			target = COSMIC
		elseif root and not inBattle then
			target = LOOKS[areaAt(root.Position)] or DEFAULT
		end
		setAmbience(target.fx)
	end

	local t = 1 - math.exp(-dt * (target == COSMIC and 6 or 1.5))
	local battle = player:GetAttribute("InBattle") == true
	cur.tint = cur.tint:Lerp(target.tint, t)
	cur.sat = lerpN(cur.sat, target.sat + (battle and 0.06 or 0), t)
	cur.contrast = lerpN(cur.contrast, target.contrast + (battle and 0.06 or 0), t)
	cur.bright = lerpN(cur.bright, target.bright, t)
	cur.haze = lerpN(cur.haze, battle and target.haze * 0.4 or target.haze, t)
	cur.hazeColor = cur.hazeColor:Lerp(target.hazeColor, t)
	cur.density = lerpN(cur.density, battle and target.density * 0.6 or target.density, t)
	cur.bloom = lerpN(cur.bloom, target.bloom, t)
	cur.ambient = cur.ambient:Lerp(target.ambient, t)

	grade.TintColor = cur.tint
	grade.Saturation = cur.sat
	grade.Contrast = cur.contrast
	grade.Brightness = cur.bright
	bloom.Intensity = cur.bloom
	atmo.Haze = cur.haze
	atmo.Color = cur.hazeColor
	atmo.Density = cur.density
	Lighting.OutdoorAmbient = cur.ambient
end)
