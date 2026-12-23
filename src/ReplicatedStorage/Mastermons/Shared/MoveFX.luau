--[[
	MoveFX: every attack gets its own body motion and its own element look.
	- Elements (sand, fire, water, lightning, earth, wind, leaves, curse, spirit, ki, ice, petals, stars...)
	  give the particles, materials, projectile bodies and impacts.
	- Motions (jab, rush, tackle, uppercut, spin kick, dive, slam, bite, clones, stand rush, slashes,
	  throws, beams, ground waves...) move the body with procedural poses (Motor6D.Transform) and root motion.
	- MOVES maps each move id to a motion + element; USER overrides by character (Iwagane turns earth into sand).
	Moves not listed here keep the old VFX styles (signature Blender moves, buffs, heals).
]]
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")

local Sound = require(script.Parent.Sound)
local Settings = require(script.Parent.Settings)

local MoveFX = {}
local H: any = nil -- helpers handed over by VFX.init (neon, emitter, anchorAt, impact, flashHit, shake, root, center)

local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local EMBER = "rbxasset://textures/particles/fire_sparks_main.dds"

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local function A(x, y, z)
	return CFrame.Angles(math.rad(x), math.rad(y or 0), math.rad(z or 0))
end
local function tween(inst: Instance, t: number, props: any, style: Enum.EasingStyle?, dir: Enum.EasingDirection?)
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end
local function rand(a: number, b: number): number
	return a + math.random() * (b - a)
end
local function fade(p: Instance, t: number)
	if p:IsA("BasePart") then
		tween(p, t, { Transparency = 1 })
	end
	Debris:AddItem(p, t + 0.05)
end

-- plain (non-neon) part for rocks, sand, water, ice...
local function solid(props: any): Part
	local p = H.neon(props)
	if not props.Material then
		p.Material = Enum.Material.SmoothPlastic
	end
	return p
end

local function burst(pos: Vector3, color: Color3, n: number, props: any?)
	local a = H.anchorAt(pos)
	local e = H.emitter(a, color, props)
	e:Emit(n)
	return e
end

local function light(pos: Vector3, color: Color3, range: number, t: number)
	local a = H.anchorAt(pos)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = 2.2
	l.Parent = a
	tween(l, t, { Brightness = 0 })
end

local function feet(m: Model?): Vector3
	local r = H.root(m)
	if not r then
		return Vector3.zero
	end
	local hum = (m :: Model):FindFirstChildOfClass("Humanoid")
	return r.Position - Vector3.new(0, (hum and hum.HipHeight or 2) + r.Size.Y / 2, 0)
end

local function flat(from: Vector3, to: Vector3): Vector3
	local v = (to - from) * Vector3.new(1, 0, 1)
	return v.Magnitude > 0.01 and v.Unit or Vector3.new(0, 0, -1)
end

local function hand(m: Model?, left: boolean?): Vector3
	local h = m and m:FindFirstChild(left and "LeftHand" or "RightHand") :: BasePart?
	return h and h.Position or H.center(m)
end

-- a jagged lightning line between two points (redrawn by calling again)
local function bolt(a: Vector3, b: Vector3, color: Color3, width: number?, life: number?)
	local segs = 7
	local prev = a
	local dir = b - a
	local side = dir:Cross(Vector3.yAxis)
	if side.Magnitude < 0.01 then
		side = Vector3.xAxis
	end
	side = side.Unit
	local up = dir:Cross(side).Unit
	for i = 1, segs do
		local k = i / segs
		local j = i < segs and (side * rand(-1, 1) + up * rand(-1, 1)) * math.min(2.2, dir.Magnitude * 0.08) or Vector3.zero
		local p = a + dir * k + j
		local w = width or 0.25
		local s = H.neon({ Size = Vector3.new(w, w, (p - prev).Magnitude + 0.1), CFrame = CFrame.lookAt((prev + p) / 2, p), Color = i % 2 == 0 and Color3.new(1, 1, 1) or color })
		fade(s, life or 0.15)
		prev = p
	end
end

---------------------------------------------------------------------------
-- Elements
---------------------------------------------------------------------------
type Elem = {
	color: Color3,
	hit: (pos: Vector3, s: number) -> (),
	trail: (att: Attachment) -> ParticleEmitter?,
	body: (size: number) -> BasePart,
	glow: boolean,
}
local E: { [string]: Elem } = {}

local function core(pos: Vector3, color: Color3, s: number, glow: boolean)
	Sound.sfx(s >= 1.3 and "heavyHit" or "hit", rand(0.9, 1.15), 0.85)
	H.shake(0.3 * s, 0.18)
	light(pos, color, 12 * s, 0.35)
	if glow then
		local b = H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one, Position = pos, Color = Color3.new(1, 1, 1) })
		tween(b, 0.2, { Size = Vector3.one * 6 * s, Transparency = 1, Color = color })
		Debris:AddItem(b, 0.25)
	end
end

local function ring(pos: Vector3, color: Color3, size: number, t: number, tilt: CFrame?, mat: Enum.Material?)
	local r = H.neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.25, 2, 2), CFrame = CFrame.new(pos) * (tilt or A(0, 0, 90)), Color = color, Transparency = 0.15 })
	if mat then
		r.Material = mat
	end
	tween(r, t, { Size = Vector3.new(0.08, size, size), Transparency = 1 })
	Debris:AddItem(r, t + 0.05)
	return r
end

local function chunks(pos: Vector3, color: Color3, mat: Enum.Material, n: number, size: number, power: number)
	for _ = 1, n do
		local s = rand(0.4, 1) * size
		local p = solid({ Size = Vector3.new(s, s * rand(0.6, 1), s * rand(0.6, 1)), CFrame = CFrame.new(pos) * A(rand(0, 360), rand(0, 360), 0), Color = color, Material = mat })
		local dir = Vector3.new(rand(-1, 1), rand(0.4, 1.3), rand(-1, 1)).Unit * power * rand(0.6, 1.1)
		local t0 = os.clock()
		local spin = A(rand(-20, 20), rand(-20, 20), rand(-20, 20))
		local c
		c = RunService.Heartbeat:Connect(function()
			local t = os.clock() - t0
			if not p.Parent or t > 0.9 then
				c:Disconnect()
				return
			end
			p.CFrame = CFrame.new(pos + dir * t + Vector3.new(0, -40 * t * t, 0)) * p.CFrame.Rotation * spin
		end)
		task.delay(0.55, function()
			if p.Parent then
				tween(p, 0.3, { Transparency = 1, Size = p.Size * 0.4 })
			end
		end)
		Debris:AddItem(p, 0.95)
	end
end

-- FIRE
E.fire = {
	color = rgb(255, 120, 40),
	glow = true,
	hit = function(pos, s)
		core(pos, rgb(255, 140, 50), s, true)
		burst(pos, rgb(255, 120, 30), math.floor(26 * s), { Texture = FIRE, Color = ColorSequence.new(rgb(255, 230, 120), rgb(255, 60, 20)), Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3 * s), NumberSequenceKeypoint.new(1, 6 * s) }),
			Speed = NumberRange.new(8, 22), Lifetime = NumberRange.new(0.35, 0.7), Acceleration = Vector3.new(0, 14, 0), Drag = 3 })
		burst(pos, rgb(255, 170, 60), math.floor(30 * s), { Texture = EMBER, Size = NumberSequence.new(0.5, 0), Speed = NumberRange.new(20, 45), Lifetime = NumberRange.new(0.5, 1), Acceleration = Vector3.new(0, -20, 0), Drag = 1 })
		burst(pos, rgb(60, 40, 40), math.floor(10 * s), { Texture = SMOKE, LightEmission = 0, Size = NumberSequence.new(3 * s, 7 * s), Speed = NumberRange.new(3, 8), Lifetime = NumberRange.new(0.8, 1.3), Transparency = NumberSequence.new(0.4, 1), Acceleration = Vector3.new(0, 8, 0) })
		ring(pos, rgb(255, 150, 60), 14 * s, 0.35)
	end,
	trail = function(att)
		return H.emitter(att, rgb(255, 120, 30), { Rate = 90, Texture = FIRE, Color = ColorSequence.new(rgb(255, 230, 120), rgb(255, 50, 10)), Size = NumberSequence.new(2.2, 0.4), Speed = NumberRange.new(0.5, 2), Lifetime = NumberRange.new(0.25, 0.45), SpreadAngle = Vector2.new(30, 30) })
	end,
	body = function(size)
		local b = H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, Color = rgb(255, 150, 50) })
		local a = Instance.new("Attachment")
		a.Parent = b
		H.emitter(a, rgb(255, 120, 30), { Rate = 120, Texture = FIRE, Color = ColorSequence.new(rgb(255, 240, 150), rgb(255, 60, 10)), Size = NumberSequence.new(size * 1.6, size * 0.4), Speed = NumberRange.new(1, 3), Lifetime = NumberRange.new(0.2, 0.35) })
		return b
	end,
}

-- WATER
local WATER_C = rgb(80, 170, 255)
E.water = {
	color = WATER_C,
	glow = false,
	hit = function(pos, s)
		core(pos, WATER_C, s, false)
		burst(pos, rgb(170, 220, 255), math.floor(45 * s), { LightEmission = 0.4, Size = NumberSequence.new(0.7, 0.2), Speed = NumberRange.new(18, 40), Lifetime = NumberRange.new(0.5, 0.9), Acceleration = Vector3.new(0, -70, 0), Drag = 0.5,
			EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(70, 70) })
		burst(pos, rgb(230, 245, 255), math.floor(12 * s), { Texture = SMOKE, LightEmission = 0.2, Size = NumberSequence.new(2 * s, 6 * s), Speed = NumberRange.new(4, 10), Lifetime = NumberRange.new(0.5, 0.9), Transparency = NumberSequence.new(0.3, 1) })
		local col = solid({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 3 * s, 3 * s), CFrame = CFrame.new(pos - Vector3.new(0, 2, 0)) * A(0, 0, 90), Color = rgb(120, 190, 255), Material = Enum.Material.Glass, Transparency = 0.35 })
		tween(col, 0.25, { Size = Vector3.new(9 * s, 4 * s, 4 * s), CFrame = CFrame.new(pos + Vector3.new(0, 2 * s, 0)) * A(0, 0, 90) })
		task.delay(0.25, function()
			tween(col, 0.3, { Size = Vector3.new(1, 6 * s, 6 * s), Transparency = 1 })
		end)
		Debris:AddItem(col, 0.6)
		ring(pos - Vector3.new(0, 2.5, 0), rgb(230, 245, 255), 16 * s, 0.45)
	end,
	trail = function(att)
		return H.emitter(att, rgb(170, 220, 255), { Rate = 70, LightEmission = 0.3, Size = NumberSequence.new(0.6, 0.1), Speed = NumberRange.new(1, 4), Lifetime = NumberRange.new(0.3, 0.5), Acceleration = Vector3.new(0, -25, 0) })
	end,
	body = function(size)
		local b = solid({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, Color = rgb(110, 190, 255), Material = Enum.Material.Glass, Transparency = 0.25, Reflectance = 0.2 })
		local inner = H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * size * 0.5, Color = rgb(200, 240, 255), Transparency = 0.4 })
		local w = Instance.new("WeldConstraint")
		inner.Anchored = false
		inner.CFrame = b.CFrame
		w.Part0, w.Part1 = b, inner
		w.Parent = b
		inner.Parent = b
		return b
	end,
}

-- LIGHTNING
local VOLT_C = rgb(255, 235, 90)
E.lightning = {
	color = VOLT_C,
	glow = true,
	hit = function(pos, s)
		core(pos, VOLT_C, s, true)
		for _ = 1, math.floor(7 * s) do
			bolt(pos, pos + Vector3.new(rand(-1, 1), rand(-0.6, 1), rand(-1, 1)).Unit * rand(4, 9) * s, VOLT_C, 0.22, 0.18)
		end
		burst(pos, VOLT_C, math.floor(30 * s), { Size = NumberSequence.new(0.5, 0), Speed = NumberRange.new(25, 50), Lifetime = NumberRange.new(0.2, 0.45), Drag = 2 })
		ring(pos, rgb(255, 255, 200), 12 * s, 0.25)
		Sound.sfx("blast", 1.6, 0.5)
	end,
	trail = function(att)
		return H.emitter(att, VOLT_C, { Rate = 80, Size = NumberSequence.new(0.5, 0), Speed = NumberRange.new(3, 8), Lifetime = NumberRange.new(0.1, 0.25) })
	end,
	body = function(size)
		local b = H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * size * 0.7, Color = Color3.new(1, 1, 1) })
		local c
		c = RunService.Heartbeat:Connect(function()
			if not b.Parent then
				c:Disconnect()
				return
			end
			if math.random() < 0.6 then
				bolt(b.Position, b.Position + Vector3.new(rand(-1, 1), rand(-1, 1), rand(-1, 1)).Unit * size * 1.5, VOLT_C, 0.12, 0.06)
			end
		end)
		return b
	end,
}

-- EARTH (rock)
local ROCK_C = rgb(120, 100, 80)
E.earth = {
	color = rgb(170, 130, 80),
	glow = false,
	hit = function(pos, s)
		core(pos, rgb(200, 160, 100), s, false)
		chunks(pos, ROCK_C, Enum.Material.Slate, math.floor(9 * s), 1.4 * s, 26)
		burst(pos, rgb(150, 125, 95), math.floor(16 * s), { Texture = SMOKE, LightEmission = 0, Size = NumberSequence.new(3 * s, 8 * s), Speed = NumberRange.new(6, 16), Lifetime = NumberRange.new(0.7, 1.2), Transparency = NumberSequence.new(0.25, 1), Drag = 2 })
		ring(feet(nil) == Vector3.zero and pos - Vector3.new(0, 2.6, 0) or pos, rgb(170, 140, 100), 16 * s, 0.4, nil, Enum.Material.Slate)
	end,
	trail = function(att)
		return H.emitter(att, rgb(150, 125, 95), { Rate = 40, Texture = SMOKE, LightEmission = 0, Size = NumberSequence.new(1.5, 3), Speed = NumberRange.new(0.5, 2), Lifetime = NumberRange.new(0.4, 0.7), Transparency = NumberSequence.new(0.4, 1) })
	end,
	body = function(size)
		return solid({ Size = Vector3.new(size, size * 0.85, size * 0.9), CFrame = A(rand(0, 360), rand(0, 360), 0), Color = ROCK_C, Material = Enum.Material.Slate })
	end,
}

-- SAND (Iwagane)
local SAND_C = rgb(222, 188, 120)
E.sand = {
	color = SAND_C,
	glow = false,
	hit = function(pos, s)
		core(pos, SAND_C, s, false)
		burst(pos, SAND_C, math.floor(34 * s), { Texture = SMOKE, LightEmission = 0, Color = ColorSequence.new(rgb(235, 205, 140), rgb(190, 150, 90)), Size = NumberSequence.new(3 * s, 10 * s), Speed = NumberRange.new(8, 22),
			Lifetime = NumberRange.new(0.8, 1.5), Transparency = NumberSequence.new(0.15, 1), Drag = 2.5, RotSpeed = NumberRange.new(-60, 60) })
		burst(pos, rgb(240, 210, 150), math.floor(60 * s), { LightEmission = 0.1, Size = NumberSequence.new(0.35, 0.1), Speed = NumberRange.new(20, 45), Lifetime = NumberRange.new(0.5, 1), Acceleration = Vector3.new(0, -50, 0), Drag = 1 })
		chunks(pos, rgb(200, 165, 105), Enum.Material.Sandstone, math.floor(5 * s), 0.9 * s, 20)
	end,
	trail = function(att)
		return H.emitter(att, SAND_C, { Rate = 110, Texture = SMOKE, LightEmission = 0, Color = ColorSequence.new(rgb(240, 210, 150), rgb(200, 160, 100)), Size = NumberSequence.new(1.6, 3.5), Speed = NumberRange.new(0.5, 3),
			Lifetime = NumberRange.new(0.35, 0.7), Transparency = NumberSequence.new(0.2, 1), RotSpeed = NumberRange.new(-90, 90) })
	end,
	body = function(size)
		local b = solid({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, Color = SAND_C, Material = Enum.Material.Sand })
		local a = Instance.new("Attachment")
		a.Parent = b
		H.emitter(a, SAND_C, { Rate = 90, Texture = SMOKE, LightEmission = 0, Size = NumberSequence.new(size * 0.8, size * 1.6), Speed = NumberRange.new(1, 4), Lifetime = NumberRange.new(0.3, 0.6), Transparency = NumberSequence.new(0.3, 1), RotSpeed = NumberRange.new(-120, 120) })
		return b
	end,
}

-- WIND
local WIND_C = rgb(200, 255, 230)
E.wind = {
	color = WIND_C,
	glow = false,
	hit = function(pos, s)
		core(pos, WIND_C, s, false)
		for i = 1, 3 do
			ring(pos + Vector3.new(0, (i - 2) * 1.2, 0), i == 2 and Color3.new(1, 1, 1) or WIND_C, (10 + i * 3) * s, 0.35 + i * 0.05, A(rand(-20, 20), 0, 90))
		end
		for _ = 1, math.floor(8 * s) do
			local d = Vector3.new(rand(-1, 1), rand(-0.3, 0.6), rand(-1, 1)).Unit
			local st = H.neon({ Size = Vector3.new(0.12, 0.12, 4), CFrame = CFrame.lookAt(pos + d, pos + d * 3), Color = Color3.new(1, 1, 1), Transparency = 0.2 })
			tween(st, 0.25, { CFrame = CFrame.lookAt(pos + d * 8, pos + d * 12), Transparency = 1 })
			Debris:AddItem(st, 0.3)
		end
		burst(pos, WIND_C, math.floor(20 * s), { Size = NumberSequence.new(0.6, 0), Speed = NumberRange.new(20, 35), Lifetime = NumberRange.new(0.3, 0.5), LightEmission = 0.6 })
	end,
	trail = function(att)
		return H.emitter(att, WIND_C, { Rate = 60, Size = NumberSequence.new(0.5, 0), Speed = NumberRange.new(2, 6), Lifetime = NumberRange.new(0.2, 0.35), LightEmission = 0.6 })
	end,
	body = function(size)
		-- a spinning ball of wind: two crossed transparent rings
		local b = H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * size * 0.6, Color = Color3.new(1, 1, 1), Transparency = 0.3 })
		for i = 1, 2 do
			local r = H.neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.15, size * 1.4, size * 1.4), Color = WIND_C, Transparency = 0.35 })
			r.Anchored = false
			r.CFrame = b.CFrame * A(0, i * 90, 90)
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = b, r
			w.Parent = b
			r.Parent = b
		end
		return b
	end,
}

-- NATURE (leaves, vines, seeds)
local LEAF_C = rgb(110, 210, 80)
E.nature = {
	color = LEAF_C,
	glow = false,
	hit = function(pos, s)
		core(pos, LEAF_C, s, false)
		burst(pos, LEAF_C, math.floor(34 * s), { LightEmission = 0.2, Color = ColorSequence.new(rgb(140, 230, 90), rgb(60, 150, 50)), Size = NumberSequence.new(0.9, 0.5), Speed = NumberRange.new(12, 28), Lifetime = NumberRange.new(0.7, 1.2),
			RotSpeed = NumberRange.new(-200, 200), Rotation = NumberRange.new(0, 360), Drag = 3, Acceleration = Vector3.new(0, -8, 0) })
		ring(pos, rgb(170, 255, 120), 11 * s, 0.3)
	end,
	trail = function(att)
		return H.emitter(att, LEAF_C, { Rate = 40, LightEmission = 0.2, Size = NumberSequence.new(0.6, 0.3), Speed = NumberRange.new(1, 3), Lifetime = NumberRange.new(0.4, 0.7), RotSpeed = NumberRange.new(-200, 200) })
	end,
	body = function(size)
		return solid({ Shape = Enum.PartType.Ball, Size = Vector3.new(size * 0.7, size * 0.7, size), Color = rgb(90, 170, 60), Material = Enum.Material.Grass })
	end,
}

-- CURSE (shadow)
local CURSE_C = rgb(170, 60, 255)
E.curse = {
	color = CURSE_C,
	glow = false,
	hit = function(pos, s)
		core(pos, CURSE_C, s, false)
		local b = solid({ Shape = Enum.PartType.Ball, Size = Vector3.one * 8 * s, Position = pos, Color = rgb(15, 5, 25), Transparency = 0.2 })
		tween(b, 0.12, { Size = Vector3.one * 1.5 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.12, function()
			tween(b, 0.3, { Size = Vector3.one * 10 * s, Transparency = 1 })
			burst(pos, CURSE_C, math.floor(30 * s), { Size = NumberSequence.new(0.7, 0), Speed = NumberRange.new(18, 40), Lifetime = NumberRange.new(0.3, 0.6) })
		end)
		Debris:AddItem(b, 0.5)
		burst(pos, rgb(40, 0, 60), math.floor(18 * s), { Texture = SMOKE, LightEmission = 0, Color = ColorSequence.new(rgb(60, 10, 90), rgb(10, 0, 15)), Size = NumberSequence.new(3 * s, 7 * s), Speed = NumberRange.new(4, 12),
			Lifetime = NumberRange.new(0.7, 1.2), Transparency = NumberSequence.new(0.2, 1), Acceleration = Vector3.new(0, 6, 0) })
		for _ = 1, 4 do
			bolt(pos, pos + Vector3.new(rand(-1, 1), rand(-1, 1), rand(-1, 1)).Unit * 6 * s, rgb(200, 40, 60), 0.18, 0.2)
		end
	end,
	trail = function(att)
		return H.emitter(att, rgb(40, 0, 60), { Rate = 70, Texture = SMOKE, LightEmission = 0, Color = ColorSequence.new(rgb(80, 20, 120), rgb(10, 0, 15)), Size = NumberSequence.new(1.5, 3), Speed = NumberRange.new(0.5, 2), Lifetime = NumberRange.new(0.3, 0.6), Transparency = NumberSequence.new(0.2, 1) })
	end,
	body = function(size)
		local b = solid({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, Color = rgb(15, 5, 25) })
		local r = H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * size * 1.15, Color = CURSE_C, Transparency = 0.7 })
		r.Anchored = false
		r.CFrame = b.CFrame
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = b, r
		w.Parent = b
		r.Parent = b
		return b
	end,
}

-- SPIRIT (blue-white reiatsu)
local SPIRIT_C = rgb(120, 200, 255)
E.spirit = {
	color = SPIRIT_C,
	glow = true,
	hit = function(pos, s)
		core(pos, SPIRIT_C, s, true)
		burst(pos, SPIRIT_C, math.floor(28 * s), { Size = NumberSequence.new(1, 0), Speed = NumberRange.new(6, 18), Lifetime = NumberRange.new(0.6, 1), Acceleration = Vector3.new(0, 16, 0), Drag = 2 })
		ring(pos, rgb(220, 240, 255), 13 * s, 0.3, A(rand(0, 180), rand(0, 180), 0))
		ring(pos, SPIRIT_C, 9 * s, 0.4, A(rand(0, 180), rand(0, 180), 0))
	end,
	trail = function(att)
		return H.emitter(att, SPIRIT_C, { Rate = 60, Size = NumberSequence.new(0.7, 0), Speed = NumberRange.new(1, 3), Lifetime = NumberRange.new(0.25, 0.45) })
	end,
	body = function(size)
		return H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, Color = SPIRIT_C, Transparency = 0.1 })
	end,
}

-- KI (golden fighting energy)
local KI_C = rgb(255, 210, 90)
E.ki = {
	color = KI_C,
	glow = true,
	hit = function(pos, s)
		core(pos, KI_C, s, true)
		ring(pos, Color3.new(1, 1, 1), 16 * s, 0.3, A(rand(-30, 30), 0, 90))
		ring(pos, KI_C, 11 * s, 0.4, A(90, rand(0, 180), 0))
		burst(pos, KI_C, math.floor(26 * s), { Size = NumberSequence.new(0.9, 0), Speed = NumberRange.new(20, 40), Lifetime = NumberRange.new(0.3, 0.55), Drag = 3 })
		burst(pos - Vector3.new(0, 2, 0), rgb(200, 190, 170), math.floor(10 * s), { Texture = SMOKE, LightEmission = 0, Size = NumberSequence.new(2, 5), Speed = NumberRange.new(6, 12), Lifetime = NumberRange.new(0.5, 0.8), Transparency = NumberSequence.new(0.4, 1) })
	end,
	trail = function(att)
		return H.emitter(att, KI_C, { Rate = 60, Size = NumberSequence.new(0.8, 0), Speed = NumberRange.new(1, 3), Lifetime = NumberRange.new(0.2, 0.35) })
	end,
	body = function(size)
		local b = H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, Color = rgb(255, 245, 200) })
		local r = H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * size * 1.5, Color = KI_C, Transparency = 0.55 })
		r.Anchored = false
		r.CFrame = b.CFrame
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = b, r
		w.Parent = b
		r.Parent = b
		return b
	end,
}

-- ICE
local ICE_C = rgb(170, 230, 255)
local function shard(pos: Vector3, h: number, tilt: CFrame?)
	local p = solid({ Size = Vector3.new(h * 0.3, h, h * 0.3), CFrame = CFrame.new(pos) * (tilt or CFrame.identity) * CFrame.new(0, -h / 2, 0), Color = ICE_C, Material = Enum.Material.Glass, Transparency = 0.2, Reflectance = 0.3 })
	local goal = CFrame.new(pos) * (tilt or CFrame.identity) * CFrame.new(0, h / 2 - 0.5, 0)
	tween(p, 0.12, { CFrame = goal }, Enum.EasingStyle.Back)
	return p
end
E.ice = {
	color = ICE_C,
	glow = false,
	hit = function(pos, s)
		core(pos, ICE_C, s, false)
		chunks(pos, ICE_C, Enum.Material.Glass, math.floor(10 * s), 0.9 * s, 30)
		burst(pos, rgb(235, 250, 255), math.floor(16 * s), { Texture = SMOKE, LightEmission = 0.3, Size = NumberSequence.new(2, 6), Speed = NumberRange.new(4, 10), Lifetime = NumberRange.new(0.6, 1), Transparency = NumberSequence.new(0.3, 1) })
		burst(pos, ICE_C, math.floor(24 * s), { Size = NumberSequence.new(0.6, 0), Speed = NumberRange.new(15, 30), Lifetime = NumberRange.new(0.3, 0.6) })
	end,
	trail = function(att)
		return H.emitter(att, ICE_C, { Rate = 50, Size = NumberSequence.new(0.5, 0), Speed = NumberRange.new(1, 3), Lifetime = NumberRange.new(0.3, 0.5) })
	end,
	body = function(size)
		return solid({ Size = Vector3.new(size * 0.4, size * 0.4, size * 1.6), Color = ICE_C, Material = Enum.Material.Glass, Transparency = 0.15, Reflectance = 0.3 })
	end,
}

-- PETALS (cherry blossom)
local PETAL_C = rgb(255, 150, 200)
E.petal = {
	color = PETAL_C,
	glow = true,
	hit = function(pos, s)
		core(pos, PETAL_C, s, true)
		burst(pos, PETAL_C, math.floor(40 * s), { LightEmission = 0.4, Color = ColorSequence.new(rgb(255, 200, 225), rgb(255, 120, 180)), Size = NumberSequence.new(0.8, 0.5), Speed = NumberRange.new(14, 30), Lifetime = NumberRange.new(0.8, 1.4),
			RotSpeed = NumberRange.new(-220, 220), Rotation = NumberRange.new(0, 360), Drag = 3, Acceleration = Vector3.new(0, -6, 0) })
		ring(pos, rgb(255, 210, 235), 14 * s, 0.35)
	end,
	trail = function(att)
		return H.emitter(att, PETAL_C, { Rate = 40, Size = NumberSequence.new(0.6, 0.3), Speed = NumberRange.new(1, 3), Lifetime = NumberRange.new(0.4, 0.7), RotSpeed = NumberRange.new(-200, 200) })
	end,
	body = function(size)
		return H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, Color = PETAL_C })
	end,
}

-- STAR (purple-gold stand power)
local STAR_C = rgb(190, 120, 255)
E.star = {
	color = STAR_C,
	glow = true,
	hit = function(pos, s)
		core(pos, STAR_C, s, true)
		burst(pos, rgb(255, 220, 120), math.floor(18 * s), { Size = NumberSequence.new(1.1, 0), Speed = NumberRange.new(18, 36), Lifetime = NumberRange.new(0.3, 0.6), Drag = 3 })
		burst(pos, STAR_C, math.floor(18 * s), { Size = NumberSequence.new(0.8, 0), Speed = NumberRange.new(10, 24), Lifetime = NumberRange.new(0.4, 0.7) })
		ring(pos, rgb(255, 230, 150), 12 * s, 0.3, A(rand(-30, 30), 0, 90))
	end,
	trail = function(att)
		return H.emitter(att, STAR_C, { Rate = 60, Size = NumberSequence.new(0.6, 0), Speed = NumberRange.new(1, 3), Lifetime = NumberRange.new(0.2, 0.4) })
	end,
	body = function(size)
		return H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, Color = STAR_C })
	end,
}

-- NORMAL (dust and a white flash)
E.normal = {
	color = Color3.new(1, 1, 1),
	glow = true,
	hit = function(pos, s)
		core(pos, Color3.new(1, 1, 1), s, true)
		ring(pos, Color3.new(1, 1, 1), 12 * s, 0.25, A(rand(-30, 30), rand(0, 90), 90))
		burst(pos, Color3.new(1, 1, 1), math.floor(16 * s), { Size = NumberSequence.new(0.7, 0), Speed = NumberRange.new(20, 35), Lifetime = NumberRange.new(0.2, 0.4) })
		burst(pos - Vector3.new(0, 2, 0), rgb(210, 200, 185), math.floor(10 * s), { Texture = SMOKE, LightEmission = 0, Size = NumberSequence.new(2, 5), Speed = NumberRange.new(5, 12), Lifetime = NumberRange.new(0.5, 0.8), Transparency = NumberSequence.new(0.4, 1) })
	end,
	trail = function(att)
		return H.emitter(att, rgb(210, 200, 185), { Rate = 40, Texture = SMOKE, LightEmission = 0, Size = NumberSequence.new(1, 2.5), Speed = NumberRange.new(0.5, 2), Lifetime = NumberRange.new(0.3, 0.5), Transparency = NumberSequence.new(0.5, 1) })
	end,
	body = function(size)
		return H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, Color = Color3.new(1, 1, 1) })
	end,
}
E.blood = E.curse

---------------------------------------------------------------------------
-- Procedural poses: write Motor6D.Transform every frame (works without uploaded animations)
---------------------------------------------------------------------------
local P = {
	ready = { UpperTorso = A(0, -20, 0), RightUpperArm = A(-25, 0, 0), RightLowerArm = A(70, 0, 0), LeftUpperArm = A(55, 0, 15), LeftLowerArm = A(80, 0, 0) },
	run = { UpperTorso = A(25, 0, 0), RightUpperArm = A(-50, 0, 0), LeftUpperArm = A(-50, 0, 0), RightUpperLeg = A(45, 0, 0), RightLowerLeg = A(-50, 0, 0), LeftUpperLeg = A(-25, 0, 0) },
	windup = { UpperTorso = A(0, 40, 0), RightUpperArm = A(-55, 0, 0), RightLowerArm = A(90, 0, 0), LeftUpperArm = A(60, 0, 0), LeftLowerArm = A(40, 0, 0) },
	punchR = { UpperTorso = A(0, -35, 0), RightUpperArm = A(95, 0, 0), LeftUpperArm = A(-25, 0, 0), LeftLowerArm = A(70, 0, 0), RightUpperLeg = A(-15, 0, 0), LeftUpperLeg = A(25, 0, 0) },
	punchL = { UpperTorso = A(0, 35, 0), LeftUpperArm = A(95, 0, 0), RightUpperArm = A(-25, 0, 0), RightLowerArm = A(70, 0, 0), LeftUpperLeg = A(-15, 0, 0), RightUpperLeg = A(25, 0, 0) },
	crouch = { LowerTorso = CFrame.new(0, -0.9, 0), UpperTorso = A(25, 0, 0), RightUpperLeg = A(65, 0, 0), RightLowerLeg = A(-95, 0, 0), LeftUpperLeg = A(65, 0, 0), LeftLowerLeg = A(-95, 0, 0), RightUpperArm = A(-45, 0, 0), RightLowerArm = A(100, 0, 0) },
	uppercut = { LowerTorso = CFrame.new(0, 0.4, 0), UpperTorso = A(-20, -25, 0), RightUpperArm = A(170, 0, 0), RightLowerArm = A(25, 0, 0), LeftUpperArm = A(-30, 0, 0), LeftUpperLeg = A(30, 0, 0), RightUpperLeg = A(-10, 0, 0) },
	kick = { UpperTorso = A(-10, 0, 20), RightUpperLeg = A(95, 0, 25), RightLowerLeg = A(0, 0, 0), RightUpperArm = A(0, 0, 70), LeftUpperArm = A(0, 0, -70) },
	charge = { UpperTorso = A(30, -35, 0), RightUpperArm = A(25, 0, 15), RightLowerArm = A(60, 0, 0), LeftUpperArm = A(60, 0, 0), LeftLowerArm = A(90, 0, 0), RightUpperLeg = A(50, 0, 0), RightLowerLeg = A(-40, 0, 0), LeftUpperLeg = A(-30, 0, 0) },
	slashUp = { UpperTorso = A(-5, 45, 0), RightUpperArm = A(160, 0, 35), RightLowerArm = A(20, 0, 0), LeftUpperArm = A(30, 0, 0) },
	slashDown = { UpperTorso = A(15, -40, 0), RightUpperArm = A(45, 0, -35), RightLowerArm = A(5, 0, 0), LeftUpperArm = A(-20, 0, 0), RightUpperLeg = A(30, 0, 0), LeftUpperLeg = A(-20, 0, 0) },
	cast = { UpperTorso = A(0, -10, 0), RightUpperArm = A(90, 0, 12), LeftUpperArm = A(90, 0, -12), RightLowerArm = A(5, 0, 0), LeftLowerArm = A(5, 0, 0), RightUpperLeg = A(-15, 0, 0), LeftUpperLeg = A(20, 0, 0) },
	castOne = { UpperTorso = A(0, -30, 0), RightUpperArm = A(92, 0, 0), LeftUpperArm = A(-15, 0, -10), LeftLowerArm = A(40, 0, 0), LeftUpperLeg = A(20, 0, 0) },
	throwBack = { UpperTorso = A(-5, 50, 0), RightUpperArm = A(150, 0, 40), RightLowerArm = A(45, 0, 0), LeftUpperArm = A(70, 0, -10), RightUpperLeg = A(-20, 0, 0) },
	throwFwd = { UpperTorso = A(15, -45, 0), RightUpperArm = A(70, 0, -25), RightLowerArm = A(0, 0, 0), LeftUpperArm = A(-30, 0, 0), RightUpperLeg = A(30, 0, 0), LeftUpperLeg = A(-20, 0, 0) },
	raise = { UpperTorso = A(-12, 0, 0), RightUpperArm = A(170, 0, 15), LeftUpperArm = A(170, 0, -15), Head = A(15, 0, 0) },
	stomp = { UpperTorso = A(-8, 0, 0), RightUpperLeg = A(75, 0, 0), RightLowerLeg = A(-70, 0, 0), RightUpperArm = A(0, 0, 45), LeftUpperArm = A(0, 0, -45) },
	stomped = { LowerTorso = CFrame.new(0, -0.5, 0), UpperTorso = A(20, 0, 0), RightUpperLeg = A(10, 0, 0), LeftUpperLeg = A(40, 0, 0), LeftLowerLeg = A(-50, 0, 0), RightUpperArm = A(-20, 0, 50), LeftUpperArm = A(-20, 0, -50) },
	palmsDown = { UpperTorso = A(25, 0, 0), RightUpperArm = A(45, 0, 15), LeftUpperArm = A(45, 0, -15), LowerTorso = CFrame.new(0, -0.5, 0), RightUpperLeg = A(30, 0, 0), LeftUpperLeg = A(30, 0, 0) },
	finger = { UpperTorso = A(0, -35, 0), RightUpperArm = A(92, 0, 0), LeftUpperArm = A(0, 0, -20), Head = A(-5, -10, 0) },
	bite = { UpperTorso = A(35, 0, 0), Head = A(-25, 0, 0), RightUpperArm = A(125, 0, 25), LeftUpperArm = A(125, 0, -25), RightLowerArm = A(30, 0, 0), LeftLowerArm = A(30, 0, 0) },
	dive = { UpperTorso = A(45, 0, 0), RightUpperArm = A(165, 0, 5), LeftUpperArm = A(165, 0, -5), RightUpperLeg = A(-25, 0, 0), LeftUpperLeg = A(-25, 0, 0) },
	chidori = { UpperTorso = A(30, -20, 0), RightUpperArm = A(-20, 0, 35), RightLowerArm = A(30, 0, 0), LeftUpperArm = A(-40, 0, 0), RightUpperLeg = A(50, 0, 0), RightLowerLeg = A(-50, 0, 0), LeftUpperLeg = A(-30, 0, 0) },
	flip = { UpperTorso = A(40, 0, 0), RightUpperLeg = A(90, 0, 0), RightLowerLeg = A(-110, 0, 0), LeftUpperLeg = A(90, 0, 0), LeftLowerLeg = A(-110, 0, 0), RightUpperArm = A(60, 0, 0), LeftUpperArm = A(60, 0, 0) },
}

local Pose = {}
Pose.__index = Pose

local function hold(model: Model?)
	local self = setmetatable({ motors = {}, cur = {}, shown = {}, from = {}, goal = {}, t0 = 0, dur = 0, snappy = false, paused = {}, model = model }, Pose)
	if not model then
		self.conn = nil
		return self
	end
	for _, j in model:GetDescendants() do
		if j:IsA("Motor6D") and j.Part1 then
			self.motors[j.Part1.Name] = j
		elseif j:IsA("AnimationConstraint") and j.Attachment1 and j.Attachment1.Parent then
			self.motors[j.Attachment1.Parent.Name] = j
		end
	end
	-- start from the pose the idle animation left the body in, so the move blends in instead of snapping
	for name, mot in self.motors do
		local ok, tf = pcall(function()
			return mot.Transform
		end)
		local c = ok and tf or CFrame.identity
		self.cur[name] = c
		self.shown[name] = c
		self.from[name] = c
		self.goal[name] = c
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local an = hum and hum:FindFirstChildOfClass("Animator")
	self.animator = an
	if an then
		for _, tr in an:GetPlayingAnimationTracks() do
			tr:Stop(0.15)
			table.insert(self.paused, tr)
		end
	end
	local last = os.clock()
	self.conn = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local dt = math.min(now - last, 0.1)
		last = now
		-- keep other animations (Animate script, idle restarts) from fighting the pose
		if self.animator then
			for _, tr in self.animator:GetPlayingAnimationTracks() do
				tr:Stop(0.1)
				if not table.find(self.paused, tr) then
					table.insert(self.paused, tr)
				end
			end
		end
		local k = self.dur > 0 and math.clamp((now - self.t0) / self.dur, 0, 1) or 1
		if self.snappy then
			k = 1 - (1 - k) ^ 3 -- fast strike: quick out, soft landing
		else
			k = k * k * k * (k * (k * 6 - 15) + 10) -- smootherstep: soft start and end
		end
		-- a light spring on top removes the "pose to pose" jumps between keyframes
		local follow = 1 - math.exp(-dt * (self.snappy and 34 or 22))
		for name, mot in self.motors do
			local c = (self.from[name] or CFrame.identity):Lerp(self.goal[name] or CFrame.identity, k)
			self.cur[name] = c
			local sh = (self.shown[name] or c):Lerp(c, follow)
			self.shown[name] = sh
			mot.Transform = sh
		end
	end)
	return self
end

function Pose:to(name: string | { [string]: CFrame }, t: number?)
	for n in self.motors do
		self.from[n] = self.cur[n] or CFrame.identity
	end
	self.goal = (typeof(name) == "string" and P[name]) or name or {}
	self.t0 = os.clock()
	local d = t or 0.08
	-- very short changes read as a slideshow: stretch them a bit and use a strike curve
	self.snappy = d < 0.1
	self.dur = math.max(d * 1.5, 0.09)
end

function Pose:release()
	if not self.conn then
		return
	end
	-- glide back to neutral, then hand the body back to its idle animation
	self:to({}, 0.22)
	task.delay(0.26, function()
		if self.conn then
			self.conn:Disconnect()
			self.conn = nil
		end
		for _, mot in self.motors do
			mot.Transform = CFrame.identity
		end
		for _, tr in self.paused do
			if tr.Looped then
				tr:Play(0.3)
			end
		end
	end)
end

---------------------------------------------------------------------------
-- Root motion helpers
---------------------------------------------------------------------------
local function afterimage(r: BasePart, color: Color3?)
	local g = H.neon({ Size = Vector3.new(2, 5, 1), CFrame = r.CFrame, Color = color or Color3.new(1, 1, 1), Transparency = 0.55 })
	tween(g, 0.3, { Transparency = 1, Size = Vector3.new(2.6, 5.5, 0.4) })
	Debris:AddItem(g, 0.35)
end

-- slide the root to `gap` studs in front of the target (keeps height)
local function dash(r: BasePart, dr: BasePart, gap: number, t: number, color: Color3?)
	local dir = flat(r.Position, dr.Position)
	local goalPos = Vector3.new(dr.Position.X, r.Position.Y, dr.Position.Z) - dir * gap
	afterimage(r, color)
	task.delay(t * 0.5, function()
		afterimage(r, color)
	end)
	return tween(r, t, { CFrame = CFrame.lookAt(goalPos, goalPos + dir) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
end

-- parabolic jump of the root from where it is to `to` (world pos at the same body height), peak `h` studs up
local function leap(r: BasePart, to: Vector3, h: number, t: number, face: Vector3?)
	local from = r.Position
	local look = face or flat(from, to)
	local t0 = os.clock()
	while true do
		local k = math.min(1, (os.clock() - t0) / t)
		local p = from:Lerp(to, k) + Vector3.new(0, 4 * h * k * (1 - k), 0)
		r.CFrame = CFrame.lookAt(p, p + look)
		if k >= 1 then
			break
		end
		task.wait()
	end
end

local function goHome(r: BasePart, home: CFrame, t: number?)
	tween(r, t or 0.3, { CFrame = home }, Enum.EasingStyle.Quad).Completed:Wait()
end

-- target reaction: pushed back (and optionally launched up), then slides home
local function knock(dr: BasePart?, from: Vector3, dist: number, up: number?)
	if not dr then
		return
	end
	local home = dr.CFrame
	local dir = flat(from, dr.Position)
	task.spawn(function()
		if up and up > 0 then
			local t0 = os.clock()
			while os.clock() - t0 < 0.55 do
				local k = (os.clock() - t0) / 0.55
				dr.CFrame = home + dir * dist * k + Vector3.new(0, 4 * up * k * (1 - k), 0)
				task.wait()
			end
		else
			tween(dr, 0.12, { CFrame = home + dir * dist }).Completed:Wait()
		end
		task.wait(0.15)
		tween(dr, 0.35, { CFrame = home }, Enum.EasingStyle.Back)
	end)
	local model = dr.Parent
	if model then
		local hl = Instance.new("Highlight")
		hl.FillColor = Color3.new(1, 1, 1)
		hl.FillTransparency = 0.1
		hl.OutlineTransparency = 1
		hl.Parent = model
		tween(hl, 0.35, { FillTransparency = 1 })
		Debris:AddItem(hl, 0.4)
	end
end

-- see-through copy of a fighter (shadow clones, stands)
local function ghost(model: Model, color: Color3, alpha: number): Model?
	local ok, g = pcall(function()
		model.Archivable = true
		return model:Clone()
	end)
	if not ok or not g then
		return nil
	end
	for _, d in g:GetDescendants() do
		if d:IsA("BaseScript") or d:IsA("Highlight") or d:IsA("BillboardGui") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			d.LocalTransparencyModifier = 0
			if d.Transparency < 1 then
				d.Transparency = math.max(d.Transparency, alpha)
			end
		end
	end
	local hum = g:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	local hl = Instance.new("Highlight")
	hl.FillColor = color
	hl.OutlineColor = color
	hl.FillTransparency = 0.55
	hl.OutlineTransparency = 0.2
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = g
	g.Parent = workspace:FindFirstChild("ClientVFX") or workspace
	return g
end

local function poof(pos: Vector3, color: Color3)
	burst(pos, Color3.new(1, 1, 1), 14, { Texture = SMOKE, LightEmission = 0.3, Size = NumberSequence.new(2, 5), Speed = NumberRange.new(4, 10), Lifetime = NumberRange.new(0.3, 0.6), Transparency = NumberSequence.new(0.2, 1) })
	burst(pos, color, 10, { Size = NumberSequence.new(0.6, 0), Speed = NumberRange.new(8, 16), Lifetime = NumberRange.new(0.2, 0.4) })
end

-- a moving projectile body with its element trail
local function launch(el: Elem, size: number, from: Vector3, to: Vector3, t: number, arc: number?, curve: Vector3?, spin: number?)
	local b = el.body(size)
	b.CFrame = CFrame.new(from)
	local at = Instance.new("Attachment")
	at.Parent = b
	el.trail(at)
	local t0 = os.clock()
	local mid = (from + to) / 2 + Vector3.new(0, arc or 0, 0) + (curve or Vector3.zero)
	local ang = 0
	while true do
		local dt = task.wait()
		local k = math.min(1, (os.clock() - t0) / t)
		local p = from:Lerp(mid, k):Lerp(mid:Lerp(to, k), k)
		ang += dt * (spin or 0)
		b.CFrame = CFrame.lookAt(p, to) * CFrame.Angles(0, 0, ang)
		if k >= 1 then
			break
		end
	end
	for _, d in b:GetDescendants() do
		if d:IsA("ParticleEmitter") then
			d.Enabled = false
		end
	end
	b.Transparency = 1
	for _, d in b:GetChildren() do
		if d:IsA("BasePart") then
			d.Transparency = 1
		end
	end
	Debris:AddItem(b, 0.8)
end

-- slash arc in front of the target (rot = roll angle), with element particles along it
local function arc(el: Elem, pos: Vector3, from: Vector3, rot: number, len: number, w: number, color: Color3?)
	local base = CFrame.lookAt(pos, from) * A(0, 0, rot)
	local p = H.neon({ Size = Vector3.new(len, 0.25, w), CFrame = base * CFrame.new(-len / 2, 0, 0), Color = color or el.color, Transparency = 0 })
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = p
	local edge = H.neon({ Size = Vector3.new(len, 0.1, w * 0.35), CFrame = p.CFrame, Color = Color3.new(1, 1, 1) })
	local m2 = m:Clone()
	m2.Parent = edge
	tween(p, 0.18, { CFrame = base * CFrame.new(len / 2, 0, 0), Size = Vector3.new(len * 1.3, 0.08, w * 1.2), Transparency = 1 })
	tween(edge, 0.18, { CFrame = base * CFrame.new(len / 2, 0, 0), Transparency = 1 })
	Debris:AddItem(p, 0.2)
	Debris:AddItem(edge, 0.2)
	local at = H.anchorAt(pos)
	local e = el.trail(at)
	if e then
		e:Emit(25)
		e.Enabled = false
	end
	Sound.sfx("slash", rand(0.9, 1.2), 0.9)
end

---------------------------------------------------------------------------
-- Motions. Each gets (attacker, defender, element, big, config) and yields until the hit is done.
---------------------------------------------------------------------------
local M: { [string]: (Model, Model, Elem, boolean, any) -> () } = {}

-- quick dash and straight punch
M.jab = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("run", 0.08)
	dash(r, dr, 3.6, 0.17, el.color).Completed:Wait()
	ps:to("windup", 0.06)
	task.wait(0.07)
	ps:to(o.left and "punchL" or "punchR", 0.05)
	task.wait(0.04)
	local s = (big and 1.4 or 1) * (o.heavy and 1.25 or 1)
	el.hit(hand(a, o.left):Lerp(H.center(d), 0.6), s)
	knock(dr, r.Position, o.heavy and 3 or 1.6)
	task.wait(0.22)
	ps:to("ready", 0.15)
	goHome(r, home, 0.28)
	ps:release()
end

-- left, right, then a heavy finisher with a shockwave
M.rush = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("run", 0.08)
	dash(r, dr, 3.6, 0.17, el.color).Completed:Wait()
	for i, side in { "punchL", "punchR", "punchL" } do
		ps:to(side, 0.05)
		task.wait(0.05)
		el.hit(H.center(d) + Vector3.new(rand(-1, 1), rand(-0.5, 1.5), 0), 0.55)
		knock(dr, r.Position, 0.6)
		task.wait(0.08)
	end
	ps:to("windup", 0.1)
	-- charge glow on the fist
	local at = H.anchorAt(hand(a))
	burst(hand(a), el.color, 20, { Speed = NumberRange.new(-12, -6), Size = NumberSequence.new(0.8, 0), Lifetime = NumberRange.new(0.15, 0.25) })
	local _ = at
	task.wait(0.16)
	ps:to("punchR", 0.05)
	task.wait(0.04)
	local pos = H.center(d)
	el.hit(pos, big and 1.8 or 1.4)
	ring(feet(d) + Vector3.new(0, 0.3, 0), el.color, big and 30 or 22, 0.45)
	H.shake(1, 0.3)
	knock(dr, r.Position, 4)
	task.wait(0.25)
	goHome(r, home)
	ps:release()
end

-- a storm of alternating punches; optional element finisher
M.flurry = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("run", 0.08)
	dash(r, dr, 3.8, 0.16, el.color).Completed:Wait()
	local n = big and 12 or 8
	for i = 1, n do
		ps:to(i % 2 == 0 and "punchR" or "punchL", 0.035)
		task.wait(0.035)
		local off = Vector3.new(rand(-1.6, 1.6), rand(-1, 2), rand(-0.5, 0.5))
		el.hit(H.center(d) + off, 0.4)
		if i % 3 == 0 then
			afterimage(r, el.color)
		end
		task.wait(0.03)
	end
	ps:to("uppercut", 0.06)
	task.wait(0.05)
	el.hit(H.center(d) + Vector3.new(0, 1, 0), big and 1.7 or 1.3)
	knock(dr, r.Position, 3, o.launch and 5 or 0)
	task.wait(0.3)
	goHome(r, home)
	ps:release()
end

-- low shoulder charge straight through, dust behind
M.tackle = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("crouch", 0.1)
	task.wait(0.14)
	ps:to("charge", 0.06)
	local at = H.anchorAt(feet(a))
	local dust = H.emitter(at, Color3.new(1, 1, 1), { Texture = SMOKE, LightEmission = 0, Color = ColorSequence.new(rgb(215, 205, 190)), Size = NumberSequence.new(1.5, 4), Speed = NumberRange.new(2, 5), Lifetime = NumberRange.new(0.4, 0.7), Transparency = NumberSequence.new(0.3, 1) })
	dust:Emit(12)
	dash(r, dr, 2.2, 0.14, el.color).Completed:Wait()
	el.hit(H.center(d), big and 1.5 or 1.1)
	knock(dr, r.Position, big and 6 or 4.5)
	burst(feet(d), rgb(215, 205, 190), 14, { Texture = SMOKE, LightEmission = 0, Size = NumberSequence.new(2, 5), Speed = NumberRange.new(5, 12), Lifetime = NumberRange.new(0.5, 0.9), Transparency = NumberSequence.new(0.3, 1) })
	task.wait(0.25)
	ps:to("ready", 0.15)
	goHome(r, home)
	ps:release()
end

-- crouch, rising uppercut that launches the target
M.uppercut = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("run", 0.08)
	dash(r, dr, 3, 0.16, el.color).Completed:Wait()
	ps:to("crouch", 0.08)
	task.wait(0.12)
	ps:to("uppercut", 0.06)
	if o.erupt then
		-- the ground bursts up under the target
		for i = 1, 5 do
			local ang = i / 5 * math.pi * 2
			local p = feet(d) + Vector3.new(math.cos(ang) * 1.8, 0, math.sin(ang) * 1.8)
			local sp = solid({ Size = Vector3.new(1.4, 4, 1.4), CFrame = CFrame.new(p - Vector3.new(0, 2, 0)) * A(rand(-20, 20), rand(0, 90), rand(-20, 20)), Color = el == E.sand and rgb(205, 170, 110) or ROCK_C, Material = el == E.sand and Enum.Material.Sandstone or Enum.Material.Slate })
			tween(sp, 0.1, { CFrame = sp.CFrame + Vector3.new(0, 3.4, 0) }, Enum.EasingStyle.Back)
			task.delay(0.6, function()
				tween(sp, 0.3, { CFrame = sp.CFrame - Vector3.new(0, 4, 0), Transparency = 1 })
			end)
			Debris:AddItem(sp, 1)
		end
	end
	task.wait(0.04)
	el.hit(H.center(d), big and 1.6 or 1.25)
	knock(dr, r.Position, 1.5, big and 7 or 5)
	task.wait(0.45)
	el.hit(feet(d) + Vector3.new(0, 0.5, 0), 0.6)
	goHome(r, home)
	ps:release()
end

-- spinning roundhouse with wind rings
M.spinkick = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("run", 0.08)
	dash(r, dr, 3.4, 0.16, el.color).Completed:Wait()
	ps:to("kick", 0.08)
	local base = r.CFrame
	local turns = big and 2 or 1.5
	local t0, T = os.clock(), 0.38
	local hits = 0
	while os.clock() - t0 < T do
		local k = (os.clock() - t0) / T
		r.CFrame = base * CFrame.Angles(0, -k * turns * math.pi * 2, 0)
		if k > (hits + 0.5) / turns and hits < math.floor(turns + 0.5) then
			hits += 1
			el.hit(H.center(d) + Vector3.new(0, 0.5, 0), 0.7)
			ring(r.Position, el.color, 12, 0.3)
		end
		task.wait()
	end
	r.CFrame = base
	el.hit(H.center(d), big and 1.5 or 1.15)
	knock(dr, r.Position, 4)
	task.wait(0.25)
	goHome(r, home)
	ps:release()
end

-- leap high, then dive bomb onto the target
M.dive = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("crouch", 0.1)
	task.wait(0.14)
	ps:to("raise", 0.1)
	local at = Instance.new("Attachment")
	at.Parent = r
	local tr = el.trail(at)
	local top = r.Position + Vector3.new(0, 18, 0) - flat(r.Position, dr.Position) * 3
	tween(r, 0.3, { CFrame = CFrame.lookAt(top, dr.Position) }, Enum.EasingStyle.Quad).Completed:Wait()
	if el == E.lightning then
		bolt(top + Vector3.new(0, 14, 0), top, el.color, 0.5, 0.2)
	end
	task.wait(0.12)
	ps:to("dive", 0.06)
	local goal = dr.Position - flat(top, dr.Position) * 2.2
	tween(r, 0.16, { CFrame = CFrame.lookAt(goal, dr.Position) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
	if el == E.lightning then
		for _ = 1, 3 do
			bolt(H.center(d) + Vector3.new(rand(-2, 2), 30, rand(-2, 2)), H.center(d), el.color, 0.6, 0.25)
		end
	end
	el.hit(H.center(d), big and 2 or 1.5)
	ring(feet(d) + Vector3.new(0, 0.3, 0), el.color, big and 34 or 26, 0.5)
	chunks(feet(d), ROCK_C, Enum.Material.Slate, 8, 1, 24)
	H.shake(1.4, 0.35)
	knock(dr, r.Position, 3)
	if tr then
		tr.Enabled = false
	end
	at:Destroy()
	task.wait(0.3)
	ps:to("ready", 0.15)
	goHome(r, home, 0.35)
	ps:release()
end

-- jump and slam down from above (Anchor Smash)
M.slam = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("crouch", 0.08)
	task.wait(0.1)
	ps:to("slashUp", 0.1)
	-- weapon of the element over the head (anchor-like block for water)
	local handPart = a:FindFirstChild("RightHand") :: BasePart?
	local weapon
	if handPart then
		weapon = solid({ Size = Vector3.new(0.6, 5, 0.6), Color = rgb(70, 75, 90), Material = Enum.Material.Metal })
		local head = solid({ Size = Vector3.new(3.2, 0.8, 0.8), Color = rgb(70, 75, 90), Material = Enum.Material.Metal })
		head.Anchored = false
		head.CFrame = weapon.CFrame * CFrame.new(0, -2.4, 0)
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = weapon, head
		w.Parent = weapon
		head.Parent = weapon
		local c
		c = RunService.RenderStepped:Connect(function()
			if not weapon.Parent or not handPart.Parent then
				c:Disconnect()
				return
			end
			weapon.CFrame = handPart.CFrame * CFrame.new(0, -2.2, 0)
		end)
	end
	local dir = flat(r.Position, dr.Position)
	leap(r, Vector3.new(dr.Position.X, r.Position.Y, dr.Position.Z) - dir * 3.2, 10, 0.42, dir)
	ps:to("slashDown", 0.05)
	task.wait(0.04)
	el.hit(H.center(d), big and 2 or 1.6)
	ring(feet(d) + Vector3.new(0, 0.3, 0), el.color, big and 34 or 26, 0.5)
	E.earth.hit(feet(d) + Vector3.new(0, 0.6, 0), 0.6)
	H.shake(1.3, 0.35)
	knock(dr, r.Position, 2.5)
	task.wait(0.35)
	if weapon then
		weapon:Destroy()
	end
	goHome(r, home, 0.35)
	ps:release()
end

-- lunge with jaws closing on the target (Shark Bite)
M.bite = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("run", 0.08)
	dash(r, dr, 3.2, 0.16, el.color).Completed:Wait()
	ps:to("bite", 0.06)
	local pos = H.center(d)
	local look = CFrame.lookAt(pos, r.Position)
	local jaws = {}
	for i, side in { 1, -1 } do
		for t = -2, 2 do
			local tooth = H.neon({ Size = Vector3.new(0.5, 1.4, 0.5), Color = i == 1 and Color3.new(1, 1, 1) or rgb(220, 240, 255), Transparency = 0.1 })
			tooth.CFrame = look * CFrame.new(t * 0.9, side * 4, -0.5) * A(side == 1 and 180 or 0, 0, 0)
			table.insert(jaws, { tooth, side, t })
		end
	end
	for _, j in jaws do
		tween(j[1], 0.1, { CFrame = look * CFrame.new(j[3] * 0.9, j[2] * 0.6, -0.5) * A(j[2] == 1 and 180 or 0, 0, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end
	task.wait(0.1)
	el.hit(pos, big and 1.6 or 1.25)
	Sound.sfx("slash", 0.7, 0.8)
	knock(dr, r.Position, 2)
	for _, j in jaws do
		fade(j[1], 0.25)
	end
	task.wait(0.25)
	goHome(r, home)
	ps:release()
end

-- charge a crackling hand, run in on a line of sparks, thrust (Lightning Blade / Black Spark)
M.chidori = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("chidori", 0.12)
	Sound.sfx("power", 1.6, 0.8)
	local t0 = os.clock()
	while os.clock() - t0 < 0.6 do
		local hp = hand(a)
		for _ = 1, 2 do
			bolt(hp, hp + Vector3.new(rand(-1, 1), rand(-1, 1), rand(-1, 1)).Unit * rand(1.5, 3), el.color, 0.12, 0.06)
		end
		task.wait(0.05)
	end
	local at = Instance.new("Attachment")
	at.Parent = a:FindFirstChild("RightHand") or r
	local tr = el.trail(at)
	dash(r, dr, 2.6, 0.2, el.color).Completed:Wait()
	ps:to("punchR", 0.04)
	task.wait(0.03)
	local pos = H.center(d)
	el.hit(pos, big and 1.9 or 1.5)
	for _ = 1, 6 do
		bolt(pos, pos + flat(r.Position, pos) * rand(6, 12) + Vector3.new(rand(-3, 3), rand(-2, 3), rand(-3, 3)), el.color, 0.25, 0.2)
	end
	knock(dr, r.Position, 3.5)
	if tr then
		tr.Enabled = false
	end
	task.wait(0.3)
	at:Destroy()
	goHome(r, home)
	ps:release()
end

-- point a finger, a thin line of power shoots out (Star Finger)
M.finger = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("finger", 0.1)
	task.wait(0.15)
	local from, to = hand(a), H.center(d)
	local len = (to - from).Magnitude
	local line = H.neon({ Size = Vector3.new(0.3, 0.3, 0.1), CFrame = CFrame.lookAt(from, to), Color = el.color })
	tween(line, 0.09, { Size = Vector3.new(0.3, 0.3, len), CFrame = CFrame.lookAt((from + to) / 2, to) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
	el.hit(to, big and 1.5 or 1.1)
	knock(H.root(d), from, 2)
	tween(line, 0.2, { Size = Vector3.new(0.05, 0.05, len), Transparency = 1 })
	Debris:AddItem(line, 0.25)
	task.wait(0.3)
	ps:release()
end

-- see-through clones rush in from different sides, then the real one finishes
M.clones = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("cast", 0.1)
	Sound.sfx("power", 1.3, 0.6)
	local clones = {}
	local n = big and 4 or 3
	for i = 1, n do
		local g = ghost(a, el.color, 0.35)
		if g then
			local gr = g:FindFirstChild("HumanoidRootPart") :: BasePart?
			if gr then
				local side = r.CFrame.RightVector * ((i % 2 == 0) and 1 or -1) * (3 + i)
				gr.CFrame = r.CFrame + side
				poof(gr.Position, el.color)
				table.insert(clones, { g = g, r = gr, k = i })
			end
		end
	end
	task.wait(0.2)
	for _, c in clones do
		task.spawn(function()
			task.wait(c.k * 0.11)
			local ang = (c.k / n) * math.pi * 2
			local spot = Vector3.new(dr.Position.X + math.cos(ang) * 3.2, c.r.Position.Y, dr.Position.Z + math.sin(ang) * 3.2)
			afterimage(c.r, el.color)
			tween(c.r, 0.14, { CFrame = CFrame.lookAt(spot, Vector3.new(dr.Position.X, spot.Y, dr.Position.Z)) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
			el.hit(H.center(d) + Vector3.new(math.cos(ang), rand(0, 1.5), math.sin(ang)), 0.7)
			knock(dr, spot, 0.8)
			task.wait(0.12)
			poof(c.r.Position, el.color)
			c.g:Destroy()
		end)
	end
	task.wait(n * 0.11 + 0.3)
	ps:to("run", 0.06)
	dash(r, dr, 3.4, 0.15, el.color).Completed:Wait()
	ps:to("punchR", 0.05)
	task.wait(0.04)
	el.hit(H.center(d), big and 1.7 or 1.35)
	knock(dr, r.Position, 3.5)
	task.wait(0.25)
	goHome(r, home)
	ps:release()
end

-- a stand (glowing double) appears behind and unleashes a wall of fists
M.stand = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local ps = hold(a)
	ps:to("finger", 0.1)
	local g = ghost(a, el.color, 0.25)
	local gr = g and g:FindFirstChild("HumanoidRootPart") :: BasePart?
	local dir = flat(r.Position, dr.Position)
	if gr then
		gr.CFrame = r.CFrame - dir * 1.5 + Vector3.new(0, 1.2, 0)
		poof(gr.Position, el.color)
		tween(gr, 0.25, { CFrame = CFrame.lookAt(dr.Position - dir * 4 + Vector3.new(0, 1.2, 0), dr.Position + Vector3.new(0, 1.2, 0)) }, Enum.EasingStyle.Back)
	end
	Sound.sfx("power", 0.8, 0.8)
	task.wait(0.3)
	local from = gr and gr.Position or r.Position
	local n = big and 22 or 16
	for i = 1, n do
		local to = H.center(d) + Vector3.new(rand(-1.6, 1.6), rand(-1, 2), 0)
		local st = from + Vector3.new(rand(-1.5, 1.5), rand(-0.5, 1.5), rand(-1.5, 1.5))
		local arm = H.neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, 0.9, 0.9), CFrame = CFrame.lookAt(st, to) * A(0, 90, 0), Color = el.color, Transparency = 0.3 })
		local fist = H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.3, Position = st, Color = Color3.new(1, 1, 1), Transparency = 0.2 })
		local len = (to - st).Magnitude
		tween(arm, 0.06, { Size = Vector3.new(len, 0.9, 0.9), CFrame = CFrame.lookAt((st + to) / 2, to) * A(0, 90, 0), Transparency = 0.6 })
		tween(fist, 0.06, { Position = to })
		fade(arm, 0.12)
		fade(fist, 0.12)
		if i % 2 == 0 then
			el.hit(to, 0.35)
		end
		if i % 4 == 0 then
			knock(dr, from, 0.4)
		end
		task.wait(0.04)
	end
	task.wait(0.08)
	el.hit(H.center(d), big and 1.9 or 1.5)
	knock(dr, from, 5, 2)
	H.shake(1.2, 0.3)
	task.wait(0.3)
	if g then
		poof(gr and gr.Position or r.Position, el.color)
		g:Destroy()
	end
	ps:release()
end

-- stretching arms machine-gun the target (Stretch Gatling)
M.gatling = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local ps = hold(a)
	local skin = (a:FindFirstChild("RightHand") :: BasePart?) and (a:FindFirstChild("RightHand") :: BasePart).Color or rgb(240, 200, 160)
	local n = big and 20 or 14
	for i = 1, n do
		ps:to(i % 2 == 0 and "punchR" or "punchL", 0.03)
		local st = hand(a, i % 2 == 1) + Vector3.new(rand(-1, 1), rand(-0.5, 1), rand(-1, 1))
		local to = H.center(d) + Vector3.new(rand(-1.8, 1.8), rand(-1, 2), 0)
		local len = (to - st).Magnitude
		local arm = solid({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(len, 0.55, 0.55), CFrame = CFrame.lookAt((st + to) / 2, to) * A(0, 90, 0), Color = skin })
		local fist = solid({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.2, Position = to, Color = skin })
		Debris:AddItem(arm, 0.06)
		Debris:AddItem(fist, 0.06)
		if i % 2 == 0 then
			el.hit(to, 0.35)
		end
		if i % 5 == 0 then
			knock(dr, r.Position, 0.4)
		end
		task.wait(0.045)
	end
	el.hit(H.center(d), big and 1.6 or 1.25)
	knock(dr, r.Position, 3.5)
	task.wait(0.3)
	ps:release()
end

-- claw marks (three parallel tears), dashing around the target
M.claws = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	local sets = big and 4 or 3
	for i = 1, sets do
		local ang = (i / sets) * math.pi * 2 + rand(-0.3, 0.3)
		local spot = Vector3.new(dr.Position.X + math.cos(ang) * 3.4, r.Position.Y, dr.Position.Z + math.sin(ang) * 3.4)
		ps:to("run", 0.05)
		afterimage(r, el.color)
		tween(r, 0.1, { CFrame = CFrame.lookAt(spot, Vector3.new(dr.Position.X, spot.Y, dr.Position.Z)) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
		ps:to(i % 2 == 0 and "slashDown" or "punchL", 0.05)
		local pos = H.center(d)
		local tilt = rand(-50, 50)
		for k = -1, 1 do
			local base = CFrame.lookAt(pos, spot) * A(0, 0, tilt) * CFrame.new(0, k * 0.7, -0.6)
			local c = H.neon({ Size = Vector3.new(0.2, 0.2, 0.2), CFrame = base * CFrame.new(-3, 0, 0), Color = k == 0 and Color3.new(1, 1, 1) or el.color })
			tween(c, 0.08, { Size = Vector3.new(6, 0.22, 0.22), CFrame = base })
			task.delay(0.1, function()
				tween(c, 0.25, { Transparency = 1, Size = Vector3.new(7, 0.05, 0.05) })
			end)
			Debris:AddItem(c, 0.4)
		end
		Sound.sfx("slash", rand(1.1, 1.4), 0.7)
		el.hit(pos, 0.7)
		knock(dr, spot, 0.8)
		task.wait(0.1)
	end
	el.hit(H.center(d), big and 1.5 or 1.15)
	task.wait(0.2)
	goHome(r, home)
	ps:release()
end

-- ice spikes erupt in a line from the user to the target (no running in)
M.spikes = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("palmsDown", 0.12)
	local from, to = feet(a), feet(d)
	local dir = flat(from, to)
	local dist = (to - from).Magnitude
	local steps = 7
	local made = {}
	for i = 1, steps do
		local p = from + dir * (dist * i / (steps + 1)) + Vector3.new(0, 0, 0)
		local side = dir:Cross(Vector3.yAxis) * rand(-1, 1)
		table.insert(made, shard(p + side, 1.5 + i * 0.35, A(rand(-15, 15), 0, rand(-15, 15))))
		burst(p, ICE_C, 5, { Size = NumberSequence.new(0.4, 0), Speed = NumberRange.new(6, 12), Lifetime = NumberRange.new(0.2, 0.4) })
		task.wait(0.04)
	end
	for i = 1, big and 7 or 5 do
		local ang = i / (big and 7 or 5) * math.pi * 2
		table.insert(made, shard(to + Vector3.new(math.cos(ang) * 1.6, 0, math.sin(ang) * 1.6), 5.5, A(math.cos(ang) * 25, 0, -math.sin(ang) * 25)))
	end
	el.hit(H.center(d), big and 1.7 or 1.3)
	knock(H.root(d), from, 1, 3)
	task.wait(0.45)
	for _, s in made do
		tween(s, 0.25, { Transparency = 1, Size = s.Size * 0.5 })
		Debris:AddItem(s, 0.3)
	end
	E.ice.hit(H.center(d), 0.7)
	ps:release()
end

-- slash variants -----------------------------------------------------------
local function slashBase(a: Model, d: Model, el: Elem, big: boolean, rolls: { number }, gap: number?)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("slashUp", 0.1)
	dash(r, dr, gap or 3.2, 0.18, el.color).Completed:Wait()
	for i, roll in rolls do
		ps:to(i % 2 == 1 and "slashDown" or "slashUp", 0.05)
		arc(el, H.center(d), r.Position, roll, big and 15 or 12, 1.6)
		el.hit(H.center(d), (big and 1.15 or 0.9) * (i == #rolls and 1.2 or 0.7))
		knock(dr, r.Position, i == #rolls and 3 or 0.8)
		task.wait(0.12)
	end
	task.wait(0.15)
	goHome(r, home)
	ps:release()
end

M.slash = function(a, d, el, big, o)
	slashBase(a, d, el, big, big and { rand(30, 60), rand(-60, -30) } or { rand(-50, 50) })
end
M.cross = function(a, d, el, big, o)
	slashBase(a, d, el, big, { 45, -45, 0 })
end

-- three blades at once: one big triple cut
M.triple = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("slashUp", 0.1)
	dash(r, dr, 3, 0.18, el.color).Completed:Wait()
	ps:to("slashDown", 0.05)
	for _, roll in { 0, 55, -55 } do
		arc(el, H.center(d), r.Position, roll, big and 16 or 13, 1.4, roll == 0 and Color3.new(1, 1, 1) or el.color)
	end
	el.hit(H.center(d), big and 1.7 or 1.35)
	knock(dr, r.Position, 3.5)
	task.wait(0.3)
	goHome(r, home)
	ps:release()
end

-- circle the target leaving burning arcs, finish with a pillar (Sunflare Dance)
M.dance = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("slashUp", 0.08)
	dash(r, dr, 3.6, 0.16, el.color).Completed:Wait()
	local c0 = Vector3.new(dr.Position.X, r.Position.Y, dr.Position.Z)
	local start = math.atan2(r.Position.Z - c0.Z, r.Position.X - c0.X)
	local t0, T = os.clock(), 0.7
	local cuts = 0
	local at = Instance.new("Attachment")
	at.Parent = r
	local tr = el.trail(at)
	while os.clock() - t0 < T do
		local k = (os.clock() - t0) / T
		local ang = start + k * math.pi * 2 * 1.5
		local p = c0 + Vector3.new(math.cos(ang), 0, math.sin(ang)) * 3.6
		r.CFrame = CFrame.lookAt(p, c0)
		if k > cuts / 5 then
			cuts += 1
			ps:to(cuts % 2 == 0 and "slashDown" or "slashUp", 0.05)
			arc(el, H.center(d), p, rand(-70, 70), 11, 1.4)
			el.hit(H.center(d), 0.5)
		end
		task.wait()
	end
	if tr then
		tr.Enabled = false
	end
	local pil = H.neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 6, 6), CFrame = CFrame.new(feet(d)) * A(0, 0, 90), Color = el.color, Transparency = 0.2 })
	tween(pil, 0.4, { Size = Vector3.new(40, 2, 2), CFrame = CFrame.new(feet(d) + Vector3.new(0, 20, 0)) * A(0, 0, 90), Transparency = 1 })
	Debris:AddItem(pil, 0.45)
	el.hit(H.center(d), big and 1.9 or 1.5)
	knock(dr, r.Position, 2, 4)
	task.wait(0.3)
	at:Destroy()
	goHome(r, home)
	ps:release()
end

-- front flip carrying a rolling wheel of the element (Water Wheel)
M.wheel = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("flip", 0.1)
	local dir = flat(r.Position, dr.Position)
	local goal = Vector3.new(dr.Position.X, r.Position.Y, dr.Position.Z) - dir * 3.4
	local from = r.Position
	local w = H.neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 8, 8), Color = el.color, Transparency = 0.35 })
	local at = Instance.new("Attachment")
	at.Parent = w
	local tr = el.trail(at)
	local t0, T = os.clock(), 0.45
	while true do
		local k = math.min(1, (os.clock() - t0) / T)
		local p = from:Lerp(goal, k) + Vector3.new(0, 4 * 4 * k * (1 - k), 0)
		local look = CFrame.lookAt(p, p + dir)
		r.CFrame = look * CFrame.Angles(-k * math.pi * 2, 0, 0)
		w.CFrame = look * A(0, 90, 0) * CFrame.Angles(k * 12, 0, 0)
		if k >= 1 then
			break
		end
		task.wait()
	end
	r.CFrame = CFrame.lookAt(goal, goal + dir)
	ps:to("slashDown", 0.05)
	if tr then
		tr.Enabled = false
	end
	tween(w, 0.2, { Size = Vector3.new(0.2, 14, 14), Transparency = 1 })
	Debris:AddItem(w, 0.25)
	arc(el, H.center(d), r.Position, 90, 14, 1.6)
	el.hit(H.center(d), big and 1.8 or 1.4)
	knock(dr, r.Position, 3)
	task.wait(0.3)
	goHome(r, home)
	ps:release()
end

-- a spinning saw ring on the blade, dragged through the target
M.saw = function(a, d, el, big, o)
	local r, dr = H.root(a), H.root(d)
	local home = r.CFrame
	local ps = hold(a)
	ps:to("slashUp", 0.1)
	local sawRing = {}
	for i = 1, 12 do
		sawRing[i] = H.neon({ Size = Vector3.new(0.3, 0.9, 0.9), Color = i % 2 == 0 and Color3.new(1, 1, 1) or el.color })
	end
	local spin = 0
	local handPart = a:FindFirstChild("RightHand") :: BasePart?
	local c = RunService.RenderStepped:Connect(function(dt)
		spin += dt * 20
		local cen = (handPart and handPart.CFrame or r.CFrame) * CFrame.new(0, -2, 0)
		for i, t in sawRing do
			local ang = spin + i / 12 * math.pi * 2
			t.CFrame = cen * CFrame.Angles(ang, 0, 0) * CFrame.new(0, 1.8, 0) * A(45, 0, 0)
		end
	end)
	Sound.sfx("slash", 0.6, 0.8)
	dash(r, dr, 2.4, 0.2, el.color).Completed:Wait()
	for i = 1, big and 4 or 3 do
		ps:to(i % 2 == 1 and "slashDown" or "slashUp", 0.06)
		arc(el, H.center(d), r.Position, rand(-30, 30), 10, 1.2, Color3.new(1, 1, 1))
		el.hit(H.center(d), 0.7)
		knock(dr, r.Position, 0.7)
		task.wait(0.1)
	end
	c:Disconnect()
	for _, t in sawRing do
		fade(t, 0.15)
	end
	el.hit(H.center(d), big and 1.6 or 1.3)
	knock(dr, r.Position, 3)
	task.wait(0.25)
	goHome(r, home)
	ps:release()
end

-- a whip (vine or water) unrolls along a curve and cracks on the target
M.whip = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("throwBack", 0.12)
	task.wait(0.15)
	ps:to("throwFwd", 0.08)
	local from, to = hand(a), H.center(d)
	local side = (to - from):Cross(Vector3.yAxis).Unit * rand(3, 5) * (math.random() < 0.5 and 1 or -1)
	local mid = (from + to) / 2 + side + Vector3.new(0, 3, 0)
	local segs = {}
	local N = 14
	local mat = el == E.water and Enum.Material.Glass or Enum.Material.Grass
	local col = el == E.water and rgb(110, 190, 255) or rgb(70, 140, 50)
	for i = 1, N do
		segs[i] = solid({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 0.5, 0.5), Color = col, Material = mat, Transparency = el == E.water and 0.25 or 0 })
	end
	local function pt(k)
		return from:Lerp(mid, k):Lerp(mid:Lerp(to, k), k)
	end
	local t0, T = os.clock(), 0.2
	while true do
		local reach = math.min(1, (os.clock() - t0) / T)
		for i = 1, N do
			local k0, k1 = (i - 1) / N * reach, i / N * reach
			local p0, p1 = pt(k0), pt(k1)
			local len = math.max(0.1, (p1 - p0).Magnitude)
			segs[i].Size = Vector3.new(len + 0.1, 0.55 - i * 0.02, 0.55 - i * 0.02)
			segs[i].CFrame = CFrame.lookAt((p0 + p1) / 2, p1) * A(0, 90, 0)
		end
		if reach >= 1 then
			break
		end
		task.wait()
	end
	el.hit(to, big and 1.5 or 1.15)
	knock(H.root(d), from, 2.5)
	Sound.sfx("slash", 1.5, 0.9)
	for _, s in segs do
		fade(s, 0.25)
	end
	task.wait(0.3)
	ps:release()
end

-- projectiles ----------------------------------------------------------------
-- push a palm forward and fire the element's projectile body
M.shot = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("windup", 0.1)
	local from = hand(a)
	burst(from, el.color, 16, { Speed = NumberRange.new(-10, -6), Size = NumberSequence.new(0.6, 0), Lifetime = NumberRange.new(0.15, 0.3) })
	task.wait(0.18)
	ps:to(o.cast and "cast" or "castOne", 0.06)
	Sound.sfx("blast", rand(0.9, 1.1), 0.8)
	launch(el, big and 2.6 or 2, hand(a), H.center(d), 0.32, o.arc or 0.5, nil, o.spin)
	el.hit(H.center(d), big and 1.6 or 1.25)
	knock(H.root(d), H.center(a), 2.5)
	task.wait(0.2)
	ps:release()
end

-- a comet thrown high that falls on the target (Blazing Star)
M.comet = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("throwBack", 0.12)
	local hp = hand(a)
	local b = el.body(big and 2.4 or 1.8)
	b.CFrame = CFrame.new(hp)
	tween(b, 0.3, { Size = b.Size * 1.3 })
	task.wait(0.3)
	b:Destroy()
	ps:to("throwFwd", 0.06)
	Sound.sfx("blast", 0.9, 0.9)
	local to = H.center(d)
	launch(el, big and 2.6 or 2.1, hp, to, 0.5, 14, nil, 8)
	el.hit(to, big and 2 or 1.5)
	ring(feet(d) + Vector3.new(0, 0.3, 0), el.color, 26, 0.45)
	knock(H.root(d), H.center(a), 3)
	task.wait(0.2)
	ps:release()
end

-- rip a boulder from the ground and hurl it (Boulder Toss); sand users press sand into a boulder
M.boulder = function(a, d, el, big, o)
	local ps = hold(a)
	local r = H.root(a)
	ps:to("raise", 0.15)
	local dir = flat(r.Position, H.center(d))
	local spot = feet(a) + dir * 3
	local size = big and 5 or 4
	local rock = el.body(size)
	rock.CFrame = CFrame.new(spot - Vector3.new(0, size, 0))
	local at = Instance.new("Attachment")
	at.Parent = rock
	local tr = el.trail(at)
	el.hit(spot, 0.6)
	tween(rock, 0.45, { CFrame = CFrame.new(r.Position + Vector3.new(0, 5, 0) + dir * 1) * A(30, 40, 0) }, Enum.EasingStyle.Back).Completed:Wait()
	if tr then
		tr.Enabled = false
	end
	ps:to("throwFwd", 0.08)
	local from = rock.Position
	rock:Destroy()
	Sound.sfx("blast", 0.7, 0.9)
	launch(el, size, from, H.center(d), 0.4, 4, nil, 6)
	el.hit(H.center(d), big and 2 or 1.6)
	chunks(H.center(d), el == E.sand and rgb(205, 170, 110) or ROCK_C, el == E.sand and Enum.Material.Sandstone or Enum.Material.Slate, 10, 1.4, 28)
	knock(H.root(d), H.center(a), 3.5)
	H.shake(1.1, 0.3)
	task.wait(0.2)
	ps:release()
end

-- crystals (or sand spikes) burst out of the ground toward the target (Crystal Shard)
M.erupt = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("stomp", 0.12)
	task.wait(0.15)
	ps:to("stomped", 0.05)
	H.shake(0.5, 0.2)
	local from, to = feet(a), feet(d)
	local dir = flat(from, to)
	local dist = (to - from).Magnitude
	local sand = el == E.sand
	local made = {}
	for i = 1, 6 do
		local p = from + dir * (dist * i / 7)
		local h = 1.4 + i * 0.4
		local s = solid({ Size = Vector3.new(h * 0.45, h, h * 0.45), CFrame = CFrame.new(p - Vector3.new(0, h, 0)) * A(rand(-20, 20), rand(0, 90), rand(-20, 20)),
			Color = sand and rgb(215, 180, 115) or rgb(200, 140, 255), Material = sand and Enum.Material.Sandstone or Enum.Material.Glass, Transparency = sand and 0 or 0.15, Reflectance = sand and 0 or 0.2 })
		tween(s, 0.1, { CFrame = s.CFrame + Vector3.new(0, h * 0.9, 0) }, Enum.EasingStyle.Back)
		table.insert(made, s)
		;(sand and E.sand or E.earth).hit(p + Vector3.new(0, 0.5, 0), 0.3)
		task.wait(0.05)
	end
	for i = 1, 6 do
		local ang = i / 6 * math.pi * 2
		local h = big and 6 or 5
		local p = to + Vector3.new(math.cos(ang) * 1.5, 0, math.sin(ang) * 1.5)
		local s = solid({ Size = Vector3.new(1.4, h, 1.4), CFrame = CFrame.new(p - Vector3.new(0, h, 0)) * A(math.cos(ang) * 25, 0, -math.sin(ang) * 25),
			Color = sand and rgb(215, 180, 115) or rgb(200, 140, 255), Material = sand and Enum.Material.Sandstone or Enum.Material.Glass, Transparency = sand and 0 or 0.15 })
		tween(s, 0.1, { CFrame = s.CFrame + Vector3.new(0, h * 0.95, 0) }, Enum.EasingStyle.Back)
		table.insert(made, s)
	end
	el.hit(H.center(d), big and 1.7 or 1.3)
	knock(H.root(d), from, 1, 4)
	task.wait(0.5)
	for _, s in made do
		tween(s, 0.3, { CFrame = s.CFrame - Vector3.new(0, 4, 0), Transparency = 1 })
		Debris:AddItem(s, 0.35)
	end
	ps:release()
end

-- a dark ring crawls along the ground and erupts under the target (Cursed Pulse)
M.groundwave = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("palmsDown", 0.12)
	task.wait(0.12)
	local from, to = feet(a), feet(d)
	local ringP = H.neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 3, 3), CFrame = CFrame.new(from + Vector3.new(0, 0.2, 0)) * A(0, 0, 90), Color = el.color, Transparency = 0.2 })
	local at = Instance.new("Attachment")
	at.Parent = ringP
	local tr = el.trail(at)
	tween(ringP, 0.4, { CFrame = CFrame.new(to + Vector3.new(0, 0.2, 0)) * A(0, 0, 90), Size = Vector3.new(0.2, 7, 7) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
	if tr then
		tr.Enabled = false
	end
	fade(ringP, 0.3)
	local col = solid({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 5, 5), CFrame = CFrame.new(to) * A(0, 0, 90), Color = rgb(20, 5, 30), Transparency = 0.2 })
	tween(col, 0.25, { Size = Vector3.new(14, 4, 4), CFrame = CFrame.new(to + Vector3.new(0, 7, 0)) * A(0, 0, 90) })
	task.delay(0.25, function()
		tween(col, 0.25, { Transparency = 1 })
	end)
	Debris:AddItem(col, 0.55)
	el.hit(H.center(d), big and 1.6 or 1.25)
	knock(H.root(d), from, 1, 3)
	task.wait(0.25)
	ps:release()
end

-- a spinning wind shuriken on a curved path (Gale Shuriken)
M.shuriken = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("throwBack", 0.1)
	task.wait(0.15)
	ps:to("throwFwd", 0.06)
	local from, to = hand(a), H.center(d)
	local sz = big and 3.6 or 2.8
	local hub = H.neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 0.8, 0.8), Color = Color3.new(1, 1, 1) })
	local blades = {}
	for i = 1, 4 do
		blades[i] = H.neon({ Size = Vector3.new(0.12, sz, 0.6), Color = i % 2 == 0 and el.color or Color3.new(1, 1, 1), Transparency = 0.1 })
	end
	local at = Instance.new("Attachment")
	at.Parent = hub
	local tr = el.trail(at)
	local side = (to - from):Cross(Vector3.yAxis).Unit * 5
	local mid = (from + to) / 2 + side
	local t0, T, spin = os.clock(), 0.42, 0
	while true do
		local dt = task.wait()
		local k = math.min(1, (os.clock() - t0) / T)
		spin += dt * 30
		local p = from:Lerp(mid, k):Lerp(mid:Lerp(to, k), k)
		local c = CFrame.new(p) * CFrame.Angles(0, spin, 0)
		hub.CFrame = c * A(0, 0, 90)
		for i, b in blades do
			b.CFrame = c * CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, 0, -sz / 2) * A(90, 0, 0)
		end
		if k >= 1 then
			break
		end
	end
	if tr then
		tr.Enabled = false
	end
	hub:Destroy()
	for _, b in blades do
		b:Destroy()
	end
	el.hit(to, big and 1.5 or 1.15)
	arc(el, to, from, rand(-30, 30), 9, 1)
	knock(H.root(d), from, 2.5)
	task.wait(0.2)
	ps:release()
end

-- several small seeds in quick succession (Seed Shot)
M.volley = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("castOne", 0.1)
	task.wait(0.1)
	local n = big and 6 or 4
	for i = 1, n do
		task.spawn(function()
			launch(el, 0.8, hand(a), H.center(d) + Vector3.new(rand(-1, 1), rand(-0.5, 1.2), 0), 0.22, rand(-0.5, 1.5))
			el.hit(H.center(d) + Vector3.new(rand(-1, 1), rand(0, 1), 0), 0.5)
		end)
		Sound.sfx("blast", rand(1.4, 1.7), 0.4)
		task.wait(0.08)
	end
	task.wait(0.25)
	el.hit(H.center(d), big and 1.3 or 1)
	knock(H.root(d), H.center(a), 2)
	task.wait(0.15)
	ps:release()
end

-- tendrils grab the target and pull its life back to the user (Soul Drain)
M.drain = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("cast", 0.12)
	task.wait(0.12)
	local from, to = hand(a), H.center(d)
	for i = 1, 4 do
		local side = (to - from):Cross(Vector3.yAxis).Unit * rand(-3, 3) + Vector3.new(0, rand(-1, 2), 0)
		local mid = (from + to) / 2 + side
		local prev = from
		for k = 1, 10 do
			local t = k / 10
			local p = from:Lerp(mid, t):Lerp(mid:Lerp(to, t), t)
			local s = solid({ Size = Vector3.new(0.3, 0.3, (p - prev).Magnitude + 0.1), CFrame = CFrame.lookAt((prev + p) / 2, p), Color = k % 2 == 0 and rgb(20, 5, 30) or el.color, Material = Enum.Material.Neon })
			fade(s, 0.6)
			prev = p
		end
		task.wait(0.04)
	end
	el.hit(to, big and 1.4 or 1.1)
	knock(H.root(d), from, 1)
	-- wisps fly back into the user
	for _ = 1, 8 do
		local w = H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.6, Position = to + Vector3.new(rand(-1, 1), rand(-1, 1), rand(-1, 1)), Color = rgb(255, 120, 150) })
		tween(w, rand(0.35, 0.55), { Position = H.center(a), Size = Vector3.one * 0.2 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Debris:AddItem(w, 0.6)
	end
	task.wait(0.5)
	burst(H.center(a), rgb(255, 120, 150), 18, { Speed = NumberRange.new(3, 8), Lifetime = NumberRange.new(0.4, 0.7), Acceleration = Vector3.new(0, 10, 0) })
	Sound.sfx("heal", 0.8, 0.5)
	ps:release()
end

-- an orb that weaves left and right before hitting (Guided Spirit Orb)
M.homing = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("cast", 0.12)
	burst(hand(a), el.color, 20, { Speed = NumberRange.new(-10, -6), Size = NumberSequence.new(0.7, 0), Lifetime = NumberRange.new(0.2, 0.3) })
	task.wait(0.25)
	local from, to = hand(a), H.center(d)
	local side = (to - from):Cross(Vector3.yAxis).Unit
	launch(el, big and 2.4 or 2, from, from:Lerp(to, 0.5) + side * 6 + Vector3.new(0, 3, 0), 0.25, 0)
	launch(el, big and 2.4 or 2, from:Lerp(to, 0.5) + side * 6 + Vector3.new(0, 3, 0), to, 0.25, 0, -side * 4)
	el.hit(to, big and 1.6 or 1.3)
	knock(H.root(d), from, 3)
	task.wait(0.2)
	ps:release()
end

-- beams -------------------------------------------------------------------
M.beam = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to(o.chest and "raise" or "cast", 0.12)
	local from = o.chest and (H.center(a) + flat(H.center(a), H.center(d)) * 1.5 + Vector3.new(0, 1, 0)) or (hand(a):Lerp(hand(a, true), 0.5) + flat(H.center(a), H.center(d)) * 1)
	local to = H.center(d)
	-- charge
	local orb = el.body(0.4)
	orb.CFrame = CFrame.new(from)
	tween(orb, 0.45, { Size = Vector3.one * (big and 3.2 or 2.6) }, Enum.EasingStyle.Sine)
	local ca = H.anchorAt(from)
	local ce = H.emitter(ca, el.color, { Rate = 70, Speed = NumberRange.new(-14, -8), Size = NumberSequence.new(0.7, 0), Lifetime = NumberRange.new(0.2, 0.35) })
	Sound.sfx("power", 1.2, 0.7)
	task.wait(0.45)
	ce.Enabled = false
	if o.chest then
		ps:to("cast", 0.06)
	end
	Sound.sfx("blast", 0.85, 1)
	local len = (to - from).Magnitude
	local cf = CFrame.lookAt((from + to) / 2, to) * A(0, 90, 0)
	local w = big and 3.4 or 2.6
	local coreP = H.neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(len, 0.2, 0.2), CFrame = cf, Color = Color3.new(1, 1, 1) })
	local outer = H.neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(len, 0.4, 0.4), CFrame = cf, Color = el.color, Transparency = 0.35 })
	if el == E.water then
		outer.Material = Enum.Material.Glass
		outer.Transparency = 0.2
	end
	tween(coreP, 0.1, { Size = Vector3.new(len, w * 0.5, w * 0.5) })
	tween(outer, 0.1, { Size = Vector3.new(len, w, w) })
	-- element dressing along the beam
	local stops = {}
	for i = 1, math.floor(len / 4) do
		local p = from:Lerp(to, i / math.floor(len / 4 + 1))
		local at = H.anchorAt(p)
		local e = el.trail(at)
		if e then
			table.insert(stops, e)
		end
	end
	local t0 = os.clock()
	local hitN = 0
	while os.clock() - t0 < 0.55 do
		local k = (os.clock() - t0) / 0.55
		if o.spiral then
			local sp = H.neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, w * 1.6, w * 1.6), CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -len * ((k * 3) % 1)) * A(0, 90, 0), Color = Color3.new(1, 1, 1), Transparency = 0.5 })
			fade(sp, 0.15)
		end
		if el == E.lightning then
			bolt(from, to, el.color, 0.3, 0.06)
		end
		if o.prism then
			outer.Color = Color3.fromHSV((k * 2) % 1, 0.6, 1)
		end
		if k > hitN / 5 then
			hitN += 1
			el.hit(to + Vector3.new(rand(-1.5, 1.5), rand(-1.5, 1.5), 0), 0.6)
		end
		task.wait(0.05)
	end
	for _, e in stops do
		e.Enabled = false
	end
	tween(coreP, 0.22, { Size = Vector3.new(len, 0.05, 0.05), Transparency = 1 })
	tween(outer, 0.22, { Size = Vector3.new(len, 0.05, 0.05), Transparency = 1 })
	tween(orb, 0.22, { Size = Vector3.one * 0.1, Transparency = 1 })
	Debris:AddItem(coreP, 0.25)
	Debris:AddItem(outer, 0.25)
	Debris:AddItem(orb, 0.25)
	el.hit(to, big and 2.1 or 1.7)
	knock(H.root(d), from, 4)
	H.shake(1.1, 0.35)
	task.wait(0.25)
	ps:release()
end

-- two-handed charged wave cannon: hands cupped at the hip, long charge, then a thick wave pushed out with both palms
local CUP_HIP = { UpperTorso = A(8, 55, 0), RightUpperArm = A(-30, 0, 12), RightLowerArm = A(75, 0, 0), LeftUpperArm = A(35, 0, 55), LeftLowerArm = A(70, 0, 0),
	RightUpperLeg = A(-20, 0, 18), RightLowerLeg = A(-15, 0, 0), LeftUpperLeg = A(40, 0, -12), LeftLowerLeg = A(-40, 0, 0) }
local CUP_HIP2 = { UpperTorso = A(14, 62, 0), RightUpperArm = A(-38, 0, 14), RightLowerArm = A(85, 0, 0), LeftUpperArm = A(28, 0, 62), LeftLowerArm = A(80, 0, 0),
	RightUpperLeg = A(-24, 0, 20), RightLowerLeg = A(-18, 0, 0), LeftUpperLeg = A(48, 0, -14), LeftLowerLeg = A(-48, 0, 0) }
local PUSH_OUT = { UpperTorso = A(6, -12, 0), RightUpperArm = A(88, 0, 6), RightLowerArm = A(4, 0, 0), LeftUpperArm = A(88, 0, -6), LeftLowerArm = A(4, 0, 0),
	RightUpperLeg = A(-28, 0, 10), RightLowerLeg = A(-6, 0, 0), LeftUpperLeg = A(42, 0, -8), LeftLowerLeg = A(-42, 0, 0) }

M.wavecannon = function(a, d, el, big, o)
	local ps = hold(a)
	local water = el == E.water
	local lite = rgb(225, 245, 255)
	local function cupPos()
		return hand(a):Lerp(hand(a, true), 0.5)
	end
	ps:to(CUP_HIP, 0.35)
	task.wait(0.2)
	-- CHARGE: an orb grows between the cupped hands while energy (or water) is pulled in
	local orb = el.body(0.3)
	orb.CFrame = CFrame.new(cupPos())
	if water then
		orb.Material = Enum.Material.Glass
		orb.Transparency = 0.15
	end
	local inner = H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.2, CFrame = orb.CFrame, Color = lite })
	local ga = H.anchorAt(feet(a) + Vector3.new(0, 0.2, 0))
	local suck = H.emitter(ga, el.color, { Rate = 0 })
	local ca = H.anchorAt(cupPos())
	local pull = H.emitter(ca, water and rgb(150, 210, 255) or el.color, { Rate = 90, LightEmission = water and 0.4 or 1, Speed = NumberRange.new(-16, -9), Size = NumberSequence.new(0.6, 0), Lifetime = NumberRange.new(0.25, 0.4), Drag = 0 })
	local aura = H.emitter(ga, el.color, { Rate = 35, LightEmission = 0.6, Speed = NumberRange.new(6, 12), Size = NumberSequence.new(1.2, 0), Lifetime = NumberRange.new(0.4, 0.7), EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(25, 25), Drag = 1 })
	local lt = Instance.new("PointLight")
	lt.Color = el.color
	lt.Range = 8
	lt.Brightness = 0.5
	lt.Parent = inner
	Sound.sfx("power", 0.8, 0.8)
	local charge = big and 1.25 or 1.05
	local t0 = os.clock()
	local lastRing = 0
	local swapped = false
	while os.clock() - t0 < charge do
		local k = (os.clock() - t0) / charge
		local at = cupPos()
		local sz = 0.4 + k * (big and 2.6 or 2.1) + math.sin(os.clock() * 30) * 0.12 * k
		orb.Size = Vector3.one * sz
		orb.CFrame = CFrame.new(at) * CFrame.Angles(os.clock() * 6, os.clock() * 4, 0)
		inner.Size = Vector3.one * sz * 0.55
		inner.CFrame = CFrame.new(at)
		ca.WorldPosition = at
		lt.Brightness = 0.5 + k * 2
		lt.Range = 8 + k * 10
		if not swapped and k > 0.55 then
			swapped = true
			ps:to(CUP_HIP2, 0.4) -- sink deeper into the stance as it builds
			Sound.sfx("power", 1.15, 0.9)
		end
		if os.clock() - lastRing > 0.22 then
			lastRing = os.clock()
			-- swirling rings around the orb and ripples on the ground
			local r = ring(at, water and rgb(160, 215, 255) or el.color, sz * 2.4, 0.25, CFrame.Angles(math.random() * 6, math.random() * 6, 0), water and Enum.Material.Glass or nil)
			r.Transparency = 0.3
			ring(feet(a) + Vector3.new(0, 0.15, 0), water and rgb(170, 220, 255) or el.color, 6 + k * 8, 0.5, nil, water and Enum.Material.Glass or nil)
			H.shake(0.08 + k * 0.2, 0.15)
		end
		task.wait()
	end
	pull.Enabled = false
	aura.Enabled = false
	-- FIRE: push both palms forward
	ps:to(PUSH_OUT, 0.06)
	task.wait(0.05)
	local from = cupPos() + flat(H.center(a), H.center(d)) * 0.8
	local to = H.center(d)
	Sound.sfx("blast", 0.75, 1)
	H.shake(0.9, 0.3)
	light(from, el.color, 14, 0.4)
	local len = (to - from).Magnitude
	local dir = CFrame.lookAt(from, to)
	local cf = CFrame.lookAt((from + to) / 2, to) * A(0, 90, 0)
	local w = big and 4.2 or 3.4
	local coreP = H.neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 0.2, 0.2), CFrame = dir * CFrame.new(0, 0, -0.25) * A(0, 90, 0), Color = lite })
	local outer = H.neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 0.4, 0.4), CFrame = coreP.CFrame, Color = el.color, Transparency = 0.25 })
	if water then
		-- read as water, not light: blue core, thick glassy body, white foam on the outside
		coreP.Color = rgb(120, 200, 255)
		coreP.Transparency = 0.25
		outer.Material = Enum.Material.Glass
		outer.Color = rgb(40, 140, 240)
		outer.Transparency = 0.05
		local foamA = H.anchorAt(from)
		local foam = H.emitter(foamA, rgb(235, 248, 255), { Rate = 60, LightEmission = 0.1, Texture = "rbxasset://textures/particles/smoke_main.dds", Size = NumberSequence.new(1.6, 3.2), Speed = NumberRange.new(30, 45), Lifetime = NumberRange.new(0.25, 0.4), SpreadAngle = Vector2.new(12, 12), Transparency = NumberSequence.new(0.35, 1), Drag = 0 })
		foamA.WorldCFrame = CFrame.lookAt(from, to) * CFrame.Angles(math.rad(-90), 0, 0)
		task.delay(0.85, function()
			foam.Enabled = false
		end)
	end
	local head = el.body(w * 1.3)
	head.CFrame = CFrame.new(from)
	if water then
		head.Material = Enum.Material.Glass
		head.Transparency = 0.2
	end
	-- the wave travels out instead of appearing all at once
	local travel = 0.16
	tween(coreP, travel, { Size = Vector3.new(len, w * 0.45, w * 0.45), CFrame = cf })
	tween(outer, travel, { Size = Vector3.new(len, w, w), CFrame = cf })
	tween(head, travel, { CFrame = CFrame.new(to) })
	tween(orb, 0.15, { Size = Vector3.one * w * 1.4 })
	task.wait(travel)
	-- spray and swirl along the wave while it hits
	local stops = {}
	for i = 1, math.floor(len / 3.5) do
		local pp = from:Lerp(to, i / math.floor(len / 3.5 + 1))
		local att = H.anchorAt(pp)
		local e = el.trail(att)
		if e then
			e.Rate = e.Rate * 1.5
			table.insert(stops, e)
		end
	end
	local t1 = os.clock()
	local hitN = 0
	while os.clock() - t1 < 0.7 do
		local k = (os.clock() - t1) / 0.7
		local wob = 1 + math.sin(os.clock() * 40) * 0.06
		outer.Size = Vector3.new(len, w * wob, w * wob)
		local sp = H.neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.35, w * 1.5, w * 1.5), CFrame = dir * CFrame.new(0, 0, -len * ((k * 3.5) % 1)) * A(0, 90, 0), Color = water and rgb(200, 235, 255) or lite, Transparency = 0.45 })
		if water then
			sp.Material = Enum.Material.Glass
		end
		tween(sp, 0.18, { Size = Vector3.new(0.1, w * 2.2, w * 2.2), Transparency = 1 })
		Debris:AddItem(sp, 0.2)
		if k > hitN / 6 then
			hitN += 1
			el.hit(to + Vector3.new(rand(-1.5, 1.5), rand(-1.5, 1.5), rand(-1, 1)), 0.6)
		end
		task.wait(0.05)
	end
	for _, e in stops do
		e.Enabled = false
	end
	for _, pt in { coreP, outer, head, orb, inner } do
		tween(pt, 0.25, { Size = pt == outer and Vector3.new(len, 0.05, 0.05) or pt.Size * 0.1, Transparency = 1 })
		Debris:AddItem(pt, 0.3)
	end
	el.hit(to, big and 2.3 or 1.9)
	knock(H.root(d), from, 6, big and 3 or nil)
	H.shake(1.3, 0.4)
	task.wait(0.3)
	ps:release()
end

-- a jagged lightning spear thrown from the hand (Thunder Lance)
M.bolt = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("throwBack", 0.12)
	local t0 = os.clock()
	while os.clock() - t0 < 0.35 do
		local hp = hand(a)
		bolt(hp, hp + Vector3.new(rand(-1, 1), rand(0, 1), rand(-1, 1)).Unit * 2.5, el.color, 0.15, 0.06)
		task.wait(0.05)
	end
	ps:to("throwFwd", 0.05)
	local from, to = hand(a), H.center(d)
	Sound.sfx("blast", 1.3, 1)
	for _ = 1, big and 5 or 4 do
		bolt(from, to, el.color, big and 0.55 or 0.45, 0.1)
		task.wait(0.05)
	end
	el.hit(to, big and 1.8 or 1.4)
	knock(H.root(d), from, 3)
	task.wait(0.2)
	ps:release()
end

-- a storm cloud above the target and lightning from the sky (Heavenly Judgment)
M.skybolt = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("raise", 0.15)
	local top = H.center(d) + Vector3.new(0, 26, 0)
	local cloud = H.anchorAt(top)
	local ce = H.emitter(cloud, rgb(60, 60, 80), { Rate = 60, Texture = SMOKE, LightEmission = 0, Color = ColorSequence.new(rgb(70, 70, 90), rgb(30, 30, 45)), Size = NumberSequence.new(8, 14), Speed = NumberRange.new(2, 6), Lifetime = NumberRange.new(1, 1.6), SpreadAngle = Vector2.new(180, 20), Transparency = NumberSequence.new(0.2, 1) })
	for _ = 1, 4 do
		bolt(top + Vector3.new(rand(-6, 6), 0, rand(-6, 6)), top + Vector3.new(rand(-6, 6), rand(-2, 2), rand(-6, 6)), el.color, 0.3, 0.1)
		task.wait(0.1)
	end
	for i = 1, big and 4 or 3 do
		local to = H.center(d)
		bolt(top, to, el.color, 1.1, 0.18)
		bolt(top + Vector3.new(rand(-2, 2), 0, rand(-2, 2)), to, Color3.new(1, 1, 1), 0.5, 0.15)
		local col = H.neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(30, 4, 4), CFrame = CFrame.new(to + Vector3.new(0, 13, 0)) * A(0, 0, 90), Color = Color3.new(1, 1, 1), Transparency = 0.3 })
		tween(col, 0.2, { Size = Vector3.new(30, 0.5, 0.5), Transparency = 1 })
		Debris:AddItem(col, 0.25)
		el.hit(to, i == 1 and 1.2 or 0.8)
		knock(H.root(d), H.center(a), 0.8)
		task.wait(0.16)
	end
	ring(feet(d) + Vector3.new(0, 0.3, 0), el.color, 34, 0.5)
	el.hit(H.center(d), big and 2.2 or 1.8)
	H.shake(1.5, 0.4)
	ce.Enabled = false
	task.wait(0.3)
	ps:release()
end

-- a water torpedo with a fin that spirals in (Shark Dart)
M.torpedo = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("windup", 0.1)
	task.wait(0.15)
	ps:to("cast", 0.06)
	local from, to = hand(a), H.center(d)
	local body = solid({ Shape = Enum.PartType.Ball, Size = Vector3.new(2, 2, 5), Color = rgb(90, 170, 255), Material = Enum.Material.Glass, Transparency = 0.2 })
	local fin = solid({ Size = Vector3.new(0.3, 1.8, 1.4), Color = rgb(60, 120, 220), Material = Enum.Material.Glass, Transparency = 0.2 })
	local at = Instance.new("Attachment")
	at.Parent = body
	local tr = el.trail(at)
	local t0, T = os.clock(), 0.4
	while true do
		local k = math.min(1, (os.clock() - t0) / T)
		local p = from:Lerp(to, k) + (to - from):Cross(Vector3.yAxis).Unit * math.sin(k * math.pi * 3) * 1.2 * (1 - k)
		local c = CFrame.lookAt(p, to)
		body.CFrame = c
		fin.CFrame = c * CFrame.new(0, 1.3, 0.5) * A(-20, 0, 0)
		if k >= 1 then
			break
		end
		task.wait()
	end
	if tr then
		tr.Enabled = false
	end
	body:Destroy()
	fin:Destroy()
	el.hit(to, big and 2 or 1.6)
	knock(H.root(d), from, 4)
	task.wait(0.25)
	ps:release()
end

-- bursts -----------------------------------------------------------------
-- a dark dome swallows the target and collapses (Domain Collapse)
M.domain = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("raise", 0.15)
	local pos = H.center(d)
	local dome = solid({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2, Position = pos, Color = rgb(10, 0, 18), Transparency = 0.15 })
	local shell = H.neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2.2, Position = pos, Color = el.color, Transparency = 0.6 })
	Sound.sfx("power", 0.6, 1)
	tween(dome, 0.45, { Size = Vector3.one * 22 }, Enum.EasingStyle.Back)
	tween(shell, 0.45, { Size = Vector3.one * 22.5 }, Enum.EasingStyle.Back)
	task.wait(0.5)
	for _ = 1, 8 do
		bolt(pos + Vector3.new(rand(-1, 1), rand(-1, 1), rand(-1, 1)).Unit * 10, pos, rgb(200, 40, 70), 0.3, 0.25)
	end
	task.wait(0.15)
	tween(dome, 0.2, { Size = Vector3.one * 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	tween(shell, 0.2, { Size = Vector3.one * 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
	dome:Destroy()
	shell:Destroy()
	el.hit(pos, big and 2.4 or 2)
	ring(feet(d) + Vector3.new(0, 0.3, 0), el.color, 36, 0.55)
	H.shake(1.5, 0.45)
	knock(H.root(d), H.center(a), 2, 3)
	task.wait(0.3)
	ps:release()
end

-- a ring of the element closes around the target and erupts (Flame Wheel)
M.ringburst = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("cast", 0.12)
	local pos = feet(d) + Vector3.new(0, 0.5, 0)
	local ats = {}
	for i = 1, 10 do
		local at = H.anchorAt(pos)
		local e = el.trail(at)
		table.insert(ats, { at = at, e = e, ang = i / 10 * math.pi * 2 })
	end
	local t0, T = os.clock(), 0.6
	while os.clock() - t0 < T do
		local k = (os.clock() - t0) / T
		local rad = 8 * (1 - k) + 2
		for _, x in ats do
			local ang = x.ang + k * math.pi * 3
			x.at.WorldPosition = pos + Vector3.new(math.cos(ang) * rad, 0.5, math.sin(ang) * rad)
		end
		task.wait()
	end
	for _, x in ats do
		if x.e then
			x.e.Enabled = false
		end
	end
	local pil = H.neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 7, 7), CFrame = CFrame.new(pos) * A(0, 0, 90), Color = el.color, Transparency = 0.2 })
	tween(pil, 0.4, { Size = Vector3.new(36, 2, 2), CFrame = CFrame.new(pos + Vector3.new(0, 18, 0)) * A(0, 0, 90), Transparency = 1 })
	Debris:AddItem(pil, 0.45)
	el.hit(H.center(d), big and 2 or 1.6)
	knock(H.root(d), H.center(a), 1, 4)
	task.wait(0.3)
	ps:release()
end

-- a whirling vortex of leaves lifts and batters the target (Leaf Storm)
M.tornado = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("raise", 0.15)
	local base = feet(d)
	local ats = {}
	for i = 1, 12 do
		local at = H.anchorAt(base)
		local e = el.trail(at)
		if e then
			e.Rate = 80
		end
		table.insert(ats, { at = at, e = e, h = (i % 4) * 2.2, ang = i / 12 * math.pi * 2 })
	end
	local dr = H.root(d)
	local home = dr and dr.CFrame
	local t0, T = os.clock(), 0.9
	local hits = 0
	Sound.sfx("power", 1.1, 0.7)
	while os.clock() - t0 < T do
		local k = (os.clock() - t0) / T
		for _, x in ats do
			local ang = x.ang + k * math.pi * 6
			local rad = 2.5 + x.h * 0.5
			x.at.WorldPosition = base + Vector3.new(math.cos(ang) * rad, x.h + k * 2, math.sin(ang) * rad)
		end
		if dr and home then
			dr.CFrame = home * CFrame.Angles(0, k * math.pi * 2, 0) + Vector3.new(0, math.sin(k * math.pi) * 3, 0)
		end
		if k > hits / 5 then
			hits += 1
			el.hit(H.center(d) + Vector3.new(rand(-1, 1), rand(-1, 1), rand(-1, 1)), 0.5)
		end
		task.wait()
	end
	for _, x in ats do
		if x.e then
			x.e.Enabled = false
		end
	end
	if dr and home then
		tween(dr, 0.25, { CFrame = home }, Enum.EasingStyle.Bounce)
	end
	el.hit(H.center(d), big and 1.8 or 1.4)
	task.wait(0.3)
	ps:release()
end

-- stomp: cracks run along the ground and rocks burst under the target (Quake)
M.quake = function(a, d, el, big, o)
	local r = H.root(a)
	local ps = hold(a)
	ps:to("stomp", 0.12)
	task.wait(0.18)
	ps:to("stomped", 0.04)
	H.shake(1.2, 0.6)
	Sound.sfx("heavyHit", 0.6, 1)
	local from, to = feet(a), feet(d)
	ring(from + Vector3.new(0, 0.3, 0), rgb(170, 140, 100), 18, 0.4, nil, Enum.Material.Slate)
	local dir = flat(from, to)
	for c = -1, 1 do
		local prev = from
		local side = dir:Cross(Vector3.yAxis)
		for i = 1, 8 do
			local p = from:Lerp(to, i / 8) + side * (c * 1.5 * math.sin(i / 8 * math.pi) + rand(-0.5, 0.5)) + Vector3.new(0, 0.15, 0)
			local crack = solid({ Size = Vector3.new(0.4, 0.2, (p - prev).Magnitude + 0.2), CFrame = CFrame.lookAt((p + prev) / 2, p), Color = rgb(40, 30, 25) })
			fade(crack, 1)
			prev = p
			if c == 0 then
				task.wait(0.025)
			end
		end
	end
	for i = 1, 7 do
		local ang = i / 7 * math.pi * 2
		local p = to + Vector3.new(math.cos(ang) * 2.2, 0, math.sin(ang) * 2.2)
		local sp = solid({ Size = Vector3.new(2, 4.5, 2), CFrame = CFrame.new(p - Vector3.new(0, 3, 0)) * A(rand(-25, 25), rand(0, 90), rand(-25, 25)), Color = ROCK_C, Material = Enum.Material.Slate })
		tween(sp, 0.12, { CFrame = sp.CFrame + Vector3.new(0, 3.8, 0) }, Enum.EasingStyle.Back)
		task.delay(0.7, function()
			tween(sp, 0.3, { CFrame = sp.CFrame - Vector3.new(0, 4, 0), Transparency = 1 })
		end)
		Debris:AddItem(sp, 1.1)
	end
	el.hit(H.center(d), big and 2 or 1.6)
	knock(H.root(d), from, 1, 4)
	task.wait(0.5)
	ps:release()
	local _ = r
end

-- SAND signature moves (Iwagane) -------------------------------------------
-- a giant wave of sand rises behind the target and crashes over it, then squeezes (Sand Tsunami / Coffin)
M.sandwave = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("raise", 0.15)
	local from, to = feet(a), feet(d)
	local dir = flat(from, to)
	local side = dir:Cross(Vector3.yAxis)
	-- sand pours out of the gourd and floods the ground toward the target
	local flood = H.anchorAt(from)
	local fe = E.sand.trail(flood)
	if fe then
		fe.Rate = 160
	end
	local wall = solid({ Size = Vector3.new(12, 1, 3), CFrame = CFrame.lookAt(from, from + dir) * CFrame.new(0, 0, -2), Color = SAND_C, Material = Enum.Material.Sand })
	local at = Instance.new("Attachment")
	at.Parent = wall
	local we = E.sand.trail(at)
	if we then
		we.Rate = 160
		we.SpreadAngle = Vector2.new(60, 10)
	end
	Sound.sfx("power", 0.5, 1)
	local t0, T = os.clock(), 0.55
	while true do
		local k = math.min(1, (os.clock() - t0) / T)
		local p = from:Lerp(to + dir * 2, k)
		flood.WorldPosition = p
		local h = 1 + k * (big and 11 or 9)
		wall.Size = Vector3.new(10 + k * 4, h, 3 + k * 2)
		wall.CFrame = CFrame.lookAt(p, p + dir) * CFrame.new(0, h / 2, 0) * A(-k * 25, 0, 0)
		if k >= 1 then
			break
		end
		task.wait()
	end
	-- crash down over the target
	ps:to("palmsDown", 0.08)
	tween(wall, 0.18, { CFrame = CFrame.lookAt(to, to + dir) * CFrame.new(0, 1.5, 0) * A(-90, 0, 0), Size = Vector3.new(14, 6, 5) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
	E.sand.hit(H.center(d), big and 2.2 or 1.8)
	H.shake(1.3, 0.4)
	-- sand coffin squeeze
	local coffin = solid({ Shape = Enum.PartType.Ball, Size = Vector3.new(7, 9, 7), Position = H.center(d), Color = rgb(210, 175, 110), Material = Enum.Material.Sand })
	tween(coffin, 0.25, { Size = Vector3.new(4.5, 7, 4.5) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.wait(0.3)
	E.sand.hit(H.center(d), 1.4)
	tween(coffin, 0.3, { Size = Vector3.new(9, 11, 9), Transparency = 1 })
	Debris:AddItem(coffin, 0.35)
	tween(wall, 0.4, { Transparency = 1, Size = wall.Size * Vector3.new(1.3, 0.2, 1.3) })
	Debris:AddItem(wall, 0.45)
	if fe then
		fe.Enabled = false
	end
	if we then
		we.Enabled = false
	end
	knock(H.root(d), from, 2, 2)
	task.wait(0.3)
	ps:release()
	local _ = side
end

-- sand gathers into a giant fist that flies out and crushes the target
M.sandfist = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("windup", 0.12)
	local r = H.root(a)
	local dir = flat(r.Position, H.center(d))
	local spot = r.Position + dir * 2.5 + Vector3.new(0, 1, 0)
	-- sand streams in from around the user
	for _ = 1, 10 do
		local s0 = spot + Vector3.new(rand(-6, 6), rand(-2, 3), rand(-6, 6))
		local g = solid({ Shape = Enum.PartType.Ball, Size = Vector3.one * rand(0.6, 1.2), Position = s0, Color = SAND_C, Material = Enum.Material.Sand })
		tween(g, 0.3, { Position = spot, Size = Vector3.one * 0.3 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Debris:AddItem(g, 0.32)
	end
	local fist = solid({ Size = Vector3.new(2.6, 2.6, 3.2), CFrame = CFrame.lookAt(spot, spot + dir), Color = rgb(215, 180, 115), Material = Enum.Material.Sand })
	local knuckle = solid({ Size = Vector3.new(2.8, 1, 1), Color = rgb(195, 160, 100), Material = Enum.Material.Sandstone })
	knuckle.Anchored = false
	knuckle.CFrame = fist.CFrame * CFrame.new(0, 0.6, -1.4)
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = fist, knuckle
	w.Parent = fist
	knuckle.Parent = fist
	local at = Instance.new("Attachment")
	at.Parent = fist
	local tr = E.sand.trail(at)
	fist.Size = Vector3.new(0.5, 0.5, 0.6)
	tween(fist, 0.3, { Size = Vector3.new(big and 3.4 or 2.8, big and 3.4 or 2.8, big and 4 or 3.4) }, Enum.EasingStyle.Back)
	task.wait(0.32)
	ps:to("punchR", 0.06)
	local to = H.center(d)
	tween(fist, 0.2, { CFrame = CFrame.lookAt(to - dir * 1.5, to) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
	if tr then
		tr.Enabled = false
	end
	E.sand.hit(to, big and 2 or 1.6)
	knock(H.root(d), r.Position, 4, 2)
	tween(fist, 0.3, { Transparency = 1, Size = fist.Size * 1.4 })
	tween(knuckle, 0.3, { Transparency = 1 })
	Debris:AddItem(fist, 0.35)
	task.wait(0.3)
	ps:release()
end

-- sand armor buff: sand swirls up around the body and hardens
M.sandarmor = function(a, d, el, big, o)
	local ps = hold(a)
	ps:to("cast", 0.15)
	local base = feet(a)
	local ats = {}
	for i = 1, 6 do
		local at = H.anchorAt(base)
		local e = E.sand.trail(at)
		table.insert(ats, { at = at, e = e, ang = i / 6 * math.pi * 2 })
	end
	local t0, T = os.clock(), 0.8
	while os.clock() - t0 < T do
		local k = (os.clock() - t0) / T
		for _, x in ats do
			local ang = x.ang + k * math.pi * 5
			x.at.WorldPosition = base + Vector3.new(math.cos(ang) * 2.4, k * 6, math.sin(ang) * 2.4)
		end
		task.wait()
	end
	for _, x in ats do
		if x.e then
			x.e.Enabled = false
		end
	end
	local hl = Instance.new("Highlight")
	hl.FillColor = SAND_C
	hl.FillTransparency = 0.3
	hl.OutlineColor = rgb(150, 110, 60)
	hl.Parent = a
	tween(hl, 0.8, { FillTransparency = 1, OutlineTransparency = 1 })
	Debris:AddItem(hl, 0.85)
	Sound.sfx("power", 0.7, 0.8)
	task.wait(0.4)
	ps:release()
end

---------------------------------------------------------------------------
-- Move table
---------------------------------------------------------------------------
local MOVES: { [string]: any } = {
	-- physical
	tackle = { m = "tackle", e = "normal" },
	iron_fist = { m = "rush", e = "ki" },
	rapid_strikes = { m = "flurry", e = "normal" },
	spark_jab = { m = "jab", e = "lightning" },
	lightning_blade = { m = "chidori", e = "lightning" },
	black_spark = { m = "chidori", e = "curse" },
	storm_dive = { m = "dive", e = "lightning" },
	anchor_smash = { m = "slam", e = "water" },
	shark_bite = { m = "bite", e = "water" },
	raptor_pounce = { m = "dive", e = "normal" },
	raptor_bite = { m = "bite", e = "curse" },
	dino_claw = { m = "claws", e = "normal" },
	jurassic_stampede = { m = "rush", e = "curse" },
	rock_smash = { m = "uppercut", e = "earth", erupt = true },
	whirlwind_kick = { m = "spinkick", e = "wind" },
	star_finger = { m = "finger", e = "star" },
	-- barrages
	clone_rush = { m = "clones", e = "wind" },
	forest_clone = { m = "clones", e = "nature" },
	phantom_barrage = { m = "clones", e = "spirit" },
	hundred_bloom = { m = "flurry", e = "petal", launch = true },
	ice_spikes = { m = "spikes", e = "ice" },
	ora_rush = { m = "stand", e = "star" },
	star_barrage = { m = "stand", e = "star" },
	stretch_gatling = { m = "gatling", e = "normal" },
	wolf_fang = { m = "claws", e = "normal" },
	-- slashes
	ember_slash = { m = "slash", e = "fire" },
	sunflare_dance = { m = "dance", e = "fire" },
	tide_slash = { m = "slash", e = "water" },
	still_water_cut = { m = "cross", e = "water" },
	water_wheel = { m = "wheel", e = "water" },
	saw_slash = { m = "saw", e = "water" },
	shadow_fang = { m = "claws", e = "curse" },
	soul_edge = { m = "cross", e = "spirit" },
	spirit_cut = { m = "slash", e = "spirit" },
	triple_blade = { m = "triple", e = "normal" },
	vine_lash = { m = "whip", e = "nature" },
	-- projectiles
	blazing_star = { m = "comet", e = "fire" },
	fireball = { m = "shot", e = "fire", spin = 6 },
	boulder_toss = { m = "boulder", e = "earth" },
	crystal_shard = { m = "erupt", e = "earth" },
	cursed_pulse = { m = "groundwave", e = "curse" },
	gale_shuriken = { m = "shuriken", e = "wind" },
	ki_blast = { m = "shot", e = "ki" },
	seed_shot = { m = "volley", e = "nature" },
	soul_drain = { m = "drain", e = "curse" },
	spirit_orb = { m = "homing", e = "ki" },
	water_whip = { m = "whip", e = "water" },
	-- beams
	heavenly_judgment = { m = "skybolt", e = "lightning" },
	thunder_lance = { m = "bolt", e = "lightning" },
	repulsor_blast = { m = "beam", e = "lightning" },
	radiant_wave = { m = "wavecannon", e = "ki" },
	tidal_surge_cannon = { m = "wavecannon", e = "water" },
	whirlpool_cannon = { m = "beam", e = "water", spiral = true },
	shark_dart = { m = "torpedo", e = "water" },
	unibeam = { m = "beam", e = "fire", chest = true },
	prism_beam = { m = "beam", e = "spirit", prism = true },
	-- bursts
	domain_collapse = { m = "domain", e = "curse" },
	flame_wheel = { m = "ringburst", e = "fire" },
	leaf_storm = { m = "tornado", e = "nature" },
	quake = { m = "quake", e = "earth" },
}

-- per-character overrides: [charId][moveId] = config
local USER: { [string]: { [string]: any } } = {
	iwagane = {
		rock_smash = { m = "sandfist", e = "sand" },
		boulder_toss = { m = "boulder", e = "sand" },
		crystal_shard = { m = "erupt", e = "sand" },
		quake = { m = "sandwave", e = "sand" },
		stone_skin = { m = "sandarmor", e = "sand" },
		tackle = { m = "tackle", e = "sand" },
	},
	gantetsu = {
		rock_smash = { m = "uppercut", e = "earth", erupt = true },
		tackle = { m = "tackle", e = "earth" },
	},
	hibana = { tackle = { m = "tackle", e = "fire" } },
	kaisa = { tackle = { m = "tackle", e = "water" } },
	nokogiri = { tackle = { m = "bite", e = "water" } },
	shizuma = { tackle = { m = "jab", e = "water" } },
	kaya = { tackle = { m = "jab", e = "water", left = true } },
	kuro = { tackle = { m = "slash", e = "spirit" } },
	jin = { tackle = { m = "triple", e = "normal" } },
	roka = { tackle = { m = "claws", e = "normal" }, rapid_strikes = { m = "claws", e = "normal" } },
	rensuke = { tackle = { m = "spinkick", e = "wind" } },
	leaf_genin = { tackle = { m = "jab", e = "nature" } },
	tobi = { tackle = { m = "jab", e = "nature" } },
	hoshiro = { rapid_strikes = { m = "flurry", e = "star" } },
	hoshiro_world = { rapid_strikes = { m = "flurry", e = "star" } },
	kagero = { rapid_strikes = { m = "flurry", e = "lightning" } },
	raiga = { rapid_strikes = { m = "flurry", e = "lightning" } },
	leo = { rapid_strikes = { m = "flurry", e = "lightning" }, iron_fist = { m = "rush", e = "lightning" } },
	kurumi = { rapid_strikes = { m = "flurry", e = "petal" }, iron_fist = { m = "rush", e = "petal" }, rock_smash = { m = "uppercut", e = "petal", erupt = true } },
	kuro_released = { iron_fist = { m = "rush", e = "spirit" } },
	gen_awakened = { iron_fist = { m = "rush", e = "spirit" } },
	spark_hunter = { iron_fist = { m = "rush", e = "nature" }, rapid_strikes = { m = "flurry", e = "nature" } },
	spark_rogue = { iron_fist = { m = "rush", e = "nature" }, rapid_strikes = { m = "flurry", e = "nature" } },
	riku = { rapid_strikes = { m = "gatling", e = "normal" } },
	riku_captain = { rapid_strikes = { m = "gatling", e = "water" }, iron_fist = { m = "rush", e = "water" } },
	ren = { iron_fist = { m = "rush", e = "ki" }, rapid_strikes = { m = "flurry", e = "ki", launch = true } },
	tetsujin = { fireball = { m = "shot", e = "fire", cast = true } },
}

function MoveFX.init(helpers: any)
	H = helpers
end

function MoveFX.config(moveId: string?, userId: string?): any
	if not moveId then
		return nil
	end
	local u = userId and USER[userId]
	return (u and u[moveId]) or MOVES[moveId]
end

-- returns true if this module played the move
function MoveFX.play(moveId: string?, userId: string?, a: Model?, d: Model?, big: boolean): boolean
	local cfg = MoveFX.config(moveId, userId)
	if not cfg or not H then
		return false
	end
	local f = M[cfg.m]
	local el = E[cfg.e] or E.normal
	if not f or not a or not H.root(a) then
		return false
	end
	-- self-target moves (buffs) don't need a defender
	if not d or not H.root(d) then
		if cfg.m ~= "sandarmor" then
			return false
		end
	end
	local ok, err = pcall(f, a :: Model, d :: Model, el, big, cfg)
	if not ok then
		warn("[MoveFX]", moveId, err)
	end
	return true
end

return MoveFX
