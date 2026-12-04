--!strict
--[[
CrearZonaMinasAmatista (2026-12-05): construye (o reconstruye) las MINAS DE AMATISTA detras de la Mina de Hierro,
SIN regenerar el resto del mapa ni la propia Mina de Hierro.

USO (Command Bar, modo Edit):
  loadstring(game.ServerStorage.HerramientasMapa.CrearZonaMinasAmatista.Source)()
Se puede deshacer con Ctrl+Z. Es idempotente: si ya existe Workspace.MapaMedieval.ZonaMinasAmatista la sustituye.

Que hace (ver ZonaMinasAmatista):
  * Abre el PasoRestringido de las Minas de Hierro (reja + barrera) y alarga su tunel en rampa hasta la caverna nueva.
  * Excava la caverna (suelo a y = -16, ~doble que la de hierro), refuerza el techo donde la montana es fina.
  * Crea MapaMedieval.ZonaMinasAmatista con Formaciones (VetaAmatista_N, picables con el Pico), Decoracion y
    Enemigos (3 GuardianAmatista y 3 EspirituAmatista).
  * Retira los Guardianes/Espiritus provisionales sueltos en el Workspace junto al pueblo.
Al dar Play, IAEnemigos y SistemaCombate registran los enemigos, Mineria las vetas y BotinEnemigos reparte el botin.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local herramientas = ServerStorage:WaitForChild("HerramientasMapa")
local modulo = herramientas:FindFirstChild("ZonaMinasAmatista")
if not modulo or not modulo:IsA("ModuleScript") then
	error("[CrearZonaMinasAmatista] Falta ServerStorage.HerramientasMapa.ZonaMinasAmatista")
end
local mapa = Workspace:FindFirstChild("MapaMedieval")
if not mapa then
	error("[CrearZonaMinasAmatista] No existe Workspace.MapaMedieval (construye antes el mapa)")
end
if not mapa:FindFirstChild("ZonaMinasHierro") then
	warn("[CrearZonaMinasAmatista] No existe ZonaMinasHierro: la caverna se crea igualmente, pero sin la mina de acceso")
end

local cargar, err = loadstring((modulo :: ModuleScript).Source, "=ZonaMinasAmatista")
if not cargar then
	error("[CrearZonaMinasAmatista] error de compilacion en ZonaMinasAmatista: " .. tostring(err))
end
local ZonaMinasAmatista = (cargar :: any)()

local grabacion = ChangeHistoryService:TryBeginRecording("CrearZonaMinasAmatista")
local t0 = os.clock()
local ok, resultado = pcall(function()
	return ZonaMinasAmatista.construir(mapa, { terreno = true, enemigos = true })
end)
if grabacion then
	ChangeHistoryService:FinishRecording(
		grabacion,
		if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
	)
end
if not ok then
	error("[CrearZonaMinasAmatista] " .. tostring(resultado))
end

local r = resultado
print(string.format(
	"[CrearZonaMinasAmatista] OK en %.1f s: %d vetas, %d guardianes, %d espiritus; suelo util %d studs^2 (Mina de Hierro: %d, x%.2f); techo recrecido en %d puntos",
	os.clock() - t0,
	r.vetas,
	r.guardianes,
	r.espiritus,
	r.area,
	r.areaHierro,
	if r.areaHierro > 0 then r.area / r.areaHierro else 0,
	r.recrecidos
))
for _, a in ipairs(r.avisos) do
	warn("[CrearZonaMinasAmatista] " .. a)
end
return r
