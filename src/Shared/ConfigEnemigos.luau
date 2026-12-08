--!strict
-- ConfigEnemigos: configuracion compartida (servidor y cliente) de la IA, las animaciones procedurales
-- y el BALANCE de los enemigos. Es la unica fuente de verdad de vida, dano, resistencia y recompensas:
-- SistemaCombate lee de aqui la vida maxima (la aplica al registrar cada enemigo), el dano por golpe,
-- la resistencia al dano y la XP / Oro por baja; IAEnemigos lee la velocidad y la cadencia.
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
}

export type ConfigProyectil = {
	velocidad: number, -- studs/s
	radio: number, -- radio de impacto alrededor del proyectil
	tamano: number, -- diametro visible
	alcanceMax: number, -- distancia maxima que recorre antes de disiparse
	guiado: number, -- cuanto corrige la direccion hacia el objetivo (por segundo, 0 = recto)
	estilo: string?, -- (2026-12-07) "orbe" (por defecto, orbe de amatista) o "flecha" (flecha con estela y parabola)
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

local ConfigEnemigos = {}

ConfigEnemigos.ETIQUETA = "EnemigoIA" -- tag de CollectionService que usa el cliente
ConfigEnemigos.RADIO_AGGRO = 35
ConfigEnemigos.RADIO_DESAGGRO = 55
ConfigEnemigos.CORREA_SPAWN = 85 -- distancia maxima al spawn antes de abandonar la persecucion
ConfigEnemigos.TICK_IA = 0.1
ConfigEnemigos.TOLERANCIA_IMPACTO = 2.0
ConfigEnemigos.ALTURA_MAXIMA_ATAQUE = 7
ConfigEnemigos.CURAR_AL_REGRESAR = true
ConfigEnemigos.DISTANCIA_ANIMACION = 200 -- el cliente no anima enemigos mas lejos que esto

-- Orden de deteccion por nombre de modelo (no cambiar: "Golem" antes que el resto, etc.).
-- "GolemCarbon" va antes que "Golem" porque su nombre lo contiene.
ConfigEnemigos.ORDEN = {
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
}

-- Otros nombres que identifican a un tipo (en minusculas).
local ALIAS: { [string]: string } = {
	duende = "Goblin",
	["araña"] = "Arana",
}

local TIPOS: { [string]: ConfigTipo } = {
	-- Nv 1: enemigo inicial. Pega lo bastante como para que haya que alzar el escudo y rodar.
	Goblin = {
		nivel = 1,
		nombreMostrar = "Duende",
		vidaMaxima = 165,
		dano = 23,
		resistencia = 0,
		xp = 30,
		oro = 14,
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
		danoRespaldo = 23,
		aggro = 30,
	},
	-- Nv 2: humanoide tactico. Mas vida y dano, ataques mas rapidos y embestida mas larga.
	Bandido = {
		nivel = 2,
		nombreMostrar = "Bandido",
		vidaMaxima = 300,
		dano = 33,
		resistencia = 0,
		xp = 55,
		oro = 27,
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
		danoRespaldo = 33,
		aggro = 38,
	},
	-- Nv 3: rapida y letal. Mucha movilidad, embestida larga y alcance mayor: castiga quedarse quieto.
	Arana = {
		nivel = 3,
		nombreMostrar = "Araña",
		vidaMaxima = 360,
		dano = 42,
		resistencia = 0,
		xp = 85,
		oro = 42,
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
		danoRespaldo = 42,
		aggro = 40,
	},
	-- Nv 4: depredador de elite. Gran reserva de vida, dano muy alto y presion constante.
	Lobo = {
		nivel = 4,
		nombreMostrar = "Lobo",
		vidaMaxima = 540,
		dano = 54,
		resistencia = 0.1,
		xp = 140,
		oro = 67,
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
		danoRespaldo = 54,
		aggro = 45,
	},
	-- Nv 5: jefe / tanque final. Vida masiva, golpes devastadores y lentos, 30% de resistencia.
	Golem = {
		nivel = 5,
		nombreMostrar = "Gólem de Cuarzo",
		vidaMaxima = 1500,
		dano = 90,
		resistencia = 0.3,
		xp = 350,
		oro = 175,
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
		vidaMaxima = 1950,
		dano = 105,
		resistencia = 0.35,
		xp = 500,
		oro = 252,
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
		danoRespaldo = 105,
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
		vidaMaxima = 2400,
		dano = 110,
		resistencia = 0.25,
		xp = 650,
		oro = 320,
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
		danoRespaldo = 110,
		aggro = 30,
		radioArea = 9,
	},
	-- Nv 7: espiritu fantasmal de amatista (modelo importado EspirituAmatista.glb). Mago: se queda a media
	-- distancia, carga un orbe de amatista (ReaccionCombate "conjuro") y lo lanza; el orbe persigue un poco
	-- al objetivo y se puede bloquear con el escudo o esquivar rodando. Si te acercas, retrocede.
	EspirituAmatista = {
		nivel = 7,
		nombreMostrar = "Espíritu Amatista",
		vidaMaxima = 1600,
		dano = 75,
		resistencia = 0.15,
		xp = 600,
		oro = 300,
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
		danoRespaldo = 75,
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
		vidaMaxima = 2600,
		dano = 125,
		resistencia = 0.2,
		xp = 700,
		oro = 340,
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
		danoRespaldo = 125,
		aggro = 32,
		pesado = true,
	},
	-- Nv 8 (tras la mision del Jinete y el Mago y el Establo): no muertos del Cementerio (mision del Cura).
	-- Esqueleto vikingo con escudo redondo y hacha: se cubre con el escudo (los golpes de frente apenas le hacen
	-- dano y suenan a metal; hay que rodearlo o esperar a que baje la guardia) y descarga hachazos en diagonal.
	EsqueletoGuerrero = {
		nivel = 8,
		nombreMostrar = "Esqueleto Guerrero",
		vidaMaxima = 2300,
		dano = 115,
		resistencia = 0.15,
		xp = 760,
		oro = 360,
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
		danoRespaldo = 115,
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
		vidaMaxima = 1500,
		dano = 80,
		resistencia = 0.05,
		xp = 700,
		oro = 330,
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
		danoRespaldo = 80,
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

return ConfigEnemigos
