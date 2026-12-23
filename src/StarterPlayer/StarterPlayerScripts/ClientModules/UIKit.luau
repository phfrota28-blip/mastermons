-- Small helpers for building the game's UI in code.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local UI = {}

UI.Theme = {
	bg = Color3.fromRGB(18, 20, 34),
	panel = Color3.fromRGB(30, 33, 54),
	panel2 = Color3.fromRGB(44, 48, 78),
	accent = Color3.fromRGB(255, 196, 64),
	accent2 = Color3.fromRGB(90, 170, 255),
	good = Color3.fromRGB(90, 220, 120),
	bad = Color3.fromRGB(240, 80, 80),
	text = Color3.fromRGB(255, 255, 255),
	muted = Color3.fromRGB(170, 176, 210),
	title = Enum.Font.FredokaOne,
	body = Enum.Font.GothamBold,
}

function UI.new(class: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(class)
	if inst:IsA("GuiObject") then
		(inst :: any).BorderSizePixel = 0
	end
	if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
		(inst :: any).Font = UI.Theme.body;
		(inst :: any).TextColor3 = UI.Theme.text;
		(inst :: any).BackgroundTransparency = 1
	end
	local parent = nil
	for k, v in props or {} do
		if k == "Parent" then
			parent = v
		else
			(inst :: any)[k] = v
		end
	end
	-- an outline on see-through text (a title, a banner) should hug the letters, not draw a box around them
	local bareText = (inst:IsA("TextLabel") or inst:IsA("TextButton")) and (inst :: any).BackgroundTransparency >= 1 and (inst :: any).Text ~= ""
	for _, c in children or {} do
		if bareText and c:IsA("UIStroke") then
			c.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		end
		c.Parent = inst
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function UI.corner(radius: number?): UICorner
	return UI.new("UICorner", { CornerRadius = UDim.new(0, radius or 12) })
end

function UI.stroke(color: Color3?, thickness: number?, transparency: number?): UIStroke
	return UI.new("UIStroke", { Color = color or Color3.new(1, 1, 1), Thickness = thickness or 2, Transparency = transparency or 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

function UI.padding(px: number): UIPadding
	local u = UDim.new(0, px)
	return UI.new("UIPadding", { PaddingTop = u, PaddingBottom = u, PaddingLeft = u, PaddingRight = u })
end

function UI.gradient(a: Color3, b: Color3, rot: number?): UIGradient
	return UI.new("UIGradient", { Color = ColorSequence.new(a, b), Rotation = rot or 90 })
end

function UI.screen(name: string, order: number?): ScreenGui
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
	local old = pg:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	return UI.new("ScreenGui", { Name = name, ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = order or 0, Parent = pg })
end

function UI.tween(inst: Instance, time: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local t = TweenService:Create(inst, TweenInfo.new(time, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

-- Chunky rounded button with hover/press feedback
function UI.button(text: string, color: Color3?, props: { [string]: any }?, onClick: (() -> ())?): TextButton
	color = color or UI.Theme.accent
	local b = UI.new("TextButton", {
		Text = text, AutoButtonColor = false, BackgroundTransparency = 0, BackgroundColor3 = color,
		Font = UI.Theme.title, TextScaled = true, TextColor3 = Color3.fromRGB(255, 255, 255),
	}, { UI.corner(12), UI.stroke(Color3.new(0, 0, 0), 2, 0.55), UI.new("UITextSizeConstraint", { MaxTextSize = 26 }),
		UI.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }),
		UI.gradient(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)) })
	-- not keyboard-selectable: stops Space/Enter from re-triggering the last clicked button
	b.Selectable = false
	for k, v in props or {} do
		(b :: any)[k] = v
	end
	local base = b.Size
	b.Activated:Connect(function()
		local ok, Sound = pcall(require, game:GetService("ReplicatedStorage").Mastermons.Shared.Sound)
		if ok then
			Sound.sfx("click")
		end
	end)
	b.MouseEnter:Connect(function()
		UI.tween(b, 0.12, { Size = UDim2.new(base.X.Scale * 1.04, base.X.Offset * 1.04, base.Y.Scale * 1.04, base.Y.Offset * 1.04) })
	end)
	b.MouseLeave:Connect(function()
		UI.tween(b, 0.12, { Size = base })
	end)
	if onClick then
		b.Activated:Connect(function()
			UI.tween(b, 0.06, { Size = UDim2.new(base.X.Scale * 0.95, base.X.Offset * 0.95, base.Y.Scale * 0.95, base.Y.Offset * 0.95) }).Completed:Wait()
			UI.tween(b, 0.1, { Size = base })
			onClick()
		end)
	end
	return b
end

-- HP / energy bar. Returns frame + setter(fraction, animate)
function UI.bar(props: { [string]: any }, color: Color3?)
	local back = UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(16, 16, 24) }, { UI.corner(6) })
	for k, v in props do
		(back :: any)[k] = v
	end
	local fill = UI.new("Frame", { Name = "Fill", BackgroundColor3 = color or UI.Theme.good, Size = UDim2.fromScale(1, 1), Parent = back }, { UI.corner(6) })
	local function set(frac: number, animate: boolean?, colorOverride: Color3?)
		frac = math.clamp(frac, 0, 1)
		local c = colorOverride
		if not c and not color then
			c = frac > 0.5 and UI.Theme.good or (frac > 0.2 and Color3.fromRGB(255, 200, 60) or UI.Theme.bad)
		end
		if animate then
			UI.tween(fill, 0.5, { Size = UDim2.fromScale(frac, 1), BackgroundColor3 = c or fill.BackgroundColor3 })
		else
			fill.Size = UDim2.fromScale(frac, 1)
			if c then
				fill.BackgroundColor3 = c
			end
		end
	end
	return back, set
end

-- Character portrait: the character's own image if Characters.List[id].image is set,
-- otherwise a live 3D render of its model (from ReplicatedStorage.RigCache).
function UI.portrait(charId: string, props: { [string]: any }?, fullBody: boolean?): GuiObject
	local RS = game:GetService("ReplicatedStorage")
	local Characters = require(RS.Mastermons.Data.Characters)
	local c = Characters.List[charId]
	local holder
	if c and c.image then
		holder = UI.new("ImageLabel", { Image = c.image, BackgroundColor3 = UI.Theme.panel2, ScaleType = Enum.ScaleType.Crop }, { UI.corner(10) })
	else
		holder = UI.new("ViewportFrame", { BackgroundColor3 = UI.Theme.panel2, Ambient = Color3.fromRGB(200, 200, 210), LightColor = Color3.new(1, 1, 1), LightDirection = Vector3.new(-1, -1, -1) }, { UI.corner(10) })
		local TypeChart = require(RS.Mastermons.Data.TypeChart)
		if c then
			holder.BackgroundColor3 = TypeChart.color(c.types[1]):Lerp(Color3.new(0, 0, 0), 0.45)
		end
		task.defer(function()
			local cache = RS:WaitForChild("RigCache", 10)
			local src = cache and cache:WaitForChild(charId, 30)
			if not src or not holder:IsDescendantOf(game) then
				return
			end
			local rig = src:Clone()
			for _, d in rig:GetDescendants() do
				if d:IsA("BaseScript") then
					d:Destroy()
				end
			end
			-- a WorldModel makes accessory welds (hair, hats...) resolve inside the ViewportFrame
			local world = Instance.new("WorldModel")
			world.Parent = holder
			local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				root.Anchored = true
			end
			rig.Parent = world
			rig:PivotTo(CFrame.new(0, 0, 0))
			for _, acc in rig:GetChildren() do
				if acc:IsA("Accessory") then
					local handle = acc:FindFirstChild("Handle") :: BasePart?
					local att = handle and handle:FindFirstChildOfClass("Attachment")
					local target: Attachment? = nil
					if att then
						for _, bp in rig:GetChildren() do
							if bp:IsA("BasePart") then
								local a = bp:FindFirstChild(att.Name)
								if a and a:IsA("Attachment") then
									target = a
									break
								end
							end
						end
					end
					if handle and att and target then
						handle.CFrame = target.WorldCFrame * att.CFrame:Inverse()
					end
				end
			end
			local head = rig:FindFirstChild("Head") :: BasePart?
			local cam = Instance.new("Camera")
			cam.FieldOfView = 30
			if fullBody or not head then
				local cf, size = rig:GetBoundingBox()
				-- fit the whole rig (accessories included) with a margin, so heads and hats aren't cut off
				local dist = math.max(size.Y, size.X * 0.8) * 2.6
				cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(dist * 0.3, size.Y * 0.05, -dist), cf.Position)
			else
				local p = (head :: BasePart).Position - Vector3.new(0, 0.3, 0)
				cam.CFrame = CFrame.lookAt(p + Vector3.new(1.6, 0.5, -5.2), p)
			end
			cam.Parent = holder
			holder.CurrentCamera = cam
		end)
	end
	for k, v in props or {} do
		(holder :: any)[k] = v
	end
	return holder
end

function UI.typeChip(typeName: string, color: Color3, props: { [string]: any }?): TextLabel
	-- type badge: symbol + name on the type's color (icons/colors come from Data.TypeChart)
	local TypeChart = require(game:GetService("ReplicatedStorage").Mastermons.Data.TypeChart)
	local icon = TypeChart.icon(typeName)
	local l = UI.new("TextLabel", { Text = string.upper(typeName), BackgroundTransparency = 0, BackgroundColor3 = color, TextScaled = true, Font = UI.Theme.title,
		TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.4, Size = UDim2.fromOffset(92, 22) },
		{ UI.corner(12), UI.stroke(Color3.new(1, 1, 1), 1.5, 0.35), UI.gradient(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190)),
			UI.new("UIPadding", { PaddingLeft = UDim.new(0.3, 0), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2) }) })
	-- round white medallion with the type symbol on the left
	local info = TypeChart.Info[typeName]
	local medal = UI.new(info and info.image and "ImageLabel" or "TextLabel", { Name = "Icon", BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0,
		Size = UDim2.new(1, 0, 1, 4), SizeConstraint = Enum.SizeConstraint.RelativeYY, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(-0.3, -2, 0.5, 0), ZIndex = 3 },
		{ UI.corner(100), UI.stroke(color, 2, 0) })
	if medal:IsA("ImageLabel") then
		medal.Image = info.image
	else
		medal.Text = icon
		medal.TextScaled = true
		medal.Font = Enum.Font.GothamBold
	end
	medal.Parent = l
	for k, v in props or {} do
		(l :: any)[k] = v
	end
	return l
end

-- HUD icons (made with ForgeGUI)
UI.Icons = {
	team = "rbxassetid://131736192055421",
	codex = "rbxassetid://121689397972541",
	bag = "rbxassetid://131574131565540",
	settings = "rbxassetid://111841951097556",
	coin = "rbxassetid://94528712870214",
}

-- Square menu tile: big icon on a glossy two-tone block with a dark outline, label underneath
function UI.iconTile(label: string?, icon: string, color: Color3, props: { [string]: any }?, onClick: (() -> ())?): TextButton
	local b = UI.button("", color:Lerp(Color3.new(1, 1, 1), 0.3), props, onClick)
	b.TextTransparency = 1
	local grad = b:FindFirstChildOfClass("UIGradient")
	if grad then
		local k = 0.78
		grad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.52, Color3.new(k, k, k)),
			ColorSequenceKeypoint.new(1, Color3.new(k * 0.85, k * 0.85, k * 0.85)),
		})
	end
	local corner = b:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = UDim.new(0, 16)
	end
	local st = b:FindFirstChildOfClass("UIStroke")
	if st then
		st.Color = Color3.fromRGB(14, 16, 30)
		st.Thickness = 3
		st.Transparency = 0
	end
	UI.new("ImageLabel", { Name = "Icon", Image = icon, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, label and 0.4 or 0.5), Size = UDim2.fromScale(label and 0.74 or 0.86, label and 0.74 or 0.86), ZIndex = 2, Parent = b })
	if label then
		local s = UI.stroke(Color3.fromRGB(14, 16, 30), 2.5, 0)
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		UI.new("TextLabel", { Name = "Label", Text = label, Font = UI.Theme.title, TextScaled = true, TextColor3 = Color3.new(1, 1, 1),
			AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 2), Size = UDim2.fromScale(1.05, 0.3), ZIndex = 3, Parent = b }, { s })
	end
	return b
end

return UI
