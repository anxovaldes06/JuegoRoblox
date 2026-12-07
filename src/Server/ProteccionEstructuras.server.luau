--!strict
-- ProteccionEstructuras: hace indestructibles e inamovibles en tiempo de juego las estructuras de
-- Workspace con el atributo Indestructible = true (lo pone HerramientasMapa.IntegrarEstructuras:
-- Choza del Minero, Choza Grande y las 4 casas medievales).
--
-- Las piezas ancladas no las mueve la fisica ni las explosiones (Explosion solo rompe uniones y empuja
-- piezas sueltas), asi que lo unico que puede desmontar una estructura es un script. Aqui se cubre:
--   * Anchored = false            -> se vuelve a anclar al instante.
--   * CFrame cambiado por codigo   -> la pieza vuelve a su sitio.
--   * Pieza destruida/reparentada -> la estructura completa se restaura desde una copia tomada al
--                                    arrancar el servidor (ServerStorage.RespaldoEstructuras).
--   * Estructura sacada de Workspace -> igual, se restaura.
-- Solo se protegen las piezas que estan ancladas al arrancar: los farolillos colgantes de las casas
-- (cuerda + qPerfectionWeld) siguen moviendose libremente.
--
-- Respaldo por NOMBRE (ESTRUCTURAS_FIJAS): si una estructura se reimporta desde Blender/Asset Manager,
-- pierde el atributo y llega con todas sus piezas sin anclar (le paso a la Choza del Minero el
-- 2026-11-27: en Play se desmoronaba y caia bajo el mapa). Las estructuras de la lista se anclan y se
-- marcan Indestructible al arrancar aunque nadie haya ejecutado IntegrarEstructuras.

local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ATRIBUTO = "Indestructible"
local TOLERANCIA_POSICION = 1e-3
-- true = blindaje total (todas las piezas ancladas, sin uniones); false = respeta los farolillos colgantes.
local ESTRUCTURAS_FIJAS: { [string]: boolean } = {
	CasaMinero = true,
	ChozaGrande = false,
	MedievalHouse_1 = false,
	MedievalHouse_2 = false,
	MedievalHouse_3 = false,
	MedievalHouse_4 = false,
	CasaPicapedrero = false, -- 2026-11-29: casa del Picapedrero (si existe; ColocarZonaPicapedrero la ancla en Edit)
	-- 2026-12-06: almacen importado (41 mallas que llegaron TODAS sin anclar: en Play se desmontaba). Blindaje total:
	-- no tiene farolillos colgantes. MejorarAlmacen lo deja anclado e Indestructible en Edit.
	AlmacenMedieval_Roblox = true,
	-- 2026-12-07: carros con paja, faroles y veletas del Asset Pack (HerramientasMapa.IntegrarAssetPackMedieval).
	AssetPackIntegrado = true,
}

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

-- Ancla una estructura conocida que ha llegado sin preparar (reimportada) y la marca Indestructible.
local function prepararFija(modelo: Model, blindar: boolean)
	local ancladas = 0
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			if not d.Anchored and (blindar or not esColgante(d)) then
				d.AssemblyLinearVelocity = Vector3.zero
				d.AssemblyAngularVelocity = Vector3.zero
				d.Anchored = true
				ancladas += 1
			end
		elseif blindar and (d:IsA("JointInstance") or d:IsA("WeldConstraint")) then
			d:Destroy()
		end
	end
	if modelo:GetAttribute(ATRIBUTO) ~= true then
		modelo:SetAttribute(ATRIBUTO, true)
		warn(
			string.format(
				"[ProteccionEstructuras] %s llego sin preparar (%d piezas sin anclar): anclada y protegida. Ejecuta IntegrarEstructuras en Edit para dejarla fija en el place.",
				modelo.Name,
				ancladas
			)
		)
	end
end

local respaldos = ServerStorage:FindFirstChild("RespaldoEstructuras")
if not respaldos then
	respaldos = Instance.new("Folder")
	respaldos.Name = "RespaldoEstructuras"
	respaldos.Parent = ServerStorage
end
local carpetaRespaldos = respaldos :: Folder

type Vigilancia = {
	modelo: Model,
	respaldo: Model,
	conexiones: { RBXScriptConnection },
	restaurando: boolean,
}

local vigiladas: { [Model]: Vigilancia } = {}
local proteger: (modelo: Model, respaldo: Model?) -> ()

local function desconectar(v: Vigilancia)
	for _, c in ipairs(v.conexiones) do
		c:Disconnect()
	end
	table.clear(v.conexiones)
	vigiladas[v.modelo] = nil
end

-- Sustituye la estructura danada por una copia intacta del respaldo.
local function restaurar(v: Vigilancia, motivo: string)
	if v.restaurando then
		return
	end
	v.restaurando = true
	task.defer(function()
		desconectar(v)
		local nueva = v.respaldo:Clone()
		if v.modelo.Parent then
			pcall(function()
				v.modelo:Destroy()
			end)
		end
		nueva.Parent = Workspace
		warn(string.format("[ProteccionEstructuras] %s restaurada (%s)", nueva.Name, motivo))
		proteger(nueva, v.respaldo)
	end)
end

local function vigilarPieza(v: Vigilancia, parte: BasePart)
	local cframe = parte.CFrame
	table.insert(
		v.conexiones,
		parte:GetPropertyChangedSignal("Anchored"):Connect(function()
			if not parte.Anchored then
				parte.Anchored = true
				parte.AssemblyLinearVelocity = Vector3.zero
				parte.AssemblyAngularVelocity = Vector3.zero
				parte.CFrame = cframe
			end
		end)
	)
	table.insert(
		v.conexiones,
		parte:GetPropertyChangedSignal("CFrame"):Connect(function()
			local actual = parte.CFrame
			if
				(actual.Position - cframe.Position).Magnitude > TOLERANCIA_POSICION
				or not actual.Rotation:FuzzyEq(cframe.Rotation, TOLERANCIA_POSICION)
			then
				parte.CFrame = cframe
			end
		end)
	)
end

proteger = function(modelo: Model, respaldoPrevio: Model?)
	if vigiladas[modelo] then
		return
	end
	local respaldo = respaldoPrevio
	if not respaldo then
		modelo.Archivable = true
		local copia = modelo:Clone()
		copia.Parent = carpetaRespaldos
		respaldo = copia
	end
	local v: Vigilancia = {
		modelo = modelo,
		respaldo = respaldo :: Model,
		conexiones = {},
		restaurando = false,
	}
	vigiladas[modelo] = v

	local rigidas: { [BasePart]: boolean } = {}
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") and d.Anchored then
			rigidas[d] = true
			vigilarPieza(v, d)
		end
	end

	table.insert(
		v.conexiones,
		modelo.DescendantRemoving:Connect(function(d)
			if d:IsA("BasePart") and rigidas[d] then
				restaurar(v, "pieza eliminada: " .. d.Name)
			end
		end)
	)
	table.insert(
		v.conexiones,
		modelo.AncestryChanged:Connect(function()
			if modelo.Parent ~= Workspace then
				restaurar(v, "sacada de Workspace")
			end
		end)
	)
end

local function revisar(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	local blindar = ESTRUCTURAS_FIJAS[inst.Name]
	if blindar ~= nil then
		prepararFija(inst, blindar)
	end
	if inst:GetAttribute(ATRIBUTO) == true then
		proteger(inst)
	end
end

for _, hijo in ipairs(Workspace:GetChildren()) do
	revisar(hijo)
end
Workspace.ChildAdded:Connect(function(hijo)
	task.defer(revisar, hijo)
end)
