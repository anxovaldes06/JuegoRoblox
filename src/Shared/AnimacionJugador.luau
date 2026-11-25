--!strict
-- AnimacionJugador (solo cliente): mezcla animaciones procedurales sobre las juntas de un personaje.
--
-- Cada fuente ("espada", "escudo") aporta una rotacion por junta, expresada en los ejes de Part0
-- (X derecha, Y arriba, -Z delante). El modulo las multiplica en un orden fijo y escribe
-- desplazamiento = pivote * rotacion * rotacion base. Asi AnimacionCombate puede mover juntas
-- compartidas (por ejemplo la cintura) desde la espada y el escudo sin pisarse.
--
-- Tipos de junta soportados:
--   * Motor6D (R6 y R15 clasico): se modifica Motor6D.C0.
--   * AnimationConstraint (nuevo sistema de articulaciones de avatar R15, el que usa este place):
--     se modifica Attachment0.CFrame, que cumple el mismo papel que C0
--     (Part1 = Part0 * Attachment0.CFrame * Transform * Attachment1.CFrame:Inverse()).
-- En ambos casos el Animator sigue escribiendo Transform, asi que caminar/saltar se combinan con esto.
--
-- Ids de junta: HombroDer, HombroIzq, CodoDer, CodoIzq, MunecaDer, Cintura (Waist en R15, RootJoint en R6),
-- Cuello, Raiz (solo R15: Root), CaderaDer/Izq, RodillaDer/Izq y TobilloDer/Izq (rodillas y tobillos solo R15).
-- Las contribuciones pueden llevar traslacion (por ejemplo Raiz: agacharse o adelantar el cuerpo).

local RunService = game:GetService("RunService")

export type Junta = {
	junta: Instance, -- Motor6D o AnimationConstraint
	escribir: (CFrame) -> (),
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

-- Busca la junta por nombre (Motor6D o AnimationConstraint) y prepara como escribir su desplazamiento.
local function crearJunta(personaje: Model, nombre: string): Junta?
	local inst = personaje:FindFirstChild(nombre, true)
	if not inst then
		return nil
	end
	if inst:IsA("Motor6D") then
		local motor = inst
		return {
			junta = motor,
			escribir = function(cf: CFrame)
				motor.C0 = cf
			end,
			base = motor.C0,
			contrib = {},
			activa = false,
		}
	elseif inst:IsA("AnimationConstraint") then
		local adjunto = inst.Attachment0
		if not adjunto then
			return nil
		end
		return {
			junta = inst,
			escribir = function(cf: CFrame)
				adjunto.CFrame = cf
			end,
			base = adjunto.CFrame,
			contrib = {},
			activa = false,
		}
	end
	return nil
end

local function registrar(personaje: Model, juntas: { [string]: Junta }, id: string, nombre: string)
	local j = crearJunta(personaje, nombre)
	if j then
		juntas[id] = j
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
		registrar(personaje, juntas, "HombroDer", "RightShoulder")
		registrar(personaje, juntas, "HombroIzq", "LeftShoulder")
		registrar(personaje, juntas, "CodoDer", "RightElbow")
		registrar(personaje, juntas, "CodoIzq", "LeftElbow")
		registrar(personaje, juntas, "MunecaDer", "RightWrist")
		registrar(personaje, juntas, "Cintura", "Waist")
		registrar(personaje, juntas, "Cuello", "Neck")
		registrar(personaje, juntas, "Raiz", "Root") -- LowerTorso respecto al HumanoidRootPart
		registrar(personaje, juntas, "CaderaDer", "RightHip")
		registrar(personaje, juntas, "CaderaIzq", "LeftHip")
		registrar(personaje, juntas, "RodillaDer", "RightKnee")
		registrar(personaje, juntas, "RodillaIzq", "LeftKnee")
		registrar(personaje, juntas, "TobilloDer", "RightAnkle")
		registrar(personaje, juntas, "TobilloIzq", "LeftAnkle")
	else
		registrar(personaje, juntas, "HombroDer", "Right Shoulder")
		registrar(personaje, juntas, "HombroIzq", "Left Shoulder")
		registrar(personaje, juntas, "Cintura", "RootJoint")
		registrar(personaje, juntas, "Cuello", "Neck")
		registrar(personaje, juntas, "CaderaDer", "Right Hip")
		registrar(personaje, juntas, "CaderaIzq", "Left Hip")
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

if RunService:IsClient() then
	RunService.RenderStepped:Connect(function()
		for personaje, rig in pairs(rigs) do
			if not personaje.Parent then
				rigs[personaje] = nil
			else
				for _, j in pairs(rig.juntas) do
					if j.junta.Parent then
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
							j.escribir(pivotear(j.base, rot))
							j.activa = true
						elseif j.activa then
							j.escribir(j.base)
							j.activa = false
						end
					end
				end
			end
		end
	end)
end

return AnimacionJugador
