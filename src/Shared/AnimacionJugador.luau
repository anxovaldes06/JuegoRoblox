--!strict
-- AnimacionJugador (solo cliente): mezcla animaciones procedurales sobre los Motor6D del personaje local.
--
-- Cada fuente ("espada", "escudo") aporta una rotacion por junta, expresada en los ejes de Part0
-- (X derecha, Y arriba, -Z delante). El modulo las multiplica en un orden fijo y escribe
-- motor.C0 = pivote * rotacion * rotacion base. Asi ControlArma y ControlEscudo pueden mover juntas
-- compartidas (por ejemplo la cintura) sin pisarse, y funciona igual en R6 y R15.
--
-- Ids de junta: HombroDer, HombroIzq, CodoDer, CodoIzq, Cintura (Waist en R15, RootJoint en R6), Cuello.

local RunService = game:GetService("RunService")

export type Junta = {
	motor: Motor6D,
	base: CFrame,
	contrib: { [string]: CFrame },
	activa: boolean,
}

export type Rig = {
	personaje: Model,
	r15: boolean,
	juntas: { [string]: Junta },
	torso: BasePart?,
	manoIzq: BasePart?,
}

local AnimacionJugador = {}

local ORDEN_FUENTES = { "escudo", "espada" }
local rigs: { [Model]: Rig } = {}

local function motorPorNombre(personaje: Model, nombre: string): Motor6D?
	local inst = personaje:FindFirstChild(nombre, true)
	if inst and inst:IsA("Motor6D") then
		return inst
	end
	return nil
end

local function registrar(juntas: { [string]: Junta }, id: string, motor: Motor6D?)
	if motor then
		juntas[id] = { motor = motor, base = motor.C0, contrib = {}, activa = false }
	end
end

-- Devuelve (y crea la primera vez) el rig procedural del personaje.
function AnimacionJugador.obtener(personaje: Model): Rig?
	local existente = rigs[personaje]
	if existente and existente.personaje.Parent then
		return existente
	end
	local humanoid = personaje:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil
	end
	local r15 = humanoid.RigType == Enum.HumanoidRigType.R15
	local juntas: { [string]: Junta } = {}
	if r15 then
		registrar(juntas, "HombroDer", motorPorNombre(personaje, "RightShoulder"))
		registrar(juntas, "HombroIzq", motorPorNombre(personaje, "LeftShoulder"))
		registrar(juntas, "CodoDer", motorPorNombre(personaje, "RightElbow"))
		registrar(juntas, "CodoIzq", motorPorNombre(personaje, "LeftElbow"))
		registrar(juntas, "Cintura", motorPorNombre(personaje, "Waist"))
		registrar(juntas, "Cuello", motorPorNombre(personaje, "Neck"))
	else
		registrar(juntas, "HombroDer", motorPorNombre(personaje, "Right Shoulder"))
		registrar(juntas, "HombroIzq", motorPorNombre(personaje, "Left Shoulder"))
		registrar(juntas, "Cintura", motorPorNombre(personaje, "RootJoint"))
		registrar(juntas, "Cuello", motorPorNombre(personaje, "Neck"))
	end
	if next(juntas) == nil then
		return nil
	end

	local torsoInst = personaje:FindFirstChild(if r15 then "UpperTorso" else "Torso")
	local manoInst = personaje:FindFirstChild(if r15 then "LeftHand" else "Left Arm")
	local rig: Rig = {
		personaje = personaje,
		r15 = r15,
		juntas = juntas,
		torso = if torsoInst and torsoInst:IsA("BasePart") then torsoInst else nil,
		manoIzq = if manoInst and manoInst:IsA("BasePart") then manoInst else nil,
	}
	rigs[personaje] = rig
	return rig
end

-- Fija (o quita con nil) la contribucion de una fuente a una junta.
function AnimacionJugador.establecer(personaje: Model, fuente: string, junta: string, rotacion: CFrame?)
	local rig = AnimacionJugador.obtener(personaje)
	if not rig then
		return
	end
	local j = rig.juntas[junta]
	if j then
		j.contrib[fuente] = rotacion
	end
end

-- Quita todas las contribuciones de una fuente.
function AnimacionJugador.limpiarFuente(personaje: Model, fuente: string)
	local rig = rigs[personaje]
	if not rig then
		return
	end
	for _, j in pairs(rig.juntas) do
		j.contrib[fuente] = nil
	end
end

local function pivotear(base: CFrame, rotacion: CFrame): CFrame
	return CFrame.new(base.Position) * rotacion * base.Rotation
end

RunService.RenderStepped:Connect(function()
	for personaje, rig in pairs(rigs) do
		if not personaje.Parent then
			rigs[personaje] = nil
		else
			for _, j in pairs(rig.juntas) do
				if j.motor.Parent then
					local hayContribucion = false
					local rot = CFrame.identity
					for _, fuente in ipairs(ORDEN_FUENTES) do
						local c = j.contrib[fuente]
						if c then
							hayContribucion = true
							rot = rot * c
						end
					end
					if hayContribucion then
						j.motor.C0 = pivotear(j.base, rot)
						j.activa = true
					elseif j.activa then
						j.motor.C0 = j.base
						j.activa = false
					end
				end
			end
		end
	end
end)

return AnimacionJugador
