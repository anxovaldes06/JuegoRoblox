--!strict
-- ModelosEquipo: modelos procedurales (solo piezas, sin assets externos) de la Espada y el Escudo.
--
--   * aplicarEspada(tool, nivel): (re)construye el aspecto de la Tool "Espada" alrededor de su Handle.
--     El Handle es una pieza invisible que se conserva, asi que se puede reconstruir con la Tool equipada.
--   * construirEscudo(nivel): devuelve un Model "EscudoDetallado" (PrimaryPart "Raiz", frente en -Z).
--
-- El nivel de la espada es Perfil.Afilado y el del escudo Perfil.NivelEscudo. El acabado cambia por
-- niveles (1, 2-3, 4-6, 7+): metal, color, gemas, runas y brillo.
-- (2026-12-10) Maza (NivelMaza), Hacha (NivelHacha), Arco (NivelArco) y Baculo (NivelBaculo) siguen el mismo patron:
-- aplicarMaza / aplicarHachaVikinga / aplicarArcoEsqueleto / aplicarBaculoAmatista(tool, nivel) con sus acabados
-- (acabadoMaza, acabadoHacha, acabadoArco, acabadoBaculo) de 4 tramos y crecimiento por nivel hasta Nv.10. Todas
-- las armas dejan un Attachment "PuntaArma" en el filo o la punta para los efectos de nivel (SistemaCombate).

local PiezasEquipoParca = require(game:GetService("ReplicatedStorage"):WaitForChild("PiezasEquipoParca"))

local ModelosEquipo = {}

local PI = math.pi
local rad = math.rad
local V3 = Vector3.new
local CF = CFrame.new
local ANG = CFrame.Angles
local MAT = Enum.Material

-- Escala global de la espada (1 = diseno original de ~5.5 studs, demasiado grande para el personaje)
local ESCALA_ESPADA = 0.68

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function oscurecer(c: Color3, f: number): Color3
	return Color3.new(c.R * f, c.G * f, c.B * f)
end

--------------------------------------------------------------------------------
-- Utilidades de construccion
--------------------------------------------------------------------------------

type Extra = {
	forma: Enum.PartType?,
	transparencia: number?,
	reflejo: number?,
	cuna: boolean?,
}

local function crear(
	padre: Instance,
	nombre: string,
	tam: Vector3,
	cf: CFrame,
	mat: Enum.Material,
	color: Color3,
	extra: Extra?
): BasePart
	local p: BasePart
	if extra and extra.cuna then
		p = Instance.new("WedgePart")
	else
		local pieza = Instance.new("Part")
		if extra and extra.forma then
			pieza.Shape = extra.forma
		end
		p = pieza
	end
	p.Name = nombre
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = tam
	p.CFrame = cf
	p.Material = mat
	p.Color = color
	if extra then
		if extra.transparencia then
			p.Transparency = extra.transparencia
		end
		if extra.reflejo then
			p.Reflectance = extra.reflejo
		end
	end
	p.Parent = padre
	return p
end

local function soldar(raiz: BasePart, pieza: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Name = "Soldadura"
	w.Part0 = raiz
	w.Part1 = pieza
	w.Parent = pieza
end

-- (2026-12-04) Pivote del Model visual = marco del Handle, guardado como PrimaryPart + PivotOffset.
-- Un Model sin PrimaryPart tiene un WorldPivot fijo en el mundo que NO sigue a sus piezas: al equipar y
-- guardar la Tool, las piezas se movian con la mano y el pivote se quedaba donde se construyo, asi que el
-- icono del inventario (MedievalUI.modeloDeTool) salia con un giro distinto cada vez. Tampoco vale el Handle
-- de la Tool en la mochila: en el cliente su CFrame puede quedar desfasado respecto a las piezas soldadas.
-- Con una pieza del propio visual como referencia, visual:GetPivot() siempre es el marco del Handle.
local function fijarPivoteVisual(visual: Model, handle: BasePart, referencia: BasePart?)
	local ref = referencia or visual:FindFirstChildWhichIsA("BasePart", true)
	if not ref then
		return
	end
	visual.PrimaryPart = ref
	ref.PivotOffset = ref.CFrame:ToObjectSpace(handle.CFrame)
end

-- (2026-12-10) Progresion visual comun de las armas que mejora el Herrero (Maza, Hacha, Arco, Baculo): 4 tramos con
-- el mismo corte que la Espada y el Escudo (1 | 2-3 | 4-6 | 7+) y, dentro de cada tramo, un crecimiento suave por
-- nivel hasta Nv.10 (k = 0..9). Cada Tool guarda su nivel en el atributo "NivelArma" (SistemaCombate solo la
-- reconstruye si cambia).
ModelosEquipo.NIVEL_MAX_ARMA = 10

function ModelosEquipo.tramoNivel(nivel: number?): number
	local n = math.max(1, math.floor(tonumber(nivel) or 1))
	return if n >= 7 then 4 elseif n >= 4 then 3 elseif n >= 2 then 2 else 1
end

-- Nivel saneado (1..10), tramo (1..4) y pasos de crecimiento (0..9)
local function datosNivel(nivel: number?): (number, number, number)
	local n = math.clamp(math.floor(tonumber(nivel) or 1), 1, ModelosEquipo.NIVEL_MAX_ARMA)
	return n, ModelosEquipo.tramoNivel(n), n - 1
end

-- Attachment "PuntaArma" (y "PuntaArmaB" en el arco): el filo / la punta del arma. SistemaCombate cuelga ahi las
-- particulas y la luz de nivel, nunca del mango ni del puno.
local function anclarPunta(padre: BasePart, pos: Vector3, nombre: string?): Attachment
	local a = Instance.new("Attachment")
	a.Name = nombre or "PuntaArma"
	a.Position = pos
	a.Parent = padre
	return a
end

-- Quita del Handle los attachments, estelas, luces y emisores de una construccion anterior
local function limpiarHandle(handle: BasePart)
	for _, hijo in ipairs(handle:GetChildren()) do
		if hijo:IsA("Attachment") or hijo:IsA("Trail") or hijo:IsA("Light") or hijo:IsA("ParticleEmitter") then
			hijo:Destroy()
		end
	end
end

--------------------------------------------------------------------------------
-- ESPADA
--------------------------------------------------------------------------------

export type AcabadoEspada = {
	tier: number,
	matHoja: Enum.Material,
	colHoja: Color3,
	reflejoHoja: number,
	colFilo: Color3,
	matFilo: Enum.Material,
	matGuarda: Enum.Material,
	colGuarda: Color3,
	reflejoGuarda: number,
	colGema: Color3?,
	matGema: Enum.Material,
	colAcanaladura: Color3,
	matAcanaladura: Enum.Material,
	brillo: Color3?,
	runas: boolean,
}

function ModelosEquipo.acabadoEspada(nivel: number): AcabadoEspada
	local n = math.max(1, math.floor(nivel))
	if n >= 7 then
		return {
			tier = 4,
			matHoja = MAT.Metal,
			colHoja = rgb(176, 214, 255),
			reflejoHoja = 0.5,
			colFilo = rgb(240, 250, 255),
			matFilo = MAT.Foil,
			matGuarda = MAT.Foil,
			colGuarda = rgb(244, 200, 88),
			reflejoGuarda = 0.35,
			colGema = rgb(90, 220, 255),
			matGema = MAT.Neon,
			colAcanaladura = rgb(110, 205, 255),
			matAcanaladura = MAT.Neon,
			brillo = rgb(120, 205, 255),
			runas = true,
		}
	elseif n >= 4 then
		return {
			tier = 3,
			matHoja = MAT.Metal,
			colHoja = rgb(216, 226, 240),
			reflejoHoja = 0.42,
			colFilo = rgb(246, 250, 255),
			matFilo = MAT.Foil,
			matGuarda = MAT.Foil,
			colGuarda = rgb(226, 180, 72),
			reflejoGuarda = 0.3,
			colGema = rgb(214, 44, 62),
			matGema = MAT.Neon,
			colAcanaladura = rgb(120, 170, 235),
			matAcanaladura = MAT.Neon,
			brillo = nil,
			runas = false,
		}
	elseif n >= 2 then
		return {
			tier = 2,
			matHoja = MAT.Metal,
			colHoja = rgb(188, 198, 212),
			reflejoHoja = 0.3,
			colFilo = rgb(234, 240, 248),
			matFilo = MAT.Foil,
			matGuarda = MAT.Metal,
			colGuarda = rgb(198, 152, 72),
			reflejoGuarda = 0.22,
			colGema = rgb(72, 128, 232),
			matGema = MAT.Glass,
			colAcanaladura = rgb(104, 112, 126),
			matAcanaladura = MAT.Metal,
			brillo = nil,
			runas = false,
		}
	end
	return {
		tier = 1,
		matHoja = MAT.Metal,
		colHoja = rgb(150, 154, 160),
		reflejoHoja = 0.14,
		colFilo = rgb(206, 210, 216),
		matFilo = MAT.Metal,
		matGuarda = MAT.CorrodedMetal,
		colGuarda = rgb(150, 106, 56),
		reflejoGuarda = 0,
		colGema = nil,
		matGema = MAT.Glass,
		colAcanaladura = rgb(78, 82, 90),
		matAcanaladura = MAT.Metal,
		brillo = nil,
		runas = false,
	}
end

-- Cilindro con eje a lo largo de Y (Handle). El largo va primero porque el eje del cilindro es X.
local function cilindroY(
	padre: Instance,
	nombre: string,
	largo: number,
	radio: number,
	centro: Vector3,
	mat: Enum.Material,
	color: Color3,
	reflejo: number?
): BasePart
	return crear(
		padre,
		nombre,
		V3(largo, radio * 2, radio * 2),
		CF(centro) * ANG(0, 0, PI / 2),
		mat,
		color,
		{ forma = Enum.PartType.Cylinder, reflejo = reflejo }
	)
end

-- Reconstruye el aspecto de la Tool alrededor de su Handle. Se puede llamar con la Tool equipada.
function ModelosEquipo.aplicarEspada(herramienta: Tool, nivel: number)
	local n = math.max(1, math.floor(nivel))
	local a = ModelosEquipo.acabadoEspada(n)

	-- Handle: pieza invisible que conserva el agarre (el engine crea RightGrip sobre ella)
	local handleInst = herramienta:FindFirstChild("Handle")
	local handle: BasePart
	if handleInst and handleInst:IsA("BasePart") then
		handle = handleInst
	else
		local nuevo = Instance.new("Part")
		nuevo.Name = "Handle"
		nuevo.Parent = herramienta
		handle = nuevo
	end
	handle.Size = V3(0.3, 0.85, 0.3)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Anchored = false
	herramienta.RequiresHandle = true
	herramienta.ToolTip = string.format("Espada Nv.%d", n)
	herramienta:SetAttribute("NivelEspada", n)
	herramienta:SetAttribute("TipoArma", "Espada") -- la Espada tambien es un arma principal (hueco 1)

	-- Eliminar el aspecto previo (piezas sueltas antiguas del template y el Model anterior)
	for _, hijo in ipairs(herramienta:GetChildren()) do
		if hijo ~= handle and (hijo:IsA("BasePart") or (hijo:IsA("Model") and hijo.Name == "VisualEspada")) then
			hijo:Destroy()
		end
	end

	local visual = Instance.new("Model")
	visual.Name = "VisualEspada"
	visual.Parent = herramienta

	-- Todo el modelo se disena a tamano "grande" y se reduce con ESCALA_ESPADA (posiciones y tamanos),
	-- asi la espada queda proporcionada al personaje sin tocar cada medida.
	local s = ESCALA_ESPADA
	local base = handle.CFrame
	local function escalar(cf: CFrame): CFrame
		return CF(cf.Position * s) * cf.Rotation
	end
	local function pieza(
		nombre: string,
		tam: Vector3,
		local_: CFrame,
		mat: Enum.Material,
		color: Color3,
		extra: Extra?
	): BasePart
		local p = crear(visual, nombre, tam * s, base * escalar(local_), mat, color, extra)
		soldar(handle, p)
		return p
	end
	local function cil(nombre: string, largo: number, radio: number, y: number, mat: Enum.Material, color: Color3, reflejo: number?)
		local p = cilindroY(visual, nombre, largo * s, radio * s, (base * CF(0, y * s, 0)).Position, mat, color, reflejo)
		p.CFrame = base * CF(0, y * s, 0) * ANG(0, 0, PI / 2)
		soldar(handle, p)
		return p
	end

	local cuero = rgb(62, 40, 26)
	local cueroClaro = rgb(92, 60, 36)

	-- Empunadura envuelta en cuero con bandas y anillos metalicos
	cil("EmpunaduraCuero", 1.0, 0.15, 0, MAT.Fabric, cuero)
	for i, y in ipairs({ -0.38, -0.13, 0.13, 0.38 }) do
		cil("BandaCuero" .. i, 0.1, 0.168, y, MAT.Leather, if i % 2 == 0 then cuero else cueroClaro)
	end
	cil("AnilloMetalSuperior", 0.07, 0.2, 0.53, a.matGuarda, a.colGuarda, a.reflejoGuarda)
	cil("AnilloMetalInferior", 0.07, 0.2, -0.53, a.matGuarda, a.colGuarda, a.reflejoGuarda)

	-- Pomo redondeado
	pieza("Pomo", V3(0.5, 0.5, 0.5), CF(0, -0.78, 0), a.matGuarda, a.colGuarda, {
		forma = Enum.PartType.Ball,
		reflejo = a.reflejoGuarda,
	})
	cil("PomoTapa", 0.1, 0.1, -1.04, a.matGuarda, oscurecer(a.colGuarda, 0.8), a.reflejoGuarda)
	if a.colGema then
		pieza("PomoGema", V3(0.16, 0.16, 0.16), CF(0, -1.12, 0), a.matGema, a.colGema, { forma = Enum.PartType.Ball })
	end

	-- Guarda cruzada ornamentada (se extiende a lo ancho de la hoja, eje X)
	local yG = 0.66
	pieza("GuardaCentro", V3(0.5, 0.26, 0.36), CF(0, yG, 0), a.matGuarda, a.colGuarda, { reflejo = a.reflejoGuarda })
	for _, lado in ipairs({ -1, 1 }) do
		pieza("GuardaBrazo", V3(0.62, 0.17, 0.26), CF(lado * 0.5, yG, 0), a.matGuarda, a.colGuarda, { reflejo = a.reflejoGuarda })
		pieza(
			"GuardaCurva",
			V3(0.38, 0.15, 0.24),
			CF(lado * 0.92, yG + 0.07, 0) * ANG(0, 0, lado * rad(26)),
			a.matGuarda,
			a.colGuarda,
			{ reflejo = a.reflejoGuarda }
		)
		pieza("GuardaRemate", V3(0.2, 0.2, 0.2), CF(lado * 1.1, yG + 0.18, 0), a.matGuarda, oscurecer(a.colGuarda, 0.9), {
			forma = Enum.PartType.Ball,
			reflejo = a.reflejoGuarda,
		})
		pieza("GuardaPlaca", V3(0.3, 0.1, 0.4), CF(lado * 0.3, yG - 0.17, 0), a.matGuarda, oscurecer(a.colGuarda, 0.85), nil)
	end
	if a.colGema then
		for _, z in ipairs({ -0.19, 0.19 }) do
			pieza("GuardaGema", V3(0.22, 0.22, 0.1), CF(0, yG, z), a.matGema, a.colGema, {
				forma = Enum.PartType.Ball,
				transparencia = if a.matGema == MAT.Glass then 0.12 else nil,
			})
		end
	end

	-- Hoja biselada: nucleo + biseles laterales mas finos + filo central + acanaladura + punta
	local k = math.min(n, 10) - 1
	local largo = 2.7 + 0.1 * k
	local ancho = 0.5 + 0.02 * k
	local yBase = 1.08
	local yCentro = yBase + largo / 2
	local grosor = 0.1
	local anchoNucleo = ancho - 0.2

	pieza("Ricasso", V3(0.34, 0.3, 0.2), CF(0, yBase - 0.02, 0), a.matGuarda, oscurecer(a.colGuarda, 0.92), { reflejo = a.reflejoGuarda })

	local hoja = pieza("HojaNucleo", V3(anchoNucleo, largo, grosor), CF(0, yCentro, 0), a.matHoja, a.colHoja, {
		reflejo = a.reflejoHoja,
	})
	for _, lado in ipairs({ -1, 1 }) do
		pieza("HojaBisel", V3(0.11, largo, 0.056), CF(lado * (anchoNucleo / 2 + 0.055), yCentro, 0), a.matFilo, a.colFilo, {
			reflejo = math.min(0.6, a.reflejoHoja + 0.15),
		})
	end
	pieza("FiloCentral", V3(0.07, largo * 0.98, 0.14), CF(0, yCentro, 0), a.matFilo, a.colFilo, {
		reflejo = math.min(0.65, a.reflejoHoja + 0.2),
	})
	local yFuller = yBase + largo * 0.4
	for _, lado in ipairs({ -1, 1 }) do
		pieza(
			"Acanaladura",
			V3(0.045, largo * 0.72, 0.112),
			CF(lado * 0.105, yFuller, 0),
			a.matAcanaladura,
			if a.matAcanaladura == MAT.Neon then a.colAcanaladura else oscurecer(a.colHoja, 0.52),
			{ transparencia = if a.matAcanaladura == MAT.Neon then 0.25 else nil }
		)
	end

	-- Punta: dos cunas (triangulo en el plano X-Y) que se juntan en el centro
	local altoPunta = 0.66
	local yPunta = yBase + largo
	pieza("PuntaDer", V3(grosor, altoPunta, ancho / 2), CF(ancho / 4, yPunta + altoPunta / 2, 0) * ANG(0, -PI / 2, 0), a.matHoja, a.colHoja, {
		cuna = true,
		reflejo = a.reflejoHoja,
	})
	pieza("PuntaIzq", V3(grosor, altoPunta, ancho / 2), CF(-ancho / 4, yPunta + altoPunta / 2, 0) * ANG(0, PI / 2, 0), a.matHoja, a.colHoja, {
		cuna = true,
		reflejo = a.reflejoHoja,
	})
	pieza("PuntaFilo", V3(0.05, altoPunta * 0.85, 0.12), CF(0, yPunta + altoPunta * 0.38, 0), a.matFilo, a.colFilo, {
		reflejo = math.min(0.65, a.reflejoHoja + 0.2),
	})

	-- Runas luminosas (solo acabado maximo) y luz suave
	if a.runas then
		for i = 1, 4 do
			pieza("Runa" .. i, V3(0.2, 0.07, 0.126), CF(0, yBase + 0.45 + (i - 1) * (largo * 0.18), 0), MAT.Neon, a.colAcanaladura, {
				transparencia = 0.15,
			})
		end
	end
	if a.brillo then
		local luz = Instance.new("PointLight")
		luz.Name = "BrilloEspada"
		luz.Color = a.brillo
		luz.Brightness = 1.2
		luz.Range = 7
		luz.Shadows = false
		luz.Parent = hoja
	end

	-- Estela del filo: apagada por defecto; AnimacionCombate la enciende solo durante el tajo.
	local inicioEstela = Instance.new("Attachment")
	inicioEstela.Name = "EstelaInicio"
	inicioEstela.Position = V3(0, (yBase + 0.25 - yCentro) * s, 0)
	inicioEstela.Parent = hoja
	local finEstela = Instance.new("Attachment")
	finEstela.Name = "EstelaFin"
	finEstela.Position = V3(0, (yPunta + altoPunta * 0.8 - yCentro) * s, 0)
	finEstela.Parent = hoja
	local colorEstela = a.brillo or a.colFilo
	local estela = Instance.new("Trail")
	estela.Name = "EstelaEspada"
	estela.Attachment0 = inicioEstela
	estela.Attachment1 = finEstela
	estela.Enabled = false
	estela.FaceCamera = false
	estela.Lifetime = 0.16
	estela.MinLength = 0.05
	estela.LightEmission = if a.brillo then 0.8 else 0.35
	estela.LightInfluence = if a.brillo then 0.2 else 0.6
	estela.Color = ColorSequence.new(colorEstela, oscurecer(colorEstela, 0.75))
	estela.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.6, 0.75),
		NumberSequenceKeypoint.new(1, 1),
	})
	estela.WidthScale = NumberSequence.new(1, 0.3)
	estela.Parent = hoja

	-- (2026-12-10) Punta de la hoja para los efectos de nivel (crece con el nivel, como la hoja)
	for _, hijo in ipairs(handle:GetChildren()) do
		if hijo:IsA("Attachment") and hijo.Name == "PuntaArma" then
			hijo:Destroy()
		end
	end
	anclarPunta(handle, V3(0, (yPunta + altoPunta * 0.5) * s, 0))

	fijarPivoteVisual(visual, handle)
end

--------------------------------------------------------------------------------
-- ESCUDO
--------------------------------------------------------------------------------

export type AcabadoEscudo = {
	tier: number,
	matBorde: Enum.Material,
	colBorde: Color3,
	reflejoBorde: number,
	colRemache: Color3,
	colMadera1: Color3,
	colMadera2: Color3,
	colEmblema: Color3,
	matEmblema: Enum.Material,
	bandas: boolean,
	pua: boolean,
}

function ModelosEquipo.acabadoEscudo(nivel: number): AcabadoEscudo
	local n = math.max(1, math.floor(nivel))
	if n >= 7 then
		return {
			tier = 4,
			matBorde = MAT.Foil,
			colBorde = rgb(240, 196, 84),
			reflejoBorde = 0.3,
			colRemache = rgb(255, 232, 150),
			colMadera1 = rgb(132, 92, 58),
			colMadera2 = rgb(116, 78, 48),
			colEmblema = rgb(120, 205, 255),
			matEmblema = MAT.Neon,
			bandas = true,
			pua = true,
		}
	elseif n >= 4 then
		return {
			tier = 3,
			matBorde = MAT.Metal,
			colBorde = rgb(198, 206, 218),
			reflejoBorde = 0.35,
			colRemache = rgb(232, 186, 76),
			colMadera1 = rgb(126, 88, 54),
			colMadera2 = rgb(110, 74, 46),
			colEmblema = rgb(228, 182, 72),
			matEmblema = MAT.SmoothPlastic,
			bandas = true,
			pua = true,
		}
	elseif n >= 2 then
		return {
			tier = 2,
			matBorde = MAT.DiamondPlate,
			colBorde = rgb(150, 158, 170),
			reflejoBorde = 0.12,
			colRemache = rgb(190, 196, 206),
			colMadera1 = rgb(112, 76, 46),
			colMadera2 = rgb(98, 64, 40),
			colEmblema = rgb(172, 38, 42),
			matEmblema = MAT.SmoothPlastic,
			bandas = false,
			pua = false,
		}
	end
	return {
		tier = 1,
		matBorde = MAT.Metal,
		colBorde = rgb(84, 86, 92),
		reflejoBorde = 0.05,
		colRemache = rgb(122, 124, 130),
		colMadera1 = rgb(104, 70, 42),
		colMadera2 = rgb(88, 58, 36),
		colEmblema = rgb(222, 208, 170),
		matEmblema = MAT.SmoothPlastic,
		bandas = false,
		pua = false,
	}
end

-- Contorno del escudo heraldico (plano X-Y). Frente hacia -Z.
local CONTORNO: { Vector2 } = {
	Vector2.new(-1.1, 1.4),
	Vector2.new(1.1, 1.4),
	Vector2.new(1.1, 0.2),
	Vector2.new(0.85, -0.6),
	Vector2.new(0, -1.65),
	Vector2.new(-0.85, -0.6),
	Vector2.new(-1.1, 0.2),
}

-- Altura del borde inferior del contorno para una coordenada |x|
local function bordeInferior(ax: number): number
	if ax >= 0.85 then
		return -0.6 + (math.min(ax, 1.1) - 0.85) / 0.25 * 0.8
	end
	return -1.65 + ax / 0.85 * 1.05
end

function ModelosEquipo.construirEscudo(nivel: number, escala: number?): Model
	local n = math.max(1, math.floor(nivel))
	local s = escala or 0.85
	local a = ModelosEquipo.acabadoEscudo(n)

	local modelo = Instance.new("Model")
	modelo.Name = "EscudoDetallado"
	modelo:SetAttribute("NivelEscudo", n)

	local raiz = crear(modelo, "Raiz", V3(0.3, 0.3, 0.3), CF(), MAT.SmoothPlastic, rgb(60, 60, 60), { transparencia = 1 })
	modelo.PrimaryPart = raiz

	-- pieza escalada y soldada a la raiz (pos y tam en unidades sin escalar; rot es solo rotacion)
	local function add(
		nombre: string,
		tam: Vector3,
		pos: Vector3,
		rot: CFrame?,
		mat: Enum.Material,
		color: Color3,
		extra: Extra?
	): BasePart
		local cf = CF(pos * s) * (rot or CFrame.identity)
		local p = crear(modelo, nombre, tam * s, cf, mat, color, extra)
		soldar(raiz, p)
		return p
	end

	-- Tablones de madera reforzada (forma de escudo heraldico)
	for i = 1, 7 do
		local x = (i - 4) * 0.3
		local yTop = 1.4
		local yBot = bordeInferior(math.abs(x) + 0.14) + 0.04
		local alto = yTop - yBot
		add(
			"Tablon" .. i,
			V3(0.29, alto, 0.16),
			V3(x, (yTop + yBot) / 2, 0),
			nil,
			MAT.WoodPlanks,
			if i % 2 == 0 then a.colMadera1 else a.colMadera2
		)
	end

	-- Listones traseros que unen los tablones
	add("ListonTrasero1", V3(2.0, 0.2, 0.1), V3(0, 0.95, 0.12), nil, MAT.Wood, oscurecer(a.colMadera2, 0.8))
	add("ListonTrasero2", V3(1.85, 0.2, 0.1), V3(0, -0.08, 0.12), nil, MAT.Wood, oscurecer(a.colMadera2, 0.8))

	-- Bandas de refuerzo (acabados altos)
	if a.bandas then
		for i, y in ipairs({ 1.02, -0.38 }) do
			add("BandaHierro" .. i, V3(if i == 1 then 2.0 else 1.7, 0.13, 0.2), V3(0, y, -0.01), nil, a.matBorde, a.colBorde, {
				reflejo = a.reflejoBorde,
			})
		end
	end

	-- Borde perimetral remachado
	for i = 1, #CONTORNO do
		local p1 = CONTORNO[i]
		local p2 = CONTORNO[(i % #CONTORNO) + 1]
		local d = p2 - p1
		local largo = d.Magnitude
		local medio = (p1 + p2) / 2
		local angulo = math.atan2(d.Y, d.X)
		add(
			"BordeMetal" .. i,
			V3(largo + 0.13, 0.15, 0.24),
			V3(medio.X, medio.Y, 0),
			ANG(0, 0, angulo),
			a.matBorde,
			a.colBorde,
			{ reflejo = a.reflejoBorde }
		)
		-- remaches en el vertice y en el centro de cada tramo
		add("Remache", V3(0.13, 0.13, 0.13), V3(p1.X, p1.Y, -0.13), nil, MAT.Metal, a.colRemache, {
			forma = Enum.PartType.Ball,
			reflejo = 0.3,
		})
		add("Remache", V3(0.11, 0.11, 0.11), V3(medio.X, medio.Y, -0.13), nil, MAT.Metal, a.colRemache, {
			forma = Enum.PartType.Ball,
			reflejo = 0.3,
		})
	end

	-- Cruz / emblema frontal en relieve
	add("EmblemaVertical", V3(0.2, 2.35, 0.08), V3(0, 0.1, -0.12), nil, a.matEmblema, a.colEmblema)
	add("EmblemaHorizontal", V3(1.55, 0.2, 0.08), V3(0, 0.62, -0.12), nil, a.matEmblema, a.colEmblema)
	for _, p in ipairs({ V3(0, 1.28, 0), V3(0, -1.08, 0), V3(-0.78, 0.62, 0), V3(0.78, 0.62, 0) }) do
		add("EmblemaRemate", V3(0.26, 0.26, 0.1), V3(p.X, p.Y, -0.12), ANG(0, 0, PI / 4), a.matEmblema, a.colEmblema)
	end

	-- Umbo central metalico (aro + cupula + punta)
	add("UmboAro", V3(0.12, 0.92, 0.92), V3(0, 0.62, -0.17), ANG(0, PI / 2, 0), a.matBorde, a.colBorde, {
		forma = Enum.PartType.Cylinder,
		reflejo = a.reflejoBorde,
	})
	add("UmboCupula", V3(0.62, 0.62, 0.62), V3(0, 0.62, -0.3), nil, MAT.Metal, a.colRemache, {
		forma = Enum.PartType.Ball,
		reflejo = 0.4,
	})
	if a.pua then
		add("UmboPua", V3(0.16, 0.16, 0.3), V3(0, 0.62, -0.58), nil, MAT.Metal, a.colRemache, {
			forma = Enum.PartType.Ball,
			reflejo = 0.4,
		})
	end

	-- Correas traseras de cuero (brazo y mano)
	add("CorreaBrazo", V3(1.1, 0.17, 0.14), V3(0, 0.55, 0.22), nil, MAT.Leather, rgb(70, 44, 28))
	add("CorreaBrazoBorde", V3(1.14, 0.06, 0.16), V3(0, 0.66, 0.22), nil, MAT.Leather, rgb(40, 26, 18))
	add("HebillaCorrea", V3(0.14, 0.2, 0.18), V3(0.42, 0.55, 0.24), nil, MAT.Metal, a.colRemache, { reflejo = 0.25 })
	add("CorreaMano", V3(0.17, 0.75, 0.14), V3(0, -0.12, 0.22), nil, MAT.Leather, rgb(70, 44, 28))
	add("AsaMano", V3(0.55, 0.14, 0.14), V3(0, -0.12, 0.36), nil, MAT.Wood, rgb(80, 54, 34), nil)
	for _, lado in ipairs({ -1, 1 }) do
		add("SoporteAsa", V3(0.1, 0.1, 0.2), V3(lado * 0.27, -0.12, 0.3), nil, MAT.Metal, a.colBorde)
	end

	-- Resplandor al bloquear (lo activa SistemaCombate con Bloqueando)
	local resplandor = Instance.new("Highlight")
	resplandor.Name = "Resplandor"
	resplandor.FillColor = rgb(110, 205, 255)
	resplandor.FillTransparency = 0.82
	resplandor.OutlineColor = rgb(160, 225, 255)
	resplandor.OutlineTransparency = 0.3
	resplandor.DepthMode = Enum.HighlightDepthMode.Occluded
	resplandor.Enabled = false
	resplandor.Adornee = modelo
	resplandor.Parent = modelo

	return modelo
end

--------------------------------------------------------------------------------
-- ENFUNDADO (copias visuales sin scripts que se sueldan al cuerpo)
--------------------------------------------------------------------------------

-- Copia visual de una Tool de arma (Handle + su modelo visual) para llevarla en la cintura.
-- Devuelve un Model con PrimaryPart = copia del Handle (eje Y = hoja/mango).
local function crearArmaEnfundada(herramienta: Tool, nombreVisual: string, nombreModelo: string): Model?
	local handle = herramienta:FindFirstChild("Handle")
	local visual = herramienta:FindFirstChild(nombreVisual)
	if not handle or not handle:IsA("BasePart") or not visual then
		return nil
	end
	local modelo = Instance.new("Model")
	modelo.Name = nombreModelo
	local raiz = handle:Clone()
	raiz:ClearAllChildren() -- sin TouchInterest, sonidos ni scripts
	raiz.Name = "Raiz"
	raiz.Parent = modelo
	modelo.PrimaryPart = raiz
	local copia = visual:Clone()
	copia.Parent = modelo
	for _, d in ipairs(copia:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("ModuleScript") then
			d:Destroy()
		elseif d:IsA("Trail") or d:IsA("Beam") then
			d.Enabled = false -- (2026-12-10) tambien los rayos de nivel de la Espada: enfundada no chisporrotea
		elseif d:IsA("ParticleEmitter") and d.Name == "ParticulasNivelArma" then
			d.Enabled = false
		elseif d:IsA("Light") and d.Name == "LuzNivelArma" then
			d:Destroy()
		elseif d:IsA("WeldConstraint") and d.Part0 == handle then
			d.Part0 = raiz -- las piezas estaban soldadas al Handle original
		elseif d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end
	raiz.Anchored = false
	raiz.CanCollide = false
	raiz.CanQuery = false
	raiz.CanTouch = false
	raiz.Massless = true
	return modelo
end

-- Espada en la cintura (Tool "Espada": Handle + VisualEspada).
function ModelosEquipo.crearEspadaEnfundada(herramienta: Tool): Model?
	return crearArmaEnfundada(herramienta, "VisualEspada", "EspadaEnfundada")
end

-- Maza en la cintura (Tool "MazaConPinchos": Handle + VisualMaza). Se usa cuando la Espada ocupa el hueco 1
-- y la Maza queda guardada en la mochila: el arma no desaparece, se ve enfundada al costado.
function ModelosEquipo.crearMazaEnfundada(herramienta: Tool): Model?
	return crearArmaEnfundada(herramienta, "VisualMaza", "MazaEnfundada")
end

-- Escudo para la espalda: el mismo modelo heraldico, sin el resaltado de bloqueo.
function ModelosEquipo.crearEscudoEnfundado(nivel: number): Model
	local modelo = ModelosEquipo.construirEscudo(nivel)
	modelo.Name = "EscudoEnfundado"
	local resplandor = modelo:FindFirstChild("Resplandor")
	if resplandor then
		resplandor:Destroy()
	end
	return modelo
end

--------------------------------------------------------------------------------
-- PIPA DE FUMAR
--------------------------------------------------------------------------------
-- Ejes del modelo (relativos al Handle): la boquilla mira a +Y (hacia la boca), la cazoleta queda
-- en -Y con la abertura hacia -Z. Tool.Grip coloca el Handle en la mano (ver SistemaAlquimista).
-- Humo: un unico ParticleEmitter "Humo" en el Attachment "Cazoleta" (el extremo de la pipa). Empieza
-- apagado; lo enciende el servidor al usarla y suelta bocanadas con Emit. "Boquilla" (la punta que va a
-- la boca) es solo una referencia para colocar la animacion.

local function emisorHumo(padre: Attachment, nombre: string, ritmo: number, tam: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = nombre
	e.Enabled = false
	e.Rate = ritmo
	e.Lifetime = NumberRange.new(1.6, 2.6)
	e.Speed = NumberRange.new(0.6, 1.4)
	e.SpreadAngle = Vector2.new(18, 18)
	e.Acceleration = V3(0.3, 1.6, 0)
	e.Drag = 1.2
	e.RotSpeed = NumberRange.new(-40, 40)
	e.Rotation = NumberRange.new(0, 360)
	e.LightInfluence = 0.6
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(rgb(235, 235, 240), rgb(170, 170, 180))
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, tam * 0.25),
		NumberSequenceKeypoint.new(0.4, tam),
		NumberSequenceKeypoint.new(1, tam * 1.8),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.5, 0.75),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Parent = padre
	return e
end

-- (Re)construye el aspecto de la Tool "PipaDeFumar" alrededor de su Handle.
function ModelosEquipo.aplicarPipa(herramienta: Tool)
	local handleInst = herramienta:FindFirstChild("Handle")
	local handle: BasePart
	if handleInst and handleInst:IsA("BasePart") then
		handle = handleInst
	else
		local nuevo = Instance.new("Part")
		nuevo.Name = "Handle"
		nuevo.Parent = herramienta
		handle = nuevo
	end
	handle.Size = V3(0.2, 0.5, 0.2)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Anchored = false
	herramienta.RequiresHandle = true
	herramienta.CanBeDropped = false
	herramienta.ToolTip = "Pipa de fumar"

	for _, hijo in ipairs(herramienta:GetChildren()) do
		if hijo:IsA("Model") and hijo.Name == "VisualPipa" then
			hijo:Destroy()
		end
	end
	for _, hijo in ipairs(handle:GetChildren()) do
		if hijo:IsA("Attachment") then
			hijo:Destroy()
		end
	end

	local visual = Instance.new("Model")
	visual.Name = "VisualPipa"
	visual.Parent = herramienta
	local base = handle.CFrame

	local madera = rgb(104, 62, 34)
	local maderaOscura = rgb(66, 38, 22)
	local ebano = rgb(28, 24, 22)
	local laton = rgb(196, 160, 82)

	local function pieza(nombre: string, tam: Vector3, local_: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
		local p = crear(visual, nombre, tam, base * local_, mat, color, extra)
		soldar(handle, p)
		return p
	end
	-- cilindro con su eje a lo largo de Y local
	local function cil(nombre: string, largo: number, radio: number, centro: CFrame, mat: Enum.Material, color: Color3, reflejo: number?): BasePart
		return pieza(nombre, V3(largo, radio * 2, radio * 2), centro * ANG(0, 0, PI / 2), mat, color, {
			forma = Enum.PartType.Cylinder,
			reflejo = reflejo,
		})
	end

	-- Cana (de la boquilla a la cazoleta), anillo de laton y boquilla de ebano
	cil("Cana", 0.95, 0.065, CF(0, 0.05, 0), MAT.Wood, madera)
	cil("AnilloLaton", 0.08, 0.085, CF(0, 0.5, 0), MAT.Metal, laton, 0.25)
	cil("Boquilla", 0.34, 0.05, CF(0, 0.7, 0), MAT.SmoothPlastic, ebano)
	pieza("BoquillaPunta", V3(0.1, 0.05, 0.13), CF(0, 0.88, 0), MAT.SmoothPlastic, ebano)

	-- Codo curvado y cazoleta (abertura hacia -Z)
	cil("Codo", 0.22, 0.085, CF(0, -0.46, -0.06) * ANG(rad(-35), 0, 0), MAT.Wood, madera)
	local yCaz, zCaz = -0.56, -0.26
	pieza("Cazoleta", V3(0.36, 0.36, 0.42), CF(0, yCaz, zCaz) * ANG(PI / 2, 0, 0) * ANG(0, 0, PI / 2), MAT.Wood, madera, {
		forma = Enum.PartType.Cylinder,
	})
	pieza("CazoletaFondo", V3(0.3, 0.3, 0.3), CF(0, yCaz, zCaz + 0.17), MAT.Wood, maderaOscura, { forma = Enum.PartType.Ball })
	pieza("AroCazoleta", V3(0.05, 0.4, 0.4), CF(0, yCaz, zCaz - 0.2) * ANG(PI / 2, 0, 0) * ANG(0, 0, PI / 2), MAT.Metal, laton, {
		forma = Enum.PartType.Cylinder,
		reflejo = 0.25,
	})
	pieza("Tabaco", V3(0.03, 0.26, 0.26), CF(0, yCaz, zCaz - 0.215) * ANG(PI / 2, 0, 0) * ANG(0, 0, PI / 2), MAT.Grass, rgb(120, 70, 30), {
		forma = Enum.PartType.Cylinder,
	})

	-- Brasa: brillo tenue que el servidor aviva mientras se fuma
	local brasa = pieza("Brasa", V3(0.02, 0.18, 0.18), CF(0, yCaz, zCaz - 0.225) * ANG(PI / 2, 0, 0) * ANG(0, 0, PI / 2), MAT.Neon, rgb(255, 120, 40), {
		forma = Enum.PartType.Cylinder,
		transparencia = 0.6,
	})
	local luz = Instance.new("PointLight")
	luz.Name = "LuzBrasa"
	luz.Color = rgb(255, 140, 60)
	luz.Brightness = 0
	luz.Range = 4
	luz.Shadows = false
	luz.Parent = brasa

	-- Boquilla: solo como referencia (la punta que va a la boca); no echa humo
	local boquilla = Instance.new("Attachment")
	boquilla.Name = "Boquilla"
	boquilla.Position = V3(0, 0.92, 0)
	boquilla.Parent = handle

	-- El humo sale solo del extremo de la pipa (la abertura de la cazoleta). El +Y del Attachment
	-- apunta hacia fuera de la abertura (-Z del Handle), que es la direccion de emision.
	local cazoleta = Instance.new("Attachment")
	cazoleta.Name = "Cazoleta"
	cazoleta.CFrame = CF(0, yCaz, zCaz - 0.24) * ANG(-PI / 2, 0, 0)
	cazoleta.Parent = handle
	local humo = emisorHumo(cazoleta, "Humo", 5, 0.4)
	humo.SpreadAngle = Vector2.new(10, 10)
	humo.Speed = NumberRange.new(0.5, 1.1)

	fijarPivoteVisual(visual, handle)
end

--------------------------------------------------------------------------------
-- PICO DE MINERO
--------------------------------------------------------------------------------
-- Ejes del modelo (relativos al Handle): el mango va a lo largo de Y, la cabeza queda en +Y
-- con la punta afilada mirando hacia -Z (golpea el suelo al bajar el brazo) y la pala en +Z.

function ModelosEquipo.aplicarPico(herramienta: Tool)
	local handleInst = herramienta:FindFirstChild("Handle")
	local handle: BasePart
	if handleInst and handleInst:IsA("BasePart") then
		handle = handleInst
	else
		local nuevo = Instance.new("Part")
		nuevo.Name = "Handle"
		nuevo.Parent = herramienta
		handle = nuevo
	end
	handle.Size = V3(0.24, 1.1, 0.24)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Anchored = false
	herramienta.RequiresHandle = true
	herramienta.CanBeDropped = false
	herramienta.ToolTip = "Pico de minero"

	for _, hijo in ipairs(herramienta:GetChildren()) do
		if hijo:IsA("Model") and hijo.Name == "VisualPico" then
			hijo:Destroy()
		end
	end
	for _, hijo in ipairs(handle:GetChildren()) do
		if hijo:IsA("Attachment") then
			hijo:Destroy()
		end
	end

	local visual = Instance.new("Model")
	visual.Name = "VisualPico"
	visual.Parent = herramienta
	local base = handle.CFrame

	local madera = rgb(112, 72, 40)
	local maderaOscura = rgb(78, 48, 26)
	local cuero = rgb(58, 36, 22)
	local hierro = rgb(138, 146, 158)
	local aceroFilo = rgb(202, 212, 224)
	local laton = rgb(186, 148, 72)

	local function pieza(nombre: string, tam: Vector3, local_: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
		local p = crear(visual, nombre, tam, base * local_, mat, color, extra)
		soldar(handle, p)
		return p
	end

	local function cil(nombre: string, largo: number, radio: number, centro: CFrame, mat: Enum.Material, color: Color3, reflejo: number?): BasePart
		return pieza(nombre, V3(largo, radio * 2, radio * 2), centro * ANG(0, 0, PI / 2), mat, color, {
			forma = Enum.PartType.Cylinder,
			reflejo = reflejo,
		})
	end

	-- Mango largo de madera, agarre envuelto en cuero y casquillo inferior
	cil("Mango", 2.45, 0.075, CF(0, 0.12, 0), MAT.Wood, madera)
	for i, y in ipairs({ -0.58, -0.42, -0.26, -0.1 }) do
		cil("AgarreCuero" .. i, 0.1, 0.088, CF(0, y, 0), MAT.Leather, if i % 2 == 0 then cuero else maderaOscura)
	end
	cil("CasquilloInferior", 0.14, 0.092, CF(0, -1.08, 0), MAT.Metal, hierro, 0.2)
	pieza("PomoInferior", V3(0.2, 0.2, 0.2), CF(0, -1.16, 0), MAT.Metal, laton, {
		forma = Enum.PartType.Ball,
		reflejo = 0.25,
	})
	cil("RemateSuperior", 0.12, 0.095, CF(0, 1.36, 0), MAT.Metal, hierro, 0.2)

	-- Cubo central de la cabeza del pico (y = 1.12)
	local yCab = 1.12
	pieza("OjoPico", V3(0.26, 0.3, 0.34), CF(0, yCab, 0), MAT.CorrodedMetal, oscurecer(hierro, 0.82), { reflejo = 0.15 })
	for _, lado in ipairs({ -1, 1 }) do
		pieza("RemacheOjo" .. lado, V3(0.08, 0.1, 0.1), CF(lado * 0.14, yCab, 0), MAT.Metal, laton, {
			forma = Enum.PartType.Ball,
			reflejo = 0.3,
		})
	end

	-- Dos brazos IGUALES en punta, en espejo respecto al ojo (2026-12-01: antes el trasero era una pala mas
	-- corta, 0.95 frente a 1.32 studs, y el pico se veia descompensado). Ambos se curvan un poco hacia abajo.
	for _, lado in ipairs({ -1, 1 }) do -- -1 = delante (-Z), 1 = detras (+Z)
		local sufijo = if lado < 0 then "" else "Trasera"
		pieza("BrazoPuntaBase" .. sufijo, V3(0.18, 0.2, 0.56), CF(0, yCab - 0.03, lado * 0.42) * ANG(rad(lado * 8), 0, 0), MAT.Metal, hierro, { reflejo = 0.22 })
		pieza(
			"PuntaAfilada" .. sufijo,
			V3(0.12, 0.16, 0.52),
			CF(0, yCab - 0.11, lado * 0.92) * ANG(rad(lado * 16), 0, 0),
			MAT.Metal,
			aceroFilo,
			{ reflejo = 0.35 }
		)
		pieza(
			"PuntaExtremo" .. sufijo,
			V3(0.07, 0.09, 0.22),
			CF(0, yCab - 0.19, lado * 1.24) * ANG(rad(lado * 22), 0, 0),
			MAT.Foil,
			aceroFilo,
			{ reflejo = 0.45 }
		)
	end

	-- Attachment en la punta del pico para chispas y polvo al picar
	local puntaAtt = Instance.new("Attachment")
	puntaAtt.Name = "PuntaPico"
	puntaAtt.Position = V3(0, yCab - 0.2, -1.32)
	puntaAtt.Parent = handle

	local chispas = Instance.new("ParticleEmitter")
	chispas.Name = "Chispas"
	chispas.Enabled = false
	chispas.Rate = 0
	chispas.Lifetime = NumberRange.new(0.25, 0.55)
	chispas.Speed = NumberRange.new(6, 14)
	chispas.SpreadAngle = Vector2.new(65, 65)
	chispas.Acceleration = V3(0, -24, 0)
	chispas.LightEmission = 0.85
	chispas.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	chispas.Color = ColorSequence.new(rgb(255, 220, 110), rgb(255, 130, 40))
	chispas.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.28),
		NumberSequenceKeypoint.new(1, 0.04),
	})
	chispas.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	chispas.Parent = puntaAtt

	-- Polvo y lascas de roca en cada golpe (lo emite el servidor en el impacto)
	local polvo = Instance.new("ParticleEmitter")
	polvo.Name = "PolvoRoca"
	polvo.Enabled = false
	polvo.Rate = 0
	polvo.Lifetime = NumberRange.new(0.6, 1.1)
	polvo.Speed = NumberRange.new(2.5, 6)
	polvo.SpreadAngle = Vector2.new(80, 80)
	polvo.Acceleration = V3(0, -6, 0)
	polvo.Drag = 2.5
	polvo.Rotation = NumberRange.new(0, 360)
	polvo.RotSpeed = NumberRange.new(-90, 90)
	polvo.LightInfluence = 0.8
	polvo.Texture = "rbxasset://textures/particles/smoke_main.dds"
	polvo.Color = ColorSequence.new(rgb(150, 140, 128), rgb(96, 90, 84))
	polvo.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1.4),
	})
	polvo.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	polvo.Parent = puntaAtt

	fijarPivoteVisual(visual, handle)
end

--------------------------------------------------------------------------------
-- FLAUTA DE PAN
--------------------------------------------------------------------------------
-- Ejes del modelo (relativos al Handle): las boquillas superiores de los 7 tubos quedan alineadas
-- cerca de y = +0.90 (misma altura de boca que la Pipa) y los tubos caen escalonados hacia -Y.

function ModelosEquipo.aplicarFlautaPan(herramienta: Tool)
	local handleInst = herramienta:FindFirstChild("Handle")
	local handle: BasePart
	if handleInst and handleInst:IsA("BasePart") then
		handle = handleInst
	else
		local nuevo = Instance.new("Part")
		nuevo.Name = "Handle"
		nuevo.Parent = herramienta
		handle = nuevo
	end
	handle.Size = V3(0.65, 0.75, 0.18)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Anchored = false
	herramienta.RequiresHandle = true
	herramienta.CanBeDropped = false
	herramienta.ToolTip = "Flauta de Pan"

	for _, hijo in ipairs(herramienta:GetChildren()) do
		if hijo:IsA("Model") and hijo.Name == "VisualFlautaPan" then
			hijo:Destroy()
		end
	end
	for _, hijo in ipairs(handle:GetChildren()) do
		if hijo:IsA("Attachment") then
			hijo:Destroy()
		end
	end

	local visual = Instance.new("Model")
	visual.Name = "VisualFlautaPan"
	visual.Parent = herramienta
	local base = handle.CFrame

	local bambuClaro = rgb(208, 174, 108)
	local bambuMedio = rgb(184, 146, 82)
	local maderaAtadura = rgb(98, 60, 32)
	local cuerda = rgb(72, 46, 26)
	local huecoOscuro = rgb(28, 20, 14)
	local jade = rgb(72, 206, 178)

	local function pieza(nombre: string, tam: Vector3, local_: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
		local p = crear(visual, nombre, tam, base * local_, mat, color, extra)
		soldar(handle, p)
		return p
	end

	local function cil(nombre: string, largo: number, radio: number, centro: CFrame, mat: Enum.Material, color: Color3): BasePart
		return pieza(nombre, V3(largo, radio * 2, radio * 2), centro * ANG(0, 0, PI / 2), mat, color, {
			forma = Enum.PartType.Cylinder,
		})
	end

	-- 7 tubos de cana escalonados (boquilla arriba en yTop = 0.90, largo decreciente de izq a der)
	local numTubos = 7
	local pasoX = 0.115
	local yTop = 0.90
	for i = 1, numTubos do
		local x = (i - (numTubos + 1) / 2) * pasoX
		local largo = 1.08 - (i - 1) * 0.085
		local yCentro = yTop - largo / 2
		local colorTubo = if i % 2 == 0 then bambuMedio else bambuClaro

		cil("Tubo" .. i, largo, 0.052, CF(x, yCentro, 0), MAT.Wood, colorTubo)
		-- Orificio superior de soplo
		cil("BocaTubo" .. i, 0.02, 0.036, CF(x, yTop + 0.004, 0), MAT.SmoothPlastic, huecoOscuro)
		-- Nudo natural del bambu a media altura
		cil("NudoTubo" .. i, 0.035, 0.057, CF(x, yTop - largo * 0.56, 0), MAT.WoodPlanks, oscurecer(colorTubo, 0.82))
	end

	-- Dos listones transversales (delante y detras) que sujetan la hilera de tubos
	local anchoTotal = numTubos * pasoX + 0.08
	for _, z in ipairs({ -0.058, 0.058 }) do
		pieza("ListonSuperior", V3(anchoTotal, 0.08, 0.026), CF(0, 0.68, z), MAT.Wood, maderaAtadura)
		pieza("ListonInferior", V3(anchoTotal * 0.96, 0.075, 0.026), CF(0, 0.44, z) * ANG(0, 0, rad(8)), MAT.Wood, maderaAtadura)
	end

	-- Ataduras de fibra en los extremos y abalorio jade del Medico Brujo
	for _, lado in ipairs({ -1, 1 }) do
		local xExt = lado * (anchoTotal / 2 - 0.04)
		pieza("AtaduraSup", V3(0.07, 0.11, 0.145), CF(xExt, 0.68, 0), MAT.Fabric, cuerda)
		pieza("AtaduraInf", V3(0.07, 0.1, 0.145), CF(xExt, 0.44 + lado * 0.02, 0), MAT.Fabric, cuerda)
	end
	pieza("CordonColgante", V3(0.025, 0.22, 0.025), CF(-anchoTotal / 2 + 0.03, 0.30, 0), MAT.Fabric, cuerda)
	pieza("AbalorioJade", V3(0.09, 0.13, 0.09), CF(-anchoTotal / 2 + 0.03, 0.17, 0), MAT.Glass, jade, {
		forma = Enum.PartType.Ball,
	})

	-- Attachment sobre las boquillas para emitir notas/particulas espirituales al tocar
	local boquilla = Instance.new("Attachment")
	boquilla.Name = "BoquillaFlauta"
	boquilla.CFrame = CF(0, yTop + 0.05, 0)
	boquilla.Parent = handle

	local notas = Instance.new("ParticleEmitter")
	notas.Name = "NotasMusicales"
	notas.Enabled = false
	notas.Rate = 10
	notas.Lifetime = NumberRange.new(1.2, 1.9)
	notas.Speed = NumberRange.new(1.1, 2.2)
	notas.SpreadAngle = Vector2.new(28, 28)
	notas.Acceleration = V3(0, 1.4, 0)
	notas.RotSpeed = NumberRange.new(-60, 60)
	notas.Rotation = NumberRange.new(0, 360)
	notas.LightEmission = 0.75
	notas.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	notas.Color = ColorSequence.new(rgb(115, 245, 205), rgb(255, 224, 120))
	notas.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.16),
		NumberSequenceKeypoint.new(0.45, 0.42),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	notas.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.7, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	notas.Parent = boquilla

	fijarPivoteVisual(visual, handle)
end


-- Constantes de ajuste rapido de la linterna
ModelosEquipo.ESCALA_LINTERNA = 1.0
-- Orienta la empuñadura para que el agarre semicircular quede en la palma y el farol cuelgue hacia abajo (-Y)
local GRIP_LINTERNA = CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(90), 0)

local COLOR_HIERRO = Color3.fromRGB(46, 44, 42)
local COLOR_LATON = Color3.fromRGB(168, 132, 68)
local COLOR_LATON_OSCURO = Color3.fromRGB(108, 84, 46)
local COLOR_CUERO = Color3.fromRGB(92, 56, 34)
local COLOR_CRISTAL = Color3.fromRGB(255, 238, 206)
local COLOR_CERA = Color3.fromRGB(244, 234, 210)
local COLOR_LLAMA_EXT = Color3.fromRGB(255, 178, 58)
local COLOR_LLAMA_INT = Color3.fromRGB(255, 244, 196)
local COLOR_LUZ_CALIDA = Color3.fromRGB(255, 192, 112)

local function crearPiezaLinterna(props: {
	Name: string,
	Parent: Instance,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Shape: Enum.PartType?,
	Transparency: number?,
	CastShadow: boolean?,
}): Part
	local p = Instance.new("Part")
	p.Name = props.Name
	p.Shape = props.Shape or Enum.PartType.Block
	p.Size = props.Size
	p.CFrame = props.CFrame
	p.Color = props.Color
	p.Material = props.Material or Enum.Material.Metal
	p.Transparency = props.Transparency or 0
	p.CastShadow = if props.CastShadow ~= nil then props.CastShadow else true
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = props.Parent
	return p
end

local function soldarPieza(base: BasePart, pieza: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = base
	w.Part1 = pieza
	w.Parent = pieza
end

local function crearCilindroVertical(
	parent: Instance,
	baseSoldar: BasePart,
	origen: CFrame,
	nombre: string,
	y: number,
	altura: number,
	diametro: number,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	castShadow: boolean?
): Part
	local p = crearPiezaLinterna({
		Name = nombre,
		Parent = parent,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(altura, diametro, diametro),
		CFrame = origen * CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = material,
		Transparency = transparency,
		CastShadow = castShadow,
	})
	soldarPieza(baseSoldar, p)
	return p
end

-- Dibuja un tubo/arco suave entre puntos locales en el plano XY (o 3D)
local function crearTuboCurvo(
	parent: Instance,
	baseSoldar: BasePart,
	origen: CFrame,
	prefijo: string,
	puntos: { Vector3 },
	grosor: number,
	color: Color3,
	material: Enum.Material?
)
	for i = 1, #puntos - 1 do
		local a = origen:PointToWorldSpace(puntos[i])
		local b = origen:PointToWorldSpace(puntos[i + 1])
		local dir = b - a
		local dist = dir.Magnitude
		if dist > 1e-4 then
			local medio = (a + b) * 0.5
			local up = if math.abs(dir.Unit:Dot(Vector3.yAxis)) > 0.99 then Vector3.xAxis else Vector3.yAxis
			local cf = CFrame.lookAt(medio, b, up) * CFrame.Angles(0, math.rad(90), 0)
			local seg = crearPiezaLinterna({
				Name = prefijo .. "_Seg" .. i,
				Parent = parent,
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(dist, grosor, grosor),
				CFrame = cf,
				Color = color,
				Material = material or Enum.Material.Metal,
			})
			soldarPieza(baseSoldar, seg)
		end

		-- Esfera de union en cada vertice intermedio para que la curva no tenga cortes
		if i > 1 then
			local nodo = crearPiezaLinterna({
				Name = prefijo .. "_Nodo" .. i,
				Parent = parent,
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(grosor, grosor, grosor),
				CFrame = CFrame.new(a),
				Color = color,
				Material = material or Enum.Material.Metal,
			})
			soldarPieza(baseSoldar, nodo)
		end
	end
end

function ModelosEquipo.aplicarLinterna(tool: Tool)
	local s = ModelosEquipo.ESCALA_LINTERNA

	-- Conservar o crear Handle invisible (punto exacto de agarre en la cima del semicirculo)
	local handle = tool:FindFirstChild("Handle") :: Part?
	if not handle then
		handle = Instance.new("Part")
		handle.Name = "Handle"
		handle.Parent = tool
	end
	handle.Size = Vector3.new(0.45 * s, 0.2 * s, 0.2 * s)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Anchored = false

	-- Limpiar visual anterior si se reconstruye
	local anterior = tool:FindFirstChild("VisualLinterna")
	if anterior then
		anterior:Destroy()
	end

	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.Grip = GRIP_LINTERNA

	local visual = Instance.new("Model")
	visual.Name = "VisualLinterna"
	visual.Parent = tool

	local origen = handle.CFrame

	-- =====================================================================
	-- 1. AGARRE SEMICIRCULAR SUPERIOR (soldado al Handle; fijo en la mano)
	-- =====================================================================
	local yBisagra = -0.38 * s
	local radioArco = 0.36 * s
	local pasosArco = 10
	local puntosArco: { Vector3 } = {}
	for i = 0, pasosArco do
		local ang = math.pi * (i / pasosArco) -- 0 (+X) -> pi (-X) pasando por arriba
		local x = math.cos(ang) * radioArco
		local y = yBisagra + math.sin(ang) * radioArco
		table.insert(puntosArco, Vector3.new(x, y, 0))
	end
	crearTuboCurvo(visual, handle, origen, "AsaSemicirculo", puntosArco, 0.055 * s, COLOR_HIERRO, Enum.Material.Metal)

	-- Empuñadura central de cuero/madera en la cima del semicirculo
	local empunadura = crearPiezaLinterna({
		Name = "EmpunaduraAsa",
		Parent = visual,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.28 * s, 0.095 * s, 0.095 * s),
		CFrame = origen * CFrame.new(0, yBisagra + radioArco, 0),
		Color = COLOR_CUERO,
		Material = Enum.Material.Leather,
	})
	soldarPieza(handle, empunadura)

	-- =====================================================================
	-- 2. ANCLA DEL CUERPO COLGANTE + MOTOR6D PARA BALANCEO PENDULAR
	-- =====================================================================
	local ancla = crearPiezaLinterna({
		Name = "AnclaCuerpo",
		Parent = visual,
		Size = Vector3.new(0.12 * s, 0.12 * s, 0.12 * s),
		CFrame = origen * CFrame.new(0, yBisagra, 0),
		Color = COLOR_HIERRO,
		Transparency = 1,
		CastShadow = false,
	})

	local pivote = Instance.new("Motor6D")
	pivote.Name = "PivoteLinterna"
	pivote.Part0 = handle
	pivote.Part1 = ancla
	pivote.C0 = CFrame.new(0, yBisagra, 0)
	pivote.C1 = CFrame.new()
	pivote.Parent = handle

	-- =====================================================================
	-- 3. CUPULA, OJALES Y CHIMENEA SUPERIOR (y = -0.38 a -0.78)
	-- =====================================================================
	-- Dos ojales donde engancha el agarre semicircular
	for _, signo in { -1, 1 } do
		local ojal = crearPiezaLinterna({
			Name = if signo < 0 then "OjalIzq" else "OjalDer",
			Parent = visual,
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.095 * s, 0.095 * s, 0.095 * s),
			CFrame = origen * CFrame.new(signo * radioArco, yBisagra, 0),
			Color = COLOR_LATON,
			Material = Enum.Material.Metal,
		})
		soldarPieza(ancla, ojal)
	end

	-- Remate superior y chimenea escalonada
	crearCilindroVertical(visual, ancla, origen, "RemateTop", -0.36 * s, 0.06 * s, 0.22 * s, COLOR_LATON, Enum.Material.Metal)
	crearCilindroVertical(visual, ancla, origen, "Chimenea", -0.46 * s, 0.16 * s, 0.32 * s, COLOR_HIERRO, Enum.Material.Metal)
	crearCilindroVertical(visual, ancla, origen, "AnilloVentilacion", -0.54 * s, 0.06 * s, 0.42 * s, COLOR_LATON_OSCURO, Enum.Material.Metal)
	crearCilindroVertical(visual, ancla, origen, "SombreroSup", -0.61 * s, 0.09 * s, 0.64 * s, COLOR_HIERRO, Enum.Material.Metal)
	crearCilindroVertical(visual, ancla, origen, "BordeSombrero", -0.67 * s, 0.05 * s, 0.78 * s, COLOR_LATON, Enum.Material.Metal)
	crearCilindroVertical(visual, ancla, origen, "PortagloboSup", -0.73 * s, 0.08 * s, 0.56 * s, COLOR_HIERRO, Enum.Material.Metal)

	-- =====================================================================
	-- 4. GLOBO DE CRISTAL REDONDEADO (y = -0.75 a -1.45)
	-- =====================================================================
	local yCentroGlobo = -1.10 * s
	local globo = crearPiezaLinterna({
		Name = "GloboCristal",
		Parent = visual,
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.76 * s, 0.80 * s, 0.76 * s),
		CFrame = origen * CFrame.new(0, yCentroGlobo, 0),
		Color = COLOR_CRISTAL,
		Material = Enum.Material.Glass,
		Transparency = 0.72,
		CastShadow = false,
	})
	soldarPieza(ancla, globo)

	-- Aro protector fino a media altura rodeando el cristal
	local radioAro = 0.41 * s
	local puntosAro: { Vector3 } = {}
	for i = 0, 12 do
		local a = (math.pi * 2) * (i / 12)
		table.insert(puntosAro, Vector3.new(math.cos(a) * radioAro, yCentroGlobo, math.sin(a) * radioAro))
	end
	crearTuboCurvo(visual, ancla, origen, "AroCristal", puntosAro, 0.028 * s, COLOR_LATON_OSCURO, Enum.Material.Metal)

	-- =====================================================================
	-- 5. VELA DE CERA, MECHA, LLAMA Y LUZ DENTRO DEL GLOBO
	-- =====================================================================
	-- Portavelas de laton
	crearCilindroVertical(visual, ancla, origen, "Portavelas", -1.42 * s, 0.05 * s, 0.34 * s, COLOR_LATON, Enum.Material.Metal)
	-- Vela de cera
	crearCilindroVertical(visual, ancla, origen, "Vela", -1.27 * s, 0.26 * s, 0.20 * s, COLOR_CERA, Enum.Material.SmoothPlastic)
	-- Mecha
	crearCilindroVertical(visual, ancla, origen, "Mecha", -1.11 * s, 0.07 * s, 0.03 * s, Color3.fromRGB(28, 24, 22), Enum.Material.Fabric, 0, false)

	-- Llama exterior (Neon)
	local llama = crearPiezaLinterna({
		Name = "LlamaLinterna",
		Parent = visual,
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.13 * s, 0.24 * s, 0.13 * s),
		CFrame = origen * CFrame.new(0, -1.01 * s, 0),
		Color = COLOR_LLAMA_EXT,
		Material = Enum.Material.Neon,
		Transparency = 0.05,
		CastShadow = false,
	})
	soldarPieza(ancla, llama)

	-- Nucleo brillante de la llama
	local nucleo = crearPiezaLinterna({
		Name = "NucleoLlama",
		Parent = visual,
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.07 * s, 0.14 * s, 0.07 * s),
		CFrame = origen * CFrame.new(0, -1.03 * s, 0),
		Color = COLOR_LLAMA_INT,
		Material = Enum.Material.Neon,
		Transparency = 0,
		CastShadow = false,
	})
	soldarPieza(ancla, nucleo)

	-- Luz principal calida
	local luz = Instance.new("PointLight")
	luz.Name = "LuzLinterna"
	luz.Color = COLOR_LUZ_CALIDA
	luz.Brightness = 1.8 -- 25% menos que el valor original (2.4)
	luz.Range = 22.5 -- 25% menos que el alcance original (30)
	luz.Shadows = true
	luz.Enabled = true
	luz.Parent = llama

	-- Particulas sutiles de calor/chispas dentro del farol
	local emisor = Instance.new("ParticleEmitter")
	emisor.Name = "ChispasVela"
	emisor.Color = ColorSequence.new(COLOR_LLAMA_INT, COLOR_LLAMA_EXT)
	emisor.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.04 * s),
		NumberSequenceKeypoint.new(1, 0),
	})
	emisor.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	emisor.Lifetime = NumberRange.new(0.25, 0.45)
	emisor.Rate = 5
	emisor.Speed = NumberRange.new(0.4, 0.8)
	emisor.EmissionDirection = Enum.NormalId.Top
	emisor.SpreadAngle = Vector2.new(15, 15)
	emisor.LightEmission = 1
	emisor.Enabled = true
	emisor.Parent = llama

	-- =====================================================================
	-- 6. DOS ASAS / TUBOS LATERALES CURVOS (clasicas de linterna de aceite)
	-- =====================================================================
	for _, signo in { -1, 1 } do
		local lado = if signo < 0 then "AsaLateralIzq" else "AsaLateralDer"
		local pts = {
			Vector3.new(signo * 0.26 * s, -0.52 * s, 0),
			Vector3.new(signo * 0.48 * s, -0.60 * s, 0),
			Vector3.new(signo * 0.56 * s, -0.82 * s, 0),
			Vector3.new(signo * 0.56 * s, -1.30 * s, 0),
			Vector3.new(signo * 0.48 * s, -1.49 * s, 0),
			Vector3.new(signo * 0.34 * s, -1.56 * s, 0),
		}
		crearTuboCurvo(visual, ancla, origen, lado, pts, 0.068 * s, COLOR_HIERRO, Enum.Material.Metal)

		-- Detalle de abrazadera de laton en cada asa lateral
		local abrazo = crearPiezaLinterna({
			Name = lado .. "_AroLaton",
			Parent = visual,
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.095 * s, 0.095 * s, 0.095 * s),
			CFrame = origen * CFrame.new(signo * 0.56 * s, yCentroGlobo, 0),
			Color = COLOR_LATON,
			Material = Enum.Material.Metal,
		})
		soldarPieza(ancla, abrazo)
	end

	-- =====================================================================
	-- 7. BASE / DEPOSITO DE ACEITE (y = -1.45 a -1.78)
	-- =====================================================================
	crearCilindroVertical(visual, ancla, origen, "PortagloboInf", -1.48 * s, 0.07 * s, 0.58 * s, COLOR_LATON, Enum.Material.Metal)
	crearCilindroVertical(visual, ancla, origen, "DepositoSup", -1.56 * s, 0.11 * s, 0.78 * s, COLOR_HIERRO, Enum.Material.Metal)
	crearCilindroVertical(visual, ancla, origen, "DepositoCuerpo", -1.66 * s, 0.12 * s, 0.86 * s, COLOR_HIERRO, Enum.Material.Metal)
	crearCilindroVertical(visual, ancla, origen, "MolduraBase", -1.74 * s, 0.05 * s, 0.90 * s, COLOR_LATON, Enum.Material.Metal)
	crearCilindroVertical(visual, ancla, origen, "PieBase", -1.78 * s, 0.04 * s, 0.80 * s, COLOR_LATON_OSCURO, Enum.Material.Metal)

	-- Tapon de llenado de aceite en un costado del deposito
	local tapon = crearPiezaLinterna({
		Name = "TaponAceite",
		Parent = visual,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.08 * s, 0.11 * s, 0.11 * s),
		CFrame = origen * CFrame.new(0.28 * s, -1.52 * s, 0.22 * s) * CFrame.Angles(math.rad(18), 0, math.rad(72)),
		Color = COLOR_LATON,
		Material = Enum.Material.Metal,
	})
	soldarPieza(ancla, tapon)

	visual.PrimaryPart = ancla
	tool:SetAttribute("Encendida", true)
end

-- Enciende o apaga la vela y la luz de una Tool Linterna (usable en servidor y cliente)
function ModelosEquipo.establecerLuzLinterna(tool: Tool, encendida: boolean)
	tool:SetAttribute("Encendida", encendida)
	local visual = tool:FindFirstChild("VisualLinterna")
	if not visual then
		return
	end

	local llama = visual:FindFirstChild("LlamaLinterna") :: BasePart?
	local nucleo = visual:FindFirstChild("NucleoLlama") :: BasePart?
	if llama then
		llama.Transparency = if encendida then 0.05 else 1
		local luz = llama:FindFirstChild("LuzLinterna") :: PointLight?
		if luz then
			luz.Enabled = encendida
		end
		local emisor = llama:FindFirstChild("ChispasVela") :: ParticleEmitter?
		if emisor then
			emisor.Enabled = encendida
		end
	end
	if nucleo then
		nucleo.Transparency = if encendida then 0 else 1
	end
end

--------------------------------------------------------------------------------
-- ARMADURA DE CUARZO (Casco, Coraza y Perneras del Picapedrero)
--------------------------------------------------------------------------------
-- Cada pieza se dibuja sobre "segmentos" del cuerpo (CFrame + tamano de una parte del cuerpo), asi el mismo
-- diseno sirve para dos cosas:
--   * aplicarArmaduraCuarzo(tool, tipo): vista 3D de la Tool (inventario, tienda) sobre un cuerpo R15
--     nominal, con piezas ANCLADAS dentro del Model "VisualArmadura" (pivote centrado y sin giro).
--   * vestirArmaduraCuarzo(personaje, tipo): la pieza puesta en el personaje (R15 o R6), medida sobre sus
--     partes reales (avatares de cualquier tamano). Cada placa va unida a su parte con un Weld cuyo C0 es
--     relativo a la parte: no hereda la pose del instante en que se crea y sigue las animaciones.
-- Estetica: placas de cuarzo lila (Ice, aspecto cristalino) sobre un armazon de acero forjado con ribetes,
-- remaches de hierro, correas de cuero y cristales de cuarzo (Glass con nucleo Neon).
-- Frente del cuerpo = -Z de cada parte (convencion de Roblox). Solo se cubren las caras que no chocan con
-- los brazos ni con la otra pierna (sin placas laterales en el torso ni en el interior de los muslos).

type SegmentoArmadura = { cf: CFrame, tam: Vector3, parte: BasePart? }
-- estilo: "Cuarzo" (por defecto) o "Hierro". El mismo diseno se reviste con otra paleta (ver estiloPlaca).
type CtxArmadura = { modelo: Model, anclado: boolean, estilo: string? }

local ARM_CUARZO = rgb(222, 190, 240)
local ARM_CUARZO_CLARO = rgb(242, 226, 252)
local ARM_CUARZO_OSC = rgb(176, 136, 210)
local ARM_CRISTAL = rgb(236, 212, 255)
local ARM_NUCLEO = rgb(250, 228, 255)
local ARM_ACERO = rgb(170, 174, 184)
local ARM_HIERRO = rgb(64, 66, 74)
local ARM_CUERO = rgb(94, 62, 40)

-- Paleta del set de HIERRO (Herreria, ArmaduraHierro): placas de hierro batido en tres tonos, ribetes de hierro
-- ennegrecido, remaches de laton, puas en lugar de cristales y umbos en lugar de gemas.
local HIE_PLACA = rgb(112, 115, 122)
local HIE_PLACA_CLARA = rgb(150, 153, 161)
local HIE_PLACA_OSC = rgb(80, 82, 90)
local HIE_RIBETE = rgb(42, 42, 46)
local HIE_LATON = rgb(178, 140, 70)
local HIE_PUA = rgb(62, 63, 68)
local HIE_PUA_PUNTA = rgb(176, 180, 188)

local function esHierro(ctx: CtxArmadura): boolean
	return ctx.estilo == "Hierro"
end

-- Traduce material/color/extra del diseno base (cuarzo) al estilo del contexto.
local function estiloPlaca(ctx: CtxArmadura, mat: Enum.Material, color: Color3, extra: Extra?): (Enum.Material, Color3, Extra?)
	if not esHierro(ctx) then
		return mat, color, extra
	end
	local forma = extra and extra.forma
	local nuevoExtra: Extra = { forma = forma, cuna = extra and extra.cuna }
	if color == ARM_CUARZO then
		return MAT.Metal, HIE_PLACA, nuevoExtra
	elseif color == ARM_CUARZO_CLARO then
		nuevoExtra.reflejo = 0.06
		return MAT.Metal, HIE_PLACA_CLARA, nuevoExtra
	elseif color == ARM_CUARZO_OSC then
		return MAT.Metal, HIE_PLACA_OSC, nuevoExtra
	elseif color == ARM_ACERO then
		return MAT.Metal, HIE_RIBETE, nuevoExtra
	elseif color == ARM_HIERRO then
		nuevoExtra.reflejo = 0.12
		return MAT.Metal, HIE_LATON, nuevoExtra
	elseif color == ARM_CUERO then
		return mat, color, extra
	end
	-- cristales y nucleos sueltos (no deberian llegar aqui: se dibujan como puas/umbos)
	return MAT.Metal, HIE_PUA, nuevoExtra
end

-- Cuerpo R15 nominal (escala 1) para la vista 3D de las Tools.
local CUERPO_NOMINAL: { [string]: SegmentoArmadura } = {
	Head = { cf = CF(0, 2.45, 0), tam = V3(1.2, 1.2, 1.2) },
	UpperTorso = { cf = CF(0, 1.0, 0), tam = V3(2, 1.6, 1) },
	LowerTorso = { cf = CF(0, 0, 0), tam = V3(2, 0.4, 1) },
	RightUpperArm = { cf = CF(1.5, 1.17, 0), tam = V3(1, 1.24, 1) },
	LeftUpperArm = { cf = CF(-1.5, 1.17, 0), tam = V3(1, 1.24, 1) },
	RightLowerArm = { cf = CF(1.5, 0.04, 0), tam = V3(1, 1.02, 1) },
	LeftLowerArm = { cf = CF(-1.5, 0.04, 0), tam = V3(1, 1.02, 1) },
	LeftUpperLeg = { cf = CF(-0.5, -0.8, 0), tam = V3(1, 1.2, 1) },
	LeftLowerLeg = { cf = CF(-0.5, -2.0, 0), tam = V3(1, 1.2, 1) },
	RightUpperLeg = { cf = CF(0.5, -0.8, 0), tam = V3(1, 1.2, 1) },
	RightLowerLeg = { cf = CF(0.5, -2.0, 0), tam = V3(1, 1.2, 1) },
	LeftFoot = { cf = CF(-0.5, -2.85, -0.15), tam = V3(0.9, 0.5, 1.2) },
	RightFoot = { cf = CF(0.5, -2.85, -0.15), tam = V3(0.9, 0.5, 1.2) },
}

-- Placa de la armadura colocada en `offset` respecto al segmento.
local function placaArmadura(
	ctx: CtxArmadura,
	seg: SegmentoArmadura,
	nombre: string,
	tam: Vector3,
	offset: CFrame,
	mat: Enum.Material,
	color: Color3,
	extra: Extra?
): BasePart
	local m2, c2, e2 = estiloPlaca(ctx, mat, color, extra)
	local p = crear(ctx.modelo, nombre, tam, seg.cf * offset, m2, c2, e2)
	if ctx.anclado then
		p.Anchored = true
	else
		local parte = seg.parte
		if parte then
			local w = Instance.new("Weld")
			w.Name = "UnionArmadura"
			w.Part0 = parte
			w.Part1 = p
			-- En el personaje seg.cf es el offset del segmento respecto a su parte (ver segmentosPersonaje)
			w.C0 = seg.cf * offset
			w.C1 = CFrame.identity
			w.Parent = p
		end
	end
	return p
end

local function remacheArmadura(ctx: CtxArmadura, seg: SegmentoArmadura, offset: CFrame, d: number?)
	local r = d or 0.09
	placaArmadura(ctx, seg, "Remache", V3(r, r, r), offset, MAT.Metal, ARM_HIERRO, { forma = Enum.PartType.Ball })
end

-- Cristal de cuarzo: prisma de cristal con punta y nucleo luminoso. `offset` es la base del cristal y su +Y
-- apunta hacia fuera.
-- Pua de hierro forjado (estilo Hierro): tres tramos escalonados girados 45 grados y punta de acero.
-- `offset` es la base y su +Y apunta hacia fuera (mismo contrato que cristalArmadura).
local function puaArmadura(ctx: CtxArmadura, seg: SegmentoArmadura, nombre: string, offset: CFrame, alto: number, ancho: number)
	local base = offset * ANG(0, PI / 4, 0)
	local tramos = { { 1.0, 0.34 }, { 0.68, 0.33 }, { 0.4, 0.22 } } -- { ancho relativo, alto relativo }
	local y = 0
	for i, t in ipairs(tramos) do
		local a, h = ancho * t[1], alto * t[2]
		local p = crear(ctx.modelo, nombre .. "Tramo" .. i, V3(a, h, a), seg.cf * base * CF(0, y + h / 2, 0), MAT.Metal, HIE_PUA)
		if ctx.anclado then
			p.Anchored = true
		elseif seg.parte then
			local w = Instance.new("Weld")
			w.Name = "UnionArmadura"
			w.Part0 = seg.parte
			w.Part1 = p
			w.C0 = seg.cf * base * CF(0, y + h / 2, 0)
			w.Parent = p
		end
		y += h
	end
	local punta = ancho * 0.22
	local p = crear(ctx.modelo, nombre .. "Punta", V3(punta, alto * 0.16, punta), seg.cf * base * CF(0, y + alto * 0.06, 0), MAT.Metal, HIE_PUA_PUNTA, { reflejo = 0.2 })
	if ctx.anclado then
		p.Anchored = true
	elseif seg.parte then
		local w = Instance.new("Weld")
		w.Name = "UnionArmadura"
		w.Part0 = seg.parte
		w.Part1 = p
		w.C0 = seg.cf * base * CF(0, y + alto * 0.06, 0)
		w.Parent = p
	end
end

local function cristalArmadura(ctx: CtxArmadura, seg: SegmentoArmadura, nombre: string, offset: CFrame, alto: number, ancho: number)
	if esHierro(ctx) then
		puaArmadura(ctx, seg, nombre, offset, alto, ancho)
		return
	end
	local base = offset * ANG(0, PI / 4, 0)
	placaArmadura(ctx, seg, nombre, V3(ancho, alto, ancho), base * CF(0, alto / 2, 0), MAT.Glass, ARM_CRISTAL, { transparencia = 0.22, reflejo = 0.12 })
	placaArmadura(
		ctx,
		seg,
		nombre .. "Punta",
		V3(ancho * 0.62, ancho * 0.62, ancho * 0.62),
		base * CF(0, alto, 0) * ANG(PI / 4, 0, PI / 4),
		MAT.Glass,
		ARM_CUARZO_CLARO,
		{ transparencia = 0.18, reflejo = 0.12 }
	)
	placaArmadura(ctx, seg, nombre .. "Nucleo", V3(ancho * 0.4, alto * 0.72, ancho * 0.4), base * CF(0, alto * 0.48, 0), MAT.Neon, ARM_NUCLEO)
end

-- Gema en rombo con engaste de acero (frente del casco y pecho de la coraza). -Z del offset = hacia fuera.
local function gemaArmadura(ctx: CtxArmadura, seg: SegmentoArmadura, nombre: string, offset: CFrame, lado: number)
	if esHierro(ctx) then
		-- Umbo: disco de hierro con aro ennegrecido y boton de laton (eje del cilindro hacia fuera, -Z)
		local eje = offset * ANG(0, PI / 2, 0)
		placaArmadura(ctx, seg, nombre .. "Aro", V3(0.06, lado * 1.35, lado * 1.35), eje, MAT.Metal, ARM_ACERO, { forma = Enum.PartType.Cylinder })
		placaArmadura(ctx, seg, nombre, V3(0.1, lado * 1.05, lado * 1.05), eje * CF(0.04, 0, 0), MAT.Metal, ARM_CUARZO_CLARO, { forma = Enum.PartType.Cylinder })
		placaArmadura(ctx, seg, nombre .. "Boton", V3(lado * 0.42, lado * 0.42, lado * 0.42), offset * CF(0, 0, -0.08), MAT.Metal, ARM_HIERRO, { forma = Enum.PartType.Ball })
		return
	end
	local rombo = offset * ANG(0, 0, PI / 4)
	placaArmadura(ctx, seg, nombre .. "Engaste", V3(lado * 1.3, lado * 1.3, 0.06), rombo, MAT.Metal, ARM_ACERO)
	placaArmadura(ctx, seg, nombre, V3(lado, lado, 0.1), rombo * CF(0, 0, -0.04), MAT.Glass, ARM_CRISTAL, { transparencia = 0.15, reflejo = 0.2 })
	placaArmadura(ctx, seg, nombre .. "Brillo", V3(lado * 0.5, lado * 0.5, 0.06), rombo * CF(0, 0, -0.06), MAT.Neon, ARM_NUCLEO)
end

local function construirCasco(ctx: CtxArmadura, cabeza: SegmentoArmadura)
	local s = cabeza.tam
	local g = 0.1 -- grosor de placa
	local ax, ay, az = s.X / 2 + 0.09, s.Y / 2, s.Z / 2 + 0.09

	-- Calota en dos niveles (abombada) sobre la cabeza
	placaArmadura(ctx, cabeza, "Calota", V3(ax * 2 + g, 0.14, az * 2 + g), CF(0, ay + 0.07, 0), MAT.Ice, ARM_CUARZO)
	placaArmadura(ctx, cabeza, "CalotaAlta", V3(ax * 1.45, 0.12, az * 1.45), CF(0, ay + 0.2, 0), MAT.Ice, ARM_CUARZO_CLARO)
	-- Laterales (cubren las orejas), cubrenuca y frente sobre el cerco
	for _, sx in ipairs({ -1, 1 }) do
		placaArmadura(ctx, cabeza, "Lateral", V3(g, ay * 1.55, az * 2 + g), CF(sx * (ax + g / 2), ay * 0.22, 0), MAT.Ice, ARM_CUARZO)
		-- Carrilleras algo abiertas hacia fuera
		placaArmadura(
			ctx,
			cabeza,
			"Carrillera",
			V3(g, ay * 0.72, az * 0.95),
			CF(sx * (ax + g / 2 + 0.02), -ay * 0.4, -az * 0.3) * ANG(0, 0, rad(sx * -6)),
			MAT.Ice,
			ARM_CUARZO_OSC
		)
		placaArmadura(ctx, cabeza, "RibeteCarrillera", V3(g * 1.3, 0.07, az * 0.97), CF(sx * (ax + g / 2 + 0.05), -ay * 0.76, -az * 0.3), MAT.Metal, ARM_ACERO)
	end
	placaArmadura(ctx, cabeza, "Nuca", V3(ax * 2 + g, ay * 1.6, g), CF(0, ay * 0.18, az + g / 2), MAT.Ice, ARM_CUARZO_OSC)
	placaArmadura(ctx, cabeza, "RibeteNuca", V3(ax * 2 + g * 1.6, 0.08, g * 1.5), CF(0, -ay * 0.6, az + g / 2), MAT.Metal, ARM_ACERO)
	placaArmadura(ctx, cabeza, "Frente", V3(ax * 2 + g, ay * 0.42, g), CF(0, ay * 0.78, -(az + g / 2)), MAT.Ice, ARM_CUARZO)

	-- Cerco de acero forjado a la altura de la frente, con remaches
	placaArmadura(ctx, cabeza, "CercoFrontal", V3(ax * 2 + g * 1.8, 0.17, g * 1.4), CF(0, ay * 0.5, -(az + g / 2)), MAT.Metal, ARM_ACERO)
	placaArmadura(ctx, cabeza, "CercoTrasero", V3(ax * 2 + g * 1.8, 0.17, g * 1.4), CF(0, ay * 0.5, az + g / 2), MAT.Metal, ARM_ACERO)
	for _, sx in ipairs({ -1, 1 }) do
		placaArmadura(ctx, cabeza, "CercoLateral", V3(g * 1.4, 0.17, az * 2 + g * 1.8), CF(sx * (ax + g / 2), ay * 0.5, 0), MAT.Metal, ARM_ACERO)
	end
	for i = -2, 2 do
		if i ~= 0 then
			remacheArmadura(ctx, cabeza, CF(i * ax * 0.42, ay * 0.5, -(az + g * 1.25)))
		end
	end

	-- Nasal de acero y gema de cuarzo en el centro del cerco
	placaArmadura(ctx, cabeza, "Nasal", V3(0.15, ay * 0.78, g * 1.2), CF(0, ay * 0.08, -(az + g * 0.7)), MAT.Metal, ARM_ACERO)
	placaArmadura(ctx, cabeza, "NasalPunta", V3(0.1, 0.1, g * 1.2), CF(0, -ay * 0.32, -(az + g * 0.7)) * ANG(0, 0, PI / 4), MAT.Metal, ARM_ACERO)
	gemaArmadura(ctx, cabeza, "GemaFrontal", CF(0, ay * 0.5, -(az + g * 1.25)), 0.16)

	-- Cresta: pletina de acero de delante atras con tres cristales de cuarzo
	placaArmadura(ctx, cabeza, "CrestaBase", V3(0.17, 0.12, az * 1.75), CF(0, ay + 0.32, 0), MAT.Metal, ARM_ACERO)
	cristalArmadura(ctx, cabeza, "CrestaCristalA", CF(0, ay + 0.36, -az * 0.5) * ANG(rad(-14), 0, 0), 0.34, 0.15)
	cristalArmadura(ctx, cabeza, "CrestaCristalB", CF(0, ay + 0.36, 0), 0.5, 0.18)
	cristalArmadura(ctx, cabeza, "CrestaCristalC", CF(0, ay + 0.36, az * 0.5) * ANG(rad(14), 0, 0), 0.3, 0.14)

	if esHierro(ctx) then
		-- Visera de hierro abatida sobre la cara, con dos ranuras de vision y respiraderos, y bisagras de laton
		local zV = -(az + g * 1.9)
		placaArmadura(ctx, cabeza, "Visera", V3(ax * 2 + g * 0.6, ay * 0.95, g * 0.8), CF(0, -ay * 0.2, zV) * ANG(rad(-6), 0, 0), MAT.Ice, ARM_CUARZO_OSC)
		placaArmadura(ctx, cabeza, "AristaVisera", V3(0.1, ay * 0.9, g * 0.6), CF(0, -ay * 0.2, zV - g * 0.55) * ANG(rad(-6), 0, 0), MAT.Metal, ARM_ACERO)
		for _, sx in ipairs({ -1, 1 }) do
			placaArmadura(ctx, cabeza, "RanuraVision", V3(ax * 0.62, 0.07, g * 0.4), CF(sx * ax * 0.42, ay * 0.1, zV - g * 0.42), MAT.SmoothPlastic, rgb(12, 12, 14))
			for k = 0, 2 do
				placaArmadura(ctx, cabeza, "Respiradero", V3(0.05, 0.05, g * 0.4), CF(sx * ax * (0.22 + k * 0.16), -ay * 0.5, zV - g * 0.42 + 0.03), MAT.SmoothPlastic, rgb(12, 12, 14))
			end
			remacheArmadura(ctx, cabeza, CF(sx * (ax + g * 0.9), ay * 0.18, -az * 0.55), 0.13)
		end
	end
end

local function construirCoraza(ctx: CtxArmadura, torso: SegmentoArmadura, cadera: SegmentoArmadura?)
	local s = torso.tam
	local g = 0.12
	-- El ancho no sobresale del torso (los brazos estan pegados a sus costados)
	local ax, ay, az = s.X / 2 * 0.98, s.Y / 2, s.Z / 2 + 0.07

	-- Peto con pectoral abombado, arista central y faja inferior
	placaArmadura(ctx, torso, "Peto", V3(ax * 2, ay * 1.82, g), CF(0, -ay * 0.04, -(az + g / 2)), MAT.Ice, ARM_CUARZO)
	placaArmadura(ctx, torso, "Pectoral", V3(ax * 1.62, ay * 0.72, g * 0.9), CF(0, ay * 0.36, -(az + g * 1.3)), MAT.Ice, ARM_CUARZO_CLARO)
	-- Arista apoyada en el peto (cara exterior en az + g) y asomando 0.01 sobre el pectoral
	placaArmadura(ctx, torso, "Arista", V3(0.13, ay * 1.7, 0.1), CF(0, -ay * 0.06, -(az + g + 0.05)), MAT.Metal, ARM_ACERO)
	placaArmadura(ctx, torso, "FajaPeto", V3(ax * 1.9, ay * 0.3, g * 0.8), CF(0, -ay * 0.6, -(az + g * 1.2)), MAT.Ice, ARM_CUARZO_OSC)
	placaArmadura(ctx, torso, "RibetePeto", V3(ax * 2 + 0.04, 0.08, g * 1.4), CF(0, ay * 0.88, -(az + g / 2)), MAT.Metal, ARM_ACERO)
	gemaArmadura(ctx, torso, "GemaPecho", CF(0, ay * 0.36, -(az + g * 1.85)), 0.3)
	for _, sx in ipairs({ -1, 1 }) do
		for _, fy in ipairs({ 0.62, -0.1, -0.6 }) do
			remacheArmadura(ctx, torso, CF(sx * ax * 0.86, ay * fy, -(az + g * 1.05)))
		end
	end

	-- Espaldar
	placaArmadura(ctx, torso, "Espaldar", V3(ax * 2, ay * 1.82, g), CF(0, -ay * 0.04, az + g / 2), MAT.Ice, ARM_CUARZO_OSC)
	placaArmadura(ctx, torso, "EspinazoEspaldar", V3(0.12, ay * 1.6, 0.07), CF(0, -ay * 0.04, az + g + 0.03), MAT.Metal, ARM_ACERO)
	placaArmadura(ctx, torso, "RibeteEspaldar", V3(ax * 2 + 0.04, 0.08, g * 1.4), CF(0, ay * 0.88, az + g / 2), MAT.Metal, ARM_ACERO)

	-- Gorjal: marco de acero alrededor del cuello (deja hueco para la cabeza)
	-- (a ras del borde superior del torso: no roza la barbilla)
	placaArmadura(ctx, torso, "GorjalFrente", V3(ax * 1.05, 0.16, g), CF(0, ay - 0.02, -az * 0.62), MAT.Metal, ARM_ACERO)
	placaArmadura(ctx, torso, "GorjalTrasero", V3(ax * 1.05, 0.16, g), CF(0, ay - 0.02, az * 0.62), MAT.Metal, ARM_ACERO)
	for _, sx in ipairs({ -1, 1 }) do
		placaArmadura(ctx, torso, "GorjalLado", V3(g, 0.16, az * 1.34), CF(sx * ax * 0.5, ay - 0.02, 0), MAT.Metal, ARM_ACERO)
	end

	-- Hombreras: dos capas apiladas sobre el hombro, inclinadas hacia fuera, con ribete y punta de cristal.
	-- Van por ENCIMA del brazo (el brazo R15 ocupa |x| 1..2 bajo el borde superior del torso).
	for _, sx in ipairs({ -1, 1 }) do
		-- Centradas sobre la articulacion del hombro: el extremo interior toca el gorjal (no flotan sueltas)
		local hombro = CF(sx * (ax - 0.02), ay + 0.1, 0)
		local caida = ANG(0, 0, rad(-sx * 20))
		placaArmadura(ctx, torso, "Hombrera", V3(0.84, 0.2, az * 2 + 0.26), hombro * caida, MAT.Ice, ARM_CUARZO)
		placaArmadura(ctx, torso, "HombreraAlta", V3(0.6, 0.14, az * 2 + 0.1), hombro * caida * CF(-sx * 0.06, 0.16, 0), MAT.Ice, ARM_CUARZO_OSC)
		placaArmadura(ctx, torso, "RibeteHombrera", V3(0.88, 0.07, az * 2 + 0.3), hombro * caida * CF(0, -0.1, 0), MAT.Metal, ARM_ACERO)
		remacheArmadura(ctx, torso, hombro * caida * CF(sx * 0.2, 0.02, -(az + 0.14)))
		cristalArmadura(ctx, torso, "PuntaHombrera", hombro * caida * CF(-sx * 0.06, 0.22, 0) * ANG(0, 0, rad(-sx * 12)), 0.4, 0.16)
	end

	-- Costados: van por dentro del volumen del brazo (|x| 1..1.12 frente a un brazo R15 en |x| 1..2), asi
	-- que no asoman en reposo; cierran la coraza en la vista 3D y cuando se levanta el brazo.
	-- (a toda la altura del peto: la coraza cierra el torso por los lados)
	for _, sx in ipairs({ -1, 1 }) do
		placaArmadura(ctx, torso, "Costado", V3(g, ay * 1.82, az * 2 + g * 2), CF(sx * (s.X / 2 + g / 2), -ay * 0.04, 0), MAT.Ice, ARM_CUARZO_OSC)
		placaArmadura(ctx, torso, "RibeteCostado", V3(g * 1.3, 0.07, az * 2 + g * 2), CF(sx * (s.X / 2 + g / 2), ay * 0.88, 0), MAT.Metal, ARM_ACERO)
	end

	-- Cinturon de cuero (cuatro tiras alrededor de las placas, hueco por dentro) con hebilla de acero
	local cx, cz = s.X / 2 + g + 0.02, az + g + 0.02
	placaArmadura(ctx, torso, "Cinturon", V3(cx * 2, 0.2, 0.05), CF(0, -ay * 0.88, -(cz - 0.025)), MAT.Leather, ARM_CUERO)
	placaArmadura(ctx, torso, "CinturonTrasero", V3(cx * 2, 0.2, 0.05), CF(0, -ay * 0.88, cz - 0.025), MAT.Leather, ARM_CUERO)
	for _, sx in ipairs({ -1, 1 }) do
		placaArmadura(ctx, torso, "CinturonLado", V3(0.05, 0.2, cz * 2), CF(sx * (cx - 0.025), -ay * 0.88, 0), MAT.Leather, ARM_CUERO)
	end
	placaArmadura(ctx, torso, "Hebilla", V3(0.34, 0.26, 0.08), CF(0, -ay * 0.88, -(az + g + 0.06)), MAT.Metal, ARM_ACERO)
	placaArmadura(ctx, torso, "HebillaHueco", V3(0.18, 0.12, 0.09), CF(0, -ay * 0.88, -(az + g + 0.065)), MAT.Leather, ARM_CUERO)

	-- Faldar: lamas delanteras y traseras colgando de la cadera (sin laterales, ahi van las manos)
	if cadera then
		local c = cadera.tam
		local bz = c.Z / 2 + 0.07 + g + 0.06 -- por fuera del cinturon y de los quijotes (sin z-fighting)
		-- La lama empieza en el borde superior de la cadera (justo bajo el cinturon: sin hueco) y cuelga 0.6
		local centroLama = c.Y / 2 - 0.3
		for _, sz in ipairs({ -1, 1 }) do
			local nombre = if sz < 0 then "FaldarDelantero" else "FaldarTrasero"
			for _, sx in ipairs({ -1, 1 }) do
				local lama = CF(sx * c.X * 0.25, centroLama, sz * bz) * ANG(rad(-sz * 10), 0, 0)
				placaArmadura(ctx, cadera, nombre, V3(c.X * 0.47, 0.6, 0.08), lama, MAT.Ice, if sz < 0 then ARM_CUARZO else ARM_CUARZO_OSC)
				placaArmadura(ctx, cadera, nombre .. "Ribete", V3(c.X * 0.48, 0.07, 0.1), lama * CF(0, -0.29, 0), MAT.Metal, ARM_ACERO)
				remacheArmadura(ctx, cadera, lama * CF(0, 0.12, sz * 0.05), 0.08)
			end
		end
		-- Lamas laterales: cierran la cadera por los lados (abiertas 10 grados hacia fuera)
		for _, sx in ipairs({ -1, 1 }) do
			local lama = CF(sx * (c.X / 2 + g + 0.04), centroLama, 0) * ANG(0, 0, rad(sx * 10))
			placaArmadura(ctx, cadera, "FaldarLateral", V3(0.08, 0.6, c.Z + 0.1), lama, MAT.Ice, ARM_CUARZO_OSC)
			placaArmadura(ctx, cadera, "FaldarLateralRibete", V3(0.1, 0.07, c.Z + 0.12), lama * CF(0, -0.29, 0), MAT.Metal, ARM_ACERO)
		end
	end
end

-- Placa frontal redondeada: lama central y dos laterales giradas 35 grados hacia atras (rodean la pierna en
-- vez de ser una tabla plana). `z` es la distancia de la cara interior al eje de la pierna.
local function placaRedonda(
	ctx: CtxArmadura,
	seg: SegmentoArmadura,
	nombre: string,
	ancho: number,
	alto: number,
	y: number,
	z: number,
	grosor: number,
	colorCentro: Color3,
	colorLado: Color3
)
	local wc, wl = ancho * 0.52, ancho * 0.3
	placaArmadura(ctx, seg, nombre, V3(wc, alto, grosor), CF(0, y, -(z + grosor / 2)), MAT.Ice, colorCentro)
	for _, sx in ipairs({ -1, 1 }) do
		local bisagra = CF(sx * wc / 2, y, -(z + grosor / 2))
		placaArmadura(ctx, seg, nombre .. "Lado", V3(wl, alto * 0.92, grosor), bisagra * ANG(0, rad(-sx * 35), 0) * CF(sx * wl / 2, 0, 0), MAT.Ice, colorLado)
	end
end

-- Perneras (rediseno 2026-11-29): cada segmento mide de articulacion a articulacion (cadera-rodilla y
-- rodilla-tobillo, ver segmentosPersonaje), no por la caja de la malla, que en muchos avatares es mucho mayor
-- y se solapa con el segmento vecino. Quijote y greba redondeados de tres lamas, ribetes y arista de acero,
-- rodillera en rombo justo sobre la rodilla con aleta exterior y un cristal, y las correas solo por detras
-- (por delante parecian cajones). Sin placas en el lado interior (chocarian con la otra pierna).
local function construirPerneras(ctx: CtxArmadura, piernas: { { muslo: SegmentoArmadura, espinilla: SegmentoArmadura, pie: SegmentoArmadura?, lado: number } })
	local g = 0.08
	for _, pierna in ipairs(piernas) do
		local muslo, espinilla, lado = pierna.muslo, pierna.espinilla, pierna.lado

		-- QUIJOTE (muslo): de justo bajo la cadera a justo sobre la rodilla
		local m = muslo.tam
		local largo = m.Y
		local mz = m.Z / 2 + 0.03
		-- (llega hasta la rodillera: medido en Play, con 0.8 del largo quedaba una franja de pierna a la vista)
		local altoQ = largo * 0.9
		local yQ = -largo * 0.02
		placaRedonda(ctx, muslo, "Quijote", m.X * 0.98, altoQ, yQ, mz, g, ARM_CUARZO, ARM_CUARZO_OSC)
		-- Placa exterior y trasera: de perfil y por detras tambien se ve armadura (no hay placa interior)
		placaArmadura(ctx, muslo, "QuijoteExterior", V3(g, altoQ * 0.94, m.Z * 0.9), CF(lado * (m.X / 2 + g / 2), yQ, m.Z * 0.04), MAT.Ice, ARM_CUARZO_OSC)
		placaArmadura(ctx, muslo, "QuijoteTrasero", V3(m.X * 0.98, altoQ * 0.94, g), CF(0, yQ, m.Z / 2 + 0.03 + g / 2), MAT.Ice, ARM_CUARZO_OSC)
		-- Placa interior fina y pegada a la pierna: la pierna queda cubierta por los cuatro lados
		placaArmadura(ctx, muslo, "QuijoteInterior", V3(0.05, altoQ * 0.94, m.Z * 0.9), CF(-lado * (m.X / 2 + 0.025), yQ, 0), MAT.Ice, ARM_CUARZO_OSC)
		placaArmadura(ctx, muslo, "RibeteQuijote", V3(m.X * 0.56, 0.07, g * 1.5), CF(0, yQ + altoQ / 2, -(mz + g / 2)), MAT.Metal, ARM_ACERO)
		placaArmadura(ctx, muslo, "BordeQuijote", V3(m.X * 0.56, 0.06, g * 1.5), CF(0, yQ - altoQ / 2, -(mz + g / 2)), MAT.Metal, ARM_ACERO)
		for _, sx in ipairs({ -1, 1 }) do
			remacheArmadura(ctx, muslo, CF(sx * m.X * 0.19, yQ + altoQ / 2 - 0.12, -(mz + g + 0.01)), 0.07)
		end
		-- Correa trasera (solo se ve por detras y de perfil)
		placaArmadura(ctx, muslo, "CorreaQuijote", V3(m.X * 0.84, 0.09, 0.04), CF(0, yQ, m.Z / 2 + 0.03 + g + 0.02), MAT.Leather, ARM_CUERO)

		-- RODILLERA: rombo de acero con cuarzo centrado en la articulacion (borde superior de la espinilla)
		local e = espinilla.tam
		local corto = e.Y
		local ez = e.Z / 2 + 0.03
		local lado2 = math.clamp(math.min(e.X * 0.62, corto * 0.75 + 0.1), 0.3, 0.6)
		-- Todo el conjunto de la rodilla (guardarrodilla, ribetes, rombo y rodela) va unido a la ESPINILLA y
		-- centrado en la articulacion, asi se mueve como una sola pieza. Antes la guardarrodilla iba unida al
		-- muslo y el rombo a la espinilla: con la rodilla doblada (32 grados en reposo, medido en Play) cada
		-- chapa giraba con su hueso y se separaban. La guardarrodilla sube por encima de la articulacion y
		-- tapa por delante la junta con el muslo.
		local zRodilla = math.max(mz, ez) + g + 0.01
		local anchoRodilla = math.max(m.X, e.X) * 0.98
		placaRedonda(ctx, espinilla, "Guardarrodilla", anchoRodilla, 0.36, corto / 2 + 0.04, zRodilla, g, ARM_CUARZO_CLARO, ARM_CUARZO)
		placaArmadura(ctx, espinilla, "RibeteGuardarrodilla", V3(anchoRodilla * 0.56, 0.06, g * 1.4), CF(0, corto / 2 + 0.22, -(zRodilla + g * 0.5)), MAT.Metal, ARM_ACERO)
		placaArmadura(ctx, espinilla, "BordeGuardarrodilla", V3(anchoRodilla * 0.56, 0.06, g * 1.4), CF(0, corto / 2 - 0.14, -(zRodilla + g * 0.5)), MAT.Metal, ARM_ACERO)
		local rodilla = CF(0, corto / 2, -(zRodilla + g + 0.04)) * ANG(rad(-10), 0, 0) -- por delante de la guardarrodilla
		placaArmadura(ctx, espinilla, "RodilleraMarco", V3(lado2, lado2, g), rodilla * ANG(0, 0, PI / 4), MAT.Metal, ARM_ACERO)
		placaArmadura(ctx, espinilla, "Rodillera", V3(lado2 * 0.74, lado2 * 0.74, g), rodilla * CF(0, 0, -g * 0.6) * ANG(0, 0, PI / 4), MAT.Ice, ARM_CUARZO_CLARO)
		cristalArmadura(ctx, espinilla, "CristalRodilla", rodilla * CF(0, 0, -g * 1.1) * ANG(rad(-90), 0, 0), lado2 * 0.3, lado2 * 0.22)
		-- Rodela redonda de acero pegada al lado exterior de la rodilla (el rombo lateral sobresalia)
		placaArmadura(ctx, espinilla, "RodelaRodilla", V3(g, lado2 * 0.7, lado2 * 0.7), CF(lado * (e.X / 2 + g * 2.5 + 0.02), corto / 2, -ez * 0.1), MAT.Metal, ARM_ACERO, { forma = Enum.PartType.Cylinder })
		remacheArmadura(ctx, espinilla, CF(lado * (e.X / 2 + g * 3 + 0.03), corto / 2, -ez * 0.1), 0.08)

		-- GREBA (espinilla): de bajo la rodillera al tobillo, con arista central, borde inferior abierto y
		-- placa trasera
		-- (empieza justo bajo la rodilla y la rodillera la tapa por delante: medido en Play, empezando
		-- 0.55 x rombo mas abajo quedaba una franja de pierna a la vista alrededor de la rodilla)
		local altoG = math.max(0.25, corto - 0.03)
		local yG = -corto / 2 + altoG / 2
		placaRedonda(ctx, espinilla, "Greba", e.X * 0.98, altoG, yG, ez, g, ARM_CUARZO, ARM_CUARZO_OSC)
		placaArmadura(ctx, espinilla, "AristaGreba", V3(0.07, altoG * 0.9, 0.05), CF(0, yG, -(ez + g + 0.02)), MAT.Metal, ARM_ACERO)
		placaArmadura(ctx, espinilla, "BordeGreba", V3(e.X * 0.6, 0.07, g * 1.6), CF(0, yG - altoG / 2, -(ez + g / 2 + 0.01)), MAT.Metal, ARM_ACERO)
		-- Exterior y trasera suben 0.2 por FUERA de las del muslo: al doblar la rodilla tapan la junta de perfil y
		-- por detras (medido en Play) sin parpadear donde se solapan
		placaArmadura(ctx, espinilla, "GrebaTrasera", V3(e.X * 0.98, altoG * 0.96 + 0.2, g), CF(0, yG + 0.1, e.Z / 2 + 0.03 + g * 1.5 + 0.005), MAT.Ice, ARM_CUARZO_OSC)
		placaArmadura(ctx, espinilla, "GrebaExterior", V3(g, altoG * 0.94 + 0.2, e.Z * 0.9), CF(lado * (e.X / 2 + g * 1.5 + 0.005), yG + 0.1, e.Z * 0.04), MAT.Ice, ARM_CUARZO_OSC)
		placaArmadura(ctx, espinilla, "GrebaInterior", V3(0.05, altoG * 0.94, e.Z * 0.9), CF(-lado * (e.X / 2 + 0.025), yG, 0), MAT.Ice, ARM_CUARZO_OSC)

		-- ESCARPE (pie): empeine inclinado desde el tobillo, puntera y ribete de acero
		local pie = pierna.pie
		if pie then
			local f = pie.tam
			placaArmadura(ctx, pie, "Empeine", V3(f.X * 0.92, g, f.Z * 0.56), CF(0, f.Y * 0.08, -f.Z * 0.14) * ANG(rad(-16), 0, 0), MAT.Ice, ARM_CUARZO)
			placaArmadura(ctx, pie, "Puntera", V3(f.X * 0.92, f.Y * 0.36, g), CF(0, -f.Y * 0.2, -(f.Z / 2 + g / 2)), MAT.Ice, ARM_CUARZO_OSC)
			placaArmadura(ctx, pie, "RibeteEscarpe", V3(f.X * 0.96, 0.06, g * 1.4), CF(0, f.Y * 0.16, f.Z * 0.12) * ANG(rad(-16), 0, 0), MAT.Metal, ARM_ACERO)
			remacheArmadura(ctx, pie, CF(0, f.Y * 0.15, -f.Z * 0.14) * ANG(rad(-16), 0, 0), 0.07)
		end
		placaArmadura(ctx, espinilla, "CorreaGreba", V3(e.X * 0.84, 0.08, 0.04), CF(0, yG, e.Z / 2 + 0.03 + g * 2 + 0.03), MAT.Leather, ARM_CUERO)
	end
end

-- Construye la pieza `tipo` sobre los segmentos dados. Devuelve false si faltan segmentos.
--------------------------------------------------------------------------------
-- CASCO VIKINGO (botin del Esqueleto Guerrero, 2026-12-09)
--------------------------------------------------------------------------------
-- Inspirado en el casco del Esqueleto Guerrero (diseño3d/Esqueletos/generar_esqueletos_vikingos.py, casco(True)):
-- calota de hierro abombada (elipsoide con SpecialMesh Sphere: su mitad inferior queda DENTRO de la cabeza, asi no
-- tapa los ojos), banda de la frente de hierro ennegrecido con 12 remaches y ribete de cuero, cuatro flejes que
-- suben a la cima con un boton, nasal que baja entre los ojos y dos CUERNOS curvos de hueso (tramos que se afinan,
-- anillos y punta oscura) encajados con un casquillo metalico. Medido sobre el segmento de la cabeza (frente -Z).

local VIK_METAL = rgb(136, 138, 144)
local VIK_METAL_OSC = rgb(70, 70, 76)
local VIK_OXIDO = rgb(116, 76, 52)
local VIK_CUERO = rgb(112, 70, 44)
local VIK_CUERNO = rgb(230, 216, 180)
local VIK_CUERNO_PUNTA = rgb(92, 80, 64)
local VIK_HUESO_OSC = rgb(168, 152, 118)

-- Marco con -Z (LookVector) de `desde` a `hasta`; el vector "arriba" se elige para no ser paralelo
local function marcoEntre(desde: Vector3, hasta: Vector3, arriba: Vector3?): CFrame
	local dir = hasta - desde
	local medio = (desde + hasta) / 2
	if dir.Magnitude < 1e-4 then
		return CF(medio)
	end
	local up = arriba or V3(0, 1, 0)
	if math.abs(dir.Unit:Dot(up.Unit)) > 0.95 then
		up = if math.abs(dir.Unit.X) < 0.9 then V3(1, 0, 0) else V3(0, 0, 1)
	end
	return CFrame.lookAt(medio, medio + dir, up)
end

local function construirCascoVikingo(ctx: CtxArmadura, cabeza: SegmentoArmadura)
	local s = cabeza.tam
	local ay = s.Y / 2
	-- Banda de la frente (por encima de los ojos) y calota elipsoidal cuyo borde coincide con la banda
	local yBanda = ay * 0.5
	local yCentro = yBanda + ay * 0.23
	local ry = ay * 1.45 - yCentro
	local seno0 = (yBanda - yCentro) / ry
	local coseno0 = math.sqrt(math.max(0.05, 1 - seno0 * seno0))
	local rx = (s.X / 2 + 0.09) / coseno0
	local rz = (s.Z / 2 + 0.09) / coseno0
	local calota = placaArmadura(ctx, cabeza, "Calota", V3(rx * 2, ry * 2, rz * 2), CF(0, yCentro, 0), MAT.Metal, VIK_METAL, { reflejo = 0.04 })
	local malla = Instance.new("SpecialMesh")
	malla.MeshType = Enum.MeshType.Sphere
	malla.Parent = calota

	-- Anillo de segmentos (banda y ribete) siguiendo la elipse de la cabeza
	local function anillo(nombre: string, y: number, ax: number, az: number, n: number, alto: number, grosor: number, mat: Enum.Material, color: Color3)
		for k = 0, n - 1 do
			local a0 = 2 * PI * k / n
			local a1 = 2 * PI * (k + 1) / n
			local p0 = V3(ax * math.cos(a0), y, az * math.sin(a0))
			local p1 = V3(ax * math.cos(a1), y, az * math.sin(a1))
			local largo = (p1 - p0).Magnitude + 0.03
			placaArmadura(ctx, cabeza, nombre, V3(grosor, alto, largo), marcoEntre(p0, p1), mat, color)
		end
	end
	local bx, bz = s.X / 2 + 0.11, s.Z / 2 + 0.11
	anillo("Banda", yBanda, bx, bz, 14, 0.17, 0.07, MAT.Metal, VIK_METAL_OSC)
	anillo("Ribete", yBanda - 0.11, bx - 0.03, bz - 0.03, 14, 0.06, 0.06, MAT.Leather, VIK_CUERO)
	for k = 0, 11 do
		local a = 2 * PI * (k + 0.5) / 12
		remacheArmadura(ctx, cabeza, CF((bx + 0.04) * math.cos(a), yBanda, (bz + 0.04) * math.sin(a)), 0.07)
	end

	-- Flejes: de la banda a la cima por delante, detras y los lados, con un boton arriba
	for i, phi in ipairs({ 0, PI / 2, PI, 3 * PI / 2 }) do
		local radial = V3(math.cos(phi), 0, math.sin(phi))
		local azimut = V3(-math.sin(phi), 0, math.cos(phi))
		local theta0 = math.asin(math.clamp(seno0, -1, 1))
		local anterior: Vector3? = nil
		for k = 0, 5 do
			local th = theta0 + (PI / 2 - theta0) * k / 5
			local p = V3(rx * 1.025 * math.cos(th) * radial.X, yCentro + ry * 1.025 * math.sin(th), rz * 1.025 * math.cos(th) * radial.Z)
			if anterior then
				local largo = (p - anterior).Magnitude + 0.04
				placaArmadura(ctx, cabeza, "Fleje" .. i, V3(0.05, 0.12, largo), marcoEntre(anterior, p, azimut), MAT.Metal, VIK_METAL_OSC)
			end
			anterior = p
		end
	end
	placaArmadura(ctx, cabeza, "BotonCima", V3(0.17, 0.17, 0.17), CF(0, yCentro + ry * 1.02, 0), MAT.Metal, VIK_METAL_OSC, { forma = Enum.PartType.Ball })
	-- Manchas de oxido en la calota
	placaArmadura(ctx, cabeza, "Oxido", V3(0.2, 0.12, 0.03), CF(-rx * 0.45, yCentro + ry * 0.55, -rz * 0.66) * ANG(rad(-35), rad(30), 0), MAT.Metal, VIK_OXIDO)
	placaArmadura(ctx, cabeza, "Oxido", V3(0.14, 0.1, 0.03), CF(rx * 0.6, yCentro + ry * 0.3, rz * 0.62) * ANG(rad(20), rad(-40), 0), MAT.Metal, VIK_OXIDO)

	-- Nasal: baja de la banda entre los ojos (sin tapar las cuencas)
	placaArmadura(ctx, cabeza, "Nasal", V3(0.14, ay * 0.82, 0.07), CF(0, yBanda - ay * 0.38, -(bz + 0.02)) * ANG(rad(-6), 0, 0), MAT.Metal, VIK_METAL_OSC)
	placaArmadura(ctx, cabeza, "NasalPunta", V3(0.18, 0.07, 0.08), CF(0, yBanda - ay * 0.78, -(bz + 0.04)), MAT.Metal, VIK_METAL)

	-- Cuernos curvos de hueso: base en el lateral de la calota, salen hacia fuera, suben y se curvan al frente
	local k = (s.X / 2 + 0.09) / 0.095 * 0.8 -- escala del diseño original (cabeza de 0.19 m) a esta cabeza
	local DX = { 0, 0.05, 0.092, 0.108, 0.096, 0.07 }
	local DY = { 0, 0.02, 0.07, 0.14, 0.2, 0.24 }
	local DZ = { 0, -0.012, -0.026, -0.04, -0.05, -0.052 }
	local RADIOS = { 0.029, 0.025, 0.02, 0.014, 0.008, 0.002 }
	local yBase = yBanda + 0.2
	local senoBase = (yBase - yCentro) / ry
	local xBase = rx * math.sqrt(math.max(0, 1 - senoBase * senoBase)) - 0.06
	for _, lado in ipairs({ -1, 1 }) do
		local puntos: { Vector3 } = {}
		for i = 1, 6 do
			puntos[i] = V3(lado * (xBase + DX[i] * k), yBase + DY[i] * k, DZ[i] * k)
		end
		for i = 1, 5 do
			local a, b = puntos[i], puntos[i + 1]
			local d = (RADIOS[i] + RADIOS[i + 1]) * k
			local largo = (b - a).Magnitude + d * 0.5
			placaArmadura(
				ctx,
				cabeza,
				"Cuerno",
				V3(largo, d, d),
				marcoEntre(a, b) * ANG(0, PI / 2, 0),
				MAT.SmoothPlastic,
				if i >= 4 then VIK_CUERNO_PUNTA else VIK_CUERNO,
				{ forma = Enum.PartType.Cylinder }
			)
			if i == 2 or i == 3 then
				-- anillos del cuerno
				local dAnillo = RADIOS[i] * k * 2 + 0.05
				placaArmadura(ctx, cabeza, "AnilloCuerno", V3(0.05, dAnillo, dAnillo), marcoEntre(a, b) * CF(0, 0, (b - a).Magnitude / 2) * ANG(0, PI / 2, 0), MAT.SmoothPlastic, VIK_HUESO_OSC, {
					forma = Enum.PartType.Cylinder,
				})
			end
		end
		placaArmadura(ctx, cabeza, "PuntaCuerno", V3(0.06, 0.06, 0.06), CF(puntos[6]), MAT.SmoothPlastic, VIK_CUERNO_PUNTA, { forma = Enum.PartType.Ball })
		-- Casquillo metalico que encaja el cuerno en la calota
		local dCasquillo = RADIOS[1] * k * 2 + 0.1
		placaArmadura(ctx, cabeza, "Casquillo", V3(0.14, dCasquillo, dCasquillo), marcoEntre(puntos[1], puntos[2]) * CF(0, 0, (puntos[2] - puntos[1]).Magnitude / 2) * ANG(0, PI / 2, 0), MAT.Metal, VIK_METAL_OSC, {
			forma = Enum.PartType.Cylinder,
		})
	end
end

-- (2026-12-23) Una Part a partir de { forma, color, sx, sy, sz, x, y, z, qx, qy, qz, qw } (datos que genera Blender:
-- PiezasEquipoParca y PiezasPrimerJefe). forma: 1 bloque, 2 elipsoide, 3 cilindro en X, 4 cuna
function ModelosEquipo.parteGenerada(d: { number }): Part
	local mat = PiezasEquipoParca.LISTA[d[2]]
	local p = Instance.new("Part")
	local tam = V3(d[3], d[4], d[5])
	p.Size = tam
	p.CFrame = CF(d[6], d[7], d[8], d[9], d[10], d[11], d[12])
	p.Color = mat.color
	p.Material = mat.material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if d[1] == 4 then
		p.Shape = Enum.PartType.Wedge
	elseif d[1] == 3 and math.abs(tam.Y - tam.Z) < 0.02 then
		p.Shape = Enum.PartType.Cylinder
	elseif d[1] == 2 and math.abs(tam.X - tam.Y) < 0.02 and math.abs(tam.X - tam.Z) < 0.02 then
		p.Shape = Enum.PartType.Ball
	elseif d[1] == 2 or d[1] == 3 then
		-- Elipsoide y cilindro ovalado: Part.Shape no los admite
		local malla = Instance.new("SpecialMesh")
		malla.MeshType = if d[1] == 2 then Enum.MeshType.Sphere else Enum.MeshType.Cylinder
		malla.Parent = p
	end
	return p
end

-- (2026-12-23) Vestido de la Parca (recompensa del jefe, ranura A2): cada grupo de piezas se escala a su segmento del
-- cuerpo. Es una tunica de cuerpo entero (capucha, mangas y faldon hasta el suelo): mangas y faldon van por tramos en
-- brazos y piernas, asi acompanan a las animaciones.
local function construirVestidoParca(ctx: CtxArmadura, seg: { [string]: SegmentoArmadura })
	for _, grupo in ipairs(PiezasEquipoParca.Vestido.piezas) do
		local destino = seg[grupo.nombre]
		local ref = (PiezasEquipoParca.SEGMENTOS :: any)[grupo.nombre]
		if destino and ref then
			local f = destino.tam / ref.tam
			for _, d in ipairs(grupo.partes) do
				local p = ModelosEquipo.parteGenerada(d)
				local giro = p.CFrame.Rotation
				-- escala de cada eje propio de la pieza segun hacia donde apunta
				p.Size = V3(
					p.Size.X * (giro.XVector * f).Magnitude,
					p.Size.Y * (giro.YVector * f).Magnitude,
					p.Size.Z * (giro.ZVector * f).Magnitude
				)
				local offset = destino.cf * CF((p.Position - ref.centro) * f) * giro
				p.Name = "TelaParca"
				p.CanCollide = false
				p.CanTouch = false
				p.CanQuery = false
				p.Massless = true
				p.CastShadow = false
				p.CFrame = offset
				p.Anchored = ctx.anclado
				if not ctx.anclado and destino.parte then
					local w = Instance.new("Weld")
					w.Name = "UnionArmadura"
					w.Part0 = destino.parte
					w.Part1 = p
					w.C0 = offset
					w.Parent = p
				end
				p.Parent = ctx.modelo
			end
		end
	end
end

local function construirPiezaArmadura(ctx: CtxArmadura, tipo: string, seg: { [string]: SegmentoArmadura }): boolean
	if tipo == "Casco" then
		local cabeza = seg.Head
		if not cabeza then
			return false
		end
		if ctx.estilo == "Vikingo" then
			construirCascoVikingo(ctx, cabeza)
			return true
		end
		construirCasco(ctx, cabeza)
	elseif tipo == "Coraza" then
		local torso = seg.UpperTorso
		if not torso then
			return false
		end
		if ctx.estilo == "Parca" then
			construirVestidoParca(ctx, seg)
			return true
		end
		construirCoraza(ctx, torso, seg.LowerTorso)
	elseif tipo == "Pernera" then
		local mi, ei, md, ed = seg.LeftUpperLeg, seg.LeftLowerLeg, seg.RightUpperLeg, seg.RightLowerLeg
		if not mi or not ei or not md or not ed then
			return false
		end
		construirPerneras(ctx, {
			{ muslo = mi, espinilla = ei, pie = seg.LeftFoot, lado = -1 },
			{ muslo = md, espinilla = ed, pie = seg.RightFoot, lado = 1 },
		})
	else
		return false
	end
	return true
end

-- (Re)construye el aspecto de una Tool de armadura: Model "VisualArmadura" con piezas ancladas (la Tool nunca
-- se lleva en la mano: no tiene Handle) y atributo TipoArmadura. estilo = "Cuarzo" | "Hierro".
local function aplicarArmadura(herramienta: Tool, tipo: string, estilo: string)
	local previo = herramienta:FindFirstChild("VisualArmadura")
	if previo then
		previo:Destroy()
	end
	herramienta.RequiresHandle = false
	herramienta.CanBeDropped = false
	herramienta:SetAttribute("TipoArmadura", tipo)

	local visual = Instance.new("Model")
	visual.Name = "VisualArmadura"
	visual:SetAttribute("Estilo", estilo)
	local ctx: CtxArmadura = { modelo = visual, anclado = true, estilo = estilo }
	construirPiezaArmadura(ctx, tipo, CUERPO_NOMINAL)
	-- Pivote en el centro de la pieza y sin giro: MedievalUI.giroVista la presenta de frente (3/4)
	local centro = visual:GetBoundingBox()
	visual.WorldPivot = CFrame.new(centro.Position)
	visual.Parent = herramienta
end

function ModelosEquipo.aplicarArmaduraCuarzo(herramienta: Tool, tipo: string)
	aplicarArmadura(herramienta, tipo, "Cuarzo")
end

-- Set de hierro (Herreria): mismo diseno medido que el de cuarzo, revestido de hierro batido (estiloPlaca),
-- con puas en vez de cristales, umbos en vez de gemas y visera ranurada en el casco.
function ModelosEquipo.aplicarArmaduraHierro(herramienta: Tool, tipo: string)
	aplicarArmadura(herramienta, tipo, "Hierro")
end

-- Segmentos reales del personaje (R15; en R6 cada pierna y el torso se dividen en dos segmentos).
local function segmentosPersonaje(personaje: Model): { [string]: SegmentoArmadura }
	local seg: { [string]: SegmentoArmadura } = {}
	local function parte(nombre: string): BasePart?
		local p = personaje:FindFirstChild(nombre)
		return if p and p:IsA("BasePart") then p else nil
	end
	local function directo(nombre: string)
		local p = parte(nombre)
		if p then
			seg[nombre] = { cf = p.CFrame, tam = p.Size, parte = p }
		end
	end
	for _, n in ipairs({ "Head", "UpperTorso", "LowerTorso", "LeftUpperLeg", "LeftLowerLeg", "RightUpperLeg", "RightLowerLeg" }) do
		directo(n)
	end
	-- Piernas R15: el segmento va de articulacion a articulacion (RigAttachments). La caja de una pierna de
	-- malla suele ser mucho mayor que el segmento real (medido en un avatar: muslo de 1.74 de alto con solo
	-- 0.96 entre cadera y rodilla; espinilla de 1.26 con 0.57 entre rodilla y tobillo) y las placas quedaban
	-- enormes, solapadas y con la rodillera a media altura del muslo.
	local function entreArticulaciones(nombre: string, arriba: string, abajo: string)
		local p = parte(nombre)
		local a = p and p:FindFirstChild(arriba)
		local b = p and p:FindFirstChild(abajo)
		if p and a and b and a:IsA("Attachment") and b:IsA("Attachment") then
			local largo = (a.Position - b.Position).Magnitude
			if largo > 0.2 then
				-- Solo la ALTURA sale de las articulaciones; en horizontal se centra en la malla (las
				-- articulaciones del avatar medido estaban 0.11 studs hacia fuera y metian la placa interior
				-- dentro de la pierna y separaban la exterior)
				local medio = V3(0, (a.Position.Y + b.Position.Y) / 2, 0)
				seg[nombre] = { cf = p.CFrame * CF(medio), tam = V3(p.Size.X, largo, p.Size.Z), parte = p }
			end
		end
	end
	for _, l in ipairs({ "Left", "Right" }) do
		entreArticulaciones(l .. "UpperLeg", l .. "HipRigAttachment", l .. "KneeRigAttachment")
		entreArticulaciones(l .. "LowerLeg", l .. "KneeRigAttachment", l .. "AnkleRigAttachment")
		directo(l .. "Foot")
		-- (2026-12-23) mangas del Vestido de la Parca
		directo(l .. "UpperArm")
		entreArticulaciones(l .. "UpperArm", l .. "ShoulderRigAttachment", l .. "ElbowRigAttachment")
		directo(l .. "LowerArm")
		entreArticulaciones(l .. "LowerArm", l .. "ElbowRigAttachment", l .. "WristRigAttachment")
	end
	-- Torso R15: de la cintura al cuello (la caja de la malla tambien es mayor: 1.90 de alto con 1.60 entre
	-- WaistRigAttachment y NeckRigAttachment en el avatar medido) y la cadera de la cintura a la raiz
	entreArticulaciones("UpperTorso", "NeckRigAttachment", "WaistRigAttachment")
	entreArticulaciones("LowerTorso", "WaistRigAttachment", "RootRigAttachment")
	-- R6: Torso (2x2x1) y piernas enteras (1x2x1)
	local torso = parte("Torso")
	if torso and not seg.UpperTorso then
		local t = torso.Size
		seg.UpperTorso = { cf = torso.CFrame * CF(0, t.Y * 0.1, 0), tam = V3(t.X, t.Y * 0.8, t.Z), parte = torso }
		seg.LowerTorso = { cf = torso.CFrame * CF(0, -t.Y * 0.4, 0), tam = V3(t.X, t.Y * 0.2, t.Z), parte = torso }
	end
	for _, lado in ipairs({ "Left", "Right" }) do
		local brazo = parte(lado .. " Arm")
		if brazo and not seg[lado .. "UpperArm"] then
			local b = brazo.Size
			seg[lado .. "UpperArm"] = { cf = brazo.CFrame * CF(0, b.Y * 0.2, 0), tam = V3(b.X, b.Y * 0.6, b.Z), parte = brazo }
			seg[lado .. "LowerArm"] = { cf = brazo.CFrame * CF(0, -b.Y * 0.28, 0), tam = V3(b.X, b.Y * 0.36, b.Z), parte = brazo }
		end
		local pierna = parte(lado .. " Leg")
		if pierna and not seg[lado .. "UpperLeg"] then
			local l = pierna.Size
			seg[lado .. "UpperLeg"] = { cf = pierna.CFrame * CF(0, l.Y * 0.25, 0), tam = V3(l.X, l.Y * 0.5, l.Z), parte = pierna }
			seg[lado .. "LowerLeg"] = { cf = pierna.CFrame * CF(0, -l.Y * 0.22, 0), tam = V3(l.X, l.Y * 0.45, l.Z), parte = pierna }
		end
	end
	-- Los offsets de las placas se calculan desde la parte: en R6 se componen con el corte del segmento
	for _, s in pairs(seg) do
		local p = s.parte
		if p then
			s.cf = p.CFrame:ToObjectSpace(s.cf) -- offset del segmento respecto a su parte
		end
	end
	return seg
end

-- Viste la pieza `tipo` en el personaje: Model "Armadura<estilo>_<tipo>" (ArmaduraCuarzo_Casco,
-- ArmaduraHierro_Coraza...) con placas sin anclar, sin masa ni colision, unidas a sus partes del cuerpo.
-- Devuelve nil si al personaje le faltan las partes.
local function vestirArmadura(personaje: Model, tipo: string, estilo: string): Model?
	local nombreModelo = "Armadura" .. estilo .. "_" .. tipo
	local previo = personaje:FindFirstChild(nombreModelo)
	if previo then
		previo:Destroy()
	end
	local seg = segmentosPersonaje(personaje)
	local modelo = Instance.new("Model")
	modelo.Name = nombreModelo
	-- Cada segmento se construye en el espacio de su parte (cf = offset del segmento) y despues se lleva a la
	-- posicion real: placaArmadura usa seg.cf * offset como C0 del Weld y como CFrame inicial.
	local ctx: CtxArmadura = { modelo = modelo, anclado = false, estilo = estilo }
	if not construirPiezaArmadura(ctx, tipo, seg) then
		modelo:Destroy()
		return nil
	end
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("Weld") and d.Part0 then
			local p1 = d.Part1
			if p1 then
				p1.CFrame = d.Part0.CFrame * d.C0
			end
		end
	end
	modelo:SetAttribute("TipoArmadura", tipo)
	modelo:SetAttribute("Estilo", estilo)
	modelo.Parent = personaje
	return modelo
end

function ModelosEquipo.vestirArmaduraCuarzo(personaje: Model, tipo: string): Model?
	return vestirArmadura(personaje, tipo, "Cuarzo")
end

function ModelosEquipo.vestirArmaduraHierro(personaje: Model, tipo: string): Model?
	return vestirArmadura(personaje, tipo, "Hierro")
end

-- (2026-12-09) Casco Vikingo (botin del Esqueleto Guerrero): Tool de armadura "Casco" (vista 3D) y casco vestido en
-- el personaje (Model "ArmaduraVikingo_Casco"; lo pone SistemaPicapedrero, que tambien oculta pelo y sombreros).
function ModelosEquipo.aplicarCascoVikingo(herramienta: Tool)
	aplicarArmadura(herramienta, "Casco", "Vikingo")
end

function ModelosEquipo.vestirCascoVikingo(personaje: Model): Model?
	return vestirArmadura(personaje, "Casco", "Vikingo")
end

-- (2026-12-23) Vestido de la Parca (recompensa del primer jefe): Model "ArmaduraParca_Coraza" en el personaje
function ModelosEquipo.aplicarVestidoParca(herramienta: Tool)
	aplicarArmadura(herramienta, "Coraza", "Parca")
	herramienta.ToolTip = "Vestido de la Parca"
end

function ModelosEquipo.vestirVestidoParca(personaje: Model): Model?
	return vestirArmadura(personaje, "Coraza", "Parca")
end

--------------------------------------------------------------------------------
-- MAZA CON PINCHOS (botin del Trol de las Cavernas, 10%)
--------------------------------------------------------------------------------
-- Mismo contrato que la Espada: el Handle (invisible, a lo largo de +Y) es el puno y el arma apunta a +Y,
-- asi la sujeta el mismo agarre (Tool.Grip por defecto) y la mueven las poses de AnimacionCombate.
-- Mango de fresno con virolas, empunadura de cuero y pomo; cabeza de hierro esferica con dos aros, 17 puas
-- de hierro forjado (tres tramos y punta de acero) y estela oscura "EstelaMaza" que se enciende en el golpe.
-- Attachment "ImpactoMaza" en el centro de la cabeza (polvo y chispas del golpe seco).

ModelosEquipo.LARGO_MAZA = 3.5

-- (2026-12-10) Acabado de la Maza por tramos (NivelMaza): hierro tosco -> acero con aros de laton -> acero pavonado
-- con aros de oro y gema roja -> maza ignea (cabeza de basalto con grietas de lava, puntas incandescentes y brasas:
-- "Brasas igneas" del Herrero). La cabeza y las puas crecen un poco en cada nivel.
export type AcabadoMaza = {
	tier: number,
	matCabeza: Enum.Material,
	colCabeza: Color3,
	reflejoCabeza: number,
	matAro: Enum.Material,
	colAro: Color3,
	reflejoAro: number,
	colPua: Color3,
	matPunta: Enum.Material,
	colPunta: Color3,
	reflejoPunta: number,
	colMango: Color3,
	matPomo: Enum.Material,
	colPomo: Color3,
	colGema: Color3?,
	grietas: Color3?,
	colEstela: Color3,
	colEstelaFin: Color3,
	emisionEstela: number,
}

function ModelosEquipo.acabadoMaza(nivel: number?): AcabadoMaza
	local tier = ModelosEquipo.tramoNivel(nivel)
	if tier == 4 then
		return {
			tier = 4,
			matCabeza = MAT.Basalt,
			colCabeza = rgb(46, 40, 40),
			reflejoCabeza = 0,
			matAro = MAT.Foil,
			colAro = rgb(234, 182, 72),
			reflejoAro = 0.3,
			colPua = rgb(40, 36, 38),
			matPunta = MAT.Neon,
			colPunta = rgb(255, 130, 40),
			reflejoPunta = 0,
			colMango = rgb(46, 30, 24),
			matPomo = MAT.Foil,
			colPomo = rgb(234, 182, 72),
			colGema = rgb(255, 110, 30),
			grietas = rgb(255, 118, 36),
			colEstela = rgb(255, 160, 70),
			colEstelaFin = rgb(170, 40, 10),
			emisionEstela = 0.85,
		}
	elseif tier == 3 then
		return {
			tier = 3,
			matCabeza = MAT.Metal,
			colCabeza = rgb(62, 64, 72),
			reflejoCabeza = 0.14,
			matAro = MAT.Foil,
			colAro = rgb(216, 170, 70),
			reflejoAro = 0.25,
			colPua = rgb(56, 56, 62),
			matPunta = MAT.Metal,
			colPunta = rgb(224, 228, 236),
			reflejoPunta = 0.4,
			colMango = rgb(90, 56, 32),
			matPomo = MAT.Foil,
			colPomo = rgb(216, 170, 70),
			colGema = rgb(214, 44, 62),
			grietas = nil,
			colEstela = rgb(206, 206, 216),
			colEstelaFin = rgb(90, 90, 100),
			emisionEstela = 0.3,
		}
	elseif tier == 2 then
		return {
			tier = 2,
			matCabeza = MAT.Metal,
			colCabeza = rgb(108, 110, 118),
			reflejoCabeza = 0.12,
			matAro = MAT.Metal,
			colAro = rgb(178, 140, 70),
			reflejoAro = 0.2,
			colPua = rgb(60, 60, 66),
			matPunta = MAT.Metal,
			colPunta = rgb(204, 208, 216),
			reflejoPunta = 0.32,
			colMango = rgb(104, 70, 42),
			matPomo = MAT.Metal,
			colPomo = rgb(178, 140, 70),
			colGema = nil,
			grietas = nil,
			colEstela = rgb(170, 170, 178),
			colEstelaFin = rgb(76, 76, 82),
			emisionEstela = 0.15,
		}
	end
	return {
		tier = 1,
		matCabeza = MAT.Metal,
		colCabeza = rgb(86, 88, 96),
		reflejoCabeza = 0.06,
		matAro = MAT.Metal,
		colAro = rgb(52, 52, 58),
		reflejoAro = 0.1,
		colPua = rgb(52, 52, 58),
		matPunta = MAT.Metal,
		colPunta = rgb(184, 188, 196),
		reflejoPunta = 0.25,
		colMango = rgb(104, 70, 42),
		matPomo = MAT.Metal,
		colPomo = rgb(178, 140, 70),
		colGema = nil,
		grietas = nil,
		colEstela = rgb(150, 150, 156),
		colEstelaFin = rgb(70, 70, 76),
		emisionEstela = 0.1,
	}
end

function ModelosEquipo.aplicarMaza(herramienta: Tool, nivel: number?)
	local n, _, k = datosNivel(nivel)
	local a = ModelosEquipo.acabadoMaza(n)
	local handleInst = herramienta:FindFirstChild("Handle")
	local handle: BasePart
	if handleInst and handleInst:IsA("BasePart") then
		handle = handleInst
	else
		local nuevo = Instance.new("Part")
		nuevo.Name = "Handle"
		nuevo.Parent = herramienta
		handle = nuevo
	end
	handle.Size = V3(0.3, 0.9, 0.3)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Anchored = false
	herramienta.RequiresHandle = true
	herramienta.CanBeDropped = false
	herramienta.ToolTip = string.format("Maza con pinchos Nv.%d", n)
	herramienta:SetAttribute("TipoArma", "Maza")
	herramienta:SetAttribute("NivelArma", n)

	for _, hijo in ipairs(herramienta:GetChildren()) do
		if hijo:IsA("Model") and hijo.Name == "VisualMaza" then
			hijo:Destroy()
		end
	end
	limpiarHandle(handle)

	local visual = Instance.new("Model")
	visual.Name = "VisualMaza"
	visual.Parent = herramienta
	local base = handle.CFrame

	local fresnoOscuro = oscurecer(a.colMango, 0.7)
	local cuero = rgb(60, 38, 24)
	local hierroOscuro = rgb(52, 52, 58)

	local function pieza(nombre: string, tam: Vector3, local_: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
		local p = crear(visual, nombre, tam, base * local_, mat, color, extra)
		soldar(handle, p)
		return p
	end
	local function cil(nombre: string, largo: number, radio: number, y: number, mat: Enum.Material, color: Color3, reflejo: number?): BasePart
		return pieza(nombre, V3(largo, radio * 2, radio * 2), CF(0, y, 0) * ANG(0, 0, PI / 2), mat, color, {
			forma = Enum.PartType.Cylinder,
			reflejo = reflejo,
		})
	end

	-- Mango: de y = -0.95 (pomo) a y = 1.55 (cabeza)
	local mango = cil("Mango", 2.5, 0.085, 0.3, MAT.Wood, a.colMango)
	for i, y in ipairs({ -0.62, -0.46, -0.3, -0.14, 0.02, 0.18 }) do
		cil("Empunadura" .. i, 0.15, 0.1, y, MAT.Leather, if i % 2 == 0 then cuero else fresnoOscuro)
	end
	cil("VirolaInferior", 0.12, 0.11, -0.8, a.matAro, a.colAro, a.reflejoAro)
	pieza("Pomo", V3(0.28, 0.28, 0.28), CF(0, -0.96, 0), a.matPomo, a.colPomo, { forma = Enum.PartType.Ball, reflejo = 0.2 })
	if a.colGema then
		pieza("PomoGema", V3(0.12, 0.12, 0.12), CF(0, -1.1, 0), MAT.Neon, a.colGema, { forma = Enum.PartType.Ball })
	end
	cil("VirolaGuarda", 0.12, 0.12, 0.34, a.matAro, a.colAro, a.reflejoAro)
	for _, lado in ipairs({ -1, 1 }) do
		pieza("Langet" .. (if lado < 0 then "A" else "B"), V3(0.05, 0.7, 0.13), CF(lado * 0.1, 1.15, 0), MAT.Metal, hierroOscuro)
	end
	cil("Cuello", 0.36, 0.13, 1.42, MAT.Metal, a.colCabeza, 0.08)

	-- Cabeza: bola con dos aros. Crece hacia arriba con el nivel (el cuello no se mueve)
	local radioCab = 0.46 + 0.012 * k
	local yCab = 1.95 + (radioCab - 0.46)
	local cabeza = pieza("CabezaMaza", V3(radioCab * 2, radioCab * 2, radioCab * 2), CF(0, yCab, 0), a.matCabeza, a.colCabeza, {
		forma = Enum.PartType.Ball,
		reflejo = a.reflejoCabeza,
	})
	cil("AroCabezaInf", 0.1, radioCab * 0.86, yCab - radioCab * 0.45, a.matAro, a.colAro, a.reflejoAro)
	cil("AroCabezaSup", 0.1, radioCab * 0.86, yCab + radioCab * 0.45, a.matAro, a.colAro, a.reflejoAro)
	if a.grietas then
		-- Grietas de lava: un ecuador y dos meridianos de Neon apenas por encima de la superficie
		cil("Grieta", 0.05, radioCab * 1.005, yCab, MAT.Neon, a.grietas)
		for i, giro in ipairs({ 0, PI / 2 }) do
			pieza("GrietaMeridiano" .. i, V3(0.05, radioCab * 2.01, radioCab * 2.01), CF(0, yCab, 0) * ANG(0, giro, 0), MAT.Neon, a.grietas, {
				forma = Enum.PartType.Cylinder,
			})
		end
	end

	-- Puas: arriba, anillo a +42 grados, ecuador y anillo a -40 grados (y desde Nv.4 un anillo bajo a -68)
	local direcciones: { Vector3 } = { V3(0, 1, 0) }
	local function anillo(cuantas: number, elevacion: number, fase: number)
		for j = 0, cuantas - 1 do
			local ang = fase + j * 2 * PI / cuantas
			local e = rad(elevacion)
			table.insert(direcciones, V3(math.cos(ang) * math.cos(e), math.sin(e), math.sin(ang) * math.cos(e)))
		end
	end
	anillo(5, 42, 0)
	anillo(6, 0, PI / 6)
	anillo(5, -40, PI / 5)
	if a.tier >= 3 then
		anillo(4, -68, PI / 4)
	end
	local fP = 1 + 0.035 * k -- largo de las puas
	local centro = V3(0, yCab, 0)
	for i, dir in ipairs(direcciones) do
		local arriba = if math.abs(dir.Y) > 0.9 then V3(1, 0, 0) else V3(0, 1, 0)
		local orient = CFrame.lookAt(centro, centro + dir, arriba) -- -Z hacia fuera
		local function tramo(nombre: string, ancho: number, largo: number, desde: number, mat: Enum.Material, color: Color3, reflejo: number?)
			pieza(nombre, V3(ancho, ancho, largo), orient * CF(0, 0, -(desde + largo / 2)) * ANG(0, 0, PI / 4), mat, color, { reflejo = reflejo })
		end
		tramo("Pua" .. i .. "Base", 0.17, 0.14 * fP, radioCab - 0.06, MAT.Metal, a.colPua)
		tramo("Pua" .. i, 0.11, 0.18 * fP, radioCab - 0.06 + 0.14 * fP, MAT.Metal, a.colPua)
		tramo("Pua" .. i .. "Punta", 0.055, 0.16 * fP, radioCab - 0.06 + 0.32 * fP, a.matPunta, a.colPunta, a.reflejoPunta)
	end
	local alcancePuas = radioCab - 0.06 + 0.48 * fP

	if a.tier >= 4 then
		local luz = Instance.new("PointLight")
		luz.Name = "BrilloMaza"
		luz.Color = a.grietas or a.colPunta
		luz.Brightness = 1.1
		luz.Range = 6
		luz.Shadows = false
		luz.Parent = cabeza
	end

	-- Puntos de efectos y estela del golpe (AnimacionCombate la enciende solo durante el mazazo). La estela va de la
	-- base de la cabeza a la punta de la pua superior; PuntaArma (efectos de nivel) en el centro de la cabeza.
	local impacto = Instance.new("Attachment")
	impacto.Name = "ImpactoMaza"
	impacto.Position = V3(0, yCab, 0)
	impacto.Parent = handle
	local a0 = Instance.new("Attachment")
	a0.Name = "EstelaInicio"
	a0.Position = V3(0, yCab - radioCab, 0)
	a0.Parent = handle
	local a1 = Instance.new("Attachment")
	a1.Name = "EstelaFin"
	a1.Position = V3(0, yCab + alcancePuas, 0)
	a1.Parent = handle
	anclarPunta(handle, V3(0, yCab, 0))
	local estela = Instance.new("Trail")
	estela.Name = "EstelaMaza"
	estela.Attachment0 = a0
	estela.Attachment1 = a1
	estela.Enabled = false
	estela.FaceCamera = false
	estela.Lifetime = 0.2
	estela.MinLength = 0.05
	estela.LightEmission = a.emisionEstela
	estela.LightInfluence = 1 - a.emisionEstela * 0.8
	estela.Color = ColorSequence.new(a.colEstela, a.colEstelaFin)
	estela.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(0.6, 0.8),
		NumberSequenceKeypoint.new(1, 1),
	})
	estela.WidthScale = NumberSequence.new(1, 0.4)
	estela.Parent = handle

	fijarPivoteVisual(visual, handle, mango)
end

--------------------------------------------------------------------------------
-- BACULO DE AMATISTA (tienda del Mago Alfredo, 2026-12-05)
--------------------------------------------------------------------------------
-- Arma principal a distancia (hueco H1). Mismo contrato que la Espada y la Maza: el Handle (invisible) es el
-- punto de agarre y la vara va a lo largo de +Y, asi el agarre por defecto la sostiene vertical con el cristal
-- arriba. Vara de ebano con anillos de plata, empunadura de cuero, contera y engarce de oro con cuatro garras
-- que abrazan un cristal de amatista Neon (con luz y destellos). Attachment "PuntaMagia" en la punta del
-- cristal: de ahi sale el rayo morado (ReaccionesCombate). TipoArma = "Baculo" (ControlArma / SistemaCombate).

ModelosEquipo.LARGO_BACULO = 4.6
ModelosEquipo.COLOR_RAYO = rgb(186, 96, 255)

-- (2026-12-10) Acabado del Baculo por tramos (NivelBaculo): baculo de aprendiz (nogal, hierro, cristal de cuarzo
-- violeta apagado) -> ebano y plata con la amatista encendida -> engarce de oro, cristales menores encendidos y
-- orbes que flotan alrededor -> baculo arcano (cristal grande y brillante, halo de runas, runas en la vara y
-- "Vortice arcano" del Herrero). El cristal crece en cada nivel; PuntaMagia sigue siempre su punta.
export type AcabadoBaculo = {
	tier: number,
	colVara: Color3,
	colVeta: Color3,
	matAnillo: Enum.Material,
	colAnillo: Color3,
	matOro: Enum.Material,
	colOro: Color3,
	colOroOscuro: Color3,
	matCristal: Enum.Material,
	colCristal: Color3,
	colPunta: Color3,
	transCristal: number,
	matMenores: Enum.Material,
	brilloLuz: number,
	rangoLuz: number,
	ritmoDestellos: number,
	orbes: boolean,
	halo: boolean,
	runas: boolean,
}

function ModelosEquipo.acabadoBaculo(nivel: number?): AcabadoBaculo
	local tier = ModelosEquipo.tramoNivel(nivel)
	local amatista = rgb(176, 92, 255)
	local lila = rgb(224, 190, 255)
	if tier == 4 then
		return {
			tier = 4,
			colVara = rgb(30, 20, 26),
			colVeta = rgb(120, 60, 170),
			matAnillo = MAT.Foil,
			colAnillo = rgb(226, 230, 240),
			matOro = MAT.Foil,
			colOro = rgb(236, 190, 84),
			colOroOscuro = rgb(176, 130, 52),
			matCristal = MAT.Neon,
			colCristal = rgb(196, 112, 255),
			colPunta = rgb(240, 214, 255),
			transCristal = 0,
			matMenores = MAT.Neon,
			brilloLuz = 2.4,
			rangoLuz = 11,
			ritmoDestellos = 12,
			orbes = true,
			halo = true,
			runas = true,
		}
	elseif tier == 3 then
		return {
			tier = 3,
			colVara = rgb(38, 26, 22),
			colVeta = rgb(58, 40, 32),
			matAnillo = MAT.Metal,
			colAnillo = rgb(200, 204, 214),
			matOro = MAT.Foil,
			colOro = rgb(220, 174, 74),
			colOroOscuro = rgb(150, 112, 44),
			matCristal = MAT.Neon,
			colCristal = amatista,
			colPunta = lila,
			transCristal = 0,
			matMenores = MAT.Neon,
			brilloLuz = 1.7,
			rangoLuz = 8,
			ritmoDestellos = 6,
			orbes = true,
			halo = false,
			runas = false,
		}
	elseif tier == 2 then
		return {
			tier = 2,
			colVara = rgb(38, 26, 22),
			colVeta = rgb(58, 40, 32),
			matAnillo = MAT.Metal,
			colAnillo = rgb(200, 204, 214),
			matOro = MAT.Metal,
			colOro = rgb(214, 170, 72),
			colOroOscuro = rgb(150, 112, 44),
			matCristal = MAT.Neon,
			colCristal = amatista,
			colPunta = lila,
			transCristal = 0,
			matMenores = MAT.Glass,
			brilloLuz = 1.3,
			rangoLuz = 7,
			ritmoDestellos = 4,
			orbes = false,
			halo = false,
			runas = false,
		}
	end
	return {
		tier = 1,
		colVara = rgb(78, 54, 36),
		colVeta = rgb(104, 74, 50),
		matAnillo = MAT.Metal,
		colAnillo = rgb(118, 120, 128),
		matOro = MAT.Metal,
		colOro = rgb(168, 132, 70),
		colOroOscuro = rgb(118, 92, 50),
		matCristal = MAT.Glass,
		colCristal = rgb(150, 88, 214),
		colPunta = rgb(196, 160, 236),
		transCristal = 0.12,
		matMenores = MAT.Glass,
		brilloLuz = 0.7,
		rangoLuz = 5,
		ritmoDestellos = 0,
		orbes = false,
		halo = false,
		runas = false,
	}
end

function ModelosEquipo.aplicarBaculoAmatista(herramienta: Tool, nivel: number?)
	local n, _, k = datosNivel(nivel)
	local a = ModelosEquipo.acabadoBaculo(n)
	local handleInst = herramienta:FindFirstChild("Handle")
	local handle: BasePart
	if handleInst and handleInst:IsA("BasePart") then
		handle = handleInst
	else
		local nuevo = Instance.new("Part")
		nuevo.Name = "Handle"
		nuevo.Parent = herramienta
		handle = nuevo
	end
	handle.Size = V3(0.3, 1.0, 0.3)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Anchored = false
	herramienta.RequiresHandle = true
	herramienta.CanBeDropped = false
	herramienta.ToolTip = string.format("Báculo de Amatista Nv.%d", n)
	herramienta:SetAttribute("TipoArma", "Baculo")
	herramienta:SetAttribute("NivelArma", n)

	for _, hijo in ipairs(herramienta:GetChildren()) do
		if hijo:IsA("Model") and hijo.Name == "VisualBaculo" then
			hijo:Destroy()
		end
	end
	limpiarHandle(handle)

	local visual = Instance.new("Model")
	visual.Name = "VisualBaculo"
	visual.Parent = herramienta
	local base = handle.CFrame

	local cuero = rgb(66, 40, 30)
	local amatistaOscura = rgb(112, 52, 178)
	local lila = rgb(224, 190, 255)

	local function pieza(nombre: string, tam: Vector3, local_: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
		local p = crear(visual, nombre, tam, base * local_, mat, color, extra)
		soldar(handle, p)
		return p
	end
	local function cil(nombre: string, largo: number, radio: number, y: number, mat: Enum.Material, color: Color3, reflejo: number?): BasePart
		return pieza(nombre, V3(largo, radio * 2, radio * 2), CF(0, y, 0) * ANG(0, 0, PI / 2), mat, color, {
			forma = Enum.PartType.Cylinder,
			reflejo = reflejo,
		})
	end

	-- Vara: de y = -2.55 (contera) a y = 1.75 (engarce). El agarre (Handle) queda en y = 0.
	local vara = cil("Vara", 4.3, 0.085, -0.4, MAT.Wood, a.colVara)
	for i, ang in ipairs({ 0.4, 2.6 }) do
		pieza(
			"Veta" .. i,
			V3(0.02, 3.6, 0.03),
			CF(math.cos(ang) * 0.083, -0.55, math.sin(ang) * 0.083) * ANG(0, -ang, 0),
			if a.runas then MAT.Neon else MAT.Wood,
			a.colVeta,
			{ transparencia = if a.runas then 0.35 else nil }
		)
	end
	for i, y in ipairs({ -0.36, -0.2, -0.04, 0.12, 0.28 }) do
		cil("Empunadura" .. i, 0.14, 0.104, y, MAT.Leather, if i % 2 == 0 then cuero else oscurecer(cuero, 0.75))
	end
	for i, y in ipairs({ -1.85, -1.1, -0.5, 0.42, 1.05 }) do
		cil("AnilloPlata" .. i, 0.06, 0.106, y, a.matAnillo, a.colAnillo, 0.3)
	end
	if a.runas then
		-- Runas encendidas entre los anillos de la parte alta
		for i, y in ipairs({ 0.62, 0.78, 0.94 }) do
			pieza("RunaVara" .. i, V3(0.06, 0.08, 0.176), CF(0, y, 0) * ANG(0, i * 0.9, 0), MAT.Neon, a.colCristal, { transparencia = 0.1 })
		end
	end
	cil("Contera", 0.2, 0.1, -2.47, a.matOro, a.colOro, 0.2)
	pieza("ConteraPunta", V3(0.17, 0.17, 0.17), CF(0, -2.6, 0), a.matOro, a.colOroOscuro, { forma = Enum.PartType.Ball, reflejo = 0.2 })

	-- Cristal (crece con el nivel desde su base en y = 2.02)
	local fC = 1 + 0.04 * k
	local yBaseCristal = 2.02
	local altoCristal = 0.6 * fC
	local yCristal = yBaseCristal + altoCristal / 2
	local yPuntaMagia = yBaseCristal + altoCristal + 0.16 * fC -- (Nv.1: 2.78, como antes)

	-- Engarce: collar, caliz y cuatro garras que abrazan el cristal (las garras siguen su tamano)
	cil("Collar", 0.12, 0.13, 1.74, a.matOro, a.colOro, 0.25)
	cil("CollarPlata", 0.05, 0.145, 1.82, a.matAnillo, a.colAnillo, 0.35)
	pieza("Caliz", V3(0.34, 0.26, 0.34), CF(0, 1.92, 0), a.matOro, a.colOro, { forma = Enum.PartType.Ball, reflejo = 0.25 })
	for j = 0, 3 do
		local ang = j * PI / 2 + PI / 4
		local giro = ANG(0, -ang, 0)
		pieza("Garra" .. j .. "A", V3(0.05, 0.34, 0.07) * math.sqrt(fC), CF(0, 2.12, 0) * giro * CF(0.17 * fC, 0, 0) * ANG(0, 0, rad(-16)), a.matOro, a.colOro, { reflejo = 0.25 })
		pieza("Garra" .. j .. "B", V3(0.045, 0.3, 0.06) * math.sqrt(fC), CF(0, 2.12 + 0.28 * fC, 0) * giro * CF(0.19 * fC, 0, 0) * ANG(0, 0, rad(22)), a.matOro, a.colOroOscuro, { reflejo = 0.25 })
		pieza("GemaPlata" .. j, V3(0.07, 0.07, 0.07), CF(0, 1.92, 0) * giro * CF(0.17, 0, 0), if a.tier >= 2 then MAT.Neon else MAT.Glass, lila, { forma = Enum.PartType.Ball })
	end

	local cristal = pieza("Cristal", V3(0.28, 0.6, 0.28) * fC, CF(0, yCristal, 0) * ANG(0, rad(45), 0), a.matCristal, a.colCristal, {
		transparencia = if a.transCristal > 0 then a.transCristal else nil,
		reflejo = if a.matCristal == MAT.Glass then 0.2 else nil,
	})
	pieza("CristalPunta", V3(0.2, 0.2, 0.2) * fC, CF(0, yBaseCristal + altoCristal + 0.04 * fC, 0) * ANG(rad(45), rad(45), 0) * ANG(0, 0, rad(35)), a.matCristal, a.colPunta, {
		transparencia = if a.transCristal > 0 then a.transCristal else nil,
	})
	for j = 0, 2 do
		local ang = j * 2 * PI / 3
		pieza(
			"CristalMenor" .. j,
			V3(0.11, 0.3, 0.11) * math.sqrt(fC),
			CF(0, 2.08, 0) * ANG(0, -ang, 0) * CF(0.12 * fC, 0, 0) * ANG(0, rad(45), rad(-24)),
			a.matMenores,
			if a.matMenores == MAT.Neon then a.colCristal else amatistaOscura,
			{ transparencia = if a.matMenores == MAT.Glass then 0.15 else 0.2, reflejo = 0.2 }
		)
	end
	if a.orbes then
		-- Orbes que flotan alrededor del cristal (soldados: giran con el baculo)
		for j = 0, 2 do
			local ang = j * 2 * PI / 3 + PI / 6
			pieza("Orbe" .. j, V3(0.09, 0.09, 0.09), CF(0, yCristal + 0.08, 0) * ANG(0, -ang, 0) * CF(0.36 * fC, 0, 0), MAT.Neon, a.colPunta, {
				forma = Enum.PartType.Ball,
			})
		end
	end
	if a.halo then
		-- Halo de runas: anillo de 12 segmentos Neon alrededor del cristal, algo inclinado
		local radioHalo = 0.42 * fC
		local inclinacion = ANG(rad(12), 0, 0)
		for j = 0, 11 do
			local ang = j * 2 * PI / 12
			pieza("Halo" .. j, V3(0.04, 0.05, 2 * PI * radioHalo / 12 * 0.8), CF(0, yCristal, 0) * inclinacion * ANG(0, -ang, 0) * CF(radioHalo, 0, 0), MAT.Neon, a.colCristal, {
				transparencia = 0.15,
			})
		end
	end

	-- Luz y destellos del cristal (MedievalUI.modeloDeTool los quita en los iconos)
	local luz = Instance.new("PointLight")
	luz.Name = "LuzCristal"
	luz.Color = a.colCristal
	luz.Brightness = a.brilloLuz
	luz.Range = a.rangoLuz
	luz.Shadows = false
	luz.Parent = cristal
	if a.ritmoDestellos > 0 then
		local destellos = Instance.new("ParticleEmitter")
		destellos.Name = "DestellosCristal"
		destellos.Rate = a.ritmoDestellos
		destellos.Lifetime = NumberRange.new(0.5, 0.9)
		destellos.Speed = NumberRange.new(0.3, 0.9)
		destellos.SpreadAngle = Vector2.new(180, 180)
		destellos.LightEmission = 1
		destellos.LightInfluence = 0
		destellos.Color = ColorSequence.new(a.colPunta, a.colCristal)
		destellos.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.09), NumberSequenceKeypoint.new(1, 0) })
		destellos.Transparency = NumberSequence.new(0.1, 1)
		destellos.Parent = cristal
	end

	-- Punta de la magia (origen del rayo morado y de los efectos de nivel): justo encima de la punta del cristal
	local punta = Instance.new("Attachment")
	punta.Name = "PuntaMagia"
	punta.Position = V3(0, yPuntaMagia, 0)
	punta.Parent = handle

	fijarPivoteVisual(visual, handle, vara)
end

-- Baculo en el costado izquierdo (BaculoEnfundado). Si se pasa la Tool se copia su visual; si no, se construye uno
-- nuevo en memoria. Devuelve un Model con PrimaryPart = copia del Handle (eje Y = vara, cristal arriba).
function ModelosEquipo.crearBaculoEnfundado(herramienta: Tool?): Model?
	local fuente = herramienta
	local temporal: Tool? = nil
	if not fuente or not fuente:FindFirstChild("VisualBaculo") then
		local t = Instance.new("Tool")
		t.Name = "BaculoAmatista"
		ModelosEquipo.aplicarBaculoAmatista(t)
		temporal = t
		fuente = t
	end
	local modelo = crearArmaEnfundada(fuente :: Tool, "VisualBaculo", "BaculoEnfundado")
	if temporal then
		temporal:Destroy()
	end
	if modelo then
		-- Enfundado brilla menos: luz tenue y sin destellos
		for _, d in ipairs(modelo:GetDescendants()) do
			if d:IsA("PointLight") then
				d.Brightness = 0.6
				d.Range = 5
			elseif d:IsA("ParticleEmitter") then
				d.Enabled = false
			end
		end
		local visual = modelo:FindFirstChild("VisualBaculo")
		local raiz = modelo.PrimaryPart
		local vara = visual and visual:FindFirstChild("Vara")
		if visual and visual:IsA("Model") and raiz and vara and vara:IsA("BasePart") then
			fijarPivoteVisual(visual, raiz, vara)
		end
	end
	return modelo
end

--------------------------------------------------------------------------------
-- LIBRO DE LOS MUERTOS (recompensa del Cura, 2026-12-07)
--------------------------------------------------------------------------------
-- Grimorio oscuro: tapas de cuero granate casi negro, gastadas (bordes mas claros), cantos de paginas amarillentas,
-- lomo redondo con nervios, esquineras y broche de hierro viejo, y en la tapa una placa redonda de hierro con una
-- calavera de hueso sobre dos tibias cruzadas (simbolo funerario) con las cuencas de un rojo apagado. El Handle es
-- el agarre (canto inferior del libro); la tapa mira a -Z y el lomo queda a la izquierda (-X).

function ModelosEquipo.aplicarLibroDeLosMuertos(herramienta: Tool)
	local handleInst = herramienta:FindFirstChild("Handle")
	local handle: BasePart
	if handleInst and handleInst:IsA("BasePart") then
		handle = handleInst
	else
		local nuevo = Instance.new("Part")
		nuevo.Name = "Handle"
		nuevo.Parent = herramienta
		handle = nuevo
	end
	handle.Size = V3(0.3, 0.3, 0.3)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Anchored = false
	herramienta.RequiresHandle = true
	herramienta.CanBeDropped = false
	herramienta.ToolTip = "Libro de los Muertos"
	herramienta:SetAttribute("TipoObjeto", "Mision")
	-- Se sostiene con el libro de pie delante de la mano, la tapa hacia fuera
	herramienta.Grip = CF(0, -0.15, 0.1)

	for _, hijo in ipairs(herramienta:GetChildren()) do
		if hijo:IsA("Model") and hijo.Name == "VisualLibro" then
			hijo:Destroy()
		end
	end

	local visual = Instance.new("Model")
	visual.Name = "VisualLibro"
	visual.Parent = herramienta
	local base = handle.CFrame

	local cuero = rgb(46, 20, 24)
	local cueroGastado = rgb(78, 44, 40)
	local papel = rgb(206, 186, 140)
	local papelSucio = rgb(164, 140, 98)
	local hierro = rgb(86, 84, 82)
	local hierroOscuro = rgb(52, 50, 50)
	local hueso = rgb(222, 212, 184)
	local rojo = rgb(150, 20, 18)

	local function pieza(nombre: string, tam: Vector3, local_: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
		local p = crear(visual, nombre, tam, base * local_, mat, color, extra)
		soldar(handle, p)
		return p
	end

	-- Medidas: ancho 1.0 (X), alto 1.3 (Y), grueso 0.36 (Z); el libro va de y = 0 a y = 1.3 sobre el agarre
	local ANCHO, ALTO, GRUESO = 1.0, 1.3, 0.36
	local yc = ALTO / 2
	-- Tapas (con un borde gastado mas claro asomando por debajo)
	local tapa = pieza("TapaFrontal", V3(ANCHO + 0.04, ALTO + 0.04, 0.06), CF(0, yc, -GRUESO / 2 + 0.03), MAT.Leather, cuero)
	pieza("BordeFrontal", V3(ANCHO + 0.06, ALTO + 0.06, 0.04), CF(0, yc, -GRUESO / 2 + 0.05), MAT.Leather, cueroGastado)
	pieza("TapaTrasera", V3(ANCHO + 0.04, ALTO + 0.04, 0.06), CF(0, yc, GRUESO / 2 - 0.03), MAT.Leather, cuero)
	pieza("BordeTrasero", V3(ANCHO + 0.06, ALTO + 0.06, 0.04), CF(0, yc, GRUESO / 2 - 0.05), MAT.Leather, cueroGastado)
	-- Bloque de paginas (algo hundido respecto a las tapas) con hojas sueltas mas sucias en el canto
	-- (el lomo va en +X: mirando la tapa de frente queda a la izquierda, como en un libro de verdad; el canto de las
	-- hojas y el broche, a la derecha)
	local L = 1
	pieza("Paginas", V3(ANCHO - 0.06, ALTO - 0.06, GRUESO - 0.1), CF(-L * 0.02, yc, 0), MAT.Fabric, papel)
	for i, z in ipairs({ -0.07, 0.0, 0.07 }) do
		pieza("Hoja" .. i, V3(0.02, ALTO - 0.1, 0.03), CF(-L * (ANCHO / 2 - 0.03), yc + (i - 2) * 0.01, z), MAT.Fabric, papelSucio)
	end
	-- Lomo redondo con tres nervios
	pieza("Lomo", V3(ALTO + 0.04, GRUESO, GRUESO), CF(L * ANCHO / 2, yc, 0) * ANG(0, 0, PI / 2), MAT.Leather, cuero, { forma = Enum.PartType.Cylinder })
	for i, y in ipairs({ 0.3, 0.65, 1.0 }) do
		pieza("Nervio" .. i, V3(0.06, GRUESO + 0.04, GRUESO + 0.04), CF(L * ANCHO / 2, y, 0) * ANG(0, 0, PI / 2), MAT.Leather, cueroGastado, {
			forma = Enum.PartType.Cylinder,
		})
	end
	-- Esquineras de hierro en las cuatro esquinas de cada tapa
	for _, z in ipairs({ -GRUESO / 2 - 0.005, GRUESO / 2 + 0.005 }) do
		for _, sx in ipairs({ -1, 1 }) do
			for _, sy in ipairs({ -1, 1 }) do
				local x = sx * (ANCHO / 2 - 0.06)
				local y = yc + sy * (ALTO / 2 - 0.06)
				pieza("Esquinera", V3(0.2, 0.2, 0.05), CF(x, y, z) * ANG(0, 0, PI / 4), MAT.Metal, hierro, { reflejo = 0.05 })
				pieza("Remache", V3(0.05, 0.05, 0.05), CF(x - sx * 0.03, y - sy * 0.03, z + (if z < 0 then -0.02 else 0.02)), MAT.Metal, hierroOscuro, {
					forma = Enum.PartType.Ball,
				})
			end
		end
	end
	-- Broche: tira de cuero que sale de la tapa trasera, rodea el canto y se cierra con una hebilla en la frontal
	pieza("Correa", V3(0.06, 0.2, GRUESO + 0.1), CF(-L * (ANCHO / 2 + 0.04), yc, 0), MAT.Leather, cueroGastado)
	pieza("CorreaFrente", V3(0.16, 0.2, 0.03), CF(-L * (ANCHO / 2 - 0.05), yc, -GRUESO / 2 - 0.02), MAT.Leather, cueroGastado)
	pieza("Hebilla", V3(0.12, 0.24, 0.04), CF(-L * (ANCHO / 2 - 0.12), yc, -GRUESO / 2 - 0.035), MAT.Metal, hierro, { reflejo = 0.08 })
	pieza("HebillaPasador", V3(0.035, 0.18, 0.05), CF(-L * (ANCHO / 2 - 0.12), yc, -GRUESO / 2 - 0.045), MAT.Metal, hierroOscuro)

	-- Simbolo funerario: placa redonda de hierro, tibias cruzadas y calavera (algo hacia el lomo, lejos del broche)
	local zFrente = -GRUESO / 2 - 0.02
	local yS = yc + 0.08
	local xS = L * 0.06
	pieza("Placa", V3(0.03, 0.56, 0.56), CF(xS, yS, zFrente) * ANG(0, PI / 2, 0), MAT.Metal, hierroOscuro, {
		forma = Enum.PartType.Cylinder,
		reflejo = 0.05,
	})
	pieza("PlacaAro", V3(0.02, 0.62, 0.62), CF(xS, yS, zFrente + 0.012) * ANG(0, PI / 2, 0), MAT.Metal, hierro, {
		forma = Enum.PartType.Cylinder,
	})
	for i, a in ipairs({ PI / 4, -PI / 4 }) do
		pieza("Tibia" .. i, V3(0.07, 0.48, 0.035), CF(xS, yS - 0.04, zFrente - 0.03) * ANG(0, 0, a), MAT.SmoothPlastic, hueso)
		for _, s in ipairs({ -1, 1 }) do
			local extremo = CF(xS, yS - 0.04, zFrente - 0.03) * ANG(0, 0, a) * CF(0, s * 0.24, 0)
			pieza("TibiaNudo" .. i, V3(0.08, 0.08, 0.05), extremo, MAT.SmoothPlastic, hueso, { forma = Enum.PartType.Ball })
		end
	end
	pieza("Calavera", V3(0.26, 0.24, 0.12), CF(xS, yS + 0.04, zFrente - 0.07), MAT.SmoothPlastic, hueso, { forma = Enum.PartType.Ball })
	pieza("Mandibula", V3(0.15, 0.08, 0.08), CF(xS, yS - 0.07, zFrente - 0.07), MAT.SmoothPlastic, oscurecer(hueso, 0.9))
	for i, sx in ipairs({ -0.055, 0.055 }) do
		pieza("Cuenca" .. i, V3(0.065, 0.065, 0.03), CF(xS + sx, yS + 0.05, zFrente - 0.125), MAT.Neon, rojo, { forma = Enum.PartType.Ball })
	end
	pieza("Nariz", V3(0.035, 0.045, 0.02), CF(xS, yS, zFrente - 0.125), MAT.SmoothPlastic, hierroOscuro)

	-- Brillo apagado de las cuencas (MedievalUI.modeloDeTool lo quita en los iconos)
	local luz = Instance.new("PointLight")
	luz.Name = "LuzCuencas"
	luz.Color = rojo
	luz.Brightness = 0.5
	luz.Range = 3
	luz.Shadows = false
	luz.Parent = tapa

	fijarPivoteVisual(visual, handle, tapa)
end

--------------------------------------------------------------------------------
-- SETA MISTERIOSA (objeto de la mision del Demoledor, 2026-12-22)
--------------------------------------------------------------------------------
-- Seta de sombrero violeta con motas Neon de colores, laminas claras y un anillo en el tallo. El Handle (invisible)
-- es el puno: el tallo sale hacia +Y.

function ModelosEquipo.aplicarSetaMisteriosa(herramienta: Tool)
	local handleInst = herramienta:FindFirstChild("Handle")
	local handle: BasePart
	if handleInst and handleInst:IsA("BasePart") then
		handle = handleInst
	else
		local nuevo = Instance.new("Part")
		nuevo.Name = "Handle"
		nuevo.Parent = herramienta
		handle = nuevo
	end
	handle.Size = V3(0.3, 0.3, 0.3)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Anchored = false
	herramienta.RequiresHandle = true
	herramienta.CanBeDropped = false
	herramienta.ToolTip = "Seta misteriosa"
	herramienta:SetAttribute("TipoObjeto", "Mision")
	herramienta.Grip = CFrame.identity -- con el brazo extendido, el eje Y del Handle mira hacia arriba: la seta va de pie

	local previo = herramienta:FindFirstChild("VisualSeta")
	if previo then
		previo:Destroy()
	end
	local visual = Instance.new("Model")
	visual.Name = "VisualSeta"
	visual.Parent = herramienta
	local base = handle.CFrame

	local function pieza(nombre: string, tam: Vector3, local_: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
		local p = crear(visual, nombre, tam, base * local_, mat, color, extra)
		soldar(handle, p)
		return p
	end
	-- Disco horizontal (cilindro con el eje en Y)
	local function disco(nombre: string, y: number, radio: number, alto: number, mat: Enum.Material, color: Color3): BasePart
		return pieza(nombre, V3(alto, radio * 2, radio * 2), CF(0, y, 0) * ANG(0, 0, PI / 2), mat, color, { forma = Enum.PartType.Cylinder })
	end

	local crema = rgb(236, 224, 198)
	local violeta = rgb(122, 54, 168)
	disco("PieBase", -0.2, 0.17, 0.12, MAT.SmoothPlastic, oscurecer(crema, 0.85))
	disco("Tallo", 0.12, 0.12, 0.6, MAT.SmoothPlastic, crema)
	disco("Anillo", 0.24, 0.2, 0.05, MAT.SmoothPlastic, oscurecer(crema, 0.92))
	disco("Laminas", 0.43, 0.44, 0.06, MAT.SmoothPlastic, rgb(246, 206, 226))
	-- Sombrero abombado: discos que se estrechan siguiendo un cuarto de elipse
	local CAPAS, RADIO, ALTO_SOMBRERO = 7, 0.52, 0.44
	local Y0 = 0.45
	for i = 1, CAPAS do
		local a = (i - 0.5) / CAPAS
		local r = RADIO * math.sqrt(1 - a * a)
		local h = ALTO_SOMBRERO / CAPAS
		disco("Sombrero" .. i, Y0 + (i - 0.5) * h, r, h * 1.05, MAT.SmoothPlastic, violeta:Lerp(rgb(214, 92, 190), a))
	end
	-- Motas luminosas de colores repartidas por el sombrero
	local MOTAS = 9
	for i = 1, MOTAS do
		local a = ({ 0.25, 0.6, 0.42 })[(i - 1) % 3 + 1]
		local ang = i / MOTAS * PI * 2
		local r = RADIO * math.sqrt(1 - a * a)
		pieza("Mota" .. i, V3(0.11, 0.11, 0.11), CF(math.cos(ang) * r, Y0 + ALTO_SOMBRERO * a, math.sin(ang) * r), MAT.Neon, Color3.fromHSV(i / MOTAS, 0.6, 1), {
			forma = Enum.PartType.Ball,
		})
	end
	local cima = pieza("MotaCima", V3(0.16, 0.16, 0.16), CF(0, Y0 + ALTO_SOMBRERO - 0.02, 0), MAT.Neon, rgb(150, 255, 214), { forma = Enum.PartType.Ball })

	local luz = Instance.new("PointLight")
	luz.Name = "LuzSeta"
	luz.Color = rgb(206, 130, 255)
	luz.Brightness = 0.8
	luz.Range = 6
	luz.Shadows = false
	luz.Parent = cima

	fijarPivoteVisual(visual, handle, cima)
end

--------------------------------------------------------------------------------
-- HACHA VIKINGA (botin del Esqueleto Guerrero, 2026-12-09)
--------------------------------------------------------------------------------
-- Hacha de barba como la del Esqueleto Guerrero: mango de madera oscura con empunadura de cuero en tiras y pomo,
-- ojo de hierro alrededor del mango, hoja con BARBA (el borde inferior cae hacia el mango) y punta superior, filo de
-- acero claro, talon, remaches y una runa grabada. Mismo contrato que la Espada y la Maza: el Handle (invisible) es
-- el puno y el mango va a lo largo de +Y. El FILO mira a -Z del Handle: con el agarre por defecto (RightGrip) -Z es
-- el suelo cuando el brazo cuelga, asi que en el hachazo de arriba abajo el filo va por delante.
-- Attachment "ImpactoHacha" en el filo y estela "EstelaHacha" (AnimacionCombate la enciende durante el golpe).

ModelosEquipo.LARGO_HACHA = 3.1

-- (2026-12-10) Acabado del Hacha por tramos (NivelHacha): hierro vikingo -> acero pulido con virolas de laton ->
-- acero claro con filo bruñido, runas y remaches de oro -> hacha de escarcha (hoja azul hielo, filo y runas Neon,
-- cristales de hielo en el talon: "Escarcha helada" del Herrero). La hoja crece un poco en cada nivel.
export type AcabadoHacha = {
	tier: number,
	matHoja: Enum.Material,
	colHoja: Color3,
	reflejoHoja: number,
	matFilo: Enum.Material,
	colFilo: Color3,
	reflejoFilo: number,
	colOjo: Color3,
	matVirola: Enum.Material,
	colVirola: Color3,
	colMango: Color3,
	matRuna: Enum.Material,
	colRuna: Color3,
	colRemache: Color3,
	hielo: Color3?,
	colEstela: Color3,
	colEstelaFin: Color3,
	emisionEstela: number,
}

function ModelosEquipo.acabadoHacha(nivel: number?): AcabadoHacha
	local tier = ModelosEquipo.tramoNivel(nivel)
	if tier == 4 then
		return {
			tier = 4,
			matHoja = MAT.Foil,
			colHoja = rgb(168, 212, 238),
			reflejoHoja = 0.35,
			matFilo = MAT.Neon,
			colFilo = rgb(176, 238, 255),
			reflejoFilo = 0,
			colOjo = rgb(96, 116, 138),
			matVirola = MAT.Foil,
			colVirola = rgb(206, 228, 246),
			colMango = rgb(58, 46, 40),
			matRuna = MAT.Neon,
			colRuna = rgb(120, 215, 255),
			colRemache = rgb(206, 228, 246),
			hielo = rgb(196, 238, 255),
			colEstela = rgb(190, 240, 255),
			colEstelaFin = rgb(80, 170, 230),
			emisionEstela = 0.8,
		}
	elseif tier == 3 then
		return {
			tier = 3,
			matHoja = MAT.Metal,
			colHoja = rgb(184, 190, 202),
			reflejoHoja = 0.25,
			matFilo = MAT.Foil,
			colFilo = rgb(242, 246, 252),
			reflejoFilo = 0.45,
			colOjo = rgb(64, 64, 72),
			matVirola = MAT.Metal,
			colVirola = rgb(206, 210, 220),
			colMango = rgb(62, 40, 26),
			matRuna = MAT.Foil,
			colRuna = rgb(226, 180, 72),
			colRemache = rgb(226, 180, 72),
			hielo = nil,
			colEstela = rgb(230, 234, 242),
			colEstelaFin = rgb(130, 134, 146),
			emisionEstela = 0.35,
		}
	elseif tier == 2 then
		return {
			tier = 2,
			matHoja = MAT.Metal,
			colHoja = rgb(158, 162, 170),
			reflejoHoja = 0.16,
			matFilo = MAT.Metal,
			colFilo = rgb(226, 230, 238),
			reflejoFilo = 0.4,
			colOjo = VIK_METAL_OSC,
			matVirola = MAT.Metal,
			colVirola = rgb(178, 140, 70),
			colMango = rgb(84, 56, 34),
			matRuna = MAT.SmoothPlastic,
			colRuna = rgb(30, 28, 30),
			colRemache = rgb(178, 140, 70),
			hielo = nil,
			colEstela = rgb(220, 224, 232),
			colEstelaFin = rgb(122, 124, 132),
			emisionEstela = 0.25,
		}
	end
	return {
		tier = 1,
		matHoja = MAT.Metal,
		colHoja = VIK_METAL,
		reflejoHoja = 0.06,
		matFilo = MAT.Metal,
		colFilo = rgb(200, 204, 212),
		reflejoFilo = 0.3,
		colOjo = VIK_METAL_OSC,
		matVirola = MAT.Metal,
		colVirola = VIK_METAL_OSC,
		colMango = rgb(84, 56, 34),
		matRuna = MAT.SmoothPlastic,
		colRuna = rgb(30, 28, 30),
		colRemache = VIK_METAL,
		hielo = nil,
		colEstela = rgb(214, 218, 226),
		colEstelaFin = rgb(120, 122, 130),
		emisionEstela = 0.2,
	}
end

function ModelosEquipo.aplicarHachaVikinga(herramienta: Tool, nivel: number?)
	local n, _, k = datosNivel(nivel)
	local a = ModelosEquipo.acabadoHacha(n)
	local handleInst = herramienta:FindFirstChild("Handle")
	local handle: BasePart
	if handleInst and handleInst:IsA("BasePart") then
		handle = handleInst
	else
		local nuevo = Instance.new("Part")
		nuevo.Name = "Handle"
		nuevo.Parent = herramienta
		handle = nuevo
	end
	handle.Size = V3(0.3, 0.9, 0.3)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Anchored = false
	herramienta.RequiresHandle = true
	herramienta.CanBeDropped = false
	herramienta.ToolTip = string.format("Hacha Vikinga Nv.%d", n)
	herramienta:SetAttribute("TipoArma", "Hacha")
	herramienta:SetAttribute("NivelArma", n)

	for _, hijo in ipairs(herramienta:GetChildren()) do
		if hijo:IsA("Model") and hijo.Name == "VisualHacha" then
			hijo:Destroy()
		end
	end
	limpiarHandle(handle)

	local visual = Instance.new("Model")
	visual.Name = "VisualHacha"
	visual.Parent = herramienta
	local base = handle.CFrame

	local maderaClara = a.colMango:Lerp(rgb(170, 128, 84), 0.35)
	local cuero = rgb(116, 76, 46)
	local cueroOscuro = rgb(70, 46, 30)

	local function pieza(nombre: string, tam: Vector3, local_: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
		local p = crear(visual, nombre, tam, base * local_, mat, color, extra)
		soldar(handle, p)
		return p
	end
	local function cil(nombre: string, largo: number, radio: number, y: number, mat: Enum.Material, color: Color3, reflejo: number?): BasePart
		return pieza(nombre, V3(largo, radio * 2, radio * 2), CF(0, y, 0) * ANG(0, 0, PI / 2), mat, color, {
			forma = Enum.PartType.Cylinder,
			reflejo = reflejo,
		})
	end

	-- Mango: de y = -0.9 (pomo) a y = 2.15 (por encima del ojo)
	local mango = cil("Mango", 3.05, 0.075, 0.62, MAT.Wood, a.colMango)
	pieza("Veta", V3(0.02, 2.4, 0.03), CF(0.07, 0.75, 0.02), MAT.Wood, maderaClara)
	for i, y in ipairs({ -0.6, -0.44, -0.28, -0.12, 0.04, 0.2 }) do
		cil("Empunadura" .. i, 0.15, 0.092, y, MAT.Leather, if i % 2 == 0 then cuero else cueroOscuro)
	end
	cil("VirolaInferior", 0.1, 0.095, -0.8, a.matVirola, a.colVirola, 0.15)
	pieza("Pomo", V3(0.22, 0.22, 0.22), CF(0, -0.94, 0), a.matVirola, a.colVirola, { forma = Enum.PartType.Ball, reflejo = 0.15 })
	cil("VirolaGuarda", 0.1, 0.092, 0.33, a.matVirola, a.colVirola, 0.15)
	if a.tier >= 3 then
		cil("VirolaMedia", 0.08, 0.088, 0.95, a.matVirola, a.colVirola, 0.2)
	end

	-- Cabeza (centro del ojo a yH). La HOJA crece con el nivel (factor fH) a partir del ojo, hacia -Z (el filo)
	local yH = 1.88
	local fH = 1 + 0.03 * k
	local function hoja(nombre: string, tam: Vector3, pos: Vector3, rot: CFrame?, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
		return pieza(nombre, tam * fH, CF(0, yH, 0) * CF(pos * fH) * (rot or CFrame.identity), mat, color, extra)
	end
	cil("Ligadura", 0.18, 0.088, yH - 0.38, MAT.Leather, cueroOscuro)
	pieza("Ojo", V3(0.2, 0.46, 0.3), CF(0, yH, 0), MAT.Metal, a.colOjo, { reflejo = 0.05 })
	pieza("Talon", V3(0.16, 0.2, 0.18), CF(0, yH, 0.22), MAT.Metal, a.colOjo)
	hoja("CuelloHoja", V3(0.09, 0.3, 0.34), V3(0, 0.02, -0.3), nil, a.matHoja, a.colHoja, { reflejo = a.reflejoHoja })
	local cara = hoja("CaraHoja", V3(0.08, 0.6, 0.28), V3(0, 0, -0.57), nil, a.matHoja, a.colHoja, { reflejo = a.reflejoHoja })
	-- Barba: el borde inferior de la hoja cae hacia el mango
	hoja("Barba", V3(0.075, 0.34, 0.22), V3(0, -0.42, -0.6), ANG(rad(-38), 0, 0), a.matHoja, a.colHoja, { reflejo = a.reflejoHoja })
	-- Punta superior de la hoja
	hoja("PuntaHoja", V3(0.075, 0.22, 0.2), V3(0, 0.33, -0.66), ANG(rad(-30), 0, 0), a.matHoja, a.colHoja, { reflejo = a.reflejoHoja })
	-- Filo (bisel)
	hoja("Filo", V3(0.05, 0.84, 0.07), V3(0, 0.01, -0.74), nil, a.matFilo, a.colFilo, { reflejo = a.reflejoFilo })
	hoja("FiloBarba", V3(0.045, 0.2, 0.07), V3(0, -0.47, -0.7), ANG(rad(-38), 0, 0), a.matFilo, a.colFilo, { reflejo = a.reflejoFilo })
	-- Remaches y runa grabada en la cara de la hoja
	for _, x in ipairs({ -0.05, 0.05 }) do
		for _, y in ipairs({ -0.08, 0.1 }) do
			hoja("Remache", V3(0.06, 0.06, 0.06), V3(x, y, -0.32), nil, MAT.Metal, a.colRemache, { forma = Enum.PartType.Ball, reflejo = 0.2 })
		end
	end
	hoja("Runa", V3(0.09, 0.24, 0.025), V3(0, 0, -0.55), ANG(rad(25), 0, 0), a.matRuna, a.colRuna)
	hoja("RunaBrazo", V3(0.09, 0.025, 0.12), V3(0, 0.06, -0.52), nil, a.matRuna, a.colRuna)
	if a.tier >= 3 then
		-- Segunda runa (rama inferior) en las hojas altas
		hoja("RunaRama", V3(0.09, 0.025, 0.1), V3(0, -0.07, -0.58), ANG(rad(-30), 0, 0), a.matRuna, a.colRuna)
	end
	if a.hielo then
		-- Escarcha: cristales de hielo en el talon y en la punta de la hoja
		for i, ang in ipairs({ -28, 0, 28 }) do
			pieza("Escarcha" .. i, V3(0.06, 0.2, 0.06), CF(0, yH + 0.12, 0.26) * ANG(rad(ang), 0, 0) * CF(0, 0.08, 0) * ANG(0, rad(45), 0), MAT.Glass, a.hielo, {
				transparencia = 0.25,
				reflejo = 0.3,
			})
		end
		hoja("EscarchaPunta", V3(0.05, 0.16, 0.05), V3(0, 0.46, -0.72), ANG(rad(-30), rad(45), 0), MAT.Glass, a.hielo, { transparencia = 0.25, reflejo = 0.3 })
		local luz = Instance.new("PointLight")
		luz.Name = "BrilloHacha"
		luz.Color = a.colRuna
		luz.Brightness = 0.9
		luz.Range = 6
		luz.Shadows = false
		luz.Parent = cara -- en la hoja, no en el mango
	end

	-- Puntos de efectos y estela del golpe sobre el FILO (AnimacionCombate la enciende solo durante el hachazo)
	local impacto = Instance.new("Attachment")
	impacto.Name = "ImpactoHacha"
	impacto.Position = V3(0, yH, -0.72 * fH)
	impacto.Parent = handle
	local a0 = Instance.new("Attachment")
	a0.Name = "EstelaInicio"
	a0.Position = V3(0, yH - 0.48 * fH, -0.7 * fH)
	a0.Parent = handle
	local a1 = Instance.new("Attachment")
	a1.Name = "EstelaFin"
	a1.Position = V3(0, yH + 0.44 * fH, -0.76 * fH)
	a1.Parent = handle
	anclarPunta(handle, V3(0, yH + 0.01 * fH, -0.76 * fH))
	local estela = Instance.new("Trail")
	estela.Name = "EstelaHacha"
	estela.Attachment0 = a0
	estela.Attachment1 = a1
	estela.Enabled = false
	estela.FaceCamera = false
	estela.Lifetime = 0.18
	estela.MinLength = 0.05
	estela.LightEmission = a.emisionEstela
	estela.LightInfluence = 1 - a.emisionEstela * 0.8
	estela.Color = ColorSequence.new(a.colEstela, a.colEstelaFin)
	estela.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(0.6, 0.8),
		NumberSequenceKeypoint.new(1, 1),
	})
	estela.WidthScale = NumberSequence.new(1, 0.4)
	estela.Parent = handle

	fijarPivoteVisual(visual, handle, mango)
end

-- Hacha en la cintura (Tool "HachaVikinga": Handle + VisualHacha), cuando esta en el hueco 1 y guardada.
function ModelosEquipo.crearHachaEnfundada(herramienta: Tool): Model?
	return crearArmaEnfundada(herramienta, "VisualHacha", "HachaEnfundada")
end

--------------------------------------------------------------------------------
-- GUADANA ESPECTRAL (recompensa de La Parca, 2026-12-23)
--------------------------------------------------------------------------------
-- Mismo contrato que el Hacha: Handle invisible en el puno (+Y = asta, -Z = filo) y piezas soldadas. El modelo sale de
-- diseño3d/PrimerJefe/guadana.py (PiezasEquipoParca). Estela morada "EstelaGuadana" en el filo y Attachment
-- "PuntoMagia" en la calavera, de donde sale la lanza espectral.
-- Acabado por tramos de la Herreria (NivelGuadana, como las demas armas): brillo de runas y filo, estela y llama crecen
local TRAMOS_GUADANA: { { brillo: Color3?, metal: Color3?, estelaA: Color3, estelaB: Color3, llama: number, ancho: number } } = {
	{ estelaA = rgb(224, 176, 255), estelaB = rgb(120, 40, 210), llama = 9, ancho = 1 },
	{ brillo = rgb(184, 92, 255), metal = rgb(112, 104, 138), estelaA = rgb(230, 180, 255), estelaB = rgb(140, 50, 230), llama = 14, ancho = 1.1 },
	{ brillo = rgb(208, 112, 255), metal = rgb(136, 118, 172), estelaA = rgb(240, 196, 255), estelaB = rgb(164, 60, 245), llama = 20, ancho = 1.2 },
	{ brillo = rgb(236, 156, 255), metal = rgb(74, 48, 104), estelaA = rgb(255, 226, 255), estelaB = rgb(196, 70, 255), llama = 30, ancho = 1.35 },
}

function ModelosEquipo.aplicarGuadanaEspectral(herramienta: Tool, nivel: number?)
	local nv = math.clamp(math.floor(tonumber(nivel) or 1), 1, ModelosEquipo.NIVEL_MAX_ARMA)
	local acabado = TRAMOS_GUADANA[ModelosEquipo.tramoNivel(nv)]
	local datos = PiezasEquipoParca.Guadana
	local previo = herramienta:FindFirstChild("Handle")
	local handle: BasePart
	if previo and previo:IsA("BasePart") then
		handle = previo
	else
		local nuevo = Instance.new("Part")
		nuevo.Name = "Handle"
		nuevo.Parent = herramienta
		handle = nuevo
	end
	handle.Size = V3(0.3, 0.9, 0.3)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Anchored = false
	herramienta.RequiresHandle = true
	herramienta.CanBeDropped = false
	herramienta.ToolTip = "Guadaña Espectral Nv." .. nv
	herramienta:SetAttribute("TipoArma", "Guadana")
	herramienta:SetAttribute("NivelArma", nv)
	local viejo = herramienta:FindFirstChild("VisualGuadana")
	if viejo then
		viejo:Destroy()
	end
	limpiarHandle(handle)

	local visual = Instance.new("Model")
	visual.Name = "VisualGuadana"
	visual.Parent = herramienta
	local base = handle.CFrame
	local primera: BasePart? = nil
	for _, d in ipairs(datos.piezas[1].partes) do
		local p = ModelosEquipo.parteGenerada(d)
		p.Name = "PiezaGuadana"
		if p.Material == Enum.Material.Neon then
			p.Color = acabado.brillo or p.Color
		elseif p.Material == Enum.Material.Metal then
			p.Color = acabado.metal or p.Color
		end
		p.CFrame = base * p.CFrame
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.CastShadow = false
		p.Parent = visual
		soldar(handle, p)
		primera = primera or p
	end

	local s: any = datos.sockets
	local function punto(nombre: string, t: { number }): Attachment
		return anclarPunta(handle, V3(t[1], t[2], t[3]), nombre)
	end
	local filo = punto("EstelaFin", s.Filo.pos)
	local filoBase = punto("EstelaInicio", s.FiloBase.pos)
	local magia = punto("PuntoMagia", s.PuntoMagia.pos)
	punto("PuntaArma", s.Filo.pos)

	local estela = Instance.new("Trail")
	estela.Name = "EstelaGuadana"
	estela.Attachment0 = filoBase
	estela.Attachment1 = filo
	estela.Enabled = false
	estela.FaceCamera = false
	estela.Lifetime = 0.26
	estela.MinLength = 0.05
	estela.LightEmission = 0.9
	estela.LightInfluence = 0
	estela.Color = ColorSequence.new(acabado.estelaA, acabado.estelaB)
	estela.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(0.6, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	estela.WidthScale = NumberSequence.new(acabado.ancho, acabado.ancho * 0.5)
	estela.Parent = handle

	local brasa = Instance.new("ParticleEmitter")
	brasa.Name = "LlamaGuadana"
	brasa.Texture = "rbxasset://textures/particles/fire_main.dds"
	brasa.Color = ColorSequence.new(rgb(224, 176, 255), rgb(140, 60, 230))
	brasa.LightEmission = 0.85
	brasa.Lifetime = NumberRange.new(0.3, 0.6)
	brasa.Speed = NumberRange.new(0.5, 1.4)
	brasa.Acceleration = V3(0, 2, 0)
	brasa.Rate = acabado.llama
	brasa.Size = NumberSequence.new(0.35, 0)
	brasa.Transparency = NumberSequence.new(0.4, 1)
	brasa.Parent = magia

	fijarPivoteVisual(visual, handle, primera)
end

-- Guadana a la espalda (hueco 1 y guardada)
function ModelosEquipo.crearGuadanaEnfundada(herramienta: Tool): Model?
	return crearArmaEnfundada(herramienta, "VisualGuadana", "GuadanaEnfundada")
end

--------------------------------------------------------------------------------
-- ARCO ESQUELETO (botin del Esqueleto Arquero, 2026-12-09)
--------------------------------------------------------------------------------
-- Arco recurvo como el del Esqueleto Arquero (arco() del generador): palas planas de madera oscura que se curvan
-- hacia el arquero y se recurvan en las puntas, refuerzos y anillos de HUESO, culatines de hueso, empunadura de
-- cuero con tiras, reposaflechas y cuerda. (2026-12-10) Se sujeta con la MANO DERECHA (la izquierda lleva el escudo):
-- la animacion AnimacionCombate.disparoArco extiende el brazo derecho con el arco y tensa con el izquierdo. La Tool NO
-- tiene Handle (RequiresHandle = false): ModelosEquipo.agarrarArco suelda la pieza raiz "EmpunaduraArco" a la mano
-- derecha al equiparlo (lo hacen el servidor, BotinEnemigos, y el cliente, ControlArma, para que no caiga un instante).
-- Atributo de la Tool ManoArco = "Derecha" (el antiguo ManoIzquierda se borra al reconstruir).
-- Ejes del arco (pieza raiz): las palas a lo largo de Y, el BLANCO hacia +Z y la cuerda hacia -Z (el arquero).
-- Attachment "PuntoFlecha" (de ahi sale la flecha del servidor). TipoArma = "Arco".

ModelosEquipo.LARGO_ARCO = 4.0
-- Agarre en la mano (derecha): las palas del arco (Y) van a lo largo del eje Z de la mano (verticales con el brazo
-- extendido al frente) y la cuerda (-Z del arco) hacia el codo (+Y de la mano).
local GIRO_AGARRE_ARCO = ANG(rad(90), 0, 0)

-- (2026-12-10) Acabado del Arco por tramos (NivelArco): arco de esqueleto tosco -> madera curada con culatines de
-- hierro -> ebano con placas de hueso blanco, anillos de oro y cuencas rojas -> arco espectral (venas Neon verdes a lo
-- largo de las palas, cuencas y cuerda encendidas: "Aura espectral" del Herrero). Las palas se alargan y se recurvan
-- un poco mas en cada nivel.
export type AcabadoArco = {
	tier: number,
	colMadera: Color3,
	colVeta: Color3,
	colHueso: Color3,
	colHuesoClaro: Color3,
	colHuesoOscuro: Color3,
	matAnillo: Enum.Material,
	colAnillo: Color3,
	matCulatin: Enum.Material,
	colCulatin: Color3,
	matCuenca: Enum.Material,
	colCuenca: Color3,
	matCuerda: Enum.Material,
	colCuerda: Color3,
	venas: Color3?,
}

function ModelosEquipo.acabadoArco(nivel: number?): AcabadoArco
	local tier = ModelosEquipo.tramoNivel(nivel)
	if tier == 4 then
		return {
			tier = 4,
			colMadera = rgb(36, 44, 40),
			colVeta = rgb(70, 110, 92),
			colHueso = rgb(240, 246, 236),
			colHuesoClaro = rgb(250, 255, 248),
			colHuesoOscuro = rgb(190, 214, 200),
			matAnillo = MAT.Foil,
			colAnillo = rgb(232, 190, 86),
			matCulatin = MAT.Neon,
			colCulatin = rgb(150, 255, 210),
			matCuenca = MAT.Neon,
			colCuenca = rgb(90, 245, 185),
			matCuerda = MAT.Neon,
			colCuerda = rgb(160, 255, 214),
			venas = rgb(90, 245, 185),
		}
	elseif tier == 3 then
		return {
			tier = 3,
			colMadera = rgb(46, 32, 26),
			colVeta = rgb(92, 64, 44),
			colHueso = rgb(236, 228, 206),
			colHuesoClaro = rgb(248, 242, 224),
			colHuesoOscuro = rgb(188, 172, 138),
			matAnillo = MAT.Foil,
			colAnillo = rgb(220, 176, 72),
			matCulatin = MAT.SmoothPlastic,
			colCulatin = rgb(248, 242, 224),
			matCuenca = MAT.Glass,
			colCuenca = rgb(190, 30, 30),
			matCuerda = MAT.Fabric,
			colCuerda = rgb(240, 232, 210),
			venas = nil,
		}
	elseif tier == 2 then
		return {
			tier = 2,
			colMadera = rgb(98, 64, 36),
			colVeta = rgb(150, 104, 60),
			colHueso = rgb(226, 214, 180),
			colHuesoClaro = rgb(240, 232, 206),
			colHuesoOscuro = rgb(172, 156, 122),
			matAnillo = MAT.Metal,
			colAnillo = rgb(150, 152, 160),
			matCulatin = MAT.Metal,
			colCulatin = rgb(150, 152, 160),
			matCuenca = MAT.SmoothPlastic,
			colCuenca = rgb(18, 14, 18),
			matCuerda = MAT.Fabric,
			colCuerda = rgb(228, 218, 190),
			venas = nil,
		}
	end
	return {
		tier = 1,
		colMadera = rgb(84, 56, 34),
		colVeta = rgb(138, 94, 54),
		colHueso = rgb(222, 210, 176),
		colHuesoClaro = rgb(238, 230, 204),
		colHuesoOscuro = rgb(168, 152, 118),
		matAnillo = MAT.SmoothPlastic,
		colAnillo = rgb(168, 152, 118),
		matCulatin = MAT.SmoothPlastic,
		colCulatin = rgb(238, 230, 204),
		matCuenca = MAT.SmoothPlastic,
		colCuenca = rgb(18, 14, 18),
		matCuerda = MAT.Fabric,
		colCuerda = rgb(214, 200, 168),
		venas = nil,
	}
end

function ModelosEquipo.aplicarArcoEsqueleto(herramienta: Tool, nivel: number?)
	local n, _, k = datosNivel(nivel)
	local a = ModelosEquipo.acabadoArco(n)
	local previoHandle = herramienta:FindFirstChild("Handle")
	if previoHandle then
		previoHandle:Destroy()
	end
	herramienta.RequiresHandle = false
	herramienta.CanBeDropped = false
	herramienta.ToolTip = string.format("Arco Esqueleto Nv.%d", n)
	herramienta:SetAttribute("TipoArma", "Arco")
	herramienta:SetAttribute("ManoIzquierda", nil) -- (2026-12-10) el arco va ahora en la mano derecha
	herramienta:SetAttribute("ManoArco", "Derecha")
	herramienta:SetAttribute("NivelArma", n)

	for _, hijo in ipairs(herramienta:GetChildren()) do
		if hijo:IsA("Model") and hijo.Name == "VisualArco" then
			hijo:Destroy()
		end
	end

	local visual = Instance.new("Model")
	visual.Name = "VisualArco"
	visual.Parent = herramienta

	local cuero = rgb(116, 76, 46)
	local cueroOscuro = rgb(70, 46, 30)

	local raiz = crear(visual, "EmpunaduraArco", V3(0.2, 0.55, 0.2), CFrame.identity, MAT.Leather, cuero)
	local function pieza(nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
		local p = crear(visual, nombre, tam, cf, mat, color, extra)
		soldar(raiz, p)
		return p
	end

	-- Linea central de las palas: z = -CURVA * t^2 (hacia el arquero) y recurvado en las puntas hacia el blanco
	local L = ModelosEquipo.LARGO_ARCO / 2 * (1 + 0.012 * k)
	local CURVA = 0.36 + 0.01 * k
	local function puntoPala(t: number): Vector3
		local z = -CURVA * t * t
		if math.abs(t) > 0.8 then
			z += 0.72 * (math.abs(t) - 0.8)
		end
		return V3(0, t * L, z)
	end
	local N = 16
	for i = 0, N - 1 do
		local t0 = -1 + 2 * i / N
		local t1 = -1 + 2 * (i + 1) / N
		local p0, p1 = puntoPala(t0), puntoPala(t1)
		local tm = math.abs((t0 + t1) / 2)
		local ancho = 0.15 * (1 - 0.5 * tm)
		local grueso = 0.09 * (1 - 0.4 * tm)
		local largo = (p1 - p0).Magnitude + 0.02
		-- placas de hueso en las puntas (y desde Nv.4 tambien en el tramo medio de cada pala)
		local enHueso = tm > 0.78 or (a.tier >= 3 and tm > 0.42 and tm < 0.56)
		-- (marcoEntre con "arriba" = X: el ancho de la pala queda en X y el grosor en el plano de la curva)
		pieza("Pala", V3(grueso, ancho, largo), marcoEntre(p0, p1, V3(1, 0, 0)), if enHueso then MAT.SmoothPlastic else MAT.Wood, if enHueso then a.colHueso else a.colMadera)
	end
	-- Anillos a lo largo de las palas (mas anillos en los tramos altos)
	local anillos = if a.tier >= 2 then { -0.7, -0.62, -0.36, -0.2, 0.2, 0.36, 0.62, 0.7 } else { -0.62, -0.36, 0.36, 0.62 }
	for _, t in ipairs(anillos) do
		local p0, p1 = puntoPala(t - 0.02), puntoPala(t + 0.02)
		local d = 0.17 * (1 - 0.5 * math.abs(t))
		pieza("AnilloHueso", V3(0.07, d, d), marcoEntre(p0, p1, V3(1, 0, 0)) * ANG(0, PI / 2, 0), a.matAnillo, a.colAnillo, {
			forma = Enum.PartType.Cylinder,
			reflejo = if a.matAnillo == MAT.SmoothPlastic then nil else 0.25,
		})
	end
	-- Culatines en las puntas
	local puntaA, puntaB = puntoPala(-1), puntoPala(1)
	pieza("Culatin", V3(0.12, 0.12, 0.12), CF(puntaA), a.matCulatin, a.colCulatin, { forma = Enum.PartType.Ball })
	pieza("Culatin", V3(0.12, 0.12, 0.12), CF(puntaB), a.matCulatin, a.colCulatin, { forma = Enum.PartType.Ball })
	-- Empunadura de cuero con tiras oscuras y reposaflechas
	for i, y in ipairs({ -0.2, 0, 0.2 }) do
		pieza("TiraEmpunadura" .. i, V3(0.05, 0.215, 0.215), CF(0, y, 0) * ANG(0, 0, PI / 2), MAT.Leather, cueroOscuro, { forma = Enum.PartType.Cylinder })
	end
	-- (2026-12-10) en espejo: con el arco en la mano derecha la flecha apoya en el lado derecho (+X)
	pieza("Reposaflechas", V3(0.06, 0.05, 0.14), CF(0.11, 0.3, 0.02), MAT.Leather, cueroOscuro)
	-- Pequena calavera de hueso en el centro de la pala (cara del blanco)
	pieza("Calavera", V3(0.15, 0.14, 0.07), CF(0, 0.42, 0.04), MAT.SmoothPlastic, a.colHueso)
	pieza("Mandibula", V3(0.09, 0.05, 0.06), CF(0, 0.33, 0.04), MAT.SmoothPlastic, a.colHuesoOscuro)
	pieza("CuencaA", V3(0.04, 0.04, 0.02), CF(-0.035, 0.44, 0.085), a.matCuenca, a.colCuenca)
	pieza("CuencaB", V3(0.04, 0.04, 0.02), CF(0.035, 0.44, 0.085), a.matCuenca, a.colCuenca)
	-- Veta (o vena espectral) en la cara del blanco de cada pala
	for _, sy in ipairs({ -1, 1 }) do
		local p0, p1 = puntoPala(sy * 0.12), puntoPala(sy * 0.7)
		-- el +X local de marcoEntre apunta a -Z (cuerda) en la pala de arriba y a +Z en la de abajo: se compensa
		pieza(
			if a.venas then "Vena" else "Veta",
			V3(0.02, 0.05, (p1 - p0).Magnitude),
			marcoEntre(p0, p1, V3(1, 0, 0)) * CF(-sy * 0.05, 0, 0),
			if a.venas then MAT.Neon else MAT.Wood,
			a.venas or a.colVeta
		)
	end

	-- Cuerda (recta de culatin a culatin, del lado del arquero). Al tensar, AnimacionCombate la oculta en local
	-- (LocalTransparencyModifier) y enciende los dos Beams "CuerdaTensa" (culatin -> mano derecha), y al soltar
	-- la devuelve: la cuerda se ve tensarse hasta la mejilla y volver.
	local zCuerda = puntaA.Z - 0.04
	pieza("Cuerda", V3(0.025, L * 2, 0.025), CF(0, 0, zCuerda), a.matCuerda, a.colCuerda)
	local yNock = 0.3 -- punto de encoque: a la altura del reposaflechas y de PuntoFlecha
	local attSup = anclarPunta(raiz, V3(0, L, zCuerda), "CuerdaSup")
	local attInf = anclarPunta(raiz, V3(0, -L, zCuerda), "CuerdaInf")
	local attNock = anclarPunta(raiz, V3(0, yNock, zCuerda), "CuerdaCentro")
	for _, datos in ipairs({ { "CuerdaTensaSup", attSup }, { "CuerdaTensaInf", attInf } }) do
		local beam = Instance.new("Beam")
		beam.Name = datos[1]
		beam.Attachment0 = datos[2]
		beam.Attachment1 = attNock
		beam.Width0 = 0.03
		beam.Width1 = 0.03
		beam.Segments = 1
		beam.FaceCamera = true
		beam.Color = ColorSequence.new(a.colCuerda)
		beam.Transparency = NumberSequence.new(0)
		beam.LightEmission = if a.matCuerda == MAT.Neon then 1 else 0
		beam.LightInfluence = if a.matCuerda == MAT.Neon then 0 else 1
		beam.Enabled = false
		beam.Parent = raiz
	end

	-- Salida de la flecha: delante de la empunadura, sobre el reposaflechas
	local salida = Instance.new("Attachment")
	salida.Name = "PuntoFlecha"
	salida.Position = V3(0.05, yNock, 0.15)
	salida.Parent = raiz

	-- Efectos de nivel en las dos PUNTAS de las palas (no en la empunadura)
	anclarPunta(raiz, puntaB, "PuntaArma")
	anclarPunta(raiz, puntaA, "PuntaArmaB")
	if a.venas then
		local luz = Instance.new("PointLight")
		luz.Name = "BrilloArco"
		luz.Color = a.venas
		luz.Brightness = 0.8
		luz.Range = 6
		luz.Shadows = false
		luz.Parent = raiz
	end

	fijarPivoteVisual(visual, raiz, raiz)
end

-- Suelda el arco equipado a la mano DERECHA (R15 "RightHand" o R6 "Right Arm"; 2026-12-10, antes la izquierda, que
-- ahora queda para el escudo). Devuelve la junta (o nil).
-- La usan el servidor (para todos) y el cliente propietario (al instante, sin esperar la replicacion).
function ModelosEquipo.agarrarArco(herramienta: Tool, personaje: Model): Weld?
	local visual = herramienta:FindFirstChild("VisualArco")
	local raiz = visual and visual:FindFirstChild("EmpunaduraArco")
	if not raiz or not raiz:IsA("BasePart") then
		return nil
	end
	local mano = personaje:FindFirstChild("RightHand")
	local c0: CFrame
	if mano and mano:IsA("BasePart") then
		local att = mano:FindFirstChild("RightGripAttachment")
		local pos = if att and att:IsA("Attachment") then att.Position else V3(0, -0.15, 0)
		c0 = CF(pos) * GIRO_AGARRE_ARCO
	else
		mano = personaje:FindFirstChild("Right Arm")
		if not mano or not mano:IsA("BasePart") then
			return nil
		end
		c0 = CF(0, -1, 0) * GIRO_AGARRE_ARCO
	end
	local manoParte = mano :: BasePart
	local existente = raiz:FindFirstChild("AgarreArco")
	local junta: Weld
	if existente and existente:IsA("Weld") then
		junta = existente
	else
		junta = Instance.new("Weld")
		junta.Name = "AgarreArco"
	end
	junta.Part0 = manoParte
	junta.Part1 = raiz
	junta.C0 = c0
	junta.C1 = CFrame.identity
	junta.Parent = raiz
	return junta
end

return ModelosEquipo
