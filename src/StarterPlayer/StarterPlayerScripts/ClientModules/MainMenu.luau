-- Title screen shown when the player joins: game logo over a slow cinematic camera, PLAY and SETTINGS.
-- Client.client opens it right after the HUD loads; PLAY hands control back to the game.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local UI = require(script.Parent.UIKit)
local Cam = require(script.Parent.CameraController)
local HUD = require(script.Parent.HUD)
local T = UI.Theme

local player = Players.LocalPlayer

local MainMenu = {}
MainMenu.isOpen = false

-- While the title screen is up the character stays put: movement keys are swallowed and the root is anchored locally.
local FREEZE_ACTION = "MainMenuFreeze"
local function sink()
	return Enum.ContextActionResult.Sink
end
local function anchor(on: boolean)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = on
	end
end
local function freeze(on: boolean)
	if on then
		ContextActionService:BindActionAtPriority(FREEZE_ACTION, sink, false, Enum.ContextActionPriority.High.Value + 100,
			Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right,
			Enum.KeyCode.Space, Enum.KeyCode.Thumbstick1, Enum.KeyCode.ButtonA)
	else
		ContextActionService:UnbindAction(FREEZE_ACTION)
	end
	anchor(on)
end
player.CharacterAdded:Connect(function(char)
	if MainMenu.isOpen then
		char:WaitForChild("HumanoidRootPart", 10)
		anchor(MainMenu.isOpen)
	end
end)

function MainMenu.open(onPlay: (() -> ())?)
	if MainMenu.isOpen then
		return
	end
	MainMenu.isOpen = true
	player:SetAttribute("InMenu", true)
	HUD.setVisible(false)
	HUD.closeMenu()
	Cam.setMode("menu")
	freeze(true)

	-- DisplayOrder 11: below the Settings window (12), so it opens on top of the title screen
	local sg = UI.screen("MainMenu", 11)

	-- darken the left side so the logo and buttons read over the world
	UI.new("Frame", { Name = "Shade", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0, Size = UDim2.fromScale(1, 1), Parent = sg }, {
		UI.new("UIGradient", {
			Rotation = 0,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.15),
				NumberSequenceKeypoint.new(0.55, 0.65),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})

	local panel = UI.new("Frame", { Name = "Panel", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.07, 0, 0.5, 0),
		Size = UDim2.fromScale(0.4, 0.8), Parent = sg }, { UI.new("UISizeConstraint", { MaxSize = Vector2.new(520, 620), MinSize = Vector2.new(260, 300) }) })

	-- logo
	local logo = UI.new("TextLabel", { Name = "Logo", Text = "ANIMON X", Font = T.title, TextScaled = true, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(1, 0.22), Position = UDim2.fromScale(0, 0.04), Parent = panel }, {
		UI.new("UIStroke", { Color = Color3.fromRGB(60, 30, 0), Thickness = 4, Transparency = 0 }),
		UI.gradient(Color3.fromRGB(255, 236, 140), Color3.fromRGB(255, 150, 40)),
	})
	UI.new("TextLabel", { Name = "Tagline", Text = "Recruit heroes. Build your team. Become champion.", TextScaled = true, TextColor3 = T.text, TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(1, 0.06), Position = UDim2.fromScale(0.01, 0.27), Parent = panel }, { UI.new("UITextSizeConstraint", { MaxTextSize = 22 }), UI.new("UIStroke", { Thickness = 1.5, Transparency = 0.4 }) })

	-- buttons
	local list = UI.new("Frame", { Name = "Buttons", BackgroundTransparency = 1, Size = UDim2.fromScale(0.75, 0.42), Position = UDim2.fromScale(0, 0.44), Parent = panel },
		{ UI.new("UIListLayout", { Padding = UDim.new(0.06, 0), SortOrder = Enum.SortOrder.LayoutOrder }) })

	local closing = false
	local function play()
		if closing then
			return
		end
		closing = true
		HUD.closeMenu()
		-- fade to black, hand the camera back, fade in
		local fade = UI.new("Frame", { Name = "Fade", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = sg })
		UI.tween(fade, 0.35, { BackgroundTransparency = 0 }).Completed:Wait()
		for _, c in sg:GetChildren() do
			if c ~= fade then
				c:Destroy()
			end
		end
		Cam.setMode("explore")
		freeze(false)
		player:SetAttribute("InMenu", nil)
		MainMenu.isOpen = false
		HUD.setVisible(true)
		task.wait(0.1)
		UI.tween(fade, 0.45, { BackgroundTransparency = 1 }).Completed:Wait()
		sg:Destroy()
		if onPlay then
			onPlay()
		end
	end

	local playBtn = UI.button("PLAY", T.good, { Name = "PlayButton", Size = UDim2.fromScale(1, 0.47), LayoutOrder = 1, Parent = list }, play)
	playBtn:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize = 44
	local setBtn = UI.button("SETTINGS", T.accent2, { Name = "SettingsButton", Size = UDim2.fromScale(1, 0.35), LayoutOrder = 2, Parent = list }, function()
		if not closing then
			HUD.openSettings()
		end
	end)
	setBtn:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize = 30

	-- Enter / Start also plays (only when the settings window isn't open)
	local conn
	conn = UserInputService.InputBegan:Connect(function(input, processed)
		if not sg.Parent then
			conn:Disconnect()
			return
		end
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter or input.KeyCode == Enum.KeyCode.ButtonStart then
			local pg = player:FindFirstChild("PlayerGui")
			if not (pg and pg:FindFirstChild("Menu")) then
				conn:Disconnect()
				task.spawn(play)
			end
		end
	end)

	-- small intro: logo drops in
	local scale = UI.new("UIScale", { Scale = 0.7, Parent = panel })
	UI.tween(scale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
	logo.TextTransparency = 1
	UI.tween(logo, 0.5, { TextTransparency = 0 })
end

return MainMenu
