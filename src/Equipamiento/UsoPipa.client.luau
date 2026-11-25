--!strict
-- UsoPipa (LocalScript dentro de ServerStorage.PipaDeFumar): al hacer clic con la pipa equipada
-- (Tool.Activated) reproduce la animacion de fumar y pide al servidor el humo (RemoteEvent UsarPipa).
--
-- Animacion: pon tu AnimationId en ANIMACION_FUMAR_ID (p. ej. "rbxassetid://1234567890").
-- Mientras este vacio se usa una animacion procedural (brazo a la boca) que solo ve el jugador local;
-- una animacion real (Animator) se replica sola al resto de jugadores.

local ANIMACION_FUMAR_ID = "" -- <-- tu AnimationId de fumar
local VELOCIDAD_ANIMACION = 1

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local herramienta = script.Parent :: Tool
local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local UsarPipa = Remotes:WaitForChild("UsarPipa") :: RemoteEvent
local AnimacionJugador = require(ReplicatedStorage:WaitForChild("AnimacionJugador"))

local FUENTE = "pipa"

local pista: AnimationTrack? = nil
local fumandoHasta = 0
local token = 0
local conexion: RBXScriptConnection? = nil

local function duracion(): number
	local d = herramienta:GetAttribute("DuracionHumo")
	return if type(d) == "number" and d > 0 then d else 4
end

local function detenerProcedural()
	if conexion then
		conexion:Disconnect()
		conexion = nil
	end
	local char = player.Character
	if char then
		AnimacionJugador.limpiarFuente(char, FUENTE)
	end
end

local function detener()
	token += 1
	if pista then
		pista:Stop(0.25)
	end
	detenerProcedural()
end

-- Animacion procedural por fotogramas clave (t en segundos sobre una duracion de 4 s):
--   subir la pipa a la boca -> calada (pecho y cabeza se elevan) -> apartarla y soltar el humo con la
--   cabeza alzada -> segunda calada -> bajarla.
-- Pose "Boca": angulos buscados en Studio midiendo el Attachment "Boquilla" respecto a la cabeza (R15):
-- la boquilla queda en la boca y la cazoleta cuelga por delante del pecho.
type Pose = { w: number, giro: number, alza: number, codo: number, muneca: number, cuello: number, pecho: number }

local REPOSO: Pose = { w = 0, giro = 0, alza = 0, codo = 0, muneca = 0, cuello = 0, pecho = 0 }
local BOCA: Pose = { w = 1, giro = 1.2, alza = 0.55, codo = 1.5, muneca = -1.8, cuello = 0.04, pecho = 0 }
-- cuello/pecho positivos = cabeza y pecho hacia arriba (rotacion en X de la junta)
local CALADA: Pose = { w = 1, giro = 1.2, alza = 0.6, codo = 1.5, muneca = -1.8, cuello = 0.16, pecho = 0.07 }
local APARTADA: Pose = { w = 1, giro = 0.85, alza = 0.3, codo = 1.25, muneca = -1.3, cuello = 0.3, pecho = 0.03 }

-- { tiempo (fraccion de la duracion), pose }
local FOTOGRAMAS: { { any } } = {
	{ 0.0, REPOSO },
	{ 0.12, BOCA },
	{ 0.33, CALADA },
	{ 0.42, APARTADA },
	{ 0.58, APARTADA },
	{ 0.66, BOCA },
	{ 0.8, CALADA },
	{ 0.88, BOCA },
	{ 1.0, REPOSO },
}

local function mezclar(a: Pose, b: Pose, k: number): Pose
	local r = {} :: any
	for clave, v in pairs(a) do
		r[clave] = v + ((b :: any)[clave] - v) * k
	end
	return r
end

local function poseEn(u: number): Pose
	for i = 1, #FOTOGRAMAS - 1 do
		local t0, p0 = FOTOGRAMAS[i][1], FOTOGRAMAS[i][2]
		local t1, p1 = FOTOGRAMAS[i + 1][1], FOTOGRAMAS[i + 1][2]
		if u <= t1 then
			local k = math.clamp((u - t0) / math.max(1e-3, t1 - t0), 0, 1)
			k = k * k * (3 - 2 * k) -- suavizado (ease in-out)
			return mezclar(p0, p1, k)
		end
	end
	return REPOSO
end

local function poseProcedural(char: Model, u: number)
	local p = poseEn(u)
	AnimacionJugador.establecer(char, FUENTE, "HombroDer", CFrame.Angles(0, p.giro, 0) * CFrame.Angles(p.alza, 0, 0))
	AnimacionJugador.establecer(char, FUENTE, "CodoDer", CFrame.Angles(p.codo, 0, 0))
	AnimacionJugador.establecer(char, FUENTE, "MunecaDer", CFrame.Angles(p.muneca, 0, 0))
	AnimacionJugador.establecer(char, FUENTE, "Cuello", CFrame.Angles(p.cuello, 0, 0))
	AnimacionJugador.establecer(char, FUENTE, "Cintura", CFrame.Angles(p.pecho, 0, 0))
	for _, j in ipairs({ "HombroDer", "CodoDer", "MunecaDer" }) do
		AnimacionJugador.anularAnimador(char, FUENTE, j, p.w)
	end
end

local function animar(char: Model, hum: Humanoid)
	if ANIMACION_FUMAR_ID ~= "" then
		local animator = hum:FindFirstChildOfClass("Animator")
		if animator then
			if not pista then
				local anim = Instance.new("Animation")
				anim.AnimationId = ANIMACION_FUMAR_ID
				pista = animator:LoadAnimation(anim)
				pista.Priority = Enum.AnimationPriority.Action
			end
			(pista :: AnimationTrack):Play(0.2, 1, VELOCIDAD_ANIMACION)
			return
		end
	end
	-- Sin AnimationId: animacion procedural
	detenerProcedural()
	local inicio = os.clock()
	local total = duracion()
	conexion = RunService.RenderStepped:Connect(function()
		local u = (os.clock() - inicio) / total
		if u >= 1 or not char.Parent then
			detenerProcedural()
			return
		end
		poseProcedural(char, u)
	end)
end

herramienta.Activated:Connect(function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum or hum.Health <= 0 then
		return
	end
	local ahora = os.clock()
	if ahora < fumandoHasta then
		return -- todavia esta fumando (el servidor tambien lo limita)
	end
	fumandoHasta = ahora + duracion() + 0.5
	token += 1
	local miToken = token
	animar(char, hum)
	UsarPipa:FireServer()
	task.delay(duracion(), function()
		if miToken == token and pista then
			pista:Stop(0.3)
		end
	end)
end)

herramienta.Unequipped:Connect(detener)

herramienta.AncestryChanged:Connect(function()
	if not herramienta:IsDescendantOf(game) then
		detener()
	end
end)

player.CharacterAdded:Connect(function()
	pista = nil -- el Animator es nuevo en cada personaje
	fumandoHasta = 0
end)
