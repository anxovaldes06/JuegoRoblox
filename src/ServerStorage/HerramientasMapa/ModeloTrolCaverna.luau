--!strict
--[[
ModeloTrolCaverna (ModuleScript): convierte el TROL DE LAS CAVERNAS ARTICULADO importado
(diseño3d/TrolCaverna/TrolCaverna_Articulado_Roblox.glb, generado por generar_trol_articulado.py; plantilla
en ServerStorage.PlantillasEnemigos.TrolCaverna) en el enemigo Nv 7 ConfigEnemigos.TrolCaverna.

El .glb trae una malla por pieza articulable, con juntas de bola (hombros, cuello y caderas son esferas
del torso centradas en el pivote y la pieza hija empieza dentro; el codo es una esfera del brazo; la maza
gira dentro del puno), asi que al moverse no se abren huecos:
  Torso, Cabeza, BrazoMaza, AntebrazoMaza (con el puno), Maza, BrazoLibre, AntebrazoLibre (con la mano),
  PiernaDerecha, PiernaIzquierda, Pelo, Ropa_<Pieza> (ropa de cada pieza)
  Pivote_<Pieza>: tetraedros en cada articulacion -> Attachment "PivoteIA" de la pieza (se borran)
  Pivote_Frente: delante de la cara -> hacia donde mira el modelo (se borra)

Cada pieza recibe los atributos que lee IAEnemigos.planPorDatos: RolIA, PadreIA, ConArma, LadoIA y, la
ropa y el pelo, SoldarA. Poses en AnimadorEnemigos.POSES.TrolCaverna (Cuerpo, Cabeza, Brazo, Antebrazo,
Muneca, Pierna).

Uso:  M.crear(padre, plantilla, cfSuelo)  -- cfSuelo: punto del suelo; su LookVector es hacia donde mira
]]

local ModeloTrolCaverna = {}

local V3, CF = Vector3.new, CFrame.new

type Def = { rol: string?, padre: string?, arma: boolean? }
-- Articulaciones: rol del Motor6D y pieza padre (sin padre = HumanoidRootPart)
local DEFS: { [string]: Def } = {
	Torso = { rol = "Cuerpo" },
	Cabeza = { rol = "Cabeza", padre = "Torso" },
	BrazoMaza = { rol = "Brazo", padre = "Torso", arma = true },
	AntebrazoMaza = { rol = "Antebrazo", padre = "BrazoMaza", arma = true },
	Maza = { rol = "Muneca", padre = "AntebrazoMaza", arma = true },
	BrazoLibre = { rol = "Brazo", padre = "Torso" },
	AntebrazoLibre = { rol = "Antebrazo", padre = "BrazoLibre" },
	PiernaDerecha = { rol = "Pierna" },
	PiernaIzquierda = { rol = "Pierna" },
}

local function barraVida(adornee: BasePart, nombreMostrar: string, vida: number, offsetY: number)
	local bb = Instance.new("BillboardGui")
	bb.Name = "BarraVida"
	bb.Adornee = adornee
	bb.Size = UDim2.fromOffset(136, 42)
	bb.StudsOffset = V3(0, offsetY, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 75
	bb.Parent = adornee

	local fondo = Instance.new("Frame")
	fondo.Name = "Fondo"
	fondo.Size = UDim2.fromScale(1, 1)
	fondo.BackgroundColor3 = Color3.fromRGB(24, 28, 20)
	fondo.BackgroundTransparency = 0.25
	fondo.BorderSizePixel = 0
	fondo.Parent = bb
	local c1 = Instance.new("UICorner")
	c1.CornerRadius = UDim.new(0, 6)
	c1.Parent = fondo

	local lblNombre = Instance.new("TextLabel")
	lblNombre.Name = "Nombre"
	lblNombre.BackgroundTransparency = 1
	lblNombre.Position = UDim2.fromOffset(6, 2)
	lblNombre.Size = UDim2.new(1, -12, 0, 18)
	lblNombre.Font = Enum.Font.GothamBold
	lblNombre.Text = nombreMostrar
	lblNombre.TextColor3 = Color3.fromRGB(226, 240, 206)
	lblNombre.TextScaled = true
	lblNombre.Parent = fondo

	local barraBg = Instance.new("Frame")
	barraBg.Name = "BarraFondo"
	barraBg.Position = UDim2.fromOffset(6, 23)
	barraBg.Size = UDim2.new(1, -12, 0, 12)
	barraBg.BackgroundColor3 = Color3.fromRGB(52, 34, 34)
	barraBg.BorderSizePixel = 0
	barraBg.Parent = fondo
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(0, 4)
	c2.Parent = barraBg

	local relleno = Instance.new("Frame")
	relleno.Name = "Relleno"
	relleno.Size = UDim2.fromScale(1, 1)
	relleno.BackgroundColor3 = Color3.fromRGB(88, 212, 92)
	relleno.BorderSizePixel = 0
	relleno.Parent = barraBg
	local c3 = Instance.new("UICorner")
	c3.CornerRadius = UDim.new(0, 4)
	c3.Parent = relleno

	local lblHp = Instance.new("TextLabel")
	lblHp.Name = "TextoVida"
	lblHp.BackgroundTransparency = 1
	lblHp.Size = UDim2.fromScale(1, 1)
	lblHp.Font = Enum.Font.GothamBold
	lblHp.Text = string.format("%d / %d", vida, vida)
	lblHp.TextColor3 = Color3.fromRGB(255, 255, 255)
	lblHp.TextScaled = true
	lblHp.TextStrokeTransparency = 0.4
	lblHp.Parent = barraBg
end

-- Nombre de la pieza sin el sufijo que a veces anade el importador (".001")
local function limpio(nombre: string): string
	return (string.gsub(nombre, "%.%d+$", ""))
end

-- true si 'modelo' es el Trol articulado importado (sin Humanoid y con marcadores de pivote)
function ModeloTrolCaverna.esPlantilla(modelo: Instance): boolean
	if not modelo:IsA("Model") or modelo:FindFirstChildWhichIsA("Humanoid", true) then
		return false
	end
	-- (2026-12-07) Pivote_Torso solo no basta: los esqueletos (ModeloEsqueleto) tambien lo traen. El Trol se
	-- distingue por su Maza articulada.
	local torso, maza = false, false
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			local n = limpio(d.Name)
			if n == "Pivote_Torso" then
				torso = true
			elseif n == "Pivote_Maza" or n == "Maza" then
				maza = true
			end
		end
	end
	return torso and maza
end

export type Informe = { piezas: number, pivotes: number, soldadas: number }

function ModeloTrolCaverna.crear(padre: Instance, plantilla: Model, cfSuelo: CFrame): (Model, Informe)
	local copia = plantilla:Clone()
	local piezas: { [string]: BasePart } = {}
	local marcadores: { [string]: BasePart } = {}
	local lista: { BasePart } = {}
	for _, d in ipairs(copia:GetDescendants()) do
		if d:IsA("BasePart") then
			local n = limpio(d.Name)
			d.Name = n
			if string.sub(n, 1, 7) == "Pivote_" then
				marcadores[string.sub(n, 8)] = d
			else
				piezas[n] = d
				table.insert(lista, d)
			end
		elseif d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			d:Destroy()
		end
	end
	local torso = piezas.Torso
	local cabeza = piezas.Cabeza
	assert(torso and cabeza and piezas.BrazoMaza and piezas.Maza, "[ModeloTrolCaverna] la plantilla no es el Trol articulado")

	-- Frente: del torso hacia el marcador Pivote_Frente (horizontal)
	local mf = marcadores.Frente
	local frente = if mf then mf.Position - torso.Position else V3(0, 0, -1)
	frente = V3(frente.X, 0, frente.Z)
	frente = if frente.Magnitude > 1e-3 then frente.Unit else V3(0, 0, -1)

	-- Pivotes -> Attachment PivoteIA en su pieza (se mueve con ella al recolocar el modelo)
	local pivotes = 0
	for nombre, marca in pairs(marcadores) do
		local pieza = piezas[nombre]
		if pieza then
			local at = Instance.new("Attachment")
			at.Name = "PivoteIA"
			at.Parent = pieza
			at.WorldPosition = marca.Position
			pivotes += 1
		end
	end

	-- Atributos de articulacion para IAEnemigos.planPorDatos
	local soldadas = 0
	for nombre, pieza in pairs(piezas) do
		local def = DEFS[nombre]
		if def and def.rol then
			pieza:SetAttribute("RolIA", def.rol)
			if def.padre then
				pieza:SetAttribute("PadreIA", def.padre)
			end
			pieza:SetAttribute("ConArma", def.arma == true)
		elseif nombre == "Pelo" then
			pieza:SetAttribute("SoldarA", "Cabeza")
			soldadas += 1
		elseif string.sub(nombre, 1, 5) == "Ropa_" then
			local destino = string.sub(nombre, 6)
			pieza:SetAttribute("SoldarA", if piezas[destino] then destino else "Torso")
			soldadas += 1
		end
	end

	-- Plantilla -> destino: origen en el suelo bajo el torso, -Z = frente
	local minY = math.huge
	for _, p in ipairs(lista) do
		minY = math.min(minY, p.Position.Y - p.Size.Y / 2)
	end
	local origen = V3(torso.Position.X, minY, torso.Position.Z)
	local transformar = cfSuelo * CFrame.lookAt(origen, origen + frente):Inverse()

	local m = Instance.new("Model")
	m.Name = "TrolCaverna"
	m:SetAttribute("TipoEnemigo", "TrolCaverna")
	m:SetAttribute("GiroFrontal", 0)
	for _, p in ipairs(lista) do
		p.Anchored = true
		p.CanCollide = false
		p.CFrame = transformar * p.CFrame
		p.Parent = m
	end
	-- Lado de cada articulacion (para el balanceo alterno de brazos y piernas)
	for _, p in ipairs(lista) do
		if p:GetAttribute("RolIA") then
			local local_ = cfSuelo:PointToObjectSpace(p.Position)
			p:SetAttribute("LadoIA", if local_.X >= 0 then 1 else -1)
		end
	end
	copia:Destroy()

	-- HumanoidRootPart: caja de colision del cuerpo, apoyada en el suelo y mirando al frente
	local alto = (torso.Position - cfSuelo.Position).Y + torso.Size.Y / 2
	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = V3(math.max(3, torso.Size.X * 0.85), alto, math.max(2.4, torso.Size.Z * 0.9))
	hrp.CFrame = cfSuelo * CF(0, alto / 2, 0)
	hrp.Transparency = 1
	hrp.Anchored = true
	hrp.CanCollide = true
	hrp.CastShadow = false
	hrp.Parent = m
	m.PrimaryPart = hrp

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = 2600
	hum.Health = 2600
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = m
	local cima = (cabeza.Position.Y + cabeza.Size.Y / 2) - hrp.Position.Y
	barraVida(hrp, "Trol de las Cavernas", 2600, cima + 1.6)

	m.Parent = padre
	return m, { piezas = #lista, pivotes = pivotes, soldadas = soldadas }
end

return ModeloTrolCaverna
