--!strict
-- UsoFlautaPan (LocalScript dentro de ServerStorage.FlautaDePan): al hacer clic con la flauta equipada
-- se la lleva a la boca con las dos manos y toca (AnimacionesExtra.tocarFlauta), suena la melodia en
-- este cliente (AnimacionesExtra.sonarFlauta, con carga segura y pistas alternativas) y se avisa al
-- servidor (RemoteEvent UsarFlautaPan): notas musicales, curacion y AnimFlautaPan para los demas.

local ANIMACION_FLAUTA_ID = "" -- <-- opcional: tu AnimationId de tocar flauta
local VELOCIDAD_ANIMACION = 1

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local herramienta = script.Parent :: Tool
local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local UsarFlautaPan = Remotes:WaitForChild("UsarFlautaPan") :: RemoteEvent
local AnimacionesExtra = require(ReplicatedStorage:WaitForChild("AnimacionesExtra"))

local pista: AnimationTrack? = nil
local tocandoHasta = 0
local token = 0

local function duracion(): number
	local d = herramienta:GetAttribute("DuracionFlauta")
	return if type(d) == "number" and d > 0 then d else AnimacionesExtra.DURACION_FLAUTA
end

local function detener()
	token += 1
	tocandoHasta = 0
	if pista then
		pista:Stop(0.25)
	end
	local char = player.Character
	if char then
		AnimacionesExtra.detener(char, "flauta") -- tambien corta la melodia y suelta el agarre
	end
end

local function animar(char: Model, hum: Humanoid): boolean
	if ANIMACION_FLAUTA_ID ~= "" then
		local animator = hum:FindFirstChildOfClass("Animator")
		if animator then
			if not pista then
				local anim = Instance.new("Animation")
				anim.AnimationId = ANIMACION_FLAUTA_ID
				local nueva = animator:LoadAnimation(anim)
				nueva.Priority = Enum.AnimationPriority.Action
				pista = nueva
			end
			local actual = pista
			if actual then
				actual:Play(0.2, 1, VELOCIDAD_ANIMACION)
			end
			return false
		end
	end
	AnimacionesExtra.tocarFlauta(char)
	return true
end

herramienta.Activated:Connect(function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum or hum.Health <= 0 then
		return
	end
	local ahora = os.clock()
	if ahora < tocandoHasta then
		return
	end
	tocandoHasta = ahora + duracion() + 0.5
	token += 1
	local miToken = token
	local procedural = animar(char, hum)
	AnimacionesExtra.sonarFlauta(char)
	UsarFlautaPan:FireServer(procedural)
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
	pista = nil
	tocandoHasta = 0
end)
