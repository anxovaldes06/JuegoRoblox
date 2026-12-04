--!strict
-- RescateCaidas (ServerScriptService, 2026-12-05): red de seguridad contra CAIDAS AL VACIO.
--
-- El terreno del mapa acaba unos metros por debajo del suelo (y ~ -25, -90 bajo las Minas de Amatista). Si un
-- personaje se cuela en la roca (un empujon contra una pared o una columna, lag, una montura que atraviesa el
-- suelo...) caeria sin fin hasta FallenPartsDestroyHeight (-500) y moriria. Aqui:
--   * cada medio segundo se apunta la ULTIMA POSICION SEGURA de cada personaje: vivo, por encima de Y_SEGURA,
--     casi sin velocidad vertical y con suelo (Terrain o pieza con colision) justo debajo;
--   * si baja de Y_VACIO (ningun suelo jugable esta tan bajo: el mas hondo es el de las Minas de Amatista, a -16)
--     se le devuelve a esa posicion segura (o al punto de aparicion), con la velocidad a cero, y se avisa.
-- Si va montado, el caballo esta soldado al personaje (SeatWeld) y vuelve con el.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Y_VACIO = -60 -- por debajo de esto no hay nada jugable
local Y_SEGURA = -40 -- solo se guardan posiciones por encima
local INTERVALO = 0.5
local ENFRIAMIENTO_AVISO = 4

type Estado = { seguro: CFrame?, ultimoAviso: number }
local estados: { [Player]: Estado } = {}

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = false

local function aviso(player: Player, texto: string)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local r = remotes and remotes:FindFirstChild("Aviso")
	if r and r:IsA("RemoteEvent") then
		r:FireClient(player, texto)
	end
end

local function puntoAparicion(): CFrame
	local spawn = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if spawn then
		return spawn.CFrame * CFrame.new(0, 4, 0)
	end
	return CFrame.new(0, 10, 0)
end

local function revisar(player: Player, e: Estado)
	local character = player.Character
	local raiz = character and character:FindFirstChild("HumanoidRootPart")
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not raiz or not raiz:IsA("BasePart") or not hum or hum.Health <= 0 then
		return
	end
	local pos = raiz.Position
	if pos.Y < Y_VACIO then
		local destino = e.seguro or puntoAparicion()
		raiz.AssemblyLinearVelocity = Vector3.zero
		raiz.AssemblyAngularVelocity = Vector3.zero
		character:PivotTo(destino + Vector3.new(0, 2.5, 0))
		local ahora = os.clock()
		if ahora - e.ultimoAviso > ENFRIAMIENTO_AVISO then
			e.ultimoAviso = ahora
			aviso(player, "Te has colado en la roca: vuelves al último sitio seguro")
		end
		return
	end
	-- Posicion segura: por encima del limite, casi quieto en vertical y con suelo debajo
	if pos.Y > Y_SEGURA and math.abs(raiz.AssemblyLinearVelocity.Y) < 3 then
		params.FilterDescendantsInstances = { character }
		local suelo = Workspace:Raycast(pos, Vector3.new(0, -6, 0), params)
		if suelo and (suelo.Instance:IsA("Terrain") or (suelo.Instance:IsA("BasePart") and suelo.Instance.CanCollide)) then
			e.seguro = CFrame.new(pos) * (raiz.CFrame - raiz.CFrame.Position)
		end
	end
end

local function alEntrar(player: Player)
	estados[player] = { seguro = nil, ultimoAviso = 0 }
	player.CharacterAdded:Connect(function()
		local e = estados[player]
		if e then
			e.seguro = nil -- la nueva aparicion es segura por definicion; se apunta en la siguiente revision
		end
	end)
end

Players.PlayerAdded:Connect(alEntrar)
for _, p in ipairs(Players:GetPlayers()) do
	alEntrar(p)
end
Players.PlayerRemoving:Connect(function(player)
	estados[player] = nil
end)

task.spawn(function()
	while true do
		task.wait(INTERVALO)
		for player, e in pairs(estados) do
			local ok, err = pcall(revisar, player, e)
			if not ok then
				warn("[RescateCaidas] " .. tostring(err))
			end
		end
	end
end)
