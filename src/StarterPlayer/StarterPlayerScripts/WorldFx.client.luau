-- Client-only world effects: spins windmill blades (models with the Spin attribute)
-- and hides the Aqua Gym's VoidFloor from below, so it doesn't cover the sky over the towns.
local RunService = game:GetService("RunService")
local world = workspace:WaitForChild("World")

local mills = {}
local function scan()
	table.clear(mills)
	for _, m in world:GetDescendants() do
		if m:IsA("Model") and m:GetAttribute("Spin") then
			local blades = m:FindFirstChild("Blades")
			if blades and blades.PrimaryPart then
				table.insert(mills, { blades = blades, base = blades:GetPivot() })
			end
		end
	end
end
scan()
task.delay(5, scan)

local angle = 0
RunService.Heartbeat:Connect(function(dt)
	angle = (angle + dt * 0.8) % (math.pi * 2)
	local cam = workspace.CurrentCamera
	for _, m in mills do
		if m.blades.Parent and (not cam or (cam.CFrame.Position - m.base.Position).Magnitude < 260) then
			m.blades:PivotTo(m.base * CFrame.Angles(0, 0, angle))
		end
	end
end)

-- the Aqua Gym's dark VoidFloor sits high above the map: only show it to players inside the gym
local voidFloor = world:WaitForChild("EmberTown"):WaitForChild("AquaGym"):WaitForChild("VoidFloor", 10)
if voidFloor then
	RunService.RenderStepped:Connect(function()
		local cam = workspace.CurrentCamera
		local above = cam and cam.CFrame.Position.Y > voidFloor.Position.Y
		voidFloor.LocalTransparencyModifier = above and 0 or 1
	end)
end
