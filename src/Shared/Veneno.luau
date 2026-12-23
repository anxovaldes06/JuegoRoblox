--!strict
-- Veneno (ModuleScript en ReplicatedStorage, 2026-12-23): contrato COMPARTIDO del veneno que contagian los enemigos con
-- cfg.veneno en ConfigEnemigos (los Duendes de Esporas) al golpear cuerpo a cuerpo.
--   * Servidor: ServerScriptService.VenenoJugador lleva el tiempo y el dano, y publica los atributos del Player.
--   * Cliente: EfectoVeneno dibuja postura, burbujas, numeros y tinte; HUDMisionNivel muestra la cuenta atras.

local Workspace = game:GetService("Workspace")

export type ConfigVeneno = {
	duracion: number, -- segundos; otro golpe lo renueva entero, no se acumula
	intervalo: number, -- segundos entre dos danos
	porcentaje: number, -- fraccion de la vida maxima por dano (ignora escudo, Defensa y armadura)
}

local Veneno = {}

Veneno.ATR_FIN = "VenenoFin" -- number: Workspace:GetServerTimeNow() en que acaba; nil = sin veneno
Veneno.ATR_GOLPE = "VenenoGolpe" -- Vector2(seq, dano): cambia con cada dano recibido
Veneno.COLOR = Color3.fromRGB(128, 226, 74)

-- Segundos que le quedan de veneno a un jugador (0 si no esta envenenado)
function Veneno.restante(jugador: Player): number
	local fin = jugador:GetAttribute(Veneno.ATR_FIN)
	if type(fin) ~= "number" then
		return 0
	end
	return math.max(0, fin - Workspace:GetServerTimeNow())
end

return Veneno
