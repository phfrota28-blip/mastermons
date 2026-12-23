-- Client-side 3D battle effects. Each play function yields until the effect's impact moment has finished.
-- Styles: strike | slash | projectile | beam | burst | barrage | buff | heal, plus transform / faint / recruit.
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Sound = require(script.Parent.Sound)
local Settings = require(script.Parent.Settings)

local VFX = {}
VFX.onShake = nil :: ((number, number) -> ())?

local STYLE_SFX = { strike = "hit", barrage = "hit", slash = "slash", projectile = "blast", beam = "blast", burst = "blast", buff = "power", heal = "heal", orb_strike = "hit" }

local holder = workspace:FindFirstChild("ClientVFX") or Instance.new("Folder")
holder.Name = "ClientVFX"
holder.Parent = workspace

local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local RUN_ANIM = "rbxassetid://507767714"
local IDLE_ANIM = "rbxassetid://507766666"

local function tween(inst: Instance, t: number, props: any, style: Enum.EasingStyle?, dir: Enum.EasingDirection?)
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function shake(p: number, d: number)
	if VFX.onShake and Settings.vfx >= 2 then
		VFX.onShake(p, d)
	end
end

local function neon(props: any): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = holder
	return p
end

local function root(model: Model?): BasePart?
	return model and model:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function center(model: Model?): Vector3
	local r = root(model)
	return r and r.Position or Vector3.zero
end

local function emitter(parent: Instance, color: Color3, props: any?): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARK
	e.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.3, 0.7)
	e.Speed = NumberRange.new(15, 35)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rate = 0
	e.Drag = 4
	for k, v in props or {} do
		(e :: any)[k] = v
	end
	-- Settings > Visual effects: reduced = smaller, shorter particles; minimal = no particles
	if Settings.vfx <= 0 then
		return e -- never parented: Emit() shows nothing
	elseif Settings.vfx == 1 then
		e.Lifetime = NumberRange.new(e.Lifetime.Min * 0.5, e.Lifetime.Max * 0.5)
		local kps = {}
		for _, kp in e.Size.Keypoints do
			table.insert(kps, NumberSequenceKeypoint.new(kp.Time, kp.Value * 0.6))
		end
		e.Size = NumberSequence.new(kps)
	end
	e.Parent = parent
	return e
end

local function anchorAt(pos: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	Debris:AddItem(a, 3)
	return a
end

-- Animations (idle loop for arena rigs; run pose while dashing). Optional custom anim per move.
local tracks: { [Model]: { [string]: AnimationTrack } } = {}
local function track(model: Model, id: string): AnimationTrack?
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return nil
	end
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
	tracks[model] = tracks[model] or {}
	if not tracks[model][id] then
		local a = Instance.new("Animation")
		a.AnimationId = id
		local ok, t = pcall(function()
			return (animator :: Animator):LoadAnimation(a)
		end)
		if not ok then
			return nil
		end
		tracks[model][id] = t
		model.Destroying:Connect(function()
			tracks[model] = nil
		end)
	end
	return tracks[model][id]
end

function VFX.idle(model: Model)
	local t = track(model, IDLE_ANIM)
	if t and not t.IsPlaying then
		t.Looped = true
		t:Play()
	end
end

function VFX.playAnim(model: Model, id: string?)
	if not id then
		return
	end
	local t = track(model, id)
	if t then
		t:Play(0.1)
	end
end

-- Blender-made keyframe animations (Data.Animations), played by writing Motor6D.Transform every frame,
-- so they work in the live game without uploading an animation asset. Returns an event fired when it ends.
local RunService = game:GetService("RunService")
local AnimData = require(script.Parent.Parent.Data.Animations)
function VFX.playKeyframes(model: Model?, name: string, onMarker: ((string) -> ())?): RBXScriptSignal?
	local anim = AnimData.get(name)
	if not anim or not model then
		return nil
	end
	local motors = {}
	for _, m in model:GetDescendants() do
		if m:IsA("Motor6D") and m.Part1 then
			motors[m.Part1.Name] = m
		elseif m:IsA("AnimationConstraint") and m.Attachment1 and m.Attachment1.Parent then
			-- avatar joints built from HumanoidDescription use AnimationConstraints
			motors[m.Attachment1.Parent.Name] = m
		end
	end
	if not next(motors) then
		return nil
	end
	-- fade the idle loop out so it doesn't fight the pose (and back in afterwards)
	local paused = {}
	local hum = model:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, tr in animator:GetPlayingAnimationTracks() do
			tr:Stop(0.15)
			table.insert(paused, tr)
		end
	end
	local frames, values = anim.frames, anim.values
	local n = #frames
	local BLEND_IN, BLEND_OUT = 0.12, 0.18
	-- Catmull-Rom through the keyframes: smooth velocity across keys instead of linear "robot" segments
	local function cubic(p0: number, p1: number, p2: number, p3: number, t: number): number
		local t2, t3 = t * t, t * t * t
		return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
	end
	local fired = {}
	local t0 = os.clock()
	local done = Instance.new("BindableEvent")
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		for mk, mt in anim.markers do
			if not fired[mk] and t >= mt then
				fired[mk] = true
				if onMarker then
					task.spawn(onMarker, mk)
				end
			end
		end
		if t >= anim.length or not model.Parent then
			conn:Disconnect()
			for _, m in motors do
				m.Transform = CFrame.identity
			end
			for _, tr in paused do
				if tr.Looped then
					tr:Play(0.25)
				end
			end
			done:Fire()
			done:Destroy()
			return
		end
		local f = t * anim.rate + 1
		local i = math.clamp(math.floor(f), 1, n)
		local alpha = math.clamp(f - i, 0, 1)
		-- weight eases the pose in from the rest pose and back out at the end
		local w = math.min(1, t / BLEND_IN, (anim.length - t) / BLEND_OUT)
		w = w * w * (3 - 2 * w)
		local i0, i2, i3 = math.max(i - 1, 1), math.min(i + 1, n), math.min(i + 2, n)
		for part, _ in frames[i] do
			local m = motors[part]
			if m then
				local cf: CFrame
				if values then
					local a, b, c, d = values[i0][part], values[i][part], values[i2][part], values[i3][part]
					cf = CFrame.new(cubic(a[1], b[1], c[1], d[1], alpha), cubic(a[2], b[2], c[2], d[2], alpha), cubic(a[3], b[3], c[3], d[3], alpha))
						* CFrame.Angles(cubic(a[4], b[4], c[4], d[4], alpha), cubic(a[5], b[5], c[5], d[5], alpha), cubic(a[6], b[6], c[6], d[6], alpha))
				else
					cf = frames[i][part]:Lerp(frames[i2][part], alpha)
				end
				m.Transform = w >= 1 and cf or CFrame.identity:Lerp(cf, w)
			end
		end
	end)
	return done.Event
end

function VFX.flashHit(model: Model?)
	if not model then
		return
	end
	local hl = Instance.new("Highlight")
	hl.FillColor = Color3.new(1, 1, 1)
	hl.FillTransparency = 0.1
	hl.OutlineTransparency = 1
	hl.Parent = model
	tween(hl, 0.35, { FillTransparency = 1 })
	Debris:AddItem(hl, 0.4)
	local r = root(model)
	if r then
		local home = r.CFrame
		tween(r, 0.06, { CFrame = home * CFrame.new(0, 0, 1.4) }).Completed:Wait()
		tween(r, 0.25, { CFrame = home }, Enum.EasingStyle.Back)
	end
end

function VFX.damageNumber(model: Model?, text: string, color: Color3)
	local r = root(model)
	if not r then
		return
	end
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(160, 60)
	bb.StudsOffset = Vector3.new(math.random(-10, 10) / 10, 3, 0)
	bb.AlwaysOnTop = true
	bb.Adornee = r
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = text
	l.TextColor3 = color
	l.TextStrokeTransparency = 0
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Position = UDim2.fromScale(0.5, 0.5)
	l.Size = UDim2.fromScale(0.2, 0.2)
	l.Rotation = math.random(-8, 8)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Parent = l
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200))
	grad.Rotation = 90
	grad.Parent = l
	l.Parent = bb
	bb.Size = UDim2.fromOffset(200, 80)
	bb.Parent = holder
	-- pop: overshoot big, settle, float up and fade
	tween(l, 0.14, { Size = UDim2.fromScale(1.25, 1.25) }, Enum.EasingStyle.Back)
	task.delay(0.14, function()
		tween(l, 0.12, { Size = UDim2.fromScale(1, 1) })
	end)
	tween(bb, 1.1, { StudsOffset = bb.StudsOffset + Vector3.new(0, 3.5, 0) })
	task.delay(0.7, function()
		tween(l, 0.4, { TextTransparency = 1, TextStrokeTransparency = 1 })
		tween(stroke, 0.4, { Transparency = 1 })
	end)
	Debris:AddItem(bb, 1.2)
end

---------------------------------------------------------------------------
-- Building blocks
---------------------------------------------------------------------------
function VFX.impact(pos: Vector3, color: Color3, scale: number?)
	scale = scale or 1
	Sound.sfx(scale >= 1.2 and "heavyHit" or "hit", 0.9 + math.random() * 0.25, 0.8)
	local s = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1, Position = pos, Color = Color3.new(1, 1, 1), Transparency = 0 })
	tween(s, 0.25, { Size = Vector3.one * 9 * scale, Transparency = 1, Color = color })
	Debris:AddItem(s, 0.3)
	local ring = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 2, 2), CFrame = CFrame.new(pos) * CFrame.Angles(math.random() * 3, math.random() * 3, 0), Color = color, Transparency = 0.1 })
	tween(ring, 0.35, { Size = Vector3.new(0.1, 14 * scale, 14 * scale), Transparency = 1 })
	Debris:AddItem(ring, 0.4)
	local a = anchorAt(pos)
	local e = emitter(a, color)
	e:Emit(math.floor(28 * scale))
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 20 * scale
	light.Brightness = 6
	light.Parent = a
	tween(light, 0.4, { Brightness = 0 })
	shake(0.35 * scale, 0.18)
end

local function lunge(attacker: Model?, defender: Model?, distanceShort: number?): (() -> ())
	local r = root(attacker)
	local d = root(defender)
	if not r or not d then
		return function() end
	end
	local home = r.CFrame
	local dir = (d.Position - r.Position) * Vector3.new(1, 0, 1)
	local goal = CFrame.lookAt(d.Position - dir.Unit * (distanceShort or 4) , d.Position) - Vector3.new(0, d.Position.Y - r.Position.Y, 0)
	local run = attacker and track(attacker, RUN_ANIM)
	if run then
		run:Play(0.05)
	end
	-- afterimage trail
	local ghost = neon({ Size = Vector3.new(2, 5, 1), CFrame = home, Color = Color3.new(1, 1, 1), Transparency = 0.6 })
	tween(ghost, 0.3, { Transparency = 1 })
	Debris:AddItem(ghost, 0.35)
	tween(r, 0.18, { CFrame = goal }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
	return function()
		tween(r, 0.3, { CFrame = home }, Enum.EasingStyle.Quad).Completed:Wait()
		if run then
			run:Stop(0.1)
		end
	end
end

local function chargeOrb(pos: Vector3, color: Color3, time: number, size: number)
	local orb = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.3, Position = pos, Color = color })
	local a = Instance.new("Attachment")
	a.Parent = orb
	local e = emitter(a, color, { Rate = 60, Speed = NumberRange.new(-12, -8), Lifetime = NumberRange.new(0.25, 0.4), Size = NumberSequence.new(0.6, 0) })
	e.SpreadAngle = Vector2.new(180, 180)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 14
	light.Brightness = 4
	light.Parent = orb
	tween(orb, time, { Size = Vector3.one * size }, Enum.EasingStyle.Sine).Completed:Wait()
	return orb
end

---------------------------------------------------------------------------
-- Move styles
---------------------------------------------------------------------------
local Styles = {}
-- styles that use the shared Blender animation of the same name, timed by its Fire marker
local GENERIC_ANIM = { strike = true, slash = true, projectile = true, beam = true, burst = true, barrage = true, buff = true, heal = true }

Styles.strike = function(a: Model?, d: Model?, color: Color3, big: boolean)
	local back = lunge(a, d)
	VFX.impact(center(d), color, big and 1.6 or 1)
	if big then
		local pos = center(d)
		local wave = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 4, 4), CFrame = CFrame.new(pos - Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = color, Transparency = 0.2 })
		tween(wave, 0.45, { Size = Vector3.new(0.1, 34, 34), Transparency = 1 })
		Debris:AddItem(wave, 0.5)
		shake(0.9, 0.3)
	end
	task.spawn(VFX.flashHit, d)
	back()
end

Styles.barrage = function(a: Model?, d: Model?, color: Color3, big: boolean)
	local back = lunge(a, d, 4.5)
	local pos = center(d)
	for i = 1, (big and 10 or 6) do
		local off = Vector3.new(math.random(-20, 20) / 10, math.random(-10, 25) / 10, math.random(-10, 10) / 10)
		VFX.impact(pos + off, color, 0.45)
		local fist = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.2, Position = pos + off + (center(a) - pos).Unit * 2, Color = color, Transparency = 0.3 })
		tween(fist, 0.08, { Position = pos + off, Transparency = 1 })
		Debris:AddItem(fist, 0.1)
		task.wait(0.06)
	end
	VFX.impact(pos, color, big and 1.6 or 1.1)
	task.spawn(VFX.flashHit, d)
	back()
end

Styles.slash = function(a: Model?, d: Model?, color: Color3, big: boolean)
	local back = lunge(a, d, 3)
	local pos = center(d)
	for i = 1, (big and 3 or 1) do
		local rot = CFrame.Angles(0, 0, math.rad(math.random(-60, 60)))
		local arc = neon({ Size = Vector3.new(14, 0.25, 1.4), CFrame = CFrame.lookAt(pos, center(a)) * rot * CFrame.new(-6, 0, 0), Color = color, Transparency = 0 })
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = arc
		tween(arc, 0.18, { CFrame = CFrame.lookAt(pos, center(a)) * rot * CFrame.new(6, 0, 0), Transparency = 1, Size = Vector3.new(18, 0.1, 2) })
		Debris:AddItem(arc, 0.2)
		VFX.impact(pos, color, big and 1.2 or 0.9)
		task.wait(0.12)
	end
	task.spawn(VFX.flashHit, d)
	back()
end

Styles.projectile = function(a: Model?, d: Model?, color: Color3, big: boolean)
	local start = center(a) + (center(d) - center(a)).Unit * 2 + Vector3.new(0, 1, 0)
	local orb = chargeOrb(start, color, 0.3, big and 3 or 2)
	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.new(0, 0.6, 0)
	att0.Parent = orb
	local att1 = Instance.new("Attachment")
	att1.Position = Vector3.new(0, -0.6, 0)
	att1.Parent = orb
	local trail = Instance.new("Trail")
	trail.Attachment0 = att0
	trail.Attachment1 = att1
	trail.Color = ColorSequence.new(color)
	trail.LightEmission = 1
	trail.Lifetime = 0.25
	trail.Transparency = NumberSequence.new(0, 1)
	trail.FaceCamera = true
	trail.Parent = orb
	tween(orb, 0.32, { Position = center(d) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
	orb:Destroy()
	VFX.impact(center(d), color, big and 1.5 or 1)
	VFX.flashHit(d)
end

Styles.beam = function(a: Model?, d: Model?, color: Color3, big: boolean)
	local from = center(a) + (center(d) - center(a)).Unit * 2.2 + Vector3.new(0, 0.6, 0)
	local to = center(d)
	local orb = chargeOrb(from, color, 0.55, 3.2)
	shake(0.15, 0.5)
	local len = (to - from).Magnitude
	local mid = (from + to) / 2
	local cf = CFrame.lookAt(mid, to) * CFrame.Angles(0, math.rad(90), 0)
	local core = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(len, 0.2, 0.2), CFrame = cf, Color = Color3.new(1, 1, 1) })
	local outer = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(len, 0.4, 0.4), CFrame = cf, Color = color, Transparency = 0.35 })
	local w = big and 3.6 or 2.6
	tween(core, 0.12, { Size = Vector3.new(len, w * 0.55, w * 0.55) })
	tween(outer, 0.12, { Size = Vector3.new(len, w, w) })
	for _ = 1, 5 do
		VFX.impact(to + Vector3.new(math.random(-15, 15) / 10, math.random(-15, 15) / 10, 0), color, 0.8)
		task.wait(0.09)
	end
	shake(1, 0.35)
	task.spawn(VFX.flashHit, d)
	tween(core, 0.25, { Size = Vector3.new(len, 0.05, 0.05), Transparency = 1 })
	tween(outer, 0.25, { Size = Vector3.new(len, 0.05, 0.05), Transparency = 1 })
	tween(orb, 0.25, { Size = Vector3.one * 0.1, Transparency = 1 })
	Debris:AddItem(core, 0.3)
	Debris:AddItem(outer, 0.3)
	Debris:AddItem(orb, 0.3)
	VFX.impact(to, color, 1.8)
	task.wait(0.25)
end

Styles.burst = function(a: Model?, d: Model?, color: Color3, big: boolean)
	local pos = center(d)
	local ground = pos - Vector3.new(0, 2.8, 0)
	-- warning circle
	local circle = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 1, 1), CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.rad(90)), Color = color, Transparency = 0.3 })
	tween(circle, 0.35, { Size = Vector3.new(0.2, 16, 16) }).Completed:Wait()
	for i = 1, 3 do
		local ring = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 14 - i * 3, 14 - i * 3), CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.rad(90)), Color = color, Transparency = 0.2 })
		tween(ring, 0.4, { CFrame = CFrame.new(ground + Vector3.new(0, 6 + i * 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), Transparency = 1 })
		Debris:AddItem(ring, 0.45)
	end
	task.wait(0.15)
	local ball = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2, Position = pos, Color = color, Transparency = 0.1 })
	tween(ball, 0.35, { Size = Vector3.one * (big and 22 or 16), Transparency = 1 })
	Debris:AddItem(ball, 0.4)
	local pillar = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 8, 8), CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.new(1, 1, 1), Transparency = 0.2 })
	tween(pillar, 0.4, { Size = Vector3.new(60, 2, 2), CFrame = CFrame.new(ground + Vector3.new(0, 30, 0)) * CFrame.Angles(0, 0, math.rad(90)), Transparency = 1 })
	Debris:AddItem(pillar, 0.45)
	local a2 = anchorAt(pos)
	local smoke = emitter(a2, color, { Texture = SMOKE, LightEmission = 0.3, Size = NumberSequence.new(4, 8), Speed = NumberRange.new(10, 20), Lifetime = NumberRange.new(0.6, 1) })
	smoke:Emit(20)
	VFX.impact(pos, color, big and 2 or 1.5)
	shake(1.1, 0.35)
	tween(circle, 0.4, { Transparency = 1 })
	Debris:AddItem(circle, 0.45)
	VFX.flashHit(d)
end

Styles.buff = function(a: Model?, d: Model?, color: Color3)
	local pos = center(a)
	for i = 1, 3 do
		local ring = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.25, 7, 7), CFrame = CFrame.new(pos - Vector3.new(0, 3, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = color, Transparency = 0.2 })
		tween(ring, 0.5, { CFrame = CFrame.new(pos + Vector3.new(0, 3, 0)) * CFrame.Angles(0, 0, math.rad(90)), Size = Vector3.new(0.1, 3, 3), Transparency = 1 })
		Debris:AddItem(ring, 0.55)
		task.wait(0.12)
	end
	local at = anchorAt(pos)
	emitter(at, color, { Speed = NumberRange.new(4, 10), EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(30, 30), Acceleration = Vector3.new(0, 12, 0) }):Emit(30)
	task.wait(0.3)
end

Styles.heal = function(a: Model?, d: Model?, color: Color3)
	local pos = center(a)
	local green = Color3.fromRGB(120, 255, 150)
	local at = anchorAt(pos - Vector3.new(0, 2, 0))
	emitter(at, green, { Speed = NumberRange.new(3, 8), Acceleration = Vector3.new(0, 10, 0), Lifetime = NumberRange.new(0.8, 1.2), SpreadAngle = Vector2.new(60, 60) }):Emit(40)
	local ball = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 7, Position = pos, Color = green, Transparency = 0.7 })
	tween(ball, 0.6, { Size = Vector3.one * 9, Transparency = 1 })
	Debris:AddItem(ball, 0.65)
	task.wait(0.6)
end

-- Rensuke's charged orb strike (Blender animation "orb_strike"): charge a spinning orb in the right palm,
-- dash at the target and slam it in.
Styles.orb_strike = function(a: Model?, d: Model?, color: Color3, big: boolean)
	local r, dr = root(a), root(d)
	local hand = a and a:FindFirstChild("RightHand") :: BasePart?
	if not a or not r or not dr or not hand then
		return Styles.burst(a, d, color, big)
	end
	local home = r.CFrame
	local impact = Instance.new("BindableEvent")
	local orb, shell, ring, follow
	local function onMarker(mk: string)
		if mk == "Charge" then
			Sound.sfx("power", 1.3, 0.8)
			orb = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.2, Color = Color3.new(1, 1, 1) })
			shell = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.3, Color = color, Transparency = 0.45 })
			ring = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.08, 0.4, 0.4), Color = color:Lerp(Color3.new(1, 1, 1), 0.4), Transparency = 0.3 })
			local at = Instance.new("Attachment")
			at.Parent = shell
			emitter(at, color, { Rate = 70, Speed = NumberRange.new(-6, -3), Lifetime = NumberRange.new(0.15, 0.3), Size = NumberSequence.new(0.35, 0) })
			local light = Instance.new("PointLight")
			light.Color = color
			light.Range = 12
			light.Brightness = 5
			light.Parent = orb
			local spin = 0
			follow = RunService.RenderStepped:Connect(function(dt)
				spin += dt * 25
				local c = hand.CFrame * CFrame.new(0, -0.35 - shell.Size.Y / 2, 0)
				orb.CFrame = c
				shell.CFrame = c * CFrame.Angles(spin, spin * 0.7, 0)
				ring.CFrame = c * CFrame.Angles(0, spin, math.rad(90)) * CFrame.Angles(spin * 1.3, 0, 0)
			end)
			local s = big and 1.6 or 1.3
			tween(orb, 0.8, { Size = Vector3.one * s * 0.55 }, Enum.EasingStyle.Sine)
			tween(shell, 0.8, { Size = Vector3.one * s }, Enum.EasingStyle.Sine)
			tween(ring, 0.8, { Size = Vector3.new(0.08, s * 1.35, s * 1.35) }, Enum.EasingStyle.Sine)
		elseif mk == "Dash" then
			local dir = (dr.Position - r.Position) * Vector3.new(1, 0, 1)
			local goal = CFrame.lookAt(dr.Position - dir.Unit * 4.5, dr.Position) - Vector3.new(0, dr.Position.Y - r.Position.Y, 0)
			local ghost = neon({ Size = Vector3.new(2, 5, 1), CFrame = home, Color = color, Transparency = 0.5 })
			tween(ghost, 0.35, { Transparency = 1 })
			Debris:AddItem(ghost, 0.4)
			tween(r, 0.4, { CFrame = goal }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		elseif mk == "Impact" then
			local pos = center(d)
			if follow then
				follow:Disconnect()
			end
			for _, p in { orb, shell, ring } do
				if p then
					p:Destroy()
				end
			end
			VFX.impact(pos, color, big and 2 or 1.6)
			local ball = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2, Position = pos, Color = color, Transparency = 0.15 })
			tween(ball, 0.4, { Size = Vector3.one * (big and 20 or 14), Transparency = 1 })
			Debris:AddItem(ball, 0.45)
			for i = 1, 3 do
				local sw = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 3, 3), CFrame = CFrame.new(pos) * CFrame.Angles(math.rad(90 * i / 3), 0, math.rad(90)), Color = i == 2 and Color3.new(1, 1, 1) or color, Transparency = 0.1 })
				tween(sw, 0.45, { Size = Vector3.new(0.1, 18 + i * 4, 18 + i * 4), Transparency = 1 })
				Debris:AddItem(sw, 0.5)
			end
			shake(1.3, 0.35)
			task.spawn(VFX.flashHit, d)
			impact:Fire()
		end
	end
	local ended = VFX.playKeyframes(a, "orb_strike", onMarker)
	if not ended then
		return Styles.burst(a, d, color, big)
	end
	impact.Event:Wait()
	ended:Wait()
	tween(r, 0.3, { CFrame = home }, Enum.EasingStyle.Quad).Completed:Wait()
end

---------------------------------------------------------------------------
-- Signature moves (own Blender animation each; the style drives its own timing via markers)
---------------------------------------------------------------------------
-- Plays keyframe animation `name` on `a`, running handlers[marker] (in their own thread) at each marker.
-- Waits for the animation and all handlers. Returns false if the animation could not play.
local function signature(a: Model?, name: string, handlers: { [string]: () -> () }): boolean
	local pending = 0
	local ended = VFX.playKeyframes(a, name, function(mk)
		local h = handlers[mk]
		if h then
			pending += 1
			task.spawn(function()
				local ok, err = pcall(h)
				if not ok then
					warn("[VFX]", name, mk, err)
				end
				pending -= 1
			end)
		end
	end)
	if not ended then
		return false
	end
	ended:Wait()
	local t0 = os.clock()
	while pending > 0 and os.clock() - t0 < 3 do
		task.wait()
	end
	return true
end

-- keeps `part` glued to `hand` * offset every frame (optional spin); returns a stop function
local function stick(part: BasePart, hand: BasePart, offset: CFrame, spin: number?)
	local ang = 0
	local c = RunService.RenderStepped:Connect(function(dt)
		ang += dt * (spin or 0)
		if part.Parent and hand.Parent then
			part.CFrame = hand.CFrame * offset * CFrame.Angles(0, ang, 0)
		end
	end)
	return function()
		c:Disconnect()
	end
end

local function dashTo(r: BasePart, dr: BasePart, gap: number, t: number)
	local dir = (dr.Position - r.Position) * Vector3.new(1, 0, 1)
	local goal = CFrame.lookAt(dr.Position - dir.Unit * gap, dr.Position) - Vector3.new(0, dr.Position.Y - r.Position.Y, 0)
	local ghost = neon({ Size = Vector3.new(2, 5, 1), CFrame = r.CFrame, Color = Color3.new(1, 1, 1), Transparency = 0.55 })
	tween(ghost, 0.35, { Transparency = 1 })
	Debris:AddItem(ghost, 0.4)
	return tween(r, t, { CFrame = goal }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
end

-- Riku: the arm stretches out to the target and snaps back
Styles.stretch_punch = function(a: Model?, d: Model?, color: Color3, big: boolean)
	local hand = a and a:FindFirstChild("RightHand") :: BasePart?
	local dr = root(d)
	if not hand or not dr then
		return Styles.strike(a, d, color, big)
	end
	local skin = hand.Color
	local arm = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, 0.55, 0.55), Color = skin, Material = Enum.Material.SmoothPlastic, Transparency = 1 })
	local fist = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.1, Color = skin, Material = Enum.Material.SmoothPlastic, Transparency = 1 })
	local reach = 0
	local conn = RunService.RenderStepped:Connect(function()
		local from = hand.Position
		local to = from:Lerp(center(d), reach)
		local len = (to - from).Magnitude
		if len > 0.05 then
			arm.Size = Vector3.new(len, 0.55, 0.55)
			arm.CFrame = CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.rad(90), 0)
		end
		fist.Position = to
	end)
	local ok = signature(a, "stretch_punch", {
		Fire = function()
			arm.Transparency, fist.Transparency = 0, 0
			Sound.sfx("slash", 1.4, 0.6)
			for i = 1, 6 do
				reach = i / 6 * 0.92
				task.wait(1 / 60)
			end
			VFX.impact(center(d), color, big and 1.6 or 1.2)
			shake(0.8, 0.25)
			task.spawn(VFX.flashHit, d)
		end,
		Retract = function()
			for i = 5, 0, -1 do
				reach = i / 6 * 0.92
				task.wait(1 / 60)
			end
			arm.Transparency, fist.Transparency = 1, 1
		end,
	})
	conn:Disconnect()
	arm:Destroy()
	fist:Destroy()
	if not ok then
		return Styles.strike(a, d, color, big)
	end
end

-- Kuro: big overhead cut that throws a crescent wave
Styles.blade_wave = function(a: Model?, d: Model?, color: Color3, big: boolean)
	local hand = a and a:FindFirstChild("RightHand") :: BasePart?
	if not hand or not root(d) then
		return Styles.beam(a, d, color, big)
	end
	local blade = neon({ Size = Vector3.new(0.15, 4.2, 0.6), Color = Color3.fromRGB(30, 30, 36), Material = Enum.Material.Metal })
	local edge = neon({ Size = Vector3.new(0.1, 4.2, 0.12), Color = color, Transparency = 0.2 })
	local at = Instance.new("Attachment")
	at.Parent = edge
	local aura = emitter(at, color, { Rate = 40, Speed = NumberRange.new(1, 3), Size = NumberSequence.new(0.5, 0) })
	local s1 = stick(blade, hand, CFrame.new(0, -2.3, 0))
	local s2 = stick(edge, hand, CFrame.new(0, -2.3, -0.33))
	local ok = signature(a, "blade_wave", {
		Fire = function()
			Sound.sfx("slash", 0.8, 0.9)
			aura.Rate = 0
			local from = center(a)
			local to = center(d)
			local look = CFrame.lookAt(from, to)
			local segs = {}
			for i = 1, 9 do
				local ang = math.rad((i - 5) * 16)
				segs[i] = { neon({ Size = Vector3.new(0.4, 1.6, 0.7), Color = i % 2 == 0 and Color3.new(1, 1, 1) or color, Transparency = 0.1 }), ang }
			end
			local t, T = 0, 0.32
			while t < T do
				t += task.wait()
				local k = math.min(1, t / T)
				local c = look * CFrame.new(0, 0, -(to - from).Magnitude * k)
				local rad = 2.5 + k * (big and 3 or 2)
				for _, sg in segs do
					sg[1].CFrame = c * CFrame.Angles(0, 0, sg[2]) * CFrame.new(0, rad, 0)
				end
			end
			for _, sg in segs do
				tween(sg[1], 0.2, { Transparency = 1 })
				Debris:AddItem(sg[1], 0.25)
			end
			VFX.impact(to, color, big and 1.7 or 1.3)
			local mark = neon({ Size = Vector3.new(0.2, 7, 0.3), CFrame = CFrame.lookAt(to, from) * CFrame.Angles(0, 0, math.rad(35)), Color = Color3.new(1, 1, 1) })
			tween(mark, 0.35, { Size = Vector3.new(0.05, 9, 0.05), Transparency = 1 })
			Debris:AddItem(mark, 0.4)
			task.spawn(VFX.flashHit, d)
		end,
	})
	s1()
	s2()
	blade:Destroy()
	edge:Destroy()
	if not ok then
		return Styles.beam(a, d, color, big)
	end
end

-- Kenji: spins a disc on the open palm and throws it sidearm
Styles.disc_throw = function(a: Model?, d: Model?, color: Color3, big: boolean)
	local hand = a and a:FindFirstChild("RightHand") :: BasePart?
	if not hand or not root(d) then
		return Styles.projectile(a, d, color, big)
	end
	local disc, unstick
	local ok = signature(a, "disc_throw", {
		Charge = function()
			Sound.sfx("power", 1.5, 0.6)
			disc = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 0.3, 0.3), Color = color, Transparency = 0.1 })
			local at = Instance.new("Attachment")
			at.Parent = disc
			emitter(at, color, { Rate = 50, Speed = NumberRange.new(2, 4), Size = NumberSequence.new(0.3, 0), Lifetime = NumberRange.new(0.15, 0.25) })
			unstick = stick(disc, hand, CFrame.new(0, -0.55, 0) * CFrame.Angles(0, 0, math.rad(90)), 30)
			tween(disc, 0.5, { Size = Vector3.new(0.12, big and 3.2 or 2.6, big and 3.2 or 2.6) }, Enum.EasingStyle.Sine)
		end,
		Fire = function()
			if not disc then
				return
			end
			unstick()
			Sound.sfx("blast", 1.3, 0.7)
			local p0 = disc.Position
			local p2 = center(d)
			local side = CFrame.lookAt(p0, p2).RightVector
			local p1 = (p0 + p2) / 2 + side * 6 + Vector3.new(0, 1, 0)
			local t, T, spin = 0, 0.4, 0
			while t < T do
				local dt = task.wait()
				t += dt
				spin += dt * 40
				local k = math.min(1, t / T)
				local pos = p0:Lerp(p1, k):Lerp(p1:Lerp(p2, k), k)
				disc.CFrame = CFrame.new(pos) * CFrame.Angles(0, spin, math.rad(90))
			end
			disc:Destroy()
			VFX.impact(p2, color, big and 1.6 or 1.2)
			local cut = neon({ Size = Vector3.new(7, 0.15, 0.3), CFrame = CFrame.lookAt(p2, p0) * CFrame.Angles(0, 0, math.rad(-15)), Color = Color3.new(1, 1, 1) })
			tween(cut, 0.3, { Size = Vector3.new(9, 0.05, 0.05), Transparency = 1 })
			Debris:AddItem(cut, 0.35)
			task.spawn(VFX.flashHit, d)
		end,
	})
	if disc and disc.Parent then
		disc:Destroy()
	end
	if not ok then
		return Styles.projectile(a, d, color, big)
	end
end

-- charged full-body punch: glow on the fist, leap in, crushing impact
Styles.titan_charge = function(a: Model?, d: Model?, color: Color3, big: boolean)
	local hand = a and a:FindFirstChild("RightHand") :: BasePart?
	local r, dr = root(a), root(d)
	if not hand or not r or not dr then
		return Styles.strike(a, d, color, big)
	end
	local home = r.CFrame
	local glow, unstick, ring
	local ok = signature(a, "titan_charge", {
		Charge = function()
			Sound.sfx("power", 0.7, 0.9)
			glow = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.4, Color = color, Transparency = 0.25 })
			local at = Instance.new("Attachment")
			at.Parent = glow
			emitter(at, color, { Rate = 80, Speed = NumberRange.new(-10, -6), Size = NumberSequence.new(0.5, 0), Lifetime = NumberRange.new(0.2, 0.35) })
			local light = Instance.new("PointLight")
			light.Color = color
			light.Range = 14
			light.Brightness = 5
			light.Parent = glow
			unstick = stick(glow, hand, CFrame.new(0, -0.2, 0))
			tween(glow, 0.9, { Size = Vector3.one * (big and 2.4 or 1.9) }, Enum.EasingStyle.Sine)
			ring = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 3, 3), CFrame = CFrame.new(r.Position - Vector3.new(0, 2.9, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = color, Transparency = 0.3 })
			tween(ring, 0.9, { Size = Vector3.new(0.2, 9, 9), Transparency = 0.7 })
			shake(0.25, 0.9)
		end,
		Dash = function()
			if ring then
				ring:Destroy()
			end
			dashTo(r, dr, 4, 0.3)
		end,
		Fire = function()
			if unstick then
				unstick()
			end
			if glow then
				glow:Destroy()
			end
			local pos = center(d)
			VFX.impact(pos, color, big and 2.2 or 1.8)
			local ball = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2, Position = pos, Color = color, Transparency = 0.15 })
			tween(ball, 0.45, { Size = Vector3.one * (big and 22 or 16), Transparency = 1 })
			Debris:AddItem(ball, 0.5)
			local wave = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 4, 4), CFrame = CFrame.new(pos - Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.new(1, 1, 1), Transparency = 0.1 })
			tween(wave, 0.5, { Size = Vector3.new(0.1, 40, 40), Transparency = 1 })
			Debris:AddItem(wave, 0.55)
			shake(1.5, 0.4)
			task.spawn(VFX.flashHit, d)
		end,
	})
	if glow and glow.Parent then
		glow:Destroy()
	end
	if ring and ring.Parent then
		ring:Destroy()
	end
	if not ok then
		return Styles.strike(a, d, color, big)
	end
	tween(r, 0.3, { CFrame = home }, Enum.EasingStyle.Quad).Completed:Wait()
end

-- Body animation for a level-learned mode such as Godspeed (form.anim): sparks burst at its Fire marker
function VFX.formAnim(model: Model?, name: string, color: Color3)
	signature(model, name, {
		Fire = function()
			local pos = center(model)
			Sound.sfx("power", 1.2, 0.9)
			for _ = 1, 10 do
				local a = pos + Vector3.new(math.random(-3, 3), math.random(-2, 4), math.random(-3, 3))
				local b = a + Vector3.new(math.random(-4, 4), math.random(-4, 4), math.random(-4, 4))
				local bolt = neon({ Size = Vector3.new(0.15, 0.15, (b - a).Magnitude), CFrame = CFrame.lookAt((a + b) / 2, b), Color = math.random() < 0.5 and color or Color3.new(1, 1, 1) })
				tween(bolt, 0.25, { Transparency = 1 })
				Debris:AddItem(bolt, 0.3)
			end
			shake(0.6, 0.3)
		end,
	})
end

-- per-move motions and element looks (Shared.MoveFX); moves it doesn't know fall back to the styles above
local MoveFX = require(script.Parent.MoveFX)
MoveFX.init({
	neon = neon,
	emitter = emitter,
	anchorAt = anchorAt,
	shake = shake,
	root = root,
	center = center,
	impact = VFX.impact,
	flashHit = VFX.flashHit,
})

-- Plays a move. big = super effective / crit / high-power for extra punch.
-- moveId / userId (the attacker's character id) pick a dedicated effect from MoveFX when there is one.
function VFX.move(style: string, attacker: Model?, defender: Model?, color: Color3, big: boolean, animId: string?, moveId: string?, userId: string?)
	if attacker then
		VFX.playAnim(attacker, animId)
	end
	if moveId and MoveFX.config(moveId, userId) then
		if MoveFX.play(moveId, userId, attacker, defender, big) then
			return
		end
	end
	local sfx = STYLE_SFX[style]
	if sfx and sfx ~= "hit" then
		Sound.sfx(sfx, 0.95 + math.random() * 0.15)
	end
	local f = Styles[style] or Styles.strike
	-- Blender body animation for this style (Data.Animations): start it, and begin the effect at its "Fire" marker
	if attacker and GENERIC_ANIM[style] and AnimData.raw[style] then
		local ended = VFX.playKeyframes(attacker, style)
		if ended then
			local fireAt = AnimData.raw[style].markers.Fire or 0
			-- melee styles dash first (~0.18 s), so start them a bit before the hit pose
			local lead = (style == "strike" or style == "slash" or style == "barrage") and 0.2 or 0
			task.wait(math.max(0, fireAt - lead))
		end
	end
	local ok, err = pcall(f, attacker, defender, color, big)
	if not ok then
		warn("[VFX]", err)
	end
end

function VFX.miss(attacker: Model?, defender: Model?)
	local r = root(defender)
	if r then
		local home = r.CFrame
		tween(r, 0.12, { CFrame = home * CFrame.new(4, 0, 0) }).Completed:Wait()
		tween(r, 0.2, { CFrame = home })
	end
end

function VFX.transform(model: Model?, color: Color3)
	local pos = center(model)
	local ground = pos - Vector3.new(0, 3, 0)
	Sound.sfx("power", 0.8)
	local pillar = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(80, 1, 1), CFrame = CFrame.new(ground + Vector3.new(0, 40, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = color, Transparency = 0.1 })
	tween(pillar, 0.5, { Size = Vector3.new(80, 12, 12) })
	shake(0.5, 1.2)
	local at = anchorAt(pos)
	emitter(at, color, { Texture = FIRE, Speed = NumberRange.new(20, 40), Size = NumberSequence.new(3, 0), Lifetime = NumberRange.new(0.5, 1) }):Emit(80)
	task.wait(0.6)
	for i = 1, 3 do
		local wave = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 4, 4), CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.rad(90)), Color = i == 2 and Color3.new(1, 1, 1) or color, Transparency = 0.1 })
		tween(wave, 0.6, { Size = Vector3.new(0.1, 60, 60), Transparency = 1 })
		Debris:AddItem(wave, 0.65)
		task.wait(0.1)
	end
	shake(1.4, 0.4)
	tween(pillar, 0.4, { Size = Vector3.new(80, 0.1, 0.1), Transparency = 1 })
	Debris:AddItem(pillar, 0.45)
	task.wait(0.4)
end

function VFX.faint(model: Model?)
	local r = root(model)
	if not r or not model then
		return
	end
	local home = r.CFrame
	Sound.sfx("faint")
	tween(r, 0.6, { CFrame = home * CFrame.new(0, -2.2, 0) * CFrame.Angles(math.rad(-80), 0, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") or p:IsA("Decal") then
			tween(p, 0.9, { Transparency = 1 })
		end
	end
	local at = anchorAt(r.Position)
	emitter(at, Color3.fromRGB(200, 200, 220), { Texture = SMOKE, LightEmission = 0, Size = NumberSequence.new(2, 5), Speed = NumberRange.new(2, 6) }):Emit(16)
	task.wait(0.9)
end


function VFX.entrance(model: Model?, color: Color3?)
	local r = root(model)
	if not r then
		return
	end
	local c = color or Color3.fromRGB(255, 255, 255)
	local ground = r.Position - Vector3.new(0, 3, 0)
	local pillar = neon({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(20, 6, 6), CFrame = CFrame.new(ground + Vector3.new(0, 10, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = c, Transparency = 0.2 })
	tween(pillar, 0.45, { Size = Vector3.new(20, 0.1, 0.1), Transparency = 1 })
	Debris:AddItem(pillar, 0.5)
	local at = anchorAt(r.Position)
	emitter(at, c):Emit(30)
end

---------------------------------------------------------------------------
-- Aniball: recall beam, throw and send-out
---------------------------------------------------------------------------
local function setLTM(model: Model?, v: number)
	if not model then
		return
	end
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") or p:IsA("Decal") then
			p.LocalTransparencyModifier = v
		end
	end
end

function VFX.show(model)
	setLTM(model, 0)
end

function VFX.hide(model: Model?)
	setLTM(model, 1)
end

local function handPos(trainer: Model): Vector3
	local h = trainer:FindFirstChild("RightHand") :: BasePart?
	if h then
		return h.Position
	end
	return center(trainer) + Vector3.new(0, 1.5, 0)
end

local RECALL_RED = Color3.fromRGB(255, 60, 70)

-- red beam from the trainer's ball pulls the character back in
function VFX.recall(model: Model?, trainer: Model?)
	if not model or not trainer then
		return
	end
	local from = handPos(trainer)
	local to = center(model)
	pcall(Sound.sfx, "power")
	local hl = Instance.new("Highlight")
	hl.FillColor = RECALL_RED
	hl.FillTransparency = 0.1
	hl.OutlineColor = Color3.new(1, 1, 1)
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = model
	local len = (to - from).Magnitude
	local beam = neon({ Size = Vector3.new(0.5, 0.5, len), CFrame = CFrame.lookAt((from + to) / 2, to), Color = RECALL_RED, Transparency = 0.15 })
	local orb = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 6, CFrame = CFrame.new(to), Color = RECALL_RED, Transparency = 0.35 })
	for i = 1, 10 do
		setLTM(model, i / 10)
		beam.Transparency = 0.15 + (i % 2) * 0.25
		task.wait(0.03)
	end
	hl:Destroy()
	tween(orb, 0.35, { Size = Vector3.one * 0.6, CFrame = CFrame.new(from) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	tween(beam, 0.35, { Transparency = 1, Size = Vector3.new(0.05, 0.05, len) })
	task.wait(0.37)
	orb:Destroy()
	beam:Destroy()
	setLTM(model, 1)
end

local BALL_TEMPLATE = script.Parent.Parent:FindFirstChild("AniballTemplate")
local function makeBall(pos: Vector3, scale: number?): Model
	if BALL_TEMPLATE then
		local m = BALL_TEMPLATE:Clone()
		m.Name = "Aniball"
		if scale and scale ~= 1 then
			m:ScaleTo(scale)
		end
		m:PivotTo(CFrame.new(pos))
		m.Parent = holder
		return m
	end
	local m = Instance.new("Model")
	m.Name = "Aniball"
	local function bp(props)
		local p = neon(props)
		p.Material = Enum.Material.SmoothPlastic
		p.Parent = m
		return p
	end
	local top = bp({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.3, CFrame = CFrame.new(pos), Color = Color3.fromRGB(230, 50, 60), Name = "Top" })
	m.PrimaryPart = top
	m.Parent = holder
	return m
end

-- trainer throws an Aniball; it pops open and the character appears
function VFX.sendOut(trainer: Model?, model: Model?, color: Color3?)
	local r = root(model)
	if not r or not model then
		return
	end
	local c = color or Color3.new(1, 1, 1)
	if not trainer then
		setLTM(model, 0)
		VFX.entrance(model, c)
		return
	end
	setLTM(model, 1)
	-- little throwing lunge
	local tr = root(trainer)
	if tr and tr.Anchored then
		local home = tr.CFrame
		tween(tr, 0.12, { CFrame = home * CFrame.new(0, 0, -0.8) * CFrame.Angles(math.rad(-8), 0, 0) })
		task.delay(0.2, function()
			tween(tr, 0.2, { CFrame = home })
		end)
	end
	local from = handPos(trainer) + Vector3.new(0, 0.6, 0)
	local land = r.Position - Vector3.new(0, 1.5, 0)
	local ball = makeBall(from)
	local mid = (from + land) / 2 + Vector3.new(0, 7, 0)
	pcall(Sound.sfx, "slash")
	local n = 16
	for i = 1, n do
		local t = i / n
		local p = (1 - t) ^ 2 * from + 2 * (1 - t) * t * mid + t ^ 2 * land
		ball:PivotTo(CFrame.new(p) * CFrame.Angles(i * 0.7, i * 0.3, 0))
		task.wait(0.022)
	end
	-- pop!
	pcall(Sound.sfx, "power")
	local flash = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1, CFrame = CFrame.new(land + Vector3.new(0, 1.5, 0)), Color = Color3.new(1, 1, 1), Transparency = 0.1 })
	tween(flash, 0.3, { Size = Vector3.one * 8, Transparency = 1 })
	Debris:AddItem(flash, 0.35)
	ball:Destroy()
	local at = anchorAt(land + Vector3.new(0, 1.5, 0))
	emitter(at, c):Emit(26)
	for i = 1, 8 do
		setLTM(model, 1 - i / 8)
		task.wait(0.03)
	end
	setLTM(model, 0)
	VFX.entrance(model, c)
end

-- Capture: the trainer throws an Aniball, it opens, pulls the target in as red light, drops,
-- wobbles once per shake and then either clicks shut (caught) or bursts open (escaped).
function VFX.recruit(thrower: Model?, target: Model?, shakes: number, success: boolean)
	local tgtRoot = root(target)
	local to = tgtRoot and tgtRoot.Position or center(target)
	local RED = Color3.fromRGB(255, 70, 80)
	local SCALE = 2
	-- throw pose
	local tr = root(thrower)
	if tr and tr.Anchored then
		local home = tr.CFrame
		tween(tr, 0.14, { CFrame = home * CFrame.new(0, 0.2, -1) * CFrame.Angles(math.rad(-14), 0, 0) })
		task.delay(0.28, function()
			tween(tr, 0.25, { CFrame = home })
		end)
	end
	local from = (thrower and handPos(thrower) or (to + Vector3.new(0, 4, 12))) + Vector3.new(0, 0.8, 0)
	local flat = Vector3.new(from.X - to.X, 0, from.Z - to.Z)
	local toward = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(0, 0, 1)
	local hover = to + toward * 2.4 + Vector3.new(0, 1.2, 0)
	local ball = makeBall(from, SCALE)
	-- remember every part's place relative to the ball, so the cap can hinge open
	local pivot0 = ball:GetPivot()
	local rel = {}
	for _, p in ball:GetDescendants() do
		if p:IsA("BasePart") then
			rel[p] = pivot0:ToObjectSpace(p.CFrame)
		end
	end
	local cap = ball:FindFirstChild("Cap") :: BasePart?
	local button = ball:FindFirstChild("Button") :: BasePart?
	local R = 0.73 * SCALE
	local function place(cf: CFrame, open: number)
		for p, r in rel do
			if p == cap and open > 0 then
				local hinge = CFrame.new(0, 0, -R)
				p.CFrame = cf * hinge * CFrame.Angles(-math.rad(80) * open, 0, 0) * hinge:Inverse() * r
			else
				p.CFrame = cf * r
			end
		end
	end
	local function facing(pos: Vector3): CFrame
		-- button (+Z of the ball) turned toward the thrower
		return CFrame.lookAt(pos, pos - toward)
	end
	-- arc with spin
	pcall(Sound.sfx, "slash", 1.2)
	local mid = (from + hover) / 2 + Vector3.new(0, 9, 0)
	local n = 22
	for i = 1, n do
		local t = i / n
		local p = (1 - t) ^ 2 * from + 2 * (1 - t) * t * mid + t ^ 2 * hover
		place(CFrame.new(p) * CFrame.Angles(i * 0.9, 0, i * 0.35), 0)
		task.wait(0.02)
	end
	-- bonk + open
	pcall(Sound.sfx, "hit", 1.5, 0.7)
	local base = facing(hover)
	for i = 1, 6 do
		place(base, i / 6)
		task.wait(0.02)
	end
	-- red light pulls the target in
	pcall(Sound.sfx, "power", 1.3)
	local hl
	if target then
		hl = Instance.new("Highlight")
		hl.FillColor = RED
		hl.FillTransparency = 0.1
		hl.OutlineColor = Color3.new(1, 1, 1)
		hl.Adornee = target
		hl.Parent = holder
	end
	local beam = neon({ Size = Vector3.new(0.6, 0.6, (to - hover).Magnitude), CFrame = CFrame.lookAt((to + hover) / 2, to), Color = RED, Transparency = 0.3 })
	local glow = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 6, Position = to, Color = RED, Transparency = 0.35 })
	task.wait(0.25)
	if target then
		for i = 1, 6 do
			setLTM(target, i / 6)
			task.wait(0.03)
		end
		setLTM(target, 1)
	end
	if hl then
		hl:Destroy()
	end
	tween(glow, 0.35, { Position = hover, Size = Vector3.one * 0.6, Transparency = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	tween(beam, 0.35, { Size = Vector3.new(0.1, 0.1, 0.1), CFrame = CFrame.new(hover), Transparency = 1 })
	task.wait(0.36)
	glow:Destroy()
	beam:Destroy()
	-- snap shut with a flash
	for i = 5, 0, -1 do
		place(base, i / 6)
		task.wait(0.015)
	end
	pcall(Sound.sfx, "hit", 1.8, 0.6)
	local flash = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.5, Position = hover, Color = Color3.new(1, 1, 1), Transparency = 0.2 })
	tween(flash, 0.25, { Size = Vector3.one * 4.5, Transparency = 1 })
	Debris:AddItem(flash, 0.3)
	-- drop and bounce
	local groundY = (tgtRoot and (tgtRoot.Position.Y - (target :: Model):GetExtentsSize().Y / 2) or (to.Y - 2.5)) + R
	local groundPos = Vector3.new(hover.X, groundY, hover.Z)
	for _, h in { 0, 1.1, 0.4 } do
		local top = groundPos + Vector3.new(0, h, 0)
		local start = base.Position
		local steps = h == 0 and 8 or 7
		for i = 1, steps do
			local t = i / steps
			local y
			if h == 0 then
				y = start.Y + (groundPos.Y - start.Y) * t * t
			else
				y = groundPos.Y + h * 4 * t * (1 - t)
			end
			place(facing(Vector3.new(groundPos.X, y, groundPos.Z)), 0)
			task.wait(0.02)
		end
		base = facing(groundPos)
		pcall(Sound.sfx, "hit", 2, 0.35)
	end
	place(base, 0)
	-- wobbles: the button glows red on each one
	local btnColor = button and button.Color
	local pivotLow = base * CFrame.new(0, -R, 0)
	for k = 1, math.max(0, shakes) do
		task.wait(0.45)
		if button then
			button.Color = RED
		end
		pcall(Sound.sfx, "hit", 1.6, 0.5)
		for _, ang in { 0.35, -0.35, 0.2, -0.2, 0 } do
			local cf = pivotLow * CFrame.Angles(0, 0, ang) * CFrame.new(0, R, 0)
			for i = 1, 3 do
				place(cf, 0)
				task.wait(0.025)
			end
		end
		if button and btnColor then
			button.Color = btnColor
		end
	end
	task.wait(0.5)
	if success then
		-- click! stars burst out
		pcall(Sound.sfx, "levelUp")
		if button then
			button.Color = Color3.fromRGB(255, 230, 90)
		end
		local starColor = Color3.fromRGB(255, 220, 80)
		for i = 1, 3 do
			local star = neon({ Size = Vector3.new(0.7, 0.7, 0.15), CFrame = CFrame.new(groundPos), Color = starColor })
			local dir = CFrame.Angles(0, math.rad(-60 + (i - 1) * 60), 0) * CFrame.lookAt(Vector3.zero, toward)
			local goal = groundPos + dir.LookVector * 1.8 + Vector3.new(0, 3 + i * 0.3, 0)
			tween(star, 0.6, { CFrame = CFrame.new(goal) * CFrame.Angles(0, 0, math.rad(180)), Size = Vector3.new(1, 1, 0.15) })
			task.delay(0.6, function()
				tween(star, 0.4, { Transparency = 1, Size = Vector3.new(0.2, 0.2, 0.1) })
				Debris:AddItem(star, 0.45)
			end)
		end
		local at = anchorAt(groundPos + Vector3.new(0, 0.5, 0))
		emitter(at, starColor, { Speed = NumberRange.new(8, 16), Acceleration = Vector3.new(0, -18, 0) }):Emit(40)
		task.wait(1.1)
		for i = 1, 8 do
			for p in rel do
				p.Transparency = i / 8
			end
			task.wait(0.03)
		end
		ball:Destroy()
	else
		-- it breaks free
		pcall(Sound.sfx, "blast", 1.1)
		for i = 1, 4 do
			place(base, i / 4)
			task.wait(0.02)
		end
		local burst = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1, Position = groundPos + Vector3.new(0, 1, 0), Color = Color3.new(1, 1, 1), Transparency = 0.1 })
		tween(burst, 0.3, { Size = Vector3.one * 9, Transparency = 1 })
		Debris:AddItem(burst, 0.35)
		local rglow = neon({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.8, Position = groundPos, Color = RED, Transparency = 0.2 })
		tween(rglow, 0.3, { Position = to, Size = Vector3.one * 6, Transparency = 0.6 })
		Debris:AddItem(rglow, 0.45)
		task.wait(0.25)
		ball:Destroy()
		if target then
			for i = 1, 6 do
				setLTM(target, 1 - i / 6)
				task.wait(0.03)
			end
			setLTM(target, 0)
			VFX.entrance(target, RED)
		end
	end
	task.wait(0.2)
end

return VFX
