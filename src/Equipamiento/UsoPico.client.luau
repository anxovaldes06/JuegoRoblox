--!strict
-- UsoPico (LocalScript dentro de ServerStorage.Pico): al hacer clic con el pico equipado reproduce la
-- animacion de picar (AnimacionesExtra.picar), notifica al servidor (RemoteEvent UsarPico) y, en el
-- instante del impacto, sacude un poco la camara. El servidor pica la veta que haya delante (Cuarzo o
-- Carbon, +1 al inventario) y publica AnimPico para que los demas clientes vean el golpe.

local ANIMACION_PICAR_ID = "" -- <-- opcional: tu AnimationId de picar
local VELOCIDAD_ANIMACION = 1
local SACUDIDA = 0.22 -- studs de sacudida de camara en el impacto

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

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
				local nueva = animator:LoadAnimation(anim)
				nueva.Priority = Enum.AnimationPriority.Action
				pista = nueva
			end
			local actual = pista
			if actual then
				actual:Play(0.1, 1, VELOCIDAD_ANIMACION)
			end
			return false
		end
	end
	AnimacionesExtra.picar(char)
	return true
end

-- Sacudida breve de la camara (Humanoid.CameraOffset, solo este cliente)
local function sacudirCamara(hum: Humanoid, miToken: number)
	local inicio = os.clock()
	local conexion: RBXScriptConnection
	conexion = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - inicio) / 0.22
		if t >= 1 or miToken ~= token or not hum.Parent then
			conexion:Disconnect()
			if hum.Parent then
				hum.CameraOffset = Vector3.zero
			end
			return
		end
		local a = SACUDIDA * (1 - t) ^ 2
		hum.CameraOffset = Vector3.new(math.sin(t * 61) * a * 0.6, -math.abs(math.sin(t * 47)) * a, 0)
	end)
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
	local d = duracion()
	picandoHasta = ahora + d + 0.1
	token += 1
	local miToken = token
	local procedural = animar(char, hum)
	UsarPico:FireServer(procedural)
	task.delay(d * AnimacionesExtra.IMPACTO_PICO, function()
		if miToken == token and herramienta.Parent == char then
			sacudirCamara(hum, miToken)
		end
	end)
	task.delay(d, function()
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
