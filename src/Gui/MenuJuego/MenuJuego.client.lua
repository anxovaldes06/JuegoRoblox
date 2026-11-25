--!strict
-- Menu Principal: Tienda, Herreria, Pase de Batalla y Ajustes (Audio y Video).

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
local AbrirHerreria = Remotes:WaitForChild("AbrirHerreria") :: RemoteEvent
local CatalogoTienda = Remotes:WaitForChild("CatalogoTienda") :: RemoteEvent
local CatalogoHerreria = Remotes:WaitForChild("CatalogoHerreria") :: RemoteEvent
local Comprar = Remotes:WaitForChild("Comprar") :: RemoteEvent
local MejorarHerreria = Remotes:WaitForChild("MejorarHerreria") :: RemoteEvent
local PedirCatalogo = Remotes:WaitForChild("PedirCatalogo") :: RemoteEvent
local PedirHerreria = Remotes:WaitForChild("PedirHerreria") :: RemoteEvent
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
local C_NARANJA = Color3.fromRGB(246, 154, 74)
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
-- Visibilidad de prompts de recoleccion segun mision activa
--------------------------------------------------------------------------------

local function actualizarPromptsRecoleccion()
	local activa = player:GetAttribute("MisionRecursosActiva") == true
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	if not mapa then
		return
	end
	for _, desc in ipairs(mapa:GetDescendants()) do
		if desc:IsA("ProximityPrompt") and desc.Name == "PromptRecolectar" then
			local modelo = desc:FindFirstAncestorOfClass("Model")
			local disponible = if modelo then (modelo:GetAttribute("Disponible") ~= false) else true
			desc.Enabled = activa and disponible
		end
	end
end

player:GetAttributeChangedSignal("MisionRecursosActiva"):Connect(actualizarPromptsRecoleccion)
task.delay(1, actualizarPromptsRecoleccion)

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
ventana.Size = UDim2.fromOffset(580, 440)
ventana.BackgroundColor3 = C_FONDO
ventana.BackgroundTransparency = 0.05
ventana.BorderSizePixel = 0
ventana.Visible = false
ventana.ZIndex = 30
ventana.Parent = gui
redondear(ventana, 16)
borde(ventana, C_BORDE, 2)

local lblTitulo = crearTexto(ventana, "MENU PRINCIPAL", FUENTE_BOLD, C_ORO, UDim2.new(0.6, 0, 0, 26), UDim2.fromOffset(18, 12))

local btnCerrar = crearBoton(ventana, "X", UDim2.new(1, -46, 0, 12), UDim2.fromOffset(32, 28), Color3.fromRGB(205, 74, 74), Color3.new(1, 1, 1))
btnCerrar.ZIndex = 32

-- Barra de Pestanas Principales: TIENDA | HERRERIA | PASE | AJUSTES
local barraTabs = Instance.new("Frame")
barraTabs.BackgroundTransparency = 1
barraTabs.Position = UDim2.fromOffset(18, 48)
barraTabs.Size = UDim2.new(1, -36, 0, 36)
barraTabs.ZIndex = 31
barraTabs.Parent = ventana

local tabTienda     = crearBoton(barraTabs, "TIENDA",    UDim2.new(0,     0, 0, 0), UDim2.new(0.19, 0, 1, 0), C_ORO,     Color3.fromRGB(28, 20, 8))
local tabHerreria   = crearBoton(barraTabs, "HERRERIA",  UDim2.new(0.202, 0, 0, 0), UDim2.new(0.19, 0, 1, 0), C_TARJETA, C_TEXTO)
local tabPase       = crearBoton(barraTabs, "PASE",      UDim2.new(0.404, 0, 0, 0), UDim2.new(0.19, 0, 1, 0), C_TARJETA, C_TEXTO)
local tabAjustes    = crearBoton(barraTabs, "AJUSTES",   UDim2.new(0.606, 0, 0, 0), UDim2.new(0.19, 0, 1, 0), C_TARJETA, C_TEXTO)
local tabInventario = crearBoton(barraTabs, "RECURSOS",  UDim2.new(0.808, 0, 0, 0), UDim2.new(0.19, 0, 1, 0), C_TARJETA, C_TEXTO)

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

local pagTienda     = crearPagina()
local pagHerreria   = crearPagina()
local pagPase       = crearPagina()
local pagAjustes    = crearPagina()
local pagInventario = crearPagina()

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
-- 2. PAGINA DE HERRERIA (Espada y Escudo a cambio de Oro)
--------------------------------------------------------------------------------

local lblOroHerreria = crearTexto(pagHerreria, "ORO DISPONIBLE: 0  |  Habla con el Herrero en su puesto", FUENTE_BOLD, C_NARANJA, UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 0))

local scrollHerreria = Instance.new("ScrollingFrame")
scrollHerreria.BackgroundTransparency = 1
scrollHerreria.BorderSizePixel = 0
scrollHerreria.Position = UDim2.fromOffset(0, 30)
scrollHerreria.Size = UDim2.new(1, 0, 1, -30)
scrollHerreria.ScrollBarThickness = 5
scrollHerreria.ScrollBarImageColor3 = C_NARANJA
scrollHerreria.ZIndex = 32
scrollHerreria.Parent = pagHerreria

local layoutHerreria = Instance.new("UIListLayout")
layoutHerreria.Padding = UDim.new(0, 10)
layoutHerreria.Parent = scrollHerreria

local function renderHerreria(datos: any)
	if type(datos) ~= "table" then
		return
	end
	lblOroHerreria.Text = string.format("ORO DISPONIBLE: %d", datos.oro or 0)

	for _, c in ipairs(scrollHerreria:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end

	local totalAlto = 0
	for _, item in ipairs(datos.items or {}) do
		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, -8, 0, 74)
		card.BackgroundColor3 = C_TARJETA
		card.BorderSizePixel = 0
		card.ZIndex = 32
		card.Parent = scrollHerreria
		redondear(card, 10)
		borde(card, C_NARANJA, 1.2)

		crearTexto(card, tostring(item.nombre), FUENTE_BOLD, C_TEXTO, UDim2.new(0.65, 0, 0, 22), UDim2.fromOffset(12, 8))
		crearTexto(card, tostring(item.detalle), FUENTE_MED, C_SUB, UDim2.new(0.67, 0, 0, 16), UDim2.fromOffset(12, 31))
		crearTexto(card, string.format("Coste de forja: %d Oro", item.costoOro or 0), FUENTE_BOLD, C_ORO, UDim2.new(0.65, 0, 0, 16), UDim2.fromOffset(12, 50))

		local puede = item.puede == true
		local btnForjar = crearBoton(
			card,
			if puede then "MEJORAR" else "SIN ORO",
			UDim2.new(1, -124, 0.5, -18),
			UDim2.fromOffset(112, 36),
			if puede then C_NARANJA else Color3.fromRGB(68, 72, 88),
			if puede then Color3.fromRGB(28, 18, 6) else C_SUB
		)
		btnForjar.ZIndex = 33
		btnForjar.Active = puede
		if puede then
			btnForjar.Activated:Connect(function()
				MejorarHerreria:FireServer(item.id)
			end)
		end
		totalAlto += 84
	end
	scrollHerreria.CanvasSize = UDim2.fromOffset(0, totalAlto)
end

--------------------------------------------------------------------------------
-- 3. PAGINA DE PASE DE BATALLA
--------------------------------------------------------------------------------

local lblCabPase = crearTexto(pagPase, "NIVEL 1  |  RECOMPENSAS 0 / 10", FUENTE_BOLD, C_AZUL, UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 0))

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
-- 4. PAGINA DE AJUSTES (SUB-APARTADOS: AUDIO Y VIDEO)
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
contAudio.ZIndex = 32
contAudio.Parent = pagAjustes

local contVideo = Instance.new("Frame")
contVideo.BackgroundTransparency = 1
contVideo.Position = UDim2.fromOffset(0, 42)
contVideo.Size = UDim2.new(1, 0, 1, -42)
contVideo.Visible = false
contVideo.ZIndex = 32
contVideo.Parent = pagAjustes

local function mostrarSubAjustes(sub: string)
	local esAudio = sub == "Audio"
	contAudio.Visible = esAudio
	contVideo.Visible = not esAudio
	btnSubAudio.BackgroundColor3 = if esAudio then C_AZUL else C_TARJETA
	btnSubAudio.TextColor3 = if esAudio then Color3.fromRGB(16, 24, 38) else C_TEXTO
	btnSubVideo.BackgroundColor3 = if not esAudio then C_AZUL else C_TARJETA
	btnSubVideo.TextColor3 = if not esAudio then Color3.fromRGB(16, 24, 38) else C_TEXTO
end

btnSubAudio.Activated:Connect(function()
	mostrarSubAjustes("Audio")
end)
btnSubVideo.Activated:Connect(function()
	mostrarSubAjustes("Video")
end)

local sonidoMaestro = SoundService:FindFirstChild("SonidoMaestro") :: SoundGroup?
if not sonidoMaestro then
	sonidoMaestro = Instance.new("SoundGroup")
	sonidoMaestro.Name = "SonidoMaestro"
	sonidoMaestro.Volume = 0.8
	sonidoMaestro.Parent = SoundService
end

local volumenMusica = 0.7
local volumenEfectos = 0.8

local function aplicarAudio()
	if sonidoMaestro then
		sonidoMaestro.Volume = volumenEfectos
	end
	for _, s in ipairs(SoundService:GetDescendants()) do
		if s:IsA("Sound") then
			if string.find(string.lower(s.Name), "music", 1, true) or string.find(string.lower(s.Name), "ambiente", 1, true) then
				s.Volume = volumenMusica
			else
				s.Volume = volumenEfectos
			end
		end
	end
end

local function crearFilaAjuste(parent: Instance, yPos: number, titulo: string, descripcion: string): (Frame, TextLabel)
	local fila = Instance.new("Frame")
	fila.Position = UDim2.fromOffset(0, yPos)
	fila.Size = UDim2.new(1, 0, 0, 64)
	fila.BackgroundColor3 = C_TARJETA
	fila.BorderSizePixel = 0
	fila.ZIndex = 32
	fila.Parent = parent
	redondear(fila, 10)
	borde(fila, C_BORDE, 1)

	crearTexto(fila, titulo, FUENTE_BOLD, C_TEXTO, UDim2.new(0.55, 0, 0, 20), UDim2.fromOffset(12, 8))
	crearTexto(fila, descripcion, FUENTE_MED, C_SUB, UDim2.new(0.58, 0, 0, 16), UDim2.fromOffset(12, 32))
	local lblEstado = crearTexto(fila, "", FUENTE_BOLD, C_ORO, UDim2.new(0.2, 0, 0, 22), UDim2.new(0.58, 0, 0.5, -11), Enum.TextXAlignment.Center)
	return fila, lblEstado
end

local filaMus, lblValMus = crearFilaAjuste(contAudio, 0, "Volumen de Musica", "Ajusta el nivel de musica ambiental")
lblValMus.Text = "70%"
local btnMusMenos = crearBoton(filaMus, "-", UDim2.new(1, -92, 0.5, -16), UDim2.fromOffset(36, 32), C_FONDO, C_TEXTO)
local btnMusMas = crearBoton(filaMus, "+", UDim2.new(1, -48, 0.5, -16), UDim2.fromOffset(36, 32), C_ORO, Color3.fromRGB(28, 20, 8))
btnMusMenos.ZIndex = 33
btnMusMas.ZIndex = 33
btnMusMenos.Activated:Connect(function()
	volumenMusica = math.clamp(math.floor((volumenMusica - 0.1) * 10 + 0.5) / 10, 0, 1)
	lblValMus.Text = string.format("%d%%", math.floor(volumenMusica * 100))
	aplicarAudio()
end)
btnMusMas.Activated:Connect(function()
	volumenMusica = math.clamp(math.floor((volumenMusica + 0.1) * 10 + 0.5) / 10, 0, 1)
	lblValMus.Text = string.format("%d%%", math.floor(volumenMusica * 100))
	aplicarAudio()
end)

local filaSfx, lblValSfx = crearFilaAjuste(contAudio, 74, "Efectos de Sonido", "Golpes de espada, escudo y recoleccion")
lblValSfx.Text = "80%"
local btnSfxMenos = crearBoton(filaSfx, "-", UDim2.new(1, -92, 0.5, -16), UDim2.fromOffset(36, 32), C_FONDO, C_TEXTO)
local btnSfxMas = crearBoton(filaSfx, "+", UDim2.new(1, -48, 0.5, -16), UDim2.fromOffset(36, 32), C_ORO, Color3.fromRGB(28, 20, 8))
btnSfxMenos.ZIndex = 33
btnSfxMas.ZIndex = 33
btnSfxMenos.Activated:Connect(function()
	volumenEfectos = math.clamp(math.floor((volumenEfectos - 0.1) * 10 + 0.5) / 10, 0, 1)
	lblValSfx.Text = string.format("%d%%", math.floor(volumenEfectos * 100))
	aplicarAudio()
end)
btnSfxMas.Activated:Connect(function()
	volumenEfectos = math.clamp(math.floor((volumenEfectos + 0.1) * 10 + 0.5) / 10, 0, 1)
	lblValSfx.Text = string.format("%d%%", math.floor(volumenEfectos * 100))
	aplicarAudio()
end)

local sombrasActivas = Lighting.GlobalShadows
local filaSombras, lblValSombras = crearFilaAjuste(contVideo, 0, "Sombras Globales", "Desactivar mejora el rendimiento en dispositivos")
lblValSombras.Text = if sombrasActivas then "ACTIVADAS" else "DESACTIVADAS"
local btnSombras = crearBoton(filaSombras, "CAMBIAR", UDim2.new(1, -104, 0.5, -16), UDim2.fromOffset(92, 32), C_AZUL, Color3.fromRGB(16, 24, 38))
btnSombras.ZIndex = 33
btnSombras.Activated:Connect(function()
	sombrasActivas = not sombrasActivas
	Lighting.GlobalShadows = sombrasActivas
	lblValSombras.Text = if sombrasActivas then "ACTIVADAS" else "DESACTIVADAS"
end)

local fovActual = 70
local filaFov, lblValFov = crearFilaAjuste(contVideo, 74, "Campo de Vision (FOV)", "Amplitud de camara durante el combate")
lblValFov.Text = "70"
local btnFovMenos = crearBoton(filaFov, "-", UDim2.new(1, -92, 0.5, -16), UDim2.fromOffset(36, 32), C_FONDO, C_TEXTO)
local btnFovMas = crearBoton(filaFov, "+", UDim2.new(1, -48, 0.5, -16), UDim2.fromOffset(36, 32), C_ORO, Color3.fromRGB(28, 20, 8))
btnFovMenos.ZIndex = 33
btnFovMas.ZIndex = 33
btnFovMenos.Activated:Connect(function()
	fovActual = math.clamp(fovActual - 5, 60, 95)
	lblValFov.Text = tostring(fovActual)
	if Workspace.CurrentCamera then
		Workspace.CurrentCamera.FieldOfView = fovActual
	end
end)
btnFovMas.Activated:Connect(function()
	fovActual = math.clamp(fovActual + 5, 60, 95)
	lblValFov.Text = tostring(fovActual)
	if Workspace.CurrentCamera then
		Workspace.CurrentCamera.FieldOfView = fovActual
	end
end)

local vegetacionVisible = true
local filaVeg, lblValVeg = crearFilaAjuste(contVideo, 148, "Densidad de Vegetacion", "Muestra u oculta flores y hierba decorativa")
lblValVeg.Text = "ALTA"
local btnVeg = crearBoton(filaVeg, "ALTERNAR", UDim2.new(1, -104, 0.5, -16), UDim2.fromOffset(92, 32), C_AZUL, Color3.fromRGB(16, 24, 38))
btnVeg.ZIndex = 33
btnVeg.Activated:Connect(function()
	vegetacionVisible = not vegetacionVisible
	lblValVeg.Text = if vegetacionVisible then "ALTA" else "BAJA"
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	local veg = mapa and mapa:FindFirstChild("Vegetacion")
	if veg then
		for _, p in ipairs(veg:GetDescendants()) do
			if p:IsA("BasePart") then
				p.Transparency = if vegetacionVisible then 0 else 1
			end
		end
	end
end)

--------------------------------------------------------------------------------
-- 5. PAGINA DE RECURSOS (INVENTARIO)
--------------------------------------------------------------------------------

local function cardRecurso(nombre: string, colorStrip: Color3, posY: number): TextLabel
	local row = Instance.new("Frame")
	row.BackgroundColor3 = C_TARJETA
	row.BorderSizePixel = 0
	row.Position = UDim2.fromOffset(0, posY)
	row.Size = UDim2.new(1, 0, 0, 50)
	row.ZIndex = 32
	row.Parent = pagInventario
	redondear(row, 10)
	borde(row, C_BORDE, 1.5)
	local strip = Instance.new("Frame")
	strip.BackgroundColor3 = colorStrip
	strip.BorderSizePixel = 0
	strip.Position = UDim2.fromOffset(0, 0)
	strip.Size = UDim2.fromOffset(6, 50)
	strip.ZIndex = 33
	strip.Parent = row
	redondear(strip, 3)
	crearTexto(row, nombre, FUENTE_BOLD, C_TEXTO, UDim2.new(0.65, 0, 0, 24), UDim2.fromOffset(18, 14))
	local lbl = crearTexto(row, "0", FUENTE_BOLD, C_ORO, UDim2.new(0.28, -16, 0, 28), UDim2.new(0.7, 0, 0, 11))
	lbl.TextXAlignment = Enum.TextXAlignment.Right
	lbl.ZIndex = 33
	return lbl
end

crearTexto(pagInventario, "MATERIALES DE RECOLECCION", FUENTE_BOLD, C_TEXTO, UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 0))
crearTexto(pagInventario, "Recolecta recursos en el mundo y vendelos al Mercader.", FUENTE_MED, C_SUB, UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 24))

local lblInvTela   = cardRecurso("TELA DE ARAÑA",  Color3.fromRGB(130, 160, 220), 48)
local lblInvSavia  = cardRecurso("SAVIA DE ARBOL", Color3.fromRGB( 90, 200, 130), 108)
local lblInvCuarzo = cardRecurso("CUARZO",          Color3.fromRGB(180, 130, 220), 168)

local perfilInv  = player:WaitForChild("Perfil") :: Folder
local vInvTela   = perfilInv:WaitForChild("Tela")   :: IntValue
local vInvSavia  = perfilInv:WaitForChild("Savia")  :: IntValue
local vInvCuarzo = perfilInv:WaitForChild("Cuarzo") :: IntValue

local function actualizarInventario()
	lblInvTela.Text   = tostring(vInvTela.Value)
	lblInvSavia.Text  = tostring(vInvSavia.Value)
	lblInvCuarzo.Text = tostring(vInvCuarzo.Value)
end

vInvTela.Changed:Connect(actualizarInventario)
vInvSavia.Changed:Connect(actualizarInventario)
vInvCuarzo.Changed:Connect(actualizarInventario)
task.delay(0.5, actualizarInventario)

--------------------------------------------------------------------------------
-- Navegacion entre Pestanas y Controles
--------------------------------------------------------------------------------

local function seleccionarTab(nombre: string)
	pagTienda.Visible     = nombre == "Tienda"
	pagHerreria.Visible   = nombre == "Herreria"
	pagPase.Visible       = nombre == "Pase"
	pagAjustes.Visible    = nombre == "Ajustes"
	pagInventario.Visible = nombre == "Inventario"

	tabTienda.BackgroundColor3 = if nombre == "Tienda" then C_ORO else C_TARJETA
	tabTienda.TextColor3 = if nombre == "Tienda" then Color3.fromRGB(28, 20, 8) else C_TEXTO

	tabHerreria.BackgroundColor3 = if nombre == "Herreria" then C_NARANJA else C_TARJETA
	tabHerreria.TextColor3 = if nombre == "Herreria" then Color3.fromRGB(28, 18, 6) else C_TEXTO

	tabPase.BackgroundColor3 = if nombre == "Pase" then C_AZUL else C_TARJETA
	tabPase.TextColor3 = if nombre == "Pase" then Color3.fromRGB(16, 24, 38) else C_TEXTO

	tabAjustes.BackgroundColor3 = if nombre == "Ajustes" then C_VERDE else C_TARJETA
	tabAjustes.TextColor3 = if nombre == "Ajustes" then Color3.fromRGB(16, 28, 18) else C_TEXTO

	tabInventario.BackgroundColor3 = if nombre == "Inventario" then C_AZUL else C_TARJETA
	tabInventario.TextColor3 = if nombre == "Inventario" then Color3.fromRGB(16, 24, 38) else C_TEXTO

	if nombre == "Tienda" then
		lblTitulo.Text = "TIENDA DEL REINO"
		PedirCatalogo:FireServer()
	elseif nombre == "Herreria" then
		lblTitulo.Text = "HERRERIA REAL"
		PedirHerreria:FireServer()
	elseif nombre == "Pase" then
		lblTitulo.Text = "PASE DE BATALLA"
		PedirPase:FireServer()
	elseif nombre == "Inventario" then
		lblTitulo.Text = "RECURSOS"
		actualizarInventario()
	else
		lblTitulo.Text = "AJUSTES DEL JUEGO"
	end
end

local function abrirMenu(tabInicial: string?)
	ventana.Visible = true
	seleccionarTab(tabInicial or "Tienda")
end

btnMenu.Activated:Connect(function()
	if ventana.Visible then
		ventana.Visible = false
	else
		abrirMenu("Tienda")
	end
end)

btnCerrar.Activated:Connect(function()
	ventana.Visible = false
end)

tabTienda.Activated:Connect(function()
	seleccionarTab("Tienda")
end)
tabHerreria.Activated:Connect(function()
	seleccionarTab("Herreria")
end)
tabPase.Activated:Connect(function()
	seleccionarTab("Pase")
end)
tabAjustes.Activated:Connect(function()
	seleccionarTab("Ajustes")
end)
tabInventario.Activated:Connect(function()
	seleccionarTab("Inventario")
end)

UserInputService.InputBegan:Connect(function(input, procesado)
	if procesado then
		return
	end
	if input.KeyCode == Enum.KeyCode.M then
		if ventana.Visible then
			ventana.Visible = false
		else
			abrirMenu("Tienda")
		end
	end
end)

AbrirTienda.OnClientEvent:Connect(function()
	abrirMenu("Tienda")
end)

AbrirHerreria.OnClientEvent:Connect(function()
	abrirMenu("Herreria")
end)

CatalogoTienda.OnClientEvent:Connect(renderTienda)
CatalogoHerreria.OnClientEvent:Connect(renderHerreria)
EstadoPase.OnClientEvent:Connect(renderPase)