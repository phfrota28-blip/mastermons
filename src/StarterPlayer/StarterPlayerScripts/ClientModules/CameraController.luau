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

local function rootPart(): BasePart?
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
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
			current = CFrame.lookAt(target + CFG.Offset * Cam.zoom, target)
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
	return CFrame.lookAt(target + CFG.Offset * Cam.zoom, target)
end

local function step(dt: number)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	if cam.CameraType ~= Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Scriptable
	end
	cam.FieldOfView = (Cam.mode == "customize" or Cam.mode == "menu") and 50 or (Cam.mode == "battle" and 55 or (Cam.mode == "scene" and 46 or CFG.FieldOfView))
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
	if os.clock() < shakeUntil then
		local p = shakePower
		out *= CFrame.new(math.random(-100, 100) / 100 * p, math.random(-100, 100) / 100 * p, 0)
	else
		shakePower = 0
	end
	cam.CFrame = out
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
