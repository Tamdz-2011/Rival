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

local target = nil
local distance = 1000
local visibility = false
local aimbotEnabled = false
local espEnabled = false
local flyKillEnabled = false

local FlyConfig = {
	HeightOffset = 55,
	SpeedMultiplier = 2, -- 1x / 2x / 3x
	BaseVerticalGain = 5,
	BaseMaxVerticalSpeed = 60,
	BaseMoveSpeed = 32,
	FireInterval = 0.08
}

-- Giao diện UI Tamdz
if CoreGui:FindFirstChild("TamdzHub") then CoreGui.TamdzHub:Destroy() end
local parent = Instance.new("ScreenGui", (gethui and gethui()) or CoreGui)
parent.Name = "TamdzHub"
parent.ResetOnSpawn = false

local MainFrame = Instance.new("Frame", parent)
MainFrame.Size, MainFrame.Position = UDim2.new(0, 156, 0, 158), UDim2.new(0, 20, 0, 20)
MainFrame.BackgroundColor3, MainFrame.BorderSizePixel, MainFrame.Draggable, MainFrame.Active = Color3.fromRGB(20, 20, 20), 0, true, true
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 6)

-- Tiêu đề Tamdz
local Title = Instance.new("TextLabel", MainFrame)
Title.Size, Title.Position = UDim2.new(1, 0, 0, 25), UDim2.new(0, 0, 0, 0)
Title.BackgroundTransparency = 1
Title.Text, Title.TextColor3, Title.TextSize, Title.Font = "Tamdz Hub", Color3.fromRGB(255, 255, 255), 11, Enum.Font.GothamBold

local function createBtn(text, yPos)
	local btn = Instance.new("TextButton", MainFrame)
	btn.Size, btn.Position = UDim2.new(0, 140, 0, 26), UDim2.new(0, 8, 0, yPos)
	btn.BackgroundColor3, btn.BorderSizePixel = Color3.fromRGB(45, 45, 45), 0
	btn.Text, btn.TextColor3, btn.TextSize, btn.Font = text .. ": OFF", Color3.fromRGB(180, 180, 180), 10, Enum.Font.GothamSemibold
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)
	return btn
end

local AimBtn = createBtn("Aimbot [M]", 28)
local EspBtn = createBtn("ESP [P]", 58)
local FlyKillBtn = createBtn("Fly Kill [K]", 88)

local SpeedBtn = Instance.new("TextButton", MainFrame)
SpeedBtn.Size, SpeedBtn.Position = UDim2.new(0, 140, 0, 26), UDim2.new(0, 8, 0, 118)
SpeedBtn.BackgroundColor3, SpeedBtn.BorderSizePixel = Color3.fromRGB(35, 50, 65), 0
SpeedBtn.Text = "Fly Speed: " .. FlyConfig.SpeedMultiplier .. "x"
SpeedBtn.TextColor3, SpeedBtn.TextSize, SpeedBtn.Font = Color3.fromRGB(0, 210, 225), 10, Enum.Font.GothamSemibold
Instance.new("UICorner", SpeedBtn).CornerRadius = UDim.new(0, 4)

local baseY = nil

local function clearFlyVelocity()
	baseY = nil
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then
		local bv = root:FindFirstChild("Tamdz_FlyKillVel")
		if bv then bv:Destroy() end
	end
end

local function releaseMouse()
	if type(mouse1release) == "function" then
		pcall(mouse1release)
	end
end

local function setBtnVisual(btn, name, state)
	btn.BackgroundColor3 = state and Color3.fromRGB(40, 180, 90) or Color3.fromRGB(45, 45, 45)
	btn.TextColor3 = state and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(180, 180, 180)
	btn.Text = name .. ": " .. (state and "ON" or "OFF")
end

local function setFlyKill(state)
	flyKillEnabled = state
	setBtnVisual(FlyKillBtn, "Fly Kill [K]", flyKillEnabled)
	if not flyKillEnabled then
		clearFlyVelocity()
		releaseMouse()
	end
end

AimBtn.MouseButton1Click:Connect(function()
	aimbotEnabled = not aimbotEnabled
	setBtnVisual(AimBtn, "Aimbot [M]", aimbotEnabled)
end)

EspBtn.MouseButton1Click:Connect(function()
	espEnabled = not espEnabled
	setBtnVisual(EspBtn, "ESP [P]", espEnabled)
end)

FlyKillBtn.MouseButton1Click:Connect(function()
	setFlyKill(not flyKillEnabled)
end)

SpeedBtn.MouseButton1Click:Connect(function()
	FlyConfig.SpeedMultiplier = (FlyConfig.SpeedMultiplier % 3) + 1
	SpeedBtn.Text = "Fly Speed: " .. FlyConfig.SpeedMultiplier .. "x"
end)

UserInputService.InputBegan:Connect(function(input, gp)
	if gp then return end
	if input.KeyCode == Enum.KeyCode.M then
		aimbotEnabled = not aimbotEnabled
		setBtnVisual(AimBtn, "Aimbot [M]", aimbotEnabled)
	elseif input.KeyCode == Enum.KeyCode.P then
		espEnabled = not espEnabled
		setBtnVisual(EspBtn, "ESP [P]", espEnabled)
	elseif input.KeyCode == Enum.KeyCode.K then
		setFlyKill(not flyKillEnabled)
	end
end)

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

local function bite(attr) return string.byte(attr or "\0") end

local function visible(targetPart, cam)
	if not visibility then return true end
	local dir = (targetPart.Position - cam)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character, targetPart.Parent, Workspace:FindFirstChild("Debris") }
	local result = Workspace:Raycast(cam, dir.Unit * distance, params)
	return result == nil or result.Instance:IsDescendantOf(targetPart.Parent)
end

local function valid(plr, cam)
	local char = plr.Character
	if not char then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local head = char:FindFirstChild("Head")
	if not (hum and head and hum.Health > 0) then return false end
	if (head.Position - cam).Magnitude > distance then return false end

	local ours, theirs = player:GetAttribute("EnvironmentID"), plr:GetAttribute("EnvironmentID")
	if ours and theirs and bite(ours) ~= bite(theirs) then return false end

	local oursT, theirsT = player:GetAttribute("TeamID"), plr:GetAttribute("TeamID")
	if oursT and theirsT and bite(oursT) == bite(theirsT) then return false end

	return visible(head, cam)
end

local function triggerWeaponFire()
	local char = player.Character
	if not char then return end
	local tool = char:FindFirstChildOfClass("Tool")
	if tool then
		pcall(function() tool:Activate() end)
	end
	if type(mouse1press) == "function" and type(mouse1release) == "function" then
		pcall(function()
			mouse1press()
			task.wait(0.025)
			mouse1release()
		end)
	end
end

local activeFlyTarget = nil

Run.Heartbeat:Connect(function()
	camera = Workspace.CurrentCamera
	local cam = camera.CFrame.Position
	local bestScreen, bestScreenDist = nil, math.huge
	local bestWorld, bestWorldDist = nil, math.huge
	local center = camera.ViewportSize / 2

	local myChar = player.Character
	local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
	local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")

	for _, plr in Players:GetPlayers() do
		if plr ~= player then
			local char = plr.Character
			if char then
				local hl = char:FindFirstChild("TamdzESP")
				local isValid = valid(plr, cam)
				if espEnabled and isValid then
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
				else
					if hl then hl.Enabled = false end
				end

				if isValid then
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
			end
		end
	end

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
			triggerWeaponFire()
		end
	end
end)

local _idx
_idx = hookmetamethod(game, "__index", newcclosure(function(self, idx, ...)
	if (aimbotEnabled or flyKillEnabled) and target and not caller() and idx == "ViewportSize" and self == camera then
		local pos, on = convert(self, target)
		if on then
			return vec(pos.X * 2, pos.Y * 2)
		end
	end
	return _idx(self, idx, ...)
end))
