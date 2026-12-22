--!strict
--[[
ModeloDuendeEspora (ModuleScript, 2026-12-22): convierte los 5 guardias estaticos del trono (DuendesEsporas.luau;
plantillas en ServerStorage.PlantillasEnemigos.DuendesEsporas) en enemigos ConfigEnemigos.DuendeEspora para la mision
del Demoledor (MisionMineroService). Mismo contrato que ModeloEsqueleto: HumanoidRootPart (unica pieza que colisiona),
Humanoid y piezas con RolIA / PadreIA / PivoteIA para IAEnemigos.planPorDatos.

Dos generaciones de plantilla:
  * ARTICULADA (DuendesEsporas_v2_Roblox.glb: tiene la pieza "Cabeza"): cabeza, brazos con codo y piernas, segun PIEZAS;
    las articulaciones son los Attachments PivoteX que deja DuendesEsporas.luau en el Cuerpo. Atributo RigArticulado y
    poses DuendeEsporaArt_VarianteN.
  * ANTIGUA (DuendesEsporas_6_Roblox.glb): brazos y piernas fundidos en "Cuerpo"; solo se mueven el cuerpo entero (pivota
    en los pies), el sombrero y las armas, segun DEFS. Poses DuendeEspora_VarianteN.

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

-- Plantilla articulada. rol = nil: pieza fija a `padre`. pivote: Attachment PivoteX del Cuerpo (nil = lo alto de la pieza)
type Pieza = { rol: string?, padre: string?, pivote: string?, lado: number?, arma: boolean? }
local PIEZAS: { [string]: Pieza } = {
	Cuerpo = { rol = "Cuerpo", pivote = "Cadera" },
	Cabeza = { rol = "Cabeza", padre = "Cuerpo", pivote = "Cuello" },
	Sombrero = { padre = "Cabeza" },
	Esporas = { rol = "Esporas", padre = "Cuerpo", pivote = "Cuello" },
	PiernaD = { rol = "Pierna", pivote = "MusloD", lado = 1 },
	PiernaI = { rol = "Pierna", pivote = "MusloI", lado = -1 },
	BrazoD = { rol = "Brazo", padre = "Cuerpo", pivote = "HombroD", lado = 1, arma = true },
	BrazoI = { rol = "Brazo", padre = "Cuerpo", pivote = "HombroI", lado = -1 },
	AntebrazoD = { rol = "Antebrazo", padre = "BrazoD", pivote = "CodoD", lado = 1, arma = true },
	AntebrazoI = { rol = "Antebrazo", padre = "BrazoI", pivote = "CodoI", lado = -1 },
	Lanza = { rol = "Arma", padre = "AntebrazoD", pivote = "ManoD", lado = 1, arma = true },
	Garrote = { rol = "Arma", padre = "AntebrazoD", pivote = "ManoD", lado = 1, arma = true },
	Mazo = { rol = "Arma", padre = "AntebrazoD", pivote = "ManoD", lado = 1, arma = true },
	Baston = { rol = "Arma", padre = "AntebrazoD", pivote = "ManoD", lado = 1, arma = true },
	Orbe = { padre = "Baston" },
	Escudo = { rol = "Escudo", padre = "AntebrazoI", pivote = "ManoI", lado = -1 },
	Bolsa = { rol = "Bolsa", padre = "Cuerpo" },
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

	local articulado = m:FindFirstChild("Cabeza") ~= nil
	local baston = m:FindFirstChild("Baston")
	local tope = cfSuelo.Position.Y
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			if d == cuerpo or d.Name == "Cabeza" then
				tope = math.max(tope, d.Position.Y + d.Size.Y / 2)
			end
			if articulado then
				local pz = PIEZAS[d.Name]
				if pz and pz.rol then
					d:SetAttribute("RolIA", pz.rol)
					d:SetAttribute("PadreIA", pz.padre)
					d:SetAttribute("ConArma", pz.arma == true)
					d:SetAttribute("LadoIA", pz.lado or 1)
					local marca = if pz.pivote then cuerpo:FindFirstChild("Pivote" .. pz.pivote) else nil
					pivoteIA(d, if marca and marca:IsA("Attachment") then marca.WorldPosition else d.Position + Vector3.new(0, d.Size.Y / 2, 0))
				else
					d:SetAttribute("SoldarA", if pz then pz.padre else "Cuerpo")
				end
				continue
			end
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

	-- Punto del que sale el hechizo: el orbe del baston (o lo alto del baston en la plantilla antigua)
	if baston and baston:IsA("BasePart") then
		local orbe = m:FindFirstChild("Orbe")
		local punta = Instance.new("Attachment")
		punta.Name = "PuntoMagia"
		punta.Parent = baston
		punta.WorldPosition = if orbe and orbe:IsA("BasePart") then orbe.Position else baston.Position + Vector3.new(0, baston.Size.Y * 0.44, 0)
	end

	local alto = math.max(2, tope - cfSuelo.Position.Y) -- hasta lo alto de la cabeza, sin el sombrero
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
	m:SetAttribute("RigArticulado", if articulado then true else nil)
	m:SetAttribute(MisionMinero.ATR_ES_DUENDE, true)
	m:SetAttribute(MisionMinero.ATR_ID_DUENDE, nombre)
	m:SetAttribute(MisionMinero.ATR_ANIMACION, "Variante" .. id)
	m.Parent = padre
	return m
end

return ModeloDuendeEspora
