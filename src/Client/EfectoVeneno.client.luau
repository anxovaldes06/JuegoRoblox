--!strict
-- EfectoVeneno (StarterPlayerScripts, 2026-12-23): lo que se ve cuando un jugador esta envenenado (atributos VenenoFin y
-- VenenoGolpe del Player, los publica VenenoJugador). Vale para el propio jugador y para los demas:
--   * postura: encorvado, tambaleandose y con un espasmo en cada dano (AnimacionesExtra.posarVeneno)
--   * burbujas verdes, brillo verde breve y numero "-N" sobre el personaje en cada dano
--   * solo para el propio jugador: tinte y bordes verdes en la pantalla
-- La cuenta atras la pinta HUDMisionNivel junto a los buffs.

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AnimacionesExtra = require(ReplicatedStorage:WaitForChild("AnimacionesExtra"))
local Veneno = require(ReplicatedStorage:WaitForChild("Veneno"))

local ENTRADA = 0.5 -- s hasta la postura completa
local SALIDA = 0.6
local CAIDA_ESPASMO = 3.2 -- por segundo
local DISTANCIA_MAXIMA = 220 -- como AnimacionJugadores

local jugadorLocal = Players.LocalPlayer

type Estado = { personaje: Model, peso: number, espasmo: number, tiempo: number, burbujas: ParticleEmitter?, posando: boolean }
local estados: { [Player]: Estado } = {}

--------------------------------------------------------------------------------
-- Pantalla (solo el jugador local)
--------------------------------------------------------------------------------

local correccion = Instance.new("ColorCorrectionEffect")
correccion.Name = "EfectoVeneno"
correccion.Enabled = false
correccion.Parent = Lighting

local gui = Instance.new("ScreenGui")
gui.Name = "EfectoVeneno"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = -1 -- por debajo del HUD
gui.Enabled = false
local bordes: { Frame } = {}
for _, b in ipairs({
	{ tam = UDim2.fromScale(1, 0.26), pos = UDim2.fromScale(0, 0), giro = 90 },
	{ tam = UDim2.fromScale(1, 0.26), pos = UDim2.fromScale(0, 0.74), giro = 270 },
	{ tam = UDim2.fromScale(0.18, 1), pos = UDim2.fromScale(0, 0), giro = 0 },
	{ tam = UDim2.fromScale(0.18, 1), pos = UDim2.fromScale(0.82, 0), giro = 180 },
}) do
	local f = Instance.new("Frame")
	f.Size = b.tam
	f.Position = b.pos
	f.BackgroundColor3 = Color3.fromRGB(58, 140, 30)
	f.BorderSizePixel = 0
	f.Active = false
	local g = Instance.new("UIGradient")
	g.Rotation = b.giro
	g.Transparency = NumberSequence.new(0, 1)
	g.Parent = f
	f.Parent = gui
	table.insert(bordes, f)
end
gui.Parent = jugadorLocal:WaitForChild("PlayerGui")

local function pintarPantalla(peso: number, espasmo: number)
	local visible = peso > 0.01
	correccion.Enabled = visible
	gui.Enabled = visible
	if not visible then
		return
	end
	correccion.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(205, 255, 178), peso * (0.45 + 0.25 * espasmo))
	correccion.Saturation = -0.15 * peso
	for _, f in ipairs(bordes) do
		f.BackgroundTransparency = 1 - peso * (0.25 + 0.2 * espasmo)
	end
end

--------------------------------------------------------------------------------
-- Personaje
--------------------------------------------------------------------------------

local function torsoDe(personaje: Model): BasePart?
	local t = personaje:FindFirstChild("UpperTorso") or personaje:FindFirstChild("Torso") or personaje:FindFirstChild("HumanoidRootPart")
	return if t and t:IsA("BasePart") then t else nil
end

local function crearBurbujas(personaje: Model): ParticleEmitter?
	local torso = torsoDe(personaje)
	if not torso then
		return nil
	end
	local p = Instance.new("ParticleEmitter")
	p.Name = "BurbujasVeneno"
	p.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	p.Color = ColorSequence.new(Veneno.COLOR, Color3.fromRGB(46, 120, 40))
	p.LightEmission = 0.35
	p.Lifetime = NumberRange.new(0.8, 1.4)
	p.Rate = 18
	p.Speed = NumberRange.new(1, 2.4)
	p.SpreadAngle = Vector2.new(35, 35)
	p.EmissionDirection = Enum.NormalId.Top
	p.Acceleration = Vector3.new(0, 1.5, 0)
	p.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(0.6, 0.6), NumberSequenceKeypoint.new(1, 0) })
	p.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 0.7) })
	p.Parent = torso
	return p
end

local function numeroVeneno(personaje: Model, dano: number)
	local cabeza = personaje:FindFirstChild("Head")
	if not cabeza or not cabeza:IsA("BasePart") then
		return
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "NumeroVeneno"
	bb.AlwaysOnTop = false -- como los rotulos de los NPC; con true no salia en las capturas de prueba
	bb.Size = UDim2.fromOffset(84, 36)
	bb.StudsOffset = Vector3.new((math.random() - 0.5) * 1.6, 1.8, 1.5) -- Z: hacia la camara, para que no lo tape el casco
	bb.LightInfluence = 0
	bb.MaxDistance = 90
	bb.Adornee = cabeza
	bb.Parent = cabeza
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.Text = "-" .. tostring(math.max(1, math.floor(dano + 0.5)))
	t.TextColor3 = Veneno.COLOR
	t.TextStrokeTransparency = 0.15
	t.TextStrokeColor3 = Color3.fromRGB(16, 44, 10)
	t.Parent = bb
	TweenService:Create(bb, TweenInfo.new(0.95, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffset = bb.StudsOffset + Vector3.new(0, 2.2, 0),
	}):Play()
	TweenService:Create(t, TweenInfo.new(0.4, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, false, 0.55), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(bb, 1.1)
end

local function brillo(personaje: Model)
	local h = Instance.new("Highlight")
	h.Name = "BrilloVeneno"
	h.FillColor = Veneno.COLOR
	h.OutlineTransparency = 1
	h.FillTransparency = 0.5
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Adornee = personaje
	h.Parent = personaje
	TweenService:Create(h, TweenInfo.new(0.4), { FillTransparency = 1 }):Play()
	Debris:AddItem(h, 0.45)
end

local function limpiar(jugador: Player)
	local e = estados[jugador]
	if not e then
		return
	end
	estados[jugador] = nil
	if e.burbujas then
		e.burbujas.Enabled = false -- las que quedan en el aire terminan de subir
		Debris:AddItem(e.burbujas, 1.5)
	end
	AnimacionesExtra.posarVeneno(e.personaje, 0, 0, 0, false)
	if jugador == jugadorLocal then
		pintarPantalla(0, 0)
	end
end

local function empezar(jugador: Player): Estado?
	local personaje = jugador.Character
	if not personaje or not personaje.Parent then
		return nil
	end
	local e = estados[jugador]
	if e and e.personaje == personaje then
		return e
	end
	limpiar(jugador)
	local nuevo: Estado = { personaje = personaje, peso = 0, espasmo = 0, tiempo = 0, burbujas = crearBurbujas(personaje), posando = false }
	estados[jugador] = nuevo
	return nuevo
end

local function alGolpe(jugador: Player)
	local v = jugador:GetAttribute(Veneno.ATR_GOLPE)
	if typeof(v) ~= "Vector2" then
		return
	end
	local e = empezar(jugador)
	if e then
		e.espasmo = 1
		numeroVeneno(e.personaje, v.Y)
		brillo(e.personaje)
	end
end

RunService.RenderStepped:Connect(function(dt: number)
	if next(estados) == nil then
		return
	end
	local camara = Workspace.CurrentCamera
	local acabados: { Player } = {}
	for jugador, e in pairs(estados) do
		local activo = Veneno.restante(jugador) > 0
		e.peso = math.clamp(e.peso + (if activo then dt / ENTRADA else -dt / SALIDA), 0, 1)
		e.espasmo = math.max(0, e.espasmo - dt * CAIDA_ESPASMO)
		e.tiempo += dt
		if (e.peso <= 0 and not activo) or jugador.Character ~= e.personaje or not e.personaje.Parent then
			table.insert(acabados, jugador)
			continue
		end
		if e.burbujas then
			e.burbujas.Enabled = activo
		end
		local raiz = e.personaje.PrimaryPart
		if raiz and camara and (raiz.Position - camara.CFrame.Position).Magnitude <= DISTANCIA_MAXIMA then
			-- el brazo izquierdo va a la tripa solo si esta libre (ni escudo ni riendas)
			local brazoLibre = jugador:GetAttribute("EscudoEnMano") ~= true
				and jugador:GetAttribute("Bloqueando") ~= true
				and jugador:GetAttribute("Montado") ~= true
			AnimacionesExtra.posarVeneno(e.personaje, e.peso, e.espasmo, e.tiempo, brazoLibre)
			e.posando = true
		elseif e.posando then
			AnimacionesExtra.posarVeneno(e.personaje, 0, 0, 0, false)
			e.posando = false
		end
		if jugador == jugadorLocal then
			pintarPantalla(e.peso, e.espasmo)
		end
	end
	for _, jugador in ipairs(acabados) do
		limpiar(jugador)
	end
end)

local function vigilar(jugador: Player)
	jugador:GetAttributeChangedSignal(Veneno.ATR_FIN):Connect(function()
		if Veneno.restante(jugador) > 0 then
			empezar(jugador)
		end
	end)
	jugador:GetAttributeChangedSignal(Veneno.ATR_GOLPE):Connect(function()
		alGolpe(jugador)
	end)
	jugador.CharacterRemoving:Connect(function()
		limpiar(jugador)
	end)
	if Veneno.restante(jugador) > 0 then
		empezar(jugador)
	end
end

Players.PlayerAdded:Connect(vigilar)
Players.PlayerRemoving:Connect(limpiar)
for _, jugador in ipairs(Players:GetPlayers()) do
	vigilar(jugador)
end
