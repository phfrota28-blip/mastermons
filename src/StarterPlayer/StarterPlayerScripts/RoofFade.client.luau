-- Hides the roof and back wall of buildings (models with the FadeRoof attribute) while the player is inside,
-- so the top-down camera can see the interior.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer

local buildings = {}
local function scan()
	buildings = {}
	for _, m in workspace:GetDescendants() do
		if (m:IsA("Model") or m:IsA("Folder")) and m:GetAttribute("FadeRoof") then
			-- the zone is a Part named FadeZone, or Interior when that is a Part (in the Volt Gym, Interior is the
			-- folder of the hall's parts and the server adds a FadeZone)
			local zone = m:FindFirstChild("FadeZone")
			if not (zone and zone:IsA("BasePart")) then
				zone = m:FindFirstChild("Interior")
			end
			if zone and zone:IsA("BasePart") then
				local parts = {}
				for _, d in m:GetDescendants() do
					if d:IsA("BasePart") and d:GetAttribute("Fade") then
						table.insert(parts, d)
					end
				end
				-- outside parts linked to this building (e.g. a station in front of it) fade too
				local group = m:GetAttribute("FadeGroup")
				if group then
					for _, d in workspace:GetDescendants() do
						if d:IsA("BasePart") and d:GetAttribute("FadeFor") == group then
							table.insert(parts, d)
						end
					end
				end
				local guis = {}
				for _, p in parts do
					for _, g in p:GetChildren() do
						if g:IsA("SurfaceGui") then
							table.insert(guis, g)
						end
					end
				end
				table.insert(buildings, { zone = zone, parts = parts, guis = guis, alpha = 0 })
			end
		end
	end
end
task.wait(2)
scan()
task.delay(10, scan)

local function inside(zone: BasePart, pos: Vector3): boolean
	local lp = zone.CFrame:PointToObjectSpace(pos)
	local h = zone.Size / 2
	return math.abs(lp.X) <= h.X and math.abs(lp.Z) <= h.Z and lp.Y <= h.Y + 4 and lp.Y >= -h.Y - 4
end

RunService.RenderStepped:Connect(function(dt)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	for _, b in buildings do
		local goal = (root and inside(b.zone, root.Position)) and 1 or 0
		if b.alpha ~= goal then
			b.alpha = goal > b.alpha and math.min(goal, b.alpha + dt * 4) or math.max(goal, b.alpha - dt * 4)
			for _, p in b.parts do
				p.LocalTransparencyModifier = b.alpha
			end
			for _, g in b.guis do
				g.Enabled = b.alpha < 0.5
			end
		end
	end
end)
