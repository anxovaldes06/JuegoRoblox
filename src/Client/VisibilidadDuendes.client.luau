--!strict
-- VisibilidadDuendes (StarterPlayerScripts, 2026-12-22): oculta en ESTE cliente los Duendes de Esporas que el jugador no
-- debe ver (mision sin aceptar, duende ya derrotado...). El duende es una instancia compartida del servidor: otro jugador
-- puede estar luchando con el. La regla es MisionMinero.visiblePara, la misma que aplica el servidor al dano.
-- Oculto = sin dibujo, sin colision con el personaje local y sin interceptar el raton (mouse.Target).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MisionMinero = require(ReplicatedStorage:WaitForChild("MisionMinero"))

local jugador = Players.LocalPlayer

type Guardado = { colision: boolean?, consulta: boolean?, activo: boolean? }
type Duende = { oculto: boolean, guardado: { [Instance]: Guardado }, conexion: RBXScriptConnection }
local duendes: { [Model]: Duende } = {}

local function ocultar(d: Duende, inst: Instance)
	if d.guardado[inst] then
		return
	end
	if inst:IsA("BasePart") then
		d.guardado[inst] = { colision = inst.CanCollide, consulta = inst.CanQuery }
		inst.LocalTransparencyModifier = 1
		inst.CanCollide = false
		inst.CanQuery = false
	elseif inst:IsA("ParticleEmitter") or inst:IsA("Light") or inst:IsA("BillboardGui") then
		d.guardado[inst] = { activo = inst.Enabled }
		inst.Enabled = false
	elseif inst:IsA("Sound") then
		d.guardado[inst] = {}
		inst.Volume = 0
	end
end

local function mostrar(d: Duende)
	for inst, g in pairs(d.guardado) do
		if inst:IsA("BasePart") then
			inst.LocalTransparencyModifier = 0
			inst.CanCollide = g.colision == true
			inst.CanQuery = g.consulta == true
		elseif inst:IsA("ParticleEmitter") or inst:IsA("Light") or inst:IsA("BillboardGui") then
			inst.Enabled = g.activo == true
		end
	end
	table.clear(d.guardado)
end

local function aplicar(modelo: Model, d: Duende)
	local oculto = not MisionMinero.visiblePara(jugador, modelo)
	if oculto == d.oculto then
		return
	end
	d.oculto = oculto
	if oculto then
		for _, inst in ipairs(modelo:GetDescendants()) do
			ocultar(d, inst)
		end
	else
		mostrar(d)
	end
end

local function registrar(inst: Instance)
	if inst:IsA("BasePart") then
		-- hechizo del Chaman en vuelo (IAEnemigos): dura un par de segundos, no hace falta seguirlo
		if not MisionMinero.visiblePara(jugador, inst) then
			inst.LocalTransparencyModifier = 1
			for _, d in ipairs(inst:GetDescendants()) do
				if d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Trail") then
					d.Enabled = false
				end
			end
		end
		return
	end
	if not inst:IsA("Model") or duendes[inst] then
		return
	end
	local d: Duende
	-- StreamingEnabled: las piezas pueden llegar despues que el modelo
	local conexion = inst.DescendantAdded:Connect(function(hijo)
		if d.oculto then
			ocultar(d, hijo)
		end
	end)
	d = { oculto = false, guardado = {}, conexion = conexion }
	duendes[inst] = d
	aplicar(inst, d)
end

local function olvidar(inst: Instance)
	local d = duendes[inst :: Model]
	if d then
		d.conexion:Disconnect()
		duendes[inst :: Model] = nil
	end
end

local function revisarTodos()
	for modelo, d in pairs(duendes) do
		aplicar(modelo, d)
	end
end

CollectionService:GetInstanceAddedSignal(MisionMinero.ETIQUETA_DUENDE):Connect(registrar)
CollectionService:GetInstanceRemovedSignal(MisionMinero.ETIQUETA_DUENDE):Connect(olvidar)
for _, inst in ipairs(CollectionService:GetTagged(MisionMinero.ETIQUETA_DUENDE)) do
	registrar(inst)
end
jugador:GetAttributeChangedSignal(MisionMinero.ATR_ESTADO):Connect(revisarTodos)
jugador:GetAttributeChangedSignal(MisionMinero.ATR_DERROTADOS):Connect(revisarTodos)
