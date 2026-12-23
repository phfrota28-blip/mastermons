-- Client entry point.
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local Modules = script.Parent:WaitForChild("ClientModules")
local M = ReplicatedStorage:WaitForChild("Mastermons")
local Net = require(M.Shared.Net)
local VFX = require(M.Shared.VFX)
local Settings = require(M.Shared.Settings)
local Cam = require(Modules.CameraController)
local HUD = require(Modules.HUD)
local Custom = require(Modules.CustomizationUI)
local Battle = require(Modules.BattleUI)
local MainMenu = require(Modules.MainMenu)

-- Camera is configured immediately, before anything else loads.
Cam.init()

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

HUD.init()
Battle.init()
-- "wants to learn a new move" window for level-ups outside battle (fishing, Training Scroll)
require(Modules.LearnMoveUI).init(function()
	return Battle.active
end, function(text)
	HUD.toast(text, Color3.fromRGB(255, 214, 80))
end)

Battle.onStarted = function()
	HUD.setVisible(false)
	HUD.closeMenu()
end
Battle.onEnded = function()
	HUD.setVisible(true)
	HUD.render()
end
Custom.onClosed = function()
	HUD.setVisible(true)
end

-- Title screen (PLAY / SETTINGS). First-join character customization waits until PLAY.
local played = false
local pendingCustomize = false
local function openFirstCustomize()
	task.spawn(function()
		local char = player.Character or player.CharacterAdded:Wait()
		char:WaitForChild("HumanoidRootPart")
		task.wait(0.3)
		HUD.setVisible(false)
		Custom.open(nil)
	end)
end
MainMenu.open(function()
	played = true
	if pendingCustomize then
		pendingCustomize = false
		openFirstCustomize()
	end
end)

local firstProfile = true
Net.event("Profile").OnClientEvent:Connect(function(profile)
	HUD.profile = profile
	if firstProfile and profile.settings then
		Settings.load(profile.settings)
	end
	HUD.render()
	if MainMenu.isOpen then
		HUD.setVisible(false)
	end
	if firstProfile then
		firstProfile = false
		if profile.avatar == nil then
			-- first join: character customization right after the title screen
			if played then
				openFirstCustomize()
			else
				pendingCustomize = true
			end
		end
	end
end)

Net.event("OpenCustomize").OnClientEvent:Connect(function()
	HUD.setVisible(false)
	HUD.closeMenu()
	Custom.open(HUD.profile and HUD.profile.avatar or {})
end)

-- Re-apply the camera mode whenever the character respawns
player.CharacterAdded:Connect(function()
	if MainMenu.isOpen then
		Cam.setMode("menu")
	elseif not Battle.active and not Custom.isOpen then
		Cam.setMode("explore")
	end
end)

-- Idle / walk animations for NPCs (server-owned models don't run Animate scripts)
task.spawn(function()
	local npcs = workspace:WaitForChild("NPCs", 30)
	if not npcs then
		return
	end
	local walkTracks = {}
	local function setup(model: Instance)
		if not model:IsA("Model") then
			return
		end
		local hum = model:WaitForChild("Humanoid", 10)
		if not hum then
			return
		end
		VFX.idle(model)
		local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
		local a = Instance.new("Animation")
		a.AnimationId = "rbxassetid://507777826"
		local ok, tr = pcall(function()
			return animator:LoadAnimation(a)
		end)
		if ok then
			tr.Looped = true
			walkTracks[model] = tr
		end
	end
	for _, m in npcs:GetChildren() do
		task.spawn(setup, m)
	end
	npcs.ChildAdded:Connect(setup)
	while true do
		task.wait(0.2)
		for model, tr in walkTracks do
			if not model.Parent then
				walkTracks[model] = nil
			else
				local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
				local moving = root and not root.Anchored and root.AssemblyLinearVelocity.Magnitude > 1.5
				if moving and not tr.IsPlaying then
					tr:Play(0.2)
				elseif not moving and tr.IsPlaying then
					tr:Stop(0.2)
				end
			end
		end
	end
end)

Net.event("ClientReady"):FireServer()

-- Area music (village / route / forest / island / cavern...). Battle music is handled by BattleUI.
local Sound = require(M.Shared.Sound)
task.spawn(function()
	while true do
		local char = game:GetService("Players").LocalPlayer.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root then
			Sound.updateArea(root.Position)
		end
		task.wait(0.75)
	end
end)
