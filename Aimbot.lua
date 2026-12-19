-- Services
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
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
		FOVPosition = nil -- Will be set to screen center by default
	}
}

local ESP_Cache = {}
local RainbowHue = 0
local FOVOffset = Vector2.new(0, 0) -- Offset for FOV circle positioning
local IsDraggingFOV = false

-- Convert world position to screen position
local function toScreen(position)
	local success, result = pcall(function()
		return Camera:WorldToScreenPoint(position)
	end)
	if success and result then
		return Vector2.new(result.X, result.Y), result.Z > 0
	end
	return Vector2.new(0, 0), false
end

-- Get screen center (where the white dot should be)
local function getScreenCenter()
	return Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
end

-- Calculate box dimensions based on distance
local function getBoxDimensions(distance)
	if distance <= 0 then distance = 0.1 end
	local fovRad = math.rad(Camera.FieldOfView)
	local focal = (Camera.ViewportSize.Y / 2) / math.tan(fovRad / 2)
	local height = focal * 5 / distance -- 5 studs tall player
	local width = height * 0.5
	return width, height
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

local function UpdateESP()
	for player, objects in pairs(ESP_Cache) do
		if not Config.ESP.Enabled or not player.Character then
			for _, obj in pairs(objects) do obj.Visible = false end
			continue
		end

		local character = player.Character
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local root = character:FindFirstChild(Config.Aimbot.TargetPart) or character:FindFirstChild("HumanoidRootPart")

		if not humanoid or humanoid.Health <= 0 or not root then
			for _, obj in pairs(objects) do obj.Visible = false end
			continue
		end

		-- Get the rendered position of the HumanoidRootPart (center of body)
		local renderPos = root:GetRenderCFrame().Position
		local screenPos, onScreen = toScreen(renderPos)
		
		if not onScreen then
			for _, obj in pairs(objects) do obj.Visible = false end
			continue
		end

		local distance = (renderPos - Camera.CFrame.Position).Magnitude
		local width, height = getBoxDimensions(distance)

		-- FIX: The HRP is at the CENTER of the player, so the box should be centered on screenPos
		-- Box extends half above and half below the HRP position
		local boxTop = screenPos.Y - height / 2
		local boxLeft = screenPos.X - width / 2

		-- Box (centered on player body)
		if Config.ESP.BoxEnabled then
			objects.Box.Size = Vector2.new(width, height)
			objects.Box.Position = Vector2.new(boxLeft, boxTop)
			objects.Box.Color = Config.ESP.RainbowEnabled and Color3.fromHSV(RainbowHue, 1, 1) or Config.ESP.BoxColor
			objects.Box.Visible = true
		else
			objects.Box.Visible = false
		end

		-- Health bar (right side of box)
		if Config.ESP.HealthEnabled then
			local hp = humanoid.Health / humanoid.MaxHealth
			objects.HealthBar.Size = Vector2.new(3, height * hp)
			objects.HealthBar.Position = Vector2.new(boxLeft + width + 2, boxTop + height * (1 - hp))
			objects.HealthBar.Color = Color3.new(1 - hp, hp, 0)
			objects.HealthBar.Visible = true
		else
			objects.HealthBar.Visible = false
		end

		-- Studs (below the box)
		if Config.ESP.DistanceEnabled then
			objects.Distance.Text = math.floor(distance) .. " studs"
			objects.Distance.Position = Vector2.new(screenPos.X, boxTop + height + 12)
			objects.Distance.Color = Config.ESP.DistanceColor
			objects.Distance.Visible = true
		else
			objects.Distance.Visible = false
		end

		-- Snapline (from bottom of box to bottom-center of screen)
		if Config.ESP.SnaplineEnabled then
			objects.Snapline.From = Vector2.new(screenPos.X, boxTop + height) -- Bottom of box (player's feet)
			objects.Snapline.To = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y) -- Bottom-center of screen
			objects.Snapline.Color = Config.ESP.RainbowEnabled and Color3.fromHSV(RainbowHue, 1, 1) or Config.ESP.BoxColor
			objects.Snapline.Visible = true
		else
			objects.Snapline.Visible = false
		end
	end
end

local function GetClosestTarget()
	local closestTarget, closestDist = nil, math.huge
	local center = getScreenCenter() + FOVOffset -- Apply FOV offset for aimbot too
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
TitleLabel.Text = "Whoamhoam v2.3"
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

local function CreateToggle(name, yPos, parent, cfg, key)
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
	indicator.BackgroundColor3 = cfg[key] and Color3.new(0, 1, 0) or Color3.new(1, 0, 0)
	indicator.Parent = btn
	local indCorner = Instance.new("UICorner")
	indCorner.CornerRadius = UDim.new(1, 0)
	indCorner.Parent = indicator
	btn.MouseButton1Click:Connect(function()
		cfg[key] = not cfg[key]
		indicator.BackgroundColor3 = cfg[key] and Color3.new(0, 1, 0) or Color3.new(1, 0, 0)
	end)
	return btn
end

CreateToggle("Enable ESP", 10, ESPContent, Config.ESP, "Enabled")
CreateToggle("Box", 45, ESPContent, Config.ESP, "BoxEnabled")
CreateToggle("Health", 80, ESPContent, Config.ESP, "HealthEnabled")
CreateToggle("Studs (Distance)", 115, ESPContent, Config.ESP, "DistanceEnabled")
CreateToggle("Snaplines", 150, ESPContent, Config.ESP, "SnaplineEnabled")
CreateToggle("Rainbow Mode", 185, ESPContent, Config.ESP, "RainbowEnabled")

CreateToggle("Enable Aimbot", 10, AimbotContent, Config.Aimbot, "Enabled")
CreateToggle("Show FOV Circle", 45, AimbotContent, Config.Aimbot, "ShowFOV")

-- NEW: Toggle to enable FOV circle dragging
local MoveFOVToggle = CreateToggle("Move FOV Circle", 80, AimbotContent, {MoveFOV = false}, "MoveFOV")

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
-- FOV CIRCLE DRAGGING
-- ==========================================
local UserInputService = game:GetService("UserInputService")

-- Make FOV circle draggable when "Move FOV Circle" is enabled
UserInputService.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		local touchPos = input.Position
		local fovCenter = getScreenCenter() + FOVOffset
		local distance = (Vector2.new(touchPos.X, touchPos.Y) - fovCenter).Magnitude
		
		if distance <= FOVCircle.Radius and MoveFOVToggle then
			IsDraggingFOV = true
		end
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if IsDraggingFOV and (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseMovement) then
		local touchPos = input.Position
		local center = getScreenCenter()
		FOVOffset = Vector2.new(touchPos.X - center.X, touchPos.Y - center.Y)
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
		-- Apply FOV offset so you can move it to your white dot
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

print("✅ Script v2.3 loaded! Toggle 'Move FOV Circle' then drag the circle to your white dot.")
