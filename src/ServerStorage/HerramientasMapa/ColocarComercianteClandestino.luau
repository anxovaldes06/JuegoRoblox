--!strict
-- ColocarComercianteClandestino (HerramientasMapa, Command Bar en modo Edit, 2026-12-09; idempotente, Ctrl+Z)
--
-- Deja Workspace.NPC_ComercianteClandestino detras del mostrador del puesto de MedievalHouseWithStore,
-- construido con ServerStorage.ModeloComercianteClandestino (el mismo modulo que usa el servidor si falta):
--   * Borra TODAS las copias previas (tambien anidadas).
--   * Lo planta en el marcador "PuntoComercianteClandestino" que crea RetocarCasas dentro del puesto (posicion y
--     giro del marcador, pies en el suelo); si no existe, usa el pivote de la casa y avisa.
--   * Imprime la posicion y cuantas piezas del entorno atraviesa el NPC.
--
-- Uso (Edit):
--   require(game.ServerStorage.HerramientasMapa.ColocarComercianteClandestino:Clone()).aplicar()
-- (el :Clone() evita que require devuelva una version en cache del modulo tras actualizarlo)

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ColocarComercianteClandestino = {}

local NOMBRE_NPC = "NPC_ComercianteClandestino"
local NOMBRE_TIENDA = "MedievalHouseWithStore"
local NOMBRE_MARCADOR = "PuntoComercianteClandestino"

local function choques(modelo: Model): number
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { modelo }
	params.RespectCanCollide = true
	local n = 0
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") and d.CanCollide then
			for _, otra in ipairs(Workspace:GetPartsInPart(d, params)) do
				if otra ~= Workspace.Terrain then
					n += 1
				end
			end
		end
	end
	return n
end

function ColocarComercianteClandestino.aplicar(): Model?
	local modulo = ServerStorage:FindFirstChild("ModeloComercianteClandestino")
	if not modulo or not modulo:IsA("ModuleScript") then
		warn("[ColocarComercianteClandestino] Falta ServerStorage.ModeloComercianteClandestino (sincroniza Argon)")
		return nil
	end
	local tienda = Workspace:FindFirstChild(NOMBRE_TIENDA, true)
	if not tienda or not tienda:IsA("Model") then
		warn("[ColocarComercianteClandestino] No encuentro Workspace." .. NOMBRE_TIENDA)
		return nil
	end
	if not tienda:FindFirstChild(NOMBRE_MARCADOR, true) then
		warn("[ColocarComercianteClandestino] La tienda no tiene " .. NOMBRE_MARCADOR .. ": ejecuta antes RetocarCasas.aplicar(). Se usa el pivote de la casa.")
	end

	local Modelo = (require :: any)(modulo:Clone())
	local grabacion = ChangeHistoryService:TryBeginRecording("ColocarComercianteClandestino")
	local ok, resultado = pcall(function()
		local borrados = 0
		for _, d in ipairs(Workspace:GetDescendants()) do
			if d.Name == NOMBRE_NPC and d:IsA("Model") then
				d:Destroy()
				borrados += 1
			end
		end
		local npc: Model = Modelo.construir(Modelo.punto(tienda))
		npc.Parent = Workspace
		local piezas, ancladas = 0, 0
		for _, d in ipairs(npc:GetDescendants()) do
			if d:IsA("BasePart") then
				piezas += 1
				if d.Anchored then
					ancladas += 1
				end
			end
		end
		local pivote = npc:GetPivot()
		print(
			string.format(
				"[ColocarComercianteClandestino] %s colocado en (%.2f, %.2f, %.2f) mirando (%.2f, %.2f, %.2f) · %d piezas (%d ancladas) · %d copias previas borradas · %d choques con colision",
				NOMBRE_NPC,
				pivote.Position.X,
				pivote.Position.Y,
				pivote.Position.Z,
				pivote.LookVector.X,
				pivote.LookVector.Y,
				pivote.LookVector.Z,
				piezas,
				ancladas,
				borrados,
				choques(npc)
			)
		)
		if type(Modelo.verificar) == "function" then
			local okV, r = pcall(Modelo.verificar, npc)
			print("[ColocarComercianteClandestino] verificar() = " .. tostring(if okV then r else ("error: " .. tostring(r))))
		end
		return npc
	end)
	if grabacion then
		ChangeHistoryService:FinishRecording(
			grabacion,
			if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
		)
	end
	if not ok then
		warn("[ColocarComercianteClandestino] Error: " .. tostring(resultado))
		return nil
	end
	return resultado
end

return ColocarComercianteClandestino
