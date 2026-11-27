--!strict
--[[
CrearZonaCarbon: construye (o reconstruye) la Zona de Carbon al sur del mapa en el mundo ya existente,
SIN regenerar el resto del mapa.

USO (Command Bar, modo Edit):
  loadstring(game.ServerStorage.HerramientasMapa.CrearZonaCarbon.Source)()
Se puede deshacer con Ctrl+Z. Es idempotente: si ya existe Workspace.MapaMedieval.ZonaCarbon la sustituye.

Que hace (ver ZonaCarbon):
  * Pinta el suelo de Terrain (basalto, pizarra y lava agrietada) y el camino de tierra desde el final de
    la Calle Sur; quita flores, rocas y arboles de MapaMedieval.Vegetacion que caigan dentro.
  * Crea MapaMedieval.ZonaCarbon con Formaciones (VetaCarbon_N, picables con el Pico), Decoracion
    (bocamina, pozo de brasas, columnas de basalto, fumarolas, arboles calcinados) y Enemigos (3 GolemCarbon).
  * Al dar Play, IAEnemigos y SistemaCombate registran los golems y Mineria registra las vetas.
Se carga ZonaCarbon con loadstring (y no con require) para usar siempre la version actual del modulo.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local herramientas = ServerStorage:WaitForChild("HerramientasMapa")
local modulo = herramientas:FindFirstChild("ZonaCarbon")
if not modulo or not modulo:IsA("ModuleScript") then
	error("[CrearZonaCarbon] Falta ServerStorage.HerramientasMapa.ZonaCarbon")
end
local mapa = Workspace:FindFirstChild("MapaMedieval")
if not mapa then
	error("[CrearZonaCarbon] No existe Workspace.MapaMedieval (construye antes el mapa)")
end

local cargar, err = loadstring((modulo :: ModuleScript).Source, "=ZonaCarbon")
if not cargar then
	error("[CrearZonaCarbon] error de compilacion en ZonaCarbon: " .. tostring(err))
end
local ZonaCarbon = (cargar :: any)()

local grabacion = ChangeHistoryService:TryBeginRecording("CrearZonaCarbon")
local t0 = os.clock()
local ok, resultado = pcall(function()
	return ZonaCarbon.construir(mapa, { camino = true, limpiarVegetacion = true, pintarSuelo = true })
end)
if grabacion then
	ChangeHistoryService:FinishRecording(
		grabacion,
		if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
	)
end
if not ok then
	error("[CrearZonaCarbon] " .. tostring(resultado))
end

local zona = resultado :: Folder
local piezas, vetas, golems = 0, 0, 0
for _, d in ipairs(zona:GetDescendants()) do
	if d:IsA("BasePart") then
		piezas += 1
	elseif d:IsA("Model") and d:GetAttribute("TipoRecurso") == "Carbon" then
		vetas += 1
	elseif d:IsA("Model") and d:GetAttribute("TipoEnemigo") == "GolemCarbon" then
		golems += 1
	end
end
local mensaje = string.format(
	"[CrearZonaCarbon] ZonaCarbon creada en (%d, %d): %d piezas, %d vetas de carbon, %d Golems de Carbon (%.1f s)",
	ZonaCarbon.CENTRO.X,
	ZonaCarbon.CENTRO.Z,
	piezas,
	vetas,
	golems,
	os.clock() - t0
)
print(mensaje)
return mensaje
