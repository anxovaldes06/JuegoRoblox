--!strict
-- MisionMinero (ModuleScript en ReplicatedStorage, 2026-12-22): contrato COMPARTIDO de la cadena de mision del Demoledor
-- (NPC_Demoledor) y los Duendes de Esporas de Mushroom Forest. Aqui estan todos los nombres (campos del Perfil,
-- atributos, remote, ids de dialogo) y la regla de quien ve a cada duende; la logica la lleva el servidor en
-- ServerScriptService.MisionMineroService.
--
-- ESTADOS (Perfil.MisionMinero, IntValue 0..4; atributo MisionMineroEstado del Player con el nombre):
--   0 NoIniciada              -> los duendes no estan; la tienda del Demoledor esta bloqueada
--   1 EnCurso_Caza            -> estan los que le faltan a ese jugador; no reaparecen para quien ya los derroto
--   2 ListaParaReclamarSeta   -> los 5 derrotados; el Duende Rey devuelve la seta
--   3 ConSeta_PendienteEntrega-> lleva la Seta misteriosa
--   4 Completada              -> tienda desbloqueada y duendes con reaparicion ilimitada
--
-- MODELO MULTIJUGADOR: hay UNA instancia de cada duende (1..5) por servidor, compartida por los jugadores que la
-- necesitan. Cada jugador lleva su propio progreso (mascara de bits). Para quien no debe verla, el servidor no deja que
-- la ataque ni que ella le ataque (visiblePara, en IAEnemigos y SistemaCombate) y su cliente la oculta
-- (VisibilidadDuendes).

local MisionMinero = {}

MisionMinero.TOTAL = 5
MisionMinero.TODOS = 31 -- mascara con los 5 bits

MisionMinero.ESTADO = {
	NoIniciada = 0,
	EnCurso_Caza = 1,
	ListaParaReclamarSeta = 2,
	ConSeta_PendienteEntrega = 3,
	Completada = 4,
}

local NOMBRE_ESTADO: { [number]: string } = {}
for nombre, valor in pairs(MisionMinero.ESTADO) do
	NOMBRE_ESTADO[valor] = nombre
end

-- IntValues del Perfil (EstadisticasJugador)
MisionMinero.CAMPO_ESTADO = "MisionMinero"
MisionMinero.CAMPO_DERROTADOS = "DuendesEsporaDerrotados"
MisionMinero.CAMPO_SETA = "TieneSetaMisteriosa"

-- Atributos del Player (los publica el servidor)
MisionMinero.ATR_ESTADO = "MisionMineroEstado" -- nombre del estado
MisionMinero.ATR_DERROTADOS = "MisionMineroDerrotados" -- mascara de bits
MisionMinero.ATR_EFECTO = "EfectoSetaActivo" -- true mientras dura el mareo
MisionMinero.ATR_ANIM_SETA = "AnimSeta" -- secuencia: cambia cada vez que muerde la seta (AnimacionJugadores)

-- Atributos de los modelos
MisionMinero.ATR_ES_DUENDE = "EsDuendeEsporaMision"
MisionMinero.ATR_ID_DUENDE = "IdDuendeEspora" -- "DuendeEspora_1".."DuendeEspora_5"
MisionMinero.ATR_ANIMACION = "TipoAnimacion" -- "Variante1".."Variante5"
MisionMinero.ATR_ES_REY = "EsDuendeRey"
MisionMinero.ATR_REQUISITO_TIENDA = "TiendaRequiereMision" -- = "MisionMinero" en NPC_Demoledor
MisionMinero.ETIQUETA_DUENDE = "DuendeEsporaMision" -- CollectionService

MisionMinero.TIPO_ENEMIGO = "DuendeEspora" -- ConfigEnemigos
MisionMinero.PREFIJO_DUENDE = "DuendeEspora_"

-- Unico remote nuevo (cliente -> servidor). Aceptar, reclamar y entregar van por AbrirDialogoNPC / ContinuarDialogoNPC.
MisionMinero.REMOTE_USAR_SETA = "UsarSetaMisteriosa"

-- Dialogos (campo id de AbrirDialogoNPC / ContinuarDialogoNPC)
MisionMinero.DIALOGO_MINERO = "Minero"
MisionMinero.DIALOGO_REY = "DuendeRey"

-- Seta misteriosa
MisionMinero.SETA = "SetaMisteriosa"
MisionMinero.DURACION_EFECTO = 15 -- s; volver a usarla lo renueva a 15 (no se acumula)
MisionMinero.ENFRIAMIENTO_SETA = 2.4 -- s entre dos usos (= AnimacionesExtra.DURACION_SETA: no se corta el mordisco)

function MisionMinero.nombreEstado(estado: number): string
	return NOMBRE_ESTADO[estado] or "NoIniciada"
end

function MisionMinero.bitDe(id: number): number
	return bit32.lshift(1, id - 1)
end

function MisionMinero.derrotado(mascara: number, id: number): boolean
	return bit32.btest(mascara, MisionMinero.bitDe(id))
end

function MisionMinero.contar(mascara: number): number
	local n = 0
	for id = 1, MisionMinero.TOTAL do
		if MisionMinero.derrotado(mascara, id) then
			n += 1
		end
	end
	return n
end

function MisionMinero.nombreDuende(id: number): string
	return MisionMinero.PREFIJO_DUENDE .. id
end

-- 1..5 si el modelo es un duende de la mision; nil si no lo es
function MisionMinero.idDe(modelo: Instance): number?
	if modelo:GetAttribute(MisionMinero.ATR_ES_DUENDE) ~= true then
		return nil
	end
	local texto = modelo:GetAttribute(MisionMinero.ATR_ID_DUENDE)
	return if type(texto) == "string" then tonumber(string.match(texto, "_(%d+)$")) else nil
end

-- El jugador necesita (y por tanto ve) al duende `id`
function MisionMinero.necesita(player: Player, id: number): boolean
	local estado = player:GetAttribute(MisionMinero.ATR_ESTADO)
	if estado == "Completada" then
		return true
	end
	if estado ~= "EnCurso_Caza" then
		return false
	end
	local mascara = player:GetAttribute(MisionMinero.ATR_DERROTADOS)
	return not MisionMinero.derrotado(if type(mascara) == "number" then mascara else 0, id)
end

-- Puede ver, atacar y ser atacado por `modelo`. Siempre true si no es un duende de la mision.
-- (2026-12-23) Un modelo Invulnerable (La Parca y su cortejo fuera de su turno) no ataca ni se puede fijar o danar.
function MisionMinero.visiblePara(player: Player, modelo: Instance): boolean
	if modelo:GetAttribute("Invulnerable") == true then
		return false
	end
	local id = MisionMinero.idDe(modelo)
	return id == nil or MisionMinero.necesita(player, id)
end

return MisionMinero
