-- Badge ceremony: when the server says a Gym badge was earned, show a big animated badge
-- (drop-in with bounce, spinning light rays, sparkles, shine) once the battle screen has closed.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = ReplicatedStorage:WaitForChild("Mastermons")
local Net = require(M.Shared.Net)
local okSound, Sound = pcall(require, M.Shared.Sound)

local player = Players.LocalPlayer

-- look of each badge (add new gyms here)
local STYLES = {
	["Tide Badge"] = { icon = "🌊", a = Color3.fromRGB(70, 190, 255), b = Color3.fromRGB(20, 80, 200), rim = Color3.fromRGB(190, 240, 255) },
	["Flame Badge"] = { icon = "🔥", a = Color3.fromRGB(255, 170, 60), b = Color3.fromRGB(210, 50, 30), rim = Color3.fromRGB(255, 230, 150) },
	["Wind Badge"] = { icon = "🌀", a = Color3.fromRGB(140, 240, 190), b = Color3.fromRGB(30, 150, 110), rim = Color3.fromRGB(220, 255, 235) },
}
local DEFAULT = { icon = "★", a = Color3.fromRGB(255, 220, 90), b = Color3.fromRGB(220, 140, 20), rim = Color3.fromRGB(255, 250, 200) }

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function tween(o, t, props, style, dir)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local queue = {}
local playing = false

local function play(badge: string, leader: string?)
	local st = STYLES[badge] or DEFAULT
	local gui = new("ScreenGui", { Name = "BadgeCeremony", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 50, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))
	local dim = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0 }, gui)
	tween(dim, 0.4, { BackgroundTransparency = 0.35 })

	local holder = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.44), Size = UDim2.fromOffset(260, 260), BackgroundTransparency = 1 }, gui)
	local scale = new("UIScale", { Scale = 0 }, holder)

	-- light rays behind the badge
	local rays = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(620, 620), BackgroundTransparency = 1, ZIndex = 1 }, holder)
	for i = 0, 11 do
		local r = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(34, 620), Rotation = i * 15,
			BackgroundColor3 = st.rim, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 1 }, rays)
		new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 1) }), Rotation = 90 }, r)
		tween(r, 0.6, { BackgroundTransparency = (i % 2 == 0) and 0.55 or 0.75 })
	end
	local glow = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(360, 360), BackgroundColor3 = st.a, BackgroundTransparency = 1, ZIndex = 1 }, holder)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, glow)
	new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.7, 0.85), NumberSequenceKeypoint.new(1, 1) }) }, glow)
	tween(glow, 0.6, { BackgroundTransparency = 0 })

	-- the badge: rim + gem + icon + shine
	local spin = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(230, 230), BackgroundTransparency = 1, ZIndex = 3 }, holder)
	local rim = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = st.rim, ZIndex = 3 }, spin)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, rim)
	new("UIStroke", { Thickness = 6, Color = Color3.fromRGB(255, 255, 255), Transparency = 0.2 }, rim)
	local gem = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.8, 0.8), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 4, ClipsDescendants = true }, rim)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, gem)
	new("UIGradient", { Color = ColorSequence.new(st.a, st.b), Rotation = 60 }, gem)
	new("TextLabel", { Size = UDim2.fromScale(0.8, 0.8), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, Text = st.icon, TextScaled = true, Font = Enum.Font.FredokaOne, TextColor3 = Color3.new(1, 1, 1), ZIndex = 5 }, gem)
	local shine = new("Frame", { Size = UDim2.new(0.25, 0, 1.6, 0), Position = UDim2.fromScale(-0.6, -0.3), Rotation = 25, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.45, BorderSizePixel = 0, ZIndex = 6 }, gem)

	-- texts
	local title = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.66), Size = UDim2.new(0.8, 0, 0, 64), BackgroundTransparency = 1,
		Text = string.upper(badge), Font = Enum.Font.FredokaOne, TextScaled = true, TextColor3 = st.rim, TextTransparency = 1, ZIndex = 7 }, gui)
	new("UIStroke", { Thickness = 3, Color = st.b, Transparency = 0 }, title)
	local sub = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.66), Size = UDim2.new(0.8, 0, 0, 30), BackgroundTransparency = 1,
		Text = (leader and ("You defeated " .. leader .. "!") or "You earned a new badge!"), Font = Enum.Font.FredokaOne, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), TextTransparency = 1, ZIndex = 7 }, gui)
	sub.Position = UDim2.new(0.5, 0, 0.66, 70)
	local hint = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24), Size = UDim2.new(0.6, 0, 0, 22), BackgroundTransparency = 1,
		Text = "Click to continue", Font = Enum.Font.FredokaOne, TextScaled = true, TextColor3 = Color3.fromRGB(220, 220, 220), TextTransparency = 1, ZIndex = 7 }, gui)

	-- drop in: grow with a bounce while spinning a full turn
	spin.Rotation = -360
	if okSound then
		pcall(Sound.sfx, "levelUp")
	end
	tween(scale, 0.75, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	tween(spin, 0.9, { Rotation = 0 }, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	task.wait(0.8)
	if okSound then
		pcall(Sound.sfx, "victory")
	end

	-- sparkle burst
	for i = 1, 26 do
		local a = math.rad(i * (360 / 26) + math.random(-6, 6))
		local p = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.44), Size = UDim2.fromOffset(10, 10), Rotation = 45,
			BackgroundColor3 = (i % 3 == 0) and Color3.new(1, 1, 1) or st.rim, BorderSizePixel = 0, ZIndex = 8 }, gui)
		local dist = math.random(170, 300)
		tween(p, 0.9, { Position = UDim2.new(0.5, math.cos(a) * dist, 0.44, math.sin(a) * dist), Size = UDim2.fromOffset(4, 4), BackgroundTransparency = 1, Rotation = 225 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		task.delay(1, function()
			p:Destroy()
		end)
	end
	-- pulse + shine + text
	tween(scale, 0.15, { Scale = 1.12 }).Completed:Wait()
	tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	tween(shine, 0.6, { Position = UDim2.fromScale(1.4, -0.3) })
	tween(title, 0.4, { TextTransparency = 0 })
	task.wait(0.25)
	tween(sub, 0.4, { TextTransparency = 0 })

	-- keep the rays turning slowly until closed
	local conn = RunService.RenderStepped:Connect(function(dt)
		rays.Rotation = (rays.Rotation + dt * 18) % 360
	end)
	local closed = false
	local btn = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 9 }, gui)
	btn.Activated:Connect(function()
		closed = true
	end)
	task.wait(1)
	tween(hint, 0.4, { TextTransparency = 0.2 })
	local t0 = os.clock()
	local shineAgain = os.clock()
	while not closed and os.clock() - t0 < 7 do
		if os.clock() - shineAgain > 2.2 then
			shineAgain = os.clock()
			shine.Position = UDim2.fromScale(-0.6, -0.3)
			tween(shine, 0.6, { Position = UDim2.fromScale(1.4, -0.3) })
		end
		task.wait(0.1)
	end

	-- fly away
	tween(scale, 0.35, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	for _, o in { title, sub, hint } do
		tween(o, 0.3, { TextTransparency = 1 })
	end
	tween(dim, 0.4, { BackgroundTransparency = 1 })
	task.wait(0.45)
	conn:Disconnect()
	gui:Destroy()
end

local function runQueue()
	if playing then
		return
	end
	playing = true
	while #queue > 0 do
		-- wait for the battle screen and its dialogs to finish
		local t = os.clock()
		while (player:GetAttribute("InBattle") or player:GetAttribute("InDialog")) and os.clock() - t < 60 do
			task.wait(0.25)
		end
		task.wait(0.8)
		local item = table.remove(queue, 1)
		local ok, err = pcall(play, item[1], item[2])
		if not ok then
			warn("[BadgeFx]", err)
		end
	end
	playing = false
end

Net.event("BadgeGet").OnClientEvent:Connect(function(badge, leader)
	if typeof(badge) ~= "string" then
		return
	end
	table.insert(queue, { badge, typeof(leader) == "string" and leader or nil })
	task.spawn(runQueue)
end)
