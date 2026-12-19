-- Services
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")
local Camera = workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

-- Configuration with MORE customization
local Config = {
	ESP = {
		Enabled = true,
		BoxEnabled = true,
		BoxThickness = 1,
		BoxColor = Color3.new(1, 0, 0),
		HealthEnabled = true,
		HealthColor = Color3.new(0, 1, 0),
		DistanceEnabled = true,
		DistanceColor = Color3.new(1, 1, 1),
		SnaplineEnabled = true,
		SnaplineColor = Color3.new(1, 0, 0),
		SnaplinePosition = "Bottom", -- "Bottom", "Center", "Top"
		RainbowEnabled = false,
		MaxDistance = 500, -- Only show ESP within this distance
	},
	Aimbot = {
		Enabled = false,
		FOV = 70,
		MaxDistance = 200,
		ShowFOV = false,
		FOVColor = Color3.new(1, 1, 1),
		TargetPart = "Head", -- "Head", "HumanoidRootPart", "Torso"
		Smoothing = 0.1, -- Lower = faster/stronger (0.01 to 1)
		Prediction = 0.165, -- Predict movement (0 to 0.5)
		TargetPriority = "Distance", -- "Distance", "FOV", "Health"
		VisibleCheck = true, -- Only target visible players
	}
}

local ESP_Cache = {}
local RainbowHue = 0
local FOVOffset = Vector2.new(0, 0)
local IsDraggingFOV = false
local IsMoveModeEnabled = false

-- Helper: World to Screen
local function toScreen(position)
	local success, result = pcall(function()
		return Camera:WorldToScreenPoint(position)
	end)
	if success and result then
		return Vector2.new(result.X, result.Y), result.Z > 0
	end
	return Vector2.new(0, 0), false
end

local function getScreenCenter()
	return Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
end

local function CreateESPObjects(player)
	if player == LocalPlayer then return end
	ESP_Cache[player] = {
		Box = Drawing.new("Square"),
		HealthBar = Drawing.new("Square"),
		Distance = Drawing.new("Text"),
		Snapline = Drawing.new("Line")
	}
	local o = ESP_Cache[player]
	o.Box.Thickness = Config.ESP.BoxThickness
	o.Box.Filled = false
	o.HealthBar.Thickness = 1
	o.HealthBar.Filled = true
	o.Distance.Size = 13
	o.Distance.Center = true
	o.Snapline.Thickness = 1
end

-- FIXED ESP: Uses character bounding box for perfect tracking
local function UpdateESP()
	for player, objects in pairs(ESP_Cache) do
		if not Config.ESP.Enabled or not player.Character then
			for _, obj in pairs(objects) do obj.Visible = false end
			continue
		end

		local character = player.Character
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local root = character:FindFirstChild("HumanoidRootPart")
		local head = character:FindFirstChild("Head")

		if not humanoid or humanoid.Health <= 0 or not root or not head then
			for _, obj in pairs(objects) do obj.Visible = false end
			continue
		end

		-- Get rendered positions
		local headPos = head:GetRenderCFrame().Position
		local rootPos = root:GetRenderCFrame().Position
		local distance = (rootPos - Camera.CFrame.Position).Magnitude

		-- Only show if within max distance
		if distance > Config.ESP.MaxDistance then
			for _, obj in pairs(objects) do obj.Visible = false end
			continue
		end

		local headScreen, headOnScreen = toScreen(headPos)
		local rootScreen, rootOnScreen = toScreen(rootPos)

		if not headOnScreen and not rootOnScreen then
			for _, obj in pairs(objects) do obj.Visible = false end
			continue
		end

		-- IMPROVED BOX CALCULATION: Use actual head-to-root distance
		local headToRoot = (headScreen.Y - rootScreen.Y)
		local boxHeight = math.abs(headToRoot) * 2.3 -- Multiply to include legs
		local boxWidth = boxHeight * 0.55 -- Slightly wider for better fit

		-- Box starts at head position
		local boxTop = headScreen.Y
		local boxLeft = headScreen.X - boxWidth / 2

		-- 1. Box
		if Config.ESP.BoxEnabled then
			objects.Box.Size = Vector2.new(boxWidth, boxHeight)
			objects.Box.Position = Vector2.new(boxLeft, boxTop)
			objects.Box.Thickness = Config.ESP.BoxThickness
			objects.Box.Color = Config.ESP.RainbowEnabled and Color3.fromHSV(RainbowHue, 1, 1) or Config.ESP.BoxColor
			objects.Box.Visible = true
		else
			objects.Box.Visible = false
		end

		-- 2. Health Bar
		if Config.ESP.HealthEnabled then
			local hp = humanoid.Health / humanoid.MaxHealth
			objects.HealthBar.Size = Vector2.new(3, boxHeight * hp)
			objects.HealthBar.Position = Vector2.new(boxLeft + boxWidth + 3, boxTop + boxHeight * (1 - hp))
			objects.HealthBar.Color = Config.ESP.RainbowEnabled and Color3.fromHSV(RainbowHue, 1, 1) or Config.ESP.HealthColor
			objects.HealthBar.Visible = true
		else
			objects.HealthBar.Visible = false
		end

		-- 3. Distance Text
		if Config.ESP.DistanceEnabled then
			objects.Distance.Text = math.floor(distance) .. " studs"
			objects.Distance.Position = Vector2.new(headScreen.X, boxTop + boxHeight + 10)
			objects.Distance.Color = Config.ESP.DistanceColor
			objects.Distance.Visible = true
		else
			objects.Distance.Visible = false
		end

		-- 4. Snapline
		if Config.ESP.SnaplineEnabled then
			objects.Snapline.From = Vector2.new(headScreen.X, boxTop + boxHeight)
			if Config.ESP.SnaplinePosition == "Top" then
				objects.Snapline.To = Vector2.new(Camera.ViewportSize.X / 2, 0)
			elseif Config.ESP.SnaplinePosition == "Center" then
				objects.Snapline.To = getScreenCenter()
			else
				objects.Snapline.To = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y)
			end
			objects.Snapline.Color = Config.ESP.RainbowEnabled and Color3.fromHSV(RainbowHue, 1, 1) or Config.ESP.SnaplineColor
			objects.Snapline.Visible = true
		else
			objects.Snapline.Visible = false
		end
	end
end

-- IMPROVED AIMBOT: Better target selection and prediction
local function GetClosestTarget()
	local closestTarget, closestDist = nil, math.huge
	local center = getScreenCenter() + FOVOffset
	local localChar = LocalPlayer.Character
	local localRoot = localChar and localChar:FindFirstChild("HumanoidRootPart")
	
	for _, player in pairs(Players:GetPlayers()) do
		if player ~= LocalPlayer and player.Character then
			local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
			local part = player.Character:FindFirstChild(Config.Aimbot.TargetPart) or player.Character:FindFirstChild("HumanoidRootPart")
			
			if humanoid and humanoid.Health > 0 and part then
				local renderPos = part:GetRenderCFrame().Position
				
				-- Add prediction for moving targets
				if Config.Aimbot.Prediction > 0 and part.Velocity then
					renderPos = renderPos + part.Velocity * Config.Aimbot.Prediction
				end
				
				local sp, onScreen = toScreen(renderPos)
				if onScreen then
					local distToCenter = (sp - center).Magnitude
					
					if distToCenter <= Config.Aimbot.FOV then
						local magnitude = (renderPos - Camera.CFrame.Position).Magnitude
						
						if magnitude <= Config.Aimbot.MaxDistance then
							-- Visibility check
							if Config.Aimbot.VisibleCheck then
								local ray = Ray.new(Camera.CFrame.Position, (renderPos - Camera.CFrame.Position).Unit * magnitude)
								local hit = workspace:FindPartOnRay(ray, LocalPlayer.Character)
								if not (hit and hit:IsDescendantOf(player.Character)) then
									continue
								end
							end
							
							-- Target priority
							local score = magnitude
							if Config.Aimbot.TargetPriority == "FOV" then
								score = distToCenter
							elseif Config.Aimbot.TargetPriority == "Health" then
								score = humanoid.Health
							end
							
							if score < closestDist then
								closestDist = score
								closestTarget = player
							end
						end
					end
				end
			end
		end
	end
	return closestTarget
end

-- ==========================================
-- GUI
-- ==========================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "WhoamhoamGUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = CoreGui

local BlackToggleBtn = Instance.new("TextButton")
BlackToggleBtn.Size = UDim2.new(0, 40, 0, 40)
BlackToggleBtn.Position = UDim2.new(0, 15, 0.5, -20)
BlackToggleBtn.BackgroundColor3 = Color3.new(0, 0, 0)
BlackToggleBtn.Text = ""
BlackToggleBtn.AutoButtonColor = false
BlackToggleBtn.Draggable = true
BlackToggleBtn.Parent = ScreenGui

local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 380, 0, 500)
MainFrame.Position = UDim2.new(0.5, -190, 0.5, -250)
MainFrame.BackgroundColor3 = Color3.new(0.1, 0.1, 0.1)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Visible = false
MainFrame.Parent = ScreenGui

local MainCorner = Instance.new("UICorner")
MainCorner.CornerRadius = UDim.new(0, 8)
MainCorner.Parent = MainFrame

local TitleBar = Instance.new("Frame")
TitleBar.Size = UDim2.new(1, 0, 0, 30)
TitleBar.BackgroundColor3 = Color3.new(0.15, 0.15, 0.15)
TitleBar.BorderSizePixel = 0
TitleBar.Parent = MainFrame

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(1, -40, 1, 0)
TitleLabel.Position = UDim2.new(0, 10, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "Whoamhoam v3.0"
TitleLabel.TextColor3 = Color3.new(1, 1, 1)
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextSize = 16
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Parent = TitleBar

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 30, 0, 30)
CloseBtn.Position = UDim2.new(1, -30, 0, 0)
CloseBtn.BackgroundTransparency = 1
CloseBtn.Text = "X"
CloseBtn.TextColor3 = Color3.new(1, 0.2, 0.2)
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.TextSize = 16
CloseBtn.Parent = TitleBar

local TabsFrame = Instance.new("Frame")
TabsFrame.Size = UDim2.new(0, 90, 1, -30)
TabsFrame.Position = UDim2.new(0, 0, 0, 30)
TabsFrame.BackgroundColor3 = Color3.new(0.08, 0.08, 0.08)
TabsFrame.BorderSizePixel = 0
TabsFrame.Parent = MainFrame

local function CreateTabButton(name, yPos)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -10, 0, 30)
	btn.Position = UDim2.new(0, 5, 0, yPos)
	btn.BackgroundColor3 = Color3.new(0.15, 0.15, 0.15)
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Text = name
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 13
	btn.AutoButtonColor = false
	btn.Parent = TabsFrame
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 4)
	c.Parent = btn
	return btn
end

local ESPTabBtn = CreateTabButton("ESP", 10)
local AimbotTabBtn = CreateTabButton("Aimbot", 50)

local function CreateContentFrame()
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(1, -100, 1, -40)
	frame.Position = UDim2.new(0, 95, 0, 35)
	frame.BackgroundColor3 = Color3.new(0.12, 0.12, 0.12)
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = MainFrame
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = frame
	return frame
end

local ESPContent = CreateContentFrame()
local AimbotContent = CreateContentFrame()

local function CreateToggle(name, yPos, parent, callback)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -20, 0, 25)
	btn.Position = UDim2.new(0, 10, 0, yPos)
	btn.BackgroundColor3 = Color3.new(0.18, 0.18, 0.18)
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Text = name
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 12
	btn.TextXAlignment = Enum.TextXAlignment.Left
	btn.AutoButtonColor = false
	btn.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = btn
	local indicator = Instance.new("Frame")
	indicator.Size = UDim2.new(0, 12, 0, 12)
	indicator.Position = UDim2.new(1, -17, 0.5, -6)
	indicator.BackgroundColor3 = Color3.new(1, 0, 0)
	indicator.Parent = btn
	local indCorner = Instance.new("UICorner")
	indCorner.CornerRadius = UDim.new(1, 0)
	indCorner.Parent = indicator
	
	local state = false
	btn.MouseButton1Click:Connect(function()
		state = not state
		indicator.BackgroundColor3 = state and Color3.new(0, 1, 0) or Color3.new(1, 0, 0)
		if callback then callback(state) end
	end)
	return btn
end

local function CreateSlider(name, yPos, parent, min, max, default, callback)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(0.5, 0, 0, 20)
	label.Position = UDim2.new(0, 10, 0, yPos)
	label.BackgroundTransparency = 1
	label.Text = name .. ": " .. default
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 11
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	
	local input = Instance.new("TextBox")
	input.Size = UDim2.new(0.4, 0, 0, 20)
	input.Position = UDim2.new(0.5, 0, 0, yPos)
	input.BackgroundColor3 = Color3.new(0.18, 0.18, 0.18)
	input.TextColor3 = Color3.new(1, 1, 1)
	input.Text = tostring(default)
	input.Font = Enum.Font.GothamBold
	input.TextSize = 11
	input.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 4)
	c.Parent = input
	
	input.FocusLost:Connect(function(enter)
		if enter then
			local n = tonumber(input.Text)
			if n and n >= min and n <= max then
				callback(n)
				label.Text = name .. ": " .. n
			else
				input.Text = tostring(default)
			end
		end
	end)
end

-- ESP Toggles
CreateToggle("Enable ESP", 10, ESPContent, function(state) Config.ESP.Enabled = state end)
CreateToggle("Box", 40, ESPContent, function(state) Config.ESP.BoxEnabled = state end)
CreateToggle("Health", 70, ESPContent, function(state) Config.ESP.HealthEnabled = state end)
CreateToggle("Distance", 100, ESPContent, function(state) Config.ESP.DistanceEnabled = state end)
CreateToggle("Snaplines", 130, ESPContent, function(state) Config.ESP.SnaplineEnabled = state end)
CreateToggle("Rainbow", 160, ESPContent, function(state) Config.ESP.RainbowEnabled = state end)

CreateSlider("Box Thickness", 190, ESPContent, 1, 5, Config.ESP.BoxThickness, function(v) Config.ESP.BoxThickness = v end)
CreateSlider("Max Distance", 220, ESPContent, 50, 1000, Config.ESP.MaxDistance, function(v) Config.ESP.MaxDistance = v end)

-- Aimbot Toggles
CreateToggle("Enable Aimbot", 10, AimbotContent, function(state) Config.Aimbot.Enabled = state end)
CreateToggle("Show FOV", 40, AimbotContent, function(state) Config.Aimbot.ShowFOV = state end)
CreateToggle("Visible Check", 70, AimbotContent, function(state) Config.Aimbot.VisibleCheck = state end)

local _, setMoveState = CreateToggle("Move FOV", 100, AimbotContent, function(state)
	IsMoveModeEnabled = state
	if not state then IsDraggingFOV = false end
end)

CreateSlider("FOV Size", 130, AimbotContent, 10, 300, Config.Aimbot.FOV, function(v) Config.Aimbot.FOV = v end)
CreateSlider("Max Distance", 160, AimbotContent, 50, 500, Config.Aimbot.MaxDistance, function(v) Config.Aimbot.MaxDistance = v end)
CreateSlider("Smoothing", 190, AimbotContent, 0.01, 1, Config.Aimbot.Smoothing, function(v) Config.Aimbot.Smoothing = v end)
CreateSlider("Prediction", 220, AimbotContent, 0, 0.5, Config.Aimbot.Prediction, function(v) Config.Aimbot.Prediction = v end)

local FOVCircle = Drawing.new("Circle")
FOVCircle.Thickness = 1.5
FOVCircle.NumSides = 60
FOVCircle.Filled = false
FOVCircle.Color = Color3.new(1, 1, 1)

-- FOV Dragging
UserInputService.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		if IsMoveModeEnabled and Config.Aimbot.ShowFOV then
			local touchPos = Vector2.new(input.Position.X, input.Position.Y)
			local fovCenter = getScreenCenter() + FOVOffset
			if (touchPos - fovCenter).Magnitude <= FOVCircle.Radius then
				IsDraggingFOV = true
			end
		end
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if IsDraggingFOV and (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseMovement) then
		FOVOffset = Vector2.new(input.Position.X, input.Position.Y) - getScreenCenter()
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		IsDraggingFOV = false
	end
end)

-- Events
BlackToggleBtn.MouseButton1Click:Connect(function()
	MainFrame.Visible = not MainFrame.Visible
end)

CloseBtn.MouseButton1Click:Connect(function()
	MainFrame.Visible = false
end)

ESPTabBtn.MouseButton1Click:Connect(function()
	ESPContent.Visible = true
	AimbotContent.Visible = false
	ESPTabBtn.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
	AimbotTabBtn.BackgroundColor3 = Color3.new(0.15, 0.15, 0.15)
end)

AimbotTabBtn.MouseButton1Click:Connect(function()
	AimbotContent.Visible = true
	ESPContent.Visible = false
	AimbotTabBtn.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
	ESPTabBtn.BackgroundColor3 = Color3.new(0.15, 0.15, 0.15)
end)

ESPTabBtn.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)

Players.PlayerAdded:Connect(function(player)
	CreateESPObjects(player)
	player.CharacterAdded:Connect(function()
		if ESP_Cache[player] then
			for _, obj in pairs(ESP_Cache[player]) do pcall(function() obj:Remove() end) end
			ESP_Cache[player] = nil
		end
		task.wait(1)
		CreateESPObjects(player)
	end)
end)

Players.PlayerRemoving:Connect(function(player)
	if ESP_Cache[player] then
		for _, obj in pairs(ESP_Cache[player]) do pcall(function() obj:Remove() end) end
		ESP_Cache[player] = nil
	end
end)

for _, player in pairs(Players:GetPlayers()) do
	CreateESPObjects(player)
end

-- Main Loop with STRONGER Aimbot
RunService.RenderStepped:Connect(function()
	RainbowHue = (RainbowHue + 0.005) % 1

	FOVCircle.Visible = Config.Aimbot.ShowFOV
	if Config.Aimbot.ShowFOV then
		FOVCircle.Position = getScreenCenter() + FOVOffset
		FOVCircle.Radius = (Config.Aimbot.FOV / 2) * (Camera.ViewportSize.Y / 90)
		FOVCircle.Color = Config.ESP.RainbowEnabled and Color3.fromHSV(RainbowHue, 1, 1) or Config.Aimbot.FOVColor
	end

	UpdateESP()

	if Config.Aimbot.Enabled then
		local target = GetClosestTarget()
		if target and target.Character then
			local part = target.Character:FindFirstChild(Config.Aimbot.TargetPart) or target.Character:FindFirstChild("HumanoidRootPart")
			if part then
				local targetPos = part:GetRenderCFrame().Position
				
				-- Add prediction
				if Config.Aimbot.Prediction > 0 and part.Velocity then
					targetPos = targetPos + part.Velocity * Config.Aimbot.Prediction
				end
				
				-- STRONGER aimbot: Use smoothing for aggressive but smooth aiming
				local currentCFrame = Camera.CFrame
				local targetCFrame = CFrame.new(currentCFrame.Position, targetPos)
				
				-- Interpolate between current and target (lower smoothing = faster/stronger)
				Camera.CFrame = currentCFrame:Lerp(targetCFrame, 1 - Config.Aimbot.Smoothing)
			end
		end
	end
end)

print("✅ Script v3.0 loaded! Much better ESP and stronger aimbot!")
