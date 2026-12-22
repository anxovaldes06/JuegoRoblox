--!strict
--[[
ModeloDuendeEspora (ModuleScript, 2026-12-22): convierte los 5 guardias estaticos del trono (DuendesEsporas.luau;
plantillas en ServerStorage.PlantillasEnemigos.DuendesEsporas) en enemigos ConfigEnemigos.DuendeEspora para la mision
del Minero (MisionMineroService). Mismo contrato que ModeloEsqueleto: HumanoidRootPart (unica pieza que colisiona),
Humanoid y piezas con RolIA / PadreIA / PivoteIA para IAEnemigos.planPorDatos.

En las mallas de Blender los brazos y las piernas van fundidos en "Cuerpo": lo articulable es el cuerpo entero (pivota
en los pies), el sombrero y las armas. Por eso caminan a saltitos y cada variante se distingue por su postura, su
sombrero y su arma (AnimadorEnemigos.POSES.DuendeEspora_VarianteN).

Uso:  M.crear(padre, id, plantilla, cfSuelo)  -- cfSuelo: entre los pies; su LookVector es hacia donde mira
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConfigEnemigos = require(ReplicatedStorage:WaitForChild("ConfigEnemigos"))
local MisionMinero = require(ReplicatedStorage:WaitForChild("MisionMinero"))

local ModeloDuendeEspora = {}

-- Id 1..5 -> plantilla. El orden fija el bit del Perfil: NO reordenar (los guardados dependen de el).
ModeloDuendeEspora.PLANTILLAS = { "DuendeGuardian", "DuendeLancero", "DuendeEscudero", "DuendeAcechador", "DuendeChaman" }

type Def = { rol: string, pivote: number } -- pivote: altura dentro de la pieza (0 = base, 1 = lo alto)
local DEFS: { [string]: Def } = {
	Sombrero = { rol = "Cabeza", pivote = 0 },
	Esporas = { rol = "Esporas", pivote = 0.5 },
	Lanza = { rol = "Arma", pivote = 0.4 },
	Garrote = { rol = "Arma", pivote = 0.2 },
	Baston = { rol = "Arma", pivote = 0.4 },
	Escudo = { rol = "Escudo", pivote = 0.5 },
	Bolsa = { rol = "Bolsa", pivote = 1 },
}

local function pivoteIA(pieza: BasePart, mundo: Vector3)
	local at = Instance.new("Attachment")
	at.Name = "PivoteIA"
	at.Parent = pieza
	at.WorldPosition = mundo
end

function ModeloDuendeEspora.crear(padre: Instance, id: number, plantilla: Model, cfSuelo: CFrame): Model
	local m = plantilla:Clone()
	m:PivotTo(cfSuelo)
	local cuerpo = m:FindFirstChild("Cuerpo") :: BasePart?
	assert(cuerpo and cuerpo:IsA("BasePart"), "[ModeloDuendeEspora] la plantilla no tiene la pieza Cuerpo")

	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			local def = DEFS[d.Name]
			if d == cuerpo then
				d:SetAttribute("RolIA", "Cuerpo")
				d:SetAttribute("LadoIA", 1)
				pivoteIA(d, cfSuelo.Position)
			elseif def then
				d:SetAttribute("RolIA", def.rol)
				d:SetAttribute("PadreIA", "Cuerpo")
				d:SetAttribute("ConArma", def.rol == "Arma")
				d:SetAttribute("LadoIA", if cfSuelo:PointToObjectSpace(d.Position).X >= 0 then 1 else -1)
				pivoteIA(d, d.Position + Vector3.new(0, d.Size.Y * (def.pivote - 0.5), 0))
			end
		end
	end

	local alto = cuerpo.Size.Y
	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = Vector3.new(3.2, alto, 2.4)
	hrp.CFrame = cfSuelo * CFrame.new(0, alto / 2, 0)
	hrp.Transparency = 1
	hrp.Anchored = true
	hrp.CanCollide = true
	hrp.CastShadow = false
	hrp.Parent = m
	m.PrimaryPart = hrp

	local vida = ConfigEnemigos.obtener(MisionMinero.TIPO_ENEMIGO).vidaMaxima
	local hum = Instance.new("Humanoid")
	hum.MaxHealth = vida
	hum.Health = vida
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = m

	local nombre = MisionMinero.nombreDuende(id)
	m.Name = nombre
	m:SetAttribute("TipoEnemigo", MisionMinero.TIPO_ENEMIGO)
	m:SetAttribute("GiroFrontal", 0)
	m:SetAttribute(MisionMinero.ATR_ES_DUENDE, true)
	m:SetAttribute(MisionMinero.ATR_ID_DUENDE, nombre)
	m:SetAttribute(MisionMinero.ATR_ANIMACION, "Variante" .. id)
	m.Parent = padre
	return m
end

return ModeloDuendeEspora
