--[[
	Sprint ("running shoes"): hold Shift, press L3 on a gamepad, or tap the RUN button on touch screens.
	Sprinting raises walk speed, widens the camera a touch and kicks up dust at the feet.
	Only switches between the normal speed and the sprint speed: when something else froze or slowed the
	player (dialogs, cutscenes, customization), sprint leaves the speed alone.
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = ReplicatedStorage:WaitForChild("Mastermons")
local GameConfig = require(M.Data.GameConfig)
local Settings = require(M.Shared.Settings)

local player = Players.LocalPlayer
local BASE = GameConfig.Player.WalkSpeed
local FAST = GameConfig.Player.SprintSpeed or math.floor(BASE * 1.45)

local held = false -- keyboard / gamepad
local toggled = false -- touch button

local dust: ParticleEmitter? = nil
local function setupDust(char: Model)
	local root = char:WaitForChild("HumanoidRootPart", 10)
	if not root then
		return
	end
	local att = Instance.new("Attachment")
	att.Name = "SprintDust"
	att.Position = Vector3.new(0, -2.8, 0.6)
	att.Parent = root
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(235, 225, 210))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 2.2) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.4, 0.7)
	pe.Speed = NumberRange.new(1, 3)
	pe.SpreadAngle = Vector2.new(40, 40)
	pe.EmissionDirection = Enum.NormalId.Back
	pe.Rate = 26
	pe.Enabled = false
	pe.Parent = att
	dust = pe
end
if player.Character then
	task.spawn(setupDust, player.Character)
end
player.CharacterAdded:Connect(setupDust)

local function wantsSprint(): boolean
	if player:GetAttribute("InBattle") or player:GetAttribute("InDialog") or player:GetAttribute("Customizing") then
		return false
	end
	return held or toggled
end

UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		held = true
	elseif input.KeyCode == Enum.KeyCode.ButtonL3 and not processed then
		held = not held
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		held = false
	end
end)

-- touch: a round RUN toggle above the jump button
if UserInputService.TouchEnabled then
	task.spawn(function()
		local pg = player:WaitForChild("PlayerGui")
		local sg = Instance.new("ScreenGui")
		sg.Name = "SprintButton"
		sg.ResetOnSpawn = false
		sg.Parent = pg
		local b = Instance.new("TextButton")
		b.AnchorPoint = Vector2.new(1, 1)
		b.Position = UDim2.new(1, -36, 1, -190)
		b.Size = UDim2.fromOffset(70, 70)
		b.BackgroundColor3 = Color3.fromRGB(30, 33, 54)
		b.BackgroundTransparency = 0.25
		b.Text = "RUN"
		b.Font = Enum.Font.FredokaOne
		b.TextScaled = true
		b.TextColor3 = Color3.new(1, 1, 1)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = b
		local s = Instance.new("UIStroke")
		s.Thickness = 3
		s.Color = Color3.fromRGB(255, 196, 64)
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = b
		local p = Instance.new("UIPadding")
		p.PaddingTop, p.PaddingBottom, p.PaddingLeft, p.PaddingRight = UDim.new(0, 16), UDim.new(0, 16), UDim.new(0, 10), UDim.new(0, 10)
		p.Parent = b
		b.Parent = sg
		b.Activated:Connect(function()
			toggled = not toggled
			b.BackgroundColor3 = toggled and Color3.fromRGB(255, 170, 40) or Color3.fromRGB(30, 33, 54)
		end)
		RunService.Heartbeat:Connect(function()
			sg.Enabled = not player:GetAttribute("InBattle") and not player:GetAttribute("Customizing")
		end)
	end)
end

RunService.Heartbeat:Connect(function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local want = wantsSprint()
	if want and hum.WalkSpeed == BASE then
		hum.WalkSpeed = FAST
	elseif not want and hum.WalkSpeed == FAST then
		hum.WalkSpeed = BASE
	end
	if dust then
		dust.Enabled = Settings.vfx >= 1 and hum.WalkSpeed == FAST and hum.MoveDirection.Magnitude > 0.1 and hum.FloorMaterial ~= Enum.Material.Air
	end
end)
