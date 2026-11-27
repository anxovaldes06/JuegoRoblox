--!strict
--[[
ColocarNPCAlquimista: deja el NPC Alquimista ya colocado en modo Edit, como el Herrero, el Mercader
y el Cazador (los cuatro directamente en Workspace), para que se vea en el explorador y en la vista 3D
sin tener que dar Play. El NPC que crea SistemaAlquimista en runtime es exactamente el mismo modelo.

USO (Command Bar, Edit):
  loadstring(game.ServerStorage.HerramientasMapa.ColocarNPCAlquimista.Source)()
Se puede deshacer con Ctrl+Z. Es idempotente: si ya existe Workspace.NPC_Alquimista lo sustituye.

El sitio lo decide ModeloAlquimista.punto(CasaAlquimista): el marcador invisible
CasaAlquimista.PuntoAlquimista (delante de la puerta) y un rayo al suelo, igual que usa el servidor
cuando no hay copia estatica. Mueve el marcador y vuelve a ejecutar esta herramienta para recolocarlo.
Tras reconstruir el mapa o ejecutar EscalarEntorno/ColocarCasaAlquimista, vuelve a ejecutarla.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local NOMBRE_CASA = "CasaAlquimista"
local NOMBRE_NPC = "NPC_Alquimista"

local casa = Workspace:FindFirstChild(NOMBRE_CASA)
if not casa or not casa:IsA("Model") then
	warn("[ColocarNPCAlquimista] No existe Workspace." .. NOMBRE_CASA)
	return "sin casa"
end

local ModeloAlquimista = require(ServerStorage:WaitForChild("ModeloAlquimista"))
local grabacion = ChangeHistoryService:TryBeginRecording("ColocarNPCAlquimista")

-- Quitar tanto la copia estatica anterior como una posible copia anidada en la casa.
local anterior = Workspace:FindFirstChild(NOMBRE_NPC)
if anterior then
	anterior:Destroy()
end
local anidado = casa:FindFirstChild(NOMBRE_NPC, true)
if anidado then
	anidado:Destroy()
end

local modelo = ModeloAlquimista.construir(ModeloAlquimista.punto(casa :: Model))
modelo.Parent = Workspace

if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, Enum.FinishRecordingOperation.Commit)
end

local piezas = 0
for _, d in ipairs(modelo:GetDescendants()) do
	if d:IsA("BasePart") then
		piezas += 1
	end
end
local cf = modelo:GetPivot()
local mensaje = string.format(
	"[ColocarNPCAlquimista] %s creado en Workspace (%.2f, %.2f, %.2f): %d piezas, prompt=%s",
	NOMBRE_NPC,
	cf.Position.X,
	cf.Position.Y,
	cf.Position.Z,
	piezas,
	tostring(modelo:FindFirstChild("HablarAlquimista", true) ~= nil)
)
print(mensaje)
return mensaje
