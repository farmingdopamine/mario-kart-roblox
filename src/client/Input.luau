-- Cross-platform controls for the local player.
-- GetState() returns normalized driving controls and one-frame action flags.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Input = {}
Input.__index = Input

local function pressed(input, keyCode)
	return input.KeyCode == keyCode
end

function Input.new(playerGui)
	local self = setmetatable({}, Input)
	self.PlayerGui = playerGui or Players.LocalPlayer:WaitForChild("PlayerGui")
	self.Connections = {}
	self.Keys = {}
	self.GamepadSteer = 0
	self.GamepadThrottle = 0
	self.GamepadBrake = 0
	self.DriftHeld = false
	self.TouchHeld = { Left = false, Right = false, Throttle = false, Brake = false, Drift = false }
	self.PendingItem = false
	self.PendingPause = false
	self.Enabled = true
	self:_connect()
	if UserInputService.TouchEnabled then
		self:_createTouchControls()
	end
	return self
end

function Input:_connect()
	table.insert(
		self.Connections,
		UserInputService.InputBegan:Connect(function(input, consumed)
			if consumed or not self.Enabled then
				return
			end
			local key = input.KeyCode
			if key ~= Enum.KeyCode.ButtonR2 and key ~= Enum.KeyCode.ButtonL2 then
				self.Keys[key] = true
			end
			if
				pressed(input, Enum.KeyCode.Space)
				or pressed(input, Enum.KeyCode.ButtonB)
				or pressed(input, Enum.KeyCode.ButtonX)
			then
				self.PendingItem = true
			elseif pressed(input, Enum.KeyCode.Escape) or pressed(input, Enum.KeyCode.ButtonStart) then
				self.PendingPause = true
			end
		end)
	)
	table.insert(
		self.Connections,
		UserInputService.InputEnded:Connect(function(input)
			self.Keys[input.KeyCode] = nil
		end)
	)
	table.insert(
		self.Connections,
		UserInputService.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Gamepad1 and input.KeyCode == Enum.KeyCode.Thumbstick1 then
				self.GamepadSteer = math.abs(input.Position.X) < 0.12 and 0 or math.clamp(input.Position.X, -1, 1)
			elseif input.UserInputType == Enum.UserInputType.Gamepad1 and input.KeyCode == Enum.KeyCode.ButtonR2 then
				self.GamepadThrottle = math.clamp(input.Position.Z, 0, 1)
			elseif input.UserInputType == Enum.UserInputType.Gamepad1 and input.KeyCode == Enum.KeyCode.ButtonL2 then
				self.GamepadBrake = math.clamp(input.Position.Z, 0, 1)
			end
		end)
	)
end

function Input:_createTouchControls()
	local gui = Instance.new("ScreenGui")
	gui.Name = "KartTouchControls"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20
	gui.Parent = self.PlayerGui
	self.TouchGui = gui

	local function button(name, label, position, size, key)
		local b = Instance.new("TextButton")
		b.Name = name
		b.Text = label
		b.TextScaled = true
		b.Font = Enum.Font.GothamBold
		b.TextColor3 = Color3.new(1, 1, 1)
		b.BackgroundColor3 = Color3.fromRGB(31, 38, 58)
		b.BackgroundTransparency = 0.2
		b.Size = size
		b.Position = position
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.AutoButtonColor = true
		b.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = b
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Transparency = 0.45
		stroke.Color = Color3.fromRGB(220, 230, 255)
		stroke.Parent = b
		b.InputBegan:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				self.TouchHeld[key] = true
			end
		end)
		b.InputEnded:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				self.TouchHeld[key] = false
			end
		end)
		return b
	end

	button("SteerLeft", "◀", UDim2.new(0, 76, 1, -105), UDim2.fromOffset(62, 62), "Left")
	button("SteerRight", "▶", UDim2.new(0, 146, 1, -105), UDim2.fromOffset(62, 62), "Right")
	button("Brake", "BRAKE", UDim2.new(1, -200, 1, -72), UDim2.fromOffset(82, 58), "Brake")
	button("Throttle", "GO", UDim2.new(1, -95, 1, -104), UDim2.fromOffset(82, 82), "Throttle")
	button("Drift", "DRIFT", UDim2.new(1, -198, 1, -155), UDim2.fromOffset(72, 52), "Drift")
	local item = button("Item", "ITEM", UDim2.new(1, -87, 1, -207), UDim2.fromOffset(66, 56), "Item")
	item.Activated:Connect(function()
		self.PendingItem = true
	end)
	local pause = button("Pause", "Ⅱ", UDim2.new(1, -48, 0, 44), UDim2.fromOffset(44, 44), "Pause")
	pause.Activated:Connect(function()
		self.PendingPause = true
	end)
end

function Input:GetState()
	local throttle = (self.Keys[Enum.KeyCode.W] or self.Keys[Enum.KeyCode.Up] or self.TouchHeld.Throttle) and 1
		or self.GamepadThrottle
	local brake = (self.Keys[Enum.KeyCode.S] or self.Keys[Enum.KeyCode.Down] or self.TouchHeld.Brake) and 1
		or self.GamepadBrake
	local steer = (self.Keys[Enum.KeyCode.D] or self.Keys[Enum.KeyCode.Right] or self.TouchHeld.Right) and 1 or 0
	if self.Keys[Enum.KeyCode.A] or self.Keys[Enum.KeyCode.Left] or self.TouchHeld.Left then
		steer -= 1
	end
	if steer == 0 then
		steer = self.GamepadSteer
	end
	local state = {
		Throttle = throttle,
		Brake = brake,
		Steer = math.clamp(steer, -1, 1),
		Drift = self.Keys[Enum.KeyCode.LeftShift]
			or self.Keys[Enum.KeyCode.RightShift]
			or self.Keys[Enum.KeyCode.ButtonA]
			or self.TouchHeld.Drift
			or false,
		UseItem = self.PendingItem,
		Pause = self.PendingPause,
	}
	self.PendingItem = false
	self.PendingPause = false
	return state
end

function Input:SetEnabled(enabled)
	self.Enabled = enabled == true
	if not self.Enabled then
		table.clear(self.Keys)
		for key in pairs(self.TouchHeld) do
			self.TouchHeld[key] = false
		end
		self.GamepadSteer, self.GamepadThrottle, self.GamepadBrake = 0, 0, 0
		self.PendingItem, self.PendingPause = false, false
	end
end

function Input:Destroy()
	for _, connection in ipairs(self.Connections) do
		connection:Disconnect()
	end
	self.Connections = {}
	if self.TouchGui then
		self.TouchGui:Destroy()
		self.TouchGui = nil
	end
end

return Input
