--!strict
-- ReaccionesCombate: efectos genericos (validos para CUALQUIER enemigo) cuando
--   * un jugador le da un espadazo  (SistemaCombate -> ReaccionCombate { tipo = "golpe" })
--   * un jugador bloquea su ataque  (IAEnemigos     -> ReaccionCombate { tipo = "bloqueado" })
--   * un jugador lanza un rayo con el Baculo de Amatista (SistemaCombate -> { tipo = "rayo" }): varios rayos de
--     colores caen del cielo sobre el objetivo (y { tipo = "golpe", arma = "baculo" } si alcanza a un enemigo)
--   * (2026-12-09) hachazo del Hacha Vikinga ({ tipo = "golpe", arma = "hacha" }: tajo grande y golpe seco), flecha del
--     Arco Esqueleto que alcanza a un enemigo ({ tipo = "golpe", arma = "arco" }) o que se clava ({ tipo = "flecha",
--     punto, direccion }: polvo y golpe de madera)
--   * (2026-12-12) golpe al Muneco de prueba del Cazador ({ tipo = "golpe", muneco = true }): balanceo con muelles,
--     paja en vez de sangre, golpe sordo, numero de dano, "¡GOLPE DE PRUEBA!" (ver su seccion)
--
-- Golpe: destello del modelo, tajo luminoso, chispas, fragmentos del color del enemigo (roca para el
-- Golem, sangre oscura para el resto), numero de dano flotante, sonido de impacto y sacudida del cuerpo
-- (AnimadorEnemigos.reaccionar). Bloqueado: rebote fuerte, chispas y estrellas de aturdimiento.
-- Todo es local a cada cliente (no se crea nada replicado); el servidor solo envia el evento.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local Debris = game:GetService("Debris")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ReaccionCombate = Remotes:WaitForChild("ReaccionCombate") :: RemoteEvent
local AnimadorEnemigos = require(ReplicatedStorage:WaitForChild("AnimadorEnemigos"))
local ConfigEnemigos = require(ReplicatedStorage:WaitForChild("ConfigEnemigos"))
local MisionMinero = require(ReplicatedStorage:WaitForChild("MisionMinero"))

local jugador = Players.LocalPlayer
local DISTANCIA_MAXIMA = 180
local SONIDO_IMPACTO = "rbxassetid://9119747138" -- "Sword Impact 202" (ProSoundEffects)

local COLOR_FRAGMENTOS: { [string]: { Color3 } } = {
	Golem = { Color3.fromRGB(120, 118, 112), Color3.fromRGB(176, 220, 236) }, -- roca y cuarzo
	GolemCarbon = { Color3.fromRGB(36, 34, 36), Color3.fromRGB(255, 120, 40) }, -- carbon y brasas
	GuardianAmatista = { Color3.fromRGB(150, 80, 210), Color3.fromRGB(222, 196, 255) }, -- amatista y lila
	EspirituAmatista = { Color3.fromRGB(176, 96, 255), Color3.fromRGB(240, 214, 255) }, -- llama espectral
	TrolCaverna = { Color3.fromRGB(112, 140, 78), Color3.fromRGB(70, 46, 30) }, -- piel verde y cuero
	Arana = { Color3.fromRGB(96, 150, 60), Color3.fromRGB(40, 60, 30) },
	Goblin = { Color3.fromRGB(120, 30, 26), Color3.fromRGB(70, 110, 40) },
}
local COLOR_FRAGMENTOS_DEFECTO = { Color3.fromRGB(140, 22, 22), Color3.fromRGB(70, 10, 10) }

local function contenedor(): Instance
	return Workspace.CurrentCamera or Workspace
end

local function cerca(punto: Vector3): boolean
	local camara = Workspace.CurrentCamera
	return camara ~= nil and (camara.CFrame.Position - punto).Magnitude <= DISTANCIA_MAXIMA
end

-- Pieza invisible y anclada que sirve de soporte para particulas, sonidos y billboards.
local function soporte(punto: Vector3, vida: number): BasePart
	local p = Instance.new("Part")
	p.Name = "EfectoGolpe"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = CFrame.new(punto)
	p.Parent = contenedor()
	Debris:AddItem(p, vida)
	return p
end

local function emisor(padre: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.LockedToPart = false
	for k, v in pairs(props) do
		(e :: any)[k] = v
	end
	e.Parent = padre
	return e
end

local function destellar(modelo: Model, color: Color3, duracion: number)
	local previo = modelo:FindFirstChild("DestelloGolpe")
	if previo then
		previo:Destroy()
	end
	local h = Instance.new("Highlight")
	h.Name = "DestelloGolpe"
	h.FillColor = color
	h.OutlineColor = color
	h.FillTransparency = 0.2
	h.OutlineTransparency = 0.3
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Adornee = modelo
	h.Parent = modelo
	local t = TweenService:Create(h, TweenInfo.new(duracion, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		FillTransparency = 1,
		OutlineTransparency = 1,
	})
	t:Play()
	Debris:AddItem(h, duracion + 0.05)
end

-- Linea luminosa perpendicular a la direccion del golpe (el "corte" en el aire).
local function tajoLuminoso(punto: Vector3, direccion: Vector3, grande: boolean)
	local largo = if grande then 5 else 3.6
	local p = Instance.new("Part")
	p.Name = "TajoLuminoso"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = Color3.fromRGB(255, 248, 225)
	p.Transparency = 0.05
	p.Size = Vector3.new(0.12, 0.12, largo * 0.4)
	local giro = (math.random() - 0.5) * 1.6
	p.CFrame = CFrame.lookAt(punto, punto + direccion) * CFrame.Angles(0, math.pi / 2, giro)
	p.Parent = contenedor()
	TweenService:Create(p, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.02, 0.04, largo),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, 0.25)
end

local function numeroDano(base: BasePart, dano: number, propio: boolean, letal: boolean, color: Color3?)
	local bb = Instance.new("BillboardGui")
	bb.Name = "NumeroDano"
	bb.AlwaysOnTop = true
	bb.Size = UDim2.fromOffset(if propio then 110 else 80, if propio then 46 else 34)
	bb.StudsOffset = Vector3.new((math.random() - 0.5) * 1.2, 1.2, 0)
	bb.LightInfluence = 0
	bb.MaxDistance = 120
	bb.Adornee = base
	bb.Parent = base

	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.Text = (if letal then "!" else "") .. tostring(math.floor(dano + 0.5))
	t.TextColor3 = color or (if letal then Color3.fromRGB(255, 90, 70) elseif propio then Color3.fromRGB(255, 214, 90) else Color3.fromRGB(235, 235, 235))
	t.TextStrokeTransparency = 0.2
	t.TextStrokeColor3 = Color3.fromRGB(40, 20, 10)
	t.Parent = bb

	local escala = Instance.new("UIScale")
	escala.Scale = 1.6
	escala.Parent = t

	TweenService:Create(escala, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(bb, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffset = bb.StudsOffset + Vector3.new(0, 2.6, 0),
	}):Play()
	task.delay(0.45, function()
		if t.Parent then
			TweenService:Create(t, TweenInfo.new(0.45), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

local function sonido(base: BasePart, id: string, volumen: number, tono: number)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volumen
	s.PlaybackSpeed = tono
	s.RollOffMaxDistance = 90
	s.Parent = base
	s:Play()
end

--------------------------------------------------------------------------------
-- Estrellas de aturdimiento (orbitan sobre la cabeza durante el aturdimiento)
--------------------------------------------------------------------------------

type Aturdido = { modelo: Model, estrellas: { BasePart }, hasta: number, fase: number }
local aturdidos: { [Model]: Aturdido } = {}

local function quitarAturdido(modelo: Model)
	local a = aturdidos[modelo]
	if a then
		for _, s in ipairs(a.estrellas) do
			s:Destroy()
		end
		aturdidos[modelo] = nil
	end
end

local function mostrarAturdido(modelo: Model, duracion: number)
	quitarAturdido(modelo)
	local estrellas: { BasePart } = {}
	for i = 1, 3 do
		local s = Instance.new("Part")
		s.Name = "EstrellaAturdido"
		s.Shape = Enum.PartType.Ball
		s.Anchored = true
		s.CanCollide = false
		s.CanQuery = false
		s.CanTouch = false
		s.CastShadow = false
		s.Material = Enum.Material.Neon
		s.Color = if i == 2 then Color3.fromRGB(255, 255, 210) else Color3.fromRGB(255, 214, 70)
		s.Size = Vector3.new(0.32, 0.32, 0.32)
		s.Parent = contenedor()
		table.insert(estrellas, s)
	end
	aturdidos[modelo] = { modelo = modelo, estrellas = estrellas, hasta = os.clock() + duracion, fase = math.random() * 6 }
end

RunService.RenderStepped:Connect(function(dt: number)
	local ahora = os.clock()
	for modelo, a in pairs(aturdidos) do
		if not modelo.Parent or ahora >= a.hasta or modelo:GetAttribute("Muerto") == true then
			quitarAturdido(modelo)
		else
			a.fase += dt * 6
			local cf, tam = modelo:GetBoundingBox()
			local centro = cf.Position + Vector3.new(0, tam.Y / 2 + 0.5, 0)
			local radio = math.clamp(math.max(tam.X, tam.Z) * 0.28, 0.6, 1.6)
			for i, s in ipairs(a.estrellas) do
				local ang = a.fase + (i - 1) * (math.pi * 2 / 3)
				s.Position = centro + Vector3.new(math.cos(ang) * radio, math.sin(a.fase * 1.5 + i) * 0.15, math.sin(ang) * radio)
			end
		end
	end
end)

--------------------------------------------------------------------------------
-- Reacciones
--------------------------------------------------------------------------------

local function tipoDe(modelo: Model): string
	local t = modelo:GetAttribute("TipoEnemigo")
	if type(t) == "string" then
		return t
	end
	return ConfigEnemigos.tipoDeModelo(modelo) or ""
end

-- Golpe seco de la Maza con pinchos: onda de choque corta, polvo y lascas, sonido grave y contundente (dos
-- capas) y, para quien golpea, una sacudida de camara breve. Se suma a los efectos normales del golpe.
local SONIDO_GOLPE_SECO = "rbxassetid://9118612665" -- "Rock Impact 7" muy grave
local function golpeSecoMaza(modelo: Model, punto: Vector3, direccion: Vector3, propio: boolean)
	local anillo = Instance.new("Part")
	anillo.Name = "OndaMazazo"
	anillo.Shape = Enum.PartType.Cylinder
	anillo.Anchored = true
	anillo.CanCollide = false
	anillo.CanQuery = false
	anillo.CanTouch = false
	anillo.CastShadow = false
	anillo.Material = Enum.Material.Neon
	anillo.Color = Color3.fromRGB(255, 236, 200)
	anillo.Transparency = 0.35
	anillo.Size = Vector3.new(0.1, 0.8, 0.8)
	-- disco perpendicular a la direccion del golpe
	anillo.CFrame = CFrame.lookAt(punto, punto + direccion) * CFrame.Angles(0, math.pi / 2, 0)
	anillo.Parent = contenedor()
	TweenService:Create(anillo, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.05, 7, 7),
		Transparency = 1,
	}):Play()
	Debris:AddItem(anillo, 0.3)

	local base = soporte(punto, 1.6)
	base.CFrame = CFrame.lookAt(punto, punto + direccion) * CFrame.Angles(-math.pi / 2, 0, 0)
	local polvo = emisor(base, {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(150, 140, 128), Color3.fromRGB(90, 84, 78)),
		LightInfluence = 0.8,
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(5, 11),
		SpreadAngle = Vector2.new(70, 70),
		Drag = 4,
		Rotation = NumberRange.new(0, 360),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 2) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) }),
	})
	polvo:Emit(12)
	sonido(base, SONIDO_GOLPE_SECO, if propio then 0.95 else 0.6, 0.55 + math.random() * 0.06)
	sonido(base, SONIDO_IMPACTO, if propio then 0.5 else 0.3, 0.5)

	if propio then
		local char = jugador.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			task.spawn(function()
				local t0 = os.clock()
				while os.clock() - t0 < 0.18 do
					local a = 0.35 * (1 - (os.clock() - t0) / 0.18)
					hum.CameraOffset = Vector3.new((math.random() - 0.5) * 2 * a, (math.random() - 0.5) * 2 * a, 0)
					RunService.RenderStepped:Wait()
				end
				hum.CameraOffset = Vector3.zero
			end)
		end
	end
end

-- (2026-12-09) Flecha clavada en el suelo o en una pared: polvo pequeno y golpe seco de madera
local function alFlechaClavada(punto: Vector3, direccion: Vector3)
	local base = soporte(punto, 1.2)
	base.CFrame = CFrame.lookAt(punto, punto - direccion) * CFrame.Angles(-math.pi / 2, 0, 0)
	local polvo = emisor(base, {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(150, 138, 120), Color3.fromRGB(100, 92, 82)),
		LightInfluence = 0.8,
		Lifetime = NumberRange.new(0.3, 0.6),
		Speed = NumberRange.new(2, 5),
		SpreadAngle = Vector2.new(40, 40),
		Drag = 4,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0.9) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) }),
	})
	polvo:Emit(6)
	sonido(base, SONIDO_IMPACTO, 0.25, 1.6 + math.random() * 0.2)
end

local function alGolpe(
	modelo: Model,
	punto: Vector3,
	direccion: Vector3,
	dano: number,
	letal: boolean,
	propio: boolean,
	maza: boolean?,
	magia: boolean?,
	hacha: boolean?,
	flecha: boolean?,
	espectral: boolean? -- (2026-12-23) Guadana Espectral: tajo grande y morado
)
	-- La maza sacude el cuerpo del enemigo mucho mas que la espada (el hacha algo mas; la flecha, poco)
	AnimadorEnemigos.reaccionar(
		modelo,
		direccion,
		if maza then (if letal then 2.2 else 1.8) elseif hacha then (if letal then 1.8 else 1.35) elseif flecha then (if letal then 1.3 else 0.7) elseif letal then 1.5 else 1
	)
	-- El rayo del baculo deja un destello morado (el tajo luminoso y el sonido los pone el propio rayo)
	destellar(modelo, if magia or espectral then Color3.fromRGB(205, 130, 255) else Color3.fromRGB(255, 255, 255), if maza or magia or hacha then 0.3 else 0.22)
	if maza then
		golpeSecoMaza(modelo, punto, direccion, propio)
	elseif not magia and not flecha then
		tajoLuminoso(punto, direccion, letal or hacha == true)
	end
	if hacha then
		-- (2026-12-09) Hachazo: el tajo luminoso grande y un golpe seco mas agudo que el de la maza
		local golpeHacha = soporte(punto, 1.2)
		sonido(golpeHacha, SONIDO_GOLPE_SECO, if propio then 0.55 else 0.35, 0.95 + math.random() * 0.1)
	elseif flecha then
		-- (2026-12-09) Flecha: impacto seco y corto
		local golpeFlecha = soporte(punto, 1.2)
		sonido(golpeFlecha, SONIDO_IMPACTO, if propio then 0.5 else 0.3, 1.35 + math.random() * 0.15)
	end

	local base = soporte(punto, 1.4)
	local colores = COLOR_FRAGMENTOS[tipoDe(modelo)] or COLOR_FRAGMENTOS_DEFECTO
	local chispas = emisor(base, {
		Color = if magia or espectral
			then ColorSequence.new(Color3.fromRGB(245, 220, 255), Color3.fromRGB(186, 96, 255))
			else ColorSequence.new(Color3.fromRGB(255, 250, 220), Color3.fromRGB(255, 190, 90)),
		LightEmission = 1,
		Lifetime = NumberRange.new(0.12, 0.25),
		Speed = NumberRange.new(14, 26),
		SpreadAngle = Vector2.new(55, 55),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new(0, 1),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(-1.2),
		Drag = 4,
	})
	local fragmentos = emisor(base, {
		Color = ColorSequence.new(colores[1], colores[2]),
		LightEmission = 0,
		Lifetime = NumberRange.new(0.35, 0.6),
		Speed = NumberRange.new(6, 13),
		SpreadAngle = Vector2.new(70, 70),
		Acceleration = Vector3.new(0, -45, 0),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0.08) }),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-300, 300),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.8, 0.2), NumberSequenceKeypoint.new(1, 1) }),
	})
	-- Las particulas salen en la direccion del golpe (eje Y del soporte = direccion)
	base.CFrame = CFrame.lookAt(punto, punto + direccion) * CFrame.Angles(-math.pi / 2, 0, 0)
	chispas:Emit(if letal then 26 else 16)
	fragmentos:Emit(if letal then 20 else 10)

	numeroDano(base, dano, propio, letal)
	if not maza and not magia and not flecha then
		sonido(base, SONIDO_IMPACTO, if propio then 0.7 else 0.45, 0.9 + math.random() * 0.2)
	end
end

--------------------------------------------------------------------------------
-- Rayos del Baculo de Amatista (SistemaCombate -> { tipo = "rayo", lanzador, atacante, origen, punto, impacto,
-- objetivo }). El rayo CAE DEL CIELO (o del techo, dentro de una cueva) sobre `punto`:
--   * pulso de luz en el cristal del baculo (esfera y aro que se abren y se apagan, sin salir disparados);
--   * rayo principal quebrado en tres capas Neon (halo, cuerpo y nucleo) con ramas, y un segundo destello con
--     otra forma 0.07 s despues;
--   * 2-3 rayos secundarios de otros colores (azul electrico, magenta, indigo) que caen en el mismo sitio;
--   * nube que se ilumina arriba, destello y onda en el impacto, chispas, luces y trueno.
-- Todo es local a cada cliente y se desvanece en ~DURACION_RAYO.
--------------------------------------------------------------------------------

type Colores = { halo: Color3, cuerpo: Color3, nucleo: Color3 }
local PALETA_RAYO: { Colores } = {
	{ halo = Color3.fromRGB(226, 70, 255), cuerpo = Color3.fromRGB(186, 96, 255), nucleo = Color3.fromRGB(246, 226, 255) }, -- violeta
	{ halo = Color3.fromRGB(80, 130, 255), cuerpo = Color3.fromRGB(140, 190, 255), nucleo = Color3.fromRGB(235, 245, 255) }, -- azul electrico
	{ halo = Color3.fromRGB(255, 60, 190), cuerpo = Color3.fromRGB(255, 130, 220), nucleo = Color3.fromRGB(255, 235, 250) }, -- magenta
	{ halo = Color3.fromRGB(140, 60, 255), cuerpo = Color3.fromRGB(120, 100, 255), nucleo = Color3.fromRGB(225, 215, 255) }, -- indigo
}
local DURACION_RAYO = 0.26
local ALTURA_CIELO = 46 -- studs sobre el impacto de donde cae el rayo (menos si hay techo)
local SONIDO_RAYO = "rbxasset://sounds/electronicpingshort.wav" -- grave: zumbido magico
local SONIDO_CHISPAZO = "rbxassetid://9114446277" -- "Fire Whoosh 6 (SFX)" agudo: chasquido del rayo
local TEXTURA_NUBE = "rbxasset://textures/particles/smoke_main.dds"

local function segmentoRayo(a: Vector3, b: Vector3, grosor: number, color: Color3, transparencia: number, duracion: number)
	local largo = (b - a).Magnitude
	if largo < 0.05 then
		return
	end
	local p = Instance.new("Part")
	p.Name = "SegmentoRayo"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = transparencia
	p.Size = Vector3.new(grosor, grosor, largo + grosor * 0.5) -- un poco de solape para que no se vean juntas
	p.CFrame = CFrame.lookAt((a + b) / 2, b)
	p.Parent = contenedor()
	TweenService:Create(p, TweenInfo.new(duracion, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Transparency = 1,
		Size = Vector3.new(grosor * 0.3, grosor * 0.3, p.Size.Z),
	}):Play()
	Debris:AddItem(p, duracion + 0.05)
end

-- Puntos de una linea quebrada de `a` a `b`: extremos fijos y desvio aleatorio perpendicular (mayor en el centro)
local function quebrar(a: Vector3, b: Vector3, tramos: number, desvio: number): { Vector3 }
	local dir = b - a
	local u = dir.Unit
	local lado = u:Cross(Vector3.yAxis)
	if lado.Magnitude < 0.1 then
		lado = u:Cross(Vector3.xAxis)
	end
	lado = lado.Unit
	local arriba = lado:Cross(u).Unit
	local puntos: { Vector3 } = { a }
	for i = 1, tramos - 1 do
		local t = i / tramos
		local d = desvio * math.sin(t * math.pi)
		local desplazamiento = lado * (math.random() * 2 - 1) * d + arriba * (math.random() * 2 - 1) * d
		table.insert(puntos, a + dir * t + desplazamiento)
	end
	table.insert(puntos, b)
	return puntos
end

local function dibujarQuebrado(puntos: { Vector3 }, grosor: number, color: Color3, transparencia: number, duracion: number)
	for i = 1, #puntos - 1 do
		segmentoRayo(puntos[i], puntos[i + 1], grosor, color, transparencia, duracion)
	end
end

-- Un rayo completo de `desde` a `hasta` (tres capas y ramas). `escala` = grosor relativo.
local function dibujarRayo(desde: Vector3, hasta: Vector3, escala: number, colores: Colores, duracion: number)
	local delta = hasta - desde
	local largo = delta.Magnitude
	if largo < 0.3 then
		return
	end
	local tramos = math.clamp(math.floor(largo / 3.4), 5, 18)
	local desvio = math.min(2.4, 0.4 + largo * 0.045) * (0.7 + 0.3 * escala)
	local puntos = quebrar(desde, hasta, tramos, desvio)
	dibujarQuebrado(puntos, 0.6 * escala, colores.halo, 0.55, duracion) -- halo
	dibujarQuebrado(puntos, 0.28 * escala, colores.cuerpo, 0.05, duracion) -- cuerpo
	dibujarQuebrado(puntos, 0.11 * escala, colores.nucleo, 0, duracion) -- nucleo
	-- Ramas que se abren hacia abajo y a los lados
	local u = delta.Unit
	for _ = 1, math.random(2, 4) do
		local base = puntos[math.random(2, #puntos - 1)]
		local azar = Vector3.new(math.random() - 0.5, (math.random() - 0.5) * 0.6, math.random() - 0.5) * 2.2
		local fin = base + (u + azar).Unit * (2 + math.random() * 4) * (0.6 + 0.4 * escala)
		dibujarQuebrado(quebrar(base, fin, 3, 0.5), 0.12 * escala, colores.cuerpo, 0.2, duracion)
	end
end

local function luzTemporal(padre: BasePart, color: Color3, brillo: number, alcance: number, duracion: number)
	local luz = Instance.new("PointLight")
	luz.Color = color
	luz.Brightness = brillo
	luz.Range = alcance
	luz.Shadows = false
	luz.Parent = padre
	TweenService:Create(luz, TweenInfo.new(duracion, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Brightness = 0 }):Play()
end

local function chispasMagicas(base: BasePart, colores: Colores, cantidad: number, velocidad: number)
	emisor(base, {
		Color = ColorSequence.new(colores.nucleo, colores.cuerpo),
		LightEmission = 1,
		LightInfluence = 0,
		Lifetime = NumberRange.new(0.2, 0.45),
		Speed = NumberRange.new(velocidad * 0.5, velocidad),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -25, 0),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new(0, 1),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(-1),
		Drag = 4,
	}):Emit(cantidad)
end

-- Punto del cielo (o del techo) del que cae el rayo sobre `punto`
local function origenCielo(punto: Vector3, excluir: { Instance }): Vector3
	local arriba = Vector3.new((math.random() * 2 - 1) * 5, ALTURA_CIELO, (math.random() * 2 - 1) * 5)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluir
	params.IgnoreWater = true
	local salida = punto + Vector3.new(0, 1, 0)
	local techo = Workspace:Raycast(salida, arriba, params)
	if techo and (techo.Position - salida).Magnitude > 6 then
		return techo.Position - arriba.Unit * 0.4
	elseif techo then
		return salida + arriba.Unit * 6
	end
	return salida + arriba
end

-- Destello esferico y onda en el suelo del impacto
local function estallido(punto: Vector3, colores: Colores, fuerte: boolean)
	local bola = Instance.new("Part")
	bola.Name = "EstallidoRayo"
	bola.Shape = Enum.PartType.Ball
	bola.Anchored, bola.CanCollide, bola.CanQuery, bola.CanTouch, bola.CastShadow = true, false, false, false, false
	bola.Material = Enum.Material.Neon
	bola.Color = colores.nucleo
	bola.Transparency = 0.15
	bola.Size = Vector3.new(1, 1, 1)
	bola.CFrame = CFrame.new(punto)
	bola.Parent = contenedor()
	local radio = if fuerte then 6 else 4
	TweenService:Create(bola, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(radio, radio, radio),
		Transparency = 1,
		Color = colores.cuerpo,
	}):Play()
	Debris:AddItem(bola, 0.3)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excluir: { Instance } = { contenedor() }
	for _, j in ipairs(Players:GetPlayers()) do
		if j.Character then
			table.insert(excluir, j.Character)
		end
	end
	params.FilterDescendantsInstances = excluir
	local suelo = Workspace:Raycast(punto + Vector3.new(0, 2, 0), Vector3.new(0, -12, 0), params)
	if suelo then
		local onda = Instance.new("Part")
		onda.Name = "OndaRayo"
		onda.Shape = Enum.PartType.Cylinder
		onda.Anchored, onda.CanCollide, onda.CanQuery, onda.CanTouch, onda.CastShadow = true, false, false, false, false
		onda.Material = Enum.Material.Neon
		onda.Color = colores.halo
		onda.Transparency = 0.2
		onda.Size = Vector3.new(0.15, 1, 1)
		-- El eje del cilindro (X) en vertical: disco plano sobre el suelo
		onda.CFrame = CFrame.new(suelo.Position + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		onda.Parent = contenedor()
		local diametro = if fuerte then 16 else 10
		TweenService:Create(onda, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.05, diametro, diametro),
			Transparency = 1,
		}):Play()
		Debris:AddItem(onda, 0.4)
	end
end

-- Nube que se ilumina donde nace el rayo
local function nubeCielo(desde: Vector3, colores: Colores)
	local base = soporte(desde, 1.6)
	luzTemporal(base, colores.cuerpo, 5, 30, DURACION_RAYO + 0.15)
	emisor(base, {
		Texture = TEXTURA_NUBE,
		Color = ColorSequence.new(colores.halo, Color3.fromRGB(60, 40, 90)),
		LightEmission = 0.6,
		Lifetime = NumberRange.new(0.6, 1.0),
		Speed = NumberRange.new(2, 6),
		SpreadAngle = Vector2.new(180, 25),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 7) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) }),
		Rotation = NumberRange.new(0, 360),
	}):Emit(8)
end

-- Pulso de luz en el cristal del baculo al soltar el rayo (queda en la punta: no sale disparado)
local function pulsoCristal(punta: Vector3, colores: Colores)
	local orbe = Instance.new("Part")
	orbe.Name = "PulsoCristal"
	orbe.Shape = Enum.PartType.Ball
	orbe.Anchored, orbe.CanCollide, orbe.CanQuery, orbe.CanTouch, orbe.CastShadow = true, false, false, false, false
	orbe.Material = Enum.Material.Neon
	orbe.Color = colores.nucleo
	orbe.Transparency = 0.1
	orbe.Size = Vector3.new(0.4, 0.4, 0.4)
	orbe.CFrame = CFrame.new(punta)
	orbe.Parent = contenedor()
	TweenService:Create(orbe, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(1.6, 1.6, 1.6),
		Transparency = 1,
		Color = colores.cuerpo,
	}):Play()
	Debris:AddItem(orbe, 0.26)

	-- Aro de luz alrededor de la punta, mirando a la camara
	local camara = Workspace.CurrentCamera
	local aro = Instance.new("Part")
	aro.Name = "AroCristal"
	aro.Shape = Enum.PartType.Cylinder
	aro.Anchored, aro.CanCollide, aro.CanQuery, aro.CanTouch, aro.CastShadow = true, false, false, false, false
	aro.Material = Enum.Material.Neon
	aro.Color = colores.halo
	aro.Transparency = 0.35
	aro.Size = Vector3.new(0.05, 0.6, 0.6)
	-- El eje del cilindro (X) apunta a la camara: se ve como un disco que se abre
	local haciaCamara = if camara then (camara.CFrame.Position - punta) else Vector3.new(0, 0, 1)
	aro.CFrame = CFrame.lookAt(punta, punta + haciaCamara) * CFrame.Angles(0, math.pi / 2, 0)
	aro.Parent = contenedor()
	TweenService:Create(aro, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.02, 3.2, 3.2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(aro, 0.34)
end

local function rayosDelCielo(punto: Vector3, punta: Vector3?, impacto: boolean, propio: boolean, excluir: { Instance })
	local principal = PALETA_RAYO[1]
	local desde = origenCielo(punto, excluir)

	-- Pulso del cristal: el baculo brilla en la punta (esfera que se hincha y se apaga y un aro que se expande),
	-- sin nada que salga disparado
	if punta then
		pulsoCristal(punta, principal)
		local boca = soporte(punta, 0.8)
		luzTemporal(boca, principal.cuerpo, 4, 10, 0.3)
		sonido(boca, SONIDO_RAYO, if propio then 0.5 else 0.35, 0.55 + math.random() * 0.08)
	end

	-- Rayo principal y segundo destello con otra forma
	nubeCielo(desde, principal)
	dibujarRayo(desde, punto, 1, principal, DURACION_RAYO)
	task.delay(0.07, function()
		dibujarRayo(desde, punto, 0.7, principal, DURACION_RAYO * 0.7)
	end)

	-- Rayos secundarios de colores: nacen del mismo trozo de cielo y caen todos en la misma zona del impacto
	for i = 1, if impacto then 3 else 2 do
		local colores = PALETA_RAYO[(i % (#PALETA_RAYO - 1)) + 2]
		local cerca = punto + Vector3.new((math.random() * 2 - 1) * 0.8, 0, (math.random() * 2 - 1) * 0.8)
		local arriba = desde + Vector3.new((math.random() * 2 - 1) * 2.5, (math.random() - 0.5) * 2, (math.random() * 2 - 1) * 2.5)
		task.delay(0.03 + i * 0.045, function()
			dibujarRayo(arriba, cerca, 0.45, colores, DURACION_RAYO * 0.8)
		end)
	end

	-- Impacto
	local fin = soporte(punto, 1.6)
	luzTemporal(fin, principal.cuerpo, if impacto then 7 else 4, if impacto then 20 else 12, DURACION_RAYO + 0.15)
	chispasMagicas(fin, principal, if impacto then 30 else 16, if impacto then 22 else 14)
	chispasMagicas(fin, PALETA_RAYO[2], if impacto then 14 else 6, 16)
	estallido(punto, principal, impacto)
	sonido(fin, SONIDO_CHISPAZO, if propio then 0.6 else 0.42, 1.2 + math.random() * 0.15)
	sonido(fin, SONIDO_GOLPE_SECO, if propio then 0.5 else 0.32, 0.45 + math.random() * 0.08) -- trueno sordo
end

local function alRayo(datos: { [string]: any })
	local punto = datos.punto
	if typeof(punto) ~= "Vector3" or not cerca(punto) then
		return
	end
	-- El rayo del cielo no choca con personajes ni con el enemigo alcanzado
	local excluir: { Instance } = { contenedor() }
	for _, j in ipairs(Players:GetPlayers()) do
		if j.Character then
			table.insert(excluir, j.Character)
		end
	end
	local objetivo = datos.objetivo
	if typeof(objetivo) == "Instance" and objetivo:IsA("Model") then
		table.insert(excluir, objetivo)
	end
	-- Punta visible del baculo en este cliente (para la chispa que llama al rayo)
	local punta: Vector3? = nil
	local lanzador = datos.lanzador
	if typeof(lanzador) == "Instance" and lanzador:IsA("Model") then
		local tool = lanzador:FindFirstChild("BaculoAmatista")
		local att = tool and tool:FindFirstChild("PuntaMagia", true)
		if att and att:IsA("Attachment") then
			punta = att.WorldPosition
		end
	end
	if not punta and typeof(datos.origen) == "Vector3" then
		punta = datos.origen
	end
	rayosDelCielo(punto, punta, datos.impacto == true, datos.atacante == jugador.UserId, excluir)
end

-- (2026-12-07) Golpe al escudo alzado de un enemigo (Esqueleto Guerrero en guardia): apenas se mueve, chispas
-- blancas y naranjas en el escudo y un "clang" metalico; el numero de dano (pequeno) sigue saliendo.
local SONIDO_ESCUDO_ENEMIGO = "rbxassetid://9119072660" -- "Shield Clang As Hit Metal Sword" (ProSoundEffects)
local function alGolpeEscudo(modelo: Model, punto: Vector3, direccion: Vector3, dano: number, propio: boolean)
	AnimadorEnemigos.reaccionar(modelo, direccion, 0.35)
	local base = soporte(punto, 1.2)
	base.CFrame = CFrame.lookAt(punto, punto - direccion) * CFrame.Angles(-math.pi / 2, 0, 0)
	local chispas = emisor(base, {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 240), Color3.fromRGB(255, 160, 60)),
		LightEmission = 1,
		Lifetime = NumberRange.new(0.15, 0.35),
		Speed = NumberRange.new(16, 30),
		SpreadAngle = Vector2.new(70, 70),
		Acceleration = Vector3.new(0, -40, 0),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new(0, 1),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(-1.2),
		Drag = 3,
	})
	chispas:Emit(24)
	local luz = Instance.new("PointLight")
	luz.Color = Color3.fromRGB(255, 210, 140)
	luz.Brightness = 3
	luz.Range = 8
	luz.Shadows = false
	luz.Parent = base
	task.delay(0.12, function()
		luz:Destroy()
	end)
	numeroDano(base, dano, propio, false)
	sonido(base, SONIDO_ESCUDO_ENEMIGO, if propio then 0.8 else 0.5, 0.92 + math.random() * 0.16)
end

local function alBloqueado(modelo: Model, punto: Vector3, direccion: Vector3, duracion: number)
	AnimadorEnemigos.reaccionar(modelo, direccion, 1.9, duracion)
	destellar(modelo, Color3.fromRGB(255, 220, 120), 0.35)
	mostrarAturdido(modelo, duracion)

	local base = soporte(punto, 1.2)
	base.CFrame = CFrame.lookAt(punto, punto + direccion) * CFrame.Angles(-math.pi / 2, 0, 0)
	local chispas = emisor(base, {
		Color = ColorSequence.new(Color3.fromRGB(255, 240, 170), Color3.fromRGB(255, 140, 50)),
		LightEmission = 1,
		Lifetime = NumberRange.new(0.2, 0.4),
		Speed = NumberRange.new(12, 24),
		SpreadAngle = Vector2.new(80, 80),
		Acceleration = Vector3.new(0, -30, 0),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new(0, 1),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(-1),
	})
	chispas:Emit(22)
end

-- Colores de la onda en area segun el enemigo: anillo, chispa clara, chispa oscura, polvo claro, polvo oscuro
type ColoresOnda = { anillo: Color3, chispa1: Color3, chispa2: Color3, polvo1: Color3, polvo2: Color3 }
local ONDA_BRASAS: ColoresOnda = {
	anillo = Color3.fromRGB(255, 120, 40),
	chispa1 = Color3.fromRGB(255, 220, 120),
	chispa2 = Color3.fromRGB(255, 90, 30),
	polvo1 = Color3.fromRGB(60, 56, 56),
	polvo2 = Color3.fromRGB(30, 28, 30),
}
local ONDA_AMATISTA: ColoresOnda = {
	anillo = Color3.fromRGB(176, 96, 255),
	chispa1 = Color3.fromRGB(236, 214, 255),
	chispa2 = Color3.fromRGB(140, 60, 220),
	polvo1 = Color3.fromRGB(120, 86, 150),
	polvo2 = Color3.fromRGB(60, 40, 80),
}
-- (2026-12-22) Hechizo blanco del Duende Chaman (estilo "blanco")
local ONDA_BLANCA: ColoresOnda = {
	anillo = Color3.fromRGB(240, 248, 255),
	chispa1 = Color3.fromRGB(255, 255, 255),
	chispa2 = Color3.fromRGB(190, 222, 255),
	polvo1 = Color3.fromRGB(232, 238, 246),
	polvo2 = Color3.fromRGB(176, 190, 208),
}
local COLORES_ONDA: { [string]: ColoresOnda } = {
	GuardianAmatista = ONDA_AMATISTA,
	EspirituAmatista = ONDA_AMATISTA, -- estallido del orbe magico
}

-- Pisoton igneo (Golem de Carbon) / pulso de amatista (Espiritu Amatista): anillo que se expande por el
-- suelo hasta 'radio', polvo y chispas. Solo visual (el dano lo decide IAEnemigos).
local function alOnda(punto: Vector3, radio: number, colores: ColoresOnda)
	local anillo = Instance.new("Part")
	anillo.Name = "OndaPisoton"
	anillo.Shape = Enum.PartType.Cylinder
	anillo.Anchored = true
	anillo.CanCollide = false
	anillo.CanQuery = false
	anillo.CanTouch = false
	anillo.CastShadow = false
	anillo.Material = Enum.Material.Neon
	anillo.Color = colores.anillo
	anillo.Transparency = 0.15
	anillo.Size = Vector3.new(0.25, 1, 1)
	-- el eje del cilindro (X) en vertical: disco plano sobre el suelo
	anillo.CFrame = CFrame.new(punto + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	anillo.Parent = contenedor()
	local tween = TweenService:Create(anillo, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.12, radio * 2, radio * 2),
		Transparency = 1,
	})
	tween:Play()
	Debris:AddItem(anillo, 0.6)

	local base = soporte(punto + Vector3.new(0, 0.4, 0), 2.5)
	local brasas = emisor(base, {
		Color = ColorSequence.new(colores.chispa1, colores.chispa2),
		LightEmission = 1,
		Lifetime = NumberRange.new(0.5, 1.1),
		Speed = NumberRange.new(10, 22),
		SpreadAngle = Vector2.new(75, 75),
		Acceleration = Vector3.new(0, -30, 0),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new(0, 1),
	})
	local polvo = emisor(base, {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(colores.polvo1, colores.polvo2),
		LightInfluence = 0.7,
		Lifetime = NumberRange.new(1.0, 1.8),
		Speed = NumberRange.new(6, 12),
		SpreadAngle = Vector2.new(85, 20),
		Drag = 3,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-60, 60),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
	})
	brasas:Emit(40)
	polvo:Emit(18)
end

-- Conjuro (Espiritu Amatista): un orbe de amatista se carga en el punto de magia durante 'duracion'
-- (crece, gira y absorbe chispas hacia dentro) y el modelo destella en violeta. Justo al terminar, el
-- servidor lanza el orbe real (IAEnemigos.lanzarProyectil). Solo visual.
-- (2026-12-22) estilo "blanco" (Duende Chaman): en blanco; y si el modelo tiene PuntoMagia, el orbe sigue a la punta del
-- baston mientras lo alza.
local function alConjuro(modelo: Model, punto: Vector3, duracion: number, blanco: boolean)
	local medio = if blanco then Color3.fromRGB(214, 234, 255) else Color3.fromRGB(176, 96, 255)
	local claro = if blanco then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(240, 214, 255)
	local magia = modelo:FindFirstChild("PuntoMagia", true)
	if not blanco then
		destellar(modelo, Color3.fromRGB(190, 110, 255), duracion)
	end
	local orbe = Instance.new("Part")
	orbe.Name = "ConjuroAmatista"
	orbe.Shape = Enum.PartType.Ball
	orbe.Anchored = true
	orbe.CanCollide = false
	orbe.CanQuery = false
	orbe.CanTouch = false
	orbe.CastShadow = false
	orbe.Material = Enum.Material.Neon
	orbe.Color = if blanco then claro else Color3.fromRGB(214, 150, 255)
	orbe.Transparency = 0.2
	orbe.Size = Vector3.one * 0.2
	orbe.CFrame = CFrame.new(punto)
	local luz = Instance.new("PointLight")
	luz.Color = medio
	luz.Brightness = 0
	luz.Range = 14
	luz.Shadows = false
	luz.Parent = orbe
	local halo = Instance.new("Part")
	halo.Name = "HaloConjuro"
	halo.Shape = Enum.PartType.Ball
	halo.Anchored = true
	halo.CanCollide = false
	halo.CanQuery = false
	halo.CanTouch = false
	halo.CastShadow = false
	halo.Material = Enum.Material.ForceField
	halo.Color = medio
	halo.Size = Vector3.one * 0.4
	halo.CFrame = CFrame.new(punto)
	halo.Parent = contenedor()
	orbe.Parent = contenedor()

	-- chispas que convergen hacia el orbe: nacen en la superficie de una esfera invisible de 3.5 studs
	-- alrededor del punto y viajan hacia dentro (velocidad negativa con ShapeInOut = Outward)
	local absorber = Instance.new("ParticleEmitter")
	absorber.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	absorber.Color = ColorSequence.new(claro, medio)
	absorber.LightEmission = 1
	absorber.Rate = 60
	absorber.Lifetime = NumberRange.new(0.35, 0.5)
	absorber.Speed = NumberRange.new(-9, -7) -- velocidad negativa: hacia el centro
	absorber.SpreadAngle = Vector2.new(180, 180)
	absorber.Shape = Enum.ParticleEmitterShape.Sphere
	absorber.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	absorber.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	absorber.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0.05) })
	absorber.Transparency = NumberSequence.new(0.1, 0.6)
	local esfera = Instance.new("Part")
	esfera.Name = "FormaConjuro"
	esfera.Transparency = 1
	esfera.Anchored = true
	esfera.CanCollide = false
	esfera.CanQuery = false
	esfera.CanTouch = false
	esfera.Size = Vector3.one * 3.5
	esfera.CFrame = CFrame.new(punto)
	esfera.Parent = contenedor()
	absorber.Parent = esfera

	local info = TweenInfo.new(math.max(0.1, duracion), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(orbe, info, { Size = Vector3.one * 1.4 }):Play()
	TweenService:Create(halo, info, { Size = Vector3.one * 2.6 }):Play()
	TweenService:Create(luz, info, { Brightness = 4 }):Play()
	local inicio = os.clock()
	local conexion: RBXScriptConnection
	conexion = RunService.RenderStepped:Connect(function()
		local t = os.clock() - inicio
		if t >= duracion or not orbe.Parent then
			conexion:Disconnect()
			orbe:Destroy()
			halo:Destroy()
			esfera:Destroy()
			return
		end
		if magia and magia:IsA("Attachment") and magia.Parent then
			punto = magia.WorldPosition
			orbe.CFrame = CFrame.new(punto)
			esfera.CFrame = CFrame.new(punto)
		end
		halo.CFrame = CFrame.new(punto) * CFrame.Angles(t * 3, t * 5, 0)
	end)
end

--------------------------------------------------------------------------------
-- (2026-12-12) Muneco de prueba del Cazador (SistemaCombate -> { tipo = "golpe", muneco = true, modelo, direccion,
-- punto, dano, atacante, arma, golpes, total, maximo, dps }). Nunca muere: solo reacciona.
--   * Balanceo procedural: muelles amortiguados sobre los Motor6D del modelo (JuntaPoste: el poste y el saco se
--     inclinan hacia donde empuja el golpe y se retuercen un poco; JuntaBrazos: el travesano se queda atras por
--     inercia y cabecea como un balancin; JuntaCabeza: la cabeza da un latigazo). Fuerza segun el arma
--     (ConfigEnemigos.MUNECO_PRUEBA.FUERZA_ARMA) y el dano. Mismo metodo que AnimadorEnemigos (C0 = base * giro).
--   * Paja y tela en vez de sangre: rafaga de briznas en la direccion del golpe, rebote hacia el atacante, polvo de
--     arpillera y los emisores del modelo (BriznasFaldon: paja que cae del faldon; BriznasPecho / PolvoPecho).
--   * Golpe sordo de saco (+ madera del poste con hacha y maza; la maza conserva su onda y su sacudida de camara).
--   * Numero de dano exacto, destello calido y estrellas cortas con maza y hacha (aturdimiento visual minimo).
--   * Para quien golpea: "¡GOLPE DE PRUEBA!".
--------------------------------------------------------------------------------

local MUNECO = ConfigEnemigos.MUNECO_PRUEBA
local SONIDO_GOLPE_SORDO = "rbxasset://sounds/action_jump_land.mp3" -- incluido en el cliente: golpe sordo de saco
local TEXTURA_BRIZNA = "rbxasset://textures/particles/SquareParticle.png" -- cuadrado solido; con Squash = brizna

local function rigidez(hz: number): number
	return (2 * math.pi * hz) ^ 2
end
local function amortiguacion(hz: number, zeta: number): number
	return 2 * zeta * 2 * math.pi * hz
end
local POSTE_K, POSTE_C = rigidez(1.5), amortiguacion(1.5, 0.16) -- poste flexible: ~1.5 oscilaciones/s
local GIRO_K, GIRO_C = rigidez(1.2), amortiguacion(1.2, 0.22)
local BRAZOS_K, BRAZOS_C = rigidez(2.3), amortiguacion(2.3, 0.12)
local CABEZA_K, CABEZA_C = rigidez(2.9), amortiguacion(2.9, 0.14)
local IMPULSO_POSTE = 1.0 -- rad/s por unidad de fuerza (espada ~6 grados, hacha ~11, maza ~17)
local INCLINACION_MAX = 0.36 -- rad (~21 grados): tope aunque se encadenen golpes
local REPOSO = 0.0015

type JuntaMuneco = { motor: Motor6D, base: CFrame }
type EstadoMuneco = {
	modelo: Model,
	juntas: { [string]: JuntaMuneco },
	incl: Vector2, -- giro del poste sobre (X, Z) locales del muneco
	vIncl: Vector2,
	giro: number, -- torsion sobre el eje del poste
	vGiro: number,
	brazos: Vector2, -- (cabeceo, balancin) del travesano
	vBrazos: Vector2,
	cabeza: Vector2,
	vCabeza: Vector2,
}
local estadosMuneco: { [Model]: EstadoMuneco } = {}
local munecosMoviendose: { [Model]: boolean } = {}

-- Motor6D de la articulacion `nombre` y su C0 de reposo (se guarda la primera vez: el servidor nunca lo cambia)
local function juntaMuneco(e: EstadoMuneco, nombre: string): JuntaMuneco?
	local j = e.juntas[nombre]
	if j and j.motor.Parent then
		return j
	end
	local motor = e.modelo:FindFirstChild(nombre, true)
	if not motor or not motor:IsA("Motor6D") then
		return nil
	end
	local nueva = { motor = motor, base = motor.C0 }
	e.juntas[nombre] = nueva
	return nueva
end

local function estadoMuneco(modelo: Model): EstadoMuneco
	local e = estadosMuneco[modelo]
	if e then
		return e
	end
	local nuevo: EstadoMuneco = {
		modelo = modelo,
		juntas = {},
		incl = Vector2.zero,
		vIncl = Vector2.zero,
		giro = 0,
		vGiro = 0,
		brazos = Vector2.zero,
		vBrazos = Vector2.zero,
		cabeza = Vector2.zero,
		vCabeza = Vector2.zero,
	}
	estadosMuneco[modelo] = nuevo
	modelo.Destroying:Connect(function()
		estadosMuneco[modelo] = nil
		munecosMoviendose[modelo] = nil
	end)
	return nuevo
end

local function signoAzar(): number
	return if math.random() < 0.5 then -1 else 1
end

-- Empujon en la direccion del golpe (mundo). La parte de arriba se va hacia `direccion`.
local function impulsarMuneco(e: EstadoMuneco, direccion: Vector3, fuerza: number)
	local local_ = e.modelo:GetPivot():VectorToObjectSpace(direccion)
	local plano = Vector2.new(local_.X, local_.Z)
	plano = if plano.Magnitude > 0.01 then plano.Unit else Vector2.new(0, 1)
	-- eje de giro = arriba x direccion = (dz, 0, -dx) en ejes locales
	local eje = Vector2.new(plano.Y, -plano.X)
	e.vIncl += eje * IMPULSO_POSTE * fuerza
	e.vGiro += (math.random() * 2 - 1) * 1.1 * fuerza
	e.vBrazos += Vector2.new(eje.X * 0.8, signoAzar() * (1.4 + math.random() * 0.8)) * fuerza
	e.vCabeza += eje * 2 * fuerza
	munecosMoviendose[e.modelo] = true
end

local function rotacionDe(v: Vector2): CFrame
	local angulo = v.Magnitude
	if angulo < 1e-5 then
		return CFrame.identity
	end
	return CFrame.fromAxisAngle(Vector3.new(v.X, 0, v.Y) / angulo, angulo)
end

local function pasoMuneco(e: EstadoMuneco, dt: number): boolean
	-- Poste (muelle principal)
	local accPoste = -e.incl * POSTE_K - e.vIncl * POSTE_C
	e.vIncl += accPoste * dt
	e.incl += e.vIncl * dt
	if e.incl.Magnitude > INCLINACION_MAX then
		e.incl = e.incl.Unit * INCLINACION_MAX
		e.vIncl *= 0.5
	end
	-- Torsion
	e.vGiro += (-e.giro * GIRO_K - e.vGiro * GIRO_C) * dt
	e.giro = math.clamp(e.giro + e.vGiro * dt, -0.3, 0.3)
	-- Brazos y cabeza: muelle propio + inercia (se quedan atras cuando el poste acelera)
	e.vBrazos += (-e.brazos * BRAZOS_K - e.vBrazos * BRAZOS_C - Vector2.new(accPoste.X, 0) * 0.45) * dt
	e.brazos += e.vBrazos * dt
	e.vCabeza += (-e.cabeza * CABEZA_K - e.vCabeza * CABEZA_C - accPoste * 0.6) * dt
	e.cabeza += e.vCabeza * dt
	if e.cabeza.Magnitude > 0.5 then
		e.cabeza = e.cabeza.Unit * 0.5
	end

	local quieto = e.incl.Magnitude < REPOSO and e.vIncl.Magnitude < REPOSO * 4
		and math.abs(e.giro) < REPOSO and math.abs(e.vGiro) < REPOSO * 4
		and e.brazos.Magnitude < REPOSO and e.vBrazos.Magnitude < REPOSO * 4
		and e.cabeza.Magnitude < REPOSO and e.vCabeza.Magnitude < REPOSO * 4
	if quieto then
		e.incl, e.vIncl, e.giro, e.vGiro = Vector2.zero, Vector2.zero, 0, 0
		e.brazos, e.vBrazos, e.cabeza, e.vCabeza = Vector2.zero, Vector2.zero, Vector2.zero, Vector2.zero
	end

	local poste = juntaMuneco(e, "JuntaPoste")
	if poste then
		poste.motor.C0 = poste.base * CFrame.Angles(0, e.giro, 0) * rotacionDe(e.incl)
	end
	local brazos = juntaMuneco(e, "JuntaBrazos")
	if brazos then
		brazos.motor.C0 = brazos.base * CFrame.Angles(e.brazos.X, 0, e.brazos.Y)
	end
	local cabeza = juntaMuneco(e, "JuntaCabeza")
	if cabeza then
		cabeza.motor.C0 = cabeza.base * rotacionDe(e.cabeza)
	end
	return not quieto
end

RunService.RenderStepped:Connect(function(dt: number)
	if next(munecosMoviendose) == nil then
		return
	end
	-- Pasos de 1/60 s como maximo (muelles rigidos estables aunque baje el framerate)
	local total = math.min(dt, 0.1)
	local pasos = math.max(1, math.ceil(total * 60))
	local h = total / pasos
	for modelo in pairs(munecosMoviendose) do
		local e = estadosMuneco[modelo]
		if not e or not modelo.Parent then
			munecosMoviendose[modelo] = nil
		else
			local sigue = true
			for _ = 1, pasos do
				sigue = pasoMuneco(e, h)
			end
			if not sigue then
				munecosMoviendose[modelo] = nil
			end
		end
	end
end)

local function emitirDelMuneco(modelo: Model, nombre: string, cantidad: number)
	local e = modelo:FindFirstChild(nombre, true)
	if e and e:IsA("ParticleEmitter") and cantidad > 0 then
		e:Emit(cantidad)
	end
end

local function briznasPaja(padre: Instance, velocidad: NumberRange, color: ColorSequence?, squash: number?): ParticleEmitter
	return emisor(padre, {
		Texture = TEXTURA_BRIZNA,
		Color = color or ColorSequence.new(MUNECO.COLOR_PAJA, MUNECO.COLOR_PAJA_OSCURA),
		LightEmission = 0,
		LightInfluence = 1,
		Lifetime = NumberRange.new(0.7, 1.3),
		Speed = velocidad,
		SpreadAngle = Vector2.new(55, 55),
		Acceleration = Vector3.new(0, -30, 0),
		Drag = 3,
		Size = NumberSequence.new(0.22, 0.17),
		Squash = NumberSequence.new(squash or 2.4),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-360, 360),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.8, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
end

-- "¡GOLPE DE PRUEBA!" (solo para quien golpea; uno cada vez)
local mensajePrueba: BillboardGui? = nil
local function mostrarMensajePrueba(base: BasePart)
	if mensajePrueba then
		mensajePrueba:Destroy()
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "GolpeDePrueba"
	bb.AlwaysOnTop = true
	bb.Size = UDim2.fromOffset(190, 28)
	bb.StudsOffset = Vector3.new(0, 3.1, 0)
	bb.LightInfluence = 0
	bb.MaxDistance = 120
	bb.Adornee = base
	bb.Parent = base
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.Text = "¡GOLPE DE PRUEBA!"
	t.TextColor3 = Color3.fromRGB(255, 226, 130)
	t.TextStrokeTransparency = 0.2
	t.TextStrokeColor3 = Color3.fromRGB(60, 34, 10)
	t.Parent = bb
	local escala = Instance.new("UIScale")
	escala.Scale = 0.6
	escala.Parent = t
	TweenService:Create(escala, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(0.55, function()
		if t.Parent then
			TweenService:Create(t, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
	mensajePrueba = bb
end

local function alGolpeMuneco(datos: { [string]: any }, modelo: Model, punto: Vector3, direccion: Vector3, propio: boolean)
	local arma = if type(datos.arma) == "string" then datos.arma else "espada"
	local dano = if type(datos.dano) == "number" then datos.dano else 0
	-- Empuje del arma, algo mayor cuanto mas dano (mejoras / pociones), con tope
	local fuerza = (MUNECO.FUERZA_ARMA[arma] or 1) * math.clamp(0.9 + dano / 400, 0.9, 1.25)

	-- Balanceo (muelles sobre las juntas del modelo)
	impulsarMuneco(estadoMuneco(modelo), direccion, fuerza)

	destellar(modelo, Color3.fromRGB(255, 240, 205), 0.18)
	if arma == "maza" then
		golpeSecoMaza(modelo, punto, direccion, propio) -- onda, polvo, golpe grave y sacudida de camara
		mostrarAturdido(modelo, 0.6)
	elseif arma == "hacha" or arma == "guadana" then
		tajoLuminoso(punto, direccion, true)
		mostrarAturdido(modelo, 0.35)
	elseif arma == "espada" then
		tajoLuminoso(punto, direccion, false)
	end
	-- (arco: la flecha queda clavada en el servidor; baculo: el rayo ya trae su destello y su trueno)

	-- Paja y arpillera en vez de sangre
	local base = soporte(punto, 2.2)
	base.CFrame = CFrame.lookAt(punto, punto + direccion) * CFrame.Angles(-math.pi / 2, 0, 0)
	briznasPaja(base, NumberRange.new(6, 13 + 3 * fuerza)):Emit(math.floor(10 + 8 * fuerza))
	briznasPaja(base, NumberRange.new(3, 7), ColorSequence.new(MUNECO.COLOR_ARPILLERA), 0):Emit(4)
	local rebote = soporte(punto, 2.2)
	rebote.CFrame = CFrame.lookAt(punto, punto - direccion) * CFrame.Angles(-math.pi / 2, 0, 0)
	briznasPaja(rebote, NumberRange.new(3, 8)):Emit(math.floor(4 + 3 * fuerza))
	emisor(base, {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(206, 184, 136), Color3.fromRGB(150, 128, 92)),
		LightInfluence = 0.9,
		Lifetime = NumberRange.new(0.4, 0.8),
		Speed = NumberRange.new(2, 5),
		SpreadAngle = Vector2.new(70, 70),
		Drag = 4,
		Rotation = NumberRange.new(0, 360),
		Size = NumberSequence.new(0.4, 1.4),
		Transparency = NumberSequence.new(0.5, 1),
	}):Emit(5)
	-- Emisores del propio muneco (siguen el balanceo): paja que cae del faldon y polvo del saco
	emitirDelMuneco(modelo, "BriznasFaldon", math.floor(5 + 5 * fuerza))
	emitirDelMuneco(modelo, "PolvoPecho", 3)
	if arma ~= "arco" then
		emitirDelMuneco(modelo, "BriznasPecho", 4)
	end

	-- Sonido: golpe sordo de saco relleno (+ madera del poste con los golpes pesados)
	sonido(base, SONIDO_GOLPE_SORDO, if propio then 0.9 else 0.55, 0.6 + math.random() * 0.12)
	if arma == "espada" or arma == "hacha" or arma == "guadana" then
		sonido(base, SONIDO_IMPACTO, if propio then 0.3 else 0.18, 0.55 + math.random() * 0.08) -- filo contra la tela
	end
	if arma == "hacha" or arma == "guadana" then
		sonido(base, SONIDO_GOLPE_SECO, if propio then 0.35 else 0.22, 1.25 + math.random() * 0.1)
	elseif arma == "arco" then
		sonido(base, SONIDO_IMPACTO, if propio then 0.45 else 0.28, 1.45 + math.random() * 0.15) -- flecha en la paja
	end

	numeroDano(base, dano, propio, false)
	if propio then
		mostrarMensajePrueba(base)
	end
end

--------------------------------------------------------------------------------
-- (2026-12-12) Efectos de nivel maximo (Nv.10) de las armas (SistemaCombate -> { tipo = "efecto", efecto, modelo?,
-- punto, dano?, duracion?, radio? }). Con `duracion`: el efecto se queda en el objetivo ese tiempo (se renueva si
-- llega otro). Con `dano`: numero de dano del color del efecto (quemadura, flecha espectral, pulsos del vortice).
--   chispazo   aura y chispas azules + arcos electricos (ralentizado 1 s)
--   quemadura  fuego y humo sobre el objetivo (3 s) y numeros naranjas por segundo
--   escarcha   aura helada y copos (3 s) + esquirlas de hielo
--   espectral  estallido verde y numero verde
--   vortice    disco morado girando en el suelo (sin modelo) y numeros morados en cada pulso
--   cosecha    almas moradas que vuelan del enemigo a quien le ha cortado (Guadana Espectral)
--------------------------------------------------------------------------------

local COLOR_EFECTO: { [string]: Color3 } = {
	chispazo = Color3.fromRGB(120, 200, 255),
	quemadura = Color3.fromRGB(255, 128, 40),
	escarcha = Color3.fromRGB(176, 232, 255),
	espectral = Color3.fromRGB(90, 245, 185),
	vortice = Color3.fromRGB(196, 110, 255),
	cosecha = Color3.fromRGB(190, 120, 255),
}

local function raizDeModelo(modelo: Model): BasePart?
	local hitbox = modelo:FindFirstChild(MUNECO.HITBOX, true)
	if hitbox and hitbox:IsA("BasePart") then
		return hitbox
	end
	return ConfigEnemigos.raizDe(modelo)
end

-- Efectos que se quedan un tiempo en un objetivo (uno por efecto y modelo; llegar otro lo renueva)
type Persistente = { objetos: { Instance }, hasta: number }
local persistentes: { [Model]: { [string]: Persistente } } = {}

local function persistente(modelo: Model, efecto: string, duracion: number, crear: () -> { Instance })
	local delModelo = persistentes[modelo]
	if not delModelo then
		delModelo = {}
		persistentes[modelo] = delModelo
	end
	local p = (delModelo :: { [string]: Persistente })[efecto]
	if p and p.objetos[1] and p.objetos[1].Parent then
		p.hasta = math.max(p.hasta, os.clock() + duracion)
		return
	end
	(delModelo :: { [string]: Persistente })[efecto] = { objetos = crear(), hasta = os.clock() + duracion }
end

local function apagar(objetos: { Instance })
	for _, o in ipairs(objetos) do
		if o:IsA("ParticleEmitter") then
			o.Enabled = false
			Debris:AddItem(o, 1.5)
		elseif o:IsA("Highlight") then
			TweenService:Create(o, TweenInfo.new(0.3), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
			Debris:AddItem(o, 0.35)
		elseif o:IsA("Light") then
			TweenService:Create(o, TweenInfo.new(0.3), { Brightness = 0 }):Play()
			Debris:AddItem(o, 0.35)
		else
			o:Destroy()
		end
	end
end

RunService.Heartbeat:Connect(function()
	if next(persistentes) == nil then
		return
	end
	local ahora = os.clock()
	for modelo, efectos in pairs(persistentes) do
		local vivo = modelo.Parent ~= nil and modelo:GetAttribute("Muerto") ~= true
		for nombre, p in pairs(efectos) do
			if not vivo or ahora >= p.hasta then
				apagar(p.objetos)
				efectos[nombre] = nil
			end
		end
		if next(efectos) == nil then
			persistentes[modelo] = nil
		end
	end
end)

local function aura(modelo: Model, relleno: Color3, borde: Color3, transparencia: number): Highlight
	local h = Instance.new("Highlight")
	h.Name = "AuraEfectoNv10"
	h.FillColor = relleno
	h.OutlineColor = borde
	h.FillTransparency = transparencia
	h.OutlineTransparency = 0.2
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Adornee = modelo
	h.Parent = modelo
	return h
end

local function chispasEn(punto: Vector3, colores: ColorSequence, cantidad: number, velocidad: number, gravedad: number)
	local base = soporte(punto, 1.4)
	emisor(base, {
		Color = colores,
		LightEmission = 1,
		LightInfluence = 0,
		Lifetime = NumberRange.new(0.2, 0.5),
		Speed = NumberRange.new(velocidad * 0.5, velocidad),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -gravedad, 0),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new(0, 1),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(-1),
		Drag = 3,
	}):Emit(cantidad)
	return base
end

-- Espada: Chispazo
local function efectoChispazo(modelo: Model, punto: Vector3, duracion: number, propio: boolean)
	local raiz = raizDeModelo(modelo)
	local azul = PALETA_RAYO[2]
	-- arcos electricos cortos alrededor del impacto
	for _ = 1, 3 do
		local desde = punto + Vector3.new((math.random() - 0.5) * 2.4, (math.random() - 0.3) * 2.4, (math.random() - 0.5) * 2.4)
		dibujarRayo(desde, punto, 0.3, azul, 0.18)
	end
	local base = chispasEn(punto, ColorSequence.new(azul.nucleo, azul.cuerpo), 22, 20, 10)
	luzTemporal(base, azul.cuerpo, 4, 10, 0.3)
	sonido(base, SONIDO_CHISPAZO, if propio then 0.4 else 0.25, 1.7 + math.random() * 0.2)
	if not raiz then
		return
	end
	persistente(modelo, "chispazo", duracion, function()
		local e = Instance.new("ParticleEmitter")
		e.Name = "ChispasRalentizado"
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new(azul.nucleo, azul.halo)
		e.LightEmission = 1
		e.LightInfluence = 0
		e.Rate = 22
		e.Lifetime = NumberRange.new(0.15, 0.35)
		e.Speed = NumberRange.new(0.5, 2)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
		e.Parent = raiz
		return { aura(modelo, Color3.fromRGB(90, 160, 255), Color3.fromRGB(170, 220, 255), 0.72), e }
	end)
end

-- Maza: Quemadura
local function efectoQuemadura(modelo: Model, punto: Vector3, duracion: number, propio: boolean)
	local raiz = raizDeModelo(modelo)
	local base = chispasEn(punto, ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 90, 30)), 18, 14, 20)
	sonido(base, SONIDO_CHISPAZO, if propio then 0.45 else 0.28, 0.85 + math.random() * 0.1) -- llamarada
	if not raiz then
		return
	end
	persistente(modelo, "quemadura", duracion, function()
		local fuego = Instance.new("ParticleEmitter")
		fuego.Name = "FuegoQuemadura"
		fuego.Texture = "rbxasset://textures/particles/fire_main.dds"
		fuego.Color = ColorSequence.new(Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 70, 20))
		fuego.LightEmission = 0.9
		fuego.LightInfluence = 0
		fuego.Rate = 34
		fuego.Lifetime = NumberRange.new(0.35, 0.7)
		fuego.Speed = NumberRange.new(1.5, 3.5)
		fuego.SpreadAngle = Vector2.new(25, 25)
		fuego.Acceleration = Vector3.new(0, 6, 0)
		fuego.Rotation = NumberRange.new(0, 360)
		fuego.RotSpeed = NumberRange.new(-90, 90)
		fuego.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.1), NumberSequenceKeypoint.new(1, 0.1) })
		fuego.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
		fuego.Parent = raiz
		local humo = Instance.new("ParticleEmitter")
		humo.Name = "HumoQuemadura"
		humo.Texture = "rbxasset://textures/particles/smoke_main.dds"
		humo.Color = ColorSequence.new(Color3.fromRGB(70, 60, 56), Color3.fromRGB(40, 36, 34))
		humo.Rate = 8
		humo.Lifetime = NumberRange.new(0.8, 1.4)
		humo.Speed = NumberRange.new(2, 4)
		humo.SpreadAngle = Vector2.new(20, 20)
		humo.Size = NumberSequence.new(0.8, 2.2)
		humo.Transparency = NumberSequence.new(0.55, 1)
		humo.Parent = raiz
		local luz = Instance.new("PointLight")
		luz.Name = "LuzQuemadura"
		luz.Color = Color3.fromRGB(255, 120, 40)
		luz.Brightness = 1.5
		luz.Range = 10
		luz.Shadows = false
		luz.Parent = raiz
		return { fuego, humo, luz }
	end)
end

-- Hacha: Escarcha
local function efectoEscarcha(modelo: Model, punto: Vector3, duracion: number, propio: boolean)
	local raiz = raizDeModelo(modelo)
	local base = soporte(punto, 1.6)
	emisor(base, {
		Texture = "rbxasset://textures/particles/SquareParticle.png",
		Color = ColorSequence.new(Color3.fromRGB(240, 252, 255), Color3.fromRGB(150, 220, 255)),
		LightEmission = 0.5,
		Lifetime = NumberRange.new(0.4, 0.8),
		Speed = NumberRange.new(6, 12),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -30, 0),
		Size = NumberSequence.new(0.16, 0.05),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-300, 300),
		Transparency = NumberSequence.new(0.1, 1),
	}):Emit(16)
	sonido(base, SONIDO_ESCUDO_ENEMIGO, if propio then 0.3 else 0.18, 1.7 + math.random() * 0.15) -- chasquido de hielo
	if not raiz then
		return
	end
	persistente(modelo, "escarcha", duracion, function()
		local copos = Instance.new("ParticleEmitter")
		copos.Name = "CoposEscarcha"
		copos.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		copos.Color = ColorSequence.new(Color3.fromRGB(240, 252, 255), Color3.fromRGB(160, 225, 255))
		copos.LightEmission = 0.6
		copos.Rate = 14
		copos.Lifetime = NumberRange.new(0.8, 1.4)
		copos.Speed = NumberRange.new(0.3, 1)
		copos.SpreadAngle = Vector2.new(180, 180)
		copos.Acceleration = Vector3.new(0, -2, 0)
		copos.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
		copos.Parent = raiz
		return { aura(modelo, Color3.fromRGB(170, 230, 255), Color3.fromRGB(230, 250, 255), 0.6), copos }
	end)
end

-- Arco: estallido de la Flecha espectral
local function efectoEspectral(punto: Vector3, propio: boolean)
	local anillo = Instance.new("Part")
	anillo.Name = "OndaEspectral"
	anillo.Shape = Enum.PartType.Ball
	anillo.Anchored, anillo.CanCollide, anillo.CanQuery, anillo.CanTouch, anillo.CastShadow = true, false, false, false, false
	anillo.Material = Enum.Material.Neon
	anillo.Color = COLOR_EFECTO.espectral
	anillo.Transparency = 0.3
	anillo.Size = Vector3.one * 0.8
	anillo.CFrame = CFrame.new(punto)
	anillo.Parent = contenedor()
	TweenService:Create(anillo, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.one * 4.5,
		Transparency = 1,
	}):Play()
	Debris:AddItem(anillo, 0.35)
	local base = chispasEn(punto, ColorSequence.new(Color3.fromRGB(220, 255, 240), COLOR_EFECTO.espectral), 24, 16, 4)
	luzTemporal(base, COLOR_EFECTO.espectral, 4, 12, 0.35)
	sonido(base, SONIDO_RAYO, if propio then 0.45 else 0.3, 1.3 + math.random() * 0.1)
end

-- Baculo: Vortice arcano (zona en el suelo bajo `punto`)
local function efectoVortice(punto: Vector3, duracion: number, radio: number, propio: boolean)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excluir: { Instance } = { contenedor() }
	for _, j in ipairs(Players:GetPlayers()) do
		if j.Character then
			table.insert(excluir, j.Character)
		end
	end
	params.FilterDescendantsInstances = excluir
	params.RespectCanCollide = true
	local suelo = Workspace:Raycast(punto + Vector3.new(0, 1, 0), Vector3.new(0, -14, 0), params)
	local centro = if suelo then suelo.Position + Vector3.new(0, 0.12, 0) else punto
	local disco = Instance.new("Part")
	disco.Name = "VorticeArcano"
	disco.Shape = Enum.PartType.Cylinder
	disco.Anchored, disco.CanCollide, disco.CanQuery, disco.CanTouch, disco.CastShadow = true, false, false, false, false
	disco.Material = Enum.Material.ForceField
	disco.Color = COLOR_EFECTO.vortice
	disco.Size = Vector3.new(0.2, 1, 1)
	disco.CFrame = CFrame.new(centro) * CFrame.Angles(0, 0, math.pi / 2)
	disco.Parent = contenedor()
	local remolino = Instance.new("ParticleEmitter")
	remolino.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	remolino.Color = ColorSequence.new(Color3.fromRGB(240, 210, 255), COLOR_EFECTO.vortice)
	remolino.LightEmission = 1
	remolino.Rate = 40
	remolino.Lifetime = NumberRange.new(0.5, 0.9)
	remolino.Speed = NumberRange.new(2, 5)
	remolino.EmissionDirection = Enum.NormalId.Right -- eje del cilindro = hacia arriba
	remolino.SpreadAngle = Vector2.new(20, 20)
	remolino.RotSpeed = NumberRange.new(-200, 200)
	remolino.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
	remolino.Parent = disco
	TweenService:Create(disco, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.2, radio * 2, radio * 2),
	}):Play()
	local luz = Instance.new("PointLight")
	luz.Color = COLOR_EFECTO.vortice
	luz.Brightness = 2.5
	luz.Range = radio * 2
	luz.Shadows = false
	luz.Parent = disco
	sonido(disco, SONIDO_RAYO, if propio then 0.45 else 0.3, 0.7)
	local inicio = os.clock()
	local conexion: RBXScriptConnection
	conexion = RunService.RenderStepped:Connect(function()
		local t = os.clock() - inicio
		if t >= duracion or not disco.Parent then
			conexion:Disconnect()
			remolino.Enabled = false
			TweenService:Create(disco, TweenInfo.new(0.3), { Transparency = 1 }):Play()
			TweenService:Create(luz, TweenInfo.new(0.3), { Brightness = 0 }):Play()
			Debris:AddItem(disco, 1.2)
			return
		end
		disco.CFrame = CFrame.new(centro) * CFrame.Angles(0, t * 4, 0) * CFrame.Angles(0, 0, math.pi / 2)
	end)
end

-- Guadana Espectral: las almas cosechadas vuelan hasta el jugador
local function efectoCosecha(punto: Vector3, atacante: any)
	local plr = if type(atacante) == "number" then Players:GetPlayerByUserId(atacante) else nil
	local raiz = plr and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
	if not raiz or not raiz:IsA("BasePart") then
		return
	end
	for i = 1, 3 do
		local alma = Instance.new("Part")
		alma.Name = "Alma"
		alma.Shape = Enum.PartType.Ball
		alma.Anchored, alma.CanCollide, alma.CanQuery, alma.CanTouch, alma.CastShadow = true, false, false, false, false
		alma.Material = Enum.Material.Neon
		alma.Color = COLOR_EFECTO.cosecha
		alma.Transparency = 0.15
		alma.Size = Vector3.one * 0.45
		alma.Position = punto
		alma.Parent = contenedor()
		local desvio = Vector3.new(math.random() - 0.5, 0.6 + math.random() * 0.6, math.random() - 0.5) * 5
		local inicio, dur = os.clock(), 0.4 + i * 0.08
		local conexion: RBXScriptConnection
		conexion = RunService.RenderStepped:Connect(function()
			local t = (os.clock() - inicio) / dur
			if t >= 1 or not raiz.Parent or not alma.Parent then
				conexion:Disconnect()
				alma:Destroy()
				return
			end
			alma.Position = punto:Lerp(raiz.Position, t * t) + desvio * math.sin(t * math.pi) * 0.5
			alma.Size = Vector3.one * (0.45 - 0.25 * t)
		end)
	end
end

local function alEfecto(datos: { [string]: any })
	local efecto = datos.efecto
	local punto = datos.punto
	if type(efecto) ~= "string" or typeof(punto) ~= "Vector3" or not cerca(punto) then
		return
	end
	local propio = datos.atacante == jugador.UserId
	local duracion = if type(datos.duracion) == "number" then math.clamp(datos.duracion, 0.1, 6) else nil
	local modelo = datos.modelo
	if typeof(modelo) ~= "Instance" or not modelo:IsA("Model") or not modelo.Parent then
		modelo = nil
	end
	if efecto == "vortice" and not modelo and duracion then
		efectoVortice(punto, duracion, if type(datos.radio) == "number" then math.clamp(datos.radio, 2, 20) else 7, propio)
		return
	end
	if not modelo then
		return
	end
	local m = modelo :: Model
	if type(datos.dano) == "number" then
		-- Dano de un efecto: numero de su color (y un pequeno empujon si es el muneco de prueba)
		local raiz = raizDeModelo(m)
		local centro = if raiz then raiz.Position else punto
		local base = soporte(centro + Vector3.new((math.random() - 0.5) * 1.4, 0.8, (math.random() - 0.5) * 1.4), 1.4)
		numeroDano(base, datos.dano, propio, false, COLOR_EFECTO[efecto])
		if efecto == "espectral" then
			efectoEspectral(centro, propio)
		end
		if m:GetAttribute(MUNECO.ATRIBUTO) == true and (efecto == "espectral" or efecto == "vortice") then
			local camara = Workspace.CurrentCamera
			local dir = if camara then centro - camara.CFrame.Position else Vector3.new(0, 0, -1)
			impulsarMuneco(estadoMuneco(m), Vector3.new(dir.X, 0, dir.Z), if efecto == "espectral" then 0.6 else 0.3)
		end
		return
	end
	local d = duracion or 1
	if efecto == "chispazo" then
		efectoChispazo(m, punto, d, propio)
	elseif efecto == "quemadura" then
		efectoQuemadura(m, punto, d, propio)
	elseif efecto == "escarcha" then
		efectoEscarcha(m, punto, d, propio)
	elseif efecto == "cosecha" then
		efectoCosecha(punto, datos.atacante)
	end
end

ReaccionCombate.OnClientEvent:Connect(function(datos: any)
	if type(datos) ~= "table" then
		return
	end
	-- (2026-12-22) Duendes de Esporas que este jugador no ve: sin efectos del combate de otro. (Los golpes propios siempre:
	-- el que remata a un duende deja de "necesitarlo" en ese mismo instante.)
	if typeof(datos.modelo) == "Instance" and datos.atacante ~= jugador.UserId and not MisionMinero.visiblePara(jugador, datos.modelo) then
		return
	end
	-- (2026-12-12) Efectos de nivel maximo de las armas (el vortice del baculo no tiene modelo)
	if datos.tipo == "efecto" then
		alEfecto(datos)
		return
	end
	-- El rayo del baculo no necesita modelo (puede no alcanzar a nadie)
	if datos.tipo == "rayo" then
		alRayo(datos)
		return
	end
	-- (2026-12-09) Flecha del Arco Esqueleto clavada en el suelo o en una pared (sin modelo)
	if datos.tipo == "flecha" then
		local p, d = datos.punto, datos.direccion
		if typeof(p) == "Vector3" and typeof(d) == "Vector3" and d.Magnitude > 0.01 and cerca(p) then
			alFlechaClavada(p, d.Unit)
		end
		return
	end
	local modelo = datos.modelo
	if typeof(modelo) ~= "Instance" or not modelo:IsA("Model") or not modelo.Parent then
		return
	end
	local punto = datos.punto
	local direccion = datos.direccion
	if typeof(punto) ~= "Vector3" or typeof(direccion) ~= "Vector3" or not cerca(punto) then
		return
	end
	if direccion.Magnitude < 0.01 then
		direccion = Vector3.new(0, 0, -1)
	end
	direccion = direccion.Unit

	if datos.tipo == "golpe" and datos.muneco == true then
		-- (2026-12-12) Muneco de prueba: balanceo, paja y numero de dano (nunca muere)
		alGolpeMuneco(datos, modelo, punto, direccion, datos.atacante == jugador.UserId)
	elseif datos.tipo == "golpe" and datos.escudo == true then
		-- (2026-12-07) Golpe parado por el escudo del Esqueleto Guerrero: chispas y sonido metalico
		local dano = if type(datos.dano) == "number" then datos.dano else 0
		alGolpeEscudo(modelo, punto, direccion, dano, datos.atacante == jugador.UserId)
	elseif datos.tipo == "golpe" then
		local dano = if type(datos.dano) == "number" then datos.dano else 0
		alGolpe(
			modelo,
			punto,
			direccion,
			dano,
			datos.letal == true,
			datos.atacante == jugador.UserId,
			datos.arma == "maza",
			datos.arma == "baculo",
			datos.arma == "hacha" or datos.arma == "guadana",
			datos.arma == "arco",
			datos.arma == "guadana" or datos.arma == "hoz"
		)
	elseif datos.tipo == "bloqueado" then
		local duracion = if type(datos.duracion) == "number" then math.clamp(datos.duracion, 0.1, 3) else 1
		alBloqueado(modelo, punto, direccion, duracion)
	elseif datos.tipo == "onda" then
		local radio = if type(datos.radio) == "number" then math.clamp(datos.radio, 2, 30) else 10
		alOnda(punto, radio, if datos.estilo == "blanco" then ONDA_BLANCA else COLORES_ONDA[tipoDe(modelo)] or ONDA_BRASAS)
	elseif datos.tipo == "conjuro" then
		local duracion = if type(datos.duracion) == "number" then math.clamp(datos.duracion, 0.1, 3) else 0.7
		alConjuro(modelo, punto, duracion, datos.estilo == "blanco")
	end
end)
