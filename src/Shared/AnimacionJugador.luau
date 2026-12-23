--!strict
-- AnimacionJugador (solo cliente): mezcla animaciones procedurales sobre las juntas de un personaje.
--
-- Cada fuente ("veneno", "escudo", "espada", "varita", "seta", "pico", "flauta", "voltereta") aporta una rotacion por junta,
-- expresada en los ejes de Part0 (X derecha, Y arriba, -Z delante). El modulo las multiplica en un orden
-- fijo, de modo que varias fuentes pueden mover juntas compartidas (p. ej. la cintura) sin pisarse.
-- Las contribuciones pueden llevar traslacion (p. ej. Raiz: agacharse).
--
-- Tipos de junta soportados:
--   * Motor6D (R6 y R15 clasico): Motor6D.C0 = pivote * rotacion * rotacion base. Mientras ninguna fuente
--     la usa, el C0 de reposo se relee cada frame (el escalado del avatar puede cambiarlo).
--   * AnimationConstraint (sistema de articulaciones de avatar R15): se escribe Transform en
--     RunService.PreSimulation, justo despues de que el Animator escriba la animacion del frame:
--     Transform = extra * TransformDelAnimator. Si el Animator no reescribio la junta en ese frame (lo
--     normal con OTROS jugadores, cuya animacion se estrangula por distancia) se reutiliza el ultimo valor
--     que si escribio, para que la rotacion no se acumule frame a frame.
--
-- AISLAMIENTO POR PERSONAJE (multijugador): todo el estado vive en un Rig por Model. Un rig se invalida
-- y se reconstruye si cambian sus juntas (Roblox sustituye el cuerpo al cargar la apariencia del avatar,
-- algo que en Play en solitario casi no se ve pero con 2+ jugadores es habitual). Al limpiar una fuente
-- o el personaje, las juntas vuelven EXACTAMENTE a su estado de reposo (C0 base / Transform del Animator).
--
-- Ids de junta: HombroDer, HombroIzq, CodoDer, CodoIzq, MunecaDer, MunecaIzq, Cintura (Waist en R15,
-- RootJoint en R6), Cuello, Raiz (solo R15: Root), CaderaDer/Izq, RodillaDer/Izq y TobilloDer/Izq.

local RunService = game:GetService("RunService")

export type Junta = {
	junta: Instance, -- Motor6D o AnimationConstraint
	esRestriccion: boolean, -- AnimationConstraint
	base: CFrame, -- C0 (Motor6D) en reposo
	contrib: { [string]: CFrame },
	activa: boolean,
	extra: CFrame, -- solo AnimationConstraint: rotacion a aplicar sobre Transform
	anular: { [string]: number }, -- por fuente: 0..1 cuanto se anula la animacion del Animator
	dominio: { [string]: number }, -- por fuente: 0..1 cuanto se atenuan las fuentes ANTERIORES (ver dominar)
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
	invalido: boolean,
	conexiones: { RBXScriptConnection },
}

local AnimacionJugador = {}

-- Orden de composicion. Toda fuente que use el modulo DEBE estar aqui (si no, sus rotaciones se ignoran).
-- "montura" (pose de jinete, AnimacionesExtra.montar) va la primera: los tajos y la guardia se suman encima.
local ORDEN_FUENTES = { "montura", "monturaRitmo", "veneno", "escudo", "espada", "varita", "seta", "pico", "flauta", "voltereta", "linterna" }
AnimacionJugador.FUENTES = ORDEN_FUENTES

local rigs: { [Model]: Rig } = {}

-- Comparacion tolerante: Transform se guarda internamente con otra precision y al releerlo puede no
-- ser bit a bit igual a lo que se escribio. Con '==' la rotacion extra se acumulaba en los demas jugadores.
local function casiIgual(a: CFrame, b: CFrame): boolean
	if (a.Position - b.Position).Magnitude > 1e-3 then
		return false
	end
	return a.XVector:Dot(b.XVector) > 0.99999 and a.YVector:Dot(b.YVector) > 0.99999
end

local function crearJunta(personaje: Model, nombre: string): Junta?
	local inst = personaje:FindFirstChild(nombre, true)
	if not inst then
		return nil
	end
	if inst:IsA("Motor6D") then
		return {
			junta = inst :: Instance,
			esRestriccion = false,
			base = inst.C0,
			contrib = {},
			activa = false,
			extra = CFrame.identity,
			anular = {},
			dominio = {},
			pesoAnular = 0,
			ultimoEscrito = nil,
			ultimoAnimador = CFrame.identity,
		}
	elseif inst:IsA("AnimationConstraint") then
		if not inst.Attachment0 then
			return nil
		end
		return {
			junta = inst :: Instance,
			esRestriccion = true,
			base = CFrame.identity,
			contrib = {},
			activa = false,
			extra = CFrame.identity,
			anular = {},
			dominio = {},
			pesoAnular = 0,
			ultimoEscrito = nil,
			ultimoAnimador = inst.Transform,
		}
	end
	return nil
end

local NOMBRES_JUNTAS: { [string]: boolean } = {}
for _, n in ipairs({
	"RightShoulder", "LeftShoulder", "RightElbow", "LeftElbow", "RightWrist", "LeftWrist", "Waist", "Neck",
	"Root", "RightHip", "LeftHip", "RightKnee", "LeftKnee", "RightAnkle", "LeftAnkle",
	"Right Shoulder", "Left Shoulder", "RootJoint", "Right Hip", "Left Hip",
}) do
	NOMBRES_JUNTAS[n] = true
end

local function registrar(personaje: Model, juntas: { [string]: Junta }, id: string, nombre: string)
	local j = crearJunta(personaje, nombre)
	if j then
		juntas[id] = j
	end
end

-- Devuelve una junta a su reposo exacto (sin contribuciones).
local function restaurarJunta(j: Junta)
	if not j.junta.Parent then
		return
	end
	if j.esRestriccion then
		if j.activa and j.ultimoEscrito then
			local restriccion = j.junta :: AnimationConstraint
			-- si lo ultimo que hay es lo que escribimos nosotros, se deja el valor del Animator
			if casiIgual(restriccion.Transform, j.ultimoEscrito :: CFrame) then
				restriccion.Transform = j.ultimoAnimador
			end
		end
	elseif j.activa then
		(j.junta :: Motor6D).C0 = j.base
	end
	j.activa = false
	j.extra = CFrame.identity
	j.pesoAnular = 0
	j.ultimoEscrito = nil
end

local function destruirRig(rig: Rig, restaurar: boolean)
	for _, c in ipairs(rig.conexiones) do
		c:Disconnect()
	end
	table.clear(rig.conexiones)
	if restaurar then
		for _, j in pairs(rig.juntas) do
			restaurarJunta(j)
		end
	end
	rig.invalido = true
	if rigs[rig.personaje] == rig then
		rigs[rig.personaje] = nil
	end
end

local function construirRig(personaje: Model, humanoid: Humanoid): Rig?
	local r15 = humanoid.RigType == Enum.HumanoidRigType.R15
	local juntas: { [string]: Junta } = {}
	if r15 then
		registrar(personaje, juntas, "HombroDer", "RightShoulder")
		registrar(personaje, juntas, "HombroIzq", "LeftShoulder")
		registrar(personaje, juntas, "CodoDer", "RightElbow")
		registrar(personaje, juntas, "CodoIzq", "LeftElbow")
		registrar(personaje, juntas, "MunecaDer", "RightWrist")
		registrar(personaje, juntas, "MunecaIzq", "LeftWrist")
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
		invalido = false,
		conexiones = {},
	}

	-- Si Roblox recrea el cuerpo (apariencia del avatar, escalado, cambio de RigType) el rig se invalida y
	-- se reconstruye en la siguiente llamada, conservando las contribuciones vigentes. Solo cuentan las
	-- juntas del cuerpo: equipar Tools, el escudo o la funda (sus Motor6D tienen otros nombres) no lo invalida.
	local function invalidar(inst: Instance)
		if (inst:IsA("Motor6D") or inst:IsA("AnimationConstraint")) and NOMBRES_JUNTAS[inst.Name] then
			rig.invalido = true
		end
	end
	table.insert(rig.conexiones, personaje.DescendantAdded:Connect(invalidar))
	table.insert(rig.conexiones, personaje.DescendantRemoving:Connect(function(inst: Instance)
		for _, j in pairs(juntas) do
			if j.junta == inst then
				rig.invalido = true
				return
			end
		end
	end))
	table.insert(rig.conexiones, humanoid:GetPropertyChangedSignal("RigType"):Connect(function()
		rig.invalido = true
	end))
	table.insert(rig.conexiones, personaje.AncestryChanged:Connect(function(_, padre)
		if not padre then
			destruirRig(rig, false)
		end
	end))
	return rig
end

-- Devuelve (y crea la primera vez) el rig procedural del personaje.
function AnimacionJugador.obtener(personaje: Model): Rig?
	local existente = rigs[personaje]
	if existente and not existente.invalido and personaje.Parent then
		return existente
	end
	if not personaje.Parent then
		if existente then
			destruirRig(existente, false)
		end
		return nil
	end
	local humanoid = personaje:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil
	end
	-- Reconstruccion: primero se devuelven las juntas viejas al reposo (asi el C0 base que lee el rig
	-- nuevo es el de reposo y no el modificado) y despues se trasladan las contribuciones vivas.
	if existente then
		destruirRig(existente, true)
	end
	local nuevo = construirRig(personaje, humanoid)
	if nuevo then
		if existente then
			for id, j in pairs(existente.juntas) do
				local destino = nuevo.juntas[id]
				if destino then
					for fuente, c in pairs(j.contrib) do
						destino.contrib[fuente] = c
					end
					for fuente, p in pairs(j.anular) do
						destino.anular[fuente] = p
					end
					for fuente, p in pairs(j.dominio) do
						destino.dominio[fuente] = p
					end
				end
			end
		end
		rigs[personaje] = nuevo
	end
	return nuevo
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

-- (2026-12-04) La fuente toma el control de la junta (0..1): las contribuciones de las fuentes ANTERIORES en
-- ORDEN_FUENTES se atenuan hacia la identidad con ese peso. Para las poses medidas desde el brazo en reposo
-- (varita, pico, flauta, linterna): a caballo, la pose de jinete ("montura", la primera) se multiplicaba
-- debajo y la varita no llegaba a la boca, el farol salia por encima de la cabeza, etc.
function AnimacionJugador.dominar(personaje: Model, fuente: string, junta: string, peso: number?)
	local rig = AnimacionJugador.obtener(personaje)
	if not rig then
		return
	end
	local j = rig.juntas[junta]
	if j then
		j.dominio[fuente] = if peso and peso > 0 then math.clamp(peso, 0, 1) else nil
	end
end

-- Quita todas las contribuciones (anulaciones y dominios) de una fuente. Las juntas que se quedan sin
-- ninguna fuente vuelven al reposo en el siguiente frame (Motor6D) o al Transform del Animator (restriccion).
function AnimacionJugador.limpiarFuente(personaje: Model, fuente: string)
	local rig = rigs[personaje]
	if not rig then
		return
	end
	for _, j in pairs(rig.juntas) do
		j.contrib[fuente] = nil
		j.anular[fuente] = nil
		j.dominio[fuente] = nil
	end
end

-- Quita TODAS las fuentes del personaje y devuelve sus juntas al reposo en este mismo instante.
-- Se usa al reaparecer, al salir de rango o cuando el personaje se elimina.
function AnimacionJugador.limpiarPersonaje(personaje: Model)
	local rig = rigs[personaje]
	if not rig then
		return
	end
	for _, j in pairs(rig.juntas) do
		table.clear(j.contrib)
		table.clear(j.anular)
		table.clear(j.dominio)
	end
	destruirRig(rig, true)
end

local function pivotear(base: CFrame, rotacion: CFrame): CFrame
	return CFrame.new(base.Position) * rotacion * base.Rotation
end

-- Rotacion combinada de todas las fuentes (nil si ninguna aporta nada). Cada contribucion se atenua con
-- el mayor dominio de las fuentes posteriores (AnimacionJugador.dominar).
local function combinar(j: Junta): CFrame?
	local hay = false
	local rot = CFrame.identity
	local hayDominio = next(j.dominio) ~= nil
	for i, fuente in ipairs(ORDEN_FUENTES) do
		local c = j.contrib[fuente]
		if c then
			if hayDominio then
				local atenuar = 0
				for k = i + 1, #ORDEN_FUENTES do
					local d = j.dominio[ORDEN_FUENTES[k]]
					if d and d > atenuar then
						atenuar = d
					end
				end
				if atenuar > 0 then
					c = c:Lerp(CFrame.identity, atenuar)
				end
			end
			hay = true
			rot = rot * c
		end
	end
	return if hay then rot else nil
end

if RunService:IsClient() then
	-- Motor6D: C0 en RenderStepped. AnimationConstraint: se calcula aqui la rotacion extra.
	local pendientes: { Model } = {}
	RunService.RenderStepped:Connect(function()
		-- 1) Reconstruir fuera del recorrido (no se insertan claves en 'rigs' mientras se itera)
		table.clear(pendientes)
		for personaje, rig in pairs(rigs) do
			if rig.invalido and personaje.Parent then
				table.insert(pendientes, personaje)
			end
		end
		for _, personaje in ipairs(pendientes) do
			AnimacionJugador.obtener(personaje)
		end
		-- 2) Aplicar las contribuciones
		for personaje, rig in pairs(rigs) do
			if not personaje.Parent then
				destruirRig(rig, false)
				continue
			end
			if rig.invalido then
				continue
			end
			for _, j in pairs(rig.juntas) do
				if not j.junta.Parent then
					continue
				end
				local rot = combinar(j)
				if j.esRestriccion then
					local adjunto = (j.junta :: AnimationConstraint).Attachment0
					local base = if adjunto then adjunto.CFrame else CFrame.identity
					j.extra = if rot then base:Inverse() * pivotear(base, rot) else CFrame.identity
					local peso = 0
					for _, p in pairs(j.anular) do
						peso = math.max(peso, p)
					end
					j.pesoAnular = peso
					j.activa = rot ~= nil or peso > 0 or j.activa
				else
					local motor = j.junta :: Motor6D
					if rot then
						motor.C0 = pivotear(j.base, rot)
						j.activa = true
					elseif j.activa then
						motor.C0 = j.base
						j.activa = false
					else
						-- en reposo se relee el C0 (el escalado del avatar puede cambiarlo)
						j.base = motor.C0
					end
				end
			end
		end
	end)

	-- AnimationConstraint: Transform = extra * (lo que escribio el Animator en este frame)
	RunService.PreSimulation:Connect(function()
		for personaje, rig in pairs(rigs) do
			if not personaje.Parent or rig.invalido then
				continue
			end
			for _, j in pairs(rig.juntas) do
				if j.esRestriccion and j.activa and j.junta.Parent then
					local restriccion = j.junta :: AnimationConstraint
					local actual = restriccion.Transform
					-- si el Animator no la reescribio, 'actual' es lo que pusimos nosotros el frame anterior
					local previo = j.ultimoEscrito
					local delAnimador = if previo and casiIgual(actual, previo) then j.ultimoAnimador else actual
					local baseAnim = if j.pesoAnular > 0 then delAnimador:Lerp(CFrame.identity, j.pesoAnular) else delAnimador
					local nuevo = j.extra * baseAnim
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
	end)
end

return AnimacionJugador
