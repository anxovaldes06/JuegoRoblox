--!strict
-- RetratosEnemigos (ServerScriptService): publica en ReplicatedStorage.RetratosEnemigos una copia VISUAL de cada
-- tipo de enemigo para los retratos 3D del menu del Cazador (tarjetas de contrato, 2026-12-01).
--
-- Por que en el servidor: el place usa StreamingEnabled, asi que el cliente no siempre tiene cargado el
-- enemigo vivo (y menos aun los de zonas lejanas). La copia viaja en ReplicatedStorage, sin IA, sin scripts,
-- sin barras de vida ni luces: solo las piezas soldadas.
--
-- Fuente: ServerStorage.PrototiposEnemigos (Goblin_5, Bandido_1...) y, si no existe, ServerStorage.PlantillasEnemigos
-- (TrolCaverna, EspirituAmatista). Los nombres de las claves son los mismos que usa HunterQuestService.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

-- clave del contrato -> prefijo del modelo de origen
local FUENTES: { [string]: string } = {
	Duende = "Goblin",
	Bandido = "Bandido",
	["Araña"] = "Arana",
	Lobo = "Lobo",
	Golem = "Golem",
	GolemCarbon = "GolemCarbon",
	TrolCaverna = "TrolCaverna",
	GuardianAmatista = "GuardianAmatista",
	EspirituAmatista = "EspirituAmatista",
	Esqueleto = "EsqueletoGuerrero",
	DuendeEspora = "DuendeLancero", -- lo construye ModeloDuendeEspora
}

local function buscarModelo(prefijo: string): Model?
	for _, carpeta in ipairs({ ServerStorage:FindFirstChild("PrototiposEnemigos"), ServerStorage:FindFirstChild("PlantillasEnemigos") }) do
		if carpeta then
			local candidatos = carpeta:GetChildren()
			for _, sub in ipairs(carpeta:GetChildren()) do
				if sub:IsA("Folder") then
					table.move(sub:GetChildren(), 1, #sub:GetChildren(), #candidatos + 1, candidatos)
				end
			end
			for _, hijo in ipairs(candidatos) do
				if hijo:IsA("Model") and (hijo.Name == prefijo or string.sub(hijo.Name, 1, #prefijo + 1) == prefijo .. "_") then
					return hijo
				end
			end
		end
	end
	return nil
end

-- Copia limpia: fuera todo lo que es comportamiento o interfaz; las piezas quedan ancladas y soldadas.
local function copiaVisual(origen: Model, nombre: string): Model
	local copia = origen:Clone()
	copia.Name = nombre

	for _, d in ipairs(copia:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("BillboardGui") or d:IsA("Humanoid") or d:IsA("Animator")
			or d:IsA("AlignOrientation") or d:IsA("AlignPosition") or d:IsA("ParticleEmitter")
			or d:IsA("Light") or d:IsA("Sound") or d:IsA("Trail") or d:IsA("SelectionBox")
		then
			d:Destroy()
		end
	end
	for _, d in ipairs(copia:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	return copia
end

local function construir()
	local carpeta = ReplicatedStorage:FindFirstChild("RetratosEnemigos")
	if not carpeta then
		carpeta = Instance.new("Folder")
		carpeta.Name = "RetratosEnemigos"
		carpeta.Parent = ReplicatedStorage
	end
	for clave, prefijo in pairs(FUENTES) do
		if not carpeta:FindFirstChild(clave) then
			local origen = buscarModelo(prefijo)
			if clave == "DuendeEspora" then
				-- (2026-12-23) el duende se construye por codigo (id 2 = Lancero); la plantilla vieja es solo el respaldo
				local ok, modelo = pcall(function(): Model
					local M = (require :: any)((ServerStorage:WaitForChild("HerramientasMapa") :: any):WaitForChild("ModeloDuendeEspora"))
					return M.crear(Instance.new("Folder"), 2, nil, CFrame.new())
				end)
				origen = if ok then modelo else origen
			end
			if origen and clave == "Esqueleto" then
				-- (2026-12-23) la plantilla es solo la malla importada: el equipo y las piernas los pone ModeloEsqueleto
				local ok, modelo = pcall(function(): Model
					local M = (require :: any)((ServerStorage:WaitForChild("HerramientasMapa") :: any):WaitForChild("ModeloEsqueleto"))
					if not M.esPlantilla(origen) then
						return origen
					end
					return (M.crear(Instance.new("Folder"), origen, CFrame.new(), prefijo))
				end)
				copiaVisual(if ok then modelo else origen, clave).Parent = carpeta
			elseif origen then
				copiaVisual(origen, clave).Parent = carpeta
			else
				-- Los enemigos viven tambien en el mapa: se usa el primero que aparezca (solo su parte visual).
				local vivo: Model? = nil
				for _, d in ipairs(Workspace:GetDescendants()) do
					if d:IsA("Model") and d:FindFirstChildOfClass("Humanoid") then
						if d.Name == prefijo or string.sub(d.Name, 1, #prefijo + 1) == prefijo .. "_" then
							vivo = d
							break
						end
					end
				end
				if vivo then
					copiaVisual(vivo, clave).Parent = carpeta
				else
					warn("[RetratosEnemigos] No encuentro el modelo de " .. clave .. " (" .. prefijo .. ")")
				end
			end
		end
	end
end

task.defer(construir)

-- Si el mapa se construye despues (Command Bar), se completa lo que falte sin duplicar
Workspace.ChildAdded:Connect(function(hijo)
	if hijo.Name == "MapaMedieval" then
		task.wait(1)
		construir()
	end
end)
