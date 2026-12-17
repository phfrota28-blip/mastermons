-- Exploration HUD: quest tracker, team strip, notifications, NPC dialog, Team / Codex menus.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local M = ReplicatedStorage.Mastermons
local Characters = require(M.Data.Characters)
local TypeChart = require(M.Data.TypeChart)
local Moves = require(M.Data.Moves)
local World = require(M.Data.World)
local GameConfig = require(M.Data.GameConfig)
local Net = require(M.Shared.Net)
local UI = require(script.Parent.UIKit)

local player = Players.LocalPlayer
local T = UI.Theme

local HUD = {}
HUD.profile = nil :: any
HUD.onCustomize = nil :: (() -> ())?

local gui: ScreenGui
local questFrame, questTitle, questDesc
local teamStrip
local toastHolder
local menuGui: ScreenGui? = nil

---------------------------------------------------------------------------
-- Notifications
---------------------------------------------------------------------------
function HUD.toast(text: string, color: Color3?)
	local f = UI.new("Frame", { BackgroundColor3 = T.bg, BackgroundTransparency = 0.1, Size = UDim2.fromOffset(520, 46), Parent = toastHolder },
		{ UI.corner(12), UI.stroke(color or T.accent2, 2, 0.2) })
	local l = UI.new("TextLabel", { Text = text, TextScaled = true, TextColor3 = color or T.text, Size = UDim2.new(1, -20, 1, -10), Position = UDim2.fromOffset(10, 5), Parent = f },
		{ UI.new("UITextSizeConstraint", { MaxTextSize = 19 }) })
	f.Position = UDim2.fromOffset(0, -20)
	task.delay(4.5, function()
		UI.tween(f, 0.3, { BackgroundTransparency = 1 })
		UI.tween(l, 0.3, { TextTransparency = 1 })
		task.wait(0.35)
		f:Destroy()
	end)
end

---------------------------------------------------------------------------
-- Dialog
---------------------------------------------------------------------------
local dialogOpen = false
function HUD.dialog(data: any)
	if dialogOpen then
		return
	end
	dialogOpen = true
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = 0
		hum.JumpPower = 0
	end
	local dgui = UI.screen("Dialog", 15)
	local box = UI.new("Frame", { BackgroundColor3 = T.bg, BackgroundTransparency = 0.05, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.new(0.7, 0, 0, 150), Parent = dgui }, { UI.corner(18), UI.stroke(T.accent, 3, 0.2), UI.new("UISizeConstraint", { MaxSize = Vector2.new(900, 200) }) })
	local nameTag = UI.new("TextLabel", { Text = data.speaker, Font = T.title, TextScaled = true, BackgroundTransparency = 0, BackgroundColor3 = T.accent,
		TextColor3 = Color3.fromRGB(30, 20, 0), Size = UDim2.fromOffset(240, 36), Position = UDim2.fromOffset(18, -20), Parent = box }, { UI.corner(10), UI.padding(5) })
	local text = UI.new("TextLabel", { Text = "", TextWrapped = true, TextSize = 24, Font = T.body, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, -40, 1, -50), Position = UDim2.fromOffset(20, 26), Parent = box })
	local hint = UI.new("TextLabel", { Text = "Click / Space ▶", TextSize = 16, TextColor3 = T.muted, Size = UDim2.fromOffset(160, 20), AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -14, 1, -8), TextXAlignment = Enum.TextXAlignment.Right, Parent = box })
	local _ = nameTag

	local advance = Instance.new("BindableEvent")
	local clickBtn = UI.new("TextButton", { Text = "", Size = UDim2.fromScale(1, 1), Parent = box })
	clickBtn.Activated:Connect(function()
		advance:Fire()
	end)
	local conn = UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.ButtonA then
			advance:Fire()
		end
	end)

	local choice = 0
	for i, line in data.lines do
		local skipping = false
		local skipConn = advance.Event:Connect(function()
			skipping = true
		end)
		for c = 1, #line do
			if skipping then
				break
			end
			text.Text = string.sub(line, 1, c)
			task.wait(0.018)
		end
		text.Text = line
		skipConn:Disconnect()
		local isLast = i == #data.lines
		if isLast and data.choices then
			break
		end
		task.wait(0.05)
		advance.Event:Wait()
	end

	if data.choices then
		hint.Visible = false
		clickBtn.Visible = false
		local list = UI.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 0, 0, -16), Size = UDim2.fromOffset(330, #data.choices * 52), Parent = box },
			{ UI.new("UIListLayout", { Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Bottom }) })
		local picked = Instance.new("BindableEvent")
		local shownAt = os.clock()
		for i, ch in data.choices do
			local isCancel = #data.choices == 2 and i == 2
			UI.button(ch, isCancel and T.panel2 or T.accent2, { Size = UDim2.new(1, 0, 0, 44), LayoutOrder = i, Parent = list }, function()
				-- ignore accidental presses carried over from skipping the text
				if os.clock() - shownAt > 0.4 then
					picked:Fire(i)
				end
			end)
		end
		choice = picked.Event:Wait()
	end
	conn:Disconnect()
	dgui:Destroy()
	dialogOpen = false
	if hum and not player:GetAttribute("Customizing") then
		hum.WalkSpeed = GameConfig.Player.WalkSpeed
		hum.JumpPower = GameConfig.Player.JumpPower
	end
	Net.event("DialogChoice"):FireServer(data.id, choice)
end

---------------------------------------------------------------------------
-- Team strip & quest tracker
---------------------------------------------------------------------------
local function memberCard(m: any, parent: Instance, order: number)
	local tcolor = TypeChart.color(m.types[1])
	local f = UI.new("Frame", { BackgroundColor3 = T.bg, BackgroundTransparency = 0.15, Size = UDim2.new(1, 0, 0, 50), LayoutOrder = order, Parent = parent },
		{ UI.corner(10), UI.stroke(tcolor, 2, 0.3) })
	UI.portrait(m.id, { Size = UDim2.fromOffset(42, 42), Position = UDim2.fromOffset(4, 4), Parent = f })
	UI.new("TextLabel", { Text = m.name, TextScaled = true, Font = T.title, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -110, 0, 20), Position = UDim2.fromOffset(52, 4), Parent = f })
	UI.new("TextLabel", { Text = "Lv " .. m.level, TextScaled = true, Font = T.title, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(52, 18), Position = UDim2.new(1, -60, 0, 5), Parent = f })
	local bar, set = UI.bar({ Size = UDim2.new(1, -62, 0, 9), Position = UDim2.fromOffset(52, 30) })
	bar.Parent = f
	set(m.hp / m.maxHp)
	UI.new("TextLabel", { Text = m.hp .. "/" .. m.maxHp, TextSize = 11, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(1, -12, 0, 10), Position = UDim2.fromOffset(0, 39), Parent = f })
end

function HUD.render()
	local p = HUD.profile
	if not p or not gui then
		return
	end
	if p.quest then
		questFrame.Visible = true
		questTitle.Text = "★ " .. p.quest.title .. ((p.quest.count and p.quest.count > 1) and ("  (" .. p.quest.progress .. "/" .. p.quest.count .. ")") or "")
		questDesc.Text = p.quest.desc
	else
		questFrame.Visible = true
		questTitle.Text = "★ All quests complete!"
		questDesc.Text = "More worlds are coming through the Rift soon."
	end
	for _, c in teamStrip:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	for i, m in p.party do
		memberCard(m, teamStrip, i)
	end
	if HUD.coinLabel then
		HUD.coinLabel.Text = tostring(p.coins or 0)
	end
	if menuGui and HUD.refreshMenu then
		HUD.refreshMenu()
	end
end

function HUD.setVisible(v: boolean)
	if gui then
		gui.Enabled = v
	end
end

---------------------------------------------------------------------------
-- Team menu (party, box, details, training) & Codex
---------------------------------------------------------------------------
HUD.refreshMenu = nil :: (() -> ())?

local function closeMenu()
	if menuGui then
		menuGui:Destroy()
		menuGui = nil
		HUD.refreshMenu = nil
	end
end

local function modal(title: string)
	closeMenu()
	menuGui = UI.screen("Menu", 12)
	local dim = UI.new("TextButton", { Text = "", BackgroundTransparency = 0.45, BackgroundColor3 = Color3.new(0, 0, 0), Size = UDim2.fromScale(1, 1), Parent = menuGui, AutoButtonColor = false })
	dim.Activated:Connect(closeMenu)
	local win = UI.new("Frame", { BackgroundColor3 = T.bg, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.84, 0.82), Parent = menuGui },
		{ UI.corner(18), UI.stroke(T.accent, 3, 0.25), UI.padding(16), UI.new("UISizeConstraint", { MaxSize = Vector2.new(1100, 720) }) })
	UI.new("TextLabel", { Text = title, Font = T.title, TextScaled = true, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -60, 0, 38), Parent = win })
	UI.button("X", T.bad, { Size = UDim2.fromOffset(42, 42), Position = UDim2.new(1, -42, 0, -4), Parent = win }, closeMenu)
	return win
end

local function openTeam()
	local win = modal("TEAM")
	local selectedUid: string? = nil
	local msg = UI.new("TextLabel", { Text = "", TextScaled = true, TextColor3 = T.accent2, Size = UDim2.new(1, -60, 0, 22), Position = UDim2.fromOffset(0, 40), TextXAlignment = Enum.TextXAlignment.Left, Parent = win })
	local left = UI.new("ScrollingFrame", { BackgroundTransparency = 1, Size = UDim2.new(0.38, 0, 1, -72), Position = UDim2.fromOffset(0, 70), AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ScrollBarThickness = 6, Parent = win },
		{ UI.new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }), UI.padding(4) })
	local right = UI.new("Frame", { BackgroundColor3 = T.panel, Size = UDim2.new(0.6, 0, 1, -72), Position = UDim2.new(0.4, 0, 0, 70), Parent = win }, { UI.corner(14), UI.padding(14) })

	local function find(uid)
		for _, m in HUD.profile.party do
			if m.uid == uid then
				return m, true
			end
		end
		for _, m in HUD.profile.box do
			if m.uid == uid then
				return m, false
			end
		end
		return nil, false
	end

	local function act(op, uid)
		local ok, text = Net.func("TeamAction"):InvokeServer(op, uid)
		msg.Text = text or ""
		msg.TextColor3 = ok and T.good or T.bad
	end

	local function details()
		for _, c in right:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		local m, inParty = find(selectedUid)
		if not m then
			UI.new("TextLabel", { Text = "Select a character.", TextScaled = true, TextColor3 = T.muted, Size = UDim2.new(1, 0, 0, 30), Parent = right })
			return
		end
		local c = Characters.List[m.id]
		UI.portrait(m.id, { Size = UDim2.fromOffset(140, 180), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 40), ZIndex = 2, Parent = right }, true)
		UI.new("TextLabel", { Text = m.name, Font = T.title, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -110, 0, 36), Parent = right })
		UI.new("TextLabel", { Text = "Lv " .. m.level, Font = T.title, TextScaled = true, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(100, 32), Position = UDim2.new(1, -100, 0, 2), Parent = right })
		UI.new("TextLabel", { Text = m.universe .. "  ·  " .. m.rarity, TextScaled = true, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 38), Parent = right })
		for i, t in m.types do
			UI.typeChip(t, TypeChart.color(t), { Position = UDim2.fromOffset((i - 1) * 98, 64), Parent = right })
		end
		local y = 94
		local function line(label, value, color)
			UI.new("TextLabel", { Text = label, TextSize = 18, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(0.4, 0, 0, 22), Position = UDim2.fromOffset(0, y), Parent = right })
			UI.new("TextLabel", { Text = value, TextSize = 18, TextColor3 = color or T.text, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, Size = UDim2.new(0.6, -150, 0, 22), Position = UDim2.new(0.4, 0, 0, y), Parent = right })
			y += 24
		end
		line("HP", m.hp .. " / " .. m.maxHp)
		line("Attack / Defense / Speed", m.stats.atk .. " / " .. m.stats.def .. " / " .. m.stats.spd)
		line("Ability", m.ability)
		line("Special Mode", m.special or "—", m.special and T.accent or T.muted)
		line("Evolves", m.evolvesTo and (m.evolvesTo.name .. " at Lv " .. m.evolvesTo.level) or "—")
		local xpFrac = (m.xp - m.xpCur) / math.max(1, m.xpNext - m.xpCur)
		local xb, setXp = UI.bar({ Size = UDim2.new(1, 0, 0, 10), Position = UDim2.fromOffset(0, y + 4) }, T.accent2)
		xb.Parent = right
		setXp(xpFrac)
		y += 22
		UI.new("TextLabel", { Text = "MOVES", Font = T.title, TextSize = 20, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, y), Parent = right })
		y += 26
		for i, mid in m.moves do
			local mv = Moves[mid]
			local col = (i - 1) % 2
			local row = math.floor((i - 1) / 2)
			UI.new("TextLabel", { Text = TypeChart.icon(mv.type) .. " " .. mv.name .. (mv.power > 0 and ("  ·  " .. mv.power) or "  ·  status") .. (mv.energy > 0 and ("  ·  " .. mv.energy .. "⚡") or ""),
				TextScaled = true, BackgroundTransparency = 0, BackgroundColor3 = TypeChart.color(mv.type), Size = UDim2.new(0.49, 0, 0, 32),
				Position = UDim2.new(col * 0.51, 0, 0, y + row * 38), Parent = right }, { UI.corner(8), UI.padding(6) })
		end
		local buttons = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48), Position = UDim2.new(0, 0, 1, -48), Parent = right },
			{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8) }) })
		if inParty then
			UI.button("Set as Lead", T.accent2, { Size = UDim2.fromOffset(150, 46), Parent = buttons }, function()
				act("lead", m.uid)
			end)
			UI.button("Send to Box", T.panel2, { Size = UDim2.fromOffset(150, 46), Parent = buttons }, function()
				act("toBox", m.uid)
			end)
		else
			UI.button("Add to Team", T.good, { Size = UDim2.fromOffset(150, 46), Parent = buttons }, function()
				act("toParty", m.uid)
			end)
		end
		UI.button("Training Scroll (" .. (HUD.profile.items.TrainingScroll or 0) .. ")", T.accent, { Size = UDim2.fromOffset(230, 46), Parent = buttons }, function()
			act("train", m.uid)
		end)
		local _ = c
	end

	local function list()
		for _, c in left:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		local order = 0
		local function header(text)
			order += 1
			UI.new("TextLabel", { Text = text, Font = T.title, TextScaled = true, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = order, Parent = left })
		end
		local function entry(m)
			order += 1
			local sel = m.uid == selectedUid
			local b = UI.new("TextButton", { Text = "", BackgroundTransparency = 0, BackgroundColor3 = sel and T.panel2 or T.panel, Size = UDim2.new(1, -8, 0, 46), LayoutOrder = order, Parent = left },
				{ UI.corner(10), UI.stroke(TypeChart.color(m.types[1]), sel and 3 or 1, sel and 0 or 0.5) })
			UI.portrait(m.id, { Size = UDim2.fromOffset(38, 38), Position = UDim2.fromOffset(4, 4), Parent = b })
			UI.new("TextLabel", { Text = m.name, Font = T.title, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -120, 0, 22), Position = UDim2.fromOffset(48, 4), Parent = b })
			UI.new("TextLabel", { Text = "Lv " .. m.level, Font = T.title, TextScaled = true, TextColor3 = T.accent, Size = UDim2.fromOffset(60, 20), Position = UDim2.new(1, -66, 0, 4), Parent = b })
			local bar, set = UI.bar({ Size = UDim2.new(1, -58, 0, 8), Position = UDim2.fromOffset(48, 31) })
			bar.Parent = b
			set(m.hp / m.maxHp)
			b.Activated:Connect(function()
				selectedUid = m.uid
				list()
				details()
			end)
		end
		header("TEAM (" .. #HUD.profile.party .. "/" .. GameConfig.Party.MaxSize .. ")")
		for _, m in HUD.profile.party do
			entry(m)
		end
		header("BOX (" .. #HUD.profile.box .. ")")
		for _, m in HUD.profile.box do
			entry(m)
		end
	end

	selectedUid = HUD.profile.party[1] and HUD.profile.party[1].uid or nil
	HUD.refreshMenu = function()
		list()
		details()
	end
	list()
	details()
end

local function openCodex()
	local win = modal("CODEX")
	local d = HUD.profile.dex
	UI.new("TextLabel", { Text = ("Recruited %d / %d    Seen %d"):format(d.owned, d.total, d.seen), TextScaled = true, TextColor3 = T.accent2, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -60, 0, 22), Position = UDim2.fromOffset(0, 40), Parent = win })
	local grid = UI.new("ScrollingFrame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -72), Position = UDim2.fromOffset(0, 70), AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ScrollBarThickness = 6, Parent = win },
		{ UI.new("UIGridLayout", { CellSize = UDim2.fromOffset(240, 86), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.Name }), UI.padding(4) })
	local ids = {}
	for id, c in Characters.List do
		if c.catchRate > 0 then
			table.insert(ids, id)
		end
	end
	table.sort(ids, function(a, b)
		return Characters.List[a].universe .. a < Characters.List[b].universe .. b
	end)
	for i, id in ids do
		local c = Characters.List[id]
		local owned, seen = d.ownedIds[id], d.seenIds[id]
		local f = UI.new("Frame", { Name = string.format("%03d", i), BackgroundColor3 = owned and T.panel2 or T.panel, Parent = grid }, { UI.corner(10), UI.stroke(seen and TypeChart.color(c.types[1]) or T.muted, 2, 0.4), UI.padding(8) })
		if seen then
			UI.portrait(id, { Size = UDim2.fromOffset(50, 50), Parent = f })
		else
			UI.new("TextLabel", { Text = "?", Font = T.title, TextScaled = true, TextColor3 = T.muted, BackgroundTransparency = 0, BackgroundColor3 = T.bg, Size = UDim2.fromOffset(50, 50), Parent = f }, { UI.corner(10) })
		end
		UI.new("TextLabel", { Text = seen and c.name or "???", Font = T.title, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -58, 0, 22), Position = UDim2.fromOffset(58, 0), Parent = f })
		UI.new("TextLabel", { Text = seen and c.universe or "Unknown world", TextScaled = true, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -58, 0, 16), Position = UDim2.fromOffset(58, 24), Parent = f })
		UI.new("TextLabel", { Text = owned and "✔ Recruited" or (seen and "Seen" or ""), TextScaled = true, TextColor3 = owned and T.good or T.muted, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(0.4, 0, 0, 16), Position = UDim2.fromOffset(58, 48), Parent = f })
		if seen then
			for j, t in c.types do
				UI.typeChip(t, TypeChart.color(t), { Size = UDim2.fromOffset(76, 18), Position = UDim2.new(1, -78 * j, 0, 48), Parent = f })
			end
		end
	end
end

local Settings = require(game:GetService("ReplicatedStorage").Mastermons.Shared.Settings)

local function openSettings()
	local win = modal("SETTINGS")
	local list = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -56), Position = UDim2.fromOffset(0, 52), Parent = win },
		{ UI.new("UIListLayout", { Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder }) })
	local function row(order: number, title: string, sub: string)
		local f = UI.new("Frame", { BackgroundColor3 = T.panel, Size = UDim2.new(1, 0, 0, 84), LayoutOrder = order, Parent = list }, { UI.corner(12), UI.padding(12) })
		UI.new("TextLabel", { Text = title, Font = T.title, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(0.45, 0, 0, 30), Parent = f })
		UI.new("TextLabel", { Text = sub, TextScaled = true, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(0.45, 0, 0, 20), Position = UDim2.fromOffset(0, 36), Parent = f })
		local right = UI.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.new(0.55, 0, 1, 0), Parent = f },
			{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }) })
		return right
	end
	local function choices(parent: Instance, key: string, opts: { { any } })
		local btns = {}
		local function paint()
			for _, b in btns do
				b.btn.BackgroundColor3 = (Settings[key] == b.value) and T.good or T.panel2
			end
		end
		for i, o in opts do
			local b = UI.button(o[1], T.panel2, { Size = UDim2.fromOffset(118, 48), LayoutOrder = i, Parent = parent }, function()
				Settings.set(key, o[2])
				paint()
			end)
			table.insert(btns, { btn = b, value = o[2] })
		end
		paint()
	end
	local function volume(parent: Instance, key: string)
		local label
		local function refresh()
			label.Text = math.floor(Settings[key] * 100 + 0.5) .. "%"
		end
		UI.button("-", T.panel2, { Size = UDim2.fromOffset(52, 48), LayoutOrder = 1, Parent = parent }, function()
			Settings.set(key, math.max(0, math.floor(Settings[key] * 10 + 0.5) / 10 - 0.1))
			refresh()
		end)
		label = UI.new("TextLabel", { Text = "", Font = T.title, TextScaled = true, Size = UDim2.fromOffset(90, 40), LayoutOrder = 2, Parent = parent })
		UI.button("+", T.panel2, { Size = UDim2.fromOffset(52, 48), LayoutOrder = 3, Parent = parent }, function()
			Settings.set(key, math.min(1, math.floor(Settings[key] * 10 + 0.5) / 10 + 0.1))
			refresh()
		end)
		UI.button("Mute", T.panel2, { Size = UDim2.fromOffset(80, 48), LayoutOrder = 4, Parent = parent }, function()
			Settings.set(key, 0)
			refresh()
		end)
		refresh()
	end
	choices(row(1, "Visual effects", "Particles and screen shake in battle"), "vfx", { { "Full", 2 }, { "Reduced", 1 }, { "Minimal", 0 } })
	volume(row(2, "Music volume", "Town, route and battle music"), "music")
	volume(row(3, "Sound effects", "Attacks, hits and menus"), "sfx")
	choices(row(4, "Followers", "Your team walking behind you"), "followers", { { "On", true }, { "Off", false } })
	do
		local right = row(5, "Codes", "Type a code and press Redeem")
		local box = UI.new("TextBox", { Text = "", PlaceholderText = "Enter code", ClearTextOnFocus = false, Font = T.title, TextScaled = true, TextColor3 = T.text,
			BackgroundColor3 = T.panel2, BackgroundTransparency = 0, Size = UDim2.fromOffset(190, 48), LayoutOrder = 1, Parent = right }, { UI.corner(10), UI.padding(6) })
		local busy = false
		UI.button("Redeem", T.good, { Size = UDim2.fromOffset(120, 48), LayoutOrder = 2, Parent = right }, function()
			if busy or box.Text == "" then
				return
			end
			busy = true
			local ok, okCode, msg = pcall(function()
				return Net.func("RedeemCode"):InvokeServer(box.Text)
			end)
			busy = false
			if ok then
				HUD.toast(msg or "Invalid code.", okCode and T.good or T.bad)
				if okCode then
					box.Text = ""
				end
			end
		end)
	end
end

HUD.openSettings = openSettings

local function openBag()
	local win = modal("BAG")
	local y = 50
	for key, item in World.Items do
		local f = UI.new("Frame", { BackgroundColor3 = T.panel, Size = UDim2.new(1, 0, 0, 64), Position = UDim2.fromOffset(0, y), Parent = win }, { UI.corner(10), UI.padding(10) })
		UI.new("TextLabel", { Text = item.name .. "  x" .. (HUD.profile.items[key] or 0), Font = T.title, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 24), Parent = f })
		UI.new("TextLabel", { Text = item.desc, TextScaled = true, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 26), Parent = f })
		y += 72
	end
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------
function HUD.init()
	gui = UI.screen("HUD", 5)
	questFrame = UI.new("Frame", { BackgroundColor3 = T.bg, BackgroundTransparency = 0.15, Size = UDim2.fromOffset(360, 74), Position = UDim2.fromOffset(16, 64), Parent = gui },
		{ UI.corner(12), UI.stroke(T.accent, 2, 0.35), UI.padding(10) })
	questTitle = UI.new("TextLabel", { Text = "", Font = T.title, TextScaled = true, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 22), Parent = questFrame })
	questDesc = UI.new("TextLabel", { Text = "", TextWrapped = true, TextSize = 15, TextColor3 = T.text, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, 0, 0, 32), Position = UDim2.fromOffset(0, 24), Parent = questFrame })

	local coinBox = UI.new("Frame", { BackgroundColor3 = T.bg, BackgroundTransparency = 0.15, Size = UDim2.fromOffset(150, 40), Position = UDim2.fromOffset(16, 146), Parent = gui },
		{ UI.corner(12), UI.stroke(T.accent, 2, 0.35), UI.padding(6) })
	-- drawn coin icon (the coin emoji doesn't render in Roblox fonts)
	UI.new("TextLabel", { Name = "CoinIcon", Text = "$", Font = T.title, TextScaled = true, TextColor3 = Color3.fromRGB(150, 95, 10), BackgroundColor3 = Color3.fromRGB(255, 205, 60), BackgroundTransparency = 0,
		Size = UDim2.fromOffset(28, 28), Parent = coinBox }, { UI.corner(14), UI.stroke(Color3.fromRGB(200, 140, 20), 2, 0) })
	HUD.coinLabel = UI.new("TextLabel", { Name = "Coins", Text = "0", Font = T.title, TextScaled = true, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -38, 1, 0), Position = UDim2.fromOffset(38, 0), Parent = coinBox })

	teamStrip = UI.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(230, 6 * 56), Position = UDim2.new(1, -16, 0, 64), Parent = gui },
		{ UI.new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })

	toastHolder = UI.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(520, 200), Position = UDim2.new(0.5, 0, 0, 60), Parent = gui },
		{ UI.new("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center }) })

	local buttons = UI.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Size = UDim2.fromOffset(460, 64), Position = UDim2.new(1, -16, 1, -16), Parent = gui },
		{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 10) }) })
	UI.button("Team", T.accent, { Size = UDim2.fromOffset(104, 60), LayoutOrder = 1, Parent = buttons }, function()
		if HUD.profile then
			openTeam()
		end
	end)
	UI.button("Codex", T.accent2, { Size = UDim2.fromOffset(104, 60), LayoutOrder = 2, Parent = buttons }, function()
		if HUD.profile then
			openCodex()
		end
	end)
	UI.button("Bag", T.good, { Size = UDim2.fromOffset(104, 60), LayoutOrder = 3, Parent = buttons }, function()
		if HUD.profile then
			openBag()
		end
	end)
	local gear = UI.button("⚙", T.panel2, { Size = UDim2.fromOffset(60, 60), LayoutOrder = 4, Parent = buttons }, function()
		openSettings()
	end)
	gear.Name = "SettingsButton"

	Net.event("Notify").OnClientEvent:Connect(function(text, color)
		HUD.toast(text, color)
	end)
	Net.event("Dialog").OnClientEvent:Connect(function(data)
		task.spawn(HUD.dialog, data)
	end)
	Net.event("StarterPick").OnClientEvent:Connect(function(sid)
		HUD.starterPick(sid)
	end)
end

---------------------------------------------------------------------------
-- Starter Aniball preview card
---------------------------------------------------------------------------
local starterGui: ScreenGui? = nil
function HUD.starterPick(sid: string)
	if starterGui or dialogOpen then
		return
	end
	local c = Characters.List[sid]
	if not c then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local oldSpeed = hum and hum.WalkSpeed
	if hum then
		hum.WalkSpeed = 0
	end
	local col = TypeChart.color(c.types[1])
	local sg = UI.screen("StarterPick", 20)
	starterGui = sg
	local dim = UI.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = sg })
	UI.tween(dim, 0.25, { BackgroundTransparency = 0.45 })
	local card = UI.new("Frame", { BackgroundColor3 = T.bg, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(720, 430), Parent = sg },
		{ UI.corner(22), UI.stroke(col, 4, 0), UI.new("UIScale", { Scale = 0.6 }) })
	UI.tween(card:FindFirstChildOfClass("UIScale") :: any, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)

	-- left: the hero coming out of the Aniball
	local pic = UI.portrait(sid, { Size = UDim2.fromOffset(280, 390), Position = UDim2.fromOffset(20, 20), Parent = card }, true)
	pic.BackgroundColor3 = col:Lerp(Color3.new(0, 0, 0), 0.35)
	UI.stroke(Color3.new(1, 1, 1), 3, 0.3).Parent = pic

	-- right: info
	local x = 320
	UI.new("TextLabel", { Text = "ANIBALL", Font = T.title, TextSize = 18, TextColor3 = col:Lerp(Color3.new(1, 1, 1), 0.3), TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(380, 22), Position = UDim2.fromOffset(x, 22), Parent = card })
	UI.new("TextLabel", { Text = c.name, Font = T.title, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(380, 48), Position = UDim2.fromOffset(x, 44), Parent = card })
	UI.new("TextLabel", { Text = c.universe or "", TextSize = 16, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromOffset(380, 20), Position = UDim2.fromOffset(x, 92), Parent = card })
	local chips = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(380, 26), Position = UDim2.fromOffset(x, 120), Parent = card },
		{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8) }) })
	for _, t in c.types do
		UI.typeChip(t, TypeChart.color(t), { Size = UDim2.fromOffset(110, 26), Parent = chips })
	end
	local strong = {}
	for _, t in c.types do
		for def, m in TypeChart.Chart[t] or {} do
			if m >= 2 then
				for _, other in World.Starters do
					local oc = Characters.List[other]
					if other ~= sid and oc and table.find(oc.types, def) and not table.find(strong, def) then
						table.insert(strong, def)
					end
				end
			end
		end
	end
	local blurb = (World.StarterBlurbs and World.StarterBlurbs[sid]) or ""
	if #strong > 0 then
		blurb ..= "\nStrong against " .. TypeChart.icon(strong[1]) .. " " .. strong[1] .. "."
	end
	UI.new("TextLabel", { Text = blurb, TextWrapped = true, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.fromOffset(380, 92), Position = UDim2.fromOffset(x, 158), Parent = card })
	local stats = { { "HP", "hp" }, { "ATK", "atk" }, { "DEF", "def" }, { "SPD", "spd" } }
	for i, s in stats do
		local y = 252 + (i - 1) * 22
		UI.new("TextLabel", { Text = s[1], Font = T.title, TextSize = 16, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.fromOffset(44, 18), Position = UDim2.fromOffset(x, y), Parent = card })
		local back = UI.new("Frame", { BackgroundColor3 = T.panel2, Size = UDim2.fromOffset(300, 10), Position = UDim2.fromOffset(x + 50, y + 4), Parent = card }, { UI.corner(5) })
		local v = (c.base and c.base[s[2]]) or 50
		local fill = UI.new("Frame", { BackgroundColor3 = col, Size = UDim2.fromScale(0, 1), Parent = back }, { UI.corner(5) })
		UI.tween(fill, 0.5 + i * 0.1, { Size = UDim2.fromScale(math.clamp(v / 100, 0.05, 1), 1) })
	end
	if c.ability then
		UI.new("TextLabel", { Text = "Ability: " .. c.ability, TextSize = 16, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.fromOffset(380, 20), Position = UDim2.fromOffset(x, 340), Parent = card })
	end

	local function close()
		if starterGui ~= sg then
			return
		end
		starterGui = nil
		sg:Destroy()
		local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if h and oldSpeed then
			h.WalkSpeed = oldSpeed
		end
	end
	UI.button("Choose " .. (string.split(c.name, ",")[1]) .. "!", T.good, { Size = UDim2.fromOffset(220, 50), Position = UDim2.fromOffset(x, 366), Parent = card }, function()
		close()
		Net.event("StarterChoose"):FireServer(sid)
	end)
	UI.button("Back", T.panel2, { Size = UDim2.fromOffset(140, 50), Position = UDim2.fromOffset(x + 236, 366), Parent = card }, close)
end

HUD.closeMenu = closeMenu
return HUD
