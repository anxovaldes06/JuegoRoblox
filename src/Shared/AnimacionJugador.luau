--!strict
-- AnimacionJugador (solo cliente): mezcla animaciones procedurales sobre las juntas de un personaje.
--
-- Cada fuente ("espada", "escudo") aporta una rotacion por junta, expresada en los ejes de Part0
-- (X derecha, Y arriba, -Z delante). El modulo las multiplica en un orden fijo, de modo que
-- AnimacionCombate puede mover juntas compartidas (por ejemplo la cintura) desde la espada y el
-- escudo sin pisarse. Las contribuciones pueden llevar traslacion (p. ej. Raiz: agacharse).
--
-- Tipos de junta soportados:
--   * Motor6D (R6 y R15 clasico): se escribe Motor6D.C0 = pivote * rotacion * rotacion base.
--   * AnimationConstraint (nuevo sistema de articulaciones de avatar R15, el que usa este place):
--     cambiar Attachment0.CFrame casi no mueve la extremidad (medido en Studio), asi que la rotacion
--     se aplica sobre Transform en RunService.PreSimulation, justo despues de que el Animator escriba
--     la animacion del frame: Transform = extra * TransformDelAnimator, con
--     extra = Attachment0^-1 * (pivote * rotacion * rotacion base). Si el Animator no reescribe la
--     junta en un frame se reutiliza su ultimo valor, para que la rotacion no se acumule.
--
-- Ids de junta: HombroDer, HombroIzq, CodoDer, CodoIzq, MunecaDer, Cintura (Waist en R15, RootJoint en R6),
-- Cuello, Raiz (solo R15: Root), CaderaDer/Izq, RodillaDer/Izq y TobilloDer/Izq (rodillas y tobillos solo R15).

local RunService = game:GetService("RunService")

export type Junta = {
	junta: Instance, -- Motor6D o AnimationConstraint
	esRestriccion: boolean, -- AnimationConstraint
	base: CFrame, -- C0 (Motor6D) o Attachment0.CFrame (AnimationConstraint) en reposo
	contrib: { [string]: CFrame },
	activa: boolean,
	extra: CFrame, -- solo AnimationConstraint: rotacion a aplicar sobre Transform
	anular: { [string]: number }, -- por fuente: 0..1 cuanto se anula la animacion del Animator
	pesoAnular: number,
	ultimoEscrito: CFrame?,
	ultimoAnimador: CFrame,
}

export type Rig = {
	personaje: Model,
	r15: boolean,
	juntas: { [string]: Junta },
	torso: BasePart?,
	manoIzq: BasePart?,
}

local AnimacionJugador = {}

-- "voltereta" (Voltereta) y "pipa" (UsoPipa) solo se usan si no hay AnimationId configurado.
local ORDEN_FUENTES = { "escudo", "espada", "pipa", "voltereta" }
local rigs: { [Model]: Rig } = {}

local function crearJunta(personaje: Model, nombre: string): Junta?
	local inst = personaje:FindFirstChild(nombre, true)
	if not inst then
		return nil
	end
	if inst:IsA("Motor6D") then
		return {
			junta = inst,
			esRestriccion = false,
			base = inst.C0,
			contrib = {},
			activa = false,
			extra = CFrame.identity,
			anular = {},
			pesoAnular = 0,
			ultimoEscrito = nil,
			ultimoAnimador = CFrame.identity,
		}
	elseif inst:IsA("AnimationConstraint") then
		local adjunto = inst.Attachment0
		if not adjunto then
			return nil
		end
		return {
			junta = inst,
			esRestriccion = true,
			base = adjunto.CFrame,
			contrib = {},
			activa = false,
			extra = CFrame.identity,
			anular = {},
			pesoAnular = 0,
			ultimoEscrito = nil,
			ultimoAnimador = inst.Transform,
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

-- Anula (0..1) la animacion del Animator en una junta mientras la fuente la controla
-- (solo AnimationConstraint; p. ej. el brazo del escudo en guardia no debe balancearse al andar).
function AnimacionJugador.anularAnimador(personaje: Model, fuente: string, junta: string, peso: number?)
	local rig = AnimacionJugador.obtener(personaje)
	if not rig then
		return
	end
	local j = rig.juntas[junta]
	if j then
		j.anular[fuente] = if peso and peso > 0 then math.clamp(peso, 0, 1) else nil
	end
end

-- Quita todas las contribuciones (y anulaciones) de una fuente.
function AnimacionJugador.limpiarFuente(personaje: Model, fuente: string)
	local rig = rigs[personaje]
	if not rig then
		return
	end
	for _, j in pairs(rig.juntas) do
		j.contrib[fuente] = nil
		j.anular[fuente] = nil
	end
end

local function pivotear(base: CFrame, rotacion: CFrame): CFrame
	return CFrame.new(base.Position) * rotacion * base.Rotation
end

-- Rotacion combinada de todas las fuentes (nil si ninguna aporta nada)
local function combinar(j: Junta): CFrame?
	local hay = false
	local rot = CFrame.identity
	for _, fuente in ipairs(ORDEN_FUENTES) do
		local c = j.contrib[fuente]
		if c then
			hay = true
			rot = rot * c
		end
	end
	return if hay then rot else nil
end

if RunService:IsClient() then
	-- Motor6D: C0 en RenderStepped. AnimationConstraint: se calcula aqui la rotacion extra.
	RunService.RenderStepped:Connect(function()
		for personaje, rig in pairs(rigs) do
			if not personaje.Parent then
				rigs[personaje] = nil
			else
				for _, j in pairs(rig.juntas) do
					local rot = combinar(j)
					if j.esRestriccion then
						j.extra = if rot then j.base:Inverse() * pivotear(j.base, rot) else CFrame.identity
						local peso = 0
						for _, p in pairs(j.anular) do
							peso = math.max(peso, p)
						end
						j.pesoAnular = peso
						j.activa = rot ~= nil or peso > 0 or j.activa
					elseif j.junta.Parent then
						local motor = j.junta :: Motor6D
						if rot then
							motor.C0 = pivotear(j.base, rot)
							j.activa = true
						elseif j.activa then
							motor.C0 = j.base
							j.activa = false
						end
					end
				end
			end
		end
	end)

	-- AnimationConstraint: Transform = extra * (lo que escribio el Animator en este frame)
	RunService.PreSimulation:Connect(function()
		for personaje, rig in pairs(rigs) do
			if personaje.Parent then
				for _, j in pairs(rig.juntas) do
					if j.esRestriccion and j.activa and j.junta.Parent then
						local restriccion = j.junta :: AnimationConstraint
						local actual = restriccion.Transform
						-- si el Animator no la reescribio, 'actual' es lo que pusimos nosotros el frame anterior
						local delAnimador = if j.ultimoEscrito and actual == j.ultimoEscrito then j.ultimoAnimador else actual
						local base = if j.pesoAnular > 0 then delAnimador:Lerp(CFrame.identity, j.pesoAnular) else delAnimador
						local nuevo = j.extra * base
						restriccion.Transform = nuevo
						j.ultimoAnimador = delAnimador
						j.ultimoEscrito = nuevo
						if j.extra == CFrame.identity and j.pesoAnular <= 0 then
							-- sin contribuciones: se devuelve la junta al Animator y se deja de tocar
							j.activa = false
							j.ultimoEscrito = nil
						end
					end
				end
			end
		end
	end)
end

return AnimacionJugador
