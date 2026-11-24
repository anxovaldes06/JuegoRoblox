--!strict
-- Arma inicial, ataque con clic derecho, estamina y dano (Fuerza + nivel de afilado).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AtacarArma = Remotes:WaitForChild("AtacarArma") :: RemoteEvent

local ENFRIAMIENTO = 0.55
local ALCANCE = 13
local COSTE_ESTAMINA = 10
local REGENERACION = 6
local BONO_AFILADO = 4

local plantilla = ServerStorage:WaitForChild("Espada")

local golpeReciente: { [Player]: number } = {}
local estamina: { [Player]: number } = {}

local function valorPerfil(player: Player, nombre: string): number
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

local function estaminaMaxima(player: Player): number
	return 100 + valorPerfil(player, "Estamina") * 10
end

local function danoDe(player: Player): number
	local stats = player:FindFirstChild("leaderstats")
	local fuerza = stats and stats:FindFirstChild("Fuerza")
	local base = if fuerza and fuerza:IsA("IntValue") then fuerza.Value else 10
	return base + valorPerfil(player, "Afilado") * BONO_AFILADO
end

local function publicarEstamina(player: Player)
	local maximo = estaminaMaxima(player)
	local actual = math.clamp((estamina[player] or maximo), 0, maximo)
	player:SetAttribute("EstaminaActual", math.floor(actual))
	player:SetAttribute("EstaminaMaxima", maximo)
end

local function darArma(player: Player, character: Model)
	local mochila = player:FindFirstChildOfClass("Backpack")
	if not mochila then
		return
	end
	for _, t in ipairs(mochila:GetChildren()) do
		if t:IsA("Tool") and t.Name == plantilla.Name then
			t:Destroy()
		end
	end
	local arma = plantilla:Clone()
	arma.Parent = mochila
	task.defer(function()
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid and arma.Parent == mochila then
			humanoid:EquipTool(arma)
		end
	end)
end

local function buscarObjetivo(player: Player, raiz: BasePart): (Model?, Humanoid?)
	local mirar = raiz.CFrame.LookVector
	local planoMirar = Vector3.new(mirar.X, 0, mirar.Z)
	if planoMirar.Magnitude < 0.01 then
		return nil, nil
	end
	planoMirar = planoMirar.Unit

	local carpeta = workspace:FindFirstChild("EnemigosMision")
	if not carpeta then
		return nil, nil
	end

	local mejor: Model? = nil
	local mejorHumanoide: Humanoid? = nil
	local mejorDistancia = ALCANCE

	for _, modelo in ipairs(carpeta:GetChildren()) do
		if modelo:IsA("Model") and not modelo:GetAttribute("Muerto") then
			local humanoide = modelo:FindFirstChildOfClass("Humanoid")
			local torso = modelo:FindFirstChild("Torso") or modelo:FindFirstChild("HumanoidRootPart")
			if humanoide and humanoide.Health > 0 and torso and torso:IsA("BasePart") then
				local delta = torso.Position - raiz.Position
				local distancia = delta.Magnitude
				local plano = Vector3.new(delta.X, 0, delta.Z)
				if distancia <= ALCANCE and plano.Magnitude > 0.01 and plano.Unit:Dot(planoMirar) > 0.05 and distancia < mejorDistancia then
					mejor = modelo
					mejorHumanoide = humanoide
					mejorDistancia = distancia
				end
			end
		end
	end
	return mejor, mejorHumanoide
end

local function atacar(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local raiz = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not raiz or not raiz:IsA("BasePart") or humanoid.Health <= 0 then
		return
	end
	if not character:FindFirstChild(plantilla.Name) then
		return
	end

	local ahora = os.clock()
	if ahora - (golpeReciente[player] or 0) < ENFRIAMIENTO then
		return
	end
	if (estamina[player] or estaminaMaxima(player)) < COSTE_ESTAMINA then
		return
	end
	golpeReciente[player] = ahora

	local objetivo, humanoideObjetivo = buscarObjetivo(player, raiz)
	if not objetivo or not humanoideObjetivo then
		return
	end

	estamina[player] = (estamina[player] or estaminaMaxima(player)) - COSTE_ESTAMINA
	publicarEstamina(player)

	local dano = danoDe(player)
	objetivo:SetAttribute("UltimoAtacante", player.UserId)
	humanoideObjetivo:TakeDamage(dano)
end

AtacarArma.OnServerEvent:Connect(atacar)

task.spawn(function()
	while true do
		task.wait(0.5)
		for _, player in ipairs(Players:GetPlayers()) do
			local maximo = estaminaMaxima(player)
			local actual = estamina[player] or maximo
			if actual < maximo then
				estamina[player] = math.min(maximo, actual + REGENERACION * 0.5)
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
