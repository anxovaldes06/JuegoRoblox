--!strict
--[[
ColocarZonaPicapedrero (Command Bar en modo Edit): coloca NPC_Picapedrero y BancoCortarPiedra junto a la
casa del Picapedrero, directamente en Workspace (el servidor, SistemaPicapedrero, adopta el NPC tal cual).

USO (con Argon reiniciado y el diff aceptado, para que existan los modulos):
  loadstring(game.ServerStorage.HerramientasMapa.ColocarZonaPicapedrero.Source)()
Idempotente y deshacible con Ctrl+Z (una sola grabacion de ChangeHistoryService; si algo falla a mitad se
cancela y no queda nada a medias).

QUE HACE
  1. Casa: Workspace.CasaPicapedrero / CasaDelPicapedrero / ChozaPicapedrero (directa o dentro de
     MapaMedieval) o cualquier Model con el atributo Uso = "Picapedrero". Ancla sus piezas sueltas (salvo
     farolillos colgantes con qPerfectionWeld) y, si esta directamente en Workspace, le pone
     Indestructible = true (ProteccionEstructuras la vigila en Play).
  2. Duplicados: borra TODAS las copias previas de NPC_Picapedrero y BancoCortarPiedra en Workspace
     (tambien las anidadas en la casa o en el mapa).
  3. Sitio: ModeloPicapedrero.punto / BancoCortarPiedra.punto (marcadores PuntoPicapedrero /
     PuntoCortePiedra o el offset en ejes locales de la casa) con el suelo firme bajo el punto.
  4. Sin solapes: si la huella choca con piezas con colision (la casa, el otro objeto, vallas...) se aparta
     de la casa de 1 en 1 stud (hasta MAX_PASOS).
  5. Nivelado: mide el suelo en 9 puntos de la huella y usa la mediana (una roca suelta no lo levanta),
     hundido HUNDIR studs para que no quede rendija; avisa si el terreno es muy desigual.
  6. Vegetacion: los arbustos, flores, setos o arboles que invaden la huella se MUEVEN (no se destruyen) a
     ServerStorage.VegetacionRetiradaPicapedrero con el atributo PadreOriginal (se pueden devolver).
  7. Hierba del terreno: bajo la zona de trabajo el Terrain Grass pasa a Ground, asi las briznas de la
     decoracion no atraviesan el banco ni los pies del NPC.
Devuelve un resumen (tambien lo imprime).
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local NOMBRES_CASA = { "CasaPicapedrero", "CasaDelPicapedrero", "ChozaPicapedrero" }
local NOMBRES_ZONA = { "NPC_Picapedrero", "BancoCortarPiedra" }
local CARPETA_RETIRADA = "VegetacionRetiradaPicapedrero"
local HUNDIR = 0.04 -- studs que la base queda bajo el suelo (sin rendijas visibles)
local MAX_PASOS = 30 -- studs maximos que se aparta un objeto de la casa para no solaparse
local DESIGUAL = 0.6 -- diferencia de alturas de la huella a partir de la que se avisa
local MARGEN_VEGETACION = 1.5 -- studs alrededor de la huella en los que se retira vegetacion
local MARGEN_HIERBA = 2 -- studs alrededor de la huella en los que el Terrain Grass pasa a Ground

local resumen: { string } = {}
local function anotar(texto: string)
	print("[ColocarZonaPicapedrero] " .. texto)
	table.insert(resumen, texto)
end

--------------------------------------------------------------------------------
-- Casa y modulos
--------------------------------------------------------------------------------

local function buscarCasa(): Model?
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	for _, nombre in ipairs(NOMBRES_CASA) do
		local directa = Workspace:FindFirstChild(nombre)
		if directa and directa:IsA("Model") then
			return directa
		end
		local enMapa = mapa and mapa:FindFirstChild(nombre, true)
		if enMapa and enMapa:IsA("Model") then
			return enMapa
		end
	end
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d:IsA("Model") and d:GetAttribute("Uso") == "Picapedrero" and not table.find(NOMBRES_ZONA, d.Name) then
			return d
		end
	end
	return nil
end

local casaEncontrada = buscarCasa()
if not casaEncontrada then
	warn("[ColocarZonaPicapedrero] No se encontro la casa (CasaPicapedrero / CasaDelPicapedrero / ChozaPicapedrero o un Model con Uso = \"Picapedrero\") en Workspace.")
	return "Falta la casa del Picapedrero"
end
local casa = casaEncontrada :: Model

local moduloNPC = ServerStorage:FindFirstChild("ModeloPicapedrero")
local herramientas = ServerStorage:FindFirstChild("HerramientasMapa")
local moduloBanco = herramientas and herramientas:FindFirstChild("BancoCortarPiedra")
if not moduloNPC or not moduloNPC:IsA("ModuleScript") or not moduloBanco or not moduloBanco:IsA("ModuleScript") then
	warn("[ColocarZonaPicapedrero] Faltan ServerStorage.ModeloPicapedrero o HerramientasMapa.BancoCortarPiedra: reinicia argon serve y acepta el diff en Studio.")
	return "Faltan los modulos (Argon sin sincronizar)"
end

local ModeloPicapedrero = require(moduloNPC) :: any
local BancoCortarPiedra = require(moduloBanco) :: any

--------------------------------------------------------------------------------
-- Utilidades
--------------------------------------------------------------------------------

local function esColgante(p: BasePart): boolean
	local actual = p.Parent
	while actual and actual ~= Workspace do
		local soldador = actual:FindFirstChild("qPerfectionWeld")
		if soldador and soldador:IsA("LuaSourceContainer") then
			return true
		end
		actual = actual.Parent
	end
	return false
end

local function contiene(raiz: Instance, d: Instance): boolean
	return d == raiz or d:IsDescendantOf(raiz)
end

-- Piezas con colision (no vegetacion, no del propio objeto) que ocupan la caja.
local function solapes(cf: CFrame, tam: Vector3, ignorar: { Instance }): { BasePart }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignorar
	params.RespectCanCollide = true
	local lista: { BasePart } = {}
	for _, p in ipairs(Workspace:GetPartBoundsInBox(cf, tam, params)) do
		if p.Transparency < 0.95 and not ModeloPicapedrero.esVegetacion(p) then
			table.insert(lista, p)
		end
	end
	return lista
end

-- Mediana y dispersion del suelo en 9 puntos de la huella (esquinas, mitades de lado y centro).
local function nivelar(cf: CFrame, huella: Vector3, desde: number, excluir: { Instance }): (number?, number)
	local alturas: { number } = {}
	for _, fx in ipairs({ -0.5, 0, 0.5 }) do
		for _, fz in ipairs({ -0.5, 0, 0.5 }) do
			local p = cf:PointToWorldSpace(Vector3.new(huella.X * fx, 0, huella.Z * fz))
			local y = ModeloPicapedrero.sueloEn(p.X, p.Z, desde, excluir)
			if y then
				table.insert(alturas, y)
			end
		end
	end
	if #alturas == 0 then
		return nil, 0
	end
	table.sort(alturas)
	return alturas[math.ceil(#alturas / 2)], alturas[#alturas] - alturas[1]
end

local centroCasa, tamCasa = casa:GetBoundingBox()
local DESDE = centroCasa.Position.Y + tamCasa.Y / 2 + 12

-- Ajusta el CFrame de suelo de un objeto: lo aparta de la casa (y de lo ya colocado) si se solapa y lo
-- nivela. `noSuelo`: modelos ya colocados que no cuentan como suelo (sus piernas o tablero son horizontales)
-- pero si como obstaculo.
local function asentar(nombre: string, cfInicial: CFrame, huella: Vector3, noSuelo: { Instance }): CFrame
	local excluir = ModeloPicapedrero.excluidosZona(casa)
	for _, inst in ipairs(noSuelo) do
		table.insert(excluir, inst)
	end
	local cf = cfInicial
	local salida = Vector3.new(cf.Position.X - centroCasa.Position.X, 0, cf.Position.Z - centroCasa.Position.Z)
	if salida.Magnitude < 0.1 then
		salida = cf.LookVector
	end
	salida = Vector3.new(salida.X, 0, salida.Z).Unit

	local pasos = 0
	local y: number? = cf.Position.Y
	local dispersion = 0
	while true do
		y, dispersion = nivelar(cf, huella, DESDE, excluir)
		local base = y or cf.Position.Y
		cf = CFrame.new(cf.Position.X, base, cf.Position.Z) * cf.Rotation
		-- La caja empieza 0.3 studs sobre el suelo: los bordillos y losas a ras no cuentan como choque
		local caja = cf * CFrame.new(0, 0.3 + huella.Y / 2, 0)
		local choques = solapes(caja, huella, {})
		if #choques == 0 or pasos >= MAX_PASOS then
			if #choques > 0 then
				warn(string.format("[ColocarZonaPicapedrero] %s sigue tocando %s tras apartarlo %d studs", nombre, choques[1]:GetFullName(), pasos))
			end
			break
		end
		pasos += 1
		cf = cf + salida
	end
	if pasos > 0 then
		anotar(string.format("%s apartado %d studs de la casa para no solaparse", nombre, pasos))
	end
	if dispersion > DESIGUAL then
		warn(string.format("[ColocarZonaPicapedrero] Suelo desigual bajo %s (%.2f studs entre el punto mas alto y el mas bajo)", nombre, dispersion))
	end
	if y == nil then
		warn("[ColocarZonaPicapedrero] No se encontro suelo bajo " .. nombre .. ": se deja a la altura calculada")
	end
	return cf * CFrame.new(0, -HUNDIR, 0)
end

-- Unidad de vegetacion a retirar: el Model de la planta (Arbol_N, Arbusto_N...) que contiene la pieza.
-- Nunca sube a contenedores grandes (MapaMedieval, Vegetacion, Arboledas): como mucho 40 studs de lado y,
-- por encima del Model directo, solo Models cuyo propio nombre es de vegetacion.
local TAM_MAXIMO_PLANTA = 40
local function nombreVegetal(inst: Instance): boolean
	local n = string.lower(inst.Name)
	for _, patron in ipairs({ "arbol", "arbusto", "flor", "hierba", "helecho", "seto", "seta", "planta", "matorral", "junco", "pino" }) do
		if string.find(n, patron, 1, true) then
			return true
		end
	end
	return false
end

local function unidadVegetal(p: BasePart): Instance
	local unidad: Instance = p
	while true do
		local padre = unidad.Parent
		if not padre or not padre:IsA("Model") or padre == Workspace or padre.Name == "MapaMedieval" then
			break
		end
		if unidad ~= p and not nombreVegetal(padre) then
			break
		end
		local _, tam = padre:GetBoundingBox()
		if tam.X > TAM_MAXIMO_PLANTA or tam.Y > TAM_MAXIMO_PLANTA or tam.Z > TAM_MAXIMO_PLANTA then
			break
		end
		unidad = padre
	end
	return unidad
end

local function retirarVegetacion(cf: CFrame, huella: Vector3, protegidos: { Instance }): number
	local tam = huella + Vector3.new(MARGEN_VEGETACION * 2, 0.5, MARGEN_VEGETACION * 2)
	local caja = cf * CFrame.new(0, tam.Y / 2 - 0.4, 0)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = protegidos
	local carpeta = ServerStorage:FindFirstChild(CARPETA_RETIRADA)
	local retiradas = 0
	for _, p in ipairs(Workspace:GetPartBoundsInBox(caja, tam, params)) do
		if p.Parent and ModeloPicapedrero.esVegetacion(p) and not contiene(casa, p) then
			local unidad = unidadVegetal(p)
			if unidad:FindFirstChildWhichIsA("ProximityPrompt", true) or unidad:FindFirstChildWhichIsA("Humanoid", true) then
				continue -- nunca se tocan NPC ni objetos interactivos
			end
			if not carpeta then
				local nueva = Instance.new("Folder")
				nueva.Name = CARPETA_RETIRADA
				nueva.Parent = ServerStorage
				carpeta = nueva
			end
			unidad:SetAttribute("PadreOriginal", if unidad.Parent then unidad.Parent:GetFullName() else "")
			unidad.Parent = carpeta
			retiradas += 1
		end
	end
	return retiradas
end

-- Terrain Grass -> Ground bajo la zona de trabajo (las briznas decorativas solo salen sobre Grass).
local function despejarHierba(cf: CFrame, huella: Vector3)
	local minV = Vector3.new(math.huge, math.huge, math.huge)
	local maxV = -minV
	for _, sx in ipairs({ -0.5, 0.5 }) do
		for _, sz in ipairs({ -0.5, 0.5 }) do
			local p = cf:PointToWorldSpace(Vector3.new(sx * (huella.X + MARGEN_HIERBA * 2), 0, sz * (huella.Z + MARGEN_HIERBA * 2)))
			minV = minV:Min(p)
			maxV = maxV:Max(p)
		end
	end
	local region = Region3.new(Vector3.new(minV.X, cf.Position.Y - 6, minV.Z), Vector3.new(maxV.X, cf.Position.Y + 2, maxV.Z)):ExpandToGrid(4)
	Workspace.Terrain:ReplaceMaterial(region, 4, Enum.Material.Grass, Enum.Material.Ground)
end

--------------------------------------------------------------------------------
-- Ejecucion (todo dentro de una grabacion; si falla se cancela)
--------------------------------------------------------------------------------

local grabacion = ChangeHistoryService:TryBeginRecording("ColocarZonaPicapedrero", "Colocar Picapedrero y Banco de Corte")

local ok, err = pcall(function()
	-- 1. Casa anclada y protegida
	local ancladas = 0
	for _, d in ipairs(casa:GetDescendants()) do
		if d:IsA("BasePart") and not d.Anchored and not esColgante(d) then
			d.Anchored = true
			ancladas += 1
		end
	end
	if casa.Parent == Workspace and casa:GetAttribute("Indestructible") ~= true then
		casa:SetAttribute("Indestructible", true)
	end
	anotar(string.format("Casa %s: %d piezas sueltas ancladas, Indestructible = %s", casa:GetFullName(), ancladas, tostring(casa:GetAttribute("Indestructible") == true)))

	-- 2. Sin duplicados
	local borrados = 0
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d:IsA("Model") and table.find(NOMBRES_ZONA, d.Name) and d.Parent then
			d:Destroy()
			borrados += 1
		end
	end
	if borrados > 0 then
		anotar(string.format("%d copias anteriores borradas", borrados))
	end

	-- 3-5. NPC y banco asentados (el banco tiene en cuenta al NPC ya colocado)
	local cfNPC = asentar("NPC_Picapedrero", ModeloPicapedrero.punto(casa), ModeloPicapedrero.HUELLA, {})
	local npc = ModeloPicapedrero.construir(cfNPC) :: Model
	npc.Parent = Workspace

	-- El NPC ya esta en Workspace: cuenta como obstaculo para el banco, pero no como suelo
	local cfBanco = asentar("BancoCortarPiedra", BancoCortarPiedra.punto(casa), BancoCortarPiedra.HUELLA, { npc })
	local banco = BancoCortarPiedra.construir(cfBanco) :: Model
	banco.Parent = Workspace

	-- 6-7. Vegetacion y hierba
	local protegidos: { Instance } = { npc, banco, casa }
	local retiradas = retirarVegetacion(cfNPC, ModeloPicapedrero.HUELLA, protegidos)
		+ retirarVegetacion(cfBanco, BancoCortarPiedra.HUELLA, protegidos)
	despejarHierba(cfNPC, ModeloPicapedrero.HUELLA)
	despejarHierba(cfBanco, BancoCortarPiedra.HUELLA)
	if retiradas > 0 then
		anotar(string.format("%d elementos de vegetacion movidos a ServerStorage.%s", retiradas, CARPETA_RETIRADA))
	end

	local function piezas(m: Model): (number, number)
		local total, sueltas = 0, 0
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				total += 1
				if not d.Anchored then
					sueltas += 1
				end
			end
		end
		return total, sueltas
	end
	local tNPC, sNPC = piezas(npc)
	local tBanco, sBanco = piezas(banco)
	anotar(string.format(
		"NPC (%.2f, %.2f, %.2f): %d piezas (%d sin anclar), prompt=%s | Banco (%.2f, %.2f, %.2f): %d piezas (%d sin anclar), prompt=%s",
		cfNPC.Position.X, cfNPC.Position.Y, cfNPC.Position.Z, tNPC, sNPC,
		tostring(npc:FindFirstChild("HablarPicapedrero", true) ~= nil),
		cfBanco.Position.X, cfBanco.Position.Y, cfBanco.Position.Z, tBanco, sBanco,
		tostring(banco:FindFirstChild("CortarPiedra", true) ~= nil)
	))
end)

if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
end
if not ok then
	warn("[ColocarZonaPicapedrero] Error, cambios cancelados: " .. tostring(err))
	return "Error: " .. tostring(err)
end

return table.concat(resumen, "\n")
