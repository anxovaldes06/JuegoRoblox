--!strict
-- ConfigEnemigos: configuracion compartida (servidor y cliente) de la IA y de las
-- animaciones procedurales de Arana, Golem, Lobo y Bandido.
-- El dano base NO se define aqui: lo sigue decidiendo SistemaCombate (RECOMPENSAS_ENEMIGO).

export type ConfigTipo = {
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
	danoRespaldo: number, -- solo se usa si SistemaCombate no responde
	aggro: number?, -- radio de aggro propio (opcional)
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

ConfigEnemigos.ORDEN = { "Arana", "Golem", "Lobo", "Bandido", "Goblin" }

local TIPOS: { [string]: ConfigTipo } = {
	Arana = {
		velocidad = 14,
		alcance = 6,
		cooldown = 1.6,
		duracionAtaque = 0.9,
		impacto = 0.45,
		embestida = 26,
		duracionEmbestida = 0.2,
		salto = false,
		potenciaSalto = 0,
		knockback = 36,
		knockbackVertical = 14,
		sacudida = 0.5,
		radianesPorStud = 1.1,
		danoRespaldo = 12,
	},
	Golem = {
		velocidad = 8,
		alcance = 7,
		cooldown = 2.6,
		duracionAtaque = 1.4,
		impacto = 0.85,
		embestida = 0,
		duracionEmbestida = 0,
		salto = false,
		potenciaSalto = 0,
		knockback = 58,
		knockbackVertical = 26,
		sacudida = 1.0,
		radianesPorStud = 0.55,
		danoRespaldo = 28,
	},
	Lobo = {
		velocidad = 19,
		alcance = 6,
		cooldown = 1.3,
		duracionAtaque = 0.8,
		impacto = 0.38,
		embestida = 30,
		duracionEmbestida = 0.2,
		salto = true,
		potenciaSalto = 30,
		knockback = 40,
		knockbackVertical = 16,
		sacudida = 0.6,
		radianesPorStud = 0.6,
		danoRespaldo = 16,
	},
	Bandido = {
		velocidad = 15,
		alcance = 5.5,
		cooldown = 1.4,
		duracionAtaque = 0.85,
		impacto = 0.42,
		embestida = 14,
		duracionEmbestida = 0.15,
		salto = false,
		potenciaSalto = 0,
		knockback = 32,
		knockbackVertical = 12,
		sacudida = 0.45,
		radianesPorStud = 0.75,
		danoRespaldo = 14,
	},
	Goblin = {
		velocidad = 13,
		alcance = 5,
		cooldown = 1.5,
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
		danoRespaldo = 13,
		aggro = 30,
	},
}
ConfigEnemigos.TIPOS = TIPOS

-- Devuelve "Arana", "Golem", "Lobo", "Bandido" o nil.
-- Se puede forzar el tipo con el atributo TipoEnemigo en el Model.
function ConfigEnemigos.tipoDeModelo(modelo: Instance): string?
	if not modelo:IsA("Model") then
		return nil
	end
	local forzado = modelo:GetAttribute("TipoEnemigo")
	if type(forzado) == "string" and TIPOS[forzado] then
		return forzado
	end
	local nombre = string.lower(modelo.Name)
	for _, tipo in ipairs(ConfigEnemigos.ORDEN) do
		if string.find(nombre, string.lower(tipo), 1, true) then
			return tipo
		end
	end
	return nil
end

function ConfigEnemigos.obtener(tipo: string): ConfigTipo
	return TIPOS[tipo] or TIPOS.Bandido
end

return ConfigEnemigos