--!strict
--[[
JefeCementerio (2026-12-23): encuentro del PRIMER JEFE del Cementerio, La Parca y su cortejo de cuatro elites.

Entradas (ServerStorage.EventosCementerio):
  * InvocarJefe  (player, altar)  la dispara SistemaCura cuando el ritual es valido. Aqui se vuelve a validar (noche y
                                  Libro de los Muertos): forzarla de dia o sin el libro acaba en castigo.
  * CastigoAltar (player, motivo, posicion)  SistemaCura la dispara si se intenta invocar fuera de condiciones.
Salidas:
  * EstadoEncuentro (activo, victoria, participantes)  SistemaCura retira y devuelve los esqueletos de la mision.
  * ReplicatedStorage.EstadoJefe (atributos)  Activo, Estado, Nombre, Vida, VidaMaxima, Fase, Elite, Centro, Radio: el HUD.
                                  Barrera (CFrame): muro espectral; mientras existe nadie pasa a la zona de los que esperan.
  * Remotes.EncuentroJefe  telegrafos, proyectiles y efectos (Client/EncuentroJefe).

Maquina de estados:
  Idle -> Spawning -> Gauntlet_Mago -> Gauntlet_Velocista -> Gauntlet_Titan -> Gauntlet_Guerrero -> Boss_Phase1 ->
  Boss_Phase2 -> Defeated -> Idle          (cualquiera, con la arena vacia) -> Reset -> Idle

Balance, tiempos y recompensas: ReplicatedStorage.DatosPrimerJefe (lo genera diseño3d/PrimerJefe/datos_combate.py).
Vida, escudo, Defensa y bajas siguen siendo de SistemaCombate; los elites pelean con IAEnemigos y La Parca con este script
(atributo ControlExterno). Telemetria: lineas "[JefeCementerio][telemetria]" y atributos Total* de este script.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Datos = require(ReplicatedStorage:WaitForChild("DatosPrimerJefe"))
local Geometria = require(ReplicatedStorage:WaitForChild("GeometriaJefe"))
local ObjetosUnicos = require(ServerScriptService:WaitForChild("ObjetosUnicos"))
local BotinEnemigos = require(ServerScriptService:WaitForChild("BotinEnemigos"))
local ModeloPrimerJefe = require(ServerStorage:WaitForChild("ModeloPrimerJefe"))

local E = Datos.ENCUENTRO
local ATAQUES = Datos.ATAQUES :: { [string]: any }
local EVENTOS = Datos.EVENTOS :: { [string]: { [string]: any } }
local JEFE = "JefeParca"
local NOMBRE_LIBRO = "LibroDeLosMuertos"

-- Disposicion respecto a la cruz del altar, en studs hacia las tumbas
local DIST_ALTAR = 11.5 -- La Parca aparece sobre la plataforma
local DIST_FORMACION = 27 -- linea de los elites
local DIST_CENTRO = 38 -- centro de la arena
local ANCHO_BARRERA = 148 -- de muro a muro del cementerio
local PROFUNDIDAD = 45 -- los modelos esperan enterrados hasta su entrada

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local function asegurar(clase: string, nombre: string, padre: Instance): any
	local x = padre:FindFirstChild(nombre)
	if not x or x.ClassName ~= clase then
		x = Instance.new(clase :: any)
		x.Name = nombre
		x.Parent = padre
	end
	return x
end
local EncuentroJefe: RemoteEvent = asegurar("RemoteEvent", "EncuentroJefe", Remotes)
local FeedbackDano: RemoteEvent = asegurar("RemoteEvent", "FeedbackDano", Remotes)
local Aviso: RemoteEvent = asegurar("RemoteEvent", "Aviso", Remotes)
local eventos = asegurar("Folder", "EventosCementerio", ServerStorage)
local InvocarJefe: BindableEvent = asegurar("BindableEvent", "InvocarJefe", eventos)
local CastigoAltar: BindableEvent = asegurar("BindableEvent", "CastigoAltar", eventos)
local EstadoEncuentro: BindableEvent = asegurar("BindableEvent", "EstadoEncuentro", eventos)
local EstadoJefe: Folder = asegurar("Folder", "EstadoJefe", ReplicatedStorage)

--------------------------------------------------------------------------------
-- Telemetria
--------------------------------------------------------------------------------

local function telemetria(evento: string, detalle: string?)
	local clave = "Total" .. evento
	script:SetAttribute(clave, ((script:GetAttribute(clave) :: number?) or 0) + 1)
	print(string.format("[JefeCementerio][telemetria] %s %s", evento, detalle or ""))
end

--------------------------------------------------------------------------------
-- Estado
--------------------------------------------------------------------------------

type Encuentro = {
	cruz: Vector3, -- base de la cruz del altar
	dir: Vector3, -- del altar hacia las tumbas
	centro: Vector3,
	suelo: number,
	modelos: { [string]: Model },
	enfriamientos: { [string]: number },
	inicio: number,
	vaciaDesde: number?,
	fase: number,
	barrera: boolean, -- muro levantado: los jugadores no pasan a la zona de los que esperan
	suelto: Model?, -- elite que ya ha salido: tampoco vuelve a cruzar el muro
	conexiones: { RBXScriptConnection },
}

local actual: Encuentro? = nil
local proximaInvocacion = 0

local function plano(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function estado(nombre: string)
	EstadoJefe:SetAttribute("Estado", nombre)
end
EstadoJefe:SetAttribute("Activo", false)
estado("Idle")

local function vigente(e: Encuentro): boolean
	return actual == e
end

-- Espera `s` segundos; false si el encuentro se ha cancelado mientras tanto
local function esperar(e: Encuentro, s: number): boolean
	if s > 0 then
		task.wait(s)
	end
	return vigente(e)
end

local function raizViva(player: Player): BasePart?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local r = char and char:FindFirstChild("HumanoidRootPart")
	if hum and hum.Health > 0 and r and r:IsA("BasePart") and not (char :: Model):FindFirstChildOfClass("ForceField") then
		return r
	end
	return nil
end

local function enArena(e: Encuentro, pos: Vector3, margen: number): boolean
	return plano(pos - e.centro).Magnitude <= E.radioArena + margen and math.abs(pos.Y - e.suelo) < 40
end

local function jugadoresEnArena(e: Encuentro, margen: number): { Player }
	local lista: { Player } = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		local r = raizViva(plr)
		if r and enArena(e, r.Position, margen) then
			table.insert(lista, plr)
		end
	end
	return lista
end

local function objetivoCercano(e: Encuentro, desde: Vector3): (Player?, BasePart?, number)
	local mejor: Player?, raiz: BasePart?, dist = nil, nil, math.huge
	for _, plr in ipairs(jugadoresEnArena(e, 0)) do
		local r = raizViva(plr) :: BasePart
		local d = plano(r.Position - desde).Magnitude
		if d < dist then
			mejor, raiz, dist = plr, r, d
		end
	end
	return mejor, raiz, dist
end

--------------------------------------------------------------------------------
-- Modelos
--------------------------------------------------------------------------------

-- ritmo: velocidad de reproduccion (1 = la de Blender). AnimadorEnemigos lo lee de RitmoIA
local function clip(modelo: Model, nombre: string, ritmo: number?)
	modelo:SetAttribute("RitmoIA", ritmo or 1)
	modelo:SetAttribute("ClipInicio", Workspace:GetServerTimeNow())
	modelo:SetAttribute("ClipIA", nombre)
end

local function raizDe(modelo: Model): BasePart
	return modelo.PrimaryPart :: BasePart
end

-- Coloca el modelo en el suelo, mirando a `mira`
local function colocar(modelo: Model, suelo: Vector3, mira: Vector3)
	local d = plano(mira)
	local cf = CFrame.lookAt(suelo, suelo + (if d.Magnitude > 0.05 then d.Unit else Vector3.new(-1, 0, 0)))
	modelo:PivotTo(cf * CFrame.new(0, ModeloPrimerJefe.alturaRaiz(modelo.Name), 0))
	local alinear = raizDe(modelo):FindFirstChild("AlinearIA")
	if alinear and alinear:IsA("AlignOrientation") then
		alinear.CFrame = cf.Rotation
	end
end

local function girar(modelo: Model, direccion: Vector3)
	local d = plano(direccion)
	local alinear = raizDe(modelo):FindFirstChild("AlinearIA")
	if d.Magnitude > 0.05 and alinear and alinear:IsA("AlignOrientation") then
		alinear.CFrame = CFrame.lookAt(Vector3.zero, d.Unit)
	end
end

local function frenteDe(modelo: Model): Vector3
	return plano(raizDe(modelo).CFrame.LookVector).Unit
end

local function sueloEn(e: Encuentro, pos: Vector3): Vector3
	return Vector3.new(pos.X, e.suelo, pos.Z)
end

local function fijar(modelo: Model, anclado: boolean)
	local r = raizDe(modelo)
	r.AssemblyLinearVelocity = Vector3.zero
	r.Anchored = anclado
	if not anclado then
		pcall(function()
			r:SetNetworkOwner(nil)
		end)
	end
end

-- Crea el modelo enterrado bajo `punto`. SistemaCombate e IAEnemigos lo adoptan al entrar en Workspace.
local function crear(e: Encuentro, tipo: string, punto: Vector3): Model?
	local m = ModeloPrimerJefe.crear(tipo, CFrame.lookAt(punto - Vector3.new(0, PROFUNDIDAD, 0), punto - Vector3.new(0, PROFUNDIDAD, 0) + e.dir))
	m:SetAttribute("SinReaparicion", true)
	m:SetAttribute("ControlExterno", true)
	m:SetAttribute("Invulnerable", true)
	m:SetAttribute("RespetaEsquiva", true)
	m:SetAttribute("RecompensaCompartida", true)
	m:SetAttribute("EncuentroJefe", true)
	m:SetAttribute("MuerteLenta", if tipo == JEFE then EVENTOS[JEFE].Muerte.dur else 0.15)
	m.Parent = Workspace
	e.modelos[tipo] = m
	local limite = os.clock() + 6
	while os.clock() < limite and (m:GetAttribute("IAControlada") ~= true or m:GetAttribute("NivelEnemigo") == nil) do
		task.wait()
	end
	if not vigente(e) or not m.Parent then
		return nil
	end
	if m:GetAttribute("IAControlada") ~= true then
		warn("[JefeCementerio] IAEnemigos no ha adoptado a " .. tipo)
	end
	fijar(m, true)
	return m
end

-- Vida segun los jugadores que hay en la arena en ese momento
local function escalarVida(e: Encuentro, modelo: Model)
	local n = math.clamp(#jugadoresEnArena(e, E.margenSalida), 1, E.maximoJugadoresEscala)
	local base = (Datos.TIPOS :: any)[modelo.Name].vidaMaxima
	local vida = math.floor(base * (1 + E.vidaPorJugadorExtra * (n - 1)))
	local hum = modelo:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.MaxHealth = vida
	hum.Health = vida
	telemetria("Escala", string.format("%s: %d HP con %d jugador(es)", modelo.Name, vida, n))
end

-- El HUD sigue a este modelo
local function publicarEnHud(e: Encuentro, modelo: Model, fase: number)
	local hum = modelo:FindFirstChildOfClass("Humanoid") :: Humanoid
	EstadoJefe:SetAttribute("Nombre", (Datos.TIPOS :: any)[modelo.Name].nombreMostrar)
	EstadoJefe:SetAttribute("Fase", fase)
	local function vida()
		if vigente(e) then
			EstadoJefe:SetAttribute("Vida", math.ceil(hum.Health))
			EstadoJefe:SetAttribute("VidaMaxima", math.ceil(hum.MaxHealth))
		end
	end
	vida()
	table.insert(e.conexiones, hum.HealthChanged:Connect(vida))
end

local function vivo(modelo: Model): boolean
	local hum = modelo:FindFirstChildOfClass("Humanoid")
	return modelo.Parent ~= nil and hum ~= nil and hum.Health > 0 and modelo:GetAttribute("Muerto") ~= true
end

local function enviar(datos: { [string]: any })
	EncuentroJefe:FireAllClients(datos)
end

--------------------------------------------------------------------------------
-- Barrera (2026-12-23): mientras esperan, los elites y La Parca quedan tras un muro espectral. La colision la pone cada
-- cliente (Client/EncuentroJefe), asi el elite invocado lo atraviesa para salir; aqui se devuelve a quien se cuele.
--------------------------------------------------------------------------------

-- Distancia al muro: positiva en la zona de combate, negativa en la de los que esperan
local function trasBarrera(e: Encuentro, pos: Vector3): number
	return plano(pos - e.cruz):Dot(e.dir) - E.distBarrera
end

local function expulsarDeLaZona(e: Encuentro, margen: number)
	local lateral = Vector3.new(-e.dir.Z, 0, e.dir.X)
	for _, plr in ipairs(Players:GetPlayers()) do
		local r = raizViva(plr)
		if r then
			local d = trasBarrera(e, r.Position)
			local lado = plano(r.Position - e.cruz):Dot(lateral)
			if d < margen and d > -E.distBarrera - 25 and math.abs(lado) < ANCHO_BARRERA / 2 and math.abs(r.Position.Y - e.suelo) < 60 then
				local destino = sueloEn(e, e.cruz + e.dir * (E.distBarrera + 10) + lateral * math.clamp(lado, -40, 40)) + Vector3.new(0, 3.5, 0)
				enviar({ tipo = "teleport", de = r.Position - Vector3.new(0, 3, 0), a = destino - Vector3.new(0, 3, 0) })
				local hum = (plr.Character :: Model):FindFirstChildOfClass("Humanoid")
				if hum then
					hum.Sit = false
				end
				r.AssemblyLinearVelocity = Vector3.zero
				local personaje = plr.Character :: Model
				personaje:PivotTo(CFrame.lookAt(destino, destino - e.dir))
			end
		end
	end
end

local function levantarBarrera(e: Encuentro)
	e.barrera = true
	expulsarDeLaZona(e, 3)
	local base = sueloEn(e, e.cruz + e.dir * E.distBarrera)
	EstadoJefe:SetAttribute("AnchoBarrera", ANCHO_BARRERA)
	EstadoJefe:SetAttribute("Barrera", CFrame.lookAt(base, base + e.dir))
end

local function bajarBarrera(e: Encuentro)
	e.barrera = false
	e.suelto = nil
	EstadoJefe:SetAttribute("Barrera", nil)
end

--------------------------------------------------------------------------------
-- Fin del encuentro
--------------------------------------------------------------------------------

local function cerrar(e: Encuentro, victoria: boolean)
	if not vigente(e) then
		return
	end
	bajarBarrera(e)
	actual = nil
	proximaInvocacion = os.clock() + E.enfriamientoReinicio
	for _, c in ipairs(e.conexiones) do
		c:Disconnect()
	end
	for tipo, m in pairs(e.modelos) do
		-- los ya derrotados los retira SistemaCombate cuando acaban su animacion
		if m.Parent and vivo(m) then
			m:Destroy()
		elseif not victoria then
			m:Destroy()
		end
		e.modelos[tipo] = nil
	end
	local participantes: { Player } = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr:GetAttribute("ParticipaJefe") == true then
			table.insert(participantes, plr)
		end
		plr:SetAttribute("ParticipaJefe", nil)
	end
	EstadoJefe:SetAttribute("Activo", false)
	EstadoJefe:SetAttribute("Fase", 0)
	enviar({ tipo = "limpiar" })
	EstadoEncuentro:Fire(false, victoria, participantes)
	estado("Idle")
end

local function reiniciar(e: Encuentro, motivo: string)
	if not vigente(e) then
		return
	end
	telemetria("Reset", string.format("%s en %s a los %d s", motivo, tostring(EstadoJefe:GetAttribute("Estado")), os.clock() - e.inicio))
	estado("Reset")
	enviar({ tipo = "reset", punto = e.centro })
	cerrar(e, false)
end

local function recompensar(e: Encuentro)
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr:GetAttribute("ParticipaJefe") == true then
			local dados: { string } = {}
			for _, id in ipairs({ "GuadanaEspectral", "VestidoParca" }) do
				local ok, entregado, motivo = pcall(BotinEnemigos.entregarUnico, plr, id)
				if ok and entregado then
					table.insert(dados, id)
				elseif not ok then
					warn("[JefeCementerio] recompensa " .. id .. ": " .. tostring(entregado))
				else
					telemetria("RecompensaOmitida", plr.Name .. " " .. id .. ": " .. tostring(motivo))
				end
			end
			if #dados > 0 then
				telemetria("Recompensa", plr.Name .. ": " .. table.concat(dados, ", "))
				enviar({ tipo = "recompensa", jugador = plr.UserId, objetos = dados })
				local textos: { string } = {}
				for _, id in ipairs(dados) do
					table.insert(textos, if id == "GuadanaEspectral" then "su Guadaña Espectral" else "su Vestido")
				end
				Aviso:FireClient(plr, "La Parca ha caído: recibes " .. table.concat(textos, " y ") .. ". Equípalo desde la mochila [B]")
			else
				Aviso:FireClient(plr, "La Parca ha caído de nuevo. Ya tienes su guadaña y su vestido")
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Dano del jefe
--------------------------------------------------------------------------------

-- Un golpe de La Parca a `player`. SistemaCombate aplica escudo, Defensa y voltereta.
local function golpear(e: Encuentro, modelo: Model, player: Player, ataque: any, mult: number, desde: Vector3): boolean
	local r = raizViva(player)
	if not r then
		return false
	end
	local EventosCombate = ServerStorage:FindFirstChild("EventosCombate")
	local danar = EventosCombate and EventosCombate:FindFirstChild("DanarJugadorPorEnemigo")
	if not danar or not danar:IsA("BindableFunction") then
		return false
	end
	modelo:SetAttribute("MultiplicadorDano", mult * (if e.fase >= 2 then E.danoFase2 else 1))
	modelo:SetAttribute("IgnoraEscudo", if table.find(ataque.marcas, "bloqueable") then nil else true)
	local ok, dano, bloqueado, roto = pcall(danar.Invoke, danar, player, modelo)
	modelo:SetAttribute("MultiplicadorDano", nil)
	modelo:SetAttribute("IgnoraEscudo", nil)
	if not ok then
		warn("[JefeCementerio] dano: " .. tostring(dano))
		return false
	end
	if type(dano) ~= "number" then
		return false -- voltereta a tiempo o jugador ya muerto
	end
	local cfg = (Datos.TIPOS :: any)[JEFE]
	local dir = plano(r.Position - desde)
	local parado = bloqueado == true and roto ~= true
	FeedbackDano:FireClient(player, {
		dano = dano,
		bloqueado = bloqueado == true,
		guardiaRota = roto == true,
		direccion = if dir.Magnitude > 0.05 then dir.Unit else frenteDe(modelo),
		fuerza = cfg.knockback * mult * (if parado then 0.4 else 1),
		vertical = cfg.knockbackVertical * (if parado then 0.4 else 1),
		sacudida = cfg.sacudida * (if parado then 0.6 else 1),
		origen = desde,
		tipo = JEFE,
	})
	return true
end

-- Obstaculo solido (lapida, muro) entre el proyectil y el jugador
local function aCubierto(desde: Vector3, hasta: Vector3): boolean
	local excluir: { Instance } = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then
			table.insert(excluir, plr.Character)
		end
	end
	local e = actual
	if e then
		for _, m in pairs(e.modelos) do
			table.insert(excluir, m)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluir
	params.RespectCanCollide = true
	return Workspace:Raycast(desde, hasta - desde, params) ~= nil
end

-- Altura de los pies del jugador sobre el suelo de la arena
local function alturaPies(e: Encuentro, r: BasePart): number
	return r.Position.Y - 3 - e.suelo
end

type Ataque = (e: Encuentro, m: Model, objetivo: Player, a: any, t: any) -> ()

-- Mira al objetivo hasta `hasta` segundos desde ahora (despues la direccion queda fija: ventana de esquiva)
local function apuntar(e: Encuentro, m: Model, objetivo: Player, segundos: number)
	local fin = os.clock() + segundos
	while os.clock() < fin and vigente(e) and vivo(m) do
		local r = raizViva(objetivo)
		if r then
			girar(m, r.Position - raizDe(m).Position)
		end
		task.wait(0.05)
	end
end

-- Dana una vez a cada jugador que este en el arco frontal durante la ventana del golpe
local function ventanaArco(e: Encuentro, m: Model, a: any, duracion: number)
	local golpeados: { [Player]: boolean } = {}
	local fin = os.clock() + duracion
	repeat
		local centro = raizDe(m).Position
		local frente = frenteDe(m)
		for _, plr in ipairs(jugadoresEnArena(e, E.margenSalida)) do
			local r = raizViva(plr)
			if r and not golpeados[plr] then
				local d = plano(r.Position - centro)
				local dentro = d.Magnitude <= a.alcance and alturaPies(e, r) < 11
				local deCara = d.Magnitude < 3 or frente:Dot(d.Unit) >= math.cos(math.rad(a.angulo))
				if dentro and deCara then
					golpeados[plr] = true
					golpear(e, m, plr, a, a.mult, centro)
				end
			end
		end
		task.wait()
	until os.clock() >= fin or not vigente(e) or not vivo(m)
end

local ataques: { [string]: Ataque } = {}

ataques.Tajo = function(e, m, objetivo, a, t)
	local fijo = t.HitStart - 0.35 / t.ritmo
	enviar({ tipo = "telegrafo", forma = "arco", modelo = m, radio = a.alcance, angulo = a.angulo, suelo = e.suelo, dur = t.HitStart })
	apuntar(e, m, objetivo, fijo)
	if not esperar(e, t.HitStart - fijo) or not vivo(m) then
		return
	end
	enviar({ tipo = "tajo", modelo = m, radio = a.alcance })
	ventanaArco(e, m, a, t.HitEnd - t.HitStart)
end

ataques.Barrido = function(e, m, objetivo, a, t)
	local fijo = t.HitStart - 0.3 / t.ritmo
	enviar({ tipo = "telegrafo", forma = "linea", modelo = m, largo = a.alcance, ancho = a.ancho, suelo = e.suelo, dur = t.HitStart })
	apuntar(e, m, objetivo, fijo)
	if not esperar(e, t.HitStart - fijo) or not vivo(m) then
		return
	end
	local origen = sueloEn(e, raizDe(m).Position)
	local dir = frenteDe(m)
	enviar({ tipo = "barrido", origen = origen, dir = dir, ancho = a.ancho, inicio = Workspace:GetServerTimeNow() })
	-- la media luna vuela sola: el jefe ya puede recuperarse
	task.spawn(function()
		local golpeados: { [Player]: boolean } = {}
		local lateral = Vector3.new(-dir.Z, 0, dir.X)
		local t0 = os.clock()
		local previo = 0
		while vigente(e) and vivo(m) do
			local d = Geometria.distanciaBarrido(os.clock() - t0)
			for _, plr in ipairs(jugadoresEnArena(e, E.margenSalida)) do
				local r = raizViva(plr)
				if r and not golpeados[plr] then
					local rel = plano(r.Position - origen)
					local largo = rel:Dot(dir)
					if largo >= previo - 1.5 and largo <= d + 1.5 and math.abs(rel:Dot(lateral)) <= a.ancho / 2 + 0.6 and alturaPies(e, r) < a.altoMax then
						golpeados[plr] = true
						-- a cubierto tras una lapida o un muro no alcanza
						local boca = origen + dir * math.max(0, previo - 3) + lateral * rel:Dot(lateral) + Vector3.new(0, 2.6, 0)
						if not aCubierto(boca, Vector3.new(r.Position.X, boca.Y, r.Position.Z)) and not aCubierto(origen + Vector3.new(0, 2.6, 0), Vector3.new(r.Position.X, e.suelo + 2.6, r.Position.Z)) then
							golpear(e, m, plr, a, a.mult, origen)
						end
					end
				end
			end
			previo = d
			if d >= a.alcance then
				break
			end
			task.wait()
		end
	end)
end

-- Punto al que salta: junto al jugador, por el lado del jefe y siempre dentro de la arena
local function junto(e: Encuentro, desde: Vector3, objetivo: Vector3, separacion: number): Vector3
	local d = plano(objetivo - desde)
	local p = sueloEn(e, objetivo) - (if d.Magnitude > 0.1 then d.Unit else e.dir) * separacion
	local rel = plano(p - e.centro)
	if rel.Magnitude > E.radioArena - 4 then
		p = sueloEn(e, e.centro + rel.Unit * (E.radioArena - 4))
	end
	return p
end

ataques.Embestida = function(e, m, objetivo, a, t)
	local mirada, aviso = 0.25 / t.ritmo, 0.6 / t.ritmo
	apuntar(e, m, objetivo, mirada)
	local r = raizViva(objetivo)
	if not r or not vigente(e) or not vivo(m) then
		return
	end
	local origen = sueloEn(e, raizDe(m).Position)
	local destino = junto(e, origen, r.Position, a.separacion)
	local mira = plano(r.Position - destino)
	enviar({ tipo = "telegrafo", forma = "destino", centro = destino, dir = mira, radio = a.alcance, angulo = a.angulo, dur = t.HitStart - mirada })
	if not esperar(e, aviso) or not vivo(m) then
		return
	end
	enviar({ tipo = "teleport", de = origen, a = destino })
	colocar(m, destino, mira)
	if not esperar(e, t.HitStart - mirada - aviso) or not vivo(m) then
		return
	end
	enviar({ tipo = "tajo", modelo = m, radio = a.alcance })
	ventanaArco(e, m, a, t.HitEnd - t.HitStart)
end

ataques.Tormenta = function(e, m, _objetivo, a, t)
	local centro = sueloEn(e, raizDe(m).Position)
	enviar({ tipo = "telegrafo", forma = "anillo", centro = centro, radios = a.radios, ancho = a.radioGolpe, dur = t.HitStart })
	if not esperar(e, t.HitStart) or not vivo(m) then
		return
	end
	-- las guadanas giran solas: mientras tanto La Parca sigue atacando con los golpes de la fase 1
	local dur = a.duracion
	enviar({ tipo = "tormenta", centro = centro, inicio = Workspace:GetServerTimeNow(), dur = dur })
	task.spawn(function()
		local ultimo: { [Player]: number } = {}
		local t0 = os.clock()
		while vigente(e) and vivo(m) and os.clock() - t0 < dur do
			local guadanas = Geometria.tormenta(centro, os.clock() - t0)
			for _, plr in ipairs(jugadoresEnArena(e, E.margenSalida)) do
				local r = raizViva(plr)
				if r and alturaPies(e, r) < a.altoMax and os.clock() - (ultimo[plr] or -9) >= a.cadencia then
					for _, g in ipairs(guadanas) do
						if plano(r.Position - g).Magnitude <= a.radioGolpe then
							ultimo[plr] = os.clock()
							golpear(e, m, plr, a, a.mult, g)
							break
						end
					end
				end
			end
			task.wait()
		end
	end)
end

ataques.Ejecucion = function(e, m, objetivo, a, t)
	local hum = m:FindFirstChildOfClass("Humanoid") :: Humanoid
	local salto = 0.55 / t.ritmo
	apuntar(e, m, objetivo, salto)
	if not vigente(e) or not vivo(m) then
		return
	end
	local r = raizViva(objetivo)
	local pos = raizDe(m).Position
	local destino = if r then junto(e, pos, r.Position, 0) else sueloEn(e, pos)
	-- mientras esta en el aire se desplaza sobre su objetivo; el circulo ya no se mueve
	enviar({ tipo = "telegrafo", forma = "circulo", centro = destino, radio = a.alcance, dur = t.HitStart - salto, onda = a.radioOnda })
	local vuelo = t.HitStart - salto - 0.15 / t.ritmo
	hum.WalkSpeed = plano(destino - pos).Magnitude / vuelo * 1.05
	hum:MoveTo(destino)
	local seguir = esperar(e, t.HitStart - salto)
	if hum.Parent then
		hum.WalkSpeed = (Datos.TIPOS :: any)[JEFE].velocidad * t.ritmo
	end
	if not seguir or not vivo(m) then
		return
	end
	colocar(m, destino, frenteDe(m))
	hum:MoveTo(raizDe(m).Position)
	enviar({ tipo = "desplome", centro = destino, radio = a.alcance, inicio = Workspace:GetServerTimeNow() })
	local alcanzados: { [Player]: boolean } = {}
	for _, plr in ipairs(jugadoresEnArena(e, E.margenSalida)) do
		local rp = raizViva(plr)
		if rp and plano(rp.Position - destino).Magnitude <= a.alcance and alturaPies(e, rp) < 8 then
			alcanzados[plr] = true
			golpear(e, m, plr, a, a.mult, destino)
		end
	end
	-- onda expansiva: se salta o se rueda a traves de ella
	task.spawn(function()
		local t0 = os.clock()
		while vigente(e) and vivo(m) and os.clock() - t0 < Geometria.DURACION_ONDA do
			local radio = Geometria.radioOnda(os.clock() - t0)
			for _, plr in ipairs(jugadoresEnArena(e, E.margenSalida)) do
				local rp = raizViva(plr)
				if rp and not alcanzados[plr] then
					local d = plano(rp.Position - destino).Magnitude
					if radio > a.alcance and math.abs(d - radio) <= a.grosorOnda / 2 and alturaPies(e, rp) < a.altoOnda then
						alcanzados[plr] = true
						golpear(e, m, plr, a, a.multOnda, destino)
					end
				end
			end
			task.wait()
		end
	end)
end

--------------------------------------------------------------------------------
-- Ritmo y combos (2026-12-23): cuanta menos vida le queda, mas rapido ataca. En la fase 2 usa los CINCO ataques y los
-- encadena: corta la recuperacion de uno (ATAQUES.corte) y pasa al siguiente. Al acabar la serie se queda quieto.
--------------------------------------------------------------------------------

local function mezclar(a: number, b: number, k: number): number
	return a + (b - a) * math.clamp(k, 0, 1)
end

-- 0 al empezar la fase, 1 al acabarla
local function avanceFase(e: Encuentro, hum: Humanoid): number
	local v = hum.Health / math.max(1, hum.MaxHealth)
	return if e.fase >= 2 then 1 - v / E.umbralFase2 else (1 - v) / (1 - E.umbralFase2)
end

local function ritmoDe(e: Encuentro, hum: Humanoid): number
	local k = avanceFase(e, hum)
	return if e.fase >= 2 then mezclar(E.ritmoFase2, E.ritmoFinal, k) else mezclar(E.ritmoInicial, E.ritmoFase2, k)
end

-- Tiempos del clip al ritmo actual
local function tiempos(nombreClip: string, ritmo: number): any
	local t: { [string]: any } = { ritmo = ritmo }
	for clave, valor in pairs(EVENTOS[JEFE][nombreClip]) do
		if type(valor) == "number" then
			t[clave] = valor / ritmo
		end
	end
	return t
end

-- Ataque al azar entre los que alcanzan. Dentro de un combo no se repite el anterior (salvo el Tajo, que vuelve de reves) y
-- los golpes de la fase 1 no esperan a su enfriamiento.
local function elegir(e: Encuentro, dist: number, anterior: string?): string?
	local opciones: { string }, total = {}, 0
	local ahora = os.clock()
	for nombre, a in pairs(ATAQUES) do
		local listo = ahora >= (e.enfriamientos[nombre] or 0) or (anterior ~= nil and a.fase == 1)
		local repite = nombre == anterior and nombre ~= "Tajo"
		if a.fase <= e.fase and dist >= a.distMin and dist <= a.distMax and listo and not repite then
			total += a.peso
			table.insert(opciones, nombre)
		end
	end
	local tirada = math.random() * total
	for _, nombre in ipairs(opciones) do
		tirada -= ATAQUES[nombre].peso
		if tirada <= 0 then
			return nombre
		end
	end
	return opciones[1]
end

-- Tras estos golpes la hoja queda a su izquierda: el Tajo que venga despues sale de vuelta
local HOJA_IZQUIERDA: { [string]: boolean } = { Tajo = true, Embestida = true }

-- Una serie de golpes seguidos. Devuelve false si el encuentro se ha cancelado.
local function serie(e: Encuentro, m: Model, primero: string, objetivo: Player): boolean
	local hum = m:FindFirstChildOfClass("Humanoid") :: Humanoid
	local nombre: string? = primero
	local anterior: string? = nil
	local reves = false
	local golpes = 0
	local cadena: { string } = {}
	while nombre and vigente(e) and vivo(m) do
		local a = ATAQUES[nombre]
		local ritmo = ritmoDe(e, hum)
		reves = nombre == "Tajo" and anterior ~= nil and HOJA_IZQUIERDA[anterior] == true and not (anterior == "Tajo" and reves)
		local nombreClip = if reves then a.clipReves else a.clip
		local t = tiempos(nombreClip, ritmo)
		local t0 = os.clock()
		golpes += 1
		table.insert(cadena, nombre)
		hum.WalkSpeed = (Datos.TIPOS :: any)[JEFE].velocidad * ritmo
		hum:MoveTo(raizDe(m).Position)
		m:SetAttribute("EstadoIA", "Atacar")
		m:SetAttribute("AtaqueJefe", nombre)
		EstadoJefe:SetAttribute("Ritmo", ritmo)
		e.enfriamientos[nombre] = t0 + t.dur + a.enfriamiento / ritmo
		clip(m, nombreClip, ritmo)
		local ok, err = pcall(ataques[nombre], e, m, objetivo, a, t)
		if not ok then
			warn("[JefeCementerio] ataque " .. nombre .. ": " .. tostring(err))
		end
		if not vigente(e) or not vivo(m) then
			return vigente(e)
		end

		-- Encadena otro? La Tormenta siempre: gira sola mientras La Parca pelea
		anterior = nombre
		nombre = nil
		if e.fase >= 2 then
			local k = avanceFase(e, hum)
			local maximo = math.floor(mezclar(E.comboMaximo[1], E.comboMaximo[2] + 0.99, k))
			local sigue = anterior == "Tormenta" or (golpes < maximo and math.random() < mezclar(E.comboProbabilidad[1], E.comboProbabilidad[2], k))
			if sigue then
				if not esperar(e, a.corte / ritmo - (os.clock() - t0)) then
					return false
				end
				local nuevo, r, dist = objetivoCercano(e, raizDe(m).Position)
				if nuevo and r and vivo(m) then
					objetivo = nuevo
					nombre = elegir(e, dist, anterior)
				end
			end
		end
		if not nombre then
			-- Recuperacion: quieto y sin girarse, es la ventana para castigarle
			local fin = math.max(t.dur, t.HitEnd + E.ventanaCastigo)
			if not esperar(e, fin - (os.clock() - t0)) then
				return false
			end
		end
	end
	m:SetAttribute("AtaqueJefe", nil)
	m:SetAttribute("EstadoIA", "Perseguir")
	if golpes > 1 then
		telemetria("Combo", table.concat(cadena, " > "))
	end
	return true
end

local function combateJefe(e: Encuentro, m: Model)
	local hum = m:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.WalkSpeed = (Datos.TIPOS :: any)[JEFE].velocidad
	while vigente(e) and vivo(m) do
		-- Cambio de fase: nunca a mitad de un ataque
		if e.fase == 1 and hum.Health <= hum.MaxHealth * E.umbralFase2 then
			m:SetAttribute("Invulnerable", true)
			hum:MoveTo(raizDe(m).Position)
			local t = EVENTOS[JEFE].Transicion
			telemetria("Fase2", string.format("a los %d s", os.clock() - e.inicio))
			estado("Boss_Phase2")
			clip(m, "Transicion")
			enviar({ tipo = "transicion", modelo = m, impacto = t.HitStart, centro = sueloEn(e, raizDe(m).Position) })
			if not esperar(e, t.dur) then
				return
			end
			e.fase = 2
			e.enfriamientos = {}
			EstadoJefe:SetAttribute("Fase", 2)
			EstadoJefe:SetAttribute("Ritmo", ritmoDe(e, hum))
			m:SetAttribute("Invulnerable", nil)
		end
		local objetivo, r, dist = objetivoCercano(e, raizDe(m).Position)
		if not objetivo or not r then
			hum:MoveTo(raizDe(m).Position)
			task.wait(0.2)
			continue
		end
		local nombre = elegir(e, dist, nil)
		if nombre then
			if not serie(e, m, nombre, objetivo) then
				return
			end
			if vivo(m) and not esperar(e, 0.35 / ritmoDe(e, hum)) then
				return
			end
		else
			-- Sin ataque a mano: se acerca
			hum.WalkSpeed = (Datos.TIPOS :: any)[JEFE].velocidad * ritmoDe(e, hum)
			girar(m, r.Position - raizDe(m).Position)
			if dist > 7 then
				hum:MoveTo(junto(e, raizDe(m).Position, r.Position, 5))
			else
				hum:MoveTo(raizDe(m).Position)
			end
			m:SetAttribute("EstadoIA", "Perseguir")
			task.wait(0.1)
		end
	end
end

--------------------------------------------------------------------------------
-- Guion del encuentro
--------------------------------------------------------------------------------

local function correr(e: Encuentro)
	estado("Spawning")
	local puntoJefe = e.cruz + e.dir * DIST_ALTAR
	local lateral = Vector3.new(-e.dir.Z, 0, e.dir.X)
	local jefe = crear(e, JEFE, puntoJefe)
	if not jefe then
		return
	end
	-- 1) Aparicion sobre el altar
	clip(jefe, "Aparicion")
	if not esperar(e, 0.5) then
		return
	end
	enviar({ tipo = "aparicion", punto = puntoJefe })
	colocar(jefe, puntoJefe, e.dir)
	clip(jefe, "Aparicion")
	-- los elites se montan mientras La Parca sale de la tierra
	local puntos: { [string]: Vector3 } = {}
	for tipo, off in pairs(E.formacion :: { [string]: { number } }) do
		puntos[tipo] = sueloEn(e, e.cruz + e.dir * (DIST_FORMACION + off[2]) + lateral * off[1])
	end
	local inicioAparicion = os.clock()
	for _, tipo in ipairs(E.orden) do
		local m = crear(e, tipo, puntos[tipo])
		if not m then
			return
		end
		clip(m, "Entrada")
		if not esperar(e, 0.1) then
			return
		end
	end
	if not esperar(e, EVENTOS[JEFE].Aparicion.dur - (os.clock() - inicioAparicion)) then
		return
	end

	-- 2) Coloca a los cuatro en formacion: salen a la vez. Antes echa a los jugadores al otro lado del muro
	clip(jefe, "Colocar")
	levantarBarrera(e)
	if not esperar(e, EVENTOS[JEFE].Colocar.HitStart) then
		return
	end
	for _, tipo in ipairs(E.orden) do
		local m = e.modelos[tipo]
		colocar(m, puntos[tipo], e.dir)
		clip(m, "Entrada")
		enviar({ tipo = "invocado", punto = puntos[tipo], grande = tipo == "SecuazTitan" })
	end
	if not esperar(e, 2.6) then
		return
	end

	-- 3) Combate escalonado: uno cada vez
	for i, tipo in ipairs(E.orden) do
		local m = e.modelos[tipo]
		estado("Gauntlet_" .. string.sub(tipo, 7))
		EstadoJefe:SetAttribute("Elite", i)
		local lanzar = EVENTOS[JEFE].Lanzar
		clip(jefe, "Lanzar")
		if not esperar(e, lanzar.HitStart) then
			return
		end
		enviar({ tipo = "lanzar", modelo = m, jefe = jefe })
		escalarVida(e, m)
		publicarEnHud(e, m, 0)
		fijar(m, false)
		-- sale a la carrera al otro lado del muro y desde ahi persigue a los jugadores (IAEnemigos)
		local hum = m:FindFirstChildOfClass("Humanoid") :: Humanoid
		local salida = os.clock()
		hum.WalkSpeed = 24
		m:SetAttribute("EstadoIA", "Perseguir")
		girar(m, e.dir)
		-- (2026-12-23) vivo(m): si el modelo desaparece a mitad de la salida no debe tumbar el encuentro entero
		while vivo(m) and trasBarrera(e, raizDe(m).Position) < 3 and os.clock() - salida < 2.5 do
			hum:MoveTo(puntos[tipo] + e.dir * 22)
			if not esperar(e, 0.05) then
				return
			end
		end
		if vivo(m) and trasBarrera(e, raizDe(m).Position) < 3 then
			colocar(m, puntos[tipo] + e.dir * (3 - trasBarrera(e, puntos[tipo])), e.dir)
		end
		hum.WalkSpeed = (Datos.TIPOS :: any)[tipo].velocidad
		e.suelto = m
		m:SetAttribute("Invulnerable", nil)
		m:SetAttribute("ControlExterno", nil)
		local t0 = os.clock()
		while vivo(m) do
			if not esperar(e, 0.1) then
				return
			end
			-- red de seguridad: si se cae o sale de la arena vuelve a su puesto
			local p = raizDe(m).Position
			if p.Y < e.suelo - 15 or plano(p - e.centro).Magnitude > E.radioArena + 25 then
				colocar(m, sueloEn(e, e.centro + e.dir * 12), e.dir)
			end
		end
		e.suelto = nil
		telemetria("EliteDerrotado", string.format("%s en %.1f s", tipo, os.clock() - t0))
		local raizCaida = m:FindFirstChild("HumanoidRootPart")
		enviar({ tipo = "eliteCaido", punto = if raizCaida and raizCaida:IsA("BasePart") then raizCaida.Position else puntos[tipo] })
		if not esperar(e, E.pausaEntreElites) then
			return
		end
	end

	-- 4) La Parca baja a la arena
	EstadoJefe:SetAttribute("Elite", nil)
	bajarBarrera(e)
	estado("Boss_Phase1")
	e.fase = 1
	local bajada = sueloEn(e, e.cruz + e.dir * DIST_FORMACION)
	enviar({ tipo = "teleport", de = puntoJefe, a = bajada })
	colocar(jefe, bajada, e.dir)
	fijar(jefe, false)
	escalarVida(e, jefe)
	publicarEnHud(e, jefe, 1)
	jefe:SetAttribute("Invulnerable", nil)
	jefe:SetAttribute("EstadoIA", "Perseguir")
	enviar({ tipo = "combateJefe", modelo = jefe })
	if not esperar(e, E.pausaJefe) then
		return
	end
	combateJefe(e, jefe)
	if not vigente(e) then
		return
	end

	-- 5) Derrota
	estado("Defeated")
	clip(jefe, "Muerte")
	enviar({ tipo = "muerte", modelo = jefe, punto = sueloEn(e, raizDe(jefe).Position), dur = EVENTOS[JEFE].Muerte.dur })
	telemetria("Victoria", string.format("en %d s", os.clock() - e.inicio))
	recompensar(e)
	if esperar(e, EVENTOS[JEFE].Muerte.dur) then
		cerrar(e, true)
	end
end

--------------------------------------------------------------------------------
-- Castigo del altar
--------------------------------------------------------------------------------

local castigados: { [Player]: boolean } = {}

local function castigar(player: Player, motivo: string)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local r = char and char:FindFirstChild("HumanoidRootPart")
	if castigados[player] or not char or not hum or hum.Health <= 0 or not r or not r:IsA("BasePart") then
		return
	end
	castigados[player] = true
	telemetria("Castigo", string.format("%s (%s, %.1f h)", player.Name, motivo, Lighting.ClockTime))
	enviar({ tipo = "castigo", personaje = char, punto = r.Position })
	r.Anchored = true -- la guadana le alcanza donde esta
	task.wait(0.55)
	if hum.Parent and hum.Health > 0 then
		hum.Health = 0
	end
	if r.Parent then
		r.Anchored = false
	end
	Aviso:FireClient(
		player,
		if motivo == "de dia"
			then "La Parca no admite que se la despierte a la luz del día. Vuelve al altar de noche"
			else "La Parca reclama a quien llama sin el Libro de los Muertos"
	)
	task.wait(1)
	castigados[player] = nil
end

--------------------------------------------------------------------------------
-- Invocacion
--------------------------------------------------------------------------------

local function esDeNoche(): boolean
	local h = Lighting.ClockTime
	return h >= 20 or h < 5.5 -- igual que SistemaCura
end

-- Altar -> cruz, direccion hacia las tumbas (PuntosEsqueletos) y altura del suelo de la arena
local function geometriaAltar(altar: Instance): (Vector3?, Vector3?, number?)
	local cruz = altar:FindFirstChild("Cruz_Base", true)
	if not cruz or not cruz:IsA("BasePart") then
		return nil, nil, nil
	end
	local base = cruz.Position
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	local zona = mapa and mapa:FindFirstChild("ZonaCementerio")
	local carpeta = zona and zona:FindFirstChild("PuntosEsqueletos", true)
	local suma, n, suelo = Vector3.zero, 0, 0
	for _, p in ipairs(if carpeta then carpeta:GetChildren() else {}) do
		if p:IsA("BasePart") then
			suma += p.Position
			suelo += p.Position.Y - p.Size.Y / 2
			n += 1
		end
	end
	if n == 0 then
		return nil, nil, nil
	end
	-- eje mas cercano: la nave del cementerio esta alineada con el mapa
	local d = plano(suma / n - base)
	d = if math.abs(d.X) >= math.abs(d.Z) then Vector3.new(math.sign(d.X), 0, 0) else Vector3.new(0, 0, math.sign(d.Z))
	return base, d, suelo / n
end

local function plataforma(cruz: Vector3, dir: Vector3, suelo: number, altar: Instance): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { altar, altar.Parent :: Instance, Workspace.Terrain }
	params.RespectCanCollide = true
	local p = cruz + dir * DIST_ALTAR
	local golpe = Workspace:Raycast(Vector3.new(p.X, suelo + 9, p.Z), Vector3.new(0, -14, 0), params)
	return Vector3.new(cruz.X, if golpe then golpe.Position.Y else suelo, cruz.Z)
end

local function invocar(player: Player, altar: Instance)
	if actual then
		Aviso:FireClient(player, "La Parca ya ha respondido a la llamada")
		return
	end
	if os.clock() < proximaInvocacion then
		Aviso:FireClient(player, "El altar aún humea. Espera un momento")
		return
	end
	local cruz, dir, suelo = geometriaAltar(altar)
	if not cruz or not dir or not suelo then
		warn("[JefeCementerio] el altar no tiene Cruz_Base o faltan PuntosEsqueletos: no se puede montar la arena")
		return
	end
	local base = plataforma(cruz, dir, suelo, altar)
	local e: Encuentro = {
		cruz = base,
		dir = dir,
		centro = Vector3.new(cruz.X, suelo, cruz.Z) + dir * DIST_CENTRO,
		suelo = suelo,
		modelos = {},
		enfriamientos = {},
		inicio = os.clock(),
		vaciaDesde = nil,
		fase = 0,
		barrera = false,
		suelto = nil,
		conexiones = {},
	}
	actual = e
	telemetria("Invocacion", player.Name)
	EstadoJefe:SetAttribute("Centro", e.centro)
	EstadoJefe:SetAttribute("Radio", E.radioArena)
	EstadoJefe:SetAttribute("Nombre", "La Parca")
	EstadoJefe:SetAttribute("Vida", 0)
	EstadoJefe:SetAttribute("VidaMaxima", 0)
	EstadoJefe:SetAttribute("Fase", 0)
	EstadoJefe:SetAttribute("Elite", nil)
	EstadoJefe:SetAttribute("Ritmo", 1)
	EstadoJefe:SetAttribute("Activo", true)
	player:SetAttribute("ParticipaJefe", true)
	EstadoEncuentro:Fire(true, false)
	task.spawn(function()
		local ok, err = xpcall(correr, debug.traceback, e)
		if not ok then
			warn("[JefeCementerio] " .. tostring(err))
			reiniciar(e, "error")
		end
	end)
end

InvocarJefe.Event:Connect(function(player: any, altar: any)
	if typeof(player) ~= "Instance" or not player:IsA("Player") or typeof(altar) ~= "Instance" then
		warn("[JefeCementerio] InvocarJefe necesita (player, altar)")
		return
	end
	-- Validacion propia: da igual quien dispare el evento
	if E.castigoDia and not esDeNoche() then
		castigar(player, "de dia")
	elseif E.castigoSinLibro and not ObjetosUnicos.buscarTool(player, NOMBRE_LIBRO) then
		castigar(player, "sin libro")
	else
		invocar(player, altar)
	end
end)

CastigoAltar.Event:Connect(function(player: any, motivo: any)
	if typeof(player) == "Instance" and player:IsA("Player") then
		castigar(player, tostring(motivo))
	end
end)

-- Vigilancia de la arena: apunta participantes y reinicia si se queda vacia
local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	local enc = actual
	local suelto = enc and enc.barrera and enc.suelto
	if enc and suelto and suelto.PrimaryPart and vivo(suelto) then
		-- el elite que ya ha salido no retrocede hasta el otro lado
		local r = suelto.PrimaryPart
		local d = trasBarrera(enc, r.Position)
		if d < 2.5 then
			r.CFrame += enc.dir * (2.5 - d)
		end
	end
	acumulado += dt
	if acumulado < 0.25 then
		return
	end
	acumulado = 0
	local e = actual
	if not e or EstadoJefe:GetAttribute("Estado") == "Defeated" then
		return
	end
	if e.barrera then
		expulsarDeLaZona(e, -2.5)
	end
	local dentro = jugadoresEnArena(e, E.margenSalida)
	for _, plr in ipairs(dentro) do
		if plr:GetAttribute("ParticipaJefe") ~= true then
			plr:SetAttribute("ParticipaJefe", true)
			telemetria("Participante", plr.Name)
		end
	end
	if #dentro > 0 then
		e.vaciaDesde = nil
	else
		local desde = e.vaciaDesde or os.clock()
		e.vaciaDesde = desde
		if os.clock() - desde >= E.graciaVacia then
			reiniciar(e, "arena vacia")
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	castigados[player] = nil
end)
