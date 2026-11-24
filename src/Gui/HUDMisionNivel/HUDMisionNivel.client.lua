--!strict
-- HUD: Nivel, XP, Oro, Fuerza y estado de la mision activa.
-- Las conexiones se crean una sola vez por sesion.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ProgresoActualizado = Remotes:WaitForChild("ProgresoActualizado") :: RemoteEvent
local SubirNivel = Remotes:WaitForChild("SubirNivel") :: RemoteEvent

local FUENTE = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local FUENTE_SUAVE = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)

local gui = playerGui:WaitForChild("HUDMisionNivel")

local function panel(nombre: string, posicion: UDim2, tamano: UDim2): Frame
	local f = Instance.new("Frame")
	f.Name = nombre
	f.AnchorPoint = Vector2.new(0, 0)
	f.Position = posicion
	f.Size = tamano
	f.BackgroundColor3 = Color3.fromRGB(22, 20, 26)
	f.BackgroundTransparency = 0.18
	f.BorderSizePixel = 0
	f.Parent = gui

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = f

	local s = Instance.new("UIStroke")
	s.Color = Color3.fromRGB(0, 0, 0)
	s.Thickness = 2
	s.Transparency = 0.15
	s.Parent = f

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.PaddingTop = UDim.new(0, 9)
	pad.PaddingBottom = UDim.new(0, 9)
	pad.Parent = f

	return f
end

local function etiqueta(parent: Instance, texto: string, fuente: Font, color: Color3, tamano: UDim2, posicion: UDim2): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = texto
	l.FontFace = fuente
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextScaled = true
	l.Size = tamano
	l.Position = posicion
	l.Parent = parent
	return l
end

--------------------------------------------------------------------------------
-- Panel de estadisticas
--------------------------------------------------------------------------------

local stats = panel("Estadisticas", UDim2.fromOffset(18, 18), UDim2.fromOffset(232, 220))

local filaNivel = Instance.new("Frame")
filaNivel.BackgroundTransparency = 1
filaNivel.Size = UDim2.new(1, 0, 0, 26)
filaNivel.Parent = stats

local insignia = Instance.new("Frame")
insignia.Size = UDim2.fromOffset(26, 26)
insignia.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
insignia.BorderSizePixel = 0
insignia.Parent = filaNivel
local ci = Instance.new("UICorner"); ci.CornerRadius = UDim.new(0, 7); ci.Parent = insignia
local gi = Instance.new("UIGradient")
gi.Color = ColorSequence.new(Color3.fromRGB(255, 206, 92), Color3.fromRGB(226, 148, 40))
gi.Rotation = 90
gi.Parent = insignia
local si = Instance.new("UIStroke"); si.Color = Color3.new(0, 0, 0); si.Thickness = 2; si.Parent = insignia
local lblNivelNum = etiqueta(insignia, "1", FUENTE, Color3.fromRGB(48, 30, 8), UDim2.fromScale(1, 1), UDim2.fromScale(0, 0))
lblNivelNum.TextXAlignment = Enum.TextXAlignment.Center

local lblNivel = etiqueta(filaNivel, "NIVEL 1", FUENTE, Color3.fromRGB(255, 228, 168), UDim2.new(1, -34, 1, 0), UDim2.fromOffset(34, 0))

-- Barra de XP
local barraFondo = Instance.new("Frame")
barraFondo.Position = UDim2.fromOffset(0, 32)
barraFondo.Size = UDim2.new(1, 0, 0, 14)
barraFondo.BackgroundColor3 = Color3.fromRGB(48, 44, 56)
barraFondo.BorderSizePixel = 0
barraFondo.Parent = stats
local cb = Instance.new("UICorner"); cb.CornerRadius = UDim.new(0, 6); cb.Parent = barraFondo
local sb = Instance.new("UIStroke"); sb.Color = Color3.new(0, 0, 0); sb.Thickness = 2; sb.Transparency = 0.25; sb.Parent = barraFondo

local barraRelleno = Instance.new("Frame")
barraRelleno.Name = "Relleno"
barraRelleno.Size = UDim2.fromScale(0, 1)
barraRelleno.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
barraRelleno.BorderSizePixel = 0
barraRelleno.Parent = barraFondo
local cr = Instance.new("UICorner"); cr.CornerRadius = UDim.new(0, 6); cr.Parent = barraRelleno
local gr = Instance.new("UIGradient")
gr.Color = ColorSequence.new(Color3.fromRGB(120, 226, 255), Color3.fromRGB(72, 128, 255))
gr.Rotation = 90
gr.Parent = barraRelleno

local lblXP = etiqueta(stats, "XP 0 / 100", FUENTE_SUAVE, Color3.fromRGB(214, 226, 255), UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 50))
lblXP.TextXAlignment = Enum.TextXAlignment.Right

-- Oro y Fuerza
local lblOro = etiqueta(stats, "ORO  100", FUENTE, Color3.fromRGB(255, 214, 96), UDim2.new(0.46, 0, 0, 22), UDim2.fromOffset(0, 72))
local lblFuerza = etiqueta(stats, "FUERZA  10", FUENTE, Color3.fromRGB(255, 160, 128), UDim2.new(0.52, 0, 0, 22), UDim2.fromOffset(100, 72))
lblFuerza.TextXAlignment = Enum.TextXAlignment.Right

local lblDefensa = etiqueta(stats, "DEFENSA  1", FUENTE_SUAVE, Color3.fromRGB(186, 226, 255), UDim2.new(0.46, 0, 0, 20), UDim2.fromOffset(0, 98))
local lblAfilado = etiqueta(stats, "AFILADO  1", FUENTE_SUAVE, Color3.fromRGB(226, 214, 255), UDim2.new(0.52, 0, 0, 20), UDim2.fromOffset(100, 98))
lblAfilado.TextXAlignment = Enum.TextXAlignment.Right

local lblMateriales = etiqueta(stats, "SAVIA 0 Â· CUARZO 0 Â· TELA 0", FUENTE_SUAVE, Color3.fromRGB(198, 226, 198), UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 124))

-- Barra de estamina
local barraEstamina = Instance.new("Frame")
barraEstamina.Position = UDim2.fromOffset(0, 148)
barraEstamina.Size = UDim2.new(1, 0, 0, 10)
barraEstamina.BackgroundColor3 = Color3.fromRGB(44, 52, 48)
barraEstamina.BorderSizePixel = 0
barraEstamina.Parent = stats
local ce = Instance.new("UICorner"); ce.CornerRadius = UDim.new(0, 5); ce.Parent = barraEstamina
local se = Instance.new("UIStroke"); se.Color = Color3.new(0, 0, 0); se.Thickness = 2; se.Transparency = 0.3; se.Parent = barraEstamina

local barraEstaminaRelleno = Instance.new("Frame")
barraEstaminaRelleno.Name = "RellenoEstamina"
barraEstaminaRelleno.Size = UDim2.fromScale(1, 1)
barraEstaminaRelleno.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
barraEstaminaRelleno.BorderSizePixel = 0
barraEstaminaRelleno.Parent = barraEstamina
local cer = Instance.new("UICorner"); cer.CornerRadius = UDim.new(0, 5); cer.Parent = barraEstaminaRelleno
local ger = Instance.new("UIGradient")
ger.Color = ColorSequence.new(Color3.fromRGB(160, 255, 190), Color3.fromRGB(64, 200, 132))
ger.Rotation = 90
ger.Parent = barraEstaminaRelleno

local lblEstamina = etiqueta(stats, "ESTAMINA  110 / 110", FUENTE_SUAVE, Color3.fromRGB(198, 232, 210), UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 162))

local lblMisionTitulo = etiqueta(stats, "SIN MISIÃ“N", FUENTE_SUAVE, Color3.fromRGB(176, 172, 186), UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 188))

--------------------------------------------------------------------------------
-- Panel de mision
--------------------------------------------------------------------------------

local mision = panel("Mision", UDim2.new(0.5, 0, 0, 18), UDim2.fromOffset(300, 74))
mision.AnchorPoint = Vector2.new(0.5, 0)

local lblMisionNombre = etiqueta(mision, "Sin misiÃ³n", FUENTE, Color3.fromRGB(236, 232, 222), UDim2.new(1, 0, 0, 24), UDim2.fromOffset(0, 0))
lblMisionNombre.TextXAlignment = Enum.TextXAlignment.Center

local lblMisionProgreso = etiqueta(mision, "", FUENTE, Color3.fromRGB(255, 214, 120), UDim2.new(1, 0, 0, 24), UDim2.fromOffset(0, 26))
lblMisionProgreso.TextXAlignment = Enum.TextXAlignment.Center

local aviso = Instance.new("TextLabel")
aviso.Name = "Aviso"
aviso.BackgroundTransparency = 1
aviso.FontFace = FUENTE_SUAVE
aviso.Text = ""
aviso.TextColor3 = Color3.fromRGB(232, 240, 255)
aviso.TextStrokeTransparency = 0
aviso.TextStrokeColor3 = Color3.new(0, 0, 0)
aviso.TextScaled = true
aviso.AnchorPoint = Vector2.new(0.5, 0)
aviso.Position = UDim2.new(0.5, 0, 0, 100)
aviso.Size = UDim2.fromOffset(420, 24)
aviso.TextTransparency = 1
aviso.Parent = gui

local bannerNivel = Instance.new("TextLabel")
bannerNivel.Name = "SubidaDeNivel"
bannerNivel.BackgroundTransparency = 1
bannerNivel.FontFace = FUENTE
bannerNivel.Text = ""
bannerNivel.TextColor3 = Color3.fromRGB(255, 214, 96)
bannerNivel.TextStrokeTransparency = 0
bannerNivel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
bannerNivel.TextScaled = true
bannerNivel.AnchorPoint = Vector2.new(0.5, 0.5)
bannerNivel.Position = UDim2.new(0.5, 0, 0.38, 0)
bannerNivel.Size = UDim2.fromOffset(420, 54)
bannerNivel.TextTransparency = 1
bannerNivel.Parent = gui

--------------------------------------------------------------------------------
-- Disposicion: en pantallas estrechas (movil) la mision y los avisos bajan para
-- no montarse encima del panel de estadisticas.
--------------------------------------------------------------------------------

local function ajustarDisposicion()
	local ancho = gui.AbsoluteSize.X
	if ancho > 0 and ancho < 820 then
		mision.Position = UDim2.new(0.5, 0, 0, 246)
		mision.Size = UDim2.new(1, -36, 0, 66)
		aviso.Position = UDim2.new(0.5, 0, 0, 320)
		aviso.Size = UDim2.new(1, -36, 0, 24)
		bannerNivel.Position = UDim2.new(0.5, 0, 0.55, 0)
	else
		mision.Position = UDim2.new(0.5, 0, 0, 18)
		mision.Size = UDim2.fromOffset(300, 74)
		aviso.Position = UDim2.new(0.5, 0, 0, 100)
		aviso.Size = UDim2.fromOffset(420, 24)
		bannerNivel.Position = UDim2.new(0.5, 0, 0.38, 0)
	end
end

ajustarDisposicion()
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(ajustarDisposicion)

--------------------------------------------------------------------------------
-- Datos
--------------------------------------------------------------------------------

local leaderstats = player:WaitForChild("leaderstats")
local vNivel = leaderstats:WaitForChild("Nivel") :: IntValue
local vOro = leaderstats:WaitForChild("Oro") :: IntValue
local vFuerza = leaderstats:WaitForChild("Fuerza") :: IntValue
local vXP = leaderstats:WaitForChild("XP") :: IntValue

local perfil = player:WaitForChild("Perfil") :: Folder
local vDefensa = perfil:WaitForChild("Defensa") :: IntValue
local vAfilado = perfil:WaitForChild("Afilado") :: IntValue
local vSavia = perfil:WaitForChild("Savia") :: IntValue
local vCuarzo = perfil:WaitForChild("Cuarzo") :: IntValue
local vTela = perfil:WaitForChild("Tela") :: IntValue

local function refrescar()
	local nivel = vNivel.Value
	lblNivel.Text = "NIVEL " .. nivel
	lblNivelNum.Text = tostring(nivel)
	lblOro.Text = "ORO  " .. vOro.Value
	lblFuerza.Text = "FUERZA  " .. vFuerza.Value
	lblDefensa.Text = "DEFENSA  " .. vDefensa.Value
	lblAfilado.Text = "AFILADO  " .. vAfilado.Value
	lblMateriales.Text = string.format("SAVIA %d Â· CUARZO %d Â· TELA %d", vSavia.Value, vCuarzo.Value, vTela.Value)

	local meta = nivel * 100
	lblXP.Text = string.format("XP %d / %d", vXP.Value, meta)
	local fraccion = math.clamp(vXP.Value / meta, 0, 1)
	TweenService:Create(barraRelleno, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(fraccion, 1) }):Play()
end

local function mostrarAviso(texto: string)
	if texto == "" then
		return
	end
	aviso.Text = texto
	aviso.TextTransparency = 0
	task.delay(2.6, function()
		if aviso.Text == texto then
			TweenService:Create(aviso, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
		end
	end)
end

refrescar()
vNivel.Changed:Connect(refrescar)
vOro.Changed:Connect(refrescar)
vFuerza.Changed:Connect(refrescar)
vXP.Changed:Connect(refrescar)
vDefensa.Changed:Connect(refrescar)
vAfilado.Changed:Connect(refrescar)
vSavia.Changed:Connect(refrescar)
vCuarzo.Changed:Connect(refrescar)
vTela.Changed:Connect(refrescar)

local function refrescarEstamina()
	local maximo = player:GetAttribute("EstaminaMaxima") or 100
	local actual = player:GetAttribute("EstaminaActual") or maximo
	lblEstamina.Text = string.format("ESTAMINA  %d / %d", actual, maximo)
	local fraccion = if maximo > 0 then math.clamp(actual / maximo, 0, 1) else 1
	TweenService:Create(barraEstaminaRelleno, TweenInfo.new(0.2), { Size = UDim2.fromScale(fraccion, 1) }):Play()
end
refrescarEstamina()
player:GetAttributeChangedSignal("EstaminaActual"):Connect(refrescarEstamina)
player:GetAttributeChangedSignal("EstaminaMaxima"):Connect(refrescarEstamina)

ProgresoActualizado.OnClientEvent:Connect(function(datos)
	local misionId = datos.mision
	if misionId then
		lblMisionNombre.Text = datos.titulo
		lblMisionProgreso.Text = string.format("MisiÃ³n: %d/%d", datos.progreso, datos.meta)
		lblMisionTitulo.Text = "MISIÃ“N ACTIVA"
		lblMisionTitulo.TextColor3 = Color3.fromRGB(255, 214, 120)
	else
		lblMisionNombre.Text = "Sin misiÃ³n"
		lblMisionProgreso.Text = ""
		lblMisionTitulo.Text = "SIN MISIÃ“N"
		lblMisionTitulo.TextColor3 = Color3.fromRGB(176, 172, 186)
	end
	if datos.mensaje and datos.mensaje ~= "" then
		mostrarAviso(datos.mensaje)
	end
end)

local Aviso = Remotes:WaitForChild("Aviso") :: RemoteEvent
Aviso.OnClientEvent:Connect(mostrarAviso)

SubirNivel.OnClientEvent:Connect(function(nivel: number)
	bannerNivel.Text = "Â¡NIVEL " .. nivel .. "!"
	bannerNivel.TextTransparency = 0
	bannerNivel.Size = UDim2.fromOffset(300, 40)
	TweenService:Create(bannerNivel, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(420, 54),
	}):Play()
	task.delay(2.2, function()
		TweenService:Create(bannerNivel, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
	end)
end)
