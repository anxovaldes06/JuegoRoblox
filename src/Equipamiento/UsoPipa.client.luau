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

-- Brazo derecho a la boca con una calada a mitad y vuelta al reposo (u = 0..1 de la duracion).
-- Angulos buscados en Studio midiendo el Attachment "Boquilla" respecto a la cabeza (R15): la boquilla
-- queda en la boca y la cazoleta cuelga por delante del pecho.
local function poseProcedural(char: Model, u: number)
	local subir = math.clamp(u / 0.15, 0, 1)
	local bajar = math.clamp((1 - u) / 0.15, 0, 1)
	local w = math.min(subir, bajar)
	w = w * w * (3 - 2 * w) -- suavizado
	local calada = math.sin(math.clamp((u - 0.2) / 0.5, 0, 1) * math.pi) * 0.06
	AnimacionJugador.establecer(char, FUENTE, "HombroDer", CFrame.Angles(0, 1.2 * w, 0) * CFrame.Angles((0.55 + calada) * w, 0, 0))
	AnimacionJugador.establecer(char, FUENTE, "CodoDer", CFrame.Angles(1.5 * w, 0, 0))
	AnimacionJugador.establecer(char, FUENTE, "MunecaDer", CFrame.Angles(-1.8 * w, 0, 0))
	AnimacionJugador.establecer(char, FUENTE, "Cuello", CFrame.Angles(0.08 * w, 0, 0))
	for _, j in ipairs({ "HombroDer", "CodoDer", "MunecaDer" }) do
		AnimacionJugador.anularAnimador(char, FUENTE, j, w)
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
