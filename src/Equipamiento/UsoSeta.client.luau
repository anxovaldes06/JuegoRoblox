--!strict
-- UsoSeta (LocalScript dentro de ServerStorage.SetaMisteriosa, 2026-12-22): clic con la seta en la mano = pedir al
-- servidor que active el mareo de colores. No se gasta. El servidor valida el uso y el cliente EfectoSeta lo dibuja.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MisionMinero = require(ReplicatedStorage:WaitForChild("MisionMinero"))
local herramienta = script.Parent :: Tool
local UsarSeta = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(MisionMinero.REMOTE_USAR_SETA) :: RemoteEvent

herramienta.Activated:Connect(function()
	UsarSeta:FireServer()
end)
