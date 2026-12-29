-- Race HUD and presentation overlays. This module only reads simulation state.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local HudView = {}
HudView.__index = HudView

local COLORS = {
	Ink = Color3.fromRGB(25, 30, 48),
	Panel = Color3.fromRGB(24, 29, 47),
	White = Color3.fromRGB(250, 250, 255),
	Muted = Color3.fromRGB(170, 181, 207),
	Pink = Color3.fromRGB(255, 92, 122),
	Yellow = Color3.fromRGB(255, 209, 92),
	Green = Color3.fromRGB(113, 231, 170),
}

local ITEM_INFO = {
	mushroom = { "🍄", "MUSHROOM", Color3.fromRGB(246, 89, 111) },
	shell = { "🐚", "SHELL", Color3.fromRGB(91, 202, 255) },
	banana = { "🍌", "BANANA", Color3.fromRGB(255, 205, 62) },
}

local function make(className, properties, parent)
	local object = Instance.new(className)
	for key, value in pairs(properties) do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function rounded(object, radius)
	make("UICorner", { CornerRadius = UDim.new(0, radius or 14) }, object)
end

local function label(parent, name, text, size, position, font, textSize, color)
	return make("TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = color or COLORS.White,
		TextSize = textSize,
		Font = font or Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = size,
		Position = position,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, parent)
end

local function colorFromConfig(config, key, fallback)
	local values = config and config.Colors and config.Colors[key]
	if type(values) == "table" and #values >= 3 then
		return Color3.fromRGB(values[1], values[2], values[3])
	end
	return fallback
end

local function clockText(seconds)
	seconds = math.max(0, seconds or 0)
	local minutes = math.floor(seconds / 60)
	local wholeSeconds = math.floor(seconds % 60)
	local hundredths = math.floor((seconds % 1) * 100)
	return string.format("%02d:%02d.%02d", minutes, wholeSeconds, hundredths)
end

function HudView.new(config)
	local self = setmetatable({ Config = config or {}, Paused = false, LastState = nil }, HudView)
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = make("ScreenGui", {
		Name = "KartRaceHud",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 10,
	}, playerGui)
	self.Gui = gui
	self.Accent = colorFromConfig(self.Config, "Kart", COLORS.Pink)

	-- Speedometer
	local speedPanel = make("Frame", {
		Name = "Speedometer",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 24, 1, -24),
		Size = UDim2.fromOffset(190, 112),
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = 0.08,
	}, gui)
	rounded(speedPanel, 18)
	make("UIStroke", { Color = self.Accent, Transparency = 0.18, Thickness = 2 }, speedPanel)
	label(
		speedPanel,
		"SpeedCaption",
		"SPEED",
		UDim2.new(1, -28, 0, 22),
		UDim2.fromOffset(16, 11),
		nil,
		12,
		COLORS.Muted
	)
	self.Speed =
		label(speedPanel, "Speed", "0", UDim2.new(0, 120, 0, 60), UDim2.fromOffset(14, 31), Enum.Font.GothamBlack, 48)
	self.SpeedUnit =
		label(speedPanel, "Unit", "KM/H", UDim2.fromOffset(52, 24), UDim2.new(1, -64, 1, -33), nil, 12, COLORS.Muted)
	self.Boost = make("Frame", {
		Name = "BoostBar",
		Position = UDim2.fromOffset(16, 94),
		Size = UDim2.new(1, -32, 0, 5),
		BackgroundColor3 = Color3.fromRGB(58, 66, 88),
		BorderSizePixel = 0,
	}, speedPanel)
	rounded(self.Boost, 3)
	self.BoostFill = make(
		"Frame",
		{ Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = COLORS.Yellow, BorderSizePixel = 0 },
		self.Boost
	)
	rounded(self.BoostFill, 3)

	-- Position and lap
	local racePanel = make("Frame", {
		Name = "RaceInfo",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 20),
		Size = UDim2.fromOffset(230, 80),
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = 0.08,
	}, gui)
	rounded(racePanel, 18)
	label(
		racePanel,
		"PositionCaption",
		"POSITION",
		UDim2.fromOffset(94, 20),
		UDim2.fromOffset(18, 10),
		nil,
		11,
		COLORS.Muted
	)
	label(racePanel, "LapCaption", "LAP", UDim2.fromOffset(55, 20), UDim2.new(1, -78, 0, 10), nil, 11, COLORS.Muted)
	self.Position = label(
		racePanel,
		"Position",
		"1st",
		UDim2.fromOffset(100, 42),
		UDim2.fromOffset(16, 29),
		Enum.Font.GothamBlack,
		32,
		self.Accent
	)
	self.Lap =
		label(racePanel, "Lap", "1 / 3", UDim2.fromOffset(90, 42), UDim2.new(1, -78, 0, 29), Enum.Font.GothamBold, 24)

	-- Held item
	local itemPanel = make("Frame", {
		Name = "ItemSlot",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 22),
		Size = UDim2.fromOffset(116, 112),
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = 0.08,
	}, gui)
	rounded(itemPanel, 18)
	label(itemPanel, "ItemCaption", "ITEM", UDim2.new(1, -20, 0, 20), UDim2.fromOffset(12, 9), nil, 11, COLORS.Muted)
	self.ItemIcon = label(
		itemPanel,
		"ItemIcon",
		"?",
		UDim2.new(1, 0, 0, 48),
		UDim2.fromOffset(0, 27),
		Enum.Font.GothamBlack,
		34,
		COLORS.Yellow
	)
	self.ItemIcon.TextXAlignment = Enum.TextXAlignment.Center
	self.ItemName =
		label(itemPanel, "ItemName", "EMPTY", UDim2.new(1, -12, 0, 20), UDim2.new(0, 6, 1, -25), nil, 10, COLORS.Muted)
	self.ItemName.TextXAlignment = Enum.TextXAlignment.Center

	self.Timer = label(
		gui,
		"RaceTimer",
		"00:00.00",
		UDim2.fromOffset(112, 24),
		UDim2.new(0, 25, 0, 22),
		Enum.Font.GothamBold,
		14,
		COLORS.White
	)
	self.Timer.TextXAlignment = Enum.TextXAlignment.Left

	-- Pause button and modal
	self.PauseButton = make("TextButton", {
		Name = "PauseButton",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -154, 0, 22),
		Size = UDim2.fromOffset(48, 44),
		Text = "Ⅱ",
		TextSize = 20,
		Font = Enum.Font.GothamBlack,
		TextColor3 = COLORS.White,
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = 0.08,
		AutoButtonColor = true,
	}, gui)
	rounded(self.PauseButton, 14)
	self.PauseOverlay = self:_makeOverlay("PAUSED", "Take a breather", "RESUME")
	self.PauseOverlay.Root.Visible = false
	self.PauseButton.Activated:Connect(function()
		self:_setPaused(not self.Paused)
	end)
	self.PauseOverlay.Action.Activated:Connect(function()
		self:_setPaused(false)
	end)

	-- Results card
	self.ResultsOverlay = self:_makeOverlay("RACE OVER", "", "RACE AGAIN")
	self.ResultsOverlay.Root.Visible = false
	self.ResultsOverlay.Action.Text = "RACE COMPLETE"
	self.ResultsOverlay.Action.Active = false
	self.ResultsOverlay.Action.AutoButtonColor = false

	self.InputConnection = UserInputService.InputBegan:Connect(function(input, consumed)
		if not consumed and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonStart) then
			if not self.ResultsOverlay.Root.Visible then
				self:_setPaused(not self.Paused)
			end
		end
	end)
	return self
end

function HudView:_makeOverlay(title, subtitle, actionText)
	local root = make("Frame", {
		Name = title:gsub("%s", "") .. "Overlay",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(8, 11, 20),
		BackgroundTransparency = 0.3,
		Visible = true,
	}, self.Gui)
	local card = make("Frame", {
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(360, 220),
		BackgroundColor3 = COLORS.Panel,
	}, root)
	rounded(card, 22)
	make("UIStroke", { Color = self.Accent, Transparency = 0.15, Thickness = 2 }, card)
	local heading = label(
		card,
		"Title",
		title,
		UDim2.new(1, -36, 0, 50),
		UDim2.fromOffset(18, 28),
		Enum.Font.GothamBlack,
		31,
		self.Accent
	)
	heading.TextXAlignment = Enum.TextXAlignment.Center
	local sub = label(
		card,
		"Subtitle",
		subtitle,
		UDim2.new(1, -40, 0, 32),
		UDim2.fromOffset(20, 83),
		Enum.Font.GothamMedium,
		16,
		COLORS.Muted
	)
	sub.TextXAlignment = Enum.TextXAlignment.Center
	local action = make("TextButton", {
		Name = "Action",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, -70),
		Size = UDim2.fromOffset(190, 48),
		Text = actionText,
		TextSize = 15,
		Font = Enum.Font.GothamBold,
		TextColor3 = COLORS.Ink,
		BackgroundColor3 = COLORS.Yellow,
		AutoButtonColor = true,
	}, card)
	rounded(action, 14)
	return { Root = root, Subtitle = sub, Action = action }
end

function HudView:_setPaused(paused)
	self.Paused = paused
	self.PauseOverlay.Root.Visible = paused
	self.PauseButton.Text = paused and "▶" or "Ⅱ"
end

local function ordinal(number)
	local suffix = "th"
	if number % 100 < 11 or number % 100 > 13 then
		local last = number % 10
		if last == 1 then
			suffix = "st"
		elseif last == 2 then
			suffix = "nd"
		elseif last == 3 then
			suffix = "rd"
		end
	end
	return tostring(number) .. suffix
end

function HudView:update(state)
	if type(state) ~= "table" or not state.player then
		return
	end
	self.LastState = state
	local player = state.player
	self.Speed.Text = tostring(math.floor((player.speed or 0) * 5 + 0.5))
	local maxSpeed = (state.config and state.config.maxSpeed) or 34
	local boostRatio = maxSpeed > 0 and math.clamp((player.boostRemaining or 0) / 1.1, 0, 1) or 0
	self.BoostFill.Size = UDim2.fromScale(boostRatio, 1)
	self.Lap.Text = string.format(
		"%d / %d",
		math.min((player.lap or 0) + 1, state.config.lapsToWin or 3),
		state.config.lapsToWin or 3
	)
	self.Timer.Text = clockText(state.elapsed)

	local place = state.result and state.result.place
	if not place then
		local racers = { player }
		for _, rival in ipairs(state.rivals or {}) do
			table.insert(racers, rival)
		end
		table.sort(racers, function(a, b)
			if a.lap ~= b.lap then
				return a.lap > b.lap
			end
			if a.nextCheckpoint ~= b.nextCheckpoint then
				return a.nextCheckpoint > b.nextCheckpoint
			end
			return a.id == "player"
		end)
		for index, racer in ipairs(racers) do
			if racer == player then
				place = index
				break
			end
		end
	end
	self.Position.Text = ordinal(place or 1)

	local item = ITEM_INFO[player.item]
	self.ItemIcon.Text = item and item[1] or "?"
	self.ItemName.Text = item and item[2] or "EMPTY"
	self.ItemIcon.TextColor3 = item and item[3] or COLORS.Muted

	if state.phase == "results" then
		self.Paused = false
		self.PauseOverlay.Root.Visible = false
		self.PauseButton.Visible = false
		self.ResultsOverlay.Root.Visible = true
		local won = state.result and state.result.playerWon
		self.ResultsOverlay.Root.Card.Title.Text = won and "1ST PLACE!" or (ordinal(place or 1) .. " PLACE")
		self.ResultsOverlay.Subtitle.Text = "FINISH TIME  "
			.. clockText(state.result and state.result.time or state.elapsed)
	elseif state.phase == "dead" then
		self.PauseOverlay.Root.Visible = false
		self.ResultsOverlay.Root.Visible = true
		self.ResultsOverlay.Root.Card.Title.Text = "WIPEOUT!"
		self.ResultsOverlay.Subtitle.Text = "Back on the track in a moment…"
	else
		self.ResultsOverlay.Root.Visible = false
		self.PauseButton.Visible = true
	end
end

function HudView:Destroy()
	if self.InputConnection then
		self.InputConnection:Disconnect()
	end
	if self.Gui then
		self.Gui:Destroy()
	end
end

return HudView
