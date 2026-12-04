--[[
	SistemaJinete (ServerScriptService)
	Al arrancar el juego asegura que el Caballero Jinete exista en Workspace y tenga todo lo que pone
	ModeloJinete.preparar: montura con la armadura del jinete, caballero sentado en la silla, piezas ancladas,
	HumanoidRootPart, etiqueta "JINETE" y ProximityPrompt "HablarJinete" (tecla E; lo atiende SistemaMontura).
	  - Antes calibra la escala del caballo del establo y de ServerStorage.PlantillaCaballo
	    (ModeloJinete.calibrarEstablo), por si no se ejecuto la herramienta en Edit.
	  - Si ya hay un NPC_Jinete (o CaballeroJinete) colocado en Edit, lo prepara en su sitio.
	  - Si no hay ninguno (borrado o deshecho en Studio), lo construye en POSICION mirando a MIRA.
	ModeloJinete es idempotente: si ya esta preparado no mueve ni duplica nada.
]]

local ServerStorage = game:GetService("ServerStorage")

-- Sitio del jinete si hay que crearlo: suelo bajo el caballo y punto hacia el que mira
local POSICION = Vector3.new(-172.2, 0, 136.8)
local MIRA = Vector3.new(1, 0, 0)

local herramientas = ServerStorage:WaitForChild("HerramientasMapa", 30)
local moduloJinete = herramientas and herramientas:WaitForChild("ModeloJinete", 30)
if not moduloJinete then
	warn("[SistemaJinete] Falta ServerStorage.HerramientasMapa.ModeloJinete")
	return
end

local function alturaSuelo(x: number, z: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excluir = {}
	for _, jugador in ipairs(game:GetService("Players"):GetPlayers()) do
		if jugador.Character then
			table.insert(excluir, jugador.Character)
		end
	end
	params.FilterDescendantsInstances = excluir
	local hit = workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -500, 0), params)
	return if hit then hit.Position.Y else 0
end

local ok, err = pcall(function()
	local ModeloJinete = require(moduloJinete :: ModuleScript)
	ModeloJinete.calibrarEstablo()
	local modelo = workspace:FindFirstChild("NPC_Jinete") or workspace:FindFirstChild("CaballeroJinete")
	if modelo and modelo:IsA("Model") then
		ModeloJinete.preparar(modelo, nil)
	else
		local suelo = Vector3.new(POSICION.X, alturaSuelo(POSICION.X, POSICION.Z), POSICION.Z)
		local nuevo = ModeloJinete.construir(CFrame.lookAt(suelo, suelo + MIRA))
		nuevo.Parent = workspace
		warn("[SistemaJinete] No habia NPC_Jinete en Workspace: creado en " .. tostring(suelo))
	end
end)
if not ok then
	warn("[SistemaJinete] No se pudo preparar el jinete: " .. tostring(err))
end
