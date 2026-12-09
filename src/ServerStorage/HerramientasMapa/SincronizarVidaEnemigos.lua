--!strict
--[[
SincronizarVidaEnemigos (ModuleScript en ServerStorage.HerramientasMapa, 2026-12-04)
La vida de los enemigos la manda ReplicatedStorage.ConfigEnemigos: SistemaCombate se la aplica a cada enemigo
al empezar el juego. Pero los modelos YA COLOCADOS en el mapa guardan la vida con la que se construyeron, y
esa es la que se ve en su barra en modo Edit (la "vista previa"): por ejemplo el Golem de Cuarzo marcaba
220 / 220 y el Bandido 35 / 35, aunque en el juego tenian 1350 y 240.

Esta herramienta pone en todos los enemigos de Workspace (MapaMedieval, EnemigosMision y sueltos) la vida de
ConfigEnemigos: Humanoid.MaxHealth y Health, y el texto "X / X" de su barra (TextoVida). Se puede deshacer
con Ctrl+Z.

USO (barra de comandos, modo Edit):
  require(game.ServerStorage.HerramientasMapa.SincronizarVidaEnemigos).aplicar()
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- :Clone() para no quedarse con una version en cache del modulo si se acaba de actualizar en Edit
local ConfigEnemigos = require(ReplicatedStorage:WaitForChild("ConfigEnemigos"):Clone() :: any)

local SincronizarVidaEnemigos = {}

-- Devuelve { [tipo] = cantidad } de enemigos actualizados
function SincronizarVidaEnemigos.aplicar(): { [string]: number }
	local cuenta: { [string]: number } = {}
	local grabacion = ChangeHistoryService:TryBeginRecording("SincronizarVidaEnemigos")
	local ok, err = pcall(function()
		for _, hum in ipairs(workspace:GetDescendants()) do
			if not hum:IsA("Humanoid") then
				continue
			end
			local modelo = hum.Parent
			if not modelo or not modelo:IsA("Model") or Players:GetPlayerFromCharacter(modelo) then
				continue
			end
			local tipo = ConfigEnemigos.tipoDeModelo(modelo)
			local cfg = tipo and ConfigEnemigos.TIPOS[tipo]
			if not tipo or not cfg then
				continue
			end
			hum.MaxHealth = cfg.vidaMaxima
			hum.Health = cfg.vidaMaxima
			-- (2026-12-09) Barra unica de nombre / nivel / vida (la misma que pone el servidor al registrarlo)
			ConfigEnemigos.asegurarBarraVida(modelo, hum)
			cuenta[tipo] = (cuenta[tipo] or 0) + 1
		end
	end)
	if grabacion then
		ChangeHistoryService:FinishRecording(grabacion, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
	end
	if not ok then
		error("[SincronizarVidaEnemigos] " .. tostring(err))
	end
	local partes: { string } = {}
	for _, tipo in ipairs(ConfigEnemigos.ORDEN_DIFICULTAD) do
		local n = cuenta[tipo]
		if n then
			table.insert(partes, string.format("%s x%d = %d HP", ConfigEnemigos.TIPOS[tipo].nombreMostrar, n, ConfigEnemigos.TIPOS[tipo].vidaMaxima))
		end
	end
	print("[SincronizarVidaEnemigos] " .. (if #partes > 0 then table.concat(partes, " | ") else "no hay enemigos en Workspace"))
	return cuenta
end

return SincronizarVidaEnemigos
