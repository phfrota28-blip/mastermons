-- "X wants to learn Y!" window: shown when a character with 4 moves gets a new one.
-- The player picks a move to forget, or gives up on the new move. Used in battle (BattleUI) and outside it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local M = ReplicatedStorage.Mastermons
local TypeChart = require(M.Data.TypeChart)
local Net = require(M.Shared.Net)
local Sound = require(M.Shared.Sound)
local UI = require(script.Parent.UIKit)

local T = UI.Theme
local LearnUI = {}
LearnUI.busy = false

local function moveLabel(mv: any): string
	return TypeChart.icon(mv.type) .. " " .. mv.name .. "\n" .. string.upper(mv.type) .. "  ·  " .. (mv.power > 0 and ("PWR " .. mv.power) or "STATUS")
		.. (mv.energy > 0 and ("  ·  " .. mv.energy .. "⚡") or "")
end

-- Shows the window and waits for the answer. Sends it to the server and returns the replaced slot (nil = gave up).
function LearnUI.ask(prompt: any): number?
	while LearnUI.busy do
		task.wait(0.1)
	end
	LearnUI.busy = true
	local gui = UI.screen("LearnMove", 40)
	local dim = UI.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })
	UI.tween(dim, 0.25, { BackgroundTransparency = 0.45 })
	local panel = UI.new("Frame", { BackgroundColor3 = T.bg, BackgroundTransparency = 0.03, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(600, 470), Parent = gui }, { UI.corner(18), UI.stroke(T.accent, 3, 0.15), UI.padding(18),
		UI.new("UISizeConstraint", { MaxSize = Vector2.new(600, 440) }) })
	panel.Size = UDim2.new(0.92, 0, 0, 440)

	-- portrait + title
	if prompt.charId then
		local pic = UI.portrait(prompt.charId, { Size = UDim2.fromOffset(64, 64), Parent = panel })
		UI.stroke(T.accent, 2, 0.3).Parent = pic
	end
	local title = UI.new("TextLabel", { Text = prompt.name .. " wants to learn " .. prompt.move.name .. "!", Font = T.title, TextScaled = true, TextColor3 = T.accent,
		TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, -78, 0, 34), Position = UDim2.fromOffset(78, 0), Parent = panel })
	local sub = UI.new("TextLabel", { Text = "", TextWrapped = true, TextSize = 18, TextColor3 = T.muted, TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -78, 0, 42), Position = UDim2.fromOffset(78, 36), Parent = panel })

	-- the new move
	UI.new("TextLabel", { Text = "NEW MOVE", Font = T.title, TextSize = 16, TextColor3 = T.good, TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 84), Parent = panel })
	local newCard = UI.new("TextLabel", { Text = moveLabel(prompt.move), Font = T.title, TextScaled = true, BackgroundTransparency = 0,
		BackgroundColor3 = TypeChart.color(prompt.move.type), Size = UDim2.new(1, 0, 0, 58), Position = UDim2.fromOffset(0, 104), Parent = panel },
		{ UI.corner(12), UI.stroke(T.good, 3, 0), UI.new("UITextSizeConstraint", { MaxTextSize = 24 }), UI.padding(6) })
	_ = newCard

	local forgetLabel = UI.new("TextLabel", { Text = "FORGET ONE OF THESE", Font = T.title, TextSize = 16, TextColor3 = T.bad, TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 172), Parent = panel })
	local grid = UI.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 128), Position = UDim2.fromOffset(0, 194), Parent = panel },
		{ UI.new("UIGridLayout", { CellSize = UDim2.new(0.5, -5, 0, 58), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder }) })
	local bottom = UI.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 50), Parent = panel })

	local done = Instance.new("BindableEvent")
	local answered = false
	local result: number? = nil
	local function finish(slot: number?)
		if answered then
			return
		end
		answered = true
		result = slot
		done:Fire()
	end

	local showChoices
	local function clear(f: Instance)
		for _, c in f:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
	end
	local function confirm(text: string, yesText: string, onYes: () -> ())
		sub.Text = text
		clear(bottom)
		UI.button(yesText, T.good, { Size = UDim2.new(0.5, -5, 1, 0), Parent = bottom }, onYes)
		UI.button("Back", T.panel2, { Size = UDim2.new(0.5, -5, 1, 0), Position = UDim2.new(0.5, 5, 0, 0), Parent = bottom }, showChoices)
	end

	showChoices = function()
		sub.Text = "But " .. prompt.name .. " already knows 4 moves. Choose a move to forget, or keep the old ones."
		forgetLabel.Visible = true
		clear(grid)
		clear(bottom)
		for i, mv in prompt.moves do
			local b = UI.button(moveLabel(mv), TypeChart.color(mv.type), { LayoutOrder = i, Parent = grid }, function()
				if answered then
					return
				end
				-- highlight the move picked to be forgotten
				for _, o in grid:GetChildren() do
					if o:IsA("GuiButton") then
						o.BackgroundTransparency = (o.LayoutOrder == i) and 0 or 0.55
					end
				end
				confirm("Forget " .. mv.name .. " and learn " .. prompt.move.name .. "?", "Forget " .. mv.name, function()
					finish(i)
				end)
			end)
			b.TextScaled = true
		end
		UI.button("Don't learn " .. prompt.move.name, T.panel2, { Size = UDim2.new(1, 0, 1, 0), Parent = bottom }, function()
			confirm("Give up on learning " .. prompt.move.name .. "? " .. prompt.name .. " keeps its 4 moves.", "Give up", function()
				finish(nil)
			end)
		end)
	end
	showChoices()
	Sound.sfx("levelUp")

	if not answered then
		done.Event:Wait()
	end
	done:Destroy()
	Net.event("LearnMove"):FireServer(prompt.token, result)
	gui:Destroy()
	LearnUI.busy = false
	return result
end

-- Text for the battle log / notifications after the choice
function LearnUI.resultText(prompt: any, slot: number?): string
	if slot then
		return "1, 2 and... Poof! " .. prompt.name .. " forgot " .. prompt.moves[slot].name .. " and learned " .. prompt.move.name .. "!"
	end
	return prompt.name .. " did not learn " .. prompt.move.name .. "."
end

-- Prompts sent outside battle (fishing, Training Scroll): shown one after another, never over a battle
function LearnUI.init(inBattle: () -> boolean, notify: ((string) -> ())?)
	local queue = {}
	local running = false
	Net.event("LearnMove").OnClientEvent:Connect(function(prompt)
		table.insert(queue, prompt)
		if running then
			return
		end
		running = true
		task.spawn(function()
			while #queue > 0 do
				while inBattle() do
					task.wait(0.5)
				end
				local pr = table.remove(queue, 1)
				local ok, slot = pcall(LearnUI.ask, pr)
				if not ok then
					warn("[LearnMove]", slot)
					LearnUI.busy = false
				elseif notify then
					notify(LearnUI.resultText(pr, slot))
				end
			end
			running = false
		end)
	end)
end

return LearnUI
