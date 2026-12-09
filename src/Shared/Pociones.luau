--!strict
-- Pociones (ReplicatedStorage.Pociones, 2026-12-09): definicion UNICA de las pociones consumibles.
--
-- La usan el servidor (SistemaEconomia: uso y huecos; SistemaComercianteClandestino: venta; SistemaCombate:
-- efectos de los buffs) y los clientes (BarraPociones, HUDMisionNivel, MenuNPCs).
--
--   * Curacion  -> Perfil.Pociones          (Mercader). Cura al instante.
--   * Estamina  -> Perfil.PocionesEstamina  (Comerciante Clandestino). Buff: atacar, alzar/sostener el escudo,
--                  rodar y disparar cuestan menos estamina.
--   * Fuerza    -> Perfil.PocionesFuerza    (Comerciante Clandestino). Buff: mas dano con cualquier arma.
--   * Defensa   -> Perfil.PocionesDefensa   (Comerciante Clandestino). Buff: menos dano recibido (se aplica
--                  despues del escudo y de la Defensa/armadura).
--
-- Buffs: el servidor publica en el Player el atributo `atributo` = instante de FIN en tiempo de servidor
-- (Workspace:GetServerTimeNow()). Cualquiera puede saber si esta activo y cuanto le queda sin remotes. Al
-- caducar o al morir el servidor pone el atributo a nil.
--
-- Huecos: 4 huecos configurables (Perfil.HuecoPocion1..4 = codigo de la pocion, 0 = vacio) y el hueco
-- activo (Perfil.HuecoPocionActivo 1..4). Se guardan en el DataStore del Perfil (EstadisticasJugador).

local Workspace = game:GetService("Workspace")

local Pociones = {}

export type Definicion = {
	id: string,
	codigo: number,
	campo: string, -- IntValue del Perfil con la cantidad
	nombre: string,
	corto: string, -- texto del HUD y de la barra
	descripcion: string,
	efectoTexto: string,
	icono: string, -- MedievalUI.modeloMaterial(icono)
	color: Color3,
	precio: number, -- Oro
	maximo: number, -- tope en el inventario
	enfriamiento: number, -- s entre dos usos de ESTE tipo
	duracion: number?, -- s del buff (nil = instantanea)
	efecto: number?, -- factor del buff (ver cada tipo)
	atributo: string?, -- atributo del Player con el fin del buff
	tienda: string, -- NPC que la vende
}

Pociones.HUECOS = 4
Pociones.CAMPOS_HUECO = { "HuecoPocion1", "HuecoPocion2", "HuecoPocion3", "HuecoPocion4" }
Pociones.CAMPO_ACTIVO = "HuecoPocionActivo"
-- Configuracion inicial de los huecos (tambien para los perfiles guardados antes de existir): una de cada
Pociones.HUECOS_POR_DEFECTO = { 1, 2, 3, 4 }

Pociones.ORDEN = { "Curacion", "Estamina", "Fuerza", "Defensa" }

Pociones.DEF = {
	Curacion = {
		id = "Curacion",
		codigo = 1,
		campo = "Pociones",
		nombre = "Poción de Curación",
		corto = "Curación",
		descripcion = "Cura al instante el 45% de tu vida máxima (mínimo 70 PV).",
		efectoTexto = "+45% PV al instante",
		icono = "PocionCuracion",
		color = Color3.fromRGB(226, 78, 92),
		precio = 60,
		maximo = 20,
		enfriamiento = 6,
		tienda = "Mercader",
	},
	Estamina = {
		id = "Estamina",
		codigo = 2,
		campo = "PocionesEstamina",
		nombre = "Poción de Reducción de Estamina",
		corto = "Aguante",
		descripcion = "Durante 75 s atacar, alzar y sostener el escudo, rodar y disparar cuestan un 40% menos de estamina.",
		efectoTexto = "-40% coste de estamina · 75 s",
		icono = "PocionEstamina",
		color = Color3.fromRGB(64, 214, 196),
		precio = 140,
		maximo = 10,
		enfriamiento = 3,
		duracion = 75,
		efecto = 0.6, -- multiplica los costes de estamina
		atributo = "BuffEstamina",
		tienda = "ComercianteClandestino",
	},
	Fuerza = {
		id = "Fuerza",
		codigo = 3,
		campo = "PocionesFuerza",
		nombre = "Poción de Aumento de Fuerza",
		corto = "Fuerza",
		descripcion = "Durante 60 s todos tus golpes, rayos y flechas hacen un 25% más de daño.",
		efectoTexto = "+25% daño · 60 s",
		icono = "PocionFuerza",
		color = Color3.fromRGB(244, 120, 40),
		precio = 180,
		maximo = 10,
		enfriamiento = 3,
		duracion = 60,
		efecto = 1.25, -- multiplica el dano del jugador
		atributo = "BuffFuerza",
		tienda = "ComercianteClandestino",
	},
	Defensa = {
		id = "Defensa",
		codigo = 4,
		campo = "PocionesDefensa",
		nombre = "Poción de Aumento de Defensa",
		corto = "Defensa",
		descripcion = "Durante 60 s recibes un 25% menos de daño (se suma a tu Defensa y tu armadura).",
		efectoTexto = "-25% daño recibido · 60 s",
		icono = "PocionDefensa",
		color = Color3.fromRGB(86, 150, 255),
		precio = 160,
		maximo = 10,
		enfriamiento = 3,
		duracion = 60,
		efecto = 0.75, -- multiplica el dano recibido
		atributo = "BuffDefensa",
		tienda = "ComercianteClandestino",
	},
} :: { [string]: Definicion }

local POR_CODIGO: { [number]: Definicion } = {}
for _, def in pairs(Pociones.DEF) do
	POR_CODIGO[def.codigo] = def
end

function Pociones.definicion(tipo: any): Definicion?
	if type(tipo) ~= "string" then
		return nil
	end
	return Pociones.DEF[tipo]
end

function Pociones.porCodigo(codigo: any): Definicion?
	if type(codigo) ~= "number" then
		return nil
	end
	return POR_CODIGO[math.floor(codigo)]
end

function Pociones.esBuff(tipo: string): boolean
	local def = Pociones.DEF[tipo]
	return def ~= nil and def.duracion ~= nil
end

-- Cantidad que lleva el jugador (IntValue del Perfil; 0 si aun no ha cargado)
function Pociones.cantidad(jugador: Player, tipo: string): number
	local def = Pociones.DEF[tipo]
	local perfil = jugador:FindFirstChild("Perfil")
	local v = def and perfil and perfil:FindFirstChild(def.campo)
	return if v and v:IsA("IntValue") then v.Value else 0
end

-- Tipo asignado a un hueco (1..4) o nil si esta vacio
function Pociones.tipoDeHueco(jugador: Player, hueco: number): string?
	local campo = Pociones.CAMPOS_HUECO[hueco]
	local perfil = jugador:FindFirstChild("Perfil")
	local v = campo and perfil and perfil:FindFirstChild(campo)
	local def = if v and v:IsA("IntValue") then POR_CODIGO[v.Value] else nil
	return if def then def.id else nil
end

function Pociones.huecoActivo(jugador: Player): number
	local perfil = jugador:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(Pociones.CAMPO_ACTIVO)
	local n = if v and v:IsA("IntValue") then v.Value else 1
	return math.clamp(n, 1, Pociones.HUECOS)
end

-- Segundos que le quedan al buff (0 si no esta activo)
function Pociones.restante(jugador: Player, tipo: string): number
	local def = Pociones.DEF[tipo]
	local fin = def and def.atributo and jugador:GetAttribute(def.atributo)
	if type(fin) ~= "number" then
		return 0
	end
	return math.max(0, fin - Workspace:GetServerTimeNow())
end

function Pociones.activo(jugador: Player, tipo: string): boolean
	return Pociones.restante(jugador, tipo) > 0
end

local function factor(jugador: Player, tipo: string): number
	local def = Pociones.DEF[tipo]
	if def and def.efecto and Pociones.activo(jugador, tipo) then
		return def.efecto
	end
	return 1
end

-- Multiplicador de los costes de estamina (0.6 con la pocion de Reduccion de Estamina)
function Pociones.factorCosteEstamina(jugador: Player): number
	return factor(jugador, "Estamina")
end

-- Multiplicador del dano que hace el jugador (1.25 con la pocion de Fuerza)
function Pociones.factorDano(jugador: Player): number
	return factor(jugador, "Fuerza")
end

-- Multiplicador del dano que recibe el jugador (0.75 con la pocion de Defensa)
function Pociones.factorDanoRecibido(jugador: Player): number
	return factor(jugador, "Defensa")
end

-- "1:05" / "45s"
function Pociones.formatoTiempo(segundos: number): string
	local s = math.max(0, math.ceil(segundos))
	if s >= 60 then
		return string.format("%d:%02d", s // 60, s % 60)
	end
	return string.format("%ds", s)
end

return Pociones
