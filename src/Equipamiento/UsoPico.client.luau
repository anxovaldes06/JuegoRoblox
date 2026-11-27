--!strict
-- UsoPico (LocalScript dentro de ServerStorage.Pico): al hacer clic con el pico equipado
-- reproduce la animacion de picar y notifica al servidor (RemoteEvent UsarPico).

local ANIMACION_PICAR_ID = "" -- <-- opcional: tu AnimationId de picar
local VELOCIDAD_ANIMACION = 1

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local herramienta = script.Parent :: Tool
local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local UsarPico = Remotes:WaitForChild("UsarPico") :: RemoteEvent
local AnimacionesExtra = require(ReplicatedStorage:WaitForChild("AnimacionesExtra"))

local pista: AnimationTrack? = nil
local picandoHasta = 0
local token = 0

local function duracion(): number
	local d = herramienta:GetAttribute("DuracionPico")
	return if type(d) == "number" and d > 0 then d else AnimacionesExtra.DURACION_PICO
end

local function detener()
	token += 1
	if pista then
		pista:Stop(0.15)
	end
	local char = player.Character
	if char then
		AnimacionesExtra.detener(char, "pico")
	end
end

local function animar(char: Model, hum: Humanoid): boolean
	if ANIMACION_PICAR_ID ~= "" then
		local animator = hum:FindFirstChildOfClass("Animator")
		if animator then
			if not pista then
				local anim = Instance.new("Animation")
				anim.AnimationId = ANIMACION_PICAR_ID
				pista = animator:LoadAnimation(anim)
				pista.Priority = Enum.AnimationPriority.Action
			end
			(pista :: AnimationTrack):Play(0.1, 1, VELOCIDAD_ANIMACION)
			return false
		end
	end
	AnimacionesExtra.picar(char)
	return true
end

herramienta.Activated:Connect(function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum or hum.Health <= 0 then
		return
	end
	local ahora = os.clock()
	if ahora < picandoHasta then
		return
	end
	picandoHasta = ahora + duracion() + 0.1
	token += 1
	local miToken = token
	local procedural = animar(char, hum)
	UsarPico:FireServer(procedural)
	task.delay(duracion(), function()
		if miToken == token and pista then
			pista:Stop(0.2)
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
	pista = nil
	picandoHasta = 0
end)