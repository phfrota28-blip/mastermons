-- Quality-of-life helpers while exploring:
--  * Run: hold Shift (or tap the RUN button on mobile / press L3 on a gamepad) to move faster.
--  * Quest arrow: an arrow circling your feet points to the current quest (toggle in Settings).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local M = ReplicatedStorage:WaitForChild("Mastermons")
local GameConfig = require(M.Data.GameConfig)
local Net = require(M.Shared.Net)
local Settings = require(M.Shared.Settings)

local player = Players.LocalPlayer
local WALK = GameConfig.Player.WalkSpeed
local RUN = math.floor(WALK * 1.55 + 0.5)

local function busy(): boolean
	return player:GetAttribute("InBattle") == true or player:GetAttribute("Customizing") == true or player:GetAttribute("InDialog") == true
end

---------------------------------------------------------------------------
-- Run
---------------------------------------------------------------------------
local shiftHeld = false
local runToggle = false -- mobile / gamepad toggle

UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		shiftHeld = true
	elseif input.KeyCode == Enum.KeyCode.ButtonL3 and not processed then
		runToggle = not runToggle
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		shiftHeld = false
	end
end)

-- mobile RUN toggle button
local runBtn: TextButton? = nil
if UserInputService.TouchEnabled then
	local sg = Instance.new("ScreenGui")
	sg.Name = "RunButton"
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 6
	sg.Parent = player:WaitForChild("PlayerGui")
	local b = Instance.new("TextButton")
	b.Text = "RUN"
	b.Font = Enum.Font.FredokaOne
	b.TextScaled = true
	b.TextColor3 = Color3.new(1, 1, 1)
	b.BackgroundColor3 = Color3.fromRGB(44, 48, 78)
	b.AnchorPoint = Vector2.new(1, 1)
	b.Size = UDim2.fromOffset(74, 74)
	b.Position = UDim2.new(1, -24, 1, -200)
	b.Parent = sg
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = b
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Color = Color3.fromRGB(14, 16, 30)
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = b
	local p = Instance.new("UIPadding")
	p.PaddingTop, p.PaddingBottom, p.PaddingLeft, p.PaddingRight = UDim.new(0, 14), UDim.new(0, 14), UDim.new(0, 8), UDim.new(0, 8)
	p.Parent = b
	b.Activated:Connect(function()
		runToggle = not runToggle
	end)
	runBtn = b
end

RunService.Heartbeat:Connect(function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if runBtn then
		runBtn.BackgroundColor3 = runToggle and Color3.fromRGB(90, 200, 110) or Color3.fromRGB(44, 48, 78)
		runBtn.Visible = not busy()
	end
	if not hum then
		return
	end
	local wantRun = (shiftHeld or runToggle) and not busy()
	-- only swap between the normal walk and run speeds: anything else (0 while talking, etc.) is left alone
	if wantRun and hum.WalkSpeed == WALK then
		hum.WalkSpeed = RUN
	elseif not wantRun and hum.WalkSpeed == RUN then
		hum.WalkSpeed = WALK
	end
end)

---------------------------------------------------------------------------
-- Quest arrow
---------------------------------------------------------------------------
local targets: { Vector3 } = {}
Net.event("Profile").OnClientEvent:Connect(function(profile)
	targets = (profile.quest and profile.quest.targets) or {}
end)

local YELLOW = Color3.fromRGB(255, 214, 64)
local arrow = Instance.new("Model")
arrow.Name = "QuestArrow"
local function piece(class: string, size: Vector3): BasePart
	local p = Instance.new(class) :: BasePart
	p.Size = size
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = YELLOW
	p.Parent = arrow
	return p
end
local shaft = piece("Part", Vector3.new(0.7, 0.26, 1.9))
local head = piece("Part", Vector3.new(1.7, 0.27, 1.7)) -- turned 45 degrees: a diamond tip
local outline = piece("Part", Vector3.new(1.0, 0.15, 2.1))
outline.Color = Color3.fromRGB(14, 16, 30)
outline.Material = Enum.Material.SmoothPlastic
outline.Transparency = 0.35

local tag = Instance.new("BillboardGui")
tag.Size = UDim2.fromOffset(90, 26)
tag.StudsOffset = Vector3.new(0, 1.4, 0)
tag.AlwaysOnTop = true
tag.LightInfluence = 0
tag.Adornee = shaft
tag.Name = "QuestArrowTag"
tag.ResetOnSpawn = false
tag.Enabled = false
tag.Parent = player:WaitForChild("PlayerGui")
local tagText = Instance.new("TextLabel")
tagText.BackgroundTransparency = 1
tagText.Size = UDim2.fromScale(1, 1)
tagText.Font = Enum.Font.FredokaOne
tagText.TextScaled = true
tagText.TextColor3 = YELLOW
tagText.TextStrokeTransparency = 0.2
tagText.Parent = tag

local shown = false
local function setShown(v: boolean)
	if v == shown then
		return
	end
	shown = v
	arrow.Parent = v and workspace.CurrentCamera or nil
	tag.Enabled = v
end

local angle = 0
RunService.RenderStepped:Connect(function(dt)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not Settings.questArrow or not root or busy() or #targets == 0 then
		setShown(false)
		return
	end
	local pos = root.Position
	local best, bestD = nil, math.huge
	for _, t in targets do
		local d = (Vector3.new(t.X, 0, t.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude
		if d < bestD then
			best, bestD = t, d
		end
	end
	if not best or bestD < 14 then
		setShown(false)
		return
	end
	setShown(true)
	local flat = Vector3.new(best.X - pos.X, 0, best.Z - pos.Z).Unit
	local target = math.atan2(-flat.X, -flat.Z)
	-- smooth turn
	local diff = (target - angle + math.pi) % (2 * math.pi) - math.pi
	angle += diff * math.min(1, dt * 10)
	local dir = Vector3.new(-math.sin(angle), 0, -math.cos(angle))
	local hipY = pos.Y - 2.6
	local bob = math.sin(os.clock() * 4) * 0.35
	local center = Vector3.new(pos.X, hipY, pos.Z) + dir * (5.6 + bob)
	local cf = CFrame.lookAt(center, center + dir)
	shaft.CFrame = cf
	outline.CFrame = cf * CFrame.new(0, -0.08, 0.15)
	head.CFrame = cf * CFrame.new(0, 0, -1.05) * CFrame.Angles(0, math.rad(45), 0)
	local pulse = 0.15 + (math.sin(os.clock() * 5) + 1) * 0.1
	shaft.Transparency = pulse
	head.Transparency = pulse
	tagText.Text = math.floor(bestD) .. " m"
end)
