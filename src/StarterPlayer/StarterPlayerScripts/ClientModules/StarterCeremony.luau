--[[
	STARTER CEREMONY: choosing your first partner
	=============================================
	Built from the two reference games ph sent:
	  * Animon: the choice happens in a cosmic void. Big capsules float and spin among the stars; the one
	    you look at flies behind a pedestal, snaps open and its starter beams out, says a line in a comic
	    bubble and gets a quick cut-in. A slanted "CHOOSE <name>" banner in the starter's color sits at the
	    bottom with < > on each side, a MISSION badge sits top-left. Picking shows the name as a big title.
	  * Brick Bronze: a strip with all three starters on their type colors (click one to jump to it), and
	    the professor asks "So you'd like X, the Y-type Animon?" with YES / NO before anything is final.
	Everything is local to this player: the void is built far above the map and removed afterwards.
	The server is told only at the end (StarterChoose); it then plays the professor and the rival scene.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local M = ReplicatedStorage:WaitForChild("Mastermons")
local Characters = require(M.Data.Characters)
local TypeChart = require(M.Data.TypeChart)
local Moves = require(M.Data.Moves)
local World = require(M.Data.World)
local Net = require(M.Shared.Net)
local VFX = require(M.Shared.VFX)
local Sound = require(M.Shared.Sound)
local Settings = require(M.Shared.Settings)
local UI = require(script.Parent.UIKit)
local Cam = require(script.Parent.CameraController)

local T = UI.Theme
local COMIC = Enum.Font.Bangers
local player = Players.LocalPlayer

local Ceremony = {}
Ceremony.isOpen = false
Ceremony.onOpen = nil :: (() -> ())?
Ceremony.onClose = nil :: (() -> ())?

-- where the void is built (local only, far above anything in the map)
local VOID = Vector3.new(0, 3200, 0)

local ABILITY_TEXT = {
	Guts = "Attack rises when HP is low.",
	Regenerator = "Recovers a little HP every turn.",
	ThickSkin = "Takes less damage from every hit.",
	Swift = "Moves first more often.",
	Focused = "Lands critical hits more often.",
	Intimidate = "Lowers the foe's Attack when it enters.",
	Rage = "Enters an angry mode at half HP.",
}

-- what each starter says when it comes out, and when you pick it
local LINES = {
	riku = { hello = "I'M GONNA BE THE STRONGEST!", picked = "LET'S SET SAIL, PARTNER!" },
	rensuke = { hello = "WATCH THIS, I'M FAST!", picked = "YOU WON'T REGRET IT!" },
	kuro = { hello = "...LEAVE IT TO ME.", picked = "I'LL PROTECT YOU." },
}
local DEFAULT_LINES = { hello = "HERE I GO!", picked = "LET'S DO THIS!" }

local function tween(inst: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function setLTM(model: Instance?, v: number)
	if not model then
		return
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			d.LocalTransparencyModifier = v
		end
	end
end

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

local function shortName(id: string): string
	local c = Characters.List[id]
	return c and string.split(c.name, ",")[1] or id
end

-- Matchups inside the starter triangle (who this one beats / who beats it)
local function matchups(sid: string): ({ string }, { string })
	local c = Characters.List[sid]
	local strong, weak = {}, {}
	for _, other in World.Starters do
		local oc = Characters.List[other]
		if other ~= sid and oc then
			for _, t in c.types do
				if TypeChart.multiplier(t, oc.types) > 1 and not table.find(strong, oc.types[1]) then
					table.insert(strong, oc.types[1])
				end
			end
			for _, t in oc.types do
				if TypeChart.multiplier(t, c.types) > 1 and not table.find(weak, oc.types[1]) then
					table.insert(weak, oc.types[1])
				end
			end
		end
	end
	return strong, weak
end

---------------------------------------------------------------------------
-- The cosmic void: a dark shell, stars at different depths (they drift with parallax when the camera
-- sways), soft nebula glows, floating rocks and a pedestal in the middle.
---------------------------------------------------------------------------
local function buildVoid(stage: Folder, rng: Random): { rocks: { { p: BasePart, axis: Vector3, r: number, a: number, s: number, y: number } }, stars: { BasePart } }
	local C = VOID
	local half, thick = 130, 6
	local shellColor = Color3.fromRGB(9, 5, 22)
	for _, d in { Vector3.xAxis, -Vector3.xAxis, Vector3.yAxis, -Vector3.yAxis, Vector3.zAxis, -Vector3.zAxis } do
		local size = Vector3.new(
			d.X ~= 0 and thick or half * 2 + thick * 2,
			d.Y ~= 0 and thick or half * 2 + thick * 2,
			d.Z ~= 0 and thick or half * 2 + thick * 2
		)
		local wall = part({ Size = size, CFrame = CFrame.new(C + d * (half + thick / 2)), Color = shellColor }, stage)
		wall.CastShadow = true -- keeps the sun out: the inside is a dark void
	end

	local stars = {}
	local starColors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(210, 200, 255), Color3.fromRGB(170, 220, 255), Color3.fromRGB(255, 200, 240) }
	for _ = 1, 240 do
		local dir = rng:NextUnitVector()
		if dir.Z < -0.55 then
			dir = Vector3.new(dir.X, dir.Y, -dir.Z) -- keep most stars in front of the camera
		end
		local s = rng:NextNumber(0.25, 0.95)
		local star = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * s, Material = Enum.Material.Neon,
			Color = starColors[rng:NextInteger(1, #starColors)], CFrame = CFrame.new(C + dir * rng:NextNumber(45, 118)) }, stage)
		table.insert(stars, star)
	end
	-- nebula glows
	local nebula = { Color3.fromRGB(150, 60, 255), Color3.fromRGB(255, 70, 200), Color3.fromRGB(60, 110, 255), Color3.fromRGB(120, 40, 200) }
	for i = 1, 11 do
		local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.5, 0.7), rng:NextNumber(0.2, 1)).Unit
		part({ Shape = Enum.PartType.Ball, Size = Vector3.one * rng:NextNumber(45, 95), Material = Enum.Material.Neon, Transparency = 0.955,
			Color = nebula[(i % #nebula) + 1], CFrame = CFrame.new(C + dir * rng:NextNumber(85, 110)) }, stage)
	end
	-- floating rocks orbiting the stage
	local rocks = {}
	for _ = 1, 16 do
		local sz = rng:NextNumber(0.6, 2.4)
		local rock = part({ Size = Vector3.new(sz, sz * rng:NextNumber(0.6, 1.2), sz * rng:NextNumber(0.6, 1.3)), Material = Enum.Material.Slate,
			Color = Color3.fromRGB(rng:NextInteger(40, 70), rng:NextInteger(36, 56), rng:NextInteger(66, 96)), CFrame = CFrame.new(C) }, stage)
		rock.CastShadow = true
		table.insert(rocks, { p = rock, axis = rng:NextUnitVector(), r = rng:NextNumber(20, 38), a = rng:NextNumber(0, math.pi * 2),
			s = rng:NextNumber(0.04, 0.12) * (rng:NextNumber() < 0.5 and -1 or 1), y = rng:NextNumber(-6, 10) })
	end

	-- pedestal
	part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.9, 7.4, 7.4), CFrame = CFrame.new(C) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(46, 40, 78), Material = Enum.Material.Metal }, stage)
	part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 7.9, 7.9), CFrame = CFrame.new(C + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(190, 150, 255), Material = Enum.Material.Neon }, stage)
	part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.2, 5.2, 5.2), CFrame = CFrame.new(C - Vector3.new(0, 1.4, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(30, 26, 54), Material = Enum.Material.Metal }, stage)
	local under = part({ Size = Vector3.new(1, 1, 1), Transparency = 1, CFrame = CFrame.new(C + Vector3.new(0, 6, -6)) }, stage)
	local key = Instance.new("PointLight")
	key.Range, key.Brightness, key.Color = 20, 0.9, Color3.fromRGB(235, 228, 255)
	key.Parent = under
	local back = part({ Size = Vector3.new(1, 1, 1), Transparency = 1, CFrame = CFrame.new(C + Vector3.new(0, 4, 5)) }, stage)
	local rim = Instance.new("PointLight")
	rim.Range, rim.Brightness, rim.Color = 18, 1.6, Color3.fromRGB(170, 110, 255)
	rim.Parent = back
	return { rocks = rocks, stars = stars }
end

---------------------------------------------------------------------------
-- Capsule pods: two halves that split apart. Positions are driven every frame (see the loop in open()).
---------------------------------------------------------------------------
type PodPart = { p: BasePart, off: CFrame, half: number }
type Pod = {
	id: string, color: Color3, parts: { PodPart }, glow: BasePart, light: PointLight,
	pos: Vector3, goal: Vector3, yaw: number, spin: number, open: number, goalOpen: number, phase: number, alpha: number, goalAlpha: number,
}

local function makePod(stage: Folder, id: string, color: Color3, start: Vector3, phase: number): Pod
	local parts: { PodPart } = {}
	local function add(props: { [string]: any }, off: CFrame, halfSign: number): BasePart
		local p = part(props, stage)
		table.insert(parts, { p = p, off = off, half = halfSign })
		return p
	end
	local vert = CFrame.Angles(0, 0, math.rad(90)) -- cylinders run along X; this stands them up
	local metal = Color3.fromRGB(62, 62, 78)
	for _, h in { 1, -1 } do
		add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(3.3, 4.6, 4.6), Color = metal, Material = Enum.Material.Metal }, CFrame.new(0, 1.75 * h, 0) * vert, h)
		add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.55, 5.1, 5.1), Color = color, Material = Enum.Material.SmoothPlastic }, CFrame.new(0, 3.5 * h, 0) * vert, h)
		add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.28, 4.9, 4.9), Color = color, Material = Enum.Material.Neon }, CFrame.new(0, 0.32 * h, 0) * vert, h)
		add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 3.2, 3.2), Color = color:Lerp(Color3.new(1, 1, 1), 0.3), Material = Enum.Material.Neon }, CFrame.new(0, 3.82 * h, 0) * vert, h)
		-- side lights
		for k = 0, 3 do
			local a = k * math.pi / 2 + math.pi / 4
			add({ Size = Vector3.new(0.5, 1.1, 0.3), Color = color, Material = Enum.Material.Neon }, CFrame.Angles(0, a, 0) * CFrame.new(0, 2.1 * h, -2.32), h)
		end
	end
	-- the "eye" on the front of the top half
	add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.35, 2.1, 2.1), Color = Color3.fromRGB(24, 24, 32), Material = Enum.Material.Metal }, CFrame.new(0, 1.6, -2.3) * CFrame.Angles(0, math.rad(90), 0), 1)
	local lens = add({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.35, Color = color, Material = Enum.Material.Neon }, CFrame.new(0, 1.6, -2.42), 1)
	local light = Instance.new("PointLight")
	light.Range, light.Brightness, light.Color = 10, 1.2, color
	light.Parent = lens
	-- inner glow, visible when the halves are apart
	local glow = add({ Shape = Enum.PartType.Ball, Size = Vector3.one * 3.8, Color = color:Lerp(Color3.new(1, 1, 1), 0.35), Material = Enum.Material.Neon, Transparency = 1 }, CFrame.new(), 0)
	return {
		id = id, color = color, parts = parts, glow = glow, light = light,
		pos = start, goal = start, yaw = phase * 3, spin = 0.6, open = 0, goalOpen = 0, phase = phase, alpha = 0, goalAlpha = 0,
	}
end

local function updatePod(pod: Pod, dt: number, now: number, faceYaw: number?)
	local k = 1 - math.exp(-dt * 3.2)
	pod.pos = pod.pos:Lerp(pod.goal, k)
	pod.open += (pod.goalOpen - pod.open) * (1 - math.exp(-dt * 7))
	pod.alpha += (pod.goalAlpha - pod.alpha) * (1 - math.exp(-dt * 5))
	if faceYaw then
		-- turn to face the camera (shortest way)
		local d = (faceYaw - pod.yaw + math.pi) % (math.pi * 2) - math.pi
		pod.yaw += d * (1 - math.exp(-dt * 5))
	else
		pod.yaw += pod.spin * dt
	end
	local bob = math.sin(now * 1.3 + pod.phase) * 0.45
	local tiltAmt = faceYaw and 0 or 0.22
	local cf = CFrame.new(pod.pos + Vector3.new(0, bob, 0)) * CFrame.Angles(math.sin(now * 0.7 + pod.phase) * tiltAmt, pod.yaw, math.cos(now * 0.6 + pod.phase) * tiltAmt)
	local spread = pod.open * 2.6
	for _, pp in pod.parts do
		local o = pp.off
		if pp.half ~= 0 then
			o = CFrame.new(0, pp.half * spread, 0) * CFrame.Angles(pp.half * pod.open * -0.25, 0, 0) * o
		end
		pp.p.CFrame = cf * o
		if pp.p ~= pod.glow then
			pp.p.LocalTransparencyModifier = 1 - pod.alpha
		end
	end
	pod.glow.Transparency = 1 - math.clamp(pod.open, 0, 1) * 0.55 * pod.alpha
	pod.light.Brightness = 1.2 + pod.open * 2
end

---------------------------------------------------------------------------
-- small UI pieces in the comic style
---------------------------------------------------------------------------
-- an outline around the letters (UI.stroke outlines the box instead)
local function textStroke(color: Color3?, thickness: number?): UIStroke
	local s = UI.stroke(color or Color3.new(0, 0, 0), thickness or 3, 0)
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.LineJoinMode = Enum.LineJoinMode.Round
	return s
end

local function comicText(props: { [string]: any }, strokeColor: Color3?, thickness: number?): TextLabel
	props.BackgroundTransparency = 1
	props.Font = props.Font or COMIC
	props.TextScaled = true
	props.TextColor3 = props.TextColor3 or Color3.new(1, 1, 1)
	local l = UI.new("TextLabel", props, { textStroke(strokeColor, thickness) })
	return l
end

-- white comic speech bubble with a tail; returns the frame and a setter for its text
local function speechBubble(parent: Instance): (Frame, (string) -> ())
	local holder = UI.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Size = UDim2.fromOffset(230, 92), ZIndex = 14, Visible = false, Parent = parent })
	local box = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.new(1, 0, 1, -16), Rotation = -3, ZIndex = 15, Parent = holder },
		{ UI.corner(14), UI.stroke(Color3.new(0, 0, 0), 3, 0) })
	local tail = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 24, 1, -18), Size = UDim2.fromOffset(20, 20),
		Rotation = 45, ZIndex = 14, Parent = holder }, { UI.stroke(Color3.new(0, 0, 0), 3, 0) })
	local _ = tail
	local text = UI.new("TextLabel", { BackgroundTransparency = 1, Font = COMIC, TextScaled = true, TextColor3 = Color3.fromRGB(20, 20, 26), Text = "",
		Size = UDim2.new(1, -20, 1, -14), Position = UDim2.fromOffset(10, 7), ZIndex = 16, Parent = box })
	local scale = UI.new("UIScale", { Scale = 1, Parent = holder })
	local function set(s: string)
		text.Text = s
		holder.Visible = true
		scale.Scale = 0.4
		tween(scale, 0.28, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	return holder, set
end

---------------------------------------------------------------------------
function Ceremony.open(startId: string)
	if Ceremony.isOpen then
		return
	end
	local char = player.Character
	local myRoot = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not myRoot or not hum then
		return
	end
	Ceremony.isOpen = true
	if Ceremony.onOpen then
		Ceremony.onOpen()
	end

	local oldSpeed, oldJump = hum.WalkSpeed, hum.JumpPower
	hum.WalkSpeed = 0
	hum.JumpPower = 0

	local rng = Random.new()
	local order = table.clone(World.Starters)
	local n = #order
	local C = VOID
	local pedTop = C.Y + 0.45

	-- UI first, so the warp can cover the build
	local sg = UI.screen("StarterCeremony", 25)
	local warp = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 60, Parent = sg })
	-- warp in: speed lines rush toward the center, then a white flash
	local lines = {}
	for i = 1, 26 do
		local a = (i / 26) * 360 + rng:NextNumber(-6, 6)
		local l = UI.new("Frame", { BackgroundColor3 = i % 3 == 0 and Color3.fromRGB(190, 150, 255) or Color3.new(1, 1, 1), BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 0, 0, rng:NextInteger(3, 7)), Rotation = a, BackgroundTransparency = 0.1, ZIndex = 59, Parent = sg })
		table.insert(lines, l)
		task.delay(rng:NextNumber(0, 0.25), function()
			tween(l, 0.35, { Size = UDim2.new(1.2, 0, 0, l.Size.Y.Offset) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		end)
	end
	Sound.sfx("power", 0.8)
	task.wait(0.4)
	tween(warp, 0.22, { BackgroundTransparency = 0 }).Completed:Wait()
	for _, l in lines do
		l:Destroy()
	end

	-- build the void behind the white
	local stage = Instance.new("Folder")
	stage.Name = "StarterCeremony"
	stage.Parent = workspace
	local void = buildVoid(stage, rng)
	player:SetAttribute("CosmicScene", true)

	-- camera: the starter stands a little left of center, the info card fills the right
	local eye0 = C + Vector3.new(0, 4.6, -18)
	local look0 = C + Vector3.new(0, 2.9, 0)
	local R = CFrame.lookAt(eye0, look0).RightVector
	local baseEye, baseLook = eye0 + R * 3.2, look0 + R * 3.2
	local shotEye, shotLook = baseEye, baseLook
	Cam.setMode("scene", CFrame.lookAt(baseEye - (baseLook - baseEye).Unit * 10 + Vector3.new(0, 3, 0), baseLook))
	local faceYaw = 0 -- pods look toward -Z, at the camera

	local slotCenter = C + Vector3.new(0, 6.8, 9.5)
	local function slotFor(k: number): Vector3
		if k == 0 then
			return slotCenter
		elseif k == 1 then
			return C + R * 11 + Vector3.new(0, 9, 12)
		elseif k == n - 1 then
			return C - R * 12.5 + Vector3.new(0, 7, 10)
		end
		return C + Vector3.new((k % 2 == 0 and -1 or 1) * 18, 9, 18)
	end

	-- starters and pods
	local cache = ReplicatedStorage:WaitForChild("RigCache", 10)
	local entries = {}
	for i, sid in order do
		local c = Characters.List[sid]
		local color = TypeChart.color(c.types[1])
		local pod = makePod(stage, sid, color, C + Vector3.new((i - (n + 1) / 2) * 14, 30, 40), i * 1.7)
		local src = cache and cache:WaitForChild(sid, 8)
		local rig: Model? = nil
		local home: CFrame? = nil
		if src then
			rig = (src :: Model):Clone()
			for _, d in (rig :: Model):GetDescendants() do
				if d:IsA("BaseScript") then
					d:Destroy()
				elseif d:IsA("BasePart") then
					d.CanCollide = false
					d.CanQuery = false
				end
			end
			local rr = (rig :: Model):FindFirstChild("HumanoidRootPart") :: BasePart?
			local rh = (rig :: Model):FindFirstChildOfClass("Humanoid")
			if rr then
				rr.Anchored = true
			end
			if rh then
				rh.EvaluateStateMachine = false
				rh.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			end
			local hip = rh and rh.HipHeight or 2
			local h = hip + (rr and rr.Size.Y / 2 or 1)
			local at = Vector3.new(C.X, pedTop + h, C.Z)
			home = CFrame.lookAt(at, at - Vector3.zAxis)
			;(rig :: Model):PivotTo(home :: CFrame)
			setLTM(rig, 1)
			-- kept out of the world until its turn on the pedestal: all starters share one spot,
			-- so a hidden one must never be able to show through the one in front
			;(rig :: Model).Parent = nil
		end
		table.insert(entries, { id = sid, rig = rig, home = home, color = color, pod = pod, lines = LINES[sid] or DEFAULT_LINES })
	end

	-- every frame: pods, rocks, twinkling stars, a slow camera sway
	local conns: { RBXScriptConnection } = {}
	local focus = table.find(order, startId) or 1
	local t0 = os.clock()
	local twinkleAcc = 0
	local swayOn = true
	table.insert(conns, RunService.RenderStepped:Connect(function(dt)
		local now = os.clock() - t0
		for i, e in entries do
			updatePod(e.pod, dt, now, (i == focus and e.pod.goal == slotCenter) and faceYaw or nil)
		end
		for _, r in void.rocks do
			r.a += r.s * dt
			local off = CFrame.fromAxisAngle(Vector3.yAxis, r.a) * Vector3.new(r.r, r.y, 0)
			r.p.CFrame = CFrame.new(C + off) * CFrame.fromAxisAngle(r.axis, now * r.s * 6)
		end
		twinkleAcc += dt
		if twinkleAcc > 0.08 then
			twinkleAcc = 0
			for _ = 1, 6 do
				local s = void.stars[rng:NextInteger(1, #void.stars)]
				s.Transparency = rng:NextNumber() < 0.5 and rng:NextNumber(0.3, 0.8) or 0
			end
		end
		if swayOn then
			local sway = Vector3.new(math.sin(now * 0.35) * 0.7, math.sin(now * 0.5) * 0.25, 0)
			Cam.setBattleShot(CFrame.lookAt(shotEye + sway, shotLook))
		end
	end))

	-- reveal the void
	for i, e in entries do
		e.pod.goalAlpha = 1
		e.pod.goal = slotFor(((i - focus) % n))
	end
	tween(warp, 0.6, { BackgroundTransparency = 1 })
	Sound.sfx("blast", 0.7, 0.6)

	-------------------------------------------------------------------
	-- UI
	-------------------------------------------------------------------
	local bars = {}
	for _, top in { true, false } do
		local b = UI.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), AnchorPoint = Vector2.new(0, top and 0 or 1), Position = UDim2.fromScale(0, top and 0 or 1),
			Size = UDim2.new(1, 0, 0, 0), ZIndex = 2, Parent = sg })
		tween(b, 0.5, { Size = UDim2.new(1, 0, 0.055, 0) })
		table.insert(bars, b)
	end

	-- MISSION badge (top-left)
	local mission = UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(16, 16, 26), BackgroundTransparency = 0.15, Position = UDim2.new(0, -320, 0, 70),
		Size = UDim2.fromOffset(300, 74), Rotation = -3, ZIndex = 5, Parent = sg }, { UI.corner(10), UI.stroke(Color3.fromRGB(120, 255, 140), 2, 0.2) })
	comicText({ Text = "MISSION", TextColor3 = Color3.fromRGB(130, 255, 120), Size = UDim2.new(1, -86, 0, 40), Position = UDim2.fromOffset(76, 4), ZIndex = 6,
		TextXAlignment = Enum.TextXAlignment.Left, Parent = mission }, Color3.fromRGB(10, 50, 20), 2)
	comicText({ Text = "CHOOSE A STARTER", Size = UDim2.new(1, -86, 0, 24), Position = UDim2.fromOffset(76, 44), ZIndex = 6,
		TextXAlignment = Enum.TextXAlignment.Left, Parent = mission }, Color3.new(0, 0, 0), 1.5)
	local profIcon = UI.new("TextLabel", { Text = "★", Font = T.title, TextScaled = true, TextColor3 = T.accent, BackgroundColor3 = Color3.fromRGB(40, 40, 64), BackgroundTransparency = 0,
		Size = UDim2.fromOffset(58, 58), Position = UDim2.fromOffset(8, 8), ZIndex = 6, Parent = mission }, { UI.corner(29), UI.stroke(T.accent, 2, 0) })
	local _ = profIcon
	tween(mission, 0.5, { Position = UDim2.new(0, 22, 0, 70) }, Enum.EasingStyle.Back)

	-- starter strip on the type colors (top-center): click one to jump to it
	local strip = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -120),
		Size = UDim2.fromOffset(86 * n + 70, 84), ZIndex = 5, Parent = sg }, { UI.corner(16), UI.stroke(Color3.new(1, 1, 1), 3, 0.1) })
	do
		local keys = {}
		for i, e in entries do
			table.insert(keys, ColorSequenceKeypoint.new(n == 1 and 0 or (i - 1) / (n - 1), e.color))
		end
		if n == 1 then
			table.insert(keys, ColorSequenceKeypoint.new(1, entries[1].color))
		end
		UI.new("UIGradient", { Color = ColorSequence.new(keys), Parent = strip })
	end
	local stripIcons = {}
	for i, e in entries do
		local holder = UI.new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(20, 20, 32), AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, 35 + 43 + (i - 1) * 86, 0.5, 0), Size = UDim2.fromOffset(62, 62), ZIndex = 6, Parent = strip },
			{ UI.corner(31), UI.stroke(Color3.new(1, 1, 1), 2, 0.4) })
		local pic = UI.portrait(e.id, { Size = UDim2.fromScale(1, 1), ZIndex = 7, Parent = holder })
		local pc = pic:FindFirstChildOfClass("UICorner")
		if pc then
			pc.CornerRadius = UDim.new(1, 0)
		end
		local sc = UI.new("UIScale", { Scale = 1, Parent = holder })
		stripIcons[i] = { holder = holder, scale = sc, stroke = holder:FindFirstChildOfClass("UIStroke") }
	end
	tween(strip, 0.5, { Position = UDim2.new(0.5, 0, 0, 58) }, Enum.EasingStyle.Back)

	-- info card (right)
	local panel = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 460, 0.52, 0),
		Size = UDim2.fromOffset(400, 430), Rotation = 1.5, ZIndex = 5, Parent = sg },
		{ UI.corner(14), UI.new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(32, 26, 58), Color3.fromRGB(14, 12, 28)), Rotation = 90 }) })
	local panelStroke = UI.stroke(T.accent, 3, 0)
	panelStroke.Parent = panel
	local content = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -36, 1, -30), Position = UDim2.fromOffset(18, 15), ZIndex = 6, Parent = panel })
	tween(panel, 0.5, { Position = UDim2.new(1, -28, 0.52, 0) }, Enum.EasingStyle.Back)

	-- bottom: ‹ [ CHOOSE name ] ›  and LATER
	local bottom = UI.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 200), Size = UDim2.fromOffset(560, 130), ZIndex = 8, Parent = sg })
	local banner = UI.new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0, AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.fromOffset(360, 84), Rotation = -2, ZIndex = 9, Parent = bottom },
		{ UI.corner(10), UI.stroke(Color3.new(1, 1, 1), 3, 0) })
	local bannerGrad = UI.new("UIGradient", { Rotation = 90, Parent = banner })
	local chooseLbl = comicText({ Text = "CHOOSE", Size = UDim2.new(1, -80, 0, 24), Position = UDim2.fromOffset(60, 8), ZIndex = 10, Parent = banner }, Color3.new(0, 0, 0), 2)
	local nameLbl = comicText({ Text = "", Size = UDim2.new(1, -80, 0, 42), Position = UDim2.fromOffset(60, 34), ZIndex = 10, Parent = banner }, Color3.new(0, 0, 0), 3)
	local _ = chooseLbl
	local medal = UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(20, 20, 32), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 22, 0.5, 0),
		Size = UDim2.fromOffset(76, 76), ZIndex = 11, Parent = banner }, { UI.corner(38), UI.stroke(Color3.new(1, 1, 1), 3, 0) })
	local bannerScale = UI.new("UIScale", { Scale = 1, Parent = banner })
	local function arrow(txt: string, x: number): TextButton
		local b = UI.new("TextButton", { Text = txt, Font = COMIC, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, AutoButtonColor = false,
			AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, x, 1, -14), Size = UDim2.fromOffset(64, 76), ZIndex = 9, Parent = bottom },
			{ textStroke(Color3.new(0, 0, 0), 3) })
		return b
	end
	local prevBtn = arrow("<", -232)
	local nextBtn = arrow(">", 232)
	local hint = UI.new("TextLabel", { Text = "A / D or < > to look  ·  Enter to choose", Font = T.body, TextSize = 14, TextColor3 = Color3.fromRGB(210, 205, 240), BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 14), Size = UDim2.fromOffset(400, 18), ZIndex = 9, TextStrokeTransparency = 0.6, Parent = bottom })
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		hint.Text = "Swipe or tap < > to look  ·  tap the banner to choose"
	elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		hint.Text = "LB / RB to look  ·  A to choose"
	end
	tween(bottom, 0.55, { Position = UDim2.new(0.5, 0, 1, -22) }, Enum.EasingStyle.Back)
	local laterBtn = UI.new("TextButton", { Text = "LATER", Font = COMIC, TextScaled = true, TextColor3 = Color3.fromRGB(20, 20, 26), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0,
		AutoButtonColor = true, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -26), Size = UDim2.fromOffset(110, 38), Rotation = -3, ZIndex = 9, Parent = sg },
		{ UI.corner(6), UI.stroke(Color3.new(0, 0, 0), 2, 0), UI.new("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5) }) })

	-- speech bubble that follows the starter's head, and the cut-in card
	local bubble, sayLine = speechBubble(sg)
	local cutIn: Frame? = nil

	-------------------------------------------------------------------
	local busy = false
	local done = false

	local function clearContent()
		for _, c in content:GetChildren() do
			c:Destroy()
		end
	end

	local function fillPanel(e: any)
		clearContent()
		local c = Characters.List[e.id]
		panelStroke.Color = e.color
		local y = 0
		local function label(props: { [string]: any }, h: number)
			props.BackgroundTransparency = 1
			props.Position = UDim2.fromOffset(0, y)
			props.Size = UDim2.new(1, 0, 0, h)
			props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
			props.ZIndex = 7
			props.Parent = content
			y += h
			return UI.new("TextLabel", props)
		end
		label({ Text = "STARTER  " .. (table.find(order, e.id) or 1) .. " / " .. n .. "   ·   " .. (c.universe or ""), Font = T.body, TextSize = 13, TextColor3 = e.color:Lerp(Color3.new(1, 1, 1), 0.4) }, 18)
		local nm = label({ Text = string.upper(shortName(e.id)), Font = COMIC, TextScaled = true }, 46)
		textStroke(Color3.new(0, 0, 0), 2).Parent = nm
		y += 4
		local chips = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -30, 0, 24), Position = UDim2.fromOffset(28, y), ZIndex = 7, Parent = content },
			{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 40) }) })
		for _, t in c.types do
			local chip = UI.typeChip(t, TypeChart.color(t), { Size = UDim2.fromOffset(110, 24), Parent = chips })
			chip.ZIndex = 8
		end
		y += 32
		local strong, weak = matchups(e.id)
		local bits = {}
		if #strong > 0 then
			table.insert(bits, "<font color=\"#7CFF8C\">Strong vs " .. TypeChart.icon(strong[1]) .. " " .. strong[1] .. "</font>")
		end
		if #weak > 0 then
			table.insert(bits, "<font color=\"#FF8C78\">Weak vs " .. TypeChart.icon(weak[1]) .. " " .. weak[1] .. "</font>")
		end
		label({ Text = table.concat(bits, "     "), RichText = true, Font = T.title, TextSize = 16 }, 22)
		y += 2
		label({ Text = (World.StarterBlurbs and World.StarterBlurbs[e.id]) or "", Font = T.body, TextSize = 14, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top,
			TextColor3 = Color3.fromRGB(225, 228, 245) }, 52)
		local stats = { { "HP", "hp" }, { "ATK", "atk" }, { "DEF", "def" }, { "SPD", "spd" } }
		for i, s in stats do
			local v = (c.base and c.base[s[2]]) or 50
			UI.new("TextLabel", { Text = s[1], Font = T.title, TextSize = 14, TextColor3 = T.muted, BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.fromOffset(44, 16), Position = UDim2.fromOffset(0, y), ZIndex = 7, Parent = content })
			local back = UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(10, 8, 20), Size = UDim2.new(1, -96, 0, 9), Position = UDim2.fromOffset(48, y + 4), ZIndex = 7, Parent = content }, { UI.corner(5) })
			local fill = UI.new("Frame", { BackgroundColor3 = e.color, Size = UDim2.fromScale(0, 1), ZIndex = 8, Parent = back }, { UI.corner(5) })
			tween(fill, 0.35 + i * 0.08, { Size = UDim2.fromScale(math.clamp(v / 100, 0.05, 1), 1) })
			UI.new("TextLabel", { Text = tostring(v), Font = T.title, TextSize = 14, BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.fromOffset(40, 16), Position = UDim2.new(1, -40, 0, y), ZIndex = 7, Parent = content })
			y += 20
		end
		y += 4
		if c.ability then
			label({ Text = "<b>Ability: " .. c.ability .. "</b>  <font color=\"#AAB0D2\">" .. (ABILITY_TEXT[c.ability] or "") .. "</font>", RichText = true, TextWrapped = true,
				Font = T.body, TextSize = 14, TextColor3 = T.accent }, 36)
		end
		label({ Text = "MOVES", Font = T.title, TextSize = 14, TextColor3 = T.muted }, 18)
		local list = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 62), Position = UDim2.fromOffset(0, y), ZIndex = 7, Parent = content },
			{ UI.new("UIGridLayout", { CellSize = UDim2.new(0.5, -4, 0, 27), CellPadding = UDim2.fromOffset(8, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
		local shown = 0
		for _, entry in c.learnset or {} do
			local mv = Moves[entry[2]]
			if mv and entry[2] ~= "tackle" and shown < 4 then
				shown += 1
				UI.new("TextLabel", { Text = TypeChart.icon(mv.type) .. " " .. mv.name .. (entry[1] > 1 and ("  <font color=\"#C8C8DC\">Lv" .. entry[1] .. "</font>") or ""), RichText = true,
					Font = T.title, TextScaled = true, BackgroundTransparency = 0, BackgroundColor3 = TypeChart.color(mv.type):Lerp(Color3.new(0, 0, 0), 0.35), LayoutOrder = shown, ZIndex = 8, Parent = list },
					{ UI.corner(8), UI.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5) }) })
			end
		end
		-- slide-in refresh
		content.Position = UDim2.fromOffset(40, 15)
		tween(content, 0.25, { Position = UDim2.fromOffset(18, 15) })
	end

	local function setBanner(e: any)
		nameLbl.Text = string.upper(shortName(e.id))
		local light = e.color:Lerp(Color3.new(1, 1, 1), 0.35)
		bannerGrad.Color = ColorSequence.new(light, e.color:Lerp(Color3.new(0, 0, 0), 0.15))
		for _, ch in medal:GetChildren() do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end
		local pic = UI.portrait(e.id, { Size = UDim2.fromScale(1, 1), ZIndex = 12, Parent = medal })
		local pc = pic:FindFirstChildOfClass("UICorner")
		if pc then
			pc.CornerRadius = UDim.new(1, 0)
		end
		bannerScale.Scale = 0.85
		tween(bannerScale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
		for i, s in stripIcons do
			local on = entries[i] == e
			tween(s.scale, 0.2, { Scale = on and 1.22 or 0.9 })
			if s.stroke then
				s.stroke.Transparency = on and 0 or 0.5
				s.stroke.Thickness = on and 4 or 2
			end
		end
	end

	-- the anime cut-in: a slanted card with a big portrait slides across the left side
	local function playCutIn(e: any)
		if Settings.vfx < 1 then
			return
		end
		if cutIn then
			cutIn:Destroy()
		end
		local card = UI.new("Frame", { BackgroundColor3 = e.color, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(-0.3, 0, 0.47, 0), Size = UDim2.new(0.34, 0, 0.36, 0),
			Rotation = -8, ClipsDescendants = true, ZIndex = 12, Parent = sg }, { UI.stroke(Color3.new(1, 1, 1), 4, 0),
			UI.new("UIGradient", { Color = ColorSequence.new(e.color:Lerp(Color3.new(1, 1, 1), 0.25), e.color:Lerp(Color3.new(0, 0, 0), 0.4)), Rotation = 20 }) })
		cutIn = card
		-- speed stripes inside
		for k = 1, 7 do
			UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.75, BorderSizePixel = 0, Position = UDim2.new(-0.2, 0, k / 8, 0),
				Size = UDim2.new(1.4, 0, 0, rng:NextInteger(2, 5)), ZIndex = 13, Parent = card })
		end
		UI.portrait(e.id, { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.55, 0.55), Size = UDim2.fromScale(1.15, 1.45), ZIndex = 14, Parent = card })
		comicText({ Text = string.upper(shortName(e.id)), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0.04, 0, 0.97, 0), Size = UDim2.fromScale(0.6, 0.22), ZIndex = 15,
			TextXAlignment = Enum.TextXAlignment.Left, Parent = card }, Color3.new(0, 0, 0), 3)
		tween(card, 0.28, { Position = UDim2.new(0.21, 0, 0.47, 0) }, Enum.EasingStyle.Back)
		task.delay(1.35, function()
			if card.Parent then
				tween(card, 0.25, { Position = UDim2.new(-0.35, 0, 0.47, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				task.delay(0.3, function()
					card:Destroy()
				end)
			end
		end)
	end

	local function flashRig(rig: Model?, color: Color3)
		if not rig then
			return
		end
		local hl = Instance.new("Highlight")
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.FillColor = Color3.new(1, 1, 1)
		hl.OutlineColor = color
		hl.FillTransparency = 0
		hl.OutlineTransparency = 0
		hl.Parent = rig
		tween(hl, 0.45, { FillTransparency = 1, OutlineTransparency = 0.4 })
		task.delay(0.5, function()
			hl:Destroy()
		end)
	end

	local shown: any = nil -- the entry standing on the pedestal right now
	-- only this starter is in the world; every other one is taken off the pedestal at once
	local function soloRig(e: any)
		for _, other in entries do
			if other ~= e and other.rig then
				setLTM(other.rig, 1)
				other.rig.Parent = nil
			end
		end
		if e.rig then
			e.rig.Parent = stage
		end
	end
	local function setFocus(i: number, first: boolean?)
		focus = ((i - 1) % n) + 1
		local e = entries[focus]
		busy = true
		bubble.Visible = false
		Sound.sfx("click", 1.1)
		setBanner(e)
		fillPanel(e)
		-- the current starter beams back into its pod
		if shown and shown ~= e and shown.rig then
			local old = shown
			flashRig(old.rig, old.color)
			task.spawn(function()
				for k = 1, 6 do
					if shown == old then
						return -- picked again before the fade ended: leave it visible
					end
					setLTM(old.rig, k / 6)
					task.wait(0.025)
				end
				if shown ~= old and old.rig then
					old.rig.Parent = nil
				end
			end)
			old.pod.goalOpen = 0
		end
		shown = e
		-- pods move to their slots; the chosen one comes to the back of the pedestal
		for j, other in entries do
			other.pod.goal = slotFor((j - focus) % n)
			if other ~= e then
				other.pod.goalOpen = 0
				other.pod.spin = 0.5 + rng:NextNumber() * 0.4
			end
		end
		task.wait(first and 0.75 or 0.45)
		if done or shown ~= e then
			return
		end
		-- pop open
		e.pod.goalOpen = 1
		Sound.sfx("power", 1.05 + rng:NextNumber() * 0.1)
		Cam.shake(0.12, 0.2)
		task.wait(0.16)
		if done or shown ~= e then
			return
		end
		soloRig(e)
		if e.rig then
			if e.home then
				local root = e.rig:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root then
					root.CFrame = e.home + Vector3.new(0, 1.2, 0)
					tween(root, 0.3, { CFrame = e.home }, Enum.EasingStyle.Bounce)
				end
			end
			setLTM(e.rig, 0)
			flashRig(e.rig, e.color)
			pcall(VFX.entrance, e.rig, e.color)
			VFX.idle(e.rig)
		end
		playCutIn(e)
		task.wait(0.25)
		if done or shown ~= e then
			return
		end
		sayLine(e.lines.hello)
		busy = false
	end

	-- keep the bubble next to the starter's head
	table.insert(conns, RunService.RenderStepped:Connect(function()
		if not bubble.Visible or not shown or not shown.rig then
			return
		end
		local head = shown.rig:FindFirstChild("Head") :: BasePart?
		local cam = workspace.CurrentCamera
		if head and cam then
			local p, on = cam:WorldToViewportPoint(head.Position + Vector3.new(0, 1.3, 0))
			if on then
				-- stay on screen and below the starter strip, even in the close-up
				local vp = cam.ViewportSize
				bubble.Position = UDim2.fromOffset(math.clamp(p.X + 30, 20, vp.X - 260), math.clamp(p.Y - 10, 240, vp.Y - 160))
			end
		end
	end))

	local finished = Instance.new("BindableEvent")

	local function cleanup()
		for _, c in conns do
			c:Disconnect()
		end
		local fade = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 70, Parent = sg })
		tween(fade, 0.3, { BackgroundTransparency = 0 }).Completed:Wait()
		for _, e in entries do
			if e.rig then
				e.rig:Destroy() -- the ones off the pedestal aren't inside the stage
			end
		end
		stage:Destroy()
		player:SetAttribute("CosmicScene", nil)
		Cam.setMode("explore")
		local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if h then
			if h.WalkSpeed == 0 then
				h.WalkSpeed = oldSpeed
			end
			if h.JumpPower == 0 then
				h.JumpPower = oldJump
			end
		end
		for _, c in sg:GetChildren() do
			if c ~= fade then
				c:Destroy()
			end
		end
		tween(fade, 0.5, { BackgroundTransparency = 1 })
		task.delay(0.55, function()
			sg:Destroy()
		end)
		Ceremony.isOpen = false
		if Ceremony.onClose then
			Ceremony.onClose()
		end
		finished:Fire()
	end

	local function leave()
		if busy or done then
			return
		end
		done = true
		cleanup()
	end

	-- the pick: the title slams in, a beam of light, the others fly away
	local function celebrate(e: any)
		busy = true
		swayOn = false
		-- the partner is always fully visible here, whatever was fading a moment ago
		soloRig(e)
		setLTM(e.rig, 0)
		Sound.sfx("levelUp")
		bubble.Visible = false
		-- the menus slide off screen
		local away = { { strip, UDim2.fromOffset(0, -200) }, { mission, UDim2.fromOffset(-360, 0) }, { panel, UDim2.fromOffset(480, 0) },
			{ bottom, UDim2.fromOffset(0, 260) }, { laterBtn, UDim2.fromOffset(0, 140) } }
		for _, g in away do
			tween(g[1], 0.3, { Position = (g[1] :: any).Position + g[2] })
		end
		for _, other in entries do
			if other ~= e then
				other.pod.goal = C + (other.pod.pos - C).Unit * 90 + Vector3.new(0, 20, 30)
				other.pod.spin = 6
				other.pod.goalAlpha = 0
			end
		end
		-- close-up from slightly below
		-- framed on the partner's own head, so tall and short starters both fit
		local headPart = e.rig and e.rig:FindFirstChild("Head") :: BasePart?
		local head = headPart and headPart.Position or (C + Vector3.new(0, 5, 0))
		Cam.setBattleShot(CFrame.lookAt(head + Vector3.new(1.8, -1.4, -9.5), head - Vector3.new(0, 1.3, 0)))
		-- beam of light
		local beam = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(120, 0.5, 0.5), Material = Enum.Material.Neon, Color = e.color:Lerp(Color3.new(1, 1, 1), 0.5),
			Transparency = 0.5, CFrame = CFrame.new(C + Vector3.new(0, 60, 4)) * CFrame.Angles(0, 0, math.rad(90)) }, stage)
		-- a soft pillar of light around the partner, that fades so it never washes out the screen
		tween(beam, 0.35, { Size = Vector3.new(120, 5, 5) }, Enum.EasingStyle.Back)
		task.delay(0.9, function()
			if beam.Parent then
				tween(beam, 1.2, { Transparency = 1, Size = Vector3.new(120, 2, 2) })
			end
		end)
		local at = Instance.new("Attachment")
		at.Parent = beam
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Color = ColorSequence.new(e.color:Lerp(Color3.new(1, 1, 1), 0.5))
		pe.LightEmission = 1
		pe.Size = NumberSequence.new(0.6, 0)
		pe.Lifetime = NumberRange.new(1.2, 2)
		pe.Speed = NumberRange.new(4, 9)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Rate = Settings.vfx >= 2 and 40 or 12
		pe.Parent = at
		Cam.shake(0.35, 0.35)
		-- partner jumps
		local root = e.rig and e.rig:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and e.home then
			tween(root, 0.25, { CFrame = e.home + Vector3.new(0, 3, 0) }).Completed:Wait()
			tween(root, 0.35, { CFrame = e.home }, Enum.EasingStyle.Bounce)
		end
		if e.rig then
			pcall(VFX.entrance, e.rig, e.color)
		end
		-- title logo
		local title = comicText({ Text = string.upper(shortName(e.id)), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.15), Size = UDim2.fromScale(0.4, 0.13),
			Rotation = -4, ZIndex = 40, TextTransparency = 1, Parent = sg }, e.color:Lerp(Color3.new(0, 0, 0), 0.55), 6)
		UI.new("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), e.color:Lerp(Color3.new(1, 1, 1), 0.2)), Rotation = 90, Parent = title })
		-- TextScaled stops at 100 px, so the logo is drawn smaller and blown up with a UIScale
		local ts = UI.new("UIScale", { Scale = 4, Parent = title })
		tween(title, 0.18, { TextTransparency = 0 })
		tween(ts, 0.3, { Scale = 1.7 }, Enum.EasingStyle.Back)
		task.wait(0.22)
		Cam.shake(0.5, 0.25)
		Sound.sfx("heavyHit", 0.9, 0.7)
		local white = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.35, Size = UDim2.fromScale(1, 1), ZIndex = 39, Parent = sg })
		tween(white, 0.4, { BackgroundTransparency = 1 })
		local sub = comicText({ Text = "IS YOUR PARTNER!", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.3, 0.3), Size = UDim2.fromScale(0.36, 0.07),
			Rotation = -4, ZIndex = 40, TextTransparency = 1, Parent = sg }, Color3.new(0, 0, 0), 3)
		tween(sub, 0.3, { Position = UDim2.fromScale(0.5, 0.3), TextTransparency = 0 }, Enum.EasingStyle.Back)
		sayLine(e.lines.picked)
		-- confetti
		local count = Settings.vfx >= 2 and 60 or 24
		for k = 1, count do
			local x = rng:NextNumber()
			local bit = UI.new("Frame", { BackgroundColor3 = k % 3 == 0 and e.color or Color3.fromHSV(rng:NextNumber(), 0.7, 1), Size = UDim2.fromOffset(rng:NextInteger(6, 12), rng:NextInteger(10, 18)),
				Position = UDim2.fromScale(x, -0.05), Rotation = rng:NextInteger(0, 360), ZIndex = 38, Parent = sg })
			task.delay(k * 0.012, function()
				tween(bit, rng:NextNumber(1.6, 2.4), { Position = UDim2.fromScale(x + rng:NextNumber(-0.1, 0.1), 1.05), Rotation = bit.Rotation + rng:NextInteger(-360, 360) },
					Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end)
		end
		task.wait(2.6)
		done = true
		Net.event("StarterChoose"):FireServer(e.id)
		cleanup()
	end

	-- the professor asks before anything is final (YES / NO)
	local function confirm()
		if busy or done then
			return
		end
		busy = true
		bubble.Visible = false
		local e = entries[focus]
		local c = Characters.List[e.id]
		local dim = UI.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = sg })
		tween(dim, 0.2, { BackgroundTransparency = 0.6 })
		local box = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -160), Size = UDim2.fromOffset(640, 118),
			Rotation = -1.5, ZIndex = 22, Parent = sg }, { UI.corner(16), UI.stroke(Color3.new(0, 0, 0), 4, 0) })
		local tag = UI.new("TextLabel", { Text = "PROF. KIRI", Font = COMIC, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = Color3.fromRGB(70, 120, 220), BackgroundTransparency = 0,
			Position = UDim2.new(0, 22, 1, -14), Size = UDim2.fromOffset(150, 30), Rotation = -4, ZIndex = 24, Parent = box },
			{ UI.corner(6), UI.stroke(Color3.new(0, 0, 0), 2, 0), UI.new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }) })
		local _ = tag
		local typeName = c.types[1]
		UI.new("TextLabel", { Text = "So you'd like <b>" .. shortName(e.id) .. "</b>, the <font color=\"#" .. e.color:ToHex() .. "\"><b>" .. typeName .. "-type</b></font> Animon?",
			RichText = true, Font = T.body, TextScaled = true, TextColor3 = Color3.fromRGB(24, 24, 30), BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -44, 0, 40), Position = UDim2.fromOffset(22, 16), ZIndex = 23, Parent = box })
		UI.new("TextLabel", { Text = "Your first partner stays with you for the whole journey.", Font = T.body, TextSize = 16, TextColor3 = Color3.fromRGB(90, 90, 110), BackgroundTransparency = 1,
			TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -44, 0, 22), Position = UDim2.fromOffset(22, 60), ZIndex = 23, Parent = box })
		tween(box, 0.35, { Position = UDim2.new(0.5, 0, 0, 74) }, Enum.EasingStyle.Back)

		local function pill(text: string, color: Color3, y: number): TextButton
			local b = UI.new("TextButton", { Text = text, Font = COMIC, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = color, BackgroundTransparency = 0, AutoButtonColor = true,
				AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -200, 0.5, y), Size = UDim2.fromOffset(170, 58), Rotation = -4, ZIndex = 23, Parent = sg },
				{ UI.corner(29), UI.stroke(Color3.new(0, 0, 0), 3, 0), UI.new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }),
					UI.new("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)), Rotation = 90 }) })
			textStroke(Color3.new(0, 0, 0), 2).Parent = b
			tween(b, 0.35, { Position = UDim2.new(0, 60, 0.5, y) }, Enum.EasingStyle.Back)
			return b
		end
		local yes = pill("YES", Color3.fromRGB(70, 200, 90), -40)
		local no = pill("NO", Color3.fromRGB(225, 70, 70), 34)
		local answered = false
		local keyConn: RBXScriptConnection? = nil
		local function answer(ok: boolean)
			if answered then
				return
			end
			answered = true
			Sound.sfx("click", ok and 1.2 or 0.9)
			if keyConn then
				keyConn:Disconnect()
			end
			for _, g in { box, yes, no, dim } do
				g:Destroy()
			end
			if ok then
				task.spawn(celebrate, e)
			else
				-- a frame later, so the same key press can't also reach the main controls
				task.delay(0.1, function()
					busy = false
				end)
				sayLine(e.lines.hello)
			end
		end
		yes.Activated:Connect(function()
			answer(true)
		end)
		no.Activated:Connect(function()
			answer(false)
		end)
		keyConn = UserInputService.InputBegan:Connect(function(input, processed)
			if processed then
				return
			end
			local k = input.KeyCode
			if k == Enum.KeyCode.Y or k == Enum.KeyCode.Return or k == Enum.KeyCode.ButtonA then
				answer(true)
			elseif k == Enum.KeyCode.N or k == Enum.KeyCode.Backspace or k == Enum.KeyCode.ButtonB then
				answer(false)
			end
		end)
		table.insert(conns, keyConn :: RBXScriptConnection)
	end

	local function step(d: number)
		if not busy and not done then
			task.spawn(setFocus, focus + d)
		end
	end
	prevBtn.Activated:Connect(function()
		step(-1)
	end)
	nextBtn.Activated:Connect(function()
		step(1)
	end)
	for i, s in stripIcons do
		s.holder.Activated:Connect(function()
			if not busy and not done and i ~= focus then
				task.spawn(setFocus, i)
			end
		end)
	end
	banner.Activated:Connect(confirm)
	laterBtn.Activated:Connect(leave)

	table.insert(conns, UserInputService.InputBegan:Connect(function(input, processed)
		if processed or busy or done then
			return
		end
		local k = input.KeyCode
		if k == Enum.KeyCode.A or k == Enum.KeyCode.Left or k == Enum.KeyCode.ButtonL1 or k == Enum.KeyCode.DPadLeft then
			step(-1)
		elseif k == Enum.KeyCode.D or k == Enum.KeyCode.Right or k == Enum.KeyCode.ButtonR1 or k == Enum.KeyCode.DPadRight then
			step(1)
		elseif k == Enum.KeyCode.Return or k == Enum.KeyCode.ButtonA then
			confirm()
		elseif k == Enum.KeyCode.Backspace or k == Enum.KeyCode.ButtonB then
			leave()
		end
	end))
	-- touch: swipe left / right
	local swipeStart: Vector3? = nil
	table.insert(conns, UserInputService.TouchStarted:Connect(function(t, processed)
		if not processed then
			swipeStart = t.Position
		end
	end))
	table.insert(conns, UserInputService.TouchEnded:Connect(function(t)
		if swipeStart and not busy and not done then
			local dx = t.Position.X - swipeStart.X
			if math.abs(dx) > 80 then
				step(dx < 0 and 1 or -1)
			end
		end
		swipeStart = nil
	end))
	-- if the character dies or the player is pulled into something else, close cleanly
	table.insert(conns, RunService.Heartbeat:Connect(function()
		if not done and (not player.Character or player:GetAttribute("InBattle")) then
			done = true
			task.spawn(cleanup)
		end
	end))

	-- camera glides in from the warp, then the first starter comes out
	task.wait(0.35)
	setFocus(focus, true)
	finished.Event:Wait()
	finished:Destroy()
end

return Ceremony
