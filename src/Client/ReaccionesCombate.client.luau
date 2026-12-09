--!strict
-- ReaccionesCombate: efectos genericos (validos para CUALQUIER enemigo) cuando
--   * un jugador le da un espadazo  (SistemaCombate -> ReaccionCombate { tipo = "golpe" })
--   * un jugador bloquea su ataque  (IAEnemigos     -> ReaccionCombate { tipo = "bloqueado" })
--   * un jugador lanza un rayo con el Baculo de Amatista (SistemaCombate -> { tipo = "rayo" }): varios rayos de
--     colores caen del cielo sobre el objetivo (y { tipo = "golpe", arma = "baculo" } si alcanza a un enemigo)
--   * (2026-12-09) hachazo del Hacha Vikinga ({ tipo = "golpe", arma = "hacha" }: tajo grande y golpe seco), flecha del
--     Arco Esqueleto que alcanza a un enemigo ({ tipo = "golpe", arma = "arco" }) o que se clava ({ tipo = "flecha",
--     punto, direccion }: polvo y golpe de madera)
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

local function numeroDano(base: BasePart, dano: number, propio: boolean, letal: boolean)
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
	t.TextColor3 = if letal then Color3.fromRGB(255, 90, 70) elseif propio then Color3.fromRGB(255, 214, 90) else Color3.fromRGB(235, 235, 235)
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
	flecha: boolean?
)
	-- La maza sacude el cuerpo del enemigo mucho mas que la espada (el hacha algo mas; la flecha, poco)
	AnimadorEnemigos.reaccionar(
		modelo,
		direccion,
		if maza then (if letal then 2.2 else 1.8) elseif hacha then (if letal then 1.8 else 1.35) elseif flecha then (if letal then 1.3 else 0.7) elseif letal then 1.5 else 1
	)
	-- El rayo del baculo deja un destello morado (el tajo luminoso y el sonido los pone el propio rayo)
	destellar(modelo, if magia then Color3.fromRGB(205, 130, 255) else Color3.fromRGB(255, 255, 255), if maza or magia or hacha then 0.3 else 0.22)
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
		Color = if magia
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
local function alConjuro(modelo: Model, punto: Vector3, duracion: number)
	destellar(modelo, Color3.fromRGB(190, 110, 255), duracion)
	local orbe = Instance.new("Part")
	orbe.Name = "ConjuroAmatista"
	orbe.Shape = Enum.PartType.Ball
	orbe.Anchored = true
	orbe.CanCollide = false
	orbe.CanQuery = false
	orbe.CanTouch = false
	orbe.CastShadow = false
	orbe.Material = Enum.Material.Neon
	orbe.Color = Color3.fromRGB(214, 150, 255)
	orbe.Transparency = 0.2
	orbe.Size = Vector3.one * 0.2
	orbe.CFrame = CFrame.new(punto)
	local luz = Instance.new("PointLight")
	luz.Color = Color3.fromRGB(176, 96, 255)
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
	halo.Color = Color3.fromRGB(176, 96, 255)
	halo.Size = Vector3.one * 0.4
	halo.CFrame = CFrame.new(punto)
	halo.Parent = contenedor()
	orbe.Parent = contenedor()

	-- chispas que convergen hacia el orbe: nacen en la superficie de una esfera invisible de 3.5 studs
	-- alrededor del punto y viajan hacia dentro (velocidad negativa con ShapeInOut = Outward)
	local absorber = Instance.new("ParticleEmitter")
	absorber.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	absorber.Color = ColorSequence.new(Color3.fromRGB(240, 214, 255), Color3.fromRGB(176, 96, 255))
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
		halo.CFrame = CFrame.new(punto) * CFrame.Angles(t * 3, t * 5, 0)
	end)
end

ReaccionCombate.OnClientEvent:Connect(function(datos: any)
	if type(datos) ~= "table" then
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

	if datos.tipo == "golpe" and datos.escudo == true then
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
			datos.arma == "hacha",
			datos.arma == "arco"
		)
	elseif datos.tipo == "bloqueado" then
		local duracion = if type(datos.duracion) == "number" then math.clamp(datos.duracion, 0.1, 3) else 1
		alBloqueado(modelo, punto, direccion, duracion)
	elseif datos.tipo == "onda" then
		local radio = if type(datos.radio) == "number" then math.clamp(datos.radio, 2, 30) else 10
		alOnda(punto, radio, COLORES_ONDA[tipoDe(modelo)] or ONDA_BRASAS)
	elseif datos.tipo == "conjuro" then
		local duracion = if type(datos.duracion) == "number" then math.clamp(datos.duracion, 0.1, 3) else 0.7
		alConjuro(modelo, punto, duracion)
	end
end)
