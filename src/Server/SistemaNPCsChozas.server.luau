--!strict
-- SistemaNPCsChozas: deja en el mapa los NPC Medico Brujo (Choza Grande) y Demoledor (Choza del
-- Minero). Si existen en Workspace (los crea ColocarNPCsChozas en Edit) los adopta; si no, los
-- construye al arrancar con ServerStorage.ModeloMedicoBrujo / ModeloDemoledor. Ambos modelos ya
-- incluyen la etiqueta BillboardGui con el nombre sobre la cabeza y su ProximityPrompt, igual que
-- el Alquimista y los NPC de la plaza. No tienen Humanoid, asi que el combate y la IA los ignoran.

local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

type Entrada = {
	npc: string,
	casa: string,
	modelo: string,
	prompt: string,
}

local NPCS: { Entrada } = {
	{ npc = "NPC_MedicoBrujo", casa = "ChozaGrande", modelo = "ModeloMedicoBrujo", prompt = "HablarMedicoBrujo" },
	{ npc = "NPC_Demoledor", casa = "CasaMinero", modelo = "ModeloDemoledor", prompt = "HablarDemoledor" },
}

local function preparar(entrada: Entrada): Model?
	local existente = Workspace:FindFirstChild(entrada.npc, true)
	if existente and existente:IsA("Model") then
		if existente.Parent ~= Workspace then
			existente.Parent = Workspace -- las copias antiguas podian quedar dentro de la choza
		end
		if not existente:FindFirstChild(entrada.prompt, true) then
			warn(string.format("[SistemaNPCsChozas] %s no tiene el ProximityPrompt %s", entrada.npc, entrada.prompt))
		end
		return existente
	end

	local casa = Workspace:FindFirstChild(entrada.casa)
	if not casa or not casa:IsA("Model") then
		warn(string.format("[SistemaNPCsChozas] No existe Workspace.%s ni %s", entrada.casa, entrada.npc))
		return nil
	end

	local modulo = ServerStorage:FindFirstChild(entrada.modelo)
	if not modulo or not modulo:IsA("ModuleScript") then
		warn("[SistemaNPCsChozas] No existe ServerStorage." .. entrada.modelo)
		return nil
	end

	local Modelo = require(modulo) :: any
	local modelo = Modelo.construir(Modelo.punto(casa)) :: Model
	modelo.Parent = Workspace
	local cf = modelo:GetPivot()
	print(
		string.format(
			"[SistemaNPCsChozas] %s construido en (%.2f, %.2f, %.2f) junto a %s",
			entrada.npc,
			cf.Position.X,
			cf.Position.Y,
			cf.Position.Z,
			entrada.casa
		)
	)
	return modelo
end

for _, entrada in ipairs(NPCS) do
	preparar(entrada)
end
