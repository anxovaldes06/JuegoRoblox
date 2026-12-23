--!strict
-- AnimacionesExtra (solo cliente): voltereta, varita, pico y flauta de pan procedurales para CUALQUIER
-- personaje. (El servidor solo lee de aqui las constantes de duracion.)
--
-- Igual que AnimacionCombate con los tajos: los cambios de juntas que hace un cliente no se replican,
-- asi que cada cliente anima a todos los personajes visibles:
--   * el jugador local se anima al instante desde Voltereta / UsoVarita / UsoPico / UsoFlautaPan;
--   * los demas jugadores se animan desde AnimacionJugadores, que escucha los atributos del Player que
--     publica el servidor: AnimVoltereta = Vector2(seq, tipo) (SistemaCombate), AnimVarita = seq
--     (SistemaAlquimista), AnimSeta = seq (MisionMineroService), AnimPico y AnimFlautaPan = Vector2(seq, procedural) (SistemaNPCsChozas).
-- Cada reproduccion es por (personaje, fuente): nunca toca otro personaje y al terminar o cortarse
-- limpia SOLO su fuente en AnimacionJugador (las juntas vuelven al reposo/Animator).
-- Si se configura un AnimationId real en los LocalScripts se usa el Animator (que ya se replica solo).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local AnimacionJugador = require(ReplicatedStorage:WaitForChild("AnimacionJugador"))

local AnimacionesExtra = {}

AnimacionesExtra.TIPOS_VOLTERETA = { "Adelante", "Atras", "Izquierda", "Derecha" }
AnimacionesExtra.DURACION_VOLTERETA = 0.5
AnimacionesExtra.DURACION_VARITA = 4
AnimacionesExtra.NOMBRE_VARITA = "VaritaBurbujas"
AnimacionesExtra.DURACION_PICO = 0.8
AnimacionesExtra.IMPACTO_PICO = 0.5 -- fraccion de DURACION_PICO en la que la punta golpea (servidor: mineria)
AnimacionesExtra.NOMBRE_PICO = "Pico"
-- Agarre del Pico (Tool.Grip). RECTO (2026-12-01): mango casi vertical con la cabeza arriba y la punta al
-- frente, 7 grados hacia fuera. Medido en Studio sobre un R15 con la pose de herramienta: con el agarre
-- anterior (-75 grados) el mango quedaba tumbado a lo largo del antebrazo y la cabeza y la pala se metian en
-- el brazo (~2000 puntos del pico dentro de mano/antebrazo/brazo); con este, 0 en brazo y antebrazo y 0.16
-- studs de holgura entre el mango y el antebrazo.
AnimacionesExtra.GRIP_PICO = CFrame.new(0, -0.35, 0) * CFrame.fromEulerAnglesXYZ(math.rad(-2), math.rad(4), math.rad(7))
-- Agarre con el que se midieron las poses del golpe (alzado e impacto): durante el picado el C1 del RightGrip
-- se lleva a este agarre segun el peso de la pose y vuelve al recto al terminar (solo en cada cliente).
AnimacionesExtra.GRIP_PICO_GOLPE = CFrame.new(0, -0.35, 0) * CFrame.Angles(math.rad(-75), 0, 0)
AnimacionesExtra.DURACION_FLAUTA = 4.5
AnimacionesExtra.ENTRADA_FLAUTA = 0.12 -- fraccion: tiempo de llevarla a la boca (y de bajarla al final)
AnimacionesExtra.NOMBRE_FLAUTA = "FlautaDePan"

-- (2026-12-23) DASH SOMBRIO del Vestido de la Parca: teletransporte corto entre humo negro. Lo ejecuta Voltereta (el
-- mismo sitio que la esquiva) y lo cobra SistemaCombate (remote DashSombra).
AnimacionesExtra.DASH = {
	distancia = 16, -- studs: lo mismo que avanza una voltereta, pero al instante
	minimo = 4, -- con menos sitio libre no se hace (ni se cobra)
	enfriamiento = 7, -- s (la voltereta: 1.5)
	estamina = 25, -- la voltereta: 18
	esquiva = 0.35, -- s de esquiva frente a La Parca y su cortejo (la voltereta: 0.45)
	pieza = "ArmaduraParca_Coraza", -- modelo que viste el servidor: si esta en el personaje, hay dash
}

-- Melodia de la flauta: pistas de la Creator Store con licencia (APM, publicas). Se prueban en orden:
-- si una no carga a tiempo o falla, se usa la siguiente; si fallan todas solo se ven las notas.
AnimacionesExtra.SONIDOS_FLAUTA = {
	{ id = "rbxassetid://1844421251", volumen = 0.75, inicio = 0 }, -- "Panflute" (Lars-Luis Linek, 6 s)
	{ id = "rbxassetid://1844421254", volumen = 0.75, inicio = 0 }, -- "Panflute" (variante, 6 s)
	{ id = "rbxassetid://1845412620", volumen = 0.6, inicio = 0 }, -- "Pan Pipes Of Joy" (29 s)
}
local ESPERA_CARGA_SONIDO = 2.5 -- s maximos esperando a que cargue una pista antes de probar otra

-- Una reproduccion activa por personaje y fuente ("voltereta" / "varita" / "pico" / "flauta")
local activas: { [Model]: { [string]: RBXScriptConnection } } = {}
-- Agarres de la flauta modificados (Weld RightGrip -> C1 original) para restaurarlos al terminar
local agarres: { [Model]: { weld: Weld, c1: CFrame } } = {}

local function restaurarAgarre(personaje: Model)
	local a = agarres[personaje]
	if a then
		agarres[personaje] = nil
		if a.weld.Parent then
			a.weld.C1 = a.c1
		end
	end
end

-- RightGrip (Weld de la mano derecha) que sujeta la Tool `nombre`, o nil.
local function agarreDeTool(personaje: Model, nombre: string): Weld?
	local mano = personaje:FindFirstChild("RightHand") or personaje:FindFirstChild("Right Arm")
	local w = mano and mano:FindFirstChild("RightGrip")
	if w and w:IsA("Weld") and w.Part1 and w.Part1.Parent and w.Part1.Parent.Name == nombre then
		return w
	end
	return nil
end

-- Pico: C1 del agarre entre el recto (peso 0) y el del golpe (peso 1)
local function agarrePico(personaje: Model, peso: number)
	local w = agarreDeTool(personaje, AnimacionesExtra.NOMBRE_PICO)
	if w then
		w.C1 = AnimacionesExtra.GRIP_PICO:Lerp(AnimacionesExtra.GRIP_PICO_GOLPE, math.clamp(peso, 0, 1))
	end
end

-- Riendas de la montura (las crea ponerRiendas, mas abajo). Mientras la flauta o el pico llevan la mano
-- izquierda a la boca o al mango se ocultan: si no, la rienda se estiraba desde el bocado hasta la cara.
local NOMBRE_RIENDAS = "RiendasMontura"
local function riendasVisibles(personaje: Model, visibles: boolean)
	local carpeta = personaje:FindFirstChild(NOMBRE_RIENDAS)
	if carpeta then
		for _, b in ipairs(carpeta:GetChildren()) do
			if b:IsA("Beam") and b.Enabled ~= visibles then
				b.Enabled = visibles
			end
		end
	end
end

local function detener(personaje: Model, fuente: string)
	local porFuente = activas[personaje]
	local c = porFuente and porFuente[fuente]
	if c then
		c:Disconnect()
		porFuente[fuente] = nil
		if next(porFuente) == nil then
			activas[personaje] = nil
		end
	end
	if fuente == "flauta" then
		restaurarAgarre(personaje)
		riendasVisibles(personaje, true)
	elseif fuente == "pico" then
		agarrePico(personaje, 0) -- vuelve al agarre recto
		riendasVisibles(personaje, true)
	end
	AnimacionJugador.limpiarFuente(personaje, fuente)
end

-- Reproduce 'pose(personaje, u)' con u = 0..1 durante 'duracion' segundos. 'seguir' permite cortarla.
local function reproducir(personaje: Model, fuente: string, duracion: number, pose: (Model, number) -> (), seguir: ((Model, number) -> boolean)?)
	detener(personaje, fuente)
	local inicio = os.clock()
	local conexion: RBXScriptConnection
	conexion = RunService.RenderStepped:Connect(function()
		local u = (os.clock() - inicio) / duracion
		if u >= 1 or not personaje.Parent or (seguir and not seguir(personaje, u)) then
			detener(personaje, fuente)
			return
		end
		pose(personaje, u)
	end)
	local porFuente = activas[personaje]
	if not porFuente then
		porFuente = {}
		activas[personaje] = porFuente
	end
	porFuente[fuente] = conexion
end

local function suave(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function salida(t: number): number -- arranca rapido y frena (ease-out)
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) ^ 3
end

local function entrada(t: number): number -- arranca lento y acelera (ease-in): golpes con peso
	t = math.clamp(t, 0, 1)
	return t * t * t
end

-- ¿Va a caballo (o sentado)? Las poses con piernas (pico, flauta) no las mueven entonces: se sumaban a la
-- pose de jinete y las piernas atravesaban el caballo.
local function vaMontado(personaje: Model): boolean
	local jugador = Players:GetPlayerFromCharacter(personaje)
	if jugador and jugador:GetAttribute("Montado") == true then
		return true
	end
	local hum = personaje:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.SeatPart ~= nil
end

-- La fuente toma el control de las juntas (ver AnimacionJugador.dominar) y anula el Animator en ellas
local function controlarJuntas(personaje: Model, fuente: string, juntas: { string }, peso: number)
	for _, j in ipairs(juntas) do
		AnimacionJugador.anularAnimador(personaje, fuente, j, peso)
		AnimacionJugador.dominar(personaje, fuente, j, peso)
	end
end

local function mezclar(a: { [string]: number }, b: { [string]: number }, k: number): { [string]: number }
	local r: { [string]: number } = {}
	for clave, v in pairs(a) do
		r[clave] = v + ((b[clave] or 0) - v) * k
	end
	return r
end

--------------------------------------------------------------------------------
-- DASH SOMBRIO: silueta negra que se deshace en el origen, estela y nube de humo en los dos extremos
--------------------------------------------------------------------------------

local HUMO_NEGRO = ColorSequence.new(Color3.fromRGB(14, 11, 20), Color3.fromRGB(44, 26, 64))

local function nubeNegra(punto: Vector3, cantidad: number, tam: number, vida: number)
	local ancla = Instance.new("Part")
	ancla.Name = "HumoDash"
	ancla.Anchored, ancla.CanCollide, ancla.CanTouch, ancla.CanQuery = true, false, false, false
	ancla.Transparency = 1
	ancla.Size = Vector3.new(2, 4, 2)
	ancla.CFrame = CFrame.new(punto)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = HUMO_NEGRO
	e.LightEmission, e.LightInfluence = 0, 0.4
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, tam * 0.5), NumberSequenceKeypoint.new(0.3, tam), NumberSequenceKeypoint.new(1, tam * 1.5) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.5, 0.45), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(vida * 0.6, vida)
	e.Speed = NumberRange.new(1, 5)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 3
	e.Acceleration = Vector3.new(0, 2.5, 0)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-70, 70)
	e.Parent = ancla
	ancla.Parent = workspace
	e:Emit(cantidad)
	Debris:AddItem(ancla, vida + 0.3)
	return ancla
end

-- origen / destino: posicion de la raiz antes y despues. Se llama con el personaje aun en el origen (jugador local) o
-- ya movido (los demas): la silueta se coloca siempre en el origen.
function AnimacionesExtra.dashSombra(personaje: Model, origen: Vector3, destino: Vector3)
	local raiz = personaje:FindFirstChild("HumanoidRootPart")
	if raiz and raiz:IsA("BasePart") then
		local desplaza = origen - raiz.Position
		for _, p in ipairs(personaje:GetChildren()) do
			if p:IsA("BasePart") and p ~= raiz then
				local s = Instance.new("Part")
				s.Name = "SiluetaDash"
				s.Anchored, s.CanCollide, s.CanTouch, s.CanQuery, s.CastShadow = true, false, false, false, false
				s.Material = Enum.Material.SmoothPlastic
				s.Color = Color3.fromRGB(12, 9, 18)
				s.Transparency = 0.25
				s.Size = p.Size * 1.08
				s.CFrame = p.CFrame + desplaza
				s.Parent = workspace
				TweenService:Create(s, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Transparency = 1,
					Size = s.Size * 0.6,
					CFrame = s.CFrame + Vector3.new(0, 0.8, 0),
				}):Play()
				Debris:AddItem(s, 0.5)
			end
		end
	end
	local ancla = nubeNegra(origen, 26, 3.4, 0.9)
	for i = 1, 4 do
		nubeNegra(origen:Lerp(destino, i / 5), 5, 2.2, 0.55)
	end
	nubeNegra(destino, 16, 2.6, 0.6)
	local sonido = Instance.new("Sound")
	sonido.SoundId = "rbxasset://sounds/swordslash.wav"
	sonido.PlaybackSpeed = 0.55
	sonido.Volume = 0.6
	sonido.RollOffMaxDistance = 90
	sonido.Parent = ancla
	sonido:Play()
end

--------------------------------------------------------------------------------
-- VOLTERETA: giro completo de la raiz con el cuerpo encogido
--------------------------------------------------------------------------------

local function poseVoltereta(personaje: Model, tipo: string, u: number)
	local e = 1 - (1 - u) * (1 - u) -- arranca rapido y frena
	local w = math.sin(math.pi * u) -- encogido: 0 -> 1 -> 0
	local giro = 2 * math.pi * e
	local rot: CFrame
	if tipo == "Atras" then
		rot = CFrame.Angles(giro, 0, 0)
	elseif tipo == "Izquierda" then
		rot = CFrame.Angles(0, 0, giro)
	elseif tipo == "Derecha" then
		rot = CFrame.Angles(0, 0, -giro)
	else
		rot = CFrame.Angles(-giro, 0, 0)
	end
	local F = "voltereta"
	AnimacionJugador.establecer(personaje, F, "Raiz", CFrame.new(0, -1.7 * w, 0) * rot)
	AnimacionJugador.establecer(personaje, F, "Cuello", CFrame.Angles(-0.5 * w, 0, 0))
	AnimacionJugador.establecer(personaje, F, "Cintura", CFrame.Angles(-0.35 * w, 0, 0))
	for _, lado in ipairs({ "Der", "Izq" }) do
		AnimacionJugador.establecer(personaje, F, "Cadera" .. lado, CFrame.Angles(1.5 * w, 0, 0))
		AnimacionJugador.establecer(personaje, F, "Rodilla" .. lado, CFrame.Angles(-1.9 * w, 0, 0))
		AnimacionJugador.establecer(personaje, F, "Hombro" .. lado, CFrame.Angles(0.9 * w, 0, 0))
		AnimacionJugador.establecer(personaje, F, "Codo" .. lado, CFrame.Angles(1.2 * w, 0, 0))
		for _, j in ipairs({ "Cadera", "Rodilla", "Hombro", "Codo" }) do
			AnimacionJugador.anularAnimador(personaje, F, j .. lado, w)
		end
	end
end

-- tipo: "Adelante" | "Atras" | "Izquierda" | "Derecha" (o su indice 1..4)
function AnimacionesExtra.voltereta(personaje: Model, tipo: string | number)
	local nombre = if type(tipo) == "number" then AnimacionesExtra.TIPOS_VOLTERETA[tipo] or "Adelante" else tipo
	reproducir(personaje, "voltereta", AnimacionesExtra.DURACION_VOLTERETA, function(p, u)
		poseVoltereta(p, nombre, u)
	end)
end

--------------------------------------------------------------------------------
-- VARITA DE BURBUJAS (2026-12-23): fotogramas clave (fraccion de DURACION_VARITA)
--   subir la varita ante la boca -> coger aire -> soplar (salen burbujas del aro) -> otra vez -> bajarla.
--   Pose "SOPLA" calculada con las juntas del R15: el aro queda a 0.55 studs de la boca, vertical y de cara a ella.
--------------------------------------------------------------------------------

type Pose = { [string]: number }

local REPOSO: Pose = { w = 0, giro = 0, alza = 0, codo = 0, muneca = 0, cuello = 0, pecho = 0 }
-- cuello/pecho positivos = cabeza y pecho hacia arriba (rotacion en X de la junta)
local AIRE: Pose = { w = 1, giro = 1.0, alza = 0.5, codo = 0.45, muneca = 0.5, cuello = 0.16, pecho = 0.08 }
local SOPLA: Pose = { w = 1, giro = 1.05, alza = 0.49, codo = 0.54, muneca = 0.48, cuello = -0.05, pecho = -0.05 }

local FOTOGRAMAS: { { any } } = {
	{ 0.0, REPOSO },
	{ 0.12, AIRE },
	{ 0.2, AIRE },
	{ 0.26, SOPLA },
	{ 0.46, SOPLA },
	{ 0.55, AIRE },
	{ 0.6, AIRE },
	{ 0.66, SOPLA },
	{ 0.88, SOPLA },
	{ 1.0, REPOSO },
}
-- Mientras sopla salen burbujas del aro
local SOPLIDOS = { { 0.27, 0.45 }, { 0.67, 0.87 } }
local CADA_BURBUJA = 0.085 -- s
local COLORES_BURBUJA = { Color3.fromRGB(150, 225, 255), Color3.fromRGB(255, 180, 236), Color3.fromRGB(200, 170, 255), Color3.fromRGB(190, 255, 226) }

local function poseEn(u: number, fotogramas: { { any } }): Pose
	for i = 1, #fotogramas - 1 do
		local t0, p0 = fotogramas[i][1], fotogramas[i][2]
		local t1, p1 = fotogramas[i + 1][1], fotogramas[i + 1][2]
		if u <= t1 then
			local k = math.clamp((u - t0) / math.max(1e-3, t1 - t0), 0, 1)
			return mezclar(p0, p1, suave(k))
		end
	end
	return REPOSO
end

local function poseVarita(personaje: Model, u: number)
	local p = poseEn(u, FOTOGRAMAS)
	local F = "varita"
	AnimacionJugador.establecer(personaje, F, "HombroDer", CFrame.Angles(0, p.giro, 0) * CFrame.Angles(p.alza, 0, 0))
	AnimacionJugador.establecer(personaje, F, "CodoDer", CFrame.Angles(p.codo, 0, 0))
	AnimacionJugador.establecer(personaje, F, "MunecaDer", CFrame.Angles(p.muneca, 0, 0))
	AnimacionJugador.establecer(personaje, F, "Cuello", CFrame.Angles(p.cuello, 0, 0))
	AnimacionJugador.establecer(personaje, F, "Cintura", CFrame.Angles(p.pecho, 0, 0))
	-- Pose medida desde el brazo en reposo: a caballo sustituye al brazo de jinete en vez de sumarse
	controlarJuntas(personaje, F, { "HombroDer", "CodoDer", "MunecaDer" }, p.w)
end

-- Una burbuja: crece en el aro, flota hacia delante y arriba y estalla
local function burbuja(origen: Vector3, frente: Vector3)
	local tam = 0.22 + math.random() * 0.4
	local b = Instance.new("Part")
	b.Name = "Burbuja"
	b.Shape = Enum.PartType.Ball
	b.Anchored, b.CanCollide, b.CanTouch, b.CanQuery, b.CastShadow = true, false, false, false, false
	b.Material = Enum.Material.SmoothPlastic
	b.Color = COLORES_BURBUJA[math.random(#COLORES_BURBUJA)]
	b.Transparency = 0.5
	b.Reflectance = 0.15
	b.Size = Vector3.one * 0.08
	b.Position = origen
	b.Parent = workspace
	local vida = 1.6 + math.random() * 1.4
	local lateral = frente:Cross(Vector3.yAxis)
	local destino = origen + frente * (2.5 + math.random() * 3.5) + lateral * (math.random() - 0.5) * 3 + Vector3.new(0, 0.8 + math.random() * 2.2, 0)
	TweenService:Create(b, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = Vector3.one * tam }):Play()
	TweenService:Create(b, TweenInfo.new(vida, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = destino }):Play()
	task.delay(vida, function()
		if b.Parent then
			TweenService:Create(b, TweenInfo.new(0.12), { Size = Vector3.one * tam * 1.5, Transparency = 1 }):Play()
		end
	end)
	Debris:AddItem(b, vida + 0.15)
end

-- Se corta sola si el personaje deja de llevar la varita en la mano
function AnimacionesExtra.soplarBurbujas(personaje: Model)
	local ultima = 0
	reproducir(personaje, "varita", AnimacionesExtra.DURACION_VARITA, function(p, u)
		poseVarita(p, u)
		for _, v in ipairs(SOPLIDOS) do
			if u >= v[1] and u <= v[2] and os.clock() - ultima >= CADA_BURBUJA then
				ultima = os.clock()
				local varita = p:FindFirstChild(AnimacionesExtra.NOMBRE_VARITA)
				local handle = varita and varita:FindFirstChild("Handle")
				local aro = handle and handle:FindFirstChild("Aro")
				local cabeza = p:FindFirstChild("Head")
				if aro and aro:IsA("Attachment") and cabeza and cabeza:IsA("BasePart") then
					burbuja(aro.WorldPosition, cabeza.CFrame.LookVector)
				end
			end
		end
	end, function(p, u)
		return u < 0.05 or p:FindFirstChild(AnimacionesExtra.NOMBRE_VARITA) ~= nil
	end)
end

--------------------------------------------------------------------------------
-- SETA MISTERIOSA (2026-12-22): se la lleva a la boca derecha, da dos mordiscos (la cabeza baja a por ella y vuelve),
-- mastica con la mejilla y se queda un instante mirando al cielo cuando sube el mareo. Mismas juntas que la varita.
--------------------------------------------------------------------------------

AnimacionesExtra.DURACION_SETA = 2.4
AnimacionesExtra.MORDISCO_SETA = 0.36 -- fraccion en la que cae el primer mordisco (el servidor enciende entonces el mareo)
AnimacionesExtra.NOMBRE_SETA = "SetaMisteriosa"

-- Angulos medidos en Play sobre el avatar: en SETA_BOCA la tapa queda a 0,1 studs de la boca y casi vertical.
local SETA_ACERCA: Pose = { w = 1, giro = 1.05, alza = 0.3, codo = 1.2, muneca = -0.1, cuello = 0.08, pecho = 0.05 }
local SETA_BOCA: Pose = { w = 1, giro = 1.2, alza = 0.6, codo = 1.2, muneca = 0, cuello = -0.12, pecho = -0.05 }
local SETA_MASTICA: Pose = { w = 1, giro = 1.0, alza = 0.3, codo = 1.15, muneca = -0.05, cuello = 0.08, pecho = 0.02 }
local SETA_UY: Pose = { w = 1, giro = 0.6, alza = 0.3, codo = 1.0, muneca = 0, cuello = 0.38, pecho = 0.12 }

local FOTOGRAMAS_SETA: { { any } } = {
	{ 0.0, REPOSO },
	{ 0.2, SETA_ACERCA },
	{ 0.32, SETA_ACERCA },
	{ 0.36, SETA_BOCA },
	{ 0.44, SETA_MASTICA },
	{ 0.54, SETA_MASTICA },
	{ 0.6, SETA_BOCA },
	{ 0.68, SETA_MASTICA },
	{ 0.8, SETA_UY },
	{ 0.9, SETA_UY },
	{ 1.0, REPOSO },
}
local MORDISCOS_SETA = { 0.36, 0.6 }

local function poseSeta(personaje: Model, u: number)
	local p = poseEn(u, FOTOGRAMAS_SETA)
	local F = "seta"
	-- masticar: la cabeza sube y baja deprisa entre los dos mordiscos y despues del segundo
	local mastica = if u > 0.42 and u < 0.8 then math.sin(u * AnimacionesExtra.DURACION_SETA * 24) * 0.05 else 0
	AnimacionJugador.establecer(personaje, F, "HombroDer", CFrame.Angles(0, p.giro, 0) * CFrame.Angles(p.alza, 0, 0))
	AnimacionJugador.establecer(personaje, F, "CodoDer", CFrame.Angles(p.codo, 0, 0))
	AnimacionJugador.establecer(personaje, F, "MunecaDer", CFrame.Angles(p.muneca, 0, 0))
	AnimacionJugador.establecer(personaje, F, "Cuello", CFrame.Angles(p.cuello + mastica, 0, 0))
	AnimacionJugador.establecer(personaje, F, "Cintura", CFrame.Angles(p.pecho, 0, 0))
	controlarJuntas(personaje, F, { "HombroDer", "CodoDer", "MunecaDer" }, p.w)
end

-- Migas de colores y crujido en la boca
local function mordisco(personaje: Model)
	local cabeza = personaje:FindFirstChild("Head")
	if not cabeza or not cabeza:IsA("BasePart") then
		return
	end
	local boca = Instance.new("Attachment")
	boca.Name = "BocadoSeta"
	boca.Position = Vector3.new(0, -cabeza.Size.Y * 0.25, -cabeza.Size.Z * 0.55)
	boca.Parent = cabeza
	local migas = Instance.new("ParticleEmitter")
	migas.Texture = "rbxasset://textures/particles/SquareParticle.png"
	migas.Color = ColorSequence.new(Color3.fromRGB(170, 84, 206), Color3.fromRGB(236, 224, 198))
	migas.Lifetime = NumberRange.new(0.4, 0.8)
	migas.Speed = NumberRange.new(2, 5)
	migas.SpreadAngle = Vector2.new(60, 60)
	migas.EmissionDirection = Enum.NormalId.Front
	migas.Acceleration = Vector3.new(0, -22, 0)
	migas.Rotation = NumberRange.new(0, 360)
	migas.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.11), NumberSequenceKeypoint.new(1, 0.04) })
	migas.Enabled = false
	migas.Parent = boca
	migas:Emit(14)
	local s = Instance.new("Sound")
	s.SoundId = "rbxasset://sounds/action_footsteps_plastic.mp3" -- incluido en el cliente; agudo y corto suena a crujido
	s.TimePosition = 0.05
	s.PlaybackSpeed = 1.9 + math.random() * 0.3
	s.Volume = 0.7
	s.RollOffMaxDistance = 40
	s.Parent = boca
	s:Play()
	task.delay(0.22, function()
		s:Stop()
	end)
	Debris:AddItem(boca, 1.2)
end

-- Se corta sola si deja de llevar la seta en la mano
function AnimacionesExtra.comerSeta(personaje: Model)
	local dados = 0
	reproducir(personaje, "seta", AnimacionesExtra.DURACION_SETA, function(p, u)
		poseSeta(p, u)
		local siguiente = MORDISCOS_SETA[dados + 1]
		if siguiente and u >= siguiente then
			dados += 1
			mordisco(p)
		end
	end, function(p, u)
		return u < 0.05 or p:FindFirstChild(AnimacionesExtra.NOMBRE_SETA) ~= nil
	end)
end

--------------------------------------------------------------------------------
-- VENENO (2026-12-23): encorvado y tambaleandose; cada dano da un espasmo. EfectoVeneno la llama cada fotograma con
-- peso 0..1 (entrada y salida) y espasmo 1 -> 0. Se suma a la animacion de andar; con el brazo libre la mano va a la tripa.
--------------------------------------------------------------------------------

function AnimacionesExtra.posarVeneno(personaje: Model, peso: number, espasmo: number, tiempo: number, brazoLibre: boolean)
	local F = "veneno"
	if peso <= 0 then
		AnimacionJugador.limpiarFuente(personaje, F)
		return
	end
	local vaiven = math.sin(tiempo * 2.3)
	local jadeo = math.sin(tiempo * 5.2)
	local doblar = 0.2 + 0.03 * jadeo + 0.22 * espasmo
	AnimacionJugador.establecer(personaje, F, "Cintura", CFrame.Angles(-doblar * peso, 0.05 * vaiven * peso, 0.09 * vaiven * peso))
	AnimacionJugador.establecer(personaje, F, "Cuello", CFrame.Angles((-0.16 - 0.12 * espasmo) * peso, 0, 0.1 * math.sin(tiempo * 1.7 + 0.8) * peso))
	if brazoLibre then
		AnimacionJugador.establecer(personaje, F, "HombroIzq", CFrame.Angles(0, -1.2 * peso, 0) * CFrame.Angles(-0.2 * peso, 0, 0))
		AnimacionJugador.establecer(personaje, F, "CodoIzq", CFrame.Angles(0.9 * peso, 0, 0))
	else
		AnimacionJugador.establecer(personaje, F, "HombroIzq", nil)
		AnimacionJugador.establecer(personaje, F, "CodoIzq", nil)
	end
	local control = if brazoLibre then peso else 0
	AnimacionJugador.anularAnimador(personaje, F, "HombroIzq", control)
	AnimacionJugador.anularAnimador(personaje, F, "CodoIzq", control)
end

--------------------------------------------------------------------------------
-- PICO DE MINERO: anticipacion (lo alza a dos manos por encima de la cabeza arqueando la espalda)
-- -> golpe seco que acelera hasta el suelo (ease-in) con flexion de piernas -> retemblor del impacto
-- -> recuperacion. El impacto cae en IMPACTO_PICO (el servidor pica la veta en ese instante).
--------------------------------------------------------------------------------

-- Angulos MEDIDOS en Studio (rig R15 con AnimationConstraint, Pico equipado; posiciones respecto al
-- HumanoidRootPart, suelo en y = -3.0, cabeza del jugador en y = +1.5):
--   * El mango apunta en sentido contrario al antebrazo: con el brazo recto hacia arriba la cabeza del pico
--     quedaba colgando por la espalda. Con muneca -1.6 la cabeza del pico queda arriba y detras.
--   * "lat" es la rotacion lateral del hombro (eje Z del torso): junta las manos sobre el mango.
--   * Alzado: manos sobre la cabeza (y 1.8), cabeza del pico detras y arriba (y 1.6, z +2.2), mano
--     izquierda a 0.5 studs del mango.
--   * Impacto: punta del pico a 0.2 del suelo y 1.6 por delante; mano izquierda a 0.76 del mango.
local PICO_REPOSO: Pose = {
	w = 0, lat = 0, alza = 0, codo = 0, muneca = 0, izqLat = 0, izqAlza = 0, izqCodo = 0,
	cintura = 0, yaw = 0, cuello = 0, flex = 0, paso = 0,
}
-- Recoge el pico a dos manos delante del pecho y carga el peso
local PICO_CARGA: Pose = {
	w = 1, lat = 0.4, alza = 1.6, codo = 1.0, muneca = -0.8, izqLat = -0.4, izqAlza = 1.5, izqCodo = 0.8,
	cintura = 0.1, yaw = -0.12, cuello = 0.05, flex = 0.3, paso = 0,
}
-- Punto mas alto: pico por encima y detras de la cabeza, espalda arqueada
local PICO_ALZADO: Pose = {
	w = 1, lat = 0.8, alza = 3.0, codo = 0.3, muneca = -1.6, izqLat = -0.8, izqAlza = 3.0, izqCodo = 0.5,
	cintura = 0.3, yaw = -0.08, cuello = 0.2, flex = 0.15, paso = 0.1,
}
-- Impacto: brazos hacia el suelo, tronco volcado hacia delante, rodillas flexionadas y paso al frente
local PICO_IMPACTO: Pose = {
	w = 1, lat = -0.6, alza = 0.4, codo = 0, muneca = -1.3, izqLat = 1.5, izqAlza = 0.45, izqCodo = 0,
	cintura = -0.5, yaw = 0.06, cuello = -0.3, flex = 0.85, paso = 0.55,
}

local FIN_CARGA = 0.16
local FIN_ALZADO = 0.38
local FIN_RETEMBLOR = 0.66

local function posePicoEn(u: number): (Pose, number)
	local impacto = AnimacionesExtra.IMPACTO_PICO
	if u < FIN_CARGA then
		return mezclar(PICO_REPOSO, PICO_CARGA, salida(u / FIN_CARGA)), 0
	elseif u < FIN_ALZADO then
		return mezclar(PICO_CARGA, PICO_ALZADO, suave((u - FIN_CARGA) / (FIN_ALZADO - FIN_CARGA))), 0
	elseif u < impacto then
		-- el golpe acelera: lento al principio, maxima velocidad al llegar al suelo
		return mezclar(PICO_ALZADO, PICO_IMPACTO, entrada((u - FIN_ALZADO) / (impacto - FIN_ALZADO))), 0
	elseif u < FIN_RETEMBLOR then
		-- el impacto se sostiene y retiembla (vibracion amortiguada)
		local t = (u - impacto) / (FIN_RETEMBLOR - impacto)
		local temblor = math.sin(t * math.pi * 7) * (1 - t) ^ 2
		return PICO_IMPACTO, temblor
	end
	return mezclar(PICO_IMPACTO, PICO_REPOSO, suave((u - FIN_RETEMBLOR) / (1 - FIN_RETEMBLOR))), 0
end

-- A caballo (2026-12-04): el golpe de a pie acababa en el suelo justo delante del jinete, es decir, DENTRO
-- del cuello del caballo. Montado se pica hacia el costado derecho: el tronco gira y se ladea hacia fuera y
-- se vuelca menos hacia delante, asi la punta baja por fuera del flanco (y del pie del estribo).
local PICO_SILLA_GIRO = math.rad(55) -- giro del tronco hacia la derecha
local PICO_SILLA_LADEO = math.rad(16) -- ladeo del tronco hacia la derecha
local PICO_SILLA_VUELCO = 0.55 -- fraccion del vuelco hacia delante de a pie que se conserva

local function posePico(personaje: Model, u: number)
	local p, temblor = posePicoEn(u)
	local F = "pico"
	local rig = AnimacionJugador.obtener(personaje)
	local r15 = rig ~= nil and rig.r15
	local montado = vaMontado(personaje)
	local alza = p.alza + 0.08 * temblor
	AnimacionJugador.establecer(personaje, F, "HombroDer", CFrame.Angles(0, 0, p.lat) * CFrame.Angles(alza, 0, 0))
	AnimacionJugador.establecer(personaje, F, "CodoDer", CFrame.Angles(p.codo, 0, 0))
	AnimacionJugador.establecer(personaje, F, "MunecaDer", CFrame.Angles(p.muneca + 0.12 * temblor, 0, 0))
	-- La mano izquierda agarra el mango (pico a dos manos)
	AnimacionJugador.establecer(personaje, F, "HombroIzq", CFrame.Angles(0, 0, p.izqLat) * CFrame.Angles(p.izqAlza + 0.08 * temblor, 0, 0))
	AnimacionJugador.establecer(personaje, F, "CodoIzq", CFrame.Angles(p.izqCodo, 0, 0))
	if montado then
		local giro = PICO_SILLA_GIRO * p.w
		AnimacionJugador.establecer(
			personaje,
			F,
			"Cintura",
			CFrame.Angles(0, -giro, -PICO_SILLA_LADEO * p.w) * CFrame.Angles(p.cintura * PICO_SILLA_VUELCO - 0.04 * temblor, p.yaw, 0)
		)
		-- la cabeza sigue mirando algo mas al frente que el tronco
		AnimacionJugador.establecer(personaje, F, "Cuello", CFrame.Angles(p.cuello, giro * 0.35 - p.yaw * 0.5, 0))
	else
		AnimacionJugador.establecer(personaje, F, "Cintura", CFrame.Angles(p.cintura - 0.04 * temblor, p.yaw, 0))
		AnimacionJugador.establecer(personaje, F, "Cuello", CFrame.Angles(p.cuello, -p.yaw * 0.5, 0))
	end
	-- A caballo las piernas siguen en los estribos (la flexion y el paso al frente las metian en el caballo)
	if r15 and not montado then
		local a = 0.47 * p.flex
		AnimacionJugador.establecer(personaje, F, "Raiz", CFrame.new(0, -0.22 * p.flex - 0.04 * math.abs(temblor), -0.25 * p.paso))
		AnimacionJugador.establecer(personaje, F, "CaderaDer", CFrame.Angles(a + 0.35 * p.paso, 0, 0))
		AnimacionJugador.establecer(personaje, F, "CaderaIzq", CFrame.Angles(a - 0.25 * p.paso, 0, 0))
		AnimacionJugador.establecer(personaje, F, "RodillaDer", CFrame.Angles(-2 * a - 0.2 * p.paso, 0, 0))
		AnimacionJugador.establecer(personaje, F, "RodillaIzq", CFrame.Angles(-2 * a, 0, 0))
		AnimacionJugador.establecer(personaje, F, "TobilloDer", CFrame.Angles(a - 0.1 * p.paso, 0, 0))
		AnimacionJugador.establecer(personaje, F, "TobilloIzq", CFrame.Angles(a + 0.2 * p.paso, 0, 0))
	end
	controlarJuntas(personaje, F, { "HombroDer", "CodoDer", "MunecaDer", "HombroIzq", "CodoIzq" }, p.w)
	riendasVisibles(personaje, p.w < 0.05)
	-- Las poses del golpe se midieron con GRIP_PICO_GOLPE: el agarre gira a la vez que entra la pose
	agarrePico(personaje, p.w)
end

function AnimacionesExtra.picar(personaje: Model)
	reproducir(personaje, "pico", AnimacionesExtra.DURACION_PICO, posePico, function(p, u)
		return u < 0.05 or p:FindFirstChild(AnimacionesExtra.NOMBRE_PICO) ~= nil
	end)
end

--------------------------------------------------------------------------------
-- FLAUTA DE PAN: se lleva a los LABIOS con las dos manos y se toca con un leve balanceo.
--   * Brazos: codos bajos y abiertos, antebrazos subiendo hacia la cara; cada mano agarra un lateral de
--     la hilera de tubos, justo por debajo de la boca, sin que la flauta atraviese manos ni antebrazos.
--   * La propia flauta se ancla a la boca: cada frame se ajusta (solo en este cliente) el C1 del Weld
--     RightGrip para que las boquillas queden justo bajo el labio inferior, con los tubos verticales y la
--     hilera de cañas de lado a lado. Asi queda en la boca sea cual sea el tamaño del avatar.
--   * Al tocar: la flauta se desliza de un lado a otro por los labios (cambio de caña), cabeceo al
--     ritmo y vaiven suave del torso.
--------------------------------------------------------------------------------

local ALTURA_BOQUILLAS = 0.92 -- y (en el Handle) de las boquillas de la flauta (ModelosEquipo: yTop + margen)
local INCLINACION_FLAUTA = math.rad(12) -- la parte baja de los tubos se separa del pecho
local DESLIZ_FLAUTA = 0.05 -- studs que se desliza la flauta por los labios (poco: las manos la sujetan)
local RITMO_FLAUTA = 1.7 -- golpes de melodia por segundo (cabeceo)

local function pesoFlauta(u: number): number
	local e = AnimacionesExtra.ENTRADA_FLAUTA
	return suave(math.min(u / e, (1 - u) / e, 1))
end

local function agarreDe(personaje: Model): Weld?
	local mano = personaje:FindFirstChild("RightHand") or personaje:FindFirstChild("Right Arm")
	local w = mano and mano:FindFirstChild("RightGrip")
	return if w and w:IsA("Weld") then w else nil
end

-- Coloca la flauta (Handle) en la boca mezclando con su posicion normal en la mano (peso w)
local function anclarFlautaALaBoca(personaje: Model, w: number, desliz: number, balanceo: number)
	local cabeza = personaje:FindFirstChild("Head")
	local tool = personaje:FindFirstChild(AnimacionesExtra.NOMBRE_FLAUTA)
	local grip = agarreDe(personaje)
	if not cabeza or not cabeza:IsA("BasePart") or not tool or not tool:IsA("Tool") or not grip then
		return
	end
	local mano = grip.Part0
	if not mano then
		return
	end
	local c1Original: CFrame
	local guardado = agarres[personaje]
	if guardado and guardado.weld == grip then
		c1Original = guardado.c1
	else
		c1Original = tool.Grip
		agarres[personaje] = { weld = grip, c1 = c1Original }
	end
	local tam = cabeza.Size
	-- Boca: algo por debajo del centro de la cabeza, en la cara (-Z)
	local boca = cabeza.CFrame * CFrame.new(0, -tam.Y * 0.2, -(tam.Z * 0.5 + 0.08))
	local enBoca = boca
		* CFrame.new(desliz, 0, 0)
		* CFrame.Angles(INCLINACION_FLAUTA, 0, balanceo)
		* CFrame.new(0, -ALTURA_BOQUILLAS, 0)
	local enMano = mano.CFrame * grip.C0 * c1Original:Inverse()
	local objetivo = enMano:Lerp(enBoca, math.clamp(w, 0, 1))
	-- Handle = Part0 * C0 * C1^-1  =>  C1 = Handle^-1 * Part0 * C0
	grip.C1 = objetivo:Inverse() * mano.CFrame * grip.C0
end

local function poseFlauta(personaje: Model, u: number)
	local w = pesoFlauta(u)
	local t = u * AnimacionesExtra.DURACION_FLAUTA
	local tocando = math.clamp((u - AnimacionesExtra.ENTRADA_FLAUTA) / 0.05, 0, 1) * w
	-- Deslizamiento por los labios (de una caña a otra) y balanceo al ritmo de la melodia
	local desliz = math.sin(t * math.pi * 0.9) * DESLIZ_FLAUTA * tocando
	local pulso = math.sin(t * math.pi * 2 * RITMO_FLAUTA)
	local vaiven = math.sin(t * math.pi * 0.6) * tocando

	-- Respiracion: al empezar cada frase (cada 1.5 s) se toma aire: pecho y hombros suben un poco
	local frase = (t - AnimacionesExtra.DURACION_FLAUTA * AnimacionesExtra.ENTRADA_FLAUTA) / 1.5
	local aire = (math.max(0, math.sin(frase * 2 * math.pi)) ^ 3) * tocando

	local F = "flauta"
	local rig = AnimacionJugador.obtener(personaje)
	local r15 = rig == nil or rig.r15
	-- Angulos MEDIDOS en Studio (R15, manos de 0.75 x 0.89): con alza 0.45, codo 2.0, giro +-0.55, lateral
	-- +-0.3 y muneca girada +-0.4 cada mano queda en (+-0.87/0.95, -0.5, -0.8) respecto a la cabeza: pegada
	-- al lateral de la hilera de canas (que mide +-0.45), en su tercio superior, agarrandola. Se comprobo
	-- que ni la mano ni el antebrazo entran en el volumen de la flauta. (Con la pose anterior las manos
	-- quedaban delante de la boca y tapaban la flauta.)
	local alza = (if r15 then 0.45 else 1.6) * w + 0.04 * aire
	local codo = 2.0 * w
	local giro = 0.55 * w
	local lat = 0.3 * w
	-- Las manos acompanan el deslizamiento de la flauta por los labios (las dos hacia el mismo lado)
	local sigue = -desliz * 0.8
	AnimacionJugador.establecer(personaje, F, "HombroDer", CFrame.Angles(0, 0, lat + sigue) * CFrame.Angles(0, giro, 0) * CFrame.Angles(alza, 0, 0))
	AnimacionJugador.establecer(personaje, F, "CodoDer", CFrame.Angles(codo, 0, 0))
	AnimacionJugador.establecer(personaje, F, "MunecaDer", CFrame.Angles(0, 0.4 * w, 0))
	AnimacionJugador.establecer(personaje, F, "HombroIzq", CFrame.Angles(0, 0, -lat + sigue) * CFrame.Angles(0, -giro, 0) * CFrame.Angles(alza, 0, 0))
	AnimacionJugador.establecer(personaje, F, "CodoIzq", CFrame.Angles(codo, 0, 0))
	AnimacionJugador.establecer(personaje, F, "MunecaIzq", CFrame.Angles(0, -0.4 * w, 0))
	-- Cabeza: algo inclinada sobre la flauta, cabecea al ritmo, se alza al tomar aire y sigue a la cana
	AnimacionJugador.establecer(
		personaje,
		F,
		"Cuello",
		CFrame.Angles(-0.08 * w + 0.05 * pulso * tocando + 0.06 * aire, -desliz * 0.9, 0.07 * vaiven)
	)
	-- Torso: vaiven lento de lado a lado y pecho que se hincha al respirar
	AnimacionJugador.establecer(personaje, F, "Cintura", CFrame.Angles(0.02 * w + 0.05 * aire, 0.06 * vaiven, 0.05 * vaiven))
	-- Peso que pasa de una pierna a otra con el vaiven (solo R15 y de pie: a caballo va sentado en la silla)
	if r15 and not vaMontado(personaje) then
		AnimacionJugador.establecer(personaje, F, "Raiz", CFrame.new(0.08 * vaiven, -0.03 * math.abs(vaiven), 0) * CFrame.Angles(0, 0, -0.025 * vaiven))
	end
	controlarJuntas(personaje, F, { "HombroDer", "CodoDer", "MunecaDer", "HombroIzq", "CodoIzq", "MunecaIzq" }, w)
	riendasVisibles(personaje, w < 0.05)
	anclarFlautaALaBoca(personaje, w, desliz, 0.05 * vaiven)
end

function AnimacionesExtra.tocarFlauta(personaje: Model)
	reproducir(personaje, "flauta", AnimacionesExtra.DURACION_FLAUTA, poseFlauta, function(p, u)
		return u < 0.05 or p:FindFirstChild(AnimacionesExtra.NOMBRE_FLAUTA) ~= nil
	end)
end

--------------------------------------------------------------------------------
-- SONIDO DE LA FLAUTA (cliente): carga segura con alternativas
--------------------------------------------------------------------------------

-- id -> "pendiente" | "ok" | "fallo"
local estadoSonidos: { [string]: string } = {}
local sonidosActivos: { [Model]: Sound } = {}

if RunService:IsClient() then
	-- Precarga en segundo plano: la primera melodia ya suena al instante y las pistas que no se pueden
	-- descargar (borradas, sin permiso...) se marcan para no volver a intentarlo.
	task.spawn(function()
		local ContentProvider = game:GetService("ContentProvider")
		-- Se precargan instancias Sound (con una cadena suelta PreloadAsync asume que es una imagen y
		-- falla con "Asset type does not match requested type").
		local sonidos: { Instance } = {}
		for _, s in ipairs(AnimacionesExtra.SONIDOS_FLAUTA) do
			estadoSonidos[s.id] = "pendiente"
			local snd = Instance.new("Sound")
			snd.SoundId = s.id
			table.insert(sonidos, snd)
		end
		local ok, err = pcall(function()
			ContentProvider:PreloadAsync(sonidos, function(contenido: string, estado: Enum.AssetFetchStatus)
				if estado == Enum.AssetFetchStatus.Success then
					estadoSonidos[contenido] = "ok"
				elseif estado == Enum.AssetFetchStatus.Failure or estado == Enum.AssetFetchStatus.TimedOut then
					estadoSonidos[contenido] = "fallo"
				end
			end)
		end)
		for _, snd in ipairs(sonidos) do
			snd:Destroy()
		end
		if not ok then
			warn("[AnimacionesExtra] no se pudo precargar la melodia de la flauta: " .. tostring(err))
		end
	end)
end

local function pararSonido(personaje: Model, fundido: number)
	local s = sonidosActivos[personaje]
	if not s then
		return
	end
	sonidosActivos[personaje] = nil
	if fundido > 0 and s.IsPlaying then
		local tween = TweenService:Create(s, TweenInfo.new(fundido), { Volume = 0 })
		tween:Play()
		tween.Completed:Once(function()
			s:Destroy()
		end)
	else
		s:Destroy()
	end
end

-- Toca la melodia en el Handle de la flauta del personaje (solo en este cliente, sin trafico de red).
-- Prueba las pistas de SONIDOS_FLAUTA en orden; si una no carga en ESPERA_CARGA_SONIDO s pasa a la
-- siguiente, retomando la melodia en el punto en el que deberia ir.
function AnimacionesExtra.sonarFlauta(personaje: Model)
	if not RunService:IsClient() then
		return
	end
	pararSonido(personaje, 0)
	local tool = personaje:FindFirstChild(AnimacionesExtra.NOMBRE_FLAUTA)
	local handle = tool and tool:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		return
	end
	local duracion = AnimacionesExtra.DURACION_FLAUTA
	local retraso = duracion * AnimacionesExtra.ENTRADA_FLAUTA -- empieza al llegar a la boca
	local inicio = os.clock()
	local sonido = Instance.new("Sound")
	sonido.Name = "MelodiaFlauta"
	sonido.RollOffMode = Enum.RollOffMode.InverseTapered
	sonido.RollOffMinDistance = 8
	sonido.RollOffMaxDistance = 70
	sonido.Parent = handle
	sonidosActivos[personaje] = sonido

	task.spawn(function()
		for _, pista in ipairs(AnimacionesExtra.SONIDOS_FLAUTA) do
			if sonidosActivos[personaje] ~= sonido then
				return -- se corto (guardo la flauta, otra melodia...)
			end
			if estadoSonidos[pista.id] == "fallo" then
				continue
			end
			sonido.SoundId = pista.id
			sonido.Volume = pista.volumen
			local limite = os.clock() + ESPERA_CARGA_SONIDO
			while not sonido.IsLoaded and os.clock() < limite and sonidosActivos[personaje] == sonido do
				task.wait(0.05)
			end
			if sonidosActivos[personaje] ~= sonido then
				return
			end
			if sonido.IsLoaded then
				estadoSonidos[pista.id] = "ok"
				local espera = retraso - (os.clock() - inicio)
				if espera > 0 then
					task.wait(espera)
				end
				if sonidosActivos[personaje] ~= sonido then
					return
				end
				local transcurrido = math.max(0, os.clock() - inicio - retraso)
				sonido.TimePosition = pista.inicio + transcurrido
				sonido.PlaybackSpeed = 0.97 + math.random() * 0.06
				sonido:Play()
				-- Fundido al bajar la flauta
				local resto = duracion * (1 - AnimacionesExtra.ENTRADA_FLAUTA) - (os.clock() - inicio)
				task.delay(math.max(0, resto), function()
					if sonidosActivos[personaje] == sonido then
						pararSonido(personaje, duracion * AnimacionesExtra.ENTRADA_FLAUTA)
					end
				end)
				return
			end
			estadoSonidos[pista.id] = "fallo" -- no cargo a tiempo: se prueba la siguiente
		end
		-- Ninguna pista disponible: la flauta sigue mostrando sus notas (particulas del servidor)
		if sonidosActivos[personaje] == sonido then
			pararSonido(personaje, 0)
		end
	end)
end

--------------------------------------------------------------------------------
-- Parada
--------------------------------------------------------------------------------

function AnimacionesExtra.detener(personaje: Model, fuente: string?)
	if fuente then
		detener(personaje, fuente)
		if fuente == "flauta" then
			pararSonido(personaje, 0.25)
		end
	else
		for _, f in ipairs({ "voltereta", "varita", "pico", "flauta" }) do
			detener(personaje, f)
		end
		pararSonido(personaje, 0)
	end
end

-- Sostiene la linterna con la mano derecha. Misma fuente ("linterna") para el jugador local (la llama
-- UsoLinterna) y para los demas (atributo LinternaEquipada). Las juntas usan los ids del rig de
-- AnimacionJugador; en R6 no existen codo/muneca y esos establecer se ignoran sin error.
function AnimacionesExtra.sostenerLinterna(personaje: Model, activo: boolean)
	if not personaje then
		return
	end
	if not activo then
		AnimacionJugador.limpiarFuente(personaje, "linterna")
		return
	end
	if not AnimacionJugador.obtener(personaje) then
		return
	end

	-- El brazo deja de balancearse con el Animator mientras sostiene el farol
	AnimacionJugador.anularAnimador(personaje, "linterna", "HombroDer", 0.9)
	AnimacionJugador.anularAnimador(personaje, "linterna", "CodoDer", 0.9)
	AnimacionJugador.anularAnimador(personaje, "linterna", "MunecaDer", 0.85)
	-- A caballo la pose del farol sustituye al brazo de jinete (antes se sumaba y el farol subia por encima
	-- de la cabeza del caballo)
	for _, j in ipairs({ "HombroDer", "CodoDer", "MunecaDer" }) do
		AnimacionJugador.dominar(personaje, "linterna", j, 1)
	end

	-- Brazo derecho adelantado y ligeramente elevado, con el farol colgando del asa
	AnimacionJugador.establecer(personaje, "linterna", "HombroDer", CFrame.Angles(math.rad(68), math.rad(8), math.rad(-6)))
	AnimacionJugador.establecer(personaje, "linterna", "CodoDer", CFrame.Angles(math.rad(28), 0, 0))
	AnimacionJugador.establecer(personaje, "linterna", "MunecaDer", CFrame.Angles(math.rad(-22), 0, 0))
end

--------------------------------------------------------------------------------
-- MONTURA: pose de jinete (2026-12-04)
--------------------------------------------------------------------------------
-- Persistente mientras se va a caballo (fuente "montura"). La pone ControlMontura en el jugador local y
-- AnimacionJugadores en los demas (atributo Montado del Player). Sustituye por completo la animacion de
-- sentarse del Animator en pelvis y piernas (peso 1): la pelvis queda recta sobre la silla (SistemaMontura
-- coloca la cadera justo encima del asiento), los muslos se abren MUSLO_ABIERTO grados para pasar por fuera
-- de la barda del caballo (7.4 studs, ~2.7 de ancho) y avanzan MUSLO_ADELANTE; las rodillas se flexionan y
-- devuelven la espinilla casi a la vertical, pegada al flanco; los pies quedan planos y con la puntera
-- hacia fuera, como en los estribos. Brazos (2026-12-04, mas natural): sustituyen del todo a la animacion de
-- sentarse (peso 1); el brazo cae relajado junto al costado, solo BRAZO_ADELANTE por delante del cuerpo y
-- pegado al torso; el codo se dobla CODO_FLEXION para que el antebrazo vaya hacia delante, y el brazo gira
-- hacia dentro BRAZO_GIRO_DENTRO para que las dos manos se junten delante de la perilla de la silla, a la
-- altura del ombligo, como sujetando las riendas; munecas un poco hacia abajo. Los tajos y la guardia del
-- escudo se suman encima (otras fuentes). Angulos en los ejes de Part0 (X derecha, Y arriba, -Z delante).
local MUSLO_ABIERTO = math.rad(55)
local MUSLO_ADELANTE = math.rad(35)
-- Rodilla: resuelta para que la espinilla apunte a (0.40, -0.90, 0.15) en los ejes de la pelvis
local RODILLA_CIERRE = math.rad(40)
local RODILLA_FLEXION = math.rad(37.6)
local PUNTERA_FUERA = math.rad(12)
-- Brazos a las riendas
local BRAZO_ADELANTE = math.rad(20)
local BRAZO_PEGADO = math.rad(6) -- hacia el cuerpo
local BRAZO_GIRO_DENTRO = math.rad(24) -- giro sobre el eje del brazo: lleva el antebrazo hacia el centro
local CODO_FLEXION = math.rad(66) -- con el brazo a 20 grados, el antebrazo queda algo por debajo de la horizontal
local MUNECA_ABAJO = math.rad(-14)

-- (2026-12-04, noche) Brazos segun el equipo que se lleva en la mano mientras se monta:
--   * nada            -> las dos manos a las riendas (pose anterior);
--   * solo arma       -> mano izquierda a las riendas y brazo derecho alzado empunando el arma;
--   * solo escudo     -> mano derecha a las riendas y brazo izquierdo sosteniendo el escudo al costado;
--   * arma y escudo   -> cada brazo en su pose de combate (arma alzada + escudo al costado).
-- Angulos en los ejes de Part0 (X derecha, Y arriba, -Z delante); s = 1 brazo derecho, -1 izquierdo.
-- Arma alzada: brazo adelantado y algo abierto, codo doblado y la mano a la altura del hombro, con la hoja
-- hacia arriba y un poco hacia atras (pose de caballeria, sin tapar la cabeza del caballo).
local ARMA_HOMBRO_ADELANTE = math.rad(62)
local ARMA_HOMBRO_FUERA = math.rad(14)
local ARMA_CODO = math.rad(78)
local ARMA_MUNECA = math.rad(-18)
-- Escudo: brazo casi colgando, algo abierto y con el codo apenas doblado, de modo que el escudo cuelga
-- VERTICAL del antebrazo al costado, por fuera del muslo y por debajo del hombro (con el antebrazo hacia
-- delante quedaba tumbado como una bandeja). AnimacionCombate lo baja ademas a caballo.
local ESCUDO_HOMBRO_ADELANTE = math.rad(8)
local ESCUDO_HOMBRO_FUERA = math.rad(12)
local ESCUDO_CODO = math.rad(22)
local ESCUDO_GIRO = 0 -- giro sobre el eje del brazo

local function esArmaEnMano(t: Instance): boolean
	return t:IsA("Tool") and (t:GetAttribute("TipoArma") ~= nil or t.Name == "Espada" or t.Name == "MazaConPinchos")
end

-- Equipo visible en el personaje: (arma principal en la mano, escudo en la mano, otra herramienta en la
-- mano derecha: varita, flauta, pico, farol...)
function AnimacionesExtra.equipoMontura(personaje: Model): (boolean, boolean, boolean)
	local arma = false
	local herramienta = false
	for _, h in ipairs(personaje:GetChildren()) do
		if esArmaEnMano(h) then
			arma = true
		elseif h:IsA("Tool") then
			herramienta = true
		end
	end
	return arma, personaje:FindFirstChild("EscudoEquipado") ~= nil, herramienta
end

local function brazoRiendas(personaje: Model, F: string, lado: string, s: number)
	AnimacionJugador.establecer(
		personaje,
		F,
		"Hombro" .. lado,
		CFrame.Angles(0, 0, -s * BRAZO_PEGADO) * CFrame.Angles(BRAZO_ADELANTE, 0, 0) * CFrame.Angles(0, s * BRAZO_GIRO_DENTRO, 0)
	)
	AnimacionJugador.establecer(personaje, F, "Codo" .. lado, CFrame.Angles(CODO_FLEXION, 0, 0))
	AnimacionJugador.establecer(personaje, F, "Muneca" .. lado, CFrame.Angles(MUNECA_ABAJO, 0, 0))
end

local function brazoArma(personaje: Model, F: string, lado: string, s: number)
	AnimacionJugador.establecer(
		personaje,
		F,
		"Hombro" .. lado,
		CFrame.Angles(0, 0, s * ARMA_HOMBRO_FUERA) * CFrame.Angles(ARMA_HOMBRO_ADELANTE, 0, 0)
	)
	AnimacionJugador.establecer(personaje, F, "Codo" .. lado, CFrame.Angles(ARMA_CODO, 0, 0))
	AnimacionJugador.establecer(personaje, F, "Muneca" .. lado, CFrame.Angles(ARMA_MUNECA, 0, 0))
end

-- Herramienta (varita, flauta, pico...) en reposo a caballo: brazo algo adelantado y abierto, codo doblado y
-- el objeto sujeto delante del costado, por fuera del cuello del caballo. Al usarla, su animacion toma el
-- brazo (AnimacionJugador.dominar) y al terminar vuelve aqui.
local HERRAMIENTA_HOMBRO_ADELANTE = math.rad(22)
local HERRAMIENTA_HOMBRO_FUERA = math.rad(14)
local HERRAMIENTA_CODO = math.rad(70)
local HERRAMIENTA_MUNECA = math.rad(-8)

local function brazoHerramienta(personaje: Model, F: string, lado: string, s: number)
	AnimacionJugador.establecer(
		personaje,
		F,
		"Hombro" .. lado,
		CFrame.Angles(0, 0, s * HERRAMIENTA_HOMBRO_FUERA) * CFrame.Angles(HERRAMIENTA_HOMBRO_ADELANTE, 0, 0)
	)
	AnimacionJugador.establecer(personaje, F, "Codo" .. lado, CFrame.Angles(HERRAMIENTA_CODO, 0, 0))
	AnimacionJugador.establecer(personaje, F, "Muneca" .. lado, CFrame.Angles(HERRAMIENTA_MUNECA, 0, 0))
end

local function brazoEscudo(personaje: Model, F: string, lado: string, s: number)
	AnimacionJugador.establecer(
		personaje,
		F,
		"Hombro" .. lado,
		CFrame.Angles(0, 0, s * ESCUDO_HOMBRO_FUERA) * CFrame.Angles(ESCUDO_HOMBRO_ADELANTE, 0, 0) * CFrame.Angles(0, s * ESCUDO_GIRO, 0)
	)
	AnimacionJugador.establecer(personaje, F, "Codo" .. lado, CFrame.Angles(ESCUDO_CODO, 0, 0))
	AnimacionJugador.establecer(personaje, F, "Muneca" .. lado, CFrame.identity)
end

-- RIENDAS (2026-12-04, noche): dos tiras de cuero (Beam, solo en cada cliente) desde la boca del caballo
-- hasta la mano que esta libre. Los extremos del caballo son huesos hijos del hueso "head" de la montura,
-- asi siguen la cabeza cuando la anima AnimacionCaballos; los de las manos son los GripAttachment del rig.
-- (NOMBRE_RIENDAS esta definido arriba, junto a riendasVisibles.)
-- Vigilancia del equipo mientras se va montado (sacar / guardar arma o escudo cambia brazos y riendas)
local vigilanciaMontura: { [Model]: { RBXScriptConnection } } = {}
local function vigilanciaMonturaActiva(personaje: Model): boolean
	return vigilanciaMontura[personaje] ~= nil and personaje.Parent ~= nil
end
local COLOR_RIENDAS = Color3.fromRGB(74, 46, 26)
-- Bocado respecto al hueso "head" en ejes del asiento: medido en Studio con marcadores sobre el caballo de
-- guerra (1.9 delante y 0.9 abajo cae en la comisura de la boca; un poco mas abajo y a cada lado del morro)
local BOCA_DELANTE = 2.0
local BOCA_ABAJO = 1.0
local BOCA_LADO = 0.5
local RIENDA_CURVA = 1.1 -- cuanto se abre la rienda hacia fuera al salir del bocado

local function quitarRiendas(personaje: Model)
	local previas = personaje:FindFirstChild(NOMBRE_RIENDAS)
	if previas then
		previas:Destroy()
	end
end

local function huesoCabeza(personaje: Model): (Bone?, BasePart?)
	local hum = personaje:FindFirstChildOfClass("Humanoid")
	local asiento = hum and hum.SeatPart
	local montura = asiento and asiento.Parent
	if not (asiento and montura and montura:IsA("Model")) then
		return nil, nil
	end
	for _, d in ipairs(montura:GetDescendants()) do
		if d:IsA("Bone") and d.Name == "head" then
			return d, asiento
		end
	end
	return nil, asiento
end

local function ponerRiendas(personaje: Model, manoIzq: boolean, manoDer: boolean, intento: number?)
	quitarRiendas(personaje)
	if not manoIzq and not manoDer then
		return
	end
	local cabeza, asiento = huesoCabeza(personaje)
	if not cabeza or not asiento then
		-- El asiento puede llegar un instante despues del atributo Montado: se reintenta
		local n = (intento or 0) + 1
		if n <= 10 then
			task.delay(0.3, function()
				if vigilanciaMonturaActiva(personaje) then
					local arma, escudo, herramienta = AnimacionesExtra.equipoMontura(personaje)
					ponerRiendas(personaje, not escudo, not (arma or herramienta), n)
				end
			end)
		end
		return
	end
	local carpeta = Instance.new("Folder")
	carpeta.Name = NOMBRE_RIENDAS
	local ejes = asiento.CFrame.Rotation
	local base = cabeza.TransformedWorldCFrame
	for lado, s in pairs({ Izq = -1, Der = 1 }) do
		local usar = if lado == "Izq" then manoIzq else manoDer
		local mano = personaje:FindFirstChild(lado == "Izq" and "LeftHand" or "RightHand")
			or personaje:FindFirstChild(lado == "Izq" and "Left Arm" or "Right Arm")
		local agarre = mano and mano:FindFirstChild(lado == "Izq" and "LeftGripAttachment" or "RightGripAttachment")
		if usar and agarre and agarre:IsA("Attachment") then
			-- el asiento mira hacia su LookVector: delante = -Z de sus ejes
			local boca = cabeza.WorldPosition
				+ ejes:VectorToWorldSpace(Vector3.new(s * BOCA_LADO, -BOCA_ABAJO, -BOCA_DELANTE))
			-- El eje X del extremo apunta hacia fuera, atras y arriba: con CurveSize0 la rienda sale del bocado
			-- rodeando la mejilla (en linea recta atravesaba la cabeza y solo se veia hasta la oreja).
			local fuera = ejes:VectorToWorldSpace(Vector3.new(s * 1, 0.55, 0.75)).Unit
			local arriba = (Vector3.yAxis - fuera * fuera:Dot(Vector3.yAxis)).Unit
			local extremo = Instance.new("Bone")
			extremo.Name = NOMBRE_RIENDAS .. lado
			extremo.CFrame = base:ToObjectSpace(CFrame.fromMatrix(boca, fuera, arriba))
			extremo.Parent = cabeza
			local tira = Instance.new("Beam")
			tira.Name = "Rienda" .. lado
			tira.Attachment0 = extremo
			tira.Attachment1 = agarre
			tira.CurveSize0 = RIENDA_CURVA
			tira.CurveSize1 = 0
			tira.Color = ColorSequence.new(COLOR_RIENDAS)
			tira.Width0 = 0.11
			tira.Width1 = 0.11
			tira.FaceCamera = true
			tira.Segments = 8
			tira.LightInfluence = 1
			tira.Transparency = NumberSequence.new(0)
			tira.Parent = carpeta
			-- el hueso se borra con las riendas
			carpeta.Destroying:Connect(function()
				extremo:Destroy()
			end)
		end
	end
	carpeta.Parent = personaje
end

-- Aplica los dos brazos de la pose de jinete segun el equipo actual
local function brazosMontura(personaje: Model)
	local F = "montura"
	local arma, escudo, herramienta = AnimacionesExtra.equipoMontura(personaje)
	-- Riendas en las manos que quedan libres (derecha si no lleva arma ni herramienta, izquierda si no hay
	-- escudo). Antes la rienda derecha iba a la mano de la varita o la flauta y se estiraba hasta la boca.
	ponerRiendas(personaje, not escudo, not (arma or herramienta))
	for lado, s in pairs({ Der = 1, Izq = -1 }) do
		for _, j in ipairs({ "Hombro", "Codo", "Muneca" }) do
			AnimacionJugador.anularAnimador(personaje, F, j .. lado, 1)
		end
		if lado == "Der" and arma then
			brazoArma(personaje, F, lado, s)
		elseif lado == "Der" and herramienta then
			brazoHerramienta(personaje, F, lado, s)
		elseif lado == "Izq" and escudo then
			brazoEscudo(personaje, F, lado, s)
		else
			brazoRiendas(personaje, F, lado, s)
		end
	end
end

local function dejarDeVigilarMontura(personaje: Model)
	local lista = vigilanciaMontura[personaje]
	if lista then
		for _, c in ipairs(lista) do
			c:Disconnect()
		end
	end
	vigilanciaMontura[personaje] = nil
end

local function vigilarMontura(personaje: Model)
	dejarDeVigilarMontura(personaje)
	local pendiente = false
	local function revisar(hijo: Instance)
		if pendiente or not (hijo:IsA("Tool") or hijo.Name == "EscudoEquipado") then
			return
		end
		pendiente = true
		task.defer(function()
			pendiente = false
			if vigilanciaMontura[personaje] and personaje.Parent and AnimacionJugador.obtener(personaje) then
				brazosMontura(personaje)
			end
		end)
	end
	vigilanciaMontura[personaje] = {
		personaje.ChildAdded:Connect(revisar),
		personaje.ChildRemoved:Connect(revisar),
		personaje.AncestryChanged:Connect(function()
			if not personaje.Parent then
				dejarDeVigilarMontura(personaje)
			end
		end),
	}
end

function AnimacionesExtra.montar(personaje: Model, activo: boolean)
	if not personaje then
		return
	end
	local F = "montura"
	if not activo then
		dejarDeVigilarMontura(personaje)
		quitarRiendas(personaje)
		AnimacionJugador.limpiarFuente(personaje, F)
		return
	end
	if not AnimacionJugador.obtener(personaje) then
		return
	end
	vigilarMontura(personaje)
	-- El escudo en reposo se baja a caballo desde AnimacionCombate: necesita el personaje registrado
	-- (require perezoso: este modulo tambien lo usan scripts de servidor)
	local modCombate = ReplicatedStorage:FindFirstChild("AnimacionCombate")
	if modCombate and modCombate:IsA("ModuleScript") then
		local ok, AnimacionCombate = pcall(require, modCombate)
		if ok and type(AnimacionCombate) == "table" and AnimacionCombate.registrar then
			AnimacionCombate.registrar(personaje)
		end
	end
	AnimacionJugador.anularAnimador(personaje, F, "Raiz", 1)
	AnimacionJugador.establecer(personaje, F, "Cintura", CFrame.Angles(math.rad(-6), 0, 0))
	for lado, s in pairs({ Der = 1, Izq = -1 }) do
		local cadera = CFrame.Angles(0, 0, s * MUSLO_ABIERTO) * CFrame.Angles(MUSLO_ADELANTE, 0, 0)
		local rodilla = CFrame.Angles(0, 0, -s * RODILLA_CIERRE) * CFrame.Angles(-RODILLA_FLEXION, 0, 0)
		-- El pie vuelve a quedar horizontal (se deshace el giro de la pierna) con la puntera hacia fuera
		local tobillo = (cadera * rodilla).Rotation:Inverse() * CFrame.Angles(0, -s * PUNTERA_FUERA, 0)
		for _, j in ipairs({ "Cadera", "Rodilla", "Tobillo" }) do
			AnimacionJugador.anularAnimador(personaje, F, j .. lado, 1)
		end
		AnimacionJugador.establecer(personaje, F, "Cadera" .. lado, cadera)
		AnimacionJugador.establecer(personaje, F, "Rodilla" .. lado, rodilla)
		AnimacionJugador.establecer(personaje, F, "Tobillo" .. lado, tobillo)
	end
	-- Brazos: riendas, arma alzada o escudo segun lo que lleve en las manos
	brazosMontura(personaje)
end

return AnimacionesExtra
