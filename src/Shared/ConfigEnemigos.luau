--!strict
-- ConfigEnemigos: configuracion compartida (servidor y cliente) de la IA, las animaciones procedurales
-- y el BALANCE de los enemigos. Es la unica fuente de verdad de vida, dano, resistencia y recompensas:
-- SistemaCombate lee de aqui la vida maxima (la aplica al registrar cada enemigo), el dano por golpe,
-- la resistencia al dano y la XP / Oro por baja; IAEnemigos lee la velocidad y la cadencia.
--
-- REBALANCEO 2026-12-23 (vigente). Mitigacion nueva (Progresion.mitigacion: rendimientos decrecientes, +2% de vida efectiva
-- por punto) y curva de vida sin escalones: antes el Golem de Cuarzo pedia el doble de tajos que el Lobo.
-- "Tajos" y "golpes" son los del jugador esperado de ese tramo (reparte los puntos, arma al nivel de la presa y la
-- armadura que ya puede tener); con la maza, el hacha o la guadana son un tercio de los tajos.
--   Nv | Enemigo              | Vida | Dano | Resist | XP  | Oro | Jugador | Tajos | Golpes para caer
--   1  | Duende               |  160 |  22  |   0%   |  30 |  12 | Nv 1    |  11   | 4,5
--   2  | Bandido              |  260 |  28  |   0%   |  60 |  24 | Nv 3    |  12   | 5,5
--   2  | Duende de Esporas    |  240 |  23  |   0%   |  52 |  20 | Nv 3    |  11   | 6,7 (y veneno)
--   3  | Arana                |  420 |  40  |   0%   | 100 |  38 | Nv 5    |  15   | 4,7
--   4  | Lobo                 |  580 |  56  |  10%   | 150 |  55 | Nv 7    |  20   | 4,4
--   5  | Golem de Cuarzo      |  900 |  90  |  30%   | 300 | 120 | Nv 8    |  33   | 2,9 (lento)
--   6  | Golem de Carbon      | 1250 | 115  |  30%   | 420 | 170 | Nv 10   |  39   | 3,5
--   7  | Espiritu Amatista    | 1400 | 100  |  15%   | 520 | 210 | Nv 11   |  36   | 4,8
--   7  | Guardian de Amatista | 1750 | 130  |  20%   | 560 | 230 | Nv 12   |  44   | 4,0
--   7  | Trol de las Cavernas | 2000 | 150  |  20%   | 600 | 250 | Nv 12   |  50   | 3,5
--   8  | Esqueleto Arquero    | 1550 | 115  |   5%   | 640 | 240 | Nv 13   |  29   | 5,3
--   8  | Esqueleto Guerrero   | 2200 | 160  |  15%   | 700 | 270 | Nv 13   |  45   | 3,8
--   10 | La Parca             | 9500 | 140  |  15%   |3200 |1500 | Nv 15+  | 165   | 5,3 (DatosPrimerJefe)
-- Tras cambiarlo, en Edit: require(game.ServerStorage.HerramientasMapa.SincronizarVidaEnemigos).aplicar()
--
-- Curva de dificultad (jugador de nivel 1 sin mejoras: 100 HP, 14 de dano por tajo cada 0.45 s).
-- Vida y dano x1.5 y Oro x0.7 respecto a la curva original; la XP por baja no cambia.
-- (2026-12-04) Duende, Bandido y Golem de Cuarzo con algo mas de vida para que la curva sea pareja con el
-- resto (antes 135 / 240 / 1350). Los constructores del mapa usan los mismos valores para que la barra de
-- vida que se ve en Edit (vista previa) coincida con la del juego; para los enemigos ya colocados:
-- require(game.ServerStorage.HerramientasMapa.SincronizarVidaEnemigos).aplicar()
--   Nv 1 Duende   (Goblin) 165 HP, 23 dano, 1 golpe cada 1.40 s  -> 12 tajos; te tumba en 5 golpes
--   Nv 2 Bandido          300 HP, 33 dano, 1 golpe cada 1.15 s  -> 22 tajos; te tumba en 4 golpes
--   Nv 3 Arana            360 HP, 42 dano, 1 golpe cada 1.10 s  -> 26 tajos; te tumba en 3 golpes
--   Nv 4 Lobo             540 HP, 54 dano, 1 golpe cada 0.95 s  -> 43 tajos; te tumba en 2 golpes
--   Nv 5 Golem de Cuarzo 1500 HP, 90 dano, 1 golpe cada 2.40 s, 30% de resistencia -> te tumba en 2 golpes
--   Nv 6 Golem de Carbon 1950 HP, 105 dano, 35% de resistencia. Zona sur (ZonaCarbon). Dos ataques:
--        * Pisoton igneo: golpe en area (radio 11) que dana a TODOS los jugadores cercanos.
--        * Embestida rodante: se hace una bola de roca en brasas y rueda hacia el objetivo si esta a
--          media distancia (12-28 studs); arrolla a quien encuentre en el camino.
--   Nv 7 junto al pueblo (MapaMedieval.EnemigosPueblo, provisional hasta que cada uno tenga su zona):
--        * Guardian de Amatista 2400 HP, 110 dano, 25% de resistencia. Flota sobre un aura de amatista; su
--          ataque es un pulso de cristal en area (radio 9) que dana a todos los jugadores cercanos.
--        * Espiritu Amatista 1600 HP, 75 dano, 15% de resistencia. Mago a distancia: carga un orbe de
--          amatista y lo lanza (proyectil teledirigido que se bloquea con el escudo); mantiene la distancia.
--        * Trol de las Cavernas 2600 HP, 125 dano, 20% de resistencia, pesado. Mazazo por encima de la cabeza.
-- El Duende se sigue llamando "Goblin" internamente (modelos, poses y colores); solo cambia el nombre visible.

export type ConfigTipo = {
	-- Balance
	nivel: number, -- posicion en la curva de dificultad (1..5)
	nombreMostrar: string, -- nombre de la barra de vida y de los avisos
	vidaMaxima: number, -- Humanoid.MaxHealth que aplica SistemaCombate al registrar el enemigo
	dano: number, -- dano bruto por golpe (antes del escudo y de la Defensa del jugador)
	resistencia: number, -- fraccion del dano de espada que absorbe (0 = ninguna, 0.3 = -30%)
	xp: number, -- XP por baja
	oro: number, -- Oro por baja
	-- IA y animacion
	velocidad: number, -- WalkSpeed al perseguir/regresar
	alcance: number, -- distancia horizontal (centro a centro) para atacar
	cooldown: number, -- segundos entre ataques
	duracionAtaque: number, -- duracion total de la animacion de ataque
	impacto: number, -- segundo (desde el inicio del ataque) en que se resuelve el golpe
	embestida: number, -- velocidad del impulso hacia delante durante el golpe (0 = sin impulso)
	duracionEmbestida: number,
	salto: boolean, -- si salta durante la embestida (Lobo)
	potenciaSalto: number,
	knockback: number, -- velocidad horizontal del retroceso aplicado al jugador
	knockbackVertical: number,
	sacudida: number, -- intensidad de la sacudida de camara (0..1.5)
	radianesPorStud: number, -- frecuencia de zancada en funcion de la velocidad real
	danoRespaldo: number, -- solo se usa si SistemaCombate no responde (igual a dano)
	aggro: number?, -- radio de aggro propio (opcional)
	pesado: boolean?, -- golems: no saltan, no se aturden con un tajo y rebotan menos al bloquear
	radioArea: number?, -- si existe, el golpe dana a todos los jugadores en este radio (onda de choque)
	rodar: ConfigRodar?, -- si existe, puede hacer una embestida rodante
	proyectil: ConfigProyectil?, -- si existe, el golpe es un proyectil magico (ataque a distancia)
	distanciaMinima: number?, -- si el objetivo esta mas cerca, retrocede (magos)
	guardia: ConfigGuardia?, -- si existe, se cubre con el escudo (Esqueleto Guerrero)
	veneno: ConfigVeneno?, -- si existe, sus golpes cuerpo a cuerpo envenenan (Duende de Esporas)
	-- (2026-12-23) Primer jefe del cementerio (DatosPrimerJefe)
	ritmo: number?, -- velocidad de sus clips (los tiempos de esta tabla ya van divididos)
	clips: { string }?, -- clips de ataque de ClipsPrimerJefe; se alternan en cada golpe
	impactos: { number }?, -- varios golpes en un mismo ataque (segundos desde el inicio); el primero es `impacto`
	desaggro: number?, -- distancia propia a la que olvida al objetivo
	correa: number?, -- distancia propia maxima al punto de aparicion
}

-- (2026-12-23) Igual que Veneno.ConfigVeneno: lo aplica VenenoJugador
export type ConfigVeneno = {
	duracion: number, -- segundos; otro golpe lo renueva entero, no se acumula
	intervalo: number, -- segundos entre dos danos
	porcentaje: number, -- fraccion de la vida maxima por dano (ignora Defensa y armadura)
}

export type ConfigProyectil = {
	velocidad: number, -- studs/s
	radio: number, -- radio de impacto alrededor del proyectil
	tamano: number, -- diametro visible
	alcanceMax: number, -- distancia maxima que recorre antes de disiparse
	guiado: number, -- cuanto corrige la direccion hacia el objetivo (por segundo, 0 = recto)
	estilo: string?, -- "orbe" (por defecto, orbe de amatista), "flecha" (con estela y parabola) o "blanco" (hechizo del Chaman)
	adelanto: number?, -- studs por delante de PuntoMagia donde nace (la pose de ataque adelanta el baston)
	gravedad: number?, -- caida en studs/s^2 (flechas: trayectoria en parabola; se apunta compensandola)
}

-- (2026-12-07) Guardia con escudo (Esqueleto Guerrero): alza el escudo un rato; mientras tanto los golpes que
-- le llegan por delante (dentro de `angulo` grados de su frente) pierden `reduccion` del dano y suenan a metal.
export type ConfigGuardia = {
	reduccion: number, -- fraccion del dano frontal que absorbe (1 = lo para entero)
	angulo: number, -- semiangulo del cono frontal en grados
	duracion: number, -- segundos con el escudo alzado
	enfriamiento: number, -- segundos minimos entre dos guardias
	probabilidad: number, -- probabilidad de alzarla (por tick) cuando el jugador ataca de cerca
}

export type ConfigRodar = {
	distanciaMin: number, -- solo rueda si el objetivo esta entre estas distancias
	distanciaMax: number,
	velocidad: number, -- WalkSpeed durante la rodada
	duracion: number, -- segundos rodando
	preparacion: number, -- segundos encogiendose antes de rodar (telegrafiado)
	radioGolpe: number, -- studs alrededor del cuerpo que arrollan
	enfriamiento: number,
}

local DatosPrimerJefe = require(game:GetService("ReplicatedStorage"):WaitForChild("DatosPrimerJefe"))

local ConfigEnemigos = {}

ConfigEnemigos.ETIQUETA = "EnemigoIA" -- tag de CollectionService que usa el cliente
ConfigEnemigos.RADIO_AGGRO = 35
ConfigEnemigos.RADIO_DESAGGRO = 55
ConfigEnemigos.CORREA_SPAWN = 85 -- distancia maxima al spawn antes de abandonar la persecucion
ConfigEnemigos.TICK_IA = 0.1
ConfigEnemigos.TOLERANCIA_IMPACTO = 2.0
ConfigEnemigos.ALTURA_MAXIMA_ATAQUE = 7
ConfigEnemigos.CURAR_AL_REGRESAR = true
ConfigEnemigos.DURACION_NACER = 1.6 -- (2026-12-23) segundos que tarda un enemigo en aparecer (no ataca hasta entonces)
-- (2026-12-23) Segundos que el cuerpo sigue a la vista mientras acaba su animacion de muerte (atributo MuerteLenta).
-- Los esqueletos, La Parca y su cortejo traen el suyo.
ConfigEnemigos.DURACION_MUERTE = {
	Goblin = 1.9,
	Bandido = 2,
	DuendeEspora = 1.9,
	Lobo = 2,
	Arana = 2.2,
	Golem = 2.4,
	GolemCarbon = 2.4,
	TrolCaverna = 2.6,
	GuardianAmatista = 2.3,
	EspirituAmatista = 1.8,
} :: { [string]: number }
ConfigEnemigos.DISTANCIA_ANIMACION = 200 -- el cliente no anima enemigos mas lejos que esto

-- Orden de deteccion por nombre de modelo (no cambiar: "Golem" antes que el resto, etc.).
-- "GolemCarbon" va antes que "Golem" porque su nombre lo contiene.
ConfigEnemigos.ORDEN = {
	"SecuazGuerrero", -- (2026-12-23) cortejo de La Parca: antes que cualquier nombre corto
	"SecuazVelocista",
	"SecuazTitan",
	"SecuazMago",
	"JefeParca",
	"DuendeEspora", -- antes que el alias "duende" (Goblin): no cuenta para el contrato de Duendes del Cazador
	"EsqueletoGuerrero",
	"EsqueletoArquero",
	"GuardianAmatista",
	"EspirituAmatista",
	"TrolCaverna",
	"Arana",
	"GolemCarbon",
	"Golem",
	"Lobo",
	"Bandido",
	"Goblin",
}
-- Orden de la curva de dificultad (de menor a mayor).
ConfigEnemigos.ORDEN_DIFICULTAD = {
	"Goblin",
	"DuendeEspora",
	"Bandido",
	"Arana",
	"Lobo",
	"Golem",
	"GolemCarbon",
	"EspirituAmatista",
	"GuardianAmatista",
	"TrolCaverna",
	"EsqueletoArquero",
	"EsqueletoGuerrero",
	"SecuazMago",
	"SecuazVelocista",
	"SecuazGuerrero",
	"SecuazTitan",
	"JefeParca",
}

-- Otros nombres que identifican a un tipo (en minusculas).
local ALIAS: { [string]: string } = {
	duende = "Goblin",
	["araña"] = "Arana",
}

local TIPOS: { [string]: ConfigTipo } = {
	-- (2026-12-22) Nv 2: guardia del Duende Rey (mision del Demoledor). Son 5 y estan a pocos studs unos de otros: aggro
	-- corto y ataques pausados para poder ir sacandolos de uno en uno. El Chaman (Variante5) ataca a distancia: VARIANTES.
	DuendeEspora = {
		nivel = 2,
		nombreMostrar = "Duende de Esporas",
		vidaMaxima = 240,
		dano = 23,
		resistencia = 0,
		xp = 52,
		oro = 20,
		velocidad = 12,
		alcance = 6,
		cooldown = 1.8,
		duracionAtaque = 0.9,
		impacto = 0.45,
		embestida = 14,
		duracionEmbestida = 0.18,
		salto = false,
		potenciaSalto = 0,
		knockback = 22,
		knockbackVertical = 8,
		sacudida = 0.3,
		radianesPorStud = 0.7,
		danoRespaldo = 23,
		aggro = 16,
		-- 10% de la vida maxima en total; el escudo lo evita porque el golpe bloqueado no hace dano
		veneno = { duracion = 10, intervalo = 1, porcentaje = 0.01 },
	},
	-- Nv 1: enemigo inicial. Pega lo bastante como para que haya que alzar el escudo y rodar.
	Goblin = {
		nivel = 1,
		nombreMostrar = "Duende",
		vidaMaxima = 160,
		dano = 22,
		resistencia = 0,
		xp = 30,
		oro = 12,
		velocidad = 14,
		alcance = 5,
		cooldown = 1.4,
		duracionAtaque = 0.8,
		impacto = 0.40,
		embestida = 18,
		duracionEmbestida = 0.18,
		salto = false,
		potenciaSalto = 0,
		knockback = 28,
		knockbackVertical = 10,
		sacudida = 0.4,
		radianesPorStud = 0.8,
		danoRespaldo = 22,
		aggro = 30,
	},
	-- Nv 2: humanoide tactico. Mas vida y dano, ataques mas rapidos y embestida mas larga.
	Bandido = {
		nivel = 2,
		nombreMostrar = "Bandido",
		vidaMaxima = 260,
		dano = 28,
		resistencia = 0,
		xp = 60,
		oro = 24,
		velocidad = 16,
		alcance = 5.5,
		cooldown = 1.15,
		duracionAtaque = 0.75,
		impacto = 0.36,
		embestida = 18,
		duracionEmbestida = 0.18,
		salto = false,
		potenciaSalto = 0,
		knockback = 34,
		knockbackVertical = 12,
		sacudida = 0.5,
		radianesPorStud = 0.75,
		danoRespaldo = 28,
		aggro = 38,
	},
	-- Nv 3: rapida y letal. Mucha movilidad, embestida larga y alcance mayor: castiga quedarse quieto.
	Arana = {
		nivel = 3,
		nombreMostrar = "Araña",
		vidaMaxima = 420,
		dano = 40,
		resistencia = 0,
		xp = 100,
		oro = 38,
		velocidad = 18,
		alcance = 6.5,
		cooldown = 1.1,
		duracionAtaque = 0.8,
		impacto = 0.38,
		embestida = 32,
		duracionEmbestida = 0.22,
		salto = false,
		potenciaSalto = 0,
		knockback = 40,
		knockbackVertical = 16,
		sacudida = 0.6,
		radianesPorStud = 1.1,
		danoRespaldo = 40,
		aggro = 40,
	},
	-- Nv 4: depredador de elite. Gran reserva de vida, dano muy alto y presion constante.
	Lobo = {
		nivel = 4,
		nombreMostrar = "Lobo",
		vidaMaxima = 580,
		dano = 56,
		resistencia = 0.1,
		xp = 150,
		oro = 55,
		velocidad = 21,
		alcance = 6,
		cooldown = 0.95,
		duracionAtaque = 0.7,
		impacto = 0.34,
		embestida = 34,
		duracionEmbestida = 0.2,
		salto = true,
		potenciaSalto = 32,
		knockback = 46,
		knockbackVertical = 18,
		sacudida = 0.75,
		radianesPorStud = 0.6,
		danoRespaldo = 56,
		aggro = 45,
	},
	-- Nv 5: jefe / tanque final. Vida masiva, golpes devastadores y lentos, 30% de resistencia.
	Golem = {
		nivel = 5,
		nombreMostrar = "Gólem de Cuarzo",
		vidaMaxima = 900,
		dano = 90,
		resistencia = 0.3,
		xp = 300,
		oro = 120,
		velocidad = 9,
		alcance = 7.5,
		cooldown = 2.4,
		duracionAtaque = 1.4,
		impacto = 0.85,
		embestida = 0,
		duracionEmbestida = 0,
		salto = false,
		potenciaSalto = 0,
		knockback = 70,
		knockbackVertical = 30,
		sacudida = 1.25,
		radianesPorStud = 0.55,
		danoRespaldo = 90,
		aggro = 40,
		pesado = true,
	},
	-- Nv 6: coloso de roca y carbon con nucleo de brasas (zona sur). Lento pero con golpes en area y una
	-- embestida rodante que castiga quedarse a media distancia.
	GolemCarbon = {
		nivel = 6,
		nombreMostrar = "Gólem de Carbón",
		vidaMaxima = 1250,
		dano = 115,
		resistencia = 0.3,
		xp = 420,
		oro = 170,
		velocidad = 10,
		alcance = 8,
		cooldown = 2.6,
		duracionAtaque = 1.5,
		impacto = 0.95,
		embestida = 0,
		duracionEmbestida = 0,
		salto = false,
		potenciaSalto = 0,
		knockback = 58, -- con 80 el pisoton lanzaba al jugador a ~42 studs, fuera de la zona
		knockbackVertical = 26,
		sacudida = 1.4,
		radianesPorStud = 0.5,
		danoRespaldo = 115,
		aggro = 44,
		pesado = true,
		radioArea = 11,
		rodar = {
			distanciaMin = 12,
			distanciaMax = 28,
			velocidad = 34,
			duracion = 1.3,
			preparacion = 0.55,
			radioGolpe = 5.5,
			enfriamiento = 7,
		},
	},
	-- Nv 7: guardian de cristal que flota junto al Trol de las Cavernas. Sin piernas (planGuardian): se
	-- desliza sobre su aura. Telegrafia el ataque alzando los brazos y descarga un pulso de amatista en area.
	GuardianAmatista = {
		nivel = 7,
		nombreMostrar = "Guardián de Amatista",
		vidaMaxima = 1750,
		dano = 130,
		resistencia = 0.2,
		xp = 560,
		oro = 230,
		velocidad = 12,
		alcance = 7,
		cooldown = 2.2,
		duracionAtaque = 1.3,
		impacto = 0.8,
		embestida = 0,
		duracionEmbestida = 0,
		salto = false,
		potenciaSalto = 0,
		knockback = 48,
		knockbackVertical = 22,
		sacudida = 1.0,
		radianesPorStud = 0.35,
		danoRespaldo = 130,
		aggro = 30,
		radioArea = 9,
	},
	-- Nv 7: espiritu fantasmal de amatista (modelo importado EspirituAmatista.glb). Mago: se queda a media
	-- distancia, carga un orbe de amatista (ReaccionCombate "conjuro") y lo lanza; el orbe persigue un poco
	-- al objetivo y se puede bloquear con el escudo o esquivar rodando. Si te acercas, retrocede.
	EspirituAmatista = {
		nivel = 7,
		nombreMostrar = "Espíritu Amatista",
		vidaMaxima = 1400,
		dano = 100,
		resistencia = 0.15,
		xp = 520,
		oro = 210,
		velocidad = 13,
		alcance = 22, -- distancia de lanzamiento
		cooldown = 2.4,
		duracionAtaque = 1.1,
		impacto = 0.7, -- momento en que sale el orbe
		embestida = 0,
		duracionEmbestida = 0,
		salto = false,
		potenciaSalto = 0,
		knockback = 36,
		knockbackVertical = 16,
		sacudida = 0.7,
		radianesPorStud = 0.35,
		danoRespaldo = 100,
		aggro = 34,
		distanciaMinima = 9,
		proyectil = {
			velocidad = 42,
			radio = 2.6,
			tamano = 1.4,
			alcanceMax = 46,
			guiado = 1.6,
		},
	},
	-- Nv 7: trol de las cavernas (modelo importado TrolCaverna). Lento y pesado: alza la maza por encima de la
	-- cabeza y la descarga de frente. Pega muy fuerte y lanza lejos; no se aturde con los tajos.
	TrolCaverna = {
		nivel = 7,
		nombreMostrar = "Trol de las Cavernas",
		vidaMaxima = 2000,
		dano = 150,
		resistencia = 0.2,
		xp = 600,
		oro = 250,
		velocidad = 11,
		alcance = 8,
		cooldown = 2.5,
		duracionAtaque = 1.5,
		impacto = 0.95,
		embestida = 10,
		duracionEmbestida = 0.25,
		salto = false,
		potenciaSalto = 0,
		knockback = 64,
		knockbackVertical = 28,
		sacudida = 1.35,
		radianesPorStud = 0.5,
		danoRespaldo = 150,
		aggro = 32,
		pesado = true,
	},
	-- Nv 8 (tras la mision del Jinete y el Mago y el Establo): no muertos del Cementerio (mision del Cura).
	-- Esqueleto vikingo con escudo redondo y hacha: se cubre con el escudo (los golpes de frente apenas le hacen
	-- dano y suenan a metal; hay que rodearlo o esperar a que baje la guardia) y descarga hachazos en diagonal.
	EsqueletoGuerrero = {
		nivel = 8,
		nombreMostrar = "Esqueleto Guerrero",
		vidaMaxima = 2200,
		dano = 160,
		resistencia = 0.15,
		xp = 700,
		oro = 270,
		velocidad = 14,
		alcance = 6.5,
		cooldown = 1.75,
		duracionAtaque = 1.05,
		impacto = 0.62,
		embestida = 16,
		duracionEmbestida = 0.2,
		salto = false,
		potenciaSalto = 0,
		knockback = 44,
		knockbackVertical = 18,
		sacudida = 0.9,
		radianesPorStud = 0.7,
		danoRespaldo = 160,
		aggro = 36,
		guardia = {
			reduccion = 0.85,
			angulo = 70,
			duracion = 1.6,
			enfriamiento = 3.2,
			probabilidad = 0.35,
		},
	},
	-- Nv 8: esqueleto arquero. Mantiene la distancia (retrocede si te acercas), tensa el arco y dispara flechas en
	-- parabola con estela; se bloquean con el escudo o se esquivan rodando.
	EsqueletoArquero = {
		nivel = 8,
		nombreMostrar = "Esqueleto Arquero",
		vidaMaxima = 1550,
		dano = 115,
		resistencia = 0.05,
		xp = 640,
		oro = 240,
		velocidad = 14,
		alcance = 30, -- distancia de disparo
		cooldown = 2.3,
		duracionAtaque = 1.8, -- (2026-12-08) incluye la recarga: la mano va al carcaj a por otra flecha
		impacto = 0.9, -- momento en que suelta la flecha
		embestida = 0,
		duracionEmbestida = 0,
		salto = false,
		potenciaSalto = 0,
		knockback = 26,
		knockbackVertical = 10,
		sacudida = 0.5,
		radianesPorStud = 0.7,
		danoRespaldo = 115,
		aggro = 40,
		distanciaMinima = 13,
		proyectil = {
			velocidad = 80,
			radio = 1.9,
			tamano = 0.25,
			alcanceMax = 62,
			guiado = 0,
			estilo = "flecha",
			gravedad = 30,
		},
	},
}
ConfigEnemigos.TIPOS = TIPOS

-- (2026-12-23) La Parca y su cortejo. El balance, los tiempos y los clips salen de DatosPrimerJefe (generado por el
-- pipeline de Blender de diseño3d/PrimerJefe): aqui solo se traducen a ConfigTipo para que combate, IA, barras de vida y
-- animaciones los traten como a cualquier otro enemigo. El orden del encuentro lo lleva JefeCementerio (servidor).
for nombre, datos in pairs(DatosPrimerJefe.TIPOS :: { [string]: any }) do
	local cfg: any = table.clone(datos)
	local evento = (DatosPrimerJefe.EVENTOS :: any)[nombre][datos.clips[1]]
	cfg.marcas = nil
	local ritmo = datos.ritmo or 1 -- velocidad a la que reproduce sus clips de ataque
	cfg.duracionAtaque = evento.dur / ritmo
	cfg.impacto = evento.HitStart / ritmo
	if datos.impactos then
		cfg.impactos = table.create(#datos.impactos)
		for i, t in ipairs(datos.impactos) do
			cfg.impactos[i] = t / ritmo
		end
	end
	cfg.danoRespaldo = datos.dano
	cfg.aggro = 120 -- dentro de la arena siempre van a por el jugador mas cercano
	cfg.desaggro = 200
	cfg.correa = 200
	TIPOS[nombre] = cfg
end

-- (2026-12-22) Variantes de un tipo (atributo TipoAnimacion del modelo): cambian solo IA y animacion. La vida, el dano y
-- las recompensas son siempre las del tipo, que es lo que leen SistemaCombate y las barras de vida.
local VARIANTES: { [string]: ConfigTipo } = {}
do
	-- Duende Chaman: carga el orbe del baston y lanza un hechizo blanco; si te acercas, retrocede
	local chaman = table.clone(TIPOS.DuendeEspora)
	chaman.aggro = 24
	chaman.alcance = 21
	chaman.cooldown = 2.8
	chaman.duracionAtaque = 1.35
	chaman.impacto = 0.9
	chaman.embestida = 0
	chaman.duracionEmbestida = 0
	chaman.velocidad = 11
	chaman.distanciaMinima = 8
	chaman.proyectil = { velocidad = 34, radio = 2.2, tamano = 1.15, alcanceMax = 44, guiado = 1.2, estilo = "blanco", adelanto = 2.2 }
	chaman.veneno = nil -- solo envenena el contacto, no el hechizo
	VARIANTES.DuendeEspora_Variante5 = chaman
end

-- Golems (cuarzo y carbon): mismo rig (planGolem) y comportamiento pesado.
function ConfigEnemigos.esGolem(tipo: string?): boolean
	return tipo == "Golem" or tipo == "GolemCarbon"
end

-- Devuelve el tipo interno ("Arana", "Golem", "Lobo", "Bandido", "Goblin") a partir de un nombre.
function ConfigEnemigos.tipoDeNombre(nombre: string): string?
	local bajo = string.lower(nombre)
	for _, tipo in ipairs(ConfigEnemigos.ORDEN) do
		if string.find(bajo, string.lower(tipo), 1, true) then
			return tipo
		end
	end
	for alias, tipo in pairs(ALIAS) do
		if string.find(bajo, alias, 1, true) then
			return tipo
		end
	end
	return nil
end

-- Devuelve "Arana", "Golem", "Lobo", "Bandido", "Goblin" o nil.
-- Se puede forzar el tipo con el atributo TipoEnemigo en el Model.
function ConfigEnemigos.tipoDeModelo(modelo: Instance): string?
	if not modelo:IsA("Model") then
		return nil
	end
	local forzado = modelo:GetAttribute("TipoEnemigo")
	if type(forzado) == "string" and TIPOS[forzado] then
		return forzado
	end
	return ConfigEnemigos.tipoDeNombre(modelo.Name)
end

function ConfigEnemigos.obtener(tipo: string): ConfigTipo
	return TIPOS[tipo] or TIPOS.Bandido
end

-- Configuracion de un modelo concreto: la de su variante si la tiene; si no, la de su tipo
function ConfigEnemigos.obtenerDe(modelo: Instance, tipo: string): ConfigTipo
	local variante = modelo:GetAttribute("TipoAnimacion")
	return (if type(variante) == "string" then VARIANTES[tipo .. "_" .. variante] else nil) or ConfigEnemigos.obtener(tipo)
end

--------------------------------------------------------------------------------
-- (2026-12-09) BARRA DE NOMBRE / NIVEL / VIDA unica para todos los enemigos
--------------------------------------------------------------------------------
-- Cada constructor de enemigos (mapa, criaturas, golems, trol, amatista, esqueletos, SistemaCura) traia su
-- propia BillboardGui con texto escalado (borroso y de tamano variable), StudsOffset fijo (flotaba o se metia en
-- los cuernos segun el modelo) y el rotulo "Nombre · Nv N" solo si la etiqueta se llamaba igual. Ahora el
-- SERVIDOR (SistemaCombate, al registrar cada enemigo y antes de guardar su prototipo de reaparicion) sustituye
-- cualquier barra antigua por esta: tamano en pixeles con texto de tamano fijo (nitido a cualquier distancia),
-- centrada sobre lo mas alto del modelo (StudsOffsetWorldSpace, no gira con el enemigo), adornada a la pieza
-- raiz (llega con ella por StreamingEnabled) y con la vida sincronizada con Humanoid.Health / MaxHealth.
-- Estructura compatible con el codigo anterior: BarraVida > Fondo > Nombre, BarraFondo > Relleno, TextoVida.

ConfigEnemigos.NOMBRE_BARRA = "BarraVida"
ConfigEnemigos.VERSION_BARRA = 2

-- Color del rotulo segun el nivel (de un vistazo se ve si es un enemigo de tu tramo)
local COLOR_NIVEL: { [number]: Color3 } = {
	[1] = Color3.fromRGB(232, 236, 226),
	[2] = Color3.fromRGB(232, 236, 226),
	[3] = Color3.fromRGB(150, 226, 120),
	[4] = Color3.fromRGB(150, 226, 120),
	[5] = Color3.fromRGB(255, 214, 96),
	[6] = Color3.fromRGB(255, 168, 80),
	[7] = Color3.fromRGB(214, 150, 255),
	[8] = Color3.fromRGB(255, 112, 104),
}

local FUENTE_BARRA = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)

function ConfigEnemigos.raizDe(modelo: Model): BasePart?
	for _, nombre in ipairs({ "HumanoidRootPart", "Torso", "UpperTorso" }) do
		local p = modelo:FindFirstChild(nombre)
		if p and p:IsA("BasePart") then
			return p
		end
	end
	if modelo.PrimaryPart then
		return modelo.PrimaryPart
	end
	return modelo:FindFirstChildWhichIsA("BasePart", true)
end

-- Altura (sobre la raiz) de lo mas alto VISIBLE del modelo: cabeza, cuernos, cristales...
local function alturaSobreRaiz(modelo: Model, raiz: BasePart): number
	local tope = -math.huge
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.9 then
			local cf, t = d.CFrame, d.Size
			local medio = (math.abs(cf.RightVector.Y) * t.X + math.abs(cf.UpVector.Y) * t.Y + math.abs(cf.LookVector.Y) * t.Z) / 2
			tope = math.max(tope, cf.Position.Y + medio)
		end
	end
	if tope == -math.huge then
		return 3
	end
	return math.clamp(tope - raiz.Position.Y, 1, 20)
end

local function esBarraAntigua(bb: Instance): boolean
	return bb:FindFirstChild("Relleno", true) ~= nil or bb:FindFirstChild("TextoVida", true) ~= nil
end

function ConfigEnemigos.rotulo(modelo: Model): string
	local tipo = ConfigEnemigos.tipoDeModelo(modelo)
	local cfg = tipo and TIPOS[tipo]
	if not cfg then
		return modelo.Name
	end
	return string.format("%s · Nv %d", cfg.nombreMostrar, cfg.nivel)
end

-- Actualiza relleno, color y "X / Y" de la barra del modelo (la estandar o una antigua con la misma estructura)
function ConfigEnemigos.actualizarBarraVida(modelo: Model, humanoid: Humanoid)
	local maximo = math.max(1, humanoid.MaxHealth)
	local vida = math.clamp(humanoid.Health, 0, maximo)
	local fraccion = vida / maximo
	local color = if fraccion > 0.5
		then Color3.fromRGB(88, 212, 92)
		elseif fraccion > 0.25 then Color3.fromRGB(240, 185, 60)
		else Color3.fromRGB(226, 76, 76)
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("Frame") and d.Name == "Relleno" and d:FindFirstAncestorOfClass("BillboardGui") then
			d.Size = UDim2.fromScale(fraccion, 1)
			d.BackgroundColor3 = color
		elseif d:IsA("TextLabel") and d.Name == "TextoVida" and d:FindFirstAncestorOfClass("BillboardGui") then
			d.Text = string.format("%d / %d", math.ceil(vida), math.ceil(maximo))
		end
	end
end

-- Sustituye las barras antiguas por la estandar (idempotente: si ya esta, solo la recoloca y la rotula).
function ConfigEnemigos.asegurarBarraVida(modelo: Model, humanoid: Humanoid?): BillboardGui?
	local raiz = ConfigEnemigos.raizDe(modelo)
	if not raiz then
		return nil
	end
	local actual: BillboardGui? = nil
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BillboardGui") then
			if d:GetAttribute("BarraEstandar") == ConfigEnemigos.VERSION_BARRA and d.Parent == raiz and not actual then
				actual = d
			elseif d:GetAttribute("BarraEstandar") ~= nil or esBarraAntigua(d) then
				d:Destroy()
			end
		end
	end

	local tipo = ConfigEnemigos.tipoDeModelo(modelo)
	local cfg = tipo and TIPOS[tipo]
	local colorNombre = if cfg then COLOR_NIVEL[math.clamp(cfg.nivel, 1, 8)] else COLOR_NIVEL[1]
	local altura = alturaSobreRaiz(modelo, raiz) + 1.3

	local bb = actual
	if not bb then
		local nuevo = Instance.new("BillboardGui")
		nuevo.Name = ConfigEnemigos.NOMBRE_BARRA
		nuevo.Size = UDim2.fromOffset(178, 40)
		nuevo.AlwaysOnTop = false
		nuevo.LightInfluence = 0
		nuevo.MaxDistance = 90
		nuevo.ClipsDescendants = false
		nuevo:SetAttribute("BarraEstandar", ConfigEnemigos.VERSION_BARRA)

		local fondo = Instance.new("Frame")
		fondo.Name = "Fondo"
		fondo.Size = UDim2.fromScale(1, 1)
		fondo.BackgroundTransparency = 1
		fondo.Parent = nuevo

		local nombre = Instance.new("TextLabel")
		nombre.Name = "Nombre"
		nombre.BackgroundTransparency = 1
		nombre.Size = UDim2.new(1, 0, 0, 18)
		nombre.FontFace = FUENTE_BARRA
		nombre.TextSize = 15
		nombre.TextStrokeTransparency = 0.15
		nombre.TextStrokeColor3 = Color3.fromRGB(12, 8, 6)
		nombre.TextXAlignment = Enum.TextXAlignment.Center
		nombre.TextTruncate = Enum.TextTruncate.AtEnd
		nombre.Parent = fondo

		local barraBg = Instance.new("Frame")
		barraBg.Name = "BarraFondo"
		barraBg.AnchorPoint = Vector2.new(0.5, 0)
		barraBg.Position = UDim2.new(0.5, 0, 0, 21)
		barraBg.Size = UDim2.new(1, -18, 0, 15)
		barraBg.BackgroundColor3 = Color3.fromRGB(26, 16, 14)
		barraBg.BackgroundTransparency = 0.1
		barraBg.BorderSizePixel = 0
		barraBg.Parent = fondo
		local esquina = Instance.new("UICorner")
		esquina.CornerRadius = UDim.new(0, 4)
		esquina.Parent = barraBg
		local borde = Instance.new("UIStroke")
		borde.Color = Color3.fromRGB(8, 6, 5)
		borde.Thickness = 1.5
		borde.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		borde.Parent = barraBg

		local relleno = Instance.new("Frame")
		relleno.Name = "Relleno"
		relleno.Size = UDim2.fromScale(1, 1)
		relleno.BackgroundColor3 = Color3.fromRGB(88, 212, 92)
		relleno.BorderSizePixel = 0
		relleno.Parent = barraBg
		local esquinaR = Instance.new("UICorner")
		esquinaR.CornerRadius = UDim.new(0, 4)
		esquinaR.Parent = relleno
		local brillo = Instance.new("UIGradient")
		brillo.Rotation = 90
		brillo.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.5, 0.05),
			NumberSequenceKeypoint.new(1, 0.35),
		})
		brillo.Parent = relleno

		local texto = Instance.new("TextLabel")
		texto.Name = "TextoVida"
		texto.BackgroundTransparency = 1
		texto.Size = UDim2.fromScale(1, 1)
		texto.FontFace = FUENTE_BARRA
		texto.TextSize = 12
		texto.TextColor3 = Color3.fromRGB(255, 255, 255)
		texto.TextStrokeTransparency = 0.25
		texto.ZIndex = 3
		texto.Parent = barraBg

		nuevo.Parent = raiz
		bb = nuevo
	end

	local barra = bb :: BillboardGui
	barra.Adornee = raiz
	barra.StudsOffset = Vector3.zero
	barra.StudsOffsetWorldSpace = Vector3.new(0, altura, 0)
	barra.Enabled = true
	local nombre = barra:FindFirstChild("Nombre", true)
	if nombre and nombre:IsA("TextLabel") then
		nombre.Text = ConfigEnemigos.rotulo(modelo)
		nombre.TextColor3 = colorNombre
	end
	if humanoid then
		ConfigEnemigos.actualizarBarraVida(modelo, humanoid)
	end
	return barra
end

--------------------------------------------------------------------------------
-- (2026-12-12) MUNECO DE PRUEBA (Training Dummy) del puesto del Cazador
--------------------------------------------------------------------------------
-- NO es un enemigo: no esta en TIPOS ni tiene Humanoid (no muere, no entra en IAEnemigos, misiones, botin ni
-- retratos). Lo construye ServerStorage.HerramientasMapa.ColocarMunecoPrueba en
-- Workspace.MapaMedieval.ZonaCazador.MunecoPrueba_Cazador con el tag ETIQUETA y el atributo ATRIBUTO = true.
-- SistemaCombate lo golpea con todas las armas (dano exacto del arma, sin resistencia), cuenta la tanda de cada
-- jugador y envia ReaccionCombate { tipo = "golpe", muneco = true, ... }; ReaccionesCombate lo balancea (muelles
-- sobre los Motor6D JuntaPoste / JuntaBrazos / JuntaCabeza), suelta paja y muestra el dano.
ConfigEnemigos.MUNECO_PRUEBA = {
	ETIQUETA = "MunecoPrueba", -- tag de CollectionService
	ATRIBUTO = "EsMunecoPrueba", -- atributo booleano del Model
	NOMBRE = "MunecoPrueba_Cazador",
	NOMBRE_MOSTRAR = "Muñeco de entrenamiento",
	HITBOX = "HitboxMuneco", -- pieza anclada e invisible: centro del golpe en el servidor
	VENTANA_TANDA = 6, -- s sin golpear que cierran la tanda (golpes / dano total / DPS)
	-- Empuje relativo de cada arma para el balanceo (la espada = 1)
	FUERZA_ARMA = { espada = 1, hacha = 1.45, maza = 2.2, arco = 0.65, baculo = 1.25, guadana = 1.6 } :: { [string]: number },
	COLOR_PAJA = Color3.fromRGB(232, 200, 112),
	COLOR_PAJA_OSCURA = Color3.fromRGB(184, 146, 72),
	COLOR_ARPILLERA = Color3.fromRGB(176, 140, 92),
}

-- Model del muneco de prueba al que pertenece `inst` (una pieza o el propio Model), o nil
function ConfigEnemigos.munecoDe(inst: Instance?): Model?
	local actual = inst
	while actual and actual ~= workspace do
		if actual:IsA("Model") and actual:GetAttribute(ConfigEnemigos.MUNECO_PRUEBA.ATRIBUTO) == true then
			return actual
		end
		actual = actual.Parent
	end
	return nil
end

return ConfigEnemigos
