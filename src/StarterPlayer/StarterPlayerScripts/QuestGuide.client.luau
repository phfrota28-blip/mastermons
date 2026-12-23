--[[
	QUEST GUIDE: glowing arrows on the ground that lead to the current quest's goal (like Animon's floor
	arrows), a light beacon over the goal and a distance tag.
	Targets come from the quest's goal in Data.World.Quests:
	  choose_starter -> the starter table in the lab      rival_battle -> Rival Kai
	  defeat_npc / talk -> that NPC                       defeat_wild / recruit -> nearest tall-grass zone
	The path uses PathfindingService (falls back to a straight line). Hidden in battles, dialogs and
	customization, near the goal, and when Settings.vfx is 0.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local PathfindingService = game:GetService("PathfindingService")

local M = ReplicatedStorage:WaitForChild("Mastermons")
local World = require(M.Data.World)
local Net = require(M.Shared.Net)
local Settings = require(M.Shared.Settings)

local player = Players.LocalPlayer
local questId: string? = nil
local ARROWS = 7
local SPACING = 4.5
local COLOR = Color3.fromRGB(255, 210, 70)

local folder = Instance.new("Folder")
folder.Name = "QuestGuide"
folder.Parent = workspace

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = folder
	return p
end

-- chevron arrows: two thin bars in a V, built once and moved every frame
local arrows = {}
for i = 1, ARROWS do
	local m = Instance.new("Model")
	m.Name = "Arrow" .. i
	local a = part({ Size = Vector3.new(0.45, 0.12, 2.2), Color = COLOR, Transparency = 1 })
	local b = part({ Size = Vector3.new(0.45, 0.12, 2.2), Color = COLOR, Transparency = 1 })
	a.Parent, b.Parent = m, m
	m.Parent = folder
	arrows[i] = { a = a, b = b }
end

local beacon = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(60, 3, 3), Color = COLOR, Transparency = 1, Material = Enum.Material.ForceField })
local tagAnchor = part({ Size = Vector3.one * 0.2, Transparency = 1 })
local tag = Instance.new("BillboardGui")
tag.Size = UDim2.fromOffset(160, 44)
tag.StudsOffset = Vector3.new(0, 6, 0)
tag.AlwaysOnTop = true
tag.MaxDistance = 2000
tag.Adornee = tagAnchor
tag.Enabled = false
local tagText = Instance.new("TextLabel")
tagText.BackgroundTransparency = 1
tagText.Size = UDim2.fromScale(1, 1)
tagText.Font = Enum.Font.FredokaOne
tagText.TextScaled = true
tagText.TextColor3 = COLOR
tagText.TextStrokeTransparency = 0
tagText.Parent = tag
tag.Parent = folder

local function npcPos(id: string): Vector3?
	local npcs = workspace:FindFirstChild("NPCs")
	local m = npcs and npcs:FindFirstChild(id)
	return m and m:IsA("Model") and m:GetPivot().Position or nil
end

local function targetPos(from: Vector3): Vector3?
	if not questId then
		return nil
	end
	local q
	for _, quest in World.Quests do
		if quest.id == questId then
			q = quest
			break
		end
	end
	if not q then
		return nil
	end
	local g = q.goal
	if g.type == "choose_starter" then
		local w = workspace:FindFirstChild("World")
		local t = w and w:FindFirstChild("StarterTable", true)
		if t then
			return t:IsA("Model") and t:GetPivot().Position or (t :: BasePart).Position
		end
		return npcPos("prof_kiri")
	elseif g.type == "rival_battle" then
		return npcPos("rival_kai")
	elseif (g.type == "defeat_npc" or g.type == "talk") and g.npc then
		return npcPos(g.npc)
	elseif g.type == "defeat_wild" or g.type == "recruit" then
		local w = workspace:FindFirstChild("World")
		local zones = w and w:FindFirstChild("EncounterZones")
		local best, bestD = nil, math.huge
		if zones then
			for _, z in zones:GetDescendants() do
				if z:IsA("BasePart") and (not g.zone or z:GetAttribute("ZoneId") == g.zone or string.find(tostring(z:GetAttribute("ZoneId")), g.zone, 1, true)) then
					local d = (z.Position - from).Magnitude
					if d < bestD then
						best, bestD = z.Position, d
					end
				end
			end
			-- no zone matched the name: any tall grass will do
			if not best and g.zone then
				for _, z in zones:GetDescendants() do
					if z:IsA("BasePart") then
						local d = (z.Position - from).Magnitude
						if d < bestD then
							best, bestD = z.Position, d
						end
					end
				end
			end
		end
		return best
	end
	return nil
end

Net.event("Profile").OnClientEvent:Connect(function(profile)
	questId = profile and profile.quest and profile.quest.id or nil
end)

-- path (refreshed every ~1.2 s)
local points: { Vector3 } = {}
local lastCompute = 0
local computing = false
local function recompute(from: Vector3, to: Vector3)
	if computing then
		return
	end
	computing = true
	task.spawn(function()
		local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4 })
		local ok = pcall(function()
			path:ComputeAsync(from, to)
		end)
		local pts = {}
		if ok and path.Status == Enum.PathStatus.Success then
			for _, wp in path:GetWaypoints() do
				table.insert(pts, wp.Position)
			end
		else
			pts = { from, to }
		end
		points = pts
		computing = false
	end)
end

-- point at distance d along the polyline, plus the direction there
local function along(d: number): (Vector3?, Vector3?)
	local acc = 0
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local seg = (b - a).Magnitude
		if seg > 0.01 then
			if acc + seg >= d then
				local t = (d - acc) / seg
				return a:Lerp(b, t), (b - a).Unit
			end
			acc += seg
		end
	end
	return nil, nil
end

local function hideAll()
	for _, ar in arrows do
		ar.a.Transparency = 1
		ar.b.Transparency = 1
	end
	beacon.Transparency = 1
	tag.Enabled = false
end

local clock = 0
RunService.Heartbeat:Connect(function(dt)
	clock += dt
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local blocked = player:GetAttribute("InBattle") or player:GetAttribute("InDialog") or player:GetAttribute("Customizing")
		or Settings.vfx <= 0 or Settings.questArrow == false or not root or not hum or workspace:FindFirstChild("StarterCeremony")
	local goal = (not blocked and root) and targetPos(root.Position) or nil
	if not goal or not root or not hum then
		hideAll()
		return
	end
	local feet = root.Position - Vector3.new(0, hum.HipHeight + root.Size.Y / 2 - 0.15, 0)
	local dist = (Vector3.new(goal.X, 0, goal.Z) - Vector3.new(feet.X, 0, feet.Z)).Magnitude

	-- beacon + distance
	beacon.CFrame = CFrame.new(goal + Vector3.new(0, 28, 0)) * CFrame.Angles(0, 0, math.rad(90))
	beacon.Transparency = dist < 14 and 1 or (0.35 + math.sin(clock * 3) * 0.1)
	tagAnchor.Position = goal
	tag.Enabled = dist >= 14
	tagText.Text = "★ " .. math.floor(dist) .. "m"

	if dist < 14 then
		for _, ar in arrows do
			ar.a.Transparency = 1
			ar.b.Transparency = 1
		end
		return
	end
	if os.clock() - lastCompute > 1.2 then
		lastCompute = os.clock()
		recompute(feet, goal)
	end
	if #points < 2 then
		points = { feet, goal }
	end
	-- re-anchor the path's start at the player so the arrows begin at their feet
	points[1] = feet
	local scroll = (clock * 4) % SPACING
	for i, ar in arrows do
		local d = 3 + (i - 1) * SPACING + scroll
		local p, dir = along(d)
		if p and dir then
			local flat = Vector3.new(dir.X, 0, dir.Z)
			if flat.Magnitude < 0.01 then
				flat = Vector3.new(0, 0, -1)
			end
			flat = flat.Unit
			local cf = CFrame.lookAt(Vector3.new(p.X, feet.Y + 0.1, p.Z), Vector3.new(p.X, feet.Y + 0.1, p.Z) + flat)
			ar.a.CFrame = cf * CFrame.new(-0.6, 0, 0.3) * CFrame.Angles(0, math.rad(-40), 0)
			ar.b.CFrame = cf * CFrame.new(0.6, 0, 0.3) * CFrame.Angles(0, math.rad(40), 0)
			-- fade in near the feet, fade out at the far end
			local fade = math.clamp(math.min((d - 3) / 3, (ARROWS * SPACING - d) / 6), 0, 1)
			local tr = 1 - 0.75 * fade
			ar.a.Transparency = tr
			ar.b.Transparency = tr
		else
			ar.a.Transparency = 1
			ar.b.Transparency = 1
		end
	end
end)
