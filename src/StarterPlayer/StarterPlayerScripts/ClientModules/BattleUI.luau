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
local function makePanel(side: number, parent: Instance)
	local isMe = side == 1 or side == 3
	local pos = (side == 1 and UDim2.new(1, -24, 1, -200)) or (side == 3 and UDim2.new(1, -24, 1, -316)) or (side == 4 and UDim2.fromOffset(24, 176)) or UDim2.fromOffset(24, 70)
	local f = UI.new("Frame", { BackgroundColor3 = T.bg, BackgroundTransparency = 0.1, Size = UDim2.fromOffset(360, side == 1 and 108 or 96),
		AnchorPoint = isMe and Vector2.new(1, 1) or Vector2.new(0, 0),
		Position = pos, Parent = parent },
		{ UI.corner(14), UI.stroke(isMe and T.accent2 or T.bad, 3, 0.25), UI.padding(10) })
	local name = UI.new("TextLabel", { Font = T.title, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -80, 0, 26), Parent = f })
	local lvl = UI.new("TextLabel", { Font = T.title, TextScaled = true, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(76, 24), Position = UDim2.new(1, -76, 0, 0), Parent = f })
	local chips = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 28), Parent = f },
		{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }) })
	local tag = UI.new("TextLabel", { Font = T.title, TextScaled = true, TextColor3 = T.accent, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(170, 18), Position = UDim2.new(1, -170, 0, 28), Parent = f })
	local hpBar, setHp = UI.bar({ Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 52) })
	hpBar.Parent = f
	UI.new("TextLabel", { Text = "HP", Font = T.title, TextSize = 12, TextColor3 = T.accent, Size = UDim2.fromOffset(22, 14), Position = UDim2.fromOffset(2, 52), ZIndex = 3, Parent = f })
	local enBar, setEn = UI.bar({ Size = UDim2.new(1, 0, 0, 8), Position = UDim2.fromOffset(0, 70) }, Color3.fromRGB(110, 200, 255))
	enBar.Parent = f
	local hpText = UI.new("TextLabel", { TextSize = 15, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 80), Visible = side == 1, Parent = f })
	local pips = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.fromOffset(0, 80), Visible = not isMe, Parent = f },
		{ UI.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4) }) })
	local p = { frame = f, name = name, lvl = lvl, chips = chips, tag = tag, setHp = setHp, setEn = setEn, hpText = hpText, pips = pips, maxHp = 1 }
	local portrait: GuiObject? = nil
	local portraitId: string? = nil
	function p.fill(v: any, s: any)
		if not v then
			return
		end
		if v.id ~= portraitId then
			portraitId = v.id
			if portrait then
				portrait:Destroy()
			end
			-- 3D portrait sits just outside the panel (left of mine, right of the foe's)
			portrait = UI.portrait(v.id, {
				Size = UDim2.fromOffset(84, 84),
				AnchorPoint = isMe and Vector2.new(1, 0.5) or Vector2.new(0, 0.5),
				Position = isMe and UDim2.new(0, -18, 0.5, 0) or UDim2.new(1, 18, 0.5, 0),
				Parent = f,
			})
			UI.stroke(isMe and T.accent2 or T.bad, 3, 0.25).Parent = portrait
		end
		name.Text = (side == 3 and s and s.allyName) and (v.name .. "  ·  " .. s.allyName) or v.name
		lvl.Text = "Lv " .. v.level
		for _, c in chips:GetChildren() do
			if c:IsA("TextLabel") then
				c:Destroy()
			end
		end
		for _, t in v.types do
			UI.typeChip(t, TypeChart.color(t), { Size = UDim2.fromOffset(98, 20), Parent = chips })
		end
		tag.Text = (v.formName and ("⚡ " .. v.formName .. (v.formTurns < 90 and (" (" .. v.formTurns .. ")") or "")))
			or ""
		p.maxHp = v.maxHp
		p.hp(v.hp, v.maxHp, false)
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
					UI.new("Frame", { BackgroundColor3 = i <= left and T.bad or T.panel2, Size = UDim2.fromOffset(12, 12), Parent = pips }, { UI.corner(6) })
				end
			end
		end
	end
	function p.hp(hp: number, maxHp: number, animate: boolean)
		p.maxHp = maxHp
		setHp(hp / maxHp, animate)
		hpText.Text = hp .. " / " .. maxHp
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

local function clearMenu()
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

local function grid(cols: number)
	return UI.new("UIGridLayout", { CellSize = UDim2.new(1 / cols, -8, 0, 56), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = menuFrame })
end

function showMoves()
	clearMenu()
	grid(2)
	for i, mv in state.me.moves do
		local enough = state.me.energy >= mv.energy
		local label = TypeChart.icon(mv.type) .. " " .. mv.name .. "\n" .. string.upper(mv.type) .. "  ·  " .. (mv.power > 0 and ("PWR " .. mv.power) or "STATUS") .. (mv.energy > 0 and ("  ·  " .. mv.energy .. "⚡") or "")
		local b = UI.button(label, TypeChart.color(mv.type), { LayoutOrder = i, Parent = menuFrame }, function()
			if enough then
				if state.duo and state.foe and state.foe2 and state.foe.hp > 0 and state.foe2.hp > 0 and mv.power > 0 then
					clearMenu()
					grid(2)
					for i, tgt in { { side = 2, v = state.foe }, { side = 4, v = state.foe2 } } do
						UI.button("Attack\n" .. tgt.v.name, T.bad, { LayoutOrder = i, Parent = menuFrame }, function()
							send({ kind = "move", move = mv.id, target = tgt.side })
						end)
					end
					UI.button("Back", T.panel2, { LayoutOrder = 9, Parent = menuFrame }, function()
						showMoves()
					end)
					msgLabel.Text = "Which foe should " .. state.me.name .. " attack?"
				else
					local target = (state.duo and state.foe and state.foe.hp <= 0) and 4 or 2
					send({ kind = "move", move = mv.id, target = target })
				end
			else
				msgLabel.Text = "Not enough energy! Energy refills +20 each turn."
			end
		end)
		b.TextScaled = true
		if not enough then
			b.BackgroundTransparency = 0.6
		end
		-- effectiveness hint
		if mv.power > 0 and state.foe then
			local eff = TypeChart.multiplier(mv.type, state.foe.types)
			if eff ~= 1 then
				UI.new("TextLabel", { Text = eff > 1 and "▲" or (eff == 0 and "✖" or "▼"), TextScaled = true, Font = T.title,
					TextColor3 = eff > 1 and T.good or T.bad, TextStrokeTransparency = 0, Size = UDim2.fromOffset(22, 22), Position = UDim2.new(1, -24, 0, 2), Parent = b })
			end
		end
	end
	UI.button("Back", T.panel2, { LayoutOrder = 9, Parent = menuFrame }, function()
		showMenu()
	end)
	msgLabel.Text = "Choose a move. ▲ = super effective, ▼ = resisted."
end

local function showTeam(forced: boolean)
	clearMenu()
	grid(2)
	for _, m in state.team do
		local usable = m.hp > 0 and not m.active
		local b = UI.button(m.name .. "  Lv" .. m.level .. "\n" .. m.hp .. "/" .. m.maxHp .. " HP" .. (m.active and "  (in battle)" or ""),
			m.hp > 0 and TypeChart.color(m.types[1]) or T.panel2, { LayoutOrder = m.index, Parent = menuFrame }, function()
				if usable then
					send({ kind = "switch", index = m.index })
				end
			end)
		if not usable then
			b.BackgroundTransparency = 0.6
		end
	end
	if not forced then
		UI.button("Back", T.panel2, { LayoutOrder = 9, Parent = menuFrame }, function()
			showMenu()
		end)
		msgLabel.Text = "Switching uses your turn."
	else
		msgLabel.Text = "Choose who to send out next!"
	end
end

local function showBag()
	clearMenu()
	grid(2)
	UI.button("Potion  x" .. state.items.Potion .. "\nHeal 50% HP", T.good, { LayoutOrder = 1, Parent = menuFrame }, function()
		if state.items.Potion > 0 and state.me.hp < state.me.maxHp then
			send({ kind = "item", item = "Potion" })
		end
	end)
	if state.kind == "wild" then
		UI.button("Aniball  x" .. state.items.RecruitScroll .. "\nBest at low HP", T.accent, { LayoutOrder = 2, Parent = menuFrame }, function()
			if state.items.RecruitScroll > 0 then
				send({ kind = "item", item = "RecruitScroll" })
			else
				msgLabel.Text = "You have no Aniballs!"
			end
		end)
	end
	UI.button("Back", T.panel2, { LayoutOrder = 9, Parent = menuFrame }, function()
		showMenu()
	end)
	msgLabel.Text = "Using an item uses your turn."
end

showMenu = function()
	clearMenu()
	if state.mustSwitch then
		showTeam(true)
		return
	end
	grid(2)
	UI.button("FIGHT", T.bad, { LayoutOrder = 1, Parent = menuFrame }, showMoves)
	UI.button("TEAM", T.good, { LayoutOrder = 3, Parent = menuFrame }, function()
		showTeam(false)
	end)
	UI.button("BAG", T.accent, { LayoutOrder = 4, Parent = menuFrame }, showBag)
	local rb = UI.button("RUN", T.accent2, { LayoutOrder = 5, Parent = menuFrame }, function()
		if state.kind == "wild" then
			send({ kind = "run" })
		else
			msgLabel.Text = "You can't run from this battle!"
		end
	end)
	if state.kind ~= "wild" then
		rb.BackgroundTransparency = 0.55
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
		say("You won the battle!", 1.2)
	elseif result == "lose" then
		say("You were defeated...", 1.2)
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
		task.wait(0.35)
		if ev.miss then
			VFX.miss(a, d)
			say("But it missed!")
		elseif ev.dmg then
			local big = (ev.eff and ev.eff > 1) or ev.crit or (Moves[ev.move] and Moves[ev.move].power >= 90)
			VFX.move(ev.vfx, a, d, ev.color, big, Moves[ev.move] and Moves[ev.move].anim)
			if panels[dSide] then
				panels[dSide].hp(ev.targetHp, ev.targetMax, true)
			end
			if ev.eff == 0 then
				say("It had no effect...")
			else
				VFX.damageNumber(d, tostring(ev.dmg), ev.crit and T.accent or (ev.eff > 1 and Color3.fromRGB(255, 120, 80) or Color3.new(1, 1, 1)))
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
			VFX.move(ev.vfx, a, d, ev.color, false, Moves[ev.move] and Moves[ev.move].anim)
		end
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
		VFX.faint(r)
		-- trainer calls the defeated character back into its Aniball
		local tr = trainerOf(ev.side)
		if tr and r then
			VFX.recall(r, tr)
		end
		task.wait(0.5)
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
		VFX.recruit(thrower, rigs[2], ev.shakes, ev.success)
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
	if data.kind ~= "wild" then
		local vs = UI.new("TextLabel", { Text = (data.kind == "boss" and "BOSS BATTLE\n" or "") .. (data.npcName or ""), Font = T.title, TextScaled = true,
			TextColor3 = data.kind == "boss" and T.bad or T.accent, TextStrokeTransparency = 0, Size = UDim2.fromScale(0.6, 0.2), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 42, Parent = gui })
		task.delay(1.1, function()
			vs:Destroy()
		end)
	end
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
	local msgBox = UI.new("Frame", { BackgroundColor3 = T.bg, BackgroundTransparency = 0.05, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 24, 1, -24),
		Size = UDim2.new(0.5, -36, 0, 150), Parent = gui }, { UI.corner(16), UI.stroke(T.accent, 3, 0.2), UI.padding(16) })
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
