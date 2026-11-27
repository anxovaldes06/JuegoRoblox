--!strict
-- ReaccionesCombate: efectos genericos (validos para CUALQUIER enemigo) cuando
--   * un jugador le da un espadazo  (SistemaCombate -> ReaccionCombate { tipo = "golpe" })
--   * un jugador bloquea su ataque  (IAEnemigos     -> ReaccionCombate { tipo = "bloqueado" })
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

local function alGolpe(modelo: Model, punto: Vector3, direccion: Vector3, dano: number, letal: boolean, propio: boolean)
	AnimadorEnemigos.reaccionar(modelo, direccion, if letal then 1.5 else 1)
	destellar(modelo, Color3.fromRGB(255, 255, 255), 0.22)
	tajoLuminoso(punto, direccion, letal)

	local base = soporte(punto, 1.4)
	local colores = COLOR_FRAGMENTOS[tipoDe(modelo)] or COLOR_FRAGMENTOS_DEFECTO
	local chispas = emisor(base, {
		Color = ColorSequence.new(Color3.fromRGB(255, 250, 220), Color3.fromRGB(255, 190, 90)),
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
	sonido(base, SONIDO_IMPACTO, if propio then 0.7 else 0.45, 0.9 + math.random() * 0.2)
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

-- Pisoton igneo (Golem de Carbon): anillo de brasas que se expande por el suelo hasta 'radio',
-- polvo de carbon y chispas. Solo visual (el dano lo decide IAEnemigos).
local function alOnda(punto: Vector3, radio: number)
	local anillo = Instance.new("Part")
	anillo.Name = "OndaPisoton"
	anillo.Shape = Enum.PartType.Cylinder
	anillo.Anchored = true
	anillo.CanCollide = false
	anillo.CanQuery = false
	anillo.CanTouch = false
	anillo.CastShadow = false
	anillo.Material = Enum.Material.Neon
	anillo.Color = Color3.fromRGB(255, 120, 40)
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
		Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 90, 30)),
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
		Color = ColorSequence.new(Color3.fromRGB(60, 56, 56), Color3.fromRGB(30, 28, 30)),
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

ReaccionCombate.OnClientEvent:Connect(function(datos: any)
	if type(datos) ~= "table" then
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
		alGolpe(modelo, punto, direccion, dano, datos.letal == true, datos.atacante == jugador.UserId)
	elseif datos.tipo == "bloqueado" then
		local duracion = if type(datos.duracion) == "number" then math.clamp(datos.duracion, 0.1, 3) else 1
		alBloqueado(modelo, punto, direccion, duracion)
	elseif datos.tipo == "onda" then
		local radio = if type(datos.radio) == "number" then math.clamp(datos.radio, 2, 30) else 10
		alOnda(punto, radio)
	end
end)
