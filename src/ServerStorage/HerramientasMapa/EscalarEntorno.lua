--[[
EscalarEntorno: reescala x1.6 los modelos de una carpeta del Workspace (Model:ScaleTo) para que
edificios, puertas, arboles y farolas tengan proporciones realistas respecto al avatar R15/R6.

USO (una sola vez, en modo Edit):
  * Pega este archivo entero en la Command Bar (View > Command Bar) y pulsa Enter, o ejecuta:
      loadstring(game.ServerStorage.HerramientasMapa.EscalarEntorno.Source)()
  * Se puede deshacer con Ctrl+Z (queda registrado en ChangeHistoryService).

QUE HACE
  * Recorre CARPETA: cada Model que encuentra se escala entero (no entra en sus submodelos); las
    carpetas (Folder) se recorren hacia dentro.
  * ScaleTo escala alrededor del pivote del modelo. Con MANTENER_EN_SUELO el modelo se vuelve a
    apoyar en la misma cota a la que estaba (si el pivote esta en el centro, la base se hundiria).
  * ESCALAR_POSICIONES = true separa ademas los modelos entre si desde CENTRO (la "posicion
    relativa" tambien x1.6). OJO: el Terrain (suelo, rio, montanas) NO se escala, asi que con el
    mapa medieval generado los edificios acabarian fuera de sus calles/parcelas. Por defecto: false.
  * Se salta los modelos con Humanoid (NPC y enemigos) y los ya escalados (atributo EscaladoEntorno),
    asi que ejecutarlo dos veces no duplica la escala.
  * Las piezas sueltas (BasePart fuera de un Model) no se tocan salvo ESCALAR_PIEZAS_SUELTAS = true.

NOTA: Workspace.MapaMedieval lo regenera ConstruirMapaMedieval_Completo; si lo reconstruyes, la escala
se pierde y habria que volver a ejecutar esto.
]]

-------------------------------------------------------------------------------
-- CONFIGURACION
-------------------------------------------------------------------------------
local NOMBRE_CARPETA = "Mapa" -- carpeta o modelo dentro de Workspace (p. ej. "Mapa", "MapaMedieval")
local FACTOR = 1.6
local MANTENER_EN_SUELO = true
local ESCALAR_POSICIONES = false
local CENTRO: Vector3? = nil -- nil = centro del bounding box de la carpeta (solo si ESCALAR_POSICIONES)
local ESCALAR_PIEZAS_SUELTAS = false
local SOLO_NOMBRES: { string }? = nil -- p. ej. { "Casa", "Puerta", "Arbol", "Farola" } (busqueda por texto)
-------------------------------------------------------------------------------

local ChangeHistoryService = game:GetService("ChangeHistoryService")

local carpeta = workspace:FindFirstChild(NOMBRE_CARPETA)
if not carpeta then
	warn("[EscalarEntorno] No existe Workspace." .. NOMBRE_CARPETA .. ". Cambia NOMBRE_CARPETA.")
	return
end

local function coincideNombre(nombre: string): boolean
	if not SOLO_NOMBRES then
		return true
	end
	for _, patron in ipairs(SOLO_NOMBRES) do
		if string.find(string.lower(nombre), string.lower(patron), 1, true) then
			return true
		end
	end
	return false
end

-- Cota minima real (AABB en mundo) de un conjunto de piezas
local function cotaMinima(raiz: Instance): number?
	local minimo: number? = nil
	local function revisar(p: BasePart)
		local cf, s = p.CFrame, p.Size
		local medio = (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z) / 2
		local y = cf.Position.Y - medio
		if not minimo or y < minimo then
			minimo = y
		end
	end
	if raiz:IsA("BasePart") then
		revisar(raiz)
	end
	for _, d in ipairs(raiz:GetDescendants()) do
		if d:IsA("BasePart") then
			revisar(d)
		end
	end
	return minimo
end

-- Recolecta los modelos de primer nivel (sin entrar dentro de un Model) y las piezas sueltas
local modelos: { Model } = {}
local sueltas: { BasePart } = {}
local function recolectar(contenedor: Instance)
	for _, hijo in ipairs(contenedor:GetChildren()) do
		if hijo:IsA("Model") then
			if not hijo:FindFirstChildOfClass("Humanoid") and coincideNombre(hijo.Name) then
				table.insert(modelos, hijo)
			end
		elseif hijo:IsA("BasePart") then
			if hijo:IsA("Terrain") then
				continue
			end
			if coincideNombre(hijo.Name) then
				table.insert(sueltas, hijo)
			end
		elseif hijo:IsA("Folder") then
			recolectar(hijo)
		end
	end
end
if carpeta:IsA("Model") then
	table.insert(modelos, carpeta) -- la propia carpeta es un Model: se escala entera
else
	recolectar(carpeta)
end

local centro = CENTRO
if ESCALAR_POSICIONES and not centro then
	if carpeta:IsA("Model") then
		centro = carpeta:GetBoundingBox().Position
	else
		local suma, n = Vector3.zero, 0
		for _, m in ipairs(modelos) do
			suma += m:GetPivot().Position
			n += 1
		end
		centro = if n > 0 then suma / n else Vector3.zero
	end
end

local grabacion = ChangeHistoryService:TryBeginRecording("EscalarEntorno x" .. FACTOR)
local escalados, saltados, fallidos = 0, 0, 0
local t0 = os.clock()

for i, m in ipairs(modelos) do
	if m:GetAttribute("EscaladoEntorno") then
		saltados += 1
		continue
	end
	local base = cotaMinima(m)
	local ok, err = pcall(function()
		m:ScaleTo(m:GetScale() * FACTOR)
	end)
	if not ok then
		fallidos += 1
		warn("[EscalarEntorno] " .. m:GetFullName() .. ": " .. tostring(err))
		continue
	end
	if ESCALAR_POSICIONES and centro then
		local p = m:GetPivot()
		local nueva = centro + (p.Position - centro) * FACTOR
		m:PivotTo(p.Rotation + Vector3.new(nueva.X, p.Position.Y, nueva.Z))
	end
	if MANTENER_EN_SUELO and base then
		local nuevaBase = cotaMinima(m)
		if nuevaBase then
			m:PivotTo(m:GetPivot() + Vector3.new(0, base - nuevaBase, 0))
		end
	end
	m:SetAttribute("EscaladoEntorno", FACTOR)
	escalados += 1
	if i % 50 == 0 then
		task.wait() -- no congelar Studio con mapas grandes
	end
end

if ESCALAR_PIEZAS_SUELTAS then
	for _, p in ipairs(sueltas) do
		if not p:GetAttribute("EscaladoEntorno") then
			local base = cotaMinima(p)
			p.Size *= FACTOR
			if ESCALAR_POSICIONES and centro then
				local nueva = centro + (p.Position - centro) * FACTOR
				p.Position = Vector3.new(nueva.X, p.Position.Y, nueva.Z)
			end
			local nuevaBase = cotaMinima(p)
			if MANTENER_EN_SUELO and base and nuevaBase then
				p.Position += Vector3.new(0, base - nuevaBase, 0)
			end
			p:SetAttribute("EscaladoEntorno", FACTOR)
			escalados += 1
		end
	end
end

if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, Enum.FinishRecordingOperation.Commit)
end

print(string.format(
	"[EscalarEntorno] %s x%.2f: %d escalados, %d ya escalados (saltados), %d con error, %d piezas sueltas %s (%.1f s)",
	carpeta:GetFullName(),
	FACTOR,
	escalados,
	saltados,
	fallidos,
	#sueltas,
	if ESCALAR_PIEZAS_SUELTAS then "incluidas" else "sin tocar",
	os.clock() - t0
))
