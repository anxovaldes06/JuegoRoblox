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
  3. Sitio: DEBAJO DEL TEJADILLO DE MADERA de la casa (contenedor con "Roof" y "Wood Struts" fuera de
     "Main House"; en CasaPicapedrero es "Extern Part [Optional].Wood Floor"). Busca en rejilla de 0.5 studs el
     hueco libre mas centrado para el NPC, mirando hacia fuera de la casa, con el banco justo delante (su lado
     de operario hacia el NPC); ambos dentro de los postes y sin chocar con el horno, la lena, el hacha o el
     asiento. Guarda el resultado en los marcadores invisibles CasaPicapedrero.MarcadoresPicapedrero.
     PuntoPicapedrero / PuntoCortePiedra (los usan ModeloPicapedrero.punto / BancoCortarPiedra.punto). Si hay
     marcadores puestos a mano fuera de esa carpeta se respetan; sin tejadillo se usa el offset de respaldo.
  4. Sin solapes: fuera del tejadillo, si la huella choca con piezas con colision (la casa, el otro objeto,
     vallas...) se aparta de la casa de 1 en 1 stud (hasta MAX_PASOS).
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

-- Se requiere una COPIA de cada modulo: en Edit, require cachea el ModuleScript y tras actualizar su codigo
-- (Argon o a mano) seguia construyendo con la version anterior (medido el 2026-11-29 con el banco).
local ModeloPicapedrero = require(moduloNPC:Clone()) :: any
local BancoCortarPiedra = require(moduloBanco:Clone()) :: any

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

-- Ajusta el CFrame de suelo de un objeto y lo nivela. Si `apartar` y su caja choca con piezas con colision,
-- lo aparta de la casa de 1 en 1 stud (bajo el tejadillo no se aparta: el sitio ya se eligio libre).
-- `noSuelo`: modelos ya colocados que no cuentan como suelo (sus piernas o tablero son horizontales) pero si
-- como obstaculo. `centroCaja`: centro de la caja de choque en ejes locales (el banco no esta centrado).
local function asentar(nombre: string, cfInicial: CFrame, huella: Vector3, noSuelo: { Instance }, centroCaja: Vector3?, apartar: boolean?): CFrame
	local excluir = ModeloPicapedrero.excluidosZona(casa)
	for _, inst in ipairs(noSuelo) do
		table.insert(excluir, inst)
	end
	local desplazamiento = centroCaja or Vector3.zero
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
		local caja = cf * CFrame.new(desplazamiento + Vector3.new(0, 0.3 + huella.Y / 2, 0))
		local choques = solapes(caja, huella, {})
		if #choques == 0 or pasos >= MAX_PASOS or apartar == false then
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

--------------------------------------------------------------------------------
-- Tejadillo de madera (porche): el NPC y el banco van DEBAJO
--------------------------------------------------------------------------------

local CARPETA_MARCADORES = "MarcadoresPicapedrero"
-- Studs entre el frente de la huella del NPC y el borde del banco de su lado. Medido en Studio: con 0.6 la
-- mano derecha y el martillo (llegan ~2.3 studs por delante del centro del NPC, a la altura del tablero) se
-- metian en el tablero y en el bloque de piedra; con 1.7 quedan justo antes del borde.
local SEPARACION_BANCO = 1.7
local MARGEN_TEJADILLO = 0.9 -- studs desde los postes hacia dentro

-- Caja en ejes del mundo de las piezas de un contenedor.
local function cajaMundo(raiz: Instance): (Vector3, Vector3)
	local minV = Vector3.new(math.huge, math.huge, math.huge)
	local maxV = -minV
	for _, d in ipairs(raiz:GetDescendants()) do
		if d:IsA("BasePart") then
			local s = d.Size / 2
			for _, sx in ipairs({ -1, 1 }) do
				for _, sy in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						local p = d.CFrame:PointToWorldSpace(Vector3.new(s.X * sx, s.Y * sy, s.Z * sz))
						minV = minV:Min(p)
						maxV = maxV:Max(p)
					end
				end
			end
		end
	end
	return minV, maxV
end

-- El tejadillo es un contenedor de la casa con hijos "Roof" y "Wood Struts" fuera de "Main House" (el
-- cuerpo de la casa tiene los mismos nombres); si hay varios, el de techo mas bajo.
local function buscarTejadillo(): Instance?
	local mejor: Instance? = nil
	local techoMejor = math.huge
	for _, d in ipairs(casa:GetDescendants()) do
		if (d:IsA("Model") or d:IsA("Folder")) and d.Name ~= "Main House" and not d:FindFirstAncestor("Main House")
			and d:FindFirstChild("Roof") and d:FindFirstChild("Wood Struts") then
			local _, maxV = cajaMundo(d)
			if maxV.Y < techoMejor then
				mejor, techoMejor = d, maxV.Y
			end
		end
	end
	return mejor
end

-- Esquinas en planta (XZ) de una caja orientada.
local function esquinas(cf: CFrame, centro: Vector3, tam: Vector3): { Vector3 }
	local lista = {}
	for _, sx in ipairs({ -0.5, 0.5 }) do
		for _, sz in ipairs({ -0.5, 0.5 }) do
			table.insert(lista, cf:PointToWorldSpace(centro + Vector3.new(tam.X * sx, 0, tam.Z * sz)))
		end
	end
	return lista
end

-- Busca bajo el tejadillo el hueco libre para el NPC (mirando hacia fuera de la casa) con el banco delante de
-- el (su lado de operario hacia el NPC). Recorre una rejilla de 0.5 studs y se queda con la posicion valida
-- mas centrada: las dos cajas dentro del tejadillo y sin chocar con postes, horno, lena, asientos...
local function planTejadillo(tejadillo: Instance): (CFrame?, CFrame?, string)
	local minV, maxV = cajaMundo(tejadillo)
	local centroTej = (minV + maxV) / 2
	local cuerpo = casa:FindFirstChild("Main House")
	local centroCuerpo = if cuerpo and cuerpo:IsA("Model") then cuerpo:GetBoundingBox().Position else centroCasa.Position
	local d = Vector3.new(centroTej.X - centroCuerpo.X, 0, centroTej.Z - centroCuerpo.Z)
	local salida = if math.abs(d.X) > math.abs(d.Z) then Vector3.new(math.sign(d.X), 0, 0) else Vector3.new(0, 0, if d.Z < 0 then -1 else 1)
	local lateral = Vector3.new(-salida.Z, 0, salida.X)
	local giroNPC = CFrame.lookAt(Vector3.zero, salida)
	local giroBanco = CFrame.lookAt(Vector3.zero, -salida) -- el -Z del banco (operario) mira al NPC

	local hNPC: Vector3 = ModeloPicapedrero.HUELLA
	local hBanco: Vector3 = BancoCortarPiedra.CAJA_TAM
	local cBanco: Vector3 = BancoCortarPiedra.CAJA_CENTRO
	local distancia = hNPC.Z / 2 + SEPARACION_BANCO + BancoCortarPiedra.FONDO_OPERARIO
	local lo = Vector3.new(minV.X + MARGEN_TEJADILLO, 0, minV.Z + MARGEN_TEJADILLO)
	local hi = Vector3.new(maxV.X - MARGEN_TEJADILLO, 0, maxV.Z - MARGEN_TEJADILLO)
	local function dentro(lista: { Vector3 }): boolean
		for _, p in ipairs(lista) do
			if p.X < lo.X or p.X > hi.X or p.Z < lo.Z or p.Z > hi.Z then
				return false
			end
		end
		return true
	end
	local excluir = ModeloPicapedrero.excluidosZona(casa)

	local mejorNPC: CFrame? = nil
	local mejorBanco: CFrame? = nil
	local mejorPuntos = math.huge
	local probados = 0
	for x = lo.X, hi.X, 0.5 do
		for z = lo.Z, hi.Z, 0.5 do
			local cfN = CFrame.new(x, 0, z) * giroNPC
			local posB = Vector3.new(x, 0, z) + salida * distancia
			local cfB = CFrame.new(posB) * giroBanco
			if dentro(esquinas(cfN, Vector3.zero, hNPC)) and dentro(esquinas(cfB, cBanco, hBanco)) then
				probados += 1
				-- El par (NPC + banco) lo mas centrado posible bajo el tejadillo
				local medio = (Vector3.new(x, 0, z) + posB) / 2 - Vector3.new(centroTej.X, 0, centroTej.Z)
				local puntos = math.abs(medio:Dot(lateral)) + 0.5 * math.abs(medio:Dot(salida))
				if puntos < mejorPuntos then
					local yN = ModeloPicapedrero.sueloEn(x, z, maxV.Y - 0.5, excluir) or 0
					local yB = ModeloPicapedrero.sueloEn(posB.X, posB.Z, maxV.Y - 0.5, excluir) or yN
					local cajaN = CFrame.new(x, yN, z) * giroNPC * CFrame.new(0, 0.3 + hNPC.Y / 2, 0)
					local cajaB = CFrame.new(posB.X, yB, posB.Z) * giroBanco * CFrame.new(cBanco + Vector3.new(0, 0.3 + hBanco.Y / 2, 0))
					if #solapes(cajaN, hNPC, {}) == 0 and #solapes(cajaB, hBanco, {}) == 0 then
						mejorPuntos = puntos
						mejorNPC = CFrame.new(x, yN, z) * giroNPC
						mejorBanco = CFrame.new(posB.X, yB, posB.Z) * giroBanco
					end
				end
			end
		end
	end
	local info = string.format("tejadillo %s (%.1f..%.1f, %.1f..%.1f, techo y=%.1f), salida (%d, %d), %d posiciones dentro",
		tejadillo:GetFullName(), minV.X, maxV.X, minV.Z, maxV.Z, maxV.Y, salida.X, salida.Z, probados)
	return mejorNPC, mejorBanco, info
end

-- Marcadores invisibles en la casa (los usan ModeloPicapedrero.punto / BancoCortarPiedra.punto, tambien en
-- runtime si faltara el NPC). Se rehacen en cada ejecucion; no tocan marcadores puestos a mano.
local function marcador(carpeta: Folder, nombre: string, cf: CFrame)
	local p = carpeta:FindFirstChild(nombre)
	local parte: Part
	if p and p:IsA("Part") then
		parte = p
	else
		parte = Instance.new("Part")
		parte.Name = nombre
		parte.Parent = carpeta
	end
	parte.Size = Vector3.new(1, 0.2, 1)
	parte.CFrame = cf * CFrame.new(0, 0.1, 0)
	parte.Transparency = 1
	parte.Anchored = true
	parte.CanCollide = false
	parte.CanQuery = false
	parte.CanTouch = false
	parte.Locked = true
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

	-- 3. Sitio bajo el tejadillo de madera (si la casa lo tiene y no hay marcadores puestos a mano)
	local propia = casa:FindFirstChild(CARPETA_MARCADORES)
	local manual = false
	for _, nombre in ipairs({ "PuntoPicapedrero", "PuntoCortePiedra" }) do
		local m = casa:FindFirstChild(nombre, true)
		if m and not (propia and m:IsDescendantOf(propia)) then
			manual = true
		end
	end
	local bajoTejadillo = false
	local tejadillo = buscarTejadillo()
	if manual then
		anotar("Se usan los marcadores PuntoPicapedrero / PuntoCortePiedra puestos a mano")
	elseif tejadillo then
		local cfN, cfB, info = planTejadillo(tejadillo)
		anotar(info)
		if cfN and cfB then
			local carpeta = propia
			if not carpeta or not carpeta:IsA("Folder") then
				local nueva = Instance.new("Folder")
				nueva.Name = CARPETA_MARCADORES
				nueva.Parent = casa
				carpeta = nueva
			end
			marcador(carpeta :: Folder, "PuntoPicapedrero", cfN)
			marcador(carpeta :: Folder, "PuntoCortePiedra", cfB)
			bajoTejadillo = true
		else
			warn("[ColocarZonaPicapedrero] No cabe el NPC con el banco bajo el tejadillo sin chocar: se usa el sitio de respaldo")
		end
	end

	-- 4-5. NPC y banco asentados (el banco tiene en cuenta al NPC ya colocado). Bajo el tejadillo el sitio
	-- ya es libre: solo se nivelan, no se apartan (apartarlos los sacaria de debajo del techo).
	local apartar = not bajoTejadillo
	local cfNPC = asentar("NPC_Picapedrero", ModeloPicapedrero.punto(casa), ModeloPicapedrero.HUELLA, {}, nil, apartar)
	local npc = ModeloPicapedrero.construir(cfNPC) :: Model
	npc.Parent = Workspace

	-- El NPC ya esta en Workspace: cuenta como obstaculo para el banco, pero no como suelo
	local cfBanco = asentar("BancoCortarPiedra", BancoCortarPiedra.punto(casa), BancoCortarPiedra.CAJA_TAM, { npc }, BancoCortarPiedra.CAJA_CENTRO, apartar)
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
