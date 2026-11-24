--!strict
-- Menu Principal: Tienda, Pase de Batalla y Ajustes (Audio y Video).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = script.Parent :: ScreenGui

if gui:GetAttribute("Construido") then
	return
end
gui:SetAttribute("Construido", true)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AbrirTienda = Remotes:WaitForChild("AbrirTienda") :: RemoteEvent
local CatalogoTienda = Remotes:WaitForChild("CatalogoTienda") :: RemoteEvent
local Comprar = Remotes:WaitForChild("Comprar") :: RemoteEvent
local PedirCatalogo = Remotes:WaitForChild("PedirCatalogo") :: RemoteEvent
local PedirPase = Remotes:WaitForChild("PedirPase") :: RemoteEvent
local ReclamarPase = Remotes:WaitForChild("ReclamarPase") :: RemoteEvent
local EstadoPase = Remotes:WaitForChild("EstadoPase") :: RemoteEvent

local FUENTE_BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local FUENTE_MED = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.SemiBold)

local C_FONDO = Color3.fromRGB(16, 18, 26)
local C_TARJETA = Color3.fromRGB(26, 30, 44)
local C_BORDE = Color3.fromRGB(70, 82, 114)
local C_ORO = Color3.fromRGB(255, 208, 86)
local C_AZUL = Color3.fromRGB(110, 186, 255)
local C_VERDE = Color3.fromRGB(84, 214, 132)
local C_TEXTO = Color3.fromRGB(240, 244, 255)
local C_SUB = Color3.fromRGB(164, 176, 204)

local function redondear(inst: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = inst
end

local function borde(inst: Instance, color: Color3, grosor: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = grosor
	s.Parent = inst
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

local function crearBoton(parent: Instance, txt: string, pos: UDim2, size: UDim2, colorBg: Color3, colorTxt: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Position = pos
	b.Size = size
	b.BackgroundColor3 = colorBg
	b.BorderSizePixel = 0
	b.FontFace = FUENTE_BOLD
	b.Text = txt
	b.TextColor3 = colorTxt
	b.TextScaled = true
	b.AutoButtonColor = true
	b.Parent = parent
	redondear(b, 8)
	return b
end

--------------------------------------------------------------------------------
-- Boton Superior Derecho para abrir el Menu
--------------------------------------------------------------------------------

local btnMenu = crearBoton(gui, "MENU [M]", UDim2.new(1, -138, 0, 18), UDim2.fromOffset(120, 38), C_FONDO, C_ORO)
btnMenu.AnchorPoint = Vector2.new(0, 0)
btnMenu.BackgroundTransparency = 0.08
btnMenu.ZIndex = 20
borde(btnMenu, C_BORDE, 1.6)

--------------------------------------------------------------------------------
-- Ventana Principal del Menu
--------------------------------------------------------------------------------

local ventana = Instance.new("Frame")
ventana.Name = "VentanaMenu"
ventana.AnchorPoint = Vector2.new(0.5, 0.5)
ventana.Position = UDim2.fromScale(0.5, 0.5)
ventana.Size = UDim2.fromOffset(560, 440)
ventana.BackgroundColor3 = C_FONDO
ventana.BackgroundTransparency = 0.05
ventana.BorderSizePixel = 0
ventana.Visible = false
ventana.ZIndex = 30
ventana.Parent = gui
redondear(ventana, 16)
borde(ventana, C_BORDE, 2)

local lblTitulo = crearTexto(ventana, "MENU PRINCIPAL", FUENTE_BOLD, C_ORO, UDim2.new(0.5, 0, 0, 26), UDim2.fromOffset(18, 12))

local btnCerrar = crearBoton(ventana, "X", UDim2.new(1, -46, 0, 12), UDim2.fromOffset(32, 28), Color3.fromRGB(205, 74, 74), Color3.new(1, 1, 1))
btnCerrar.ZIndex = 32

-- Barra de Pestanas Principales: TIENDA | PASE | AJUSTES
local barraTabs = Instance.new("Frame")
barraTabs.BackgroundTransparency = 1
barraTabs.Position = UDim2.fromOffset(18, 48)
barraTabs.Size = UDim2.new(1, -36, 0, 36)
barraTabs.ZIndex = 31
barraTabs.Parent = ventana

local tabTienda = crearBoton(barraTabs, "TIENDA", UDim2.new(0, 0, 0, 0), UDim2.new(0.32, 0, 1, 0), C_ORO, Color3.fromRGB(28, 20, 8))
local tabPase = crearBoton(barraTabs, "PASE", UDim2.new(0.34, 0, 0, 0), UDim2.new(0.32, 0, 1, 0), C_TARJETA, C_TEXTO)
local tabAjustes = crearBoton(barraTabs, "AJUSTES", UDim2.new(0.68, 0, 0, 0), UDim2.new(0.32, 0, 1, 0), C_TARJETA, C_TEXTO)

local contenedor = Instance.new("Frame")
contenedor.BackgroundTransparency = 1
contenedor.Position = UDim2.fromOffset(18, 94)
contenedor.Size = UDim2.new(1, -36, 1, -110)
contenedor.ZIndex = 31
contenedor.Parent = ventana

local function crearPagina(): Frame
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromScale(1, 1)
	f.Visible = false
	f.ZIndex = 31
	f.Parent = contenedor
	return f
end

local pagTienda = crearPagina()
local pagPase = crearPagina()
local pagAjustes = crearPagina()

--------------------------------------------------------------------------------
-- 1. PAGINA DE TIENDA
--------------------------------------------------------------------------------

local lblOroTienda = crearTexto(pagTienda, "ORO DISPONIBLE: 0", FUENTE_BOLD, C_ORO, UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 0))

local scrollTienda = Instance.new("ScrollingFrame")
scrollTienda.BackgroundTransparency = 1
scrollTienda.BorderSizePixel = 0
scrollTienda.Position = UDim2.fromOffset(0, 28)
scrollTienda.Size = UDim2.new(1, 0, 1, -28)
scrollTienda.ScrollBarThickness = 5
scrollTienda.ScrollBarImageColor3 = C_ORO
scrollTienda.ZIndex = 32
scrollTienda.Parent = pagTienda

local layoutTienda = Instance.new("UIListLayout")
layoutTienda.Padding = UDim.new(0, 8)
layoutTienda.Parent = scrollTienda

local function renderTienda(datos: any)
	if type(datos) ~= "table" then
		return
	end
	lblOroTienda.Text = string.format("ORO DISPONIBLE: %d", datos.oro or 0)

	for _, c in ipairs(scrollTienda:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end

	local totalAlto = 0
	for _, item in ipairs(datos.items or {}) do
		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, -8, 0, 64)
		card.BackgroundColor3 = C_TARJETA
		card.BorderSizePixel = 0
		card.ZIndex = 32
		card.Parent = scrollTienda
		redondear(card, 10)
		borde(card, C_BORDE, 1)

		crearTexto(card, tostring(item.nombre), FUENTE_BOLD, C_TEXTO, UDim2.new(0.62, 0, 0, 20), UDim2.fromOffset(12, 6))
		crearTexto(card, tostring(item.detalle), FUENTE_MED, C_SUB, UDim2.new(0.65, 0, 0, 15), UDim2.fromOffset(12, 27))
		crearTexto(card, string.format("Coste: %d Oro", item.costoOro or 0), FUENTE_BOLD, C_ORO, UDim2.new(0.65, 0, 0, 15), UDim2.fromOffset(12, 44))

		local puede = item.puede == true
		local btnComp = crearBoton(
			card,
			if puede then "COMPRAR" else "SIN ORO",
			UDim2.new(1, -118, 0.5, -17),
			UDim2.fromOffset(106, 34),
			if puede then C_ORO else Color3.fromRGB(68, 72, 88),
			if puede then Color3.fromRGB(28, 20, 8) else C_SUB
		)
		btnComp.ZIndex = 33
		btnComp.Active = puede
		if puede then
			btnComp.Activated:Connect(function()
				Comprar:FireServer(item.id)
			end)
		end
		totalAlto += 72
	end
	scrollTienda.CanvasSize = UDim2.fromOffset(0, totalAlto)
end

--------------------------------------------------------------------------------
-- 2. PAGINA DE PASE DE BATALLA
--------------------------------------------------------------------------------

local lblCabPase = crearTexto(pagPase, "NIVEL 1  |  RECOMPENSAS 0 / 10", FUENTE_BOLD, C_AZUL, UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 0))

-- Barra visual de progreso del Pase
local bgBarraPase = Instance.new("Frame")
bgBarraPase.Position = UDim2.fromOffset(0, 24)
bgBarraPase.Size = UDim2.new(1, 0, 0, 10)
bgBarraPase.BackgroundColor3 = C_TARJETA
bgBarraPase.BorderSizePixel = 0
bgBarraPase.ZIndex = 32
bgBarraPase.Parent = pagPase
redondear(bgBarraPase, 10)

local fillBarraPase = Instance.new("Frame")
fillBarraPase.Size = UDim2.fromScale(0, 1)
fillBarraPase.BackgroundColor3 = C_AZUL
fillBarraPase.BorderSizePixel = 0
fillBarraPase.ZIndex = 33
fillBarraPase.Parent = bgBarraPase
redondear(fillBarraPase, 10)

local scrollPase = Instance.new("ScrollingFrame")
scrollPase.BackgroundTransparency = 1
scrollPase.BorderSizePixel = 0
scrollPase.Position = UDim2.fromOffset(0, 42)
scrollPase.Size = UDim2.new(1, 0, 1, -42)
scrollPase.ScrollBarThickness = 5
scrollPase.ScrollBarImageColor3 = C_AZUL
scrollPase.ZIndex = 32
scrollPase.Parent = pagPase

local layoutPase = Instance.new("UIListLayout")
layoutPase.Padding = UDim.new(0, 8)
layoutPase.Parent = scrollPase

local function renderPase(datos: any)
	if type(datos) ~= "table" then
		return
	end
	local reclamado = datos.reclamado or 0
	local maxTiers = datos.maxTiers or 10
	lblCabPase.Text = string.format("NIVEL %d  |  RECOMPENSAS %d / %d", datos.nivel or 1, reclamado, maxTiers)
	fillBarraPase.Size = UDim2.fromScale(math.clamp(reclamado / maxTiers, 0, 1), 1)

	for _, c in ipairs(scrollPase:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end

	local totalAlto = 0
	for _, tier in ipairs(datos.tiers or {}) do
		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, -8, 0, 56)
		card.BackgroundColor3 = C_TARJETA
		card.BorderSizePixel = 0
		card.ZIndex = 32
		card.Parent = scrollPase
		redondear(card, 10)
		borde(card, C_BORDE, 1)

		crearTexto(card, string.format("Nivel de Pase %d (Requiere Nivel %d)", tier.tier, tier.requisito), FUENTE_BOLD, C_TEXTO, UDim2.new(0.65, 0, 0, 20), UDim2.fromOffset(12, 6))
		crearTexto(card, string.format("Recompensa: +%d Oro  |  +%d XP", tier.oro, tier.xp), FUENTE_MED, C_ORO, UDim2.new(0.65, 0, 0, 18), UDim2.fromOffset(12, 28))

		local est = tier.estado
		local txtBtn = if est == "disponible" then "RECLAMAR" elseif est == "reclamado" then "RECLAMADO" else "BLOQUEADO"
		local colBg = if est == "disponible" then C_VERDE elseif est == "reclamado" then Color3.fromRGB(48, 86, 68) else Color3.fromRGB(68, 72, 88)
		local colTx = if est == "disponible" then Color3.fromRGB(16, 28, 18) else C_SUB

		local btnRec = crearBoton(card, txtBtn, UDim2.new(1, -118, 0.5, -16), UDim2.fromOffset(106, 32), colBg, colTx)
		btnRec.ZIndex = 33
		btnRec.Active = est == "disponible"
		if est == "disponible" then
			btnRec.Activated:Connect(function()
				ReclamarPase:FireServer()
			end)
		end
		totalAlto += 64
	end
	scrollPase.CanvasSize = UDim2.fromOffset(0, totalAlto)
end

--------------------------------------------------------------------------------
-- 3. PAGINA DE AJUSTES (SUB-APARTADOS: AUDIO Y VIDEO)
--------------------------------------------------------------------------------

local subBarraAjustes = Instance.new("Frame")
subBarraAjustes.BackgroundTransparency = 1
subBarraAjustes.Size = UDim2.new(1, 0, 0, 32)
subBarraAjustes.ZIndex = 32
subBarraAjustes.Parent = pagAjustes

local btnSubAudio = crearBoton(subBarraAjustes, "AUDIO", UDim2.fromOffset(0, 0), UDim2.new(0.49, 0, 1, 0), C_AZUL, Color3.fromRGB(16, 24, 38))
local btnSubVideo = crearBoton(subBarraAjustes, "VIDEO", UDim2.new(0.51, 0, 0, 0), UDim2.new(0.49, 0, 1, 0), C_TARJETA, C_TEXTO)

local contAudio = Instance.new("Frame")
contAudio.BackgroundTransparency = 1
contAudio.Position = UDim2.fromOffset(0, 42)
contAudio.Size = UDim2.new(1, 0, 1, -42)
contAudio.Visible = true
contAudio.ZIndex = 32
contAudio.Parent = pagAjustes

local layoutAudio = Instance.new("UIListLayout")
layoutAudio.Padding = UDim.new(0, 10)
layoutAudio.Parent = contAudio

local contVideo = Instance.new("Frame")
contVideo.BackgroundTransparency = 1
contVideo.Position = UDim2.fromOffset(0, 42)
contVideo.Size = UDim2.new(1, 0, 1, -42)
contVideo.Visible = false
contVideo.ZIndex = 32
contVideo.Parent = pagAjustes

local layoutVideo = Instance.new("UIListLayout")
layoutVideo.Padding = UDim.new(0, 10)
layoutVideo.Parent = contVideo

local function filaAjusteSelector(padre: Instance, etiqueta: string, opciones: { string }, indiceInicial: number, alCambiar: (indice: number, valor: string) -> ())
	local fila = Instance.new("Frame")
	fila.Size = UDim2.new(1, 0, 0, 48)
	fila.BackgroundColor3 = C_TARJETA
	fila.BorderSizePixel = 0
	fila.ZIndex = 32
	fila.Parent = padre
	redondear(fila, 10)
	borde(fila, C_BORDE, 1)

	crearTexto(fila, etiqueta, FUENTE_MED, C_TEXTO, UDim2.new(0.55, 0, 1, 0), UDim2.fromOffset(14, 0))

	local idx = indiceInicial
	local btn = crearBoton(fila, opciones[idx], UDim2.new(1, -154, 0.5, -15), UDim2.fromOffset(140, 30), C_ORO, Color3.fromRGB(28, 20, 8))
	btn.ZIndex = 33

	btn.Activated:Connect(function()
		idx += 1
		if idx > #opciones then
			idx = 1
		end
		btn.Text = opciones[idx]
		alCambiar(idx, opciones[idx])
	end)
end

-- Sub-apartado AUDIO (aplica volumen real en SoundService y sonidos del juego)
local volumenGeneral = 1.0
local efectosActivos = true
local ambienteActivo = true

local function aplicarAudio()
	for _, s in ipairs(SoundService:GetDescendants()) do
		if s:IsA("Sound") then
			if s.Looped then
				s.Volume = if ambienteActivo then 0.4 * volumenGeneral else 0
			else
				s.Volume = if efectosActivos then 0.8 * volumenGeneral else 0
			end
		end
	end
	for _, s in ipairs(Workspace:GetDescendants()) do
		if s:IsA("Sound") then
			if s.Looped then
				s.Volume = if ambienteActivo then 0.4 * volumenGeneral else 0
			else
				s.Volume = if efectosActivos then 0.8 * volumenGeneral else 0
			end
		end
	end
end

filaAjusteSelector(contAudio, "Volumen General", { "100%", "75%", "50%", "25%", "SILENCIO" }, 1, function(idx)
	local niveles = { 1.0, 0.75, 0.5, 0.25, 0 }
	volumenGeneral = niveles[idx] or 1.0
	aplicarAudio()
end)

filaAjusteSelector(contAudio, "Efectos de Combate", { "ACTIVADO", "DESACTIVADO" }, 1, function(idx)
	efectosActivos = (idx == 1)
	aplicarAudio()
end)

filaAjusteSelector(contAudio, "Sonido Ambiental", { "ACTIVADO", "DESACTIVADO" }, 1, function(idx)
	ambienteActivo = (idx == 1)
	aplicarAudio()
end)

-- Sub-apartado VIDEO (aplica cambios reales en Lighting, Camera y HUD)
filaAjusteSelector(contVideo, "Sombras Globales", { "ACTIVADO", "DESACTIVADO" }, 1, function(idx)
	Lighting.GlobalShadows = (idx == 1)
end)

filaAjusteSelector(contVideo, "Iluminacion y Antorchas", { "ALTA", "BAJA" }, 1, function(idx)
	local encendidas = (idx == 1)
	Lighting.Brightness = if encendidas then 2 else 1.2
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d:IsA("PointLight") then
			d.Enabled = encendidas
		end
	end
end)

filaAjusteSelector(contVideo, "Campo de Vision (Camara)", { "NORMAL (70)", "AMPLIO (85)", "EPICO (95)" }, 1, function(idx)
	local fovs = { 70, 85, 95 }
	local cam = Workspace.CurrentCamera
	if cam then
		cam.FieldOfView = fovs[idx] or 70
	end
end)

filaAjusteSelector(contVideo, "Interfaz HUD", { "VISIBLE", "OCULTO" }, 1, function(idx)
	local hud = playerGui:FindFirstChild("HUDMisionNivel")
	if hud and hud:IsA("ScreenGui") then
		hud.Enabled = (idx == 1)
	end
end)

btnSubAudio.Activated:Connect(function()
	contAudio.Visible = true
	contVideo.Visible = false
	btnSubAudio.BackgroundColor3 = C_AZUL
	btnSubAudio.TextColor3 = Color3.fromRGB(16, 24, 38)
	btnSubVideo.BackgroundColor3 = C_TARJETA
	btnSubVideo.TextColor3 = C_TEXTO
end)

btnSubVideo.Activated:Connect(function()
	contAudio.Visible = false
	contVideo.Visible = true
	btnSubVideo.BackgroundColor3 = C_AZUL
	btnSubVideo.TextColor3 = Color3.fromRGB(16, 24, 38)
	btnSubAudio.BackgroundColor3 = C_TARJETA
	btnSubAudio.TextColor3 = C_TEXTO
end)

--------------------------------------------------------------------------------
-- Navegacion entre Pestanas Principales
--------------------------------------------------------------------------------

local function seleccionarPestana(nombre: string)
	pagTienda.Visible = (nombre == "Tienda")
	pagPase.Visible = (nombre == "Pase")
	pagAjustes.Visible = (nombre == "Ajustes")

	tabTienda.BackgroundColor3 = if nombre == "Tienda" then C_ORO else C_TARJETA
	tabTienda.TextColor3 = if nombre == "Tienda" then Color3.fromRGB(28, 20, 8) else C_TEXTO

	tabPase.BackgroundColor3 = if nombre == "Pase" then C_AZUL else C_TARJETA
	tabPase.TextColor3 = if nombre == "Pase" then Color3.fromRGB(16, 24, 38) else C_TEXTO

	tabAjustes.BackgroundColor3 = if nombre == "Ajustes" then C_VERDE else C_TARJETA
	tabAjustes.TextColor3 = if nombre == "Ajustes" then Color3.fromRGB(16, 28, 18) else C_TEXTO

	if nombre == "Tienda" then
		lblTitulo.Text = "TIENDA DE MEJORAS"
		PedirCatalogo:FireServer()
	elseif nombre == "Pase" then
		lblTitulo.Text = "PASE DE BATALLA"
		PedirPase:FireServer()
	else
		lblTitulo.Text = "AJUSTES DEL JUEGO"
	end

	ventana.Visible = true
end

btnMenu.Activated:Connect(function()
	if ventana.Visible then
		ventana.Visible = false
	else
		seleccionarPestana("Tienda")
	end
end)

btnCerrar.Activated:Connect(function()
	ventana.Visible = false
end)

tabTienda.Activated:Connect(function()
	seleccionarPestana("Tienda")
end)

tabPase.Activated:Connect(function()
	seleccionarPestana("Pase")
end)

tabAjustes.Activated:Connect(function()
	seleccionarPestana("Ajustes")
end)

UserInputService.InputBegan:Connect(function(entrada, procesado)
	if procesado then
		return
	end
	if entrada.KeyCode == Enum.KeyCode.M then
		if ventana.Visible then
			ventana.Visible = false
		else
			seleccionarPestana("Tienda")
		end
	elseif entrada.KeyCode == Enum.KeyCode.Escape and ventana.Visible then
		ventana.Visible = false
	end
end)

--------------------------------------------------------------------------------
-- Eventos del Servidor
--------------------------------------------------------------------------------

AbrirTienda.OnClientEvent:Connect(function()
	seleccionarPestana("Tienda")
end)

CatalogoTienda.OnClientEvent:Connect(renderTienda)
EstadoPase.OnClientEvent:Connect(renderPase)