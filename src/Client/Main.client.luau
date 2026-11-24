--!strict
-- Control global de combate por Click izquierdo y defensa con Escudo por Click derecho.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AtacarEnemigo = Remotes:WaitForChild("AtacarEnemigo") :: RemoteEvent
local UsarEscudo = Remotes:WaitForChild("UsarEscudo") :: RemoteEvent

local ultimoClickIzq = 0
local ultimoClickDer = 0

UserInputService.InputBegan:Connect(function(entrada, procesado)
	if procesado then
		return
	end

	if entrada.UserInputType == Enum.UserInputType.MouseButton1 then
		-- Si tiene la espada equipada, ControlArma ya envia el ataque
		local char = player.Character
		if char and char:FindFirstChildOfClass("Tool") then
			return
		end

		local ahora = os.clock()
		if ahora - ultimoClickIzq < 0.25 then
			return
		end
		ultimoClickIzq = ahora

		AtacarEnemigo:FireServer(mouse.Target)
	elseif entrada.UserInputType == Enum.UserInputType.MouseButton2 then
		local ahora = os.clock()
		if ahora - ultimoClickDer < 0.25 then
			return
		end
		ultimoClickDer = ahora

		UsarEscudo:FireServer()
	end
end)