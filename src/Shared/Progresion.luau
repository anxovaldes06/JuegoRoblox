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
--   * Defensa: 3% menos de dano por punto por encima de 1, tope 60% (antes 4% y 65%: con la armadura de hierro
--     se llegaba al tope y los enemigos de alto nivel dejaban de ser una amenaza).

local Progresion = {}

Progresion.MITIGACION_POR_PUNTO = 0.03
Progresion.MITIGACION_MAXIMA = 0.6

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
	return math.min(Progresion.MITIGACION_MAXIMA, math.max(0, defensaTotal - 1) * Progresion.MITIGACION_POR_PUNTO)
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

return Progresion
