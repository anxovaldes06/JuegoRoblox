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

return Progresion
