-- Cámara isométrica fija, siempre centrada en el jugador.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)

local CameraController = {}

local player = Players.LocalPlayer
local currentTarget: Vector3? = nil
-- El juego arranca con el zoom mas alejado configurado.
local initialDistance = Config.Camera.MaxDistance
local targetDistance = initialDistance
local currentDistance = initialDistance

local function getRoot(): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	return root :: BasePart?
end

local function ensureCameraSettings(camera: Camera)
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	if camera.FieldOfView ~= Config.Camera.FieldOfView then
		camera.FieldOfView = Config.Camera.FieldOfView
	end
	if UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
	if not UserInputService.MouseIconEnabled then
		UserInputService.MouseIconEnabled = true
	end
end

function CameraController.start()
	player.CharacterAdded:Connect(function()
		currentTarget = nil
	end)

	-- Ruedita del mouse: acercar / alejar dentro de los límites.
	UserInputService.InputChanged:Connect(function(input, gameProcessed)
		if input.UserInputType ~= Enum.UserInputType.MouseWheel then
			return
		end
		local delta = input.Position.Z
		if delta > 0 then
			targetDistance -= Config.Camera.ZoomStep
		elseif delta < 0 then
			targetDistance += Config.Camera.ZoomStep
		end
		targetDistance = math.clamp(targetDistance, Config.Camera.MinDistance, Config.Camera.MaxDistance)
	end)

	RunService:BindToRenderStep("IsoCamera", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		ensureCameraSettings(camera)

		local root = getRoot()
		if not root then
			return
		end

		local target = root.Position + Vector3.new(0, Config.Camera.TargetHeight, 0)
		if currentTarget then
			local alpha = 1 - math.exp(-Config.Camera.FollowSmoothing * dt)
			currentTarget = currentTarget:Lerp(target, alpha)
		else
			currentTarget = target
		end

		currentDistance += (targetDistance - currentDistance) * (1 - math.exp(-12 * dt))

		local rotation = CFrame.Angles(0, math.rad(Config.Camera.YawDegrees), 0)
			* CFrame.Angles(math.rad(Config.Camera.PitchDegrees), 0, 0)
		camera.CFrame = CFrame.new(currentTarget) * rotation * CFrame.new(0, 0, currentDistance)
	end)
end

return CameraController
