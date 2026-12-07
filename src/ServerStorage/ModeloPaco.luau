--!strict
-- ModeloPaco (ModuleScript de ServerStorage, 2026-12-06): construye a PACO, el almacenista del AlmacenMedieval, con el
-- mismo estilo que ModeloPicapedrero / ModeloAlquimista: piezas ancladas, SIN Humanoid (IAEnemigos y SistemaCombate
-- lo ignoran), cara de piezas, etiqueta dorada "PACO" y ProximityPrompt "HablarPaco" en el Torso.
--
-- Aspecto (como el Paco importado que sustituye): tendero mayor, calvo con canas en la nuca y las sienes, bigote y
-- perilla grises, camisa de lino con las mangas recogidas, chaleco de cuero, mandil, cinturon con bolsa de monedas y
-- llavero. Sujeta un CUADERNO DE REGISTROS abierto sobre la palma izquierda y escribe con una PLUMA en la derecha.
--
-- Anatomia (2026-12-06): el modelo importado tenia los hombros "bombeados" (malla redondeada que sobresalia). Aqui
-- los hombros son bloques rectos: la cara exterior del brazo queda a ras del costado del torso
-- (X = +-(Torso.X / 2 + Brazo.X / 2 - 0.04)) y su cara superior a la altura de la clavicula.
-- Los brazos NO se colocan girando angulos a ojo: se fija donde tienen que estar las manos (cuaderno y pluma) y el
-- codo se calcula con cinematica inversa de dos segmentos (ik2), asi el cuaderno descansa SOBRE la palma y la pluma
-- queda entre el pulgar, el indice y el corazon, con holguras de 0.01-0.02 studs (ModeloPaco.verificar lo comprueba
-- con GetPartsInPart).
--
-- Contrato: Model "NPC_Paco" (ModelStreamingMode Atomic) con HumanoidRootPart (PrimaryPart, transparente, a 3 studs
-- del suelo) y Torso con el prompt. La cara mira a -Z del HumanoidRootPart. Solo Torso y piernas colisionan.

local ModeloPaco = {}

local Workspace = game:GetService("Workspace")

local V3, CF = Vector3.new, CFrame.new
local rad, PI = math.rad, math.pi
local MAT = Enum.Material

ModeloPaco.NOMBRE = "NPC_Paco"
ModeloPaco.PROMPT = "HablarPaco"
ModeloPaco.HUELLA = V3(4.2, 6.4, 3.4)

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function oscurecer(c: Color3, f: number): Color3
	return Color3.new(math.clamp(c.R * f, 0, 1), math.clamp(c.G * f, 0, 1), math.clamp(c.B * f, 0, 1))
end

local DORADO = rgb(220, 170, 60)
local C = {
	piel = rgb(222, 178, 146),
	cana = rgb(196, 192, 186),
	ojo = rgb(92, 74, 52),
	camisa = rgb(226, 214, 188), -- lino crudo
	camisaOsc = rgb(196, 182, 152),
	chaleco = rgb(96, 60, 34), -- cuero tostado
	chalecoOsc = rgb(70, 44, 26),
	mandil = rgb(150, 132, 104), -- lona parda
	pantalon = rgb(84, 70, 58),
	cinto = rgb(60, 40, 26),
	zapato = rgb(52, 36, 26),
	laton = rgb(196, 158, 78),
	hierro = rgb(70, 72, 78),
	cuero = rgb(108, 66, 38), -- tapa del cuaderno
	pergamino = rgb(236, 222, 186),
	tinta = rgb(48, 40, 52),
	pluma = rgb(244, 240, 232),
	plumaPunta = rgb(70, 64, 60),
}

type Extra = { [string]: any }

local function parte(padre: Instance, nombre: string, tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, extra: Extra?): BasePart
	local p = Instance.new("Part")
	p.Name = nombre
	p.Anchored = true
	p.CanCollide = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if extra and extra.Shape then
		p.Shape = extra.Shape
	end
	p.Size = tam
	p.CFrame = cf
	p.Material = mat
	p.Color = color
	if extra then
		for k, v in pairs(extra) do
			if k ~= "Shape" then
				(p :: any)[k] = v
			end
		end
	end
	-- Solo las piezas con colision responden a rayos; ninguna dispara Touched
	p.CanQuery = p.CanCollide
	p.CanTouch = false
	p.Parent = padre
	return p
end

-- CFrame con el eje Y a lo largo de `dir` (para bloques y cilindros entre dos puntos)
local function ejeY(centro: Vector3, dir: Vector3, lado: Vector3?): CFrame
	local y = dir.Unit
	local ref = lado or (if math.abs(y.Y) < 0.95 then Vector3.yAxis else Vector3.xAxis)
	local x = ref:Cross(y)
	if x.Magnitude < 1e-3 then
		x = Vector3.zAxis:Cross(y)
	end
	x = x.Unit
	return CFrame.fromMatrix(centro, x, y)
end

-- Codo de una cadena de dos segmentos (L1, L2) de `hombro` a `muneca`, doblado hacia `polo`
local function ik2(hombro: Vector3, muneca: Vector3, L1: number, L2: number, polo: Vector3): Vector3
	local d = muneca - hombro
	local dist = math.clamp(d.Magnitude, math.abs(L1 - L2) + 1e-3, L1 + L2 - 1e-3)
	local eje = d.Unit
	local a = (L1 * L1 - L2 * L2 + dist * dist) / (2 * dist)
	local h = math.sqrt(math.max(0, L1 * L1 - a * a))
	local haciaPolo = polo - eje * polo:Dot(eje)
	if haciaPolo.Magnitude < 1e-3 then
		haciaPolo = Vector3.yAxis:Cross(eje)
	end
	return hombro + eje * a + haciaPolo.Unit * h
end

local function etiqueta(hrp: BasePart)
	local bb = Instance.new("BillboardGui")
	bb.Name = "EtiquetaPaco"
	bb.Adornee = hrp
	bb.Size = UDim2.fromOffset(150, 42)
	bb.StudsOffset = V3(0, 4.15, 0)
	bb.MaxDistance = 60
	bb.Parent = hrp
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = rgb(20, 20, 26)
	lbl.BackgroundTransparency = 0.25
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = "PACO"
	lbl.TextColor3 = DORADO
	lbl.TextScaled = true
	lbl.Parent = bb
	local cn = Instance.new("UICorner")
	cn.CornerRadius = UDim.new(0, 8)
	cn.Parent = lbl
end

-- cfSuelo: punto del suelo donde se planta, con el LookVector hacia donde mira (hacia los clientes)
function ModeloPaco.construir(cfSuelo: CFrame): Model
	local m = Instance.new("Model")
	m.Name = ModeloPaco.NOMBRE
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local base = cfSuelo * CF(0, 3, 0) -- HumanoidRootPart: suelo en y - 3.0, cara a -Z
	local c = C

	local function P(n: string, tam: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, ex: Extra?): BasePart
		return parte(m, n, tam, cf, mat, col, ex)
	end
	local function cilindro(n: string, cf: CFrame, radio: number, largo: number, mat: Enum.Material, col: Color3): BasePart
		-- cf con el eje del cilindro en Y local
		return P(n, V3(largo, radio * 2, radio * 2), cf * CFrame.Angles(0, 0, PI / 2), mat, col, { Shape = Enum.PartType.Cylinder })
	end
	-- Bloque recto entre dos puntos del mundo (eje Y = a -> b)
	local function segmento(n: string, a: Vector3, b: Vector3, ancho: number, fondo: number, mat: Enum.Material, col: Color3, lado: Vector3?): BasePart
		local cf = ejeY((a + b) / 2, b - a, lado)
		return P(n, V3(ancho, (b - a).Magnitude, fondo), cf, mat, col)
	end

	local hrp = P("HumanoidRootPart", V3(2, 2, 1), base, MAT.SmoothPlastic, rgb(120, 120, 120), { Transparency = 1 })
	m.PrimaryPart = hrp

	-- Tronco erguido (un tendero que escribe: cabeza algo inclinada hacia el cuaderno)
	local tb = base
	local TORSO = V3(2.0, 2.0, 1.0)
	local cab = tb * CF(0, 1.82, -0.02) * CFrame.Angles(rad(-10), 0, 0)

	-- PIERNAS Y ZAPATOS
	for _, s in ipairs({ -1, 1 }) do
		local n = s < 0 and "Izq" or "Der"
		P("Pierna" .. n, V3(0.9, 2.0, 0.9), base * CF(s * 0.5, -2.0, 0), MAT.Fabric, c.pantalon, { CanCollide = true })
		P("Zapato" .. n, V3(0.96, 0.46, 1.22), base * CF(s * 0.5, -2.74, -0.14), MAT.Leather, c.zapato)
		P("Suela" .. n, V3(1.0, 0.12, 1.26), base * CF(s * 0.5, -2.94, -0.14), MAT.Slate, rgb(34, 28, 24))
		P("Polaina" .. n, V3(0.98, 0.3, 0.98), base * CF(s * 0.5, -2.36, 0), MAT.Leather, oscurecer(c.zapato, 1.2))
	end

	-- TORSO: camisa de lino, chaleco de cuero abierto, mandil de lona y cinturon
	local torso = P("Torso", TORSO, tb, MAT.Plaster, c.camisa, { CanCollide = true })
	P("CuelloCamisa", V3(1.3, 0.22, 1.04), tb * CF(0, 0.99, 0.02), MAT.Plaster, c.camisaOsc)
	P("PecheraCamisa", V3(0.5, 0.5, 0.06), tb * CF(0, 0.66, -0.53), MAT.Plaster, c.camisa)
	for _, s in ipairs({ -1, 1 }) do
		-- Chaleco: dos delanteros, costados y espalda (planos, sin abultar)
		P("ChalecoDelantero", V3(0.72, 1.62, 0.08), tb * CF(s * 0.6, 0.16, -0.54), MAT.Leather, c.chaleco)
		P("ChalecoRibete", V3(0.06, 1.62, 0.1), tb * CF(s * 0.25, 0.16, -0.55), MAT.Leather, c.chalecoOsc)
		P("ChalecoCostado", V3(0.08, 1.62, 1.04), tb * CF(s * 1.03, 0.16, 0), MAT.Leather, c.chaleco)
		P("ChalecoBoton", V3(0.08, 0.08, 0.06), tb * CF(s * 0.32, 0.4, -0.6), MAT.Metal, c.laton, { Shape = Enum.PartType.Ball })
	end
	P("ChalecoEspalda", V3(2.04, 1.62, 0.08), tb * CF(0, 0.16, 0.54), MAT.Leather, c.chaleco)
	P("Cinturon", V3(2.1, 0.3, 1.1), tb * CF(0, -0.78, 0), MAT.Leather, c.cinto)
	P("Hebilla", V3(0.36, 0.3, 0.1), tb * CF(0, -0.78, -0.58), MAT.Metal, c.laton)
	-- Mandil de lona del cinturon a las rodillas
	local md = tb * CF(0, -1.45, -0.56) * CFrame.Angles(rad(3), 0, 0)
	P("Mandil", V3(1.5, 1.3, 0.06), md, MAT.Fabric, c.mandil)
	P("MandilRibete", V3(1.52, 0.08, 0.08), md * CF(0, -0.63, -0.01), MAT.Fabric, oscurecer(c.mandil, 0.75))
	P("MandilBolsillo", V3(0.56, 0.38, 0.05), md * CF(-0.34, 0.2, -0.05), MAT.Fabric, oscurecer(c.mandil, 0.88))
	-- Bolsa de monedas y llavero en la cadera (fuera del mandil y de los brazos)
	P("BolsaMonedas", V3(0.34, 0.42, 0.34), tb * CF(0.86, -1.08, -0.18), MAT.Leather, oscurecer(c.cinto, 1.3))
	P("BolsaCordon", V3(0.36, 0.06, 0.36), tb * CF(0.86, -0.88, -0.18), MAT.Leather, c.cinto)
	cilindro("LlaveroAro", tb * CF(-0.88, -0.98, -0.3) * CFrame.Angles(PI / 2, 0, 0), 0.12, 0.04, MAT.Metal, c.hierro)
	P("Llave", V3(0.06, 0.3, 0.04), tb * CF(-0.88, -1.18, -0.3), MAT.Metal, c.laton)

	-- CABEZA (cara comun) calva con canas, bigote y perilla
	P("Cabeza", V3(1.2, 1.25, 1.2), cab, MAT.SmoothPlastic, c.piel)
	P("Cuello", V3(0.55, 0.36, 0.55), tb * CF(0, 1.14, 0), MAT.SmoothPlastic, oscurecer(c.piel, 0.92))
	for _, s in ipairs({ -1, 1 }) do
		local n = s < 0 and "I" or "D"
		P("OjoBlanco" .. n, V3(0.3, 0.2, 0.06), cab * CF(s * 0.28, 0.1, -0.6), MAT.SmoothPlastic, rgb(244, 242, 236))
		P("Iris" .. n, V3(0.16, 0.18, 0.06), cab * CF(s * 0.28, 0.08, -0.635), MAT.SmoothPlastic, c.ojo)
		P("Pupila" .. n, V3(0.08, 0.1, 0.06), cab * CF(s * 0.28, 0.07, -0.665), MAT.SmoothPlastic, rgb(10, 10, 12))
		P("Parpado" .. n, V3(0.34, 0.09, 0.08), cab * CF(s * 0.28, 0.21, -0.6), MAT.SmoothPlastic, oscurecer(c.piel, 0.84))
		P("Ceja" .. n, V3(0.4, 0.12, 0.09), cab * CF(s * 0.28, 0.36, -0.61) * CFrame.Angles(0, 0, rad(-s * 6)), MAT.SmoothPlastic, c.cana)
		P("Oreja" .. n, V3(0.12, 0.32, 0.22), cab * CF(s * 0.66, -0.02, 0), MAT.SmoothPlastic, oscurecer(c.piel, 0.96))
		P("Mejilla" .. n, V3(0.22, 0.12, 0.04), cab * CF(s * 0.4, -0.17, -0.6), MAT.SmoothPlastic, rgb(214, 132, 116), { Transparency = 0.6 })
		-- Canas: sienes y patillas pegadas al craneo
		P("CanaSien" .. n, V3(0.06, 0.4, 0.62), cab * CF(s * 0.615, 0.1, 0.22), MAT.SmoothPlastic, c.cana)
		P("Patilla" .. n, V3(0.06, 0.34, 0.18), cab * CF(s * 0.615, -0.18, -0.26), MAT.SmoothPlastic, c.cana)
	end
	P("CanaNuca", V3(1.22, 0.52, 0.1), cab * CF(0, -0.08, 0.61), MAT.SmoothPlastic, c.cana)
	P("BrilloCalva", V3(0.34, 0.04, 0.26), cab * CF(-0.16, 0.63, -0.1), MAT.SmoothPlastic, oscurecer(c.piel, 1.12))
	P("Nariz", V3(0.26, 0.36, 0.28), cab * CF(0, -0.06, -0.68), MAT.SmoothPlastic, oscurecer(c.piel, 0.93))
	P("NarizPunta", V3(0.24, 0.16, 0.16), cab * CF(0, -0.21, -0.75), MAT.SmoothPlastic, oscurecer(c.piel, 0.9))
	P("Boca", V3(0.32, 0.06, 0.04), cab * CF(0, -0.37, -0.665), MAT.SmoothPlastic, rgb(112, 62, 54))
	P("Bigote", V3(0.62, 0.13, 0.14), cab * CF(0, -0.27, -0.67), MAT.SmoothPlastic, c.cana)
	for _, s in ipairs({ -1, 1 }) do
		P("BigotePunta", V3(0.16, 0.08, 0.1), cab * CF(s * 0.36, -0.31, -0.66) * CFrame.Angles(0, 0, rad(s * 22)), MAT.SmoothPlastic, c.cana)
	end
	P("Perilla", V3(0.36, 0.3, 0.2), cab * CF(0, -0.55, -0.56), MAT.SmoothPlastic, c.cana)

	----------------------------------------------------------------------------
	-- CUADERNO abierto sobre la palma izquierda (tapa de cuero, lomo y dos bloques de paginas con renglones)
	----------------------------------------------------------------------------
	-- Marco del cuaderno: horizontal, delante de la barriga, algo a la izquierda (x -), girado 12 grados hacia la
	-- derecha para que la pagina derecha quede al alcance de la pluma. Ejes: X a lo ancho, Y arriba, -Z al frente.
	-- (z -1.34: con -1.2 la esquina trasera, al girar 12 grados, rozaba los delanteros del chaleco)
	local libro = tb * CF(-0.32, -0.44, -1.34) * CFrame.Angles(0, rad(-12), 0) * CFrame.Angles(rad(-8), 0, 0)
	local ANCHO_TAPA, FONDO_TAPA, GROSOR_TAPA = 1.56, 0.98, 0.05
	local PAG_ANCHO, PAG_FONDO, PAG_GROSOR = 0.72, 0.9, 0.08
	P("CuadernoTapa", V3(ANCHO_TAPA, GROSOR_TAPA, FONDO_TAPA), libro, MAT.Leather, c.cuero)
	P("CuadernoLomo", V3(0.1, 0.1, FONDO_TAPA), libro * CF(0, 0.02, 0), MAT.Leather, oscurecer(c.cuero, 0.78))
	local yPag = GROSOR_TAPA / 2 + PAG_GROSOR / 2 + 0.001
	for _, s in ipairs({ -1, 1 }) do
		local n = s < 0 and "Izq" or "Der"
		-- Cada bloque de paginas sube un poco hacia el lomo (curvatura de un cuaderno abierto)
		local pag = libro * CF(s * (PAG_ANCHO / 2 + 0.05), yPag, 0) * CFrame.Angles(0, 0, rad(s * 3))
		P("CuadernoPagina" .. n, V3(PAG_ANCHO, PAG_GROSOR, PAG_FONDO), pag, MAT.SmoothPlastic, c.pergamino)
		for k = 0, 4 do
			local largo = if s > 0 and k == 4 then 0.32 else 0.56
			P(
				"CuadernoRenglon" .. n,
				V3(largo, 0.004, 0.025),
				pag * CF(-s * 0.02 - (0.56 - largo) / 2 * s, PAG_GROSOR / 2 + 0.003, -0.3 + k * 0.15),
				MAT.SmoothPlastic,
				c.tinta
			)
		end
	end
	local paginaDer = libro * CF(PAG_ANCHO / 2 + 0.05, yPag, 0) * CFrame.Angles(0, 0, rad(3))

	-- Dedo articulado: tramos rectos entre puntos (en el marco `marco`) con un nudillo en cada union, para que no
	-- queden huecos al doblarse. (2026-12-07: las manos eran un bloque con dos dedos; ahora cinco dedos por mano.)
	local pielDedo = oscurecer(c.piel, 0.95)
	local function dedo(nombre: string, marco: CFrame, puntos: { Vector3 }, grosor: number, col: Color3)
		for k = 1, #puntos - 1 do
			local a = marco:PointToWorldSpace(puntos[k])
			local b = marco:PointToWorldSpace(puntos[k + 1])
			-- Referencia para orientar la seccion cuadrada (que no sea paralela al tramo)
			local lado = if math.abs((b - a).Unit:Dot(marco.UpVector)) < 0.9 then marco.UpVector else marco.RightVector
			local g = grosor * (1 - 0.08 * (k - 1)) -- cada falange un poco mas fina
			segmento(nombre .. k, a, b, g, g, MAT.SmoothPlastic, col, lado)
			if k > 1 then
				P(nombre .. "Nudillo" .. k, V3(g, g, g), CFrame.new(a) * (marco - marco.Position), MAT.SmoothPlastic, col)
			end
		end
		-- Una pizca de una de las yemas para que no acabe en un corte seco
		local ultimo = marco:PointToWorldSpace(puntos[#puntos])
		P(nombre .. "Yema", V3(grosor * 0.84, grosor * 0.84, grosor * 0.84), CFrame.new(ultimo) * (marco - marco.Position), MAT.SmoothPlastic, col)
	end

	-- Mano IZQUIERDA bajo el cuaderno: palma arriba (cara superior a 0.012 de la tapa), cuatro dedos separados por
	-- debajo que no pasan del canto delantero (z -0.49) y el pulgar que sube por fuera del canto izquierdo y se
	-- apoya sobre el borde de la pagina (0.014 por encima del papel).
	local yBajoTapa = -(GROSOR_TAPA / 2 + 0.012)
	local PALMA_I = V3(0.5, 0.2, 0.56)
	local manoI = libro * CF(-0.42, yBajoTapa - PALMA_I.Y / 2, 0.12)
	P("ManoIzq", PALMA_I, manoI, MAT.SmoothPlastic, c.piel)
	P("ManoIzqTalon", V3(0.46, 0.14, 0.16), manoI * CF(0, -0.07, 0.3), MAT.SmoothPlastic, oscurecer(c.piel, 0.97))
	for i, dx in ipairs({ -0.18, -0.06, 0.06, 0.18 }) do
		local largo = ({ 0.24, 0.29, 0.28, 0.22 })[i]
		local y = yBajoTapa - 0.06
		dedo("DedoIzq" .. i, libro, { V3(-0.42 + dx, y, -0.14), V3(-0.42 + dx * 1.08, y, -0.14 - largo * 0.6), V3(-0.42 + dx * 1.1, y - 0.015, -0.14 - largo) }, 0.11, pielDedo)
	end
	local xFuera = -ANCHO_TAPA / 2 - 0.02 - 0.06 -- centro del pulgar por fuera del canto (0.02 de holgura)
	local yPulgar = yPag + PAG_GROSOR / 2 + 0.02 + 0.014 + 0.06 -- sobre el borde (algo alzado) de la pagina izquierda
	dedo("PulgarIzq", libro, { V3(-0.6, yBajoTapa - 0.1, 0.22), V3(xFuera, yBajoTapa - 0.04, 0.14), V3(xFuera, yPulgar, 0.1), V3(-0.71, yPulgar, 0.08) }, 0.12, pielDedo)
	-- Muneca izquierda: detras de la mano (hacia el cuerpo) y algo mas baja, para que el antebrazo (0.5 de grueso)
	-- llegue por debajo del borde trasero del cuaderno sin rozarlo
	local munecaI = (manoI * CF(0, -0.17, 0.56)).Position

	----------------------------------------------------------------------------
	-- PLUMA en la mano derecha, con el plumin a 0.015 de la pagina derecha
	----------------------------------------------------------------------------
	local arribaPag = paginaDer.UpVector
	local puntoPag = (paginaDer * CF(-0.04, PAG_GROSOR / 2, -0.06)).Position
	-- Centro de la punta del plumin a 0.025 de la pagina: con el plumin inclinado (radio 0.018) su borde mas bajo
	-- queda a ~0.015 del papel (roza sin atravesar)
	local punta = puntoPag + arribaPag * 0.025
	-- Eje de la pluma: hacia arriba, hacia atras (al cuerpo) y hacia la derecha, unos 35 grados de la vertical
	local ejePluma = (arribaPag * 0.82 + tb.LookVector * -0.42 + tb.RightVector * 0.38).Unit
	cilindro("PlumaPlumin", ejeY(punta + ejePluma * 0.06, ejePluma), 0.018, 0.12, MAT.Metal, c.plumaPunta)
	cilindro("PlumaCanon", ejeY(punta + ejePluma * 0.82, ejePluma), 0.03, 1.4, MAT.SmoothPlastic, c.pluma)
	-- Barbas de la pluma: laminas finas a ambos lados del tramo superior del canon, por encima de la muneca (que
	-- llega a 1.22 del plumin)
	local ladoPluma = ejePluma:Cross(Vector3.yAxis).Unit
	for _, s in ipairs({ -1, 1 }) do
		local centro = punta + ejePluma * 1.4 + ladoPluma * s * 0.075
		P("PlumaBarbas", V3(0.12, 0.3, 0.015), ejeY(centro, ejePluma, ladoPluma:Cross(ejePluma)), MAT.SmoothPlastic, c.pluma)
	end

	-- Mano DERECHA en postura de escritura: la pluma pasa entre el indice (delante) y el pulgar (detras), con el
	-- corazon de apoyo debajo y la palma al lado; holgura de 0.03 alrededor del canon (radio 0.03). (Medido con
	-- ModeloPaco.verificar: agarrando a 0.42 del plumin la esquina de la palma se hundia en la pagina y con 0.01 de
	-- holgura GetPartsInPart ya contaba choque con los dedos.)
	local agarre = punta + ejePluma * 0.7
	-- Marco de la mano: Y = eje de la pluma, X = lado (hacia fuera, donde va la palma), Z = delante/detras
	local fuera = (tb.RightVector - ejePluma * tb.RightVector:Dot(ejePluma)).Unit
	local frente = ejePluma:Cross(fuera).Unit
	local marcoMano = CFrame.fromMatrix(agarre, fuera, ejePluma, -frente)
	local HUECO = 0.03 + 0.03 -- radio del canon + holgura
	-- Agarre de tripode (2026-12-07): el indice baja POR DELANTE del canon hasta cerca del plumin, el pulgar lo pinza
	-- por detras, el corazon lo sostiene por el lado de la palma y anular y menique van recogidos bajo la palma. Las
	-- yemas quedan a ~0.3 del plumin (antes la mano entera iba 0.7 por encima y parecia flotar).
	local H = HUECO
	local PALMA = V3(0.36, 0.46, 0.32)
	P("ManoDer", PALMA, marcoMano * CF(H + 0.04 + PALMA.X / 2, 0.14, 0), MAT.SmoothPlastic, c.piel)
	P("ManoDerNudillos", V3(0.1, 0.12, 0.3), marcoMano * CF(H + 0.07, -0.04, 0), MAT.SmoothPlastic, oscurecer(c.piel, 0.97))
	dedo("IndiceDer", marcoMano, { V3(H + 0.1, 0.22, -0.14), V3(H + 0.06, -0.06, -(H + 0.05)), V3(H + 0.045, -0.36, -(H + 0.05)) }, 0.11, pielDedo)
	dedo("PulgarDer", marcoMano, { V3(H + 0.3, -0.02, 0.16), V3(H + 0.08, -0.16, H + 0.07), V3(H + 0.035, -0.3, H + 0.055) }, 0.12, pielDedo)
	dedo("CorazonDer", marcoMano, { V3(H + 0.3, -0.07, -0.02), V3(H + 0.1, -0.28, -0.01), V3(H + 0.06, -0.42, 0) }, 0.11, oscurecer(c.piel, 0.93))
	dedo("AnularDer", marcoMano, { V3(H + 0.36, -0.08, 0.05), V3(H + 0.3, -0.25, 0.06), V3(H + 0.2, -0.3, 0.08) }, 0.1, oscurecer(c.piel, 0.93))
	dedo("MeniqueDer", marcoMano, { V3(H + 0.4, -0.05, 0.13), V3(H + 0.36, -0.19, 0.14), V3(H + 0.27, -0.24, 0.15) }, 0.09, oscurecer(c.piel, 0.93))
	-- Muneca por encima de la palma (por fuera del canon): el antebrazo (0.5 de grueso) arranca de aqui
	P("MunecaDer", V3(0.36, 0.2, 0.3), marcoMano * CF(H + 0.04 + PALMA.X / 2, 0.42, 0.01), MAT.SmoothPlastic, c.piel)
	local munecaD = (marcoMano * CF(H + 0.3, 0.48, 0.02)).Position

	----------------------------------------------------------------------------
	-- BRAZOS: hombros cuadrados a ras del torso y codo por cinematica inversa
	----------------------------------------------------------------------------
	local BRAZO = 0.84 -- grosor del brazo
	local L1, L2 = 1.15, 1.2
	local xHombro = TORSO.X / 2 + BRAZO / 2 - 0.04
	local yClavicula = TORSO.Y / 2 -- cara superior del torso
	local function brazo(lado: number, muneca: Vector3)
		local n = lado < 0 and "Izq" or "Der"
		-- Pivote del hombro en el centro del brazo, a media cabeza de hombro bajo la clavicula
		local hombro = (tb * CF(lado * xHombro, yClavicula - BRAZO / 2, 0)).Position
		-- Hombrera cuadrada: bloque recto con la cara superior a ras de la clavicula y la exterior a ras del brazo
		P("Hombro" .. n, V3(BRAZO, BRAZO, BRAZO + 0.04), tb * CF(lado * xHombro, yClavicula - BRAZO / 2, 0), MAT.Plaster, c.camisa)
		P("HombroChaleco" .. n, V3(BRAZO - 0.1, 0.08, BRAZO), tb * CF(lado * (xHombro - 0.05), yClavicula + 0.04, 0), MAT.Leather, c.chaleco)
		-- Codo hacia fuera y abajo (natural al sujetar algo delante del cuerpo)
		local polo = tb.RightVector * lado * 0.6 + Vector3.yAxis * -1 + tb.LookVector * -0.2
		local codo = ik2(hombro, muneca, L1, L2, polo)
		segmento("BrazoSup" .. n, hombro, codo, BRAZO * 0.94, BRAZO * 0.94, MAT.Plaster, c.camisa)
		P("Codo" .. n, V3(BRAZO * 0.9, BRAZO * 0.9, BRAZO * 0.9), CFrame.new(codo) * (tb - tb.Position), MAT.Plaster, c.camisa)
		-- Antebrazo: manga recogida (lino) hasta media altura y piel hasta la muneca
		local mitad = codo:Lerp(muneca, 0.45)
		segmento("Manga" .. n, codo, mitad, BRAZO * 0.9, BRAZO * 0.9, MAT.Plaster, c.camisaOsc)
		segmento("Antebrazo" .. n, mitad, muneca, 0.5, 0.46, MAT.SmoothPlastic, c.piel)
	end
	brazo(-1, munecaI)
	brazo(1, munecaD)

	etiqueta(hrp)

	local pr = Instance.new("ProximityPrompt")
	pr.Name = ModeloPaco.PROMPT
	pr.KeyboardKeyCode = Enum.KeyCode.E
	pr.ActionText = "Hablar"
	pr.ObjectText = "Paco"
	pr.HoldDuration = 0
	pr.MaxActivationDistance = 14
	pr.RequiresLineOfSight = false
	pr.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	pr.Parent = torso

	return m
end

-- Comprueba que el cuaderno y la pluma no atraviesan manos, antebrazos ni el torso. Devuelve la lista de choques
-- ("Pieza x Pieza"); vacia = todo limpio. El modelo tiene que estar en Workspace.
function ModeloPaco.verificar(modelo: Model): { string }
	local objetos: { BasePart } = {}
	local cuerpo: { BasePart } = {}
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			if string.sub(d.Name, 1, 8) == "Cuaderno" or string.sub(d.Name, 1, 5) == "Pluma" then
				table.insert(objetos, d)
			elseif string.find(d.Name, "Mano", 1, true) or string.find(d.Name, "Pulgar", 1, true) or string.find(d.Name, "Indice", 1, true)
				or string.find(d.Name, "Corazon", 1, true) or string.find(d.Name, "Dedo", 1, true) or string.find(d.Name, "Antebrazo", 1, true)
				or string.find(d.Name, "Anular", 1, true) or string.find(d.Name, "Menique", 1, true) or string.find(d.Name, "Muneca", 1, true)
				or d.Name == "Torso" or string.find(d.Name, "Chaleco", 1, true) or string.find(d.Name, "Manga", 1, true) then
				table.insert(cuerpo, d)
			end
		end
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = cuerpo
	params.RespectCanCollide = false
	-- Las consultas espaciales solo encuentran piezas con CanQuery: se activa un momento en las del cuerpo
	local antes: { [BasePart]: boolean } = {}
	for _, p in ipairs(cuerpo) do
		antes[p] = p.CanQuery
		p.CanQuery = true
	end
	local choques: { string } = {}
	for _, o in ipairs(objetos) do
		for _, otra in ipairs(Workspace:GetPartsInPart(o, params)) do
			table.insert(choques, o.Name .. " x " .. otra.Name)
		end
	end
	for p, v in pairs(antes) do
		p.CanQuery = v
	end
	return choques
end

return ModeloPaco
