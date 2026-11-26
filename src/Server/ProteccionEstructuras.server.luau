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

local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ATRIBUTO = "Indestructible"
local TOLERANCIA_POSICION = 1e-3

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
	if inst:IsA("Model") and inst:GetAttribute(ATRIBUTO) == true then
		proteger(inst)
	end
end

for _, hijo in ipairs(Workspace:GetChildren()) do
	revisar(hijo)
end
Workspace.ChildAdded:Connect(function(hijo)
	task.defer(revisar, hijo)
end)
