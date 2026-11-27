--!strict
--[[
ColocarNPCsChozas: deja en modo Edit los NPC Medico Brujo y Demoledor en sus casas, como el
Herrero, el Mercader, el Cazador y el Alquimista (directamente en Workspace, para verlos en el
explorador y en la vista 3D sin dar Play).

USO (Command Bar, Edit):
  loadstring(game.ServerStorage.HerramientasMapa.ColocarNPCsChozas.Source)()
Se puede deshacer con Ctrl+Z. Es idempotente: si ya existe Workspace.NPC_MedicoBrujo o
Workspace.NPC_Demoledor lo sustituye.

Sitios:
  * Medico Brujo -> delante de la Choza Grande (fachada -Z), a la izquierda de la puerta.
  * Demoledor    -> fuera de la puerta de la Choza del Minero (malla PuertaVerde), mirando al camino.
Los calcula ModeloMedicoBrujo.punto(casa) / ModeloDemoledor.punto(casa), los mismos que usa el
servidor cuando no hay copia estatica. El servidor (SistemaNPCsChozas) adopta estos modelos tal cual.
Tras reconstruir el mapa o mover las chozas, vuelve a ejecutarla.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

type Entrada = {
	npc: string,
	casa: string,
	modelo: string,
}

local NPCS: { Entrada } = {
	{ npc = "NPC_MedicoBrujo", casa = "ChozaGrande", modelo = "ModeloMedicoBrujo" },
	{ npc = "NPC_Demoledor", casa = "CasaMinero", modelo = "ModeloDemoledor" },
}

local grabacion = ChangeHistoryService:TryBeginRecording("ColocarNPCsChozas")
local resumen: { string } = {}

for _, entrada in ipairs(NPCS) do
	local casa = Workspace:FindFirstChild(entrada.casa)
	if not casa or not casa:IsA("Model") then
		warn("[ColocarNPCsChozas] No existe Workspace." .. entrada.casa)
		table.insert(resumen, string.format("%s: falta Workspace.%s", entrada.npc, entrada.casa))
		continue
	end

	local modulo = ServerStorage:FindFirstChild(entrada.modelo)
	if not modulo or not modulo:IsA("ModuleScript") then
		warn("[ColocarNPCsChozas] No existe ServerStorage." .. entrada.modelo)
		table.insert(resumen, string.format("%s: falta ServerStorage.%s", entrada.npc, entrada.modelo))
		continue
	end

	-- Quitar la copia anterior, este en Workspace o anidada en la casa.
	local anterior = Workspace:FindFirstChild(entrada.npc)
	if anterior then
		anterior:Destroy()
	end
	local anidado = casa:FindFirstChild(entrada.npc, true)
	if anidado then
		anidado:Destroy()
	end

	local Modelo = require(modulo) :: any
	local modelo = Modelo.construir(Modelo.punto(casa :: Model)) :: Model
	modelo.Parent = Workspace

	local piezas = 0
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			piezas += 1
		end
	end
	local cf = modelo:GetPivot()
	local mensaje = string.format(
		"[ColocarNPCsChozas] %s en Workspace (%.2f, %.2f, %.2f): %d piezas, etiqueta=%s",
		entrada.npc,
		cf.Position.X,
		cf.Position.Y,
		cf.Position.Z,
		piezas,
		tostring(modelo:FindFirstChildWhichIsA("BillboardGui", true) ~= nil)
	)
	print(mensaje)
	table.insert(resumen, mensaje)
end

if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, Enum.FinishRecordingOperation.Commit)
end

local texto = table.concat(resumen, "\n")
return texto
