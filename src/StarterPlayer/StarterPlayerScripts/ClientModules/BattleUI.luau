-- Battle screen: Pokemon-style panels, action menu, move list, and the sequenced 3D effects for each turn.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = ReplicatedStorage.Mastermons
local TypeChart = require(M.Data.TypeChart)
local Moves = require(M.Data.Moves)
local Net = require(M.Shared.Net)
local VFX = require(M.Shared.VFX)
local Sound = require(M.Shared.Sound)
local UI = require(script.Parent.UIKit)
local Cam = require(script.Parent.CameraController)
local LearnUI = require(script.Parent.LearnMoveUI)
local BattleFx = require(script.Parent.BattleFx)
local Settings = require(M.Shared.Settings)
local UserInputService = game:GetService("UserInputService")

local T = UI.Theme
local player = Players.LocalPlayer

local Battle = {}
Battle.active = false
Battle.onEnded = nil :: (() -> ())?

local gui: ScreenGui? = nil
local state: any = nil
local folder: Instance? = nil
local rigs: { [number]: Model? } = {}
local panels: { [number]: any } = {}
local msgLabel: TextLabel
local menuFrame: Frame
local queue: { any } = {}
local processing = false
local incoming: any = nil -- state that arrives with the events being played

---------------------------------------------------------------------------
-- Rigs & camera
---------------------------------------------------------------------------
local function shots(origin: Vector3)
	return {
		default = CFrame.lookAt(origin + Vector3.new(19, 11, 33), origin + Vector3.new(-2, 2.5, -5)),
		intro = CFrame.lookAt(origin + Vector3.new(-6, 6, -2), origin + Vector3.new(0, 3, -14)),
		far = CFrame.lookAt(origin + Vector3.new(0, 60, 70), origin),
	}
end

-- cinematic cut: over the attacker's shoulder, looking at the target
local function actionShot(a: Model?, d: Model?)
	if Settings.vfx < 1 or not a or not d or not a.Parent or not d.Parent then
		return
	end
	local pa, pd = a:GetPivot().Position, d:GetPivot().Position
	local flat = Vector3.new(pd.X - pa.X, 0, pd.Z - pa.Z)
	if flat.Magnitude < 1 then
		return
	end
	local dir = flat.Unit
	local right = dir:Cross(Vector3.yAxis)
	local eye = pa - dir * 11 + right * 6 + Vector3.new(0, 5.5, 0)
	Cam.setBattleShot(CFrame.lookAt(eye, pd + Vector3.new(0, 1.5, 0)))
end
-- close-up of one fighter (impacts, faints, recruits)
local function closeShot(r: Model?)
	if Settings.vfx < 1 or not r or not r.Parent or not state then
		return
	end
	local p = r:GetPivot().Position
	local o = state.origin
	local toCenter = Vector3.new(o.X - p.X, 0, o.Z - p.Z)
	local dir = toCenter.Magnitude > 1 and toCenter.Unit or Vector3.new(0, 0, 1)
	local right = dir:Cross(Vector3.yAxis)
	Cam.setBattleShot(CFrame.lookAt(p + dir * 13 + right * 4 + Vector3.new(0, 4, 0), p + Vector3.new(0, 1.5, 0)))
end
local function defaultShot()
	if state then
		Cam.setBattleShot(shots(state.origin).default)
	end
end

local function fetchRig(side: number, timeout: number?): Model?
	if not folder then
		return nil
	end
	local deadline = os.clock() + (timeout or 4)
	repeat
		local r = folder:FindFirstChild("Side" .. side) :: Model?
		if r and r ~= rigs[side] and r:FindFirstChild("HumanoidRootPart") then
			return r
		end
		task.wait(0.05)
	until os.clock() > deadline
	return folder:FindFirstChild("Side" .. side) :: Model?
end

local fainted: { [number]: boolean } = {}

local function viewOf(side: number, s: any)
	if not s then
		return nil
	end
	return (side == 1 and s.me) or (side == 2 and s.foe) or (side == 3 and s.ally) or (side == 4 and s.foe2) or nil
end
local function foePrefix(side: number): string
	if side == 2 or side == 4 then
		return (state and state.kind == "wild") and "The wild " or "Foe "
	end
	if side == 3 and state and state.allyName then
		return state.allyName .. "'s "
	end
	return ""
end
local function partnerOf(side: number): number
	return ({ [1] = 3, [3] = 1, [2] = 4, [4] = 2 })[side] or 0
end
local pendingOut: { [Instance]: boolean } = {}
local function trainerOf(side: number): Model?
	return folder and folder:FindFirstChild("Trainer" .. side) :: Model? or nil
end

local function swapRig(side: number)
	local old = rigs[side]
	local new = fetchRig(side)
	if old and old ~= new then
		pcall(function()
			old.Parent = nil
		end)
	end
	rigs[side] = new
	if new then
		VFX.idle(new)
	end
	return new
end

---------------------------------------------------------------------------
-- Panels
---------------------------------------------------------------------------
-- HP bar with a white "ghost" that drains after the real bar (the damage you just took stays visible a moment)
local function hpBar(parent: Instance, props: { [string]: any })
	local back = UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(12, 12, 20), Parent = parent }, { UI.corner(6), UI.stroke(Color3.new(0, 0, 0), 1.5, 0.3) })
	for k, v in props do
		(back :: any)[k] = v
	end
	local ghost = UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(255, 240, 220), Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = back }, { UI.corner(6) })
	local fill = UI.new("Frame", { BackgroundColor3 = T.good, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = back },
		{ UI.corner(6), UI.new("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(185, 185, 185)), Rotation = 90 }) })
	local shine = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.7, Size = UDim2.new(1, -6, 0.3, 0), Position = UDim2.new(0, 3, 0, 1), ZIndex = 4, Parent = fill }, { UI.corner(4) })
	local _ = shine
	local token = 0
	local function colorFor(frac: number): Color3
		if frac > 0.5 then
			return Color3.fromRGB(80, 225, 120)
		elseif frac > 0.2 then
			return Color3.fromRGB(255, 200, 50)
		end
		return Color3.fromRGB(245, 70, 70)
	end
	local function set(frac: number, animate: boolean?)
		frac = math.clamp(frac, 0, 1)
		token += 1
		local my = token
		local c = colorFor(frac)
		if not animate then
			fill.Size = UDim2.fromScale(frac, 1)
			ghost.Size = UDim2.fromScale(frac, 1)
			fill.BackgroundColor3 = c
			return
		end
		if frac >= fill.Size.X.Scale then -- healing: both grow together
			UI.tween(fill, 0.5, { Size = UDim2.fromScale(frac, 1), BackgroundColor3 = c })
			UI.tween(ghost, 0.5, { Size = UDim2.fromScale(frac, 1) })
			return
		end
		UI.tween(fill, 0.25, { Size = UDim2.fromScale(frac, 1), BackgroundColor3 = c })
		task.delay(0.45, function()
			if token == my then
				UI.tween(ghost, 0.55, { Size = UDim2.fromScale(frac, 1) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end
		end)
	end
	return back, set
end

local function makePanel(side: number, parent: Instance)
	local isMe = side == 1 or side == 3
	local accent = isMe and T.accent2 or T.bad
	local pos = (side == 1 and UDim2.new(1, -24, 1, -206)) or (side == 3 and UDim2.new(1, -24, 1, -330)) or (side == 4 and UDim2.fromOffset(24, 186)) or UDim2.fromOffset(24, 64)
	local f = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromOffset(400, side == 1 and 116 or 104),
		AnchorPoint = isMe and Vector2.new(1, 1) or Vector2.new(0, 0), Position = pos, Parent = parent },
		{ UI.corner(16), UI.stroke(accent, 3, 0.1),
			UI.new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(26, 28, 46)), ColorSequenceKeypoint.new(1, accent:Lerp(Color3.fromRGB(20, 20, 34), 0.72)) }), Rotation = isMe and 180 or 0 }) })
	-- slide in from the screen edge
	local home = f.Position
	f.Position = home + UDim2.fromOffset(isMe and 460 or -460, 0)
	UI.tween(f, 0.45, { Position = home }, Enum.EasingStyle.Back)
	-- portrait slot inside the card
	local slot = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, 84, 1, -16), Position = UDim2.fromOffset(8, 8), Parent = f })
	local body = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -112, 1, -16), Position = UDim2.fromOffset(100, 8), Parent = f })
	local name = UI.new("TextLabel", { Font = T.title, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -70, 0, 24), Parent = body })
	local lvl = UI.new("TextLabel", { Font = T.title, TextScaled = true, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(66, 22), Position = UDim2.new(1, -66, 0, 1), Parent = body })
	local chips = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(22, 27), Parent = body },
		{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 30) }) })
	local tag = UI.new("TextLabel", { Font = T.title, TextScaled = true, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(150, 16), Position = UDim2.new(1, -150, 0, 28), Parent = body })
	local hpBack, setHp = hpBar(body, { Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 52) })
	UI.new("TextLabel", { Text = "HP", Font = T.title, TextSize = 12, TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.3, Size = UDim2.fromOffset(24, 16), Position = UDim2.fromOffset(4, 0), ZIndex = 6, Parent = hpBack })
	local enBar, setEn = UI.bar({ Size = UDim2.new(1, 0, 0, 7), Position = UDim2.fromOffset(0, 72) }, Color3.fromRGB(110, 200, 255))
	enBar.Parent = body
	local hpText = UI.new("TextLabel", { Font = T.title, TextSize = 15, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 82), Visible = side == 1, Parent = body })
	local pips = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 10), Position = UDim2.fromOffset(0, 84), Visible = not isMe, Parent = body },
		{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 5) }) })
	local p = { frame = f, name = name, lvl = lvl, chips = chips, tag = tag, setHp = setHp, setEn = setEn, hpText = hpText, pips = pips, maxHp = 1 }
	local portrait: GuiObject? = nil
	local portraitId: string? = nil
	local lastHp: number? = nil
	function p.fill(v: any, s: any)
		if not v then
			return
		end
		if v.id ~= portraitId then
			portraitId = v.id
			lastHp = nil
			if portrait then
				portrait:Destroy()
			end
			portrait = UI.portrait(v.id, { Size = UDim2.fromScale(1, 1), Parent = slot })
			UI.stroke(accent, 2.5, 0.1).Parent = portrait
		end
		name.Text = (side == 3 and s and s.allyName) and (v.name .. "  ·  " .. s.allyName) or v.name
		lvl.Text = "Lv " .. v.level
		for _, c in chips:GetChildren() do
			if c:IsA("TextLabel") then
				c:Destroy()
			end
		end
		for _, t in v.types do
			UI.typeChip(t, TypeChart.color(t), { Size = UDim2.fromOffset(78, 18), Parent = chips })
		end
		tag.Text = (v.formName and ("⚡ " .. v.formName .. (v.formTurns < 90 and (" (" .. v.formTurns .. ")") or ""))) or ""
		p.maxHp = v.maxHp
		p.hp(v.hp, v.maxHp, lastHp ~= nil and lastHp ~= v.hp)
		setEn(v.energy / 100, false)
		if s and not isMe then
			for _, c in pips:GetChildren() do
				if c:IsA("Frame") then
					c:Destroy()
				end
			end
			local count = side == 4 and (s.enemy2Count or 0) or s.enemyCount
			local left = side == 4 and (s.enemy2Left or 0) or s.enemyLeft
			if count > 1 then
				for i = 1, count do
					UI.new("Frame", { BackgroundColor3 = i <= left and T.bad or T.panel2, Size = UDim2.fromOffset(10, 10), Rotation = 45, Parent = pips }, { UI.stroke(Color3.new(0, 0, 0), 1, 0.4) })
				end
			end
		end
	end
	function p.hp(hp: number, maxHp: number, animate: boolean)
		p.maxHp = maxHp
		lastHp = hp
		setHp(hp / maxHp, animate)
		hpText.Text = hp .. " / " .. maxHp
	end
	-- quick shake of the card when hit
	function p.jolt()
		local h = home
		task.spawn(function()
			for i = 1, 4 do
				f.Position = h + UDim2.fromOffset((i % 2 == 0 and 1 or -1) * (8 - i * 2), 0)
				task.wait(0.03)
			end
			f.Position = h
		end)
	end
	return p
end

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------
-- XP skip: while the post-KO "gained XP" messages play, a SKIP button lets the player jump past them
local xpPlaying = false
local skipXp = false
local skipBtn: TextButton? = nil
local function skipping(): boolean
	return xpPlaying and skipXp
end

local function say(text: string, hold: number?)
	msgLabel.Text = ""
	for i = 1, #text, 2 do
		if skipping() then
			break
		end
		msgLabel.Text = string.sub(text, 1, i + 1)
		task.wait(0.012)
	end
	msgLabel.Text = text
	local h = hold or 0.9
	if h <= 0 then
		task.wait(h)
		return
	end
	local t0 = os.clock()
	while os.clock() - t0 < h do
		if skipping() then
			return
		end
		task.wait(0.03)
	end
end

---------------------------------------------------------------------------
-- Menus
---------------------------------------------------------------------------
local showMenu
local showMoves

-- number keys 1-4 press the matching button of the open menu; Backspace / Q goes back
local hotkeys: { [number]: () -> () } = {}
local backKey: (() -> ())? = nil

local function clearMenu()
	table.clear(hotkeys)
	backKey = nil
	for _, c in menuFrame:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function send(action: any)
	clearMenu()
	msgLabel.Text = "..."
	Net.event("BattleAction"):FireServer(action)
end

local function grid(cols: number, height: number?)
	return UI.new("UIGridLayout", { CellSize = UDim2.new(1 / cols, -8, 0, height or 64), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = menuFrame })
end

-- big card button: icon + title + small subtitle, slides in with a short stagger
local function card(order: number, icon: string, title: string, subtitle: string?, color: Color3, onClick: () -> (), key: number?): TextButton
	local b = UI.button("", color, { LayoutOrder = order, Parent = menuFrame }, onClick)
	b.ClipsDescendants = true
	UI.new("TextLabel", { Text = icon, TextScaled = true, Font = T.title, Size = UDim2.new(0, 34, 1, -8), Position = UDim2.fromOffset(4, 4), ZIndex = 3, Parent = b })
	UI.new("TextLabel", { Text = title, TextScaled = true, Font = T.title, TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 0.5,
		Size = UDim2.new(1, -48, subtitle and 0.56 or 0.7, 0), Position = UDim2.new(0, 42, subtitle and 0.06 or 0.15, 0), ZIndex = 3, Parent = b },
		{ UI.new("UITextSizeConstraint", { MaxTextSize = 26 }) })
	if subtitle then
		UI.new("TextLabel", { Text = subtitle, TextScaled = true, Font = T.body, TextColor3 = Color3.fromRGB(240, 240, 255), TextTransparency = 0.1, TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -48, 0.3, 0), Position = UDim2.new(0, 42, 0.64, 0), ZIndex = 3, Parent = b }, { UI.new("UITextSizeConstraint", { MaxTextSize = 15 }) })
	end
	if key then
		UI.new("TextLabel", { Text = tostring(key), TextScaled = true, Font = T.title, BackgroundTransparency = 0.35, BackgroundColor3 = Color3.new(0, 0, 0),
			TextColor3 = Color3.new(1, 1, 1), Size = UDim2.fromOffset(18, 18), Position = UDim2.new(1, -22, 1, -22), ZIndex = 4, Parent = b }, { UI.corner(5) })
		hotkeys[key] = onClick
	end
	-- stagger in
	b.BackgroundTransparency = 1
	task.delay(order * 0.035, function()
		if b.Parent then
			UI.tween(b, 0.15, { BackgroundTransparency = 0 })
		end
	end)
	return b
end

local function backButton(fn: () -> ())
	card(9, "↩", "Back", nil, T.panel2, fn)
	backKey = fn
end

local function effLabel(eff: number): (string?, Color3?)
	if eff == 0 then
		return "NO EFFECT", Color3.fromRGB(150, 150, 160)
	elseif eff > 1 then
		return "SUPER EFFECTIVE", Color3.fromRGB(120, 255, 140)
	elseif eff < 1 then
		return "NOT VERY EFFECTIVE", Color3.fromRGB(255, 150, 120)
	end
	return nil, nil
end

function showMoves()
	clearMenu()
	grid(2)
	for i, mv in state.me.moves do
		local enough = state.me.energy >= mv.energy
		local sub = string.upper(mv.type) .. "  ·  " .. (mv.power > 0 and ("PWR " .. mv.power) or "STATUS") .. "  ·  " .. (mv.energy > 0 and (mv.energy .. "⚡") or "FREE")
		local b = card(i, TypeChart.icon(mv.type), mv.name, sub, TypeChart.color(mv.type), function()
			if enough then
				if state.duo and state.foe and state.foe2 and state.foe.hp > 0 and state.foe2.hp > 0 and mv.power > 0 then
					clearMenu()
					grid(2)
					for j, tgt in { { side = 2, v = state.foe }, { side = 4, v = state.foe2 } } do
						card(j, "🎯", tgt.v.name, "Lv " .. tgt.v.level .. "  ·  " .. tgt.v.hp .. "/" .. tgt.v.maxHp .. " HP", T.bad, function()
							send({ kind = "move", move = mv.id, target = tgt.side })
						end, j)
					end
					backButton(showMoves)
					msgLabel.Text = "Which foe should " .. state.me.name .. " attack?"
				else
					local target = (state.duo and state.foe and state.foe.hp <= 0) and 4 or 2
					send({ kind = "move", move = mv.id, target = target })
				end
			else
				msgLabel.Text = "Not enough energy! Energy refills +20 each turn."
			end
		end, i)
		if not enough then
			b.BackgroundColor3 = b.BackgroundColor3:Lerp(Color3.fromRGB(40, 40, 50), 0.65)
		end
		-- effectiveness tag against the current foe
		if mv.power > 0 and state.foe then
			local text, color = effLabel(TypeChart.multiplier(mv.type, state.foe.types))
			if text then
				UI.new("TextLabel", { Text = text, TextScaled = true, Font = T.title, TextColor3 = color, TextStrokeTransparency = 0, BackgroundTransparency = 0.4,
					BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.new(0.55, 0, 0, 14), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -4, 0, 3), ZIndex = 4, Parent = b },
					{ UI.corner(4) })
			end
		end
	end
	backButton(showMenu)
	msgLabel.Text = "Choose a move.  Keys 1-4 work too."
end

local function showTeam(forced: boolean)
	clearMenu()
	-- the menu box is 150 px tall: up to 4 buttons fit in 2 columns, more go in 3 shorter columns
	local count = #state.team + (forced and 0 or 1)
	local compact = count > 4
	grid(compact and 3 or 2, compact and 44 or 58)
	for _, m in state.team do
		local usable = m.hp > 0 and not m.active
		local b = card(m.index, m.hp > 0 and TypeChart.icon(m.types[1]) or "✖", m.name .. "  Lv" .. m.level,
			m.hp .. "/" .. m.maxHp .. " HP" .. (m.active and "  ·  in battle" or (m.hp <= 0 and "  ·  fainted" or "")),
			m.hp > 0 and TypeChart.color(m.types[1]) or T.panel2, function()
				if usable then
					send({ kind = "switch", index = m.index })
				end
			end)
		-- face portrait (same as the Team menu) in the icon spot
		if m.id then
			local icon = b:FindFirstChildOfClass("TextLabel")
			if icon then
				icon.Text = ""
			end
			local pic = UI.portrait(m.id, { Size = UDim2.fromOffset(compact and 34 or 38, compact and 34 or 38), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 2, 0.5, 0), ZIndex = 4, Parent = b })
			UI.stroke(Color3.new(0, 0, 0), 2, 0.4).Parent = pic
			if m.hp <= 0 then
				pic.BackgroundTransparency = 0.5;
				(pic :: any).ImageTransparency = 0.5 -- faded when knocked out
			end
		end
		-- mini HP bar
		local back = UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(12, 12, 20), Size = UDim2.new(1, -50, 0, 4), Position = UDim2.new(0, 42, 1, -6), ZIndex = 4, Parent = b }, { UI.corner(2) })
		local frac = m.maxHp > 0 and m.hp / m.maxHp or 0
		UI.new("Frame", { BackgroundColor3 = frac > 0.5 and T.good or (frac > 0.2 and Color3.fromRGB(255, 200, 50) or T.bad), Size = UDim2.fromScale(frac, 1), ZIndex = 5, Parent = back }, { UI.corner(2) })
		if not usable then
			b.BackgroundColor3 = b.BackgroundColor3:Lerp(Color3.fromRGB(40, 40, 50), 0.6)
		end
	end
	if not forced then
		backButton(showMenu)
		msgLabel.Text = "Switching uses your turn."
	else
		msgLabel.Text = "Choose who to send out next!"
	end
end

local function showBag()
	clearMenu()
	grid(2)
	card(1, "🧪", "Potion  x" .. state.items.Potion, "Heals 50% HP", T.good, function()
		if state.items.Potion > 0 and state.me.hp < state.me.maxHp then
			send({ kind = "item", item = "Potion" })
		elseif state.items.Potion <= 0 then
			msgLabel.Text = "You have no Potions!"
		else
			msgLabel.Text = state.me.name .. " is already at full HP."
		end
	end, 1)
	if state.kind == "wild" then
		local foe = state.foe
		local hint = "Best at low HP"
		if foe and foe.maxHp > 0 then
			local f = foe.hp / foe.maxHp
			hint = f <= 0.25 and "Chance: HIGH" or (f <= 0.6 and "Chance: MEDIUM" or "Chance: LOW  ·  weaken it first")
		end
		card(2, "🔮", "Aniball  x" .. state.items.RecruitScroll, hint, T.accent, function()
			if state.items.RecruitScroll > 0 then
				send({ kind = "item", item = "RecruitScroll" })
			else
				msgLabel.Text = "You have no Aniballs!"
			end
		end, 2)
	end
	backButton(showMenu)
	msgLabel.Text = "Using an item uses your turn."
end

showMenu = function()
	clearMenu()
	if state.mustSwitch then
		showTeam(true)
		return
	end
	grid(2, 70)
	card(1, "⚔", "FIGHT", "Attack with a move", T.bad, showMoves, 1)
	card(2, "🎒", "BAG", "Potions & Aniballs", T.accent, showBag, 2)
	card(3, "👥", "TEAM", "Switch partner", T.good, function()
		showTeam(false)
	end, 3)
	local rb = card(4, "🏃", "RUN", state.kind == "wild" and "Escape the battle" or "Can't escape!", T.accent2, function()
		if state.kind == "wild" then
			send({ kind = "run" })
		else
			msgLabel.Text = "You can't run from this battle!"
		end
	end, 4)
	if state.kind ~= "wild" then
		rb.BackgroundColor3 = rb.BackgroundColor3:Lerp(Color3.fromRGB(40, 40, 50), 0.6)
	end
	msgLabel.Text = "What will " .. state.me.name .. " do?"
end

---------------------------------------------------------------------------
-- Event playback
---------------------------------------------------------------------------
-- arena effect (e.g. Calm Water): a still water sheet over the battlefield, local to this client
local fieldFx: Model? = nil
local function clearField()
	if fieldFx then
		fieldFx:Destroy()
		fieldFx = nil
	end
end
local function showField(ev: any)
	clearField()
	local r1, r2 = rigs[1], rigs[2]
	if not (r1 and r2) then
		return
	end
	local p1, p2 = r1:GetPivot().Position, r2:GetPivot().Position
	local mid = (p1 + p2) / 2
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { r1, r2, game.Players.LocalPlayer.Character }
	local hit = workspace:Raycast(mid + Vector3.new(0, 4, 0), Vector3.new(0, -40, 0), params)
	local y = hit and hit.Position.Y or (math.min(p1.Y, p2.Y) - 3)
	local span = math.max((p1 - p2).Magnitude + 24, 40)
	local look = CFrame.lookAt(Vector3.new(mid.X, y + 0.25, mid.Z), Vector3.new(p2.X, y + 0.25, p2.Z))
	local m = Instance.new("Model")
	m.Name = "FieldFx"
	local color = ev.color or Color3.fromRGB(90, 185, 255)
	local sheet = Instance.new("Part")
	sheet.Anchored, sheet.CanCollide, sheet.CanQuery, sheet.CastShadow = true, false, false, false
	sheet.Size = Vector3.new(span * 0.9, 0.3, span)
	sheet.CFrame = look
	sheet.Color = color
	sheet.Material = Enum.Material.Glass
	sheet.Reflectance = 0.25
	sheet.Transparency = 1
	sheet.Parent = m
	game:GetService("TweenService"):Create(sheet, TweenInfo.new(1.2), { Transparency = 0.35 }):Play()
	-- slow ripples
	for i = 1, 6 do
		local ring = Instance.new("Part")
		ring.Shape = Enum.PartType.Cylinder
		ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CastShadow = true, false, false, false
		ring.Material = Enum.Material.Neon
		ring.Color = Color3.new(0.85, 0.95, 1)
		ring.Transparency = 1
		local off = Vector3.new((math.random() - 0.5) * span * 0.7, 0, (math.random() - 0.5) * span * 0.7)
		ring.CFrame = CFrame.new(Vector3.new(mid.X, y + 0.42, mid.Z) + off) * CFrame.Angles(0, 0, math.rad(90))
		ring.Size = Vector3.new(0.05, 1, 1)
		ring.Parent = m
		task.spawn(function()
			task.wait(i * 0.5)
			while ring.Parent do
				ring.Size = Vector3.new(0.05, 1, 1)
				ring.Transparency = 0.3
				local tw = game:GetService("TweenService"):Create(ring, TweenInfo.new(2.6, Enum.EasingStyle.Sine), { Size = Vector3.new(0.05, 12, 12), Transparency = 1 })
				tw:Play()
				tw.Completed:Wait()
				task.wait(math.random() * 1.5)
			end
		end)
	end
	m.Parent = workspace
	fieldFx = m
end

-- Time Stop: the world loses its color, a golden shockwave, and the frozen side stops moving
local function setFrozen(r: Model?, frozen: boolean)
	if not r then
		return
	end
	local an = r:FindFirstChildWhichIsA("Humanoid", true)
	an = an and an:FindFirstChildWhichIsA("Animator")
	if an then
		for _, tr in an:GetPlayingAnimationTracks() do
			tr:AdjustSpeed(frozen and 0 or 1)
		end
	end
	r:SetAttribute("TimeFrozen", frozen or nil)
end
local function timeStopFx(ev: any)
	local TS = game:GetService("TweenService")
	local L = game:GetService("Lighting")
	local cc = L:FindFirstChild("TimeStopCC") or Instance.new("ColorCorrectionEffect")
	cc.Name = "TimeStopCC"
	cc.Parent = L
	-- inverted flash, then a frozen, colorless world
	cc.Saturation, cc.Contrast, cc.TintColor = -1, 0.6, Color3.fromRGB(150, 120, 255)
	local user = rigs[ev.side]
	if user then
		local pos = user:GetPivot().Position
		local wave = Instance.new("Part")
		wave.Shape = Enum.PartType.Ball
		wave.Anchored, wave.CanCollide, wave.CanQuery, wave.CastShadow = true, false, false, false
		wave.Material = Enum.Material.ForceField
		wave.Color = ev.color or Color3.fromRGB(255, 220, 90)
		wave.Size = Vector3.one * 2
		wave.Position = pos
		wave.Parent = workspace
		TS:Create(wave, TweenInfo.new(0.9, Enum.EasingStyle.Quad), { Size = Vector3.one * 90 }):Play()
		task.delay(0.9, function()
			TS:Create(wave, TweenInfo.new(0.5), { Size = Vector3.one * 4, Transparency = 1 }):Play()
			task.delay(0.55, function()
				wave:Destroy()
			end)
		end)
		VFX.move("buff", user, nil, ev.color, true)
	end
	task.wait(0.35)
	TS:Create(cc, TweenInfo.new(0.6), { Contrast = 0.15, TintColor = Color3.fromRGB(215, 205, 255) }):Play()
	setFrozen(rigs[ev.frozen], true)
	setFrozen(rigs[partnerOf(ev.frozen)], true)
end
local function timeResumeFx(ev: any)
	local cc = game:GetService("Lighting"):FindFirstChild("TimeStopCC")
	if cc then
		local tw = game:GetService("TweenService"):Create(cc, TweenInfo.new(0.8), { Saturation = 0, Contrast = 0, TintColor = Color3.new(1, 1, 1) })
		tw:Play()
		task.delay(0.85, function()
			cc:Destroy()
		end)
	end
	setFrozen(rigs[ev.side], false)
	setFrozen(rigs[partnerOf(ev.side)], false)
end

local function finishBattle(ev: any)
	local result = ev.result
	if result == "win" then
		if ev.winLines then
			for _, l in ev.winLines do
				say(ev.npcName .. ": " .. l, 1.6)
			end
		end
		Sound.music(nil)
		Sound.sfx("victory")
		BattleFx.result(gui, true)
		say("You won the battle!", 1.6)
	elseif result == "lose" then
		BattleFx.result(gui, false)
		say("You were defeated...", 1.6)
	end
	for _, evo in ev.evolutions or {} do
		say("What? " .. evo.from .. " is evolving!", 1.2)
		local flash = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 50, Parent = gui })
		for _ = 1, 3 do
			UI.tween(flash, 0.25, { BackgroundTransparency = 0.2 }).Completed:Wait()
			UI.tween(flash, 0.25, { BackgroundTransparency = 1 }).Completed:Wait()
		end
		flash:Destroy()
		say(evo.from .. " evolved into " .. evo.to .. "!", 1.8)
		for _, line in evo.learned or {} do
			Sound.sfx("levelUp")
			say(line, 1.2)
		end
		-- the evolved form brings a new move but the team member already knows 4
		for _, pr in evo.prompts or {} do
			say(pr.name .. " wants to learn " .. pr.move.name .. "!", 0.6)
			local ok, slot = pcall(LearnUI.ask, pr)
			if ok then
				say(LearnUI.resultText(pr, slot), 1.4)
			else
				warn("[Battle] learn move:", slot)
				LearnUI.busy = false
			end
		end
	end
	-- fade out
	local fade = UI.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 60, Parent = gui })
	UI.tween(fade, 0.4, { BackgroundTransparency = 0 }).Completed:Wait()
	Cam.setMode("explore")
	Sound.endBattle()
	task.wait(0.25)
	Battle.active = false
	if gui then
		gui:Destroy()
		gui = nil
	end
	local pg = player:WaitForChild("PlayerGui")
	local fade2 = UI.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, 1), ZIndex = 60 })
	local sg = UI.new("ScreenGui", { Name = "Fade", IgnoreGuiInset = true, DisplayOrder = 50, Parent = pg }, { fade2 })
	UI.tween(fade2, 0.5, { BackgroundTransparency = 1 })
	task.delay(0.6, function()
		sg:Destroy()
	end)
	clearField()
	timeResumeFx({ side = 0 })
	rigs = {}
	if Battle.onEnded then
		Battle.onEnded()
	end
end

local function play(ev: any): boolean
	local t = ev.t
	if t == "msg" then
		say(ev.text)
	elseif t == "move" then
		local aSide, dSide = ev.side, ev.tside or (ev.side == 1 and 2 or 1)
		local a, d = rigs[aSide], rigs[dSide]
		local prefix = foePrefix(aSide)
		task.spawn(say, prefix .. ev.attacker .. " used " .. ev.name .. "!", 0)
		if panels[aSide] then
			panels[aSide].setEn(ev.energy / 100, true)
		end
		if d and a ~= d then
			actionShot(a, d)
		end
		task.wait(0.35)
		if ev.miss then
			VFX.miss(a, d)
			say("But it missed!")
		elseif ev.dmg then
			local big = (ev.eff and ev.eff > 1) or ev.crit or (Moves[ev.move] and Moves[ev.move].power >= 90)
			local userView = viewOf(aSide, state)
			VFX.move(ev.vfx, a, d, ev.color, big, Moves[ev.move] and Moves[ev.move].anim, ev.move, userView and userView.id)
			if panels[dSide] then
				panels[dSide].hp(ev.targetHp, ev.targetMax, true)
			end
			if panels[dSide] and panels[dSide].jolt then
				panels[dSide].jolt()
			end
			if ev.eff == 0 then
				say("It had no effect...")
			else
				VFX.damageNumber(d, tostring(ev.dmg), ev.crit and T.accent or (ev.eff > 1 and Color3.fromRGB(255, 120, 80) or Color3.new(1, 1, 1)))
				if ev.crit then
					BattleFx.flash(gui, Color3.fromRGB(255, 230, 120), 0.5)
					BattleFx.banner(gui, "CRITICAL!", T.accent)
				elseif ev.eff > 1 then
					BattleFx.flash(gui, Color3.new(1, 1, 1), 0.35)
					BattleFx.banner(gui, "SUPER EFFECTIVE!", Color3.fromRGB(255, 120, 80))
				end
				task.wait(0.4)
				if ev.field then
					say("The " .. ev.field .. " doubled its power!", 0.7)
				end
				if ev.crit then
					say("A critical hit!", 0.7)
				end
				if ev.eff > 1 then
					say("It's super effective!", 0.8)
				elseif ev.eff < 1 then
					say("It's not very effective...", 0.8)
				end
			end
		else
			local userView = viewOf(aSide, state)
			VFX.move(ev.vfx, a, d, ev.color, false, Moves[ev.move] and Moves[ev.move].anim, ev.move, userView and userView.id)
		end
		defaultShot()
	elseif t == "hp" then
		panels[ev.side].hp(ev.hp, ev.maxHp, true)
		if ev.heal then
			VFX.move("heal", rigs[ev.side], nil, T.good, false)
		end
		if ev.text then
			say(ev.text)
		end
	elseif t == "stat" then
		say(ev.text, 0.7)
	elseif t == "faint" then
		local r = rigs[ev.side]
		fainted[ev.side] = true
		panels[ev.side].hp(0, panels[ev.side].maxHp, true)
		task.spawn(say, ev.text, 0)
		closeShot(r)
		VFX.faint(r)
		-- trainer calls the defeated character back into its Aniball
		local tr = trainerOf(ev.side)
		if tr and r then
			VFX.recall(r, tr)
		end
		task.wait(0.5)
		defaultShot()
	elseif t == "switch" then
		local tr = trainerOf(ev.side)
		local old = rigs[ev.side]
		if old and tr and not fainted[ev.side] then
			-- voluntary switch: call the current one back first
			local cur = viewOf(ev.side, state)
			task.spawn(say, (ev.side == 1 and "Come back, " or "The foe withdrew ") .. (cur and cur.name or "") .. "!", 0)
			VFX.recall(old, tr)
			task.wait(0.2)
		end
		fainted[ev.side] = nil
		local r = swapRig(ev.side)
		VFX.hide(r)
		if r then
			pendingOut[r] = nil
		end
		if panels[ev.side] then
			panels[ev.side].fill(viewOf(ev.side, incoming or state), incoming or state)
		end
		task.spawn(say, ev.text, 0)
		VFX.sendOut(tr, r, (ev.side == 1 or ev.side == 3) and T.accent2 or T.bad)
		task.wait(0.6)
	elseif t == "timestop" then
		local prefix = foePrefix(ev.side)
		panels[ev.side].setEn(ev.energy / 100, true)
		Sound.sfx("levelUp")
		timeStopFx(ev)
		say(prefix .. ev.text, 1.4)
	elseif t == "timeresume" then
		timeResumeFx(ev)
		say(ev.text, 1.2)
	elseif t == "field" then
		local prefix = foePrefix(ev.side)
		panels[ev.side].setEn(ev.energy / 100, true)
		VFX.move("buff", rigs[ev.side], nil, ev.color, true)
		showField(ev)
		Sound.sfx("levelUp")
		say(prefix .. ev.text, 1.4)
	elseif t == "transform" then
		local prefix = foePrefix(ev.side)
		task.spawn(say, prefix .. ev.text, 0)
		local old = rigs[ev.side]
		if old and not ev.anim then
			VFX.move("buff", old, nil, ev.color, true)
		end
		local r = swapRig(ev.side)
		if r then
			pendingOut[r] = nil
		end
		VFX.show(r)
		if ev.anim and not ev.revert and r then
			task.spawn(VFX.formAnim, r, ev.anim, ev.color)
		end
		VFX.transform(r, ev.color)
		panels[ev.side].setEn(ev.energy / 100, true)
		panels[ev.side].tag.Text = ev.revert and "" or ("⚡ " .. ev.name)
		task.wait(0.4)
	elseif t == "recruit" then
		task.spawn(say, "You threw an Aniball!", 0)
		local thrower = folder and folder:FindFirstChild("Trainer1") :: Model? or rigs[1]
		closeShot(rigs[2])
		VFX.recruit(thrower, rigs[2], ev.shakes, ev.success)
		defaultShot()
		if ev.success and ev.id then
			BattleFx.reveal(gui, ev.id, ev.isNew)
		end
		say(ev.text, 1.3)
	elseif t == "levelup" then
		Sound.sfx("levelUp")
		VFX.move("buff", ev.side == 1 and rigs[1] or nil, nil, T.accent, false)
		say(ev.text, 1)
	elseif t == "end" then
		finishBattle(ev)
		return true
	end
	return false
end

local function processQueue()
	if processing or not state or not panels[1] then
		return -- the battle screen isn't ready yet; start() drains the queue when it is
	end
	processing = true
	while #queue > 0 do
		local item = table.remove(queue, 1)
		incoming = item.state
		local ended = false
		local summary: { string } = {}
		local function endXp()
			if not xpPlaying then
				return
			end
			local skipped = skipXp
			xpPlaying, skipXp = false, false
			if skipBtn then
				skipBtn.Visible = false
			end
			if skipped and #summary > 0 then
				Sound.sfx("levelUp")
				say(table.concat(summary, " "), 1.6)
			end
			summary = {}
		end
		for _, ev in item.events do
			if ev.t == "learnmove" then
				-- never skipped: the player must choose. Lines skipped so far are summed up first,
				-- and the XP messages after it stay skipped if they were.
				local wasPlaying, wasSkipping = xpPlaying, skipXp
				xpPlaying, skipXp = false, false
				if skipBtn then
					skipBtn.Visible = false
				end
				if wasSkipping and #summary > 0 then
					Sound.sfx("levelUp")
					say(table.concat(summary, " "), 1.6)
				end
				summary = {}
				local pr = ev.prompt
				say(pr.name .. " wants to learn " .. pr.move.name .. "!", 0.6)
				local ok, slot = pcall(LearnUI.ask, pr)
				if not ok then
					warn("[Battle] learn move:", slot)
					LearnUI.busy = false
					slot = nil
				end
				if slot then
					-- the fighter on the field gets the new move in this battle's menu too
					local st = item.state
					local entry = st and st.team and st.team[ev.index]
					if entry and entry.active and st.me and st.me.moves and st.me.moves[slot] then
						st.me.moves[slot] = pr.move
					end
				end
				Sound.sfx(slot and "levelUp" or "click")
				say(LearnUI.resultText(pr, slot), 1.4)
				xpPlaying, skipXp = wasPlaying, wasSkipping
				if skipBtn then
					skipBtn.Visible = wasPlaying and not wasSkipping
				end
				continue
			end
			if ev.xp then
				if not xpPlaying then
					xpPlaying, skipXp = true, false
					if skipBtn then
						skipBtn.Visible = true
					end
				end
				-- level-ups / new moves are still reported in one line after a skip
				if ev.important and ev.text then
					table.insert(summary, ev.text)
				end
				if skipXp then
					continue
				end
				if ev.important and ev.text then
					table.remove(summary) -- shown normally, no need to repeat it
				end
			else
				endXp()
			end
			local ok, res = pcall(play, ev)
			if xpPlaying and skipXp and ev.important and ev.text then
				-- skipped while this line was showing: keep it for the summary
				table.insert(summary, ev.text)
			end
			if not ok then
				warn("[Battle]", res)
			elseif res then
				ended = true
				break
			end
		end
		endXp()
		state = item.state
		if ended then
			queue = {}
			break
		end
		for side, pnl in panels do
			pnl.fill(viewOf(side, state), state)
		end
		showMenu()
	end
	processing = false
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------
local function intro(data: any)
	Battle.active = true
	Battle.introDone = false
	Sound.battle(data.kind)
	gui = UI.screen("Battle", 10)
	-- swirl / bars transition
	local top = UI.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, 0), ZIndex = 40, Parent = gui })
	local bottom = UI.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0), ZIndex = 40, Parent = gui })
	local flash = UI.new("Frame", { BackgroundColor3 = data.kind == "boss" and Color3.fromRGB(200, 0, 40) or Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 41, Parent = gui })
	for _ = 1, 2 do
		UI.tween(flash, 0.08, { BackgroundTransparency = 0.1 }).Completed:Wait()
		UI.tween(flash, 0.12, { BackgroundTransparency = 1 }).Completed:Wait()
	end
	UI.tween(top, 0.35, { Size = UDim2.fromScale(1, 0.5) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	UI.tween(bottom, 0.35, { Size = UDim2.fromScale(1, 0.5) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
	BattleFx.encounter(gui :: ScreenGui, data.kind or "wild", data.npcName or data.foeName)
	Battle.bars = { top, bottom }
	Battle.introDone = true
end

local function start(data: any)
	state = data.state
	folder = workspace:WaitForChild("Battles"):WaitForChild(state.folder, 6)
	rigs = {}
	if not gui then
		intro({ kind = state.kind })
	end
	local waitUntil = os.clock() + 3
	while not Battle.introDone and os.clock() < waitUntil do
		task.wait()
	end
	local sh = shots(state.origin)
	Cam.setMode("battle", sh.far)
	Cam.setBattleShot(sh.default)
	rigs[1] = fetchRig(1)
	rigs[2] = fetchRig(2)
	if state.duo then
		rigs[3] = fetchRig(3)
		rigs[4] = fetchRig(4)
	end
	fainted = {}
	if folder then
		folder.ChildAdded:Connect(function(child)
			if child:IsA("Model") and string.match(child.Name, "^Side%d$") then
				pendingOut[child] = true
				VFX.hide(child)
				child.DescendantAdded:Connect(function(d)
					if pendingOut[child] and (d:IsA("BasePart") or d:IsA("Decal")) then
						d.LocalTransparencyModifier = 1
					end
				end)
				child.AncestryChanged:Connect(function(_, p)
					if not p then
						pendingOut[child] = nil
					end
				end)
			end
		end)
	end
	for _, r in rigs do
		VFX.idle(r)
	end
	-- characters start inside their Aniballs (a wild one is already out)
	VFX.hide(rigs[1])
	if trainerOf(2) then
		VFX.hide(rigs[2])
	end
	if state.duo then
		VFX.hide(rigs[3])
		VFX.hide(rigs[4])
	end
	if folder then
		for _, n in { "Trainer1", "Trainer2", "Trainer3", "Trainer4" } do
			local tr = folder:FindFirstChild(n)
			if tr then
				VFX.idle(tr :: Model)
			end
		end
	end

	-- open the bars
	if Battle.bars then
		for i, b in Battle.bars do
			UI.tween(b, 0.5, { Size = UDim2.fromScale(1, 0) })
		end
	end

	-- UI
	panels = {}
	panels[2] = makePanel(2, gui)
	panels[1] = makePanel(1, gui)
	if state.duo then
		panels[4] = makePanel(4, gui)
		panels[3] = makePanel(3, gui)
	end
	for side, pnl in panels do
		pnl.fill(viewOf(side, state), state)
	end
	local msgBox = UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.04, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 24, 1, -24),
		Size = UDim2.new(0.5, -36, 0, 150), Parent = gui }, { UI.corner(16), UI.stroke(T.accent, 3, 0.15), UI.padding(16),
		UI.new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(30, 32, 54), Color3.fromRGB(16, 17, 30)), Rotation = 90 }) })
	msgLabel = UI.new("TextLabel", { Text = "", TextWrapped = true, TextSize = 26, Font = T.body, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.fromScale(1, 1), Parent = msgBox })
	xpPlaying, skipXp = false, false
	skipBtn = UI.button("SKIP ▶▶", T.accent, { Size = UDim2.fromOffset(150, 44), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 16, 0, -24),
		Visible = false, ZIndex = 5, Parent = msgBox }, function()
		if xpPlaying then
			skipXp = true
		end
		if skipBtn then
			skipBtn.Visible = false
		end
	end)
	menuFrame = UI.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -24), Size = UDim2.new(0.5, -36, 0, 150), Parent = gui })
	-- intro camera: sweep in on the foe, then settle on the main shot
	if rigs[2] and Settings.vfx >= 1 then
		closeShot(rigs[2])
		task.delay(1.4, defaultShot)
	end

	VFX.onShake = Cam.shake
	say(data.text, 1)
	if rigs[2] then
		if state.duo and rigs[4] then
			task.spawn(VFX.sendOut, trainerOf(4), rigs[4], T.bad)
		end
		VFX.sendOut(trainerOf(2), rigs[2], T.bad)
	end
	if state.duo and data.allyLead then
		task.spawn(say, (data.allyName or "Partner") .. ": Go, " .. data.allyLead .. "!", 0)
		if rigs[3] then
			VFX.sendOut(trainerOf(3), rigs[3], T.accent2)
		end
		task.wait(0.3)
	end
	task.spawn(say, "Go, " .. data.myLead .. "!", 0)
	if rigs[1] then
		VFX.sendOut(trainerOf(1), rigs[1], T.accent2)
	end
	task.wait(0.4)
	showMenu()
	processQueue()
end

function Battle.init()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not Battle.active then
			return
		end
		local k = input.KeyCode
		local n = (k == Enum.KeyCode.One and 1) or (k == Enum.KeyCode.Two and 2) or (k == Enum.KeyCode.Three and 3) or (k == Enum.KeyCode.Four and 4) or nil
		local fn = n and hotkeys[n]
		if fn then
			fn()
		elseif (k == Enum.KeyCode.Backspace or k == Enum.KeyCode.Q) and backKey then
			backKey()
		end
	end)
	Net.event("Battle").OnClientEvent:Connect(function(kind, data)
		if kind == "intro" then
			if Battle.onStarted then
				Battle.onStarted()
			end
			task.spawn(intro, data)
		elseif kind == "start" then
			processing = true
			task.spawn(function()
				local ok, err = pcall(start, data)
				if not ok then
					warn("[Battle] start failed:", err)
				end
				processing = false
				processQueue()
			end)
		elseif kind == "update" then
			table.insert(queue, data)
			task.spawn(processQueue)
		end
	end)
end

Battle.onStarted = nil :: (() -> ())?
return Battle
