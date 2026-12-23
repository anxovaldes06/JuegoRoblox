--!strict
-- Progresion (ReplicatedStorage.Progresion, 2026-12-09): formulas UNICAS de la progresion del jugador, para que
-- el servidor (EstadisticasJugador, SistemaCombate) y la interfaz (HUDMisionNivel, PanelAtributos) muestren y
-- apliquen exactamente lo mismo.
--
-- Rebalanceo 2026-12-09:
--   * XP para subir del nivel N al N+1: 120*N + 6*N^2 (redondeado a 5). Antes 150*N (lineal): el principio era
--     lento y a partir del nivel 9 bastaban 3-4 bajas por nivel. Ahora hacen falta ~4-8 bajas del enemigo de tu
--     tramo en toda la curva (Nv1 125 XP, Nv5 750, Nv10 1800, Nv15 3150, Nv20 4800).
--   * Vida maxima: 100 + 15 por nivel + 25 por punto de Vida (sin cambios).
--   * Estamina maxima: 100 + 10 por punto de Estamina (sin cambios; empieza en 110).
--   * Defensa (2026-12-23): rendimientos decrecientes. Reduccion = D / (D + 50), con D = Defensa - 1, tope 60%. Cada punto
--     vale siempre lo mismo: +2% de vida efectiva. Antes 3% lineal con tope en 21 de Defensa: a media partida la
--     armadura de hierro ya daba el maximo, reforzarla no servia y todos los enemigos altos pegaban igual de flojo.
--         Defensa 10 -> 15%   20 -> 28%   30 -> 37%   45 -> 47%   60 -> 54%   76 -> 60% (tope)
--     Con el equipo de su tramo, cualquier enemigo tumba al jugador en 3,5-5,5 golpes en toda la partida.
--   * Refuerzo de armadura (Herrero): maximo Nv.10 por pieza, como las armas.

local Progresion = {}

Progresion.DEFENSA_MITAD = 50 -- puntos con los que se reduce el dano a la mitad
Progresion.MITIGACION_MAXIMA = 0.6
Progresion.NIVEL_MAX_REFUERZO = 10 -- refuerzo de cada pieza de armadura en la Herreria

function Progresion.xpParaSubir(nivel: number): number
	local n = math.max(1, math.floor(nivel))
	return math.floor((120 * n + 6 * n * n) / 5 + 0.5) * 5
end

function Progresion.vidaMaxima(nivel: number, puntosVida: number): number
	return 100 + (math.max(1, nivel) - 1) * 15 + (math.max(1, puntosVida) - 1) * 25
end

function Progresion.estaminaMaxima(puntosEstamina: number): number
	return 100 + math.max(1, puntosEstamina) * 10
end

-- Fraccion del dano que absorbe la Defensa total (Perfil.Defensa minimo 1 + armadura equipada)
function Progresion.mitigacion(defensaTotal: number): number
	local d = math.max(0, defensaTotal - 1)
	return math.min(Progresion.MITIGACION_MAXIMA, d / (d + Progresion.DEFENSA_MITAD))
end

-- (2026-12-12) EFECTOS DE NIVEL MAXIMO (Nv.10) de las armas: los aplica SistemaCombate en cada impacto (tambien
-- sobre el Muneco de prueba, que los registra sin morir), ReaccionesCombate los dibuja e IAEnemigos respeta el
-- ralentizado. Balance (ganancia de dano sostenida contra UN objetivo):
--   espada  Chispazo          0% de dano, control: -40% velocidad y ataques x1.35 mas lentos durante 1 s
--   maza    Quemadura         ~+10% sostenido (3 s de fuego, 10% del golpe por segundo; se refresca, no se acumula)
--   hacha   Escarcha          +12% (el objetivo recibe +12% de dano de TODO durante 3 s: tambien ayuda al grupo)
--   arco    Flecha espectral  ~+20% (cada 3a flecha seguida al mismo objetivo hace +60%)
--   baculo  Vortice arcano    +20% a un objetivo (2 pulsos del 10%) y mas contra grupos (radio 7)
--   guadana Cosecha de almas  0% de dano: cada golpe de filo cura el 3% de la vida maxima (2026-12-23)
Progresion.NIVEL_EFECTO_ARMA = 10
Progresion.CAMPO_NIVEL_ARMA = {
	espada = "Afilado",
	maza = "NivelMaza",
	hacha = "NivelHacha",
	arco = "NivelArco",
	baculo = "NivelBaculo",
	guadana = "NivelGuadana",
} :: { [string]: string }
Progresion.EFECTOS_NV10 = {
	espada = { nombre = "Chispazo", duracion = 1.0, ralentizar = 0.4, ralentizarPesado = 0.2, enfriamientoAtaques = 1.35,
		texto = "Nv.10 Chispazo: ralentiza al enemigo un 40% durante 1 s" },
	maza = { nombre = "Quemadura", porTick = 0.10, ticks = 3, intervalo = 1.0,
		texto = "Nv.10 Quemadura: 3 s de fuego (10% del golpe por segundo)" },
	hacha = { nombre = "Escarcha", vulnerable = 0.12, duracion = 3.0,
		texto = "Nv.10 Escarcha: el enemigo recibe +12% de daño durante 3 s" },
	arco = { nombre = "Flecha espectral", cadaN = 3, ventana = 6.0, extra = 0.6,
		texto = "Nv.10 Flecha espectral: cada 3ª flecha seguida hace +60%" },
	baculo = { nombre = "Vórtice arcano", radio = 7, pulsos = 2, porPulso = 0.10, duracion = 1.6,
		texto = "Nv.10 Vórtice arcano: 2 pulsos del 10% en área" },
	guadana = { nombre = "Cosecha de almas", cura = 0.03,
		texto = "Nv.10 Cosecha de almas: cada golpe de filo cura el 3% de tu vida" },
}

-- (2026-12-23) MISIONES DE HISTORIA: nivel recomendado (lo ensenan los dialogos y la guia del HUD) y recompensa al
-- entregarlas, a la altura de una fase del contrato de su tramo. Antes solo abrian tiendas o daban el Libro.
Progresion.MISIONES = {
	Demoledor = { nivel = 3, oro = 150, xp = 350 },
	JineteMago = { nivel = 11, oro = 500, xp = 1800 },
	Cura = { nivel = 13, oro = 600, xp = 2200 },
	Parca = { nivel = 15, oro = 0, xp = 0 }, -- su botin lo da JefeCementerio
} :: { [string]: { nivel: number, oro: number, xp: number } }

function Progresion.textoRecompensa(mision: string): string
	local m = Progresion.MISIONES[mision]
	return string.format("+%d Oro y +%d XP", m.oro, m.xp)
end

-- Solo servidor: suma la recompensa a leaderstats
function Progresion.pagarMision(player: Player, mision: string)
	local m = Progresion.MISIONES[mision]
	local stats = player:FindFirstChild("leaderstats")
	for nombre, cantidad in pairs({ Oro = m.oro, XP = m.xp }) do
		local v = stats and stats:FindFirstChild(nombre)
		if v and v:IsA("IntValue") then
			v.Value += cantidad
		end
	end
end

return Progresion
