--!strict
-- UsoPipa (LocalScript dentro de ServerStorage.PipaDeFumar): al hacer clic con la pipa equipada
-- (Tool.Activated) reproduce la animacion de fumar y pide al servidor el humo (RemoteEvent UsarPipa).
--
-- Animacion: pon tu AnimationId en ANIMACION_FUMAR_ID (p. ej. "rbxassetid://1234567890"); el Animator
-- la replica solo al resto de jugadores. Mientras este vacio se usa la animacion procedural de
-- AnimacionesExtra: este cliente la reproduce al instante y el servidor publica el atributo AnimPipa
-- para que los demas clientes la reproduzcan tambien (AnimacionJugadores).

local ANIMACION_FUMAR_ID = "" -- <-- tu AnimationId de fumar
local VELOCIDAD_ANIMACION = 1

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local herramienta = script.Parent :: Tool
local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local UsarPipa = Remotes:WaitForChild("UsarPipa") :: RemoteEvent
local AnimacionesExtra = require(ReplicatedStorage:WaitForChild("AnimacionesExtra"))

local pista: AnimationTrack? = nil
local fumandoHasta = 0
local token = 0

local function duracion(): number
	local d = herramienta:GetAttribute("DuracionHumo")
	return if type(d) == "number" and d > 0 then d else AnimacionesExtra.DURACION_PIPA
end

local function detener()
	token += 1
	if pista then
		pista:Stop(0.25)
	end
	local char = player.Character
	if char then
		AnimacionesExtra.detener(char, "pipa")
	end
end

-- Devuelve true si se usa la animacion procedural (el servidor la publicara para los demas)
local function animar(char: Model, hum: Humanoid): boolean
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
			return false
		end
	end
	AnimacionesExtra.fumar(char)
	return true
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
	local procedural = animar(char, hum)
	UsarPipa:FireServer(procedural)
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
