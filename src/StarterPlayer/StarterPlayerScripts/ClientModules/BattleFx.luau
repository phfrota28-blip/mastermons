--[[
	Full-screen battle presentation: the encounter splash, impact banners, the victory / defeat
	screen and the recruit reveal (cosmic background, spinning light, rarity stars).
	Everything here is GUI only and cleans itself up.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local M = ReplicatedStorage.Mastermons
local Characters = require(M.Data.Characters)
local TypeChart = require(M.Data.TypeChart)
local Sound = require(M.Shared.Sound)
local Settings = require(M.Shared.Settings)
local UI = require(script.Parent.UIKit)

local T = UI.Theme
local BattleFx = {}

local RARITY = {
	Common = { stars = 1, color = Color3.fromRGB(190, 200, 215), label = "COMMON" },
	Uncommon = { stars = 2, color = Color3.fromRGB(110, 230, 140), label = "UNCOMMON" },
	Rare = { stars = 3, color = Color3.fromRGB(90, 170, 255), label = "RARE" },
	Starter = { stars = 4, color = Color3.fromRGB(255, 196, 64), label = "STARTER" },
	Legendary = { stars = 5, color = Color3.fromRGB(255, 90, 200), label = "LEGENDARY" },
}
BattleFx.Rarity = RARITY

local function tween(inst: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

-- diagonal speed lines that streak across a frame
local function speedLines(parent: GuiObject, color: Color3, count: number, z: number)
	for _ = 1, count do
		local y = math.random()
		local line = UI.new("Frame", { BackgroundColor3 = color, BackgroundTransparency = 0.35, AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.new(math.random(25, 60) / 100, 0, 0, math.random(2, 6)), Position = UDim2.fromScale(1.4, y), Rotation = -12, ZIndex = z, Parent = parent })
		task.delay(math.random() * 0.4, function()
			tween(line, math.random(25, 45) / 100, { Position = UDim2.fromScale(-0.4, y + 0.1) }, Enum.EasingStyle.Linear).Completed:Wait()
			line:Destroy()
		end)
	end
end

-- light rays: thin beams in a CanvasGroup (so the whole burst can rotate as one image)
local function sunburst(parent: Instance, color: Color3, z: number, props: { [string]: any }): CanvasGroup
	local g = UI.new("CanvasGroup", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = z, Parent = parent })
	for k, v in props do
		(g :: any)[k] = v
	end
	for i = 1, 12 do
		UI.new("Frame", { BackgroundColor3 = color, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.07, 0, 1, 0),
			Rotation = i * 15, ZIndex = z, Parent = g },
			{ UI.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.15), NumberSequenceKeypoint.new(1, 1) }) }) })
	end
	return g
end

---------------------------------------------------------------------------
-- Encounter splash (plays over the closing black bars)
---------------------------------------------------------------------------
-- kind: wild | trainer | boss.  title: the foe's name (trainer) or nil
function BattleFx.encounter(gui: ScreenGui, kind: string, title: string?)
	local boss = kind == "boss"
	local wild = kind == "wild"
	local color = boss and Color3.fromRGB(230, 40, 70) or (wild and Color3.fromRGB(70, 200, 120) or Color3.fromRGB(255, 170, 40))
	local band = UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(14, 14, 24), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1.6, 0, 0, 0), Rotation = -6, ZIndex = 45, ClipsDescendants = true, Parent = gui },
		{ UI.new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(14, 14, 24)), ColorSequenceKeypoint.new(0.5, color:Lerp(Color3.new(0, 0, 0), 0.55)), ColorSequenceKeypoint.new(1, Color3.fromRGB(14, 14, 24)) }) }) })
	local edgeTop = UI.new("Frame", { BackgroundColor3 = color, Size = UDim2.new(1, 0, 0, 5), ZIndex = 46, Parent = band })
	local edgeBot = UI.new("Frame", { BackgroundColor3 = color, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 5), ZIndex = 46, Parent = band })
	local _ = edgeTop and edgeBot
	tween(band, 0.25, { Size = UDim2.new(1.6, 0, 0.3, 0) }, Enum.EasingStyle.Back)
	speedLines(band, Color3.new(1, 1, 1), 16, 46)

	local small = UI.new("TextLabel", { Text = boss and "⚠  BOSS BATTLE  ⚠" or (wild and "WILD ENCOUNTER" or "TRAINER BATTLE"), Font = T.title, TextScaled = true,
		TextColor3 = color, TextStrokeTransparency = 0.2, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(-0.2, 0.28),
		Size = UDim2.fromScale(0.3, 0.2), ZIndex = 47, Parent = band })
	local big = UI.new("TextLabel", { Text = (wild and ("WILD " .. string.upper(title or "ANIMON") .. "!")) or (title and string.upper(title)) or "CHALLENGER!", Font = T.title, TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(1.2, 0.62),
		Size = UDim2.fromScale(0.42, 0.42), ZIndex = 47, Parent = band }, { UI.stroke(color, 3, 0) })
	tween(small, 0.35, { Position = UDim2.fromScale(0.5, 0.28) }, Enum.EasingStyle.Back)
	tween(big, 0.35, { Position = UDim2.fromScale(0.5, 0.62) }, Enum.EasingStyle.Back)
	if not wild then
		local vs = UI.new("TextLabel", { Text = "VS", Font = T.title, TextScaled = true, TextColor3 = color, TextStrokeTransparency = 0, Rotation = 6,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.5, 0.5), TextTransparency = 1, ZIndex = 48, Parent = gui },
			{ UI.stroke(Color3.new(1, 1, 1), 4, 0) })
		task.delay(0.3, function()
			vs.TextTransparency = 0
			vs.Size = UDim2.fromScale(0.9, 0.9)
			tween(vs, 0.25, { Size = UDim2.fromScale(0.16, 0.16) }, Enum.EasingStyle.Back)
			Sound.sfx("heavyHit", 0.8)
		end)
		task.delay(1.2, function()
			tween(vs, 0.25, { TextTransparency = 1, Size = UDim2.fromScale(0.3, 0.3) })
			task.delay(0.3, function()
				vs:Destroy()
			end)
		end)
	end
	Sound.sfx("power", boss and 0.7 or 1)
	task.delay(1.25, function()
		tween(band, 0.2, { Size = UDim2.new(1.6, 0, 0, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
		band:Destroy()
	end)
end

---------------------------------------------------------------------------
-- Impact banners ("CRITICAL!", "SUPER EFFECTIVE!") + screen flash
---------------------------------------------------------------------------
function BattleFx.flash(gui: ScreenGui?, color: Color3, strength: number?)
	if not gui or Settings.vfx < 1 then
		return
	end
	local f = UI.new("Frame", { BackgroundColor3 = color, BackgroundTransparency = 1 - (strength or 0.45), Size = UDim2.fromScale(1, 1), ZIndex = 30, Parent = gui })
	tween(f, 0.35, { BackgroundTransparency = 1 })
	task.delay(0.4, function()
		f:Destroy()
	end)
end

function BattleFx.banner(gui: ScreenGui?, text: string, color: Color3)
	if not gui then
		return
	end
	local l = UI.new("TextLabel", { Text = text, Font = T.title, TextScaled = true, TextColor3 = color, TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.3), Size = UDim2.fromScale(0.05, 0.02), Rotation = -4, ZIndex = 32, Parent = gui },
		{ UI.stroke(Color3.new(0, 0, 0), 4, 0), UI.new("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), color), Rotation = 90 }) })
	tween(l, 0.22, { Size = UDim2.fromScale(0.42, 0.11) }, Enum.EasingStyle.Back)
	task.delay(0.75, function()
		tween(l, 0.25, { TextTransparency = 1, Position = UDim2.fromScale(0.5, 0.24) })
		task.delay(0.3, function()
			l:Destroy()
		end)
	end)
end

---------------------------------------------------------------------------
-- Victory / defeat
---------------------------------------------------------------------------
function BattleFx.result(gui: ScreenGui?, won: boolean)
	if not gui then
		return
	end
	local color = won and Color3.fromRGB(255, 205, 70) or Color3.fromRGB(150, 160, 190)
	local shade = UI.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 35, Parent = gui })
	tween(shade, 0.3, { BackgroundTransparency = 0.55 })
	local rays: CanvasGroup? = nil
	if won then
		rays = sunburst(gui, color, 36, { Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromScale(0.9, 0.9), GroupTransparency = 0.3 })
		tween(rays :: CanvasGroup, 2.2, { Rotation = 160 }, Enum.EasingStyle.Linear)
		for i = 1, 40 do
			local c = Color3.fromHSV(math.random(), 0.7, 1)
			local x = math.random()
			local bit = UI.new("Frame", { BackgroundColor3 = c, Size = UDim2.fromOffset(math.random(6, 12), math.random(10, 18)), Position = UDim2.fromScale(x, -0.05), Rotation = math.random(0, 360), ZIndex = 37, Parent = gui })
			task.delay(i * 0.02, function()
				tween(bit, math.random(14, 22) / 10, { Position = UDim2.fromScale(x + (math.random() - 0.5) * 0.2, 1.05), Rotation = bit.Rotation + math.random(-360, 360) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end)
		end
	end
	local title = UI.new("TextLabel", { Text = won and "VICTORY!" or "DEFEATED", Font = T.title, TextScaled = true, TextColor3 = color, TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromScale(0.04, 0.02), ZIndex = 38, Parent = gui },
		{ UI.stroke(Color3.new(0, 0, 0), 5, 0), UI.new("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), color), Rotation = 90 }) })
	tween(title, 0.35, { Size = UDim2.fromScale(0.5, 0.16) }, Enum.EasingStyle.Back)
	task.delay(1.9, function()
		tween(title, 0.3, { TextTransparency = 1 })
		tween(shade, 0.3, { BackgroundTransparency = 1 })
		if rays then
			tween(rays, 0.3, { GroupTransparency = 1 })
		end
		task.delay(0.35, function()
			title:Destroy()
			shade:Destroy()
			if rays then
				rays:Destroy()
			end
		end)
	end)
end

---------------------------------------------------------------------------
-- Recruit reveal: cosmic background, the new partner in a beam of light, rarity stars
---------------------------------------------------------------------------
function BattleFx.reveal(gui: ScreenGui?, charId: string, isNew: boolean?)
	local c = Characters.List[charId]
	if not gui or not c then
		return
	end
	local rar = RARITY[c.rarity or "Common"] or RARITY.Common
	local typeColor = TypeChart.color(c.types[1])
	local root = UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(20, 8, 40), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 70, Parent = gui },
		{ UI.new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(40, 12, 80)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(90, 30, 140)), ColorSequenceKeypoint.new(1, Color3.fromRGB(16, 6, 36)) }), Rotation = 60 }) })
	tween(root, 0.35, { BackgroundTransparency = 0 })
	-- twinkling stars
	for _ = 1, 70 do
		local s = math.random(2, 5)
		local star = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = math.random(10, 70) / 100, Size = UDim2.fromOffset(s, s),
			Position = UDim2.fromScale(math.random(), math.random()), ZIndex = 71, Parent = root }, { UI.corner(10) })
		task.spawn(function()
			while star.Parent do
				tween(star, math.random(5, 15) / 10, { BackgroundTransparency = math.random(10, 90) / 100 }).Completed:Wait()
			end
		end)
	end
	-- spinning light behind the portrait
	local glow = sunburst(root, rar.color, 72, { Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromScale(0.2, 0.2) })
	tween(glow, 0.5, { Size = UDim2.fromScale(1.1, 1.1) }, Enum.EasingStyle.Back)
	task.spawn(function()
		while glow.Parent do
			tween(glow, 6, { Rotation = glow.Rotation + 360 }, Enum.EasingStyle.Linear).Completed:Wait()
		end
	end)
	Sound.sfx("levelUp")
	-- portrait card
	local card = UI.portrait(charId, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromScale(0.05, 0.05),
		SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 73, Parent = root }, true)
	UI.stroke(rar.color, 5, 0).Parent = card
	UI.corner(24).Parent = card
	tween(card, 0.45, { Size = UDim2.fromScale(0.46, 0.46) }, Enum.EasingStyle.Back)
	if isNew then
		local newTag = UI.new("TextLabel", { Text = "NEW!", Font = T.title, TextScaled = true, BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(255, 70, 110),
			TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -6, 0, 6), Size = UDim2.fromScale(0.3, 0.12), Rotation = 12, ZIndex = 75, Parent = card },
			{ UI.corner(10), UI.stroke(Color3.new(1, 1, 1), 3, 0) })
		local _ = newTag
	end
	local name = UI.new("TextLabel", { Text = string.upper(c.name), Font = T.title, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.78), Size = UDim2.fromScale(0.6, 0.08), TextTransparency = 1, ZIndex = 74, Parent = root },
		{ UI.stroke(typeColor, 3, 0) })
	local sub = UI.new("TextLabel", { Text = rar.label .. "  ·  " .. table.concat(c.types, " / ") .. "  ·  " .. (c.universe or ""), Font = T.body, TextScaled = true,
		TextColor3 = rar.color, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.845), Size = UDim2.fromScale(0.6, 0.035), TextTransparency = 1, ZIndex = 74, Parent = root })
	local starsRow = UI.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.9), Size = UDim2.fromScale(0.4, 0.06), ZIndex = 74, Parent = root },
		{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8) }) })
	task.wait(0.45)
	tween(name, 0.3, { TextTransparency = 0 })
	tween(sub, 0.3, { TextTransparency = 0 })
	for i = 1, rar.stars do
		local st = UI.new("TextLabel", { Text = "★", Font = T.title, TextScaled = true, TextColor3 = rar.color, TextStrokeTransparency = 0.2,
			Size = UDim2.fromScale(0, 1), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = i, ZIndex = 75, Parent = starsRow })
		tween(st, 0.25, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Back)
		Sound.sfx("click", 1 + i * 0.12)
		task.wait(0.18)
	end
	task.wait(1.6)
	tween(root, 0.4, { BackgroundTransparency = 1 })
	for _, d in root:GetDescendants() do
		if d:IsA("TextLabel") then
			tween(d, 0.3, { TextTransparency = 1 })
		elseif d:IsA("CanvasGroup") then
			tween(d, 0.3, { GroupTransparency = 1 })
		elseif d:IsA("GuiObject") and not d:IsA("ViewportFrame") then
			tween(d, 0.3, { BackgroundTransparency = 1 })
		end
	end
	task.wait(0.45)
	root:Destroy()
end

---------------------------------------------------------------------------
-- Evolution: the old form glows white, flickers between both silhouettes faster and faster,
-- bursts into light and the new form is revealed with its name.
---------------------------------------------------------------------------
function BattleFx.evolve(gui: ScreenGui?, fromId: string?, toId: string)
	local to = Characters.List[toId]
	if not gui or not to then
		return
	end
	local color = TypeChart.color(to.types[1])
	local root = UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(10, 12, 26), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 80, Parent = gui },
		{ UI.new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(10, 12, 26)), ColorSequenceKeypoint.new(0.5, color:Lerp(Color3.new(0, 0, 0), 0.6)), ColorSequenceKeypoint.new(1, Color3.fromRGB(10, 12, 26)) }), Rotation = 90 }) })
	tween(root, 0.4, { BackgroundTransparency = 0 })
	local burst = sunburst(root, color, 81, { Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromScale(0.9, 0.9), GroupTransparency = 1 })
	task.spawn(function()
		while burst.Parent do
			tween(burst, 5, { Rotation = burst.Rotation + 360 }, Enum.EasingStyle.Linear).Completed:Wait()
		end
	end)
	local function card(id: string): GuiObject
		local c = UI.portrait(id, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromScale(0.5, 0.5),
			SizeConstraint = Enum.SizeConstraint.RelativeYY, BackgroundTransparency = 1, ZIndex = 82, Parent = root }, true)
		return c
	end
	local oldCard = fromId and Characters.List[fromId] and card(fromId) or nil
	local newCard = card(toId)
	newCard.Visible = false
	-- white silhouettes (ViewportFrame tint)
	local function tint(c: GuiObject?, white: boolean)
		if c and c:IsA("ViewportFrame") then
			(c :: ViewportFrame).ImageColor3 = white and Color3.new(1, 1, 1) or Color3.new(1, 1, 1)
			;(c :: ViewportFrame).Ambient = white and Color3.new(1, 1, 1) or Color3.fromRGB(200, 200, 210)
			;(c :: ViewportFrame).LightColor = white and Color3.new(1, 1, 1) or Color3.new(1, 1, 1)
		end
	end
	local glow = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromScale(0.3, 0.3), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 83, Parent = root }, { UI.corner(1000) })
	local text = UI.new("TextLabel", { Text = "What? " .. (fromId and Characters.List[fromId] and string.split(Characters.List[fromId].name, ",")[1] or "") .. " is evolving!",
		Font = T.title, TextScaled = true, TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.82), Size = UDim2.fromScale(0.6, 0.07), ZIndex = 84, Parent = root })
	task.wait(0.8)
	tint(oldCard, true)
	tint(newCard, true)
	Sound.sfx("power", 0.7)
	tween(glow, 1.2, { BackgroundTransparency = 0.55, Size = UDim2.fromScale(0.55, 0.55) })
	-- flicker between the two forms, faster and faster
	local delay = 0.32
	local showNew = false
	for _ = 1, 14 do
		showNew = not showNew
		if oldCard then
			oldCard.Visible = not showNew
		end
		newCard.Visible = showNew
		Sound.sfx("click", showNew and 1.3 or 1)
		task.wait(delay)
		delay = math.max(0.05, delay * 0.8)
	end
	-- burst!
	if oldCard then
		oldCard:Destroy()
	end
	newCard.Visible = true
	tint(newCard, false)
	Sound.sfx("levelUp")
	local flash = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 1), ZIndex = 90, Parent = root })
	tween(flash, 0.7, { BackgroundTransparency = 1 })
	tween(glow, 0.5, { BackgroundTransparency = 1, Size = UDim2.fromScale(1.4, 1.4) })
	tween(burst, 0.5, { GroupTransparency = 0.25 })
	UI.stroke(color, 5, 0).Parent = newCard
	newCard.Size = UDim2.fromScale(0.4, 0.4)
	tween(newCard, 0.4, { Size = UDim2.fromScale(0.56, 0.56) }, Enum.EasingStyle.Back)
	text.Text = "Evolved into " .. string.upper(string.split(to.name, ",")[1]) .. "!"
	local sub = UI.new("TextLabel", { Text = to.name, Font = T.body, TextScaled = true, TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.4), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.88), Size = UDim2.fromScale(0.5, 0.035), ZIndex = 84, Parent = root })
	local _ = sub
	task.wait(2.4)
	tween(root, 0.4, { BackgroundTransparency = 1 })
	for _, d in root:GetDescendants() do
		if d:IsA("TextLabel") then
			tween(d, 0.3, { TextTransparency = 1 })
		elseif d:IsA("CanvasGroup") then
			tween(d, 0.3, { GroupTransparency = 1 })
		elseif d:IsA("ViewportFrame") then
			tween(d, 0.3, { ImageTransparency = 1 })
		end
	end
	task.wait(0.45)
	root:Destroy()
end

---------------------------------------------------------------------------
-- Level up: a card slides in with the portrait and every stat's gain
---------------------------------------------------------------------------
function BattleFx.levelUp(gui: ScreenGui?, ev: any)
	if not gui or not ev.before or not ev.after then
		return
	end
	local c = Characters.List[ev.id]
	local color = c and TypeChart.color(c.types[1]) or T.accent
	local card = UI.new("Frame", { BackgroundColor3 = T.bg, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 360, 0.42, 0), Size = UDim2.fromOffset(320, 210), ZIndex = 60, Parent = gui },
		{ UI.corner(16), UI.stroke(T.accent, 3, 0) })
	tween(card, 0.35, { Position = UDim2.new(1, -24, 0.42, 0) }, Enum.EasingStyle.Back)
	if c then
		UI.portrait(ev.id, { Size = UDim2.fromOffset(70, 70), Position = UDim2.fromOffset(14, 14), ZIndex = 61, Parent = card })
	end
	UI.new("TextLabel", { Text = "LEVEL UP!", Font = T.title, TextScaled = true, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(210, 34), Position = UDim2.fromOffset(96, 14), ZIndex = 61, Parent = card })
	UI.new("TextLabel", { Text = (c and string.split(c.name, ",")[1] or "") .. "  ·  Lv " .. tostring(ev.level or ""), Font = T.title, TextScaled = true, TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.4),
		TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.fromOffset(210, 24), Position = UDim2.fromOffset(96, 50), ZIndex = 61, Parent = card })
	local rows = { { "HP", "hp" }, { "ATK", "atk" }, { "DEF", "def" }, { "SPD", "spd" } }
	for i, r in rows do
		local y = 92 + (i - 1) * 27
		local a, b = ev.before[r[2]] or 0, ev.after[r[2]] or 0
		UI.new("TextLabel", { Text = r[1], Font = T.title, TextSize = 18, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.fromOffset(60, 24), Position = UDim2.fromOffset(18, y), ZIndex = 61, Parent = card })
		local val = UI.new("TextLabel", { Text = tostring(a), Font = T.title, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(90, 24), Position = UDim2.fromOffset(110, y), ZIndex = 61, Parent = card })
		local gain = UI.new("TextLabel", { Text = "+" .. (b - a), Font = T.title, TextSize = 20, TextColor3 = T.good, TextTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.fromOffset(80, 24), Position = UDim2.fromOffset(214, y), ZIndex = 61, Parent = card })
		task.delay(0.35 + i * 0.12, function()
			tween(gain, 0.2, { TextTransparency = 0 })
			task.wait(0.5)
			val.Text = tostring(b)
			val.TextColor3 = T.good
		end)
	end
	task.delay(1.55, function()
		tween(card, 0.25, { Position = UDim2.new(1, 360, 0.42, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
		card:Destroy()
	end)
end

return BattleFx
