--!strict
-- ModeloJinete (ModuleScript en ServerStorage.HerramientasMapa):
-- Envuelve el modelo 3D importado desde CaballeroJinete.glb con el MISMO contrato que ModeloAlquimista:
-- piezas ancladas, HumanoidRootPart (PrimaryPart, transparente), etiqueta dorada (BillboardGui)
-- y ProximityPrompt con tecla E ("HablarJinete", lo atiende SistemaMontura: establo con caballo y mascotas).
--
-- El 3D Importer de Studio pierde los colores de los materiales del GLB (las piezas salen blancas)
-- y deja las piezas sin anclar, cada una dentro de un Model "<Pieza>_Node". Este modulo:
--   * calibra la ESCALA de los caballos respecto a un avatar R15 (~5.5 studs): el del establo
--     (Workspace.Caballo), la plantilla (ServerStorage.PlantillaCaballo, se crea si falta) y la montura del
--     jinete (CaballoMontura) miden ConfigMontura.ALTURA_CABALLO (7.4) de alto con la cabeza alzada,
--   * cambia el caballo de bloques del GLB por una copia del caballo del establo (CaballoMontura),
--     con la armadura azul real del jinete, y POSA al caballero sobre la silla (ver "Posado"),
--   * reaplica color + material de Roblox segun el material del GLB de cada pieza,
--   * ancla todo (la malla Horse y el Torso colisionan: no se pueden atravesar),
--   * crea HumanoidRootPart orientado hacia donde mira el jinete,
--   * etiqueta el modelo con "JineteCaballo" para que AnimacionCaballos mueva cola y cabeza.
-- Es idempotente: se puede ejecutar varias veces sobre el mismo modelo (el posado se calcula siempre desde
-- los datos del GLB, no desde la pose anterior).
--
-- Posado (2026-12-04): el caballero se escala a ESCALA_JINETE studs por unidad del GLB (~5.7 studs de pie,
-- con el casco reducido a ESCALA_CASCO para que la cabeza no quede desproporcionada). La pelvis se apoya en
-- el punto mas bajo de la silla, medido con raycasts sobre la malla del caballo (el asiento ya no es una
-- fraccion fija del alto); el torso se inclina INCLINACION_TORSO hacia delante. Las piernas se resuelven con
-- el perfil lateral del caballo (ancho de la barda a cada profundidad bajo la silla): el muslo se abre lo
-- justo para pasar por FUERA de la gualdrapa y la espinilla baja pegada al flanco, sin atravesarlo; las botas
-- quedan bajo la rodilla con la puntera hacia fuera. El brazo del escudo se abre 12 grados para no chocar
-- con la rodilla izquierda.
--
-- Uso en Roblox Studio (barra de comandos, modo Edit):
--   require(game.ServerStorage.HerramientasMapa.ModeloJinete).aplicarEnWorkspace()
--     -> calibra los caballos y prepara en su sitio el NPC_Jinete (o CaballeroJinete). Imprime las medidas.
--   require(game.ServerStorage.HerramientasMapa.ModeloJinete).construir(cfSuelo)
--     -> crea un jinete nuevo en cfSuelo (clona ServerStorage.CaballeroJinete o, si no esta, lo rehace
--        con Parts a partir de los datos del GLB que lleva este modulo). Hay que emparentarlo.

local ModeloJinete = {}

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local V3, CF = Vector3.new, CFrame.new
local DORADO = Color3.fromRGB(220, 170, 60)

local ETIQUETA_ANIMACION = "JineteCaballo"

-- Alto del caballo: el mismo que las monturas de los jugadores (ReplicatedStorage.ConfigMontura).
-- 7.4 si el modulo aun no esta sincronizado.
local function alturaCaballoConfig(): number
	local modulo = ReplicatedStorage:FindFirstChild("ConfigMontura")
	if modulo and modulo:IsA("ModuleScript") then
		local ok, m = pcall(require, modulo)
		if ok and type(m) == "table" and type(m.ALTURA_CABALLO) == "number" then
			return m.ALTURA_CABALLO
		end
	end
	return 7.4
end

local ALTURA_CABALLO = alturaCaballoConfig()
ModeloJinete.ALTURA_CABALLO = ALTURA_CABALLO

-- Caballero: studs por unidad del GLB (antes 2, el de la importacion: ~10 studs de pie, un gigante).
local ESCALA_JINETE = 1.15
-- Casco (y penacho) respecto al cuerpo: en el GLB la cabeza era 1/4.9 del cuerpo; asi queda en ~1/6
local ESCALA_CASCO = 0.82
-- Torso hacia delante (postura natural de monta)
local INCLINACION_TORSO = math.rad(-6)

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
-- Caballos: malla con huesos, escala y perfil de la silla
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

-- Silla en caballo_armadura_animado.glb, en fracciones de MeshPart.Size (medido con raycasts en Studio):
--   * SILLA_ATRAS: 10.24 % del largo hacia la cola (hueco entre la perilla y el borren),
--   * SILLA_ALTO_DEFECTO: el asiento queda a 20.5 % del alto sobre el centro de la malla (antes se usaba
--     24.9 %, que era el borde del borren: el jinete flotaba ~0.45 studs). Solo se usa si el raycast falla.
local SILLA_ATRAS, SILLA_ALTO_DEFECTO = 0.1024, 0.205
-- Lo que se hunde la pelvis en el cuero de la silla
local HUNDIMIENTO_SILLA = 0.04
-- Perfil lateral por defecto (si el raycast no da nada): profundidad bajo el asiento (fraccion del alto) ->
-- medio ancho de la barda (fraccion del ancho). Medido en Studio sobre la malla a escala 3.
local PERFIL_DEFECTO: { { number } } = {
	{ 0.030, 0.346 }, { 0.078, 0.476 }, { 0.127, 0.487 }, { 0.176, 0.494 },
	{ 0.223, 0.496 }, { 0.270, 0.496 }, { 0.320, 0.450 }, { 0.369, 0.342 },
}

-- Textura (paleta) del caballo con la armadura del jinete, mismo estilo que el caballero: placas de
-- acero con bordes de oro y gualdrapa azul real en lugar de la roja del caballo del establo.
-- Fuente: carpeta de diseno 3D, Establo/CaballeroJinete_paleta_armadura.png. Vacio = textura del establo.
local TEXTURA_ARMADURA_JINETE = "rbxassetid://79216088455630"

local function mallaConHuesos(m: Instance): MeshPart?
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("MeshPart") and d:FindFirstChild("head", true) then
			return d
		end
	end
	return nil
end
ModeloJinete.mallaConHuesos = mallaConHuesos

local function horizontal(v: Vector3): Vector3
	local h = V3(v.X, 0, v.Z)
	return if h.Magnitude > 1e-4 then h.Unit else V3(0, 0, -1)
end

-- Direccion (mundo, horizontal) hacia la que mira la cabeza del caballo. La malla lleva el largo en su
-- eje X y el importador puede invertirlo: se decide con la posicion del hueso "head".
function ModeloJinete.frenteCaballo(malla: BasePart): Vector3
	local cabeza = malla:FindFirstChild("head", true)
	local sx = 1
	if cabeza and cabeza:IsA("Bone") and malla.CFrame:PointToObjectSpace(cabeza.WorldPosition).X < 0 then
		sx = -1
	end
	return horizontal(malla.CFrame.RightVector * sx)
end

-- Escala un caballo (Model con malla con huesos) para que su malla mida `altura` studs de alto, sin
-- moverle las pezunas: el centro de la base queda donde estaba. Devuelve el factor aplicado (1 = nada).
function ModeloJinete.escalarCaballo(modelo: Model, altura: number?): number
	local malla = mallaConHuesos(modelo)
	if not malla then
		return 1
	end
	local objetivo = altura or ALTURA_CABALLO
	local factor = objetivo / malla.Size.Y
	if math.abs(factor - 1) < 0.004 then
		return 1
	end
	local base = malla.Position - malla.CFrame.UpVector * (malla.Size.Y / 2)
	modelo:ScaleTo(modelo:GetScale() * factor)
	local nuevaBase = malla.Position - malla.CFrame.UpVector * (malla.Size.Y / 2)
	modelo:PivotTo(modelo:GetPivot() + (base - nuevaBase))
	return factor
end

-- Caballo del establo + plantilla de las monturas (ServerStorage.PlantillaCaballo, se crea copiando el del
-- establo si falta). Idempotente. Devuelve (factor del establo, factor de la plantilla).
function ModeloJinete.calibrarEstablo(): (number, number)
	local establo = workspace:FindFirstChild("Caballo")
	local fEstablo = 1
	if establo and establo:IsA("Model") then
		fEstablo = ModeloJinete.escalarCaballo(establo)
		establo.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		local m = mallaConHuesos(establo)
		if m then
			m.CanCollide = true
		end
		if not CollectionService:HasTag(establo, "CaballoEstablo") then
			CollectionService:AddTag(establo, "CaballoEstablo")
		end
	end
	local plantilla = ServerStorage:FindFirstChild("PlantillaCaballo")
	if not plantilla and establo and establo:IsA("Model") then
		local copia = establo:Clone()
		copia.Name = "PlantillaCaballo"
		for _, etiqueta in ipairs(CollectionService:GetTags(copia)) do
			CollectionService:RemoveTag(copia, etiqueta)
		end
		copia.Parent = ServerStorage
		plantilla = copia
	end
	local fPlantilla = 1
	if plantilla and plantilla:IsA("Model") then
		fPlantilla = ModeloJinete.escalarCaballo(plantilla)
		plantilla.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		local m = mallaConHuesos(plantilla)
		if m then
			m.CanCollide = true
		end
	end
	return fEstablo, fPlantilla
end

-- Plantilla del caballo: ServerStorage.PlantillaCaballo o, si no existe, Workspace.Caballo (establo)
local function buscarPlantillaCaballo(): Model?
	local p = ServerStorage:FindFirstChild("PlantillaCaballo") or workspace:FindFirstChild("Caballo")
	return if p and p:IsA("Model") then p else nil
end

export type Perfil = {
	asiento: Vector3, -- punto mas bajo de la silla (mundo), en el eje del caballo
	frente: Vector3,
	lateral: Vector3, -- derecha del caballo
	suelo: number, -- Y de las pezunas
	muestras: { { number } }, -- { profundidad bajo el asiento (studs), medio ancho (studs) }
	medido: boolean, -- false = se usaron las fracciones por defecto
}

-- Mide la silla y los flancos de un caballo con raycasts sobre su malla (tiene que estar en Workspace).
function ModeloJinete.medirMontura(malla: MeshPart): Perfil
	local cf, tam = malla.CFrame, malla.Size
	local frente = ModeloJinete.frenteCaballo(malla)
	local lateral = frente:Cross(Vector3.yAxis)
	local suelo = cf.Position.Y - tam.Y / 2
	local silla = cf.Position + frente * (-SILLA_ATRAS * tam.X)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { malla }

	local yAsiento: number? = nil
	if malla:IsDescendantOf(workspace) then
		-- El asiento es el punto mas bajo entre la perilla y el borren
		for _, df in ipairs({ -0.03, -0.015, 0, 0.015, 0.03 }) do
			local o = V3(silla.X, cf.Position.Y + tam.Y, silla.Z) + frente * (df * tam.X)
			local r = workspace:Raycast(o, V3(0, -2 * tam.Y, 0), params)
			if r and r.Position.Y > cf.Position.Y then
				yAsiento = math.min(yAsiento or math.huge, r.Position.Y)
			end
		end
	end
	local medido = yAsiento ~= nil
	local yTope = yAsiento or (cf.Position.Y + SILLA_ALTO_DEFECTO * tam.Y)
	local asiento = V3(silla.X, yTope - HUNDIMIENTO_SILLA, silla.Z)

	local muestras: { { number } } = {}
	if medido then
		local prof = 0.12
		while yTope - prof > suelo + 0.3 do
			local ancho = 0
			local centroY = yTope - prof
			for _, df in ipairs({ -0.07, -0.035, 0, 0.035, 0.07 }) do
				local centro = V3(silla.X, centroY, silla.Z) + frente * (df * tam.X)
				for _, lado in ipairs({ 1, -1 }) do
					local o = centro + lateral * (lado * tam.Z * 1.5)
					local r = workspace:Raycast(o, lateral * (-lado * tam.Z * 1.5), params)
					if r then
						ancho = math.max(ancho, math.abs((r.Position - centro):Dot(lateral)))
					end
				end
			end
			table.insert(muestras, { prof, ancho })
			prof += 0.18
		end
	end
	if #muestras == 0 then
		for _, m in ipairs(PERFIL_DEFECTO) do
			table.insert(muestras, { m[1] * tam.Y, m[2] * tam.Z })
		end
	end
	return { asiento = asiento, frente = frente, lateral = lateral, suelo = suelo, muestras = muestras, medido = medido }
end

local function ponerArmaduraJinete(malla: MeshPart)
	if TEXTURA_ARMADURA_JINETE ~= "" then
		malla.TextureID = TEXTURA_ARMADURA_JINETE
	end
	malla.CanCollide = true
	malla.CanQuery = true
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
	local montura = modelo:FindFirstChild(MONTURA)
	local malla = montura and mallaConHuesos(montura)
	if malla then
		return ModeloJinete.frenteCaballo(malla)
	end
	local torso = modelo:FindFirstChild("Torso", true)
	local giro = if torso and torso:IsA("BasePart") then torso.CFrame else modelo.WorldPivot
	return -giro.LookVector
end

-- Sustituye el caballo de bloques por la montura (a escala ALTURA_CABALLO, pezunas en el suelo del GLB).
-- Idempotente: si ya tiene montura solo la reescala (sin mover las pezunas) y le pone la armadura del jinete.
function ModeloJinete.montarCaballo(modelo: Model, plantilla: Model?): Model?
	local existente = modelo:FindFirstChild(MONTURA)
	if existente and existente:IsA("Model") then
		ModeloJinete.escalarCaballo(existente)
		local m = mallaConHuesos(existente)
		if m then
			ponerArmaduraJinete(m)
		end
		existente.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		return existente
	end
	plantilla = plantilla or buscarPlantillaCaballo()
	if not plantilla then
		warn("[ModeloJinete] No hay plantilla de caballo (ServerStorage.PlantillaCaballo o Workspace.Caballo)")
		return nil
	end
	local silla = modelo:FindFirstChild("SillaMontar", true)
	if not (silla and silla:IsA("BasePart")) then
		warn("[ModeloJinete] Falta SillaMontar: no se puede colocar la montura")
		return nil
	end

	-- Referencias del caballo de bloques antes de quitarlo
	local frente = frenteJinete(modelo)
	local asiento = silla.Position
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
	ModeloJinete.escalarCaballo(caballo)
	local malla = mallaConHuesos(caballo)
	assert(malla, "La plantilla de caballo no tiene una malla con huesos")
	ponerArmaduraJinete(malla)

	-- Hacia donde mira la cabeza en el espacio de la malla (el importador puede invertir el eje X)
	local cabeza = malla:FindFirstChild("head", true) :: Bone
	local sx = if malla.CFrame:PointToObjectSpace(cabeza.WorldPosition).X >= 0 then 1 else -1
	local rot = CFrame.fromMatrix(Vector3.zero, frente * sx, Vector3.yAxis)
	-- La silla del caballo nuevo queda sobre la del caballo de bloques, con las pezunas en el mismo suelo
	local tam = malla.Size
	local centro = V3(asiento.X, suelo + tam.Y / 2, asiento.Z) + frente * (SILLA_ATRAS * tam.X)
	local cfMalla = CF(centro) * rot
	caballo:PivotTo(cfMalla * malla.CFrame:ToObjectSpace(caballo:GetPivot()))

	for _, d in ipairs(caballo:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	caballo.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	caballo.Parent = modelo
	return caballo
end

--------------------------------------------------------------------------------
-- Datos del GLB (CaballeroJinete.glb): t = traslacion del nodo, q = cuaternion (x, y, z, w), s = tamano
-- de la malla, r = radios {base, punta} de las piezas redondas (eje Y local). En glTF el frente es -Z y la
-- derecha +X, igual que en un CFrame de Roblox. Las 58 piezas son cajas, cilindros y conos.
--------------------------------------------------------------------------------

type PiezaGLB = { [number]: string, t: { number }, q: { number }, s: { number }, r: { number }? }

local PIEZAS_GLB: { PiezaGLB } = {
	{ "PataDelI", "Bloque", t = { -0.55, 1, -1.3 }, q = { 0, 0, 0, 1 }, s = { 0.42, 2, 0.42 } },
	{ "PezunaDelI", "Bloque", t = { -0.55, 0.14, -1.3 }, q = { 0, 0, 0, 1 }, s = { 0.46, 0.28, 0.46 } },
	{ "GrebaCaballoDelI", "Bloque", t = { -0.55, 1.4, -1.3 }, q = { 0, 0, 0, 1 }, s = { 0.48, 0.7, 0.48 } },
	{ "PataTrasI", "Bloque", t = { -0.55, 1, 1.3 }, q = { 0, 0, 0, 1 }, s = { 0.42, 2, 0.42 } },
	{ "PezunaTrasI", "Bloque", t = { -0.55, 0.14, 1.3 }, q = { 0, 0, 0, 1 }, s = { 0.46, 0.28, 0.46 } },
	{ "GrebaCaballoTrasI", "Bloque", t = { -0.55, 1.4, 1.3 }, q = { 0, 0, 0, 1 }, s = { 0.48, 0.7, 0.48 } },
	{ "PataDelD", "Bloque", t = { 0.55, 1, -1.3 }, q = { 0, 0, 0, 1 }, s = { 0.42, 2, 0.42 } },
	{ "PezunaDelD", "Bloque", t = { 0.55, 0.14, -1.3 }, q = { 0, 0, 0, 1 }, s = { 0.46, 0.28, 0.46 } },
	{ "GrebaCaballoDelD", "Bloque", t = { 0.55, 1.4, -1.3 }, q = { 0, 0, 0, 1 }, s = { 0.48, 0.7, 0.48 } },
	{ "PataTrasD", "Bloque", t = { 0.55, 1, 1.3 }, q = { 0, 0, 0, 1 }, s = { 0.42, 2, 0.42 } },
	{ "PezunaTrasD", "Bloque", t = { 0.55, 0.14, 1.3 }, q = { 0, 0, 0, 1 }, s = { 0.46, 0.28, 0.46 } },
	{ "GrebaCaballoTrasD", "Bloque", t = { 0.55, 1.4, 1.3 }, q = { 0, 0, 0, 1 }, s = { 0.48, 0.7, 0.48 } },
	{ "CuerpoCaballo", "Bloque", t = { 0, 2.65, 0 }, q = { 0, 0, 0, 1 }, s = { 1.55, 1.45, 3.3 } },
	{ "Gualdrapa", "Bloque", t = { 0, 2.45, 0.05 }, q = { 0, 0, 0, 1 }, s = { 1.68, 1.35, 2.6 } },
	{ "GualdrapaBorde", "Bloque", t = { 0, 1.82, 0.05 }, q = { 0, 0, 0, 1 }, s = { 1.72, 0.14, 2.64 } },
	{ "PecheraCaballo", "Bloque", t = { 0, 2.65, -1.58 }, q = { 0, 0, 0, 1 }, s = { 1.66, 1.1, 0.45 } },
	{ "PecheraOro", "Bloque", t = { 0, 2.65, -1.82 }, q = { 0, 0, 0, 1 }, s = { 0.4, 0.5, 0.1 } },
	{ "SillaMontar", "Bloque", t = { 0, 3.45, 0.1 }, q = { 0, 0, 0, 1 }, s = { 1.4, 0.28, 1.3 } },
	{ "RespaldoSilla", "Bloque", t = { 0, 3.7, 0.68 }, q = { 0, 0, 0, 1 }, s = { 1.3, 0.45, 0.22 } },
	{ "CuelloCaballo", "Bloque", t = { 0, 3.65, -1.55 }, q = { 0.2079, 0, 0, 0.9781 }, s = { 0.78, 1.55, 0.95 } },
	{ "CrinCaballo", "Bloque", t = { 0, 3.8, -1.12 }, q = { 0.2079, 0, 0, 0.9781 }, s = { 0.22, 1.4, 0.35 } },
	{ "CabezaCaballo", "Bloque", t = { 0, 4.3, -2.15 }, q = { -0.1908, 0, 0, 0.9816 }, s = { 0.72, 0.72, 1.35 } },
	{ "TesteraCaballo", "Bloque", t = { 0, 4.55, -2.2 }, q = { -0.1908, 0, 0, 0.9816 }, s = { 0.76, 0.25, 1.1 } },
	{ "ColaCaballo", "Bloque", t = { 0, 2.55, 1.82 }, q = { -0.1564, 0, 0, 0.9877 }, s = { 0.32, 1.4, 0.32 } },
	{ "MusloIzq", "Bloque", t = { -0.88, 3.65, 0.05 }, q = { 0.1305, 0, 0, 0.9914 }, s = { 0.48, 1.1, 0.52 } },
	{ "EspinillaIzq", "Bloque", t = { -0.88, 2.8, -0.15 }, q = { 0, 0, 0, 1 }, s = { 0.44, 1, 0.46 } },
	{ "BotaIzq", "Bloque", t = { -0.88, 2.25, -0.25 }, q = { 0, 0, 0, 1 }, s = { 0.48, 0.35, 0.72 } },
	{ "MusloDer", "Bloque", t = { 0.88, 3.65, 0.05 }, q = { 0.1305, 0, 0, 0.9914 }, s = { 0.48, 1.1, 0.52 } },
	{ "EspinillaDer", "Bloque", t = { 0.88, 2.8, -0.15 }, q = { 0, 0, 0, 1 }, s = { 0.44, 1, 0.46 } },
	{ "BotaDer", "Bloque", t = { 0.88, 2.25, -0.25 }, q = { 0, 0, 0, 1 }, s = { 0.48, 0.35, 0.72 } },
	{ "Torso", "Bloque", t = { 0, 4.8, 0.1 }, q = { 0, 0, 0, 1 }, s = { 1.45, 1.65, 0.85 } },
	{ "Tabardo", "Bloque", t = { 0, 4.77, 0.1 }, q = { 0, 0, 0, 1 }, s = { 1.05, 1.55, 0.92 } },
	{ "Cinturon", "Bloque", t = { 0, 4.1, 0.1 }, q = { 0, 0, 0, 1 }, s = { 1.52, 0.24, 0.94 } },
	{ "Hebilla", "Bloque", t = { 0, 4.1, -0.4 }, q = { 0, 0, 0, 1 }, s = { 0.34, 0.26, 0.12 } },
	{ "CruzPechoV", "Bloque", t = { 0, 4.9, -0.37 }, q = { 0, 0, 0, 1 }, s = { 0.18, 0.75, 0.06 } },
	{ "CruzPechoH", "Bloque", t = { 0, 5, -0.37 }, q = { 0, 0, 0, 1 }, s = { 0.55, 0.18, 0.06 } },
	{ "HombreraIzq", "Bloque", t = { -0.98, 5.4, 0.1 }, q = { 0, 0, 0, 1 }, s = { 0.68, 0.62, 0.88 } },
	{ "HombreraOroIzq", "Bloque", t = { -0.98, 5.15, 0.1 }, q = { 0, 0, 0, 1 }, s = { 0.72, 0.12, 0.92 } },
	{ "HombreraDer", "Bloque", t = { 0.98, 5.4, 0.1 }, q = { 0, 0, 0, 1 }, s = { 0.68, 0.62, 0.88 } },
	{ "HombreraOroDer", "Bloque", t = { 0.98, 5.15, 0.1 }, q = { 0, 0, 0, 1 }, s = { 0.72, 0.12, 0.92 } },
	{ "Casco", "Cilindro", t = { 0, 6.2, 0.1 }, q = { 0, 0, 0, 1 }, s = { 1.12, 1.05, 1.12 }, r = { 0.56, 0.52 } },
	{ "CascoVisera", "Bloque", t = { 0, 6.26, -0.45 }, q = { 0, 0, 0, 1 }, s = { 0.78, 0.16, 0.15 } },
	{ "CascoCruzV", "Bloque", t = { 0, 6.2, -0.49 }, q = { 0, 0, 0, 1 }, s = { 0.14, 0.82, 0.12 } },
	{ "CascoCruzH", "Bloque", t = { 0, 6.26, -0.48 }, q = { 0, 0, 0, 1 }, s = { 0.82, 0.12, 0.12 } },
	{ "PenachoBase", "Bloque", t = { 0, 6.82, 0.1 }, q = { 0, 0, 0, 1 }, s = { 0.24, 0.25, 0.4 } },
	{ "PenachoPluma", "Bloque", t = { 0, 7.1, 0.35 }, q = { -0.1564, 0, 0, 0.9877 }, s = { 0.22, 0.55, 1.15 } },
	{ "BrazoDer", "Bloque", t = { 1.02, 4.8, -0.05 }, q = { 0.3007, 0, 0, 0.9537 }, s = { 0.48, 1, 0.48 } },
	{ "AntebrazoDer", "Bloque", t = { 1.05, 4.47, -0.68 }, q = { 0.6561, 0, 0, 0.7547 }, s = { 0.44, 0.95, 0.44 } },
	{ "LanzaAsta", "Cilindro", t = { 1.1, 4.5, 0.2 }, q = { 0.7071, 0, 0, 0.7071 }, s = { 0.18, 2.2, 0.1712 }, r = { 0.09, 0.07 } },
	{ "LanzaGuarda", "Cono", t = { 1.1, 4.5, -1.1 }, q = { -0.7071, 0, 0, 0.7071 }, s = { 0.76, 0.65, 0.76 }, r = { 0.38, 0.12 } },
	{ "LanzaPunta", "Cono", t = { 1.1, 4.5, -3.6 }, q = { -0.7071, 0, 0, 0.7071 }, s = { 0.44, 4.4, 0.44 }, r = { 0.22, 0.01 } },
	{ "BrazoIzq", "Bloque", t = { -1.02, 4.8, -0.05 }, q = { 0.2164, 0, 0, 0.9763 }, s = { 0.48, 1, 0.48 } },
	{ "AntebrazoIzq", "Bloque", t = { -1.05, 4.5, -0.58 }, q = { 0.6088, 0, 0, 0.7934 }, s = { 0.44, 0.9, 0.44 } },
	{ "EscudoCuerpo", "Bloque", t = { -1.38, 4.6, -0.75 }, q = { 0, 0.1564, 0, 0.9877 }, s = { 0.16, 1.55, 1.25 } },
	{ "EscudoBordeSup", "Bloque", t = { -1.38, 5.33, -0.75 }, q = { 0, 0.1564, 0, 0.9877 }, s = { 0.2, 0.14, 1.32 } },
	{ "EscudoPunta", "Bloque", t = { -1.38, 3.6, -0.75 }, q = { 0.378, 0.1445, -0.0599, 0.9125 }, s = { 0.16, 0.65, 0.72 } },
	{ "EscudoEmblema", "Bloque", t = { -1.42, 4.65, -0.75 }, q = { 0, 0.1564, 0, 0.9877 }, s = { 0.22, 0.65, 0.22 } },
	{ "EscudoEmblemaH", "Bloque", t = { -1.42, 4.65, -0.75 }, q = { 0, 0.1564, 0, 0.9877 }, s = { 0.22, 0.22, 0.65 } },
}

local PIEZA_GLB: { [string]: PiezaGLB } = {}
for _, def in ipairs(PIEZAS_GLB) do
	PIEZA_GLB[def[1]] = def
end

local function rotacionGLB(def: PiezaGLB): CFrame
	local q = def.q
	return CFrame.new(0, 0, 0, q[1], q[2], q[3], q[4])
end

local function vec(t: { number }): Vector3
	return V3(t[1], t[2], t[3])
end

--------------------------------------------------------------------------------
-- Posado del caballero sobre la montura
--------------------------------------------------------------------------------
-- Todo se calcula en el "espacio del jinete" del GLB (unidades del GLB, X derecha, Y arriba, -Z delante):
-- primero cada pieza vuelve a su sitio del GLB (pose canonica), se le aplica la pose de monta y al final
-- se escala por ESCALA_JINETE y se lleva al mundo con el asiento medido en la montura.

local CASCO: { [string]: boolean } = {
	Casco = true, CascoVisera = true, CascoCruzV = true, CascoCruzH = true, PenachoBase = true, PenachoPluma = true,
}
local BRAZO_ESCUDO: { [string]: boolean } = {
	BrazoIzq = true, AntebrazoIzq = true, EscudoCuerpo = true, EscudoBordeSup = true, EscudoPunta = true,
	EscudoEmblema = true, EscudoEmblemaH = true,
}
local PIERNAS: { [string]: { lado: number, tramo: string } } = {
	MusloIzq = { lado = -1, tramo = "Muslo" }, MusloDer = { lado = 1, tramo = "Muslo" },
	EspinillaIzq = { lado = -1, tramo = "Espinilla" }, EspinillaDer = { lado = 1, tramo = "Espinilla" },
	BotaIzq = { lado = -1, tramo = "Bota" }, BotaDer = { lado = 1, tramo = "Bota" },
}

local ASIENTO_GLB = V3(0, 3.95, 0.12) -- punto de la pelvis que se apoya en la silla
local CUELLO_GLB = V3(0, 5.675, 0.1) -- base del casco (centro del escalado del casco)
local HOMBRO_IZQ_GLB = V3(-1.02, 5.3, -0.05)
-- Cadera derecha (la izquierda es la simetrica): en el borde del torso, para que el muslo baje pegado a la
-- silla y no tenga que abrirse tanto (medido en Studio: 54 grados con 0.8, 48 con 0.92 y el muslo a 32)
local CADERA_GLB = V3(0.92, 4.02, 0.12)
local LARGO_MUSLO, RADIO_MUSLO = 1.1, 0.26
local LARGO_ESPINILLA, RADIO_ESPINILLA = 1.0, 0.23
local SOLAPE_RODILLA = 0.06
local AVANCE_MUSLO = math.rad(32) -- el muslo va hacia delante
local RETRASO_ESPINILLA = math.rad(10) -- la espinilla vuelve hacia atras (rodilla flexionada)
local GIRO_BOTA = math.rad(9) -- puntera hacia fuera
local APERTURA_BRAZO_ESCUDO = math.rad(12)
local DESPLAZAMIENTO_BOTA = V3(0, -0.06, -0.12) -- centro de la bota respecto al tobillo
local HOLGURA_PIERNA = 0.05 -- distancia minima (GLB) entre la pierna y la barda
local PROF_MIN_CHEQUEO = 0.34 -- (GLB) por encima, el muslo esta sobre la silla: se permite el contacto
local ALTO_DE_PIE_GLB = 0.35 + 1.0 + 1.1 + 1.65 + 1.05 * ESCALA_CASCO -- bota + espinilla + muslo + torso + casco

-- Pose canonica (unidades del GLB) y tamano canonico de una pieza del caballero
local function canonico(p: BasePart): (CFrame?, Vector3?)
	local l, s = p:GetAttribute("LocalGLB"), p:GetAttribute("TamGLB")
	if typeof(l) == "CFrame" and typeof(s) == "Vector3" then
		return l, s -- Part reconstruida con crearDesdeGLB (los conos tienen varios tramos)
	end
	local def = PIEZA_GLB[p.Name]
	if not def then
		return nil, nil
	end
	-- MeshPart del 3D Importer: el giro del nodo va "cocido" en la malla y la pieza queda girada 180 grados
	-- en Y respecto al jinete; su tamano es la caja del bloque girado.
	local r = rotacionGLB(def)
	local s3 = vec(def.s) / 2
	local ext = V3(
		math.abs(r.XVector.X) * s3.X + math.abs(r.YVector.X) * s3.Y + math.abs(r.ZVector.X) * s3.Z,
		math.abs(r.XVector.Y) * s3.X + math.abs(r.YVector.Y) * s3.Y + math.abs(r.ZVector.Y) * s3.Z,
		math.abs(r.XVector.Z) * s3.X + math.abs(r.YVector.Z) * s3.Y + math.abs(r.ZVector.Z) * s3.Z
	) * 2
	return CF(vec(def.t)) * CFrame.Angles(0, math.pi, 0), ext
end

local function rotacionEntre(a: Vector3, b: Vector3): CFrame
	local eje = a:Cross(b)
	local c = math.clamp(a:Dot(b), -1, 1)
	if eje.Magnitude < 1e-6 then
		if c > 0 then
			return CFrame.identity
		end
		local perp = if math.abs(a.X) < 0.9 then a:Cross(Vector3.xAxis) else a:Cross(Vector3.yAxis)
		return CFrame.fromAxisAngle(perp.Unit, math.pi)
	end
	return CFrame.fromAxisAngle(eje.Unit, math.acos(c))
end

-- Medio ancho de la barda (GLB) a una profundidad (GLB) bajo el asiento, interpolando las muestras
local function anchoBarda(muestras: { { number } }, prof: number): number
	if #muestras == 0 then
		return 0
	end
	if prof <= muestras[1][1] then
		return muestras[1][2]
	end
	for i = 2, #muestras do
		local a, b = muestras[i - 1], muestras[i]
		if prof <= b[1] then
			local u = (prof - a[1]) / math.max(1e-4, b[1] - a[1])
			return a[2] + (b[2] - a[2]) * u
		end
	end
	return muestras[#muestras][2]
end

-- Peor holgura (GLB) de un tramo de pierna (cilindro aproximado) respecto a la barda
local function holguraTramo(muestras: { { number } }, inicio: Vector3, dir: Vector3, largo: number, radio: number): number
	local peor = math.huge
	for i = 1, 8 do
		local p = inicio + dir * (largo * i / 8)
		local prof = ASIENTO_GLB.Y - p.Y
		if prof > PROF_MIN_CHEQUEO then
			peor = math.min(peor, (math.abs(p.X) - radio * 1.1) - anchoBarda(muestras, prof))
		end
	end
	return peor
end

type PoseLado = { muslo: Vector3, espinilla: Vector3, rodilla: Vector3, tobillo: Vector3, abduccion: number, apertura: number, holgura: number }

-- Pierna derecha (la izquierda es la simetrica en X). Muslo: la menor apertura que pasa por fuera de la
-- barda. Espinilla: la mas vertical (incluso hacia dentro) que no la atraviesa.
local function resolverPierna(muestras: { { number } }): PoseLado
	local cadera = CADERA_GLB
	local cosA, sinA = math.cos(AVANCE_MUSLO), math.sin(AVANCE_MUSLO)
	local dirM, abd = V3(0, -1, 0), 0
	for grados = 12, 80 do
		local a = math.rad(grados)
		dirM = V3(math.sin(a) * cosA, -math.cos(a) * cosA, -sinA)
		abd = grados
		if holguraTramo(muestras, cadera, dirM, LARGO_MUSLO, RADIO_MUSLO) >= HOLGURA_PIERNA then
			break
		end
	end
	local rodilla = cadera + dirM * LARGO_MUSLO
	local cosR, sinR = math.cos(RETRASO_ESPINILLA), math.sin(RETRASO_ESPINILLA)
	local dirE, ap = V3(0, -1, 0), 0
	for grados = -20, 60 do
		local b = math.rad(grados)
		dirE = V3(math.sin(b) * cosR, -math.cos(b) * cosR, sinR)
		ap = grados
		if holguraTramo(muestras, rodilla, dirE, LARGO_ESPINILLA, RADIO_ESPINILLA) >= HOLGURA_PIERNA then
			break
		end
	end
	-- (sin muestras por debajo de la silla la holgura es "infinita": se acota para el informe)
	local holgura = math.min(
		holguraTramo(muestras, cadera, dirM, LARGO_MUSLO, RADIO_MUSLO),
		holguraTramo(muestras, rodilla, dirE, LARGO_ESPINILLA, RADIO_ESPINILLA),
		9.99
	)
	return {
		muslo = dirM,
		espinilla = dirE,
		rodilla = rodilla,
		tobillo = rodilla + dirE * (LARGO_ESPINILLA - SOLAPE_RODILLA),
		abduccion = abd,
		apertura = ap,
		holgura = holgura,
	}
end

local function espejo(v: Vector3, lado: number): Vector3
	return V3(v.X * lado, v.Y, v.Z)
end

-- Transformacion de pose (GLB -> GLB) de una pieza de pierna
local function poseTramo(info: { lado: number, tramo: string }, def: PiezaGLB, pose: PoseLado): CFrame
	local lado = info.lado
	local t = vec(def.t)
	local cadera = espejo(CADERA_GLB, lado)
	if info.tramo == "Muslo" then
		local dir = espejo(pose.muslo, lado)
		local eje = rotacionGLB(def).YVector -- eje largo del muslo en el GLB (apunta a la cadera)
		return CF(cadera + dir * (LARGO_MUSLO / 2)) * rotacionEntre(eje, -dir) * CF(-t)
	elseif info.tramo == "Espinilla" then
		local dir = espejo(pose.espinilla, lado)
		local rodilla = espejo(pose.rodilla, lado)
		return CF(rodilla + dir * (LARGO_ESPINILLA / 2 - SOLAPE_RODILLA)) * rotacionEntre(Vector3.yAxis, -dir) * CF(-t)
	end
	local tobillo = espejo(pose.tobillo, lado)
	return CF(tobillo + DESPLAZAMIENTO_BOTA) * CFrame.Angles(0, -lado * GIRO_BOTA, 0) * CF(-t)
end

export type Medidas = {
	asiento: Vector3,
	alturaAsiento: number,
	abduccionMuslo: number,
	aperturaEspinilla: number,
	holguraPiernas: number, -- studs
	perfilMedido: boolean,
	escalaJinete: number,
	alturaDePie: number,
}

-- Coloca todas las piezas del caballero (MeshParts importadas o Parts reconstruidas) sentadas en la silla
-- de la montura. Idempotente: parte siempre de la pose canonica del GLB.
function ModeloJinete.posarJinete(modelo: Model, montura: Model?): Medidas?
	montura = montura or (modelo:FindFirstChild(MONTURA) :: Model?)
	local malla = montura and mallaConHuesos(montura)
	if not montura or not malla then
		warn("[ModeloJinete] Sin montura: no se puede sentar al jinete")
		return nil
	end
	-- Los raycasts solo ven piezas en Workspace (construir() prepara el modelo sin emparentar)
	local padreOriginal = modelo.Parent
	local prestado = not modelo:IsDescendantOf(workspace)
	if prestado then
		modelo.Parent = workspace
	end
	local perfil = ModeloJinete.medirMontura(malla)
	if prestado then
		modelo.Parent = padreOriginal
	end

	local sc = ESCALA_JINETE
	-- Perfil de la barda en unidades del GLB
	local muestras: { { number } } = {}
	for _, m in ipairs(perfil.muestras) do
		table.insert(muestras, { m[1] / sc, m[2] / sc })
	end
	local pose = resolverPierna(muestras)

	local giroCuerpo = CF(ASIENTO_GLB) * CFrame.Angles(INCLINACION_TORSO, 0, 0) * CF(-ASIENTO_GLB)
	local giroBrazo = giroCuerpo * CF(HOMBRO_IZQ_GLB) * CFrame.Angles(0, 0, -APERTURA_BRAZO_ESCUDO) * CF(-HOMBRO_IZQ_GLB)
	local base = CFrame.lookAt(perfil.asiento, perfil.asiento + perfil.frente) * CF(-ASIENTO_GLB * sc)

	for _, p in ipairs(modelo:GetDescendants()) do
		if not p:IsA("BasePart") or p.Name == "HumanoidRootPart" or p:IsDescendantOf(montura) then
			continue
		end
		local l, tam = canonico(p)
		local def = PIEZA_GLB[p.Name]
		if not l or not tam or not def or PIEZAS_CABALLO_BLOQUES[p.Name] then
			continue
		end
		local local_: CFrame = l
		local tamano: Vector3 = tam
		local g: CFrame
		local pierna = PIERNAS[p.Name]
		if pierna then
			g = poseTramo(pierna, def, pose)
		elseif CASCO[p.Name] then
			local_ = CF(CUELLO_GLB + (local_.Position - CUELLO_GLB) * ESCALA_CASCO) * local_.Rotation
			tamano *= ESCALA_CASCO
			g = giroCuerpo
		elseif BRAZO_ESCUDO[p.Name] then
			g = giroBrazo
		else
			g = giroCuerpo
		end
		local final = g * local_
		p.Size = tamano * sc
		p.CFrame = base * (CF(final.Position * sc) * final.Rotation)
	end

	return {
		asiento = perfil.asiento,
		alturaAsiento = perfil.asiento.Y - perfil.suelo,
		abduccionMuslo = pose.abduccion,
		aperturaEspinilla = pose.apertura,
		holguraPiernas = pose.holgura * sc,
		perfilMedido = perfil.medido,
		escalaJinete = sc,
		alturaDePie = ALTO_DE_PIE_GLB * sc,
	}
end

--------------------------------------------------------------------------------
-- Etiqueta, prompt y acabados
--------------------------------------------------------------------------------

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

-- Prepara un modelo ya importado desde CaballeroJinete.glb (en su sitio si cfSuelo es nil).
-- Devuelve el modelo y las medidas del posado (nil si no hay montura).
function ModeloJinete.preparar(modelo: Model, cfSuelo: CFrame?): (Model, Medidas?)
	modelo.Name = "NPC_Jinete"

	local montura = ModeloJinete.montarCaballo(modelo)
	local medidas = if montura then ModeloJinete.posarJinete(modelo, montura) else nil
	ModeloJinete.aplicarAcabados(modelo)

	-- Hacia donde mira el jinete (despues del posado: visera delante del casco)
	local frente = frenteJinete(modelo)
	local torso = modelo:FindFirstChild("Torso", true)

	-- Caja delimitadora (en ejes del mundo, sin contar el HumanoidRootPart) para situarlo 3 studs
	-- sobre el suelo. No se saca el HRP del modelo para medir: desemparentarlo rompia el Ctrl+Z.
	local hrp = modelo:FindFirstChild("HumanoidRootPart") :: BasePart?
	local minimo, maximo = V3(math.huge, math.huge, math.huge), V3(-math.huge, -math.huge, -math.huge)
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			local cf, s = d.CFrame, d.Size / 2
			local ext = V3(
				math.abs(cf.RightVector.X) * s.X + math.abs(cf.UpVector.X) * s.Y + math.abs(cf.LookVector.X) * s.Z,
				math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z,
				math.abs(cf.RightVector.Z) * s.X + math.abs(cf.UpVector.Z) * s.Y + math.abs(cf.LookVector.Z) * s.Z
			)
			minimo = minimo:Min(cf.Position - ext)
			maximo = maximo:Max(cf.Position + ext)
		end
	end
	local centro, tam = (minimo + maximo) / 2, maximo - minimo
	local baseY = minimo.Y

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
	local posHrp = V3(centro.X, baseY + 3, centro.Z)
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

	-- La cola y la cabeza del caballo las anima el cliente (StarterPlayerScripts.AnimacionCaballos).
	-- Atomic: con StreamingEnabled el modelo llega al cliente con todas sus piezas a la vez.
	modelo.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	CollectionService:AddTag(modelo, ETIQUETA_ANIMACION)

	return modelo, medidas
end

--------------------------------------------------------------------------------
-- Reconstruccion sin importador: las piezas de CaballeroJinete.glb se rehacen con Parts (misma posicion,
-- giro y tamano que en el GLB, escala x2 como el import). Cada Part guarda su pose canonica (LocalGLB) y su
-- tamano (TamGLB) en unidades del GLB para que posarJinete la pueda volver a colocar.
--------------------------------------------------------------------------------

local ESCALA_GLB = 2
local SEGMENTOS_CONO = 3

local function nuevaPieza(nombre: string, forma: Enum.PartType, tamGLB: Vector3, localGLB: CFrame, base: CFrame, padre: Instance)
	local e = ESCALA_GLB
	local p = Instance.new("Part")
	p.Name = nombre
	p.Shape = forma
	p.Size = tamGLB * e
	p.CFrame = base * (CF(localGLB.Position * e) * localGLB.Rotation)
	p.Anchored = true
	p.CanCollide = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p:SetAttribute("LocalGLB", localGLB)
	p:SetAttribute("TamGLB", tamGLB)
	p.Parent = padre
end

local function crearPiezaGLB(def: PiezaGLB, base: CFrame, padre: Instance)
	local s = def.s
	local cf = CF(vec(def.t)) * rotacionGLB(def)
	local nombre, forma = def[1], def[2]
	-- Los Part cilindro tienen el eje en X: se gira 90 grados en Z para llevarlo al eje Y del GLB
	local aEjeY = CFrame.Angles(0, 0, math.pi / 2)
	if forma == "Bloque" then
		nuevaPieza(nombre, Enum.PartType.Block, vec(s), cf, base, padre)
	elseif forma == "Cilindro" then
		local r = def.r or { s[1] / 2, s[1] / 2 }
		local d = r[1] + r[2]
		nuevaPieza(nombre, Enum.PartType.Cylinder, V3(s[2], d, d), cf * aEjeY, base, padre)
	else
		-- Cono: cilindros escalonados de la base (y minima, radio r[1]) a la punta (radio r[2])
		local r = def.r or { s[1] / 2, 0 }
		local alto = s[2]
		local tramo = alto / SEGMENTOS_CONO
		for i = 1, SEGMENTOS_CONO do
			local u = (i - 0.5) / SEGMENTOS_CONO
			local d = math.max(0.05, (r[1] + (r[2] - r[1]) * u) * 2)
			local y = -alto / 2 + tramo * (i - 0.5)
			nuevaPieza(nombre, Enum.PartType.Cylinder, V3(tramo, d, d), cf * CF(0, y, 0) * aEjeY, base, padre)
		end
	end
end

-- Crea el jinete del GLB con Parts (sin montura ni etiqueta todavia). cfSuelo: punto del suelo bajo el
-- caballo, con LookVector = hacia donde mira el jinete. Devuelve el modelo sin emparentar.
function ModeloJinete.crearDesdeGLB(cfSuelo: CFrame): Model
	local modelo = Instance.new("Model")
	modelo.Name = "NPC_Jinete"
	local base = CFrame.lookAt(cfSuelo.Position, cfSuelo.Position + V3(cfSuelo.LookVector.X, 0, cfSuelo.LookVector.Z))
	for _, def in ipairs(PIEZAS_GLB) do
		crearPiezaGLB(def, base, modelo)
	end
	modelo.WorldPivot = base
	return modelo
end

--------------------------------------------------------------------------------
-- Entradas
--------------------------------------------------------------------------------

local function fmt(v: Vector3): string
	return string.format("(%.2f, %.2f, %.2f)", v.X, v.Y, v.Z)
end

-- Calibra los caballos y prepara en su sitio el jinete que ya esta colocado en Workspace. Imprime metricas.
function ModeloJinete.aplicarEnWorkspace(): Model
	local fEstablo, fPlantilla = ModeloJinete.calibrarEstablo()
	local modelo = workspace:FindFirstChild("NPC_Jinete") or workspace:FindFirstChild("CaballeroJinete")
	assert(modelo and modelo:IsA("Model"), "No hay NPC_Jinete ni CaballeroJinete en Workspace")
	local _, medidas = ModeloJinete.preparar(modelo, nil)

	local establo = workspace:FindFirstChild("Caballo")
	local mEstablo = establo and mallaConHuesos(establo)
	local montura = modelo:FindFirstChild(MONTURA)
	local mMontura = montura and mallaConHuesos(montura)
	print(string.format(
		"[ModeloJinete] Caballo del establo: %s studs de alto (factor %.3f) | PlantillaCaballo: factor %.3f | Objetivo: %.2f studs (avatar R15 ~5.5)",
		if mEstablo then string.format("%.2f", mEstablo.Size.Y) else "?",
		fEstablo,
		fPlantilla,
		ALTURA_CABALLO
	))
	if mMontura then
		print(string.format(
			"[ModeloJinete] CaballoMontura: %.2f x %.2f x %.2f studs (largo x alto x ancho), CanCollide=%s, textura=%s",
			mMontura.Size.X,
			mMontura.Size.Y,
			mMontura.Size.Z,
			tostring(mMontura.CanCollide),
			mMontura.TextureID
		))
	end
	if medidas then
		print(string.format(
			"[ModeloJinete] Asiento %s a %.2f studs del suelo (%s) | Jinete x%.2f (~%.1f studs de pie) | Muslo abierto %d°, espinilla %d° | Holgura minima piernas-barda %.2f studs",
			fmt(medidas.asiento),
			medidas.alturaAsiento,
			if medidas.perfilMedido then "medido con raycast" else "fracciones por defecto",
			medidas.escalaJinete,
			medidas.alturaDePie,
			medidas.abduccionMuslo,
			medidas.aperturaEspinilla,
			medidas.holguraPiernas
		))
	end
	return modelo
end

-- Construye un jinete nuevo con los pies del caballo en cfSuelo (LookVector = hacia donde mira):
-- clona ServerStorage.CaballeroJinete si existe (importado del GLB) o lo rehace con Parts.
-- Devuelve el modelo preparado y SIN emparentar.
function ModeloJinete.construir(cfSuelo: CFrame): Model
	local plantilla = ServerStorage:FindFirstChild("CaballeroJinete")
	if plantilla and plantilla:IsA("Model") then
		return (ModeloJinete.preparar(plantilla:Clone(), cfSuelo))
	end
	return (ModeloJinete.preparar(ModeloJinete.crearDesdeGLB(cfSuelo), nil))
end

return ModeloJinete
