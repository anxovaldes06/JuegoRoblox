--!strict
-- ReaccionesCombate: efectos genericos (validos para CUALQUIER enemigo) cuando
--   * un jugador le da un espadazo  (SistemaCombate -> ReaccionCombate { tipo = "golpe" })
--   * un jugador bloquea su ataque  (IAEnemigos     -> ReaccionCombate { tipo = "bloqueado" })
--   * un jugador lanza un rayo con el Baculo de Amatista (SistemaCombate -> { tipo = "rayo" }): rayo morado
--     quebrado desde la punta del baculo hasta el impacto (y { tipo = "golpe", arma = "baculo" } si alcanza)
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

local function alGolpe(modelo: Model, punto: Vector3, direccion: Vector3, dano: number, letal: boolean, propio: boolean, maza: boolean?, magia: boolean?)
	-- La maza sacude el cuerpo del enemigo mucho mas que la espada
	AnimadorEnemigos.reaccionar(modelo, direccion, if maza then (if letal then 2.2 else 1.8) elseif letal then 1.5 else 1)
	-- El rayo del baculo deja un destello morado (el tajo luminoso y el sonido los pone el propio rayo)
	destellar(modelo, if magia then Color3.fromRGB(205, 130, 255) else Color3.fromRGB(255, 255, 255), if maza or magia then 0.3 else 0.22)
	if maza then
		golpeSecoMaza(modelo, punto, direccion, propio)
	elseif not magia then
		tajoLuminoso(punto, direccion, letal)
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
	if not maza and not magia then
		sonido(base, SONIDO_IMPACTO, if propio then 0.7 else 0.45, 0.9 + math.random() * 0.2)
	end
end

--------------------------------------------------------------------------------
-- Rayo morado del Baculo de Amatista (SistemaCombate -> { tipo = "rayo", lanzador, atacante, origen, punto,
-- impacto }). Linea quebrada de segmentos Neon (halo magenta, cuerpo violeta y nucleo casi blanco) con desvios
-- aleatorios y un par de ramas, luz a lo largo del rayo, destello en la punta del baculo, chispas en el impacto
-- y chasquido magico. Todo se desvanece en DURACION_RAYO.
--------------------------------------------------------------------------------

local COLOR_RAYO = Color3.fromRGB(186, 96, 255)
local COLOR_RAYO_HALO = Color3.fromRGB(226, 70, 255)
local COLOR_RAYO_NUCLEO = Color3.fromRGB(246, 226, 255)
local DURACION_RAYO = 0.22
local SONIDO_RAYO = "rbxasset://sounds/electronicpingshort.wav" -- grave: zumbido magico
local SONIDO_CHISPAZO = "rbxassetid://9114446277" -- "Fire Whoosh 6 (SFX)" agudo: chasquido del rayo
local DISTANCIA_PUNTA = 8 -- la punta visible del baculo se usa si esta cerca del origen que manda el servidor

local function segmentoRayo(a: Vector3, b: Vector3, grosor: number, color: Color3, transparencia: number)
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
	TweenService:Create(p, TweenInfo.new(DURACION_RAYO, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Transparency = 1,
		Size = Vector3.new(grosor * 0.3, grosor * 0.3, p.Size.Z),
	}):Play()
	Debris:AddItem(p, DURACION_RAYO + 0.05)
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

local function dibujarQuebrado(puntos: { Vector3 }, grosor: number, color: Color3, transparencia: number)
	for i = 1, #puntos - 1 do
		segmentoRayo(puntos[i], puntos[i + 1], grosor, color, transparencia)
	end
end

local function luzTemporal(padre: BasePart, brillo: number, alcance: number)
	local luz = Instance.new("PointLight")
	luz.Color = COLOR_RAYO
	luz.Brightness = brillo
	luz.Range = alcance
	luz.Shadows = false
	luz.Parent = padre
	TweenService:Create(luz, TweenInfo.new(DURACION_RAYO + 0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Brightness = 0 }):Play()
end

local function chispasMagicas(base: BasePart, cantidad: number, velocidad: number)
	emisor(base, {
		Color = ColorSequence.new(COLOR_RAYO_NUCLEO, COLOR_RAYO),
		LightEmission = 1,
		LightInfluence = 0,
		Lifetime = NumberRange.new(0.15, 0.35),
		Speed = NumberRange.new(velocidad * 0.5, velocidad),
		SpreadAngle = Vector2.new(180, 180),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new(0, 1),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(-1),
		Drag = 5,
	}):Emit(cantidad)
end

local function rayoMorado(origen: Vector3, destino: Vector3, impacto: boolean, propio: boolean)
	local delta = destino - origen
	local largo = delta.Magnitude
	if largo < 0.3 then
		return
	end
	local tramos = math.clamp(math.floor(largo / 3.2), 4, 16)
	local desvio = math.min(1.3, 0.25 + largo * 0.035)
	local puntos = quebrar(origen, destino, tramos, desvio)
	dibujarQuebrado(puntos, 0.42, COLOR_RAYO_HALO, 0.55) -- halo
	dibujarQuebrado(puntos, 0.2, COLOR_RAYO, 0.05) -- cuerpo
	dibujarQuebrado(puntos, 0.08, COLOR_RAYO_NUCLEO, 0) -- nucleo
	-- Ramas cortas que se abren del rayo principal
	local u = delta.Unit
	for _ = 1, math.min(3, math.floor(tramos / 3)) do
		local base = puntos[math.random(2, #puntos - 1)]
		local azar = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 1.6
		local fin = base + (u + azar).Unit * (1.2 + math.random() * 1.8)
		dibujarQuebrado(quebrar(base, fin, 3, 0.35), 0.1, COLOR_RAYO, 0.2)
	end

	-- Luz a lo largo del rayo y destello en la punta del baculo
	luzTemporal(soporte(origen + delta / 2, DURACION_RAYO + 0.15), 4, math.clamp(largo * 0.6, 10, 24))
	local boca = soporte(origen, 0.9)
	luzTemporal(boca, 3, 8)
	chispasMagicas(boca, 8, 8)
	sonido(boca, SONIDO_RAYO, if propio then 0.55 else 0.4, 0.5 + math.random() * 0.08)
	sonido(boca, SONIDO_CHISPAZO, if propio then 0.4 else 0.28, 1.6 + math.random() * 0.2)

	-- Impacto: chispas, luz y chasquido (mas fuertes si alcanza a un enemigo)
	local fin = soporte(destino, 1.2)
	fin.CFrame = CFrame.lookAt(destino, destino - u)
	luzTemporal(fin, if impacto then 5 else 3, if impacto then 14 else 9)
	chispasMagicas(fin, if impacto then 24 else 12, if impacto then 18 else 11)
	sonido(fin, SONIDO_CHISPAZO, if impacto then (if propio then 0.6 else 0.42) else 0.3, 1.15 + math.random() * 0.15)
end

local function alRayo(datos: { [string]: any })
	local origen = datos.origen
	local punto = datos.punto
	if typeof(origen) ~= "Vector3" or typeof(punto) ~= "Vector3" then
		return
	end
	if not cerca(origen) and not cerca(punto) then
		return
	end
	-- Sale de la punta visible del baculo (pose animada en este cliente) si esta donde debe
	local lanzador = datos.lanzador
	if typeof(lanzador) == "Instance" and lanzador:IsA("Model") then
		local tool = lanzador:FindFirstChild("BaculoAmatista")
		local punta = tool and tool:FindFirstChild("PuntaMagia", true)
		if punta and punta:IsA("Attachment") and (punta.WorldPosition - origen).Magnitude <= DISTANCIA_PUNTA then
			origen = punta.WorldPosition
		end
	end
	rayoMorado(origen, punto, datos.impacto == true, datos.atacante == jugador.UserId)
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

	if datos.tipo == "golpe" then
		local dano = if type(datos.dano) == "number" then datos.dano else 0
		alGolpe(modelo, punto, direccion, dano, datos.letal == true, datos.atacante == jugador.UserId, datos.arma == "maza", datos.arma == "baculo")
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
