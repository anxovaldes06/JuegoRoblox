--!strict
-- HUD RPG: Nivel, XP, Oro, Vida, Estamina, Defensa, Fuerza, Materiales y Mision activa.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = script.Parent :: ScreenGui

if gui:GetAttribute("Construido") then
	return
end
gui:SetAttribute("Construido", true)

-- Eliminar cualquier panel o boton de Rebirth sin uso
local panelRebirth = playerGui:FindFirstChild("PanelRebirth")
if panelRebirth then
	panelRebirth:Destroy()
end
playerGui.ChildAdded:Connect(function(child)
	if child.Name == "PanelRebirth" then
		child:Destroy()
	end
end)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ProgresoActualizado = Remotes:WaitForChild("ProgresoActualizado") :: RemoteEvent
local SubirNivel = Remotes:WaitForChild("SubirNivel") :: RemoteEvent
local Aviso = Remotes:WaitForChild("Aviso") :: RemoteEvent
local UsarPocion = Remotes:WaitForChild("UsarPocion") :: RemoteEvent

local FUENTE_BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local FUENTE_MED = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.SemiBold)

local C_FONDO = Color3.fromRGB(16, 18, 26)
local C_TARJETA = Color3.fromRGB(24, 28, 40)
local C_BORDE = Color3.fromRGB(64, 74, 102)
local C_ORO = Color3.fromRGB(255, 208, 86)
local C_VIDA_1 = Color3.fromRGB(236, 86, 92)
local C_VIDA_2 = Color3.fromRGB(178, 44, 54)
local C_XP_1 = Color3.fromRGB(86, 204, 255)
local C_XP_2 = Color3.fromRGB(56, 118, 255)
local C_EST_1 = Color3.fromRGB(92, 236, 152)
local C_EST_2 = Color3.fromRGB(40, 176, 108)
local C_TEXTO = Color3.fromRGB(240, 244, 255)
local C_SUB = Color3.fromRGB(164, 176, 204)

local function estiloPanel(frame: GuiObject, radio: number, colorBorde: Color3?)
	frame.BackgroundColor3 = C_FONDO
	frame.BackgroundTransparency = 0.12
	frame.BorderSizePixel = 0

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radio)
	c.Parent = frame

	local s = Instance.new("UIStroke")
	s.Color = colorBorde or C_BORDE
	s.Thickness = 1.6
	s.Transparency = 0.25
	s.Parent = frame
end

local function crearTexto(parent: Instance, txt: string, fuente: Font, color: Color3, size: UDim2, pos: UDim2, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = txt
	l.FontFace = fuente
	l.TextColor3 = color
	l.TextScaled = true
	l.Size = size
	l.Position = pos
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	l.Parent = parent
	return l
end

--------------------------------------------------------------------------------
-- Panel Principal Izquierdo (Perfil RPG)
--------------------------------------------------------------------------------

local panelStats = Instance.new("Frame")
panelStats.Name = "PanelEstadisticas"
panelStats.Position = UDim2.fromOffset(18, 18)
panelStats.Size = UDim2.fromOffset(274, 274)
panelStats.Parent = gui
estiloPanel(panelStats, 14)

local pad = Instance.new("UIPadding")
pad.PaddingLeft = UDim.new(0, 14)
pad.PaddingRight = UDim.new(0, 14)
pad.PaddingTop = UDim.new(0, 12)
pad.PaddingBottom = UDim.new(0, 12)
pad.Parent = panelStats

-- Cabecera Nivel + Insignia
local insignia = Instance.new("Frame")
insignia.Size = UDim2.fromOffset(34, 34)
insignia.BackgroundColor3 = C_ORO
insignia.BorderSizePixel = 0
insignia.Parent = panelStats
local ci = Instance.new("UICorner")
ci.CornerRadius = UDim.new(0, 9)
ci.Parent = insignia
local si = Instance.new("UIStroke")
si.Color = Color3.fromRGB(255, 240, 180)
si.Thickness = 1.5
si.Parent = insignia

local lblNivelNum = crearTexto(insignia, "1", FUENTE_BOLD, Color3.fromRGB(30, 22, 8), UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), Enum.TextXAlignment.Center)
local lblNivelTitulo = crearTexto(panelStats, "NIVEL 1", FUENTE_BOLD, C_TEXTO, UDim2.new(1, -44, 0, 20), UDim2.fromOffset(44, 0))
local lblXPTexto = crearTexto(panelStats, "XP 0 / 100", FUENTE_MED, C_SUB, UDim2.new(1, -44, 0, 14), UDim2.fromOffset(44, 20))

-- Barra de XP
local bgXP = Instance.new("Frame")
bgXP.Position = UDim2.fromOffset(0, 40)
bgXP.Size = UDim2.new(1, 0, 0, 9)
bgXP.BackgroundColor3 = C_TARJETA
bgXP.BorderSizePixel = 0
bgXP.Parent = panelStats
local cxp1 = Instance.new("UICorner")
cxp1.CornerRadius = UDim.new(1, 0)
cxp1.Parent = bgXP

local fillXP = Instance.new("Frame")
fillXP.Size = UDim2.fromScale(0, 1)
fillXP.BackgroundColor3 = Color3.new(1, 1, 1)
fillXP.BorderSizePixel = 0
fillXP.Parent = bgXP
local cxp2 = Instance.new("UICorner")
cxp2.CornerRadius = UDim.new(1, 0)
cxp2.Parent = fillXP
local gradXP = Instance.new("UIGradient")
gradXP.Color = ColorSequence.new(C_XP_1, C_XP_2)
gradXP.Parent = fillXP

-- Tarjetas de Oro, Fuerza y Defensa
local function miniTarjeta3(xScale: number, titulo: string, colorValor: Color3): TextLabel
	local box = Instance.new("Frame")
	box.Position = UDim2.new(xScale, 0, 0, 56)
	box.Size = UDim2.new(0.315, 0, 0, 42)
	box.BackgroundColor3 = C_TARJETA
	box.BorderSizePixel = 0
	box.Parent = panelStats
	local cb = Instance.new("UICorner")
	cb.CornerRadius = UDim.new(0, 8)
	cb.Parent = box

	crearTexto(box, titulo, FUENTE_MED, C_SUB, UDim2.new(1, -10, 0, 13), UDim2.fromOffset(6, 4))
	return crearTexto(box, "0", FUENTE_BOLD, colorValor, UDim2.new(1, -10, 0, 20), UDim2.fromOffset(6, 18))
end

local lblOro = miniTarjeta3(0, "ORO", C_ORO)
local lblFuerza = miniTarjeta3(0.342, "FUERZA", Color3.fromRGB(255, 134, 114))
local lblDefensa = miniTarjeta3(0.684, "DEFENSA", Color3.fromRGB(116, 184, 255))

-- Barra de Vida
local lblVida = crearTexto(panelStats, "VIDA 100 / 100", FUENTE_MED, C_VIDA_1, UDim2.new(1, 0, 0, 15), UDim2.fromOffset(0, 106))

local bgVida = Instance.new("Frame")
bgVida.Position = UDim2.fromOffset(0, 123)
bgVida.Size = UDim2.new(1, 0, 0, 10)
bgVida.BackgroundColor3 = C_TARJETA
bgVida.BorderSizePixel = 0
bgVida.Parent = panelStats
local cv1 = Instance.new("UICorner")
cv1.CornerRadius = UDim.new(1, 0)
cv1.Parent = bgVida

local fillVida = Instance.new("Frame")
fillVida.Size = UDim2.fromScale(1, 1)
fillVida.BackgroundColor3 = Color3.new(1, 1, 1)
fillVida.BorderSizePixel = 0
fillVida.Parent = bgVida
local cv2 = Instance.new("UICorner")
cv2.CornerRadius = UDim.new(1, 0)
cv2.Parent = fillVida
local gradVida = Instance.new("UIGradient")
gradVida.Color = ColorSequence.new(C_VIDA_1, C_VIDA_2)
gradVida.Parent = fillVida

-- Barra de Estamina
local lblEstamina = crearTexto(panelStats, "ESTAMINA 110 / 110", FUENTE_MED, C_EST_1, UDim2.new(1, 0, 0, 15), UDim2.fromOffset(0, 140))

local bgEst = Instance.new("Frame")
bgEst.Position = UDim2.fromOffset(0, 157)
bgEst.Size = UDim2.new(1, 0, 0, 10)
bgEst.BackgroundColor3 = C_TARJETA
bgEst.BorderSizePixel = 0
bgEst.Parent = panelStats
local ce1 = Instance.new("UICorner")
ce1.CornerRadius = UDim.new(1, 0)
ce1.Parent = bgEst

local fillEst = Instance.new("Frame")
fillEst.Size = UDim2.fromScale(1, 1)
fillEst.BackgroundColor3 = Color3.new(1, 1, 1)
fillEst.BorderSizePixel = 0
fillEst.Parent = bgEst
local ce2 = Instance.new("UICorner")
ce2.CornerRadius = UDim.new(1, 0)
ce2.Parent = fillEst
local gradEst = Instance.new("UIGradient")
gradEst.Color = ColorSequence.new(C_EST_1, C_EST_2)
gradEst.Parent = fillEst

-- Fila de Recursos recolectados
local boxMat = Instance.new("Frame")
boxMat.Position = UDim2.fromOffset(0, 176)
boxMat.Size = UDim2.new(1, 0, 0, 40)
boxMat.BackgroundColor3 = C_TARJETA
boxMat.BorderSizePixel = 0
boxMat.Parent = panelStats
local cm = Instance.new("UICorner")
cm.CornerRadius = UDim.new(0, 9)
cm.Parent = boxMat

crearTexto(boxMat, "RECURSOS", FUENTE_MED, C_SUB, UDim2.new(1, -12, 0, 13), UDim2.fromOffset(8, 3))
local lblMateriales = crearTexto(boxMat, "TELA 0  |  CUARZO 0  |  SAVIA 0", FUENTE_BOLD, Color3.fromRGB(190, 232, 206), UDim2.new(1, -12, 0, 18), UDim2.fromOffset(8, 18))

-- Indicador de controles de combate
local lblControles = crearTexto(panelStats, "Click Izq: Atacar  |  Click Der: Escudo", FUENTE_MED, C_SUB, UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 224), Enum.TextXAlignment.Center)

--------------------------------------------------------------------------------
-- Inventario rapido: Pociones de Curacion (boton en pantalla o tecla Q)
--------------------------------------------------------------------------------

local C_POCION = Color3.fromRGB(226, 78, 92)

local botonPocion = Instance.new("TextButton")
botonPocion.Name = "BotonPocion"
botonPocion.Text = ""
botonPocion.AutoButtonColor = false
botonPocion.Position = UDim2.fromOffset(18, 356) -- bajo el boton ATRIBUTOS (PanelAtributos, y=300)
botonPocion.Size = UDim2.fromOffset(274, 56)
botonPocion.ClipsDescendants = true
botonPocion.Parent = gui
estiloPanel(botonPocion, 14, C_POCION)

-- Frasco dibujado con marcos: cuerpo con liquido, cuello y corcho
local frasco = Instance.new("Frame")
frasco.Name = "Frasco"
frasco.BackgroundTransparency = 1
frasco.Position = UDim2.fromOffset(12, 7)
frasco.Size = UDim2.fromOffset(34, 42)
frasco.Parent = botonPocion

local cuerpoFrasco = Instance.new("Frame")
cuerpoFrasco.Position = UDim2.fromOffset(2, 14)
cuerpoFrasco.Size = UDim2.fromOffset(30, 28)
cuerpoFrasco.BackgroundColor3 = Color3.fromRGB(190, 220, 235)
cuerpoFrasco.BackgroundTransparency = 0.35
cuerpoFrasco.BorderSizePixel = 0
cuerpoFrasco.Parent = frasco
local ccf = Instance.new("UICorner")
ccf.CornerRadius = UDim.new(0.45, 0)
ccf.Parent = cuerpoFrasco

local liquidoFrasco = Instance.new("Frame")
liquidoFrasco.Name = "Liquido"
liquidoFrasco.AnchorPoint = Vector2.new(0.5, 1)
liquidoFrasco.Position = UDim2.new(0.5, 0, 1, -2)
liquidoFrasco.Size = UDim2.new(1, -6, 0.7, 0)
liquidoFrasco.BackgroundColor3 = C_POCION
liquidoFrasco.BorderSizePixel = 0
liquidoFrasco.Parent = cuerpoFrasco
local clf = Instance.new("UICorner")
clf.CornerRadius = UDim.new(0.45, 0)
clf.Parent = liquidoFrasco

local cuelloFrasco = Instance.new("Frame")
cuelloFrasco.Position = UDim2.fromOffset(11, 5)
cuelloFrasco.Size = UDim2.fromOffset(12, 11)
cuelloFrasco.BackgroundColor3 = Color3.fromRGB(190, 220, 235)
cuelloFrasco.BackgroundTransparency = 0.35
cuelloFrasco.BorderSizePixel = 0
cuelloFrasco.Parent = frasco

local corchoFrasco = Instance.new("Frame")
corchoFrasco.Position = UDim2.fromOffset(10, 0)
corchoFrasco.Size = UDim2.fromOffset(14, 7)
corchoFrasco.BackgroundColor3 = Color3.fromRGB(150, 106, 66)
corchoFrasco.BorderSizePixel = 0
corchoFrasco.Parent = frasco
local ccc = Instance.new("UICorner")
ccc.CornerRadius = UDim.new(0, 3)
ccc.Parent = corchoFrasco

crearTexto(botonPocion, "POCIONES DE CURACION", FUENTE_MED, C_SUB, UDim2.new(1, -170, 0, 12), UDim2.fromOffset(58, 7))
local lblPocionCant = crearTexto(botonPocion, "x 0", FUENTE_BOLD, C_TEXTO, UDim2.fromOffset(70, 26), UDim2.fromOffset(58, 22))
local lblPocionTecla = crearTexto(botonPocion, "[Q] CURAR", FUENTE_BOLD, C_POCION, UDim2.fromOffset(104, 22), UDim2.new(1, -116, 0, 17), Enum.TextXAlignment.Right)

-- Velo de enfriamiento: se encoge de izquierda a derecha durante el cooldown del servidor
local velo = Instance.new("Frame")
velo.Name = "VeloEnfriamiento"
velo.AnchorPoint = Vector2.new(1, 0)
velo.Position = UDim2.fromScale(1, 0)
velo.Size = UDim2.fromScale(0, 1)
velo.BackgroundColor3 = Color3.fromRGB(10, 12, 18)
velo.BackgroundTransparency = 0.35
velo.BorderSizePixel = 0
velo.ZIndex = 5
velo.Parent = botonPocion

--------------------------------------------------------------------------------
-- Panel Superior Central de Mision
--------------------------------------------------------------------------------

local panelMision = Instance.new("Frame")
panelMision.Name = "PanelMision"
panelMision.AnchorPoint = Vector2.new(0.5, 0)
panelMision.Position = UDim2.new(0.5, 0, 0, 18)
panelMision.Size = UDim2.fromOffset(330, 68)
panelMision.Parent = gui
estiloPanel(panelMision, 14, Color3.fromRGB(92, 108, 150))

local lblMisionTag = crearTexto(panelMision, "MISION ACTUAL", FUENTE_MED, C_ORO, UDim2.new(1, -20, 0, 14), UDim2.fromOffset(10, 7), Enum.TextXAlignment.Center)
local lblMisionNombre = crearTexto(panelMision, "Sin mision activa", FUENTE_BOLD, C_TEXTO, UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 22), Enum.TextXAlignment.Center)
local lblMisionProg = crearTexto(panelMision, "Habla con el Mercader o Cazador", FUENTE_MED, C_SUB, UDim2.new(1, -20, 0, 16), UDim2.fromOffset(10, 44), Enum.TextXAlignment.Center)

--------------------------------------------------------------------------------
-- Avisos y Banner de Subida de Nivel
--------------------------------------------------------------------------------

local lblAviso = Instance.new("TextLabel")
lblAviso.Name = "AvisoFlotante"
lblAviso.AnchorPoint = Vector2.new(0.5, 0)
lblAviso.Position = UDim2.new(0.5, 0, 0, 94)
lblAviso.Size = UDim2.fromOffset(440, 26)
lblAviso.BackgroundTransparency = 1
lblAviso.FontFace = FUENTE_BOLD
lblAviso.Text = ""
lblAviso.TextColor3 = Color3.fromRGB(220, 240, 255)
lblAviso.TextStrokeTransparency = 0.15
lblAviso.TextStrokeColor3 = Color3.new(0, 0, 0)
lblAviso.TextScaled = true
lblAviso.TextTransparency = 1
lblAviso.Parent = gui

local bannerNivel = Instance.new("TextLabel")
bannerNivel.Name = "BannerSubidaNivel"
bannerNivel.AnchorPoint = Vector2.new(0.5, 0.5)
bannerNivel.Position = UDim2.new(0.5, 0, 0.34, 0)
bannerNivel.Size = UDim2.fromOffset(460, 64)
bannerNivel.BackgroundTransparency = 1
bannerNivel.FontFace = FUENTE_BOLD
bannerNivel.Text = ""
bannerNivel.TextColor3 = C_ORO
bannerNivel.TextStrokeTransparency = 0
bannerNivel.TextStrokeColor3 = Color3.new(0, 0, 0)
bannerNivel.TextScaled = true
bannerNivel.TextTransparency = 1
bannerNivel.Parent = gui

--------------------------------------------------------------------------------
-- Conexion de Datos
--------------------------------------------------------------------------------

local leaderstats = player:WaitForChild("leaderstats")
local vNivel = leaderstats:WaitForChild("Nivel") :: IntValue
local vOro = leaderstats:WaitForChild("Oro") :: IntValue
local vFuerza = leaderstats:WaitForChild("Fuerza") :: IntValue
local vXP = leaderstats:WaitForChild("XP") :: IntValue

local perfil = player:WaitForChild("Perfil") :: Folder
local vDefensa = perfil:WaitForChild("Defensa") :: IntValue
local vSavia = perfil:WaitForChild("Savia") :: IntValue
local vCuarzo = perfil:WaitForChild("Cuarzo") :: IntValue
local vTela = perfil:WaitForChild("Tela") :: IntValue
local vPociones = perfil:WaitForChild("Pociones") :: IntValue

local function actualizarPociones()
	local n = vPociones.Value
	lblPocionCant.Text = "x " .. tostring(n)
	lblPocionCant.TextColor3 = if n > 0 then C_TEXTO else C_SUB
	lblPocionTecla.TextColor3 = if n > 0 then C_POCION else C_SUB
	liquidoFrasco.BackgroundColor3 = if n > 0 then C_POCION else Color3.fromRGB(96, 100, 112)
end

local function actualizarStats()
	local nivel = vNivel.Value
	local metaXP = nivel * 100
	lblNivelNum.Text = tostring(nivel)
	lblNivelTitulo.Text = "NIVEL " .. tostring(nivel)
	lblXPTexto.Text = string.format("XP %d / %d", vXP.Value, metaXP)
	lblOro.Text = tostring(vOro.Value)
	lblFuerza.Text = tostring(vFuerza.Value)
	lblDefensa.Text = tostring(vDefensa.Value)
	lblMateriales.Text = string.format("TELA %d  |  CUARZO %d  |  SAVIA %d", vTela.Value, vCuarzo.Value, vSavia.Value)

	local frac = if metaXP > 0 then math.clamp(vXP.Value / metaXP, 0, 1) else 0
	TweenService:Create(fillXP, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(frac, 1) }):Play()
end

local function actualizarEstamina()
	local maxEst = (player:GetAttribute("EstaminaMaxima") :: number?) or 110
	local actEst = (player:GetAttribute("EstaminaActual") :: number?) or maxEst
	lblEstamina.Text = string.format("ESTAMINA %d / %d", actEst, maxEst)
	local frac = if maxEst > 0 then math.clamp(actEst / maxEst, 0, 1) else 1
	TweenService:Create(fillEst, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(frac, 1) }):Play()
end

local function actualizarEstadoEscudo()
	local bloqueando = player:GetAttribute("Bloqueando") == true
	if bloqueando then
		lblControles.Text = "ESCUDO ACTIVO (BLOQUEANDO)"
		lblControles.TextColor3 = C_ORO
	else
		lblControles.Text = "Click Izq: Atacar  |  Click Der: Escudo"
		lblControles.TextColor3 = C_SUB
	end
end

local conexionVida: RBXScriptConnection? = nil
local conexionMaxVida: RBXScriptConnection? = nil

local function vincularHumanoid(character: Model)
	if conexionVida then
		conexionVida:Disconnect()
		conexionVida = nil
	end
	if conexionMaxVida then
		conexionMaxVida:Disconnect()
		conexionMaxVida = nil
	end
	local hum = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then
		return
	end
	local function refrescarVida()
		local act = math.max(0, math.ceil(hum.Health))
		local max = math.max(1, math.ceil(hum.MaxHealth))
		lblVida.Text = string.format("VIDA %d / %d", act, max)
		local frac = math.clamp(act / max, 0, 1)
		TweenService:Create(fillVida, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(frac, 1) }):Play()
	end
	refrescarVida()
	conexionVida = hum.HealthChanged:Connect(refrescarVida)
	conexionMaxVida = hum:GetPropertyChangedSignal("MaxHealth"):Connect(refrescarVida)
end

local function mostrarAviso(txt: string)
	if txt == "" then
		return
	end
	lblAviso.Text = txt
	lblAviso.TextTransparency = 0
	task.delay(2.5, function()
		if lblAviso.Text == txt then
			TweenService:Create(lblAviso, TweenInfo.new(0.45), { TextTransparency = 1 }):Play()
		end
	end)
end

actualizarStats()
actualizarEstamina()
actualizarEstadoEscudo()
actualizarPociones()
vPociones.Changed:Connect(actualizarPociones)

vNivel.Changed:Connect(actualizarStats)
vOro.Changed:Connect(actualizarStats)
vFuerza.Changed:Connect(actualizarStats)
vXP.Changed:Connect(actualizarStats)
vDefensa.Changed:Connect(actualizarStats)
vSavia.Changed:Connect(actualizarStats)
vCuarzo.Changed:Connect(actualizarStats)
vTela.Changed:Connect(actualizarStats)

player:GetAttributeChangedSignal("EstaminaActual"):Connect(actualizarEstamina)
player:GetAttributeChangedSignal("EstaminaMaxima"):Connect(actualizarEstamina)
player:GetAttributeChangedSignal("Bloqueando"):Connect(actualizarEstadoEscudo)

player.CharacterAdded:Connect(vincularHumanoid)
if player.Character then
	vincularHumanoid(player.Character)
end

ProgresoActualizado.OnClientEvent:Connect(function(datos)
	if type(datos) ~= "table" then
		return
	end
	if datos.mision then
		lblMisionTag.Text = "MISION: " .. string.upper(tostring(datos.mision))
		lblMisionNombre.Text = tostring(datos.titulo or "")
		lblMisionProg.Text = string.format("Progreso: %d / %d", datos.progreso or 0, datos.meta or 0)
		lblMisionProg.TextColor3 = C_ORO
	else
		lblMisionTag.Text = "MISION ACTUAL"
		lblMisionNombre.Text = "Sin mision activa"
		lblMisionProg.Text = "Habla con el Mercader o Cazador"
		lblMisionProg.TextColor3 = C_SUB
	end
	if type(datos.mensaje) == "string" and datos.mensaje ~= "" then
		mostrarAviso(datos.mensaje)
	end
end)

Aviso.OnClientEvent:Connect(mostrarAviso)

--------------------------------------------------------------------------------
-- Pociones: uso (boton o tecla Q) y feedback visual/sonoro de curacion
--------------------------------------------------------------------------------

local ultimoIntentoPocion = 0

-- El servidor valida todo (vivo, pociones, vida no llena, cooldown); aqui solo se pide el uso
local function intentarUsarPocion()
	local ahora = os.clock()
	if ahora - ultimoIntentoPocion < 0.3 then
		return
	end
	ultimoIntentoPocion = ahora
	UsarPocion:FireServer()
end

botonPocion.Activated:Connect(intentarUsarPocion)

UserInputService.InputBegan:Connect(function(input: InputObject, procesado: boolean)
	if not procesado and input.KeyCode == Enum.KeyCode.Q then
		intentarUsarPocion()
	end
end)

local destelloCuracion = Instance.new("Frame")
destelloCuracion.Name = "DestelloCuracion"
destelloCuracion.Size = UDim2.fromScale(1, 1)
destelloCuracion.BackgroundColor3 = Color3.fromRGB(90, 255, 150)
destelloCuracion.BackgroundTransparency = 1
destelloCuracion.BorderSizePixel = 0
destelloCuracion.ZIndex = 0
destelloCuracion.Active = false
destelloCuracion.Parent = gui

local function sonidoCuracion()
	local s = Instance.new("Sound")
	s.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	s.Volume = 0.55
	s.PlaybackSpeed = 1.35
	s.Parent = gui
	s:Play()
	Debris:AddItem(s, 2)
	task.delay(0.12, function()
		local s2 = Instance.new("Sound")
		s2.SoundId = "rbxasset://sounds/electronicpingshort.wav"
		s2.Volume = 0.5
		s2.PlaybackSpeed = 1.9
		s2.Parent = gui
		s2:Play()
		Debris:AddItem(s2, 2)
	end)
end

local function particulasCuracion()
	local char = player.Character
	local raiz = char and char:FindFirstChild("HumanoidRootPart")
	if not raiz or not raiz:IsA("BasePart") then
		return
	end
	local e = Instance.new("ParticleEmitter")
	e.Name = "CuracionLocal"
	e.Rate = 0
	e.Lifetime = NumberRange.new(0.8, 1.3)
	e.Speed = NumberRange.new(3, 7)
	e.SpreadAngle = Vector2.new(70, 70)
	e.EmissionDirection = Enum.NormalId.Top
	e.Acceleration = Vector3.new(0, 4, 0)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	e.Color = ColorSequence.new(Color3.fromRGB(150, 255, 190), Color3.fromRGB(70, 220, 130))
	e.LightEmission = 0.8
	e.Transparency = NumberSequence.new(0.1, 1)
	e.Parent = raiz
	e:Emit(26)
	Debris:AddItem(e, 2)
end

UsarPocion.OnClientEvent:Connect(function(datos: any)
	if type(datos) ~= "table" then
		return
	end
	local curado = if type(datos.curado) == "number" then datos.curado else 0

	-- Velo de enfriamiento del boton (2 s, igual que el servidor)
	velo.Size = UDim2.fromScale(1, 1)
	TweenService:Create(velo, TweenInfo.new(2, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(0, 1) }):Play()

	-- Destello verde en pantalla
	destelloCuracion.BackgroundTransparency = 0.78
	TweenService:Create(destelloCuracion, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()

	-- Texto flotante "+HP" junto a la barra de vida
	local flotante = crearTexto(panelStats, string.format("+%d HP", curado), FUENTE_BOLD, Color3.fromRGB(110, 255, 160), UDim2.fromOffset(90, 18), UDim2.fromOffset(180, 100), Enum.TextXAlignment.Right)
	flotante.TextStrokeTransparency = 0.35
	TweenService:Create(flotante, TweenInfo.new(1.1, Enum.EasingStyle.Quad), {
		Position = UDim2.fromOffset(180, 80),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(flotante, 1.3)

	sonidoCuracion()
	particulasCuracion()
end)

SubirNivel.OnClientEvent:Connect(function(nivel: number, puntos: number?)
	local extra = if type(puntos) == "number" and puntos > 0 then string.format(" (+%d Punto de Atributo)", puntos) else ""
	bannerNivel.Text = string.format("SUBISTE A NIVEL %d!%s", nivel, extra)
	bannerNivel.TextTransparency = 0
	bannerNivel.Size = UDim2.fromOffset(340, 46)
	TweenService:Create(bannerNivel, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(480, 66),
	}):Play()
	task.delay(2.6, function()
		TweenService:Create(bannerNivel, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
	end)
end)