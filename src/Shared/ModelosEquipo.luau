--!strict
-- ModelosEquipo: modelos procedurales (solo piezas, sin assets externos) de la Espada y el Escudo.
--
--   * aplicarEspada(tool, nivel): (re)construye el aspecto de la Tool "Espada" alrededor de su Handle.
--     El Handle es una pieza invisible que se conserva, asi que se puede reconstruir con la Tool equipada.
--   * construirEscudo(nivel): devuelve un Model "EscudoDetallado" (PrimaryPart "Raiz", frente en -Z).
--
-- El nivel de la espada es Perfil.Afilado y el del escudo Perfil.NivelEscudo. El acabado cambia por
-- niveles (1, 2-3, 4-6, 7+): metal, color, gemas, runas y brillo.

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

-- Copia visual de la Tool "Espada" (Handle + VisualEspada) para llevarla en la cintura.
-- Devuelve un Model "EspadaEnfundada" con PrimaryPart = copia del Handle (eje Y = hoja).
function ModelosEquipo.crearEspadaEnfundada(herramienta: Tool): Model?
	local handle = herramienta:FindFirstChild("Handle")
	local visual = herramienta:FindFirstChild("VisualEspada")
	if not handle or not handle:IsA("BasePart") or not visual then
		return nil
	end
	local modelo = Instance.new("Model")
	modelo.Name = "EspadaEnfundada"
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
		elseif d:IsA("Trail") then
			d.Enabled = false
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

	-- Brazo delantero en punta (-Z, ligeramente inclinado hacia abajo)
	pieza("BrazoPuntaBase", V3(0.18, 0.2, 0.56), CF(0, yCab - 0.03, -0.42) * ANG(rad(-8), 0, 0), MAT.Metal, hierro, { reflejo = 0.22 })
	pieza(
		"PuntaAfilada",
		V3(0.12, 0.16, 0.52),
		CF(0, yCab - 0.11, -0.92) * ANG(rad(-16), 0, 0),
		MAT.Metal,
		aceroFilo,
		{ reflejo = 0.35 }
	)
	pieza(
		"PuntaExtremo",
		V3(0.07, 0.09, 0.22),
		CF(0, yCab - 0.19, -1.24) * ANG(rad(-22), 0, 0),
		MAT.Foil,
		aceroFilo,
		{ reflejo = 0.45 }
	)

	-- Brazo trasero tipo cincel / pala estrecha (+Z)
	pieza("BrazoPalaBase", V3(0.18, 0.18, 0.48), CF(0, yCab - 0.02, 0.38) * ANG(rad(7), 0, 0), MAT.Metal, hierro, { reflejo = 0.22 })
	pieza("PalaCincel", V3(0.24, 0.08, 0.38), CF(0, yCab - 0.08, 0.76) * ANG(rad(14), 0, 0), MAT.Metal, aceroFilo, { reflejo = 0.35 })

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


return ModelosEquipo
