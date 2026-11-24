--!strict
-- Control global de combate por Click izquierdo para todos los enemigos.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AtacarEnemigo = Remotes:WaitForChild("AtacarEnemigo") :: RemoteEvent

local ultimoClick = 0

UserInputService.InputBegan:Connect(function(entrada, procesado)
	if procesado then
		return
	end
	if entrada.UserInputType == Enum.UserInputType.MouseButton1 then
		-- Si tiene la espada equipada, ControlArma ya envia el evento
		local char = player.Character
		if char and char:FindFirstChildOfClass("Tool") then
			return
		end

		local ahora = os.clock()
		if ahora - ultimoClick < 0.25 then
			return
		end
		ultimoClick = ahora

		AtacarEnemigo:FireServer(mouse.Target)
	end
end)