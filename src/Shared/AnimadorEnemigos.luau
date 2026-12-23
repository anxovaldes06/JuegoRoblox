--!strict
-- AnimadorEnemigos: animacion procedural (sin AnimationIds) de enemigos hechos con piezas.
--
-- IAEnemigos (servidor) convierte las WeldConstraint de las extremidades en Motor6D con:
--   * atributo RolIA  : "Cuerpo", "Femur", "Tibia", "Pierna", "Brazo", "Pata", "Cabeza", "Hocico", "Cola",
--                       "Antebrazo", "Muneca" (Trol), "Llama", "Orbe" (espiritus)
--   * atributo Lado   : -1 izquierda / 1 derecha
--   * atributo Indice : orden delante-atras (patas de Arana 1..4, patas de Lobo 1 delantera / 2 trasera)
--   * atributo C0Base : C0 en reposo
-- El pivote de cada Motor6D esta alineado con el HumanoidRootPart (X derecha, Y arriba, -Z delante),
-- asi que las rotaciones de este modulo son siempre "hacia delante", "hacia arriba", etc.
--
-- En el cliente: motor.C0 = C0Base * desplazamiento, interpolado suavemente cada frame.
-- El servidor sincroniza el ataque con el atributo AtaqueSeq del Model (se incrementa en cada golpe).

local ConfigEnemigos = require(script.Parent:WaitForChild("ConfigEnemigos"))
local ClipsPrimerJefe = require(script.Parent:WaitForChild("ClipsPrimerJefe")) -- (2026-12-23) La Parca y su cortejo

type Junta = {
	motor: Motor6D,
	base: CFrame,
	rol: string,
	lado: number,
	indice: number,
	arma: boolean, -- Bandido: este brazo sostiene el cuchillo (atributo ConArma del Motor6D)
	pieza: string, -- nombre de la pieza que mueve (clave de los clips)
	actual: CFrame,
	raiz: boolean, -- cuelga del HumanoidRootPart
	alto: number, -- altura de su pivote sobre el suelo, en reposo
}

type FuncionPose = (j: Junta, c: Contexto) -> CFrame

type Contexto = {
	fase: number, -- ciclo de zancada (radianes)
	tiempo: number, -- tiempo acumulado (segundos)
	peso: number, -- 0 = quieto, 1 = corriendo a velocidad normal
	prep: number, -- 0..1 preparacion del ataque
	golpe: number, -- 0..1 golpe del ataque
	variante: number, -- 0 / 1 (Bandido alterna tajo y estocada)
	alerta: number, -- 0 = Idle, 1 = persiguiendo o atacando
	rodar: number, -- 0..1 Golem de Carbon enroscado en bola (atributo Rodando)
	giro: number, -- angulo acumulado de la rodada (radianes)
	temblor: number, -- 0..1 encogiendose antes de rodar (tiembla y echa brasas)
	orbita: number, -- angulo acumulado de los cristales que orbitan (Espiritu Amatista)
	guardia: number, -- 0..1 escudo alzado (EstadoIA "Guardia", Esqueleto Guerrero)
	recarga: number, -- 0..1..0 tras el impacto (Esqueleto Arquero: la mano va al carcaj a por otra flecha)
	suelta: number, -- 0 hasta el instante del impacto, 1 desde el (Esqueleto Arquero: la cuerda suelta la flecha)
	clip: number, -- 0..1 reproduciendo un clip (La Parca y su cortejo)
	telaX: number, -- muelle de las telas: vuelo hacia delante/atras y hacia los lados (rad)
	telaZ: number,
	nacer: number, -- 1..0 saliendo de la tumba (Esqueletos, atributo NacioEn)
	muerte: number, -- 0..1 desarmandose (Esqueletos, atributos Muerto y MuerteLenta)
	grito: number, -- 0..1..0 al descubrir al jugador (Esqueletos)
}

export type Estado = {
	modelo: Model,
	raiz: BasePart,
	tipo: string,
	cfg: ConfigEnemigos.ConfigTipo,
	poses: { [string]: FuncionPose },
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
	-- Reaccion generica a golpes (cualquier tipo): muelle + direccion del empujon en ejes del rig
	reaccion: number,
	velReaccion: number,
	dirReaccion: Vector3,
	aturdidoHasta: number,
	rodar: number,
	giroRodada: number,
	guardia: number,
	-- (2026-12-08) Flecha montada en el arco (pieza "Flecha" del Esqueleto Arquero): se oculta al soltar
	flecha: { BasePart },
	flechaOculta: boolean,
	-- (2026-12-23) Clips de Blender (La Parca y su cortejo)
	clips: { [string]: ClipListo }?,
	clipInicio: number, -- ultimo ClipInicio visto
	clipPeso: number,
	torso: BasePart?,
	telaPos: Vector3?,
	telaRumbo: number,
	velTelaX: number,
	velTelaZ: number,
	-- (2026-12-23) Todos menos los de clips: aparicion, grito y muerte
	vivo: boolean,
	perfil: any, -- Perfil (nil en los esqueletos: lo llevan sus poses)
	suelo: number, -- altura del suelo respecto al HumanoidRootPart
	alto: number, -- altura total del modelo
	altoCuerpo: number, -- altura del pivote del cuerpo sobre el suelo
	frente: CFrame, -- giro del frente del modelo respecto al HumanoidRootPart (GiroFrontal)
	partes: { BasePart }, -- lo que se desvanece
	fundido: number, -- 0 visible .. 1 desvanecido
	hilo: BasePart?, -- seda de la que baja la Arana
	pisada: number,
	impactoVisto: boolean,
	marcha: number, -- 1 avanzando .. -1 retrocediendo (el Arquero camina hacia atras cuando te acercas)
	gritoInicio: number?,
	muerteInicio: number?,
	alma: PointLight?,
	estela: Trail?,
	tierra: ParticleEmitter?,
	polvo: number, -- cuenta para el siguiente soplo de tierra
}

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
			-- ataque 1: se echa atras y embiste a morder; ataque 2: se encabrita y clava las dos patas de delante
			local v = c.variante
			y += (0.12 + 0.5 * v) * c.prep - (0.12 + 0.1 * v) * c.golpe + 0.3 * c.grito
			local z = (0.45 - 0.1 * v) * c.prep - (1.2 - 0.3 * v) * c.golpe
			local rx = (0.22 + 0.4 * v) * c.prep - (0.16 + 0.12 * v) * c.golpe + 0.38 * c.grito
			return pose(0, y, z, rx, sin(c.fase) * 0.05 * w, sin(c.tiempo * 26) * 0.03 * c.grito)
		end,
		Femur = function(j, c)
			local w = c.peso
			local ph = faseArana(j, c)
			local avance = sin(ph) * 0.34 * w * j.lado
			local elevar = max(0, cos(ph)) * 0.4 * w * j.lado
			elevar += sin(c.tiempo * 3 + j.indice * 1.3 + j.lado) * 0.03 * (1 - w) * j.lado
			local delantera = if j.indice == 1 then 1 elseif j.indice == 2 then 0.45 else 0
			local trasera = if j.indice >= 3 then 1 else 0
			elevar += j.lado * ((0.95 + 0.35 * c.variante) * c.prep * delantera - 0.2 * c.golpe * delantera)
			elevar += j.lado * (1.05 + sin(c.tiempo * 24 + j.lado) * 0.14) * c.grito * delantera
			avance += j.lado * (0.4 * c.golpe * delantera - 0.35 * c.golpe * trasera + 0.15 * c.prep * trasera)
			return ANG(0, avance, elevar)
		end,
		Tibia = function(j, c)
			local w = c.peso
			local ph = faseArana(j, c)
			local plegar = -j.lado * max(0, cos(ph)) * 0.45 * w
			local delantera = if j.indice == 1 then 1 elseif j.indice == 2 then 0.45 else 0
			plegar += -j.lado * 0.7 * c.prep * delantera + j.lado * (0.35 + 0.3 * c.variante) * c.golpe * delantera
			return ANG(0, 0, plegar - j.lado * 0.3 * c.grito * delantera)
		end,
		-- (2026-12-23) Abdomen que late y se queda atras, y queliceros que se abren para morder (IAEnemigos.planArana)
		Abdomen = function(_j, c)
			local w = c.peso
			local late = sin(c.tiempo * 1.7 + 0.9) * 0.04 * (1 - w)
			return ANG(late + sin(c.fase * 2 - 0.8) * 0.06 * w - 0.2 * c.prep + 0.3 * c.golpe - 0.25 * c.grito + c.telaX * 0.3 - 0.3 * c.muerte, sin(c.fase - 0.6) * 0.1 * w + c.telaZ * 0.35, 0)
		end,
		Quelicero = function(j, c)
			local abre = 0.06 + max(0, sin(c.tiempo * 2.3)) * 0.08 + 0.55 * c.prep + 0.4 * c.grito
			return ANG(0.5 * c.prep - 0.35 * c.golpe + 0.4 * c.grito, 0, j.lado * (abre - 0.15 * c.golpe))
		end,
	},
	------------------------------------------------------------------
	Golem = {
		Cuerpo = function(_j, c)
			local w = c.peso
			local y = -abs(sin(c.fase)) * 0.2 * w + sin(c.tiempo * 1.3) * 0.05 * (1 - w)
			y += 0.1 * c.prep - 0.35 * c.golpe
			local balanceo = sin(c.fase) * 0.09 * w
			-- ataque 2: gancho con el brazo derecho, girando todo el torso
			local v = c.variante
			local rx = (0.2 - 0.12 * v) * c.prep - (0.32 - 0.1 * v) * c.golpe - 0.05 * c.alerta - 0.04 * w + 0.2 * c.grito
			local ry = sin(c.fase) * 0.07 * w + v * (-0.6 * c.prep + 0.65 * c.golpe)
			return pose(0, y, -0.3 * c.golpe, rx, ry, balanceo + sin(c.tiempo * 26) * 0.02 * c.grito)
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
			local v = c.variante
			local p, h = c.prep * (1 - v), c.golpe * (1 - v)
			rx += 2.75 * p + 1.15 * h -- ambos brazos arriba y golpe vertical
			local rz = j.lado * 0.06 * w - j.lado * 0.28 * p - j.lado * 0.12 * h
			-- grito: se golpea el pecho con los punos, uno tras otro
			local puno = max(0, sin(c.tiempo * 15 + (if j.lado > 0 then 0 else PI)))
			rx += (0.55 + 0.45 * puno) * c.grito
			rz += -j.lado * 0.35 * c.grito
			if v > 0 then
				if j.lado > 0 then
					return ANG(0, -0.75 * c.prep + 0.7 * c.golpe, 0) * ANG(rx + 1.15 * c.prep + 1.5 * c.golpe, 0, rz + 0.5 * c.prep)
				end
				rx += 0.75 * c.prep - 0.7 * c.golpe
				rz -= 0.35 * c.golpe
			end
			return ANG(rx, 0, rz)
		end,
		-- (2026-12-22) Codos y cabeza de los golems nuevos (ModelosGolems, rig por datos); los antiguos no tienen estas juntas
		Antebrazo = function(j, c)
			local w = c.peso
			local rx = 0.12 + 0.3 * w + sin(c.tiempo * 1.1 + j.lado) * 0.05 * (1 - w)
			return ANG(rx + 0.25 * c.alerta + (0.35 + 0.6 * c.variante) * c.prep - 0.3 * c.golpe + 1.25 * c.grito, 0, 0)
		end,
		Cabeza = function(_j, c)
			local quieto = (1 - c.peso) * (1 - c.alerta)
			local rx = sin(c.tiempo * 1.3 + 0.8) * 0.04 - 0.1 * c.prep + 0.26 * c.golpe + 0.3 * c.grito
			return ANG(rx, sin(c.tiempo * 0.45) * 0.45 * quieto + c.variante * (0.45 * c.prep - 0.5 * c.golpe), -sin(c.fase) * 0.06 * c.peso)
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

-- El Goblin se monta con el mismo plan que el Bandido en IAEnemigos (Cuerpo, Brazo, Pierna, Cabeza)
POSES.Goblin = POSES.Bandido

-- Golem de Carbon: mismo rig que el Golem (planGolem). Su ataque normal es un pisoton a dos brazos mas
-- exagerado; para la embestida rodante se enrosca en una bola (torso, cabeza y brazos giran sobre X)
-- con las piernas recogidas. Al encogerse (preparacion) tiembla.
local poseGolem = POSES.Golem
POSES.GolemCarbon = {
	Cuerpo = function(j, c)
		local normal = poseGolem.Cuerpo(j, c)
		-- pisoton: se hunde mas y se inclina mas hacia el suelo
		normal = normal * pose(0, -0.15 * c.golpe, 0, -0.12 * c.golpe, 0, 0)
		if c.temblor > 0.001 then
			normal = normal * ANG(sin(c.tiempo * 41) * 0.03 * c.temblor, 0, sin(c.tiempo * 37) * 0.04 * c.temblor)
		end
		if c.rodar <= 0.001 then
			return normal
		end
		local bola = pose(0, -1.15 * c.rodar, 0.1 * c.rodar, c.giro - 0.55 * c.rodar, 0, 0)
		return normal:Lerp(bola, c.rodar)
	end,
	Pierna = function(j, c)
		return poseGolem.Pierna(j, c):Lerp(ANG(1.35, 0, j.lado * 0.12), c.rodar)
	end,
	Brazo = function(j, c)
		local normal = poseGolem.Brazo(j, c) * ANG(0.25 * c.prep, 0, 0)
		return normal:Lerp(ANG(1.0, 0, -j.lado * 1.15), c.rodar)
	end,
	Antebrazo = function(j, c)
		return poseGolem.Antebrazo(j, c):Lerp(ANG(1.5, 0, 0), c.rodar)
	end,
	Cabeza = function(j, c)
		return poseGolem.Cabeza(j, c):Lerp(ANG(-0.8, 0, 0), c.rodar)
	end,
}

-- Guardian de Amatista (planFlotante): flota y se mece sin piernas. En reposo sube y baja despacio con los
-- brazos abiertos y la cola de cristal ondeando; al moverse se inclina hacia delante y la cola queda atras.
-- Ataque (pulso de amatista): se eleva echandose atras con los brazos en alto (prep) y los descarga hacia
-- delante y abajo mientras se lanza contra el suelo (golpe). Los Orbe_N giran alrededor del cuerpo, mas
-- rapido en combate y a toda velocidad durante el pulso.
POSES.GuardianAmatista = {
	Cuerpo = function(_j, c)
		local w = c.peso
		local y = sin(c.tiempo * 1.6) * 0.22 + 0.45 * c.prep - 0.55 * c.golpe + 0.5 * c.grito
		local rx = -0.16 * w + 0.28 * c.prep - 0.38 * c.golpe + 0.18 * c.grito
		-- ataque 2: gira sobre si mismo al descargar el pulso
		local ry = c.variante * (-0.7 * c.prep + 0.5 * c.golpe)
		local rz = sin(c.tiempo * 0.9) * 0.05 + sin(c.fase) * 0.04 * w
		return pose(0, y, -0.45 * c.golpe, rx, ry, rz)
	end,
	Cabeza = function(_j, c)
		local rx = sin(c.tiempo * 1.1) * 0.05 + 0.12 * c.prep - 0.22 * c.golpe + 0.25 * c.grito
		local ry = sin(c.tiempo * 0.6) * 0.22 * (1 - c.alerta) + c.variante * (0.6 * c.prep - 0.4 * c.golpe)
		return ANG(rx, ry, sin(c.tiempo * 0.8) * 0.04)
	end,
	Brazo = function(j, c)
		local w = c.peso
		local ondula = sin(c.tiempo * 1.4 + j.lado)
		local rx = 0.18 + ondula * 0.08 - 0.35 * w
		local rz = j.lado * (0.14 + ondula * 0.05)
		local v = c.variante
		rx += (2.6 - 1.5 * v) * c.prep + (0.95 + 0.3 * v) * c.golpe + 0.5 * c.grito -- arriba y luego descarga al frente
		rz += j.lado * ((0.35 + 0.9 * v) * c.prep + (0.5 - 0.35 * v) * c.golpe + 1.1 * c.grito) -- abiertos en el pulso
		return ANG(rx, 0, rz)
	end,
	Cola = function(_j, c)
		local w = c.peso
		local rx = sin(c.tiempo * 0.9) * 0.08 - 0.4 * w - 0.2 * c.prep + 0.35 * c.golpe
		local rz = sin(c.tiempo * 1.3) * 0.14 * (1 - 0.5 * w)
		return ANG(rx, 0, rz)
	end,
	Orbe = function(j, c)
		local y = sin(c.tiempo * 2 + j.indice * 2.1) * 0.3 + 0.8 * c.prep - 0.3 * c.golpe + 0.6 * c.grito
		return CFrame.new(0, y, 0) * ANG(0, c.orbita, 0)
	end,
}

-- Espiritu Amatista (modelo importado, planFlotante): fantasma de amatista sin brazos. Flota ondulando,
-- con el aura de fuego (Llama) titilando, los jirones (Cola) ondeando y las chispas (Orbe) girando.
-- Conjuro: se echa atras y se eleva temblando mientras el aura se aviva y gira (prep: el orbe se carga en
-- su boca, ver ReaccionesCombate "conjuro") y se lanza de frente al soltar el orbe (golpe).
POSES.EspirituAmatista = {
	Cuerpo = function(_j, c)
		local w = c.peso
		local temblor = sin(c.tiempo * 31) * 0.035 * (c.prep + 1.6 * c.grito)
		local y = sin(c.tiempo * 1.8) * 0.3 + 0.4 * c.prep - 0.25 * c.golpe + 0.7 * c.grito
		local rx = -0.14 * w + 0.35 * c.grito + 0.32 * c.prep - 0.5 * c.golpe + temblor
		local ry = sin(c.tiempo * 0.7) * 0.08 * (1 - c.alerta)
		local rz = sin(c.tiempo * 1.1) * 0.06 + sin(c.tiempo * 27) * 0.03 * c.prep
		return pose(0, y, -0.7 * c.golpe + 0.25 * c.prep, rx, ry, rz)
	end,
	Llama = function(_j, c)
		local aviva = c.prep + c.golpe + c.grito
		local rx = sin(c.tiempo * 5.3) * (0.04 + 0.06 * aviva)
		local ry = sin(c.tiempo * 2.3) * 0.18 + sin(c.tiempo * 9) * 0.35 * c.prep
		local rz = sin(c.tiempo * 4.1) * (0.05 + 0.07 * aviva)
		return ANG(rx, ry, rz)
	end,
	Cola = function(_j, c)
		local w = c.peso
		local rx = sin(c.tiempo * 1.5) * 0.12 - 0.45 * w - 0.25 * c.prep + 0.45 * c.golpe
		local rz = sin(c.tiempo * 2.1) * 0.18 * (1 + c.prep)
		return ANG(rx, 0, rz)
	end,
	Orbe = function(_j, c)
		local y = sin(c.tiempo * 1.5) * 0.15 + 0.5 * c.prep - 0.2 * c.golpe
		return CFrame.new(0, y, 0) * ANG(0, c.orbita, 0)
	end,
}

-- Trol de las Cavernas (planTrol): andar pesado balanceandose, con la maza (brazo ConArma) colgando al
-- frente y el otro brazo en contrapeso. Mazazo: ruge echando la cabeza y el torso atras mientras alza la
-- maza por encima de la cabeza (prep) y la descarga de frente contra el suelo inclinandose (golpe).
POSES.TrolCaverna = {
	-- El pivote del cuerpo esta en la cadera (IAEnemigos.planTrol): solo gira; sin desplazarse, la base del
	-- torso no se separa de las piernas.
	Cuerpo = function(_j, c)
		local w = c.peso
		local v = c.variante
		-- ataque 2: reves con el brazo libre antes de volver a alzar la maza
		local rx = -0.08 * w + (0.2 - 0.12 * v) * c.prep - (0.36 - 0.14 * v) * c.golpe + sin(c.tiempo * 1.2) * 0.015 * (1 - w) + 0.18 * c.grito
		local ry = sin(c.fase) * 0.06 * w + v * (0.5 * c.prep - 0.55 * c.golpe)
		local rz = sin(c.fase) * 0.06 * w
		return ANG(rx, ry, rz)
	end,
	Cabeza = function(_j, c)
		local w = c.peso
		local rx = sin(c.tiempo * 0.9) * 0.04 * (1 - w) + 0.3 * c.prep - 0.22 * c.golpe + 0.42 * c.grito
		local ry = sin(c.tiempo * 0.45) * 0.25 * (1 - w) * (1 - c.alerta) + sin(c.tiempo * 17) * 0.08 * c.grito + c.variante * (-0.35 * c.prep + 0.4 * c.golpe)
		return ANG(rx, ry, sin(c.fase) * 0.05 * w)
	end,
	Pierna = function(j, c)
		local w = c.peso
		local ph = c.fase + (if j.lado > 0 then PI else 0)
		local rx = sin(ph) * 0.45 * w
		rx += (if j.lado > 0 then 0.3 else -0.2) * c.golpe -- abre la zancada al descargar
		return ANG(rx, 0, j.lado * 0.05 * c.golpe)
	end,
	-- Trol articulado (ModeloTrolCaverna + generar_trol_articulado.py): hombro (Brazo), codo (Antebrazo) y
	-- puno (Muneca, solo la maza). Golpe RECTO: todo gira sobre X (sin giros laterales), asi la maza sube y
	-- baja en un plano vertical, de frente. Angulos en el pico de la preparacion y del golpe, los mismos que
	-- la preview de Blender: maza en alto sobre la cabeza (hombro 2.75, codo 0.45, muneca -1.0) y descarga
	-- con brazo y maza en linea, apuntando al frente y un poco abajo (hombro 1.2, codo 0.2, muneca -1.35).
	Brazo = function(j, c)
		local w = c.peso
		if j.arma then
			local rx = 0.05 - sin(c.fase) * 0.22 * w + sin(c.tiempo * 1.1) * 0.03 * (1 - w)
			local v = 1 - c.variante
			rx += 2.7 * c.prep * v + 1.15 * c.golpe * v - 0.45 * c.golpe * c.variante + 0.5 * c.grito
			return ANG(rx, 0, j.lado * 0.5 * c.grito)
		end
		local rx = 0.05 - sin(c.fase + PI) * 0.35 * w
		local v = c.variante
		rx += (-0.35 + 1.45 * v) * c.prep + (0.4 + 1.05 * v) * c.golpe + 0.5 * c.grito -- contrapeso (o reves)
		local rz = j.lado * (0.04 + (0.3 + 0.55 * v) * c.prep + 0.6 * c.grito)
		return ANG(0, v * (0.35 * c.prep - 0.75 * c.golpe), 0) * ANG(rx, 0, rz)
	end,
	Antebrazo = function(j, c)
		local w = c.peso
		if j.arma then
			local v = 1 - c.variante
			return ANG(0.1 + 0.15 * w + 0.35 * c.prep * v + 0.1 * c.golpe * v + 0.5 * c.grito, 0, 0)
		end
		return ANG(0.15 + 0.25 * w + (0.45 + 0.6 * c.variante) * c.prep + (0.35 - 0.25 * c.variante) * c.golpe + 0.7 * c.grito, 0, 0)
	end,
	Muneca = function(_j, c)
		local w = c.peso
		return ANG(sin(c.fase) * 0.12 * w + sin(c.tiempo * 1.3) * 0.04 * (1 - w) - (1.0 * c.prep + 1.35 * c.golpe) * (1 - c.variante), 0, 0)
	end,
}

-- Telas que cuelgan: al avanzar se quedan atras (giro -X) y ondean con un desfase por tramo
local function telaCortejo(j: Junta, c: Contexto, arrastre: number, onda: number): CFrame
	local viento = sin(c.tiempo * 2.1 - j.indice * 0.95) * onda * (1 + 1.4 * c.peso)
	-- cuanto mas abajo el tramo, mas tarde y mas lejos llega el latigazo
	local latigo = 0.35 + 0.22 * j.indice
	return ANG(-arrastre * c.peso + viento + c.telaX * latigo, 0, sin(c.tiempo * 1.3 - j.indice * 0.7) * onda * 0.5 + c.telaZ * latigo)
end

-- (2026-12-23, v3) Esqueletos vikingos (ModeloEsqueleto). Juntas: Cuerpo (cintura), Cabeza (cuello), Brazo (hombro),
-- Antebrazo (codo), Muneca (hacha, solo Guerrero), Pierna (cadera), Espinilla (rodilla), Pie (tobillo), Capa, Falda y
-- Colgante (trenzas). Signos: en brazos y piernas rx > 0 = al frente / arriba; en Cuerpo y Cabeza rx < 0 = hacia
-- delante; ry > 0 = giro a la izquierda; en brazos y piernas rz = lado * x con x > 0 hacia fuera; en la rodilla rx < 0
-- dobla. Ademas de andar y atacar:
--   nacer  1 -> 0 : sale de la tumba (IAEnemigos pone NacioEn y no lo suelta hasta que acaba)
--   grito  0..1..0: al ver al jugador; el Guerrero golpea el escudo con el hacha y el Arquero alza el arco
--   muerte 0 -> 1 : se desarma y los huesos caen al suelo (dura MuerteLenta)
local LARGO_PIERNA = 2.94 -- cadera -> tobillo (ModeloEsqueleto.piernas)

-- Mezcla ponderada: base con peso (1 - suma de los demas) + cada {valor, peso}. Pesos ya recortados a 0..1.
local function mezcla(base: number, ...: { number }): number
	local suma, acumulado = 0, 0
	for _, par in ipairs({ ... }) do
		suma += par[2]
		acumulado += par[1] * par[2]
	end
	return base * math.max(0, 1 - suma) + acumulado
end

-- Huesos sueltos: temblor pequeno y rapido, mas fuerte al salir de la tumba
local function traqueteo(c: Contexto, semilla: number): number
	return sin(c.tiempo * 31 + semilla * 2.7) * (0.006 + 0.012 * c.peso + 0.05 * c.nacer)
end

-- Postura de las piernas: `flexion` = angulo del muslo de quien se agacha (la rodilla dobla el doble y los pies siguen
-- en el suelo) y `paso` = pierna izquierda adelantada y derecha atras.
type Apoyo = { flexion: number, paso: number }

local function alturaEsqueleto(c: Contexto, ap: Apoyo): number
	local w = c.peso
	local baja = LARGO_PIERNA * (1 - cos(ap.flexion)) + LARGO_PIERNA * (1 - cos(ap.paso)) * 0.8
	local bote = (abs(cos(c.fase)) - 0.6) * 0.2 * w -- mas alto con las piernas juntas
	local tumba = c.nacer * c.nacer * -8.2
	return -baja + bote + sin(c.tiempo * 1.6) * 0.02 * (1 - w) + tumba
end

local function musloEsqueleto(j: Junta, c: Contexto, ap: Apoyo): number
	local ph = c.fase + (if j.lado > 0 then PI else 0)
	return ap.flexion + ap.paso * (if j.lado < 0 then 1 else -1) + sin(ph) * 0.62 * c.peso + 0.06 * c.peso
end

local function rodillaEsqueleto(j: Junta, c: Contexto, ap: Apoyo): number
	local ph = c.fase + (if j.lado > 0 then PI else 0)
	return -2 * ap.flexion - max(0, cos(ph + 0.35)) * 1.05 * c.peso - 0.08 * c.peso - (if j.lado > 0 then 0.35 * ap.paso else 0)
end

-- Huesos por el suelo: cada junta se suelta y cae por su cuenta, con un rebote
local function caida(m: number, retraso: number): number
	local t = math.clamp((m - retraso) / math.max(0.05, 0.62 - retraso * 0.5), 0, 1.4)
	if t < 1 then
		return t * t
	end
	local r = (t - 1) / 0.4
	return 1 - math.sin(math.min(1, r) * PI) * 0.07
end

local function muerteEsqueleto(j: Junta, c: Contexto): CFrame?
	local m = c.muerte
	if m <= 0 then
		return nil
	end
	local rol, l = j.rol, j.lado
	if rol == "Cuerpo" then
		local k = caida(m, 0.12)
		return pose(0, -2.75 * k, -0.35 * k, -1.32 * k, 0.25 * k, 0.12 * k)
	elseif rol == "Cabeza" then
		-- ejes del rig ya inclinados con el torso: +Y es hacia delante y -Z hacia el suelo
		local k = caida(m, 0)
		return pose(0.75 * k, 0.55 * k + 0.5 * max(0, m - 0.5), -0.25 * k, -1.1 * k - 1.6 * max(0, m - 0.45), 0.5 * k, 1.2 * k)
	elseif rol == "Brazo" then
		local k = caida(m, 0.05)
		return pose(0.45 * l * k, 0.1 * k, -0.35 * k, (1.7 + 0.5 * l) * k, 0, l * 0.75 * k)
	elseif rol == "Antebrazo" then
		return pose(0, -0.25 * caida(m, 0.15), 0, 0.5 * caida(m, 0.1), 0, l * -0.4 * m)
	elseif rol == "Muneca" then
		return ANG(-1.2 * caida(m, 0.1), 0.7 * m, 0)
	elseif rol == "Pierna" then
		local k = caida(m, 0.1)
		return pose(0.3 * l * k, -2.95 * k, 0.3 * k, (1.42 + 0.1 * l) * k, 0, l * 0.3 * k)
	elseif rol == "Espinilla" then
		return pose(0, -0.2 * caida(m, 0.2), 0, (0.12 - 0.1 * l) * caida(m, 0.1) - 1.3 * sin(math.min(1, m * 2.2) * PI) * 0.7, 0, l * 0.35 * m)
	elseif rol == "Pie" then
		return ANG(-0.5 * m, 0, l * 0.4 * m)
	elseif rol == "Capa" then
		return ANG(-0.12 * m, 0, 0)
	elseif rol == "Falda" then
		return ANG((if j.indice == 1 then 0.5 else -0.05) * m, 0, 0)
	end
	return IDENTIDAD
end

-- Piernas, pies y telas son iguales en los dos: solo cambia el apoyo de cada fase del ataque
local function comunesEsqueleto(apoyo: (Contexto) -> Apoyo): { [string]: FuncionPose }
	return {
		Pierna = function(j, c)
			local ap = apoyo(c)
			-- al salir de la tumba las piernas empujan por turnos
			local trepa = sin(c.nacer * 9 + j.lado) * 0.5 * c.nacer
			return muerteEsqueleto(j, c) or pose(0, alturaEsqueleto(c, ap), 0, musloEsqueleto(j, c, ap) + trepa, 0, j.lado * (0.05 + 0.1 * ap.flexion))
		end,
		Espinilla = function(j, c)
			return muerteEsqueleto(j, c) or ANG(rodillaEsqueleto(j, c, apoyo(c)), 0, 0)
		end,
		Pie = function(j, c)
			local ap = apoyo(c)
			-- la planta sigue al suelo y la punta se queda atras al despegar
			local ph = c.fase + (if j.lado > 0 then PI else 0)
			local plano = -(musloEsqueleto(j, c, ap) + rodillaEsqueleto(j, c, ap))
			return muerteEsqueleto(j, c) or ANG(plano * 0.8 - max(0, cos(ph + 0.35)) * 0.35 * c.peso, 0, 0)
		end,
		Capa = function(j, c)
			-- tela pesada y mojada: vuela menos que la del cortejo
			local viento = sin(c.tiempo * 2.1 - j.indice * 0.95) * 0.035 * (1 + 2 * c.peso)
			return muerteEsqueleto(j, c) or ANG(-0.06 * c.peso + viento + c.telaX * 0.45, 0, sin(c.tiempo * 1.3 - j.indice * 0.7) * 0.018 + c.telaZ * (0.2 + 0.16 * j.indice))
		end,
		Falda = function(j, c)
			local zancada = abs(sin(c.fase)) * c.peso + 0.8 * apoyo(c).paso + 0.5 * apoyo(c).flexion
			local aire = sin(c.tiempo * 1.9 + j.indice * 1.5) * 0.03
			local rx = if j.indice == 1 then 0.42 * zancada + aire + max(-0.04, c.telaX * 0.5) else -0.34 * zancada - 0.1 * c.peso + aire + math.min(0.04, c.telaX * 0.6)
			return muerteEsqueleto(j, c) or ANG(rx, 0, c.telaZ * 0.3)
		end,
		Colgante = function(j, c)
			return muerteEsqueleto(j, c) or ANG(max(-0.05, sin(c.fase * 2) * 0.12 * c.peso + 0.05 + c.telaX * 0.6), 0, sin(c.tiempo * 1.7 + j.lado) * 0.04 + c.telaZ * 0.7)
		end,
	}
end

local function cabezaEsqueleto(c: Contexto, rx: number, ry: number): CFrame
	local quieto = (1 - c.peso) * (1 - c.alerta)
	-- En reposo se le va la cabeza hacia un lado y la recoloca de un chasquido
	local ciclo = (c.tiempo * 0.16) % 1
	local ladeo = if ciclo < 0.82 then suave(ciclo / 0.82) * 0.3 else 0.3 * (1 - math.min(1, (ciclo - 0.82) * 22))
	-- risa muda: el craneo tiembla mientras grita
	local risa = sin(c.tiempo * 34) * 0.07 * c.grito
	local vista = -0.06 * c.alerta + sin(c.fase * 2 + 0.8) * 0.05 * c.peso
	return ANG(
		rx + vista + risa + 0.3 * c.grito + 0.5 * c.nacer + traqueteo(c, 3),
		ry + sin(c.tiempo * 0.5) * 0.35 * quieto - sin(c.fase) * 0.07 * c.peso,
		ladeo * quieto + sin(c.tiempo * 9) * 0.25 * c.nacer
	)
end

-- Pesos del guerrero. La guardia manda sobre el ataque. Hay dos ataques que alternan: hachazo desde arriba (p1, h1) y
-- tajo de lado a lado (p2, h2). a = persiguiendo, r = grito.
type Pesos = { g: number, p1: number, h1: number, p2: number, h2: number, a: number, r: number }
local function pesosGuerrero(c: Contexto): Pesos
	local g = c.guardia
	local p, h = c.prep * (1 - g), c.golpe * (1 - g)
	local libre = math.max(0, 1 - g - p - h)
	local r = c.grito * libre
	local lado = c.variante
	return { g = g, p1 = p * (1 - lado), h1 = h * (1 - lado), p2 = p * lado, h2 = h * lado, a = c.alerta * (libre - r) * 0.9, r = r }
end

local function apoyoGuerrero(c: Contexto): Apoyo
	local q = pesosGuerrero(c)
	local quieto = 1 - math.min(1, c.peso)
	return {
		flexion = 0.36 * q.g + 0.3 * (q.p1 + q.p2) + 0.34 * q.h1 + 0.3 * q.h2 + (0.16 * q.a + 0.1 * q.r) * quieto,
		paso = 0.3 * q.g - 0.12 * q.p1 + 0.52 * q.h1 - 0.2 * q.p2 + 0.42 * q.h2 + 0.2 * q.a * quieto,
	}
end

--   hachazo: carga el peso atras con el hacha por detras del hombro y la descarga con todo el cuerpo encima
--   tajo:    gira el torso con el brazo abierto a su derecha y barre a la altura del pecho hasta la izquierda
--   guardia: agazapado tras el escudo, con el hacha lista por encima
POSES.EsqueletoGuerrero = comunesEsqueleto(apoyoGuerrero)
POSES.EsqueletoGuerrero.Cuerpo = function(j, c)
	local w, q = c.peso, pesosGuerrero(c)
	local rx = -0.13 * w - 0.2 * q.g + 0.24 * q.p1 - 0.5 * q.h1 + 0.02 * q.p2 - 0.24 * q.h2 - 0.07 * q.a + 0.14 * q.r + 0.5 * c.nacer
	local ry = sin(c.fase) * 0.13 * w - 0.34 * q.g - 0.35 * q.p1 + 0.4 * q.h1 - 0.8 * q.p2 + 0.6 * q.h2 - 0.16 * q.a
	local rz = sin(c.fase) * 0.06 * w + sin(c.tiempo * 1.1) * 0.02 * (1 - w)
	return muerteEsqueleto(j, c) or pose(0, alturaEsqueleto(c, apoyoGuerrero(c)), -0.3 * q.h1 - 0.15 * q.h2 + 0.12 * q.p1, rx + traqueteo(c, 1), ry, rz + traqueteo(c, 2))
end
POSES.EsqueletoGuerrero.Cabeza = function(j, c)
	local q = pesosGuerrero(c)
	-- la cabeza compensa el giro del torso para no perder de vista al jugador
	local rx = 0.08 * q.g - 0.16 * q.p1 + 0.34 * q.h1 + 0.16 * q.h2 + 0.08 * c.peso
	return muerteEsqueleto(j, c) or cabezaEsqueleto(c, rx, 0.3 * q.g + 0.3 * q.p1 - 0.32 * q.h1 + 0.7 * q.p2 - 0.48 * q.h2 + 0.12 * q.a)
end
POSES.EsqueletoGuerrero.Brazo = function(j, c)
	local muerto = muerteEsqueleto(j, c)
	if muerto then
		return muerto
	end
	local w, q = c.peso, pesosGuerrero(c)
	local garra = c.nacer * (2.6 + sin(c.nacer * 14 + j.lado) * 0.4) -- sale abriendose paso con las manos
	if j.arma then
		local choque = abs(sin(c.tiempo * 11)) -- golpea el escudo con el hacha
		local rx = mezcla(0.1 - sin(c.fase) * 0.45 * w, { 1.35, q.g }, { 2.75, q.p1 }, { 0.95, q.h1 }, { 1.35, q.p2 }, { 1.4, q.h2 }, { 0.42 - sin(c.fase) * 0.2 * w, q.a }, { 0.85 + 0.35 * choque, q.r })
		local giro = mezcla(0, { -0.35, q.g }, { -1.15, q.p2 }, { 0.45, q.h2 }, { 0.35 * choque, q.r })
		local fuera = mezcla(0.1, { 0.25, q.g }, { 0.25, q.p1 }, { -0.3, q.h1 }, { 0.16, q.a }, { -0.25, q.r })
		return ANG(0, giro, 0) * ANG(rx + garra + traqueteo(c, 5), 0, j.lado * fuera)
	end
	-- brazo del escudo
	local rx = mezcla(0.16 - sin(c.fase + PI) * 0.35 * w, { 1.2, q.g }, { 0.95, q.p1 }, { 0.1, q.h1 }, { 1.05, q.p2 }, { -0.25, q.h2 }, { 0.78, q.a }, { 1.05, q.r })
	local fuera = mezcla(0.08, { -0.5, q.g }, { 0.1, q.p1 }, { 0.5, q.h1 }, { -0.2, q.p2 }, { 0.65, q.h2 }, { -0.22, q.a }, { -0.4, q.r })
	return ANG(rx + garra + traqueteo(c, 6), 0, j.lado * fuera)
end
POSES.EsqueletoGuerrero.Antebrazo = function(j, c)
	local muerto = muerteEsqueleto(j, c)
	if muerto then
		return muerto
	end
	local w, q = c.peso, pesosGuerrero(c)
	if j.arma then
		return ANG(mezcla(0.25 + 0.3 * w, { 1.15, q.g }, { 0.95, q.p1 }, { 0.1, q.h1 }, { 0.75, q.p2 }, { 0.12, q.h2 }, { 0.75, q.a }, { 0.8, q.r }), 0, 0)
	end
	return ANG(mezcla(0.4 + 0.25 * w, { 0.95, q.g }, { 0.9, q.p1 }, { 0.5, q.h1 }, { 0.95, q.p2 }, { 0.5, q.h2 }, { 0.8, q.a }, { 0.9, q.r }), 0, 0)
end
POSES.EsqueletoGuerrero.Muneca = function(j, c)
	local muerto = muerteEsqueleto(j, c)
	if muerto then
		return muerto
	end
	local q = pesosGuerrero(c)
	local reposo = sin(c.fase) * 0.1 * c.peso + sin(c.tiempo * 1.3) * 0.04 * (1 - c.peso)
	local rx = mezcla(reposo, { -1.5, q.g }, { -1, q.p1 }, { -2.45, q.h1 }, { -2.6, q.p2 }, { -3, q.h2 }, { -0.75, q.a }, { -1.3, q.r })
	-- en el tajo el filo mira hacia donde barre
	return ANG(rx, 0, 0) * ANG(0, 1.45 * math.min(1, q.p2 + q.h2), 0)
end

-- Arquero: arco en la mano izquierda (ConArma) y flecha montada (pieza "Flecha", la oculta actualizar() desde la suelta
-- hasta que la mano vuelve del carcaj).
--   apuntado: se planta de lado (hombro izquierdo hacia el blanco) y los dos brazos lo compensan, asi el arco y la flecha
--             siguen AL FRENTE; tensado (prep): la mano derecha lleva la cuerda hasta la mejilla con el codo alto
--   suelta (golpe): la mano sale despedida atras y el arco retrocede; recarga: baja el arco y busca otra flecha
local GIRO_ARQUERO = 0.55
local function apuntarArquero(c: Contexto): number
	return math.min(1, c.prep + c.golpe * (1 - c.recarga))
end
local function apoyoArquero(c: Contexto): Apoyo
	local quieto = 1 - math.min(1, c.peso)
	local ap = apuntarArquero(c)
	return {
		flexion = 0.2 * ap + 0.12 * c.recarga + 0.12 * c.alerta * quieto * (1 - ap),
		paso = 0.32 * ap + 0.15 * c.recarga + 0.12 * c.alerta * quieto * (1 - ap),
	}
end
POSES.EsqueletoArquero = comunesEsqueleto(apoyoArquero)
POSES.EsqueletoArquero.Cuerpo = function(j, c)
	local w, apuntar = c.peso, apuntarArquero(c)
	local suelta = c.golpe * (1 - c.recarga)
	local rx = -0.12 * w - 0.05 * c.alerta + 0.05 * c.prep + 0.12 * suelta - 0.1 * c.recarga + 0.14 * c.grito + 0.5 * c.nacer
	local ry = sin(c.fase) * 0.13 * w * (1 - apuntar) - GIRO_ARQUERO * apuntar - 0.25 * c.recarga
	return muerteEsqueleto(j, c) or pose(0, alturaEsqueleto(c, apoyoArquero(c)), 0.12 * suelta, rx + traqueteo(c, 1), ry, sin(c.fase) * 0.06 * w + traqueteo(c, 2))
end
POSES.EsqueletoArquero.Cabeza = function(j, c)
	return muerteEsqueleto(j, c) or cabezaEsqueleto(c, 0.02 * c.prep, GIRO_ARQUERO * 0.95 * apuntarArquero(c) + 0.3 * c.recarga) * ANG(0, 0, -0.12 * c.prep)
end
POSES.EsqueletoArquero.Brazo = function(j, c)
	local muerto = muerteEsqueleto(j, c)
	if muerto then
		return muerto
	end
	local w, apuntar = c.peso, apuntarArquero(c)
	local suelta = c.golpe * (1 - c.recarga)
	local garra = c.nacer * (2.6 + sin(c.nacer * 14 + j.lado) * 0.4)
	local giro = ANG(0, GIRO_ARQUERO * apuntar, 0) -- compensa el ladeo del cuerpo
	local libre = 1 - apuntar
	if j.arma then
		-- brazo del arco: al frente y firme; retrocede al soltar y baja durante la recarga
		local andar = 0.12 - sin(c.fase + PI) * 0.35 * w + 0.35 * c.alerta + 2.1 * c.grito
		local rx = mezcla(andar, { 1.57, apuntar }, { 0.6, c.recarga * libre }) - 0.16 * suelta
		return giro * ANG(rx + garra + traqueteo(c, 5) * libre, 0, j.lado * (0.08 * libre - 0.15 * apuntar))
	end
	-- mano de la cuerda
	local andar = 0.1 - sin(c.fase) * 0.45 * w + 0.5 * c.grito
	local rx = mezcla(andar, { 1.5, c.prep }, { 1.15, suelta }, { 2.75, c.recarga })
	local fuera = mezcla(0.1, { 0.62, c.prep }, { 1.05, suelta }, { 0.25, c.recarga })
	return giro * ANG(rx + garra + traqueteo(c, 6) * libre, 0, j.lado * fuera)
end
POSES.EsqueletoArquero.Antebrazo = function(j, c)
	local muerto = muerteEsqueleto(j, c)
	if muerto then
		return muerto
	end
	local w, apuntar = c.peso, apuntarArquero(c)
	if j.arma then
		return ANG((0.25 + 0.25 * w) * (1 - apuntar) + 0.04 * c.prep, 0, 0)
	end
	local suelta = c.golpe * (1 - c.recarga)
	return ANG(mezcla(0.3 + 0.35 * w, { 2.15, c.prep }, { 1.2, suelta }, { 1.95, c.recarga }), 0, 0)
end
-- Flecha montada: la mano tira de ella hacia atras mientras tensa (la cuerda dinamica, Beams de ModeloEsqueleto, va al
-- culatin y forma la V) y en el instante de la suelta (c.suelta, el mismo en que el servidor dispara) vuelve de golpe. En
-- reposo la flecha apunta al suelo, asi que "atras" es +Y en el marco de la junta.
POSES.EsqueletoArquero.Flecha = function(_j, c)
	if c.suelta > 0 then
		return IDENTIDAD
	end
	local tension = if c.golpe > 0 then 1 + 0.08 * c.golpe else c.prep * c.prep * (3 - 2 * c.prep)
	return CFrame.new(0, 1.65 * tension, 0)
end

local function esporas(_j: Junta, c: Contexto): CFrame
	return CFrame.new(0, sin(c.tiempo * 1.2) * 0.25, 0) * ANG(0, c.tiempo * 0.5, 0)
end

-- (2026-12-22) Duendes de Esporas (ModelosCriaturas.duendeEspora): 5 oficios elegidos con el atributo TipoAnimacion del
-- modelo; cabeza, brazos con codo y piernas. Lo comun a todos (orejas, sombrero...) esta en DUENDE_COMUN. D = mano derecha, la
-- del arma (j.arma). Los ejes de todas las juntas son los del rig, asi que un arma que cuelga del antebrazo hereda
-- cuerpo + brazo + codo: enderezar() le resta esa suma para que la vara quede con la inclinacion que se pida.
type Angulos = { cuerpo: number, brazo: number, codo: number }

local function enderezar(a: Angulos, inclinacion: number): number
	return inclinacion - a.cuerpo - a.brazo - a.codo
end

-- y, z: lo que se desplaza el cuerpo en la embestida; las piernas cuelgan del HRP y tienen que ir con el
local function piernaDuende(j: Junta, c: Contexto, paso: number, golpe: number, y: number, z: number): CFrame
	local ph = c.fase + (if j.lado > 0 then PI else 0)
	return CFrame.new(0, y, z) * ANG(sin(ph) * paso * c.peso + j.lado * golpe * (c.golpe + 0.4 * c.prep), 0, 0)
end

-- La cabeza compensa la inclinacion y el giro del cuerpo (mira al jugador) y otea a los lados si esta tranquilo
local function cabezaDuende(c: Contexto, rx: number, ry: number, ritmo: number): CFrame
	local quieto = (1 - c.peso) * (1 - c.alerta)
	return ANG(-rx * 0.8 + sin(c.tiempo * 1.7) * 0.03, -ry * 0.8 + sin(c.tiempo * ritmo) * 0.4 * quieto, sin(c.fase) * 0.06 * c.peso)
end

local function bamboleo(c: Contexto, alto: number): number
	return abs(sin(c.fase)) * alto * c.peso + sin(c.tiempo * 1.8) * 0.03 * (1 - c.peso)
end

-- Variante1 (Guardian): mazo a dos tiempos. Lo apoya en el suelo, lo lleva en alto al perseguir y lo descarga por encima
-- de la cabeza hasta el suelo.
local function guardianCuerpo(c: Contexto): (number, number)
	return -0.05 * c.alerta + 0.28 * c.prep - 0.5 * c.golpe, -0.12 * c.prep + 0.1 * c.golpe
end
local function guardianBrazo(c: Contexto): Angulos
	local cuerpo = guardianCuerpo(c)
	return {
		cuerpo = cuerpo,
		brazo = 0.15 + 0.35 * c.alerta + 1.75 * c.prep + 0.75 * c.golpe - sin(c.fase) * 0.15 * c.peso,
		codo = 0.1 + 0.6 * c.alerta + 0.15 * c.prep - 0.5 * c.golpe,
	}
end
POSES.DuendeEsporaArt_Variante1 = {
	Cuerpo = function(_j, c)
		local rx, ry = guardianCuerpo(c)
		return pose(0, bamboleo(c, 0.22) - 0.12 * c.golpe, 0.15 * c.prep - 0.6 * c.golpe, rx, ry, sin(c.fase) * 0.09 * c.peso)
	end,
	Cabeza = function(_j, c)
		local rx, ry = guardianCuerpo(c)
		return cabezaDuende(c, rx, ry, 0.5)
	end,
	Pierna = function(j, c)
		return piernaDuende(j, c, 0.55, 0.3, 0, 0.15 * c.prep - 0.6 * c.golpe)
	end,
	Brazo = function(j, c)
		if j.arma then
			return ANG(guardianBrazo(c).brazo, 0, j.lado * (0.1 + 0.3 * c.prep))
		end
		-- la otra mano aprieta el puno y acompana el golpe
		return ANG(0.1 + 0.4 * c.alerta + sin(c.fase) * 0.4 * c.peso + 0.9 * c.prep + 0.3 * c.golpe, 0, j.lado * (0.06 + 0.35 * c.prep))
	end,
	Antebrazo = function(j, c)
		return ANG(if j.arma then guardianBrazo(c).codo else 0.2 + 0.7 * c.alerta + 0.3 * c.prep, 0, 0)
	end,
	Arma = function(_j, c)
		-- en reposo la cabeza del mazo descansa en el suelo; alzado va hacia arriba y atras; al golpear, horizontal y abajo
		local inclinacion = -0.33 + 1.0 * c.alerta * (1 - c.golpe) + 1.35 * c.prep - 0.12 * c.golpe
		return ANG(enderezar(guardianBrazo(c), inclinacion), 0, 0)
	end,
	Esporas = esporas,
}

-- Variante2 (Lancero): vigila con la lanza de pie; en guardia la baja hacia el jugador, recoge el codo y da una estocada.
local function lanceroCuerpo(c: Contexto): (number, number)
	return -0.08 * c.peso + 0.08 * c.prep - 0.28 * c.golpe, -0.45 * c.prep + 0.3 * c.golpe
end
local function lanceroBrazo(c: Contexto): Angulos
	local cuerpo = lanceroCuerpo(c)
	return { cuerpo = cuerpo, brazo = -0.1 * c.alerta - 0.75 * c.prep + 0.85 * c.golpe, codo = -0.1 * c.alerta + 0.3 * c.prep - 0.35 * c.golpe }
end
POSES.DuendeEsporaArt_Variante2 = {
	Cuerpo = function(_j, c)
		local rx, ry = lanceroCuerpo(c)
		return pose(0, bamboleo(c, 0.3), 0.35 * c.prep - 1.2 * c.golpe, rx, ry, sin(c.fase) * 0.05 * c.peso)
	end,
	Cabeza = function(_j, c)
		local rx, ry = lanceroCuerpo(c)
		return cabezaDuende(c, rx, ry, 0.7)
	end,
	Pierna = function(j, c)
		return piernaDuende(j, c, 0.75, -0.5, 0, 0.35 * c.prep - 1.2 * c.golpe)
	end,
	Brazo = function(j, c)
		if j.arma then
			return ANG(lanceroBrazo(c).brazo, 0, 0)
		end
		return ANG(0.55 * c.alerta + sin(c.fase) * 0.5 * c.peso + 0.7 * c.prep - 0.7 * c.golpe, 0, j.lado * (0.08 + 0.2 * c.alerta))
	end,
	Antebrazo = function(j, c)
		return ANG(if j.arma then lanceroBrazo(c).codo else 0.15 + 0.6 * c.alerta, 0, 0)
	end,
	Arma = function(_j, c)
		-- (-) = la punta hacia delante: 1.5 es la lanza horizontal apuntando al jugador
		local inclinacion = sin(c.tiempo * 0.9) * 0.03 * (1 - c.alerta) - 1.15 * c.alerta * (1 - c.golpe) - 0.3 * c.prep - 1.5 * c.golpe
		return ANG(enderezar(lanceroBrazo(c), inclinacion), 0.45 * c.prep - 0.3 * c.golpe, 0)
	end,
	Esporas = esporas,
}

-- Variante3 (Escudero): agazapado tras el escudo; lo aparta un instante y descarga el garrote.
local function escuderoCuerpo(c: Contexto): (number, number)
	return -0.06 - 0.12 * c.alerta + 0.2 * c.prep - 0.22 * c.golpe, 0.3 * c.alerta - 0.5 * c.prep + 0.35 * c.golpe
end
local function escuderoBrazo(c: Contexto): Angulos
	local cuerpo = escuderoCuerpo(c)
	return {
		cuerpo = cuerpo,
		brazo = 0.1 + 0.2 * c.alerta + 1.7 * c.prep + 0.9 * c.golpe - sin(c.fase) * 0.3 * c.peso,
		codo = 0.2 + 0.7 * c.alerta + 0.3 * c.prep - 0.55 * c.golpe,
	}
end
POSES.DuendeEsporaArt_Variante3 = {
	Cuerpo = function(_j, c)
		local rx, ry = escuderoCuerpo(c)
		return pose(0, bamboleo(c, 0.2) - 0.18 * c.alerta, 0.15 * c.prep - 0.7 * c.golpe, rx, ry, 0)
	end,
	Cabeza = function(_j, c)
		local rx, ry = escuderoCuerpo(c)
		return cabezaDuende(c, rx, ry, 1.1)
	end,
	Pierna = function(j, c)
		return piernaDuende(j, c, 0.6, 0.35, 0, 0.15 * c.prep - 0.7 * c.golpe)
	end,
	Brazo = function(j, c)
		if j.arma then
			return ANG(escuderoBrazo(c).brazo, 0, j.lado * (0.08 + 0.28 * c.prep))
		end
		-- brazo del escudo: al frente y cruzado hacia el centro en guardia; se abre al golpear
		local guardia = c.alerta * (1 - 0.6 * c.prep - 0.7 * c.golpe)
		return ANG(0.1 + 0.65 * guardia - sin(c.tiempo * 1.6) * 0.03, 0, j.lado * (0.05 - 0.3 * guardia + 0.35 * c.prep))
	end,
	Antebrazo = function(j, c)
		return ANG(if j.arma then escuderoBrazo(c).codo else 0.1 + 0.75 * c.alerta * (1 - 0.5 * c.golpe), 0, 0)
	end,
	Escudo = function(_j, c)
		-- la cara del escudo siempre de frente: deshace el giro del brazo que lo lleva
		local guardia = c.alerta * (1 - 0.6 * c.prep - 0.7 * c.golpe)
		local rx = escuderoCuerpo(c)
		return ANG(-rx - (0.1 + 0.65 * guardia) - (0.1 + 0.75 * c.alerta * (1 - 0.5 * c.golpe)) + 0.12, -0.2 * c.alerta, 0)
	end,
	Arma = function(_j, c)
		local inclinacion = 0.5 * c.alerta * (1 - c.golpe) + 1.9 * c.prep - 0.35 * c.golpe
		return ANG(enderezar(escuderoBrazo(c), inclinacion), 0, 0)
	end,
	Esporas = esporas,
}

-- Variante4 (Acechador): encorvado con las garras por delante; salta y da un zarpazo cruzado, cada vez con una mano.
POSES.DuendeEsporaArt_Variante4 = {
	Cuerpo = function(_j, c)
		local quieto = 1 - c.peso
		local mano = if c.variante == 0 then 1 else -1
		return pose(
			sin(c.tiempo * 1.3) * 0.12 * quieto,
			bamboleo(c, 0.4) - 0.15 * c.alerta - 0.2 * c.prep + 0.55 * c.golpe,
			0.3 * c.prep - 1.2 * c.golpe,
			-0.18 - 0.16 * c.alerta - 0.12 * c.prep + 0.06 * c.golpe,
			mano * (-0.6 * c.prep + 0.65 * c.golpe),
			sin(c.tiempo * 2.6) * 0.06 * quieto + sin(c.fase) * 0.12 * c.peso
		)
	end,
	Cabeza = function(_j, c)
		local mano = if c.variante == 0 then 1 else -1
		return cabezaDuende(c, -0.18 - 0.16 * c.alerta, mano * (-0.6 * c.prep + 0.65 * c.golpe), 1.6)
			* ANG(0, 0, sin(c.tiempo * 3.3) * 0.1 * (1 - c.prep - c.golpe))
	end,
	Pierna = function(j, c)
		return piernaDuende(j, c, 0.9, 0.5, 0.55 * c.golpe, 0.3 * c.prep - 1.2 * c.golpe) * ANG(0.15 * c.alerta, 0, 0)
	end,
	Brazo = function(j, c)
		local ataca = (j.lado > 0) == (c.variante == 0)
		local base = 0.25 + 0.55 * c.alerta - j.lado * sin(c.fase) * 0.45 * c.peso + sin(c.tiempo * 3 + j.lado) * 0.05
		if ataca then
			return ANG(base + 0.9 * c.prep + 0.75 * c.golpe, 0, j.lado * (0.1 + 0.75 * c.prep - 0.4 * c.golpe))
		end
		return ANG(base + 0.2 * c.prep - 0.5 * c.golpe, 0, j.lado * (0.1 + 0.2 * c.golpe))
	end,
	Antebrazo = function(j, c)
		local ataca = (j.lado > 0) == (c.variante == 0)
		return ANG(0.45 + 0.5 * c.alerta + (if ataca then 0.5 * c.prep - 0.7 * c.golpe else 0), 0, 0)
	end,
	Esporas = esporas,
}

-- Variante5 (Chaman): levita con los pies colgando. Para lanzar el hechizo blanco alza el baston con las dos manos en alto
-- (prep, mientras el orbe se carga) y lo apunta de golpe hacia el jugador, que es cuando el servidor lo dispara.
local function chamanCuerpo(c: Contexto): (number, number)
	return -0.1 * c.peso + 0.2 * c.prep - 0.3 * c.golpe, sin(c.tiempo * 0.6) * 0.12 * (1 - c.alerta) - 0.2 * c.prep + 0.22 * c.golpe
end
local function chamanBrazo(c: Contexto): Angulos
	local cuerpo = chamanCuerpo(c)
	return {
		cuerpo = cuerpo,
		brazo = sin(c.tiempo * 1.5) * 0.05 + 0.85 * c.prep + 0.6 * c.golpe,
		codo = 0.1 * c.alerta + 0.55 * c.prep - 0.15 * c.golpe,
	}
end
POSES.DuendeEsporaArt_Variante5 = {
	Cuerpo = function(_j, c)
		local rx, ry = chamanCuerpo(c)
		local temblor = sin(c.tiempo * 38) * 0.02 * c.prep
		return pose(temblor, 0.4 + sin(c.tiempo * 1.5) * 0.18 + 0.55 * c.prep - 0.1 * c.golpe, 0.2 * c.prep - 0.45 * c.golpe, rx, ry, 0)
	end,
	Cabeza = function(_j, c)
		local rx, ry = chamanCuerpo(c)
		return cabezaDuende(c, rx, ry, 0.6) * ANG(0.12 * c.prep, 0, 0)
	end,
	Pierna = function(j, c)
		-- cuelgan del HRP: suben con el cuerpo para no separarse de el y se mecen con un desfase entre las dos
		local y = 0.4 + sin(c.tiempo * 1.5) * 0.18 + 0.55 * c.prep - 0.1 * c.golpe
		local rx = -0.2 - 0.35 * c.peso + sin(c.tiempo * 1.5 + j.lado * 0.7) * 0.12 - 0.25 * c.golpe * j.lado
		return pose(0, y, 0.2 * c.prep - 0.45 * c.golpe, rx, 0, 0)
	end,
	Brazo = function(j, c)
		if j.arma then
			return ANG(chamanBrazo(c).brazo, 0, j.lado * (0.12 * c.prep - 0.1 * c.golpe))
		end
		-- la mano libre se alza temblando hacia el orbe y empuja al soltar el hechizo
		local pulso = sin(c.tiempo * 31) * 0.05 * c.prep
		return ANG(0.2 + sin(c.tiempo * 1.5 + 1) * 0.1 + 0.35 * c.alerta + 1.55 * c.prep + 1.1 * c.golpe + pulso, 0, j.lado * (0.12 + 0.25 * c.prep - 0.2 * c.golpe))
	end,
	Antebrazo = function(j, c)
		return ANG(if j.arma then chamanBrazo(c).codo else 0.35 + 0.3 * c.alerta + 0.35 * c.prep - 0.45 * c.golpe, 0, 0)
	end,
	Arma = function(_j, c)
		local inclinacion = sin(c.tiempo * 0.8) * 0.04 + 0.22 * c.prep - 0.8 * c.golpe
		return ANG(enderezar(chamanBrazo(c), inclinacion), 0, 0)
	end,
	Bolsa = function(_j, c)
		return ANG(sin(c.tiempo * 2.1) * 0.12, 0, sin(c.tiempo * 1.7) * 0.12)
	end,
	Esporas = function(_j, c)
		return CFrame.new(0, 0.3 * c.prep, 0) * ANG(0, c.orbita, 0)
	end,
}

------------------------------------------------------------------------------------------------------------------
-- (2026-12-23) La Parca y su cortejo: poses clave de Blender (ClipsPrimerJefe, atributos ClipIA y ClipInicio del
-- modelo) sobre las que se suma este movimiento procedural: pasos, vuelo de capas, faldas y bufanda, farol y orbe.
--   c.clip: 0..1 mientras se reproduce un clip (el cuerpo y las piernas los lleva el clip; las telas siguen vivas)
------------------------------------------------------------------------------------------------------------------
local function pasoCortejo(j: Junta, c: Contexto): number
	return c.fase + (if j.lado > 0 then PI else 0)
end

local function botarCortejo(c: Contexto): number
	return (abs(sin(c.fase)) * 0.22 * c.peso + sin(c.tiempo * 1.7) * 0.05 * (1 - c.peso)) * (1 - c.clip)
end

local function quieta(_j: Junta, _c: Contexto): CFrame
	return IDENTIDAD
end

POSES.SecuazGuerrero = {
	Cuerpo = function(_j, c)
		local w = c.peso * (1 - c.clip)
		return pose(0, botarCortejo(c), 0, -0.1 * w, sin(c.fase) * 0.06 * w, sin(c.fase) * 0.03 * w)
	end,
	Cabeza = function(_j, c)
		local quieto = (1 - c.peso) * (1 - c.alerta) * (1 - c.clip)
		return ANG(0.07 * c.peso * (1 - c.clip), sin(c.tiempo * 0.6) * 0.3 * quieto, 0)
	end,
	Pierna = function(j, c)
		local w = c.peso * (1 - c.clip)
		return pose(0, botarCortejo(c), 0, sin(pasoCortejo(j, c)) * 0.62 * w, 0, 0)
	end,
	Espinilla = function(j, c)
		return ANG(-max(0, cos(pasoCortejo(j, c))) * 0.85 * c.peso * (1 - c.clip), 0, 0)
	end,
	Brazo = function(j, c)
		local w = c.peso * (1 - c.clip)
		return ANG(-sin(pasoCortejo(j, c)) * (if j.arma then 0.14 else 0.3) * w + sin(c.tiempo * 1.5 + j.lado) * 0.025, 0, 0)
	end,
	Antebrazo = function(j, c)
		return ANG((0.16 * c.peso + sin(c.tiempo * 1.5 + 0.6 + j.lado) * 0.03) * (1 - c.clip), 0, 0)
	end,
	Muneca = quieta,
	Escudo = quieta,
	Orbe = function(_j, c)
		return pose(0, sin(c.tiempo * 2.3) * 0.12, 0, 0, c.tiempo * 1.6, sin(c.tiempo * 1.1) * 0.2)
	end,
	Colgante = function(_j, c)
		return ANG(sin(c.tiempo * 2.4) * 0.07 + sin(c.fase * 2) * 0.22 * c.peso + c.telaX * 0.9, 0, sin(c.tiempo * 1.7) * 0.06 + c.telaZ * 1.1)
	end,
	-- Indice: 1 delante, 2 detras, 3 derecha, 4 izquierda. El pano sigue a la rodilla que sube
	Falda = function(j, c)
		local zancada = abs(sin(c.fase)) * c.peso * (1 - c.clip)
		local aire = sin(c.tiempo * 1.9 + j.indice * 1.5) * 0.025
		if j.indice == 1 then
			return ANG(0.34 * zancada + aire + max(-0.04, c.telaX * 0.5), 0, c.telaZ * 0.3)
		elseif j.indice == 2 then
			return ANG(-0.12 * c.peso - 0.3 * zancada + aire + math.min(0.04, c.telaX * 0.6), 0, c.telaZ * 0.3)
		end
		local fuera = if j.indice == 3 then 1 else -1
		return ANG(-0.1 * c.peso + c.telaX * 0.35, 0, fuera * (0.05 + 0.06 * zancada + abs(aire) + max(0, c.telaZ * fuera * 0.6)))
	end,
	Capa = function(j, c)
		return telaCortejo(j, c, 0.16, 0.035)
	end,
	Bufanda = function(j, c)
		return telaCortejo(j, c, 0.3, 0.07) * ANG(0, sin(c.tiempo * 2.6 - j.indice * 1.1) * 0.12, 0)
	end,
}

-- Mago: apenas pisa. Se desliza flotando con pasos cortos y la mano libre acompana la respiracion
local function flotarMago(c: Contexto): number
	return (0.14 + sin(c.tiempo * 1.6) * 0.12) * (1 - c.clip)
end
POSES.SecuazMago = table.clone(POSES.SecuazGuerrero)
POSES.SecuazMago.Cuerpo = function(_j, c)
	local w = c.peso * (1 - c.clip)
	return pose(0, flotarMago(c), 0, -0.14 * w, sin(c.tiempo * 0.7) * 0.05, sin(c.tiempo * 1.1) * 0.025)
end
POSES.SecuazMago.Pierna = function(j, c)
	local w = c.peso * (1 - c.clip)
	return pose(0, flotarMago(c), 0, sin(pasoCortejo(j, c)) * 0.26 * w - 0.12 * w, 0, 0)
end
POSES.SecuazMago.Espinilla = function(j, c)
	return ANG((-0.16 - 0.24 * max(0, cos(pasoCortejo(j, c))) * c.peso) * (1 - c.clip), 0, 0)
end
POSES.SecuazMago.Brazo = function(j, c)
	local w = 1 - c.clip
	return ANG(sin(c.tiempo * 1.6 + 0.5) * (if j.arma then 0.03 else 0.09) * w - 0.1 * c.peso * w, 0, if j.arma then 0 else sin(c.tiempo * 1.1) * 0.05 * w)
end

-- Velocista: carrera de asesino, muy tumbado hacia delante, zancada larga y los brazos echados atras
POSES.SecuazVelocista = table.clone(POSES.SecuazGuerrero)
POSES.SecuazVelocista.Cuerpo = function(_j, c)
	local w = c.peso * (1 - c.clip)
	-- en guardia no se esta quieto: balanceo de pies
	local danza = (1 - c.peso) * c.alerta * (1 - c.clip)
	return pose(sin(c.tiempo * 3.4) * 0.14 * danza, abs(sin(c.fase)) * 0.3 * w + abs(sin(c.tiempo * 3.4)) * 0.08 * danza, 0, -0.26 * w, sin(c.fase) * 0.12 * w, sin(c.tiempo * 3.4) * 0.05 * danza)
end
POSES.SecuazVelocista.Cabeza = function(_j, c)
	return ANG(0.2 * c.peso * (1 - c.clip), sin(c.tiempo * 0.9) * 0.35 * (1 - c.peso) * (1 - c.alerta), 0)
end
POSES.SecuazVelocista.Pierna = function(j, c)
	local w = c.peso * (1 - c.clip)
	return pose(0, abs(sin(c.fase)) * 0.3 * w, 0, sin(pasoCortejo(j, c)) * 0.95 * w, 0, 0)
end
POSES.SecuazVelocista.Espinilla = function(j, c)
	return ANG(-(0.25 + max(0, cos(pasoCortejo(j, c))) * 1.25) * c.peso * (1 - c.clip), 0, 0)
end
POSES.SecuazVelocista.Brazo = function(j, c)
	local w = c.peso * (1 - c.clip)
	return ANG((-0.95 + sin(pasoCortejo(j, c)) * 0.12) * w + sin(c.tiempo * 2.4 + j.lado) * 0.04, 0, j.lado * 0.22 * w)
end

-- Titan: cada paso es un pisoton. El cuerpo cae sobre el pie de apoyo y el escudo va siempre por delante
local function pisoton(c: Contexto): number
	return (abs(cos(c.fase)) ^ 3 * -0.24 * c.peso + sin(c.tiempo * 1.1) * 0.05 * (1 - c.peso)) * (1 - c.clip)
end
POSES.SecuazTitan = table.clone(POSES.SecuazGuerrero)
POSES.SecuazTitan.Cuerpo = function(_j, c)
	local w = c.peso * (1 - c.clip)
	local respira = sin(c.tiempo * 1.1) * 0.025 * (1 - c.clip)
	return pose(sin(c.fase) * 0.16 * w, pisoton(c), 0, -0.13 * w + respira, sin(c.fase) * 0.09 * w, -sin(c.fase) * 0.075 * w)
end
POSES.SecuazTitan.Cabeza = function(_j, c)
	local w = c.peso * (1 - c.clip)
	return ANG(0.1 * w, sin(c.tiempo * 0.45) * 0.28 * (1 - c.peso) * (1 - c.alerta) * (1 - c.clip) - sin(c.fase) * 0.09 * w, sin(c.fase) * 0.06 * w)
end
POSES.SecuazTitan.Pierna = function(j, c)
	local w = c.peso * (1 - c.clip)
	return pose(0, pisoton(c), 0, sin(pasoCortejo(j, c)) * 0.52 * w, 0, 0)
end
POSES.SecuazTitan.Espinilla = function(j, c)
	return ANG(-max(0, cos(pasoCortejo(j, c))) * 0.7 * c.peso * (1 - c.clip), 0, 0)
end
POSES.SecuazTitan.Brazo = function(j, c)
	local w = c.peso * (1 - c.clip)
	return ANG(-sin(pasoCortejo(j, c)) * (if j.arma then 0.12 else 0.05) * w + sin(c.tiempo * 1.1 + 0.7) * 0.03, 0, 0)
end

-- La Parca no camina: levita y se inclina hacia donde va; las piernas cuelgan
local function levitar(c: Contexto): number
	return sin(c.tiempo * 1.25) * 0.22 * (1 - c.clip)
end
POSES.JefeParca = table.clone(POSES.SecuazGuerrero)
POSES.JefeParca.Cuerpo = function(_j, c)
	return pose(0, levitar(c), 0, -0.2 * c.peso * (1 - c.clip), 0, sin(c.tiempo * 0.8) * 0.02)
end
POSES.JefeParca.Pierna = function(j, c)
	return pose(0, levitar(c), 0, (-0.3 * c.peso + sin(c.tiempo * 1.25 + j.lado) * 0.05) * (1 - c.clip), 0, 0)
end
POSES.JefeParca.Espinilla = function(j, c)
	return ANG((-0.25 * c.peso + sin(c.tiempo * 1.25 + 0.8 + j.lado) * 0.06) * (1 - c.clip), 0, 0)
end
POSES.JefeParca.Falda = function(j, c)
	local aire = sin(c.tiempo * 1.7 + j.indice * 1.5) * 0.04
	if j.indice <= 2 then
		local vuelo = if j.indice == 1 then max(-0.05, c.telaX * 0.5) else math.min(0.05, c.telaX * 0.6)
		return ANG(-0.22 * c.peso + aire + vuelo, 0, c.telaZ * 0.3)
	end
	local fuera = if j.indice == 3 then 1 else -1
	return ANG(-0.16 * c.peso + c.telaX * 0.35, 0, fuera * (0.04 + abs(aire) + max(0, c.telaZ * fuera * 0.6)))
end
POSES.JefeParca.Capa = function(j, c)
	return telaCortejo(j, c, 0.13, 0.05)
end

-- ====================================================================================================================
-- (2026-12-23) GOBLIN, BANDIDO y LOBO v3 (ModelosCriaturas, RigArticulado): mismas convenciones que los esqueletos.
-- Dos ataques que alternan (c.variante); la muerte, la aparicion y el desvanecido los pone PERFILES, mas abajo.
-- ====================================================================================================================
type Ataques = { p1: number, h1: number, p2: number, h2: number, a: number, r: number, q: number }
local function pesosAtaque(c: Contexto): Ataques
	local v = c.variante
	local libre = math.max(0, 1 - c.prep - c.golpe)
	local r = c.grito * libre
	return {
		p1 = c.prep * (1 - v), h1 = c.golpe * (1 - v), p2 = c.prep * v, h2 = c.golpe * v,
		a = c.alerta * (libre - r) * 0.9, r = r, q = 1 - math.min(1, c.peso),
	}
end

type Bipedo = { largo: number, zancada: number, rodilla: number, bote: number, apoyo: (Contexto) -> Apoyo }

local function baja(b: Bipedo, c: Contexto, ap: Apoyo): number
	local w = c.peso
	return -b.largo * (1 - cos(ap.flexion)) - b.largo * (1 - cos(ap.paso)) * 0.7
		+ (abs(cos(c.fase)) - 0.55) * b.bote * w
		+ sin(c.tiempo * 1.9) * 0.02 * (1 - w)
end
local function muslo(b: Bipedo, j: Junta, c: Contexto, ap: Apoyo): number
	local ph = c.fase + (if j.lado > 0 then PI else 0)
	return ap.flexion + ap.paso * (if j.lado < 0 then 1 else -1) + sin(ph) * b.zancada * c.peso + 0.08 * c.peso
end
local function rodilla(b: Bipedo, j: Junta, c: Contexto, ap: Apoyo): number
	local ph = c.fase + (if j.lado > 0 then PI else 0)
	return -2 * ap.flexion - max(0, cos(ph + 0.35)) * b.rodilla * c.peso - 0.1 * c.peso - (if j.lado > 0 then 0.4 * ap.paso else 0)
end

-- Piernas, pies y telas de un bipedo de carne y hueso
local function piernasBipedo(b: Bipedo): { [string]: FuncionPose }
	return {
		Pierna = function(j, c)
			local ap = b.apoyo(c)
			return pose(0, baja(b, c, ap), 0, muslo(b, j, c, ap), 0, j.lado * (0.04 + 0.12 * ap.flexion))
		end,
		Espinilla = function(j, c)
			return ANG(rodilla(b, j, c, b.apoyo(c)), 0, 0)
		end,
		Pie = function(j, c)
			local ap = b.apoyo(c)
			local ph = c.fase + (if j.lado > 0 then PI else 0)
			return ANG(-(muslo(b, j, c, ap) + rodilla(b, j, c, ap)) * 0.85 - max(0, cos(ph + 0.35)) * 0.4 * c.peso, 0, 0)
		end,
		Falda = function(j, c)
			local ap = b.apoyo(c)
			local zancada = abs(sin(c.fase)) * c.peso * b.zancada * 1.2 + 0.8 * abs(ap.paso) + 0.6 * ap.flexion
			local aire = sin(c.tiempo * 1.9 + j.indice * 1.5) * 0.04
			if j.indice == 1 then
				return ANG(0.55 * zancada + aire + max(-0.05, c.telaX * 0.5), 0, c.telaZ * 0.35)
			end
			return ANG(-0.4 * zancada - 0.1 * c.peso + aire + math.min(0.05, c.telaX * 0.6), 0, c.telaZ * 0.35)
		end,
		Capa = function(j, c)
			return telaCortejo(j, c, 0.15, 0.035)
		end,
		Colgante = function(_j, c)
			return ANG(math.min(0.06, c.telaX * 0.5) + sin(c.fase * 2) * 0.06 * c.peso, 0, c.telaZ * 0.5)
		end,
	}
end

-- ---------------------------------------------------------------------------------------------------------- Goblin ---
-- Nervioso: en reposo olisquea y se rasca; persigue a saltitos con el garrote al hombro y las orejas hacia atras.
--   ataque 1: garrotazo saltando desde arriba | ataque 2: barrido a la altura de las rodillas
--   grito: salta en el sitio sacudiendo el garrote
local function brincoGoblin(c: Contexto): number
	return abs(sin(c.tiempo * 10)) * 0.42 * c.grito * (1 - c.prep - c.golpe)
end
local BIPEDO_GOBLIN: Bipedo = {
	largo = 1.26, zancada = 0.8, rodilla = 1.2, bote = 0.34,
	apoyo = function(c)
		local q = pesosAtaque(c)
		return {
			flexion = 0.12 + 0.34 * q.p1 + 0.18 * q.h1 + 0.36 * q.p2 + 0.4 * q.h2 + 0.22 * q.a * q.q + 0.5 * c.nacer,
			paso = -0.1 * q.p1 + 0.5 * q.h1 - 0.15 * q.p2 + 0.4 * q.h2 + 0.15 * q.a * q.q,
		}
	end,
}
POSES.GoblinArt = piernasBipedo(BIPEDO_GOBLIN)
POSES.GoblinArt.Pierna = function(j, c)
	local b, ap = BIPEDO_GOBLIN, BIPEDO_GOBLIN.apoyo(c)
	return pose(0, baja(b, c, ap) + brincoGoblin(c) + 0.35 * c.golpe * (1 - c.variante), 0, muslo(b, j, c, ap), 0, j.lado * (0.06 + 0.2 * ap.flexion))
end
POSES.GoblinArt.Cuerpo = function(_j, c)
	local w, q = c.peso, pesosAtaque(c)
	local rx = -0.16 * w - 0.1 * q.a + 0.34 * q.p1 - 0.62 * q.h1 - 0.12 * q.p2 - 0.42 * q.h2 + 0.12 * q.r + sin(c.tiempo * 1.9) * 0.02
	local ry = sin(c.fase) * 0.2 * w - 0.25 * q.p1 + 0.3 * q.h1 - 0.85 * q.p2 + 0.75 * q.h2
	local rz = sin(c.fase) * 0.1 * w + sin(c.tiempo * 10) * 0.12 * q.r
	return pose(0, baja(BIPEDO_GOBLIN, c, BIPEDO_GOBLIN.apoyo(c)) + brincoGoblin(c) + 0.35 * q.h1, -0.12 * q.h1, rx, ry, rz)
end
POSES.GoblinArt.Cabeza = function(_j, c)
	local w, q = c.peso, pesosAtaque(c)
	local quieto = q.q * (1 - c.alerta)
	-- mira a un lado, para, mira al otro; de vez en cuando levanta la nariz y olisquea
	local mirada = math.clamp(sin(c.tiempo * 0.55) * 2.2, -1, 1) * 0.55
	local olfateo = max(0, sin(c.tiempo * 0.37)) ^ 6
	local rx = 0.12 * w + 0.1 * q.a - 0.2 * q.p1 + 0.42 * q.h1 + 0.2 * q.h2 + 0.32 * q.r + (0.28 * olfateo + sin(c.tiempo * 16) * 0.04 * olfateo) * quieto
	return ANG(rx, mirada * quieto - sin(c.fase) * 0.12 * w + 0.2 * q.p1 - 0.25 * q.h1 + 0.7 * q.p2 - 0.55 * q.h2, sin(c.tiempo * 0.8) * 0.1 * quieto + sin(c.tiempo * 21) * 0.06 * q.r)
end
POSES.GoblinArt.Oreja = function(j, c)
	-- hacia atras al correr y con el vuelo del cuerpo; en reposo, tics
	local tic = max(0, sin(c.tiempo * 1.3 + j.lado * 1.9)) ^ 14
	return ANG(0, -j.lado * (0.5 * c.peso - c.telaX * 0.6 - 0.25 * c.grito), j.lado * (sin(c.fase * 2) * 0.18 * c.peso + 0.35 * tic - 0.25 * c.prep + 0.2 * c.grito - 0.5 * c.muerte))
end
POSES.GoblinArt.Brazo = function(j, c)
	local w, q = c.peso, pesosAtaque(c)
	if j.arma then
		local agita = sin(c.tiempo * 20)
		local rx = mezcla(0.12 - sin(c.fase) * 0.5 * w, { 2.8, q.p1 }, { 0.85, q.h1 }, { 0.85, q.p2 }, { 0.95, q.h2 }, { 0.75 - sin(c.fase) * 0.25 * w, q.a }, { 2.5 + 0.35 * agita, q.r })
		local giro = mezcla(0, { -1.25, q.p2 }, { 0.75, q.h2 })
		return ANG(0, giro, 0) * ANG(rx, 0, j.lado * mezcla(0.12, { 0.3, q.p1 }, { -0.2, q.h1 }, { 0.3, q.a }, { 0.25, q.r }))
	end
	-- la mano libre: se rasca la barriga en reposo, garra abierta al atacar
	local rasca = max(0, sin(c.tiempo * 0.41 + 1)) ^ 5 * q.q * (1 - c.alerta)
	local rx = mezcla(0.1 - sin(c.fase + PI) * 0.6 * w + 0.45 * rasca, { 1.3, q.p1 }, { -0.5, q.h1 }, { 0.7, q.p2 }, { -0.4, q.h2 }, { 0.75, q.a }, { 1.9, q.r })
	return ANG(rx, 0, j.lado * mezcla(0.14 - 0.3 * rasca, { 0.3, q.p1 }, { 0.8, q.h1 }, { -0.2, q.p2 }, { 0.8, q.h2 }, { 0.3, q.a }, { 0.7, q.r }))
end
POSES.GoblinArt.Antebrazo = function(j, c)
	local w, q = c.peso, pesosAtaque(c)
	if j.arma then
		return ANG(mezcla(0.3 + 0.5 * w, { 1.0, q.p1 }, { 0.15, q.h1 }, { 0.6, q.p2 }, { 0.1, q.h2 }, { 1.25, q.a }, { 0.5, q.r }), 0, 0)
	end
	local rasca = max(0, sin(c.tiempo * 0.41 + 1)) ^ 5 * q.q * (1 - c.alerta)
	return ANG(mezcla(0.35 + 0.6 * w + rasca * (1.2 + sin(c.tiempo * 13) * 0.25), { 0.8, q.p1 }, { 0.5, q.h1 }, { 1.1, q.p2 }, { 0.4, q.h2 }, { 1.1, q.a }, { 0.8, q.r }), 0, 0)
end
POSES.GoblinArt.Muneca = function(_j, c)
	local q = pesosAtaque(c)
	return ANG(mezcla(-0.35 + sin(c.fase) * 0.12 * c.peso, { -0.2, q.p1 }, { -1.35, q.h1 }, { -1.3, q.p2 }, { -1.2, q.h2 }, { 0.1, q.a }, { -0.7, q.r }), 0, 0)
end

-- --------------------------------------------------------------------------------------------------------- Bandido ---
-- Espadachin: guardia de lado con el sable delante, tajo descendente y estocada con zancada larga.
--   grito: alza el sable y llama a los suyos con la otra mano
local BIPEDO_BANDIDO: Bipedo = {
	largo = 2.42, zancada = 0.72, rodilla = 1.25, bote = 0.3,
	apoyo = function(c)
		local q = pesosAtaque(c)
		return {
			flexion = 0.22 * q.p1 + 0.3 * q.h1 + 0.34 * q.p2 + 0.36 * q.h2 + 0.2 * q.a * q.q + 0.05 * q.r + 0.7 * c.nacer,
			paso = -0.12 * q.p1 + 0.5 * q.h1 - 0.28 * q.p2 + 0.72 * q.h2 + 0.26 * q.a * q.q,
		}
	end,
}
POSES.BandidoArt = piernasBipedo(BIPEDO_BANDIDO)
POSES.BandidoArt.Cuerpo = function(_j, c)
	local w, q = c.peso, pesosAtaque(c)
	local rx = -0.2 * w - 0.06 * q.a + 0.2 * q.p1 - 0.42 * q.h1 + 0.08 * q.p2 - 0.36 * q.h2 + 0.1 * q.r + 0.25 * c.nacer * -1 + sin(c.tiempo * 1.7) * 0.015
	local ry = sin(c.fase) * 0.16 * w + 0.32 * q.a * q.q - 0.5 * q.p1 + 0.5 * q.h1 - 0.55 * q.p2 + 0.45 * q.h2
	return pose(0, baja(BIPEDO_BANDIDO, c, BIPEDO_BANDIDO.apoyo(c)), -0.18 * q.h2, rx, ry, sin(c.fase) * 0.05 * w)
end
POSES.BandidoArt.Cabeza = function(_j, c)
	local w, q = c.peso, pesosAtaque(c)
	local quieto = q.q * (1 - c.alerta)
	local vigila = math.clamp(sin(c.tiempo * 0.42) * 1.8, -1, 1) * 0.5
	return ANG(0.13 * w - 0.14 * q.p1 + 0.3 * q.h1 + 0.28 * q.h2 + 0.2 * q.r + sin(c.tiempo * 1.7 + 0.6) * 0.02, vigila * quieto - sin(c.fase) * 0.1 * w - 0.28 * q.a * q.q + 0.45 * q.p1 - 0.42 * q.h1 + 0.5 * q.p2 - 0.4 * q.h2, 0)
end
POSES.BandidoArt.Brazo = function(j, c)
	local w, q = c.peso, pesosAtaque(c)
	if j.arma then
		local rx = mezcla(0.08 - sin(c.fase) * 0.45 * w, { 2.75, q.p1 }, { 0.8, q.h1 }, { -0.35, q.p2 }, { 1.5, q.h2 }, { 0.65 - sin(c.fase) * 0.2 * w, q.a }, { 2.85, q.r })
		local giro = mezcla(0, { -0.35, q.p1 }, { 0.55, q.h1 }, { -0.25, q.p2 }, { 0.1, q.h2 })
		return ANG(0, giro, 0) * ANG(rx, 0, j.lado * mezcla(0.1, { 0.35, q.p1 }, { -0.25, q.h1 }, { 0.3, q.p2 }, { -0.1, q.h2 }, { 0.12, q.a }, { 0.1, q.r }))
	end
	-- mano libre: cubre el pecho en guardia y se va atras para equilibrar la estocada
	local rx = mezcla(0.06 - sin(c.fase + PI) * 0.55 * w, { 0.9, q.p1 }, { -0.4, q.h1 }, { 1.2, q.p2 }, { -0.9, q.h2 }, { 0.55, q.a }, { 1.5 + 0.3 * sin(c.tiempo * 9), q.r })
	return ANG(rx, 0, j.lado * mezcla(0.1, { 0.2, q.p1 }, { 0.55, q.h1 }, { -0.1, q.p2 }, { 0.5, q.h2 }, { -0.1, q.a }, { 0.35, q.r }))
end
POSES.BandidoArt.Antebrazo = function(j, c)
	local w, q = c.peso, pesosAtaque(c)
	if j.arma then
		return ANG(mezcla(0.25 + 0.55 * w, { 0.95, q.p1 }, { 0.15, q.h1 }, { 1.9, q.p2 }, { 0.05, q.h2 }, { 1.05, q.a }, { 0.2, q.r }), 0, 0)
	end
	return ANG(mezcla(0.3 + 0.65 * w, { 0.8, q.p1 }, { 0.6, q.h1 }, { 0.8, q.p2 }, { 0.3, q.h2 }, { 1.5, q.a }, { 0.5, q.r }), 0, 0)
end
POSES.BandidoArt.Muneca = function(_j, c)
	local q = pesosAtaque(c)
	-- en la estocada la hoja va recta al frente (suma de hombro, codo y muneca = 0)
	local rx = mezcla(-0.75 + sin(c.fase) * 0.1 * c.peso, { -0.3, q.p1 }, { -1.3, q.h1 }, { -1.5, q.p2 }, { -1.55, q.h2 }, { -1.05, q.a }, { -1.5, q.r })
	return ANG(rx, 0, 0) * ANG(0, 0, 0.5 * q.h1)
end

-- ------------------------------------------------------------------------------------------------------------ Lobo ---
-- Galope con el lomo que se encoge y se estira (Cuerpo y Grupa giran al reves), orejas pegadas al craneo y cola de timon.
--   ataque 1: se agazapa y salta a morder | ataque 2: dentellada baja con sacudida de cabeza
--   grito: se planta y aulla al cielo
type Galope = { f: number, w: number, trote: number }
local function galope(c: Contexto): Galope
	local w = math.min(1, c.peso)
	local g = suave((w - 0.35) / 0.4) -- por debajo trota, por encima galopa
	return { f = c.fase, w = w, trote = 1 - g }
end
POSES.LoboArt = {
	Cuerpo = function(_j, c)
		local g, q = galope(c), pesosAtaque(c)
		local gal = g.w * (1 - g.trote)
		local acecho = c.alerta * (1 - g.w)
		local y = sin(g.f + 0.4) * 0.26 * gal + abs(sin(g.f)) * 0.07 * g.w * g.trote + sin(c.tiempo * 2) * 0.03 * (1 - g.w)
		y += -0.12 * acecho - 0.4 * q.p1 + 0.5 * q.h1 - 0.24 * q.p2 - 0.12 * q.h2 - 0.05 * q.r - 0.55 * c.nacer
		local rx = cos(g.f + 0.4) * 0.17 * gal - 0.05 * acecho - 0.16 * q.p1 + 0.36 * q.h1 - 0.14 * q.p2 - 0.1 * q.h2 + 0.14 * q.r
		return pose(0, y, 0.45 * q.p1 - 0.9 * q.h1 + 0.3 * q.p2 - 0.55 * q.h2, rx, sin(c.tiempo * 24) * 0.05 * q.h2, sin(g.f) * 0.03 * g.w)
	end,
	Grupa = function(_j, c)
		local g, q = galope(c), pesosAtaque(c)
		local gal = g.w * (1 - g.trote)
		-- encogido: la grupa se mete debajo; estirado: se alza
		return ANG(-cos(g.f - 0.5) * 0.3 * gal + 0.2 * q.p1 - 0.35 * q.h1 + 0.1 * q.p2 - 0.12 * q.r, sin(g.f) * 0.07 * g.w * g.trote, 0)
	end,
	Cabeza = function(_j, c)
		local g, q = galope(c), pesosAtaque(c)
		local quieto = (1 - g.w) * (1 - c.alerta)
		local mira = math.clamp(sin(c.tiempo * 0.5) * 1.8, -1, 1) * 0.5
		local olfatea = max(0, sin(c.tiempo * 0.31 + 2)) ^ 4
		local rx = -cos(g.f + 0.4) * 0.14 * g.w - 0.12 * g.w - 0.2 * c.alerta * (1 - g.w) - 0.62 * olfatea * quieto
		rx += 0.2 * q.p1 - 0.25 * q.h1 + 0.1 * q.p2 - 0.3 * q.h2 + 1.05 * q.r
		return pose(0, 0, -0.2 * c.golpe, rx, (mira * (1 - olfatea) + sin(c.tiempo * 9) * 0.06 * olfatea) * quieto + sin(c.tiempo * 26) * 0.32 * q.h2, sin(c.tiempo * 23) * 0.2 * q.h2)
	end,
	Hocico = function(_j, c)
		local q = pesosAtaque(c)
		local jadeo = (0.1 + 0.07 * sin(c.tiempo * 11)) * math.min(1, c.peso + c.alerta * 0.5)
		return ANG(-(jadeo + 0.6 * c.prep + 0.12 * c.golpe + 0.5 * q.r + 0.18 * c.muerte), 0, 0)
	end,
	Oreja = function(j, c)
		local atras = math.min(1, 0.7 * c.peso + c.prep + c.golpe + 0.8 * c.grito)
		local tic = max(0, sin(c.tiempo * 1.1 + j.lado * 2.3)) ^ 16
		return ANG(0.75 * atras, 0, -j.lado * (0.15 * atras + 0.4 * tic))
	end,
	Cola = function(j, c)
		local g, q = galope(c), pesosAtaque(c)
		local onda = sin(c.tiempo * (2.2 + 5 * g.w) - j.indice * 0.9)
		local alza = 0.34 * g.w + 0.16 * c.alerta - 0.12 * q.p1 + 0.2 * q.h1 - 0.1 * q.r
		return ANG(alza * (if j.indice == 1 then 1 else 0.45) + sin(g.f - j.indice * 0.8) * 0.12 * g.w, onda * (0.1 + 0.05 * j.indice) + c.telaZ * 0.5, 0)
	end,
	Pata = function(j, c)
		local g, q = galope(c), pesosAtaque(c)
		local delante = j.indice == 1
		-- trote: diagonales; galope: las dos de delante casi juntas y las traseras en contrafase
		local trote = g.f + (if (j.lado > 0) == delante then 0 else PI)
		local gal = g.f + (if delante then 0 else PI * 0.9) + j.lado * 0.28
		local paso = sin(trote) * 0.5 * g.trote + sin(gal) * 0.95 * (1 - g.trote)
		local rx = paso * g.w
		local agacha = (0.22 * c.alerta * (1 - g.w) + 0.55 * q.p1 + 0.4 * q.p2 + 0.65 * c.nacer) * (if delante then 1.35 else 1)
		if delante then
			rx += agacha + 1.25 * q.h1 + 0.7 * q.h2 + (0.12 + 0.12 * j.lado) * q.r
		else
			rx += agacha * 0.8 - 1.0 * q.h1 - 0.5 * q.h2 - 0.1 * q.r
		end
		return ANG(rx, 0, j.lado * 0.05 * (q.p1 + q.p2))
	end,
	Cana = function(j, c)
		local g, q = galope(c), pesosAtaque(c)
		local delante = j.indice == 1
		local trote = g.f + (if (j.lado > 0) == delante then 0 else PI)
		local gal = g.f + (if delante then 0 else PI * 0.9) + j.lado * 0.28
		local alza = max(0, cos(trote)) * g.trote + max(0, cos(gal)) * 1.35 * (1 - g.trote)
		local agacha = (0.22 * c.alerta * (1 - g.w) + 0.55 * q.p1 + 0.4 * q.p2 + 0.65 * c.nacer) * (if delante then 1.35 else 1)
		-- delante la cana dobla hacia atras (rx < 0); detras la rodilla dobla tambien hacia atras y el corvejon compensa
		return ANG(-alza * 0.95 * g.w - agacha * 1.9 - (if delante then 0.35 * q.h1 else -0.5 * q.h1), 0, 0)
	end,
	Zarpa = function(j, c)
		local g, q = galope(c), pesosAtaque(c)
		local delante = j.indice == 1
		local gal = g.f + (if delante then 0 else PI * 0.9) + j.lado * 0.28
		local agacha = (0.22 * c.alerta * (1 - g.w) + 0.55 * q.p1 + 0.4 * q.p2 + 0.65 * c.nacer) * (if delante then 1.35 else 1)
		return ANG((if delante then -0.7 else 0.75) * max(0, cos(gal)) * g.w + agacha * 1.15 + 0.4 * c.golpe * (if delante then 1 else -1), 0, 0)
	end,
}

-- ------------------------------------------------------------------------------------------------- Trol (modelo v2) ---
-- Mole lenta: arrastra los punos, se balancea de lado a lado y resopla. En reposo se rasca la panza y husmea.
--   ataque 1: alza la maza por encima de la cabeza y la estrella contra el suelo | ataque 2: barrido de lado a lado
--   grito: se golpea el pecho y ruge
local BIPEDO_TROL: Bipedo = {
	largo = 2.8, zancada = 0.5, rodilla = 0.85, bote = 0.3,
	apoyo = function(c)
		local q = pesosAtaque(c)
		return {
			flexion = 0.08 + 0.12 * q.p1 + 0.42 * q.h1 + 0.24 * q.p2 + 0.34 * q.h2 + 0.14 * q.a * q.q + 0.16 * q.r,
			paso = -0.14 * q.p1 + 0.36 * q.h1 - 0.2 * q.p2 + 0.4 * q.h2 + 0.12 * q.a * q.q,
		}
	end,
}
POSES.TrolCavernaArt = piernasBipedo(BIPEDO_TROL)
POSES.TrolCavernaArt.Cuerpo = function(_j, c)
	local w, q = c.peso, pesosAtaque(c)
	local aire = sin(c.tiempo * 1.3) * (1 - w)
	local rx = -0.12 * w - 0.05 * q.a + 0.26 * q.p1 - 0.5 * q.h1 + 0.02 * q.p2 - 0.26 * q.h2 + 0.24 * q.r + aire * 0.022
	local ry = sin(c.fase) * 0.16 * w - 0.2 * q.p1 + 0.22 * q.h1 - 0.8 * q.p2 + 0.7 * q.h2
	return pose(0, baja(BIPEDO_TROL, c, BIPEDO_TROL.apoyo(c)) + aire * 0.04, -0.3 * q.h1, rx, ry, sin(c.fase) * 0.11 * w)
end
POSES.TrolCavernaArt.Cabeza = function(_j, c)
	local w, q = c.peso, pesosAtaque(c)
	local quieto = q.q * (1 - c.alerta)
	local mira = math.clamp(sin(c.tiempo * 0.38) * 1.7, -1, 1) * 0.42
	local husmea = max(0, sin(c.tiempo * 0.29 + 2)) ^ 6 * quieto
	local rx = 0.1 * w + 0.06 * q.a - 0.2 * q.p1 + 0.34 * q.h1 + 0.16 * q.h2 + 0.3 * q.r + (0.22 + sin(c.tiempo * 13) * 0.05) * husmea
	return ANG(rx, mira * quieto - sin(c.fase) * 0.12 * w + 0.16 * q.p1 - 0.18 * q.h1 + 0.65 * q.p2 - 0.55 * q.h2 + sin(c.tiempo * 21) * 0.09 * q.r, -sin(c.fase) * 0.07 * w)
end
POSES.TrolCavernaArt.Hocico = function(_j, c)
	local q = pesosAtaque(c)
	local mastica = max(0, sin(c.tiempo * 0.5)) * abs(sin(c.tiempo * 4.5)) * 0.08 * (1 - c.alerta)
	return ANG(-(0.03 + mastica + 0.1 * c.peso * abs(sin(c.fase)) + 0.26 * c.prep + 0.1 * c.golpe + 0.5 * q.r + 0.3 * c.muerte), 0, 0)
end
POSES.TrolCavernaArt.Oreja = function(j, c)
	local tic = max(0, sin(c.tiempo * 0.9 + j.lado * 2.1)) ^ 18
	return ANG(0, -j.lado * (0.25 * c.peso + 0.3 * c.grito), j.lado * (sin(c.fase * 2) * 0.1 * c.peso + 0.35 * tic - 0.2 * c.prep))
end
POSES.TrolCavernaArt.Brazo = function(j, c)
	local w, q = c.peso, pesosAtaque(c)
	local bal = sin(c.fase + (if j.lado > 0 then 0 else PI))
	if j.arma then
		local rx = mezcla(0.12 - bal * 0.38 * w, { 2.7, q.p1 }, { 0.95, q.h1 }, { 0.8, q.p2 }, { 1.0, q.h2 }, { 0.5 - bal * 0.2 * w, q.a }, { 1.2, q.r })
		local giro = mezcla(0, { -1.15, q.p2 }, { 0.85, q.h2 })
		return ANG(0, giro, 0) * ANG(rx, 0, j.lado * mezcla(0.08, { 0.12, q.p1 }, { -0.2, q.h1 }, { 0.2, q.p2 }, { 0.22, q.a }, { 1.0, q.r }))
	end
	-- mano libre: se rasca la panza en reposo; en el grito se golpea el pecho
	local rasca = max(0, sin(c.tiempo * 0.33 + 1)) ^ 5 * q.q * (1 - c.alerta)
	local pecho = abs(sin(c.tiempo * 11))
	local rx = mezcla(0.1 - bal * 0.42 * w + 0.5 * rasca, { 1.5, q.p1 }, { 0.2, q.h1 }, { 0.75, q.p2 }, { -0.5, q.h2 }, { 0.5, q.a }, { 0.85 + 0.3 * pecho, q.r })
	return ANG(rx, 0, j.lado * mezcla(0.1 - 0.35 * rasca, { 0.35, q.p1 }, { 0.55, q.h1 }, { 0.1, q.p2 }, { 0.6, q.h2 }, { 0.3, q.a }, { -0.15 + 0.3 * pecho, q.r }))
end
POSES.TrolCavernaArt.Antebrazo = function(j, c)
	local w, q = c.peso, pesosAtaque(c)
	if j.arma then
		return ANG(mezcla(0.25 + 0.25 * w, { 0.7, q.p1 }, { 0.12, q.h1 }, { 0.5, q.p2 }, { 0.1, q.h2 }, { 0.9, q.a }, { 0.9, q.r }), 0, 0)
	end
	local rasca = max(0, sin(c.tiempo * 0.33 + 1)) ^ 5 * q.q * (1 - c.alerta)
	return ANG(mezcla(0.25 + 0.3 * w + rasca * (1.15 + sin(c.tiempo * 10) * 0.2), { 0.7, q.p1 }, { 0.5, q.h1 }, { 1.0, q.p2 }, { 0.4, q.h2 }, { 0.8, q.a }, { 1.9, q.r }), 0, 0)
end
POSES.TrolCavernaArt.Muneca = function(_j, c)
	local q = pesosAtaque(c)
	-- la maza baja casi hasta el suelo en reposo y queda horizontal al terminar el golpe
	return ANG(mezcla(-0.5 + sin(c.fase) * 0.08 * c.peso, { -0.5, q.p1 }, { -1.25, q.h1 }, { -1.2, q.p2 }, { -1.0, q.h2 }, { -0.55, q.a }, { -0.3, q.r }), 0, 0)
end

-- --------------------------------------------------------------------------------------------- Guardian (modelo v2) ---
-- Flota erguido y solemne; la cola de cristal y el faldon de esquirlas van por detras del movimiento y el halo gira.
--   ataque 1: alza los dos punos y los descarga (pulso en area) | ataque 2: abre los brazos y da una palmada al frente
--   grito: se arquea con los brazos en cruz y el halo se acelera
local function flotaGuardian(c: Contexto, q: Ataques): number
	return sin(c.tiempo * 1.5) * 0.24 + 0.75 * q.p1 - 1.0 * q.h1 + 0.35 * q.p2 - 0.35 * q.h2 + 0.55 * q.r
end
POSES.GuardianAmatistaArt = {
	Cuerpo = function(_j, c)
		local w, q = c.peso, pesosAtaque(c)
		local rx = -0.2 * w - 0.05 * q.a + 0.26 * q.p1 - 0.46 * q.h1 + 0.14 * q.p2 - 0.3 * q.h2 + 0.24 * q.r
		return pose(0, flotaGuardian(c, q), -0.4 * q.h1 - 0.5 * q.h2, rx, sin(c.tiempo * 0.5) * 0.12 * (1 - c.alerta) - 0.12 * q.p1 + 0.12 * q.h1, sin(c.tiempo * 0.9) * 0.035 + c.telaZ * 0.25)
	end,
	Cabeza = function(_j, c)
		local w, q = c.peso, pesosAtaque(c)
		local ry = math.clamp(sin(c.tiempo * 0.45) * 1.6, -1, 1) * 0.4 * (1 - c.alerta) * (1 - w)
		return ANG(0.14 * w - 0.18 * q.p1 + 0.3 * q.h1 + 0.2 * q.h2 + 0.24 * q.r + sin(c.tiempo * 1.5 + 0.7) * 0.03, ry, sin(c.tiempo * 29) * 0.03 * q.r)
	end,
	Brazo = function(j, c)
		local w, q = c.peso, pesosAtaque(c)
		local rx = mezcla(0.1 + sin(c.tiempo * 1.5 + j.lado * 0.6) * 0.06 - 0.4 * w, { 2.85, q.p1 }, { 0.95, q.h1 }, { 0.95, q.p2 }, { 1.45, q.h2 }, { 0.45 - 0.2 * w, q.a }, { 0.5, q.r })
		local rz = mezcla(0.14 + sin(c.tiempo * 1.5) * 0.03, { 0.25, q.p1 }, { 0.12, q.h1 }, { 1.2, q.p2 }, { -0.3, q.h2 }, { 0.34, q.a }, { 1.35, q.r })
		return ANG(rx, 0, j.lado * rz)
	end,
	Antebrazo = function(_j, c)
		local w, q = c.peso, pesosAtaque(c)
		return ANG(mezcla(0.3 + 0.1 * w, { 0.45, q.p1 }, { 0.1, q.h1 }, { 0.8, q.p2 }, { 0.3, q.h2 }, { 0.95, q.a }, { 0.5, q.r }), 0, 0)
	end,
	Cola = function(j, c)
		local i = j.indice
		return ANG(-0.16 * c.peso + math.clamp(c.telaX * 0.3, -0.3, 0.3) + sin(c.tiempo * 1.9 - i * 0.9) * 0.07 + 0.18 * c.prep - 0.12 * c.golpe, 0, sin(c.tiempo * 1.4 - i * 0.8) * 0.08 + c.telaZ * 0.3)
	end,
	Esquirla = function(j, c)
		local a = j.indice * PI / 3
		local abre = 0.05 + 0.12 * c.peso + 0.5 * c.prep + 0.2 * c.golpe + 0.55 * c.grito + sin(c.tiempo * 2 + j.indice * 1.3) * 0.05
		return CFrame.fromAxisAngle(Vector3.new(-sin(a), 0, cos(a)), abre)
	end,
	Halo = function(_j, c)
		return CFrame.new(0, 0, 0.35 * c.golpe) * ANG(0, 0, c.orbita)
	end,
	Orbe = function(j, c)
		local y = sin(c.tiempo * 1.3 + j.indice * 1.7) * 0.4 + 0.9 * c.prep - 1.4 * c.golpe * (1 - c.variante) + 0.6 * c.grito
		return CFrame.new(0, y, 0) * ANG(0, c.orbita * (if j.indice % 2 == 0 then 1 else -1), 0)
	end,
	Aura = function(_j, c)
		return ANG(0, -c.orbita, 0)
	end,
}

-- --------------------------------------------------------------------------------------------- Espiritu (modelo v2) ---
-- Fantasma burlon: se mece dibujando un ocho, mira de reojo y a ratos da una vuelta sobre si mismo.
--   hechizo 1: junta la energia entre las manos y la empuja | hechizo 2: gira entero y la lanza por encima del hombro
--   grito: se estremece y se eleva
local function vueltaEspiritu(c: Contexto, q: Ataques): number
	-- giro completo en la carga del hechizo 2, y una pirueta de vez en cuando en reposo
	local u = suave(math.clamp((sin(c.tiempo * 0.31) - 0.9) / 0.1, 0, 1)) * (1 - c.alerta) * q.q
	return -PI * 2 * (q.p2 + q.h2) * (1 - c.muerte) + 0.6 * u * sin(c.tiempo * 6)
end
POSES.EspirituAmatistaArt = {
	Cuerpo = function(_j, c)
		local w, q = c.peso, pesosAtaque(c)
		local temblor = sin(c.tiempo * 33) * 0.05 * (c.prep * 0.6 + q.r)
		local x = sin(c.tiempo * 0.9) * 0.34 * (1 - w) * (1 - 0.6 * c.alerta)
		local y = sin(c.tiempo * 1.8) * 0.28 + 0.45 * c.prep - 0.3 * c.golpe + 0.7 * q.r
		local rx = -0.24 * w + 0.3 * q.p1 - 0.42 * q.h1 + 0.16 * q.p2 - 0.4 * q.h2 + 0.22 * q.r
		return pose(x + temblor, y, 0.35 * c.prep - 0.6 * c.golpe, rx, vueltaEspiritu(c, q) + sin(c.tiempo * 0.7) * 0.25 * (1 - c.alerta), sin(c.tiempo * 0.9 + 0.8) * 0.12 * (1 - w) + sin(c.fase) * 0.1 * w)
	end,
	Llama = function(_j, c)
		local viva = c.prep + c.golpe + c.grito
		return CFrame.new(0, 0.08 * viva, 0) * ANG(sin(c.tiempo * 3.1) * 0.045 - 0.1 * c.peso, c.tiempo * 0.5 % (PI * 2), sin(c.tiempo * 2.3) * 0.045 + sin(c.tiempo * 21) * 0.03 * viva)
	end,
	Cola = function(j, c)
		-- tres tramos encadenados: la onda baja del manto a la punta
		local i = j.indice
		return ANG(-0.1 * c.peso + math.clamp(c.telaX * 0.2, -0.2, 0.2) + sin(c.tiempo * 2.4 - i * 0.9) * 0.08 + 0.1 * c.prep - 0.1 * c.golpe, 0, sin(c.tiempo * 1.9 - i * 0.8) * 0.09 + c.telaZ * 0.2)
	end,
	Orbe = function(j, c)
		-- la nube de chispas (1) sube y gira; los tres cristales van en sentido contrario, se elevan al cargar y salen
		-- disparados hacia delante con el hechizo (hacen de manos: el espiritu no tiene brazos)
		if j.indice == 1 then
			return CFrame.new(0, sin(c.tiempo * 1.1) * 0.3 + 0.5 * c.prep, 0) * ANG(0, c.orbita, 0)
		end
		return CFrame.new(0, sin(c.tiempo * 1.4 + j.indice * 2.1) * 0.45 * (1 - c.prep) + 1.5 * c.prep + 0.6 * c.grito, 0.4 * c.prep - 1.9 * c.golpe) * ANG(0.1 * sin(c.tiempo + j.indice), -c.orbita * (1 + 0.6 * c.grito), 0)
	end,
	Aura = function(_j, c)
		return ANG(0, -c.orbita, 0)
	end,
}

-- ------------------------------------------------------------------------------------- Duendes de Esporas (modelo v3) ---
-- Lo que se mueve igual en los cinco oficios: orejas, sombrero que bota, falda de hojas y bolsa. El saludo de guerra
-- (grito) se suma encima de la pose de cada uno.
local DUENDE_COMUN: { [string]: FuncionPose } = {
	Oreja = function(j, c)
		local tic = max(0, sin(c.tiempo * 1.4 + j.lado * 1.7)) ^ 14
		return ANG(0, -j.lado * (0.42 * c.peso - c.telaX * 0.5 - 0.3 * c.grito), j.lado * (sin(c.fase * 2) * 0.16 * c.peso + 0.35 * tic - 0.3 * c.prep + 0.25 * c.grito - 0.4 * c.muerte))
	end,
	Sombrero = function(_j, c)
		-- va un pelin por detras del cuerpo: se levanta al caer y se aplasta al subir
		local bote = sin(c.fase * 2 - 0.9) * 0.06 * c.peso + abs(sin(c.tiempo * 10)) * 0.12 * c.grito
		return pose(0, max(0, bote) + 0.16 * c.golpe, 0, 0.07 * c.prep - 0.12 * c.golpe + c.telaX * 0.12, sin(c.tiempo * 0.9) * 0.05, c.telaZ * 0.15 + sin(c.fase) * 0.06 * c.peso)
	end,
	Falda = function(j, c)
		local s = if j.indice == 1 then 1 else -1
		return ANG(s * (abs(sin(c.fase)) * 0.4 * c.peso + 0.18 * c.golpe) + sin(c.tiempo * 2 + j.indice) * 0.04 + c.telaX * 0.25, 0, c.telaZ * 0.3)
	end,
	Bolsa = function(_j, c)
		return ANG(sin(c.fase * 2) * 0.22 * c.peso + sin(c.tiempo * 1.7) * 0.05 + c.telaX * 0.3, 0, sin(c.fase) * 0.2 * c.peso)
	end,
	Colgante = function(_j, c)
		return ANG(math.min(0.1, c.telaX * 0.5) + sin(c.fase * 2) * 0.1 * c.peso + sin(c.tiempo * 1.6) * 0.04, 0, c.telaZ * 0.5 + sin(c.tiempo * 1.1) * 0.04)
	end,
}
for i = 1, 5 do
	local poses = POSES["DuendeEsporaArt_Variante" .. i]
	for rol, fn in pairs(DUENDE_COMUN) do
		poses[rol] = fn
	end
	-- grito: salta en el sitio agitando los brazos (el Chaman solo se eleva)
	local cuerpo, pierna, brazo, cabeza = poses.Cuerpo, poses.Pierna, poses.Brazo, poses.Cabeza
	local function brinco(c: Contexto): number
		local g = c.grito * max(0, 1 - c.prep - c.golpe)
		return if i == 5 then 0.5 * g else abs(sin(c.tiempo * 9)) * 0.55 * g
	end
	poses.Cuerpo = function(j, c)
		return CFrame.new(0, brinco(c), 0) * cuerpo(j, c)
	end
	poses.Pierna = function(j, c)
		return CFrame.new(0, brinco(c), 0) * pierna(j, c) * ANG(0, 0, j.lado * 0.18 * c.grito)
	end
	poses.Brazo = function(j, c)
		local g = c.grito * max(0, 1 - c.prep - c.golpe)
		return brazo(j, c) * ANG((if j.arma then 0.9 else 1.7) * g + sin(c.tiempo * 18 + j.lado) * 0.2 * g, 0, j.lado * 0.4 * g)
	end
	poses.Cabeza = function(j, c)
		return cabeza(j, c) * ANG(0.25 * c.grito, 0, sin(c.tiempo * 20) * 0.07 * c.grito)
	end
end
POSES.DuendeEsporaArt = POSES.DuendeEsporaArt_Variante1 -- respaldo si TipoAnimacion falta o no existe

-- ====================================================================================================================
-- (2026-12-23) VIDA DE CADA ENEMIGO: como aparece, como avisa y como muere. Vale para cualquier modelo: se aplica encima de
-- su pose, moviendo de una pieza las juntas que cuelgan del HumanoidRootPart (el resto las sigue).
--   nacer : "tierra" brota del suelo | "hilo" baja colgada de su seda | "humo" se materializa agazapado
--   muerte: "espalda" cae de espaldas | "lado" se desploma de costado | "volcada" patas arriba | "derrumbe" se desmorona a
--           trozos | "cristal" se precipita al suelo | "espectro" se eleva girando y se apaga
-- Los esqueletos tienen sus propias poses (muerteEsqueleto) y la Parca y su cortejo, sus clips.
-- ====================================================================================================================
type Perfil = { nacer: string, muerte: string, pesado: boolean?, polvo: Color3?, lacio: { [string]: FuncionPose }? }

local BIPEDO_LACIO: { [string]: FuncionPose } = {
	Cabeza = function(_j, c)
		return ANG(-0.1, 0.55 * c.muerte, 0.12)
	end,
	Brazo = function(j, c)
		return ANG(0.15 + 0.2 * j.lado, 0, j.lado * 1.25 * c.muerte)
	end,
	Antebrazo = function(j)
		return ANG(0.35 - 0.2 * j.lado, 0, 0)
	end,
	Muneca = function()
		return ANG(-0.5, 0.6, 0)
	end,
	Pierna = function(j)
		return ANG(0.22 + 0.2 * j.lado, 0, j.lado * 0.2)
	end,
	Espinilla = function(j)
		return ANG(-0.35 - 0.3 * j.lado, 0, 0)
	end,
	Pie = function(j)
		return ANG(-0.3, j.lado * -0.3, 0)
	end,
}

-- Golems y Trol: cada bloque se suelta y cae a plomo desde su altura (j.alto)
local function trozo(x: number, z: number, rx: number, rz: number, retraso: number, resto: number): FuncionPose
	return function(j, c)
		local k = caida(c.muerte, retraso)
		-- lo que cuelga del torso ya ha bajado con el
		local cae = if j.raiz then j.alto - resto else (j.alto - resto) * 0.42
		return pose(x * j.lado * k, -max(0, cae) * k, z * k, rx * k, 0, rz * j.lado * k)
	end
end
local GOLEM_LACIO: { [string]: FuncionPose } = {
	Cuerpo = trozo(0, -0.3, -0.42, 0.16, 0.14, 1.9),
	Cabeza = trozo(0.5, -2.2, -1.3, 0.5, 0, 1.0),
	Brazo = trozo(1.5, -0.5, 0.9, 0.95, 0.05, 1.2),
	Antebrazo = trozo(0.6, -0.4, 0.6, -0.5, 0.1, 1.4),
	Pierna = trozo(0.9, 0.5, 0.5, 0.75, 0.1, 1.5),
}

local PERFILES: { [string]: Perfil } = {
	Goblin = { nacer = "humo", muerte = "espalda", lacio = BIPEDO_LACIO },
	Bandido = { nacer = "humo", muerte = "espalda", lacio = BIPEDO_LACIO },
	DuendeEspora = { nacer = "tierra", muerte = "espalda", polvo = Color3.fromRGB(168, 130, 190), lacio = BIPEDO_LACIO },
	Lobo = {
		nacer = "humo", muerte = "lado",
		lacio = {
			Cabeza = function(_j: Junta, _c: Contexto)
				return ANG(-0.3, 0.25, 0)
			end,
			Pata = function(j: Junta, _c: Contexto)
				return ANG(if j.indice == 1 then 0.35 else -0.3, 0, -j.lado * 0.12)
			end,
			Cana = function(_j: Junta, _c: Contexto)
				return ANG(-0.5, 0, 0)
			end,
			Zarpa = function(j: Junta, _c: Contexto)
				return ANG(if j.indice == 1 then -0.3 else 0.4, 0, 0)
			end,
		},
	},
	Arana = {
		nacer = "hilo", muerte = "volcada",
		lacio = {
			-- las patas se encogen sobre el vientre, con un ultimo temblor
			Femur = function(j: Junta, c: Contexto)
				return ANG(0, 0, j.lado * (0.55 + sin(c.tiempo * 30 + j.indice) * 0.12 * (1 - c.muerte)))
			end,
			Tibia = function(j: Junta, _c: Contexto)
				return ANG(0, 0, -j.lado * 1.15)
			end,
		},
	},
	Golem = { nacer = "tierra", muerte = "derrumbe", pesado = true, polvo = Color3.fromRGB(122, 116, 136), lacio = GOLEM_LACIO },
	GolemCarbon = { nacer = "tierra", muerte = "derrumbe", pesado = true, polvo = Color3.fromRGB(62, 56, 58), lacio = GOLEM_LACIO },
	TrolCaverna = { nacer = "tierra", muerte = "espalda", pesado = true, polvo = Color3.fromRGB(112, 96, 78), lacio = BIPEDO_LACIO },
	GuardianAmatista = {
		nacer = "humo", muerte = "cristal", polvo = Color3.fromRGB(176, 120, 236),
		lacio = {
			Brazo = function(j: Junta, _c: Contexto)
				return ANG(0.4, 0, j.lado * 1.2)
			end,
			Cabeza = function(_j: Junta, _c: Contexto)
				return ANG(-0.4, 0.4, 0)
			end,
			Antebrazo = function(j: Junta, _c: Contexto)
				return ANG(0.5 + 0.2 * j.lado, 0, 0)
			end,
			Halo = function(_j: Junta, c: Contexto)
				return CFrame.new(0, 0, 0.5 * c.muerte) * ANG(0.5 * c.muerte, 0, c.orbita)
			end,
			Orbe = function(j: Junta, c: Contexto)
				-- los cristales pierden la orbita y caen alrededor
				local k = caida(c.muerte, 0.08 * (j.indice % 4))
				return CFrame.new(0, if j.raiz then -max(0, j.alto - 1) * k else -0.6 * k, 0) * ANG(0, c.orbita, 0)
			end,
		},
	},
	EspirituAmatista = { nacer = "humo", muerte = "espectro", polvo = Color3.fromRGB(196, 130, 255) },
}

-- Movimiento de todo el cuerpo (en ejes del rig, con el origen en el HumanoidRootPart). nil = ninguno.
local function movimientoEntero(e: Estado): CFrame?
	local p, c = e.perfil, e.ctx
	if not p then
		return nil
	end
	local s = e.suelo
	if c.muerte > 0 then
		local m = c.muerte
		local fondo, ancho = e.raiz.Size.Z / 2, e.raiz.Size.X / 2
		if p.muerte == "espalda" then
			-- primero le fallan las rodillas y luego cae como un tronco
			local k = caida(m, 0.1)
			return CFrame.new(0, s, fondo) * ANG(1.5 * k, 0, 0.1 * k) * CFrame.new(0, -s, -fondo * (1 - 0.3 * k))
		elseif p.muerte == "lado" then
			local k = caida(m, 0.06)
			return CFrame.new(ancho, s, 0) * ANG(0.05 * k, 0.12 * k, -1.5 * k) * CFrame.new(-ancho, -s, 0)
		elseif p.muerte == "volcada" then
			local k = suave(m / 0.45)
			local alto = e.altoCuerpo
			return CFrame.new(0, s + alto + (1.65 - alto) * k + sin(math.min(1, m / 0.45) * PI) * 1.8, 0) * ANG(0, 0, PI * k) * CFrame.new(0, -s - alto, 0)
		elseif p.muerte == "cristal" then
			local k = caida(m, 0.05)
			local alto = e.altoCuerpo
			return CFrame.new(0, s + alto + (1.1 - alto) * k, -0.8 * k) * ANG(-1.35 * k, 0.4 * k, 0.12 * k) * CFrame.new(0, -s - alto, 0)
		elseif p.muerte == "espectro" then
			return CFrame.new(sin(m * 13) * 0.5 * m, 5.5 * m * m, 0) * ANG(0, 11 * m * m, 0)
		end
		return if m < 0.12 then CFrame.new(sin(e.tiempo * 60) * 0.12, 0, 0) else nil
	elseif c.nacer > 0 then
		local n = c.nacer
		if p.nacer == "tierra" then
			return CFrame.new(sin(e.tiempo * 47) * 0.06 * n, -(e.alto + 0.4) * n * n, 0) * ANG(0, 0, sin(e.tiempo * 23) * 0.05 * n)
		elseif p.nacer == "hilo" then
			return CFrame.new(0, 15 * n * n, 0) * ANG(0.25 * n, n * 4, sin(e.tiempo * 5) * 0.08 * n)
		end
	end
	return nil
end

-- Clips de Blender convertidos una sola vez a CFrame (los comparten todos los modelos del mismo tipo)
type ClipListo = { dur: number, bucle: boolean, tiempos: { number }, poses: { { [string]: CFrame } } }
local clipsListos: { [string]: { [string]: ClipListo } } = {}
local function clipsDe(tipo: string): { [string]: ClipListo }?
	local origen = ClipsPrimerJefe[tipo]
	if not origen then
		return nil
	end
	local lista = clipsListos[tipo]
	if not lista then
		lista = {}
		for nombre, clip in pairs(origen) do
			local tiempos: { number }, poses: { { [string]: CFrame } } = {}, {}
			for i, clave in ipairs(clip.claves) do
				tiempos[i] = clave[1]
				local p: { [string]: CFrame } = {}
				for pieza, v in pairs(clave[2] :: { [string]: { number } }) do
					p[pieza] = CFrame.new(v[1], v[2], v[3], v[4], v[5], v[6], v[7])
				end
				poses[i] = p
			end
			lista[nombre] = { dur = clip.dur, bucle = clip.bucle, tiempos = tiempos, poses = poses }
		end
		clipsListos[tipo] = lista
	end
	return lista
end

-- Las dos claves que rodean a `t` y cuanto se ha avanzado entre ellas. Los tramos cortos (giros de guadana) van a ritmo
-- constante; los largos aceleran y frenan.
local function clavesEn(clip: ClipListo, t: number): ({ [string]: CFrame }, { [string]: CFrame }, number)
	local tiempos = clip.tiempos
	local n = #tiempos
	if n == 1 or t <= tiempos[1] then
		return clip.poses[1], clip.poses[1], 0
	end
	for i = 2, n do
		if t < tiempos[i] then
			local tramo = tiempos[i] - tiempos[i - 1]
			local u = (t - tiempos[i - 1]) / max(1e-3, tramo)
			if tramo > 0.18 then
				u = suave(u)
			elseif i > 2 and tiempos[i - 1] - tiempos[i - 2] > 0.18 then
				u = u ^ 1.7 -- arranque del golpe: de la carga sale despacio y llega a toda velocidad
			end
			return clip.poses[i - 1], clip.poses[i], u
		end
	end
	return clip.poses[n], clip.poses[n], 0
end

-- Clips que arrancan con el modelo fuera de la vista: se colocan de golpe en su primera pose
local CLIPS_DE_GOLPE = { Aparicion = true, Entrada = true }

-- Poses de un modelo: las de su variante (atributo TipoAnimacion) si las hay; si no, las de su tipo
local function posesDe(modelo: Model, tipo: string): { [string]: FuncionPose }?
	local variante = modelo:GetAttribute("TipoAnimacion")
	local familia = if modelo:GetAttribute("RigArticulado") == true then tipo .. "Art" else tipo
	return (if type(variante) == "string" then POSES[familia .. "_" .. variante] else nil) or POSES[familia] or POSES[tipo]
end

local AnimadorEnemigos = {}

-- Estados por modelo (para que ReaccionesCombate pueda pedir una reaccion a un enemigo concreto)
local porModelo: { [Model]: Estado } = setmetatable({}, { __mode = "k" }) :: any

-- Soplo de tierra, humo o polvo de cristal a los pies (se lanza con Emit): lo llevan todos los que no lo traen ya
local function crearTierra(e: Estado): ParticleEmitter
	local at = Instance.new("Attachment")
	at.Name = "PuntoTierra"
	at.Position = Vector3.new(0, e.suelo + 0.15, 0)
	at.Parent = e.raiz
	local color = (e.perfil and e.perfil.polvo) or Color3.fromRGB(134, 118, 98)
	local f = Instance.new("ParticleEmitter")
	f.Name = "TierraIA"
	f.Texture = "rbxasset://textures/particles/smoke_main.dds"
	f.Color = ColorSequence.new(color, color:Lerp(Color3.new(0, 0, 0), 0.3))
	f.Enabled = false
	local grande = if e.perfil and e.perfil.pesado then 1.7 else 1
	f.Lifetime = NumberRange.new(0.45, 0.95)
	f.Speed = NumberRange.new(3 * grande, 7 * grande)
	f.SpreadAngle = Vector2.new(70, 70)
	f.EmissionDirection = Enum.NormalId.Top
	f.Acceleration = Vector3.new(0, -14, 0)
	f.Drag = 2.5
	f.Rotation = NumberRange.new(0, 360)
	f.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6 * grande), NumberSequenceKeypoint.new(1, 1.9 * grande) })
	f.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	f.Parent = at
	return f
end

-- Estela del arma para los modelos importados que no la traen (maza del Trol): del extremo mas lejano a la muneca hacia dentro
local function crearEstela(e: Estado): Trail?
	for _, j in ipairs(e.juntas) do
		local arma = j.motor.Part1
		if j.rol == "Muneca" and arma then
			local t, piv = arma.Size, j.motor.C1.Position
			local eje = if t.X >= t.Y and t.X >= t.Z then Vector3.xAxis elseif t.Y >= t.Z then Vector3.yAxis else Vector3.zAxis
			local punta = eje * t:Dot(eje) / 2 * (if piv:Dot(eje) > 0 then -1 else 1)
			local a, b = Instance.new("Attachment"), Instance.new("Attachment")
			a.Name, b.Name = "EstelaA", "EstelaB"
			a.Position, b.Position = punta, punta * 0.25
			a.Parent, b.Parent = arma, arma
			local tr = Instance.new("Trail")
			tr.Name = "EstelaIA"
			tr.Attachment0, tr.Attachment1 = a, b
			tr.Color = ColorSequence.new(Color3.fromRGB(232, 222, 200), Color3.fromRGB(150, 132, 104))
			tr.LightInfluence = 0.5
			tr.Lifetime = 0.2
			tr.MinLength = 0.05
			tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
			tr.Enabled = false
			tr.Parent = arma
			return tr
		end
	end
	return nil
end

function AnimadorEnemigos.crear(modelo: Model, tipo: string): Estado?
	local raiz = modelo.PrimaryPart or modelo:FindFirstChild("HumanoidRootPart")
	if not raiz or not raiz:IsA("BasePart") then
		return nil
	end
	local poses = posesDe(modelo, tipo)
	if not poses then
		return nil
	end

	local cadera = modelo:GetAttribute("AlturaCaderaIA")
	local suelo = -raiz.Size.Y / 2 - (if type(cadera) == "number" then cadera else 0)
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
					pieza = if d.Part1 then d.Part1.Name else "",
					actual = IDENTIDAD,
					raiz = d.Part0 == raiz,
					alto = if d.Part0 then raiz.CFrame:PointToObjectSpace((d.Part0.CFrame * base).Position).Y - suelo else 0,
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
		cfg = ConfigEnemigos.obtenerDe(modelo, tipo),
		poses = poses,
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
		ctx = { fase = 0, tiempo = 0, peso = 0, prep = 0, golpe = 0, variante = 0, alerta = 0, rodar = 0, giro = 0, temblor = 0, orbita = math.random() * PI * 2, guardia = 0, recarga = 0, suelta = 0, clip = 0, telaX = 0, telaZ = 0, nacer = 0, muerte = 0, grito = 0 },
		reaccion = 0,
		velReaccion = 0,
		dirReaccion = Vector3.zero,
		aturdidoHasta = 0,
		rodar = 0,
		giroRodada = 0,
		guardia = 0,
		flecha = {},
		flechaOculta = false,
		clips = clipsDe(tipo),
		clipInicio = 0,
		clipPeso = 0,
		torso = nil,
		telaPos = nil,
		telaRumbo = 0,
		velTelaX = 0,
		velTelaZ = 0,
		vivo = ClipsPrimerJefe[tipo] == nil,
		perfil = PERFILES[tipo],
		suelo = suelo,
		alto = modelo:GetExtentsSize().Y,
		altoCuerpo = 2,
		frente = IDENTIDAD,
		partes = {},
		fundido = 0,
		hilo = nil,
		pisada = 0,
		impactoVisto = false,
		marcha = 1,
		gritoInicio = nil,
		muerteInicio = nil,
		alma = nil,
		estela = nil,
		tierra = nil,
		polvo = 0,
	}
	for _, j in ipairs(juntas) do
		if j.rol == "Cuerpo" then
			estado.torso = j.motor.Part1
			estado.altoCuerpo = j.alto
		end
	end
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == "Flecha" then
			table.insert(estado.flecha, d)
		elseif d:IsA("BasePart") then
			if d ~= raiz and d.Transparency < 1 then
				table.insert(estado.partes, d)
			end
		elseif d:IsA("PointLight") and d.Parent and d.Parent.Name == "AlmaIA" then
			estado.alma = d
		elseif d:IsA("Trail") and d.Name == "EstelaIA" then
			estado.estela = d
		elseif d:IsA("ParticleEmitter") and d.Name == "TierraIA" then
			estado.tierra = d
		end
	end
	local giro = modelo:GetAttribute("GiroFrontal")
	if type(giro) == "number" and giro ~= 0 then
		estado.frente = ANG(0, math.rad(giro), 0)
	end
	if estado.vivo then
		estado.tierra = estado.tierra or crearTierra(estado)
		estado.estela = estado.estela or crearEstela(estado)
	end
	porModelo[modelo] = estado
	return estado
end

-- Reaccion generica a un golpe recibido (vale para cualquier tipo de enemigo).
--   direccion: hacia donde empuja el golpe (mundo), fuerza ~1 para un espadazo,
--   aturdido: segundos de tambaleo (golpe bloqueado por el escudo del jugador).
function AnimadorEnemigos.reaccionar(modelo: Model, direccion: Vector3, fuerza: number, aturdido: number?)
	local e = porModelo[modelo]
	if not e or not e.raiz.Parent then
		return
	end
	local giro = modelo:GetAttribute("GiroFrontal")
	local marco = e.raiz.CFrame * ANG(0, if type(giro) == "number" then math.rad(giro) else 0, 0)
	local local_ = marco:VectorToObjectSpace(direccion)
	local plano = Vector3.new(local_.X, 0, local_.Z)
	e.dirReaccion = if plano.Magnitude > 0.01 then plano.Unit else Vector3.new(0, 0, 1)
	e.velReaccion += 9 * fuerza
	if aturdido and aturdido > 0 then
		e.aturdidoHasta = math.max(e.aturdidoHasta, e.tiempo + aturdido)
	end
end

-- Desplazamiento extra por la reaccion para el cuerpo y la cabeza (identidad si no hay reaccion).
local function desplazamientoReaccion(e: Estado, rol: string): CFrame
	local r = e.reaccion
	local d = e.dirReaccion
	local restante = e.aturdidoHasta - e.tiempo
	local aturdido = if restante > 0 then math.min(1, restante / 0.3) else 0
	if math.abs(r) < 0.001 and aturdido <= 0 then
		return IDENTIDAD
	end
	local t = e.tiempo
	if rol == "Cuerpo" then
		-- el golpe empuja el cuerpo en su direccion y lo inclina hacia atras/lado; aturdido se tambalea
		local cf = pose(d.X * 0.3 * r, 0.06 * r, d.Z * 0.4 * r, d.Z * 0.32 * r, 0, -d.X * 0.3 * r)
		if aturdido > 0 then
			cf = cf * ANG(0.05 * aturdido, sin(t * 7) * 0.14 * aturdido, sin(t * 4.5) * 0.1 * aturdido)
		end
		return cf
	elseif rol == "Cabeza" then
		local cf = ANG(d.Z * 0.45 * r, 0, -d.X * 0.35 * r)
		if aturdido > 0 then
			cf = cf * ANG(-0.22 * aturdido, sin(t * 5) * 0.35 * aturdido, sin(t * 3.7) * 0.12 * aturdido)
		end
		return cf
	elseif rol == "Brazo" and aturdido > 0 then
		return ANG(-0.35 * aturdido, 0, -0.25 * aturdido * (if sin(t * 3) > 0 then 1 else 0.6))
	end
	return IDENTIDAD
end

-- (2026-12-23) Pose = clip (o Reposo / Guardia) * movimiento procedural. El reloj es el del servidor, asi el golpe que se
-- ve coincide con el que resuelve JefeCementerio / IAEnemigos aunque el modelo entre a mitad de un clip.
-- Muelle de capas, faldas, bufanda y farol: se quedan atras cuando el torso se mueve o gira (tambien dentro de un clip) y
-- vuelven con rebote.
local function moverTelas(e: Estado, dt: number)
	local torso = e.torso
	if not torso then
		return
	end
	local cf = torso.CFrame
	local look = cf.LookVector
	local rumbo = math.atan2(-look.X, -look.Z)
	local v, giro = Vector3.zero, 0
	local previa = e.telaPos
	if previa then
		v = (cf.Position - previa) / dt
		if v.Magnitude > 90 then
			v = Vector3.zero -- teletransporte
		end
		giro = ((rumbo - e.telaRumbo + PI) % (PI * 2) - PI) / dt
	end
	e.telaPos, e.telaRumbo = cf.Position, rumbo
	local l = cf:VectorToObjectSpace(v)
	local quieroX = math.clamp(l.Z * 0.02 + v.Y * 0.012, -0.75, 0.4)
	local quieroZ = math.clamp(-l.X * 0.022 - giro * 0.05, -0.55, 0.55)
	local c = e.ctx
	local paso = math.min(dt, 1 / 30)
	e.velTelaX += ((quieroX - c.telaX) * 85 - e.velTelaX * 8.5) * paso
	e.velTelaZ += ((quieroZ - c.telaZ) * 85 - e.velTelaZ * 8.5) * paso
	c.telaX = math.clamp(c.telaX + e.velTelaX * paso, -1, 0.6)
	c.telaZ = math.clamp(c.telaZ + e.velTelaZ * paso, -0.8, 0.8)
end

local function actualizarConClips(e: Estado, clips: { [string]: ClipListo }, dt: number)
	local modelo = e.modelo
	moverTelas(e, dt)
	local nombre = modelo:GetAttribute("ClipIA")
	local inicio = modelo:GetAttribute("ClipInicio")
	local clip = if type(nombre) == "string" then clips[nombre] else nil
	local a, b, u = nil :: any, nil :: any, 0
	local deGolpe = false
	local ritmo = 1 -- La Parca acelera sus clips segun pierde vida
	if clip and type(inicio) == "number" then
		local ritmoIA = modelo:GetAttribute("RitmoIA")
		ritmo = if type(ritmoIA) == "number" then ritmoIA else 1
		local t = math.max(0, workspace:GetServerTimeNow() - inicio) * ritmo
		if t < clip.dur or modelo:GetAttribute("Muerto") == true then
			a, b, u = clavesEn(clip, t)
			if inicio ~= e.clipInicio then
				e.clipInicio = inicio
				deGolpe = CLIPS_DE_GOLPE[nombre :: string] == true
			end
		end
	end
	local enClip = a ~= nil
	e.clipPeso += ((if enClip then 1 else 0) - e.clipPeso) * math.min(1, dt * 14)
	local c = e.ctx
	c.clip = e.clipPeso

	local reposoA, _, _ = clavesEn(clips.Reposo, 0)
	local guardia = clips.Guardia
	local poseGuardia = if guardia then guardia.poses[1] else nil
	local alpha = if deGolpe then 1 else 1 - math.exp(-(if enClip then 30 * ritmo else 10) * dt)
	local poses = e.poses
	for _, j in ipairs(e.juntas) do
		if j.motor.Parent then
			local base: CFrame
			if enClip then
				local ca = a[j.pieza] or IDENTIDAD
				base = if u > 0 then ca:Lerp(b[j.pieza] or IDENTIDAD, u) else ca
			else
				base = reposoA[j.pieza] or IDENTIDAD
				if poseGuardia and e.guardia > 0.001 then
					base = base:Lerp(poseGuardia[j.pieza] or IDENTIDAD, e.guardia)
				end
			end
			j.actual = j.actual:Lerp(base * poses[j.rol](j, c), alpha)
			j.motor.C0 = j.base * j.actual * desplazamientoReaccion(e, j.rol)
		end
	end
end

-- Desvanecido local (solo en este cliente)
local function fundir(e: Estado, f: number)
	if math.abs(f - e.fundido) < 0.03 and not (f == 0 and e.fundido ~= 0) and not (f == 1 and e.fundido ~= 1) then
		return
	end
	e.fundido = f
	for _, p in ipairs(e.partes) do
		p.LocalTransparencyModifier = f
	end
end

-- Seda de la que se descuelga la Arana al reaparecer
local function tejerHilo(e: Estado, visible: boolean)
	local torso = e.torso
	if not visible or not torso then
		if e.hilo then
			e.hilo:Destroy()
			e.hilo = nil
		end
		return
	end
	local h: BasePart
	if e.hilo then
		h = e.hilo
	else
		h = Instance.new("Part")
		h.Name = "HiloIA"
		h.Anchored = true
		h.CanCollide = false
		h.CanQuery = false
		h.CanTouch = false
		h.CastShadow = false
		h.Material = Enum.Material.SmoothPlastic
		h.Color = Color3.fromRGB(236, 236, 242)
		h.Transparency = 0.25
		h.Parent = e.modelo
		e.hilo = h
	end
	local abajo = torso.Position + Vector3.new(0, 0.6, 0)
	local arriba = math.max(abajo.Y + 1, e.raiz.Position.Y + 34)
	h.Size = Vector3.new(0.07, arriba - abajo.Y, 0.07)
	h.CFrame = CFrame.new(abajo.X, (arriba + abajo.Y) / 2, abajo.Z)
end

-- (2026-12-23) Aparicion, grito, muerte, luz del alma, estela del arma, polvo y desvanecido.
-- Devuelve true si la pose se aplica sin suavizar (esqueletos: los tiempos ya vienen dados).
local DURACION_NACER = ConfigEnemigos.DURACION_NACER
local DURACION_GRITO = 0.95
local function actualizarVida(e: Estado, dt: number, golpe: number): boolean
	local c, modelo = e.ctx, e.modelo
	moverTelas(e, dt)
	local nacio = modelo:GetAttribute("NacioEn")
	local transcurrido = if type(nacio) == "number" then workspace:GetServerTimeNow() - nacio else math.huge
	c.nacer = if transcurrido < DURACION_NACER then 1 - math.clamp(transcurrido / DURACION_NACER, 0, 1) else 0

	local lenta = modelo:GetAttribute("MuerteLenta")
	if modelo:GetAttribute("Muerto") == true and type(lenta) == "number" then
		if not e.muerteInicio then
			-- la barra de vida no se queda flotando sobre los restos
			for _, d in ipairs(modelo:GetDescendants()) do
				if d:IsA("BillboardGui") and d.Name == "BarraVida" then
					d.Enabled = false
				end
			end
		end
		local inicio = e.muerteInicio or e.tiempo
		e.muerteInicio = inicio
		local t = (e.tiempo - inicio) / lenta
		c.muerte = math.clamp(t / 0.8, 0.001, 1)
		c.grito = 0
		e.gritoInicio = nil
		-- los restos se desvanecen antes de que el servidor los oculte
		fundir(e, if e.perfil and e.perfil.muerte == "espectro" then math.clamp((t - 0.2) / 0.6, 0, 1) else math.clamp((t - 0.82) / 0.16, 0, 1))
	elseif e.perfil and e.perfil.nacer == "humo" then
		fundir(e, math.clamp((c.nacer - 0.35) / 0.6, 0, 1))
	end
	if e.perfil and e.perfil.nacer == "hilo" then
		tejerHilo(e, c.nacer > 0)
	end

	if e.gritoInicio then
		local g = (e.tiempo - e.gritoInicio) / DURACION_GRITO
		-- si ya esta atacando, el ataque manda
		c.grito = if g >= 1 or c.prep + golpe > 0.12 then 0 else math.min(1, g * 6, (1 - g) * 5)
	end

	if e.alma then
		e.alma.Brightness = (1.4 + 3.2 * math.max(c.prep, golpe) + 2 * c.grito) * (1 - c.muerte)
	end
	if e.estela then
		e.estela.Enabled = golpe > 0.12 and golpe < 1.01 and c.muerte == 0
	end
	-- soplos de tierra: al salir de la tumba y cuando los huesos dan en el suelo
	if e.tierra then
		e.polvo -= dt
		if c.nacer > 0.12 and e.polvo <= 0 then
			e.polvo = 0.09
			e.tierra:Emit(5)
		elseif c.muerte > 0.45 and c.muerte < 0.7 and e.polvo <= 0 then
			e.polvo = 0.5
			e.tierra:Emit(12)
		end
		-- los pesados levantan polvo a cada pisoton y al descargar el golpe
		if e.perfil and e.perfil.pesado and c.muerte == 0 then
			local pie = math.floor((e.fase + PI / 2) / PI)
			if pie ~= e.pisada then
				e.pisada = pie
				if e.peso > 0.4 and c.rodar < 0.1 then
					e.tierra:Emit(3)
				end
			end
			if golpe > 0.96 and not e.impactoVisto then
				e.impactoVisto = true
				e.tierra:Emit(14)
			elseif golpe < 0.3 then
				e.impactoVisto = false
			end
		end
	end
	return e.perfil == nil and (c.nacer > 0 or c.muerte > 0)
end

function AnimadorEnemigos.actualizar(e: Estado, dt: number)
	if dt <= 0 or not e.raiz.Parent then
		return
	end
	if e.modelo:GetAttribute("Muerto") == true and e.modelo:GetAttribute("MuerteLenta") == nil then
		return
	end

	-- Velocidad horizontal real (sirve tanto para el ritmo de zancada como para la mezcla)
	local p = e.raiz.Position
	local plano = Vector3.new(p.X, 0, p.Z)
	local instantanea = 0
	if e.ultimaPos then
		local d = plano - (e.ultimaPos :: Vector3)
		instantanea = math.min(60, d.Magnitude / dt)
		if e.vivo and instantanea > 2 then
			e.marcha += ((if d:Dot((e.raiz.CFrame * e.frente).LookVector) < 0 then -1 else 1) - e.marcha) * math.min(1, dt * 8)
		end
	end
	e.ultimaPos = plano
	e.velocidad += (instantanea - e.velocidad) * math.min(1, dt * 8)
	e.tiempo += dt

	if e.modelo:GetAttribute("Muerto") == true then
		e.ataqueInicio = nil -- quien muere a mitad de un golpe no lo termina
	end
	-- Ataque sincronizado por el servidor
	local seq = e.modelo:GetAttribute("AtaqueSeq")
	if type(seq) == "number" and seq ~= e.ataqueSeq then
		e.ataqueSeq = seq
		e.ataqueInicio = e.tiempo
		e.variante = seq % 2
	end
	local prep, golpe, enAtaque = 0, 0, false
	local recarga, flechaOculta, suelta = 0, false, 0
	if e.ataqueInicio then
		local progreso = (e.tiempo - (e.ataqueInicio :: number)) / e.cfg.duracionAtaque
		if progreso >= 1 then
			e.ataqueInicio = nil
		else
			local fi = e.cfg.impacto / e.cfg.duracionAtaque
			prep, golpe = fasesAtaque(progreso, fi)
			enAtaque = true
			-- (2026-12-08) Tras el impacto: recarga (la mano al carcaj y vuelta). La flecha montada no se ve desde
			-- la suelta hasta que la mano vuelve del carcaj con otra.
			if progreso >= fi then
				local tras = (progreso - fi) / math.max(0.001, 1 - fi)
				recarga = math.sin(math.pi * math.clamp((tras - 0.12) / 0.8, 0, 1))
				flechaOculta = tras < 0.55
				suelta = 1
			end
		end
	end
	if #e.flecha > 0 and flechaOculta ~= e.flechaOculta then
		e.flechaOculta = flechaOculta
		for _, p in ipairs(e.flecha) do
			p.LocalTransparencyModifier = if flechaOculta then 1 else 0
		end
	end

	local pesoObjetivo = math.clamp(e.velocidad / math.max(1, e.cfg.velocidad * 0.85), 0, 1.15)
	if enAtaque then
		pesoObjetivo *= 0.3
	end
	e.peso += (pesoObjetivo - e.peso) * math.min(1, dt * 6)
	e.fase = (e.fase + dt * e.velocidad * e.cfg.radianesPorStud * e.marcha) % (PI * 2)

	local estadoIA = e.modelo:GetAttribute("EstadoIA")
	local alertaObjetivo = if estadoIA == "Perseguir" or estadoIA == "Atacar" or estadoIA == "Guardia" then 1 else 0
	if e.vivo and alertaObjetivo == 1 and e.alerta < 0.05 then
		e.gritoInicio = e.tiempo
	end
	e.alerta += (alertaObjetivo - e.alerta) * math.min(1, dt * 3)
	-- Guardia (escudo alzado): sube rapido y baja algo mas despacio
	local guardiaObjetivo = if estadoIA == "Guardia" then 1 else 0
	e.guardia += (guardiaObjetivo - e.guardia) * math.min(1, dt * (if guardiaObjetivo > 0 then 14 else 7))

	-- Rodada (Golem de Carbon): "prep" se encoge y tiembla, "rueda" gira segun la velocidad real
	local rodando = e.modelo:GetAttribute("Rodando")
	local rodarObjetivo = if rodando == "prep" or rodando == "rueda" then 1 else 0
	e.rodar += (rodarObjetivo - e.rodar) * math.min(1, dt * (if rodarObjetivo > 0 then 7 else 4))
	if rodando == "rueda" then
		e.giroRodada = (e.giroRodada - dt * math.max(6, e.velocidad / 2.6)) % (PI * 2)
	elseif e.rodar < 0.02 then
		e.giroRodada = 0
	end

	local c = e.ctx
	c.fase = e.fase
	c.tiempo = e.tiempo
	c.peso = if rodarObjetivo > 0 then 0 else e.peso
	c.prep = prep
	c.golpe = golpe
	c.variante = e.variante
	c.alerta = e.alerta
	c.rodar = e.rodar
	c.giro = e.giroRodada
	c.temblor = if rodando == "prep" then 1 else 0
	c.orbita = (c.orbita + dt * (0.7 + 1.6 * e.alerta + 2.5 * prep + 7 * golpe)) % (PI * 2)
	c.guardia = e.guardia
	c.recarga = recarga
	c.suelta = suelta

	-- Muelle de la reaccion a golpes (rapido, con un pequeno rebote)
	local acel = -170 * e.reaccion - 15 * e.velReaccion
	e.velReaccion += acel * dt
	e.reaccion += e.velReaccion * dt
	if math.abs(e.reaccion) < 0.001 and math.abs(e.velReaccion) < 0.01 then
		e.reaccion = 0
		e.velReaccion = 0
	end

	local poses = e.poses
	local alpha = 1 - math.exp(-(if enAtaque then 26 else 12) * dt)
	if e.clips then
		actualizarConClips(e, e.clips, dt)
		return
	end
	if actualizarVida(e, dt, golpe) then
		alpha = 1
	end
	local entero = movimientoEntero(e)
	if entero then
		entero = e.frente * entero * e.frente:Inverse()
	end
	local lacio = if c.muerte > 0 and e.perfil then e.perfil.lacio else nil
	local kLacio = suave(c.muerte * 5)
	for _, j in ipairs(e.juntas) do
		local fn = poses[j.rol]
		if fn and j.motor.Parent then
			local meta = fn(j, c)
			local rendida = lacio and lacio[j.rol]
			if rendida then
				meta = meta:Lerp(rendida(j, c), kLacio)
			end
			j.actual = j.actual:Lerp(meta, alpha)
			local c0 = j.base * j.actual * desplazamientoReaccion(e, j.rol)
			j.motor.C0 = if entero and j.raiz and j.rol ~= "Aura" then entero * c0 else c0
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