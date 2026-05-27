local CoreGui = game:GetService("CoreGui")
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local TeleportService = game:GetService("TeleportService")
local Lighting = game:GetService("Lighting")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local FOLDER_NAME = "KickPrompt"
local AUTO_FILES = {
	AutoRejoin = FOLDER_NAME .. "/AutoRejoin.txt",
	AutoHop = FOLDER_NAME .. "/AutoHop.txt",
	AutoSmallHop = FOLDER_NAME .. "/AutoSmallHop.txt",
	AutoLeave = FOLDER_NAME .. "/AutoLeave.txt",
	AutoClose = FOLDER_NAME .. "/AutoClose.txt",
}

local function ensureFolder()
	if not isfolder(FOLDER_NAME) then
		makefolder(FOLDER_NAME)
	end
end

local function saveAutoState(name, state)
	ensureFolder()
	writefile(AUTO_FILES[name], state and "true" or "false")
end

local function loadAutoState(name)
	ensureFolder()
	if isfile(AUTO_FILES[name]) then
		local content = readfile(AUTO_FILES[name])
		return content == "true"
	end
	return false
end

local function deleteAutoFile(name)
	ensureFolder()
	if isfile(AUTO_FILES[name]) then
		writefile(AUTO_FILES[name], "false")
	end
end

local currentKickReason = ""

GuiService.ErrorMessageChanged:Connect(function(errorMessage)
	if errorMessage and errorMessage ~= "" then
		local reason = string.match(errorMessage, "^(.-)%s*%(Error Code:") or string.match(errorMessage, "^(.-)%s*%d+$") or errorMessage
		currentKickReason = reason or errorMessage
	end
end)

local function protectHumanoid()
	RunService.Heartbeat:Connect(function()
		local character = LocalPlayer.Character
		if not character then return end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			if not humanoid.Parent then
				humanoid = Instance.new("Humanoid")
				humanoid.Parent = character
				local humanoidRootPart = character:FindFirstChild("HumanoidRootPart")
				if humanoidRootPart then humanoid.RootPart = humanoidRootPart end
			end
			if humanoid:GetState() == Enum.HumanoidStateType.Dead or humanoid.WalkSpeed <= 0 then
				humanoid.WalkSpeed = 16
				humanoid.JumpPower = 50
			end
		end
	end)
end

local function createBlur()
	local blur = Instance.new("BlurEffect")
	blur.Name = "CustomDisconnectBlur"
	blur.Size = 0
	blur.Parent = Lighting
	TweenService:Create(blur, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Size = 40}):Play()
	return blur
end

local function removeBlur()
	local blur = Lighting:FindFirstChild("CustomDisconnectBlur")
	if blur then
		local t = TweenService:Create(blur, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Size = 0})
		t:Play()
		t.Completed:Connect(function() blur:Destroy() end)
	end
end

local function animateButton(btn, isHighlighted)
	local defaultColor = isHighlighted and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(35, 35, 35)
	local hoverColor = isHighlighted and Color3.fromRGB(220, 220, 220) or Color3.fromRGB(55, 55, 55)
	local pressColor = isHighlighted and Color3.fromRGB(180, 180, 180) or Color3.fromRGB(25, 25, 25)

	btn.MouseEnter:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {BackgroundColor3 = hoverColor}):Play()
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {BackgroundColor3 = defaultColor}):Play()
	end)
	btn.MouseButton1Down:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {BackgroundColor3 = pressColor}):Play()
	end)
	btn.MouseButton1Up:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {BackgroundColor3 = hoverColor}):Play()
	end)
end

local function startCFrameMovement()
	local WALK_SPEED = 16
	local GRAVITY = 196.2
	local JUMP_VELOCITY = 50
	local GROUND_RAY_DIST = 3.6
	local GROUND_SNAP_OFFSET = 0.05

	local verticalVel = 0
	local isGrounded = false
	local canJump = true
	local jumpCooldown = 0.25
	local lastJumpTime = 0

	local joystickInput = nil
	local joystickCenter = Vector2.new()
	local joystickRadius = 60
	local rawDir = Vector2.new()

	local mobileGui = Instance.new("ScreenGui")
	mobileGui.Name = "MobileControls"
	mobileGui.ResetOnSpawn = false
	mobileGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	mobileGui.Parent = CoreGui

	local outerRing = Instance.new("Frame")
	outerRing.Size = UDim2.new(0, 130, 0, 130)
	outerRing.Position = UDim2.new(0.05, 0, 0.62, 0)
	outerRing.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	outerRing.BackgroundTransparency = 0.75
	outerRing.BorderSizePixel = 0
	outerRing.Parent = mobileGui

	Instance.new("UICorner", outerRing).CornerRadius = UDim.new(1, 0)

	local stroke = Instance.new("UIStroke", outerRing)
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Transparency = 0.3
	stroke.Thickness = 2

	local thumb = Instance.new("ImageLabel")
	thumb.Size = UDim2.new(0, 56, 0, 56)
	thumb.Position = UDim2.new(0.5, -28, 0.5, -28)
	thumb.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	thumb.BackgroundTransparency = 0.35
	thumb.BorderSizePixel = 0
	thumb.Image = "rbxasset://textures/ui/TouchControlsSheet.png"
	thumb.ImageRectOffset = Vector2.new(1, 1)
	thumb.ImageRectSize = Vector2.new(144, 144)
	thumb.ImageTransparency = 0.15
	thumb.Parent = outerRing

	Instance.new("UICorner", thumb).CornerRadius = UDim.new(1, 0)

	local function getCharParts()
		local character = LocalPlayer.Character
		if not character then return nil, nil, nil end
		local hrp = character:FindFirstChild("HumanoidRootPart")
		local hum = character:FindFirstChildOfClass("Humanoid")
		return hrp, hum, character
	end

	local function groundCheck(character, hrp)
		local rp = RaycastParams.new()
		rp.FilterDescendantsInstances = {character}
		rp.FilterType = Enum.RaycastFilterType.Exclude
		return workspace:Raycast(hrp.Position, Vector3.new(0, -GROUND_RAY_DIST, 0), rp)
	end

	local function setupCharacter(character)
		local hrp = character:WaitForChild("HumanoidRootPart")
		local hum = character:FindFirstChildOfClass("Humanoid")
		if hrp then
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
		end
		if hum then
			hum.PlatformStand = true
			hum.AutoRotate = false
			hum.WalkSpeed = 0
			hum.JumpPower = 0
		end
		verticalVel = 0
		isGrounded = false
	end

	if LocalPlayer.Character then
		setupCharacter(LocalPlayer.Character)
	end
	LocalPlayer.CharacterAdded:Connect(setupCharacter)

	outerRing.InputBegan:Connect(function(input)
		if joystickInput then return end
		if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		joystickInput = input
		joystickCenter = Vector2.new(
			outerRing.AbsolutePosition.X + outerRing.AbsoluteSize.X / 2,
			outerRing.AbsolutePosition.Y + outerRing.AbsoluteSize.Y / 2
		)
		rawDir = Vector2.new()
	end)

	UserInputService.InputChanged:Connect(function(input)
		if input ~= joystickInput then return end
		local pos = Vector2.new(input.Position.X, input.Position.Y)
		local delta = pos - joystickCenter
		local dist = delta.Magnitude
		local clamped = dist > joystickRadius and delta.Unit * joystickRadius or delta
		thumb.Position = UDim2.new(0.5, clamped.X - 28, 0.5, clamped.Y - 28)
		rawDir = dist > 8 and (clamped / joystickRadius) or Vector2.new()
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input ~= joystickInput then return end
		joystickInput = nil
		rawDir = Vector2.new()
		thumb.Position = UDim2.new(0.5, -28, 0.5, -28)
	end)

	local function doJump()
		if not canJump then return end
		if os.clock() - lastJumpTime < jumpCooldown then return end
		local hrp, hum, character = getCharParts()
		if not hrp or not hum or not character then return end
		local hit = groundCheck(character, hrp)
		if not hit then return end
		verticalVel = JUMP_VELOCITY
		isGrounded = false
		canJump = false
		lastJumpTime = os.clock()
		task.delay(jumpCooldown, function() canJump = true end)
	end

	UserInputService.JumpRequest:Connect(doJump)

	local currentYaw = 0

	RunService.Stepped:Connect(function(_, dt)
		local hrp, hum, character = getCharParts()
		if not hrp or not hum or not character then return end

		local camera = workspace.CurrentCamera
		if not camera then return end

		local hit = groundCheck(character, hrp)
		isGrounded = hit ~= nil

		local pos = hrp.Position

		if isGrounded then
			local groundY = hit.Position.Y + hrp.Size.Y / 2 + GROUND_SNAP_OFFSET
			if verticalVel < 0 then
				verticalVel = 0
			end
			if pos.Y < groundY + 0.05 then
				pos = Vector3.new(pos.X, groundY, pos.Z)
			end
		else
			verticalVel = verticalVel - GRAVITY * dt
		end

		local moveDir = Vector3.new()

		if rawDir.Magnitude > 0.05 then
			local flatLook = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
			local flatRight = camera.CFrame.RightVector * Vector3.new(1, 0, 1)

			if flatLook.Magnitude > 0.01 and flatRight.Magnitude > 0.01 then
				flatLook = flatLook.Unit
				flatRight = flatRight.Unit
				local world = flatRight * rawDir.X + flatLook * (-rawDir.Y)
				if world.Magnitude > 0.01 then
					moveDir = world.Unit * math.min(rawDir.Magnitude, 1)
				end
			end
		end

		local horizontalDelta = moveDir * WALK_SPEED * dt
		local verticalDelta = verticalVel * dt

		local newPos = Vector3.new(
			pos.X + horizontalDelta.X,
			pos.Y + verticalDelta,
			pos.Z + horizontalDelta.Z
		)

		if moveDir.Magnitude > 0.01 then
			local targetYaw = math.atan2(-moveDir.X, -moveDir.Z)
			local diff = math.atan2(math.sin(targetYaw - currentYaw), math.cos(targetYaw - currentYaw))
			currentYaw = currentYaw + diff * math.min(dt * 18, 1)
		end

		hrp.CFrame = CFrame.new(newPos) * CFrame.Angles(0, currentYaw, 0)
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero

		pcall(function()
			hum:Move(moveDir, false)
		end)
	end)
end

local function createCustomPrompt()
	local blur = createBlur()

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "CustomDisconnectGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = CoreGui

	local mainFrame = Instance.new("Frame")
	mainFrame.Name = "MainFrame"
	mainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	mainFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
	mainFrame.Size = UDim2.new(0, 260, 0, 0)
	mainFrame.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
	mainFrame.BackgroundTransparency = 1
	mainFrame.BorderSizePixel = 0
	mainFrame.ClipsDescendants = true
	mainFrame.Parent = screenGui

	local uiCorner = Instance.new("UICorner")
	uiCorner.CornerRadius = UDim.new(0, 10)
	uiCorner.Parent = mainFrame

	local uiStroke = Instance.new("UIStroke")
	uiStroke.Color = Color3.fromRGB(60, 60, 60)
	uiStroke.Thickness = 1
	uiStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	uiStroke.Parent = mainFrame

	TweenService:Create(mainFrame, TweenInfo.new(0.05), {BackgroundTransparency = 0}):Play()

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseBtn"
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -8, 0, 8)
	closeBtn.Size = UDim2.new(0, 20, 0, 20)
	closeBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = "×"
	closeBtn.TextColor3 = Color3.fromRGB(180, 180, 180)
	closeBtn.TextSize = 14
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.ZIndex = 10
	closeBtn.Parent = mainFrame

	local closeBtnCorner = Instance.new("UICorner")
	closeBtnCorner.CornerRadius = UDim.new(0, 5)
	closeBtnCorner.Parent = closeBtn

	closeBtn.MouseEnter:Connect(function()
		TweenService:Create(closeBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(200, 60, 60), TextColor3 = Color3.fromRGB(255, 255, 255)}):Play()
	end)
	closeBtn.MouseLeave:Connect(function()
		TweenService:Create(closeBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(50, 50, 50), TextColor3 = Color3.fromRGB(180, 180, 180)}):Play()
	end)
	closeBtn.MouseButton1Click:Connect(function()
		removeBlur()
		TweenService:Create(mainFrame, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Size = UDim2.new(0, 260, 0, 0), Position = UDim2.new(0.5, 0, 0.6, 0)}):Play()
		task.delay(0.28, function()
			screenGui:Destroy()
			startCFrameMovement()
		end)
	end)

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "TitleLabel"
	titleLabel.Position = UDim2.new(0, 0, 0, 0)
	titleLabel.Size = UDim2.new(1, 0, 0, 38)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.Text = "Disconnected"
	titleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	titleLabel.TextSize = 15
	titleLabel.Parent = mainFrame

	local divider = Instance.new("Frame")
	divider.Position = UDim2.new(0, 15, 0, 38)
	divider.Size = UDim2.new(1, -30, 0, 1)
	divider.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
	divider.BorderSizePixel = 0
	divider.Parent = mainFrame

	local reasonHeaderLabel = Instance.new("TextLabel")
	reasonHeaderLabel.Name = "ReasonHeader"
	reasonHeaderLabel.Position = UDim2.new(0, 15, 0, 48)
	reasonHeaderLabel.Size = UDim2.new(1, -30, 0, 16)
	reasonHeaderLabel.BackgroundTransparency = 1
	reasonHeaderLabel.Font = Enum.Font.Gotham
	reasonHeaderLabel.Text = "You get kicked or banned for:"
	reasonHeaderLabel.TextColor3 = Color3.fromRGB(160, 160, 160)
	reasonHeaderLabel.TextSize = 11
	reasonHeaderLabel.TextXAlignment = Enum.TextXAlignment.Left
	reasonHeaderLabel.TextYAlignment = Enum.TextYAlignment.Center
	reasonHeaderLabel.Parent = mainFrame

	local reasonText = currentKickReason ~= "" and currentKickReason or "Unknown"

	local reasonLabel = Instance.new("TextButton")
	reasonLabel.Name = "ReasonLabel"
	reasonLabel.Position = UDim2.new(0, 15, 0, 64)
	reasonLabel.Size = UDim2.new(1, -30, 0, 22)
	reasonLabel.BackgroundTransparency = 1
	reasonLabel.BorderSizePixel = 0
	reasonLabel.Font = Enum.Font.GothamBold
	reasonLabel.Text = reasonText
	reasonLabel.TextColor3 = Color3.fromRGB(220, 220, 220)
	reasonLabel.TextSize = 12
	reasonLabel.TextWrapped = true
	reasonLabel.TextXAlignment = Enum.TextXAlignment.Left
	reasonLabel.TextYAlignment = Enum.TextYAlignment.Center
	reasonLabel.AutoButtonColor = false
	reasonLabel.Parent = mainFrame

	local holdThread = nil
	local isHighlighted = false

	reasonLabel.MouseButton1Down:Connect(function()
		holdThread = task.delay(0.5, function()
			if setclipboard then
				setclipboard(reasonLabel.Text)
			end
			isHighlighted = true
			TweenService:Create(reasonLabel, TweenInfo.new(0.2), {TextColor3 = Color3.fromRGB(80, 220, 80)}):Play()
		end)
	end)

	reasonLabel.MouseButton1Up:Connect(function()
		if holdThread then
			task.cancel(holdThread)
			holdThread = nil
		end
		if isHighlighted then
			task.delay(1.5, function()
				TweenService:Create(reasonLabel, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {TextColor3 = Color3.fromRGB(80, 220, 80)}):Play()
				task.wait(0.1)
				TweenService:Create(reasonLabel, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {TextColor3 = Color3.fromRGB(220, 220, 220)}):Play()
				isHighlighted = false
			end)
		end
	end)

	reasonLabel.MouseLeave:Connect(function()
		if holdThread then
			task.cancel(holdThread)
			holdThread = nil
		end
	end)

	local divider2 = Instance.new("Frame")
	divider2.Position = UDim2.new(0, 15, 0, 92)
	divider2.Size = UDim2.new(1, -30, 0, 1)
	divider2.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
	divider2.BorderSizePixel = 0
	divider2.Parent = mainFrame

	local scrollFrame = Instance.new("ScrollingFrame")
	scrollFrame.Name = "ButtonScroll"
	scrollFrame.Position = UDim2.new(0, 12, 0, 101)
	scrollFrame.Size = UDim2.new(1, -24, 0, 46)
	scrollFrame.BackgroundTransparency = 1
	scrollFrame.BorderSizePixel = 0
	scrollFrame.ScrollBarThickness = 0
	scrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
	scrollFrame.ScrollingDirection = Enum.ScrollingDirection.X
	scrollFrame.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	scrollFrame.Parent = mainFrame

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Horizontal
	listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	listLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	listLayout.Padding = UDim.new(0, 6)
	listLayout.Parent = scrollFrame

	local uiPadding = Instance.new("UIPadding")
	uiPadding.PaddingLeft = UDim.new(0, 2)
	uiPadding.PaddingRight = UDim.new(0, 2)
	uiPadding.Parent = scrollFrame

	local function createScrollBtn(text, highlighted)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(0, 80, 0, 32)
		btn.BackgroundColor3 = highlighted and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(35, 35, 35)
		btn.BorderSizePixel = 0
		btn.Text = text
		btn.TextColor3 = highlighted and Color3.fromRGB(10, 10, 10) or Color3.fromRGB(200, 200, 200)
		btn.TextSize = 12
		btn.Font = Enum.Font.GothamBold
		btn.AutoButtonColor = false
		btn.Parent = scrollFrame

		local bc = Instance.new("UICorner")
		bc.CornerRadius = UDim.new(0, 7)
		bc.Parent = btn

		animateButton(btn, highlighted)
		return btn
	end

	local rejoinBtn = createScrollBtn("Rejoin", true)
	local hopBtn = createScrollBtn("Hop", true)
	local leaveBtn = createScrollBtn("Leave", false)
	local autoBtn = createScrollBtn("Auto", false)

	listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		scrollFrame.CanvasSize = UDim2.new(0, listLayout.AbsoluteContentSize.X + 4, 0, 0)
	end)
	scrollFrame.CanvasSize = UDim2.new(0, listLayout.AbsoluteContentSize.X + 4, 0, 0)

	local baseHeight = 154

	local hopMenu = Instance.new("Frame")
	hopMenu.Name = "HopMenu"
	hopMenu.Position = UDim2.new(0, 12, 0, 154)
	hopMenu.Size = UDim2.new(1, -24, 0, 0)
	hopMenu.BackgroundColor3 = Color3.fromRGB(22, 22, 22)
	hopMenu.BorderSizePixel = 0
	hopMenu.ClipsDescendants = true
	hopMenu.Visible = false
	hopMenu.Parent = mainFrame

	local hmCorner = Instance.new("UICorner")
	hmCorner.CornerRadius = UDim.new(0, 7)
	hmCorner.Parent = hopMenu

	local hmStroke = Instance.new("UIStroke")
	hmStroke.Color = Color3.fromRGB(50, 50, 50)
	hmStroke.Thickness = 1
	hmStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	hmStroke.Parent = hopMenu

	local normalBtn = Instance.new("TextButton")
	normalBtn.Position = UDim2.new(0, 8, 0, 8)
	normalBtn.Size = UDim2.new(1, -16, 0, 28)
	normalBtn.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
	normalBtn.BorderSizePixel = 0
	normalBtn.Text = "Normal Servers"
	normalBtn.TextColor3 = Color3.fromRGB(200, 200, 200)
	normalBtn.TextSize = 12
	normalBtn.Font = Enum.Font.GothamBold
	normalBtn.AutoButtonColor = false
	normalBtn.Parent = hopMenu

	local nbCorner = Instance.new("UICorner")
	nbCorner.CornerRadius = UDim.new(0, 6)
	nbCorner.Parent = normalBtn

	local smallBtn = Instance.new("TextButton")
	smallBtn.Position = UDim2.new(0, 8, 0, 44)
	smallBtn.Size = UDim2.new(1, -16, 0, 28)
	smallBtn.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
	smallBtn.BorderSizePixel = 0
	smallBtn.Text = "Small Servers"
	smallBtn.TextColor3 = Color3.fromRGB(200, 200, 200)
	smallBtn.TextSize = 12
	smallBtn.Font = Enum.Font.GothamBold
	smallBtn.AutoButtonColor = false
	smallBtn.Parent = hopMenu

	local sbCorner = Instance.new("UICorner")
	sbCorner.CornerRadius = UDim.new(0, 6)
	sbCorner.Parent = smallBtn

	animateButton(normalBtn, false)
	animateButton(smallBtn, false)

	local autoMenu = Instance.new("Frame")
	autoMenu.Name = "AutoMenu"
	autoMenu.Position = UDim2.new(0, 12, 0, 154)
	autoMenu.Size = UDim2.new(1, -24, 0, 0)
	autoMenu.BackgroundColor3 = Color3.fromRGB(22, 22, 22)
	autoMenu.BorderSizePixel = 0
	autoMenu.ClipsDescendants = true
	autoMenu.Visible = false
	autoMenu.Parent = mainFrame

	local amCorner = Instance.new("UICorner")
	amCorner.CornerRadius = UDim.new(0, 7)
	amCorner.Parent = autoMenu

	local amStroke = Instance.new("UIStroke")
	amStroke.Color = Color3.fromRGB(50, 50, 50)
	amStroke.Thickness = 1
	amStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	amStroke.Parent = autoMenu

	local autoOptions = {"AutoRejoin", "AutoHop", "AutoSmallHop", "AutoLeave", "AutoClose"}
	local autoToggleBtns = {}

	for i, optName in ipairs(autoOptions) do
		local yPos = 8 + (i - 1) * 38

		local optBtn = Instance.new("TextButton")
		optBtn.Name = optName .. "Btn"
		optBtn.Position = UDim2.new(0, 8, 0, yPos)
		optBtn.Size = UDim2.new(1, -16, 0, 30)
		optBtn.BorderSizePixel = 0
		optBtn.Text = optName
		optBtn.TextSize = 12
		optBtn.Font = Enum.Font.GothamBold
		optBtn.AutoButtonColor = false
		optBtn.Parent = autoMenu

		local optCorner = Instance.new("UICorner")
		optCorner.CornerRadius = UDim.new(0, 6)
		optCorner.Parent = optBtn

		local isOn = loadAutoState(optName)

		if isOn then
			optBtn.BackgroundColor3 = Color3.fromRGB(60, 180, 60)
			optBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		else
			optBtn.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
			optBtn.TextColor3 = Color3.fromRGB(200, 200, 200)
		end

		autoToggleBtns[optName] = {btn = optBtn, state = isOn}

		optBtn.MouseEnter:Connect(function()
			local s = autoToggleBtns[optName].state
			if s then
				TweenService:Create(optBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(80, 200, 80)}):Play()
			else
				TweenService:Create(optBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(55, 55, 55)}):Play()
			end
		end)
		optBtn.MouseLeave:Connect(function()
			local s = autoToggleBtns[optName].state
			if s then
				TweenService:Create(optBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(60, 180, 60)}):Play()
			else
				TweenService:Create(optBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(35, 35, 35)}):Play()
			end
		end)

		optBtn.MouseButton1Click:Connect(function()
			local current = autoToggleBtns[optName].state
			local newState = not current
			autoToggleBtns[optName].state = newState
			saveAutoState(optName, newState)
			if newState then
				TweenService:Create(optBtn, TweenInfo.new(0.2), {BackgroundColor3 = Color3.fromRGB(60, 180, 60), TextColor3 = Color3.fromRGB(255, 255, 255)}):Play()
			else
				TweenService:Create(optBtn, TweenInfo.new(0.2), {BackgroundColor3 = Color3.fromRGB(35, 35, 35), TextColor3 = Color3.fromRGB(200, 200, 200)}):Play()
			end
		end)
	end

	local autoMenuHeight = #autoOptions * 38 + 8

	local hopMenuOpen = false
	local autoMenuOpen = false

	local function setMainHeight(h)
		TweenService:Create(mainFrame, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Size = UDim2.new(0, 260, 0, h)}):Play()
	end

	local function openHopMenu()
		hopMenuOpen = true
		hopMenu.Visible = true
		hopMenu.Size = UDim2.new(1, -24, 0, 0)
		TweenService:Create(hopMenu, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Size = UDim2.new(1, -24, 0, 80)}):Play()
		setMainHeight(baseHeight + 88)
	end

	local function closeHopMenu()
		hopMenuOpen = false
		local t = TweenService:Create(hopMenu, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Size = UDim2.new(1, -24, 0, 0)})
		t:Play()
		t.Completed:Connect(function() hopMenu.Visible = false end)
		setMainHeight(baseHeight)
	end

	local function openAutoMenu()
		autoMenuOpen = true
		autoMenu.Visible = true
		autoMenu.Size = UDim2.new(1, -24, 0, 0)
		TweenService:Create(autoMenu, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Size = UDim2.new(1, -24, 0, autoMenuHeight)}):Play()
		setMainHeight(baseHeight + autoMenuHeight + 8)
	end

	local function closeAutoMenu()
		autoMenuOpen = false
		local t = TweenService:Create(autoMenu, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Size = UDim2.new(1, -24, 0, 0)})
		t:Play()
		t.Completed:Connect(function() autoMenu.Visible = false end)
		setMainHeight(baseHeight)
	end

	local countdownGui = nil
	local countdownActive = false
	local countdownThread = nil

	local function showCountdown(actionName, onComplete)
		if countdownGui then countdownGui:Destroy() end
		countdownActive = true

		countdownGui = Instance.new("Frame")
		countdownGui.Name = "CountdownOverlay"
		countdownGui.AnchorPoint = Vector2.new(0.5, 0.5)
		countdownGui.Position = UDim2.new(0.5, 0, 0.5, 0)
		countdownGui.Size = UDim2.new(1, 0, 1, 0)
		countdownGui.BackgroundColor3 = Color3.fromRGB(10, 10, 10)
		countdownGui.BackgroundTransparency = 0.1
		countdownGui.BorderSizePixel = 0
		countdownGui.ZIndex = 20
		countdownGui.Parent = mainFrame

		local cdCorner = Instance.new("UICorner")
		cdCorner.CornerRadius = UDim.new(0, 10)
		cdCorner.Parent = countdownGui

		local actionNameLabel = Instance.new("TextLabel")
		actionNameLabel.Size = UDim2.new(1, 0, 0, 40)
		actionNameLabel.Position = UDim2.new(0, 0, 0, 20)
		actionNameLabel.BackgroundTransparency = 1
		actionNameLabel.Font = Enum.Font.GothamBold
		actionNameLabel.Text = actionName
		actionNameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
		actionNameLabel.TextSize = 16
		actionNameLabel.ZIndex = 21
		actionNameLabel.Parent = countdownGui

		local countLabel = Instance.new("TextLabel")
		countLabel.Size = UDim2.new(1, 0, 0, 70)
		countLabel.Position = UDim2.new(0, 0, 0.35, 0)
		countLabel.BackgroundTransparency = 1
		countLabel.Font = Enum.Font.GothamBold
		countLabel.Text = "3"
		countLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
		countLabel.TextSize = 52
		countLabel.ZIndex = 21
		countLabel.Parent = countdownGui

		local turnOffBtn = Instance.new("TextButton")
		turnOffBtn.Size = UDim2.new(1, -40, 0, 30)
		turnOffBtn.AnchorPoint = Vector2.new(0.5, 1)
		turnOffBtn.Position = UDim2.new(0.5, 0, 1, -14)
		turnOffBtn.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
		turnOffBtn.BorderSizePixel = 0
		turnOffBtn.Text = "Turn Off"
		turnOffBtn.TextColor3 = Color3.fromRGB(200, 200, 200)
		turnOffBtn.TextSize = 12
		turnOffBtn.Font = Enum.Font.GothamBold
		turnOffBtn.AutoButtonColor = false
		turnOffBtn.ZIndex = 21
		turnOffBtn.Parent = countdownGui

		local tofCorner = Instance.new("UICorner")
		tofCorner.CornerRadius = UDim.new(0, 7)
		tofCorner.Parent = turnOffBtn

		turnOffBtn.MouseEnter:Connect(function()
			TweenService:Create(turnOffBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(50, 50, 50), TextColor3 = Color3.fromRGB(255, 255, 255)}):Play()
		end)
		turnOffBtn.MouseLeave:Connect(function()
			TweenService:Create(turnOffBtn, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(30, 30, 30), TextColor3 = Color3.fromRGB(200, 200, 200)}):Play()
		end)

		turnOffBtn.MouseButton1Click:Connect(function()
			countdownActive = false
			if countdownThread then
				task.cancel(countdownThread)
				countdownThread = nil
			end
			deleteAutoFile(actionName)
			if autoToggleBtns[actionName] then
				autoToggleBtns[actionName].state = false
				TweenService:Create(autoToggleBtns[actionName].btn, TweenInfo.new(0.2), {BackgroundColor3 = Color3.fromRGB(35, 35, 35), TextColor3 = Color3.fromRGB(200, 200, 200)}):Play()
			end
			if countdownGui then
				local cg = countdownGui
				countdownGui = nil
				TweenService:Create(cg, TweenInfo.new(0.2), {BackgroundTransparency = 1}):Play()
				task.delay(0.22, function() cg:Destroy() end)
			end
		end)

		local function animateCount(num)
			countLabel.Text = tostring(num)
			countLabel.TextTransparency = 0
			countLabel.TextSize = 52
			TweenService:Create(countLabel, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {TextSize = 40, TextTransparency = 0.3}):Play()
		end

		countdownThread = task.spawn(function()
			animateCount(3)
			task.wait(1)
			if not countdownActive then return end
			animateCount(2)
			task.wait(1)
			if not countdownActive then return end
			animateCount(1)
			task.wait(1)
			if not countdownActive then return end
			if countdownGui then
				local cg = countdownGui
				countdownGui = nil
				TweenService:Create(cg, TweenInfo.new(0.2), {BackgroundTransparency = 1}):Play()
				task.delay(0.22, function() cg:Destroy() end)
			end
			onComplete()
		end)
	end

	local function serverHop(smallOnly)
		local placeId = game.PlaceId
		local currentJobId = game.JobId
		local HttpService = game:GetService("HttpService")
		local found = nil
		local cursor = ""
		local attempts = 0

		normalBtn.Text = "Searching..."
		smallBtn.Text = "Searching..."

		while attempts < 4 and not found do
			local url = "https://games.roblox.com/v1/games/" .. placeId .. "/servers/Public?sortOrder=Asc&limit=25"
			if cursor ~= "" then url = url .. "&cursor=" .. cursor end

			local success, result = pcall(function()
				return HttpService:JSONDecode(game:HttpGet(url))
			end)

			if not success or not result or not result.data then break end

			for _, server in ipairs(result.data) do
				if server.id ~= currentJobId then
					local playing = server.playing or 0
					if smallOnly then
						if playing <= 5 then
							found = server.id
							break
						end
					else
						found = server.id
						break
					end
				end
			end

			cursor = result.nextPageCursor or ""
			if cursor == "" then break end
			attempts = attempts + 1
		end

		normalBtn.Text = "Normal Servers"
		smallBtn.Text = "Small Servers"

		if found then
			TeleportService:TeleportToPlaceInstance(placeId, found, LocalPlayer)
		end
	end

	local function checkAndRunAuto()
		for _, optName in ipairs(autoOptions) do
			if loadAutoState(optName) then
				showCountdown(optName, function()
					if optName == "AutoRejoin" then
						TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
					elseif optName == "AutoHop" then
						task.spawn(function() serverHop(false) end)
					elseif optName == "AutoSmallHop" then
						task.spawn(function() serverHop(true) end)
					elseif optName == "AutoLeave" then
						game:Shutdown()
					elseif optName == "AutoClose" then
						removeBlur()
						TweenService:Create(mainFrame, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Size = UDim2.new(0, 260, 0, 0), Position = UDim2.new(0.5, 0, 0.6, 0)}):Play()
						task.delay(0.28, function() screenGui:Destroy() end)
					end
				end)
				break
			end
		end
	end

	TweenService:Create(mainFrame, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Size = UDim2.new(0, 260, 0, baseHeight)}):Play()

	task.delay(0.35, function()
		checkAndRunAuto()
	end)

	rejoinBtn.MouseButton1Click:Connect(function()
		TweenService:Create(rejoinBtn, TweenInfo.new(0.1), {Size = UDim2.new(0, 72, 0, 28)}):Play()
		task.delay(0.1, function()
			TweenService:Create(rejoinBtn, TweenInfo.new(0.1), {Size = UDim2.new(0, 80, 0, 32)}):Play()
		end)
		task.delay(0.15, function()
			TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
		end)
	end)

	hopBtn.MouseButton1Click:Connect(function()
		TweenService:Create(hopBtn, TweenInfo.new(0.1), {Size = UDim2.new(0, 72, 0, 28)}):Play()
		task.delay(0.1, function()
			TweenService:Create(hopBtn, TweenInfo.new(0.1), {Size = UDim2.new(0, 80, 0, 32)}):Play()
		end)
		if autoMenuOpen then closeAutoMenu() end
		if hopMenuOpen then
			closeHopMenu()
		else
			openHopMenu()
		end
	end)

	leaveBtn.MouseButton1Click:Connect(function()
		TweenService:Create(leaveBtn, TweenInfo.new(0.1), {Size = UDim2.new(0, 72, 0, 28)}):Play()
		task.delay(0.1, function()
			TweenService:Create(leaveBtn, TweenInfo.new(0.1), {Size = UDim2.new(0, 80, 0, 32)}):Play()
		end)
		task.delay(0.2, function()
			game:Shutdown()
		end)
	end)

	autoBtn.MouseButton1Click:Connect(function()
		TweenService:Create(autoBtn, TweenInfo.new(0.1), {Size = UDim2.new(0, 72, 0, 28)}):Play()
		task.delay(0.1, function()
			TweenService:Create(autoBtn, TweenInfo.new(0.1), {Size = UDim2.new(0, 80, 0, 32)}):Play()
		end)
		if hopMenuOpen then closeHopMenu() end
		if autoMenuOpen then
			closeAutoMenu()
		else
			openAutoMenu()
		end
	end)

	normalBtn.MouseButton1Click:Connect(function()
		task.spawn(function() serverHop(false) end)
	end)

	smallBtn.MouseButton1Click:Connect(function()
		task.spawn(function() serverHop(true) end)
	end)
end

local function handlePrompt(child)
	if child.Name == "ErrorPrompt" or child.Name:find("Error") then
		child:Destroy()
		createCustomPrompt()
		protectHumanoid()
		return true
	elseif child.Name == "BlurEffect" then
		child:Destroy()
	end
	return false
end

local function removeKickPrompt()
	local promptOverlay = CoreGui:WaitForChild("RobloxPromptGui"):WaitForChild("promptOverlay")
	for _, child in pairs(promptOverlay:GetChildren()) do
		if handlePrompt(child) then return end
	end
	local connection
	connection = promptOverlay.ChildAdded:Connect(function(child)
		local done = handlePrompt(child)
		if done and connection then connection:Disconnect() end
		task.wait(0.1)
	end)
end

removeKickPrompt()
