--!strict
-- Sistema de combate unificado: Arana, Golem, Lobo, Bandidos, Espada y Escudo.
-- El cliente solo envia intenciones (AtacarEnemigo/EscudoEstado); el servidor resuelve todo.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))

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

local AtacarArma = asegurarRemote("AtacarArma")
local AtacarEnemigo = asegurarRemote("AtacarEnemigo")
local EscudoEstado = asegurarRemote("EscudoEstado")
local EscudoFeedback = asegurarRemote("EscudoFeedback")
local Aviso = asegurarRemote("Aviso")

local ENFRIAMIENTO_ATAQUE = 0.45
local ALCANCE_MAXIMO = 15
local COSTE_ESTAMINA_ESPADA = 6
local BONO_AFILADO = 4
local ESPERA_REAPARICION = 12

-- Escudo: unico estado de estamina, bloqueo y recuperacion
local COSTE_ESTAMINA_BLOQUEO_SEG = 16
local REGEN_ESTAMINA_SEG = 14
local COSTE_IMPACTO_BASE = 18
local COOLDOWN_ROTURA = 3.0
local COSTE_MINIMO_BLOQUEO = 10

local RECOMPENSAS_ENEMIGO: { [string]: { xp: number, oro: number, danoBase: number } } = {
	Bandido = { xp = 40, oro = 35, danoBase = 14 },
	Arana   = { xp = 45, oro = 30, danoBase = 12 },
	Lobo    = { xp = 55, oro = 40, danoBase = 16 },
	Golem   = { xp = 120, oro = 90, danoBase = 28 },
	Goblin  = { xp = 50, oro = 38, danoBase = 13 },
}

local plantillaEspada = ServerStorage:FindFirstChild("Espada")
local golpeReciente: { [Player]: number } = {}

type DatosEscudo = {
	bloqueando: boolean,
	estamina: number,
	maxEstamina: number,
	cooldownHasta: number,
}
local estadosEscudo: { [Player]: DatosEscudo } = {}

local prototipos = ServerStorage:FindFirstChild("PrototiposEnemigos")
if not prototipos then
	prototipos = Instance.new("Folder")
	prototipos.Name = "PrototiposEnemigos"
	prototipos.Parent = ServerStorage
end

local enemigosActivos: { [Model]: boolean } = {}
local contadorPrototipos = 0

local function valorPerfil(player: Player, nombre: string): number
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

local function valorStat(player: Player, nombre: string): number
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

local function sumarStat(player: Player, nombre: string, cantidad: number)
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild(nombre)
	if v and v:IsA("IntValue") then
		v.Value += cantidad
	end
end

-- Estado unico de Estamina/Bloqueo: lo usan la espada, el escudo y el dano recibido.
local function maxEstamina(player: Player): number
	return 100 + math.max(1, valorPerfil(player, "Estamina")) * 10
end

local function obtenerEstado(player: Player): DatosEscudo
	local e = estadosEscudo[player]
	if e then
		e.maxEstamina = maxEstamina(player)
		return e
	end
	local maxE = maxEstamina(player)
	e = {
		bloqueando = false,
		estamina = maxE,
		maxEstamina = maxE,
		cooldownHasta = 0,
	}
	estadosEscudo[player] = e
	return e
end

local function sincronizar(player: Player, evento: string?)
	local e = obtenerEstado(player)
	player:SetAttribute("Bloqueando", e.bloqueando)
	player:SetAttribute("EstaminaActual", math.floor(e.estamina))
	player:SetAttribute("EstaminaMaxima", e.maxEstamina)
	-- El escudo detallado conserva sus materiales; al bloquear solo se activa su resplandor.
	local escudo = player.Character and player.Character:FindFirstChild("EscudoEquipado")
	if escudo then
		local resplandor = escudo:FindFirstChild("Resplandor")
		if resplandor and resplandor:IsA("Highlight") then
			resplandor.Enabled = e.bloqueando
		end
	end
	EscudoFeedback:FireClient(player, {
		bloqueando = e.bloqueando,
		estamina = e.estamina,
		maxEstamina = e.maxEstamina,
		enCooldown = os.clock() < e.cooldownHasta,
		evento = evento,
	})
end

local function aplicarDanoConEscudo(player: Player, danoBruto: number): (number, boolean, boolean)
	local e = obtenerEstado(player)
	if not e.bloqueando then
		return danoBruto, false, false
	end

	local nivelEscudo = math.max(1, valorPerfil(player, "NivelEscudo"))
	local reduccion = math.clamp(0.75 + (nivelEscudo - 1) * 0.05, 0.75, 1.0)
	local costeImpacto = math.max(8, COSTE_IMPACTO_BASE - (nivelEscudo - 1))
	e.estamina = math.max(0, e.estamina - costeImpacto)

	local guardiaRota = false
	if e.estamina <= 0 then
		e.bloqueando = false
		e.cooldownHasta = os.clock() + COOLDOWN_ROTURA
		guardiaRota = true
		sincronizar(player, "guardia_rota")
	else
		sincronizar(player, "bloqueo_exitoso")
	end
	return math.floor(danoBruto * (1 - reduccion)), true, guardiaRota
end

local function danoDe(player: Player, conEspada: boolean): number
	local fuerza = math.max(10, valorStat(player, "Fuerza"))
	if conEspada then
		return fuerza + valorPerfil(player, "Afilado") * BONO_AFILADO
	end
	return fuerza
end

-- Escudo heraldico detallado (ModelosEquipo) unido a la mano izquierda con un Motor6D "AgarreEscudo".
-- El cliente (ControlEscudo) anima ese Motor6D y el brazo para la guardia; aqui solo se construye.
-- Posicion de reposo: sobre el antebrazo, mirando hacia fuera y un poco al frente.
local function equiparEscudoVisual(player: Player, character: Model)
	local previo = character:FindFirstChild("EscudoEquipado")
	if previo then
		previo:Destroy()
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	local r15 = humanoid.RigType == Enum.HumanoidRigType.R15

	-- Las extremidades pueden tardar unos instantes en existir al reaparecer
	local mano: Instance? = nil
	for _ = 1, 50 do
		mano = character:FindFirstChild(if r15 then "LeftHand" else "Left Arm")
		if mano or not character.Parent then
			break
		end
		task.wait(0.1)
	end
	if not mano or not mano:IsA("BasePart") or not character.Parent then
		return
	end

	local nivelEscudo = math.max(1, valorPerfil(player, "NivelEscudo"))
	local modelo = ModelosEquipo.construirEscudo(nivelEscudo)
	modelo.Name = "EscudoEquipado"
	local raiz = modelo.PrimaryPart
	if not raiz then
		modelo:Destroy()
		return
	end

	local reposo = if r15
		then CFrame.new(-0.55, 0.85, 0) * CFrame.Angles(0, math.rad(55), 0)
		else CFrame.new(-0.65, 0.1, 0) * CFrame.Angles(0, math.rad(55), 0)
	modelo:PivotTo(mano.CFrame * reposo)

	local agarre = Instance.new("Motor6D")
	agarre.Name = "AgarreEscudo"
	agarre.Part0 = mano
	agarre.Part1 = raiz
	agarre.C0 = reposo
	agarre.C1 = CFrame.identity
	agarre:SetAttribute("C0Reposo", reposo)
	agarre.Parent = raiz

	-- Otra llamada pudo crear un escudo mientras esperabamos: nos quedamos solo con el ultimo
	local duplicado = character:FindFirstChild("EscudoEquipado")
	if duplicado then
		duplicado:Destroy()
	end
	modelo.Parent = character
end

local function nivelEspada(player: Player): number
	return math.max(1, valorPerfil(player, "Afilado"))
end

-- Reconstruye el aspecto de la Espada (Mochila y Personaje) cuando sube el nivel de Afilado.
local function actualizarVisualEspada(player: Player)
	if not plantillaEspada then
		return
	end
	local nivel = nivelEspada(player)
	local nombreEspada = plantillaEspada.Name
	local function revisar(contenedor: Instance?)
		if not contenedor then
			return
		end
		for _, t in ipairs(contenedor:GetChildren()) do
			if t:IsA("Tool") and t.Name == nombreEspada then
				ModelosEquipo.aplicarEspada(t, nivel)
			end
		end
	end
	revisar(player:FindFirstChildOfClass("Backpack"))
	revisar(player.Character)
end

local function darArma(player: Player, character: Model)
	if not plantillaEspada then
		return
	end
	local mochila = player:FindFirstChildOfClass("Backpack")
	if not mochila then
		return
	end
	for _, t in ipairs(mochila:GetChildren()) do
		if t:IsA("Tool") and t.Name == plantillaEspada.Name then
			t:Destroy()
		end
	end
	local arma = plantillaEspada:Clone()
	ModelosEquipo.aplicarEspada(arma, nivelEspada(player))
	arma.Parent = mochila
	task.defer(function()
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid and arma.Parent == mochila then
			humanoid:EquipTool(arma)
		end
	end)
end

local function obtenerParteRaizEnemigo(modelo: Model): BasePart?
	if modelo.PrimaryPart then
		return modelo.PrimaryPart
	end
	local hrp = modelo:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	local torso = modelo:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso
	end
	return modelo:FindFirstChildWhichIsA("BasePart")
end

local function actualizarBarraVidaEnemigo(modelo: Model, humanoid: Humanoid)
	local fraccion = if humanoid.MaxHealth > 0 then math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1) else 0
	for _, desc in ipairs(modelo:GetDescendants()) do
		if desc:IsA("BillboardGui") then
			local fondo = desc:FindFirstChild("Fondo")
			local barraBg = (fondo and fondo:FindFirstChild("BarraFondo")) or desc:FindFirstChild("Marco")
			local relleno = barraBg and barraBg:FindFirstChild("Relleno")
			if relleno and relleno:IsA("Frame") then
				relleno.Size = UDim2.fromScale(fraccion, 1)
				if fraccion > 0.5 then
					relleno.BackgroundColor3 = Color3.fromRGB(88, 212, 92)
				elseif fraccion > 0.25 then
					relleno.BackgroundColor3 = Color3.fromRGB(240, 185, 60)
				else
					relleno.BackgroundColor3 = Color3.fromRGB(226, 76, 76)
				end
			end
			local textoVida = barraBg and barraBg:FindFirstChild("TextoVida")
			if textoVida and textoVida:IsA("TextLabel") then
				textoVida.Text = string.format("%d / %d", math.ceil(humanoid.Health), math.ceil(humanoid.MaxHealth))
			end
		end
	end
end

local function ocultarEnemigo(modelo: Model)
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Transparency = 1
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		elseif d:IsA("BillboardGui") or d:IsA("ProximityPrompt") then
			d.Enabled = false
		end
	end
end

local function obtenerInfoEnemigo(nombreModelo: string): (number, number, number)
	for clave, info in pairs(RECOMPENSAS_ENEMIGO) do
		if string.find(nombreModelo, clave, 1, true) then
			return info.xp, info.oro, info.danoBase
		end
	end
	return 40, 35, 14
end

local function notificarMisionDerrota(player: Player, nombreEnemigo: string, xp: number, oro: number)
	local internos = ReplicatedStorage:FindFirstChild("EventosInternos")
	local bindable = internos and internos:FindFirstChild("OnEnemigoDerrotado")
	if bindable and bindable:IsA("BindableEvent") then
		bindable:Fire(player, nombreEnemigo, xp, oro)
	end
end

-- Dano recibido: primero Escudo, despues Defensa de Perfil.
-- Devuelve (danoAplicado o nil si no se aplico, bloqueado, guardiaRota) para IAEnemigos.
local function danarJugador(player: Player, danoBruto: number, nombreEnemigo: string): (number?, boolean, boolean)
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil, false, false
	end

	local danoReducido, bloqueo, guardiaRota = aplicarDanoConEscudo(player, danoBruto)
	if bloqueo then
		if danoReducido > 0 then
			hum:TakeDamage(danoReducido)
			Aviso:FireClient(player, string.format("Golpe de %s bloqueado (-%d HP)", nombreEnemigo, danoReducido))
		else
			Aviso:FireClient(player, string.format("Golpe de %s anulado por el Escudo", nombreEnemigo))
		end
		return danoReducido, true, guardiaRota
	end

	local defensa = math.max(1, valorPerfil(player, "Defensa"))
	local mitigacion = math.min(0.65, (defensa - 1) * 0.04)
	local danoFinal = math.max(1, math.floor(danoReducido * (1 - mitigacion)))
	hum:TakeDamage(danoFinal)
	return danoFinal, false, false
end

-- Puente server-only para IAEnemigos: el dano de los ataques de la IA pasa por aqui,
-- asi el Escudo, la Estamina y la Defensa siguen teniendo una unica autoridad.
local EventosCombate = ServerStorage:FindFirstChild("EventosCombate")
if not EventosCombate then
	EventosCombate = Instance.new("Folder")
	EventosCombate.Name = "EventosCombate"
	EventosCombate.Parent = ServerStorage
end
local DanarJugadorPorEnemigo = EventosCombate:FindFirstChild("DanarJugadorPorEnemigo")
if not DanarJugadorPorEnemigo or not DanarJugadorPorEnemigo:IsA("BindableFunction") then
	DanarJugadorPorEnemigo = Instance.new("BindableFunction")
	DanarJugadorPorEnemigo.Name = "DanarJugadorPorEnemigo"
	DanarJugadorPorEnemigo.Parent = EventosCombate
end

local registrarEnemigo: (modelo: Model, carpetaPadre: Instance) -> ()

local function aplicarGolpeEnemigo(player: Player, modelo: Model, conEspada: boolean)
	if not enemigosActivos[modelo] or modelo:GetAttribute("Muerto") then
		return
	end
	local humanoid = modelo:FindFirstChildOfClass("Humanoid")
	local raizEnemigo = obtenerParteRaizEnemigo(modelo)
	if not humanoid or humanoid.Health <= 0 or not raizEnemigo then
		return
	end

	local character = player.Character
	local humJugador = character and character:FindFirstChildOfClass("Humanoid")
	local raizJugador = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humJugador or humJugador.Health <= 0 or not raizJugador then
		return
	end

	if (raizJugador.Position - raizEnemigo.Position).Magnitude > ALCANCE_MAXIMO then
		return
	end

	local ahora = os.clock()
	if ahora - (golpeReciente[player] or 0) < ENFRIAMIENTO_ATAQUE then
		return
	end

	if conEspada then
		local e = obtenerEstado(player)
		if e.estamina < COSTE_ESTAMINA_ESPADA then
			Aviso:FireClient(player, "Estamina insuficiente")
			return
		end
		e.estamina -= COSTE_ESTAMINA_ESPADA
		sincronizar(player, nil)
	end

	golpeReciente[player] = ahora

	local dano = danoDe(player, conEspada)
	modelo:SetAttribute("UltimoAtacante", player.UserId)
	humanoid.Health = math.max(0, humanoid.Health - dano)
	actualizarBarraVidaEnemigo(modelo, humanoid)
end

(DanarJugadorPorEnemigo :: BindableFunction).OnInvoke = function(player: any, modelo: any): (number?, boolean, boolean)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return nil, false, false
	end
	if typeof(modelo) ~= "Instance" or not modelo:IsA("Model") then
		return nil, false, false
	end
	if not enemigosActivos[modelo] or modelo:GetAttribute("Muerto") then
		return nil, false, false
	end
	local humEnemigo = modelo:FindFirstChildOfClass("Humanoid")
	if not humEnemigo or humEnemigo.Health <= 0 then
		return nil, false, false
	end
	local _, _, danoBase = obtenerInfoEnemigo(modelo.Name)
	local multiplicador = modelo:GetAttribute("MultiplicadorDano")
	if type(multiplicador) == "number" and multiplicador > 0 then
		danoBase = math.floor(danoBase * multiplicador)
	end
	return danarJugador(player, danoBase, modelo.Name)
end

registrarEnemigo = function(modelo: Model, carpetaPadre: Instance)
	if enemigosActivos[modelo] then
		return
	end
	local humanoid = modelo:FindFirstChildOfClass("Humanoid")
	local raiz = obtenerParteRaizEnemigo(modelo)
	if not humanoid or not raiz then
		return
	end

	-- Eliminar cualquier ProximityPrompt de los enemigos: NUNCA se atacan con E
	for _, desc in ipairs(modelo:GetDescendants()) do
		if desc:IsA("ProximityPrompt") then
			desc:Destroy()
		end
	end

	enemigosActivos[modelo] = true
	modelo:SetAttribute("Muerto", false)

	local protoId = modelo:GetAttribute("PrototipoId")
	if type(protoId) ~= "string" then
		contadorPrototipos += 1
		protoId = modelo.Name .. "_" .. tostring(contadorPrototipos)
		modelo:SetAttribute("PrototipoId", protoId)

		local copia = modelo:Clone()
		copia.Name = protoId
		copia.Parent = prototipos
	end

	local pivotOriginal = modelo:GetPivot()

	actualizarBarraVidaEnemigo(modelo, humanoid)
	humanoid.HealthChanged:Connect(function()
		actualizarBarraVidaEnemigo(modelo, humanoid)
	end)

	-- Contraataque periodico cuando un jugador esta en combate cercano.
	-- Si IAEnemigos controla este enemigo (atributo IAControlada), el ataque lo gestiona la IA
	-- y este bucle no hace nada, para no golpear dos veces.
	task.spawn(function()
		local _, _, danoBase = obtenerInfoEnemigo(modelo.Name)
		while modelo.Parent and enemigosActivos[modelo] and not modelo:GetAttribute("Muerto") and humanoid.Health > 0 do
			task.wait(1.8)
			if not modelo.Parent or modelo:GetAttribute("Muerto") or humanoid.Health <= 0 then
				break
			end
			if modelo:GetAttribute("IAControlada") == true then
				continue
			end
			local masCercano: Player? = nil
			local mejorDist = 9.5
			for _, plr in ipairs(Players:GetPlayers()) do
				local char = plr.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local humP = char and char:FindFirstChildOfClass("Humanoid")
				if hrp and humP and humP.Health > 0 then
					local d = (hrp.Position - raiz.Position).Magnitude
					if d <= mejorDist then
						mejorDist = d
						masCercano = plr
					end
				end
			end
			if masCercano then
				danarJugador(masCercano, danoBase, modelo.Name)
			end
		end
	end)

	humanoid.Died:Connect(function()
		if modelo:GetAttribute("Muerto") then
			return
		end
		modelo:SetAttribute("Muerto", true)
		enemigosActivos[modelo] = nil

		local idAtacante = modelo:GetAttribute("UltimoAtacante")
		local atacante = if type(idAtacante) == "number" then Players:GetPlayerByUserId(idAtacante) else nil
		if atacante and atacante.Parent then
			local xp, oro = obtenerInfoEnemigo(modelo.Name)
			sumarStat(atacante, "XP", xp)
			sumarStat(atacante, "Oro", oro)
			notificarMisionDerrota(atacante, modelo.Name, xp, oro)
		end

		ocultarEnemigo(modelo)

		task.delay(ESPERA_REAPARICION, function()
			local proto = prototipos:FindFirstChild(protoId :: string)
			if proto and proto:IsA("Model") and carpetaPadre.Parent then
				local nuevo = proto:Clone()
				nuevo.Name = modelo.Name
				nuevo:SetAttribute("PrototipoId", protoId)
				nuevo:PivotTo(pivotOriginal)
				nuevo.Parent = carpetaPadre
				modelo:Destroy()
				registrarEnemigo(nuevo, carpetaPadre)
			else
				modelo:Destroy()
			end
		end)
	end)
end

local function buscarEnemigoCercano(raizJugador: BasePart): Model?
	local mirar = raizJugador.CFrame.LookVector
	local planoMirar = Vector3.new(mirar.X, 0, mirar.Z)
	if planoMirar.Magnitude < 0.01 then
		return nil
	end
	planoMirar = planoMirar.Unit

	local mejor: Model? = nil
	local mejorDist = ALCANCE_MAXIMO

	for modelo, activo in pairs(enemigosActivos) do
		if activo and modelo.Parent and not modelo:GetAttribute("Muerto") then
			local hum = modelo:FindFirstChildOfClass("Humanoid")
			local raizEnemigo = obtenerParteRaizEnemigo(modelo)
			if hum and hum.Health > 0 and raizEnemigo then
				local delta = raizEnemigo.Position - raizJugador.Position
				local dist = delta.Magnitude
				local plano = Vector3.new(delta.X, 0, delta.Z)
				if dist <= ALCANCE_MAXIMO and plano.Magnitude > 0.01 then
					if plano.Unit:Dot(planoMirar) > -0.15 and dist < mejorDist then
						mejor = modelo
						mejorDist = dist
					end
				end
			end
		end
	end
	return mejor
end

-- Ataque por Click Izquierdo (MouseButton1)
AtacarEnemigo.OnServerEvent:Connect(function(player: Player, objetivoClick: any)
	local character = player.Character
	local raizJugador = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not raizJugador then
		return
	end

	local conEspada = plantillaEspada ~= nil and character ~= nil and character:FindFirstChild(plantillaEspada.Name) ~= nil

	if typeof(objetivoClick) == "Instance" then
		local modelo = if objetivoClick:IsA("Model") then objetivoClick else objetivoClick:FindFirstAncestorOfClass("Model")
		if modelo and enemigosActivos[modelo] then
			aplicarGolpeEnemigo(player, modelo, conEspada)
			return
		end
	end

	local cercano = buscarEnemigoCercano(raizJugador)
	if cercano then
		aplicarGolpeEnemigo(player, cercano, conEspada)
	end
end)

AtacarArma.OnServerEvent:Connect(function(player: Player)
	local character = player.Character
	local raizJugador = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not raizJugador then
		return
	end
	local conEspada = plantillaEspada ~= nil and character ~= nil and character:FindFirstChild(plantillaEspada.Name) ~= nil
	local cercano = buscarEnemigoCercano(raizJugador)
	if cercano then
		aplicarGolpeEnemigo(player, cercano, conEspada)
	end
end)

-- Escudo: el cliente solo avisa de si mantiene Click Derecho; el servidor decide.
EscudoEstado.OnServerEvent:Connect(function(player: Player, activar: boolean)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local e = obtenerEstado(player)
	local ahora = os.clock()

	if activar == true then
		if ahora < e.cooldownHasta then
			e.bloqueando = false
			Aviso:FireClient(player, "Guardia en recuperacion, espera un momento")
			sincronizar(player, "cooldown")
			return
		end
		if e.estamina < COSTE_MINIMO_BLOQUEO then
			e.bloqueando = false
			Aviso:FireClient(player, "Estamina insuficiente para levantar el Escudo")
			sincronizar(player, "sin_estamina")
			return
		end
		e.bloqueando = true
		sincronizar(player, "activar")
	else
		e.bloqueando = false
		sincronizar(player, "desactivar")
	end
end)

-- Escaneo de enemigos (Arana, Golem, Lobo y Bandidos)
local function esModeloEnemigo(inst: Instance): boolean
	if not inst:IsA("Model") then
		return false
	end
	if Players:GetPlayerFromCharacter(inst) then
		return false
	end
	local hum = inst:FindFirstChildOfClass("Humanoid")
	if not hum then
		return false
	end
	if inst.Name == "NPC_Mercader" or inst.Name == "NPC_Cazador" or inst.Name == "NPC_Herrero" then
		return false
	end
	return true
end

local function escanearCarpeta(contenedor: Instance)
	for _, desc in ipairs(contenedor:GetDescendants()) do
		if esModeloEnemigo(desc) and desc.Parent then
			registrarEnemigo(desc :: Model, desc.Parent)
		end
	end
end

local enemigosMision = Workspace:FindFirstChild("EnemigosMision")
if enemigosMision then
	escanearCarpeta(enemigosMision)
end

local mapaMedieval = Workspace:FindFirstChild("MapaMedieval")
if mapaMedieval then
	escanearCarpeta(mapaMedieval)
end

Workspace.ChildAdded:Connect(function(child)
	if child.Name == "MapaMedieval" or child.Name == "EnemigosMision" then
		task.wait(0.2)
		escanearCarpeta(child)
	end
end)

-- Estamina: drenaje mientras bloquea y regeneracion el resto del tiempo.
RunService.Heartbeat:Connect(function(dt: number)
	local ahora = os.clock()
	for player, e in pairs(estadosEscudo) do
		if player.Parent then
			e.maxEstamina = maxEstamina(player)
			if e.bloqueando then
				e.estamina = math.max(0, e.estamina - COSTE_ESTAMINA_BLOQUEO_SEG * dt)
				if e.estamina <= 0 then
					e.bloqueando = false
					e.cooldownHasta = ahora + COOLDOWN_ROTURA
					Aviso:FireClient(player, "Guardia rota! Espera a recuperar Estamina")
					sincronizar(player, "guardia_rota")
				else
					player:SetAttribute("EstaminaActual", math.floor(e.estamina))
				end
			elseif e.estamina < e.maxEstamina then
				e.estamina = math.min(e.maxEstamina, e.estamina + REGEN_ESTAMINA_SEG * dt)
				player:SetAttribute("EstaminaActual", math.floor(e.estamina))
			end
		end
	end
end)

local function alEntrar(player: Player)
	local perfil = player:WaitForChild("Perfil", 10)
	obtenerEstado(player)
	sincronizar(player, "inicio")

	local nivelEscudo = perfil and perfil:FindFirstChild("NivelEscudo")
	if nivelEscudo and nivelEscudo:IsA("IntValue") then
		nivelEscudo.Changed:Connect(function()
			if player.Character then
				equiparEscudoVisual(player, player.Character)
			end
		end)
	end

	local afilado = perfil and perfil:FindFirstChild("Afilado")
	if afilado and afilado:IsA("IntValue") then
		afilado.Changed:Connect(function()
			actualizarVisualEspada(player)
		end)
	end

	player.CharacterAdded:Connect(function(character)
		obtenerEstado(player)
		sincronizar(player, "inicio")
		darArma(player, character)
		equiparEscudoVisual(player, character)
	end)
	if player.Character then
		darArma(player, player.Character)
		equiparEscudoVisual(player, player.Character)
	end
end

Players.PlayerAdded:Connect(alEntrar)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(alEntrar, player)
end

Players.PlayerRemoving:Connect(function(player)
	golpeReciente[player] = nil
	estadosEscudo[player] = nil
end)