-- Oculta el avatar de Roblox del jugador para mostrar en su lugar el sprite 2D del RPG.
-- No toca Humanoid ni HumanoidRootPart: el movimiento, la vida y el combate siguen igual.
local Players = game:GetService("Players")

local AvatarService = {}

local function hideDefaultAvatar(character: Model)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			(descendant :: BasePart).Transparency = 1
		end
	end
end

local function watchCharacter(player: Player, character: Model)
	hideDefaultAvatar(character)
	character.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("BasePart") then
			(descendant :: BasePart).Transparency = 1
		end
	end)
end

function AvatarService.start()
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function(character)
			watchCharacter(player, character)
		end)
		if player.Character then
			watchCharacter(player, player.Character)
		end
	end)
	for _, player in Players:GetPlayers() do
		player.CharacterAdded:Connect(function(character)
			watchCharacter(player, character)
		end)
		if player.Character then
			watchCharacter(player, player.Character)
		end
	end
end

return AvatarService
