--!strict
--[[
ModeloDuendeEspora (ModuleScript, 2026-12-22): los 5 guardias del trono de Mushroom Forest como enemigos
ConfigEnemigos.DuendeEspora para la mision del Demoledor (MisionMineroService).

(2026-12-23, v5) El modelo y su rig por datos estan en ModelosCriaturas.duendeEspora: cinco oficios (Guardian, Lancero,
Escudero, Acechador y Chaman), cada uno con su propia seta por sombrero. Sustituyen a las mallas importadas, que tenian
brazos y piernas fundidos con el cuerpo. Las poses son AnimadorEnemigos.POSES.DuendeEsporaArt_VarianteN.

Uso:  M.crear(padre, id, plantilla, cfSuelo)  -- cfSuelo: entre los pies; su LookVector es hacia donde mira. `plantilla`
                                              -- ya no se usa (se acepta para no cambiar a quien llama)
      M.estatico(padre, id, cfSuelo)          -- el mismo duende sin Humanoid: marca su sitio en el mapa (Edit)
      M.rey(padre, cfAsiento)                 -- el Duende Rey en su trono
]]

local MisionMinero = require(game:GetService("ReplicatedStorage"):WaitForChild("MisionMinero"))

local ModeloDuendeEspora = {}

-- Id 1..5 -> nombre del guardia en el mapa. El orden fija el bit del Perfil: NO reordenar (los guardados dependen de el).
ModeloDuendeEspora.PLANTILLAS = { "DuendeGuardian", "DuendeLancero", "DuendeEscudero", "DuendeAcechador", "DuendeChaman" }

-- Se clona para usar siempre la version actual en Edit
local modulo: any = nil
local function criaturas(): any
	if not modulo then
		local original = game:GetService("ServerStorage"):WaitForChild("HerramientasMapa"):WaitForChild("ModelosCriaturas")
		modulo = (require :: any)(original:Clone())
	end
	return modulo
end

function ModeloDuendeEspora.crear(padre: Instance, id: number, _plantilla: Model?, cfSuelo: CFrame): Model
	local m = criaturas().duendeEspora(padre, cfSuelo, id) :: Model
	local nombre = MisionMinero.nombreDuende(id)
	m.Name = nombre
	m:SetAttribute("TipoEnemigo", MisionMinero.TIPO_ENEMIGO)
	m:SetAttribute(MisionMinero.ATR_ES_DUENDE, true)
	m:SetAttribute(MisionMinero.ATR_ID_DUENDE, nombre)
	m:SetAttribute(MisionMinero.ATR_ANIMACION, "Variante" .. id)
	return m
end

function ModeloDuendeEspora.estatico(padre: Instance, id: number, cfSuelo: CFrame): Model
	local m = criaturas().duendeEspora(padre, cfSuelo, id) :: Model
	m.Name = ModeloDuendeEspora.PLANTILLAS[id]
	m:SetAttribute("TipoEnemigo", nil) -- no es un enemigo: MisionMineroService lo cambia por el vivo al arrancar
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("Humanoid") or d:IsA("JointInstance") or d:IsA("WeldConstraint") or d.Name == "HumanoidRootPart" then
			d:Destroy()
		end
	end
	m.PrimaryPart = nil
	m.WorldPivot = cfSuelo
	return m
end

-- El Duende Rey, sentado: `cfAsiento` = centro del cojin, mirando a la entrada
function ModeloDuendeEspora.rey(padre: Instance, cfAsiento: CFrame): Model
	return criaturas().duendeRey(padre, cfAsiento)
end

return ModeloDuendeEspora
