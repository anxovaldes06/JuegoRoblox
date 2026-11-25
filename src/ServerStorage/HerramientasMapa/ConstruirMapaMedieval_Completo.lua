--[[==========================================================================
  MAPA MEDIEVAL COMPLETO v13 - LANZADOR
  El constructor supera el limite de 200.000 caracteres de Script.Source, asi que se
  divide en dos ModuleScripts que aqui se concatenan y se ejecutan como UN solo bloque
  (la segunda parte usa las variables locales de la primera):
    MapaParte1_BaseYCiudad       utilidades, terreno, cordillera, rio y cascada, plaza,
                                 puestos, puente, calles, caminos, parcelas y tablon
    MapaParte2_ZonasYVegetacion  enemigos, zonas de las esquinas, calaveras, vegetacion
                                 y secuencia de construccion
  Ejecutar SOLO de forma intencionada desde la Command Bar en modo Edit:
    loadstring(game.ServerStorage.HerramientasMapa.ConstruirMapaMedieval_Completo.Source)()
============================================================================]]

local carpeta = game:GetService("ServerStorage"):WaitForChild("HerramientasMapa")
local fuente = carpeta:WaitForChild("MapaParte1_BaseYCiudad").Source
	.. "\n"
	.. carpeta:WaitForChild("MapaParte2_ZonasYVegetacion").Source
local construir, err = loadstring(fuente, "=ConstruirMapaMedieval")
if not construir then
	error("[Mapa] error de compilacion: " .. tostring(err))
end
return construir()
