--[[
	Healing scene (Healing Houses and Mom): the team's portraits line up on a healing tray, a soft
	jingle of chimes plays for each one, every HP bar refills and green light rises around the player.
	Sent by the server (HealFx) right before the healer's dialog.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local M = ReplicatedStorage:WaitForChild("Mastermons")
local Characters = require(M.Data.Characters)
local Net = require(M.Shared.Net)
local Sound = require(M.Shared.Sound)
local Settings = require(M.Shared.Settings)
local UI = require(script.Parent:WaitForChild("ClientModules"):WaitForChild("UIKit"))

local T = UI.Theme
local GREEN = Color3.fromRGB(110, 240, 150)

local function tween(inst: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?): Tween
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

-- rings of light rising around the player
local function worldGlow()
	if Settings.vfx < 1 then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	for i = 1, 4 do
		task.delay(i * 0.35, function()
			local ring = Instance.new("Part")
			ring.Shape = Enum.PartType.Cylinder
			ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch, ring.CastShadow = true, false, false, false, false
			ring.Material = Enum.Material.Neon
			ring.Color = GREEN
			ring.Transparency = 0.2
			ring.Size = Vector3.new(0.15, 6, 6)
			ring.CFrame = CFrame.new(root.Position - Vector3.new(0, 2.8, 0)) * CFrame.Angles(0, 0, math.rad(90))
			ring.Parent = workspace
			tween(ring, 1.2, { CFrame = ring.CFrame + Vector3.new(0, 6, 0), Size = Vector3.new(0.15, 2.5, 2.5), Transparency = 1 })
			Debris:AddItem(ring, 1.3)
		end)
	end
	local att = Instance.new("Attachment")
	att.Parent = root
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(GREEN, Color3.new(1, 1, 1))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.8, 1.3)
	pe.Speed = NumberRange.new(2, 5)
	pe.SpreadAngle = Vector2.new(60, 60)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Rate = 30
	pe.Parent = att
	task.delay(1.8, function()
		pe.Enabled = false
	end)
	Debris:AddItem(att, 3.2)
end

Net.event("HealFx").OnClientEvent:Connect(function(team)
	if typeof(team) ~= "table" then
		return
	end
	local sg = UI.screen("HealFx", 18)
	local count = math.max(#team, 1)
	local width = count * 92 + 40
	local tray = UI.new("Frame", { BackgroundColor3 = T.bg, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 160), Size = UDim2.fromOffset(width, 150), Parent = sg },
		{ UI.corner(18), UI.stroke(GREEN, 3, 0) })
	tween(tray, 0.35, { Position = UDim2.new(0.5, 0, 1, -170) }, Enum.EasingStyle.Back)
	UI.new("TextLabel", { Text = "HEALING YOUR TEAM...", Font = T.title, TextScaled = true, TextColor3 = GREEN, Size = UDim2.new(1, -20, 0, 24), Position = UDim2.fromOffset(10, 8), Parent = tray })
	local row = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -40, 0, 100), Position = UDim2.fromOffset(20, 40), Parent = tray },
		{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 12), HorizontalAlignment = Enum.HorizontalAlignment.Center }) })
	local fills = {}
	for i, m in team do
		local slot = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(80, 100), LayoutOrder = i, Parent = row })
		if Characters.List[m.id] then
			UI.portrait(m.id, { Size = UDim2.fromOffset(80, 80), Parent = slot })
		end
		local back = UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(12, 12, 20), Size = UDim2.new(1, 0, 0, 10), Position = UDim2.fromOffset(0, 88), Parent = slot }, { UI.corner(5) })
		local f = tonumber(m.frac) or 1
		local fill = UI.new("Frame", { BackgroundColor3 = f > 0.5 and T.good or (f > 0.2 and Color3.fromRGB(255, 200, 50) or T.bad), Size = UDim2.fromScale(f, 1), Parent = back }, { UI.corner(5) })
		fills[i] = fill
	end
	worldGlow()
	for i, fill in fills do
		task.wait(0.28)
		Sound.sfx("heal", 1 + i * 0.08)
		tween(fill, 0.4, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = T.good })
	end
	task.wait(0.5)
	local done = tray:FindFirstChildOfClass("TextLabel")
	if done then
		done.Text = "ALL HEALED!"
	end
	Sound.sfx("levelUp", 1.2, 0.7)
	task.wait(0.9)
	tween(tray, 0.3, { Position = UDim2.new(0.5, 0, 1, 160) })
	task.delay(0.35, function()
		sg:Destroy()
	end)
end)
