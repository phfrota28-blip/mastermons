-- Character customization screen. Every item comes from Data.AvatarCatalog (Roblox Catalog asset IDs).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = ReplicatedStorage.Mastermons
local AvatarCatalog = require(M.Data.AvatarCatalog)
local GameConfig = require(M.Data.GameConfig)
local Net = require(M.Shared.Net)
local UI = require(script.Parent.UIKit)
local Cam = require(script.Parent.CameraController)

local player = Players.LocalPlayer
local T = UI.Theme

local Custom = {}
Custom.isOpen = false
Custom.onClosed = nil :: (() -> ())?

local gui: ScreenGui? = nil
local selection: { [string]: any } = {}
local currentCat = AvatarCatalog.Categories[1].key
local previewQueued = false

local function freeze(on: boolean)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hum then
		hum.WalkSpeed = on and 0 or GameConfig.Player.WalkSpeed
		hum.JumpPower = on and 0 or GameConfig.Player.JumpPower
	end
	if on and root then
		-- face the camera (south) for the preview
		root.CFrame = CFrame.lookAt(root.Position, root.Position + Vector3.new(0, 0, 1))
	end
end

local function queuePreview()
	if previewQueued then
		return
	end
	previewQueued = true
	task.delay(0.2, function()
		previewQueued = false
		Net.event("PreviewAvatar"):FireServer(selection)
	end)
end

local grid: ScrollingFrame
local tabsFrame: ScrollingFrame
local renderGrid

local function tile(cat: any, item: any?, index: number)
	local value
	if cat.kind == "skin" then
		value = index
	else
		value = item and item.id or 0
	end
	local selected = selection[cat.key] == value
	local b = UI.new("ImageButton", {
		BackgroundColor3 = selected and T.accent or T.panel2, AutoButtonColor = true, LayoutOrder = index, Image = "",
	}, { UI.corner(10), UI.stroke(selected and T.accent or Color3.new(1, 1, 1), selected and 3 or 1, selected and 0 or 0.8) })
	if cat.kind == "skin" and item then
		UI.new("Frame", { BackgroundColor3 = item.color, Size = UDim2.fromScale(0.62, 0.62), Position = UDim2.fromScale(0.19, 0.08), Parent = b }, { UI.corner(100) })
	elseif item then
		UI.new("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(0.78, 0.7), Position = UDim2.fromScale(0.11, 0.04),
			Image = ("rbxthumb://type=Asset&id=%d&w=150&h=150"):format(item.id), ScaleType = Enum.ScaleType.Fit, Parent = b })
	else
		UI.new("TextLabel", { Text = "NONE", Font = T.title, TextScaled = true, TextColor3 = T.muted, Size = UDim2.fromScale(0.7, 0.4), Position = UDim2.fromScale(0.15, 0.2), Parent = b })
	end
	UI.new("TextLabel", { Text = item and item.name or "None", TextScaled = true, TextColor3 = selected and Color3.fromRGB(30, 20, 0) or T.text,
		Size = UDim2.new(1, -8, 0.22, 0), Position = UDim2.new(0, 4, 0.76, 0), Parent = b })
	b.Activated:Connect(function()
		selection[cat.key] = value
		queuePreview()
		renderGrid()
	end)
	b.Parent = grid
end

renderGrid = function()
	for _, c in grid:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local cat = AvatarCatalog.getCategory(currentCat)
	if not cat then
		return
	end
	local i = 0
	if cat.optional then
		i += 1
		tile(cat, nil, i)
	end
	for _, item in cat.items do
		i += 1
		tile(cat, item, i)
	end
	for _, tab in tabsFrame:GetChildren() do
		if tab:IsA("TextButton") then
			tab.BackgroundColor3 = tab.Name == currentCat and T.accent or T.panel2
			tab.TextColor3 = tab.Name == currentCat and Color3.fromRGB(30, 20, 0) or T.text
		end
	end
end

local function randomize()
	for _, cat in AvatarCatalog.Categories do
		local n = #cat.items
		if cat.kind == "skin" then
			selection[cat.key] = math.random(1, n)
		elseif n > 0 then
			local chanceNone = cat.optional and (cat.key == "Hair" and 0.05 or 0.55) or 0
			if math.random() < chanceNone then
				selection[cat.key] = 0
			else
				selection[cat.key] = cat.items[math.random(1, n)].id
			end
		end
	end
	queuePreview()
	renderGrid()
end

function Custom.close(save: boolean)
	if not Custom.isOpen then
		return
	end
	local ok = Net.func("SaveAvatar"):InvokeServer(save and selection or nil)
	if not ok then
		return
	end
	Custom.isOpen = false
	if gui then
		gui:Destroy()
		gui = nil
	end
	freeze(false)
	Cam.setMode("explore")
	if Custom.onClosed then
		Custom.onClosed()
	end
end

-- current: saved selection or nil (first join -> no cancel button)
function Custom.open(current: any?)
	if Custom.isOpen then
		return
	end
	Custom.isOpen = true
	local firstTime = current == nil
	selection = table.clone(current or AvatarCatalog.defaultSelection())
	Cam.setMode("customize")
	task.spawn(function()
		player.CharacterAdded:Wait()
	end)
	freeze(true)

	gui = UI.screen("Customization", 20)
	local panel = UI.new("Frame", {
		BackgroundColor3 = T.bg, BackgroundTransparency = 0.08, Size = UDim2.new(0.42, 0, 1, -40), Position = UDim2.new(0, 20, 0, 20), Parent = gui,
	}, { UI.corner(18), UI.stroke(T.accent, 2, 0.4), UI.padding(16), UI.new("UISizeConstraint", { MaxSize = Vector2.new(640, 2000), MinSize = Vector2.new(320, 0) }) })

	UI.new("TextLabel", { Text = firstTime and "CREATE YOUR MASTER" or "CHANGE YOUR LOOK", Font = T.title, TextScaled = true, TextColor3 = T.accent,
		Size = UDim2.new(1, 0, 0, 42), TextXAlignment = Enum.TextXAlignment.Left, Parent = panel })
	UI.new("TextLabel", { Text = "Pick items from the catalog. Your character updates live.", TextScaled = true, TextColor3 = T.muted,
		Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 44), TextXAlignment = Enum.TextXAlignment.Left, Parent = panel })

	tabsFrame = UI.new("ScrollingFrame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 74),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X, ScrollBarThickness = 4, Parent = panel },
		{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
	for i, cat in AvatarCatalog.Categories do
		local tab = UI.new("TextButton", { Name = cat.key, Text = cat.label, Font = T.title, TextScaled = true, BackgroundTransparency = 0, BackgroundColor3 = T.panel2,
			Size = UDim2.fromOffset(92, 36), LayoutOrder = i, Parent = tabsFrame }, { UI.corner(10), UI.new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }) })
		tab.Activated:Connect(function()
			currentCat = cat.key
			renderGrid()
		end)
	end

	grid = UI.new("ScrollingFrame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -200), Position = UDim2.fromOffset(0, 128),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, Parent = panel },
		{ UI.new("UIGridLayout", { CellSize = UDim2.fromOffset(112, 128), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder }), UI.padding(4) })

	local bottom = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 56), Position = UDim2.new(0, 0, 1, -56), Parent = panel },
		{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), HorizontalAlignment = Enum.HorizontalAlignment.Right }) })
	UI.button("Randomize", T.accent2, { Size = UDim2.fromOffset(140, 52), Parent = bottom }, randomize)
	if not firstTime then
		UI.button("Cancel", T.bad, { Size = UDim2.fromOffset(120, 52), Parent = bottom }, function()
			Custom.close(false)
		end)
	end
	UI.button(firstTime and "Start Adventure" or "Save Look", T.good, { Size = UDim2.fromOffset(190, 52), Parent = bottom }, function()
		Custom.close(true)
	end)

	renderGrid()
	queuePreview()
end

return Custom
