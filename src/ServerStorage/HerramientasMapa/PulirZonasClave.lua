--!strict
--[[==========================================================================
  PULIR ZONAS CLAVE v2 - Plaza/Fuente, Cascada y Embarcadero
  ---------------------------------------------------------------------------
  Herramienta de Command Bar (modo Edit). No se ejecuta sola desde
  ServerStorage. Ejecutar SOLO de forma intencionada:

    loadstring(game.ServerStorage.HerramientasMapa.PulirZonasClave.Source)()

  Tambien se puede mover/copiar a ServerScriptService como script de
  inicializacion: espera Workspace.MapaMedieval hasta 30 s.

  Que hace:
    * Fuente: reconstruye Plaza.Fuente con pilon octogonal de 16 lados,
      molduras, tazon superior, remate, 4 gargolas, agua translucida,
      fondo con guijarros/monedas, chorros parabolicos (Beams), rebose,
      salpicaduras, ondas, luces y sonido.
    * Plaza: solo dos grupos de barriles/cajas/sacos junto al borde.
    * Cascada: espuma en la cresta, burbujas y niebla en la poza, helechos,
      arbustos, un arbol riberano, juncos, tronco musgoso y sonido espacial.
    * Embarcadero: vigas y travesanos bajo el tablon, una segunda barca
      amarrada con balanceo ligero, cajas/barriles en la orilla, un farol y
      el cartel del muelle.

  v2 (2026-11-27): se quitan los anadidos que sobrecargaban las zonas
  (adoquines sueltos, macetas, bancos extra, farolillos, canos y volutas
  de bronce, laminas Beam y rocas cubicas de la cascada, pilotes de amarre,
  rollos de cuerda, redes, escalera, campana y reflejos de neon).

  Reglas:
    * Todo lo estructural queda Anchored = true.
    * Emisores, beams, aguas y decoracion no colisionan ni proyectan sombra.
    * Es idempotente: reconstruye Fuente y las carpetas Mejoras; no toca
      scripts, NPC, prompts, tablon, spawn, peces ni los chorros existentes.
    * Ninguna pieza se coloca a ojo: se apoya con raycast en el suelo real.
============================================================================]]

local Workspace = game:GetService("Workspace")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

local MAPA = Workspace:FindFirstChild("MapaMedieval")
if not MAPA then
	MAPA = Workspace:WaitForChild("MapaMedieval", 30)
end
if not MAPA then
	error("[PulirZonas] No existe Workspace.MapaMedieval. Construye el mapa primero.")
end

local PLAZA = MAPA:FindFirstChild("Plaza")
local RIO = MAPA:FindFirstChild("Rio")
if not PLAZA or not RIO then
	error("[PulirZonas] Faltan MapaMedieval.Plaza o MapaMedieval.Rio.")
end

local FUENTE = PLAZA:FindFirstChild("Fuente")
local CASCADA = RIO:FindFirstChild("Cascada")
local EMBARCADERO = RIO:FindFirstChild("Embarcadero")
if not FUENTE or not CASCADA or not EMBARCADERO then
	error("[PulirZonas] Faltan Plaza.Fuente, Rio.Cascada o Rio.Embarcadero.")
end

-- ============================================================================
-- 1. CONSTANTES Y UTILIDADES
-- ============================================================================
local PI = math.pi
local V3, CF = Vector3.new, CFrame.new
local cos, sin, rad = math.cos, math.sin, math.rad
local rng = Random.new(20261127)
local function rnd(a: number, b: number): number
	return rng:NextNumber(a, b)
end
local function rndI(a: number, b: number): number
	return rng:NextInteger(a, b)
end

local C = {
	Piedra = Color3.fromRGB(126, 122, 114),
	PiedraClara = Color3.fromRGB(168, 160, 146),
	PiedraOscura = Color3.fromRGB(84, 82, 80),
	Pizarra = Color3.fromRGB(94, 100, 108),
	PizarraClara = Color3.fromRGB(126, 132, 140),
	Musgo = Color3.fromRGB(64, 108, 52),
	MusgoClaro = Color3.fromRGB(84, 132, 62),
	Madera = Color3.fromRGB(124, 86, 54),
	MaderaClara = Color3.fromRGB(158, 116, 74),
	MaderaOscura = Color3.fromRGB(66, 44, 30),
	Hierro = Color3.fromRGB(44, 46, 50),
	Oxido = Color3.fromRGB(118, 72, 42),
	Bronce = Color3.fromRGB(156, 118, 62),
	Cuerda = Color3.fromRGB(176, 152, 112),
	Agua = Color3.fromRGB(64, 146, 200),
	AguaClara = Color3.fromRGB(188, 228, 248),
	Espuma = Color3.fromRGB(236, 246, 255),
	LuzCalida = Color3.fromRGB(255, 188, 108),
	LuzFria = Color3.fromRGB(150, 214, 255),
	Oro = Color3.fromRGB(222, 176, 72),
	Plata = Color3.fromRGB(206, 214, 222),
}

local TEXTURA_AGUA = "rbxasset://textures/particles/smoke_main.dds"
local TEXTURA_ESPUMA = "rbxasset://textures/particles/smoke_main.dds"
local SONIDO_AGUA = "rbxassetid://9120552418"
local SONIDO_CASCADA = "rbxassetid://9116496581"

type Extra = { [string]: any }
local NOCOL_SOLO: Extra = { CanCollide = false }
-- Portadores invisibles de emisores, luces y sonidos.
local INVISIBLE: Extra = {
	CanCollide = false,
	CanQuery = false,
	CanTouch = false,
	CastShadow = false,
	Transparency = 1,
}

local function mezcla(a: Extra?, b: Extra?): Extra
	local r: Extra = {}
	if a then
		for k, v in pairs(a) do
			r[k] = v
		end
	end
	if b then
		for k, v in pairs(b) do
			r[k] = v
		end
	end
	return r
end

local function parte(
	padre: Instance,
	nombre: string,
	tam: Vector3,
	cf: CFrame,
	mat: Enum.Material,
	col: Color3,
	extra: Extra?
): Part
	local p = Instance.new("Part")
	p.Name = nombre
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = tam
	p.CFrame = cf
	p.Material = mat
	p.Color = col
	if extra then
		for k, v in pairs(extra) do
			(p :: any)[k] = v
		end
	end
	p.Parent = padre
	return p
end

local function cuna(
	padre: Instance,
	nombre: string,
	tam: Vector3,
	cf: CFrame,
	mat: Enum.Material,
	col: Color3,
	extra: Extra?
): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = nombre
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = tam
	p.CFrame = cf
	p.Material = mat
	p.Color = col
	if extra then
		for k, v in pairs(extra) do
			(p :: any)[k] = v
		end
	end
	p.Parent = padre
	return p
end

local function cilindro(
	padre: Instance,
	nombre: string,
	centro: Vector3,
	radio: number,
	alto: number,
	mat: Enum.Material,
	col: Color3,
	extra: Extra?
): Part
	local e = mezcla(extra, { Shape = Enum.PartType.Cylinder })
	return parte(padre, nombre, V3(alto, radio * 2, radio * 2), CF(centro) * CFrame.Angles(0, 0, PI / 2), mat, col, e)
end

local function esfera(
	padre: Instance,
	nombre: string,
	cf: CFrame,
	diam: number,
	mat: Enum.Material,
	col: Color3,
	extra: Extra?
): Part
	return parte(padre, nombre, V3(diam, diam, diam), cf, mat, col, mezcla(extra, { Shape = Enum.PartType.Ball }))
end

local function barra(
	padre: Instance,
	nombre: string,
	a: Vector3,
	b: Vector3,
	grosor: number,
	mat: Enum.Material,
	col: Color3,
	extra: Extra?
): Part?
	local d = b - a
	if d.Magnitude < 0.02 then
		return nil
	end
	return parte(padre, nombre, V3(grosor, grosor, d.Magnitude + 0.04), CFrame.lookAt((a + b) / 2, b), mat, col, extra)
end

local function anillo(
	padre: Instance,
	nombre: string,
	centro: Vector3,
	radio: number,
	n: number,
	alto: number,
	grosor: number,
	mat: Enum.Material,
	col: Color3,
	extra: Extra?,
	fase: number?
): ()
	local largo = 2 * radio * math.tan(PI / n) + 0.08
	for i = 1, n do
		local a = (fase or 0) + (i / n) * 2 * PI
		local pos = V3(centro.X + cos(a) * radio, centro.Y, centro.Z + sin(a) * radio)
		parte(
			padre,
			nombre .. i,
			V3(largo, alto, grosor),
			CFrame.lookAt(pos, V3(centro.X, centro.Y, centro.Z)),
			mat,
			col,
			extra
		)
	end
end

local function carpeta(padre: Instance, nombre: string): Folder
	local f = Instance.new("Folder")
	f.Name = nombre
	f.Parent = padre
	return f
end

local function limpiar(padre: Instance, nombre: string): Folder
	local viejo = padre:FindFirstChild(nombre)
	if viejo then
		viejo:Destroy()
	end
	return carpeta(padre, nombre)
end

local function suelo(x: number, z: number, desde: number?, excluir: { Instance }?): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluir or {}
	local hit = Workspace:Raycast(V3(x, desde or 120, z), V3(0, -320, 0), params)
	if hit then
		return hit.Position.Y
	end
	return 0
end

local function luz(padre: Instance, color: Color3, brillo: number, rango: number, sombras: boolean?): PointLight
	local l = Instance.new("PointLight")
	l.Name = "Luz"
	l.Color = color
	l.Brightness = brillo
	l.Range = rango
	l.Shadows = sombras == true
	l.Parent = padre
	return l
end

local function sonido(
	padre: Instance,
	nombre: string,
	pos: Vector3,
	id: string,
	volumen: number,
	alcance: number,
	minimo: number?,
	modo: Enum.RollOffMode?
): Part
	local p = parte(padre, nombre, V3(1, 1, 1), CF(pos), Enum.Material.SmoothPlastic, Color3.new(1, 1, 1), INVISIBLE)
	local s = Instance.new("Sound")
	s.Name = "Ambiente"
	s.SoundId = id
	s.Looped = true
	s.Volume = volumen
	s.RollOffMode = modo or Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = minimo or 10
	s.RollOffMaxDistance = alcance
	s.Playing = true
	s.Parent = p
	return p
end

local function emisor(padre: Instance, props: Extra): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	for k, v in pairs(props) do
		(e :: any)[k] = v
	end
	e.Parent = padre
	return e
end

local function attach(padre: BasePart, nombre: string, cf: CFrame): Attachment
	local a = Instance.new("Attachment")
	a.Name = nombre
	a.CFrame = cf
	a.Parent = padre
	return a
end

local function haz(
	padre: Instance,
	a0: Attachment,
	a1: Attachment,
	ancho0: number,
	ancho1: number,
	color: Color3,
	transparencia: number,
	textura: string?
): Beam
	local b = Instance.new("Beam")
	b.Name = "HazAgua"
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.Width0 = ancho0
	b.Width1 = ancho1
	b.Color = ColorSequence.new(color)
	b.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, transparencia),
		NumberSequenceKeypoint.new(0.7, math.min(1, transparencia + 0.12)),
		NumberSequenceKeypoint.new(1, math.min(1, transparencia + 0.35)),
	})
	b.LightEmission = 0.18
	b.LightInfluence = 0
	b.FaceCamera = true
	b.Segments = 1
	if textura then
		b.Texture = textura
		b.TextureMode = Enum.TextureMode.Wrap
		b.TextureSpeed = 2.6
		b.TextureLength = 2.4
	end
	b.Parent = padre
	return b
end

local function anclaInvisible(padre: Instance, nombre: string): Part
	return parte(
		padre,
		nombre,
		V3(0.2, 0.2, 0.2),
		CF(0, 0, 0),
		Enum.Material.SmoothPlastic,
		Color3.new(1, 1, 1),
		INVISIBLE
	)
end

-- Arco parabolico de agua: varios Beams cortos + emisor de gotas.
local function chorroArco(
	padre: Instance,
	nombre: string,
	origen: Vector3,
	destino: Vector3,
	altura: number,
	ancho: number,
	color: Color3,
	textura: string?
): ()
	local ancla = anclaInvisible(padre, nombre .. "Ancla")
	local n = 9
	local previo: Attachment? = nil
	for i = 0, n do
		local t = i / n
		local punto = origen:Lerp(destino, t) + V3(0, altura * 4 * t * (1 - t), 0)
		local a = attach(ancla, nombre .. "P" .. i, CF(punto))
		if previo then
			local b = haz(
				padre,
				previo,
				a,
				ancho * (0.65 + 0.35 * t),
				ancho * (0.65 + 0.35 * (t + 0.1)),
				color,
				0.22,
				textura
			)
			b.Name = nombre
			b.Segments = 1
		end
		previo = a
	end

	local dir = destino + V3(0, altura * 2, 0) - origen
	if dir.Magnitude < 0.01 then
		dir = V3(0, 1, 0)
	end
	local boquilla = parte(
		padre,
		nombre .. "Boquilla",
		V3(0.3, 0.3, 0.3),
		CFrame.lookAt(origen, origen + dir.Unit),
		Enum.Material.SmoothPlastic,
		Color3.new(1, 1, 1),
		INVISIBLE
	)
	emisor(boquilla, {
		Texture = textura or TEXTURA_AGUA,
		EmissionDirection = Enum.NormalId.Front,
		Speed = NumberRange.new(10, 14),
		Acceleration = V3(0, -32, 0),
		Lifetime = NumberRange.new(0.7, 1.05),
		Rate = 18,
		Size = NumberSequence.new(0.35, 0.08),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(0.8, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Color = ColorSequence.new(C.Espuma),
		LightEmission = 0.35,
		SpreadAngle = Vector2.new(6, 6),
	})
end

local function cortina(
	padre: Instance,
	nombre: string,
	a: Vector3,
	b: Vector3,
	ancho0: number,
	ancho1: number,
	color: Color3,
	transparencia: number,
	textura: string?
): Beam
	local ancla = anclaInvisible(padre, nombre .. "Ancla")
	local a0 = attach(ancla, nombre .. "A", CF(a))
	local a1 = attach(ancla, nombre .. "B", CF(b))
	local bm = haz(padre, a0, a1, ancho0, ancho1, color, transparencia, textura)
	bm.Name = nombre
	bm.Segments = 8
	return bm
end

local function salpicadura(padre: Instance, pos: Vector3, radio: number, rate: number): Part
	local p = parte(
		padre,
		"Salpicadura",
		V3(radio, 0.2, radio),
		CF(pos),
		Enum.Material.SmoothPlastic,
		Color3.new(1, 1, 1),
		INVISIBLE
	)
	emisor(p, {
		Texture = TEXTURA_ESPUMA,
		EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(3, 7),
		Lifetime = NumberRange.new(0.35, 0.7),
		Rate = rate,
		Size = NumberSequence.new(0.5, 0.1),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Color = ColorSequence.new(C.Espuma),
		Acceleration = V3(0, -28, 0),
		SpreadAngle = Vector2.new(55, 55),
		LightEmission = 0.3,
	})
	return p
end

local function niebla(padre: Instance, pos: Vector3, tam: number, rate: number, color: Color3): Part
	local p = parte(
		padre,
		"Niebla",
		V3(tam, 0.5, tam),
		CF(pos),
		Enum.Material.SmoothPlastic,
		Color3.new(1, 1, 1),
		INVISIBLE
	)
	emisor(p, {
		Texture = TEXTURA_ESPUMA,
		EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(1.5, 4),
		Lifetime = NumberRange.new(2.5, 4.5),
		Rate = rate,
		Size = NumberSequence.new(tam * 0.35, tam * 0.9),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.82),
			NumberSequenceKeypoint.new(0.55, 0.92),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Color = ColorSequence.new(color),
		Acceleration = V3(0, 0.8, 0),
		SpreadAngle = Vector2.new(70, 70),
		LightEmission = 0.05,
	})
	return p
end

-- ============================================================================
-- 2. FUENTE
-- ============================================================================
local function construirFuente(fuente: Instance): ()
	-- Reconstruccion limpia: la fuente no contiene scripts ni prompts.
	for _, hijo in ipairs(fuente:GetChildren()) do
		hijo:Destroy()
	end
	fuente:SetAttribute("FuenteMedieval", true)

	local cx, cz = -160, 0
	local y0 = 0.22
	local F = fuente

	-- 2a. Pilon inferior octogonal (16 lados), molduras y cornisa.
	cilindro(F, "BasePlinth", V3(cx, y0 + 0.20, cz), 9.9, 0.40, Enum.Material.Slate, C.PiedraOscura)
	cilindro(F, "BaseMoldura", V3(cx, y0 + 0.46, cz), 9.6, 0.16, Enum.Material.Cobblestone, C.PiedraClara)
	local fondo = cilindro(F, "FondoPilon", V3(cx, 0.55, cz), 8.55, 0.18, Enum.Material.Slate, C.PiedraOscura)
	anillo(F, "MuroPilon", V3(cx, 1.27, cz), 8.95, 16, 1.30, 0.90, Enum.Material.Cobblestone, C.Piedra)
	anillo(F, "MolduraPilon", V3(cx, 0.70, cz), 9.15, 16, 0.14, 1.10, Enum.Material.Slate, C.PiedraClara)
	anillo(F, "CornisaPilon", V3(cx, 2.01, cz), 9.10, 16, 0.22, 1.25, Enum.Material.Slate, C.PizarraClara)

	-- Paneles labrados y contrafuertes en la cara exterior del pilon.
	for i = 0, 7 do
		local a = rad(22.5 + i * 45)
		local pos = V3(cx + cos(a) * 9.44, 1.28, cz + sin(a) * 9.44)
		local cf = CFrame.lookAt(pos, V3(cx, 1.28, cz))
		parte(F, "PanelPilon", V3(1.45, 0.78, 0.10), cf, Enum.Material.Cobblestone, C.PiedraClara)
		parte(F, "PanelPilonDiamante", V3(0.48, 0.48, 0.07), cf * CF(0, 0, -0.04) * CFrame.Angles(0, 0, PI / 4), Enum.Material.Slate, C.Pizarra)
		local pos2 = V3(cx + cos(a) * 9.38, 1.27, cz + sin(a) * 9.38)
		parte(F, "Contrafuerte", V3(0.42, 1.70, 0.42), CFrame.lookAt(pos2, V3(cx, 1.27, cz)), Enum.Material.Cobblestone, C.PiedraOscura)
	end

	-- 2b. Agua del pilon: superficie translucida, brillo interior y ondas.
	local agua1 = cilindro(F, "AguaPilon", V3(cx, 1.66, cz), 8.42, 0.12, Enum.Material.Glass, C.Agua, {
		Transparency = 0.38,
		Reflectance = 0.10,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})
	cilindro(F, "BrilloAguaPilon", V3(cx, 1.635, cz), 8.30, 0.02, Enum.Material.Neon, C.AguaClara, {
		Transparency = 0.95,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})
	local ondas = parte(F, "OndasPilon", V3(1, 1, 1), CF(cx, 1.735, cz), Enum.Material.SmoothPlastic, Color3.new(1, 1, 1), INVISIBLE)
	emisor(ondas, {
		Texture = TEXTURA_AGUA,
		EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(0.1, 0.3),
		Lifetime = NumberRange.new(1.5, 2.6),
		Rate = 2,
		Size = NumberSequence.new(0.6, 1.5),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.95),
			NumberSequenceKeypoint.new(0.6, 0.98),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Color = ColorSequence.new(C.Espuma),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = V3(0, 0.1, 0),
		LightEmission = 0.08,
	})

	-- Fondo de piedra, guijarros y monedas sumergidas.
	for _ = 1, 54 do
		local a = rnd(0, 2 * PI)
		local r = rnd(2.2, 7.7)
		local x, z = cx + cos(a) * r, cz + sin(a) * r
		local d = rnd(0.22, 0.55)
		local col = Color3.fromRGB(rndI(74, 132), rndI(72, 126), rndI(68, 118))
		parte(F, "Guijarro", V3(d * 1.3, d * 0.5, d), CF(x, 0.67, z) * CFrame.Angles(rnd(-0.3, 0.3), rnd(0, PI), rnd(-0.3, 0.3)), Enum.Material.Slate, col, NOCOL_SOLO)
	end
	for i = 1, 22 do
		local a = rnd(0, 2 * PI)
		local r = rnd(2.4, 7.4)
		local x, z = cx + cos(a) * r, cz + sin(a) * r
		local col = (i % 5 == 0) and C.Plata or C.Oro
		cilindro(F, "Moneda", V3(x, 0.69, z), 0.17, 0.04, Enum.Material.Metal, col, NOCOL_SOLO)
	end
	cilindro(F, "VasoHundido", V3(cx + 4.4, 0.82, cz - 3.1), 0.42, 0.32, Enum.Material.Cobblestone, C.PiedraClara, NOCOL_SOLO)
	cilindro(F, "VasoHundidoBoca", V3(cx + 4.4, 0.99, cz - 3.1), 0.50, 0.08, Enum.Material.Slate, C.Pizarra, NOCOL_SOLO)

	-- 2c. Pedestal, fuste y capitel.
	cilindro(F, "Pedestal", V3(cx, 1.29, cz), 1.85, 1.30, Enum.Material.Cobblestone, C.Piedra)
	anillo(F, "PedestalMoldura", V3(cx, 2.05, cz), 2.05, 8, 0.22, 0.50, Enum.Material.Slate, C.PiedraClara, nil, PI / 8)
	cilindro(F, "Fuste", V3(cx, 3.24, cz), 1.15, 2.20, Enum.Material.Cobblestone, C.PiedraClara)
	for i = 0, 7 do
		local a = (i / 8) * 2 * PI
		local pos = V3(cx + cos(a) * 1.20, 3.24, cz + sin(a) * 1.20)
		parte(F, "EstriaFuste", V3(0.16, 1.90, 0.10), CFrame.lookAt(pos, V3(cx, 3.24, cz)), Enum.Material.Slate, C.Pizarra)
	end
	cilindro(F, "AnilloFusteBajo", V3(cx, 2.35, cz), 1.30, 0.14, Enum.Material.Slate, C.PizarraClara)
	cilindro(F, "AnilloFusteAlto", V3(cx, 4.15, cz), 1.30, 0.14, Enum.Material.Slate, C.PizarraClara)
	cilindro(F, "Capital", V3(cx, 4.48, cz), 1.55, 0.28, Enum.Material.Cobblestone, C.Piedra)
	for i = 0, 3 do
		local a = PI / 4 + i * PI / 2
		local pos = V3(cx + cos(a) * 1.25, 3.35, cz + sin(a) * 1.25)
		parte(F, "Medallon", V3(0.52, 0.52, 0.08), CFrame.lookAt(pos, V3(cx, 3.35, cz)), Enum.Material.Metal, C.Bronce)
		esfera(F, "MedallonCentro", CFrame.lookAt(pos, V3(cx, 3.35, cz)) * CF(0, 0, -0.06), 0.22, Enum.Material.Metal, C.Oro)
	end

	-- 2d. Tazon superior y su agua.
	cilindro(F, "Tazon2Fondo", V3(cx, 4.775, cz), 4.00, 0.35, Enum.Material.Slate, C.Pizarra)
	for i = 0, 7 do
		local a = (i / 8) * 2 * PI
		local pos = V3(cx + cos(a) * 2.45, 4.55, cz + sin(a) * 2.45)
		cuna(F, "MensulaTazon2", V3(0.38, 0.52, 1.85), CFrame.lookAt(pos, V3(cx, 4.55, cz)) * CFrame.Angles(rad(-18), 0, 0), Enum.Material.Cobblestone, C.PiedraOscura)
	end
	anillo(F, "Tazon2Muro", V3(cx, 5.205, cz), 3.85, 16, 0.55, 0.50, Enum.Material.Cobblestone, C.Piedra)
	anillo(F, "Tazon2Cornisa", V3(cx, 5.55, cz), 4.00, 16, 0.18, 0.75, Enum.Material.Slate, C.PizarraClara)
	cilindro(F, "Agua2", V3(cx, 5.39, cz), 3.55, 0.12, Enum.Material.Glass, C.Agua, {
		Transparency = 0.36,
		Reflectance = 0.10,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})
	cilindro(F, "BrilloAgua2", V3(cx, 5.385, cz), 3.42, 0.02, Enum.Material.Neon, C.AguaClara, {
		Transparency = 0.94,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})

	-- 2e. Columna y tazon superior pequeno.
	cilindro(F, "Columna3", V3(cx, 6.17, cz), 0.55, 1.50, Enum.Material.Cobblestone, C.PiedraClara)
	cilindro(F, "Capital3", V3(cx, 7.02, cz), 0.80, 0.20, Enum.Material.Slate, C.PizarraClara)
	cilindro(F, "Tazon3Fondo", V3(cx, 7.225, cz), 1.55, 0.25, Enum.Material.Slate, C.Pizarra)
	anillo(F, "Tazon3Muro", V3(cx, 7.53, cz), 1.45, 8, 0.40, 0.30, Enum.Material.Cobblestone, C.Piedra)
	cilindro(F, "Agua3", V3(cx, 7.64, cz), 1.25, 0.08, Enum.Material.Neon, C.AguaClara, {
		Transparency = 0.34,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})

	-- 2f. Remate decorativo.
	cilindro(F, "RemateBase", V3(cx, 7.85, cz), 0.55, 0.25, Enum.Material.Slate, C.PizarraClara)
	esfera(F, "RemateEsfera1", CF(cx, 8.25, cz), 0.70, Enum.Material.Cobblestone, C.PiedraClara)
	cilindro(F, "RemateFuste", V3(cx, 8.80, cz), 0.30, 0.50, Enum.Material.Slate, C.Pizarra)
	esfera(F, "RemateEsfera2", CF(cx, 9.25, cz), 0.40, Enum.Material.Metal, C.Bronce)
	cilindro(F, "RematePunta", V3(cx, 9.60, cz), 0.08, 0.40, Enum.Material.Metal, C.Bronce)

	-- 2g. Gargolas con chorro parabolico desde la boca.
	for i = 0, 3 do
		local a = PI / 4 + i * PI / 2
		local dir = V3(cos(a), 0, sin(a))
		local pos = V3(cx + cos(a) * 4.15, 5.62, cz + sin(a) * 4.15)
		local A = CFrame.lookAt(pos, pos + dir)
		parte(F, "GargolaCabeza", V3(1.00, 0.90, 1.00), A, Enum.Material.Cobblestone, C.Piedra)
		parte(F, "GargolaHocico", V3(0.55, 0.45, 0.90), A * CF(0, -0.15, -0.72), Enum.Material.Cobblestone, C.PiedraClara)
		parte(F, "GargolaBoca", V3(0.40, 0.12, 0.50), A * CF(0, -0.32, -1.08), Enum.Material.SmoothPlastic, Color3.fromRGB(30, 26, 24))
		for _, sx in ipairs({ -1, 1 }) do
			cuna(F, "GargolaCuerno", V3(0.18, 0.45, 0.30), A * CF(sx * 0.30, 0.45, 0.10) * CFrame.Angles(rad(-20), 0, rad(sx * 20)), Enum.Material.Cobblestone, C.PiedraOscura)
			esfera(F, "GargolaOjo", A * CF(sx * 0.22, 0.12, -0.48), 0.14, Enum.Material.SmoothPlastic, Color3.fromRGB(20, 20, 20))
		end
		-- El chorro sale directamente de la boca (sin canos de bronce que sobresalgan).
		local boca = (A * CF(0, -0.32, -1.30)).Position
		local destino = V3(cx + cos(a) * 6.60, 1.72, cz + sin(a) * 6.60)
		chorroArco(F, "ChorroGargola", boca, destino, 0.95, 0.30, C.AguaClara, TEXTURA_AGUA)
		salpicadura(F, destino, 1.15, 18)
	end

	-- 2i. Rebose del tazon superior y del tazon pequeno.
	for i = 0, 7 do
		local a = (i / 8) * 2 * PI
		local arriba = V3(cx + cos(a) * 4.00, 5.62, cz + sin(a) * 4.00)
		local abajo = V3(cx + cos(a) * 6.75, 1.74, cz + sin(a) * 6.75)
		cortina(F, "ReboseTazon2", arriba, abajo, 0.95, 1.55, C.AguaClara, 0.44, TEXTURA_AGUA)
		salpicadura(F, abajo, 0.85, 9)
	end
	for i = 0, 3 do
		local a = PI / 4 + i * PI / 2
		local arriba = V3(cx + cos(a) * 1.45, 7.72, cz + sin(a) * 1.45)
		local abajo = V3(cx + cos(a) * 3.30, 5.45, cz + sin(a) * 3.30)
		cortina(F, "ReboseTazon3", arriba, abajo, 0.42, 0.78, C.AguaClara, 0.50, TEXTURA_AGUA)
		salpicadura(F, abajo, 0.65, 7)
	end

	-- 2j. Surtidor del remate.
	local surtidor = parte(F, "SurtidorRemate", V3(0.3, 0.3, 0.3), CF(cx, 9.55, cz), Enum.Material.SmoothPlastic, Color3.new(1, 1, 1), INVISIBLE)
	emisor(surtidor, {
		Texture = TEXTURA_AGUA,
		EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(7, 11),
		Lifetime = NumberRange.new(0.9, 1.35),
		Rate = 26,
		Size = NumberSequence.new(0.30, 0.06),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.18),
			NumberSequenceKeypoint.new(0.8, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Color = ColorSequence.new(C.AguaClara),
		Acceleration = V3(0, -30, 0),
		SpreadAngle = Vector2.new(16, 16),
		LightEmission = 0.4,
	})
	cilindro(F, "ChorroRemate", V3(cx, 9.48, cz), 0.10, 0.45, Enum.Material.Neon, C.AguaClara, {
		Transparency = 0.45,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})

	-- 2k. Luces: calida en el fuste, fria bajo el agua y en el remate.
	local foco = parte(F, "FocoFuente", V3(0.2, 0.2, 0.2), CF(cx, 4.55, cz), Enum.Material.SmoothPlastic, Color3.new(1, 1, 1), INVISIBLE)
	luz(foco, C.LuzCalida, 1.4, 24, true)
	local focoAgua = parte(F, "FocoAgua", V3(0.2, 0.2, 0.2), CF(cx, 1.50, cz), Enum.Material.SmoothPlastic, Color3.new(1, 1, 1), INVISIBLE)
	luz(focoAgua, C.LuzFria, 0.55, 9, false)
	local focoRemate = parte(F, "FocoRemate", V3(0.2, 0.2, 0.2), CF(cx, 8.90, cz), Enum.Material.SmoothPlastic, Color3.new(1, 1, 1), INVISIBLE)
	luz(focoRemate, C.LuzFria, 0.7, 18, false)
	local sl = Instance.new("SurfaceLight")
	sl.Name = "LuzFondo"
	sl.Face = Enum.NormalId.Top
	sl.Angle = 90
	sl.Range = 16
	sl.Brightness = 0.5
	sl.Color = C.LuzFria
	sl.Shadows = false
	sl.Parent = fondo

	-- 2l. Sonido de agua corriente (las 8 farolas de la plaza ya iluminan la fuente).
	sonido(F, "SonidoFuente", V3(cx, 3.6, cz), SONIDO_AGUA, 0.35, 68, 8)
end

-- ============================================================================
-- 3. PLAZA: pavimento decorativo, mobiliario y atrezo
-- ============================================================================
local function barril(padre: Instance, x: number, y: number, z: number, r: number, h: number, col: Color3): ()
	cilindro(padre, "Barril", V3(x, y + h / 2, z), r, h, Enum.Material.WoodPlanks, col)
	for _, dy in ipairs({ 0.14, 0.5, 0.86 }) do
		cilindro(padre, "BarrilAro", V3(x, y + h * dy, z), r + 0.045, 0.08, Enum.Material.Metal, C.Hierro)
	end
	cilindro(padre, "BarrilTapa", V3(x, y + h + 0.02, z), r * 0.94, 0.06, Enum.Material.Wood, C.MaderaOscura)
end

local function caja(padre: Instance, cf: CFrame, ancho: number, alto: number, prof: number, col: Color3): ()
	parte(padre, "Caja", V3(ancho, alto, prof), cf, Enum.Material.WoodPlanks, col)
	local hx, hz = ancho / 2, prof / 2
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			parte(padre, "CajaEsquina", V3(0.14, alto + 0.04, 0.14), cf * CF(sx * hx, 0, sz * hz), Enum.Material.Wood, C.MaderaOscura)
		end
	end
	for _, sz in ipairs({ -1, 1 }) do
		parte(padre, "CajaTravesano", V3(ancho + 0.04, 0.11, 0.06), cf * CF(0, alto * 0.32, sz * (hz + 0.01)), Enum.Material.Wood, C.MaderaOscura)
		parte(padre, "CajaTravesano", V3(ancho + 0.04, 0.11, 0.06), cf * CF(0, -alto * 0.32, sz * (hz + 0.01)), Enum.Material.Wood, C.MaderaOscura)
		parte(padre, "CajaDiagonal", V3(0.09, math.sqrt(ancho * ancho + alto * alto) * 0.76, 0.05), cf * CF(0, 0, sz * (hz + 0.02)) * CFrame.Angles(0, 0, math.atan2(ancho, alto)), Enum.Material.Wood, C.MaderaOscura)
	end
end

local function saco(padre: Instance, x: number, y: number, z: number, s: number, col: Color3): ()
	esfera(padre, "SacoCuerpo", CF(x, y + 0.52 * s, z) * CFrame.Angles(0, rnd(0, PI), 0), 1.0 * s, Enum.Material.Fabric, col)
	esfera(padre, "SacoPanza", CF(x, y + 0.30 * s, z), 0.86 * s, Enum.Material.Fabric, col)
	cilindro(padre, "SacoCuello", V3(x, y + 0.98 * s, z), 0.20 * s, 0.22 * s, Enum.Material.Fabric, C.MaderaOscura)
end

local function construirPlazaMejoras(plaza: Instance): ()
	local f = limpiar(plaza, "Mejoras")
	local cx, cz = -160, 0

	-- v2: sin adoquines sueltos, bandas, macetas ni bancos extra (sobrecargaban la plaza:
	-- el pavimento, las 4 jardineras y los 4 bancos originales ya la visten).
	-- Solo se anade atrezo de mercado en dos ejes libres, junto al borde.
	for _, g in ipairs({ 90, 270 }) do
		local a = rad(g)
		local x, z = cx + cos(a) * 31.4, cz + sin(a) * 31.4
		local y = suelo(x, z, 12, { f })
		barril(f, x - 1.1, y, z - 0.4, 0.75, 1.55, C.Madera)
		barril(f, x + 0.4, y, z - 0.9, 0.66, 1.35, C.MaderaClara)
		barril(f, x - 0.2, y, z + 1.1, 0.60, 1.20, C.MaderaOscura)
		caja(f, CF(x + 1.45, y + 0.55, z + 0.25) * CFrame.Angles(0, rad(g + 18), 0), 1.10, 1.10, 1.00, C.MaderaClara)
		caja(f, CF(x + 1.55, y + 1.62, z + 0.22) * CFrame.Angles(0, rad(g - 12), 0), 0.90, 0.90, 0.85, C.Madera)
		saco(f, x - 1.55, y, z + 0.85, 0.75, Color3.fromRGB(146, 126, 92))
	end
end

-- ============================================================================
-- 4. CASCADA: laminas, espuma, niebla, rocas y vegetacion humeda
-- ============================================================================
local function helecho(padre: Instance, x: number, z: number, y: number, s: number): ()
	for i = 1, 7 do
		local a = (i / 7) * 2 * PI + rnd(-0.2, 0.2)
		local largo = s * rnd(0.9, 1.6)
		local punta = V3(x + cos(a) * largo * 0.65, y + largo * 0.55, z + sin(a) * largo * 0.65)
		local base = V3(x, y + 0.05, z)
		local p = parte(
			padre,
			"HojaHelecho",
			V3(0.18 * s, 0.06 * s, largo),
			CFrame.lookAt((base + punta) / 2, punta) * CFrame.Angles(rad(-18), 0, 0),
			Enum.Material.LeafyGrass,
			(rng:NextNumber() < 0.5) and C.Musgo or C.MusgoClaro,
			NOCOL_SOLO
		)
		p.CFrame = p.CFrame * CFrame.Angles(0, 0, rnd(-0.25, 0.25))
	end
end

local function arbusto(padre: Instance, x: number, z: number, y: number, s: number): ()
	for i = 1, 5 do
		local a = (i / 5) * 2 * PI
		esfera(
			padre,
			"Arbusto",
			CF(x + cos(a) * s * 0.55, y + s * 0.55 + rnd(-0.1, 0.25), z + sin(a) * s * 0.55),
			s * rnd(0.75, 1.15),
			Enum.Material.LeafyGrass,
			(rng:NextNumber() < 0.5) and C.Musgo or C.MusgoClaro,
			NOCOL_SOLO
		)
	end
end

local function arbolRibera(padre: Instance, x: number, z: number, y: number, s: number): ()
	local alto = 10 * s
	cilindro(padre, "TroncoRibera", V3(x, y + alto / 2, z), 0.55 * s, alto, Enum.Material.Wood, C.MaderaOscura)
	for i = 1, 7 do
		local a = (i / 7) * 2 * PI + rnd(-0.3, 0.3)
		local r = rnd(0.6, 2.2) * s
		esfera(
			padre,
			"CopaRibera",
			CF(x + cos(a) * r, y + alto * rnd(0.72, 1.05), z + sin(a) * r),
			rnd(2.4, 3.8) * s,
			Enum.Material.LeafyGrass,
			(rng:NextNumber() < 0.5) and Color3.fromRGB(52, 100, 48) or Color3.fromRGB(66, 118, 54),
			NOCOL_SOLO
		)
	end
end

local function junco(padre: Instance, x: number, z: number, y: number, s: number): ()
	for i = 1, 4 do
		local dx, dz = rnd(-0.45, 0.45) * s, rnd(-0.45, 0.45) * s
		local alto = rnd(2.2, 3.8) * s
		parte(padre, "Junco", V3(0.12 * s, alto, 0.12 * s), CF(x + dx, y + alto / 2, z + dz) * CFrame.Angles(rnd(-0.08, 0.08), 0, rnd(-0.08, 0.08)), Enum.Material.Grass, Color3.fromRGB(96, 126, 60), NOCOL_SOLO)
		if i <= 2 then
			cilindro(padre, "Espadana", V3(x + dx, y + alto + 0.22 * s, z + dz), 0.16 * s, 0.55 * s, Enum.Material.Fabric, Color3.fromRGB(104, 70, 42), NOCOL_SOLO)
		end
	end
end

local function construirCascadaMejoras(cascada: Instance): ()
	local f = limpiar(cascada, "Mejoras")
	local x0, zL, yL = 60, -672, 45.5
	local zB = -656
	local yAgua = -1.5

	local excluir: { Instance } = { cascada }
	local rocas = RIO:FindFirstChild("Rocas")
	if rocas then
		table.insert(excluir, rocas)
	end

	-- 4a. v2: sin laminas Beam extra. Las cortinas y los 40 ChorroCascada originales (animados por
	-- AmbienteRio) ya forman la caida; superponer mas capas la volvia una pared blanca de cunas.

	-- 4b. Cresta: espuma y cortina de gotas.
	local cresta = parte(f, "EspumaCresta", V3(18, 0.5, 2), CF(x0, yL + 0.4, zL + 0.8), Enum.Material.SmoothPlastic, Color3.new(1, 1, 1), INVISIBLE)
	emisor(cresta, {
		Texture = TEXTURA_ESPUMA,
		EmissionDirection = Enum.NormalId.Bottom,
		Speed = NumberRange.new(8, 14),
		Acceleration = V3(0, -26, 0),
		Lifetime = NumberRange.new(0.6, 1.0),
		Rate = 38,
		Size = NumberSequence.new(0.9, 1.8),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.75, 0.65),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Color = ColorSequence.new(C.Espuma),
		SpreadAngle = Vector2.new(12, 12),
		LightEmission = 0.28,
	})

	-- 4c. Sin rocas sobre el plano de la caida: las rocas humedas van a la poza.

	-- 4d. Impacto en la poza: burbujas y niebla (sin discos de espuma solidos).
	local burbujas = parte(f, "BurbujasPoza", V3(10, 0.3, 8), CF(x0, yAgua + 0.08, zB + 2.0), Enum.Material.SmoothPlastic, Color3.new(1, 1, 1), INVISIBLE)
	emisor(burbujas, {
		Texture = TEXTURA_ESPUMA,
		EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(0.8, 2.4),
		Lifetime = NumberRange.new(0.8, 1.6),
		Rate = 22,
		Size = NumberSequence.new(0.25, 0.85),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.18),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Color = ColorSequence.new(C.Espuma),
		SpreadAngle = Vector2.new(70, 70),
		LightEmission = 0.2,
	})
	niebla(f, V3(x0, yAgua + 1.0, zB + 2.0), 24, 8, C.Espuma)
	niebla(f, V3(x0, yAgua + 4.0, zB + 5.0), 34, 6, Color3.fromRGB(226, 240, 250))

	-- 4e. Sonido cercano con caida espacial.
	sonido(f, "SonidoCascadaCerca", V3(x0, yAgua + 2.0, zB + 3.0), SONIDO_CASCADA, 0.75, 150, 9, Enum.RollOffMode.Inverse)
	sonido(f, "SonidoCascadaCresta", V3(x0, yL, zL + 2.0), SONIDO_CASCADA, 0.35, 90, 12, Enum.RollOffMode.InverseTapered)

	-- 4f. v2: sin rocas extra (eran bloques cubicos; las 16 RocaPoza originales ya bordean la poza).

	-- 4g. Vegetacion humeda en la orilla baja (no en la ladera, donde quedaba colgada).
	for i = 1, 4 do
		local lado = (i % 2 == 0) and 1 or -1
		local x = x0 + lado * rnd(18, 24)
		local z = rnd(-640, -624)
		local gy = suelo(x, z, 30, excluir)
		helecho(f, x, z, gy, rnd(0.9, 1.3))
	end
	for i = 1, 2 do
		local lado = (i % 2 == 0) and 1 or -1
		local x = x0 + lado * rnd(20, 26)
		local z = rnd(-636, -626)
		local gy = suelo(x, z, 30, excluir)
		arbusto(f, x, z, gy, rnd(0.9, 1.2))
	end
	arbolRibera(f, 91, -646, suelo(91, -646, 90, excluir), 1.1)
	for i = 1, 4 do
		local lado = (i % 2 == 0) and 1 or -1
		local x = x0 + lado * rnd(17, 23)
		local z = rnd(-636, -620)
		local gy = suelo(x, z, 30, excluir)
		junco(f, x, z, gy, rnd(0.8, 1.2))
	end

	-- 4i. Correccion de las piezas originales (valores absolutos: repetirlo no acumula cambios).
	--     Cortinas menos opacas para que la caida no sea una pared blanca, espuma de la poza
	--     translucida y separada del agua (sin Z-fighting) y rocas de la poza en tonos de roca
	--     humeda coherentes (habia bloques morados).
	local tonosRoca = {
		Color3.fromRGB(70, 76, 78),
		Color3.fromRGB(82, 88, 86),
		Color3.fromRGB(62, 68, 72),
		Color3.fromRGB(88, 92, 90),
	}
	local nRoca = 0
	for _, d in ipairs(cascada:GetChildren()) do
		if d:IsA("BasePart") then
			if d.Name == "CortinaAgua1" then
				d.Transparency = 0.40
			elseif d.Name == "CortinaAgua2" then
				d.Transparency = 0.68
			elseif d.Name == "CortinaAgua3" then
				d.Transparency = 0.88
			elseif d.Name == "EspumaPoza" then
				d.Transparency = 0.84
				d.Position = V3(d.Position.X, yAgua + 0.10, d.Position.Z)
			elseif d.Name == "ManchaEspuma" then
				d.Transparency = 0.86
				d.Position = V3(d.Position.X, yAgua + 0.07, d.Position.Z)
			elseif d.Name == "RocaPoza" or d.Name == "RocaLabio" then
				nRoca += 1
				d.Material = Enum.Material.Rock
				d.Color = tonosRoca[(nRoca - 1) % #tonosRoca + 1]
			end
		end
	end

	-- 4h. Tronco musgoso en la orilla oeste.
	local gyT = suelo(42, -630, 40, excluir)
	local tronco = parte(f, "TroncoMusgoso", V3(1.15, 1.15, 6.5), CF(42, gyT + 0.55, -630) * CFrame.Angles(0, rad(24), rad(4)), Enum.Material.Wood, C.MaderaOscura, { CanCollide = true, CanQuery = true, CastShadow = true })
	for i = 1, 5 do
		parte(f, "MusgoTronco", V3(rnd(0.8, 1.6), 0.22, rnd(0.5, 0.9)), tronco.CFrame * CF(rnd(-2.4, 2.4), 0.58, rnd(-0.2, 0.2)), Enum.Material.Grass, C.Musgo, NOCOL_SOLO)
	end
end

-- ============================================================================
-- 5. EMBARCADERO: estructura, cuerdas, barca, redes, faroles y cartel
-- ============================================================================
local function cuerdaVisible(padre: Instance, a: Attachment, b: Attachment, grosor: number): RopeConstraint
	local r = Instance.new("RopeConstraint")
	r.Name = "CuerdaVisible"
	r.Attachment0 = a
	r.Attachment1 = b
	r.Length = (a.WorldPosition - b.WorldPosition).Magnitude
	r.Visible = true
	r.Thickness = grosor
	r.Color = BrickColor.new(C.Cuerda)
	r.Parent = padre
	return r
end

local function rolloCuerda(
	padre: Instance,
	x: number,
	y: number,
	z: number,
	r: number,
	cfBase: CFrame?
): ()
	for i = 0, 1 do
		local yy = y + i * 0.18
		for j = 1, 10 do
			local a = (j / 10) * 2 * PI
			local p = V3(x + cos(a) * r, yy, z + sin(a) * r)
			local cf = CFrame.lookAt(p, V3(x, yy, z))
			if cfBase then
				cf = cfBase * cf
			end
			parte(
				padre,
				"RolloCuerda",
				V3(0.09, 0.14, 2 * r * math.tan(PI / 10) + 0.04),
				cf,
				Enum.Material.Fabric,
				C.Cuerda,
				NOCOL_SOLO
			)
		end
	end
end

local function farolPoste(padre: Instance, x: number, y: number, z: number, alto: number, brazo: number): ()
	cilindro(padre, "PosteFarol", V3(x, y + alto / 2, z), 0.16, alto, Enum.Material.Wood, C.MaderaOscura)
	parte(padre, "BrazoFarol", V3(0.14, 0.14, brazo), CF(x, y + alto - 0.1, z + brazo / 2), Enum.Material.Metal, C.Hierro)
	local fx, fz = x, z + brazo
	parte(padre, "CadenaFarol", V3(0.06, 0.45, 0.06), CF(fx, y + alto - 0.35, fz), Enum.Material.Metal, C.Hierro)
	local cristal = parte(padre, "FarolCristal", V3(0.40, 0.56, 0.40), CF(fx, y + alto - 0.85, fz), Enum.Material.Neon, C.LuzCalida, {
		Transparency = 0.22,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			parte(
				padre,
				"FarolArista",
				V3(0.07, 0.56, 0.07),
				CF(fx + sx * 0.19, y + alto - 0.85, fz + sz * 0.19),
				Enum.Material.Metal,
				C.Hierro
			)
		end
	end
	parte(padre, "FarolTapa", V3(0.62, 0.10, 0.62), CF(fx, y + alto - 0.53, fz), Enum.Material.Metal, C.Hierro)
	parte(padre, "FarolBase", V3(0.62, 0.10, 0.62), CF(fx, y + alto - 1.16, fz), Enum.Material.Metal, C.Hierro)
	luz(cristal, C.LuzCalida, 1.5, 20, false)
end

local function cartelMuelle(padre: Instance, x: number, y: number, z: number, mirar: Vector3): ()
	local B = CFrame.lookAt(V3(x, y, z), V3(mirar.X, y, mirar.Z))
	for _, sx in ipairs({ -2.1, 2.1 }) do
		parte(padre, "PosteCartel", V3(0.18, 3.6, 0.18), B * CF(sx, 1.8, 0.1), Enum.Material.Wood, C.MaderaOscura)
	end
	parte(padre, "TejadilloCartel", V3(4.8, 0.16, 0.9), B * CF(0, 3.65, 0.25) * CFrame.Angles(rad(-12), 0, 0), Enum.Material.WoodPlanks, C.Madera)
	local tablero = parte(padre, "TableroCartel", V3(4.2, 1.25, 0.18), B * CF(0, 2.95, 0.22), Enum.Material.WoodPlanks, C.MaderaClara)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "TextoCartel"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 70
	gui.Parent = tablero
	local label = Instance.new("TextLabel")
	label.Name = "Texto"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.Text = "MUELLE DEL RIO"
	label.TextColor3 = C.LuzCalida
	label.TextScaled = true
	label.TextWrapped = true
	label.TextStrokeColor3 = Color3.fromRGB(24, 14, 8)
	label.TextStrokeTransparency = 0.5
	label.Parent = gui
	local margen = Instance.new("UIPadding")
	margen.PaddingLeft = UDim.new(0.04, 0)
	margen.PaddingRight = UDim.new(0.04, 0)
	margen.PaddingTop = UDim.new(0.08, 0)
	margen.PaddingBottom = UDim.new(0.08, 0)
	margen.Parent = label
	local tope = Instance.new("UITextSizeConstraint")
	tope.MinTextSize = 12
	tope.MaxTextSize = 60
	tope.Parent = label
end

local function construirBarca(padre: Instance, cf: CFrame, nombre: string): Model
	local m = Instance.new("Model")
	m.Name = nombre
	m.Parent = padre
	local A = cf

	local fondo = parte(m, "CascoFondo", V3(2.6, 0.26, 7.0), A, Enum.Material.WoodPlanks, C.Madera)
	for _, sx in ipairs({ -1, 1 }) do
		parte(m, "CascoLado", V3(0.24, 0.95, 7.0), A * CF(sx * 1.34, 0.48, 0) * CFrame.Angles(0, 0, sx * rad(-10)), Enum.Material.WoodPlanks, C.MaderaOscura)
	end
	for i = 1, 5 do
		parte(m, "Costilla", V3(2.5, 0.12, 0.14), A * CF(0, 0.20, -2.8 + i * 1.15), Enum.Material.Wood, C.MaderaClara)
	end
	cuna(m, "Proa", V3(2.6, 0.95, 1.7), A * CF(0, 0.47, -4.15) * CFrame.Angles(0, PI, 0), Enum.Material.WoodPlanks, C.MaderaOscura)
	parte(m, "Popa", V3(2.9, 0.9, 0.26), A * CF(0, 0.45, 3.45), Enum.Material.WoodPlanks, C.MaderaOscura)
	parte(m, "BancoProa", V3(2.5, 0.16, 0.55), A * CF(0, 0.68, -1.7), Enum.Material.WoodPlanks, C.MaderaClara)
	parte(m, "BancoPopa", V3(2.5, 0.16, 0.55), A * CF(0, 0.68, 1.7), Enum.Material.WoodPlanks, C.MaderaClara)
	for _, sx in ipairs({ -1, 1 }) do
		local a0 = (A * CF(sx * 0.55, 0.75, 0.6)).Position
		local a1 = (A * CF(sx * 2.9, 0.15, -1.2)).Position
		barra(m, "Remo", a0, a1, 0.07, Enum.Material.Wood, C.MaderaClara, NOCOL_SOLO)
	end
	parte(m, "AmuradaProa", V3(0.12, 0.12, 2.0), A * CF(-1.28, 0.95, -2.7), Enum.Material.Wood, C.MaderaOscura)
	parte(m, "AmuradaPopa", V3(0.12, 0.12, 2.0), A * CF(1.28, 0.95, 2.7), Enum.Material.Wood, C.MaderaOscura)
	rolloCuerda(m, 0, 0.82, -3.55, 0.38, A)
	m.PrimaryPart = fondo
	return m
end

local function construirEmbarcaderoMejoras(emb: Instance): ()
	local f = limpiar(emb, "Mejoras")
	local zD = 160
	local xBanco = 80.3
	local xFin = 99.0
	local yDeck = 0.55
	local yAgua = -1.5

	-- 5a. Vigas longitudinales, travesanos y refuerzos bajo el tablón.
	for _, dz in ipairs({ -1.45, 1.45 }) do
		parte(f, "VigaLongitudinal", V3(19.2, 0.32, 0.34), CF((xBanco + xFin) / 2, 0.36, zD + dz), Enum.Material.Wood, C.MaderaOscura)
	end
	for _, x in ipairs({ 81.5, 85.5, 89.5, 93.5, 97.5 }) do
		parte(f, "Travesano", V3(0.38, 0.30, 4.6), CF(x, 0.36, zD), Enum.Material.Wood, C.Madera)
		for _, dz in ipairs({ -1.45, 1.45 }) do
			esfera(f, "ClavoEstructural", CF(x, 0.20, zD + dz), 0.12, Enum.Material.Metal, C.Oxido, NOCOL_SOLO)
		end
	end

	-- 5b-5d. v2: sin abrazaderas, pilotes de amarre extra, rollos de cuerda ni escalera: los 8 postes
	-- originales bastan y los anadidos llenaban el extremo del muelle de piezas negras.

	-- 5e. Segunda barca amarrada al norte del muelle, con balanceo ligero. La cuerda va al poste
	-- original del extremo norte del muelle.
	local cfBarca = CF(94.6, yAgua + 0.16, 155.3) * CFrame.Angles(0, rad(-8), 0)
	local barca = construirBarca(f, cfBarca, "BarcaAmarrada")
	local posteAmarre: BasePart? = nil
	for _, d in ipairs(emb:GetChildren()) do
		if d:IsA("BasePart") and d.Name == "PosteEmbarcadero" then
			if not posteAmarre or d.Position.X - d.Position.Z > posteAmarre.Position.X - posteAmarre.Position.Z then
				posteAmarre = d
			end
		end
	end
	if posteAmarre then
		local proa = attach(barca.PrimaryPart :: BasePart, "AmarreProa", CF(0, 0.6, -3.3))
		local alto = posteAmarre.Position.Y + posteAmarre.Size.X / 2 - 0.3
		local amarrePoste = attach(posteAmarre, "AmarrePoste", posteAmarre.CFrame:ToObjectSpace(CF(posteAmarre.Position.X, alto, posteAmarre.Position.Z)))
		cuerdaVisible(f, proa, amarrePoste, 0.075)
	end

	local bob = Instance.new("Script")
	bob.Name = "BalanceoBarca"
	bob.Parent = barca
	local fuenteBob = [==[
--!strict
local RunService = game:GetService("RunService")
local padre = script.Parent
if not padre or not padre:IsA("Model") then
	return
end
local modelo: Model = padre
local base = modelo:GetPivot()
local t = 0
RunService.Heartbeat:Connect(function(dt: number)
	t += dt
	local cam = workspace.CurrentCamera
	if cam and (base.Position - cam.CFrame.Position).Magnitude > 180 then
		return
	end
	local cf = base
		* CFrame.new(0, math.sin(t * 0.75) * 0.07, 0)
		* CFrame.Angles(math.sin(t * 0.55) * 0.012, math.sin(t * 0.31) * 0.018, math.sin(t * 0.9) * 0.022)
	modelo:PivotTo(cf)
end)
]==]
	local okBob = pcall(function()
		bob.Source = fuenteBob
	end)
	if not okBob then
		bob:Destroy()
	end

	-- 5e2. Juncos originales que atravesaban la barca varada: se quitan los que caen dentro de su casco.
	local casco = emb:FindFirstChild("CascoFondo")
	local juncos = RIO:FindFirstChild("Juncos")
	if casco and casco:IsA("BasePart") and juncos then
		for _, j in ipairs(juncos:GetDescendants()) do
			if j:IsA("BasePart") then
				local rel = casco.CFrame:PointToObjectSpace(j.Position)
				if math.abs(rel.X) <= casco.Size.X / 2 + 0.6 and math.abs(rel.Z) <= casco.Size.Z / 2 + 0.6 then
					j:Destroy()
				end
			end
		end
	end

	-- 5f. Cajas, barriles y saco agrupados en la orilla, junto al arranque del muelle.
	local yOrilla = suelo(77.5, 155.2, 10, { emb })
	caja(f, CF(77.3, yOrilla + 0.55, 155.1) * CFrame.Angles(0, rad(18), 0), 1.10, 1.10, 1.00, C.MaderaClara)
	caja(f, CF(77.3, yOrilla + 1.62, 155.1) * CFrame.Angles(0, rad(-10), 0), 0.85, 0.85, 0.80, C.Madera)
	barril(f, 76.2, yOrilla, 156.8, 0.70, 1.40, C.Madera)
	saco(f, 77.0, yOrilla, 153.8, 0.70, Color3.fromRGB(146, 126, 92))
	local yMuelle = 0.675

	-- 5g. Un solo farol en el extremo del muelle, colgando sobre el agua.
	farolPoste(f, xFin - 0.4, yMuelle, zD + 1.9, 4.1, 1.4)

	-- 5h. Cartel de muelle en la orilla sur.
	cartelMuelle(f, 77.1, suelo(77.1, 165.0, 10, { emb }), 165.0, V3(77.1, 0, 160.0))
end

-- ============================================================================
-- 6. EJECUCION
-- ============================================================================
local function zona(nombre: string, fn: () -> ()): ()
	local ok, err = pcall(fn)
	if not ok then
		warn("[PulirZonas] " .. nombre .. ": " .. tostring(err))
	end
end

local grabacion: any = nil
pcall(function()
	grabacion = ChangeHistoryService:TryBeginRecording("Pulir zonas clave")
end)

zona("Fuente", function()
	construirFuente(FUENTE)
end)
zona("Plaza", function()
	construirPlazaMejoras(PLAZA)
end)
zona("Cascada", function()
	construirCascadaMejoras(CASCADA)
end)
zona("Embarcadero", function()
	construirEmbarcaderoMejoras(EMBARCADERO)
end)

pcall(function()
	if grabacion then
		ChangeHistoryService:FinishRecording(grabacion, Enum.FinishRecordingOperation.Commit)
	else
		ChangeHistoryService:SetWaypoint("Pulir zonas clave")
	end
end)

local function contar(padre: Instance?): number
	if not padre then
		return 0
	end
	local n = 0
	for _, d in ipairs(padre:GetDescendants()) do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	return n
end

local resumen = {
	string.format("Fuente=%d", contar(FUENTE)),
	string.format("Plaza.Mejoras=%d", contar(PLAZA:FindFirstChild("Mejoras"))),
	string.format("Cascada.Mejoras=%d", contar(CASCADA:FindFirstChild("Mejoras"))),
	string.format("Embarcadero.Mejoras=%d", contar(EMBARCADERO:FindFirstChild("Mejoras"))),
}
local texto = table.concat(resumen, " ")
print("[PulirZonas] Plaza/Fuente, Cascada y Embarcadero mejorados. " .. texto)
return texto
