--!strict
--[[
ModeloGuardianAmatista (ModuleScript): GUARDIAN DE AMATISTA, enemigo Nv 7 (ConfigEnemigos.GuardianAmatista).

(2026-12-23, v4) Coloso flotante de bloques de roca tallada, como los golems, con el corazon de amatista engastado en el
pecho, corona y cresta de cristal, un cristal en cada hombro y en cada antebrazo, cola de cristal en tres tramos con faldon de
esquirlas y runas en el suelo. El modelo y su rig por datos estan en ModelosCriaturas.guardian; las poses, en
AnimadorEnemigos.POSES.GuardianAmatistaArt.

Uso:  local M = require(ServerStorage.HerramientasMapa.ModeloGuardianAmatista)
      M.crear(padre, cfSuelo)  -- cfSuelo: posicion en el suelo y giro (su -Z es la cara)
]]

local ModeloGuardianAmatista = {}

-- Los modelos v2 (2026-12-23) se construyen en ModelosCriaturas. Se clona para usar siempre la version actual en Edit.
local modulo: any = nil
local function criaturas(): any
	if not modulo then
		local original = game:GetService("ServerStorage"):WaitForChild("HerramientasMapa"):WaitForChild("ModelosCriaturas")
		modulo = (require :: any)(original:Clone())
	end
	return modulo
end

function ModeloGuardianAmatista.crear(padre: Instance, cfSuelo: CFrame): Model
	return criaturas().guardian(padre, cfSuelo, math.floor(cfSuelo.Position.X * 7 + cfSuelo.Position.Z * 13))
end

return ModeloGuardianAmatista
