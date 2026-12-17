-- Fishing: rod in hand, cast the line, bobber floats, "!" on a bite -> press Space / click / tap to reel in.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = ReplicatedStorage:WaitForChild("Mastermons")
local Net = require(M.Shared.Net)
local Sound = require(M.Shared.Sound)
local player = Players.LocalPlayer

local current = nil

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

local gui = Instance.new("ScreenGui")
gui.Name = "Fishing"
gui.ResetOnSpawn = false
gui.DisplayOrder = 20
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")
local panel = Instance.new("TextButton")
panel.AutoButtonColor = false
panel.AnchorPoint = Vector2.new(0.5, 1)
panel.Position = UDim2.new(0.5, 0, 1, -110)
panel.Size = UDim2.fromOffset(420, 70)
panel.BackgroundColor3 = Color3.fromRGB(18, 20, 34)
panel.BackgroundTransparency = 0.1
panel.Font = Enum.Font.FredokaOne
panel.TextScaled = true
panel.TextColor3 = Color3.new(1, 1, 1)
panel.Text = ""
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 14)
local stroke = Instance.new("UIStroke", panel)
stroke.Color = Color3.fromRGB(90, 170, 255)
stroke.Thickness = 3
local pad = Instance.new("UIPadding", panel)
pad.PaddingTop = UDim.new(0, 10)
pad.PaddingBottom = UDim.new(0, 10)

local function cleanup()
	if current then
		for _, i in current.parts do
			i:Destroy()
		end
		if current.conn then
			current.conn:Disconnect()
		end
	end
	current = nil
end

local function reel()
	if not current or current.reeled then
		return
	end
	current.reeled = true
	panel.Text = "Reeling in..."
	Net.event("FishReel"):FireServer(current.id)
end

Net.event("FishStart").OnClientEvent:Connect(function(data)
	cleanup()
	local char = player.Character
	local hand = char and (char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")) :: BasePart?
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hand or not root then
		return
	end
	local c = { id = data.id, parts = {}, reeled = false, bite = false }
	current = c
	-- rod welded to the hand
	local rod = part({ Size = Vector3.new(0.18, 0.18, 6), Color = Color3.fromRGB(120, 80, 45), Anchored = false, Massless = true })
	rod.CFrame = hand.CFrame * CFrame.new(0, -0.6, -2.6) * CFrame.Angles(math.rad(35), 0, 0)
	local w = Instance.new("WeldConstraint")
	w.Part0 = hand
	w.Part1 = rod
	w.Parent = rod
	rod.Parent = char
	table.insert(c.parts, rod)
	local tipAtt = Instance.new("Attachment")
	tipAtt.Position = Vector3.new(0, 0, -3)
	tipAtt.Parent = rod
	-- bobber
	local dir = data.dir
	local water = root.Position + dir * 12
	water = Vector3.new(water.X, 1.7, water.Z)
	local bob = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.7, Color = Color3.fromRGB(230, 50, 60), Position = tipAtt.WorldPosition })
	local cap = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.5, Color = Color3.new(1, 1, 1), Position = tipAtt.WorldPosition })
	bob.Parent = workspace
	cap.Parent = workspace
	table.insert(c.parts, bob)
	table.insert(c.parts, cap)
	local bobAtt = Instance.new("Attachment")
	bobAtt.Parent = bob
	local line = Instance.new("Beam")
	line.Attachment0 = tipAtt
	line.Attachment1 = bobAtt
	line.Width0 = 0.05
	line.Width1 = 0.05
	line.Color = ColorSequence.new(Color3.new(1, 1, 1))
	line.FaceCamera = true
	line.CurveSize0 = -2
	line.Parent = bob
	gui.Enabled = true
	panel.Text = "Casting..."
	pcall(Sound.sfx, "slash", 0.8)
	-- cast arc
	local from = tipAtt.WorldPosition
	local mid = (from + water) / 2 + Vector3.new(0, 5, 0)
	for i = 1, 18 do
		local t = i / 18
		local p = (1 - t) ^ 2 * from + 2 * (1 - t) * t * mid + t ^ 2 * water
		bob.Position = p
		cap.Position = p + Vector3.new(0, 0.3, 0)
		task.wait(0.025)
		if current ~= c then
			return
		end
	end
	pcall(Sound.sfx, "hit", 1.8, 0.4)
	local ring = part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, 1, 1), CFrame = CFrame.new(water) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.new(1, 1, 1), Transparency = 0.2, Material = Enum.Material.Neon })
	ring.Parent = workspace
	TweenService:Create(ring, TweenInfo.new(0.6), { Size = Vector3.new(0.1, 5, 5), Transparency = 1 }):Play()
	game:GetService("Debris"):AddItem(ring, 0.7)
	panel.Text = "Wait for a bite..."
	local t0 = os.clock()
	local biteAt = t0 + (data.wait - 0.5)
	c.conn = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local y = water.Y + math.sin(now * 3) * 0.12
		if now >= biteAt and not c.bite and not c.reeled then
			c.bite = true
			panel.Text = "!!  A BITE!  Press SPACE / click!  !!"
			stroke.Color = Color3.fromRGB(255, 214, 80)
			pcall(Sound.sfx, "hit", 2.2, 0.8)
			local splash = part({ Shape = Enum.PartType.Ball, Size = Vector3.one, Position = water, Color = Color3.fromRGB(200, 240, 255), Transparency = 0.3, Material = Enum.Material.Neon })
			splash.Parent = workspace
			TweenService:Create(splash, TweenInfo.new(0.4), { Size = Vector3.one * 4, Transparency = 1 }):Play()
			game:GetService("Debris"):AddItem(splash, 0.5)
		end
		if c.bite and not c.reeled then
			y = water.Y - 0.5 + math.sin(now * 25) * 0.25
		end
		if c.reeled then
			-- pull the bobber back toward the rod
			local back = bob.Position:Lerp(tipAtt.WorldPosition, 0.12)
			bob.Position = back
			cap.Position = back + Vector3.new(0, 0.3, 0)
			return
		end
		bob.Position = Vector3.new(water.X, y, water.Z)
		cap.Position = bob.Position + Vector3.new(0, 0.3, 0)
	end)
end)

Net.event("FishEnd").OnClientEvent:Connect(function(text)
	stroke.Color = Color3.fromRGB(90, 170, 255)
	if text then
		panel.Text = text
		gui.Enabled = true
	end
	if current then
		current.reeled = true
	end
	local c = current
	task.delay(0.6, function()
		if current == c then
			cleanup()
		end
	end)
	task.delay(2.4, function()
		if not current then
			gui.Enabled = false
		end
	end)
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if not current then
		return
	end
	if input.KeyCode == Enum.KeyCode.Space or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		reel()
	end
end)
panel.Activated:Connect(reel)
