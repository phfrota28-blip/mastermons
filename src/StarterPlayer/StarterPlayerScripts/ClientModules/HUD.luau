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
	-- hide the menu buttons while someone talks, so the box never sits on top of them
	local bar = gui and gui:FindFirstChild("Buttons") :: GuiObject?
	if bar then
		bar.Visible = false
	end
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
	if bar then
		bar.Visible = true
	end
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
		questTitle.Text = p.quest.title .. ((p.quest.count and p.quest.count > 1) and ("  (" .. p.quest.progress .. "/" .. p.quest.count .. ")") or "")
		questDesc.Text = p.quest.desc
	else
		questFrame.Visible = true
		questTitle.Text = "All quests complete!"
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
			-- long values (an evolution name) shrink to fit instead of being cut off
			UI.new("TextLabel", { Text = value, TextScaled = true, TextColor3 = color or T.text, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(0.6, -150, 0, 22), Position = UDim2.new(0.4, 0, 0, y), Parent = right },
				{ UI.new("UITextSizeConstraint", { MaxTextSize = 18, MinTextSize = 9 }) })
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
		-- second row: quick actions (QoL)
		local row2 = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 42), Position = UDim2.new(0, 0, 1, -98), Parent = right },
			{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8) }) })
		local potions = HUD.profile.items.Potion or 0
		UI.button("Potion (" .. potions .. ")", (potions > 0 and m.hp < m.maxHp) and T.good or T.panel2, { Size = UDim2.fromOffset(150, 40), Parent = row2 }, function()
			act("potion", m.uid)
		end)
		if inParty and HUD.profile.party[1] and HUD.profile.party[1].uid ~= m.uid then
			UI.button("Move Up", T.accent2, { Size = UDim2.fromOffset(150, 40), Parent = row2 }, function()
				act("up", m.uid)
			end)
		end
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
	local list = UI.new("ScrollingFrame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -56), Position = UDim2.fromOffset(0, 52), Parent = win,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ScrollBarThickness = 6 },
		{ UI.new("UIListLayout", { Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder }), UI.new("UIPadding", { PaddingRight = UDim.new(0, 10) }) })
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
	choices(row(5, "Quest arrow", "Arrow at your feet pointing to the quest"), "questArrow", { { "On", true }, { "Off", false } })
	do
		local right = row(6, "Codes", "Type a code and press Redeem")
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

local openTeamRef
local function openBag()
	local win = modal("BAG")
	local y = 50
	for key, item in World.Items do
		local f = UI.new("Frame", { BackgroundColor3 = T.panel, Size = UDim2.new(1, 0, 0, 64), Position = UDim2.fromOffset(0, y), Parent = win }, { UI.corner(10), UI.padding(10) })
		UI.new("TextLabel", { Text = item.name .. "  x" .. (HUD.profile.items[key] or 0), Font = T.title, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -170, 0, 24), Parent = f })
		UI.new("TextLabel", { Text = item.desc, TextScaled = true, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -170, 0, 18), Position = UDim2.fromOffset(0, 26), Parent = f })
		if key == "Potion" or key == "TrainingScroll" then
			-- usable outside battle: jump straight to the Team menu
			UI.button("Use", T.good, { Size = UDim2.fromOffset(150, 40), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Parent = f }, function()
				if openTeamRef then
					openTeamRef()
				end
			end)
		end
		y += 72
	end
end

---------------------------------------------------------------------------
-- Map / Fast Travel
---------------------------------------------------------------------------
local function drawMapIcon(parent: Instance)
	-- folded parchment map with a red pin (drawn, no image needed)
	local holder = UI.new("Frame", { Name = "Icon", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.fromScale(0.7, 0.62), ZIndex = 2, Parent = parent })
	local paper = UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(246, 226, 170), Size = UDim2.fromScale(1, 0.86), Position = UDim2.fromScale(0, 0.14), Rotation = -6, ZIndex = 2, Parent = holder },
		{ UI.corner(6), UI.stroke(Color3.fromRGB(14, 16, 30), 2.5, 0) })
	for i = 1, 2 do
		UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(200, 170, 110), Size = UDim2.new(0, 2, 1, -4), Position = UDim2.new(i / 3, -1, 0, 2), ZIndex = 3, Parent = paper })
	end
	-- little dotted path + lake
	UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(90, 180, 220), Size = UDim2.fromScale(0.28, 0.24), Position = UDim2.fromScale(0.08, 0.58), ZIndex = 3, Parent = paper }, { UI.corner(100) })
	for i = 0, 3 do
		UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(150, 90, 50), Size = UDim2.fromScale(0.07, 0.07), Position = UDim2.fromScale(0.22 + i * 0.12, 0.42 - i * 0.06), ZIndex = 3, Parent = paper }, { UI.corner(100) })
	end
	local pin = UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(235, 60, 60), Size = UDim2.fromScale(0.3, 0.3), SizeConstraint = Enum.SizeConstraint.RelativeYY, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.74, 0.18), ZIndex = 4, Parent = holder }, { UI.corner(100), UI.stroke(Color3.fromRGB(14, 16, 30), 2.5, 0) })
	UI.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(0.36, 0.36), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 5, Parent = pin }, { UI.corner(100) })
	return holder
end

local function openMap()
	local win = modal("MAP  ·  FAST TRAVEL")
	UI.new("TextLabel", { Text = "Heal your team at a Healing House to unlock it here.", TextScaled = true, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -60, 0, 22), Position = UDim2.fromOffset(0, 40), Parent = win })
	local grid = UI.new("ScrollingFrame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -72), Position = UDim2.fromOffset(0, 70), AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ScrollBarThickness = 6, Parent = win },
		{ UI.new("UIGridLayout", { CellSize = UDim2.fromOffset(300, 96), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder }), UI.padding(4) })
	local busy = false
	for i, s in HUD.profile.travel or {} do
		local f = UI.new("Frame", { BackgroundColor3 = s.open and T.panel2 or T.panel, LayoutOrder = i, Parent = grid }, { UI.corner(12), UI.stroke(s.open and T.accent2 or T.muted, 2, 0.4), UI.padding(10) })
		UI.new("TextLabel", { Text = s.open and s.name or "???", Font = T.title, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = s.open and T.text or T.muted, Size = UDim2.new(1, -130, 0, 30), Parent = f })
		UI.new("TextLabel", { Text = s.open and "Healing House" or "Not visited yet", TextScaled = true, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -130, 0, 18), Position = UDim2.fromOffset(0, 36), Parent = f })
		if s.open then
			UI.button("Travel", T.good, { Size = UDim2.fromOffset(116, 50), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Parent = f }, function()
				if busy then
					return
				end
				busy = true
				local ok, okTravel, msg = pcall(function()
					return Net.func("FastTravel"):InvokeServer(s.id)
				end)
				busy = false
				if ok then
					if okTravel then
						closeMenu()
						-- quick fade so the warp doesn't feel like a glitch
						local fx = UI.screen("TravelFade", 30)
						local black = UI.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0, Size = UDim2.fromScale(1, 1), Parent = fx })
						UI.tween(black, 0.6, { BackgroundTransparency = 1 }).Completed:Connect(function()
							fx:Destroy()
						end)
					end
					HUD.toast(msg or "", okTravel and T.good or T.bad)
				end
			end)
		end
	end
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------
function HUD.init()
	gui = UI.screen("HUD", 5)
	questFrame = UI.new("Frame", { BackgroundColor3 = T.bg, BackgroundTransparency = 0.15, Size = UDim2.fromOffset(360, 74), Position = UDim2.fromOffset(16, 64), Parent = gui },
		{ UI.corner(12), UI.stroke(T.accent, 2, 0.35), UI.padding(10) })
	questFrame.Position = UDim2.fromOffset(16, 72)
	UI.new("TextLabel", { Name = "QuestTab", Text = "QUEST", Font = T.title, TextScaled = true, TextColor3 = Color3.fromRGB(70, 45, 0), BackgroundTransparency = 0, BackgroundColor3 = T.accent,
		Size = UDim2.fromOffset(78, 22), Position = UDim2.fromOffset(-2, -24), ZIndex = 2, Parent = questFrame }, { UI.corner(8), UI.padding(3), UI.stroke(Color3.fromRGB(14, 16, 30), 2, 0) })
	questTitle = UI.new("TextLabel", { Text = "", Font = T.title, TextScaled = true, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 22), Parent = questFrame })
	questDesc = UI.new("TextLabel", { Text = "", TextWrapped = true, TextSize = 15, TextColor3 = T.text, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, 0, 0, 32), Position = UDim2.fromOffset(0, 24), Parent = questFrame })

	local coinBox = UI.new("Frame", { BackgroundColor3 = T.bg, BackgroundTransparency = 0.15, Size = UDim2.fromOffset(150, 40), Position = UDim2.fromOffset(16, 146), Parent = gui },
		{ UI.corner(12), UI.stroke(T.accent, 2, 0.35), UI.padding(6) })
	-- drawn coin icon (the coin emoji doesn't render in Roblox fonts)
	coinBox:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 20)
	coinBox.Position = UDim2.fromOffset(24, 156)
	UI.new("ImageLabel", { Name = "CoinIcon", Image = UI.Icons.coin, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(44, 44), Position = UDim2.new(0, -18, 0.5, 0), ZIndex = 2, Parent = coinBox })
	HUD.coinLabel = UI.new("TextLabel", { Name = "Coins", Text = "0", Font = T.title, TextScaled = true, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -38, 1, 0), Position = UDim2.fromOffset(38, 0), Parent = coinBox })

	teamStrip = UI.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(230, 6 * 56), Position = UDim2.new(1, -16, 0, 64), Parent = gui },
		{ UI.new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })

	toastHolder = UI.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(520, 200), Position = UDim2.new(0.5, 0, 0, 60), Parent = gui },
		{ UI.new("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center }) })

	openTeamRef = openTeam
	local buttons = UI.new("Frame", { Name = "Buttons", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Size = UDim2.fromOffset(520, 88), Position = UDim2.new(1, -16, 1, -16), Parent = gui },
		{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder }) })
	UI.iconTile("Team", UI.Icons.team, Color3.fromRGB(255, 170, 40), { Size = UDim2.fromOffset(88, 88), LayoutOrder = 1, Parent = buttons }, function()
		if HUD.profile then
			openTeam()
		end
	end)
	UI.iconTile("Codex", UI.Icons.codex, Color3.fromRGB(70, 150, 240), { Size = UDim2.fromOffset(88, 88), LayoutOrder = 2, Parent = buttons }, function()
		if HUD.profile then
			openCodex()
		end
	end)
	UI.iconTile("Bag", UI.Icons.bag, Color3.fromRGB(70, 190, 100), { Size = UDim2.fromOffset(88, 88), LayoutOrder = 3, Parent = buttons }, function()
		if HUD.profile then
			openBag()
		end
	end)
	local mapTile = UI.iconTile("Map", "", Color3.fromRGB(60, 180, 170), { Size = UDim2.fromOffset(88, 88), LayoutOrder = 4, Parent = buttons }, function()
		if HUD.profile then
			openMap()
		end
	end)
	mapTile.Name = "MapButton"
	local emptyIcon = mapTile:FindFirstChild("Icon")
	if emptyIcon then
		emptyIcon:Destroy()
	end
	drawMapIcon(mapTile)
	local gear = UI.iconTile(nil, UI.Icons.settings, Color3.fromRGB(110, 100, 170), { Size = UDim2.fromOffset(72, 72), LayoutOrder = 5, Parent = buttons }, function()
		openSettings()
	end)
	gear.Name = "SettingsButton"

	-- keyboard shortcuts (shown as small key badges on the tiles)
	local function keyBadge(tile: GuiObject, key: string)
		UI.new("TextLabel", { Name = "Key", Text = key, Font = T.title, TextScaled = true, BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(14, 16, 30), TextColor3 = T.accent,
			Size = UDim2.fromOffset(22, 22), Position = UDim2.fromOffset(-6, -6), ZIndex = 6, Parent = tile }, { UI.corner(6), UI.padding(2) })
	end
	local shortcuts = {
		[Enum.KeyCode.T] = openTeam, [Enum.KeyCode.C] = openCodex, [Enum.KeyCode.B] = openBag, [Enum.KeyCode.M] = openMap, [Enum.KeyCode.P] = openSettings,
	}
	if UserInputService.KeyboardEnabled then
		for _, t in buttons:GetChildren() do
			local k = ({ Team = "T", Codex = "C", Bag = "B", MapButton = "M", SettingsButton = "P" })[t.Name]
			local lbl = t:FindFirstChild("Label")
			k = k or (lbl and ({ Team = "T", Codex = "C", Bag = "B" })[lbl.Text])
			if k and t:IsA("GuiObject") then
				keyBadge(t, k)
			end
		end
	end
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace then
			closeMenu()
			return
		end
		local fn = shortcuts[input.KeyCode]
		if not fn or not gui.Enabled or not HUD.profile or dialogOpen or player.PlayerGui:FindFirstChild("StarterPick") or player.PlayerGui:FindFirstChild("Dialog") then
			return
		end
		if player:GetAttribute("InBattle") or player:GetAttribute("Customizing") then
			return
		end
		if menuGui and menuGui:GetAttribute("Key") == input.KeyCode.Name then
			closeMenu() -- same key again closes it
			return
		end
		fn()
		if menuGui then
			menuGui:SetAttribute("Key", input.KeyCode.Name)
		end
	end)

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
-- the old static preview card was replaced by the lab ceremony (ClientModules.StarterCeremony)
local Ceremony = require(script.Parent.StarterCeremony)
function HUD.starterPick(sid: string)
	if Ceremony.isOpen or dialogOpen or not Characters.List[sid] then
		return
	end
	Ceremony.onOpen = function()
		HUD.setVisible(false)
		closeMenu()
	end
	Ceremony.onClose = function()
		HUD.setVisible(true)
	end
	task.spawn(Ceremony.open, sid)
end

HUD.closeMenu = closeMenu
return HUD
