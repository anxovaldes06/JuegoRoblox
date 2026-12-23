--!strict
-- MascotasJugadores (StarterPlayerScripts, LocalScript, 2026-12-04): dibuja y anima EN LOCAL la mascota
-- acompanante de cada jugador (estilo Terraria), sin trafico de red.
--
--   * El servidor (SistemaInventario) publica en cada Player el atributo MascotaActiva (id de la criatura
--     del invocador puesto en la ranura MASCOTA de su mochila, o ""). Aqui se crea un modelo local
--     (Mascotas.construirMascota) por jugador y se mueve cada frame junto a su personaje:
--       - Conejo ("Saltar"): va por el suelo detras de su dueno a saltos: se encoge, se impulsa con las patas
--         traseras estiradas atras, vuela y recibe con las manos por delante (2026-12-23). Parado mira a los
--         lados, olfatea, mueve las orejas y da algun saltito.
--     (2026-12-04, tarde) La tienda se quedo solo con la Zanahoria Carmesí: el hada y el dragoncito se
--     retiraron, pero el pintado sigue admitiendo sus grupos de piezas por si vuelven.
--   * Si el dueno va a caballo (atributo Montado) la mascota se aparta mas para no meterse en el caballo.
--   * Solo se anima a <= DISTANCIA studs de la camara; las piezas no colisionan ni se pueden tocar.
--   * No confundir con la montura (el caballo, tecla V): eso es ControlMontura / SistemaMontura.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Mascotas = require(ReplicatedStorage:WaitForChild("Mascotas"))

local DISTANCIA = 160
local SALTO_ALTO = 0.85 -- studs de cada salto del conejo
local VUELO = 0.72 -- parte del ciclo de salto que pasa en el aire (el resto, encogido en el suelo)
local DISTANCIA_TELETRANSPORTE = 28 -- si se queda tan lejos, aparece junto al dueno

local carpeta = Instance.new("Folder")
carpeta.Name = "MascotasLocales"
carpeta.Parent = Workspace

type Pieza = { parte: BasePart, grupo: string, reposo: CFrame, pivote: Vector3, hueso: string?, tam: Vector3 }

-- (2026-12-05) SLIME AMATISTA: estado del salto (ver animarSlime)
type EstadoSlime = {
	fase: string, -- "suelo" | "preparar" | "aire" | "aterrizar"
	tFase: number,
	y: number, -- altura de la base
	vy: number,
	vel: Vector3, -- velocidad horizontal durante el salto
	q: number, -- deformacion vertical (1 = reposo, <1 aplastado, >1 estirado)
	vq: number,
	espera: number, -- pausa en el suelo antes del siguiente salto
	proximoBrinco: number, -- brinco suelto en reposo
	pequeno: boolean, -- el salto actual es un brinco en el sitio
}

type Activa = {
	jugador: Player,
	criatura: string,
	movimiento: string,
	altura: number,
	modelo: Model,
	piezas: { Pieza },
	pos: Vector3,
	mira: Vector3,
	fase: number,
	salto: number, -- fase del salto (0..1)
	proximoSaltito: number,
	saltando: number, -- 0..1 intensidad del saltito en reposo
	atento: number, -- 0..1: parado mirando alrededor (con transicion, para que la cabeza no de tirones)
	visible: boolean,
	slime: EstadoSlime?,
}

local activas: { [Player]: Activa } = {}

local function horizontal(v: Vector3): Vector3
	local h = Vector3.new(v.X, 0, v.Z)
	return if h.Magnitude > 1e-3 then h.Unit else Vector3.new(0, 0, -1)
end

local function quitar(jugador: Player)
	local a = activas[jugador]
	if a then
		a.modelo:Destroy()
	end
	activas[jugador] = nil
end

local function crear(jugador: Player)
	quitar(jugador)
	local criatura = jugador:GetAttribute(Mascotas.ATRIBUTO_ACTIVA)
	if type(criatura) ~= "string" or criatura == "" then
		return
	end
	local def = Mascotas.porCriatura(criatura)
	local modelo = Mascotas.construirMascota(criatura)
	modelo.Name = "Mascota_" .. jugador.Name
	local piezas: { Pieza } = {}
	for _, p in ipairs(modelo:GetDescendants()) do
		if p:IsA("BasePart") then
			local grupo = p:GetAttribute("Grupo")
			local reposo = p:GetAttribute("Reposo")
			local pivote = p:GetAttribute("Pivote")
			local hueso = p:GetAttribute("Hueso")
			local tam = p:GetAttribute("TamReposo")
			table.insert(piezas, {
				parte = p,
				grupo = if type(grupo) == "string" then grupo else "Cuerpo",
				reposo = if typeof(reposo) == "CFrame" then reposo else p.CFrame,
				pivote = if typeof(pivote) == "Vector3" then pivote else Vector3.zero,
				hueso = if type(hueso) == "string" then hueso else nil,
				tam = if typeof(tam) == "Vector3" then tam else p.Size,
			})
		end
	end
	local char = jugador.Character
	local raiz = char and char:FindFirstChild("HumanoidRootPart")
	local inicio = if raiz and raiz:IsA("BasePart") then raiz.Position else Vector3.zero
	modelo.Parent = carpeta
	activas[jugador] = {
		jugador = jugador,
		criatura = criatura,
		movimiento = if def then def.movimiento else "Saltar",
		altura = if def then def.altura else 0,
		modelo = modelo,
		piezas = piezas,
		pos = inicio,
		mira = Vector3.new(0, 0, -1),
		fase = math.random() * 10,
		salto = 0,
		proximoSaltito = os.clock() + 2 + math.random() * 3,
		saltando = 0,
		atento = 1,
		visible = true,
		slime = if def and def.movimiento == "Slime"
			then {
				fase = "suelo",
				tFase = 0,
				y = inicio.Y - 3,
				vy = 0,
				vel = Vector3.zero,
				q = 1,
				vq = 0,
				espera = 0.3,
				proximoBrinco = os.clock() + 2 + math.random() * 3,
				pequeno = false,
			}
			else nil,
	}
end

-- Raycast al suelo (sin personajes, monturas ni mascotas)
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = false
local ultimaLista = 0
local function actualizarFiltro()
	local excluir: { Instance } = { carpeta }
	for _, j in ipairs(Players:GetPlayers()) do
		if j.Character then
			table.insert(excluir, j.Character)
		end
	end
	for _, m in ipairs(CollectionService:GetTagged("MonturaJugador")) do
		table.insert(excluir, m)
	end
	params.FilterDescendantsInstances = excluir
end

local function sueloEn(p: Vector3, respaldo: number): number
	local hit = Workspace:Raycast(p + Vector3.new(0, 5, 0), Vector3.new(0, -16, 0), params)
	return if hit then hit.Position.Y else respaldo
end

-- Salto del conejo en la fase f (0..1): altura (0..1), empuje (+1 despegando .. -1 cayendo) y encogido (0..1)
local function cicloSalto(f: number): (number, number, number)
	if f < VUELO then
		local k = f / VUELO
		return 4 * k * (1 - k), 1 - 2 * k, 0
	end
	return 0, 0, math.sin((f - VUELO) / (1 - VUELO) * math.pi)
end

-- empuje y encogido: ver cicloSalto; aire = altura del salto (0..1)
local function rotacionGrupo(a: Activa, grupo: string, t: number, aire: number, empuje: number, encogido: number): CFrame?
	if grupo == "Cabeza" then
		-- En el suelo mira a los lados y olfatea; en el aire la cabeza compensa la inclinacion del cuerpo
		local quieto = a.atento
		local olfatea = math.max(0, math.sin(t * 0.8 + a.fase)) ^ 4 * math.sin(t * 16)
		return CFrame.Angles(-0.2 * empuje * aire ^ 0.3 - 0.16 * encogido + 0.05 * olfatea * quieto, quieto * 0.5 * math.sin(t * 0.7 + a.fase) ^ 3, 0)
	elseif grupo == "OrejaIzq" or grupo == "OrejaDer" then
		-- Orejas: van con retraso, atras al subir y arriba al caer; paradas, algun tiron
		local s = if grupo == "OrejaIzq" then 1 else -1
		local tiron = math.max(0, math.sin(t * 2.3 + a.fase + s)) ^ 8
		return CFrame.Angles(0.08 * math.sin(t * 3 + a.fase) + (0.35 + 0.4 * empuje) * aire ^ 0.5 + 0.3 * encogido, 0, s * (0.25 * tiron + 0.12 * aire))
	elseif grupo == "PataDel" then
		return CFrame.Angles(-1.05 * empuje * aire ^ 0.4 + 0.15 * encogido, 0, 0)
	elseif grupo == "PataTras" then
		return CFrame.Angles(-1.1 * empuje * aire ^ 0.4, 0, 0)
	elseif grupo == "AlaIzq" or grupo == "AlaDer" then
		local s = if grupo == "AlaIzq" then -1 else 1
		local hada = a.criatura == "Hada"
		local rapidez = if hada then 24 else 7 -- el hada bate las alas muy deprisa; el dragoncito, lento
		local amplitud = if hada then 0.55 else 0.65
		return CFrame.Angles(0, 0, s * amplitud * math.sin(t * rapidez + a.fase))
	elseif grupo == "Cola" then
		return CFrame.Angles(0.3 * aire, 0.35 * math.sin(t * 7 + a.fase) * math.max(0, math.sin(t * 1.1 + a.fase)), 0)
	end
	return nil
end

--------------------------------------------------------------------------------
-- SLIME AMATISTA (2026-12-05): salto de slime de Minecraft
--------------------------------------------------------------------------------
-- Ciclo cuando tiene que moverse: PREPARAR (se aplasta, ~0.17 s) -> AIRE (sale disparado hacia su sitio,
-- estirado mientras sube y algo menos al caer; solo avanza en el aire, como los slimes de Minecraft) ->
-- ATERRIZAR (golpe aplastado que rebota como gelatina) -> pausa corta en el SUELO -> siguiente salto.
-- Parado respira (se hincha y deshincha) y de vez en cuando da un brinco en el sitio.
-- La deformacion es un muelle amortiguado sobre q (altura relativa); el ancho conserva el volumen
-- (sx = sz = 1 / sqrt(q)). Se aplica al "esqueleto simple" del modelo (atributo Hueso de cada pieza,
-- ver Mascotas.slimeAmatista): Centro se escala entero y Cima/Cara siguen a su superficie sin deformarse.
local SLIME = {
	gravedad = 46,
	vySalto = 15, -- ~2.4 studs de altura, ~0.65 s en el aire
	vyBrinco = 8,
	velMax = 15, -- studs/s de avance en el aire
	tPreparar = 0.17,
	tAterrizar = 0.22,
	pausa = { 0.12, 0.3 },
	distanciaParar = 2.2, -- a menos de esto de su sitio no salta
	qPreparar = 0.6,
	qImpacto = 0.55,
	wMuelle = 22,
	amortiguacion = 0.32,
}

local function sitioMascota(a: Activa, cf: CFrame, montado: boolean): Vector3
	local derecha = horizontal(cf.RightVector)
	local delante = horizontal(cf.LookVector)
	local costado = if montado then 3.6 else 2.6
	local atras = if montado then 4.8 else 3.0
	return cf.Position + derecha * costado - delante * atras
end

local function deformarSlime(a: Activa, base: CFrame, q: number, t: number)
	local ancho = 1 / math.sqrt(math.max(q, 0.2))
	local escala = Vector3.new(ancho, q, ancho)
	-- Los cristales de la cima se mecen un poco con el rebote (velocidad de la deformacion)
	local s = a.slime
	local balanceo = if s then math.clamp(s.vq * 0.02, -0.25, 0.25) else 0
	for _, p in ipairs(a.piezas) do
		local rp = p.reposo
		local pos = rp.Position * escala
		local giro = rp.Rotation
		if p.hueso == "Cima" then
			giro = CFrame.Angles(balanceo + 0.04 * math.sin(t * 2 + a.fase), 0, 0.5 * balanceo) * giro
		end
		p.parte.CFrame = base * CFrame.new(pos) * giro
		if p.hueso == "Centro" then
			local tam = p.tam * escala
			if p.parte.Size ~= tam then
				p.parte.Size = tam
			end
		end
	end
end

local function animarSlime(a: Activa, raiz: BasePart, t: number, dt: number)
	local s = a.slime :: EstadoSlime
	local montado = a.jugador:GetAttribute("Montado") == true
	local cf = raiz.CFrame
	local objetivo = sitioMascota(a, cf, montado)
	local plano = Vector3.new(objetivo.X - a.pos.X, 0, objetivo.Z - a.pos.Z)
	local distancia = plano.Magnitude
	if distancia > DISTANCIA_TELETRANSPORTE then
		-- demasiado lejos: aparece junto a su dueno, cayendo desde un poco mas arriba
		a.pos = Vector3.new(objetivo.X, cf.Position.Y, objetivo.Z)
		s.y = cf.Position.Y
		s.vy = 0
		s.fase = "aire"
		s.vel = Vector3.zero
		s.pequeno = true
		plano = Vector3.zero
		distancia = 0
	end
	local suelo = sueloEn(a.pos, cf.Position.Y - 3)
	local qObjetivo = 1
	s.tFase += dt

	if s.fase == "suelo" then
		s.y = suelo
		s.espera -= dt
		qObjetivo = 1 + 0.035 * math.sin(t * 3.2 + a.fase) -- respira
		if s.espera <= 0 and distancia > SLIME.distanciaParar then
			s.fase, s.tFase, s.pequeno = "preparar", 0, false
		elseif os.clock() >= s.proximoBrinco and distancia <= SLIME.distanciaParar then
			s.proximoBrinco = os.clock() + 3 + math.random() * 4
			s.fase, s.tFase, s.pequeno = "preparar", 0, true
		end
	elseif s.fase == "preparar" then
		s.y = suelo
		qObjetivo = if s.pequeno then 0.78 else SLIME.qPreparar
		if s.tFase >= SLIME.tPreparar * (if s.pequeno then 0.7 else 1) then
			-- Despegue: velocidad para llegar a su sitio en el tiempo de vuelo (como maximo velMax)
			local vy = if s.pequeno then SLIME.vyBrinco else SLIME.vySalto
			local tVuelo = 2 * vy / SLIME.gravedad
			local vel = if s.pequeno or distancia < 0.1 then Vector3.zero else plano.Unit * math.min(SLIME.velMax, distancia / tVuelo)
			s.fase, s.tFase, s.vy, s.vel = "aire", 0, vy, vel
			s.vq += if s.pequeno then 6 else 14 -- impulso de estiramiento al despegar
		end
	elseif s.fase == "aire" then
		s.vy -= SLIME.gravedad * dt
		s.y += s.vy * dt
		a.pos += s.vel * dt
		local vy0 = if s.pequeno then SLIME.vyBrinco else SLIME.vySalto
		local r = math.clamp(s.vy / vy0, -1, 1)
		-- estirado al subir, casi recto en lo alto y un poco estirado al caer
		qObjetivo = if r > 0 then 1 + 0.32 * r else 1 + 0.12 * -r
		if s.vy < 0 and s.y <= suelo then
			s.y = suelo
			s.fase, s.tFase = "aterrizar", 0
			s.vel = Vector3.zero
			-- golpe: se aplasta de golpe y rebota como gelatina
			s.q = math.min(s.q, if s.pequeno then 0.75 else SLIME.qImpacto)
			s.vq = -2
		end
	elseif s.fase == "aterrizar" then
		s.y = suelo
		qObjetivo = 1
		if s.tFase >= SLIME.tAterrizar then
			s.fase, s.tFase = "suelo", 0
			s.espera = SLIME.pausa[1] + math.random() * (SLIME.pausa[2] - SLIME.pausa[1])
		end
	end

	-- Muelle amortiguado de la deformacion (subpasos para que no tiemble con pocos FPS)
	local pasos = math.max(1, math.ceil(dt * 240))
	local h = dt / pasos
	for _ = 1, pasos do
		s.vq += (SLIME.wMuelle * SLIME.wMuelle * (qObjetivo - s.q) - 2 * SLIME.amortiguacion * SLIME.wMuelle * s.vq) * h
		s.q += s.vq * h
	end
	s.q = math.clamp(s.q, 0.45, 1.6)

	-- Mira hacia donde salta; parado, hacia donde mira su dueno
	local mirarA = if s.vel.Magnitude > 0.5 then s.vel.Unit elseif distancia > SLIME.distanciaParar then plano.Unit else horizontal(cf.LookVector)
	a.mira = horizontal(a.mira:Lerp(mirarA, math.min(1, dt * 8)))
	a.pos = Vector3.new(a.pos.X, s.y, a.pos.Z)
	deformarSlime(a, CFrame.lookAt(a.pos, a.pos + a.mira), s.q, t)
end

local function animar(a: Activa, raiz: BasePart, t: number, dt: number)
	if a.slime then
		animarSlime(a, raiz, t, dt)
		return
	end
	local montado = a.jugador:GetAttribute("Montado") == true
	local cf = raiz.CFrame
	local derecha = horizontal(cf.RightVector)
	local delante = horizontal(cf.LookVector)
	local vuela = a.movimiento ~= "Saltar"
	-- Sitio: detras y a la derecha del dueno (mas lejos si va a caballo); las voladoras sobre el hombro
	local costado = if montado then 3.4 elseif vuela then 1.9 else 2.3
	local atras = if montado then 4.5 elseif vuela then 1.1 else 2.8
	local objetivo = cf.Position + derecha * costado - delante * atras
	local plano = Vector3.new(objetivo.X - a.pos.X, 0, objetivo.Z - a.pos.Z)
	local anterior = a.pos
	if plano.Magnitude > DISTANCIA_TELETRANSPORTE then
		a.pos = Vector3.new(objetivo.X, cf.Position.Y, objetivo.Z)
	else
		local rapidez = if vuela then 3.5 else 5
		a.pos += plano * math.min(1, dt * rapidez)
	end
	local mov = Vector3.new(a.pos.X - anterior.X, 0, a.pos.Z - anterior.Z)
	local velocidad = if dt > 0 then mov.Magnitude / dt else 0

	-- Hacia donde mira: hacia donde va; parado, hacia donde mira su dueno
	local mirarA = if velocidad > 0.6 then mov.Unit else delante
	a.mira = horizontal(a.mira:Lerp(mirarA, math.min(1, dt * 6)))

	local y: number
	local aire, empuje, encogido = 0, 0, 0
	if a.movimiento == "Saltar" then
		local suelo = sueloEn(a.pos, cf.Position.Y - 3)
		if velocidad > 0.8 or (a.salto > 0 and a.salto < VUELO) then
			a.salto += dt * (1.9 + math.min(velocidad, 30) * 0.05)
			if a.salto >= 1 then
				a.salto -= 1
			end
			aire, empuje, encogido = cicloSalto(a.salto)
		else
			a.salto = 0
			-- En reposo: algun saltito suelto
			if os.clock() >= a.proximoSaltito then
				a.proximoSaltito = os.clock() + 2.5 + math.random() * 4
				a.saltando = 1
			end
			if a.saltando > 0 then
				a.saltando = math.max(0, a.saltando - dt * 2.2)
				aire, empuje, encogido = cicloSalto((1 - a.saltando) * 0.999)
				aire *= 0.45
			end
		end
		local parado = velocidad <= 0.8 and a.saltando <= 0
		a.atento += ((if parado then 1 else 0) - a.atento) * (1 - math.exp(-dt * (if parado then 3 else 14)))
		y = suelo + SALTO_ALTO * aire
	elseif a.movimiento == "Flotar" then
		local suelo = sueloEn(a.pos, cf.Position.Y - 3)
		y = math.max(suelo + 1.2, cf.Position.Y - 3 + a.altura) + 0.25 * math.sin(t * 2 + a.fase)
	else
		y = cf.Position.Y + a.altura + 0.3 * math.sin(t * 1.7 + a.fase)
	end
	a.pos = Vector3.new(a.pos.X, y, a.pos.Z)

	-- El conejo levanta el pecho al despegar y lo baja al caer; el dragoncito se inclina al avanzar
	local inclinacion = if a.movimiento == "Saltar" then 0.34 * empuje * aire ^ 0.4 - 0.08 * encogido elseif a.movimiento == "Volar" then -math.clamp(velocidad / 40, 0, 0.3) else 0
	local base = CFrame.lookAt(a.pos, a.pos + a.mira) * CFrame.Angles(inclinacion, 0, 0)
	-- Cada grupo gira sobre su pivote; las orejas cuelgan ademas de la cabeza
	local function giro(grupo: string, pivote: Vector3): CFrame?
		local rot = rotacionGrupo(a, grupo, t, aire, empuje, encogido)
		return if rot then CFrame.new(pivote) * rot * CFrame.new(-pivote) else nil
	end
	local cabeza = CFrame.identity
	for _, p in ipairs(a.piezas) do
		if p.grupo == "Cabeza" then
			cabeza = giro("Cabeza", p.pivote) or cabeza
			break
		end
	end
	for _, p in ipairs(a.piezas) do
		if p.grupo == "Cabeza" then
			p.parte.CFrame = base * cabeza * p.reposo
		else
			local g = giro(p.grupo, p.pivote)
			local padre = if p.grupo == "OrejaIzq" or p.grupo == "OrejaDer" then base * cabeza else base
			p.parte.CFrame = if g then padre * g * p.reposo else padre * p.reposo
		end
	end
end

local function fijarVisible(a: Activa, visible: boolean)
	if a.visible == visible then
		return
	end
	a.visible = visible
	a.modelo.Parent = if visible then carpeta else nil
end

local t = 0
RunService.RenderStepped:Connect(function(dt: number)
	t += dt
	if os.clock() - ultimaLista > 1 then
		ultimaLista = os.clock()
		actualizarFiltro()
	end
	local camara = Workspace.CurrentCamera
	local posCamara = if camara then camara.CFrame.Position else Vector3.zero
	for jugador, a in pairs(activas) do
		local char = jugador.Character
		local raiz = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not raiz or not raiz:IsA("BasePart") or not hum or hum.Health <= 0 then
			fijarVisible(a, false)
			continue
		end
		if (raiz.Position - posCamara).Magnitude > DISTANCIA then
			fijarVisible(a, false)
			continue
		end
		if not a.visible then
			-- Vuelve a aparecer junto a su dueno (no recorriendo el mapa)
			a.pos = raiz.Position
			fijarVisible(a, true)
		end
		animar(a, raiz, t, dt)
	end
end)

local function vigilar(jugador: Player)
	jugador:GetAttributeChangedSignal(Mascotas.ATRIBUTO_ACTIVA):Connect(function()
		crear(jugador)
	end)
	crear(jugador)
end

Players.PlayerAdded:Connect(vigilar)
Players.PlayerRemoving:Connect(quitar)
for _, jugador in ipairs(Players:GetPlayers()) do
	task.spawn(vigilar, jugador)
end
