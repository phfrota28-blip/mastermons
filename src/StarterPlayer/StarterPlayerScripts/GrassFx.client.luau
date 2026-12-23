--[[
	Tall-grass feedback: while the player walks inside an encounter zone, leaves and grass bits kick up
	at their feet, so it's clear wild Animons can appear here.
	Zones are the invisible boxes in Workspace.World.EncounterZones.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local M = ReplicatedStorage:WaitForChild("Mastermons")
local Settings = require(M.Shared.Settings)

local player = Players.LocalPlayer
local world = workspace:WaitForChild("World", 30)
local zonesFolder = world and world:WaitForChild("EncounterZones", 30)
if not zonesFolder then
	return
end

local zones: { BasePart } = {}
local function scan()
	table.clear(zones)
	for _, z in zonesFolder:GetDescendants() do
		if z:IsA("BasePart") then
			table.insert(zones, z)
		end
	end
end
scan()
zonesFolder.DescendantAdded:Connect(scan)

local function inside(pos: Vector3): boolean
	for _, z in zones do
		local lp = z.CFrame:PointToObjectSpace(pos)
		local h = z.Size / 2
		if math.abs(lp.X) <= h.X and math.abs(lp.Z) <= h.Z and math.abs(lp.Y) <= h.Y + 6 then
			return true
		end
	end
	return false
end

local emitter: ParticleEmitter? = nil
local function setup(char: Model)
	local root = char:WaitForChild("HumanoidRootPart", 10)
	if not root then
		return
	end
	local att = Instance.new("Attachment")
	att.Name = "GrassFx"
	att.Position = Vector3.new(0, -2.7, 0)
	att.Parent = root
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(110, 200, 80), Color3.fromRGB(190, 235, 110))
	pe.LightEmission = 0.1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0.1) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.4, 0.8)
	pe.Speed = NumberRange.new(4, 8)
	pe.SpreadAngle = Vector2.new(50, 50)
	pe.Acceleration = Vector3.new(0, -18, 0)
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-200, 200)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Rate = 0
	pe.Parent = att
	emitter = pe
end
if player.Character then
	task.spawn(setup, player.Character)
end
player.CharacterAdded:Connect(setup)

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.12 then
		return
	end
	acc = 0
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or not emitter or player:GetAttribute("InBattle") or Settings.vfx < 1 then
		return
	end
	local moving = hum.MoveDirection.Magnitude > 0.1 and hum.FloorMaterial ~= Enum.Material.Air
	if moving and inside(root.Position) then
		emitter:Emit(Settings.vfx >= 2 and 4 or 2)
	end
end)
