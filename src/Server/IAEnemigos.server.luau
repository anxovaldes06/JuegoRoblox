--!strict
-- IAEnemigos: rig procedural, fisica, persecucion y ataque de Arana, Golem, Golem de Carbon, Lobo, Bandido y
-- la Zona Amatista: Guardian de Amatista (flota; pulso en area via radioArea), Espiritu Amatista (mago:
-- proyectil magico via cfg.proyectil y retrocede si te acercas, cfg.distanciaMinima) y Trol de las Cavernas
-- (mazazo; rig planTrol).
--
-- Golem de Carbon (ConfigEnemigos.GolemCarbon, zona sur):
--   * Pisoton igneo: su golpe normal tiene radioArea; en el impacto dana a TODOS los jugadores dentro del
--     radio y envia ReaccionCombate { tipo = "onda" } (anillo de brasas en cada cliente).
--   * Embestida rodante: si el objetivo esta a media distancia se encoge (preparacion, telegrafiada con
--     el atributo Rodando = "prep") y rueda hacia el (Rodando = "rueda"), arrollando a quien pille.
--
-- Reparto de responsabilidades (sin duplicar SistemaCombate):
--   * SistemaCombate sigue siendo la autoridad de vida, recompensas, reaparicion, escudo y Defensa.
--     Este script le pide el dano con ServerStorage.EventosCombate.DanarJugadorPorEnemigo.
--   * Este script mueve a los enemigos (Humanoid:MoveTo), decide cuando atacan, sincroniza el
--     estado (atributos EstadoIA y AtaqueSeq) y envia FeedbackDano al jugador golpeado.
--   * El cliente (AnimacionEnemigos) anima los Motor6D y (FeedbackDano) muestra la pantalla roja,
--     la sacudida de camara y aplica el retroceso sobre su propio personaje.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local ConfigEnemigos = require(ReplicatedStorage:WaitForChild("ConfigEnemigos"))
local MisionMinero = require(ReplicatedStorage:WaitForChild("MisionMinero"))
local Progresion = require(ReplicatedStorage:WaitForChild("Progresion"))
local VenenoJugador = require(game:GetService("ServerScriptService"):WaitForChild("VenenoJugador"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local function asegurarRemote(nombre: string): RemoteEvent
	local existente = Remotes:FindFirstChild(nombre)
	if existente and existente:IsA("RemoteEvent") then
		return existente
	end
	local nuevo = Instance.new("RemoteEvent")
	nuevo.Name = nombre
	nuevo.Parent = Remotes
	return nuevo
end

local FeedbackDano = asegurarRemote("FeedbackDano")
local ReaccionCombate = asegurarRemote("ReaccionCombate") -- reacciones visuales (ReaccionesCombate)

-- Al bloquear su golpe el enemigo sale rebotado y queda aturdido (ventana de contraataque).
local ATURDIDO_BLOQUEO = 1.1
local ATURDIDO_BLOQUEO_PESADO = 0.7
local REBOTE_BLOQUEO = 22
local REBOTE_BLOQUEO_PESADO = 6

local RADIO_AGGRO = ConfigEnemigos.RADIO_AGGRO
local RADIO_DESAGGRO = ConfigEnemigos.RADIO_DESAGGRO
local CORREA_SPAWN = ConfigEnemigos.CORREA_SPAWN
local TICK_IA = ConfigEnemigos.TICK_IA
local TOLERANCIA_IMPACTO = ConfigEnemigos.TOLERANCIA_IMPACTO
local ALTURA_MAXIMA_ATAQUE = ConfigEnemigos.ALTURA_MAXIMA_ATAQUE

local ALTURA_CADERA_MINIMA = 0.15
local DISTANCIA_LLEGADA_SPAWN = 2.5
local INTERVALO_ATASCO = 1.5
local DISTANCIA_RODEO = 9 -- studs que se aparta hacia un lado al rodear un obstaculo
local DURACION_RODEO = 1.4 -- segundos andando hacia el punto de rodeo

-- Sonidos del Golem de Carbon (ProSoundEffects, publicos)
local SONIDO_PISOTON = "rbxassetid://9118617342" -- "Rock Impact Large Hit Scrape 1 (SFX)"
local SONIDO_RODAR = "rbxassetid://9118693443" -- "Rocks Tumble 2 (SFX)"
local SONIDO_BRASAS = "rbxassetid://9114446277" -- "Fire Whoosh 6 (SFX)"

--------------------------------------------------------------------------------
-- Utilidades geometricas
--------------------------------------------------------------------------------

local function plano(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Los dos extremos de una pieza a lo largo de su eje mas largo.
local function extremos(parte: BasePart): (Vector3, Vector3)
	local s = parte.Size
	local cf = parte.CFrame
	if s.X >= s.Y and s.X >= s.Z then
		return cf * Vector3.new(s.X / 2, 0, 0), cf * Vector3.new(-s.X / 2, 0, 0)
	elseif s.Y >= s.Z then
		return cf * Vector3.new(0, s.Y / 2, 0), cf * Vector3.new(0, -s.Y / 2, 0)
	end
	return cf * Vector3.new(0, 0, s.Z / 2), cf * Vector3.new(0, 0, -s.Z / 2)
end

local function extremoHacia(parte: BasePart, objetivo: Vector3): Vector3
	local a, b = extremos(parte)
	return if (a - objetivo).Magnitude <= (b - objetivo).Magnitude then a else b
end

local function extremoLejano(parte: BasePart, desde: Vector3): Vector3
	local a, b = extremos(parte)
	return if (a - desde).Magnitude > (b - desde).Magnitude then a else b
end

local function superior(parte: BasePart): Vector3
	return extremoHacia(parte, parte.Position + Vector3.new(0, 1000, 0))
end

-- Punto de la superficie (aprox. caja) en direccion a "objetivo".
local function puntoHacia(parte: BasePart, objetivo: Vector3): Vector3
	local d = objetivo - parte.Position
	if d.Magnitude < 1e-3 then
		return parte.Position
	end
	d = d.Unit
	local cf = parte.CFrame
	local s = parte.Size
	local ext = 0.5
		* (math.abs(cf.RightVector:Dot(d)) * s.X + math.abs(cf.UpVector:Dot(d)) * s.Y + math.abs(cf.LookVector:Dot(d)) * s.Z)
	return parte.Position + d * ext
end

local function fondoY(parte: BasePart): number
	local cf = parte.CFrame
	local s = parte.Size
	return cf.Position.Y
		- 0.5 * (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z)
end

local function ladoDe(marco: CFrame, pos: Vector3): number
	return if marco:PointToObjectSpace(pos).X >= 0 then 1 else -1
end

local function contieneAlguno(texto: string, claves: { string }): boolean
	for _, c in ipairs(claves) do
		if string.find(texto, c, 1, true) then
			return true
		end
	end
	return false
end

local function masCercana(lista: { BasePart }, pos: Vector3): BasePart?
	local mejor: BasePart? = nil
	local mejorD = math.huge
	for _, p in ipairs(lista) do
		local d = (p.Position - pos).Magnitude
		if d < mejorD then
			mejorD = d
			mejor = p
		end
	end
	return mejor
end

--------------------------------------------------------------------------------
-- Construccion del rig: WeldConstraint -> Motor6D en las extremidades
--------------------------------------------------------------------------------

type Entrada = {
	padre: BasePart,
	motor: boolean,
	rol: string?,
	pivote: Vector3?,
	lado: number?,
	indice: number?,
	arma: boolean?, -- solo Bandido: este brazo sostiene el cuchillo
}
type Plan = { [BasePart]: Entrada }

local function buscarParte(partes: { BasePart }, nombres: { string }): BasePart?
	for _, n in ipairs(nombres) do
		for _, p in ipairs(partes) do
			if p.Name == n then
				return p
			end
		end
	end
	for _, n in ipairs(nombres) do
		local nl = string.lower(n)
		for _, p in ipairs(partes) do
			if string.lower(p.Name) == nl then
				return p
			end
		end
	end
	return nil
end

local function filtrar(partes: { BasePart }, nombre: string): { BasePart }
	local r = {}
	local nl = string.lower(nombre)
	for _, p in ipairs(partes) do
		if string.lower(p.Name) == nl then
			table.insert(r, p)
		end
	end
	return r
end

-- ARANA: Torax (Cuerpo) -> Femur -> Tibia. Head y Ojos van soldados al Torax.
-- (2026-12-23) El abdomen se articula en el pedicelo y los queliceros (con su colmillo y su gota) en la cabeza.
local function planArana(raiz: BasePart, marco: CFrame, partes: { BasePart }, plan: Plan): BasePart
	local torax = buscarParte(partes, { "Torax", "Torso", "Cuerpo" })
	local nucleo = torax or raiz
	if torax then
		plan[torax] = { padre = raiz, motor = true, rol = "Cuerpo", pivote = torax.Position }
	end

	local pedicelo = buscarParte(partes, { "Pedicelo" })
	local abdomen = buscarParte(partes, { "Abdomen" })
	if pedicelo and abdomen then
		plan[abdomen] = { padre = nucleo, motor = true, rol = "Abdomen", pivote = pedicelo.Position }
		for _, nombre in ipairs({ "AbdomenTrasero", "ManchaAbdomen", "Hilera" }) do
			for _, p in ipairs(partes) do
				if p.Name == nombre then
					plan[p] = { padre = abdomen, motor = false }
				end
			end
		end
	end
	local queliceros: { BasePart } = {}
	for _, p in ipairs(partes) do
		if p.Name == "Quelicero" then
			table.insert(queliceros, p)
			plan[p] = { padre = nucleo, motor = true, rol = "Quelicero", pivote = superior(p), lado = ladoDe(marco, p.Position) }
		end
	end
	for _, p in ipairs(partes) do
		if p.Name == "Colmillo" or p.Name == "GotaVeneno" then
			local q = masCercana(queliceros, p.Position)
			if q then
				plan[p] = { padre = q, motor = false }
			end
		end
	end

	type InfoFemur = { pivote: Vector3, lejano: Vector3, lado: number, z: number, indice: number }
	local info: { [BasePart]: InfoFemur } = {}
	local porLado: { [number]: { BasePart } } = { [-1] = {}, [1] = {} }
	for _, f in ipairs(filtrar(partes, "Femur")) do
		local piv = extremoHacia(f, nucleo.Position)
		local lejano = extremoLejano(f, piv)
		local lado = ladoDe(marco, lejano)
		info[f] = { pivote = piv, lejano = lejano, lado = lado, z = marco:PointToObjectSpace(piv).Z, indice = 1 }
		table.insert(porLado[lado], f)
	end
	for _, lista in pairs(porLado) do
		table.sort(lista, function(a, b)
			return info[a].z < info[b].z -- Z negativo = delante
		end)
		for i, f in ipairs(lista) do
			info[f].indice = i
			plan[f] = {
				padre = nucleo,
				motor = true,
				rol = "Femur",
				pivote = info[f].pivote,
				lado = info[f].lado,
				indice = i,
			}
		end
	end

	for _, t in ipairs(filtrar(partes, "Tibia")) do
		local mejor: BasePart? = nil
		local mejorD = math.huge
		for f, inf in pairs(info) do
			local d = (extremoHacia(t, inf.lejano) - inf.lejano).Magnitude
			if d < mejorD then
				mejorD = d
				mejor = f
			end
		end
		if mejor then
			local inf = info[mejor]
			plan[t] = {
				padre = mejor,
				motor = true,
				rol = "Tibia",
				pivote = extremoHacia(t, inf.lejano),
				lado = inf.lado,
				indice = inf.indice,
			}
		end
	end
	return nucleo
end

-- GOLEM: Torso (Cuerpo) con Head, Nucleo, Cristales, Hombros y Brazos. Piernas al HRP, Pies a las Piernas.
local function planGolem(raiz: BasePart, marco: CFrame, partes: { BasePart }, plan: Plan): BasePart
	local torso = buscarParte(partes, { "Torso", "Cuerpo" })
	local nucleo = torso or raiz
	if torso then
		plan[torso] = { padre = raiz, motor = true, rol = "Cuerpo", pivote = torso.Position }
	end
	local piernas = filtrar(partes, "Pierna")
	for _, p in ipairs(piernas) do
		plan[p] = { padre = raiz, motor = true, rol = "Pierna", pivote = superior(p), lado = ladoDe(marco, p.Position) }
	end
	for _, pie in ipairs(filtrar(partes, "Pie")) do
		local pierna = masCercana(piernas, pie.Position)
		if pierna then
			plan[pie] = { padre = pierna, motor = false }
		end
	end
	local brazos = filtrar(partes, "Brazo")
	for _, b in ipairs(brazos) do
		plan[b] = { padre = nucleo, motor = true, rol = "Brazo", pivote = superior(b), lado = ladoDe(marco, b.Position) }
	end
	-- Piezas que deben moverse con una extremidad (punos, grietas del brazo...): atributo UnidoA
	for _, p in ipairs(partes) do
		local unido = p:GetAttribute("UnidoA")
		if not plan[p] and (unido == "Brazo" or unido == "Pierna") then
			local destino = masCercana(if unido == "Brazo" then brazos else piernas, p.Position)
			if destino then
				plan[p] = { padre = destino, motor = false }
			end
		end
	end
	return nucleo
end

-- FLOTANTES (Guardian de Amatista y Espiritu Amatista): flotan, no tienen piernas.
--   Torso (Cuerpo) -> Head (Cabeza), Brazo x2, Cola (cristal colgante / jirones) y Llama (aura de fuego).
--   Orbe_N (cristales o chispas que orbitan) y AuraSuelo van al HRP: no se mecen con el cuerpo. El
--   AuraSuelo, a ras de suelo, es la pieza mas baja y fija la altura de cadera: el resto queda flotando.
--   Las piezas de detalle siguen a su extremidad con UnidoA ("Cabeza", "Brazo", "Cola"); el resto, al Torso.
local function planFlotante(raiz: BasePart, marco: CFrame, partes: { BasePart }, plan: Plan): BasePart
	local torso = buscarParte(partes, { "Torso", "Cuerpo" })
	local nucleo = torso or raiz
	if torso then
		plan[torso] = { padre = raiz, motor = true, rol = "Cuerpo", pivote = torso.Position }
	end
	local cabeza = buscarParte(partes, { "Head", "Cabeza" })
	if cabeza then
		plan[cabeza] = { padre = nucleo, motor = true, rol = "Cabeza", pivote = puntoHacia(cabeza, nucleo.Position) }
	end
	for _, b in ipairs(filtrar(partes, "Brazo")) do
		plan[b] = { padre = nucleo, motor = true, rol = "Brazo", pivote = superior(b), lado = ladoDe(marco, b.Position) }
	end
	local cola = buscarParte(partes, { "Cola" })
	if cola then
		plan[cola] = { padre = nucleo, motor = true, rol = "Cola", pivote = superior(cola) }
	end
	local llama = buscarParte(partes, { "Llama" })
	if llama then
		plan[llama] = { padre = nucleo, motor = true, rol = "Llama", pivote = nucleo.Position }
	end
	for _, p in ipairs(partes) do
		local n = string.lower(p.Name)
		if string.sub(n, 1, 5) == "orbe_" then
			local indice = tonumber(string.sub(n, 6)) or 1
			-- pivote en el eje vertical del cuerpo, a la altura del orbe: la pose lo hace girar alrededor
			local eje = Vector3.new(raiz.Position.X, p.Position.Y, raiz.Position.Z)
			plan[p] = { padre = raiz, motor = true, rol = "Orbe", pivote = eje, indice = indice }
		elseif n == "aurasuelo" then
			plan[p] = { padre = raiz, motor = false }
		end
	end
	return nucleo
end

-- TROL: Torso (Cuerpo) -> Head (Cabeza) y Brazo x2; Pierna x2 al HRP. El brazo con atributo ConMaza es el
-- que golpea (ConArma en su Motor6D). Maza, hombrera y brazal llevan UnidoA = "Brazo"; pelo, UnidoA = "Cabeza".
-- POR DATOS (Trol articulado de ModeloTrolCaverna): cada pieza dice como se articula con atributos:
--   RolIA (rol del Motor6D: Cuerpo, Cabeza, Brazo, Antebrazo, Muneca, Pierna...), PadreIA (nombre de la
--   pieza padre; sin el, el HRP), ConArma (bool), LadoIA (-1/1) y un Attachment "PivoteIA" en la
--   articulacion. SoldarA = nombre de la pieza a la que va soldada (ropa, pelo). El resto, al Cuerpo.
local function planPorDatos(raiz: BasePart, marco: CFrame, partes: { BasePart }, plan: Plan): BasePart
	local porNombre: { [string]: BasePart } = {}
	for _, p in ipairs(partes) do
		porNombre[p.Name] = p
	end
	local nucleo = raiz
	for _, p in ipairs(partes) do
		local rol = p:GetAttribute("RolIA")
		if type(rol) == "string" then
			local padreNombre = p:GetAttribute("PadreIA")
			local padre = if type(padreNombre) == "string" then porNombre[padreNombre] or raiz else raiz
			local at = p:FindFirstChild("PivoteIA")
			local lado = p:GetAttribute("LadoIA")
			local indice = p:GetAttribute("IndiceIA")
			plan[p] = {
				padre = padre,
				motor = true,
				rol = rol,
				pivote = if at and at:IsA("Attachment") then at.WorldPosition else p.Position,
				lado = if type(lado) == "number" then lado else ladoDe(marco, p.Position),
				indice = if type(indice) == "number" then indice else nil, -- (2026-12-23) tramo de capa, bufanda o falda
				arma = p:GetAttribute("ConArma") == true,
			}
			if rol == "Cuerpo" then
				nucleo = p
			end
		end
	end
	for _, p in ipairs(partes) do
		local destino = p:GetAttribute("SoldarA")
		if not plan[p] and type(destino) == "string" and porNombre[destino] then
			plan[p] = { padre = porNombre[destino], motor = false }
		end
	end
	return nucleo
end

local function tieneDatosRig(partes: { BasePart }): boolean
	for _, p in ipairs(partes) do
		if type(p:GetAttribute("RolIA")) == "string" then
			return true
		end
	end
	return false
end

-- (Version anterior, sin datos) Las mallas del Trol salian de segmentar una malla unica: no hay huesos, asi que los pivotes se colocan
-- donde estaria la articulacion para que las piezas no se separen al moverse:
--   * Cuerpo: en la cadera (alto de las piernas), no en el centro del torso: al inclinarse, la base del
--     torso sigue pegada a las piernas.
--   * Brazo: dentro del hombro (un 22 % por debajo de lo alto del brazo y desplazado hacia el torso), no
--     en lo alto de su caja: con el pivote arriba el brazo se despegaba del hombro al alzar la maza.
local function planTrol(raiz: BasePart, marco: CFrame, partes: { BasePart }, plan: Plan): BasePart
	local torso = buscarParte(partes, { "Torso", "Cuerpo" })
	local nucleo = torso or raiz
	local piernas = filtrar(partes, "Pierna")
	if torso then
		local pivote = torso.Position
		if #piernas > 0 then
			local cadera = 0
			for _, p in ipairs(piernas) do
				cadera += superior(p).Y
			end
			pivote = Vector3.new(torso.Position.X, cadera / #piernas, torso.Position.Z)
		end
		plan[torso] = { padre = raiz, motor = true, rol = "Cuerpo", pivote = pivote }
	end
	local cabeza = buscarParte(partes, { "Head", "Cabeza" })
	if cabeza then
		plan[cabeza] = { padre = nucleo, motor = true, rol = "Cabeza", pivote = puntoHacia(cabeza, nucleo.Position) }
	end
	for _, b in ipairs(filtrar(partes, "Brazo")) do
		local hombro = superior(b) - Vector3.new(0, b.Size.Y * 0.22, 0)
		local haciaTorso = plano(nucleo.Position - b.Position)
		if haciaTorso.Magnitude > 0.05 then
			hombro += haciaTorso.Unit * math.min(b.Size.X, b.Size.Z) * 0.3
		end
		plan[b] = {
			padre = nucleo,
			motor = true,
			rol = "Brazo",
			pivote = hombro,
			lado = ladoDe(marco, b.Position),
			arma = b:GetAttribute("ConMaza") == true,
		}
	end
	for _, p in ipairs(piernas) do
		plan[p] = { padre = raiz, motor = true, rol = "Pierna", pivote = superior(p), lado = ladoDe(marco, p.Position) }
	end
	return nucleo
end

-- LOBO: Torso (Cuerpo) -> Head -> Hocico, Cola y 4 Patas. Orejas y Ojos a la cabeza.
local function planLobo(raiz: BasePart, marco: CFrame, partes: { BasePart }, plan: Plan): BasePart
	local torso = buscarParte(partes, { "Torso", "Cuerpo" })
	local nucleo = torso or raiz
	if torso then
		plan[torso] = { padre = raiz, motor = true, rol = "Cuerpo", pivote = torso.Position }
	end
	local cuello = buscarParte(partes, { "Cuello" })
	if cuello then
		plan[cuello] = { padre = nucleo, motor = false }
	end
	local cabeza = buscarParte(partes, { "Head", "Cabeza" })
	if cabeza then
		local ref = if cuello then cuello.Position else nucleo.Position
		plan[cabeza] = { padre = nucleo, motor = true, rol = "Cabeza", pivote = puntoHacia(cabeza, ref) }
		for _, p in ipairs(partes) do
			local n = string.lower(p.Name)
			if n == "oreja" or n == "ojo" then
				plan[p] = { padre = cabeza, motor = false }
			end
		end
	end
	local hocico = buscarParte(partes, { "Hocico", "Boca", "Mandibula" })
	if hocico then
		local padre = cabeza or nucleo
		plan[hocico] = { padre = padre, motor = true, rol = "Hocico", pivote = puntoHacia(hocico, padre.Position) }
	end
	local cola = buscarParte(partes, { "Cola" })
	if cola then
		plan[cola] = { padre = nucleo, motor = true, rol = "Cola", pivote = extremoHacia(cola, nucleo.Position) }
	end
	for _, pata in ipairs(filtrar(partes, "Pata")) do
		local z = marco:PointToObjectSpace(pata.Position).Z
		plan[pata] = {
			padre = nucleo,
			motor = true,
			rol = "Pata",
			pivote = superior(pata),
			lado = ladoDe(marco, pata.Position),
			indice = if z < 0 then 1 else 2,
		}
	end
	return nucleo
end

-- BANDIDO: deteccion flexible por nombre (Torso/Cabeza/Brazo*/Pierna*/arma), R6 incluido.
local CLAVES_ARMA = {
	"espada", "arma", "daga", "hoja", "filo", "mango", "guarda", "cuchillo", "hacha", "sword",
	"blade", "weapon", "lanza", "maza", "garrote", "pomo", "sable", "katana", "cimitarra",
}
local CLAVES_BRAZO = { "brazo", "arm", "mano", "hand", "codo", "guante", "glove", "manga", "brazal" }
local CLAVES_PIERNA = { "pierna", "leg", "pie", "foot", "bota", "rodilla", "espinilla", "muslo" }

local function ladoPorNombre(n: string): number?
	if string.find(n, "izq", 1, true) or string.find(n, "left", 1, true) then
		return -1
	end
	if string.find(n, "derech", 1, true) or string.find(n, "right", 1, true) or string.match(n, "der%d*$") then
		return 1
	end
	return nil
end

-- Lado (+1 derecha / -1 izquierda) en el marco visual del modelo (marco ya incluye GiroFrontal).
-- La geometria manda; el nombre solo desempata piezas casi centradas.
local function ladoPieza(marco: CFrame, p: BasePart, nombre: string): number
	local x = marco:PointToObjectSpace(p.Position).X
	if math.abs(x) > 0.25 then
		return if x > 0 then 1 else -1
	end
	return ladoPorNombre(nombre) or 1
end

local function esArma(parte: BasePart, modelo: Model): boolean
	local actual: Instance? = parte
	while actual and actual ~= modelo do
		local n = string.lower(actual.Name)
		if not string.find(n, "armadura", 1, true) and contieneAlguno(n, CLAVES_ARMA) then
			return true
		end
		actual = actual.Parent
	end
	return false
end

local function planBandido(
	raiz: BasePart,
	marco: CFrame,
	partes: { BasePart },
	plan: Plan,
	modelo: Model
): (BasePart, BasePart?)
	local torso: BasePart? = nil
	for _, nombre in ipairs({ "torso", "uppertorso", "pecho", "cuerpo", "tronco" }) do
		for _, p in ipairs(partes) do
			if string.lower(p.Name) == nombre then
				torso = p
				break
			end
		end
		if torso then
			break
		end
	end
	local nucleo: BasePart = torso or raiz
	if torso then
		plan[torso] = { padre = raiz, motor = true, rol = "Cuerpo", pivote = torso.Position }
	end

	local cabeza = buscarParte(partes, { "Cabeza", "Head" })

	local brazos: { [number]: { BasePart } } = { [-1] = {}, [1] = {} }
	local piernas: { [number]: { BasePart } } = { [-1] = {}, [1] = {} }
	local armas: { BasePart } = {}

	for _, p in ipairs(partes) do
		if p ~= torso and p ~= cabeza then
			local n = string.lower(p.Name)
			if esArma(p, modelo) then
				table.insert(armas, p)
			elseif not string.find(n, "armadura", 1, true) and contieneAlguno(n, CLAVES_BRAZO) then
				table.insert(brazos[ladoPieza(marco, p, n)], p)
			elseif contieneAlguno(n, CLAVES_PIERNA) then
				table.insert(piernas[ladoPieza(marco, p, n)], p)
			end
		end
	end

	local brazoPrincipal: { [number]: BasePart } = {}
	for lado, lista in pairs(brazos) do
		local mejor: BasePart? = nil
		for _, p in ipairs(lista) do
			if not mejor or superior(p).Y > superior(mejor).Y then
				mejor = p
			end
		end
		if mejor then
			brazoPrincipal[lado] = mejor
			plan[mejor] = { padre = nucleo, motor = true, rol = "Brazo", pivote = superior(mejor), lado = lado }
			for _, p in ipairs(lista) do
				if p ~= mejor then
					plan[p] = { padre = mejor, motor = false }
				end
			end
		end
	end

	for lado, lista in pairs(piernas) do
		local mejor: BasePart? = nil
		for _, p in ipairs(lista) do
			if not mejor or superior(p).Y > superior(mejor).Y then
				mejor = p
			end
		end
		if mejor then
			plan[mejor] = { padre = raiz, motor = true, rol = "Pierna", pivote = superior(mejor), lado = lado }
			for _, p in ipairs(lista) do
				if p ~= mejor then
					plan[p] = { padre = mejor, motor = false }
				end
			end
		end
	end

	if cabeza then
		plan[cabeza] = { padre = nucleo, motor = true, rol = "Cabeza", pivote = puntoHacia(cabeza, nucleo.Position) }
	end

	-- El arma va soldada al brazo principal mas cercano a ella (con cualquier orientacion del modelo)
	local candidatos: { BasePart } = {}
	for _, b in pairs(brazoPrincipal) do
		table.insert(candidatos, b)
	end
	local centroArmas = Vector3.zero
	for _, a in ipairs(armas) do
		centroArmas += a.Position
	end
	local brazoArma: BasePart? = nil
	if #armas > 0 then
		brazoArma = masCercana(candidatos, centroArmas / #armas)
	else
		brazoArma = brazoPrincipal[1] or candidatos[1]
	end
	if brazoArma and plan[brazoArma] then
		plan[brazoArma].arma = true
	end
	for _, a in ipairs(armas) do
		plan[a] = { padre = brazoArma or nucleo, motor = false }
	end

	return nucleo, cabeza
end

local function crearMotor(parte0: BasePart, parte1: BasePart, pivote: Vector3, rotacion: CFrame, ent: Entrada)
	local cfPivote = CFrame.new(pivote) * rotacion
	local rol = ent.rol or "Extra"
	local m = Instance.new("Motor6D")
	m.Name = "IA_" .. rol
	m.Part0 = parte0
	m.Part1 = parte1
	m.C0 = parte0.CFrame:ToObjectSpace(cfPivote)
	m.C1 = parte1.CFrame:ToObjectSpace(cfPivote)
	m:SetAttribute("RolIA", rol)
	m:SetAttribute("Lado", ent.lado or 1)
	m:SetAttribute("Indice", ent.indice or 1)
	m:SetAttribute("ConArma", ent.arma == true)
	m:SetAttribute("C0Base", m.C0)
	m.Parent = parte1
end

local function crearSoldadura(parte0: BasePart, parte1: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Name = "SoldaduraIA"
	w.Part0 = parte0
	w.Part1 = parte1
	w.Parent = parte1
end

local function giroFrontal(modelo: Model): number
	local g = modelo:GetAttribute("GiroFrontal")
	return if type(g) == "number" then math.rad(g) else 0
end

-- Piezas que definen la cara del modelo (ojos, nariz, hocico...). Si estan detras del
-- HumanoidRootPart (+Z) el modelo esta construido mirando al reves que el LookVector del HRP:
-- GiroFrontal = 180 hace que la IA apunte la CARA (y no la espalda) hacia el jugador.
local CLAVES_CARA = { "ojo", "nariz", "cara", "face", "hocico", "boca", "bandana", "mandibula" }

local function detectarGiroFrontal(modelo: Model, raiz: BasePart): number
	local suma = 0
	local cuantas = 0
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") and d ~= raiz and contieneAlguno(string.lower(d.Name), CLAVES_CARA) then
			suma += raiz.CFrame:PointToObjectSpace(d.Position).Z
			cuantas += 1
		end
	end
	if cuantas > 0 and suma / cuantas > 0.25 then
		return 180
	end
	return 0
end

local function calcularAlturaCadera(modelo: Model, raiz: BasePart): number
	local minimo = fondoY(raiz)
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			minimo = math.min(minimo, fondoY(d))
		end
	end
	local fondoRaiz = raiz.Position.Y - raiz.Size.Y / 2
	return math.max(ALTURA_CADERA_MINIMA, fondoRaiz - minimo)
end

-- Distancia de la pieza `p` (cualquiera de sus dos extremos o su centro) al eje largo de `c`.
local function distanciaAlEje(p: BasePart, c: BasePart): number
	local a, b = extremos(c)
	local ab = b - a
	local largo2 = ab:Dot(ab)
	local e1, e2 = extremos(p)
	local mejor = math.huge
	for _, punto in ipairs({ p.Position, e1, e2 }) do
		local t = if largo2 > 1e-6 then math.clamp((punto - a):Dot(ab) / largo2, 0, 1) else 0
		mejor = math.min(mejor, (punto - (a + ab * t)).Magnitude)
	end
	return mejor
end

-- Piezas de detalle con atributo UnidoA = rol ("Cabeza", "Hocico", "Cola", "Pata", "Femur", "Tibia",
-- "Brazo", "Pierna", "Cuerpo"): se sueldan a la pieza articulada de ese rol cuyo eje queda mas cerca,
-- asi siguen a su extremidad (orejas, mandibula, zarpas, tercer segmento de las patas de la Arana...).
-- Las que ya tienen sitio en el plan (por nombre) no se tocan. Sin el atributo nada cambia.
local function planUnidoA(partes: { BasePart }, plan: Plan)
	local porRol: { [string]: { BasePart } } = {}
	for p, ent in pairs(plan) do
		if ent.motor and ent.rol then
			local lista = porRol[ent.rol]
			if not lista then
				lista = {}
				porRol[ent.rol] = lista
			end
			table.insert(lista, p)
		end
	end
	for _, p in ipairs(partes) do
		local unido = p:GetAttribute("UnidoA")
		if not plan[p] and type(unido) == "string" then
			local mejor: BasePart? = nil
			local mejorD = math.huge
			for _, c in ipairs(porRol[unido] or {}) do
				local d = distanciaAlEje(p, c)
				if d < mejorD then
					mejorD = d
					mejor = c
				end
			end
			if mejor then
				plan[p] = { padre = mejor, motor = false }
			end
		end
	end
end

-- Se ejecuta una sola vez por modelo (en pose de reposo, aun Anchored).
-- No cede el hilo: SistemaCombate nunca ve un modelo a medio montar.
local function construirRig(modelo: Model, raiz: BasePart, tipo: string)
	local marco = raiz.CFrame * CFrame.Angles(0, giroFrontal(modelo), 0)

	local partes: { BasePart } = {}
	local conjunto: { [BasePart]: boolean } = { [raiz] = true }
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") and d ~= raiz then
			table.insert(partes, d)
			conjunto[d] = true
		end
	end

	local plan: Plan = {}
	local nucleo: BasePart = raiz
	local cabezaBandido: BasePart? = nil
	if tieneDatosRig(partes) then
		nucleo = planPorDatos(raiz, marco, partes, plan)
	elseif tipo == "Arana" then
		nucleo = planArana(raiz, marco, partes, plan)
	elseif ConfigEnemigos.esGolem(tipo) then
		nucleo = planGolem(raiz, marco, partes, plan)
	elseif tipo == "GuardianAmatista" or tipo == "EspirituAmatista" then
		nucleo = planFlotante(raiz, marco, partes, plan)
	elseif tipo == "TrolCaverna" then
		nucleo = planTrol(raiz, marco, partes, plan)
	elseif tipo == "Lobo" then
		nucleo = planLobo(raiz, marco, partes, plan)
	else
		nucleo, cabezaBandido = planBandido(raiz, marco, partes, plan, modelo)
	end
	planUnidoA(partes, plan)

	-- Altura de cadera con la pose original (antes de tocar uniones)
	-- (2026-12-23) AlturaCaderaFija: modelos cuya arma o capa bajan del suelo en reposo (La Parca y su cortejo)
	local fija = modelo:GetAttribute("AlturaCaderaFija")
	modelo:SetAttribute("AlturaCaderaIA", if type(fija) == "number" then fija else calcularAlturaCadera(modelo, raiz))

	-- Eliminar uniones internas antiguas (WeldConstraint/Weld/Motor6D entre piezas del modelo)
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("JointInstance") then
			local p0, p1 = d.Part0, d.Part1
			if p0 and p1 and conjunto[p0] and conjunto[p1] then
				d:Destroy()
			end
		elseif d:IsA("WeldConstraint") then
			local p0, p1 = d.Part0, d.Part1
			if p0 and p1 and conjunto[p0] and conjunto[p1] then
				d:Destroy()
			end
		end
	end

	local rotacion = marco.Rotation
	for _, p in ipairs(partes) do
		local ent = plan[p]
		if ent and ent.motor and ent.pivote then
			crearMotor(ent.padre, p, ent.pivote, rotacion, ent)
		elseif ent then
			crearSoldadura(ent.padre, p)
		elseif p ~= nucleo then
			local padre = nucleo
			if cabezaBandido then
				local tam = math.max(cabezaBandido.Size.X, cabezaBandido.Size.Y, cabezaBandido.Size.Z)
				if (p.Position - cabezaBandido.Position).Magnitude <= tam * 0.9 then
					padre = cabezaBandido -- sombreros, capuchas, mascaras
				end
			end
			crearSoldadura(padre, p)
		end
	end

	modelo:SetAttribute("RigProcedural", true)
end

--------------------------------------------------------------------------------
-- Estado de cada enemigo
--------------------------------------------------------------------------------

type Enemigo = {
	modelo: Model,
	humanoid: Humanoid,
	raiz: BasePart,
	tipo: string,
	cfg: ConfigEnemigos.ConfigTipo,
	giro: number,
	spawnPos: Vector3,
	spawnRot: CFrame,
	estado: string,
	objetivo: Player?,
	proximoAtaque: number,
	finAtaque: number,
	seq: number,
	alinear: AlignOrientation,
	ultimaPosAtasco: Vector3,
	ultimoControlAtasco: number,
	atascos: number,
	proximoRodar: number,
	desvio: Vector3?, -- punto de rodeo temporal cuando un obstaculo lo frena
	desvioHasta: number,
	ladoDesvio: number, -- 1 / -1
	conexiones: { RBXScriptConnection },
	-- (2026-12-07) Guardia con escudo (cfg.guardia) y retirada de los arqueros
	guardiaHasta: number,
	proximaGuardia: number,
	seqJugadorVisto: number, -- ultimo AnimTajo/AnimMazazo visto del objetivo (para reaccionar a sus golpes)
	inicioRetirada: number?, -- desde cuando retrocede sin parar (si se atasca, dispara igualmente)
	externo: boolean, -- (2026-12-23) lo mueve otro sistema (atributo ControlExterno, JefeCementerio)
}

local enemigos: { [Model]: Enemigo } = {}

local function fijarEstado(e: Enemigo, estado: string)
	if e.estado ~= estado then
		e.estado = estado
		e.modelo:SetAttribute("EstadoIA", estado)
	end
end

local function rotacionHacia(e: Enemigo, direccion: Vector3): CFrame?
	local d = plano(direccion)
	if d.Magnitude < 0.05 then
		return nil
	end
	return CFrame.lookAt(Vector3.zero, d.Unit) * CFrame.Angles(0, -e.giro, 0)
end

local function mirar(e: Enemigo, direccion: Vector3)
	local rot = rotacionHacia(e, direccion)
	if rot then
		e.alinear.CFrame = rot
	end
end

local function frente(e: Enemigo): Vector3
	local f = plano((e.raiz.CFrame * CFrame.Angles(0, e.giro, 0)).LookVector)
	return if f.Magnitude > 0.01 then f.Unit else Vector3.new(0, 0, -1)
end

local function mirandoA(e: Enemigo, direccion: Vector3, umbral: number): boolean
	local d = plano(direccion)
	if d.Magnitude < 0.05 then
		return true
	end
	return frente(e):Dot(d.Unit) >= umbral
end

local function detener(e: Enemigo)
	e.humanoid:MoveTo(e.raiz.Position)
	e.humanoid:Move(Vector3.zero)
end

local function raizValida(player: Player?): BasePart?
	if not player or not player.Parent then
		return nil
	end
	local char = player.Character
	if not char or not char.Parent then
		return nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil
	end
	if char:FindFirstChildOfClass("ForceField") then
		return nil -- proteccion de reaparicion
	end
	local r = char:FindFirstChild("HumanoidRootPart")
	if r and r:IsA("BasePart") then
		return r
	end
	return nil
end

-- (2026-12-22) Los Duendes de Esporas solo existen para los jugadores que los necesitan (MisionMinero.visiblePara)
local function buscarJugador(modelo: Model, pos: Vector3, radio: number): Player?
	local mejor: Player? = nil
	local mejorD = radio
	for _, plr in ipairs(Players:GetPlayers()) do
		local r = raizValida(plr)
		if r and MisionMinero.visiblePara(plr, modelo) then
			local delta = r.Position - pos
			local d = plano(delta).Magnitude
			if d <= mejorD and math.abs(delta.Y) <= 20 then
				mejorD = d
				mejor = plr
			end
		end
	end
	return mejor
end

--------------------------------------------------------------------------------
-- Dano: SistemaCombate es la autoridad (escudo + Defensa)
--------------------------------------------------------------------------------

local bindableDano: BindableFunction? = nil
local avisoSinBindable = false

local function obtenerBindable(): BindableFunction?
	if bindableDano and bindableDano.Parent then
		return bindableDano
	end
	local carpeta = ServerStorage:FindFirstChild("EventosCombate")
	local b = carpeta and carpeta:FindFirstChild("DanarJugadorPorEnemigo")
	if b and b:IsA("BindableFunction") then
		bindableDano = b
		return b
	end
	return nil
end

local function valorPerfil(player: Player, nombre: string): number
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

-- Solo si SistemaCombate no esta disponible (misma formula que alli).
local function danoRespaldo(player: Player, e: Enemigo): (number?, boolean, boolean)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil, false, false
	end
	local dano = e.cfg.danoRespaldo
	if player:GetAttribute("Bloqueando") == true then
		return 0, true, false -- el escudo absorbe el 100% (misma regla que SistemaCombate)
	end
	local extra = player:GetAttribute("DefensaArmadura") -- armadura equipada (SistemaInventario)
	local defensa = math.max(1, valorPerfil(player, "Defensa")) + (if type(extra) == "number" then math.max(0, extra) else 0)
	-- Misma formula que SistemaCombate
	local final = math.max(1, math.floor(dano * (1 - Progresion.mitigacion(defensa))))
	hum:TakeDamage(final)
	return final, false, false
end

local function aplicarDano(player: Player, e: Enemigo): (number?, boolean, boolean)
	local b = obtenerBindable()
	if b then
		local ok, dano, bloqueado, roto = pcall(function()
			return b:Invoke(player, e.modelo)
		end)
		if not ok then
			warn("[IAEnemigos] error al pedir dano a SistemaCombate: " .. tostring(dano))
			return nil, false, false
		end
		return (if type(dano) == "number" then dano else nil), bloqueado == true, roto == true
	end
	if not avisoSinBindable then
		avisoSinBindable = true
		warn("[IAEnemigos] No se encontro ServerStorage.EventosCombate.DanarJugadorPorEnemigo; se usa dano de respaldo")
	end
	return danoRespaldo(player, e)
end

local function enviarFeedback(player: Player, e: Enemigo, delta: Vector3, dano: number, bloqueado: boolean, roto: boolean)
	local dir = plano(delta)
	if dir.Magnitude < 0.05 then
		dir = frente(e)
	else
		dir = dir.Unit
	end
	local factor = 1
	if roto then
		factor = 1.15
	elseif bloqueado then
		factor = 0.4
	end
	FeedbackDano:FireClient(player, {
		dano = dano,
		bloqueado = bloqueado,
		guardiaRota = roto,
		direccion = dir,
		fuerza = e.cfg.knockback * factor,
		vertical = e.cfg.knockbackVertical * factor,
		sacudida = e.cfg.sacudida * (if bloqueado and not roto then 0.6 else 1),
		origen = e.raiz.Position,
		tipo = e.tipo,
	})
end

--------------------------------------------------------------------------------
-- Ataque
--------------------------------------------------------------------------------

local function sigueVivo(e: Enemigo): boolean
	return enemigos[e.modelo] == e
		and e.modelo.Parent ~= nil
		and e.humanoid.Health > 0
		and e.modelo:GetAttribute("Muerto") ~= true
end

-- El escudo del jugador detuvo el golpe: el enemigo rebota hacia atras, queda aturdido y tarda mas
-- en volver a atacar. Todos los clientes reproducen la reaccion (ReaccionesCombate).
local function aturdirPorBloqueo(e: Enemigo, raizJugador: BasePart, delta: Vector3)
	local pesado = e.cfg.pesado == true
	local duracion = if pesado then ATURDIDO_BLOQUEO_PESADO else ATURDIDO_BLOQUEO
	local ahora = os.clock()
	e.modelo:SetAttribute("AturdidoHasta", ahora + duracion)
	e.proximoAtaque = math.max(e.proximoAtaque, ahora + duracion + 0.4)

	local atras = plano(-delta)
	atras = if atras.Magnitude > 0.05 then atras.Unit else -frente(e)
	if not e.raiz.Anchored then
		local rebote = if pesado then REBOTE_BLOQUEO_PESADO else REBOTE_BLOQUEO
		e.raiz.AssemblyLinearVelocity = Vector3.new(atras.X * rebote, if pesado then 0 else 7, atras.Z * rebote)
	end
	ReaccionCombate:FireAllClients({
		tipo = "bloqueado",
		modelo = e.modelo,
		direccion = atras,
		punto = raizJugador.Position - atras * 1.6 + Vector3.new(0, 0.8, 0),
		duracion = duracion,
	})
end

local function sonidoEnemigo(e: Enemigo, id: string, volumen: number, duracion: number)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volumen
	s.PlaybackSpeed = 0.9 + math.random() * 0.15
	s.RollOffMaxDistance = 120
	s.Parent = e.raiz
	s:Play()
	task.delay(duracion, function()
		s:Destroy()
	end)
end

-- Golpe en area (Pisoton igneo): dana a todos los jugadores en radioArea alrededor del punto de impacto.
local function resolverImpactoArea(e: Enemigo, radio: number)
	local centro = e.raiz.Position + frente(e) * (e.cfg.alcance * 0.4)
	local suelo = Vector3.new(centro.X, e.raiz.Position.Y - (e.humanoid.HipHeight + e.raiz.Size.Y / 2), centro.Z)
	ReaccionCombate:FireAllClients({
		tipo = "onda",
		modelo = e.modelo,
		direccion = frente(e),
		punto = suelo,
		radio = radio,
	})
	sonidoEnemigo(e, SONIDO_PISOTON, 1, 3)
	for _, plr in ipairs(Players:GetPlayers()) do
		local r = raizValida(plr)
		if r then
			local delta = r.Position - centro
			if plano(delta).Magnitude <= radio and math.abs(r.Position.Y - suelo.Y) <= ALTURA_MAXIMA_ATAQUE + 2 then
				local dano, bloqueado, roto = aplicarDano(plr, e)
				if dano ~= nil then
					enviarFeedback(plr, e, r.Position - e.raiz.Position, dano, bloqueado, roto)
					if bloqueado then
						aturdirPorBloqueo(e, r, r.Position - e.raiz.Position)
					end
				end
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Proyectil magico (Espiritu Amatista): orbe de amatista que vuela hacia el objetivo, lo persigue un poco
-- (cfg.proyectil.guiado) y estalla al tocar a un jugador, el suelo o algo solido, o al agotar su alcance.
-- El dano pasa por SistemaCombate (escudo + Defensa), igual que un golpe cuerpo a cuerpo.
--------------------------------------------------------------------------------

local carpetaProyectiles: Folder? = nil
local function contenedorProyectiles(): Folder
	local f = carpetaProyectiles
	if f and f.Parent then
		return f
	end
	local nueva = Instance.new("Folder")
	nueva.Name = "ProyectilesEnemigos"
	nueva.Parent = Workspace
	carpetaProyectiles = nueva
	return nueva
end

-- Punto desde el que sale la magia: Attachment "PuntoMagia" del modelo o, si no hay, delante del pecho.
local function puntoMagia(e: Enemigo): Vector3
	local at = e.modelo:FindFirstChild("PuntoMagia", true)
	if at and at:IsA("Attachment") then
		return at.WorldPosition
	end
	return e.raiz.Position + frente(e) * 2 + Vector3.new(0, 1, 0)
end

-- Distancia de un punto al segmento a-b (para que un orbe rapido no atraviese al jugador entre dos frames).
local function distanciaSegmento(punto: Vector3, a: Vector3, b: Vector3): number
	local ab = b - a
	local largo2 = ab:Dot(ab)
	local t = if largo2 > 1e-6 then math.clamp((punto - a):Dot(ab) / largo2, 0, 1) else 0
	return (punto - (a + ab * t)).Magnitude
end

local COLOR_ORBE = Color3.fromRGB(196, 120, 255)
local COLOR_ORBE_CLARO = Color3.fromRGB(240, 214, 255)
-- (2026-12-22) Hechizo blanco del Duende Chaman (cfg.proyectil.estilo = "blanco")
local COLOR_BLANCO = Color3.fromRGB(226, 240, 255)
local COLOR_BLANCO_CLARO = Color3.fromRGB(255, 255, 255)

local function crearOrbe(tamano: number, pos: Vector3, blanco: boolean): BasePart
	local COLOR_ORBE = if blanco then COLOR_BLANCO else COLOR_ORBE
	local COLOR_ORBE_CLARO = if blanco then COLOR_BLANCO_CLARO else COLOR_ORBE_CLARO
	local bola = Instance.new("Part")
	bola.Name = if blanco then "HechizoBlanco" else "OrbeAmatista"
	bola.Shape = Enum.PartType.Ball
	bola.Size = Vector3.one * tamano
	bola.Material = Enum.Material.Neon
	bola.Color = COLOR_ORBE
	bola.Anchored = true
	bola.CanCollide = false
	bola.CanQuery = false
	bola.CanTouch = false
	bola.CastShadow = false
	bola.CFrame = CFrame.new(pos)
	local luz = Instance.new("PointLight")
	luz.Color = COLOR_ORBE
	luz.Brightness = 3
	luz.Range = 12
	luz.Shadows = false
	luz.Parent = bola
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, tamano * 0.35, 0)
	a0.Parent = bola
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -tamano * 0.35, 0)
	a1.Parent = bola
	local estela = Instance.new("Trail")
	estela.Attachment0 = a0
	estela.Attachment1 = a1
	estela.Lifetime = if blanco then 0.6 else 0.35
	estela.LightEmission = 1
	estela.FaceCamera = true
	estela.Color = ColorSequence.new(COLOR_ORBE_CLARO, COLOR_ORBE)
	estela.Transparency = NumberSequence.new(0.1, 1)
	estela.WidthScale = NumberSequence.new(1, 0)
	estela.Parent = bola
	local chispas = Instance.new("ParticleEmitter")
	chispas.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	chispas.Color = ColorSequence.new(COLOR_ORBE_CLARO, COLOR_ORBE)
	chispas.LightEmission = 1
	chispas.Rate = 40
	chispas.Lifetime = NumberRange.new(0.3, 0.7)
	chispas.Speed = NumberRange.new(1, 3)
	chispas.SpreadAngle = Vector2.new(180, 180)
	chispas.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, tamano * 0.3), NumberSequenceKeypoint.new(1, 0) })
	chispas.Transparency = NumberSequence.new(0, 1)
	chispas.Parent = bola
	bola.Parent = contenedorProyectiles()
	return bola
end

--------------------------------------------------------------------------------
-- (2026-12-07) Flecha (Esqueleto Arquero, cfg.proyectil.estilo = "flecha"): astil de madera con punta de hierro
-- y plumas, estela clara, trayectoria en parabola (cfg.proyectil.gravedad) apuntada para caer sobre el jugador
-- con media prediccion de su movimiento (rodando se esquiva). Al tocar a un jugador pasa por SistemaCombate
-- (el escudo la para); al tocar el suelo o una pared se queda clavada unos segundos.
--------------------------------------------------------------------------------

local SONIDO_CUERDA = "rbxasset://sounds/swordslash.wav"
local COLOR_ASTIL = Color3.fromRGB(128, 96, 62)
local COLOR_PUNTA = Color3.fromRGB(70, 70, 74)
local COLOR_PLUMAS = Color3.fromRGB(92, 30, 30)
local PREDICCION_FLECHA = 0.5 -- fraccion de la velocidad del jugador que se adelanta al apuntar

local function piezaFlecha(nombre: string, tam: Vector3, color: Color3, material: Enum.Material): BasePart
	local p = Instance.new("Part")
	p.Name = nombre
	p.Size = tam
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

-- Devuelve las piezas de la flecha y su desplazamiento respecto al centro del astil (frente = -Z)
local function crearFlecha(grosor: number): ({ BasePart }, { CFrame }, Model)
	local modelo = Instance.new("Model")
	modelo.Name = "FlechaEsqueleto"
	local astil = piezaFlecha("Astil", Vector3.new(grosor, grosor, 2.8), COLOR_ASTIL, Enum.Material.Wood)
	local punta = piezaFlecha("Punta", Vector3.new(0.3, 0.3, 0.5), COLOR_PUNTA, Enum.Material.Metal)
	local plumaA = piezaFlecha("PlumaA", Vector3.new(0.03, 0.36, 0.62), COLOR_PLUMAS, Enum.Material.Fabric)
	local plumaB = piezaFlecha("PlumaB", Vector3.new(0.36, 0.03, 0.62), COLOR_PLUMAS, Enum.Material.Fabric)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.1, 1.2)
	a0.Parent = astil
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.1, 1.2)
	a1.Parent = astil
	local estela = Instance.new("Trail")
	estela.Name = "Estela"
	estela.Attachment0 = a0
	estela.Attachment1 = a1
	estela.Lifetime = 0.3
	estela.FaceCamera = true
	estela.LightEmission = 0.3
	estela.Color = ColorSequence.new(Color3.fromRGB(235, 235, 225), Color3.fromRGB(170, 170, 165))
	estela.Transparency = NumberSequence.new(0.35, 1)
	estela.WidthScale = NumberSequence.new(1, 0.2)
	estela.Parent = astil
	local piezas = { astil, punta, plumaA, plumaB }
	local desplazamientos = {
		CFrame.identity,
		CFrame.new(0, 0, -1.6) * CFrame.Angles(0, 0, math.rad(45)),
		CFrame.new(0, 0, 1.1),
		CFrame.new(0, 0, 1.1),
	}
	for _, p in ipairs(piezas) do
		p.Parent = modelo
	end
	modelo.PrimaryPart = astil
	modelo.Parent = contenedorProyectiles()
	return piezas, desplazamientos, modelo
end

-- Direccion de tiro para que un proyectil de velocidad v y gravedad g caiga en `destino` (tiro tenso)
local function direccionBalistica(origen: Vector3, destino: Vector3, v: number, g: number): Vector3
	local delta = destino - origen
	local horizontal = Vector3.new(delta.X, 0, delta.Z)
	local d = horizontal.Magnitude
	if d < 0.5 or g <= 0 then
		return if delta.Magnitude > 0.05 then delta.Unit else Vector3.new(0, 0, -1)
	end
	local v2 = v * v
	local disc = v2 * v2 - g * (g * d * d + 2 * delta.Y * v2)
	local angulo = if disc < 0 then math.rad(40) else math.atan((v2 - math.sqrt(disc)) / (g * d))
	return horizontal.Unit * math.cos(angulo) + Vector3.yAxis * math.sin(angulo)
end

local function sonarCuerda(e: Enemigo)
	local s = Instance.new("Sound")
	s.SoundId = SONIDO_CUERDA
	s.Volume = 0.55
	s.PlaybackSpeed = 1.75
	s.RollOffMaxDistance = 90
	s.Parent = e.raiz
	s:Play()
	Debris:AddItem(s, 2)
end

local function lanzarFlecha(e: Enemigo, objetivo: Player, p: ConfigEnemigos.ConfigProyectil)
	local origen = puntoMagia(e)
	local g = p.gravedad or 0
	local r = raizValida(objetivo)
	local dir: Vector3
	if r then
		local vuelo = (r.Position - origen).Magnitude / p.velocidad
		local v = r.AssemblyLinearVelocity
		local destino = r.Position + Vector3.new(v.X, 0, v.Z) * vuelo * PREDICCION_FLECHA
		dir = direccionBalistica(origen, destino, p.velocidad, g)
	else
		dir = frente(e)
	end
	local velocidad = dir * p.velocidad
	local piezas, desplazamientos, modelo = crearFlecha(p.tamano)
	sonarCuerda(e)

	local excluir: { Instance } = { e.modelo, contenedorProyectiles() }
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then
			table.insert(excluir, plr.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluir
	params.RespectCanCollide = true

	local cframes = table.create(#piezas)
	local function colocar(pos: Vector3, haciaDonde: Vector3)
		local base = CFrame.lookAt(pos, pos + haciaDonde)
		for i, off in ipairs(desplazamientos) do
			cframes[i] = base * off
		end
		Workspace:BulkMoveTo(piezas, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
	local pos = origen
	colocar(pos, velocidad)

	local recorrido = 0
	local terminado = false
	local conexion: RBXScriptConnection? = nil
	local function acabar(clavada: Vector3?)
		if terminado then
			return
		end
		terminado = true
		if conexion then
			conexion:Disconnect()
		end
		if clavada and velocidad.Magnitude > 0.1 then
			-- Clavada: la punta entra un poco en la superficie y la flecha se queda unos segundos
			local estela = piezas[1]:FindFirstChild("Estela")
			if estela then
				estela:Destroy()
			end
			colocar(clavada - velocidad.Unit * 0.9, velocidad)
			Debris:AddItem(modelo, 6)
		else
			modelo:Destroy()
		end
	end
	conexion = RunService.Heartbeat:Connect(function(dt: number)
		if terminado then
			return
		end
		velocidad -= Vector3.new(0, g * dt, 0)
		local paso = velocidad * dt
		for _, plr in ipairs(Players:GetPlayers()) do
			local rp = raizValida(plr)
			if rp and distanciaSegmento(rp.Position, pos, pos + paso) <= p.radio then
				local dano, bloqueado, roto = aplicarDano(plr, e)
				if dano ~= nil then
					enviarFeedback(plr, e, rp.Position - pos, dano, bloqueado, roto)
				end
				acabar(nil)
				return
			end
		end
		local choque = Workspace:Raycast(pos, paso, params)
		if choque then
			acabar(choque.Position)
			return
		end
		pos += paso
		recorrido += paso.Magnitude
		colocar(pos, velocidad)
		if recorrido >= p.alcanceMax then
			acabar(nil)
		end
	end)
	task.delay(p.alcanceMax / p.velocidad + 2, function()
		acabar(nil) -- seguridad: nunca queda una flecha volando
	end)
end

local function lanzarProyectil(e: Enemigo, objetivo: Player)
	local p = e.cfg.proyectil
	if not p then
		return
	end
	if p.estilo == "flecha" then
		lanzarFlecha(e, objetivo, p)
		return
	end
	local blanco = p.estilo == "blanco"
	local origen = puntoMagia(e) + frente(e) * (p.adelanto or 0)
	local r = raizValida(objetivo)
	local dir = if r then r.Position - origen else frente(e)
	dir = if dir.Magnitude > 0.05 then dir.Unit else frente(e)
	local bola = crearOrbe(p.tamano, origen, blanco)
	-- quien no ve al duende de la mision tampoco ve su hechizo (VisibilidadDuendes) ni choca con el
	for _, atributo in ipairs({ MisionMinero.ATR_ES_DUENDE, MisionMinero.ATR_ID_DUENDE }) do
		bola:SetAttribute(atributo, e.modelo:GetAttribute(atributo))
	end
	if e.modelo:GetAttribute(MisionMinero.ATR_ES_DUENDE) == true then
		CollectionService:AddTag(bola, MisionMinero.ETIQUETA_DUENDE)
	end
	sonidoEnemigo(e, SONIDO_BRASAS, 0.8, 2)

	local excluir: { Instance } = { e.modelo, contenedorProyectiles() }
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then
			table.insert(excluir, plr.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluir
	params.RespectCanCollide = true

	local pos = origen
	local recorrido = 0
	local terminado = false
	local conexion: RBXScriptConnection? = nil
	local function estallar(punto: Vector3)
		if terminado then
			return
		end
		terminado = true
		if conexion then
			conexion:Disconnect()
		end
		bola:Destroy()
		ReaccionCombate:FireAllClients({ tipo = "onda", modelo = e.modelo, direccion = dir, punto = punto, radio = 4, estilo = p.estilo })
	end
	conexion = RunService.Heartbeat:Connect(function(dt: number)
		if terminado then
			return
		end
		local rr = raizValida(objetivo)
		if rr and p.guiado > 0 then
			local hacia = rr.Position - pos
			if hacia.Magnitude > 0.1 then
				dir = dir:Lerp(hacia.Unit, math.min(1, p.guiado * dt)).Unit
			end
		end
		local paso = dir * p.velocidad * dt
		for _, plr in ipairs(Players:GetPlayers()) do
			local rp = raizValida(plr)
			if rp and distanciaSegmento(rp.Position, pos, pos + paso) <= p.radio and MisionMinero.visiblePara(plr, e.modelo) then
				local dano, bloqueado, roto = aplicarDano(plr, e)
				if dano ~= nil then
					enviarFeedback(plr, e, rp.Position - pos, dano, bloqueado, roto)
				end
				estallar(rp.Position)
				return
			end
		end
		local choque = Workspace:Raycast(pos, paso, params)
		if choque then
			estallar(choque.Position)
			return
		end
		pos += paso
		recorrido += paso.Magnitude
		bola.CFrame = CFrame.lookAt(pos, pos + dir)
		if recorrido >= p.alcanceMax then
			estallar(pos)
		end
	end)
	task.delay(p.alcanceMax / p.velocidad + 2, function()
		estallar(pos) -- seguridad: nunca queda un orbe huerfano
	end)
end

local function resolverImpacto(e: Enemigo, objetivo: Player)
	if not sigueVivo(e) then
		return
	end
	if e.cfg.proyectil then
		lanzarProyectil(e, objetivo)
		return
	end
	local radioArea = e.cfg.radioArea
	if radioArea and radioArea > 0 then
		resolverImpactoArea(e, radioArea)
		return
	end
	local r = raizValida(objetivo)
	if not r then
		return
	end
	local delta = r.Position - e.raiz.Position
	local dist = plano(delta).Magnitude
	if dist > e.cfg.alcance + TOLERANCIA_IMPACTO or math.abs(delta.Y) > ALTURA_MAXIMA_ATAQUE then
		return -- el jugador esquivo
	end
	if dist > 1.5 and not mirandoA(e, delta, 0.1) then
		return
	end
	local dano, bloqueado, roto = aplicarDano(objetivo, e)
	if dano == nil then
		return
	end
	enviarFeedback(objetivo, e, delta, dano, bloqueado, roto)
	-- (2026-12-23) Golpe por contacto con veneno: solo si ha hecho dano (el escudo lo evita; la guardia rota, no)
	local veneno = e.cfg.veneno
	if veneno and dano > 0 and (not bloqueado or roto) then
		VenenoJugador.aplicar(objetivo, veneno)
	end
	if bloqueado then
		aturdirPorBloqueo(e, r, delta)
	end
end

-- (2026-12-12) Chispazo de la Espada Nv.10 (SistemaCombate): mientras RalentizadoHasta no haya pasado, el enemigo
-- camina a FactorRalentizado de su velocidad y los ataques que empiece tardan LentitudAtaques veces mas en volver.
local function ralentizado(e: Enemigo, ahora: number): (number, number)
	local hasta = e.modelo:GetAttribute("RalentizadoHasta")
	if type(hasta) ~= "number" or ahora >= hasta then
		return 1, 1
	end
	local f = e.modelo:GetAttribute("FactorRalentizado")
	local l = e.modelo:GetAttribute("LentitudAtaques")
	return (if type(f) == "number" then math.clamp(f, 0.2, 1) else 0.6), (if type(l) == "number" then math.clamp(l, 1, 2) else 1.35)
end

local function velocidadActual(e: Enemigo, ahora: number): number
	local factor = ralentizado(e, ahora)
	return e.cfg.velocidad * factor
end

local function iniciarAtaque(e: Enemigo, objetivo: Player, ahora: number)
	local cfg = e.cfg
	fijarEstado(e, "Atacar")
	e.finAtaque = ahora + cfg.duracionAtaque
	local _, lentitud = ralentizado(e, ahora)
	e.proximoAtaque = ahora + cfg.cooldown * lentitud
	e.seq += 1
	e.modelo:SetAttribute("AtaqueSeq", e.seq)
	detener(e)
	-- (2026-12-23) Enemigos con clips (La Parca y su cortejo): AnimadorEnemigos los reproduce desde ClipInicio
	local clips = cfg.clips
	if clips and #clips > 0 then
		e.modelo:SetAttribute("RitmoIA", cfg.ritmo or 1)
		e.modelo:SetAttribute("ClipInicio", Workspace:GetServerTimeNow())
		e.modelo:SetAttribute("ClipIA", clips[e.seq % #clips + 1])
	end

	-- Conjuro (magos): los clientes muestran el orbe cargandose en el punto de magia hasta que sale
	-- (los arqueros no: su tensado es la propia pose de ataque)
	if cfg.proyectil and cfg.proyectil.estilo ~= "flecha" then
		ReaccionCombate:FireAllClients({
			tipo = "conjuro",
			modelo = e.modelo,
			punto = puntoMagia(e),
			direccion = frente(e),
			duracion = cfg.impacto,
			estilo = cfg.proyectil.estilo,
		})
	end

	-- Embestida fisica real (Arana, Lobo con salto, Bandido) justo antes del impacto
	if cfg.embestida > 0 and cfg.duracionEmbestida > 0 then
		local inicio = math.max(0, cfg.impacto - cfg.duracionEmbestida)
		task.delay(inicio, function()
			if not sigueVivo(e) or e.estado ~= "Atacar" then
				return
			end
			local r = raizValida(objetivo)
			local dir = if r then plano(r.Position - e.raiz.Position) else frente(e)
			if dir.Magnitude < 0.05 then
				return
			end
			dir = dir.Unit
			e.humanoid.WalkSpeed = cfg.embestida
			e.humanoid:MoveTo(e.raiz.Position + dir * (cfg.embestida * cfg.duracionEmbestida * 1.2))
			if cfg.salto then
				e.humanoid.Jump = true
			end
			task.delay(cfg.duracionEmbestida, function()
				if e.humanoid.Parent then
					e.humanoid.WalkSpeed = cfg.velocidad
					if sigueVivo(e) then
						detener(e)
					end
				end
			end)
		end)
	end

	task.delay(cfg.impacto, function()
		resolverImpacto(e, objetivo)
	end)
	-- (2026-12-23) Rafagas (Velocista): cada corte se resuelve por separado, asi se puede salir a mitad
	local impactos = cfg.impactos
	if impactos then
		for i = 2, #impactos do
			task.delay(impactos[i], function()
				if sigueVivo(e) and e.estado == "Atacar" then
					resolverImpacto(e, objetivo)
				end
			end)
		end
	end
end

-- Embestida rodante (Golem de Carbon): se encoge (prep), rueda hacia el objetivo y arrolla.
local function iniciarRodada(e: Enemigo, objetivo: Player, ahora: number)
	local rodar = e.cfg.rodar
	if not rodar then
		return
	end
	fijarEstado(e, "Rodar")
	e.finAtaque = ahora + rodar.preparacion + rodar.duracion + 0.35
	e.proximoRodar = ahora + rodar.enfriamiento
	e.proximoAtaque = math.max(e.proximoAtaque, e.finAtaque + 0.8)
	detener(e)
	e.modelo:SetAttribute("Rodando", "prep")
	sonidoEnemigo(e, SONIDO_BRASAS, 0.8, 2)

	task.delay(rodar.preparacion, function()
		if not sigueVivo(e) or e.estado ~= "Rodar" then
			e.modelo:SetAttribute("Rodando", nil)
			return
		end
		local r = raizValida(objetivo)
		local dir = if r then plano(r.Position - e.raiz.Position) else frente(e)
		dir = if dir.Magnitude > 0.05 then dir.Unit else frente(e)
		mirar(e, dir)
		e.modelo:SetAttribute("Rodando", "rueda")
		e.modelo:SetAttribute("DireccionRodada", dir)
		sonidoEnemigo(e, SONIDO_RODAR, 1, rodar.duracion + 1)
		local estela = e.modelo:FindFirstChild("EstelaBrasas", true)
		if estela and estela:IsA("ParticleEmitter") then
			estela.Enabled = true
			task.delay(rodar.duracion, function()
				estela.Enabled = false
			end)
		end
		local hum = e.humanoid
		hum.WalkSpeed = rodar.velocidad
		hum:MoveTo(e.raiz.Position + dir * (rodar.velocidad * rodar.duracion + 4))

		local golpeados: { [Player]: boolean } = {}
		local fin = os.clock() + rodar.duracion
		while os.clock() < fin and sigueVivo(e) and e.estado == "Rodar" do
			for _, plr in ipairs(Players:GetPlayers()) do
				local rp = raizValida(plr)
				if rp and not golpeados[plr] then
					local delta = rp.Position - e.raiz.Position
					if plano(delta).Magnitude <= rodar.radioGolpe and math.abs(delta.Y) <= ALTURA_MAXIMA_ATAQUE then
						golpeados[plr] = true
						local dano, bloqueado, roto = aplicarDano(plr, e)
						if dano ~= nil then
							enviarFeedback(plr, e, delta, dano, bloqueado, roto)
							if bloqueado then
								-- el escudo frena la bola: se para en seco aturdido
								aturdirPorBloqueo(e, rp, delta)
								fin = 0
							end
						end
					end
				end
			end
			task.wait(0.1)
		end
		if hum.Parent then
			hum.WalkSpeed = e.cfg.velocidad
			if sigueVivo(e) then
				detener(e)
			end
		end
		e.modelo:SetAttribute("Rodando", nil)
		if sigueVivo(e) and e.estado == "Rodar" then
			e.finAtaque = os.clock() + 0.35 -- se despliega antes de volver a perseguir
		end
	end)
end

--------------------------------------------------------------------------------
-- Bucle de IA
--------------------------------------------------------------------------------

-- haciaObjetivo: direccion hacia el jugador que persigue (para calcular el rodeo).
local function comprobarAtasco(e: Enemigo, ahora: number, pos: Vector3, haciaObjetivo: Vector3?)
	if ahora - e.ultimoControlAtasco < INTERVALO_ATASCO then
		return
	end
	local movido = plano(pos - e.ultimaPosAtasco).Magnitude
	e.ultimoControlAtasco = ahora
	e.ultimaPosAtasco = pos
	if movido < 1 then
		e.atascos += 1
		if not e.cfg.pesado then
			e.humanoid.Jump = true
		end
		-- Persiguiendo y frenado por un obstaculo (p. ej. su propia veta): rodeo lateral, alternando lado
		local h = if haciaObjetivo then plano(haciaObjetivo) else Vector3.zero
		if e.estado == "Perseguir" and h.Magnitude > 0.1 then
			local adelante = h.Unit
			local lateral = Vector3.new(-adelante.Z, 0, adelante.X) * e.ladoDesvio
			e.desvio = pos + lateral * DISTANCIA_RODEO + adelante * 2
			e.desvioHasta = ahora + DURACION_RODEO
			if e.atascos >= 2 then
				e.ladoDesvio = -e.ladoDesvio -- ese lado tampoco sirvio: el siguiente rodeo va por el otro
			end
		end
		if e.estado == "Regresar" and e.atascos >= 4 then
			e.modelo:PivotTo(CFrame.new(e.spawnPos) * e.spawnRot)
			e.atascos = 0
		end
	else
		e.atascos = 0
	end
end

--------------------------------------------------------------------------------
-- (2026-12-07) Guardia con escudo (Esqueleto Guerrero, cfg.guardia): alza el escudo (EstadoIA "Guardia" para la
-- pose de AnimadorEnemigos y atributo Guardia = true para SistemaCombate, que reduce el dano frontal). Suele
-- hacerlo justo cuando el jugador lanza un golpe de cerca. Con la guardia alzada gira despacio (se le puede
-- rodear) y al bajarla contraataca enseguida.
--------------------------------------------------------------------------------

local GIRO_GUARDIA = math.rad(110) -- rad/s con el escudo alzado
local RETIRADA_MAXIMA = 2.5 -- segundos retrocediendo antes de disparar igualmente (arquero acorralado)

-- Suma de las secuencias de golpe que SistemaCombate publica en el Player (cambia con cada ataque)
local function seqGolpesJugador(player: Player): number
	local s = 0
	for _, nombre in ipairs({ "AnimTajo", "AnimMazazo", "AnimHachazo", "AnimGuadana", "AnimBaculo", "AnimArco" }) do
		local v = player:GetAttribute(nombre)
		if typeof(v) == "Vector2" then
			s += v.X
		end
	end
	return s
end

local function terminarGuardia(e: Enemigo)
	e.guardiaHasta = 0
	if e.modelo:GetAttribute("Guardia") ~= nil then
		e.modelo:SetAttribute("Guardia", nil)
	end
end

local function iniciarGuardia(e: Enemigo, ahora: number, guardia: ConfigEnemigos.ConfigGuardia)
	fijarEstado(e, "Guardia")
	e.modelo:SetAttribute("Guardia", true)
	e.guardiaHasta = ahora + guardia.duracion
	e.proximaGuardia = ahora + guardia.duracion + guardia.enfriamiento
	-- contraataque al bajar el escudo
	e.proximoAtaque = math.max(e.proximoAtaque, ahora + guardia.duracion + 0.1)
	detener(e)
end

-- Gira hacia `direccion` como mucho `velocidad` rad/s
local function mirarLento(e: Enemigo, direccion: Vector3, velocidad: number)
	local d = plano(direccion)
	if d.Magnitude < 0.05 then
		return
	end
	local actual = frente(e)
	local angActual = math.atan2(-actual.X, -actual.Z)
	local angDeseado = math.atan2(-d.X, -d.Z)
	local diferencia = (angDeseado - angActual + math.pi) % (2 * math.pi) - math.pi
	local maximo = velocidad * TICK_IA
	local nuevo = angActual + math.clamp(diferencia, -maximo, maximo)
	mirar(e, Vector3.new(-math.sin(nuevo), 0, -math.cos(nuevo)))
end

local function actualizarEnemigo(e: Enemigo, ahora: number)
	local cfg = e.cfg
	local hum = e.humanoid
	local pos = e.raiz.Position

	-- (2026-12-23) ControlExterno = true: JefeCementerio mueve el modelo y decide sus ataques (entrada, formacion y todo el
	-- combate de La Parca). La IA solo conserva el rig y el registro; al soltarlo empieza de cero donde este.
	if e.modelo:GetAttribute("ControlExterno") == true then
		e.externo = true
		return
	elseif e.externo then
		e.externo = false
		e.spawnPos = pos
		e.spawnRot = e.raiz.CFrame.Rotation
		e.alinear.CFrame = e.spawnRot
		e.objetivo = nil
		e.finAtaque = 0
		e.proximoAtaque = ahora + 0.6
		e.proximaGuardia = ahora + 1.5
		e.ultimaPosAtasco = pos
		e.ultimoControlAtasco = ahora
		hum.WalkSpeed = cfg.velocidad
		fijarEstado(e, "Idle")
	end

	-- Aturdido (espadazo o golpe bloqueado): ni se mueve ni empieza ataques nuevos.
	-- Un ataque ya iniciado sigue su curso (su impacto esta programado).
	local aturdidoHasta = e.modelo:GetAttribute("AturdidoHasta")
	if type(aturdidoHasta) == "number" and ahora < aturdidoHasta then
		if e.guardiaHasta > 0 then
			terminarGuardia(e) -- un golpe por la espalda le hace bajar el escudo
		end
		if e.estado ~= "Atacar" or ahora >= e.finAtaque then
			hum:Move(Vector3.zero) -- cancela el MoveTo sin frenar el empujon fisico
			fijarEstado(e, "Aturdido")
		end
		return
	end

	if e.estado == "Atacar" then
		if ahora < e.finAtaque then
			local r = raizValida(e.objetivo)
			if r then
				mirar(e, r.Position - pos)
			end
			return
		end
		fijarEstado(e, "Perseguir")
	elseif e.estado == "Rodar" then
		-- la rodada la mueve su propia corrutina (iniciarRodada); aqui solo se espera a que termine
		if ahora < e.finAtaque then
			if e.modelo:GetAttribute("Rodando") == "prep" then
				local r = raizValida(e.objetivo)
				if r then
					mirar(e, r.Position - pos) -- apunta mientras se encoge
				end
			end
			return
		end
		e.modelo:SetAttribute("Rodando", nil)
		fijarEstado(e, "Perseguir")
	elseif e.estado == "Guardia" then
		local r = raizValida(e.objetivo)
		if ahora < e.guardiaHasta and r then
			mirarLento(e, r.Position - pos, GIRO_GUARDIA)
			return
		end
		terminarGuardia(e)
		fijarEstado(e, "Perseguir")
	end

	local distSpawn = plano(pos - e.spawnPos).Magnitude

	-- Validar objetivo actual
	local objetivo = e.objetivo
	if objetivo then
		local r = raizValida(objetivo)
		if
			not r
			or plano(r.Position - pos).Magnitude > (cfg.desaggro or RADIO_DESAGGRO)
			or distSpawn > (cfg.correa or CORREA_SPAWN)
			or not MisionMinero.visiblePara(objetivo, e.modelo)
		then
			objetivo = nil
		end
	end
	-- Buscar uno nuevo (mientras regresa solo si aun esta cerca de casa)
	if not objetivo and (e.estado ~= "Regresar" or distSpawn < (cfg.correa or CORREA_SPAWN) * 0.5) then
		objetivo = buscarJugador(e.modelo, pos, cfg.aggro or RADIO_AGGRO)
	end
	e.objetivo = objetivo

	if objetivo then
		local r = raizValida(objetivo) :: BasePart
		local delta = r.Position - pos
		local dist = plano(delta).Magnitude
		mirar(e, delta)
		local rodar = cfg.rodar
		if
			rodar
			and ahora >= e.proximoRodar
			and ahora >= e.proximoAtaque - cfg.cooldown * 0.5
			and dist >= rodar.distanciaMin
			and dist <= rodar.distanciaMax
			and math.abs(delta.Y) <= ALTURA_MAXIMA_ATAQUE
			and mirandoA(e, delta, 0.6)
		then
			iniciarRodada(e, objetivo, ahora)
			return
		end
		local guardia = cfg.guardia
		if guardia then
			local seqJugador = seqGolpesJugador(objetivo)
			local golpeo = e.seqJugadorVisto >= 0 and seqJugador ~= e.seqJugadorVisto
			e.seqJugadorVisto = seqJugador
			if ahora >= e.proximaGuardia and dist <= cfg.alcance + 4 and math.abs(delta.Y) <= ALTURA_MAXIMA_ATAQUE then
				local probabilidad = if golpeo then math.min(0.9, guardia.probabilidad * 2) else guardia.probabilidad * 0.06
				if math.random() < probabilidad then
					iniciarGuardia(e, ahora, guardia)
					return
				end
			end
		end
		if dist <= cfg.alcance and math.abs(delta.Y) <= ALTURA_MAXIMA_ATAQUE then
			local minima = cfg.distanciaMinima
			local arquero = cfg.proyectil ~= nil and cfg.proyectil.estilo == "flecha"
			local retroceder = minima ~= nil and dist < minima and (ahora < e.proximoAtaque or (arquero and dist < minima * 0.6))
			if retroceder and arquero then
				-- Arquero: retrocede aunque tenga la flecha lista si estas encima; acorralado, dispara igualmente
				local inicio = e.inicioRetirada or ahora
				e.inicioRetirada = inicio
				if ahora - inicio > RETIRADA_MAXIMA and ahora >= e.proximoAtaque then
					retroceder = false
				end
			end
			if retroceder then
				-- Mago / arquero demasiado cerca del jugador: retrocede sin dejar de mirarle mientras recarga
				local atras = -plano(delta)
				atras = if atras.Magnitude > 0.05 then atras.Unit else -frente(e)
				hum.WalkSpeed = velocidadActual(e, ahora)
				hum:MoveTo(pos + atras * 8)
				fijarEstado(e, "Perseguir")
				return
			end
			e.inicioRetirada = nil
			detener(e)
			fijarEstado(e, "Perseguir")
			if ahora >= e.proximoAtaque and mirandoA(e, delta, 0.5) then
				iniciarAtaque(e, objetivo, ahora)
			end
		else
			hum.WalkSpeed = velocidadActual(e, ahora)
			local destino = r.Position
			if dist > 0.1 then
				destino = r.Position - plano(delta).Unit * (cfg.alcance * 0.5)
			end
			-- Rodeo: la IA va en linea recta; si una roca la frena se desvia un momento hacia un lado
			local desvio = e.desvio
			if desvio and ahora < e.desvioHasta then
				destino = desvio
			else
				e.desvio = nil
			end
			hum:MoveTo(destino)
			fijarEstado(e, "Perseguir")
			comprobarAtasco(e, ahora, pos, delta)
		end
		return
	end

	-- Sin objetivo: volver al punto de aparicion
	if distSpawn > DISTANCIA_LLEGADA_SPAWN then
		if e.estado ~= "Regresar" then
			e.atascos = 0
			e.ultimoControlAtasco = ahora
			e.ultimaPosAtasco = pos
		end
		fijarEstado(e, "Regresar")
		hum.WalkSpeed = velocidadActual(e, ahora)
		hum:MoveTo(e.spawnPos)
		mirar(e, e.spawnPos - pos)
		comprobarAtasco(e, ahora, pos)
	else
		if e.estado ~= "Idle" then
			detener(e)
			if ConfigEnemigos.CURAR_AL_REGRESAR and hum.Health > 0 then
				hum.Health = hum.MaxHealth
			end
			fijarEstado(e, "Idle")
		end
		e.alinear.CFrame = e.spawnRot
	end
end

--------------------------------------------------------------------------------
-- Registro de enemigos
--------------------------------------------------------------------------------

local function retirar(modelo: Model)
	local e = enemigos[modelo]
	if not e then
		return
	end
	enemigos[modelo] = nil
	for _, c in ipairs(e.conexiones) do
		c:Disconnect()
	end
end

local function configurarHumanoid(hum: Humanoid, cfg: ConfigEnemigos.ConfigTipo, alturaCadera: number)
	hum.BreakJointsOnDeath = false
	hum.RequiresNeck = false
	hum.RigType = Enum.HumanoidRigType.R15
	hum.HipHeight = alturaCadera
	hum.AutoRotate = false
	hum.WalkSpeed = cfg.velocidad
	hum.UseJumpPower = true
	hum.JumpPower = if cfg.salto then cfg.potenciaSalto else 30
	for _, estado in ipairs({
		Enum.HumanoidStateType.FallingDown,
		Enum.HumanoidStateType.Ragdoll,
		Enum.HumanoidStateType.Seated,
		Enum.HumanoidStateType.Climbing,
		Enum.HumanoidStateType.PlatformStanding,
	}) do
		hum:SetStateEnabled(estado, false)
	end
end

local function prepararAlineacion(raiz: BasePart, rot: CFrame): AlignOrientation
	local att = raiz:FindFirstChild("AtIAOrientacion")
	if not att or not att:IsA("Attachment") then
		att = Instance.new("Attachment")
		att.Name = "AtIAOrientacion"
		att.Parent = raiz
	end
	local align = raiz:FindFirstChild("AlinearIA")
	if not align or not align:IsA("AlignOrientation") then
		align = Instance.new("AlignOrientation")
		align.Name = "AlinearIA"
		align.Parent = raiz
	end
	local a = align :: AlignOrientation
	a.Mode = Enum.OrientationAlignmentMode.OneAttachment
	a.Attachment0 = att :: Attachment
	a.RigidityEnabled = false
	a.Responsiveness = 18
	a.MaxTorque = 1e8
	a.MaxAngularVelocity = math.huge
	a.CFrame = rot
	a.Enabled = true
	return a
end

local function prepararEnemigo(modelo: Model)
	if enemigos[modelo] or not modelo.Parent then
		return
	end
	if Players:GetPlayerFromCharacter(modelo) then
		return
	end
	local tipo = ConfigEnemigos.tipoDeModelo(modelo)
	if not tipo then
		return
	end
	local hum = modelo:FindFirstChildOfClass("Humanoid")
	local raizInst = modelo.PrimaryPart or modelo:FindFirstChild("HumanoidRootPart")
	if not hum or not raizInst or not raizInst:IsA("BasePart") then
		return
	end
	local raiz = raizInst :: BasePart
	if hum.Health <= 0 or modelo:GetAttribute("Muerto") == true then
		return
	end
	if not modelo.PrimaryPart then
		modelo.PrimaryPart = raiz
	end
	local cfg = ConfigEnemigos.obtenerDe(modelo, tipo)

	-- 0) Frente del modelo: atributo GiroFrontal explicito o deteccion por la cara (antes de montar el rig)
	if type(modelo:GetAttribute("GiroFrontal")) ~= "number" then
		modelo:SetAttribute("GiroFrontal", detectarGiroFrontal(modelo, raiz))
	end

	-- 1) Rig (una sola vez; los clones de reaparicion lo heredan si el prototipo ya estaba montado)
	if modelo:GetAttribute("RigProcedural") ~= true then
		construirRig(modelo, raiz, tipo)
	end
	local cadera = modelo:GetAttribute("AlturaCaderaIA")
	local alturaCadera = if type(cadera) == "number" then cadera else calcularAlturaCadera(modelo, raiz)

	-- 2) Fisica: solo el HRP colisiona; las extremidades no pesan ni chocan
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") and d ~= raiz then
			d.CanCollide = false
			d.Massless = true
		end
	end
	raiz.CanCollide = true
	raiz.Massless = false

	configurarHumanoid(hum, cfg, alturaCadera)
	pcall(function()
		modelo.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	end)

	local giro = giroFrontal(modelo)
	local yaw = plano((raiz.CFrame * CFrame.Angles(0, giro, 0)).LookVector)
	local spawnRot = if yaw.Magnitude > 0.01
		then CFrame.lookAt(Vector3.zero, yaw.Unit) * CFrame.Angles(0, -giro, 0)
		else raiz.CFrame.Rotation
	local alinear = prepararAlineacion(raiz, spawnRot)

	modelo:SetAttribute("TipoEnemigo", tipo)
	modelo:SetAttribute("IAControlada", true)
	modelo:SetAttribute("EstadoIA", "Idle")
	local seqPrevio = modelo:GetAttribute("AtaqueSeq")
	local seq = if type(seqPrevio) == "number" then seqPrevio else 0
	modelo:SetAttribute("AtaqueSeq", seq)
	CollectionService:AddTag(modelo, ConfigEnemigos.ETIQUETA)

	local ahora = os.clock()
	local e: Enemigo = {
		modelo = modelo,
		humanoid = hum,
		raiz = raiz,
		tipo = tipo,
		cfg = cfg,
		giro = giro,
		spawnPos = raiz.Position,
		spawnRot = spawnRot,
		estado = "Idle",
		objetivo = nil,
		proximoAtaque = ahora + 1,
		finAtaque = 0,
		seq = seq,
		alinear = alinear,
		ultimaPosAtasco = raiz.Position,
		ultimoControlAtasco = ahora,
		atascos = 0,
		proximoRodar = ahora + 4,
		desvio = nil,
		desvioHasta = 0,
		ladoDesvio = if math.random() < 0.5 then 1 else -1,
		conexiones = {},
		guardiaHasta = 0,
		proximaGuardia = ahora + 1.5,
		seqJugadorVisto = -1,
		inicioRetirada = nil,
		externo = false,
	}
	modelo:SetAttribute("Rodando", nil)
	modelo:SetAttribute("Guardia", nil)
	-- (2026-12-23) Animacion de muerte: SistemaCombate deja el cuerpo a la vista estos segundos
	if type(modelo:GetAttribute("MuerteLenta")) ~= "number" then
		modelo:SetAttribute("MuerteLenta", ConfigEnemigos.DURACION_MUERTE[tipo])
	end
	-- Los esqueletos salen de la tumba siempre; el resto hace su aparicion al volver (pose de AnimadorEnemigos).
	-- Hasta entonces ni se mueven ni atacan.
	if
		tipo == "EsqueletoGuerrero"
		or tipo == "EsqueletoArquero"
		or (modelo:GetAttribute("Reaparecido") == true and ConfigEnemigos.DURACION_MUERTE[tipo] ~= nil)
	then
		modelo:SetAttribute("NacioEn", Workspace:GetServerTimeNow())
		modelo:SetAttribute("AturdidoHasta", ahora + ConfigEnemigos.DURACION_NACER)
		e.proximoAtaque = ahora + ConfigEnemigos.DURACION_NACER + 0.6
	end
	enemigos[modelo] = e

	-- 3) Soltar el modelo (todas las piezas ya estan unidas al HRP)
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
		end
	end
	task.defer(function()
		if raiz.Parent and not raiz.Anchored then
			pcall(function()
				raiz:SetNetworkOwner(nil) -- el servidor simula a los enemigos
			end)
		end
	end)

	-- 4) Eventos
	table.insert(
		e.conexiones,
		hum.Died:Connect(function()
			if raiz.Parent then
				raiz.AssemblyLinearVelocity = Vector3.zero
				raiz.Anchored = true -- SistemaCombate oculta el cuerpo; que no caiga del mapa
				raiz.CanCollide = false -- ni estorbe mientras acaba su animacion de muerte (MuerteLenta)
			end
			alinear.Enabled = false
			modelo:SetAttribute("EstadoIA", "Muerto")
			retirar(modelo)
		end)
	)
	table.insert(
		e.conexiones,
		modelo:GetAttributeChangedSignal("UltimoAtacante"):Connect(function()
			local id = modelo:GetAttribute("UltimoAtacante")
			local atacante = if type(id) == "number" then Players:GetPlayerByUserId(id) else nil
			local r = raizValida(atacante)
			if atacante and r and plano(r.Position - raiz.Position).Magnitude <= (cfg.desaggro or RADIO_DESAGGRO) then
				e.objetivo = atacante
				if e.estado == "Idle" or e.estado == "Regresar" then
					fijarEstado(e, "Perseguir")
				end
			end
		end)
	)
	table.insert(
		e.conexiones,
		modelo.AncestryChanged:Connect(function(_, padre)
			if not padre then
				retirar(modelo)
			end
		end)
	)
end

--------------------------------------------------------------------------------
-- Escaneo (mismas carpetas que SistemaCombate) y reapariciones
--------------------------------------------------------------------------------

local function candidato(inst: Instance)
	if inst:IsA("Model") and ConfigEnemigos.tipoDeModelo(inst) and inst:FindFirstChildOfClass("Humanoid") then
		task.defer(prepararEnemigo, inst)
	end
end

local carpetasVigiladas: { [Instance]: boolean } = {}

local function vigilar(contenedor: Instance)
	if carpetasVigiladas[contenedor] then
		return
	end
	carpetasVigiladas[contenedor] = true
	for _, d in ipairs(contenedor:GetDescendants()) do
		candidato(d)
	end
	contenedor.DescendantAdded:Connect(candidato)
end

for _, nombre in ipairs({ "MapaMedieval", "EnemigosMision" }) do
	local c = Workspace:FindFirstChild(nombre)
	if c then
		vigilar(c)
	end
end

-- Enemigos sueltos directamente en Workspace (p. ej. TrolCaverna, GuardianAmatista y EspirituAmatista
-- mientras no tengan zona): solo los que llevan el atributo TipoEnemigo, para no confundir NPCs con Humanoid.
local function enemigoSuelto(inst: Instance): boolean
	return inst:IsA("Model") and type(inst:GetAttribute("TipoEnemigo")) == "string"
end
for _, hijo in ipairs(Workspace:GetChildren()) do
	if enemigoSuelto(hijo) then
		candidato(hijo)
	end
end

Workspace.ChildAdded:Connect(function(child)
	if child.Name == "MapaMedieval" or child.Name == "EnemigosMision" then
		task.wait(0.2)
		vigilar(child)
	elseif enemigoSuelto(child) then
		candidato(child)
	end
end)

local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	acumulado += dt
	if acumulado < TICK_IA then
		return
	end
	acumulado = 0
	local ahora = os.clock()
	for modelo, e in pairs(enemigos) do
		if not modelo.Parent or not e.raiz.Parent or e.humanoid.Health <= 0 or modelo:GetAttribute("Muerto") == true then
			retirar(modelo)
		else
			local ok, err = pcall(actualizarEnemigo, e, ahora)
			if not ok then
				warn("[IAEnemigos] " .. modelo.Name .. ": " .. tostring(err))
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	for _, e in pairs(enemigos) do
		if e.objetivo == player then
			e.objetivo = nil
		end
	end
end)