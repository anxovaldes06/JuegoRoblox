--!strict
--[[
IntegrarEstructuras: integra en el mapa las 6 estructuras nuevas de Workspace (ejecutar en modo Edit).
  MedievalHouse_1..4 (casas medievales), CasaMinero (Choza del Minero) y ChozaGrande.

USO: pega este archivo en la Command Bar y pulsa Enter, o ejecuta:
  loadstring(game.ServerStorage.HerramientasMapa.IntegrarEstructuras.Source)()
Se puede deshacer con Ctrl+Z. Repetirlo no hace nada nuevo (cada paso mide antes de cambiar).

QUE HACE (medido en Studio el 2026-11-26)
  1. Anclaje y blindaje.
     - CasaMinero (18 MeshPart) y ChozaGrande (1 MeshPart) estaban SIN ANCLAR: al dar Play se caian o
       las empujaba el jugador. Se anclan todas sus piezas.
     - En las 4 casas solo estaban sueltas las piezas de los farolillos colgantes (cuerda +
       qPerfectionWeld, que las suelda en Play): se respetan; todo lo demas queda anclado.
     - CasaMinero se blinda: todas las piezas ancladas, CanCollide = true (salvo el cristal del farol,
       puramente decorativo), colision PreciseConvexDecomposition (la colision por defecto dejaba
       "paredes invisibles" en los rieles, la vagoneta y las rocas de la entrada), Locked = true para no
       arrastrarla por error en Studio y sin uniones (Weld/WeldConstraint/Motor6D) que se puedan romper.
     - Las 6 reciben el atributo Indestructible = true: ServerScriptService.ProteccionEstructuras las
       vigila en Play (re-ancla, devuelve cada pieza a su sitio y restaura la estructura desde una copia si
       algun script borra una pieza).
     - Puerta de la Choza del Minero: la malla "Yeso" es un volumen macizo y la hoja de la puerta esta
       tallada en la malla "Madera" (losa de 2 studs). No hay interior: la puerta es decorativa. Se
       comprueba que el acceso hasta la puerta este libre (el umbral de rocas mide ~1 stud).
  2. Asentamiento. La base real de cada estructura se mide con 48 rayos horizontales hacia su centro a
     alturas crecientes: la base es la primera altura a la que >= FRACCION_BASE de los rayos tocan el
     modelo (asi no cuentan escalones ni rocas sueltas). La losa de la parcela se retira ANTES (paso 4),
     asi que la referencia es siempre el terreno: la base queda HUNDIR studs por debajo de el.
     Antes: casa 1 +0.4, casa 2 +1.3, casa 3 +0.15, casa 4 +1.1, choza del minero +0.4, choza grande +1.2.
  3. Terreno. Se muestrea el Terrain bajo cada planta (rejilla de 4 studs). Si hay huecos (terreno mas
     bajo que la base) se rellenan con Grass hasta la base; si sobresale por encima solo se avisa.
     Hoy el terreno es plano (+-0.02) y este paso no cambia nada.
  4. Parcelas. Ninguna parcela lleva cartel propio: se eliminan de TODAS las parcelas (tambien de las
     ya construidas) los carteles de parcela (CartelParcela, LetreroParcela y el PosteCartel de la
     propia parcela) y se retira la base sobrante (Suelo, bordillos y mojones) de la parcela que ocupa
     cada estructura. Asi la casa queda integrada en la calle, sin losa propia ni bordillos que
     estorben en el acceso; el terreno queda a la vista, al nivel de la hierba de alrededor. La
     parcela conserva Numero, Uso, Marco y Tamano como atributos. Nunca se toca lo blindado
     (Indestructible), NPC, Humanoid, ProximityPrompt, farolas ni el tablon de la plaza. La parcela
     queda con Libre = false, Integrada = true y Estructura = <nombre>.
  5. Resto de parcelas ya ocupadas (por ejemplo la del Alquimista) se integran igual al final.
]]

-------------------------------------------------------------------------------
type Ajuste = {
	nombre: string,
	blindar: boolean, -- anclar TODO, colision precisa, Locked, quitar uniones (Choza del Minero)
}
local ESTRUCTURAS: { Ajuste } = {
	{ nombre = "MedievalHouse_1", blindar = false },
	{ nombre = "MedievalHouse_2", blindar = false },
	{ nombre = "MedievalHouse_3", blindar = false },
	{ nombre = "MedievalHouse_4", blindar = false },
	{ nombre = "CasaMinero", blindar = true },
	{ nombre = "ChozaGrande", blindar = false },
}
local DECORACION_SIN_COLISION = { LuzFaroles = true } -- piezas puramente decorativas (CasaMinero)
local FRACCION_BASE = 0.7 -- fraccion de rayos que deben tocar el modelo para considerar que es su base
local HUNDIR = 0.2 -- studs que la base queda por debajo del suelo (sin rendijas, la hierba no asoma)
local TOLERANCIA_ASENTAR = 0.05 -- no se mueve si ya esta a menos de esto
local TOLERANCIA_TERRENO = 0.5 -- huecos de terreno mas profundos que esto se rellenan
-------------------------------------------------------------------------------

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")
local terreno = Workspace.Terrain

-- Limpieza/integracion de parcelas compartida con las demas herramientas de mapa.
local ParcelasUtil = require(ServerStorage:WaitForChild("HerramientasMapa"):WaitForChild("ParcelasUtil"))

local grabacion = ChangeHistoryService:TryBeginRecording("IntegrarEstructuras")

-- Caja envolvente en ejes del MUNDO (GetBoundingBox usa la orientacion del pivote del modelo).
local function cajaMundo(modelo: Instance): (Vector3, Vector3)
	local minV = Vector3.new(math.huge, math.huge, math.huge)
	local maxV = -minV
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			local cf, s = d.CFrame, d.Size / 2
			for _, sx in ipairs({ -1, 1 }) do
				for _, sy in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						local p = cf:PointToWorldSpace(Vector3.new(s.X * sx, s.Y * sy, s.Z * sz))
						minV = minV:Min(p)
						maxV = maxV:Max(p)
					end
				end
			end
		end
	end
	return minV, maxV
end

-- Piezas de farolillos colgantes: las suelda qPerfectionWeld en Play y cuelgan de una cuerda.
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

-------------------------------------------------------------------------------
-- 1. Anclaje y blindaje
-------------------------------------------------------------------------------
local function anclarYBlindar(modelo: Model, ajuste: Ajuste): string
	local ancladas, uniones, colisiones, precisas = 0, 0, 0, 0
	local mayor: BasePart? = nil
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			if ajuste.blindar or not esColgante(d) then
				if not d.Anchored then
					d.Anchored = true
					ancladas += 1
				end
			end
			if ajuste.blindar then
				local quiere = not DECORACION_SIN_COLISION[d.Name]
				if d.CanCollide ~= quiere then
					d.CanCollide = quiere
					colisiones += 1
				end
				d.Locked = true
				if d:IsA("MeshPart") and d.CollisionFidelity ~= Enum.CollisionFidelity.PreciseConvexDecomposition then
					d.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
					precisas += 1
				end
			end
			local s = d.Size
			if not mayor or s.X * s.Z > mayor.Size.X * mayor.Size.Z then
				mayor = d
			end
		elseif ajuste.blindar and (d:IsA("JointInstance") or d:IsA("WeldConstraint")) then
			d:Destroy() -- con todo anclado no hacen falta y no deben poder "desarmar" nada
			uniones += 1
		end
	end
	if not modelo.PrimaryPart and mayor then
		modelo.PrimaryPart = mayor
	end
	modelo:SetAttribute("Indestructible", true)
	return string.format("ancladas +%d, uniones quitadas %d, colision cambiada %d, precisas %d", ancladas, uniones, colisiones, precisas)
end

-------------------------------------------------------------------------------
-- 2. Suelo de referencia y asentamiento
-------------------------------------------------------------------------------
local soloTerreno = RaycastParams.new()
soloTerreno.FilterType = Enum.RaycastFilterType.Include
soloTerreno.FilterDescendantsInstances = { terreno }

local function alturaTerreno(x: number, z: number): number?
	local r = Workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -800, 0), soloTerreno)
	return if r then r.Position.Y else nil
end

-- Altura (sobre `ref`) a la que empieza la base solida del modelo.
local function medirBase(modelo: Model, ref: number): number?
	local minV, maxV = cajaMundo(modelo)
	local centro = (minV + maxV) / 2
	local radio = (Vector3.new(maxV.X - minV.X, 0, maxV.Z - minV.Z)).Magnitude / 2 + 2
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { modelo }
	local DIRECCIONES = 48
	local h = -1.5
	while h <= 4 do
		local y = ref + h
		local toques = 0
		for k = 0, DIRECCIONES - 1 do
			local a = k / DIRECCIONES * math.pi * 2
			local origen = Vector3.new(centro.X + math.cos(a) * radio, y, centro.Z + math.sin(a) * radio)
			if Workspace:Raycast(origen, Vector3.new(centro.X, y, centro.Z) - origen, params) then
				toques += 1
			end
		end
		if toques / DIRECCIONES >= FRACCION_BASE then
			return h
		end
		h += 0.05
	end
	return nil
end

local function asentar(modelo: Model): (string, number)
	-- La losa de la parcela ya se retiro antes de asentar (ParcelasUtil.integrar): la referencia es
	-- siempre el terreno, que es donde queda apoyada la casa. Asi el resultado no cambia si se repite.
	local minV, maxV = cajaMundo(modelo)
	local ref = -math.huge
	for i = 0, 4 do
		for j = 0, 4 do
			local x = minV.X + (maxV.X - minV.X) * (0.1 + 0.2 * i)
			local z = minV.Z + (maxV.Z - minV.Z) * (0.1 + 0.2 * j)
			local t = alturaTerreno(x, z)
			if t then
				ref = math.max(ref, t)
			end
		end
	end
	if ref == -math.huge then
		ref = 0
	end
	local base = medirBase(modelo, ref)
	if not base then
		return "no se encontro la base (sin cambios)", ref
	end
	-- DesfaseAsentamiento: ajuste fino propio de la estructura (p. ej. la Choza del Minero se sube 0.30
	-- para que las traviesas de su via apoyen en la losa; lo pone PulirChozaMinero).
	local desfase = modelo:GetAttribute("DesfaseAsentamiento")
	local mover = -(base + HUNDIR) + (if type(desfase) == "number" then desfase else 0)
	if math.abs(mover) < TOLERANCIA_ASENTAR then
		return string.format("ya asentada (base %.2f sobre y=%.2f)", base, ref), ref
	end
	modelo:PivotTo(modelo:GetPivot() + Vector3.new(0, mover, 0))
	local despues = medirBase(modelo, ref)
	return string.format(
		"base %.2f -> %.2f sobre y=%.2f (%s %.2f studs)",
		base,
		despues or 0 / 0,
		ref,
		if mover < 0 then "bajada" else "subida",
		math.abs(mover)
	),
		ref
end

-------------------------------------------------------------------------------
-- 3. Terreno bajo la planta: rellenar huecos con hierba
-------------------------------------------------------------------------------
local function nivelarTerreno(modelo: Model, ref: number): string
	local minV, maxV = cajaMundo(modelo)
	local base = ref - HUNDIR
	local rellenos, altos, muestras = 0, 0, 0
	local tmin, tmax = math.huge, -math.huge
	local x = minV.X + 2
	while x <= maxV.X - 2 do
		local z = minV.Z + 2
		while z <= maxV.Z - 2 do
			local t = alturaTerreno(x, z)
			if t then
				muestras += 1
				tmin = math.min(tmin, t)
				tmax = math.max(tmax, t)
				if t < base - TOLERANCIA_TERRENO then
					-- Bloque de hierba desde 8 studs por debajo del hueco hasta la base de la estructura
					local fondo = t - 8
					terreno:FillBlock(
						CFrame.new(x, (fondo + base) / 2, z),
						Vector3.new(4, base - fondo, 4),
						Enum.Material.Grass
					)
					rellenos += 1
				elseif t > ref + 1 then
					altos += 1
				end
			end
			z += 4
		end
		x += 4
	end
	local texto = string.format("terreno %.2f..%.2f en %d muestras; %d huecos rellenados con Grass", tmin, tmax, muestras, rellenos)
	if altos > 0 then
		texto ..= string.format("; AVISO: %d muestras con terreno > 1 stud por encima del suelo", altos)
	end
	return texto
end

-------------------------------------------------------------------------------
-- 4. Parcelas: carteles fuera y base sobrante retirada bajo el edificio
-------------------------------------------------------------------------------
-- (ParcelasUtil.quitarCarteles se ejecuta una vez para TODAS las parcelas, tambien las ya construidas;
--  ParcelasUtil.integrar se aplica a la parcela que ocupa cada estructura, antes de asentarla.)

-------------------------------------------------------------------------------
-- Secuencia
-------------------------------------------------------------------------------
local resumen: { string } = {}

local carteles = ParcelasUtil.quitarCarteles()
table.insert(
	resumen,
	string.format(
		"[IntegrarEstructuras] carteles de parcela retirados (%d)%s",
		#carteles,
		if #carteles > 0 then ": " .. table.concat(carteles, ", ") else ""
	)
)

for _, ajuste in ipairs(ESTRUCTURAS) do
	local modelo = Workspace:FindFirstChild(ajuste.nombre)
	if not modelo or not modelo:IsA("Model") then
		warn("[IntegrarEstructuras] No existe Workspace." .. ajuste.nombre)
		continue
	end
	local m = modelo :: Model
	local parcela = ParcelasUtil.parcelaDe(m)
	-- Primero se retira la losa de la parcela: asi el asentamiento mide contra el terreno real.
	local integracion = if parcela then ParcelasUtil.integrar(parcela) else nil
	local t1 = anclarYBlindar(m, ajuste)
	local t2, ref = asentar(m)
	local t3 = nivelarTerreno(m, ref)
	if parcela then
		parcela:SetAttribute("Estructura", ajuste.nombre)
	end
	table.insert(
		resumen,
		string.format(
			"[IntegrarEstructuras] %s%s\n   anclaje: %s\n   asentamiento: %s\n   %s\n   parcela: %s",
			ajuste.nombre,
			if parcela then " (" .. parcela.Name .. ")" else "",
			t1,
			t2,
			t3,
			if integracion
				then string.format("base retirada %d, carteles %d", integracion.baseRetirada, integracion.cartelesRetirados)
				else "sin parcela asociada (no se toca ninguna base)"
		)
	)
end

-- Resto de parcelas ocupadas por otros flujos (p. ej. la Casa del Alquimista).
local resto = ParcelasUtil.limpiarTodo()
if #resto.integradas > 0 then
	local nombres: { string } = {}
	for _, informe in ipairs(resto.integradas) do
		table.insert(nombres, informe.parcela)
	end
	table.insert(resumen, string.format("[IntegrarEstructuras] otras parcelas integradas (%d): %s", #nombres, table.concat(nombres, ", ")))
end

if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, Enum.FinishRecordingOperation.Commit)
end
for _, linea in ipairs(resumen) do
	print(linea)
end
return table.concat(resumen, "\n")
