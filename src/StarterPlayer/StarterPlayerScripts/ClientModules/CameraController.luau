-- Fixed top-down follow camera (set up the moment the player joins), plus customization and battle shots.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Mastermons.Data.GameConfig)
local CFG = GameConfig.Camera

local player = Players.LocalPlayer
local Cam = {}
Cam.mode = "explore"
Cam.zoom = 1
Cam.battleCF = nil :: CFrame?
local shakeUntil, shakePower = 0, 0
local current: CFrame? = nil
local pullDist: number? = nil -- smoothed camera distance after pulling in front of obstacles

-- Parts that should not push the camera in: invisible, faded (roofs hidden by RoofFade) or characters.
local function ignorable(part: BasePart): boolean
	if part.Transparency > 0.6 or part.LocalTransparencyModifier > 0.6 then
		return true
	end
	local model = part:FindFirstAncestorOfClass("Model")
	if model and model:FindFirstChildOfClass("Humanoid") then
		return true
	end
	if part:FindFirstAncestorOfClass("Accessory") then
		return true
	end
	return false
end

-- How far the camera can sit from `target` along `dir` before something blocks the view.
local function clearDistance(target: Vector3, dir: Vector3, maxDist: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = {}
	if player.Character then
		table.insert(exclude, player.Character)
	end
	params.FilterDescendantsInstances = exclude
	params.IgnoreWater = true
	local radius = CFG.OcclusionRadius or 1.2
	-- shapecasts are capped at 1024 studs; a cast that long means the camera is still gliding after a teleport
	if maxDist > 1000 then
		return maxDist
	end
	for _ = 1, 8 do
		local hit = workspace:Spherecast(target, radius, dir * maxDist, params)
		if not hit then
			break
		end
		local inst = hit.Instance
		if inst:IsA("BasePart") and ignorable(inst) then
			table.insert(exclude, inst)
			params.FilterDescendantsInstances = exclude
		else
			return hit.Distance
		end
	end
	return maxDist
end

local function rootPart(): BasePart?
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Cave detection: a Terrain ceiling over the player's head. Kept for a moment on both edges so walking under a
-- short rock arch or past a gap in the ceiling doesn't flip the camera back and forth.
local caveParams = RaycastParams.new()
caveParams.FilterType = Enum.RaycastFilterType.Include
caveParams.FilterDescendantsInstances = { workspace.Terrain }
caveParams.IgnoreWater = true
local inCave = false
local caveSince = 0
local caveHeadroom = 0 -- smoothed space between the player's chest and the ceiling
-- In narrow tunnels the rock right behind the player would glue the camera to their back, so the camera swings
-- around (yaw, 0 = looking north from the south) to the side with the most room.
local caveYaw = 0
local caveYawGoal = 0
local nextYawScan = 0

local function updateCave(target: Vector3, dt: number)
	local check = CFG.CaveCeilingCheck or 40
	local hit = workspace:Raycast(target, Vector3.new(0, check, 0), caveParams)
	local covered = hit ~= nil
	if covered ~= inCave then
		caveSince += dt
		if caveSince > (covered and 0.25 or 0.6) then
			inCave = covered
			caveSince = 0
		end
	else
		caveSince = 0
	end
	if hit then
		local room = hit.Position.Y - target.Y
		caveHeadroom = caveHeadroom <= 0 and room or caveHeadroom + (room - caveHeadroom) * (1 - math.exp(-dt * 3))
	end
end

local function caveOffset(yaw: number): Vector3
	local up = math.max(2, math.min(CFG.CaveUp or 11, caveHeadroom - (CFG.CaveCeilingGap or 2.5)))
	local back = (CFG.CaveBack or 24) * Cam.zoom
	return Vector3.new(math.sin(yaw) * back, up, math.cos(yaw) * back)
end

-- A few times a second, try camera angles around the player and pick the one with the most free room. The current
-- angle and the default (south) are preferred, so it only swings when that clearly helps and comes back when it can.
local function scanCaveYaw(target: Vector3, now: number)
	if now < nextYawScan then
		return
	end
	nextYawScan = now + 0.2
	local want = (CFG.CaveBack or 24) * Cam.zoom
	local function score(yaw: number): number
		local off = caveOffset(yaw)
		local free = math.min(clearDistance(target, off.Unit, off.Magnitude), off.Magnitude)
		return free / off.Magnitude * want - math.abs(yaw) * 0.6
	end
	local best, bestScore = caveYawGoal, score(caveYawGoal) + 2.5 -- stickiness: keep the current choice unless clearly worse
	for i = -8, 8 do
		local yaw = math.rad(i * 15)
		local sc = score(yaw)
		if sc > bestScore then
			best, bestScore = yaw, sc
		end
	end
	caveYawGoal = best
end

-- The explore camera's position for this frame: high top-down outside, low behind-the-back view inside caves.
local function exploreGoal(target: Vector3): CFrame
	if inCave then
		return CFrame.lookAt(target + caveOffset(caveYaw), target)
	end
	return CFrame.lookAt(target + CFG.Offset * Cam.zoom, target)
end

function Cam.setMode(mode: string, cf: CFrame?)
	Cam.mode = mode
	if mode == "battle" or mode == "scene" then
		Cam.battleCF = cf
		current = cf -- cut, don't glide across the map
	elseif mode == "explore" then
		local root = rootPart()
		if root then
			local target = root.Position + Vector3.new(0, 2, 0)
			inCave, caveSince, caveHeadroom = false, 0, 0
			caveYaw, caveYawGoal, nextYawScan = 0, 0, 0
			updateCave(target, 1) -- decide right away (e.g. after a battle inside a cave)
			updateCave(target, 1)
			if inCave then
				scanCaveYaw(target, os.clock())
				caveYaw = caveYawGoal
			end
			current = exploreGoal(target)
		end
	end
end

function Cam.setBattleShot(cf: CFrame, instant: boolean?)
	Cam.battleCF = cf
	if instant then
		current = cf
	end
end

function Cam.shake(power: number, duration: number)
	shakePower = math.max(shakePower, power)
	shakeUntil = math.max(shakeUntil, os.clock() + duration)
end

local function desired(): CFrame?
	local root = rootPart()
	if (Cam.mode == "battle" or Cam.mode == "scene") and Cam.battleCF then
		return Cam.battleCF
	end
	if not root then
		return nil
	end
	if Cam.mode == "menu" then
		-- title screen: slow wide orbit around where the player spawned
		local a = os.clock() * 0.06
		local center = root.Position + Vector3.new(0, 4, 0)
		local eye = center + Vector3.new(math.cos(a) * 70, 38, math.sin(a) * 70)
		-- aim a bit to the right of the player so the left side stays free for the logo
		local base = CFrame.lookAt(eye, center)
		return CFrame.lookAt(eye, center - base.RightVector * 18)
	end
	if Cam.mode == "customize" then
		local head = root.Position + Vector3.new(0, 1.2, 0)
		local eye = (root.CFrame * CFrame.new(CFG.CustomizeOffset)).Position
		local base = CFrame.lookAt(eye, head)
		-- push the character to the right side of the screen, panel is on the left
		return CFrame.lookAt(eye, head - base.RightVector * 3.2)
	end
	local target = root.Position + Vector3.new(0, 2, 0)
	return exploreGoal(target)
end

local function step(dt: number)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	if cam.CameraType ~= Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Scriptable
	end
	if Cam.mode == "explore" then
		local root = rootPart()
		if root then
			local target = root.Position + Vector3.new(0, 2, 0)
			updateCave(target, dt)
			if inCave then
				scanCaveYaw(target, os.clock())
				caveYaw += (caveYawGoal - caveYaw) * (1 - math.exp(-dt * 2.5))
			else
				caveYaw, caveYawGoal = 0, 0
			end
		end
	end
	local exploreFov = inCave and (CFG.CaveFieldOfView or 60) or CFG.FieldOfView
	local fovGoal = (Cam.mode == "customize" or Cam.mode == "menu") and 50 or (Cam.mode == "battle" and 55 or (Cam.mode == "scene" and 46 or exploreFov))
	if Cam.mode == "explore" then
		cam.FieldOfView += (fovGoal - cam.FieldOfView) * (1 - math.exp(-dt * 5))
	else
		cam.FieldOfView = fovGoal
	end
	local goal = desired()
	if not goal then
		return
	end
	if not current then
		current = goal
	end
	local sharp = (Cam.mode == "battle" and 6) or (Cam.mode == "scene" and 4.5) or (Cam.mode == "menu" and 3) or CFG.FollowSharpness
	current = (current :: CFrame):Lerp(goal, 1 - math.exp(-dt * sharp))
	local out = current :: CFrame
	if Cam.mode == "explore" then
		out = Cam.avoidObstacles(out, dt)
	else
		pullDist = nil
	end
	if os.clock() < shakeUntil then
		local p = shakePower
		out *= CFrame.new(math.random(-100, 100) / 100 * p, math.random(-100, 100) / 100 * p, 0)
	else
		shakePower = 0
	end
	cam.CFrame = out
end

-- If a building or wall sits between the camera and the player, slide the camera forward along its line of
-- sight until it is in front of the obstacle, then ease back out once the view is clear.
function Cam.avoidObstacles(cf: CFrame, dt: number): CFrame
	local root = rootPart()
	if not root then
		return cf
	end
	local target = root.Position + Vector3.new(0, 2, 0)
	local offset = cf.Position - target
	local full = offset.Magnitude
	if full < 0.01 then
		return cf
	end
	local dir = offset.Unit
	local minDist = math.min(inCave and (CFG.CaveMinDistance or 4) or (CFG.OcclusionMinDistance or 8), full)
	local allowed = math.clamp(clearDistance(target, dir, full) - (CFG.OcclusionPadding or 1.5), minDist, full)
	if not pullDist then
		pullDist = allowed
	end
	local d = pullDist :: number
	local sharp = allowed < d and (CFG.OcclusionInSharpness or 30) or (CFG.OcclusionOutSharpness or 4)
	d += (allowed - d) * (1 - math.exp(-dt * sharp))
	d = math.min(d, full)
	pullDist = d
	if d >= full - 0.01 then
		return cf
	end
	return CFrame.lookAt(target + dir * d, target)
end

function Cam.init()
	player.CameraMode = Enum.CameraMode.Classic
	RunService:BindToRenderStep("MastermonsCamera", Enum.RenderPriority.Camera.Value + 1, step)
	UserInputService.InputChanged:Connect(function(input, processed)
		if processed or Cam.mode ~= "explore" then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			Cam.zoom = math.clamp(Cam.zoom - input.Position.Z * CFG.ZoomStep, CFG.ZoomMin, CFG.ZoomMax)
		end
	end)
	UserInputService.TouchPinch:Connect(function(_, scale, _, state, processed)
		if processed or Cam.mode ~= "explore" then
			return
		end
		if state == Enum.UserInputState.Change then
			Cam.zoom = math.clamp(Cam.zoom / (1 + (scale - 1) * 0.05), CFG.ZoomMin, CFG.ZoomMax)
		end
	end)
end

return Cam
