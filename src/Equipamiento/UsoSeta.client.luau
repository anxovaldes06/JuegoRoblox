--!strict
-- UsoSeta (LocalScript dentro de ServerStorage.SetaMisteriosa, 2026-12-22): clic con la seta en la mano = comersela
-- (AnimacionesExtra.comerSeta, al instante en este cliente) y pedir al servidor el mareo de colores, que empieza con el
-- primer mordisco. No se gasta. El servidor valida el uso y publica AnimSeta para que los demas vean la animacion.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimacionesExtra = require(ReplicatedStorage:WaitForChild("AnimacionesExtra"))
local MisionMinero = require(ReplicatedStorage:WaitForChild("MisionMinero"))
local herramienta = script.Parent :: Tool
local UsarSeta = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(MisionMinero.REMOTE_USAR_SETA) :: RemoteEvent

local ocupadoHasta = 0

herramienta.Activated:Connect(function()
	local personaje = Players.LocalPlayer.Character
	local hum = personaje and personaje:FindFirstChildOfClass("Humanoid")
	if not personaje or not hum or hum.Health <= 0 or os.clock() < ocupadoHasta then
		return
	end
	ocupadoHasta = os.clock() + MisionMinero.ENFRIAMIENTO_SETA + 0.1
	AnimacionesExtra.comerSeta(personaje)
	UsarSeta:FireServer()
end)

herramienta.Unequipped:Connect(function()
	local personaje = Players.LocalPlayer.Character
	if personaje then
		AnimacionesExtra.detener(personaje, "seta")
	end
end)
