-- Moves the little follower Animons (Workspace.Followers.<UserId>) along each player's trail.
-- Runs on every client for every player, so it is smooth everywhere. Settings > Followers hides them.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Settings = require(ReplicatedStorage:WaitForChild("Mastermons"):WaitForChild("Shared"):WaitForChild("Settings"))

local root = workspace:WaitForChild("Followers")
local GAP = 4.2 -- studs between followers on the trail
local WALK_ANIM = "rbxassetid://507777826"
local IDLE_ANIM = "rbxassetid://507766666"

local trails: { [number]: { Vector3 } } = {}
local info: { [Model]: any } = {}

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function setVisible(rig: Model, v: boolean)
	local i = info[rig]
	if i.visible == v then
		return
	end
	i.visible = v
	for _, d in rig:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			d.LocalTransparencyModifier = v and 0 or 1
		end
	end
end

local function setup(rig: Model)
	if info[rig] then
		return
	end
	local hum = rig:WaitForChild("Humanoid", 5) :: Humanoid?
	local rr = rig:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not rr then
		return
	end
	local cf, size = rig:GetBoundingBox()
	local i = { hip = rig:GetPivot().Position.Y - (cf.Position.Y - size.Y / 2), pos = rig:GetPivot().Position, yaw = 0, visible = true, t = math.random() * 10 }
	if hum then
		local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
		local function load(id)
			local a = Instance.new("Animation")
			a.AnimationId = id
			local ok, tr = pcall(function()
				return animator:LoadAnimation(a)
			end)
			if ok then
				tr.Looped = true
				return tr
			end
			return nil
		end
		i.walk = load(WALK_ANIM)
		i.idle = load(IDLE_ANIM)
		if i.idle then
			i.idle:Play()
		end
	end
	info[rig] = i
	rig.AncestryChanged:Connect(function(_, parent)
		if not parent then
			info[rig] = nil
		end
	end)
end

local function watch(folder: Instance)
	for _, r in folder:GetChildren() do
		if r:IsA("Model") then
			task.spawn(setup, r)
		end
	end
	folder.ChildAdded:Connect(function(r)
		if r:IsA("Model") then
			task.spawn(setup, r)
		end
	end)
end
for _, f in root:GetChildren() do
	watch(f)
end
root.ChildAdded:Connect(watch)

-- point that lies `dist` studs back along the trail (newest point last)
local function along(trail: { Vector3 }, from: Vector3, dist: number): Vector3?
	local prev = from
	local left = dist
	for k = #trail, 1, -1 do
		local p = trail[k]
		local seg = (p - prev).Magnitude
		if seg >= left then
			return prev:Lerp(p, left / seg)
		end
		left -= seg
		prev = p
	end
	return nil
end

RunService.Heartbeat:Connect(function(dt)
	local ignore = { root, workspace:FindFirstChild("ClientVFX"), workspace:FindFirstChild("NPCs") }
	for _, plr in Players:GetPlayers() do
		if plr.Character then
			table.insert(ignore, plr.Character)
		end
	end
	rayParams.FilterDescendantsInstances = ignore
	for _, folder in root:GetChildren() do
		local owner = Players:GetPlayerByUserId(tonumber(folder.Name) or 0)
		local char = owner and owner.Character
		local proot = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hidden = not Settings.followers or not proot or (owner :: Player):GetAttribute("InBattle") == true
		local uid = tonumber(folder.Name) or 0
		local trail = trails[uid]
		if not trail then
			trail = {}
			trails[uid] = trail
		end
		if proot then
			local here = Vector3.new(proot.Position.X, proot.Position.Y, proot.Position.Z)
			local last = trail[#trail]
			if not last or (here - last).Magnitude > 0.6 then
				if last and (here - last).Magnitude > 30 then
					table.clear(trail) -- teleported
				end
				table.insert(trail, here)
				if #trail > 160 then
					table.remove(trail, 1)
				end
			end
		end
		for _, rig in folder:GetChildren() do
			local i = info[rig]
			if i and rig:IsA("Model") then
				setVisible(rig, not hidden)
				if not hidden and proot then
					local idx = rig:GetAttribute("Index") or 1
					local goal = along(trail, proot.Position, GAP * idx)
						or (proot.CFrame * CFrame.new(1.2 * idx, 0, 2.5 * idx)).Position
					-- teleport if far away
					if (goal - i.pos).Magnitude > 40 then
						i.pos = goal
					end
					local newPos = i.pos:Lerp(goal, math.min(1, dt * 8))
					local moved = Vector3.new(newPos.X - i.pos.X, 0, newPos.Z - i.pos.Z)
					local speed = moved.Magnitude / math.max(dt, 1e-3)
					i.pos = newPos
					if moved.Magnitude > 0.01 then
						i.yaw = math.atan2(-moved.X, -moved.Z)
					else
						-- idle: look the same way as the player
						local lv = proot.CFrame.LookVector
						i.yaw = i.yaw + (math.atan2(-lv.X, -lv.Z) - i.yaw) * 0
					end
					local hit = workspace:Raycast(newPos + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0), rayParams)
					local y = (hit and hit.Position.Y or (proot.Position.Y - 3)) + i.hip
					local moving = speed > 1.5
					i.t += dt
					if moving then
						y += math.abs(math.sin(i.t * 11)) * 0.35
					end
					rig:PivotTo(CFrame.new(newPos.X, y, newPos.Z) * CFrame.Angles(0, i.yaw, 0))
					if i.walk then
						if moving and not i.walk.IsPlaying then
							i.walk:Play(0.15)
						elseif not moving and i.walk.IsPlaying then
							i.walk:Stop(0.25)
						end
					end
				end
			end
		end
	end
end)
