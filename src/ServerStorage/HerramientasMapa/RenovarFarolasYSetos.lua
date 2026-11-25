--[[
RenovarFarolasYSetos: sustituye EN SU SITIO las farolas y las jardineras con seto ya colocadas por los
modelos nuevos de ModelosPlaza, sin reconstruir el mapa (ejecutar en modo Edit).

USO: pega este archivo en la Command Bar y pulsa Enter, o ejecuta:
  loadstring(game.ServerStorage.HerramientasMapa.RenovarFarolasYSetos.Source)()
Se puede deshacer con Ctrl+Z.

  * Farolas: cada Model "Farola" de MapaMedieval.Plaza.Farolas y MapaMedieval.Caminos.Farolas. El
    nuevo se apoya en la base del antiguo (su cota mas baja) y en el eje de su poste; si el antiguo
    estaba reescalado (atributo EscaladoEntorno de EscalarEntorno) el nuevo recibe la misma escala.
  * Jardineras: en MapaMedieval.Plaza.Jardineras las piezas sueltas (MuroJardinera*, TierraJardinera,
    Seto, FlorJardinera) se agrupan alrededor de cada "Seto" y se sustituyen por un Model "Jardinera".
  * Lo ya renovado (atributo ModeloVersion = 2) se salta: ejecutarlo dos veces no hace nada.
  * Si reconstruyes el mapa, el constructor ya usa estos modelos (no hace falta volver a ejecutarlo).
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ModelosPlaza = require(game:GetService("ServerStorage").HerramientasMapa.ModelosPlaza)

local mapa = workspace:FindFirstChild("MapaMedieval")
if not mapa then
	warn("[RenovarFarolasYSetos] No existe Workspace.MapaMedieval")
	return
end

-- Cota mas baja real de una pieza (tiene en cuenta la rotacion: un cilindro tumbado tiene su altura
-- en Size.X, no en Size.Y)
local function cotaPieza(d: BasePart): number
	local cf, s = d.CFrame, d.Size
	local medio = (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z) / 2
	return cf.Position.Y - medio
end

local function cotaMinima(raiz: Instance): number
	local minimo = math.huge
	for _, d in ipairs(raiz:GetDescendants()) do
		if d:IsA("BasePart") then
			minimo = math.min(minimo, cotaPieza(d))
		end
	end
	return minimo
end

local grabacion = ChangeHistoryService:TryBeginRecording("RenovarFarolasYSetos")
local farolas, jardineras, saltadas = 0, 0, 0

-- FAROLAS
for _, ruta in ipairs({ { "Plaza", "Farolas" }, { "Caminos", "Farolas" } }) do
	local zona = mapa:FindFirstChild(ruta[1])
	local carpeta = zona and zona:FindFirstChild(ruta[2])
	if carpeta then
		for _, vieja in ipairs(carpeta:GetChildren()) do
			if vieja:IsA("Model") and vieja.Name == "Farola" then
				if vieja:GetAttribute("ModeloVersion") == 2 then
					saltadas += 1
					continue
				end
				local poste = vieja:FindFirstChild("Poste")
				local eje = if poste and poste:IsA("BasePart") then poste.Position else vieja:GetBoundingBox().Position
				local suelo = cotaMinima(vieja)
				local escala = vieja:GetAttribute("EscaladoEntorno")
				local nueva = ModelosPlaza.farola(carpeta, CFrame.new(eje.X, suelo, eje.Z))
				if type(escala) == "number" and escala ~= 1 then
					nueva:ScaleTo(escala)
					nueva:SetAttribute("EscaladoEntorno", escala)
				end
				vieja:Destroy()
				farolas += 1
				if farolas % 20 == 0 then
					task.wait()
				end
			end
		end
	end
end

-- JARDINERAS DE LA PLAZA (piezas sueltas agrupadas alrededor de cada Seto)
local plaza = mapa:FindFirstChild("Plaza")
local carpetaJ = plaza and plaza:FindFirstChild("Jardineras")
if carpetaJ then
	local centros = {}
	for _, p in ipairs(carpetaJ:GetChildren()) do
		if p:IsA("BasePart") and p.Name == "Seto" then
			table.insert(centros, p.Position)
		end
	end
	local function esPiezaVieja(n: string): boolean
		return string.find(n, "MuroJardinera", 1, true) == 1 or n == "TierraJardinera" or n == "Seto" or n == "FlorJardinera"
	end
	for i, c in ipairs(centros) do
		local suelo = math.huge
		for _, p in ipairs(carpetaJ:GetChildren()) do
			if p:IsA("BasePart") and esPiezaVieja(p.Name) and (Vector3.new(p.Position.X, 0, p.Position.Z) - Vector3.new(c.X, 0, c.Z)).Magnitude < 3.6 then
				suelo = math.min(suelo, cotaPieza(p))
				p:Destroy()
			end
		end
		ModelosPlaza.jardinera(carpetaJ, CFrame.new(c.X, if suelo < math.huge then suelo else 0, c.Z), i * 45)
		jardineras += 1
	end
end

if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, Enum.FinishRecordingOperation.Commit)
end
print(string.format("[RenovarFarolasYSetos] %d farolas y %d jardineras renovadas, %d ya estaban renovadas", farolas, jardineras, saltadas))
