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

type Junta = {
	motor: Motor6D,
	base: CFrame,
	rol: string,
	lado: number,
	indice: number,
	arma: boolean, -- Bandido: este brazo sostiene el cuchillo (atributo ConArma del Motor6D)
	actual: CFrame,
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
		-- (2026-12-22) Codos y cabeza de los golems nuevos (ModelosGolems, rig por datos); los antiguos no tienen estas juntas
		Antebrazo = function(j, c)
			local w = c.peso
			local rx = 0.12 + 0.3 * w + sin(c.tiempo * 1.1 + j.lado) * 0.05 * (1 - w)
			return ANG(rx + 0.25 * c.alerta + 0.35 * c.prep - 0.3 * c.golpe, 0, 0)
		end,
		Cabeza = function(_j, c)
			local quieto = (1 - c.peso) * (1 - c.alerta)
			local rx = sin(c.tiempo * 1.3 + 0.8) * 0.04 - 0.1 * c.prep + 0.26 * c.golpe
			return ANG(rx, sin(c.tiempo * 0.45) * 0.45 * quieto, -sin(c.fase) * 0.06 * c.peso)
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
		local y = sin(c.tiempo * 1.6) * 0.22 + 0.45 * c.prep - 0.55 * c.golpe
		local rx = -0.16 * w + 0.28 * c.prep - 0.38 * c.golpe
		local rz = sin(c.tiempo * 0.9) * 0.05 + sin(c.fase) * 0.04 * w
		return pose(0, y, -0.45 * c.golpe, rx, 0, rz)
	end,
	Cabeza = function(_j, c)
		local rx = sin(c.tiempo * 1.1) * 0.05 + 0.12 * c.prep - 0.22 * c.golpe
		local ry = sin(c.tiempo * 0.6) * 0.22 * (1 - c.alerta)
		return ANG(rx, ry, sin(c.tiempo * 0.8) * 0.04)
	end,
	Brazo = function(j, c)
		local w = c.peso
		local ondula = sin(c.tiempo * 1.4 + j.lado)
		local rx = 0.18 + ondula * 0.08 - 0.35 * w
		local rz = j.lado * (0.14 + ondula * 0.05)
		rx += 2.6 * c.prep + 0.95 * c.golpe -- arriba y luego descarga al frente
		rz += j.lado * (0.35 * c.prep + 0.5 * c.golpe) -- abiertos en el pulso
		return ANG(rx, 0, rz)
	end,
	Cola = function(_j, c)
		local w = c.peso
		local rx = sin(c.tiempo * 0.9) * 0.08 - 0.4 * w - 0.2 * c.prep + 0.35 * c.golpe
		local rz = sin(c.tiempo * 1.3) * 0.14 * (1 - 0.5 * w)
		return ANG(rx, 0, rz)
	end,
	Orbe = function(j, c)
		local y = sin(c.tiempo * 2 + j.indice * 2.1) * 0.3 + 0.8 * c.prep - 0.3 * c.golpe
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
		local temblor = sin(c.tiempo * 31) * 0.035 * c.prep
		local y = sin(c.tiempo * 1.8) * 0.3 + 0.4 * c.prep - 0.25 * c.golpe
		local rx = -0.14 * w + 0.32 * c.prep - 0.5 * c.golpe + temblor
		local ry = sin(c.tiempo * 0.7) * 0.08 * (1 - c.alerta)
		local rz = sin(c.tiempo * 1.1) * 0.06 + sin(c.tiempo * 27) * 0.03 * c.prep
		return pose(0, y, -0.7 * c.golpe + 0.25 * c.prep, rx, ry, rz)
	end,
	Llama = function(_j, c)
		local aviva = c.prep + c.golpe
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
		local rx = -0.08 * w + 0.2 * c.prep - 0.36 * c.golpe + sin(c.tiempo * 1.2) * 0.015 * (1 - w)
		local ry = sin(c.fase) * 0.06 * w
		local rz = sin(c.fase) * 0.06 * w
		return ANG(rx, ry, rz)
	end,
	Cabeza = function(_j, c)
		local w = c.peso
		local rx = sin(c.tiempo * 0.9) * 0.04 * (1 - w) + 0.3 * c.prep - 0.22 * c.golpe
		local ry = sin(c.tiempo * 0.45) * 0.25 * (1 - w) * (1 - c.alerta)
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
			rx += 2.7 * c.prep + 1.15 * c.golpe
			return ANG(rx, 0, 0)
		end
		local rx = 0.05 - sin(c.fase + PI) * 0.35 * w
		rx += -0.35 * c.prep + 0.4 * c.golpe -- contrapeso
		local rz = j.lado * (0.04 + 0.3 * c.prep)
		return ANG(rx, 0, rz)
	end,
	Antebrazo = function(j, c)
		local w = c.peso
		if j.arma then
			return ANG(0.1 + 0.15 * w + 0.35 * c.prep + 0.1 * c.golpe, 0, 0)
		end
		return ANG(0.15 + 0.25 * w + 0.45 * c.prep + 0.35 * c.golpe, 0, 0)
	end,
	Muneca = function(_j, c)
		local w = c.peso
		return ANG(sin(c.fase) * 0.12 * w + sin(c.tiempo * 1.3) * 0.04 * (1 - w) - 1.0 * c.prep - 1.35 * c.golpe, 0, 0)
	end,
}

-- (2026-12-07) Esqueletos vikingos (ModeloEsqueleto + generar_esqueletos_vikingos.py). Juntas: Cuerpo (cintura),
-- Cabeza (cuello), Brazo (hombro), Antebrazo (codo), Muneca (hacha, solo Guerrero) y Pierna (cadera). Angulos
-- tomados de las previews de Blender (rx > 0 = al frente / arriba; rz = lado * x con x > 0 hacia fuera).
-- Andar de esqueleto: zancada algo rigida, el craneo cabecea y el cuerpo se balancea un poco.
local function cuerpoEsqueleto(c: Contexto): (number, number, number)
	local w = c.peso
	local rx = 0.04 * w + sin(c.tiempo * 1.4) * 0.02 * (1 - w)
	local ry = sin(c.fase) * 0.08 * w
	local rz = sin(c.fase) * 0.05 * w
	return rx, ry, rz
end

local function piernaEsqueleto(j: Junta, c: Contexto, adelanteIzq: number): CFrame
	local w = c.peso
	local ph = c.fase + (if j.lado > 0 then PI else 0)
	local rx = sin(ph) * 0.55 * w
	-- postura de combate: pierna izquierda adelantada y derecha atras
	rx += (if j.lado < 0 then 1 else -0.8) * adelanteIzq
	return ANG(rx, 0, j.lado * 0.04 * (1 - w))
end

local function cabezaEsqueleto(c: Contexto, extra: number): CFrame
	local w = c.peso
	local rx = sin(c.fase * 2) * 0.05 * w + sin(c.tiempo * 1.1) * 0.03 * (1 - w) + extra
	local ry = sin(c.tiempo * 0.5) * 0.3 * (1 - w) * (1 - c.alerta)
	-- de vez en cuando la mandibula del craneo "tiembla" (cabeceo nervioso)
	local tic = if sin(c.tiempo * 0.7) > 0.96 then sin(c.tiempo * 40) * 0.05 else 0
	return ANG(rx + tic, ry, 0)
end

-- Mezcla ponderada: base con peso (1 - suma de los demas) + cada {valor, peso}. Pesos ya recortados a 0..1.
local function mezcla(base: number, ...: { number }): number
	local suma, acumulado = 0, 0
	for _, par in ipairs({ ... }) do
		suma += par[2]
		acumulado += par[1] * par[2]
	end
	return base * math.max(0, 1 - suma) + acumulado
end

-- Pesos de las fases del guerrero: guardia manda sobre el ataque; "listo" (persiguiendo) solo sin atacar.
local function pesosGuerrero(c: Contexto): (number, number, number, number)
	local g = c.guardia
	local p = c.prep * (1 - g)
	local h = c.golpe * (1 - g)
	local a = c.alerta * math.max(0, 1 - g - p - h) * 0.85
	return g, p, h, a
end

-- (2026-12-08) Guerrero v2 (hacha con el mango hacia arriba y el filo al frente, ver generar_esqueletos_vikingos.py:
-- los angulos son los de las poses de prueba de Blender, comprobadas en preview_EsqueletoGuerrero.png).
--   listo (persiguiendo): escudo medio alzado al frente, hacha algo adelantada con el filo por delante.
--   guardia: escudo cruzado firme delante del pecho (hombro 1.15 hacia dentro, codo 1.0), torso inclinado y
--            zancada abierta; el hacha recogida al hombro.
--   preparacion: brazo derecho alzado (2.7) y el hacha cae DETRAS del hombro (muneca -0.8); el torso gira a la
--                derecha y el escudo se abre para equilibrar.
--   descarga: tajo diagonal al frente y abajo (brazo 1.05 hacia dentro, muneca -2.35: el filo va por delante y
--             termina mirando al suelo), torso que se inclina y gira a la izquierda y paso al frente.
--   recuperacion: la descarga se desvanece hacia "listo" (filo al frente, escudo cubriendo el pecho).
POSES.EsqueletoGuerrero = {
	Cuerpo = function(_j, c)
		local g, p, h, a = pesosGuerrero(c)
		local rx, ry, rz = cuerpoEsqueleto(c)
		rx += 0.2 * g - 0.1 * p + 0.3 * h + 0.06 * a
		ry += -0.32 * p + 0.34 * h
		return ANG(rx, ry, rz)
	end,
	Cabeza = function(_j, c)
		local g, p, h, _a = pesosGuerrero(c)
		-- la cabeza compensa el giro del torso para no perder de vista al jugador
		local mira = ANG(0, 0.32 * p * 0.7 - 0.34 * h * 0.7, 0)
		return mira * cabezaEsqueleto(c, -0.12 * g + 0.08 * p - 0.1 * h)
	end,
	Pierna = function(j, c)
		local g, p, h, a = pesosGuerrero(c)
		return piernaEsqueleto(j, c, 0.24 * g + 0.12 * p + 0.34 * h + 0.1 * a)
	end,
	Brazo = function(j, c)
		local w = c.peso
		local g, p, h, a = pesosGuerrero(c)
		if j.arma then
			local andar = 0.08 - sin(c.fase) * 0.3 * w + sin(c.tiempo * 1.2) * 0.03 * (1 - w)
			local rx = mezcla(andar, { 0.45, g }, { 2.7, p }, { 1.05, h }, { 0.3, a })
			local fuera = mezcla(0.06, { 0.2, g }, { 0.21, p }, { -0.39, h }, { 0.1, a })
			return ANG(rx, 0, j.lado * fuera)
		end
		-- brazo del escudo
		local andar = 0.12 - sin(c.fase + PI) * 0.28 * w
		local rx = mezcla(andar, { 1.15, g }, { 0.72, p }, { 0.42, h }, { 0.62, a })
		local fuera = mezcla(0.05, { -0.55, g }, { 0.15, p }, { -0.2, h }, { -0.3, a })
		return ANG(rx, 0, j.lado * fuera)
	end,
	Antebrazo = function(j, c)
		local w = c.peso
		local g, p, h, a = pesosGuerrero(c)
		if j.arma then
			return ANG(mezcla(0.2 + 0.2 * w, { 0.6, g }, { 0.7, p }, { 0.15, h }, { 0.45, a }), 0, 0)
		end
		return ANG(mezcla(0.35 + 0.15 * w, { 1.0, g }, { 0.8, p }, { 0.8, h }, { 0.85, a }), 0, 0)
	end,
	Muneca = function(_j, c)
		local w = c.peso
		local g, p, h, a = pesosGuerrero(c)
		local reposo = sin(c.fase) * 0.08 * w + sin(c.tiempo * 1.3) * 0.04 * (1 - w)
		return ANG(mezcla(reposo, { -0.5, g }, { -0.8, p }, { -2.35, h }, { -0.45, a }), 0, 0)
	end,
}

-- (2026-12-08) Arquero v2: arco en la mano izquierda (ConArma) y flecha montada (pieza "Flecha", la oculta
-- actualizar() desde la suelta hasta que la mano vuelve del carcaj).
--   apuntado: el cuerpo se ladea (gira a la derecha: hombro izquierdo hacia el blanco) y los dos brazos lo
--             compensan, asi el arco (vertical) y la flecha apuntan AL FRENTE; la cabeza mira al blanco.
--   tensado (prep): la mano derecha lleva la cuerda hasta la mejilla con tension progresiva.
--   suelta (golpe): la mano sale despedida atras y el arco retrocede un poco.
--   recarga (recarga): baja el arco y la mano derecha busca una flecha en el carcaj, por encima del hombro derecho.
local GIRO_ARQUERO = 0.3
POSES.EsqueletoArquero = {
	Cuerpo = function(_j, c)
		local rx, ry, rz = cuerpoEsqueleto(c)
		local apuntar = math.min(1, c.prep + c.golpe * (1 - c.recarga))
		rx += 0.05 * c.prep - 0.06 * c.golpe + 0.05 * c.recarga
		ry += -GIRO_ARQUERO * apuntar - 0.12 * c.recarga
		return ANG(rx, ry, rz)
	end,
	Cabeza = function(_j, c)
		local apuntar = math.min(1, c.prep + c.golpe * (1 - c.recarga))
		return ANG(0, GIRO_ARQUERO * 0.9 * apuntar, 0) * cabezaEsqueleto(c, 0.04 * c.prep)
	end,
	Pierna = function(j, c)
		return piernaEsqueleto(j, c, 0.2 * c.prep + 0.24 * c.golpe + 0.1 * c.recarga)
	end,
	Brazo = function(j, c)
		local w = c.peso
		local apuntar = math.min(1, c.prep + c.golpe * (1 - c.recarga))
		local giro = ANG(0, GIRO_ARQUERO * apuntar, 0) -- compensa el ladeo del cuerpo
		if j.arma then
			-- brazo del arco: al frente y firme; retrocede al soltar y baja durante la recarga
			local andar = 0.1 - sin(c.fase + PI) * 0.25 * w + sin(c.tiempo * 1.1) * 0.03 * (1 - w)
			local rx = mezcla(andar, { 1.57, apuntar }, { 0.5, c.recarga * (1 - apuntar) }) - 0.14 * c.golpe * (1 - c.recarga)
			return giro * ANG(rx, 0, j.lado * (0.05 * (1 - apuntar) - 0.15 * apuntar))
		end
		-- mano de la cuerda
		local andar = 0.08 - sin(c.fase) * 0.3 * w
		local suelta = c.golpe * (1 - c.recarga)
		local rx = mezcla(andar, { 1.45, c.prep }, { 1.2, suelta }, { 2.75, c.recarga })
		local fuera = mezcla(0.06, { 0.55, c.prep }, { 0.9, suelta }, { 0.25, c.recarga })
		return giro * ANG(rx, 0, j.lado * fuera)
	end,
	Antebrazo = function(j, c)
		local w = c.peso
		local apuntar = math.min(1, c.prep + c.golpe * (1 - c.recarga))
		if j.arma then
			return ANG((0.2 + 0.15 * w) * (1 - apuntar) + 0.05 * c.prep, 0, 0)
		end
		local suelta = c.golpe * (1 - c.recarga)
		return ANG(mezcla(0.25 + 0.15 * w, { 2.1, c.prep }, { 1.2, suelta }, { 1.9, c.recarga }), 0, 0)
	end,
	-- (2026-12-08) Flecha montada: la mano tira de ella hacia atras mientras tensa (la cuerda dinamica, Beams de
	-- ModeloEsqueleto, va al culatin y forma la V) y al soltar vuelve de golpe. En reposo la flecha apunta al suelo,
	-- asi que "atras" (hacia el culatin) es +Y en el marco de la junta.
	-- Tensa a la vez que sube el arco, aguanta (apurando un poco mas) durante el apunte y, en el instante de la
	-- suelta (c.suelta, el mismo en que el servidor dispara), vuelve de golpe con la cuerda recta.
	Flecha = function(_j, c)
		if c.suelta > 0 then
			return IDENTIDAD
		end
		local tension = if c.golpe > 0 then 1 + 0.08 * c.golpe else c.prep * c.prep * (3 - 2 * c.prep)
		return CFrame.new(0, 1.5 * tension, 0)
	end,
}

-- (2026-12-22) Duendes de Esporas (ModeloDuendeEspora): 5 variantes elegidas con el atributo TipoAnimacion del modelo.
-- MODELO SIN ARTICULAR (plantillas antiguas): brazos y piernas van fundidos en la malla del Cuerpo, asi que cada variante se distingue por la postura del cuerpo
-- (pivota en los pies), el sombrero y el arma. Al andar todos van a saltitos, cada uno a su ritmo.
local function esporas(_j: Junta, c: Contexto): CFrame
	return CFrame.new(0, sin(c.tiempo * 1.2) * 0.25, 0) * ANG(0, c.tiempo * 0.5, 0)
end

local function saltitos(c: Contexto, alto: number): number
	return abs(sin(c.fase)) * alto * c.peso
end

-- Variante1 (Guardian): firme y pesado, respira hondo; ataca con un cabezazo de todo el cuerpo.
POSES.DuendeEspora_Variante1 = {
	Cuerpo = function(_j, c)
		local quieto = 1 - c.peso
		return pose(0, saltitos(c, 0.35), 0.3 * c.prep - 1.1 * c.golpe, 0.22 * c.prep - 0.55 * c.golpe, 0, sin(c.fase) * 0.1 * c.peso + sin(c.tiempo * 0.9) * 0.03 * quieto)
	end,
	Cabeza = function(_j, c)
		return pose(0, sin(c.tiempo * 1.8) * 0.06, 0, 0.12 * c.prep - 0.25 * c.golpe, 0, 0)
	end,
	Esporas = esporas,
}

-- Variante2 (Lancero): otea girandose a los lados; echa la lanza atras y da una estocada larga.
POSES.DuendeEspora_Variante2 = {
	Cuerpo = function(_j, c)
		local quieto = (1 - c.peso) * (1 - c.alerta)
		local ry = sin(c.tiempo * 0.7) * 0.35 * quieto - 0.4 * c.prep + 0.3 * c.golpe
		return pose(0, saltitos(c, 0.45), 0.35 * c.prep - 1.4 * c.golpe, -0.08 * c.peso - 0.16 * c.golpe, ry, 0)
	end,
	Cabeza = function(_j, c)
		return ANG(-0.05 * c.alerta, sin(c.tiempo * 0.7 + 0.6) * 0.2, 0)
	end,
	Arma = function(_j, c)
		-- guardia: la lanza baja hacia delante al perseguir; estocada horizontal
		local rx = -0.5 * c.alerta - 0.45 * c.prep - 0.75 * c.golpe
		return pose(0, 0, 0.8 * c.prep - 1.9 * c.golpe, rx, 0, 0)
	end,
	Esporas = esporas,
}

-- Variante3 (Escudero): agazapado tras el escudo; lo alza al prepararse y descarga el garrote.
POSES.DuendeEspora_Variante3 = {
	Cuerpo = function(_j, c)
		local agacha = 0.1 + 0.12 * c.alerta
		return pose(0, saltitos(c, 0.25), 0.2 * c.prep - 0.7 * c.golpe, -agacha + 0.2 * c.prep - 0.22 * c.golpe, 0.25 * c.alerta - 0.3 * c.prep + 0.35 * c.golpe, sin(c.tiempo * 2.2) * 0.02)
	end,
	Cabeza = function(_j, c)
		return pose(0, -0.12 * c.alerta, 0, 0.08 * c.alerta, sin(c.tiempo * 1.1) * 0.12 * (1 - c.alerta), 0)
	end,
	Escudo = function(_j, c)
		return pose(0, 0.35 * c.alerta + 0.25 * c.prep - 0.2 * c.golpe, -0.2 * c.alerta, 0, 0, sin(c.tiempo * 1.6) * 0.05)
	end,
	Arma = function(_j, c)
		return pose(0, 0.6 * c.prep, 0, 1.1 * c.prep - 1.5 * c.golpe, 0, 0)
	end,
	Esporas = esporas,
}

-- Variante4 (Acechador): inclinado y nervioso, se mece y ladea el sombrero; ataca con un salto rapido en giro.
POSES.DuendeEspora_Variante4 = {
	Cuerpo = function(_j, c)
		local quieto = 1 - c.peso
		local rz = sin(c.tiempo * 2.6) * 0.09 * quieto + sin(c.fase) * 0.16 * c.peso
		return pose(sin(c.tiempo * 1.3) * 0.2 * quieto, saltitos(c, 0.6) + 0.9 * c.golpe, 0.4 * c.prep - 1.3 * c.golpe, -0.2 - 0.12 * c.prep, 0.7 * c.prep - 0.8 * c.golpe, rz)
	end,
	Cabeza = function(_j, c)
		return ANG(0, 0, sin(c.tiempo * 3.3) * 0.1 + 0.12 * c.alerta)
	end,
	Esporas = esporas,
}

-- Variante5 (Chaman): levita en trance con las esporas girando; alza el baston y lo clava delante.
POSES.DuendeEspora_Variante5 = {
	Cuerpo = function(_j, c)
		local y = 0.3 + sin(c.tiempo * 1.5) * 0.2 + 0.5 * c.prep - 0.3 * c.golpe
		return pose(0, y, -0.5 * c.golpe, 0.18 * c.prep - 0.28 * c.golpe - 0.08 * c.peso, sin(c.tiempo * 0.6) * 0.12, 0)
	end,
	Cabeza = function(_j, c)
		return ANG(sin(c.tiempo * 1.5) * 0.06, sin(c.tiempo * 0.6) * 0.25, 0)
	end,
	Arma = function(_j, c)
		return pose(0, sin(c.tiempo * 1.5 + 1) * 0.12 + 1.1 * c.prep - 0.5 * c.golpe, -0.5 * c.golpe, 0.25 * c.prep - 0.6 * c.golpe, 0, sin(c.tiempo * 0.8) * 0.08)
	end,
	Bolsa = function(_j, c)
		return ANG(sin(c.tiempo * 2.1) * 0.12, 0, sin(c.tiempo * 1.7) * 0.12)
	end,
	Esporas = function(_j, c)
		return CFrame.new(0, 0.3 * c.prep, 0) * ANG(0, c.orbita, 0)
	end,
}
POSES.DuendeEspora = POSES.DuendeEspora_Variante1 -- respaldo si TipoAnimacion falta o no existe

-- (2026-12-22) Los mismos duendes con el modelo ARTICULADO (generar_duendes_esporas_v2.py; atributo RigArticulado):
-- cabeza, brazos con codo y piernas. ModeloDuendeEspora.PIEZAS dice de quien cuelga cada junta. D = mano derecha, la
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

-- Poses de un modelo: las de su variante (atributo TipoAnimacion) si las hay; si no, las de su tipo
local function posesDe(modelo: Model, tipo: string): { [string]: FuncionPose }?
	local variante = modelo:GetAttribute("TipoAnimacion")
	local familia = if modelo:GetAttribute("RigArticulado") == true then tipo .. "Art" else tipo
	return (if type(variante) == "string" then POSES[familia .. "_" .. variante] else nil) or POSES[familia] or POSES[tipo]
end

local AnimadorEnemigos = {}

-- Estados por modelo (para que ReaccionesCombate pueda pedir una reaccion a un enemigo concreto)
local porModelo: { [Model]: Estado } = setmetatable({}, { __mode = "k" }) :: any

function AnimadorEnemigos.crear(modelo: Model, tipo: string): Estado?
	local raiz = modelo.PrimaryPart or modelo:FindFirstChild("HumanoidRootPart")
	if not raiz or not raiz:IsA("BasePart") then
		return nil
	end
	local poses = posesDe(modelo, tipo)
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
		ctx = { fase = 0, tiempo = 0, peso = 0, prep = 0, golpe = 0, variante = 0, alerta = 0, rodar = 0, giro = 0, temblor = 0, orbita = math.random() * PI * 2, guardia = 0, recarga = 0, suelta = 0 },
		reaccion = 0,
		velReaccion = 0,
		dirReaccion = Vector3.zero,
		aturdidoHasta = 0,
		rodar = 0,
		giroRodada = 0,
		guardia = 0,
		flecha = {},
		flechaOculta = false,
	}
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == "Flecha" then
			table.insert(estado.flecha, d)
		end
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
	e.fase = (e.fase + dt * e.velocidad * e.cfg.radianesPorStud) % (PI * 2)

	local estadoIA = e.modelo:GetAttribute("EstadoIA")
	local alertaObjetivo = if estadoIA == "Perseguir" or estadoIA == "Atacar" or estadoIA == "Guardia" then 1 else 0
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
	for _, j in ipairs(e.juntas) do
		local fn = poses[j.rol]
		if fn and j.motor.Parent then
			j.actual = j.actual:Lerp(fn(j, c), alpha)
			j.motor.C0 = j.base * j.actual * desplazamientoReaccion(e, j.rol)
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