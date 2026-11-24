--!strict
-- Sistema de combate unificado: Bandidos, Arana, Golem, GuardianSavia y Lobo.
-- Soporta ataque por Click izquierdo (con o sin espada) y reaparicion automatica.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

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

local AtacarArma = asegurarRemote("AtacarArma")
local AtacarEnemigo = asegurarRemote("AtacarEnemigo")
local Aviso = asegurarRemote("Aviso")

local ENFRIAMIENTO = 0.45
local ALCANCE_MAXIMO = 15
local COSTE_ESTAMINA_ESPADA = 6
local REGENERACION_ESTAMINA = 8
local BONO_AFILADO = 4
local ESPERA_REAPARICION = 12

local RECOMPENSAS_ENEMIGO: { [string]: { xp: number, oro: number } } = {
	Bandido = { xp = 40, oro = 35 },
	Arana = { xp = 45, oro = 30 },
	Lobo = { xp = 55, oro = 40 },
	GuardianSavia = { xp = 75, oro = 55 },
	Golem = { xp = 120, oro = 90 },
}

local plantillaEspada = ServerStorage:FindFirstChild("Espada")
local golpeReciente: { [Player]: number } = {}
local estamina: { [Player]: number } = {}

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

local function estaminaMaxima(player: Player): number
	return 100 + valorPerfil(player, "Estamina") * 10
end

local function danoDe(player: Player, conEspada: boolean): number
	local fuerza = math.max(10, valorStat(player, "Fuerza"))
	if conEspada then
		return fuerza + valorPerfil(player, "Afilado") * BONO_AFILADO
	end
	return fuerza
end

local function publicarEstamina(player: Player)
	local maximo = estaminaMaxima(player)
	local actual = math.clamp(estamina[player] or maximo, 0, maximo)
	player:SetAttribute("EstaminaActual", math.floor(actual))
	player:SetAttribute("EstaminaMaxima", maximo)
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

local function obtenerRecompensa(nombreModelo: string): (number, number)
	for clave, info in pairs(RECOMPENSAS_ENEMIGO) do
		if string.find(nombreModelo, clave, 1, true) then
			return info.xp, info.oro
		end
	end
	return 40, 35
end

local function notificarMisionDerrota(player: Player, nombreEnemigo: string, xp: number, oro: number)
	local internos = ReplicatedStorage:FindFirstChild("EventosInternos")
	local bindable = internos and internos:FindFirstChild("OnEnemigoDerrotado")
	if bindable and bindable:IsA("BindableEvent") then
		bindable:Fire(player, nombreEnemigo, xp, oro)
	end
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
	if ahora - (golpeReciente[player] or 0) < ENFRIAMIENTO then
		return
	end

	if conEspada then
		local actualEst = estamina[player] or estaminaMaxima(player)
		if actualEst < COSTE_ESTAMINA_ESPADA then
			Aviso:FireClient(player, "Estamina insuficiente")
			return
		end
		estamina[player] = actualEst - COSTE_ESTAMINA_ESPADA
		publicarEstamina(player)
	end

	golpeReciente[player] = ahora

	local dano = danoDe(player, conEspada)
	modelo:SetAttribute("UltimoAtacante", player.UserId)
	humanoid.Health = math.max(0, humanoid.Health - dano)
	actualizarBarraVidaEnemigo(modelo, humanoid)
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

	-- Compatibilidad si el enemigo tiene un ProximityPrompt
	for _, desc in ipairs(modelo:GetDescendants()) do
		if desc:IsA("ProximityPrompt") then
			desc.Triggered:Connect(function(player: Player)
				local tieneEspada = player.Character ~= nil and plantillaEspada ~= nil and player.Character:FindFirstChild(plantillaEspada.Name) ~= nil
				aplicarGolpeEnemigo(player, modelo, tieneEspada)
			end)
		end
	end

	humanoid.Died:Connect(function()
		if modelo:GetAttribute("Muerto") then
			return
		end
		modelo:SetAttribute("Muerto", true)
		enemigosActivos[modelo] = nil

		local idAtacante = modelo:GetAttribute("UltimoAtacante")
		local atacante = if type(idAtacante) == "number" then Players:GetPlayerByUserId(idAtacante) else nil
		if atacante and atacante.Parent then
			local xp, oro = obtenerRecompensa(modelo.Name)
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

-- Click directo sobre un enemigo o click al aire buscando objetivo frontal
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

-- Compatibilidad con el evento de ataque de espada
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

-- Escaneo inicial de enemigos en EnemigosMision y en todo MapaMedieval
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
	if inst.Name == "NPC_Mercader" or inst.Name == "NPC_Cazador" then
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

-- Regeneracion de estamina
task.spawn(function()
	while true do
		task.wait(0.5)
		for _, player in ipairs(Players:GetPlayers()) do
			local maximo = estaminaMaxima(player)
			local actual = estamina[player] or maximo
			if actual < maximo then
				estamina[player] = math.min(maximo, actual + REGENERACION_ESTAMINA * 0.5)
				publicarEstamina(player)
			end
		end
	end
end)

local function alEntrar(player: Player)
	player:WaitForChild("Perfil", 10)
	estamina[player] = estaminaMaxima(player)
	publicarEstamina(player)
	player.CharacterAdded:Connect(function(character)
		estamina[player] = estaminaMaxima(player)
		publicarEstamina(player)
		darArma(player, character)
	end)
	if player.Character then
		estamina[player] = estaminaMaxima(player)
		publicarEstamina(player)
		darArma(player, player.Character)
	end
end

Players.PlayerAdded:Connect(alEntrar)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(alEntrar, player)
end

Players.PlayerRemoving:Connect(function(player)
	golpeReciente[player] = nil
	estamina[player] = nil
end)