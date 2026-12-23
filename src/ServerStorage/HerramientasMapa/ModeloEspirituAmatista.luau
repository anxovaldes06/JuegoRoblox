--!strict
--[[
ModeloEspirituAmatista (ModuleScript): ESPIRITU AMATISTA, enemigo Nv 7 (ConfigEnemigos.EspirituAmatista, mago a distancia).

(2026-12-23, v4) Fantasma de bloques con cabeza de calabaza tallada: la cara es la silueta recortada (ojos, nariz y sonrisa
dentada, sin pupilas) encendida por dentro, melena de llamas moradas, manto hecho jirones y tres cristales en orbita que hacen
de manos (no tiene brazos). El modelo y su rig por datos estan en ModelosCriaturas.espiritu; las poses, en
AnimadorEnemigos.POSES.EspirituAmatistaArt. Sustituye a las mallas de EspirituAmatista_Roblox.glb: `plantilla` se sigue
aceptando para no cambiar a quien llama, pero ya no se usa.

Uso:  M.crear(padre, plantilla, cfSuelo)  -- cfSuelo: punto del suelo; su LookVector es hacia donde mira
]]

local ModeloEspirituAmatista = {}

-- Se clona para usar siempre la version actual en Edit
local modulo: any = nil
local function criaturas(): any
	if not modulo then
		local original = game:GetService("ServerStorage"):WaitForChild("HerramientasMapa"):WaitForChild("ModelosCriaturas")
		modulo = (require :: any)(original:Clone())
	end
	return modulo
end

export type Informe = { piezas: number, escala: number, desconocidas: number }

function ModeloEspirituAmatista.crear(padre: Instance, _plantilla: Instance?, cfSuelo: CFrame): (Model, Informe)
	local m = criaturas().espiritu(padre, cfSuelo) :: Model
	return m, { piezas = #m:GetChildren(), escala = 1, desconocidas = 0 }
end

return ModeloEspirituAmatista
