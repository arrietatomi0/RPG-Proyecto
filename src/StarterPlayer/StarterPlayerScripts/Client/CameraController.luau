-- Cámara isométrica fija, centrada en el jugador, con zoom con ruedita y
-- sacudida suave (CameraController.shake) para impactos críticos, jefes y golpes.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)

local CameraController = {}

local player = Players.LocalPlayer
local currentTarget: Vector3? = nil
local initialDistance = Config.Camera.MaxDistance
local targetDistance = initialDistance
local currentDistance = initialDistance

local shakeIntensity = 0
local shakeEndsAt = 0
local shakeDuration = 0.2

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

function CameraController.shake(intensity: number, duration: number?)
	local dur = math.max(0.05, duration or 0.18)
	local amp = math.clamp(intensity or 0.4, 0.05, 2.2)
	local now = os.clock()
	if amp >= shakeIntensity or now >= shakeEndsAt then
		shakeIntensity = amp
		shakeDuration = dur
		shakeEndsAt = now + dur
	end
end

function CameraController.start()
	player.CharacterAdded:Connect(function()
		currentTarget = nil
	end)

	UserInputService.InputChanged:Connect(function(input, _gameProcessed)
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

		local shakeOffset = Vector3.zero
		local now = os.clock()
		if now < shakeEndsAt and shakeIntensity > 0 then
			local remain = math.clamp((shakeEndsAt - now) / math.max(0.01, shakeDuration), 0, 1)
			local mag = shakeIntensity * remain * remain
			shakeOffset = Vector3.new(
				(math.random() * 2 - 1) * mag,
				(math.random() * 2 - 1) * mag * 0.6,
				(math.random() * 2 - 1) * mag
			)
		end

		local rotation = CFrame.Angles(0, math.rad(Config.Camera.YawDegrees), 0)
			* CFrame.Angles(math.rad(Config.Camera.PitchDegrees), 0, 0)
		camera.CFrame = CFrame.new((currentTarget :: Vector3) + shakeOffset) * rotation * CFrame.new(0, 0, currentDistance)
	end)
end

return CameraController
