-- Builds R15 character models from catalog-ID model data, with a cache so each look loads only once.
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AvatarBuilder = require(ReplicatedStorage.Mastermons.Shared.AvatarBuilder)

local RigFactory = {}

-- Cached rigs live in ReplicatedStorage so clients can also clone them for 3D portraits (ViewportFrames).
local cacheFolder = ReplicatedStorage:FindFirstChild("RigCache") or Instance.new("Folder")
cacheFolder.Name = "RigCache"
cacheFolder.Parent = ReplicatedStorage
local _ = ServerStorage

local building: { [string]: boolean } = {}

local function create(desc: HumanoidDescription): Model?
	local ok, rig = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if ok then
		return rig
	end
	warn("[Mastermons] Rig build failed, using a plain body:", rig)
	local plain = Instance.new("HumanoidDescription")
	plain.HeadColor = desc.HeadColor
	plain.TorsoColor = desc.TorsoColor
	plain.LeftArmColor = desc.LeftArmColor
	plain.RightArmColor = desc.RightArmColor
	plain.LeftLegColor = desc.LeftLegColor
	plain.RightLegColor = desc.RightLegColor
	local ok2, rig2 = pcall(function()
		return Players:CreateHumanoidModelFromDescription(plain, Enum.HumanoidRigType.R15)
	end)
	return ok2 and rig2 or nil
end

local function prep(rig: Model, displayName: string)
	local hum = rig:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.DisplayName = displayName
		hum.BreakJointsOnDeath = false
	end
	for _, d in rig:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
		end
	end
end

-- key: unique cache key (e.g. character id). model: catalog model table. Returns a fresh clone.
function RigFactory.build(key: string, model: any, displayName: string?): Model?
	while building[key] do
		task.wait()
	end
	local cached = cacheFolder:FindFirstChild(key)
	if not cached then
		building[key] = true
		local rig = create(AvatarBuilder.fromModel(model))
		building[key] = nil
		if not rig then
			return nil
		end
		rig.Name = key
		prep(rig, displayName or key)
		rig.Parent = cacheFolder
		cached = rig
	end
	local clone = (cached :: Model):Clone()
	clone.Name = displayName or key
	return clone
end

-- Builds every roster character in the background so portraits are ready
function RigFactory.prebuildRoster()
	local Characters = require(ReplicatedStorage.Mastermons.Data.Characters)
	task.spawn(function()
		for id, c in Characters.List do
			local rig = RigFactory.build(id, c.model, c.name)
			if rig then
				rig:Destroy()
			end
		end
	end)
end

-- Uncached build from an existing description (used for the player's own trainer model in battle)
function RigFactory.fromDescription(desc: HumanoidDescription, displayName: string): Model?
	local rig = create(desc)
	if rig then
		prep(rig, displayName)
	end
	return rig
end

-- Places a rig standing on the ground at cf (cf = feet position + facing). Anchors the root.
function RigFactory.place(rig: Model, cf: CFrame)
	local hum = rig:FindFirstChildOfClass("Humanoid")
	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
	if not root then
		return
	end
	root.Anchored = true
	if hum then
		-- anchored display rigs don't need physics states (prevents FallingDown/ragdoll poses)
		hum.EvaluateStateMachine = false
	end
	local hip = hum and hum.HipHeight or 2
	rig:PivotTo(cf + Vector3.new(0, hip + root.Size.Y / 2, 0))
end

return RigFactory
