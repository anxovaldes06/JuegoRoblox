--!strict
-- AnimacionEnemigos: controlador de cliente que anima de forma procedural a todos los
-- enemigos marcados por IAEnemigos (tag EnemigoIA). Cada cliente anima localmente los
-- Motor6D, asi todos los jugadores ven el mismo movimiento sin gastar red.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local ConfigEnemigos = require(ReplicatedStorage:WaitForChild("ConfigEnemigos"))
local AnimadorEnemigos = require(ReplicatedStorage:WaitForChild("AnimadorEnemigos"))

local _player = Players.LocalPlayer

local activos: { [Model]: AnimadorEnemigos.Estado } = {}
local pausados: { [Model]: boolean } = {}
local pendientes: { [Model]: boolean } = {}

local function registrar(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	local modelo = inst :: Model
	if activos[modelo] or pendientes[modelo] then
		return
	end
	pendientes[modelo] = true
	-- (2026-12-23) Los que reaparecen no se ven hasta que empieza su animacion (los duendes: VisibilidadDuendes)
	local ocultas: { BasePart } = {}
	if modelo:GetAttribute("Reaparecido") == true and modelo:GetAttribute("EsDuendeEsporaMision") ~= true then
		for _, d in ipairs(modelo:GetDescendants()) do
			if d:IsA("BasePart") and d.LocalTransparencyModifier == 0 then
				d.LocalTransparencyModifier = 1
				table.insert(ocultas, d)
			end
		end
	end
	task.spawn(function()
		-- Con StreamingEnabled las piezas pueden llegar un poco despues
		local limite = os.clock() + 10
		while modelo.Parent and os.clock() < limite do
			local tipo = modelo:GetAttribute("TipoEnemigo")
			if type(tipo) ~= "string" then
				tipo = ConfigEnemigos.tipoDeModelo(modelo)
			end
			if type(tipo) == "string" then
				local estado = AnimadorEnemigos.crear(modelo, tipo)
				if estado then
					for _, d in ipairs(ocultas) do
						d.LocalTransparencyModifier = 0
					end
					table.clear(ocultas)
					AnimadorEnemigos.actualizar(estado, 1 / 60)
					activos[modelo] = estado
					break
				end
			end
			task.wait(0.05)
		end
		for _, d in ipairs(ocultas) do
			d.LocalTransparencyModifier = 0
		end
		pendientes[modelo] = nil
	end)
end

local function quitar(inst: Instance)
	if inst:IsA("Model") then
		activos[inst :: Model] = nil
		pausados[inst :: Model] = nil
	end
end

CollectionService:GetInstanceAddedSignal(ConfigEnemigos.ETIQUETA):Connect(registrar)
CollectionService:GetInstanceRemovedSignal(ConfigEnemigos.ETIQUETA):Connect(quitar)
for _, inst in ipairs(CollectionService:GetTagged(ConfigEnemigos.ETIQUETA)) do
	registrar(inst)
end

local DISTANCIA = ConfigEnemigos.DISTANCIA_ANIMACION

RunService.RenderStepped:Connect(function(dt: number)
	local camara = Workspace.CurrentCamera
	local posCamara = if camara then camara.CFrame.Position else Vector3.zero
	for modelo, estado in pairs(activos) do
		if not modelo.Parent or not estado.raiz.Parent then
			activos[modelo] = nil
			pausados[modelo] = nil
		elseif (estado.raiz.Position - posCamara).Magnitude > DISTANCIA then
			if not pausados[modelo] then
				pausados[modelo] = true
				AnimadorEnemigos.restaurar(estado)
			end
		else
			pausados[modelo] = nil
			AnimadorEnemigos.actualizar(estado, math.min(dt, 0.1))
		end
	end
end)