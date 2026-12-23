--[[
	STARTER CEREMONY (Professor Kiri's lab)
	=======================================
	Replaces the old static preview card. Inspired by how Animon and Brick Bronze-style games
	present the first partner:
	  1. The camera leaves the player and frames the starter table.
	  2. All three Aniballs pop open one after another and the starters line up in front of the table.
	  3. A carousel: ◀ / ▶ (A / D, arrow keys, gamepad shoulders) glides the camera from one starter to the
	     next. The focused one steps forward under a spotlight; the others dim. An info panel shows type,
	     matchups inside the starter triangle, stats, ability and the moves it learns.
	  4. CHOOSE asks to confirm (the choice is permanent). On yes: the partner jumps, the other two return to
	     their Aniballs, a celebration banner plays, and the server is told (StarterChoose).
	Everything here is local to the player and cleans itself up.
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
local UI = require(script.Parent.UIKit)
local Cam = require(script.Parent.CameraController)

local T = UI.Theme
local player = Players.LocalPlayer

local Ceremony = {}
Ceremony.isOpen = false
Ceremony.onOpen = nil :: (() -> ())?
Ceremony.onClose = nil :: (() -> ())?

local ABILITY_TEXT = {
	Guts = "Attack rises when HP is low.",
	Regenerator = "Recovers a little HP every turn.",
	ThickSkin = "Takes less damage from every hit.",
	Swift = "Moves first more often.",
	Focused = "Lands critical hits more often.",
	Intimidate = "Lowers the foe's Attack when it enters.",
	Rage = "Enters an angry mode at half HP.",
}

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

local function neonPart(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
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

-- the Aniballs on the lab table, sorted by StarterIndex
local function findBalls(): { { index: number, id: string, pos: Vector3 } }
	local out = {}
	local world = workspace:FindFirstChild("World")
	local tableModel = world and world:FindFirstChild("StarterTable", true)
	if tableModel then
		for _, ball in tableModel:GetChildren() do
			local idx = ball:GetAttribute("StarterIndex")
			local sid = idx and World.Starters[idx]
			if sid then
				local pos = ball:IsA("Model") and ball:GetPivot().Position or (ball :: BasePart).Position
				table.insert(out, { index = idx, id = sid, pos = pos })
			end
		end
	end
	table.sort(out, function(a, b)
		return a.index < b.index
	end)
	return out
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

	-- layout: a row of three spots in front of the table, facing the player's side
	local balls = findBalls()
	local tablePos: Vector3
	local right: Vector3
	if #balls >= 2 then
		tablePos = Vector3.zero
		for _, b in balls do
			tablePos += b.pos
		end
		tablePos /= #balls
		local d = balls[#balls].pos - balls[1].pos
		right = Vector3.new(d.X, 0, d.Z).Unit
	else
		tablePos = myRoot.Position + myRoot.CFrame.LookVector * 6
		right = myRoot.CFrame.RightVector
	end
	local toPlayer = Vector3.new(myRoot.Position.X - tablePos.X, 0, myRoot.Position.Z - tablePos.Z)
	local front = right:Cross(Vector3.yAxis)
	if toPlayer.Magnitude > 0.5 and front:Dot(toPlayer) < 0 then
		front = -front
		right = -right
	end
	local feetY = myRoot.Position.Y - (hum.HipHeight + myRoot.Size.Y / 2)
	local base = Vector3.new(tablePos.X, feetY, tablePos.Z) + front * 6.5

	local stage = Instance.new("Folder")
	stage.Name = "StarterCeremony"
	stage.Parent = workspace

	-- the player steps aside: hidden locally during the ceremony
	setLTM(char, 1)

	local order = table.clone(World.Starters)
	local entries = {}
	local cache = ReplicatedStorage:WaitForChild("RigCache", 10)
	for i, sid in order do
		local spot = base + right * ((i - 2) * 5.6)
		local c = Characters.List[sid]
		local color = TypeChart.color(c.types[1])
		local src = cache and cache:WaitForChild(sid, 8)
		local rig: Model? = nil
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
			;(rig :: Model):PivotTo(CFrame.lookAt(spot + Vector3.new(0, h, 0), spot + Vector3.new(0, h, 0) + front))
			setLTM(rig, 1)
			;(rig :: Model).Parent = stage
		end
		-- glowing ring under each spot
		local ring = neonPart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 4.2, 4.2), CFrame = CFrame.new(spot + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = color, Transparency = 0.55 }, stage)
		table.insert(entries, { id = sid, rig = rig, spot = spot, color = color, ring = ring, home = rig and rig:GetPivot() })
	end

	-- UI
	local sg = UI.screen("StarterCeremony", 25)
	local bars = {}
	for _, top in { true, false } do
		local b = UI.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), AnchorPoint = Vector2.new(0, top and 0 or 1), Position = UDim2.fromScale(0, top and 0 or 1),
			Size = UDim2.new(1, 0, 0, 0), ZIndex = 2, Parent = sg })
		tween(b, 0.5, { Size = UDim2.new(1, 0, 0.09, 0) })
		table.insert(bars, b)
	end
	local title = UI.new("TextLabel", { Text = "CHOOSE YOUR PARTNER", Font = T.title, TextScaled = true, TextColor3 = T.accent, TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.045), Size = UDim2.fromScale(0.5, 0.06), ZIndex = 3, TextTransparency = 1, Parent = sg })
	tween(title, 0.6, { TextTransparency = 0 })

	-- camera: wide shot of the whole line-up first
	local center = base + Vector3.new(0, 2.5, 0)
	local wide = CFrame.lookAt(center + front * 16 + Vector3.new(0, 6, 0), center)
	Cam.setMode("scene", wide)

	-- the three Aniballs pop open, one after another
	task.wait(0.6)
	for _, e in entries do
		if e.rig then
			setLTM(e.rig, 0)
			pcall(VFX.entrance, e.rig, e.color)
			VFX.idle(e.rig)
		end
		Sound.sfx("power", 1 + math.random() * 0.1)
		task.wait(0.35)
	end
	task.wait(0.4)

	-- info panel (right side)
	local panel = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 40, 0.5, 0),
		Size = UDim2.fromOffset(430, 470), BackgroundTransparency = 0.05, Parent = sg },
		{ UI.corner(20), UI.new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(30, 32, 54), Color3.fromRGB(16, 17, 30)), Rotation = 90 }) })
	local panelStroke = UI.stroke(T.accent, 4, 0)
	panelStroke.Parent = panel
	tween(panel, 0.45, { Position = UDim2.new(1, -36, 0.5, 0) }, Enum.EasingStyle.Back)
	local content = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -40, 1, -36), Position = UDim2.fromOffset(20, 18), Parent = panel })

	-- bottom controls
	local controls = UI.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Size = UDim2.fromOffset(560, 64), ZIndex = 4, Parent = sg })
	local dots = UI.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -8), Size = UDim2.fromOffset(120, 14), ZIndex = 4, Parent = controls },
		{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 10) }) })
	local dotFrames = {}
	for i = 1, #entries do
		dotFrames[i] = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.6, Size = UDim2.fromOffset(12, 12), LayoutOrder = i, ZIndex = 4, Parent = dots }, { UI.corner(6) })
	end

	local focus = table.find(order, startId) or 1
	local busy = false
	local done = false
	local spotlight: Part? = nil
	local highlights: { [Model]: Highlight } = {}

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
			props.Parent = content
			y += h
			return UI.new("TextLabel", props)
		end
		label({ Text = "STARTER  " .. (table.find(order, e.id) or 1) .. " / " .. #order, Font = T.title, TextSize = 16, TextColor3 = e.color:Lerp(Color3.new(1, 1, 1), 0.35) }, 20)
		label({ Text = string.split(c.name, ",")[1], Font = T.title, TextScaled = true }, 50)
		label({ Text = c.universe or "", Font = T.body, TextSize = 15, TextColor3 = T.muted }, 22)
		y += 6
		local chips = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -30, 0, 26), Position = UDim2.fromOffset(30, y), Parent = content },
			{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 40) }) })
		for _, t in c.types do
			UI.typeChip(t, TypeChart.color(t), { Size = UDim2.fromOffset(110, 26), Parent = chips })
		end
		y += 34
		local strong, weak = matchups(e.id)
		local parts = {}
		if #strong > 0 then
			table.insert(parts, "<font color=\"#7CFF8C\">Strong vs " .. TypeChart.icon(strong[1]) .. " " .. strong[1] .. "</font>")
		end
		if #weak > 0 then
			table.insert(parts, "<font color=\"#FF8C78\">Weak vs " .. TypeChart.icon(weak[1]) .. " " .. weak[1] .. "</font>")
		end
		label({ Text = table.concat(parts, "     "), RichText = true, Font = T.title, TextSize = 17 }, 24)
		y += 4
		label({ Text = (World.StarterBlurbs and World.StarterBlurbs[e.id]) or "", Font = T.body, TextSize = 16, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = Color3.fromRGB(225, 228, 245) }, 58)
		-- stats
		local stats = { { "HP", "hp" }, { "ATK", "atk" }, { "DEF", "def" }, { "SPD", "spd" } }
		for i, s in stats do
			local v = (c.base and c.base[s[2]]) or 50
			UI.new("TextLabel", { Text = s[1], Font = T.title, TextSize = 15, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.fromOffset(44, 18), Position = UDim2.fromOffset(0, y), Parent = content })
			local back = UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(12, 12, 20), Size = UDim2.new(1, -96, 0, 10), Position = UDim2.fromOffset(48, y + 4), Parent = content }, { UI.corner(5) })
			local fill = UI.new("Frame", { BackgroundColor3 = e.color, Size = UDim2.fromScale(0, 1), Parent = back }, { UI.corner(5) })
			tween(fill, 0.35 + i * 0.08, { Size = UDim2.fromScale(math.clamp(v / 100, 0.05, 1), 1) })
			UI.new("TextLabel", { Text = tostring(v), Font = T.title, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(40, 18), Position = UDim2.new(1, -40, 0, y), Parent = content })
			y += 22
		end
		y += 6
		if c.ability then
			label({ Text = "<b>Ability: " .. c.ability .. "</b>  <font color=\"#AAB0D2\">" .. (ABILITY_TEXT[c.ability] or "") .. "</font>", RichText = true, TextWrapped = true, Font = T.body, TextSize = 15, TextColor3 = T.accent }, 38)
		end
		-- moves it learns early
		label({ Text = "MOVES", Font = T.title, TextSize = 15, TextColor3 = T.muted }, 20)
		local list = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 64), Position = UDim2.fromOffset(0, y), Parent = content },
			{ UI.new("UIGridLayout", { CellSize = UDim2.new(0.5, -4, 0, 28), CellPadding = UDim2.fromOffset(8, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
		local shown = 0
		for _, entry in c.learnset or {} do
			local mv = Moves[entry[2]]
			if mv and entry[2] ~= "tackle" and shown < 4 then
				shown += 1
				UI.new("TextLabel", { Text = TypeChart.icon(mv.type) .. " " .. mv.name .. (entry[1] > 1 and ("  <font color=\"#C8C8DC\">Lv" .. entry[1] .. "</font>") or ""), RichText = true,
					Font = T.title, TextScaled = true, BackgroundTransparency = 0, BackgroundColor3 = TypeChart.color(mv.type):Lerp(Color3.new(0, 0, 0), 0.35), LayoutOrder = shown, Parent = list },
					{ UI.corner(8), UI.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5) }) })
			end
		end
	end

	local chooseBtn: TextButton
	local function setFocus(i: number, instant: boolean?)
		focus = ((i - 1) % #entries) + 1
		local e = entries[focus]
		Sound.sfx("click", 1.1)
		for j, other in entries do
			dotFrames[j].BackgroundTransparency = j == focus and 0 or 0.6
			dotFrames[j].BackgroundColor3 = j == focus and other.color or Color3.new(1, 1, 1)
			tween(other.ring, 0.25, { Transparency = j == focus and 0.1 or 0.7, Size = j == focus and Vector3.new(0.12, 5.4, 5.4) or Vector3.new(0.12, 4, 4) })
			if other.rig then
				local hl = highlights[other.rig]
				if not hl then
					hl = Instance.new("Highlight")
					hl.DepthMode = Enum.HighlightDepthMode.Occluded
					hl.Parent = other.rig
					highlights[other.rig] = hl
				end
				hl.OutlineColor = other.color
				hl.FillColor = j == focus and other.color or Color3.new(0, 0, 0)
				tween(hl, 0.25, { FillTransparency = j == focus and 0.85 or 0.55, OutlineTransparency = j == focus and 0 or 1 })
				-- the focused one steps forward and hops
				local root = other.rig:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root and other.home then
					local goal = j == focus and (other.home + front * 1.6) or other.home
					tween(root, 0.3, { CFrame = goal }, Enum.EasingStyle.Back)
					if j == focus then
						task.delay(0.3, function()
							if root.Parent and focus == j then
								tween(root, 0.14, { CFrame = goal + Vector3.new(0, 1.2, 0) }).Completed:Wait()
								tween(root, 0.18, { CFrame = goal }, Enum.EasingStyle.Bounce)
							end
						end)
					end
				end
			end
		end
		-- spotlight beam
		if spotlight then
			spotlight:Destroy()
		end
		spotlight = neonPart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(30, 4.5, 4.5), CFrame = CFrame.new(e.spot + front * 1.6 + Vector3.new(0, 15, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = e.color, Transparency = 1, Material = Enum.Material.ForceField }, stage)
		tween(spotlight :: Part, 0.3, { Transparency = 0.2 })
		-- camera: the focused starter sits left of center, the info panel fills the right
		local p = e.spot + front * 1.6 + Vector3.new(0, 2.6, 0)
		local eye = p + front * 10 + right * 3.5 + Vector3.new(0, 2, 0)
		local look = p + right * 3.2
		Cam.setBattleShot(CFrame.lookAt(eye, look), instant)
		fillPanel(e)
		chooseBtn.Text = "CHOOSE " .. string.upper(string.split(Characters.List[e.id].name, ",")[1]) .. "!"
		chooseBtn.BackgroundColor3 = e.color
	end

	local prevBtn = UI.button("◀", T.panel2, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(64, 64), ZIndex = 4, Parent = controls }, function()
		if not busy then
			setFocus(focus - 1)
		end
	end)
	local nextBtn = UI.button("▶", T.panel2, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(64, 64), ZIndex = 4, Parent = controls }, function()
		if not busy then
			setFocus(focus + 1)
		end
	end)
	local _ = prevBtn and nextBtn
	chooseBtn = UI.button("CHOOSE", T.good, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, -70, 0.5, 0), Size = UDim2.fromOffset(300, 64), ZIndex = 4, Parent = controls })
	local leaveBtn = UI.button("Later", T.panel2, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 150, 0.5, 0), Size = UDim2.fromOffset(120, 50), ZIndex = 4, Parent = controls })

	local conns: { RBXScriptConnection } = {}
	local finished = Instance.new("BindableEvent")

	local function cleanup()
		for _, c in conns do
			c:Disconnect()
		end
		local fade = UI.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = sg })
		tween(fade, 0.35, { BackgroundTransparency = 0 }).Completed:Wait()
		stage:Destroy()
		setLTM(player.Character, 0)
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
		for _, b in bars do
			b:Destroy()
		end
		for _, c in sg:GetChildren() do
			if c ~= fade then
				c:Destroy()
			end
		end
		tween(fade, 0.45, { BackgroundTransparency = 1 })
		task.delay(0.5, function()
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

	local function celebrate(e: any)
		busy = true
		Sound.sfx("levelUp")
		-- the other two return to their Aniballs
		for _, other in entries do
			if other ~= e and other.rig then
				task.spawn(function()
					for i = 1, 8 do
						setLTM(other.rig, i / 8)
						task.wait(0.03)
					end
				end)
				tween(other.ring, 0.3, { Transparency = 1 })
			end
		end
		-- partner close-up and a big jump
		local root = e.rig and e.rig:FindFirstChild("HumanoidRootPart") :: BasePart?
		local p = e.spot + front * 1.6 + Vector3.new(0, 2.6, 0)
		Cam.setBattleShot(CFrame.lookAt(p + front * 8 + Vector3.new(0, 1.5, 0), p))
		if root then
			local goal = root.CFrame
			tween(root, 0.25, { CFrame = goal + Vector3.new(0, 3, 0) * 1 }).Completed:Wait()
			tween(root, 0.35, { CFrame = goal }, Enum.EasingStyle.Bounce)
		end
		if e.rig then
			pcall(VFX.entrance, e.rig, e.color)
		end
		-- banner + confetti
		local name = string.upper(string.split(Characters.List[e.id].name, ",")[1])
		local banner = UI.new("TextLabel", { Text = name .. " IS YOUR PARTNER!", Font = T.title, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.2), Size = UDim2.fromScale(0.05, 0.02), ZIndex = 30, Parent = sg },
			{ UI.stroke(e.color, 4, 0) })
		tween(banner, 0.35, { Size = UDim2.fromScale(0.62, 0.1) }, Enum.EasingStyle.Back)
		for i = 1, 50 do
			local x = math.random()
			local bit = UI.new("Frame", { BackgroundColor3 = Color3.fromHSV(math.random(), 0.7, 1), Size = UDim2.fromOffset(math.random(6, 12), math.random(10, 18)),
				Position = UDim2.fromScale(x, -0.05), Rotation = math.random(0, 360), ZIndex = 29, Parent = sg })
			task.delay(i * 0.015, function()
				tween(bit, math.random(16, 24) / 10, { Position = UDim2.fromScale(x + (math.random() - 0.5) * 0.2, 1.05), Rotation = bit.Rotation + math.random(-360, 360) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end)
		end
		task.wait(2.4)
		done = true
		Net.event("StarterChoose"):FireServer(e.id)
		cleanup()
	end

	local function confirm()
		if busy or done then
			return
		end
		busy = true
		local e = entries[focus]
		local c = Characters.List[e.id]
		local short = string.split(c.name, ",")[1]
		local dim = UI.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = sg })
		tween(dim, 0.2, { BackgroundTransparency = 0.45 })
		local box = UI.new("Frame", { BackgroundColor3 = T.bg, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(460, 210), ZIndex = 21, Parent = sg },
			{ UI.corner(18), UI.stroke(e.color, 4, 0), UI.new("UIScale", { Scale = 0.7 }) })
		tween(box:FindFirstChildOfClass("UIScale") :: any, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
		UI.new("TextLabel", { Text = "Choose " .. short .. " as your partner?", Font = T.title, TextScaled = true, Size = UDim2.new(1, -40, 0, 44), Position = UDim2.fromOffset(20, 22), ZIndex = 22, Parent = box })
		UI.new("TextLabel", { Text = "Your first partner stays with you for the whole journey.", Font = T.body, TextSize = 16, TextWrapped = true, TextColor3 = T.muted,
			Size = UDim2.new(1, -40, 0, 40), Position = UDim2.fromOffset(20, 70), ZIndex = 22, Parent = box })
		local function closeBox()
			dim:Destroy()
			box:Destroy()
		end
		UI.button("Yes, " .. short .. "!", T.good, { Size = UDim2.fromOffset(200, 54), Position = UDim2.fromOffset(20, 134), ZIndex = 22, Parent = box }, function()
			closeBox()
			task.spawn(celebrate, e)
		end)
		UI.button("Not yet", T.panel2, { Size = UDim2.fromOffset(200, 54), Position = UDim2.new(1, -220, 0, 134), ZIndex = 22, Parent = box }, function()
			closeBox()
			busy = false
		end)
	end

	chooseBtn.Activated:Connect(confirm)
	leaveBtn.Activated:Connect(leave)

	table.insert(conns, UserInputService.InputBegan:Connect(function(input, processed)
		if processed or busy or done then
			return
		end
		local k = input.KeyCode
		if k == Enum.KeyCode.A or k == Enum.KeyCode.Left or k == Enum.KeyCode.ButtonL1 or k == Enum.KeyCode.DPadLeft then
			setFocus(focus - 1)
		elseif k == Enum.KeyCode.D or k == Enum.KeyCode.Right or k == Enum.KeyCode.ButtonR1 or k == Enum.KeyCode.DPadRight then
			setFocus(focus + 1)
		elseif k == Enum.KeyCode.Return or k == Enum.KeyCode.ButtonA then
			confirm()
		elseif k == Enum.KeyCode.Backspace or k == Enum.KeyCode.ButtonB then
			leave()
		end
	end))
	-- touch: swipe left / right on the scene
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
				setFocus(focus + (dx < 0 and 1 or -1))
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

	setFocus(focus)
	finished.Event:Wait()
	finished:Destroy()
end

return Ceremony
