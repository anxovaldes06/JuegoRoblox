--!strict
--[[
CrearZonaMinasHierro (2026-12-01): construye (o reconstruye) las MINAS DE HIERRO en la cordillera oeste del
mundo ya existente, SIN regenerar el resto del mapa.

USO (Command Bar, modo Edit):
  loadstring(game.ServerStorage.HerramientasMapa.CrearZonaMinasHierro.Source)()
Se puede deshacer con Ctrl+Z. Es idempotente: si ya existe Workspace.MapaMedieval.ZonaMinasHierro la sustituye
(el Terrain se vuelve a esculpir con la misma semilla, asi que queda igual).

Que hace (ver ZonaMinasHierro):
  * Terrain (WriteVoxels de una franja con el mismo relieve del constructor): ensancha la cordillera oeste
    (pie de x = -640 a x = -548 frente a la mina, fundido con el relieve original en z = +-250 y al oeste),
    lomas y vaguada en la pradera para que el camino suba y baje, rampa por la ladera hasta un rellano a
    y = 16 con la boca, tunel que baja a la caverna (~90 x 120 studs, suelo llano y dos columnas) y un segundo
    tunel CERRADO (reja + barrera) para una zona futura. Sin explanada.
  * Crea MapaMedieval.ZonaMinasHierro con Formaciones (VetaHierro_N, picables con el Pico), Decoracion
    (bocamina de sillares, entibado, faroles, via con vagonetas, mena, barandilla, poste indicador, penascos,
    antorchas, espeleotemas, guarida, PasoRestringido) y Enemigos (3 TrolCaverna a partir de
    ServerStorage.PlantillasEnemigos.TrolCaverna).
  * Retira el TrolCaverna provisional que estaba suelto en Workspace junto al pueblo (sin duplicados) y la
    vegetacion, pinos y rocas de la cordillera que caigan dentro de la zona.
  * Al dar Play, IAEnemigos y SistemaCombate registran los Trols y Mineria registra las vetas.
Se carga ZonaMinasHierro con loadstring (y no con require) para usar siempre la version actual del modulo.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local herramientas = ServerStorage:WaitForChild("HerramientasMapa")
local modulo = herramientas:FindFirstChild("ZonaMinasHierro")
if not modulo or not modulo:IsA("ModuleScript") then
	error("[CrearZonaMinasHierro] Falta ServerStorage.HerramientasMapa.ZonaMinasHierro")
end
local mapa = Workspace:FindFirstChild("MapaMedieval")
if not mapa then
	error("[CrearZonaMinasHierro] No existe Workspace.MapaMedieval (construye antes el mapa)")
end

local cargar, err = loadstring((modulo :: ModuleScript).Source, "=ZonaMinasHierro")
if not cargar then
	error("[CrearZonaMinasHierro] error de compilacion en ZonaMinasHierro: " .. tostring(err))
end
local ZonaMinasHierro = (cargar :: any)()

local grabacion = ChangeHistoryService:TryBeginRecording("CrearZonaMinasHierro")
local t0 = os.clock()
local ok, resultado = pcall(function()
	return ZonaMinasHierro.construir(mapa, { camino = true, limpiarVegetacion = true, terreno = true, enemigos = true })
end)
if grabacion then
	ChangeHistoryService:FinishRecording(
		grabacion,
		if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
	)
end
if not ok then
	error("[CrearZonaMinasHierro] " .. tostring(resultado))
end

local informe = resultado :: any
local piezas = 0
for _, d in ipairs(informe.zona:GetDescendants()) do
	if d:IsA("BasePart") then
		piezas += 1
	end
end
for _, a in ipairs(informe.avisos) do
	print("[CrearZonaMinasHierro] " .. a)
end
local mensaje = string.format(
	"[CrearZonaMinasHierro] Minas de Hierro creadas (boca en x = %d): %d piezas, %d vetas de hierro, %d Trols, %d elementos de vegetacion retirados (%.1f s)",
	ZonaMinasHierro.BOCA.X,
	piezas,
	informe.vetas,
	informe.trols,
	informe.quitadas,
	os.clock() - t0
)
print(mensaje)
return mensaje
