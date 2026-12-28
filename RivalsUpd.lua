--!native
--!optimize 2
if game.GameId ~= 6035872082 then return end

local CoreGui = game:GetService("CoreGui")
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Storage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Items = require(Storage.Modules.ItemLibrary).Items
local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera

local vec = Vector2.new
local convert = camera.WorldToViewportPoint
local caller = checkcaller
local hookmetamethod = hookmetamethod

-- ================= CẤU HÌNH CHUNG =================
local target = nil
local distance = 1000
local visibility = false
local aimbotEnabled = false
local espEnabled = false
local espLineEnabled = false
local flyKillEnabled = false

local FlyConfig = {
	HeightOffset = 55,
	SpeedMultiplier = 2, -- 1x / 2x / 3x
	BaseVerticalGain = 5,
	BaseMaxVerticalSpeed = 60,
	BaseMoveSpeed = 32,
	FireInterval = 0.08
}

-- Cấu hình Script 2 (Aim Kill)
local isHoveringEnemy = false
local isFollowingBack = false
local isUnderKilling = false
local aimAndFireEnabled = false -- Mặc định OFF (đen), bật lên xanh lá
local lockedEnemyPlayer = nil

local hoverHeight = 11
local UNDER_DISTANCE = 6
local BACK_DISTANCE = 1
local STEP_STUD = 1
local lastFireTime = 0

local baseY = nil
local activeFlyTarget = nil
local currentTab = 1

-- ================= TƯƠNG THÍCH DELTA (DRAWING / GUI / MOUSE) =================
local function getGuiParent()
	local ok, hui = pcall(function()
		return gethui and gethui()
	end)
	if ok and hui then return hui end
	local okCore, cg = pcall(function()
		return CoreGui
	end)
	if okCore and cg then return cg end
	return player:WaitForChild("PlayerGui")
end

local function safeMouseClick()
	local now = os.clock()
	if now - lastFireTime < FlyConfig.FireInterval then return end
	lastFireTime = now

	local char = player.Character
	local tool = char and char:FindFirstChildOfClass("Tool")
	if tool then
		pcall(function() tool:Activate() end)
	end

	if type(mouse1press) == "function" and type(mouse1release) == "function" then
		pcall(function()
			mouse1press()
			task.delay(0.025, function()
				pcall(mouse1release)
			end)
		end)
	elseif type(mouse1click) == "function" then
		pcall(mouse1click)
	end
end

local function releaseMouse()
	if type(mouse1release) == "function" then
		pcall(mouse1release)
	end
end

local drawingAvailable = (type(Drawing) == "table" and type(Drawing.new) == "function")
local espLines = {}
local espGuiFallback = nil

local function getOrCreateLine(plr)
	if espLines[plr] then return espLines[plr] end
	if drawingAvailable then
		local ok, line = pcall(function()
			local l = Drawing.new("Line")
			l.Visible = false
			l.Thickness = 1.5
			l.Color = Color3.fromRGB(255, 70, 70)
			return l
		end)
		if ok and line then
			espLines[plr] = { type = "drawing", obj = line }
			return espLines[plr]
		end
	end

	if not espGuiFallback then
		local sg = Instance.new("ScreenGui")
		sg.Name = "TamdzEspLines"
		sg.ResetOnSpawn = false
		sg.IgnoreGuiInset = true
		sg.Parent = getGuiParent()
		espGuiFallback = sg
	end

	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Color3.fromRGB(255, 70, 70)
	frame.BorderSizePixel = 0
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Visible = false
	frame.Parent = espGuiFallback
	espLines[plr] = { type = "frame", obj = frame }
	return espLines[plr]
end

local function hideLine(entry)
	if not entry then return end
	if entry.type == "drawing" then
		pcall(function() entry.obj.Visible = false end)
	elseif entry.type == "frame" then
		entry.obj.Visible = false
	end
end

local function setLine(plr, fromPos, toPos, color)
	local entry = getOrCreateLine(plr)
	if entry.type == "drawing" then
		pcall(function()
			entry.obj.From = fromPos
			entry.obj.To = toPos
			entry.obj.Color = color
			entry.obj.Visible = true
		end)
	elseif entry.type == "frame" then
		local delta = toPos - fromPos
		local len = delta.Magnitude
		local mid = (fromPos + toPos) * 0.5
		local angle = math.deg(math.atan2(delta.Y, delta.X))
		entry.obj.Position = UDim2.fromOffset(mid.X, mid.Y)
		entry.obj.Size = UDim2.fromOffset(math.max(len, 1), 2)
		entry.obj.Rotation = angle
		entry.obj.BackgroundColor3 = color
		entry.obj.Visible = true
	end
end

Players.PlayerRemoving:Connect(function(plr)
	local entry = espLines[plr]
	if entry then
		if entry.type == "drawing" then
			pcall(function() entry.obj:Remove() end)
		elseif entry.type == "frame" then
			entry.obj:Destroy()
		end
		espLines[plr] = nil
	end
end)

-- ================= GIAO DIỆN UI TAMDZ HUB =================
local guiParent = getGuiParent()
if guiParent:FindFirstChild("TamdzHub") then guiParent.TamdzHub:Destroy() end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "TamdzHub"
screenGui.ResetOnSpawn = false
screenGui.Parent = guiParent

local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 196, 0, 232)
MainFrame.Position = UDim2.new(0, 20, 0, 20)
MainFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Parent = screenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 6)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, 0, 0, 24)
Title.Position = UDim2.new(0, 0, 0, 0)
Title.BackgroundTransparency = 1
Title.Text = "Tamdz Hub"
Title.TextColor3 = Color3.fromRGB(255, 255, 255)
Title.TextSize = 12
Title.Font = Enum.Font.GothamBold
Title.Parent = MainFrame

-- Thanh 3 mục (Phím 5 / 6 / 7)
local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -16, 0, 24)
tabBar.Position = UDim2.new(0, 8, 0, 26)
tabBar.BackgroundTransparency = 1
tabBar.Parent = MainFrame

local function createTabBtn(text, xPos, w)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0, w, 1, 0)
	b.Position = UDim2.new(0, xPos, 0, 0)
	b.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
	b.BorderSizePixel = 0
	b.Text = text
	b.TextColor3 = Color3.fromRGB(210, 210, 210)
	b.TextSize = 10
	b.Font = Enum.Font.GothamBold
	b.Parent = tabBar
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)
	return b
end

local Tab1Btn = createTabBtn("Aim [5]", 0, 56)
local Tab2Btn = createTabBtn("Aim Kill [6]", 62, 62)
local Tab3Btn = createTabBtn("ESP [7]", 130, 50)

local function createToggleBtn(parentFrame, text, yPos, h)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, 0, 0, h or 28)
	btn.Position = UDim2.new(0, 0, 0, yPos)
	btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45) -- Đen khi OFF
	btn.BorderSizePixel = 0
	btn.Text = text .. ": OFF"
	btn.TextColor3 = Color3.fromRGB(185, 185, 185)
	btn.TextSize = 11
	btn.Font = Enum.Font.GothamSemibold
	btn.Parent = parentFrame
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)
	return btn
end

local function setToggleVisual(btn, label, state)
	btn.BackgroundColor3 = state and Color3.fromRGB(40, 180, 90) or Color3.fromRGB(45, 45, 45)
	btn.TextColor3 = state and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(185, 185, 185)
	btn.Text = label .. (state and ": ON" or ": OFF")
end

-- Mục 1: Aim (Script 1)
local Page1 = Instance.new("Frame")
Page1.Size = UDim2.new(1, -16, 1, -60)
Page1.Position = UDim2.new(0, 8, 0, 56)
Page1.BackgroundTransparency = 1
Page1.Parent = MainFrame

local AimBtn = createToggleBtn(Page1, "Aimbot [M]", 0, 30)
local EspBtn1 = createToggleBtn(Page1, "ESP [P]", 36, 30)
local FlyKillBtn = createToggleBtn(Page1, "Fly Kill [K]", 72, 30)

local SpeedBtn = Instance.new("TextButton")
SpeedBtn.Size = UDim2.new(1, 0, 0, 30)
SpeedBtn.Position = UDim2.new(0, 0, 0, 108)
SpeedBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
SpeedBtn.BorderSizePixel = 0
SpeedBtn.Text = "Fly Speed: " .. FlyConfig.SpeedMultiplier .. "x"
SpeedBtn.TextColor3 = Color3.fromRGB(220, 220, 220)
SpeedBtn.TextSize = 11
SpeedBtn.Font = Enum.Font.GothamSemibold
SpeedBtn.Parent = Page1
Instance.new("UICorner", SpeedBtn).CornerRadius = UDim.new(0, 4)

-- Mục 2: Aim Kill (Script 2)
local Page2 = Instance.new("Frame")
Page2.Size = UDim2.new(1, -16, 1, -60)
Page2.Position = UDim2.new(0, 8, 0, 56)
Page2.BackgroundTransparency = 1
Page2.Visible = false
Page2.Parent = MainFrame

local HoverBtn = createToggleBtn(Page2, "Top (B)", 0, 28)

local decBtn = Instance.new("TextButton")
decBtn.Size = UDim2.new(0, 42, 0, 28)
decBtn.Position = UDim2.new(0, 0, 0, 34)
decBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 52)
decBtn.BorderSizePixel = 0
decBtn.Text = "Z (-)"
decBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
decBtn.TextSize = 11
decBtn.Font = Enum.Font.GothamBold
decBtn.Parent = Page2
Instance.new("UICorner", decBtn).CornerRadius = UDim.new(0, 4)

local studLabel = Instance.new("TextLabel")
studLabel.Size = UDim2.new(0, 92, 0, 28)
studLabel.Position = UDim2.new(0, 44, 0, 34)
studLabel.BackgroundColor3 = Color3.fromRGB(32, 32, 36)
studLabel.BorderSizePixel = 0
studLabel.Text = tostring(hoverHeight) .. " stud"
studLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
studLabel.TextSize = 11
studLabel.Font = Enum.Font.GothamBold
studLabel.Parent = Page2
Instance.new("UICorner", studLabel).CornerRadius = UDim.new(0, 4)

local incBtn = Instance.new("TextButton")
incBtn.Size = UDim2.new(0, 42, 0, 28)
incBtn.Position = UDim2.new(0, 138, 0, 34)
incBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 52)
incBtn.BorderSizePixel = 0
incBtn.Text = "X (+)"
incBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
incBtn.TextSize = 11
incBtn.Font = Enum.Font.GothamBold
incBtn.Parent = Page2
Instance.new("UICorner", incBtn).CornerRadius = UDim.new(0, 4)

local BackBtn = createToggleBtn(Page2, "Back (V)", 68, 28)
local AimFireBtn = createToggleBtn(Page2, "Aim & Fire", 102, 28)
local UnderBtn = createToggleBtn(Page2, "Under Kill (N)", 136, 28)

-- Mục 3: ESP
local Page3 = Instance.new("Frame")
Page3.Size = UDim2.new(1, -16, 1, -60)
Page3.Position = UDim2.new(0, 8, 0, 56)
Page3.BackgroundTransparency = 1
Page3.Visible = false
Page3.Parent = MainFrame

local EspHighlightBtn = createToggleBtn(Page3, "ESP Highlight [P]", 0, 34)
local EspLineBtn = createToggleBtn(Page3, "ESP Line [L]", 42, 34)

-- ================= LOGIC CHUYỂN MỤC =================
local function setTab(idx)
	currentTab = idx
	Page1.Visible = (idx == 1)
	Page2.Visible = (idx == 2)
	Page3.Visible = (idx == 3)

	local tabs = { Tab1Btn, Tab2Btn, Tab3Btn }
	for i, b in ipairs(tabs) do
		if i == idx then
			b.BackgroundColor3 = Color3.fromRGB(40, 180, 90)
			b.TextColor3 = Color3.fromRGB(255, 255, 255)
		else
			b.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
			b.TextColor3 = Color3.fromRGB(185, 185, 185)
		end
	end
end

Tab1Btn.MouseButton1Click:Connect(function() setTab(1) end)
Tab2Btn.MouseButton1Click:Connect(function() setTab(2) end)
Tab3Btn.MouseButton1Click:Connect(function() setTab(3) end)
setTab(1)

-- ================= HÀM HỖ TRỢ & CẬP NHẬT UI =================
local function clearFlyVelocity()
	baseY = nil
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then
		local bv = root:FindFirstChild("Tamdz_FlyKillVel")
		if bv then bv:Destroy() end
	end
end

local function refreshEspUI()
	setToggleVisual(EspBtn1, "ESP [P]", espEnabled)
	setToggleVisual(EspHighlightBtn, "ESP Highlight [P]", espEnabled)
	setToggleVisual(EspLineBtn, "ESP Line [L]", espLineEnabled)
end

local function refreshAimKillUI()
	setToggleVisual(HoverBtn, "Top (B)", isHoveringEnemy)
	setToggleVisual(BackBtn, "Back (V)", isFollowingBack)
	setToggleVisual(UnderBtn, "Under Kill (N)", isUnderKilling)
	setToggleVisual(AimFireBtn, "Aim & Fire", aimAndFireEnabled)
	studLabel.Text = tostring(hoverHeight) .. " stud"
end

local function anyHoverMode()
	return isHoveringEnemy or isFollowingBack or isUnderKilling
end

local function stopHoverModes()
	isHoveringEnemy = false
	isFollowingBack = false
	isUnderKilling = false
	lockedEnemyPlayer = nil
	refreshAimKillUI()
end

local function setFlyKill(state)
	flyKillEnabled = state
	setToggleVisual(FlyKillBtn, "Fly Kill [K]", flyKillEnabled)
	if not flyKillEnabled then
		clearFlyVelocity()
		releaseMouse()
	end
end

local function isAlive(plr)
	local char = plr and plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return hum and hum.Health > 0
end

local function getCharacterRoot(plr)
	local char = plr and plr.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function getAimTargetPart(plr)
	local char = plr and plr.Character
	if not char then return nil end
	return char:FindFirstChild("Head") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("HumanoidRootPart")
end

local function bite(attr) return string.byte(attr or "\0") end

local function findNearestEnemy()
	local myRoot = getCharacterRoot(player)
	if not myRoot then return nil end
	local nearest, bestDist = nil, math.huge

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player and isAlive(plr) then
			local oursE, theirsE = player:GetAttribute("EnvironmentID"), plr:GetAttribute("EnvironmentID")
			if oursE and theirsE and bite(oursE) ~= bite(theirsE) then continue end

			local oursT, theirsT = player:GetAttribute("TeamID"), plr:GetAttribute("TeamID")
			if oursT and theirsT and bite(oursT) == bite(theirsT) then continue end
			if player.Team and plr.Team and player.Team == plr.Team then continue end

			local root = getCharacterRoot(plr)
			if root then
				local d = (root.Position - myRoot.Position).Magnitude
				if d < bestDist then
					bestDist, nearest = d, plr
				end
			end
		end
	end
	return nearest
end

local function setHoverMode(mode, state)
	if state then
		local enemy = findNearestEnemy()
		if not enemy then
			stopHoverModes()
			return
		end
		setFlyKill(false) -- Tránh xung đột FlyKill và Hover/Back/Under
		lockedEnemyPlayer = enemy
		isHoveringEnemy = (mode == "top")
		isFollowingBack = (mode == "back")
		isUnderKilling = (mode == "under")
	else
		if mode == "top" then isHoveringEnemy = false end
		if mode == "back" then isFollowingBack = false end
		if mode == "under" then isUnderKilling = false end
		if not anyHoverMode() then
			lockedEnemyPlayer = nil
			releaseMouse()
		end
	end
	refreshAimKillUI()
end

-- Sự kiện nút
AimBtn.MouseButton1Click:Connect(function()
	aimbotEnabled = not aimbotEnabled
	setToggleVisual(AimBtn, "Aimbot [M]", aimbotEnabled)
end)

EspBtn1.MouseButton1Click:Connect(function()
	espEnabled = not espEnabled
	refreshEspUI()
end)

EspHighlightBtn.MouseButton1Click:Connect(function()
	espEnabled = not espEnabled
	refreshEspUI()
end)

EspLineBtn.MouseButton1Click:Connect(function()
	espLineEnabled = not espLineEnabled
	refreshEspUI()
end)

FlyKillBtn.MouseButton1Click:Connect(function()
	setFlyKill(not flyKillEnabled)
	if flyKillEnabled then stopHoverModes() end
end)

SpeedBtn.MouseButton1Click:Connect(function()
	FlyConfig.SpeedMultiplier = (FlyConfig.SpeedMultiplier % 3) + 1
	SpeedBtn.Text = "Fly Speed: " .. FlyConfig.SpeedMultiplier .. "x"
end)

HoverBtn.MouseButton1Click:Connect(function() setHoverMode("top", not isHoveringEnemy) end)
BackBtn.MouseButton1Click:Connect(function() setHoverMode("back", not isFollowingBack) end)
UnderBtn.MouseButton1Click:Connect(function() setHoverMode("under", not isUnderKilling) end)
AimFireBtn.MouseButton1Click:Connect(function()
	aimAndFireEnabled = not aimAndFireEnabled
	refreshAimKillUI()
	if not aimAndFireEnabled then releaseMouse() end
end)

decBtn.MouseButton1Click:Connect(function()
	hoverHeight = math.clamp(hoverHeight - STEP_STUD, 1, 100)
	refreshAimKillUI()
end)

incBtn.MouseButton1Click:Connect(function()
	hoverHeight = math.clamp(hoverHeight + STEP_STUD, 1, 100)
	refreshAimKillUI()
end)

-- Phím tắt
UserInputService.InputBegan:Connect(function(input, gp)
	if gp then return end
	local k = input.KeyCode
	if k == Enum.KeyCode.Five then setTab(1)
	elseif k == Enum.KeyCode.Six then setTab(2)
	elseif k == Enum.KeyCode.Seven then setTab(3)
	elseif k == Enum.KeyCode.M then
		aimbotEnabled = not aimbotEnabled
		setToggleVisual(AimBtn, "Aimbot [M]", aimbotEnabled)
	elseif k == Enum.KeyCode.P then
		espEnabled = not espEnabled
		refreshEspUI()
	elseif k == Enum.KeyCode.L then
		espLineEnabled = not espLineEnabled
		refreshEspUI()
	elseif k == Enum.KeyCode.K then
		setFlyKill(not flyKillEnabled)
		if flyKillEnabled then stopHoverModes() end
	elseif k == Enum.KeyCode.B then
		setHoverMode("top", not isHoveringEnemy)
	elseif k == Enum.KeyCode.V then
		setHoverMode("back", not isFollowingBack)
	elseif k == Enum.KeyCode.N then
		setHoverMode("under", not isUnderKilling)
	elseif k == Enum.KeyCode.Z then
		hoverHeight = math.clamp(hoverHeight - STEP_STUD, 1, 100)
		refreshAimKillUI()
	elseif k == Enum.KeyCode.X then
		hoverHeight = math.clamp(hoverHeight + STEP_STUD, 1, 100)
		refreshAimKillUI()
	end
end)

-- ================= CHỈ SỐ VŨ KHÍ =================
local exceptions = { ["Sniper"] = true, ["Crossbow"] = true, ["Bow"] = true, ["RPG"] = true }
for name, data in pairs(Items) do
	if typeof(data) == "table" and not exceptions[name] then
		if data.ShootSpread then data.ShootSpread = 0 end
		if data.ShootAccuracy then data.ShootAccuracy = 0 end
		if data.ShootRecoil then data.ShootRecoil = 0 end
		if data.ShootCooldown then data.ShootCooldown = 0.05 end
		if data.ShootBurstCooldown then data.ShootBurstCooldown = 0.05 end
	end
end

-- ================= KIỂM TRA MỤC TIÊU =================
local function visible(targetPart, camPos)
	if not visibility then return true end
	local dir = (targetPart.Position - camPos)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character, targetPart.Parent, Workspace:FindFirstChild("Debris") }
	local result = Workspace:Raycast(camPos, dir.Unit * distance, params)
	return result == nil or result.Instance:IsDescendantOf(targetPart.Parent)
end

local function valid(plr, camPos)
	local char = plr.Character
	if not char then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local head = char:FindFirstChild("Head")
	if not (hum and head and hum.Health > 0) then return false end
	if (head.Position - camPos).Magnitude > distance then return false end

	local ours, theirs = player:GetAttribute("EnvironmentID"), plr:GetAttribute("EnvironmentID")
	if ours and theirs and bite(ours) ~= bite(theirs) then return false end

	local oursT, theirsT = player:GetAttribute("TeamID"), plr:GetAttribute("TeamID")
	if oursT and theirsT and bite(oursT) == bite(theirsT) then return false end

	return visible(head, camPos)
end

-- ================= VÒNG LẶP CHÍNH =================
Run.Heartbeat:Connect(function()
	camera = Workspace.CurrentCamera
	if not camera then return end

	local camPos = camera.CFrame.Position
	local center = camera.ViewportSize / 2
	local bestScreen, bestScreenDist = nil, math.huge
	local bestWorld, bestWorldDist = nil, math.huge

	local myChar = player.Character
	local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
	local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			local char = plr.Character
			local isValid = valid(plr, camPos)
			local hl = char and char:FindFirstChild("TamdzESP")

			if char and espEnabled and isValid then
				if not hl then
					hl = Instance.new("Highlight")
					hl.Name = "TamdzESP"
					hl.Adornee = char
					hl.FillColor = Color3.fromRGB(255, 50, 50)
					hl.OutlineColor = Color3.fromRGB(255, 255, 255)
					hl.FillTransparency = 0.5
					hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
					hl.Parent = char
				else
					hl.Enabled = true
				end
			elseif hl then
				hl.Enabled = false
			end

			if espLineEnabled and isValid then
				local root = char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Head")
				if root then
					local pos, on = convert(camera, root.Position)
					if on then
						local fromPos = Vector2.new(camera.ViewportSize.X * 0.5, camera.ViewportSize.Y)
						setLine(plr, fromPos, Vector2.new(pos.X, pos.Y), Color3.fromRGB(255, 70, 70))
					else
						hideLine(espLines[plr])
					end
				else
					hideLine(espLines[plr])
				end
			else
				hideLine(espLines[plr])
			end

			if isValid and char then
				local head = char:FindFirstChild("Head")
				if head then
					if aimbotEnabled then
						local pos, on = convert(camera, head.Position)
						if on then
							local d = (vec(pos.X, pos.Y) - center).Magnitude
							if d < bestScreenDist then
								bestScreenDist, bestScreen = d, plr
							end
						end
					end
					if flyKillEnabled and myRoot then
						local d = (head.Position - myRoot.Position).Magnitude
						if d < bestWorldDist then
							bestWorldDist, bestWorld = d, plr
						end
					end
				end
			end
		else
			hideLine(espLines[plr])
		end
	end

	-- Ưu tiên Mục 2 (Top / Back / Under Kill) nếu đang bật
	if anyHoverMode() and myRoot then
		if not lockedEnemyPlayer or not lockedEnemyPlayer.Parent or not isAlive(lockedEnemyPlayer) then
			lockedEnemyPlayer = findNearestEnemy()
			if not lockedEnemyPlayer then
				stopHoverModes()
				return
			end
		end

		local enemyRoot = getCharacterRoot(lockedEnemyPlayer)
		if enemyRoot then
			myRoot.AssemblyLinearVelocity = Vector3.zero
			myRoot.AssemblyAngularVelocity = Vector3.zero

			local aimPart = getAimTargetPart(lockedEnemyPlayer)
			local aimPos = aimPart and aimPart.Position or enemyRoot.Position

			if isFollowingBack then
				local backPos = enemyRoot.Position - (enemyRoot.CFrame.LookVector * BACK_DISTANCE)
				myRoot.CFrame = CFrame.lookAt(backPos, aimPos)
			elseif isUnderKilling then
				local underPos = enemyRoot.Position - Vector3.new(0, UNDER_DISTANCE, 0)
				myRoot.CFrame = CFrame.lookAt(underPos, aimPos)
			elseif isHoveringEnemy then
				local abovePos = enemyRoot.Position + Vector3.new(0, hoverHeight, 0)
				myRoot.CFrame = CFrame.lookAt(abovePos, enemyRoot.Position)
			end

			-- Aim & Fire hoạt động cho cả Top, Back và Under Kill
			if aimAndFireEnabled then
				camera.CFrame = CFrame.lookAt(camera.CFrame.Position, aimPos)
				target = aimPos
				safeMouseClick()
			else
				target = nil
			end
		end
		return
	end

	-- Mục 1: Fly Kill + Aimbot
	if flyKillEnabled and myRoot and myHum then
		if not baseY then baseY = myRoot.Position.Y end
		local targetY = baseY + FlyConfig.HeightOffset
		local mult = FlyConfig.SpeedMultiplier
		local maxVy = FlyConfig.BaseMaxVerticalSpeed * mult
		local vy = math.clamp((targetY - myRoot.Position.Y) * FlyConfig.BaseVerticalGain * mult, -maxVy, maxVy)

		local moveDir = myHum.MoveDirection
		local horizVel = Vector3.new(moveDir.X, 0, moveDir.Z) * (FlyConfig.BaseMoveSpeed * mult)

		local bv = myRoot:FindFirstChild("Tamdz_FlyKillVel") or Instance.new("BodyVelocity")
		bv.Name = "Tamdz_FlyKillVel"
		bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
		bv.Velocity = Vector3.new(horizVel.X, vy, horizVel.Z)
		bv.Parent = myRoot

		activeFlyTarget = bestWorld
		if bestWorld and bestWorld.Character and bestWorld.Character:FindFirstChild("Head") then
			local headPos = bestWorld.Character.Head.Position
			camera.CFrame = CFrame.lookAt(camera.CFrame.Position, headPos)
			target = headPos
		else
			target = nil
		end
	else
		activeFlyTarget = nil
		clearFlyVelocity()
		target = (aimbotEnabled and bestScreen and bestScreen.Character and bestScreen.Character:FindFirstChild("Head"))
			and bestScreen.Character.Head.Position or nil
	end
end)

task.spawn(function()
	while task.wait(FlyConfig.FireInterval) do
		if flyKillEnabled and activeFlyTarget then
			safeMouseClick()
		end
	end
end)

local _idx
_idx = hookmetamethod(game, "__index", newcclosure(function(self, idx, ...)
	if (aimbotEnabled or flyKillEnabled or (anyHoverMode() and aimAndFireEnabled)) and target and not caller() and idx == "ViewportSize" and self == camera then
		local pos, on = convert(self, target)
		if on then
			return vec(pos.X * 2, pos.Y * 2)
		end
	end
	return _idx(self, idx, ...)
end))