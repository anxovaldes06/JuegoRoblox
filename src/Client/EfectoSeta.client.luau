--!strict
-- EfectoSeta (StarterPlayerScripts, 2026-12-22): mareo de colores de la Seta misteriosa. Se dibuja mientras el atributo
-- EfectoSetaActivo del jugador sea true; el servidor (MisionMineroService) lo enciende al usarla y lo apaga a los 15 s,
-- al morir, al reaparecer o al irse. Usarla otra vez solo renueva el tiempo: aqui no se acumula nada.
-- No toca los controles. Con "Reducir movimiento" activado en los ajustes de Roblox no hay balanceo ni cambios de FOV,
-- solo un tinte mas suave y lento.

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MisionMinero = require(ReplicatedStorage:WaitForChild("MisionMinero"))

local PASO = "EfectoSeta"
local ENTRADA = 1.2 -- s hasta la intensidad completa
local SALIDA = 0.8
local BALANCEO = math.rad(5) -- giro maximo de la camara
local FOV_EXTRA = 7

local jugador = Players.LocalPlayer

local intensidad = 0
local tiempo = 0
local enMarcha = false
local correccion: ColorCorrectionEffect? = nil
local fovBase = 70

local function parar()
	if not enMarcha then
		return
	end
	enMarcha = false
	intensidad = 0
	RunService:UnbindFromRenderStep(PASO)
	if correccion then
		correccion:Destroy()
		correccion = nil
	end
	local camara = Workspace.CurrentCamera
	if camara then
		camara.FieldOfView = fovBase
	end
end

local function paso(dt: number)
	local activo = jugador:GetAttribute(MisionMinero.ATR_EFECTO) == true
	intensidad = math.clamp(intensidad + (if activo then dt / ENTRADA else -dt / SALIDA), 0, 1)
	if intensidad <= 0 and not activo then
		parar()
		return
	end
	tiempo += dt
	local reducido = GuiService.ReducedMotionEnabled
	local cc = correccion
	if cc then
		local tono = (tiempo * (if reducido then 0.06 else 0.2)) % 1
		cc.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromHSV(tono, 0.55, 1), intensidad * (if reducido then 0.5 else 0.85))
		cc.Saturation = 0.7 * intensidad
		cc.Contrast = 0.12 * intensidad
	end
	local camara = Workspace.CurrentCamera
	if camara and not reducido then
		-- La camara de Roblox rehace su CFrame en cada fotograma a partir de la direccion: el giro no se acumula
		camara.CFrame *= CFrame.Angles(0, 0, math.sin(tiempo * 1.3) * BALANCEO * intensidad)
		camara.FieldOfView = fovBase + math.sin(tiempo * 1.9) * FOV_EXTRA * intensidad
	end
end

local function empezar()
	if enMarcha then
		return
	end
	enMarcha = true
	tiempo = 0
	local camara = Workspace.CurrentCamera
	fovBase = if camara then camara.FieldOfView else 70
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "EfectoSeta"
	cc.Parent = Lighting
	correccion = cc
	RunService:BindToRenderStep(PASO, Enum.RenderPriority.Camera.Value + 1, paso)
end

jugador:GetAttributeChangedSignal(MisionMinero.ATR_EFECTO):Connect(function()
	if jugador:GetAttribute(MisionMinero.ATR_EFECTO) == true then
		empezar()
	end
end)
if jugador:GetAttribute(MisionMinero.ATR_EFECTO) == true then
	empezar()
end
-- Al desaparecer el personaje se corta en seco, sin fundido
jugador.CharacterRemoving:Connect(parar)
