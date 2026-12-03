--!strict
-- ModeloJinete (ModuleScript en ServerStorage.HerramientasMapa):
-- Envuelve el modelo 3D importado desde CaballeroJinete.glb con el MISMO contrato que ModeloAlquimista:
-- piezas ancladas, HumanoidRootPart (PrimaryPart, transparente), etiqueta dorada (BillboardGui)
-- y ProximityPrompt con tecla E ("HablarJinete").
--
-- El 3D Importer de Studio pierde los colores de los materiales del GLB (las piezas salen blancas)
-- y deja las piezas sin anclar, cada una dentro de un Model "<Pieza>_Node". Este modulo:
--   * cambia el caballo de bloques del GLB por una copia del caballo del establo (CaballoMontura),
--     con la armadura del jinete, y sienta al caballero en su silla,
--   * reaplica color + material de Roblox segun el material del GLB de cada pieza,
--   * ancla todo (el caballo y el Torso colisionan: no se pueden atravesar),
--   * crea HumanoidRootPart orientado hacia donde mira el jinete,
--   * etiqueta el modelo con "JineteCaballo" para que AnimacionCaballos mueva cola y cabeza.
-- Es idempotente: se puede ejecutar varias veces sobre el mismo modelo.
--
-- Uso en Roblox Studio (barra de comandos):
--   require(game.ServerStorage.HerramientasMapa.ModeloJinete).aplicarEnWorkspace()
--     -> prepara en su sitio el NPC_Jinete (o CaballeroJinete) que ya esta en Workspace.
--   require(game.ServerStorage.HerramientasMapa.ModeloJinete).construir(cfSuelo)
--     -> clona la plantilla ServerStorage.CaballeroJinete y la coloca en cfSuelo.

local ModeloJinete = {}

local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")

local V3, CF = Vector3.new, CFrame.new
local DORADO = Color3.fromRGB(220, 170, 60)

local ETIQUETA_ANIMACION = "JineteCaballo"

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

type Acabado = { color: Color3, material: Enum.Material, reflejo: number }

-- Materiales del GLB (baseColorFactor convertido a 0-255) -> acabado en Roblox
local ACABADOS: { [string]: Acabado } = {
	Acero = { color = rgb(185, 195, 208), material = Enum.Material.Metal, reflejo = 0.1 },
	AceroOscuro = { color = rgb(90, 98, 110), material = Enum.Material.Metal, reflejo = 0.05 },
	AzulReal = { color = rgb(32, 72, 150), material = Enum.Material.Fabric, reflejo = 0 },
	Oro = { color = rgb(220, 170, 60), material = Enum.Material.Metal, reflejo = 0.15 },
	Cuero = { color = rgb(82, 52, 34), material = Enum.Material.Leather, reflejo = 0 },
	Caballo = { color = rgb(110, 72, 46), material = Enum.Material.SmoothPlastic, reflejo = 0 },
	Crin = { color = rgb(42, 32, 26), material = Enum.Material.Fabric, reflejo = 0 },
	Madera = { color = rgb(135, 92, 52), material = Enum.Material.Wood, reflejo = 0 },
	VisorNegro = { color = rgb(18, 20, 24), material = Enum.Material.Metal, reflejo = 0 },
}

-- Pieza del GLB -> material del GLB (mismo orden que los nodos de CaballeroJinete.glb)
local PIEZAS: { [string]: string } = {
	-- Caballo
	PataDelI = "Caballo", PataTrasI = "Caballo", PataDelD = "Caballo", PataTrasD = "Caballo",
	PezunaDelI = "AceroOscuro", PezunaTrasI = "AceroOscuro", PezunaDelD = "AceroOscuro", PezunaTrasD = "AceroOscuro",
	GrebaCaballoDelI = "Acero", GrebaCaballoTrasI = "Acero", GrebaCaballoDelD = "Acero", GrebaCaballoTrasD = "Acero",
	CuerpoCaballo = "Caballo",
	Gualdrapa = "AzulReal",
	GualdrapaBorde = "Oro",
	PecheraCaballo = "Acero",
	PecheraOro = "Oro",
	SillaMontar = "Cuero",
	RespaldoSilla = "Cuero",
	CuelloCaballo = "Caballo",
	CrinCaballo = "Crin",
	CabezaCaballo = "Caballo",
	TesteraCaballo = "Acero",
	ColaCaballo = "Crin",
	-- Caballero
	MusloIzq = "Acero", MusloDer = "Acero",
	EspinillaIzq = "Acero", EspinillaDer = "Acero",
	BotaIzq = "AceroOscuro", BotaDer = "AceroOscuro",
	Torso = "Acero",
	Tabardo = "AzulReal",
	Cinturon = "Cuero",
	Hebilla = "Oro",
	CruzPechoV = "Oro", CruzPechoH = "Oro",
	HombreraIzq = "Acero", HombreraDer = "Acero",
	HombreraOroIzq = "Oro", HombreraOroDer = "Oro",
	Casco = "Acero",
	CascoVisera = "VisorNegro",
	CascoCruzV = "Oro", CascoCruzH = "Oro",
	PenachoBase = "Oro",
	PenachoPluma = "AzulReal",
	BrazoDer = "Acero", BrazoIzq = "Acero",
	AntebrazoDer = "Acero", AntebrazoIzq = "Acero",
	-- Lanza y escudo
	LanzaAsta = "Madera",
	LanzaGuarda = "Oro",
	LanzaPunta = "Acero",
	EscudoCuerpo = "AzulReal",
	EscudoBordeSup = "Oro",
	EscudoPunta = "AzulReal",
	EscudoEmblema = "Oro",
	EscudoEmblemaH = "Oro",
}

-- Horse = malla del caballo montado (copia del caballo del establo): no se puede atravesar
local COLISIONAN: { [string]: boolean } = { CuerpoCaballo = true, Torso = true, Horse = true }

--------------------------------------------------------------------------------
-- Montura: el caballo de bloques del GLB se sustituye por una copia del caballo del establo
-- (caballo_armadura_animado.glb, malla con huesos) con la armadura del jinete.
--------------------------------------------------------------------------------

local MONTURA = "CaballoMontura"

-- Piezas del caballo de bloques de CaballeroJinete.glb que se quitan al montar el caballo del establo
local PIEZAS_CABALLO_BLOQUES: { [string]: boolean } = {
	PataDelI = true, PataTrasI = true, PataDelD = true, PataTrasD = true,
	PezunaDelI = true, PezunaTrasI = true, PezunaDelD = true, PezunaTrasD = true,
	GrebaCaballoDelI = true, GrebaCaballoTrasI = true, GrebaCaballoDelD = true, GrebaCaballoTrasD = true,
	CuerpoCaballo = true, Gualdrapa = true, GualdrapaBorde = true,
	PecheraCaballo = true, PecheraOro = true, SillaMontar = true, RespaldoSilla = true,
	CuelloCaballo = true, CrinCaballo = true, CabezaCaballo = true, TesteraCaballo = true, ColaCaballo = true,
}

-- Asiento de la silla en caballo_armadura_animado.glb, en fracciones de MeshPart.Size:
-- 10.24 % del largo hacia la cola y 24.9 % del alto por encima del centro de la malla.
local SILLA_ATRAS, SILLA_ALTO = 0.1024, 0.249

-- Textura (paleta) del caballo con la armadura del jinete, mismo estilo que el caballero: placas de
-- acero con bordes de oro y gualdrapa azul real en lugar de la roja del caballo del establo.
-- Fuente: carpeta de diseno 3D, Establo/CaballeroJinete_paleta_armadura.png. Vacio = textura del establo.
local TEXTURA_ARMADURA_JINETE = "rbxassetid://79216088455630"

-- Plantilla del caballo: ServerStorage.PlantillaCaballo o, si no existe, Workspace.Caballo (establo)
local function buscarPlantillaCaballo(): Model?
	local p = ServerStorage:FindFirstChild("PlantillaCaballo") or workspace:FindFirstChild("Caballo")
	return if p and p:IsA("Model") then p else nil
end

-- Direccion horizontal hacia la que mira el jinete. Se saca de la geometria (visera delante del casco,
-- cabeza del caballo delante del cuerpo) porque el 3D Importer invierte el eje Z del GLB y el
-- LookVector de las piezas apunta hacia atras.
local function frenteJinete(modelo: Model): Vector3
	for _, par in ipairs({ { "Casco", "CascoVisera" }, { "CuerpoCaballo", "CabezaCaballo" } }) do
		local a, b = modelo:FindFirstChild(par[1], true), modelo:FindFirstChild(par[2], true)
		if a and b and a:IsA("BasePart") and b:IsA("BasePart") then
			local v = b.Position - a.Position
			v = V3(v.X, 0, v.Z)
			if v.Magnitude > 0.05 then
				return v.Unit
			end
		end
	end
	local torso = modelo:FindFirstChild("Torso", true)
	local giro = if torso and torso:IsA("BasePart") then torso.CFrame else modelo.WorldPivot
	return -giro.LookVector
end

local function mallaConHuesos(m: Instance): MeshPart?
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("MeshPart") and d:FindFirstChild("head", true) then
			return d
		end
	end
	return nil
end

local function ponerArmaduraJinete(malla: MeshPart)
	if TEXTURA_ARMADURA_JINETE ~= "" then
		malla.TextureID = TEXTURA_ARMADURA_JINETE
	end
end

-- Sustituye el caballo de bloques por la montura. Idempotente: si ya tiene montura solo le pone
-- la armadura del jinete.
function ModeloJinete.montarCaballo(modelo: Model, plantilla: Model?): Model?
	local existente = modelo:FindFirstChild(MONTURA)
	if existente and existente:IsA("Model") then
		local m = mallaConHuesos(existente)
		if m then
			ponerArmaduraJinete(m)
		end
		return existente
	end
	plantilla = plantilla or buscarPlantillaCaballo()
	if not plantilla then
		warn("[ModeloJinete] No hay plantilla de caballo (ServerStorage.PlantillaCaballo o Workspace.Caballo)")
		return nil
	end
	local silla = modelo:FindFirstChild("SillaMontar", true)
	local torso = modelo:FindFirstChild("Torso", true)
	if not (silla and silla:IsA("BasePart") and torso and torso:IsA("BasePart")) then
		warn("[ModeloJinete] Faltan SillaMontar o Torso: no se puede colocar la montura")
		return nil
	end

	-- Referencias del caballo de bloques antes de quitarlo
	local frente = frenteJinete(modelo)
	local asiento = silla.Position + silla.CFrame.UpVector * (silla.Size.Y / 2)
	local suelo = math.huge
	local quitar = {}
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") and PIEZAS_CABALLO_BLOQUES[d.Name] then
			suelo = math.min(suelo, d.Position.Y - d.Size.Y / 2)
			table.insert(quitar, d)
		end
	end
	for _, p in ipairs(quitar) do
		local nodo = p.Parent
		p:Destroy()
		if nodo and nodo ~= modelo and nodo:IsA("Model") and #nodo:GetChildren() == 0 then
			nodo:Destroy()
		end
	end

	local caballo = plantilla:Clone()
	caballo.Name = MONTURA
	for _, etiqueta in ipairs(CollectionService:GetTags(caballo)) do
		CollectionService:RemoveTag(caballo, etiqueta) -- que no coma paja como el del establo
	end
	local malla = mallaConHuesos(caballo)
	assert(malla, "La plantilla de caballo no tiene una malla con huesos")
	ponerArmaduraJinete(malla)

	-- Hacia donde mira la cabeza en el espacio de la malla (el importador puede invertir el eje X)
	local cabeza = malla:FindFirstChild("head", true) :: Bone
	local sx = if malla.CFrame:PointToObjectSpace(cabeza.WorldPosition).X >= 0 then 1 else -1
	local rot = CFrame.fromMatrix(Vector3.zero, frente * sx, Vector3.yAxis)

	local tam = malla.Size
	local sillaLocal = V3(-sx * SILLA_ATRAS * tam.X, SILLA_ALTO * tam.Y, 0)
	local alturaSilla = SILLA_ALTO * tam.Y + tam.Y / 2
	local posSilla = V3(asiento.X, suelo + alturaSilla, asiento.Z)
	local cfMalla = CF(posSilla) * rot * CF(-sillaLocal)
	caballo:PivotTo(cfMalla * malla.CFrame:ToObjectSpace(caballo:GetPivot()))

	-- Subir/bajar al caballero para que quede sentado en la silla nueva
	local dy = posSilla.Y - asiento.Y
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			d.CFrame += V3(0, dy, 0)
		end
	end

	for _, d in ipairs(caballo:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	caballo.Parent = modelo
	return caballo
end

local function agregarEtiqueta(hrp: BasePart, alturaExtra: number)
	local existente = hrp:FindFirstChild("EtiquetaJinete")
	if existente then
		existente:Destroy()
	end

	local bb = Instance.new("BillboardGui")
	bb.Name = "EtiquetaJinete"
	bb.Adornee = hrp
	bb.Size = UDim2.fromOffset(180, 42)
	bb.StudsOffset = V3(0, alturaExtra, 0)
	bb.MaxDistance = 60
	bb.Parent = hrp

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = rgb(20, 20, 26)
	lbl.BackgroundTransparency = 0.25
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = "JINETE"
	lbl.TextColor3 = DORADO
	lbl.TextScaled = true
	lbl.Parent = bb

	local cn = Instance.new("UICorner")
	cn.CornerRadius = UDim.new(0, 8)
	cn.Parent = lbl
end

local function agregarProximity(padre: BasePart)
	local existente = padre:FindFirstChild("HablarJinete")
	if existente then
		existente:Destroy()
	end

	local pr = Instance.new("ProximityPrompt")
	pr.Name = "HablarJinete"
	pr.KeyboardKeyCode = Enum.KeyCode.E
	pr.ActionText = "Hablar"
	pr.ObjectText = "Caballero Jinete"
	pr.HoldDuration = 0
	pr.MaxActivationDistance = 14
	pr.RequiresLineOfSight = false
	pr.Parent = padre
end

-- Reaplica color/material del GLB y ancla las piezas. Devuelve cuantas piezas se pintaron.
function ModeloJinete.aplicarAcabados(modelo: Model): number
	local pintadas = 0
	for _, desc in ipairs(modelo:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Name ~= "HumanoidRootPart" then
			desc.Anchored = true
			desc.CanCollide = COLISIONAN[desc.Name] == true
			desc.CanTouch = false

			local nombreMat = PIEZAS[desc.Name]
			local acabado = nombreMat and ACABADOS[nombreMat]
			if acabado then
				desc.Color = acabado.color
				desc.Material = acabado.material
				desc.Reflectance = acabado.reflejo
				pintadas += 1
			end
		end
	end
	return pintadas
end

-- Prepara un modelo ya importado desde CaballeroJinete.glb (en su sitio si cfSuelo es nil)
function ModeloJinete.preparar(modelo: Model, cfSuelo: CFrame?): Model
	modelo.Name = "NPC_Jinete"

	-- Hacia donde mira el jinete (antes de quitar el caballo de bloques)
	local frente = frenteJinete(modelo)

	ModeloJinete.montarCaballo(modelo)
	ModeloJinete.aplicarAcabados(modelo)

	local torso = modelo:FindFirstChild("Torso", true)

	-- Caja delimitadora para situar HumanoidRootPart 3 studs sobre el suelo
	local hrp = modelo:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp then
		hrp.Parent = nil -- que no cuente en la caja
	end
	local cfCentro, tam = modelo:GetBoundingBox()
	local baseY = cfCentro.Position.Y - tam.Y / 2

	if not hrp then
		local p = Instance.new("Part")
		p.Name = "HumanoidRootPart"
		p.Size = V3(2, 2, 1)
		p.Transparency = 1
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		hrp = p
	end
	assert(hrp, "No se pudo crear HumanoidRootPart")
	local posHrp = V3(cfCentro.Position.X, baseY + 3, cfCentro.Position.Z)
	hrp.CFrame = CFrame.lookAt(posHrp, posHrp + frente) -- PrimaryPart mirando hacia delante
	hrp.Parent = modelo
	modelo.PrimaryPart = hrp

	-- Colocar en el punto del suelo si se indica (suelo queda 3 studs debajo de hrp)
	if cfSuelo then
		modelo:PivotTo(cfSuelo * CF(0, 3, 0))
	end

	-- Etiqueta dorada encima del casco/penacho
	local alturaEtiqueta = math.max(5.2, tam.Y - 2.0)
	agregarEtiqueta(hrp, alturaEtiqueta)

	-- ProximityPrompt en el Torso (o en hrp si el importador renombro las mallas)
	if torso and torso:IsA("BasePart") then
		agregarProximity(torso)
	else
		agregarProximity(hrp)
	end

	-- La cola del caballo la anima el cliente (StarterPlayerScripts.AnimacionCaballos).
	-- Atomic: con StreamingEnabled el modelo llega al cliente con todas sus piezas a la vez.
	modelo.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	CollectionService:AddTag(modelo, ETIQUETA_ANIMACION)

	return modelo
end

-- Prepara en su sitio el jinete que ya esta colocado en Workspace
function ModeloJinete.aplicarEnWorkspace(): Model
	local modelo = workspace:FindFirstChild("NPC_Jinete") or workspace:FindFirstChild("CaballeroJinete")
	assert(modelo and modelo:IsA("Model"), "No hay NPC_Jinete ni CaballeroJinete en Workspace")
	return ModeloJinete.preparar(modelo, nil)
end

-- Clona la plantilla "CaballeroJinete" de ServerStorage y la coloca en cfSuelo
function ModeloJinete.construir(cfSuelo: CFrame): Model
	local plantilla = ServerStorage:FindFirstChild("CaballeroJinete")
	assert(plantilla and plantilla:IsA("Model"), "Importa CaballeroJinete.glb en ServerStorage con el nombre 'CaballeroJinete'")
	local clon = plantilla:Clone()
	return ModeloJinete.preparar(clon, cfSuelo)
end

return ModeloJinete
