--!strict
-- AnimadorEnemigos: animacion procedural (sin AnimationIds) de enemigos hechos con piezas.
--
-- IAEnemigos (servidor) convierte las WeldConstraint de las extremidades en Motor6D con:
--   * atributo RolIA  : "Cuerpo", "Femur", "Tibia", "Pierna", "Brazo", "Pata", "Cabeza", "Hocico", "Cola"
--   * atributo Lado   : -1 izquierda / 1 derecha
--   * atributo Indice : orden delante-atras (patas de Arana 1..4, patas de Lobo 1 delantera / 2 trasera)
--   * atributo C0Base : C0 en reposo
-- El pivote de cada Motor6D esta alineado con el HumanoidRootPart (X derecha, Y arriba, -Z delante),
-- asi que las rotaciones de este modulo son siempre "hacia delante", "hacia arriba", etc.
--
-- En el cliente: motor.C0 = C0Base * desplazamiento, interpolado suavemente cada frame.
-- El servidor sincroniza el ataque con el atributo AtaqueSeq del Model (se incrementa en cada golpe).

local ConfigEnemigos = require(script.Parent:WaitForChild("ConfigEnemigos"))

type Junta = {
	motor: Motor6D,
	base: CFrame,
	rol: string,
	lado: number,
	indice: number,
	arma: boolean, -- Bandido: este brazo sostiene el cuchillo (atributo ConArma del Motor6D)
	actual: CFrame,
}

type Contexto = {
	fase: number, -- ciclo de zancada (radianes)
	tiempo: number, -- tiempo acumulado (segundos)
	peso: number, -- 0 = quieto, 1 = corriendo a velocidad normal
	prep: number, -- 0..1 preparacion del ataque
	golpe: number, -- 0..1 golpe del ataque
	variante: number, -- 0 / 1 (Bandido alterna tajo y estocada)
	alerta: number, -- 0 = Idle, 1 = persiguiendo o atacando
}

export type Estado = {
	modelo: Model,
	raiz: BasePart,
	tipo: string,
	cfg: ConfigEnemigos.ConfigTipo,
	juntas: { Junta },
	fase: number,
	tiempo: number,
	velocidad: number,
	peso: number,
	alerta: number,
	ultimaPos: Vector3?,
	ataqueSeq: number,
	ataqueInicio: number?,
	variante: number,
	ctx: Contexto,
}

type FuncionPose = (j: Junta, c: Contexto) -> CFrame

local PI = math.pi
local sin, cos, abs, max = math.sin, math.cos, math.abs, math.max
local ANG = CFrame.Angles
local IDENTIDAD = CFrame.identity

local function pose(x: number, y: number, z: number, rx: number, ry: number, rz: number): CFrame
	return CFrame.new(x, y, z) * ANG(rx, ry, rz)
end

local function suave(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Divide el ataque en preparacion (prep) y golpe. El golpe llega a su maximo
-- justo en el instante de impacto que usa el servidor para aplicar el dano.
local function fasesAtaque(p: number, fImpacto: number): (number, number)
	local fi = math.clamp(fImpacto, 0.15, 0.9)
	local duracionGolpe = math.min(0.18, fi * 0.45)
	local inicioGolpe = fi - duracionGolpe
	if p < inicioGolpe then
		return suave(p / inicioGolpe), 0
	elseif p < fi then
		local t = (p - inicioGolpe) / duracionGolpe
		return 1 - t, t
	else
		local t = (p - fi) / math.max(0.001, 1 - fi)
		if t < 0.2 then
			return 0, 1
		end
		return 0, 1 - suave((t - 0.2) / 0.8)
	end
end

-- Patas alternas de la Arana: L1 R2 L3 R4 en una fase, el resto en la contraria.
local function faseArana(j: Junta, c: Contexto): number
	local par = (j.indice + (if j.lado > 0 then 1 else 0)) % 2
	return c.fase + (if par == 0 then 0 else PI)
end

local POSES: { [string]: { [string]: FuncionPose } } = {
	------------------------------------------------------------------
	Arana = {
		Cuerpo = function(_j, c)
			local w = c.peso
			local y = sin(c.fase * 2) * 0.06 * w + sin(c.tiempo * 1.7) * 0.03 * (1 - w)
			y += 0.12 * c.prep - 0.12 * c.golpe
			local z = 0.45 * c.prep - 1.2 * c.golpe -- se echa atras y embiste hacia delante
			local rx = 0.22 * c.prep - 0.16 * c.golpe -- se encabrita y luego baja la cabeza
			return pose(0, y, z, rx, 0, 0)
		end,
		Femur = function(j, c)
			local w = c.peso
			local ph = faseArana(j, c)
			local avance = sin(ph) * 0.34 * w * j.lado
			local elevar = max(0, cos(ph)) * 0.4 * w * j.lado
			elevar += sin(c.tiempo * 3 + j.indice * 1.3 + j.lado) * 0.03 * (1 - w) * j.lado
			local delantera = if j.indice == 1 then 1 elseif j.indice == 2 then 0.45 else 0
			local trasera = if j.indice >= 3 then 1 else 0
			elevar += j.lado * (0.95 * c.prep * delantera - 0.2 * c.golpe * delantera)
			avance += j.lado * (0.4 * c.golpe * delantera - 0.35 * c.golpe * trasera + 0.15 * c.prep * trasera)
			return ANG(0, avance, elevar)
		end,
		Tibia = function(j, c)
			local w = c.peso
			local ph = faseArana(j, c)
			local plegar = -j.lado * max(0, cos(ph)) * 0.45 * w
			local delantera = if j.indice == 1 then 1 elseif j.indice == 2 then 0.45 else 0
			plegar += -j.lado * 0.7 * c.prep * delantera + j.lado * 0.35 * c.golpe * delantera
			return ANG(0, 0, plegar)
		end,
	},
	------------------------------------------------------------------
	Golem = {
		Cuerpo = function(_j, c)
			local w = c.peso
			local y = -abs(sin(c.fase)) * 0.2 * w + sin(c.tiempo * 1.3) * 0.05 * (1 - w)
			y += 0.1 * c.prep - 0.35 * c.golpe
			local balanceo = sin(c.fase) * 0.07 * w
			local rx = 0.2 * c.prep - 0.32 * c.golpe - 0.05 * c.alerta
			return pose(0, y, -0.3 * c.golpe, rx, 0, balanceo)
		end,
		Pierna = function(j, c)
			local w = c.peso
			local ph = c.fase + (if j.lado > 0 then PI else 0)
			local rx = sin(ph) * 0.4 * w
			rx += (if j.lado > 0 then 0.25 else -0.15) * c.golpe
			return ANG(rx, 0, j.lado * 0.04 * c.golpe)
		end,
		Brazo = function(j, c)
			local w = c.peso
			local ph = c.fase + (if j.lado > 0 then PI else 0)
			local rx = -sin(ph) * 0.34 * w + sin(c.tiempo * 1.1 + j.lado) * 0.04 * (1 - w)
			rx += 2.75 * c.prep + 1.15 * c.golpe -- ambos brazos arriba y golpe vertical
			local rz = j.lado * 0.06 * w - j.lado * 0.28 * c.prep - j.lado * 0.12 * c.golpe
			return ANG(rx, 0, rz)
		end,
	},
	------------------------------------------------------------------
	Lobo = {
		Cuerpo = function(_j, c)
			local w = c.peso
			local y = abs(sin(c.fase)) * 0.18 * w + sin(c.tiempo * 2) * 0.03 * (1 - w)
			y += -0.25 * c.prep + 0.75 * c.golpe -- se agacha y salta
			local z = 0.2 * c.prep - 1.3 * c.golpe
			local rx = sin(c.fase + 0.6) * 0.1 * w - 0.12 * c.prep + 0.18 * c.golpe
			return pose(0, y, z, rx, 0, 0)
		end,
		Pata = function(j, c)
			local w = c.peso
			local delantera = j.indice == 1
			local ph = c.fase + (if delantera then 0 else PI) + (if j.lado > 0 then 0.35 else 0)
			local rx = sin(ph) * 0.75 * w
			if delantera then
				rx += -0.35 * c.prep + 0.95 * c.golpe
			else
				rx += 0.4 * c.prep - 0.75 * c.golpe
			end
			return ANG(rx, 0, 0)
		end,
		Cabeza = function(_j, c)
			local w = c.peso
			local rx = -sin(c.fase + 0.6) * 0.08 * w + sin(c.tiempo * 0.9) * 0.06 * (1 - w)
			local ry = sin(c.tiempo * 0.5) * 0.15 * (1 - w) * (1 - c.alerta)
			rx += 0.18 * c.prep - 0.3 * c.golpe
			return pose(0, 0, -0.45 * c.golpe, rx, ry, 0)
		end,
		Hocico = function(_j, c)
			return pose(0, 0, -0.1 * c.golpe, 0.38 * c.prep - 0.12 * c.golpe, 0, 0)
		end,
		Cola = function(_j, c)
			local w = c.peso
			local meneo = sin(c.tiempo * (4 + 9 * w)) * (0.22 + 0.3 * w)
			local rx = -0.35 * w + sin(c.tiempo * 1.1) * 0.05 - 0.4 * c.golpe
			return ANG(rx, meneo, 0)
		end,
	},
	------------------------------------------------------------------
	-- Bandido: el frente del rig (pivote) siempre es hacia delante, hacia el jugador. El torso solo
	-- gira unos grados (nunca de espaldas) y el cuchillo va en el brazo con ConArma:
	--   guardia: brazo adelantado (rx 1.0) con la hoja apuntando hacia delante y abajo
	--   tajo (variante 0): el brazo sube por encima del hombro (rx 2.75) y cae en diagonal hacia delante
	--   estocada (variante 1): el brazo se recoge (rx 0.45) y se lanza horizontal al frente (rx 1.5, z -0.75)
	Bandido = {
		Cuerpo = function(_j, c)
			local w = c.peso
			local y = abs(sin(c.fase)) * 0.1 * w + sin(c.tiempo * 1.5) * 0.02 * (1 - w)
			local ry = sin(c.fase) * 0.05 * w
			local rx = -0.06 * w
			local z = 0
			if c.variante == 0 then -- tajo: hombro del arma atras y luego al frente
				ry += -0.2 * c.prep + 0.14 * c.golpe
				rx += 0.04 * c.prep - 0.1 * c.golpe
			else -- estocada: se carga atras y se lanza
				ry += -0.1 * c.prep + 0.05 * c.golpe
				rx += -0.12 * c.golpe
				z = 0.12 * c.prep - 0.3 * c.golpe
			end
			return pose(0, y, z, rx, math.clamp(ry, -0.25, 0.25), 0)
		end,
		Cabeza = function(_j, c)
			local w = c.peso
			local giroTorso = if c.variante == 0 then (-0.2 * c.prep + 0.14 * c.golpe) else (-0.1 * c.prep + 0.05 * c.golpe)
			local ry = -sin(c.fase) * 0.05 * w - giroTorso * 0.9 -- la cabeza sigue mirando al objetivo
			return ANG(sin(c.tiempo * 0.8) * 0.03 * (1 - w) + 0.05 * c.alerta, ry, 0)
		end,
		Pierna = function(j, c)
			local w = c.peso
			local ph = c.fase + (if j.lado > 0 then 0 else PI)
			local rx = sin(ph) * 0.75 * w
			rx += (if j.lado > 0 then 0.45 else -0.35) * c.golpe
			return ANG(rx, 0, 0)
		end,
		Brazo = function(j, c)
			local w = c.peso
			if j.arma then
				local rx = 1.0 - sin(c.fase) * 0.2 * w -- guardia con el cuchillo adelantado
				local rz = j.lado * 0.1
				local z = 0
				if c.variante == 0 then
					rx += 1.75 * c.prep - 0.7 * c.golpe
					rz += j.lado * (0.3 * c.prep - 0.45 * c.golpe)
				else
					rx += -0.55 * c.prep + 0.5 * c.golpe
					rz += j.lado * (0.05 * c.prep - 0.2 * c.golpe)
					z = 0.5 * c.prep - 0.75 * c.golpe
				end
				return pose(0, 0, z, rx, 0, rz)
			end
			local ph = c.fase + PI
			local rx = -sin(ph) * 0.65 * w + 0.3 -- la otra mano adelantada, como cobertura
			local rz = j.lado * 0.08
			if c.variante == 0 then
				rx += 0.45 * c.prep - 0.35 * c.golpe
			else
				rx += -0.4 * c.prep - 0.6 * c.golpe
			end
			return pose(0, 0, 0, rx, 0, rz)
		end,
	},
}

local AnimadorEnemigos = {}

function AnimadorEnemigos.crear(modelo: Model, tipo: string): Estado?
	local raiz = modelo.PrimaryPart or modelo:FindFirstChild("HumanoidRootPart")
	if not raiz or not raiz:IsA("BasePart") then
		return nil
	end
	local poses = POSES[tipo]
	if not poses then
		return nil
	end

	local juntas: { Junta } = {}
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("Motor6D") then
			local rol = d:GetAttribute("RolIA")
			local base = d:GetAttribute("C0Base")
			if type(rol) == "string" and typeof(base) == "CFrame" and poses[rol] then
				local lado = d:GetAttribute("Lado")
				local indice = d:GetAttribute("Indice")
				local conArma = d:GetAttribute("ConArma")
				local ladoNum = if type(lado) == "number" then lado else 1
				table.insert(juntas, {
					motor = d,
					base = base,
					rol = rol,
					lado = ladoNum,
					indice = if type(indice) == "number" then indice else 1,
					arma = if type(conArma) == "boolean" then conArma else ladoNum > 0,
					actual = IDENTIDAD,
				})
			end
		end
	end
	if #juntas == 0 then
		return nil
	end

	local seq = modelo:GetAttribute("AtaqueSeq")
	local estado: Estado = {
		modelo = modelo,
		raiz = raiz,
		tipo = tipo,
		cfg = ConfigEnemigos.obtener(tipo),
		juntas = juntas,
		fase = math.random() * PI * 2,
		tiempo = math.random() * 10,
		velocidad = 0,
		peso = 0,
		alerta = 0,
		ultimaPos = nil,
		ataqueSeq = if type(seq) == "number" then seq else 0,
		ataqueInicio = nil,
		variante = 0,
		ctx = { fase = 0, tiempo = 0, peso = 0, prep = 0, golpe = 0, variante = 0, alerta = 0 },
	}
	return estado
end

function AnimadorEnemigos.actualizar(e: Estado, dt: number)
	if dt <= 0 or not e.raiz.Parent then
		return
	end
	if e.modelo:GetAttribute("Muerto") == true then
		return
	end

	-- Velocidad horizontal real (sirve tanto para el ritmo de zancada como para la mezcla)
	local p = e.raiz.Position
	local plano = Vector3.new(p.X, 0, p.Z)
	local instantanea = 0
	if e.ultimaPos then
		instantanea = math.min(60, (plano - (e.ultimaPos :: Vector3)).Magnitude / dt)
	end
	e.ultimaPos = plano
	e.velocidad += (instantanea - e.velocidad) * math.min(1, dt * 8)
	e.tiempo += dt

	-- Ataque sincronizado por el servidor
	local seq = e.modelo:GetAttribute("AtaqueSeq")
	if type(seq) == "number" and seq ~= e.ataqueSeq then
		e.ataqueSeq = seq
		e.ataqueInicio = e.tiempo
		e.variante = seq % 2
	end
	local prep, golpe, enAtaque = 0, 0, false
	if e.ataqueInicio then
		local progreso = (e.tiempo - (e.ataqueInicio :: number)) / e.cfg.duracionAtaque
		if progreso >= 1 then
			e.ataqueInicio = nil
		else
			prep, golpe = fasesAtaque(progreso, e.cfg.impacto / e.cfg.duracionAtaque)
			enAtaque = true
		end
	end

	local pesoObjetivo = math.clamp(e.velocidad / math.max(1, e.cfg.velocidad * 0.85), 0, 1.15)
	if enAtaque then
		pesoObjetivo *= 0.3
	end
	e.peso += (pesoObjetivo - e.peso) * math.min(1, dt * 6)
	e.fase = (e.fase + dt * e.velocidad * e.cfg.radianesPorStud) % (PI * 2)

	local estadoIA = e.modelo:GetAttribute("EstadoIA")
	local alertaObjetivo = if estadoIA == "Perseguir" or estadoIA == "Atacar" then 1 else 0
	e.alerta += (alertaObjetivo - e.alerta) * math.min(1, dt * 3)

	local c = e.ctx
	c.fase = e.fase
	c.tiempo = e.tiempo
	c.peso = e.peso
	c.prep = prep
	c.golpe = golpe
	c.variante = e.variante
	c.alerta = e.alerta

	local poses = POSES[e.tipo]
	local alpha = 1 - math.exp(-(if enAtaque then 26 else 12) * dt)
	for _, j in ipairs(e.juntas) do
		local fn = poses[j.rol]
		if fn and j.motor.Parent then
			j.actual = j.actual:Lerp(fn(j, c), alpha)
			j.motor.C0 = j.base * j.actual
		end
	end
end

-- Devuelve todas las uniones a la pose de reposo (al salir del rango de animacion).
function AnimadorEnemigos.restaurar(e: Estado)
	for _, j in ipairs(e.juntas) do
		j.actual = IDENTIDAD
		if j.motor.Parent then
			j.motor.C0 = j.base
		end
	end
	e.ultimaPos = nil
end

return AnimadorEnemigos