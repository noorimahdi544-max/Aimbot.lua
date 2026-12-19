-- Services
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")
local Camera = workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

-- Configuration
local Config = {
	ESP = {
		Enabled = true,
		BoxEnabled = true,
		HealthEnabled = true,
		DistanceEnabled = true,
		SnaplineEnabled = true,
		RainbowEnabled = false,
		BoxColor = Color3.new(1, 0, 0),
		DistanceColor = Color3.new(1, 1, 1),
	},
	Aimbot = {
		Enabled = false,
		FOV = 70,
		MaxDistance = 200,
		ShowFOV = false,
		TargetPart = "HumanoidRootPart",
	}
}

local ESP_Cache = {}
local RainbowHue = 0
local FOVOffset = Vector2.new(0, 0)
local IsDraggingFOV = false
local IsMoveModeEnabled = false -- Strict toggle for moving FOV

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
	o.Box.Thickness = 1
	o.Box.Filled = false
	o.HealthBar.Thickness = 1
	o.HealthBar.Filled = true
	o.Distance.Size = 13
	o.Distance.Center = true
	o.Snapline.Thickness = 1
end

-- FIXED ESP: Uses Head and Root to calculate exact box size
local function UpdateESP()
	for player, objects in pairs(ESP_Cache) do
		if not Config.ESP.Enabled or not player.Character then
			for _, obj in pairs(objects) do obj.Visible = false end
			continue
		end

		local character = player.Character
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local head = character:FindFirstChild("Head")
		local root = character:FindFirstChild("HumanoidRootPart")

		if not humanoid or humanoid.Health <= 0 or not head or not root then
			for _, obj in pairs(objects) do obj.Visible = false end
			continue
		end

		-- Get rendered positions
		local headPos = head:GetRenderCFrame().Position
		local rootPos = root:GetRenderCFrame().Position

		local headScreen, headOnScreen = toScreen(headPos)
		local rootScreen, rootOnScreen = toScreen(rootPos)

		-- If neither is on screen, hide
		if not headOnScreen and not rootOnScreen then
			for _, obj in pairs(objects) do obj.Visible = false end
			continue
		end

		-- DYNAMIC BOX CALCULATION
		-- Head is the top of the box. Root is the middle. 
		-- We calculate height based on the distance between Head and Root on screen.
		local height = (rootScreen.Y - headScreen.Y) * 2.2 -- 2.2 multiplier accounts for legs/feet below root
		local width = height * 0.5
		
		local boxTop = headScreen.Y
		local boxLeft = headScreen.X - width / 2

		-- 1. Box
		if Config.ESP.BoxEnabled then
			objects.Box.Size = Vector2.new(width, height)
			objects.Box.Position = Vector2.new(boxLeft, boxTop)
			objects.Box.Color = Config.ESP.RainbowEnabled and Color3.fromHSV(RainbowHue, 1, 1) or Config.ESP.BoxColor
			objects.Box.Visible = true
		else
			objects.Box.Visible = false
		end

		-- 2. Health Bar
		if Config.ESP.HealthEnabled then
			local hp = humanoid.Health / humanoid.MaxHealth
			objects.HealthBar.Size = Vector2.new(3, height * hp)
			objects.HealthBar.Position = Vector2.new(boxLeft + width + 2, boxTop + height * (1 - hp))
			objects.HealthBar.Color = Color3.new(1 - hp, hp, 0)
			objects.HealthBar.Visible = true
		else
			objects.HealthBar.Visible = false
		end

		-- 3. Studs (Distance) - Uses Root distance for accuracy
		if Config.ESP.DistanceEnabled then
			local distance = (rootPos - Camera.CFrame.Position).Magnitude
			objects.Distance.Text = math.floor(distance) .. " studs"
			objects.Distance.Position = Vector2.new(headScreen.X, boxTop + height + 12)
			objects.Distance.Color = Config.ESP.DistanceColor
			objects.Distance.Visible = true
		else
			objects.Distance.Visible = false
		end

		-- 4. Snapline - Fixed to Bottom Middle
		if Config.ESP.SnaplineEnabled then
			-- From bottom center of the box
			objects.Snapline.From = Vector2.new(headScreen.X, boxTop + height)
			-- To bottom center of screen
			objects.Snapline.To = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y)
			objects.Snapline.Color = Config.ESP.RainbowEnabled and Color3.fromHSV(RainbowHue, 1, 1) or Config.ESP.BoxColor
			objects.Snapline.Visible = true
		else
			objects.Snapline.Visible = false
		end
	end
end

local function GetClosestTarget()
	local closestTarget, closestDist = nil, math.huge
	local center = getScreenCenter() + FOVOffset
	for _, player in pairs(Players:GetPlayers()) do
		if player ~= LocalPlayer and player.Character then
			local part = player.Character:FindFirstChild(Config.Aimbot.TargetPart) or player.Character:FindFirstChild("HumanoidRootPart")
			if part then
				local renderPos = part:GetRenderCFrame().Position
				local sp, onScreen = toScreen(renderPos)
				if onScreen then
					local distToCenter = (sp - center).Magnitude
					if distToCenter <= Config.Aimbot.FOV then
						local magnitude = (renderPos - Camera.CFrame.Position).Magnitude
						if magnitude <= Config.Aimbot.MaxDistance then
							local ray = Ray.new(Camera.CFrame.Position, (renderPos - Camera.CFrame.Position).Unit * magnitude)
							local hit = workspace:FindPartOnRay(ray, LocalPlayer.Character)
							if hit and hit:IsDescendantOf(player.Character) and magnitude < closestDist then
								closestDist = magnitude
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
MainFrame.Size = UDim2.new(0, 350, 0, 450)
MainFrame.Position = UDim2.new(0.5, -175, 0.5, -225)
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
TitleLabel.Text = "Whoamhoam v2.4"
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
TabsFrame.Size = UDim2.new(0, 80, 1, -30)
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
	btn.TextSize = 14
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
	frame.Size = UDim2.new(1, -90, 1, -40)
	frame.Position = UDim2.new(0, 85, 0, 35)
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
	btn.TextSize = 13
	btn.TextXAlignment = Enum.TextXAlignment.Left
	btn.AutoButtonColor = false
	btn.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = btn
	local indicator = Instance.new("Frame")
	indicator.Size = UDim2.new(0, 12, 0, 12)
	indicator.Position = UDim2.new(1, -17, 0.5, -6)
	indicator.BackgroundColor3 = Color3.new(1, 0, 0) -- Default off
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
	return btn, function(val) state = val indicator.BackgroundColor3 = state and Color3.new(0, 1, 0) or Color3.new(1, 0, 0) end
end

-- ESP Toggles
CreateToggle("Enable ESP", 10, ESPContent, function(state) Config.ESP.Enabled = state end)
CreateToggle("Box", 45, ESPContent, function(state) Config.ESP.BoxEnabled = state end)
CreateToggle("Health", 80, ESPContent, function(state) Config.ESP.HealthEnabled = state end)
CreateToggle("Studs (Distance)", 115, ESPContent, function(state) Config.ESP.DistanceEnabled = state end)
CreateToggle("Snaplines", 150, ESPContent, function(state) Config.ESP.SnaplineEnabled = state end)
CreateToggle("Rainbow Mode", 185, ESPContent, function(state) Config.ESP.RainbowEnabled = state end)

-- Aimbot Toggles
CreateToggle("Enable Aimbot", 10, AimbotContent, function(state) Config.Aimbot.Enabled = state end)
CreateToggle("Show FOV Circle", 45, AimbotContent, function(state) Config.Aimbot.ShowFOV = state end)

-- FIXED: Move FOV Toggle with strict logic
local _, setMoveState = CreateToggle("Move FOV Circle", 80, AimbotContent, function(state)
	IsMoveModeEnabled = state
	if not state then
		IsDraggingFOV = false -- Force stop dragging if turned off
	end
end)

local FOVLabel = Instance.new("TextLabel")
FOVLabel.Size = UDim2.new(0.4, 0, 0, 25)
FOVLabel.Position = UDim2.new(0, 10, 0, 115)
FOVLabel.BackgroundTransparency = 1
FOVLabel.Text = "FOV Size:"
FOVLabel.TextColor3 = Color3.new(1, 1, 1)
FOVLabel.Font = Enum.Font.GothamBold
FOVLabel.TextSize = 13
FOVLabel.TextXAlignment = Enum.TextXAlignment.Left
FOVLabel.Parent = AimbotContent

local FOVInput = Instance.new("TextBox")
FOVInput.Size = UDim2.new(0.5, 0, 0, 25)
FOVInput.Position = UDim2.new(0.5, -5, 0, 115)
FOVInput.BackgroundColor3 = Color3.new(0.18, 0.18, 0.18)
FOVInput.TextColor3 = Color3.new(1, 1, 1)
FOVInput.Text = tostring(Config.Aimbot.FOV)
FOVInput.Font = Enum.Font.GothamBold
FOVInput.TextSize = 13
FOVInput.Parent = AimbotContent
local fovCorner = Instance.new("UICorner")
fovCorner.CornerRadius = UDim.new(0, 4)
fovCorner.Parent = FOVInput
FOVInput.FocusLost:Connect(function(enter)
	if enter then
		local n = tonumber(FOVInput.Text)
		if n and n > 0 then Config.Aimbot.FOV = n else FOVInput.Text = tostring(Config.Aimbot.FOV) end
	end
end)

local DistLabel = Instance.new("TextLabel")
DistLabel.Size = UDim2.new(0.4, 0, 0, 25)
DistLabel.Position = UDim2.new(0, 10, 0, 150)
DistLabel.BackgroundTransparency = 1
DistLabel.Text = "Max Distance:"
DistLabel.TextColor3 = Color3.new(1, 1, 1)
DistLabel.Font = Enum.Font.GothamBold
DistLabel.TextSize = 13
DistLabel.TextXAlignment = Enum.TextXAlignment.Left
DistLabel.Parent = AimbotContent

local DistInput = Instance.new("TextBox")
DistInput.Size = UDim2.new(0.5, 0, 0, 25)
DistInput.Position = UDim2.new(0.5, -5, 0, 150)
DistInput.BackgroundColor3 = Color3.new(0.18, 0.18, 0.18)
DistInput.TextColor3 = Color3.new(1, 1, 1)
DistInput.Text = tostring(Config.Aimbot.MaxDistance)
DistInput.Font = Enum.Font.GothamBold
DistInput.TextSize = 13
DistInput.Parent = AimbotContent
local distCorner = Instance.new("UICorner")
distCorner.CornerRadius = UDim.new(0, 4)
distCorner.Parent = DistInput
DistInput.FocusLost:Connect(function(enter)
	if enter then
		local n = tonumber(DistInput.Text)
		if n and n > 0 then Config.Aimbot.MaxDistance = n else DistInput.Text = tostring(Config.Aimbot.MaxDistance) end
	end
end)

local FOVCircle = Drawing.new("Circle")
FOVCircle.Thickness = 1.5
FOVCircle.NumSides = 60
FOVCircle.Filled = false
FOVCircle.Color = Color3.new(1, 1, 1)

-- ==========================================
-- FOV DRAGGING (STRICT MODE)
-- ==========================================
UserInputService.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		-- ONLY allow dragging if Move Mode is ENABLED
		if IsMoveModeEnabled and Config.Aimbot.ShowFOV then
			local touchPos = Vector2.new(input.Position.X, input.Position.Y)
			local fovCenter = getScreenCenter() + FOVOffset
			local distance = (touchPos - fovCenter).Magnitude
			
			-- If clicking inside the circle, start dragging
			if distance <= FOVCircle.Radius then
				IsDraggingFOV = true
			end
		end
	end
end)

UserInputService.InputChanged:Connect(function(input)
	-- ONLY move if we are currently dragging
	if IsDraggingFOV and (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseMovement) then
		local touchPos = Vector2.new(input.Position.X, input.Position.Y)
		local center = getScreenCenter()
		FOVOffset = touchPos - center
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		IsDraggingFOV = false
	end
end)

-- ==========================================
-- EVENTS
-- ==========================================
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

RunService.RenderStepped:Connect(function()
	RainbowHue = (RainbowHue + 0.005) % 1

	FOVCircle.Visible = Config.Aimbot.ShowFOV
	if Config.Aimbot.ShowFOV then
		FOVCircle.Position = getScreenCenter() + FOVOffset
		FOVCircle.Radius = (Config.Aimbot.FOV / 2) * (Camera.ViewportSize.Y / 90)
		FOVCircle.Color = Config.ESP.RainbowEnabled and Color3.fromHSV(RainbowHue, 1, 1) or Color3.new(1, 1, 1)
	end

	UpdateESP()

	if Config.Aimbot.Enabled then
		local target = GetClosestTarget()
		if target and target.Character then
			local part = target.Character:FindFirstChild(Config.Aimbot.TargetPart) or target.Character:FindFirstChild("HumanoidRootPart")
			if part then
				Camera.CFrame = CFrame.new(Camera.CFrame.Position, part:GetRenderCFrame().Position)
			end
		end
	end
end)

print("✅ Script v2.4 loaded!")
