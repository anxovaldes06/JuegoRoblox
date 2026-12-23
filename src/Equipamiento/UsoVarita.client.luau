--!strict
-- UsoVarita (LocalScript dentro de ServerStorage.VaritaBurbujas, 2026-12-23): al hacer clic con la varita equipada
-- (Tool.Activated) este cliente sopla las burbujas al instante (AnimacionesExtra) y avisa al servidor (UsarVarita), que
-- publica el atributo AnimVarita para que los demas clientes tambien las vean (AnimacionJugadores).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local herramienta = script.Parent :: Tool
local player = Players.LocalPlayer
local UsarVarita = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("UsarVarita") :: RemoteEvent
local AnimacionesExtra = require(ReplicatedStorage:WaitForChild("AnimacionesExtra"))

local ocupadaHasta = 0

local function detener()
	local char = player.Character
	if char then
		AnimacionesExtra.detener(char, "varita")
	end
end

herramienta.Activated:Connect(function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local ahora = os.clock()
	if not char or not hum or hum.Health <= 0 or ahora < ocupadaHasta then
		return -- el servidor tambien lo limita
	end
	ocupadaHasta = ahora + AnimacionesExtra.DURACION_VARITA + 0.5
	AnimacionesExtra.soplarBurbujas(char)
	UsarVarita:FireServer()
end)

herramienta.Unequipped:Connect(detener)
herramienta.AncestryChanged:Connect(function()
	if not herramienta:IsDescendantOf(game) then
		detener()
	end
end)
player.CharacterAdded:Connect(function()
	ocupadaHasta = 0
end)
