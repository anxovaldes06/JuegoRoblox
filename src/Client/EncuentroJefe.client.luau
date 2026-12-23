--!strict
-- EncuentroJefe (StarterPlayerScripts, 2026-12-23): todo lo que se ve y se oye del combate con La Parca y su cortejo.
--   * HUD: nombre, vida, fase y elites caidos. Lee los atributos de ReplicatedStorage.EstadoJefe (servidor) y solo sale a
--     quien participa o esta dentro de la arena.
--   * Remotes.EncuentroJefe { tipo = ... } desde JefeCementerio: telegrafos en el suelo, media luna del Barrido, Tormenta
--     de guadanas, onda de la Ejecucion, teletransportes, castigo del altar y recompensas.
--   * Estela morada en el filo del jefe y de los elites mientras golpean (atributos ClipIA / ClipInicio del modelo).
-- Las trayectorias salen de GeometriaJefe, la misma que usa el servidor para danar. Nada de esto se replica.

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Datos = require(ReplicatedStorage:WaitForChild("DatosPrimerJefe"))
local Geometria = require(ReplicatedStorage:WaitForChild("GeometriaJefe"))
local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local EstadoJefe = ReplicatedStorage:WaitForChild("EstadoJefe") :: Instance
local EncuentroJefe = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("EncuentroJefe") :: RemoteEvent

local jugador = Players.LocalPlayer

local MORADO = Color3.fromRGB(164, 74, 255)
local LILA = Color3.fromRGB(222, 176, 255)
local OSCURO = Color3.fromRGB(38, 14, 62)
local AVISO = Color3.fromRGB(255, 70, 120) -- los telegrafos acaban en rosa rojizo: se leen sobre el suelo oscuro

local SONIDOS = {
	corte = "rbxasset://sounds/swordslash.wav",
	impacto = "rbxassetid://9118617342", -- Rock Impact Large Hit Scrape 1
	fuego = "rbxassetid://9114446277", -- Fire Whoosh 6
	rodar = "rbxassetid://9118693443", -- Rocks Tumble 2
	acero = "rbxassetid://9119747138", -- Sword Impact 202
}

--------------------------------------------------------------------------------
-- Utilidades
--------------------------------------------------------------------------------

local carpeta = Instance.new("Folder")
carpeta.Name = "EfectosJefe"
carpeta.Parent = Workspace

local function pieza(tam: Vector3, color: Color3, transparencia: number, cf: CFrame?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Size = tam
	p.Color = color
	p.Transparency = transparencia
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if cf then
		p.CFrame = cf
	end
	return p
end

local function sonar(id: string, punto: Vector3, volumen: number, ritmo: number)
	local p = pieza(Vector3.one * 0.2, MORADO, 1, CFrame.new(punto))
	p.Parent = carpeta
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volumen
	s.PlaybackSpeed = ritmo
	s.RollOffMinDistance = 18
	s.RollOffMaxDistance = 220
	s.Parent = p
	s:Play()
	Debris:AddItem(p, 6)
end

local function particulas(punto: Vector3, cantidad: number, props: { [string]: any })
	local p = pieza(Vector3.new(1, 0.2, 1), MORADO, 1, CFrame.new(punto))
	p.Parent = carpeta
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Color = ColorSequence.new(LILA, MORADO)
	e.LightEmission = 1
	e.Lifetime = NumberRange.new(0.5, 1.1)
	e.Speed = NumberRange.new(6, 16)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	for k, v in pairs(props) do
		(e :: any)[k] = v
	end
	e.Parent = p
	e:Emit(cantidad)
	Debris:AddItem(p, 4)
end

local function humo(punto: Vector3, cantidad: number, tam: number)
	particulas(punto, cantidad, {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(96, 60, 140), OSCURO),
		LightEmission = 0.1,
		Lifetime = NumberRange.new(0.9, 1.8),
		Speed = NumberRange.new(3, 9),
		Drag = 2,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, tam * 0.4), NumberSequenceKeypoint.new(1, tam) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) }),
	})
end

-- Sacudida de camara que se apaga con la distancia
local sacudida = 0
local function temblar(punto: Vector3, fuerza: number, alcance: number)
	local camara = Workspace.CurrentCamera
	if camara then
		local d = (camara.CFrame.Position - punto).Magnitude
		sacudida = math.max(sacudida, fuerza * math.clamp(1 - d / alcance, 0, 1))
	end
end
RunService:BindToRenderStep("SacudidaJefe", Enum.RenderPriority.Camera.Value + 2, function(dt: number)
	if sacudida > 0.002 then
		local camara = Workspace.CurrentCamera
		if camara then
			local t = os.clock() * 34
			camara.CFrame *= CFrame.Angles(math.noise(t, 1) * 0.05 * sacudida, math.noise(t, 7) * 0.05 * sacudida, math.noise(t, 13) * 0.03 * sacudida)
		end
		sacudida *= math.exp(-5.5 * dt)
	end
end)

-- Llama a `paso(t)` cada frame durante `dur` segundos y despues a `fin`
local vigentes: { [Instance]: boolean } = {}
local function animar(raiz: Instance, dur: number, paso: (t: number) -> (), fin: (() -> ())?)
	vigentes[raiz] = true
	local t0 = os.clock()
	local conexion: RBXScriptConnection
	conexion = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if not vigentes[raiz] or not raiz.Parent or t >= dur then
			conexion:Disconnect()
			vigentes[raiz] = nil
			if fin and raiz.Parent then
				fin()
			end
			raiz:Destroy()
			return
		end
		paso(t)
	end)
end

--------------------------------------------------------------------------------
-- Formas de los telegrafos (en el plano del suelo, mirando a -Z)
--------------------------------------------------------------------------------

local GROSOR = 0.12

-- Triangulo plano con dos cunas
local function triangulo(a: Vector3, b: Vector3, c: Vector3, padre: Instance)
	local ab, ac, bc = b - a, c - a, c - b
	if ab:Dot(ab) > ac:Dot(ac) and ab:Dot(ab) > bc:Dot(bc) then
		c, a = a, c
	elseif ac:Dot(ac) > bc:Dot(bc) and ac:Dot(ac) > ab:Dot(ab) then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local derecha = ac:Cross(ab).Unit
	local arriba = bc:Cross(derecha).Unit
	local atras = bc.Unit
	local alto = math.abs(ab:Dot(arriba))
	for i = 1, 2 do
		local w = pieza(Vector3.new(GROSOR, alto, math.abs((if i == 1 then ab else ac):Dot(atras))), MORADO, 0.7)
		w.Shape = Enum.PartType.Wedge
		w.CFrame = if i == 1
			then CFrame.fromMatrix((a + b) / 2, derecha, arriba, atras)
			else CFrame.fromMatrix((a + c) / 2, -derecha, arriba, -atras)
		w.Parent = padre
	end
end

local function tramo(a: Vector3, b: Vector3, ancho: number, padre: Instance)
	local p = pieza(Vector3.new(ancho, GROSOR * 1.4, (b - a).Magnitude + ancho * 0.5), LILA, 0.2, CFrame.lookAt((a + b) / 2, b))
	p.Name = "Borde"
	p.Parent = padre
end

local function polar(ang: number, r: number): Vector3
	return Vector3.new(math.sin(ang) * r, 0, -math.cos(ang) * r)
end

-- Sector de `angulo` grados a cada lado del frente
local function sector(radio: number, angulo: number): Model
	local m = Instance.new("Model")
	local a = math.rad(angulo)
	local n = math.max(6, math.floor(angulo / 9))
	for i = 1, n do
		local a0, a1 = -a + 2 * a * (i - 1) / n, -a + 2 * a * i / n
		triangulo(Vector3.zero, polar(a0, radio), polar(a1, radio), m)
		tramo(polar(a0, radio), polar(a1, radio), 0.3, m)
	end
	if angulo < 180 then
		tramo(Vector3.zero, polar(-a, radio), 0.3, m)
		tramo(Vector3.zero, polar(a, radio), 0.3, m)
	end
	local eje = pieza(Vector3.one * 0.1, MORADO, 1, CFrame.identity)
	eje.Parent = m
	m.PrimaryPart = eje
	return m
end

local function disco(radio: number, color: Color3, transparencia: number, centro: Vector3): Part
	local p = pieza(Vector3.new(GROSOR, radio * 2, radio * 2), color, transparencia, CFrame.new(centro) * CFrame.Angles(0, 0, math.pi / 2))
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function anillo(centro: Vector3, radio: number, ancho: number, padre: Instance)
	local n = math.clamp(math.floor(radio * 2.2), 16, 48)
	for i = 1, n do
		local a0, a1 = 2 * math.pi * (i - 1) / n, 2 * math.pi * i / n
		tramo(centro + polar(a0, radio), centro + polar(a1, radio), ancho, padre)
	end
end

-- El relleno pasa de morado tenue a rojizo solido: cuando esta lleno, llega el golpe
local function tenir(m: Instance, k: number)
	local pulso = if k > 0.75 then 0.12 * math.sin(k * 60) else 0
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") and p.Transparency < 1 then
			if p.Name == "Borde" then
				p.Color = LILA:Lerp(AVISO, k)
			else
				p.Color = MORADO:Lerp(AVISO, k * k)
				p.Transparency = math.clamp(0.86 - 0.42 * k + pulso, 0.2, 0.95)
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Efectos
--------------------------------------------------------------------------------

local ALTO = Vector3.new(0, 0.14, 0)
local EFECTOS: { [string]: (d: any) -> () } = {}

EFECTOS.telegrafo = function(d)
	local forma = d.forma
	if forma == "arco" or forma == "linea" then
		-- sigue al jefe mientras apunta
		local m: Model
		if forma == "arco" then
			m = sector(d.radio, d.angulo)
		else
			m = Instance.new("Model")
			local eje = pieza(Vector3.one * 0.1, MORADO, 1, CFrame.identity)
			eje.Parent = m
			m.PrimaryPart = eje
			pieza(Vector3.new(d.ancho, GROSOR, d.largo), MORADO, 0.8, CFrame.new(0, 0, -d.largo / 2)).Parent = m
			local x = d.ancho / 2
			tramo(Vector3.new(-x, 0, 0), Vector3.new(-x, 0, -d.largo), 0.3, m)
			tramo(Vector3.new(x, 0, 0), Vector3.new(x, 0, -d.largo), 0.3, m)
		end
		m.Parent = carpeta
		animar(m, d.dur, function(t)
			local raiz = d.modelo and d.modelo.PrimaryPart
			if raiz then
				local look = raiz.CFrame.LookVector
				local base = Vector3.new(raiz.Position.X, d.suelo, raiz.Position.Z) + ALTO
				m:PivotTo(CFrame.lookAt(base, base + Vector3.new(look.X, 0, look.Z)))
			end
			tenir(m, t / d.dur)
		end)
	elseif forma == "destino" then
		local m = sector(d.radio, d.angulo)
		m:PivotTo(CFrame.lookAt(d.centro + ALTO, d.centro + ALTO + d.dir))
		m.Parent = carpeta
		humo(d.centro, 18, 5)
		animar(m, d.dur, function(t)
			tenir(m, t / d.dur)
		end)
	elseif forma == "circulo" then
		local m = Instance.new("Model")
		local relleno = disco(0.5, AVISO, 0.45, d.centro + ALTO)
		disco(d.radio, MORADO, 0.8, d.centro + ALTO * 0.6).Parent = m
		relleno.Parent = m
		anillo(d.centro + ALTO, d.radio, 0.4, m)
		if d.onda then
			anillo(d.centro + ALTO, d.onda, 0.2, m)
		end
		m.Parent = carpeta
		animar(m, d.dur, function(t)
			local r = math.max(0.5, d.radio * 2 * t / d.dur)
			relleno.Size = Vector3.new(GROSOR, r, r)
		end)
	elseif forma == "anillo" then
		local m = Instance.new("Model")
		for _, r in ipairs(d.radios) do
			anillo(d.centro + ALTO, r, d.ancho * 2, m)
		end
		for _, p in ipairs(m:GetChildren()) do
			p.Name = "Banda"
		end
		m.Parent = carpeta
		animar(m, d.dur, function(t)
			tenir(m, t / d.dur)
		end)
	end
	sonar(SONIDOS.fuego, if d.centro then d.centro elseif d.modelo and d.modelo.PrimaryPart then d.modelo.PrimaryPart.Position else Vector3.zero, 0.5, 0.7)
end

EFECTOS.tajo = function(d)
	local raiz = d.modelo and d.modelo.PrimaryPart
	if raiz then
		sonar(SONIDOS.corte, raiz.Position, 1, 0.55)
		temblar(raiz.Position, 0.5, 60)
	end
end

EFECTOS.barrido = function(d)
	local m = Instance.new("Model")
	-- media luna: el centro va por delante y las puntas atras
	local n = 11
	local trozos: { { p: BasePart, off: CFrame } } = {}
	for i = 1, n do
		local u = (i - 1) / (n - 1) * 2 - 1
		local alto = 4.6 * (1 - u * u) + 0.5
		for capa = 1, 2 do
			local p = pieza(Vector3.new(d.ancho / n * 1.25, if capa == 1 then alto else alto * 0.55, if capa == 1 then 0.5 else 0.9), if capa == 1 then MORADO else LILA, if capa == 1 then 0.35 else 0.1)
			p.Parent = m
			table.insert(trozos, { p = p, off = CFrame.new(u * d.ancho / 2, 2.6, 2.6 * u * u) * CFrame.Angles(0, -u * 0.9, 0) })
		end
	end
	local guia = pieza(Vector3.new(d.ancho, 0.4, 0.4), MORADO, 1)
	guia.Parent = m
	local chispas = Instance.new("ParticleEmitter")
	chispas.Color = ColorSequence.new(LILA, MORADO)
	chispas.LightEmission = 1
	chispas.Rate = 90
	chispas.Lifetime = NumberRange.new(0.3, 0.7)
	chispas.Speed = NumberRange.new(1, 5)
	chispas.SpreadAngle = Vector2.new(180, 180)
	chispas.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	chispas.Parent = guia
	local luz = Instance.new("PointLight")
	luz.Color = MORADO
	luz.Range = 18
	luz.Brightness = 3
	luz.Parent = guia
	m.Parent = carpeta
	sonar(SONIDOS.corte, d.origen, 1, 0.4)
	sonar(SONIDOS.fuego, d.origen, 0.9, 1)
	animar(m, Geometria.DURACION_BARRIDO, function()
		local avance = Geometria.distanciaBarrido(math.max(0, Workspace:GetServerTimeNow() - d.inicio))
		local base = d.origen + d.dir * avance
		local cf = CFrame.lookAt(base, base + d.dir)
		for _, x in ipairs(trozos) do
			x.p.CFrame = cf * x.off
		end
		guia.CFrame = cf * CFrame.new(0, 1.5, 0)
	end)
end

-- Guadana espectral simplificada (mango + hoja en cunas); se mueve entera con PivotTo
local function guadanaEspectral(escala: number, transparencia: number): Model
	local m = Instance.new("Model")
	local mango = pieza(Vector3.new(0.3, 6, 0.3) * escala, OSCURO:Lerp(MORADO, 0.4), transparencia, CFrame.identity)
	mango.Parent = m
	m.PrimaryPart = mango
	local previo = Vector3.new(0, 2.9, 0)
	for i = 1, 5 do
		local u = i / 5
		local sig = Vector3.new(0, 2.9 + 0.7 * math.sin(u * 2.2) - 1.7 * u * u, -3.6 * u)
		local medio = (previo + sig) / 2
		local p = pieza(Vector3.new(0.14, 1.15 * (1 - u * 0.8), (sig - previo).Magnitude + 0.15) * escala, if i > 3 then LILA else MORADO, transparencia, CFrame.lookAt(medio * escala, sig * escala))
		p.Parent = m
		previo = sig
	end
	return m
end

EFECTOS.tormenta = function(d)
	local raiz = Instance.new("Model")
	local guadanas: { Model } = {}
	for i = 1, #Geometria.tormenta(d.centro, 0) do
		local g = guadanaEspectral(1.15, 0.15)
		local mango = g.PrimaryPart :: BasePart
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Position, a1.Position = Vector3.new(0, 3.2, -3.4), Vector3.new(0, 1.4, -1)
		a0.Parent, a1.Parent = mango, mango
		local estela = Instance.new("Trail")
		estela.Attachment0, estela.Attachment1 = a0, a1
		estela.Lifetime = 0.22
		estela.LightEmission = 1
		estela.Color = ColorSequence.new(LILA, MORADO)
		estela.Transparency = NumberSequence.new(0.25, 1)
		estela.Parent = mango
		g.Parent = raiz
		guadanas[i] = g
	end
	raiz.Parent = carpeta
	sonar(SONIDOS.fuego, d.centro, 1, 0.5)
	temblar(d.centro, 0.5, 90)
	local proximo = 0
	animar(raiz, d.dur, function()
		local t = math.max(0, Workspace:GetServerTimeNow() - d.inicio)
		for i, pos in ipairs(Geometria.tormenta(d.centro, t)) do
			guadanas[i]:PivotTo(CFrame.new(pos + Vector3.new(0, 2.9, 0)) * CFrame.Angles(0, t * 11 + i, 0) * CFrame.Angles(math.rad(70), 0, 0))
		end
		if t > proximo then
			proximo = t + 0.42
			sonar(SONIDOS.corte, d.centro, 0.55, 0.7 + math.random() * 0.2)
		end
	end)
end

EFECTOS.desplome = function(d)
	sonar(SONIDOS.impacto, d.centro, 1.6, 0.6)
	sonar(SONIDOS.acero, d.centro, 0.9, 0.5)
	temblar(d.centro, 1.6, 110)
	humo(d.centro, 40, 9)
	particulas(d.centro + Vector3.yAxis, 70, { Speed = NumberRange.new(14, 34), Acceleration = Vector3.new(0, -40, 0) })
	-- grieta que se apaga
	local marca = disco(d.radio, MORADO, 0.35, d.centro + ALTO)
	marca.Parent = carpeta
	TweenService:Create(marca, TweenInfo.new(1.4), { Transparency = 1, Color = OSCURO }):Play()
	Debris:AddItem(marca, 1.5)
	-- muro de la onda: se salta o se rueda
	local m = Instance.new("Model")
	local n = 40
	local alto = Datos.ATAQUES.Ejecucion.altoOnda
	local lista: { Part } = {}
	for i = 1, n do
		local p = pieza(Vector3.new(1, alto, 0.9), if i % 2 == 0 then MORADO else LILA, 0.3)
		p.Parent = m
		lista[i] = p
	end
	m.Parent = carpeta
	animar(m, Geometria.DURACION_ONDA, function()
		local r = math.max(0.5, Geometria.radioOnda(math.max(0, Workspace:GetServerTimeNow() - d.inicio)))
		local ancho = 2 * math.pi * r / n * 1.15
		local k = r / Datos.ATAQUES.Ejecucion.radioOnda
		for i, p in ipairs(lista) do
			local ang = 2 * math.pi * i / n
			p.Size = Vector3.new(ancho, alto * (1 - 0.35 * k), 0.9)
			p.Transparency = 0.3 + 0.45 * k
			p.CFrame = CFrame.new(d.centro + Vector3.new(math.cos(ang) * r, alto * 0.4, math.sin(ang) * r)) * CFrame.Angles(0, -ang + math.pi / 2, 0)
		end
	end)
end

EFECTOS.teleport = function(d)
	for _, p in ipairs({ d.de, d.a }) do
		humo(p + Vector3.new(0, 4, 0), 34, 8)
		particulas(p + Vector3.new(0, 4, 0), 36, {})
		sonar(SONIDOS.fuego, p, 1, 1.35)
	end
end

EFECTOS.aparicion = function(d)
	sonar(SONIDOS.rodar, d.punto, 1.4, 0.55)
	temblar(d.punto, 1.1, 140)
	for i = 0, 5 do
		task.delay(i * 0.55, function()
			humo(d.punto + Vector3.new(0, 1, 0), 24, 9)
			particulas(d.punto + Vector3.new(0, 0.5, 0), 20, { Speed = NumberRange.new(8, 20), SpreadAngle = Vector2.new(35, 35) })
			temblar(d.punto, 0.35, 140)
		end)
	end
	-- columna de luz sobre el altar
	local luz = pieza(Vector3.new(60, 6, 6), MORADO, 0.78, CFrame.new(d.punto + Vector3.new(0, 30, 0)) * CFrame.Angles(0, 0, math.pi / 2))
	luz.Shape = Enum.PartType.Cylinder
	luz.Parent = carpeta
	TweenService:Create(luz, TweenInfo.new(4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.new(60, 0.3, 0.3), Transparency = 1 }):Play()
	Debris:AddItem(luz, 4.1)
end

EFECTOS.invocado = function(d)
	sonar(SONIDOS.impacto, d.punto, 0.8, if d.grande then 0.6 else 1)
	humo(d.punto + Vector3.yAxis, 26, 7)
	particulas(d.punto + Vector3.yAxis, 26, { Speed = NumberRange.new(8, 22), SpreadAngle = Vector2.new(40, 40), Acceleration = Vector3.new(0, -30, 0) })
	local m = Instance.new("Model")
	disco(3.4, MORADO, 0.5, d.punto + ALTO).Parent = m
	anillo(d.punto + ALTO, 3.4, 0.3, m)
	m.Parent = carpeta
	animar(m, 1.8, function(t)
		for _, p in ipairs(m:GetChildren()) do
			(p :: BasePart).Transparency = 0.3 + 0.7 * (t / 1.8)
		end
	end)
	temblar(d.punto, if d.grande then 0.9 else 0.45, 90)
end

EFECTOS.lanzar = function(d)
	local desde, hacia = d.jefe and d.jefe.PrimaryPart, d.modelo and d.modelo.PrimaryPart
	if not desde or not hacia then
		return
	end
	sonar(SONIDOS.corte, desde.Position, 0.9, 0.45)
	-- hilo de luz del jefe al elite que suelta
	local a, b = desde.Position + Vector3.new(0, 4, 0), hacia.Position
	local rayo = pieza(Vector3.new(0.5, 0.5, (b - a).Magnitude), LILA, 0.2, CFrame.lookAt((a + b) / 2, b))
	rayo.Parent = carpeta
	TweenService:Create(rayo, TweenInfo.new(0.6), { Transparency = 1, Size = Vector3.new(0.05, 0.05, rayo.Size.Z) }):Play()
	Debris:AddItem(rayo, 0.7)
	particulas(b, 30, {})
	local h = Instance.new("Highlight")
	h.FillColor = MORADO
	h.OutlineColor = LILA
	h.FillTransparency = 0.4
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = d.modelo
	TweenService:Create(h, TweenInfo.new(1.1), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
	Debris:AddItem(h, 1.2)
end

EFECTOS.eliteCaido = function(d)
	humo(d.punto, 40, 7)
	particulas(d.punto, 50, { Speed = NumberRange.new(4, 14), Acceleration = Vector3.new(0, 9, 0), Lifetime = NumberRange.new(1, 2) })
	sonar(SONIDOS.fuego, d.punto, 1, 0.6)
end

EFECTOS.transicion = function(d)
	sonar(SONIDOS.rodar, d.centro, 1.2, 0.5)
	local raiz = d.modelo and d.modelo.PrimaryPart
	if raiz then
		for i = 0, 6 do
			task.delay(i * 0.28, function()
				particulas(raiz.Position, 26, { Speed = NumberRange.new(-22, -10), Lifetime = NumberRange.new(0.5, 0.8) })
			end)
		end
	end
	task.delay(d.impacto, function()
		sonar(SONIDOS.impacto, d.centro, 1.6, 0.45)
		temblar(d.centro, 1.5, 130)
		humo(d.centro + Vector3.yAxis, 50, 11)
		local onda = disco(2, LILA, 0.3, d.centro + ALTO)
		onda.Parent = carpeta
		TweenService:Create(onda, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(GROSOR, 90, 90), Transparency = 1 }):Play()
		Debris:AddItem(onda, 0.8)
		-- empujon sin dano: despeja el cuerpo a cuerpo
		local r = jugador.Character and jugador.Character:FindFirstChild("HumanoidRootPart")
		if r and r:IsA("BasePart") then
			local v = r.Position - d.centro
			v = Vector3.new(v.X, 0, v.Z)
			if v.Magnitude < 18 then
				r.AssemblyLinearVelocity = (if v.Magnitude > 0.1 then v.Unit else Vector3.xAxis) * 48 + Vector3.new(0, 18, 0)
			end
		end
	end)
	if raiz then
		local luz = raiz:FindFirstChild("LuzAura")
		if luz and luz:IsA("PointLight") then
			TweenService:Create(luz, TweenInfo.new(d.impacto), { Brightness = 3, Range = 34 }):Play()
		end
		-- fase 2: llamas moradas que crecen con su ritmo
		local at = d.modelo:FindFirstChild("Aura", true)
		if at and at:IsA("Attachment") and not at:FindFirstChild("LlamasFase2") then
			local f = Instance.new("ParticleEmitter")
			f.Name = "LlamasFase2"
			f.Texture = "rbxasset://textures/particles/fire_main.dds"
			f.Color = ColorSequence.new(LILA, MORADO)
			f.LightEmission = 0.9
			f.Lifetime = NumberRange.new(0.5, 1)
			f.Speed = NumberRange.new(3, 8)
			f.EmissionDirection = Enum.NormalId.Top
			f.SpreadAngle = Vector2.new(35, 35)
			f.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.4), NumberSequenceKeypoint.new(1, 0.2) })
			f.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
			f.Parent = at
			local function avivar()
				local k = math.clamp(((d.modelo:GetAttribute("RitmoIA") or 1) - 1) / 0.5, 0, 1)
				f.Rate = 14 + 46 * k
			end
			avivar()
			d.modelo:GetAttributeChangedSignal("RitmoIA"):Connect(avivar)
		end
	end
end

EFECTOS.muerte = function(d)
	table.clear(vigentes) -- la Tormenta y los telegrafos se apagan con ella
	sonar(SONIDOS.rodar, d.punto, 1.3, 0.4)
	for i = 0, 9 do
		task.delay(0.4 + i * 0.34, function()
			humo(d.punto + Vector3.new(0, 5, 0), 20, 9)
			particulas(d.punto + Vector3.new(0, 4, 0), 24, { Speed = NumberRange.new(3, 12), Acceleration = Vector3.new(0, 12, 0), Lifetime = NumberRange.new(1, 2.2) })
		end)
	end
	temblar(d.punto, 1, 120)
end

EFECTOS.reset = function(d)
	humo(d.punto, 40, 12)
	sonar(SONIDOS.fuego, d.punto, 1, 0.45)
end

EFECTOS.limpiar = function(_d)
	table.clear(vigentes)
end

EFECTOS.castigo = function(d)
	-- una guadana gigante cae sobre quien ha llamado
	local g = guadanaEspectral(2.6, 0.05)
	g.Parent = carpeta
	local punto: Vector3 = d.punto
	sonar(SONIDOS.rodar, punto, 1.2, 0.5)
	sonar(SONIDOS.fuego, punto, 1, 0.5)
	humo(punto - Vector3.new(0, 2, 0), 30, 8)
	task.delay(0.5, function()
		sonar(SONIDOS.corte, punto, 1.3, 0.35)
		sonar(SONIDOS.acero, punto, 1.2, 0.45)
		particulas(punto, 80, { Speed = NumberRange.new(10, 28) })
		humo(punto, 46, 8)
		temblar(punto, 1.6, 90)
	end)
	animar(g, 1, function(t)
		local k = math.clamp((t - 0.3) / 0.22, 0, 1)
		g:PivotTo(CFrame.new(punto + Vector3.new(0, 1 + 7 * (1 - k), 5 - 2 * k)) * CFrame.Angles(math.rad(55 - 130 * k * k), 0, 0))
		if t > 0.65 then
			for _, p in ipairs(g:GetChildren()) do
				if p:IsA("BasePart") then
					p.Transparency = (t - 0.65) / 0.35
				end
			end
		end
	end)
	if d.personaje == jugador.Character then
		local c = Instance.new("ColorCorrectionEffect")
		c.Name = "CastigoParca"
		c.Parent = Lighting
		TweenService:Create(c, TweenInfo.new(0.5), { TintColor = Color3.fromRGB(150, 90, 220), Brightness = -0.12, Saturation = -0.55 }):Play()
		task.delay(1.6, function()
			TweenService:Create(c, TweenInfo.new(1.4), { TintColor = Color3.new(1, 1, 1), Brightness = 0, Saturation = 0 }):Play()
			Debris:AddItem(c, 1.5)
		end)
	end
end

-- Guadanas que lanza un jugador (SistemaCombate). Lanza [G]: vuela recta girando de canto. Hoz de cada golpe (con
-- `duracion`): gira tumbada como una sierra, frena y se deshace en el sitio.
local lanzas: { [string]: Model } = {}
EFECTOS.lanza = function(d)
	local hoz = type(d.duracion) == "number"
	local g = guadanaEspectral(if hoz then 0.55 else 0.62, 0.1)
	local mango = g.PrimaryPart :: BasePart
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position, a1.Position = Vector3.new(0, 1.9, -1.9), Vector3.new(0, -1.7, 0)
	a0.Parent, a1.Parent = mango, mango
	local estela = Instance.new("Trail")
	estela.Attachment0, estela.Attachment1 = a0, a1
	estela.Lifetime = if hoz then 0.13 else 0.2
	estela.LightEmission = 1
	estela.Color = ColorSequence.new(LILA, MORADO)
	estela.Transparency = NumberSequence.new(0.35, 1)
	estela.Parent = mango
	local luz = Instance.new("PointLight")
	luz.Color, luz.Range, luz.Brightness = MORADO, if hoz then 9 else 12, if hoz then 1.6 else 2.5
	luz.Parent = mango
	g.Parent = carpeta
	lanzas[d.id] = g
	sonar(SONIDOS.corte, d.origen, if hoz then 0.4 else 0.8, if hoz then 1.2 else 0.75)
	local cf = CFrame.lookAt(d.origen, d.origen + d.dir)
	animar(g, if hoz then d.duracion else d.largo / d.velocidad, function()
		local t = math.max(0, Workspace:GetServerTimeNow() - d.inicio)
		if hoz then
			local lejos = math.min(d.largo, Geometria.recorridoHoz(t, d.alcance, d.duracion))
			g:PivotTo(cf * CFrame.new(0, 0, -lejos) * CFrame.Angles(math.rad(12), -t * 24, 0) * CFrame.Angles(0, 0, math.pi / 2))
			local alfa = 0.1 + 0.9 * math.clamp((t / d.duracion - 0.7) / 0.3, 0, 1)
			for _, p in ipairs(g:GetChildren()) do
				if p:IsA("BasePart") then
					p.Transparency = alfa
				end
			end
			return
		end
		g:PivotTo(cf * CFrame.new(0, 0, -math.min(d.largo, t * d.velocidad)) * CFrame.Angles(-t * 20, 0, 0))
	end, function()
		lanzas[d.id] = nil
	end)
end

EFECTOS.finLanza = function(d)
	local g = lanzas[d.id]
	lanzas[d.id] = nil
	if g then
		g:Destroy()
	end
	particulas(d.punto, 14, {})
end

EFECTOS.recompensa = function(d)
	local plr = Players:GetPlayerByUserId(d.jugador)
	local r = plr and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
	if r and r:IsA("BasePart") then
		local g = guadanaEspectral(0.8, 0.1)
		g.Parent = carpeta
		sonar(SONIDOS.fuego, r.Position, 0.8, 1.5)
		animar(g, 2.6, function(t)
			if r.Parent then
				g:PivotTo(CFrame.new(r.Position + Vector3.new(0, 9 - 2.2 * math.min(1, t / 1.6), 0)) * CFrame.Angles(0, t * 3.5, 0) * CFrame.Angles(0, 0, 0.3))
			end
			local alfa = if t > 2 then (t - 2) / 0.6 else 0.1
			for _, p in ipairs(g:GetChildren()) do
				(p :: BasePart).Transparency = alfa
			end
		end, function()
			if r.Parent then
				particulas(r.Position, 60, {})
			end
		end)
	end
end

EncuentroJefe.OnClientEvent:Connect(function(d: any)
	local fn = type(d) == "table" and EFECTOS[d.tipo]
	if fn then
		local ok, err = pcall(fn, d)
		if not ok then
			warn("[EncuentroJefe] " .. tostring(d.tipo) .. ": " .. tostring(err))
		end
	end
end)

--------------------------------------------------------------------------------
-- Muro espectral (EstadoJefe.Barrera): separa a los jugadores de los que esperan su turno. Colision solo en este cliente;
-- el servidor devuelve a quien lo cruce.
--------------------------------------------------------------------------------

local muro: Model? = nil
local function actualizarMuro()
	local cf = EstadoJefe:GetAttribute("Barrera")
	if typeof(cf) ~= "CFrame" then
		local viejo = muro
		muro = nil
		if viejo then
			sonar(SONIDOS.fuego, viejo:GetPivot().Position, 1, 0.7)
			for _, p in ipairs(viejo:GetDescendants()) do
				if p:IsA("BasePart") then
					p.CanCollide = false
					TweenService:Create(p, TweenInfo.new(0.8), { Transparency = 1 }):Play()
				elseif p:IsA("ParticleEmitter") then
					p.Enabled = false
				elseif p:IsA("Light") then
					TweenService:Create(p, TweenInfo.new(0.8), { Brightness = 0 }):Play()
				end
			end
			Debris:AddItem(viejo, 1.6)
		end
		return
	end
	if muro then
		return
	end
	local ancho = (EstadoJefe:GetAttribute("AnchoBarrera") :: number?) or 148
	local m = Instance.new("Model")
	m.Name = "MuroEspectral"
	muro = m
	local tope = pieza(Vector3.new(ancho, 60, 2), MORADO, 1, cf * CFrame.new(0, 30, 0))
	tope.CanCollide = true
	tope.Parent = m
	m.PrimaryPart = tope
	local velo = pieza(Vector3.new(ancho, 0.5, 0.3), MORADO, -0.2, cf)
	velo.Material = Enum.Material.ForceField
	velo.Parent = m
	TweenService:Create(velo, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(ancho, 17, 0.3), CFrame = cf * CFrame.new(0, 8.5, 0) }):Play()
	local cristal = pieza(Vector3.new(ancho, 17, 0.1), OSCURO:Lerp(MORADO, 0.5), 1, cf * CFrame.new(0, 8.5, 0))
	cristal.Material = Enum.Material.SmoothPlastic
	cristal.Parent = m
	TweenService:Create(cristal, TweenInfo.new(0.9), { Transparency = 0.78 }):Play()
	local linea = pieza(Vector3.new(ancho, 0.25, 0.7), LILA, 0.15, cf * CFrame.new(0, 0.12, 0))
	linea.Parent = m
	local fuego = Instance.new("ParticleEmitter")
	fuego.Texture = "rbxasset://textures/particles/fire_main.dds"
	fuego.Color = ColorSequence.new(LILA, MORADO)
	fuego.LightEmission = 0.9
	fuego.Rate = 110
	fuego.Lifetime = NumberRange.new(0.8, 1.6)
	fuego.Speed = NumberRange.new(3, 7)
	fuego.EmissionDirection = Enum.NormalId.Top
	fuego.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.6), NumberSequenceKeypoint.new(1, 0.3) })
	fuego.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
	fuego.Parent = linea
	for i = -2, 2 do
		local foco = pieza(Vector3.one * 0.2, MORADO, 1, cf * CFrame.new(i * ancho / 6, 5, 0))
		foco.Parent = m
		local luz = Instance.new("PointLight")
		luz.Color, luz.Range, luz.Brightness = MORADO, 26, 1.6
		luz.Parent = foco
	end
	m.Parent = carpeta
	sonar(SONIDOS.rodar, cf.Position, 1.2, 0.6)
end
EstadoJefe:GetAttributeChangedSignal("Barrera"):Connect(actualizarMuro)
actualizarMuro()

--------------------------------------------------------------------------------
-- Estelas de los filos
--------------------------------------------------------------------------------

local PARES = { { "FiloBase", "Filo" }, { "FiloBaseIzq", "FiloIzq" } }

local function seguirFilos(modelo: Model)
	if modelo:GetAttribute("EncuentroJefe") ~= true then
		return
	end
	local estelas: { Trail } = {}
	local function preparar()
		if #estelas > 0 then
			return
		end
		for _, par in ipairs(PARES) do
			local a, b = modelo:FindFirstChild(par[1], true), modelo:FindFirstChild(par[2], true)
			if a and b and a:IsA("Attachment") and b:IsA("Attachment") then
				local t = Instance.new("Trail")
				t.Name = "EstelaFilo"
				t.Attachment0, t.Attachment1 = a, b
				t.Lifetime = 0.24
				t.LightEmission = 1
				t.FaceCamera = false
				t.Color = ColorSequence.new(LILA, MORADO)
				t.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
				t.Enabled = false
				t.Parent = a.Parent
				table.insert(estelas, t)
			end
		end
	end
	-- La vida de La Parca ya esta en el HUD, y la de un elite no hace falta hasta que le toca pelear
	local function barraEncima()
		local raiz = modelo.PrimaryPart
		for _, bb in ipairs(if raiz then raiz:GetChildren() else {}) do
			if bb:IsA("BillboardGui") and bb:GetAttribute("BarraEstandar") ~= nil then
				bb.Enabled = modelo.Name ~= "JefeParca" and modelo:GetAttribute("Invulnerable") ~= true
			end
		end
	end
	modelo.DescendantAdded:Connect(function(d)
		if d:IsA("BillboardGui") then
			task.defer(barraEncima)
		end
	end)
	modelo:GetAttributeChangedSignal("Invulnerable"):Connect(barraEncima)
	barraEncima()
	local marca = 0
	modelo:GetAttributeChangedSignal("ClipInicio"):Connect(function()
		task.defer(function()
			preparar()
			local nombre = modelo:GetAttribute("ClipIA")
			local evento = ((Datos.EVENTOS :: any)[modelo.Name] or {})[nombre]
			local ritmo = (modelo:GetAttribute("RitmoIA") :: number?) or 1
			marca += 1
			local mia = marca
			for _, t in ipairs(estelas) do
				t.Enabled = false
			end
			if not evento or nombre == "Entrada" or nombre == "Aparicion" or nombre == "Muerte" or nombre == "Transicion" then
				return
			end
			task.wait(math.max(0, (evento.HitStart - 0.18) / ritmo))
			if marca ~= mia then
				return
			end
			for _, t in ipairs(estelas) do
				t.Enabled = true
			end
			task.wait((evento.HitEnd - evento.HitStart + 0.3) / ritmo)
			if marca == mia then
				for _, t in ipairs(estelas) do
					t.Enabled = false
				end
			end
		end)
	end)
end
Workspace.ChildAdded:Connect(function(hijo)
	if hijo:IsA("Model") then
		seguirFilos(hijo)
	end
end)
for _, hijo in ipairs(Workspace:GetChildren()) do
	if hijo:IsA("Model") then
		seguirFilos(hijo)
	end
end

--------------------------------------------------------------------------------
-- HUD del jefe
--------------------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "BarraJefe"
gui.ResetOnSpawn = false
gui.DisplayOrder = 8
gui.Enabled = false
gui.Parent = jugador:WaitForChild("PlayerGui")

local marco = Instance.new("Frame")
marco.Name = "Marco"
marco.AnchorPoint = Vector2.new(0.5, 0)
marco.Position = UDim2.new(0.5, 0, 0, 10)
marco.Size = UDim2.new(0.42, 0, 0, 74)
marco.BackgroundTransparency = 1
marco.Parent = gui
MedievalUI.limitarTamano(marco, Vector2.new(260, 74), Vector2.new(620, 74))

local function texto(nombre: string, pos: UDim2, tam: UDim2, px: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = nombre
	l.Position = pos
	l.Size = tam
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextSize = px
	l.TextColor3 = color
	l.TextStrokeColor3 = Color3.fromRGB(14, 6, 22)
	l.TextStrokeTransparency = 0.25
	l.Text = ""
	l.Parent = marco
	return l
end
local lblNombre = texto("Nombre", UDim2.fromOffset(0, 0), UDim2.new(1, 0, 0, 24), 20, Color3.fromRGB(236, 214, 255))
lblNombre.Font = Enum.Font.Fondamento
lblNombre.TextSize = 26

local fondo = Instance.new("Frame")
fondo.Name = "Fondo"
fondo.Position = UDim2.fromOffset(0, 28)
fondo.Size = UDim2.new(1, 0, 0, 20)
fondo.BackgroundColor3 = Color3.fromRGB(24, 12, 36)
fondo.BorderSizePixel = 0
fondo.Parent = marco
MedievalUI.redondear(fondo, 0.3)
MedievalUI.borde(fondo, Color3.fromRGB(150, 104, 196), 2)
local function relleno(nombre: string, color: Color3): Frame
	local f = Instance.new("Frame")
	f.Name = nombre
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Parent = fondo
	MedievalUI.redondear(f, 0.3)
	return f
end
local retardo = relleno("Retardo", Color3.fromRGB(236, 206, 160)) -- la vida perdida se ve un momento
local barra = relleno("Vida", Color3.fromRGB(255, 255, 255))
local tinte = Instance.new("UIGradient")
tinte.Rotation = 90
tinte.Color = ColorSequence.new(Color3.fromRGB(190, 96, 255), Color3.fromRGB(96, 32, 160))
tinte.Parent = barra
local marcaFase = Instance.new("Frame") -- donde empieza la fase 2
marcaFase.Name = "MarcaFase"
marcaFase.AnchorPoint = Vector2.new(0.5, 0)
marcaFase.Position = UDim2.fromScale(Datos.ENCUENTRO.umbralFase2, 0)
marcaFase.Size = UDim2.new(0, 3, 1, 0)
marcaFase.BackgroundColor3 = Color3.fromRGB(255, 226, 150)
marcaFase.BorderSizePixel = 0
marcaFase.ZIndex = 3
marcaFase.Parent = fondo
local lblVida = texto("TextoVida", UDim2.fromOffset(0, 28), UDim2.new(1, 0, 0, 20), 13, Color3.new(1, 1, 1))
lblVida.ZIndex = 4
local lblEstado = texto("Estado", UDim2.fromOffset(0, 51), UDim2.new(1, 0, 0, 18), 13, Color3.fromRGB(216, 196, 236))

local TEXTO_ESTADO: { [string]: string } = {
	Spawning = "Algo despierta bajo el altar...",
	Boss_Phase1 = "Fase 1",
	Defeated = "Derrotada",
}

local function visible(): boolean
	if EstadoJefe:GetAttribute("Activo") ~= true then
		return false
	end
	local centro, radio = EstadoJefe:GetAttribute("Centro"), EstadoJefe:GetAttribute("Radio")
	local r = jugador.Character and jugador.Character:FindFirstChild("HumanoidRootPart")
	if typeof(centro) == "Vector3" and type(radio) == "number" and r and r:IsA("BasePart") then
		return (r.Position - centro).Magnitude <= radio + 45
	end
	return false
end

local function refrescar()
	gui.Enabled = visible()
	local estado = EstadoJefe:GetAttribute("Estado")
	local elite = EstadoJefe:GetAttribute("Elite")
	local vida = (EstadoJefe:GetAttribute("Vida") :: number?) or 0
	local maxima = (EstadoJefe:GetAttribute("VidaMaxima") :: number?) or 0
	lblNombre.Text = tostring(EstadoJefe:GetAttribute("Nombre") or "La Parca")
	fondo.Visible = maxima > 0
	lblVida.Text = if maxima > 0 then string.format("%d / %d", vida, maxima) else ""
	marcaFase.Visible = estado == "Boss_Phase1"
	local ritmo = (EstadoJefe:GetAttribute("Ritmo") :: number?) or 1
	lblEstado.Text = if estado == "Boss_Phase2"
		then string.format("Fase 2 · Furia %d%%", math.floor(ritmo * 100 + 0.5))
		elseif type(elite) == "number" then string.format("Cortejo de La Parca · %d de %d", elite, #Datos.ENCUENTRO.orden) else TEXTO_ESTADO[tostring(estado)] or ""
	local k = if maxima > 0 then math.clamp(vida / maxima, 0, 1) else 0
	TweenService:Create(barra, TweenInfo.new(0.12), { Size = UDim2.fromScale(k, 1) }):Play()
	TweenService:Create(retardo, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.fromScale(k, 1) }):Play()
end
EstadoJefe.AttributeChanged:Connect(refrescar)
task.spawn(function()
	while true do
		task.wait(0.5)
		if EstadoJefe:GetAttribute("Activo") == true then
			gui.Enabled = visible()
		end
	end
end)
refrescar()
