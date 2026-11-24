--!strict
-- Misiones del Mercader (suministros) y del Cazador (bandidos), con recompensas y respawns.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AceptarMision = Remotes:WaitForChild("AceptarMision") :: RemoteEvent
local EntregarMision = Remotes:WaitForChild("EntregarMision") :: RemoteEvent
local ProgresoActualizado = Remotes:WaitForChild("ProgresoActualizado") :: RemoteEvent

local META_INICIAL = 5
local META_MAXIMA = 50
local PASO_META = 5
local XP_BANDIDO = 40
local ORO_BANDIDO = 35
local ESPERA_SUMINISTRO = 15
local ESPERA_BANDIDO = 10
local DANO_POR_DEFECTO = 10
local ENFRIAMIENTO_GOLPE = 0.45

-- Recompensas escaladas con el objetivo de la mision (5, 10, ... 50).
local function recompensaMercader(meta: number): (number, number)
	return 60 + meta * 12, 40 + meta * 8
end

local function recompensaCazador(meta: number): (number, number)
	return 50 + meta * 10, 35 + meta * 7
end

local carpetaSuministros = Workspace:WaitForChild("SuministrosMision")
local carpetaEnemigos = Workspace:WaitForChild("EnemigosMision")
local npcMercader = Workspace:WaitForChild("NPC_Mercader")
local npcCazador = Workspace:WaitForChild("NPC_Cazador")

type EstadoMision = { estado: string, progreso: number }
type EstadoJugador = { mercader: EstadoMision, cazador: EstadoMision, ultima: string }
local estados: { [Player]: EstadoJugador } = {}

local function estadoDe(player: Player)
	local e = estados[player]
	if not e then
		e = {
			mercader = { estado = "inactiva", progreso = 0 },
			cazador = { estado = "inactiva", progreso = 0 },
			ultima = "",
		}
		estados[player] = e
	end
	return e
end

local function stat(player: Player, nombre: string): IntValue?
	local stats = player:FindFirstChild("leaderstats")
	return stats and stats:FindFirstChild(nombre) :: IntValue?
end

local function objetivo(player: Player, rama: string): number
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(rama)
	return if v and v:IsA("IntValue") then math.clamp(v.Value, META_INICIAL, META_MAXIMA) else META_INICIAL
end

local function avanzarObjetivo(player: Player, rama: string)
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(rama)
	if v and v:IsA("IntValue") then
		v.Value = math.min(META_MAXIMA, v.Value + PASO_META)
	end
end

local function sumar(player: Player, nombre: string, cantidad: number)
	local valor = stat(player, nombre)
	if valor then
		valor.Value += cantidad
	end
end

local function enviarProgreso(player: Player, mensaje: string?)
	local e = estadoDe(player)
	local mision: string? = nil
	local titulo = ""
	local progreso = 0
	local meta = 0

	-- Con dos misiones activas se muestra la que el jugador tocÃ³ por Ãºltima vez.
	local principal = e.ultima
	if e[principal :: any] and e[principal :: any].estado ~= "activa" then
		principal = ""
	end
	if principal == "" then
		if e.mercader.estado == "activa" then
			principal = "mercader"
		elseif e.cazador.estado == "activa" then
			principal = "cazador"
		end
	end

	if principal == "mercader" then
		mision, titulo, progreso, meta = "Mercader", "Recoger suministros", e.mercader.progreso, objetivo(player, "MisionMercader")
	elseif principal == "cazador" then
		mision, titulo, progreso, meta = "Cazador", "Cazar bandidos", e.cazador.progreso, objetivo(player, "MisionCazador")
	end

	ProgresoActualizado:FireClient(player, {
		mision = mision,
		titulo = titulo,
		progreso = progreso,
		meta = meta,
		mensaje = mensaje or "",
	})
end

local function cercaDe(player: Player, posicion: Vector3, radio: number): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and (root.Position - posicion).Magnitude <= radio
end

--------------------------------------------------------------------------------
-- Misiones
--------------------------------------------------------------------------------

local function hablarMercader(player: Player)
	local e = estadoDe(player)
	local st = e.mercader
	local meta = objetivo(player, "MisionMercader")
	e.ultima = "mercader"
	if st.estado == "activa" then
		if st.progreso >= meta then
			st.estado = "completada"
			local oro, xp = recompensaMercader(meta)
			sumar(player, "Oro", oro)
			sumar(player, "XP", xp)
			avanzarObjetivo(player, "MisionMercader")
			enviarProgreso(player, string.format("Â¡MisiÃ³n entregada! +%d Oro y +%d XP Â· prÃ³xima meta %d", oro, xp, objetivo(player, "MisionMercader")))
		else
			enviarProgreso(player, string.format("Te faltan %d suministros.", meta - st.progreso))
		end
	else
		st.estado = "activa"
		st.progreso = 0
		enviarProgreso(player, string.format("MisiÃ³n aceptada: trae %d suministros al Mercader.", meta))
	end
end

local function hablarCazador(player: Player)
	local e = estadoDe(player)
	local st = e.cazador
	local meta = objetivo(player, "MisionCazador")
	e.ultima = "cazador"
	if st.estado == "activa" then
		if st.progreso >= meta then
			st.estado = "completada"
			local oro, xp = recompensaCazador(meta)
			sumar(player, "Oro", oro)
			sumar(player, "XP", xp)
			avanzarObjetivo(player, "MisionCazador")
			enviarProgreso(player, string.format("Â¡MisiÃ³n entregada! +%d Oro y +%d XP Â· prÃ³xima meta %d", oro, xp, objetivo(player, "MisionCazador")))
		else
			enviarProgreso(player, string.format("Te faltan %d bandidos.", meta - st.progreso))
		end
	else
		st.estado = "activa"
		st.progreso = 0
		enviarProgreso(player, string.format("MisiÃ³n aceptada: caza %d bandidos.", meta))
	end
end

local function conectarPrompt(npc: Model, nombrePrompt: string, accion: (Player) -> ())
	local torso = npc:FindFirstChild("Torso") :: BasePart?
	local prompt = torso and torso:FindFirstChild(nombrePrompt) :: ProximityPrompt?
	if not prompt then
		warn("[SistemaMisiones] falta el ProximityPrompt " .. nombrePrompt .. " en " .. npc.Name)
		return
	end
	prompt.Triggered:Connect(accion)
end

conectarPrompt(npcMercader, "HablarMercader", hablarMercader)
conectarPrompt(npcCazador, "HablarCazador", hablarCazador)

-- Los remotes permiten que el cliente pida la misma acciÃ³n (con comprobaciÃ³n de distancia).
local function solicitarHablar(player: Player, npcId: any)
	if type(npcId) ~= "string" then
		return
	end
	if npcId == "Mercader" and cercaDe(player, npcMercader:GetPivot().Position, 16) then
		hablarMercader(player)
	elseif npcId == "Cazador" and cercaDe(player, npcCazador:GetPivot().Position, 16) then
		hablarCazador(player)
	end
end

AceptarMision.OnServerEvent:Connect(solicitarHablar)
EntregarMision.OnServerEvent:Connect(solicitarHablar)

--------------------------------------------------------------------------------
-- Suministros
--------------------------------------------------------------------------------

local function ocultarSuministro(parte: BasePart)
	parte:SetAttribute("Recogido", true)
	parte.Transparency = 1
	parte.CanTouch = false
	parte.CanQuery = false
	local aviso = parte:FindFirstChild("Aviso")
	if aviso and aviso:IsA("BillboardGui") then
		aviso.Enabled = false
	end
	local luz = parte:FindFirstChildOfClass("PointLight")
	if luz then
		luz.Enabled = false
	end
end

local function restaurarSuministro(parte: BasePart)
	parte:SetAttribute("Recogido", false)
	parte.Transparency = 0
	parte.CanTouch = true
	parte.CanQuery = true
	local aviso = parte:FindFirstChild("Aviso")
	if aviso and aviso:IsA("BillboardGui") then
		aviso.Enabled = true
	end
	local luz = parte:FindFirstChildOfClass("PointLight")
	if luz then
		luz.Enabled = true
	end
end

local function recogerSuministro(player: Player, parte: BasePart)
	if parte:GetAttribute("Recogido") then
		return
	end

	local st = estadoDe(player).mercader
	local meta = objetivo(player, "MisionMercader")
	local cuenta = st.estado == "activa" and st.progreso < meta

	ocultarSuministro(parte)
	task.delay(ESPERA_SUMINISTRO, function()
		if parte.Parent then
			restaurarSuministro(parte)
		end
	end)

	if cuenta then
		st.progreso += 1
		estadoDe(player).ultima = "mercader"
		enviarProgreso(player, string.format("Suministro %d/%d", st.progreso, meta))
	end
end

local function conectarSuministro(parte: BasePart)
	parte:SetAttribute("Recogido", false)
	parte.Touched:Connect(function(hit)
		if parte:GetAttribute("Recogido") then
			return
		end
		local character = hit:FindFirstAncestorOfClass("Model")
		local player = character and Players:GetPlayerFromCharacter(character)
		if player then
			recogerSuministro(player, parte)
		end
	end)
end

for _, parte in ipairs(carpetaSuministros:GetChildren()) do
	if parte:IsA("BasePart") then
		conectarSuministro(parte)
	end
end

--------------------------------------------------------------------------------
-- Bandidos
--------------------------------------------------------------------------------

local golpeReciente: { [Player]: number } = {}

local function ocultarBandido(model: Model)
	for _, d in ipairs(model:GetDescendants()) do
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

-- Un Humanoid muerto no revive al devolverle vida, asi que cada bandido reaparece
-- como clon nuevo de su prototipo, en el mismo sitio donde estaba.
local prototipos = Instance.new("Folder")
prototipos.Name = "PrototiposBandido"
prototipos.Parent = game:GetService("ServerStorage")

local function claveBandido(model: Model): string
	return model.Name .. "_" .. tostring(model:GetAttribute("Indice") or 0)
end

local function recompensaBandido(player: Player)
	sumar(player, "XP", XP_BANDIDO)
	sumar(player, "Oro", ORO_BANDIDO)

	local st = estadoDe(player).cazador
	local meta = objetivo(player, "MisionCazador")
	local mensaje = string.format("Bandido derrotado: +%d XP y +%d Oro", XP_BANDIDO, ORO_BANDIDO)
	if st.estado == "activa" and st.progreso < meta then
		st.progreso += 1
		estadoDe(player).ultima = "cazador"
		mensaje = string.format("Bandidos %d/%d Â· +%d XP, +%d Oro", st.progreso, meta, XP_BANDIDO, ORO_BANDIDO)
	end
	enviarProgreso(player, mensaje)
end

local function configurarBandido(model: Model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local torso = model:FindFirstChild("Torso") :: BasePart?
	if not humanoid or not torso then
		warn("[SistemaMisiones] el bandido no tiene Humanoid o Torso")
		return
	end
	model:SetAttribute("Muerto", false)

	-- Barra de vida del BillboardGui
	local cabeza = model:FindFirstChild("Cabeza")
	local aviso = cabeza and cabeza:FindFirstChild("Vida") :: BillboardGui?
	local relleno = aviso and aviso:FindFirstChild("Marco") and aviso.Marco:FindFirstChild("Relleno") :: Frame?
	if relleno then
		local function actualizarBarra()
			relleno.Size = UDim2.fromScale(math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1), 1)
		end
		actualizarBarra()
		humanoid.HealthChanged:Connect(actualizarBarra)
	end

	local prompt = torso:FindFirstChild("Atacar") :: ProximityPrompt?
	if prompt then
		prompt.Triggered:Connect(function(player: Player)
			if model:GetAttribute("Muerto") then
				return
			end
			-- Validacion en servidor: el golpe solo cuenta si el jugador esta al alcance real.
			if not cercaDe(player, torso.Position, 12) then
				return
			end
			local ahora = os.clock()
			if ahora - (golpeReciente[player] or 0) < ENFRIAMIENTO_GOLPE then
				return
			end
			golpeReciente[player] = ahora

			local fuerza = stat(player, "Fuerza")
			local dano = if fuerza then fuerza.Value else DANO_POR_DEFECTO
			humanoid.Health = math.max(0, humanoid.Health - dano)
			model:SetAttribute("UltimoAtacante", player.UserId)
			enviarProgreso(player, string.format("Golpe de %d de Fuerza", dano))
		end)
	end

	humanoid.Died:Connect(function()
		if model:GetAttribute("Muerto") then
			return
		end
		model:SetAttribute("Muerto", true)

		local id = model:GetAttribute("UltimoAtacante")
		local atacante = if type(id) == "number" then Players:GetPlayerByUserId(id) else nil
		if atacante then
			recompensaBandido(atacante)
		end

		ocultarBandido(model)
		task.delay(ESPERA_BANDIDO, function()
			local prototipo = prototipos:FindFirstChild(claveBandido(model))
			if not prototipo then
				warn("[SistemaMisiones] falta el prototipo de " .. model.Name)
				return
			end
			local nuevo = prototipo:Clone()
			nuevo.Name = model.Name
			nuevo:PivotTo(model:GetPivot())
			nuevo.Parent = carpetaEnemigos
			model:Destroy()
			configurarBandido(nuevo)
		end)
	end)
end

for _, model in ipairs(carpetaEnemigos:GetChildren()) do
	if model:IsA("Model") then
		local copia = model:Clone()
		copia.Name = claveBandido(model)
		copia:SetAttribute("NombreOriginal", model.Name)
		copia.Parent = prototipos
		configurarBandido(model)
	end
end

--------------------------------------------------------------------------------
-- Ciclo de vida del jugador
--------------------------------------------------------------------------------

local function alEntrarJugador(player: Player)
	if estados[player] then
		return
	end
	estadoDe(player)
	task.delay(1, function()
		if player.Parent then
			enviarProgreso(player)
		end
	end)
end

Players.PlayerAdded:Connect(alEntrarJugador)
for _, jugador in ipairs(Players:GetPlayers()) do
	task.spawn(alEntrarJugador, jugador)
end

Players.PlayerRemoving:Connect(function(player)
	estados[player] = nil
	golpeReciente[player] = nil
end)
