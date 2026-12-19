-- Services
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CoreGui = game:GetService("CoreGui")
local Camera = workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

-- Configuration
local Config = {
	ESP = {
		Enabled = true,
		BoxEnabled = true,
		HealthEnabled = true,
		DistanceEnabled = true, -- "Studs"
		SnaplineEnabled = true,
		SnaplinePosition = "Bottom", -- "Bottom", "Center", "Top"
		RainbowEnabled = false,
		BoxColor = Color3.new(1, 0, 0),
		DistanceColor = Color3.new(1, 1, 1),
	},
	Aimbot = {
		Enabled = false,
		FOV = 70,
		MaxDistance = 200,
		ShowFOV = false,
		TargetPart = "HumanoidRootPart" -- Now targets the BODY
	}
}

local ESP_Cache = {}
local RainbowHue = 0

-- Returns the EXACT screen pixel of the crosshair / white dot (the aim center)
local function GetAimCenter()
	local p = Camera:WorldToViewportPoint(Camera.CFrame.Position + Camera.CFrame.LookVector * 1000)
	return Vector2.new(p.X, p.Y)
end

-- Converts a 5-stud tall character into its on-screen pixel height at a given distance
local function GetScreenHeight(distance)
	if distance <= 0 then distance = 0.1 end
	local fovRad = math.rad(Camera.FieldOfView)
	local focal = (Camera.ViewportSize.Y / 2) / math.tan(fovRad / 2)
	return focal * 5 / distance
end

-- Helper: Create ESP Drawing Objects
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

-- Helper: Update ESP (uses RenderCFrame for perfect alignment, anchored on BODY)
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

		-- FIX: use the RENDERED position so the box is exactly on the player (no 7-stud lag)
		local renderPos = root:GetRenderCFrame().Position
		local screenPos, onScreen = Camera:WorldToViewportPoint(renderPos)
		if not onScreen then
			for _, obj in pairs(objects) do obj.Visible = false end
			continue
		end

		local distance = (renderPos - Camera.CFrame.Position).Magnitude
		local height = GetScreenHeight(distance)
		local width = height * 0.5

		-- 1. Box (centered on body)
		if Config.ESP.BoxEnabled then
			objects.Box.Size = Vector2.new(width, height)
			objects.Box.Position = Vector2.new(screenPos.X - width / 2, screenPos.Y - height / 2)
			objects.Box.Color = Config.ESP.RainbowEnabled and Color3.fromHSV(RainbowHue, 1, 1) or Config.ESP.BoxColor
			objects.Box.Visible = true
		else
			objects.Box.Visible = false
		end

		-- 2. Health Bar
		if Config.ESP.HealthEnabled then
			local hp = humanoid.Health / humanoid.MaxHealth
			objects.HealthBar.Size = Vector2.new(3, height * hp)
			objects.HealthBar.Position = Vector2.new(screenPos.X + width / 2 + 2, screenPos.Y - height / 2 + height * (1 - hp))
			objects.HealthBar.Color = Color3.new(1 - hp, hp, 0)
			objects.HealthBar.Visible = true
		else
			objects.HealthBar.Visible = false
		end

		-- 3. Studs (Distance)
		if Config.ESP.DistanceEnabled then
			objects.Distance.Text = math.floor(distance) .. " studs"
			objects.Distance.Position = Vector2.new(screenPos.X, screenPos.Y + height / 2 + 12)
			objects.Distance.Color = Config.ESP.DistanceColor
			objects.Distance.Visible = true
		else
			objects.Distance.Visible = false
		end

		-- 4. Snapline (FIX: goes to BOTTOM MIDDLE of screen)
		if Config.ESP.SnaplineEnabled then
			objects.Snapline.From = Vector2.new(screenPos.X, screenPos.Y + height / 2)
			if Config.ESP.SnaplinePosition == "Top" then
				objects.Snapline.To = Vector2.new(Camera.ViewportSize.X / 2, 0)
			elseif Config.ESP.SnaplinePosition == "Center" then
				objects.Snapline.To = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
			else -- Bottom (default)
				objects.Snapline.To = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y)
			end
			objects.Snapline.Color = Config.ESP.RainbowEnabled and Color3.fromHSV(RainbowHue, 1, 1) or Config.ESP.BoxColor
			objects.Snapline.Visible = true
		else
			objects.Snapline.Visible = false
		end
	end
end

-- Helper: Aimbot Logic (targets BODY, uses the white-dot center)
local function GetClosestTarget()
	local closestTarget, closestDist = nil, math.huge
	local center = GetAimCenter()
	for _, player in pairs(Players:GetPlayers()) do
		if player ~= LocalPlayer and player.Character then
			local part = player.Character:FindFirstChild(Config.Aimbot.TargetPart) or player.Character:FindFirstChild("HumanoidRootPart")
			if part then
				local renderPos = part:GetRenderCFrame().Position
				local sp, onScreen = Camera:WorldToViewportPoint(renderPos)
				if onScreen then
					local distToCenter = (Vector2.new(sp.X, sp.Y) - center).Magnitude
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
-- GUI CREATION
-- ==========================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "WhoamhoamGUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = CoreGui

-- 1. BLACK TOGGLE BUTTON (movable, no text)
local BlackToggleBtn = Instance.new("TextButton")
BlackToggleBtn.Name = "BlackToggleBtn"
BlackToggleBtn.Size = UDim2.new(0, 40, 0, 40)
BlackToggleBtn.Position = UDim2.new(0, 15, 0.5, -20)
BlackToggleBtn.BackgroundColor3 = Color3.new(0, 0, 0)
BlackToggleBtn.Text = ""
BlackToggleBtn.AutoButtonColor = false
BlackToggleBtn.Draggable = true -- FIX: now movable
BlackToggleBtn.Parent = ScreenGui

-- 2. Main Frame
local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.new(0, 350, 0, 400)
MainFrame.Position = UDim2.new(0.5, -175, 0.5, -200)
MainFrame.BackgroundColor3 = Color3.new(0.1, 0.1, 0.1)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Visible = false -- starts hidden, open with black button
MainFrame.Parent = ScreenGui

local MainCorner = Instance.new("UICorner")
MainCorner.CornerRadius = UDim.new(0, 8)
MainCorner.Parent = MainFrame

local TitleBar = Instance.new("Frame")
TitleBar.Size = UDim2.new(1, 0, 0, 30)
TitleBar.BackgroundColor3 = Color3.new(0.15, 0.15, 0.15)
TitleBar.BorderSizePixel = 0
TitleBar.Parent = MainFrame

local TitleCorner = Instance.new("UICorner")
TitleCorner.CornerRadius = UDim.new(0, 8)
TitleCorner.Parent = TitleBar

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(1, -40, 1, 0)
TitleLabel.Position = UDim2.new(0, 10, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "Whoamhoam v2.1"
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

local TabCorner = Instance.new("UICorner")
TabCorner.CornerRadius = UDim.new(0, 8)
TabCorner.Parent = TabsFrame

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

local function CreateToggle(name, yPos, parent, configTable, configKey)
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
	indicator.BackgroundColor3 = configTable[configKey] and Color3.new(0, 1, 0) or Color3.new(1, 0, 0)
	indicator.Parent = btn
	local indCorner = Instance.new("UICorner")
	indCorner.CornerRadius = UDim.new(1, 0)
	indCorner.Parent = indicator
	btn.MouseButton1Click:Connect(function()
		configTable[configKey] = not configTable[configKey]
		indicator.BackgroundColor3 = configTable[configKey] and Color3.new(0, 1, 0) or Color3.new(1, 0, 0)
	end)
	return btn
end

-- ESP Toggles (each on its own channel)
CreateToggle("Enable ESP", 10, ESPContent, Config.ESP, "Enabled")
CreateToggle("Box", 45, ESPContent, Config.ESP, "BoxEnabled")
CreateToggle("Health", 80, ESPContent, Config.ESP, "HealthEnabled")
CreateToggle("Studs (Distance)", 115, ESPContent, Config.ESP, "DistanceEnabled")
CreateToggle("Snaplines", 150, ESPContent, Config.ESP, "SnaplineEnabled")
CreateToggle("Rainbow Mode", 185, ESPContent, Config.ESP, "RainbowEnabled")

-- Aimbot Toggles
CreateToggle("Enable Aimbot", 10, AimbotContent, Config.Aimbot, "Enabled")
CreateToggle("Show FOV Circle", 45, AimbotContent, Config.Aimbot, "ShowFOV")

local FOVLabel = Instance.new("TextLabel")
FOVLabel.Size = UDim2.new(0.4, 0, 0, 25)
FOVLabel.Position = UDim2.new(0, 10, 0, 85)
FOVLabel.BackgroundTransparency = 1
FOVLabel.Text = "FOV Size:"
FOVLabel.TextColor3 = Color3.new(1, 1, 1)
FOVLabel.Font = Enum.Font.GothamBold
FOVLabel.TextSize = 13
FOVLabel.TextXAlignment = Enum.TextXAlignment.Left
FOVLabel.Parent = AimbotContent

local FOVInput = Instance.new("TextBox")
FOVInput.Size = UDim2.new(0.5, 0, 0, 25)
FOVInput.Position = UDim2.new(0.5, -5, 0, 85)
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
DistLabel.Position = UDim2.new(0, 10, 0, 120)
DistLabel.BackgroundTransparency = 1
DistLabel.Text = "Max Distance:"
DistLabel.TextColor3 = Color3.new(1, 1, 1)
DistLabel.Font = Enum.Font.GothamBold
DistLabel.TextSize = 13
DistLabel.TextXAlignment = Enum.TextXAlignment.Left
DistLabel.Parent = AimbotContent

local DistInput = Instance.new("TextBox")
DistInput.Size = UDim2.new(0.5, 0, 0, 25)
DistInput.Position = UDim2.new(0.5, -5, 0, 120)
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

-- FOV Circle Drawing
local FOVCircle = Drawing.new("Circle")
FOVCircle.Thickness = 1.5
FOVCircle.NumSides = 60
FOVCircle.Filled = false
FOVCircle.Color = Color3.new(1, 1, 1)

-- ==========================================
-- EVENT CONNECTIONS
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

-- Main Render Loop
RunService.RenderStepped:Connect(function()
	RainbowHue = (RainbowHue + 0.005) % 1

	-- FIX: FOV circle locked onto the white dot / crosshair
	FOVCircle.Visible = Config.Aimbot.ShowFOV
	if Config.Aimbot.ShowFOV then
		local center = GetAimCenter()
		FOVCircle.Position = center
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

print("✅ Script v2.1 loaded! Drag the black button to move it.")
