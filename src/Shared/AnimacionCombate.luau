--!strict
-- AnimacionCombate (solo cliente): animaciones procedurales de Espada y Escudo para CUALQUIER personaje.
--
-- Los cambios de juntas hechos en un cliente no se replican, asi que cada cliente anima a todos los
-- personajes visibles:
--   * el jugador local se anima al instante desde ControlArma / ControlEscudo (sin esperar al servidor);
--   * los demas jugadores se animan desde AnimacionJugadores, que escucha los atributos que publica
--     SistemaCombate en el Player: AnimTajo (Vector2 seq, variante), AnimMazazo (Vector2 seq, variante),
--     Bloqueando (bool) y AnimBloqueo (seq).
--
-- Maza con pinchos (2026-12-01): mazazo(personaje, variante, sonido, propio) usa sus propias poses
-- (VARIANTES_MAZA: mazazo vertical y barrido pesado), duracion (DURACION_MAZAZO, mas del doble que el tajo) y
-- fases (carga larga, descarga corta con aceleracion cubica) y, en el impacto, el golpe seco (sonido grave,
-- polvo y lascas en el suelo y sacudida de camara del que golpea).
-- Baculo de Amatista (2026-12-05): lanzamiento(personaje, propio) usa el mismo canal "espada" con su propia pose
-- (VARIANTES_BACULO) y duracion (DURACION_LANZAMIENTO); los demas clientes lo reproducen con el atributo
-- AnimBaculo (Vector2 seq, 1) que publica SistemaCombate. El rayo morado lo dibuja ReaccionesCombate.
--
-- Las rotaciones (y traslaciones de la Raiz) se escriben a traves de AnimacionJugador (fuentes "espada"
-- y "escudo"). El escudo detallado (EscudoEquipado) se mueve con su Motor6D "AgarreEscudo" entre la
-- posicion de reposo (atributo C0Reposo) y la guardia delante del torso.
--
-- Los tajos usan todo el cuerpo: hombro, codo y muneca derechos, contrapeso del brazo izquierdo, giro
-- de cintura y de cadera (Raiz), paso adelante y flexion de piernas. Durante el corte se enciende la
-- estela del filo (Trail "EstelaEspada" que crea ModelosEquipo).

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AnimacionJugador = require(ReplicatedStorage:WaitForChild("AnimacionJugador"))

local AnimacionCombate = {}

AnimacionCombate.DURACION_TAJO = 0.44 -- menor que el cooldown del servidor (0.45)
AnimacionCombate.FRACCION_IMPACTO = 0.46 -- instante del tajo en el que el cliente avisa al servidor
AnimacionCombate.NUM_VARIANTES = 4

-- Maza con pinchos (2026-12-01): golpe pesado y lento, distinto del tajo de espada. Carga larga con el cuerpo
-- echado atras, descarga muy rapida (aceleracion cubica) y golpe seco en el impacto. Menor que el
-- enfriamiento del servidor (1.05 s).
AnimacionCombate.DURACION_MAZAZO = 0.98
AnimacionCombate.FRACCION_IMPACTO_MAZA = 0.6 -- fin de la descarga: aqui el cliente avisa al servidor
AnimacionCombate.NUM_VARIANTES_MAZA = 2

-- Baculo de Amatista (2026-12-05): invocacion del rayo. Alza el baculo al cielo (el cristal se carga de luz) y lo
-- baja apuntando al objetivo: en ese instante (FRACCION_LANZAMIENTO) cae el rayo del cielo (SistemaCombate,
-- RETRASO_RAYO = 0.65 * 0.5). Menor que el enfriamiento (0.75 s).
AnimacionCombate.DURACION_LANZAMIENTO = 0.65
AnimacionCombate.FRACCION_LANZAMIENTO = 0.5 -- instante en el que el baculo apunta y cae el rayo

-- (2026-12-07) Arco (Tools con TipoArma = "Arco", ControlArma): postura de apuntado lateral con el brazo izquierdo
-- extendido sujetando el arco, el derecho tensa la cuerda hasta la mejilla y en FRACCION_SUELTA la suelta (la
-- mano sale despedida atras y el arco retrocede). Los demas clientes lo reproducen con el atributo AnimArco
-- (Vector2 seq, 1) que publica SistemaCombate.
-- (2026-12-09) 1.15 -> 0.88 s para el Arco Esqueleto (enfriamiento del servidor 0.9 s; la flecha sale a los 0.63 s,
-- SistemaCombate.RETRASO_FLECHA)
-- (2026-12-10) Curva propia (poseArco: apuntar -> tensar -> anclaje sostenido -> suelta -> remate), brazos sin el
-- balanceo del Animator, modo a caballo (dominar, sin cadera ni piernas), cuerda que se tensa hasta la mano con la
-- flecha encocada y vibra al soltar. La duracion y FRACCION_SUELTA no cambian (sincronia con el servidor).
AnimacionCombate.DURACION_DISPARO_ARCO = 0.88
AnimacionCombate.FRACCION_SUELTA = 0.72 -- instante en el que sale la flecha

-- (2026-12-09) Hacha Vikinga (TipoArma = "Hacha", ControlArma): hachazo vertical y hachazo diagonal, entre el tajo y el
-- mazazo (carga media, descarga rapida). Menor que el enfriamiento del servidor (0.75 s). Los demas clientes lo
-- reproducen con el atributo AnimHachazo (Vector2 seq, variante) que publica SistemaCombate.
AnimacionCombate.DURACION_HACHAZO = 0.7
AnimacionCombate.FRACCION_IMPACTO_HACHA = 0.55 -- fin de la descarga: aqui el cliente avisa al servidor
AnimacionCombate.NUM_VARIANTES_HACHA = 2
-- (2026-12-23) Guadana Espectral (TipoArma = "Guadana"): siega, reves y tajo desde arriba; la variante 4 es la lanza
-- magica (tecla G). Las demas maquinas la reproducen con AnimGuadana (Vector2 seq, variante).
AnimacionCombate.DURACION_GUADANAZO = 0.8
AnimacionCombate.FRACCION_IMPACTO_GUADANA = 0.5
AnimacionCombate.NUM_VARIANTES_GUADANA = 3
AnimacionCombate.VARIANTE_LANZA_GUADANA = 4

local SONIDO_TAJO = "rbxasset://sounds/swordslash.wav"
local SONIDO_BLOQUEO = "rbxassetid://9119072660" -- "Shield Clang As Hit Metal Sword" (ProSoundEffects)
local SONIDO_GOLPE_SECO = "rbxassetid://9118612665" -- "Rock Impact 7" (grave = golpe seco contra el suelo)

--------------------------------------------------------------------------------
-- Poses de la espada
--------------------------------------------------------------------------------

-- Brazo derecho: th elevacion del hombro (+ sube al frente), ph barrido horizontal (+ hacia la izquierda),
--   ze giro del brazo, co flexion del codo, mu flexion de la muneca (+ inclina la hoja al frente).
-- Cuerpo: yaw/pit giro e inclinacion de la cintura, cab cabeza, izq brazo izquierdo (contrapeso),
--   flex flexion de piernas (0..1, baja el cuerpo), paso zancada (+ adelanta el cuerpo y la pierna
--   derecha), giro rotacion de cadera (Raiz).
-- (2026-12-07) Brazo izquierdo completo para el arco: iph barrido horizontal del hombro izquierdo (+ hacia el
--   centro del cuerpo), ico flexion del codo izquierdo. Solo se aplican con el arco (las demas armas no lo tocan).
type Pose = {
	th: number,
	ph: number,
	ze: number,
	co: number,
	mu: number,
	yaw: number,
	pit: number,
	cab: number,
	izq: number,
	flex: number,
	paso: number,
	giro: number,
	iph: number,
	ico: number,
	my: number, -- giro lateral de la muneca (solo la guadana)
	ro: number, -- giro de la muneca sobre el asta (solo la guadana)
}

local CAMPOS = { "th", "ph", "ze", "co", "mu", "yaw", "pit", "cab", "izq", "flex", "paso", "giro", "iph", "ico", "my", "ro" }

local function pose(valores: { [string]: number }): Pose
	local p: any = {}
	for _, k in ipairs(CAMPOS) do
		p[k] = valores[k] or 0
	end
	return p :: Pose
end

local REPOSO = pose({})

-- Cada variante: reposo -> preparacion -> tajo -> remate (y vuelta a reposo)
local VARIANTES: { { Pose } } = {
	{ -- 1. Tajo diagonal: espada atras por encima del hombro derecho, cae hacia abajo-izquierda
		REPOSO,
		pose({ th = 1.6, ph = -0.85, ze = -0.3, co = 1.0, mu = 0.45, yaw = -0.6, pit = -0.12, cab = 0.1, izq = 0.35, flex = 0.35, giro = -0.25 }),
		pose({ th = -0.7, ph = 1.0, ze = 0.2, co = -0.25, mu = -0.5, yaw = 0.65, pit = 0.2, cab = -0.12, izq = -0.4, flex = 0.85, paso = 0.9, giro = 0.3 }),
		pose({ th = -0.9, ph = 1.15, ze = 0.22, co = -0.3, mu = -0.55, yaw = 0.72, pit = 0.24, cab = -0.14, izq = -0.45, flex = 0.95, paso = 1.0, giro = 0.34 }),
	},
	{ -- 2. Reves horizontal: carga sobre el lado izquierdo y barre hacia la derecha
		REPOSO,
		pose({ th = 0.45, ph = 1.3, ze = 0.45, co = 0.8, mu = 0.35, yaw = 0.65, cab = 0, izq = -0.3, flex = 0.45, paso = 0.15, giro = 0.32 }),
		pose({ th = 0.15, ph = -1.2, ze = -0.25, co = -0.1, mu = -0.35, yaw = -0.65, pit = 0.08, cab = -0.05, izq = 0.45, flex = 0.75, paso = 0.7, giro = -0.34 }),
		pose({ th = 0.05, ph = -1.4, ze = -0.3, co = -0.15, mu = -0.4, yaw = -0.75, pit = 0.1, cab = -0.06, izq = 0.5, flex = 0.8, paso = 0.8, giro = -0.4 }),
	},
	{ -- 3. Golpe vertical: espada por encima de la cabeza, se agacha y descarga al frente
		REPOSO,
		pose({ th = 1.5, ph = 0.05, co = 1.0, mu = 0.6, yaw = 0.05, pit = -0.22, cab = 0.14, izq = 0.55, flex = 0.2 }),
		pose({ th = -0.85, ph = 0.12, co = -0.3, mu = -0.6, yaw = 0.05, pit = 0.34, cab = -0.18, izq = -0.25, flex = 1.0, paso = 0.6, giro = 0.05 }),
		pose({ th = -1.0, ph = 0.15, co = -0.35, mu = -0.65, yaw = 0.06, pit = 0.38, cab = -0.2, izq = -0.3, flex = 1.1, paso = 0.7, giro = 0.06 }),
	},
	{ -- 4. Estocada: recoge la espada junto a la cadera y la lanza recta al frente con una zancada
		REPOSO,
		pose({ th = -0.25, ph = -0.45, co = 1.15, mu = 1.3, yaw = -0.55, pit = -0.05, izq = 0.4, flex = 0.4, paso = -0.25, giro = -0.3 }),
		pose({ th = 0.15, ph = 0.18, co = -0.35, mu = 1.45, yaw = 0.25, pit = 0.18, cab = -0.05, izq = -0.5, flex = 0.9, paso = 1.3, giro = 0.12 }),
		pose({ th = 0.2, ph = 0.2, co = -0.4, mu = 1.5, yaw = 0.28, pit = 0.2, cab = -0.06, izq = -0.55, flex = 1.0, paso = 1.4, giro = 0.14 }),
	},
}

-- Mazazos: reposo -> carga lenta -> descarga -> remate (y vuelta a reposo). Mas amplios que los tajos: el brazo
-- sube por encima y detras de la cabeza, el torso se arquea hacia atras y en la descarga todo el cuerpo cae
-- sobre el golpe (flexion y zancada mayores).
local VARIANTES_MAZA: { { Pose } } = {
	{ -- 1. Mazazo vertical: maza en alto tras la cabeza, la descarga de arriba abajo contra el suelo
		REPOSO,
		-- (2026-12-04, noche) Codo mas contenido: 0.85 rad en la carga (antes 1.45) y algo doblado en la descarga
		-- (antes se hiperextendia a -0.14); el hombro sube un poco mas para mantener la maza tras la cabeza.
		pose({ th = 2.65, ph = -0.12, ze = -0.1, co = 0.85, mu = 0.75, yaw = -0.22, pit = -0.34, cab = 0.2, izq = 0.95, flex = 0.3, paso = -0.25, giro = -0.12 }),
		pose({ th = -0.25, ph = 0.08, ze = 0.04, co = 0.12, mu = -0.75, yaw = 0.14, pit = 0.52, cab = -0.26, izq = -0.4, flex = 1.25, paso = 1.0, giro = 0.1 }),
		pose({ th = -0.38, ph = 0.1, ze = 0.05, co = 0.1, mu = -0.85, yaw = 0.16, pit = 0.56, cab = -0.28, izq = -0.45, flex = 1.35, paso = 1.1, giro = 0.12 }),
	},
	{ -- 2. Barrido pesado: carga sobre el hombro derecho girando la cadera y barre de derecha a izquierda
		REPOSO,
		pose({ th = 1.3, ph = -1.45, ze = -0.5, co = 0.75, mu = 0.6, yaw = -0.95, pit = -0.12, cab = 0.12, izq = 0.6, flex = 0.45, paso = -0.15, giro = -0.55 }),
		pose({ th = 0.4, ph = 1.2, ze = 0.3, co = 0.12, mu = -0.55, yaw = 0.85, pit = 0.2, cab = -0.1, izq = -0.55, flex = 0.95, paso = 0.8, giro = 0.5 }),
		pose({ th = 0.25, ph = 1.42, ze = 0.35, co = 0.1, mu = -0.6, yaw = 0.95, pit = 0.24, cab = -0.12, izq = -0.6, flex = 1.0, paso = 0.9, giro = 0.56 }),
	},
}
-- Fases del mazazo (fraccion de DURACION_MAZAZO): carga larga, descarga corta, remate y recuperacion
local FASES_MAZA = { preparacion = 0.5, golpe = 0.6, remate = 0.78 }

-- (2026-12-09) Hachazos con el Hacha Vikinga: el filo (-Z del Handle) va por delante en la descarga.
local VARIANTES_HACHA: { { Pose } } = {
	{ -- 1. Hachazo vertical: hacha alzada tras la cabeza, descarga de arriba abajo con todo el cuerpo
		REPOSO,
		pose({ th = 2.45, ph = -0.1, ze = -0.08, co = 0.8, mu = 0.6, yaw = -0.2, pit = -0.28, cab = 0.16, izq = 0.8, flex = 0.25, paso = -0.2, giro = -0.1 }),
		pose({ th = -0.2, ph = 0.1, ze = 0.04, co = 0.15, mu = -0.6, yaw = 0.16, pit = 0.42, cab = -0.2, izq = -0.35, flex = 1.0, paso = 0.9, giro = 0.1 }),
		pose({ th = -0.32, ph = 0.12, ze = 0.05, co = 0.12, mu = -0.7, yaw = 0.18, pit = 0.46, cab = -0.22, izq = -0.4, flex = 1.08, paso = 0.95, giro = 0.12 }),
	},
	{ -- 2. Hachazo diagonal: carga sobre el hombro derecho y corta hacia abajo a la izquierda
		REPOSO,
		pose({ th = 1.9, ph = -0.95, ze = -0.35, co = 0.9, mu = 0.5, yaw = -0.7, pit = -0.15, cab = 0.1, izq = 0.5, flex = 0.35, paso = -0.1, giro = -0.35 }),
		pose({ th = -0.45, ph = 0.95, ze = 0.2, co = 0.05, mu = -0.55, yaw = 0.7, pit = 0.25, cab = -0.12, izq = -0.45, flex = 0.9, paso = 0.85, giro = 0.35 }),
		pose({ th = -0.6, ph = 1.1, ze = 0.22, co = 0.05, mu = -0.6, yaw = 0.78, pit = 0.28, cab = -0.14, izq = -0.5, flex = 0.95, paso = 0.95, giro = 0.38 }),
	},
}
-- Carga media, descarga rapida hasta el impacto, remate corto y recuperacion
local FASES_HACHA = { preparacion = 0.42, golpe = AnimacionCombate.FRACCION_IMPACTO_HACHA, remate = 0.72 }

-- (2026-12-23) Guadana Espectral. mu / my / ro (muneca) estan calculados para que el asta y la hoja apunten hacia donde
-- va el golpe; iph / ico adelantan el brazo izquierdo
local VARIANTES_GUADANA: { { Pose } } = {
	{ -- 1. Siega: carga a la derecha con el cuerpo girado y barre a ras de cintura hacia la izquierda
		REPOSO,
		pose({ th = 0.35, ph = -1.35, ze = -0.2, co = 0.55, mu = -2.27, my = -0.13, ro = -1.37, yaw = -0.95, pit = -0.05, cab = 0.08, izq = 0.9, iph = 1, ico = 0.7, flex = 0.5, paso = -0.2, giro = -0.6 }),
		pose({ th = 0.1, ph = 0.75, ze = 0.1, co = 0.1, mu = -2.24, my = -0.93, ro = -2.02, yaw = 0.6, pit = 0.18, cab = -0.08, izq = 0.7, iph = 0.35, ico = 0.5, flex = 0.95, paso = 0.9, giro = 0.4 }),
		pose({ th = 0.05, ph = 1.2, ze = 0.15, co = 0.15, mu = -2.07, my = -0.72, ro = -1.96, yaw = 0.95, pit = 0.2, cab = -0.1, izq = 0.6, iph = 0.2, ico = 0.5, flex = 1, paso = 1, giro = 0.6 }),
	},
	{ -- 2. Reves: la hoja vuelve de izquierda a derecha, mas alta
		REPOSO,
		pose({ th = 0.4, ph = 1.3, ze = 0.2, co = 0.7, mu = -2.46, my = -0.36, ro = 1.55, yaw = 0.95, cab = -0.05, izq = 0.7, iph = 0.3, ico = 0.6, flex = 0.45, paso = 0.1, giro = 0.55 }),
		pose({ th = 0.3, ph = -0.6, ze = -0.1, co = 0.1, mu = -2.04, my = 0.62, ro = 1.72, yaw = -0.55, pit = 0.12, cab = 0.05, izq = 0.9, iph = 0.9, ico = 0.4, flex = 0.85, paso = 0.8, giro = -0.35 }),
		pose({ th = 0.3, ph = -1.15, ze = -0.2, co = 0.1, mu = -1.98, my = 0.44, ro = 1.83, yaw = -0.9, pit = 0.14, cab = 0.06, izq = 0.95, iph = 1, ico = 0.4, flex = 0.9, paso = 0.9, giro = -0.55 }),
	},
	{ -- 3. Tajo desde arriba: la alza sobre la cabeza y clava la punta delante
		REPOSO,
		pose({ th = 1.9, ph = 0.05, co = 0.7, mu = -1.62, my = -0.07, ro = 0.05, yaw = -0.15, pit = -0.32, cab = 0.18, izq = 2, iph = 0.5, ico = 0.7, flex = 0.2, paso = -0.25, giro = -0.1 }),
		pose({ th = 0.05, ph = 0.2, co = 0.1, mu = -1.96, my = -0.32, ro = -0.04, yaw = 0.1, pit = 0.45, cab = -0.22, izq = 0.45, iph = 0.55, ico = 0.3, flex = 1.15, paso = 1, giro = 0.1 }),
		pose({ th = -0.15, ph = 0.22, co = 0.1, mu = -2.12, my = -0.32, ro = -0.18, yaw = 0.12, pit = 0.52, cab = -0.24, izq = 0.35, iph = 0.55, ico = 0.3, flex = 1.25, paso = 1.1, giro = 0.12 }),
	},
	{ -- 4. Lanza espectral: recoge la guadana al costado y la proyecta al frente con un paso
		REPOSO,
		pose({ th = 1.1, ph = -0.9, ze = -0.2, co = 1, mu = -2.19, my = -0.7, ro = -1.38, yaw = -0.85, pit = -0.18, cab = 0.12, izq = 1.5, iph = 0.2, ico = 0.1, flex = 0.4, paso = -0.3, giro = -0.45 }),
		pose({ th = 0.3, ph = 0.35, mu = -1.63, my = -0.8, ro = 0.2, yaw = 0.5, pit = 0.24, cab = -0.08, izq = -0.5, flex = 0.8, paso = 1.1, giro = 0.3 }),
		pose({ th = 0.22, ph = 0.45, mu = -1.86, my = -0.98, ro = -0.03, yaw = 0.58, pit = 0.26, cab = -0.1, izq = -0.6, flex = 0.85, paso = 1.2, giro = 0.34 }),
	},
}
local FASES_GUADANA = { preparacion = 0.36, golpe = AnimacionCombate.FRACCION_IMPACTO_GUADANA, remate = 0.7 }

-- Invocacion con el baculo: reposo -> alza el baculo por encima de la cabeza con el cristal al cielo (cuerpo
-- arqueado atras, mirada arriba, mano izquierda abierta hacia arriba) -> lo baja de golpe apuntando con el cristal
-- al objetivo con una zancada -> sostiene la pose mientras cae el rayo (y vuelta a reposo).
local VARIANTES_BACULO: { { Pose } } = {
	{
		REPOSO,
		pose({ th = 1.75, ph = 0.08, ze = 0, co = 0.12, mu = -0.35, yaw = -0.08, pit = -0.28, cab = 0.3, izq = 1.05, flex = 0.15, paso = -0.15, giro = -0.05 }),
		pose({ th = 0.35, ph = 0.16, ze = 0.04, co = -0.12, mu = 1.15, yaw = 0.22, pit = 0.24, cab = -0.1, izq = -0.45, flex = 0.6, paso = 0.6, giro = 0.12 }),
		pose({ th = 0.4, ph = 0.18, ze = 0.04, co = -0.1, mu = 1.05, yaw = 0.2, pit = 0.2, cab = -0.08, izq = -0.4, flex = 0.5, paso = 0.55, giro = 0.1 }),
	},
}
-- Subida lenta (carga), bajada rapida hasta el rayo y pose sostenida un momento
local FASES_BACULO = { preparacion = 0.38, golpe = AnimacionCombate.FRACCION_LANZAMIENTO, remate = 0.78 }

-- Disparo con arco: reposo -> apuntado lateral (cuerpo de perfil, brazo izquierdo extendido al frente con el arco y
-- la mano derecha en la cuerda) -> tensado (el codo derecho se cierra y la mano llega a la mejilla, el pecho se
-- abre) -> suelta (la mano derecha sale despedida atras, el arco retrocede y el cuerpo acompana) y vuelta a reposo.
-- Con el arco los campos se aplican SIN la atenuacion de giro de las otras armas (aplicarArco):
--   yaw / giro: giro de cintura / cadera (negativo = el pecho gira a la derecha y el hombro izquierdo apunta al blanco)
--   izq: elevacion al frente del brazo izquierdo; iph: barrido hacia fuera (+ = a la izquierda) para que, con el
--        pecho girado, el brazo del arco apunte al blanco; ico: codo izquierdo casi recto
--   ze: abduccion del brazo derecho (+ = hacia fuera, horizontal ~1.5); ph: barrido (+ = al frente, - = atras);
--   co: codo derecho (el antebrazo se pliega en horizontal hacia la cara); mu: muneca derecha
--   cab: cabeceo del cuello (la cabeza compensa el giro entero y mira al blanco)
-- (2026-12-10) Estas poses describen el arquero clasico (arco en la izquierda); aplicarArco las aplica EN ESPEJO
-- porque el arco del jugador va en la mano derecha.
local VARIANTES_ARCO: { { Pose } } = {
	{
		REPOSO,
		-- apuntado: arco al frente, la mano derecha engancha la cuerda delante del pecho
		pose({ ze = 1.35, ph = 1.7, co = 0.95, mu = 0.1, yaw = -0.72, giro = -0.38, pit = -0.03, cab = 0.04, izq = 1.6, iph = 1.1, ico = 0.14, flex = 0.3, paso = -0.18 }),
		-- tensado: codo derecho atras y alto, mano en la mejilla, pecho abierto
		pose({ ze = 1.68, ph = -0.62, co = 2.6, mu = 0.3, yaw = -0.8, giro = -0.42, pit = -0.06, cab = 0.06, izq = 1.62, iph = 1.22, ico = 0.04, flex = 0.38, paso = -0.22 }),
		-- suelta: la mano sale despedida atras, el arco retrocede y baja un poco
		pose({ ze = 1.52, ph = -1.05, co = 1.25, mu = -0.35, yaw = -0.86, giro = -0.42, pit = -0.1, cab = 0.02, izq = 1.48, iph = 1.12, ico = 0.22, flex = 0.36, paso = -0.28 }),
	},
}
-- (2026-12-10) Anclaje: tensado completo sostenido antes de soltar (la mano termina de llegar a la mejilla, el codo
-- se alinea con la flecha y el brazo del arco queda bloqueado y recto). Asi la suelta se lee como tal.
local ANCLAJE_ARCO = pose({ ze = 1.72, ph = -0.7, co = 2.68, mu = 0.32, yaw = -0.82, giro = -0.42, pit = -0.06, cab = 0.06, izq = 1.63, iph = 1.23, ico = 0.0, flex = 0.4, paso = -0.22 })
-- Curva del disparo (fracciones de DURACION_DISPARO_ARCO): alzar y apuntar -> tensar -> anclaje sostenido -> SUELTA
-- (FRACCION_SUELTA, la flecha del servidor sale en ese mismo instante: SistemaCombate.RETRASO_FLECHA) -> retroceso
-- rapido -> se sostiene el remate -> vuelta al reposo.
local T_ARCO = {
	apuntado = 0.24,
	tensado = 0.54,
	suelta = AnimacionCombate.FRACCION_SUELTA,
	retroceso = 0.79,
	remate = 0.87,
}
-- Sonidos: crujido al empezar a tensar (preparacion) y chasquido en la suelta (golpe)
local FASES_ARCO = { preparacion = T_ARCO.apuntado, golpe = T_ARCO.suelta, remate = T_ARCO.remate }

-- Carga del cristal (local a cada cliente): mientras el baculo sube, el cristal brilla cada vez mas y atrae
-- chispas moradas; al bajar suelta un destello. Se busca la PuntaMagia de la Tool que lleva en la mano.
local function cargaCristal(personaje: Model)
	local tool = personaje:FindFirstChildOfClass("Tool")
	local punta = tool and tool:FindFirstChild("PuntaMagia", true)
	if not punta or not punta:IsA("Attachment") then
		return
	end
	local carga = AnimacionCombate.DURACION_LANZAMIENTO * AnimacionCombate.FRACCION_LANZAMIENTO
	local luz = Instance.new("PointLight")
	luz.Name = "CargaRayo"
	luz.Color = Color3.fromRGB(196, 120, 255)
	luz.Brightness = 0.5
	luz.Range = 6
	luz.Shadows = false
	luz.Parent = punta
	local chispas = Instance.new("ParticleEmitter")
	chispas.Name = "CargaRayo"
	chispas.Rate = 55
	chispas.Lifetime = NumberRange.new(0.2, 0.35)
	-- Chisporroteo alrededor del cristal (en un Attachment el emisor sale de un punto)
	chispas.SpreadAngle = Vector2.new(180, 180)
	chispas.Speed = NumberRange.new(1, 3.5)
	chispas.Drag = 3
	chispas.LightEmission = 1
	chispas.LightInfluence = 0
	chispas.Color = ColorSequence.new(Color3.fromRGB(250, 230, 255), Color3.fromRGB(176, 92, 255))
	chispas.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(1, 0.16) })
	chispas.Transparency = NumberSequence.new(0.1, 0.6)
	chispas.LockedToPart = true
	chispas.Parent = punta
	TweenService:Create(luz, TweenInfo.new(carga, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Brightness = 6, Range = 14 }):Play()
	task.delay(carga, function()
		chispas.Enabled = false -- (sin rafaga al soltar: el pulso del cristal lo dibuja ReaccionesCombate)
		TweenService:Create(luz, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0, Range = 4 }):Play()
		task.delay(0.4, function()
			luz:Destroy()
			chispas:Destroy()
		end)
	end)
end

-- Atenuacion del giro de cintura y cadera de los tajos
local GIRO_CINTURA = 0.55
local GIRO_CADERA = 0.4

-- Guardia del escudo (R15): angulos del hombro y del codo izquierdos con la guardia completa
local POSE_GUARDIA = { elevacion = 0.45, barrido = -0.75, codo = 0.85 }
-- Posicion del asa (AsaMano) respecto a la raiz del escudo: ModelosEquipo la pone en (0, -0.12, 0.36)
-- sin escalar y construirEscudo usa escala 0.85
local ASA_ESCUDO = Vector3.new(0, -0.12, 0.36) * 0.85
-- (2026-12-04, noche) A caballo (atributo Montado del Player) el brazo del escudo ya va adelantado por la pose
-- de jinete: la guardia se suma a medias, sin flexionar piernas, y el escudo baja (en el eje vertical del
-- torso) para que no suba por encima del hombro ni atraviese el pecho.
local BAJADA_ESCUDO_MONTADO = Vector3.new(-0.25, -0.45, 0) -- en ejes del torso: hacia fuera (izq) y abajo
local FACTOR_GUARDIA_MONTADO = 0.85

-- Llevar el escudo a pie (sin guardia): brazo izquierdo 10 grados abierto y 6 adelantado, codo a 18 grados,
-- y se anula el 90 % del balanceo del Animator (sigue un poco el paso, sin aletear: con el 75 % el antebrazo
-- aun oscilaba ~30 grados al caminar).
local LLEVAR_HOMBRO = CFrame.Angles(0, 0, math.rad(-10)) * CFrame.Angles(math.rad(6), 0, 0)
local LLEVAR_CODO = CFrame.Angles(math.rad(18), 0, 0)
local LLEVAR_ANULAR = 0.9

local Players = game:GetService("Players")
local function vaMontado(personaje: Model): boolean
	local jugador = Players:GetPlayerFromCharacter(personaje)
	return jugador ~= nil and jugador:GetAttribute("Montado") == true
end

-- Muelles de la guardia (frecuencia en rad/s, amortiguacion relativa: 1 = critica, sin rebote).
-- Antes un solo muelle rigido (k = 320) subia el escudo en ~0.1 s con rebote y lo dejaba caer igual de
-- golpe (y a pocos FPS divergia). Ahora el escudo llega al 90 % de la guardia en ~0.28 s con un rebote
-- de <1 %, baja sin rebote en ~0.4 s y el codo va un poco por detras del hombro, para que el brazo
-- "lleve" el escudo en vez de teletransportarlo.
local MUELLE_SUBIR = { frecuencia = 17, amortiguacion = 0.82 }
local MUELLE_BAJAR = { frecuencia = 12, amortiguacion = 1.0 }
local RETRASO_CODO = 0.85 -- frecuencia del codo relativa a la del hombro al alzar
-- Retroceso al absorber un golpe: menos impulso y mas amortiguado (antes 11 y k = 190 / c = 17)
local IMPULSO_RETROCESO = 7
local MUELLE_RETROCESO = { frecuencia = 12, amortiguacion = 0.72 }
local MANTENER_TRAS_BLOQUEO = 0.42 -- s que se sostiene la guardia para que se lea el retroceso

-- Fases (fraccion de DURACION_TAJO)
local FIN_PREPARACION = 0.28
local FIN_TAJO = 0.52
local FIN_REMATE = 0.68

local function suave(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function salida(t: number): number
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) ^ 3
end

local function entrada(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * t
end

local function mezclar(a: Pose, b: Pose, t: number): Pose
	local r: any = {}
	for _, k in ipairs(CAMPOS) do
		local va = (a :: any)[k]
		r[k] = va + ((b :: any)[k] - va) * t
	end
	return r :: Pose
end

local FASES_ESPADA = { preparacion = FIN_PREPARACION, golpe = FIN_TAJO, remate = FIN_REMATE }
type Fases = { preparacion: number, golpe: number, remate: number }

local function poseEn(variante: { Pose }, u: number, fases: Fases?): Pose
	local f = fases or FASES_ESPADA
	local fp, fg, fr = f.preparacion, f.golpe, f.remate
	if u < fp then
		return mezclar(variante[1], variante[2], salida(u / fp))
	elseif u < fg then
		return mezclar(variante[2], variante[3], entrada((u - fp) / (fg - fp)))
	elseif u < fr then
		return mezclar(variante[3], variante[4], salida((u - fg) / (fr - fg)))
	end
	return mezclar(variante[4], variante[1], suave((u - fr) / (1 - fr)))
end

-- (2026-12-10) Pose del arco en el progreso u (ver T_ARCO): 6 tramos en vez de los 4 genericos de poseEn
local function poseArco(u: number): Pose
	local v = VARIANTES_ARCO[1]
	local t = T_ARCO
	if u < t.apuntado then
		return mezclar(v[1], v[2], salida(u / t.apuntado))
	elseif u < t.tensado then
		return mezclar(v[2], v[3], suave((u - t.apuntado) / (t.tensado - t.apuntado)))
	elseif u < t.suelta then
		return mezclar(v[3], ANCLAJE_ARCO, suave((u - t.tensado) / (t.suelta - t.tensado)))
	elseif u < t.retroceso then
		return mezclar(ANCLAJE_ARCO, v[4], salida((u - t.suelta) / (t.retroceso - t.suelta)))
	elseif u < t.remate then
		return v[4]
	end
	return mezclar(v[4], v[1], suave((u - t.remate) / (1 - t.remate)))
end

-- Peso 0..1 de la pose del arco (entra al apuntar y sale al volver al reposo): con el se anula el balanceo del
-- Animator en los brazos (y a caballo se domina la pose de jinete), sin saltos al empezar ni al acabar.
local function pesoArco(u: number): number
	if u < T_ARCO.apuntado then
		return salida(u / T_ARCO.apuntado)
	elseif u < T_ARCO.remate then
		return 1
	end
	return 1 - suave((u - T_ARCO.remate) / (1 - T_ARCO.remate))
end

-- La cuerda va a la mano que tensa (izquierda; ver aplicarArco) desde que la engancha hasta la suelta (y lleva la flecha encocada)
local function cuerdaTensaEn(u: number): boolean
	return u >= T_ARCO.apuntado * 0.7 and u < T_ARCO.suelta
end

--------------------------------------------------------------------------------
-- Estado por personaje
--------------------------------------------------------------------------------

-- (2026-12-10) Piezas del arco que se tocan al tensar (las crea ModelosEquipo.aplicarArcoEsqueleto)
type PartesCuerda = {
	cuerda: BasePart,
	sup: Beam,
	inf: Beam,
	centro: Attachment,
	salida: Attachment?,
}

type Estado = {
	personaje: Model,
	-- espada / maza (el mismo canal "espada": no se puede dar un tajo y un mazazo a la vez)
	arma: string, -- "espada" | "maza" | "baculo" | "arco"
	tajoInicio: number?,
	tajoVariante: number,
	congelado: number?, -- previsualizacion: fija el progreso del tajo (0..1)
	sonidoPendiente: boolean,
	impactoPendiente: boolean, -- maza: golpe seco aun no reproducido
	propio: boolean, -- maza del jugador local: sacude su camara en el impacto
	sacudidaHasta: number,
	sacudidaFuerza: number,
	espadaActiva: boolean,
	estela: Trail?,
	-- (2026-12-10) arco: cuerda tensada hasta la mano y flecha encocada (solo en este cliente)
	cuerdaTensa: boolean,
	arcoPartes: PartesCuerda?,
	flechaLocal: Model?,
	-- escudo
	guardiaObjetivo: boolean,
	mantenerHasta: number, -- tras un bloqueo la guardia se sostiene un instante para que se vea el retroceso
	guardia: number,
	velGuardia: number,
	guardiaCodo: number,
	velCodo: number,
	retroceso: number,
	velRetroceso: number,
	escudoActivo: boolean,
	escudoPortado: boolean, -- pose de llevar el escudo a pie aplicada
	modeloEscudo: Model?,
	chispas: ParticleEmitter?,
}

local estados: { [Model]: Estado } = {}

local function obtenerEstado(personaje: Model): Estado
	local e = estados[personaje]
	if e then
		return e
	end
	local nuevo: Estado = {
		personaje = personaje,
		arma = "espada",
		tajoInicio = nil,
		tajoVariante = 1,
		congelado = nil,
		sonidoPendiente = false,
		impactoPendiente = false,
		propio = false,
		sacudidaHasta = 0,
		sacudidaFuerza = 0,
		espadaActiva = false,
		estela = nil,
		cuerdaTensa = false,
		arcoPartes = nil,
		flechaLocal = nil,
		guardiaObjetivo = false,
		mantenerHasta = 0,
		guardia = 0,
		velGuardia = 0,
		guardiaCodo = 0,
		velCodo = 0,
		retroceso = 0,
		velRetroceso = 0,
		escudoActivo = false,
		escudoPortado = false,
		modeloEscudo = nil,
		chispas = nil,
	}
	estados[personaje] = nuevo
	return nuevo
end

local function raizDe(personaje: Model): BasePart?
	local r = personaje:FindFirstChild("HumanoidRootPart")
	if r and r:IsA("BasePart") then
		return r
	end
	return nil
end

local function reproducirSonido(personaje: Model, id: string, volumen: number, tono: number)
	local raiz = raizDe(personaje)
	if not raiz then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volumen
	s.PlaybackSpeed = tono
	s.RollOffMaxDistance = 80
	s.Parent = raiz
	s:Play()
	task.delay(2, function()
		s:Destroy()
	end)
end

local function piezasEscudo(personaje: Model): (Model?, BasePart?, Motor6D?)
	local m = personaje:FindFirstChild("EscudoEquipado")
	if not m or not m:IsA("Model") then
		return nil, nil, nil
	end
	local raiz = m.PrimaryPart
	local joint = if raiz then raiz:FindFirstChild("AgarreEscudo") else nil
	if raiz and joint and joint:IsA("Motor6D") then
		return m, raiz, joint
	end
	return m, nil, nil
end

local function obtenerChispas(e: Estado, raiz: BasePart): ParticleEmitter
	local actual = e.chispas
	if actual and actual.Parent == raiz then
		return actual
	end
	local nuevo = Instance.new("ParticleEmitter")
	nuevo.Name = "ChispasBloqueo"
	nuevo.Rate = 0
	nuevo.Lifetime = NumberRange.new(0.22, 0.4)
	nuevo.Speed = NumberRange.new(10, 20)
	nuevo.SpreadAngle = Vector2.new(180, 180)
	nuevo.Acceleration = Vector3.new(0, -26, 0)
	nuevo.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.28), NumberSequenceKeypoint.new(1, 0) })
	nuevo.Color = ColorSequence.new(Color3.fromRGB(255, 236, 150), Color3.fromRGB(255, 150, 60))
	nuevo.LightEmission = 1
	nuevo.Transparency = NumberSequence.new(0, 1)
	nuevo.Parent = raiz
	e.chispas = nuevo
	return nuevo
end

-- Busca (y recuerda) la estela de la espada que lleva el personaje en la mano.
local function estelaDe(e: Estado): Trail?
	local actual = e.estela
	if actual and actual:IsDescendantOf(e.personaje) then
		return actual
	end
	e.estela = nil
	local tool = e.personaje:FindFirstChildOfClass("Tool")
	local t = tool
		and (tool:FindFirstChild("EstelaEspada", true) or tool:FindFirstChild("EstelaMaza", true) or tool:FindFirstChild("EstelaHacha", true) or tool:FindFirstChild("EstelaGuadana", true))
	if t and t:IsA("Trail") then
		e.estela = t
		return t
	end
	return nil
end

local function fijarEstela(e: Estado, activa: boolean)
	local t = estelaDe(e)
	if t and t.Enabled ~= activa then
		t.Enabled = activa
	end
end

--------------------------------------------------------------------------------
-- (2026-12-10) Arco: cuerda tensada y flecha encocada (locales a cada cliente, como las poses)
--------------------------------------------------------------------------------
-- Mientras se tensa, la Cuerda recta del arco se oculta y sus dos Beams "CuerdaTensa" van de cada culatin a la
-- mano que tensa (la IZQUIERDA desde 2026-12-10, LeftGripAttachment): la cuerda se ve formar una V que sigue a la mano hasta la mejilla. Una flecha
-- local va de la mano al reposaflechas (PuntoFlecha). En la suelta la flecha desaparece (la real la lanza el
-- servidor en ese mismo instante, desde el arco) y la cuerda vuelve a su sitio con una vibracion corta.

local COLOR_ASTIL = Color3.fromRGB(160, 116, 70) -- mismos colores que la flecha del servidor (crearFlechaJugador)
local COLOR_PUNTA = Color3.fromRGB(70, 70, 76)
local LARGO_FLECHA = 2.3

local posCentroCuerda: { [Attachment]: Vector3 } = setmetatable({}, { __mode = "k" }) :: any

local function partesCuerdaDe(personaje: Model): PartesCuerda?
	local tool = personaje:FindFirstChildOfClass("Tool")
	local visual = tool and tool:FindFirstChild("VisualArco")
	local raiz = visual and visual:FindFirstChild("EmpunaduraArco")
	local cuerda = visual and visual:FindFirstChild("Cuerda")
	if not raiz or not cuerda or not cuerda:IsA("BasePart") then
		return nil
	end
	local sup = raiz:FindFirstChild("CuerdaTensaSup")
	local inf = raiz:FindFirstChild("CuerdaTensaInf")
	local centro = raiz:FindFirstChild("CuerdaCentro")
	local salidaFlecha = raiz:FindFirstChild("PuntoFlecha")
	if not (sup and sup:IsA("Beam") and inf and inf:IsA("Beam") and centro and centro:IsA("Attachment")) then
		return nil
	end
	if not posCentroCuerda[centro] then
		posCentroCuerda[centro] = centro.Position
	end
	return {
		cuerda = cuerda,
		sup = sup,
		inf = inf,
		centro = centro,
		salida = if salidaFlecha and salidaFlecha:IsA("Attachment") then salidaFlecha else nil,
	}
end

-- Punto de la mano IZQUIERDA que tira de la cuerda (2026-12-10: el arco va en la derecha)
local function manoCuerda(personaje: Model): Attachment?
	for _, nombre in ipairs({ "LeftHand", "Left Arm" }) do
		local mano = personaje:FindFirstChild(nombre)
		local att = mano and mano:FindFirstChild("LeftGripAttachment")
		if att and att:IsA("Attachment") then
			return att
		end
	end
	return nil
end

local function crearFlechaLocal(): Model
	local modelo = Instance.new("Model")
	modelo.Name = "FlechaEncocada"
	local function parte(nombre: string, tam: Vector3, color: Color3, mat: Enum.Material): BasePart
		local p = Instance.new("Part")
		p.Name = nombre
		p.Size = tam
		p.Color = color
		p.Material = mat
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = modelo
		return p
	end
	local astil = parte("Astil", Vector3.new(0.07, 0.07, LARGO_FLECHA), COLOR_ASTIL, Enum.Material.Wood)
	parte("Punta", Vector3.new(0.13, 0.13, 0.26), COLOR_PUNTA, Enum.Material.Metal)
	parte("PlumaA", Vector3.new(0.02, 0.2, 0.36), Color3.fromRGB(236, 232, 222), Enum.Material.Fabric)
	parte("PlumaB", Vector3.new(0.2, 0.02, 0.36), Color3.fromRGB(168, 52, 42), Enum.Material.Fabric)
	modelo.PrimaryPart = astil
	modelo.Parent = Workspace.CurrentCamera or Workspace
	return modelo
end

-- Coloca la flecha encocada: cola en la mano, punta hacia el reposaflechas (y un poco mas alla)
local function colocarFlecha(e: Estado)
	local flecha = e.flechaLocal
	local partes = e.arcoPartes
	local mano = manoCuerda(e.personaje)
	if not flecha or not partes or not partes.salida or not mano then
		return
	end
	local desde = mano.WorldPosition
	local hacia = partes.salida.WorldPosition - desde
	if hacia.Magnitude < 0.05 then
		return
	end
	local marco = CFrame.lookAt(desde, desde + hacia)
	local astil = flecha:FindFirstChild("Astil") :: BasePart?
	local punta = flecha:FindFirstChild("Punta") :: BasePart?
	local plumaA = flecha:FindFirstChild("PlumaA") :: BasePart?
	local plumaB = flecha:FindFirstChild("PlumaB") :: BasePart?
	if astil then
		astil.CFrame = marco * CFrame.new(0, 0, -LARGO_FLECHA / 2)
	end
	if punta then
		punta.CFrame = marco * CFrame.new(0, 0, -LARGO_FLECHA - 0.08) * CFrame.Angles(0, 0, math.rad(45))
	end
	if plumaA then
		plumaA.CFrame = marco * CFrame.new(0, 0, -0.26)
	end
	if plumaB then
		plumaB.CFrame = marco * CFrame.new(0, 0, -0.26)
	end
end

-- Tensa (cuerda a la mano + flecha) o suelta (cuerda a su sitio, con vibracion si `vibrar`)
local function tensarCuerda(e: Estado, tensa: boolean, vibrar: boolean?)
	if tensa then
		local partes = partesCuerdaDe(e.personaje)
		local mano = manoCuerda(e.personaje)
		if not partes or not mano then
			return
		end
		e.arcoPartes = partes
		partes.sup.Attachment1 = mano
		partes.inf.Attachment1 = mano
		partes.sup.Enabled = true
		partes.inf.Enabled = true
		partes.cuerda.Transparency = 1 -- cambio local (no se replica)
		if not e.flechaLocal then
			e.flechaLocal = crearFlechaLocal()
		end
		e.cuerdaTensa = true
		colocarFlecha(e)
		return
	end
	e.cuerdaTensa = false
	local flecha = e.flechaLocal
	if flecha then
		flecha:Destroy()
		e.flechaLocal = nil
	end
	local partes = e.arcoPartes
	e.arcoPartes = nil
	if not partes then
		return
	end
	local centro = partes.centro
	local reposo = posCentroCuerda[centro] or centro.Position
	partes.sup.Attachment1 = centro
	partes.inf.Attachment1 = centro
	local function recta()
		if partes.cuerda.Parent then
			partes.cuerda.Transparency = 0
		end
		partes.sup.Enabled = false
		partes.inf.Enabled = false
		centro.Position = reposo
	end
	if not vibrar or not centro.Parent then
		recta()
		return
	end
	-- Vibracion de la cuerda: el centro sale despedido hacia el blanco (+Z del arco) y oscila hasta quedar recto
	centro.Position = reposo + Vector3.new(0, 0, 0.32)
	local tween = TweenService:Create(centro, TweenInfo.new(0.22, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Position = reposo })
	tween.Completed:Once(function()
		if not e.cuerdaTensa or e.arcoPartes == nil or (e.arcoPartes :: PartesCuerda).centro ~= centro then
			recta()
		end
	end)
	tween:Play()
end

-- Onda de choque local delante del escudo (cada cliente crea la suya; no se replica).
local function ondaDeChoque(raizEscudo: BasePart)
	local onda = Instance.new("Part")
	onda.Name = "OndaBloqueo"
	onda.Shape = Enum.PartType.Cylinder
	onda.Anchored = true
	onda.CanCollide = false
	onda.CanQuery = false
	onda.CanTouch = false
	onda.CastShadow = false
	onda.Material = Enum.Material.Neon
	onda.Color = Color3.fromRGB(255, 230, 160)
	onda.Transparency = 0.25
	onda.Size = Vector3.new(0.08, 0.8, 0.8)
	-- El eje del cilindro (X) apunta hacia delante del escudo (-Z de su raiz)
	onda.CFrame = raizEscudo.CFrame * CFrame.new(0, 0, -0.4) * CFrame.Angles(0, math.pi / 2, 0)
	onda.Parent = Workspace.CurrentCamera or Workspace
	local tween = TweenService:Create(onda, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.04, 5, 5),
		Transparency = 1,
	})
	tween:Play()
	tween.Completed:Once(function()
		onda:Destroy()
	end)
end

-- Golpe seco de la maza (local a cada cliente): sonido grave y contundente, polvo y lascas en el suelo bajo la
-- cabeza de la maza y, en el jugador que golpea, sacudida de camara. Solo el mazazo vertical (variante 1)
-- golpea el suelo; el barrido (variante 2) suena seco pero sin polvo.
local function golpeSeco(e: Estado)
	local char = e.personaje
	reproducirSonido(char, SONIDO_GOLPE_SECO, 0.75, 0.62 + 0.06 * math.random())
	reproducirSonido(char, SONIDO_BLOQUEO, 0.22, 0.48)
	if e.propio then
		e.sacudidaHasta = os.clock() + 0.22
		e.sacudidaFuerza = if e.tajoVariante == 1 then 0.32 else 0.18
	end
	if e.tajoVariante ~= 1 then
		return
	end
	local tool = char:FindFirstChildOfClass("Tool")
	local at = tool and tool:FindFirstChild("ImpactoMaza", true)
	if not at or not at:IsA("Attachment") then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	local origen = at.WorldPosition + Vector3.new(0, 1.5, 0)
	local r = Workspace:Raycast(origen, Vector3.new(0, -7, 0), params)
	if not r then
		return
	end
	local soporte = Instance.new("Part")
	soporte.Name = "PolvoMazazo"
	soporte.Anchored = true
	soporte.CanCollide = false
	soporte.CanQuery = false
	soporte.CanTouch = false
	soporte.Transparency = 1
	soporte.Size = Vector3.new(0.2, 0.2, 0.2)
	soporte.CFrame = CFrame.new(r.Position + Vector3.new(0, 0.2, 0))
	soporte.Parent = Workspace.CurrentCamera or Workspace
	local polvo = Instance.new("ParticleEmitter")
	polvo.Rate = 0
	polvo.Texture = "rbxasset://textures/particles/smoke_main.dds"
	polvo.Color = ColorSequence.new(Color3.fromRGB(150, 138, 122), Color3.fromRGB(96, 88, 80))
	polvo.LightInfluence = 0.8
	polvo.Lifetime = NumberRange.new(0.6, 1.1)
	polvo.Speed = NumberRange.new(5, 10)
	polvo.SpreadAngle = Vector2.new(85, 15)
	polvo.Drag = 4
	polvo.Rotation = NumberRange.new(0, 360)
	polvo.RotSpeed = NumberRange.new(-60, 60)
	polvo.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 2.4) })
	polvo.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	polvo.Parent = soporte
	local lascas = Instance.new("ParticleEmitter")
	lascas.Rate = 0
	lascas.Color = ColorSequence.new(Color3.fromRGB(110, 104, 96), Color3.fromRGB(70, 66, 62))
	lascas.Lifetime = NumberRange.new(0.4, 0.7)
	lascas.Speed = NumberRange.new(8, 15)
	lascas.SpreadAngle = Vector2.new(50, 50)
	lascas.Acceleration = Vector3.new(0, -50, 0)
	lascas.Rotation = NumberRange.new(0, 360)
	lascas.RotSpeed = NumberRange.new(-300, 300)
	lascas.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0.06) })
	lascas.Parent = soporte
	polvo:Emit(14)
	lascas:Emit(12)
	task.delay(1.4, function()
		soporte:Destroy()
	end)
end

--------------------------------------------------------------------------------
-- API publica
--------------------------------------------------------------------------------

-- Inicia un tajo de espada (variante 1..NUM_VARIANTES).
function AnimacionCombate.tajo(personaje: Model, variante: number, conSonido: boolean?)
	local e = obtenerEstado(personaje)
	e.arma = "espada"
	e.tajoVariante = math.clamp(math.floor(variante), 1, #VARIANTES)
	e.tajoInicio = os.clock()
	e.congelado = nil
	e.sonidoPendiente = conSonido ~= false
	e.impactoPendiente = false
end

-- Inicia un mazazo con la Maza con pinchos (variante 1..NUM_VARIANTES_MAZA). `propio` = es el jugador local
-- (sacude su camara en el golpe seco).
function AnimacionCombate.mazazo(personaje: Model, variante: number, conSonido: boolean?, propio: boolean?)
	local e = obtenerEstado(personaje)
	e.arma = "maza"
	e.tajoVariante = math.clamp(math.floor(variante), 1, #VARIANTES_MAZA)
	e.tajoInicio = os.clock()
	e.congelado = nil
	e.sonidoPendiente = conSonido ~= false
	e.impactoPendiente = conSonido ~= false
	e.propio = propio == true
end

-- (2026-12-09) Inicia un hachazo con el Hacha Vikinga (variante 1..NUM_VARIANTES_HACHA). `propio` = jugador local
-- (pequena sacudida de camara en el impacto).
function AnimacionCombate.hachazo(personaje: Model, variante: number, conSonido: boolean?, propio: boolean?)
	local e = obtenerEstado(personaje)
	e.arma = "hacha"
	e.tajoVariante = math.clamp(math.floor(variante), 1, #VARIANTES_HACHA)
	e.tajoInicio = os.clock()
	e.congelado = nil
	e.sonidoPendiente = conSonido ~= false
	e.impactoPendiente = conSonido ~= false
	e.propio = propio == true
end

-- (2026-12-23) Golpe con la Guadana Espectral (variante 1..3) o lanza magica (4)
function AnimacionCombate.guadanazo(personaje: Model, variante: number, conSonido: boolean?, propio: boolean?)
	local e = obtenerEstado(personaje)
	e.arma = "guadana"
	e.tajoVariante = math.clamp(math.floor(variante), 1, #VARIANTES_GUADANA)
	e.tajoInicio = os.clock()
	e.congelado = nil
	e.sonidoPendiente = conSonido ~= false
	e.impactoPendiente = conSonido ~= false
	e.propio = propio == true
end

-- Lanza un rayo con el Baculo de Amatista (pose de lanzamiento; el rayo lo dibuja ReaccionesCombate).
function AnimacionCombate.lanzamiento(personaje: Model, propio: boolean?)
	local e = obtenerEstado(personaje)
	e.arma = "baculo"
	e.tajoVariante = 1
	e.tajoInicio = os.clock()
	e.congelado = nil
	e.sonidoPendiente = true
	e.impactoPendiente = false
	e.propio = propio == true
	cargaCristal(personaje)
end

-- Disparo con arco: apuntado, tensado y suelta (TipoArma = "Arco"). `propio` = es el jugador local.
function AnimacionCombate.disparoArco(personaje: Model, propio: boolean?)
	local e = obtenerEstado(personaje)
	e.arma = "arco"
	e.tajoVariante = 1
	e.tajoInicio = os.clock()
	e.congelado = nil
	e.sonidoPendiente = true
	e.impactoPendiente = true -- la suelta (chasquido de la cuerda)
	e.propio = propio == true
end

-- Herramienta de ajuste: congela el tajo `variante` en el progreso `u` (0..1). Con nil lo suelta.
-- `arma` = "maza" para previsualizar los mazazos, "arco" para el disparo con arco.
function AnimacionCombate.previsualizar(personaje: Model, variante: number?, u: number?, arma: string?)
	local e = obtenerEstado(personaje)
	if variante and u then
		e.arma = if arma == "maza" then "maza" elseif arma == "arco" then "arco" elseif arma == "hacha" then "hacha" elseif arma == "guadana" then "guadana" else "espada"
		e.tajoVariante = math.clamp(
			math.floor(variante),
			1,
			if e.arma == "maza" then #VARIANTES_MAZA elseif e.arma == "arco" then 1 elseif e.arma == "hacha" then #VARIANTES_HACHA elseif e.arma == "guadana" then #VARIANTES_GUADANA else #VARIANTES
		)
		e.tajoInicio = os.clock()
		e.congelado = math.clamp(u, 0, 0.999)
		e.sonidoPendiente = false
		e.impactoPendiente = false
	else
		e.congelado = nil
		e.tajoInicio = nil
	end
end

-- Corta el tajo en curso (p. ej. al guardar la espada) sin tocar el escudo.
function AnimacionCombate.detenerTajo(personaje: Model)
	local e = estados[personaje]
	if e then
		e.tajoInicio = nil
		e.congelado = nil
		e.sonidoPendiente = false
		e.impactoPendiente = false
		fijarEstela(e, false)
		tensarCuerda(e, false) -- (2026-12-10) guardar el arco a mitad de tensado: cuerda recta y sin flecha
		e.espadaActiva = false
	end
	AnimacionJugador.limpiarFuente(personaje, "espada")
end

-- Duracion del golpe en curso (tajo o mazazo)
local function duracionDe(e: Estado): number
	if e.arma == "maza" then
		return AnimacionCombate.DURACION_MAZAZO
	elseif e.arma == "baculo" then
		return AnimacionCombate.DURACION_LANZAMIENTO
	elseif e.arma == "arco" then
		return AnimacionCombate.DURACION_DISPARO_ARCO
	elseif e.arma == "hacha" then
		return AnimacionCombate.DURACION_HACHAZO
	elseif e.arma == "guadana" then
		return AnimacionCombate.DURACION_GUADANAZO
	end
	return AnimacionCombate.DURACION_TAJO
end

-- Sube (true) o baja (false) la guardia del escudo.
function AnimacionCombate.guardia(personaje: Model, activa: boolean)
	local e = obtenerEstado(personaje)
	if activa and not e.guardiaObjetivo then
		e.mantenerHasta = 0
	end
	e.guardiaObjetivo = activa
end

-- Golpe absorbido por el escudo: retroceso del brazo y del cuerpo, chispas, onda de choque y sonido.
function AnimacionCombate.bloqueo(personaje: Model)
	local e = obtenerEstado(personaje)
	e.velRetroceso = IMPULSO_RETROCESO
	e.mantenerHasta = os.clock() + MANTENER_TRAS_BLOQUEO
	local _, raiz = piezasEscudo(personaje)
	if raiz then
		obtenerChispas(e, raiz):Emit(18)
		ondaDeChoque(raiz)
	end
	reproducirSonido(personaje, SONIDO_BLOQUEO, 0.7, 1.15)
end

-- Devuelve el personaje a la pose de reposo y olvida su estado.
function AnimacionCombate.limpiar(personaje: Model)
	local e = estados[personaje]
	if e then
		fijarEstela(e, false)
		tensarCuerda(e, false)
		if e.sacudidaFuerza > 0 then
			local hum = personaje:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.CameraOffset = Vector3.zero
			end
		end
	end
	estados[personaje] = nil
	AnimacionJugador.limpiarFuente(personaje, "espada")
	AnimacionJugador.limpiarFuente(personaje, "escudo")
	local _, _, joint = piezasEscudo(personaje)
	if joint then
		local reposo = joint:GetAttribute("C0Reposo")
		if typeof(reposo) == "CFrame" then
			joint.C0 = reposo
		end
	end
end

-- Indica si el personaje esta en mitad de un tajo.
function AnimacionCombate.atacando(personaje: Model): boolean
	local e = estados[personaje]
	if not e or not e.tajoInicio then
		return false
	end
	return os.clock() - e.tajoInicio < duracionDe(e)
end

--------------------------------------------------------------------------------
-- Paso por fotograma
--------------------------------------------------------------------------------

-- Piernas: flex dobla ambas rodillas (y baja la Raiz lo mismo para que los pies no se hundan);
-- paso adelanta la pierna derecha y retrasa la izquierda.
-- `espejo` (arco en la mano derecha, 2026-12-10): la pierna que adelanta/retrasa el paso es la izquierda.
local function aplicarPiernas(char: Model, fuente: string, flex: number, paso: number, r15: boolean, espejo: boolean?)
	local a = 0.47 * flex
	local D = if espejo then "Izq" else "Der" -- pierna del paso
	local I = if espejo then "Der" else "Izq"
	AnimacionJugador.establecer(char, fuente, "Cadera" .. D, CFrame.Angles(a + 0.42 * paso, 0, 0))
	AnimacionJugador.establecer(char, fuente, "Cadera" .. I, CFrame.Angles(a - 0.34 * math.max(0, paso), 0, 0))
	if r15 then
		AnimacionJugador.establecer(char, fuente, "Rodilla" .. D, CFrame.Angles(-2 * a - 0.25 * math.max(0, paso), 0, 0))
		AnimacionJugador.establecer(char, fuente, "Rodilla" .. I, CFrame.Angles(-2 * a - 0.2 * math.max(0, paso), 0, 0))
		AnimacionJugador.establecer(char, fuente, "Tobillo" .. D, CFrame.Angles(a - 0.1 * paso, 0, 0))
		AnimacionJugador.establecer(char, fuente, "Tobillo" .. I, CFrame.Angles(a + 0.3 * math.max(0, paso), 0, 0))
	end
end

-- Postura del arco (ver VARIANTES_ARCO): giro completo de cintura y cadera, la cabeza lo compensa entero para mirar
-- al blanco, brazo izquierdo extendido hacia fuera y brazo derecho abducido con el codo atras.
-- (2026-12-10) `peso` (pesoArco) anula el balanceo del Animator en los dos brazos mientras dura el disparo (antes el
-- brazo del arco oscilaba al andar y la cuerda no quedaba en la mejilla). A caballo (vaMontado): los brazos DOMINAN la
-- pose de jinete (la "montura" va debajo en ORDEN_FUENTES y desviaba la punteria), el giro sale solo de la cintura
-- (la cadera va sentada en la silla: sin Raiz) y las piernas no se tocan.
-- (2026-12-10) EN ESPEJO: el arco va en la mano DERECHA (la izquierda lleva el escudo). Las poses de VARIANTES_ARCO
-- siguen escritas para el arquero "clasico" (arco en la izquierda) y aqui se reflejan en el plano medio del cuerpo:
-- se intercambian los lados y se cambia el signo de los giros en Y y Z (los giros en X no cambian). Asi el brazo
-- DERECHO se extiende con el arco y el IZQUIERDO tensa la cuerda hasta la mejilla. El brazo del escudo queda dominado
-- por el disparo (la pose de llevar el escudo y la de jinete se atenuan con el peso).
local BRAZOS_ARCO = { "HombroDer", "CodoDer", "MunecaDer", "HombroIzq", "CodoIzq", "MunecaIzq" }

local function aplicarArco(char: Model, p: Pose, r15: boolean, peso: number)
	local montado = vaMontado(char)
	local f = if r15 then 1 else 0.6
	-- brazo que tensa (izquierdo): reflejo de la pose del brazo derecho
	AnimacionJugador.establecer(char, "espada", "HombroIzq", CFrame.Angles(0, -p.ph, 0) * CFrame.Angles(0, 0, -p.ze))
	AnimacionJugador.establecer(char, "espada", "CodoIzq", CFrame.Angles(p.co, 0, 0))
	AnimacionJugador.establecer(char, "espada", "MunecaIzq", CFrame.Angles(p.mu, 0, 0))
	-- brazo del arco (derecho): reflejo de la pose del brazo izquierdo
	AnimacionJugador.establecer(char, "espada", "HombroDer", CFrame.Angles(0, -p.iph, 0) * CFrame.Angles(p.izq, 0, 0))
	AnimacionJugador.establecer(char, "espada", "CodoDer", CFrame.Angles(p.ico, 0, 0))
	AnimacionJugador.establecer(char, "espada", "MunecaDer", nil)
	for _, junta in ipairs(BRAZOS_ARCO) do
		AnimacionJugador.anularAnimador(char, "espada", junta, peso)
		AnimacionJugador.dominar(char, "espada", junta, peso)
	end
	if montado then
		-- todo el giro en la cintura (sin la parte de la cadera) y la cabeza lo compensa para mirar al blanco
		local yaw = -(p.yaw + p.giro) * f
		AnimacionJugador.establecer(char, "espada", "Cintura", CFrame.Angles(p.pit * f, yaw, 0))
		AnimacionJugador.establecer(char, "espada", "Cuello", CFrame.Angles(p.cab, -yaw, 0))
		AnimacionJugador.establecer(char, "espada", "Raiz", nil)
		for _, pierna in ipairs({ "CaderaDer", "CaderaIzq", "RodillaDer", "RodillaIzq", "TobilloDer", "TobilloIzq" }) do
			AnimacionJugador.establecer(char, "espada", pierna, nil)
		end
		return
	end
	local giroCadera = if r15 then -p.giro else 0
	AnimacionJugador.establecer(char, "espada", "Cintura", CFrame.Angles(p.pit * f, -p.yaw * f, 0))
	AnimacionJugador.establecer(char, "espada", "Cuello", CFrame.Angles(p.cab, -(-p.yaw * f + giroCadera), 0))
	if r15 then
		AnimacionJugador.establecer(char, "espada", "Raiz", CFrame.new(0, -0.22 * p.flex, -0.2 * p.paso) * CFrame.Angles(0, -p.giro, 0))
	end
	aplicarPiernas(char, "espada", p.flex, p.paso, r15, true)
end

local function pasoEspada(e: Estado, rig: AnimacionJugador.Rig)
	local inicio = e.tajoInicio
	if not inicio then
		if e.cuerdaTensa or e.flechaLocal then
			tensarCuerda(e, false)
		end
		if e.espadaActiva then
			AnimacionJugador.limpiarFuente(e.personaje, "espada")
			fijarEstela(e, false)
			e.espadaActiva = false
		end
		return
	end
	local esMaza = e.arma == "maza"
	local esBaculo = e.arma == "baculo"
	local esArco = e.arma == "arco"
	local esHacha = e.arma == "hacha"
	local esGuadana = e.arma == "guadana"
	if not esArco and (e.cuerdaTensa or e.flechaLocal) then
		tensarCuerda(e, false)
	end
	local fases: Fases = if esMaza then FASES_MAZA
		elseif esBaculo then FASES_BACULO
		elseif esArco then FASES_ARCO
		elseif esHacha then FASES_HACHA
		elseif esGuadana then FASES_GUADANA
		else FASES_ESPADA
	local u = e.congelado or (os.clock() - inicio) / duracionDe(e)
	if u >= 1 then
		e.tajoInicio = nil
		if e.cuerdaTensa or e.flechaLocal then
			tensarCuerda(e, false)
		end
		AnimacionJugador.limpiarFuente(e.personaje, "espada")
		fijarEstela(e, false)
		e.espadaActiva = false
		return
	end
	if e.sonidoPendiente and u >= fases.preparacion then
		e.sonidoPendiente = false
		-- La maza silba mas grave y pesada que la espada; el baculo apenas corta el aire (el rayo suena aparte)
		if esArco then
			-- crujido de la madera al empezar a tensar
			reproducirSonido(e.personaje, SONIDO_TAJO, 0.12, 0.45)
		elseif esBaculo then
			reproducirSonido(e.personaje, SONIDO_TAJO, 0.22, 1.35 + 0.1 * math.random())
		elseif esMaza then
			reproducirSonido(e.personaje, SONIDO_TAJO, 0.6, 0.55 + 0.05 * math.random())
		elseif esHacha then
			-- el hacha corta el aire con un silbido mas grave que la espada
			reproducirSonido(e.personaje, SONIDO_TAJO, 0.6, 0.72 + 0.06 * math.random())
		elseif esGuadana then
			reproducirSonido(e.personaje, SONIDO_TAJO, 0.65, 0.6 + 0.06 * math.random())
		else
			reproducirSonido(e.personaje, SONIDO_TAJO, 0.55, 0.95 + 0.1 * math.random())
		end
	end
	if esMaza and e.impactoPendiente and u >= fases.golpe then
		e.impactoPendiente = false
		golpeSeco(e)
	elseif esArco and e.impactoPendiente and u >= fases.golpe then
		e.impactoPendiente = false
		-- chasquido de la cuerda al soltar
		reproducirSonido(e.personaje, SONIDO_TAJO, 0.5, 1.9 + 0.1 * math.random())
	elseif (esHacha or esGuadana) and e.impactoPendiente and u >= fases.golpe then
		e.impactoPendiente = false
		-- final de la descarga: leve sacudida de camara del que golpea (el impacto en el enemigo va en ReaccionesCombate)
		if e.propio then
			e.sacudidaHasta = os.clock() + 0.14
			e.sacudidaFuerza = if e.tajoVariante == (if esGuadana then 3 else 1) then 0.14 else 0.09
		end
	end
	fijarEstela(e, not esArco and e.congelado == nil and u >= fases.preparacion - 0.04 and u <= fases.remate + 0.06)

	local p = if esMaza
		then poseEn(VARIANTES_MAZA[e.tajoVariante], u, FASES_MAZA)
		elseif esBaculo then poseEn(VARIANTES_BACULO[1], u, FASES_BACULO)
		elseif esArco then poseArco(u)
		elseif esHacha then poseEn(VARIANTES_HACHA[e.tajoVariante], u, FASES_HACHA)
		elseif esGuadana then poseEn(VARIANTES_GUADANA[e.tajoVariante], u, FASES_GUADANA)
		else poseEn(VARIANTES[e.tajoVariante], u)
	local char = e.personaje
	local f = if rig.r15 then 1 else 0.6
	if esArco then
		aplicarArco(char, p, rig.r15, pesoArco(u))
		-- Cuerda a la mano y flecha encocada hasta la suelta; en la suelta la cuerda vibra y la flecha "sale" (la
		-- real la dibuja el servidor desde el arco en ese instante)
		local tensa = cuerdaTensaEn(u)
		if tensa ~= e.cuerdaTensa then
			tensarCuerda(e, tensa, not tensa and u >= T_ARCO.suelta)
		end
		if e.cuerdaTensa then
			colocarFlecha(e)
		end
		e.espadaActiva = true
		return
	end
	AnimacionJugador.establecer(char, "espada", "HombroDer", CFrame.Angles(0, p.ph, 0) * CFrame.Angles(p.th, 0, 0) * CFrame.Angles(0, 0, p.ze))
	AnimacionJugador.establecer(char, "espada", "CodoDer", CFrame.Angles(p.co, 0, 0))
	AnimacionJugador.establecer(char, "espada", "MunecaDer", CFrame.Angles(p.mu, p.my, p.ro))
	if esGuadana then
		AnimacionJugador.establecer(char, "espada", "HombroIzq", CFrame.Angles(0, -p.iph, 0) * CFrame.Angles(p.izq, 0, 0))
		AnimacionJugador.establecer(char, "espada", "CodoIzq", CFrame.Angles(p.ico, 0, 0))
	else
		AnimacionJugador.establecer(char, "espada", "HombroIzq", CFrame.Angles(p.izq, 0, -0.18 * math.abs(p.izq)))
	end
	-- El giro de cintura y cadera se atenua: con ambos al completo el personaje quedaba de espaldas
	local yaw = p.yaw * GIRO_CINTURA
	AnimacionJugador.establecer(char, "espada", "Cintura", CFrame.Angles(p.pit * f, yaw * f, 0))
	AnimacionJugador.establecer(char, "espada", "Cuello", CFrame.Angles(p.cab, -yaw * 0.6, 0))
	if rig.r15 then
		-- Raiz: baja con la flexion, avanza con la zancada, gira la cadera y se inclina al frente
		AnimacionJugador.establecer(
			char,
			"espada",
			"Raiz",
			CFrame.new(0, -0.22 * p.flex, -0.42 * p.paso) * CFrame.Angles(-0.07 * p.paso, p.giro * GIRO_CADERA, 0)
		)
	end
	aplicarPiernas(char, "espada", p.flex, p.paso, rig.r15)
	e.espadaActiva = true
end

-- Muelle amortiguado integrado con subpasos de 1/240 s (semi-implicito): con un solo paso por
-- fotograma un muelle rigido saltaba y temblaba en cuanto bajaban los FPS.
local function muelle(x: number, v: number, objetivo: number, w: number, z: number, dt: number): (number, number)
	local pasos = math.max(1, math.ceil(dt * 240))
	local h = dt / pasos
	for _ = 1, pasos do
		v += (w * w * (objetivo - x) - 2 * z * w * v) * h
		x += v * h
	end
	return x, v
end

local function pasoEscudo(e: Estado, rig: AnimacionJugador.Rig, dt: number)
	local ahora = os.clock()
	local objetivo = if e.guardiaObjetivo or ahora < e.mantenerHasta then 1 else 0

	-- Hombro (y cuerpo) y codo con su propio muelle: al alzar, el codo va algo por detras; al bajar,
	-- los dos sin rebote para que el escudo no "caiga" de golpe.
	local m = if objetivo == 1 then MUELLE_SUBIR else MUELLE_BAJAR
	local wCodo = if objetivo == 1 then m.frecuencia * RETRASO_CODO else m.frecuencia
	e.guardia, e.velGuardia = muelle(e.guardia, e.velGuardia, objetivo, m.frecuencia, m.amortiguacion, dt)
	e.guardiaCodo, e.velCodo = muelle(e.guardiaCodo, e.velCodo, objetivo, wCodo, m.amortiguacion, dt)
	e.guardia = math.clamp(e.guardia, -0.02, 1.06)
	e.guardiaCodo = math.clamp(e.guardiaCodo, -0.02, 1.06)
	if objetivo == 0 and math.abs(e.guardia) < 0.002 and math.abs(e.guardiaCodo) < 0.002
		and math.abs(e.velGuardia) < 0.02 and math.abs(e.velCodo) < 0.02 then
		e.guardia, e.velGuardia, e.guardiaCodo, e.velCodo = 0, 0, 0, 0
	end

	-- Muelle del retroceso al absorber un golpe
	e.retroceso, e.velRetroceso =
		muelle(e.retroceso, e.velRetroceso, 0, MUELLE_RETROCESO.frecuencia, MUELLE_RETROCESO.amortiguacion, dt)
	if math.abs(e.retroceso) < 0.001 and math.abs(e.velRetroceso) < 0.01 then
		e.retroceso = 0
		e.velRetroceso = 0
	end

	local g = math.max(0, e.guardia)
	local gc = math.max(0, e.guardiaCodo)
	local r = e.retroceso
	local activo = g > 0.001 or gc > 0.001 or r ~= 0
	local char = e.personaje
	local montado = vaMontado(char)
	local llevaEscudo = rig.r15 and char:FindFirstChild("EscudoEquipado") ~= nil

	if activo then
		-- Brazo izquierdo en guardia: brazo algo adelantado y antebrazo cruzado delante del pecho.
		-- Pose medida con la cinematica del rig R15: deja la mano en (-0.25, 0.05, -1.6) respecto al
		-- torso, justo donde va el escudo. El golpe empuja el brazo hacia el cuerpo.
		local elevacion, barrido, codo
		if rig.r15 then
			elevacion = POSE_GUARDIA.elevacion * g - 0.3 * r
			barrido = POSE_GUARDIA.barrido * g
			codo = POSE_GUARDIA.codo * gc + 0.25 * r
		else
			elevacion = 1.25 * g - 0.4 * r -- R6: sin codo, el brazo entero sube al frente
			barrido = -0.75 * g
			codo = 0
		end
		if montado then
			elevacion *= FACTOR_GUARDIA_MONTADO
			codo *= FACTOR_GUARDIA_MONTADO
		end
		-- Transicion suave desde la pose de llevar el escudo (a pie) hacia la guardia
		local wLlevar = if montado or not llevaEscudo then 0 else 1 - math.clamp(math.max(g, gc), 0, 1)
		AnimacionJugador.establecer(
			char,
			"escudo",
			"HombroIzq",
			CFrame.identity:Lerp(LLEVAR_HOMBRO, wLlevar) * CFrame.Angles(0, barrido, 0) * CFrame.Angles(elevacion, 0, 0)
		)
		AnimacionJugador.establecer(char, "escudo", "CodoIzq", CFrame.identity:Lerp(LLEVAR_CODO, wLlevar) * CFrame.Angles(codo, 0, 0))
		-- en guardia el brazo del escudo no sigue el balanceo de andar/reposo del Animator
		local anular = math.max(math.clamp(math.max(g, gc), 0, 1), LLEVAR_ANULAR * wLlevar)
		AnimacionJugador.anularAnimador(char, "escudo", "HombroIzq", anular)
		AnimacionJugador.anularAnimador(char, "escudo", "CodoIzq", anular)
		local factor = if rig.r15 then 1 else 0.6
		AnimacionJugador.establecer(char, "escudo", "Cintura", CFrame.Angles((0.07 * g - 0.16 * r) * factor, 0.16 * g * factor, 0))
		-- Cabeza ligeramente agachada tras el escudo
		AnimacionJugador.establecer(char, "escudo", "Cuello", CFrame.Angles(-0.1 * g + 0.1 * r, 0, 0))
		-- Postura de guardia: rodillas algo flexionadas; el golpe empuja el cuerpo hacia atras
		-- (a caballo las piernas son las de la pose de jinete: no se flexionan)
		local flex = if montado then 0 else 0.35 * g + 0.25 * math.abs(r)
		if rig.r15 and not montado then
			AnimacionJugador.establecer(char, "escudo", "Raiz", CFrame.new(0, -0.22 * flex, 0.35 * r) * CFrame.Angles(0.06 * r, 0, 0))
		end
		aplicarPiernas(char, "escudo", flex, 0, rig.r15)
		e.escudoActivo = true
		e.escudoPortado = false
	else
		if e.escudoActivo then
			AnimacionJugador.limpiarFuente(char, "escudo")
			e.escudoActivo = false
		end
		-- (2026-12-04, noche) A pie, con el escudo en la mano y sin guardia: el brazo lo lleva firme, algo
		-- abierto y con el codo apenas doblado, y solo conserva parte del balanceo de andar. Antes el brazo se
		-- balanceaba entero y el escudo aleteaba y se metia en la pierna al caminar.
		if llevaEscudo and not montado then
			AnimacionJugador.establecer(char, "escudo", "HombroIzq", LLEVAR_HOMBRO)
			AnimacionJugador.establecer(char, "escudo", "CodoIzq", LLEVAR_CODO)
			AnimacionJugador.anularAnimador(char, "escudo", "HombroIzq", LLEVAR_ANULAR)
			AnimacionJugador.anularAnimador(char, "escudo", "CodoIzq", LLEVAR_ANULAR)
			e.escudoPortado = true
		elseif e.escudoPortado then
			AnimacionJugador.limpiarFuente(char, "escudo")
			e.escudoPortado = false
		end
	end

	-- Posicion del propio escudo: SIEMPRE sujeto a la mano. En reposo cuelga del antebrazo
	-- (C0Reposo); en guardia su asa queda en la mano y la cara mira al frente del torso.
	local modelo, raiz, joint = piezasEscudo(char)
	if modelo ~= e.modeloEscudo then
		e.modeloEscudo = modelo
		e.chispas = nil
	end
	if not (raiz and joint) then
		return
	end
	local reposoAttr = joint:GetAttribute("C0Reposo")
	local reposo = if typeof(reposoAttr) == "CFrame" then reposoAttr else joint.C0
	local torso = rig.torso
	local mano = joint.Part0
	if montado and torso and mano then
		-- A caballo: mismo agarre, pero el escudo baja en el eje vertical del torso
		local bajada = CFrame.new(torso.CFrame:VectorToWorldSpace(BAJADA_ESCUDO_MONTADO))
		local mundoReposoM = bajada * (mano.CFrame * reposo)
		local destino = mundoReposoM
		if activo then
			local mundoGuardiaM = bajada
				* CFrame.new(mano.Position)
				* torso.CFrame.Rotation
				* CFrame.Angles(math.rad(8) - 0.16 * r, math.rad(-6) + 0.1 * r, 0)
				* CFrame.new(-ASA_ESCUDO)
			destino = mundoReposoM:Lerp(mundoGuardiaM, math.clamp((g + gc) * 0.5, 0, 1))
		end
		joint.C0 = mano.CFrame:ToObjectSpace(destino)
		return
	end
	if not activo or not torso or not mano then
		if joint.C0 ~= reposo then
			joint.C0 = reposo
		end
		return
	end

	local mundoReposo = mano.CFrame * reposo
	local mundoGuardia = CFrame.new(mano.Position)
		* torso.CFrame.Rotation
		* CFrame.Angles(math.rad(8) - 0.16 * r, math.rad(-6) + 0.1 * r, 0)
		* CFrame.new(-ASA_ESCUDO) -- el asa (AsaMano) queda justo en la palma
	-- El escudo sigue al antebrazo: media de hombro y codo para que gire a la vez que el brazo
	joint.C0 = mano.CFrame:ToObjectSpace(mundoReposo:Lerp(mundoGuardia, math.clamp((g + gc) * 0.5, 0, 1)))
end

-- Sacudida de camara del golpe seco de la maza (solo el jugador que golpea): desplaza Humanoid.CameraOffset
-- con ruido que se apaga en ~0.2 s y lo devuelve a cero.
local function pasoSacudida(e: Estado)
	if e.sacudidaFuerza <= 0 then
		return
	end
	local hum = e.personaje:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local resto = e.sacudidaHasta - os.clock()
	if resto <= 0 then
		e.sacudidaFuerza = 0
		hum.CameraOffset = Vector3.zero
		return
	end
	local a = e.sacudidaFuerza * math.clamp(resto / 0.22, 0, 1)
	hum.CameraOffset = Vector3.new((math.random() - 0.5) * 2 * a, (math.random() - 0.5) * 2 * a, (math.random() - 0.5) * a)
end

-- Da de alta el personaje en el paso por fotograma aunque no haya atacado ni alzado el escudo (a caballo el
-- escudo en reposo tambien se recoloca cada frame). Lo llama AnimacionesExtra.montar.
function AnimacionCombate.registrar(personaje: Model)
	obtenerEstado(personaje)
end

if RunService:IsClient() then
	-- Todo personaje de jugador que saque el escudo heraldico entra en el paso por fotograma (pose de llevarlo
	-- a pie y recolocacion a caballo), aunque aun no haya atacado ni alzado la guardia.
	local function vigilarPersonaje(char: Model)
		char.ChildAdded:Connect(function(hijo)
			if hijo.Name == "EscudoEquipado" then
				obtenerEstado(char)
			end
		end)
		if char:FindFirstChild("EscudoEquipado") then
			obtenerEstado(char)
		end
	end
	local function vigilarJugador(jugador: Player)
		jugador.CharacterAdded:Connect(vigilarPersonaje)
		if jugador.Character then
			vigilarPersonaje(jugador.Character)
		end
	end
	Players.PlayerAdded:Connect(vigilarJugador)
	for _, jugador in ipairs(Players:GetPlayers()) do
		vigilarJugador(jugador)
	end

	RunService.RenderStepped:Connect(function(dt: number)
		dt = math.min(dt, 0.1)
		for personaje, e in pairs(estados) do
			if not personaje.Parent then
				estados[personaje] = nil
			else
				local rig = AnimacionJugador.obtener(personaje)
				if rig then
					pasoEspada(e, rig)
					pasoEscudo(e, rig, dt)
				end
				pasoSacudida(e)
			end
		end
	end)

	-- (2026-12-10) Rayos de nivel de la Espada (Beams con la etiqueta "RayoArma" que crea SistemaCombate): a ~20 Hz
	-- cada arco cambia de curva al azar (salta por delante o por detras del filo) y a veces parpadea, para que se lea
	-- como electricidad envolviendo la hoja. Es solo visual y local a cada cliente.
	local CollectionService = game:GetService("CollectionService")
	local acumulado = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acumulado += dt
		if acumulado < 0.05 then
			return
		end
		acumulado = 0
		for _, inst in ipairs(CollectionService:GetTagged("RayoArma")) do
			if inst:IsA("Beam") and inst.Enabled then
				local base = math.abs(inst.CurveSize0)
				local signo = if math.random() < 0.5 then -1 else 1
				local fuerza = math.clamp(base, 0.2, 0.5) * (0.6 + math.random() * 0.9)
				inst.CurveSize0 = signo * fuerza
				inst.CurveSize1 = signo * fuerza * (math.random() * 2 - 1)
				inst.Transparency = NumberSequence.new(if math.random() < 0.18 then 1 else math.random() * 0.25)
			end
		end
	end)
end

return AnimacionCombate
