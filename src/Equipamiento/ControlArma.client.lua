--!strict
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local herramienta = script.Parent :: Tool
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AtacarEnemigo = Remotes:WaitForChild("AtacarEnemigo") :: RemoteEvent

local equipada = false
local ultimo = 0

herramienta.Equipped:Connect(function()
	equipada = true
end)

herramienta.Unequipped:Connect(function()
	equipada = false
end)

UserInputService.InputBegan:Connect(function(entrada, procesado)
	if procesado or not equipada then
		return
	end
	if entrada.UserInputType == Enum.UserInputType.MouseButton1 then
		local ahora = os.clock()
		if ahora - ultimo < 0.2 then
			return
		end
		ultimo = ahora
		herramienta:Activate()
		AtacarEnemigo:FireServer(mouse.Target)
	end
end)