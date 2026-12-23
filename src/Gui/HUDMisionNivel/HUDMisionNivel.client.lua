--!strict
-- HUD RPG compacto: Nivel, XP, Oro, Vida, Estamina, Defensa, Fuerza, Pociones y Mision activa.
--
-- (2026-12-04) Movil / tactil (ControladorInputs.columnaHUD y barraSuperior, se recalcula al girar el movil o
-- al cambiar de dispositivo en el Emulador de Studio):
--   * El panel de estadisticas y las pociones se reducen con un UIScale (0.72 en telefono, 0.9 en tablet) y
--     pierden la linea "Clic: Atacar | F: Escudo | Q: Rodar" (en tactil hay botones); los textos tienen tope
--     con UITextSizeConstraint.
--   * Pociones: en tactil no hay tecla [R] (ni boton extra de curar): el propio frasco del HUD cura de un
--     toque y el boton se queda en el frasco y el contador.
--   * El panel de misiones es mas estrecho, con filas mas bajas y como mucho 3 misiones a la vista en
--     telefono, para no tapar el centro de la pantalla ni los controles.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")

local ControladorInputs = require(ReplicatedStorage:WaitForChild("ControladorInputs"))
local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local Progresion = require(ReplicatedStorage:WaitForChild("Progresion"))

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

-- Paleta medieval (2026-12-02): madera oscura con filete dorado, igual que la Mochila y los menus de NPC.
local C_FONDO_ALTO = Color3.fromRGB(56, 41, 30)
local C_FONDO_BAJO = Color3.fromRGB(22, 16, 12)
local C_TARJETA = Color3.fromRGB(16, 11, 8)
local C_BORDE = Color3.fromRGB(150, 116, 56)
local C_ORO = Color3.fromRGB(255, 208, 86)
local C_VIDA_1 = Color3.fromRGB(236, 86, 92)
local C_VIDA_2 = Color3.fromRGB(178, 44, 54)
local C_XP_1 = Color3.fromRGB(86, 204, 255)
local C_XP_2 = Color3.fromRGB(56, 118, 255)
local C_EST_1 = Color3.fromRGB(92, 236, 152)
local C_EST_2 = Color3.fromRGB(40, 176, 108)
local C_TEXTO = Color3.fromRGB(246, 239, 224)
local C_SUB = Color3.fromRGB(198, 184, 158)

local function estiloPanel(frame: GuiObject, radio: number, colorBorde: Color3?)
	-- Fondo blanco + degradado: la madera se aclara arriba y se oscurece abajo
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.BackgroundTransparency = 0.08
	frame.BorderSizePixel = 0

	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(C_FONDO_ALTO, C_FONDO_BAJO)
	g.Rotation = 90
	g.Parent = frame

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radio)
	c.Parent = frame

	local s = Instance.new("UIStroke")
	s.Color = colorBorde or C_BORDE
	s.Thickness = 1.6
	s.Transparency = 0.1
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
	-- Tope de tamano: con TextScaled los textos no crecen sin limite en pantallas grandes
	local tope = Instance.new("UITextSizeConstraint")
	tope.MaxTextSize = 18
	tope.MinTextSize = 6
	tope.Parent = l
	return l
end

--------------------------------------------------------------------------------
-- Panel Principal Izquierdo Compacto (Perfil RPG: 216x174)
--------------------------------------------------------------------------------

local panelStats = Instance.new("Frame")
panelStats.Name = "PanelEstadisticas"
panelStats.Position = UDim2.fromOffset(14, 14)
panelStats.Size = UDim2.fromOffset(216, 174)
panelStats.Parent = gui
estiloPanel(panelStats, 12)

local pad = Instance.new("UIPadding")
pad.PaddingLeft = UDim.new(0, 10)
pad.PaddingRight = UDim.new(0, 10)
pad.PaddingTop = UDim.new(0, 9)
pad.PaddingBottom = UDim.new(0, 9)
pad.Parent = panelStats

-- Cabecera Nivel + Insignia
local insignia = Instance.new("Frame")
insignia.Size = UDim2.fromOffset(28, 28)
insignia.BackgroundColor3 = C_ORO
insignia.BorderSizePixel = 0
insignia.Parent = panelStats
local ci = Instance.new("UICorner")
ci.CornerRadius = UDim.new(0, 7)
ci.Parent = insignia
local si = Instance.new("UIStroke")
si.Color = Color3.fromRGB(255, 240, 180)
si.Thickness = 1.3
si.Parent = insignia

local lblNivelNum = crearTexto(insignia, "1", FUENTE_BOLD, Color3.fromRGB(30, 22, 8), UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), Enum.TextXAlignment.Center)
local lblNivelTitulo = crearTexto(panelStats, "NIVEL 1", FUENTE_BOLD, C_TEXTO, UDim2.new(1, -36, 0, 16), UDim2.fromOffset(36, 0))
local lblXPTexto = crearTexto(panelStats, "XP 0 / 100", FUENTE_MED, C_SUB, UDim2.new(1, -36, 0, 12), UDim2.fromOffset(36, 15))

-- Barra de XP
local bgXP = Instance.new("Frame")
bgXP.Position = UDim2.fromOffset(0, 32)
bgXP.Size = UDim2.new(1, 0, 0, 7)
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
	box.Position = UDim2.new(xScale, 0, 0, 44)
	box.Size = UDim2.new(0.315, 0, 0, 34)
	box.BackgroundColor3 = C_TARJETA
	box.BorderSizePixel = 0
	box.Parent = panelStats
	local cb = Instance.new("UICorner")
	cb.CornerRadius = UDim.new(0, 7)
	cb.Parent = box

	crearTexto(box, titulo, FUENTE_MED, C_SUB, UDim2.new(1, -8, 0, 10), UDim2.fromOffset(5, 3))
	return crearTexto(box, "0", FUENTE_BOLD, colorValor, UDim2.new(1, -8, 0, 16), UDim2.fromOffset(5, 14))
end

local lblOro = miniTarjeta3(0, "ORO", C_ORO)
local lblFuerza = miniTarjeta3(0.342, "FUERZA", Color3.fromRGB(255, 134, 114))
local lblDefensa = miniTarjeta3(0.684, "DEFENSA", Color3.fromRGB(116, 184, 255))

-- Barra de Vida
local lblVida = crearTexto(panelStats, "VIDA 100 / 100", FUENTE_MED, C_VIDA_1, UDim2.new(1, 0, 0, 12), UDim2.fromOffset(0, 84))

local bgVida = Instance.new("Frame")
bgVida.Position = UDim2.fromOffset(0, 97)
bgVida.Size = UDim2.new(1, 0, 0, 8)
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
local lblEstamina = crearTexto(panelStats, "ESTAMINA 110 / 110", FUENTE_MED, C_EST_1, UDim2.new(1, 0, 0, 12), UDim2.fromOffset(0, 111))

local bgEst = Instance.new("Frame")
bgEst.Position = UDim2.fromOffset(0, 124)
bgEst.Size = UDim2.new(1, 0, 0, 8)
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

-- Indicador de controles de combate (solo con teclado: en tactil estan los botones)
local TEXTO_CONTROLES = "Clic: Atacar | F: Escudo | Shift: Rodar | V: Montar"
local lblControles = crearTexto(panelStats, TEXTO_CONTROLES, FUENTE_MED, C_SUB, UDim2.new(1, 0, 0, 13), UDim2.fromOffset(0, 139), Enum.TextXAlignment.Center)

-- Escala de la columna izquierda (movil / tablet): la fija aplicarDisposicion
local escalaStats = Instance.new("UIScale")
escalaStats.Parent = panelStats

--------------------------------------------------------------------------------
-- (2026-12-09) Pociones: el antiguo boton unico de pocion [R] se sustituye por la barra de 4 huecos
-- configurables (ScreenGui BarraPociones, en la misma posicion: ControladorInputs.columnaHUD().yPocion).
-- Aqui queda el INDICADOR DE BUFFS ACTIVOS (Reduccion de Estamina, Fuerza, Defensa) justo debajo de la barra:
-- una ficha por buff con su color, el efecto y la cuenta atras (parpadea los ultimos 10 s). Los buffs son
-- atributos del Player con el instante de fin en tiempo de servidor (ReplicatedStorage.Pociones).
--------------------------------------------------------------------------------

local Pociones = require(ReplicatedStorage:WaitForChild("Pociones"))

local Veneno = require(ReplicatedStorage:WaitForChild("Veneno"))

local filaBuffs = Instance.new("Frame")
filaBuffs.Name = "BuffsActivos"
filaBuffs.BackgroundTransparency = 1
filaBuffs.Position = UDim2.fromOffset(14, 300)
filaBuffs.Size = UDim2.fromOffset(240, 26)
filaBuffs.Parent = gui
local layoutBuffs = Instance.new("UIListLayout")
layoutBuffs.FillDirection = Enum.FillDirection.Horizontal
layoutBuffs.Padding = UDim.new(0, 5)
layoutBuffs.SortOrder = Enum.SortOrder.LayoutOrder
layoutBuffs.Parent = filaBuffs
local escalaBuffs = Instance.new("UIScale")
escalaBuffs.Parent = filaBuffs

type FichaBuff = { marco: Frame, tiempo: TextLabel, borde: UIStroke, tipo: string }
local fichasBuff: { FichaBuff } = {}

for orden, tipo in ipairs(Pociones.ORDEN) do
	local def = Pociones.DEF[tipo]
	if def.atributo then
		local marco = Instance.new("Frame")
		marco.Name = "Buff_" .. tipo
		marco.LayoutOrder = orden
		marco.Size = UDim2.fromOffset(74, 26)
		marco.Visible = false
		marco.Parent = filaBuffs
		estiloPanel(marco, 7, def.color)
		local borde = marco:FindFirstChildOfClass("UIStroke") :: UIStroke

		-- Gota del color de la pocion
		local gota = Instance.new("Frame")
		gota.Size = UDim2.fromOffset(10, 14)
		gota.Position = UDim2.fromOffset(6, 6)
		gota.BackgroundColor3 = def.color
		gota.BorderSizePixel = 0
		gota.Parent = marco
		local cg = Instance.new("UICorner")
		cg.CornerRadius = UDim.new(0.5, 0)
		cg.Parent = gota

		crearTexto(marco, string.upper(def.corto), FUENTE_BOLD, def.color:Lerp(C_TEXTO, 0.35), UDim2.fromOffset(52, 10), UDim2.fromOffset(20, 2))
		local tiempo = crearTexto(marco, "0s", FUENTE_BOLD, C_TEXTO, UDim2.fromOffset(52, 12), UDim2.fromOffset(20, 12))
		table.insert(fichasBuff, { marco = marco, tiempo = tiempo, borde = borde, tipo = tipo })
	end
end

-- (2026-12-23) Veneno de los Duendes de Esporas: misma ficha, la primera de la fila
local marcoVeneno = Instance.new("Frame")
marcoVeneno.Name = "Veneno"
marcoVeneno.LayoutOrder = 0
marcoVeneno.Size = UDim2.fromOffset(74, 26)
marcoVeneno.Visible = false
marcoVeneno.Parent = filaBuffs
estiloPanel(marcoVeneno, 7, Veneno.COLOR)
local tiempoVeneno: TextLabel
do
	local gota = Instance.new("Frame")
	gota.Size = UDim2.fromOffset(10, 14)
	gota.Position = UDim2.fromOffset(6, 6)
	gota.BackgroundColor3 = Veneno.COLOR
	gota.BorderSizePixel = 0
	gota.Parent = marcoVeneno
	local cg = Instance.new("UICorner")
	cg.CornerRadius = UDim.new(0.5, 0)
	cg.Parent = gota
	crearTexto(marcoVeneno, "VENENO", FUENTE_BOLD, Veneno.COLOR:Lerp(C_TEXTO, 0.35), UDim2.fromOffset(52, 10), UDim2.fromOffset(20, 2))
	tiempoVeneno = crearTexto(marcoVeneno, "0s", FUENTE_BOLD, C_TEXTO, UDim2.fromOffset(52, 12), UDim2.fromOffset(20, 12))
end

local function actualizarBuffs()
	local ahora = os.clock()
	local restoVeneno = Veneno.restante(player)
	marcoVeneno.Visible = restoVeneno > 0
	if restoVeneno > 0 then
		tiempoVeneno.Text = Pociones.formatoTiempo(restoVeneno)
	end
	for _, f in ipairs(fichasBuff) do
		local resto = Pociones.restante(player, f.tipo)
		f.marco.Visible = resto > 0
		if resto > 0 then
			f.tiempo.Text = Pociones.formatoTiempo(resto)
			local aviso = resto <= 10 and math.floor(ahora * 3) % 2 == 0
			f.borde.Transparency = if aviso then 0.7 else 0.1
			f.tiempo.TextColor3 = if resto <= 10 then Color3.fromRGB(255, 170, 150) else C_TEXTO
		end
	end
end

do
	local acumulado = 0
	game:GetService("RunService").Heartbeat:Connect(function(dt: number)
		acumulado += dt
		if acumulado >= 0.2 then
			acumulado = 0
			actualizarBuffs()
		end
	end)
	player:GetAttributeChangedSignal(Veneno.ATR_FIN):Connect(actualizarBuffs)
	-- Respuesta inmediata al beber (sin esperar al siguiente tic)
	for _, tipo in ipairs(Pociones.ORDEN) do
		local atributo = Pociones.DEF[tipo].atributo
		if atributo then
			player:GetAttributeChangedSignal(atributo):Connect(actualizarBuffs)
		end
	end
end

--------------------------------------------------------------------------------
-- Panel de Misiones arriba a la derecha (contratos de caza activos y, desde 2026-12-05, el paso activo de la
-- mision del Jinete y el Mago Alfredo: tipo = "historia", dorada cuando esta lista para entregar; 300 px de ancho)
-- (2026-12-02) Vive en su propia ScreenGui "PanelMisionesHUD" con DisplayOrder 25: se ve por ENCIMA de la
-- Mochila (DisplayOrder 20, que oscurece el resto del HUD) y del Mapa. Se oculta mientras hay abierta una
-- tienda o el menu de un NPC (su cabecera quedaria tapada). El boton [-]/[+] lo pliega a una sola linea
-- con el recuento; la preferencia se recuerda en el atributo PanelMisionesPlegado del jugador.
--------------------------------------------------------------------------------

local capaMisiones = Instance.new("ScreenGui")
capaMisiones.Name = "PanelMisionesHUD"
capaMisiones.DisplayOrder = 25
capaMisiones.ResetOnSpawn = false
-- Mismo sistema de coordenadas que la barra de accesos (Inventario: IgnoreGuiInset y 6.5% + 44 px de alto):
-- el panel cuelga a la derecha, justo debajo de los botones Mapa / Mochila / Menu, y no pisa el panel de stats.
capaMisiones.IgnoreGuiInset = true
capaMisiones.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
capaMisiones.Parent = playerGui

-- Medidas del panel (ancho, filas visibles, alto de fila): ControladorInputs.barraSuperior()
local medidasPanel = ControladorInputs.barraSuperior()

local panelMision = Instance.new("Frame")
panelMision.Name = "PanelMision"
panelMision.AnchorPoint = Vector2.new(1, 0)
panelMision.Position = UDim2.new(1, -medidasPanel.margen, medidasPanel.yEscala, medidasPanel.alto + 8)
panelMision.Size = UDim2.fromOffset(medidasPanel.anchoPanel, 0)
panelMision.AutomaticSize = Enum.AutomaticSize.Y
panelMision.Parent = capaMisiones
estiloPanel(panelMision, 11)

local padMision = Instance.new("UIPadding")
padMision.PaddingLeft = UDim.new(0, 10)
padMision.PaddingRight = UDim.new(0, 8)
padMision.PaddingTop = UDim.new(0, 5)
padMision.PaddingBottom = UDim.new(0, 7)
padMision.Parent = panelMision

local layoutMision = Instance.new("UIListLayout")
layoutMision.Padding = UDim.new(0, 5)
layoutMision.SortOrder = Enum.SortOrder.LayoutOrder
layoutMision.Parent = panelMision

-- Cabecera: icono de pergamino, titulo con el recuento y boton de plegar
local cabeceraMision = Instance.new("Frame")
cabeceraMision.Name = "Cabecera"
cabeceraMision.Size = UDim2.new(1, 0, 0, 20)
cabeceraMision.BackgroundTransparency = 1
cabeceraMision.LayoutOrder = 1
cabeceraMision.Parent = panelMision

local pergamino = Instance.new("Frame")
pergamino.Name = "Pergamino"
pergamino.Size = UDim2.fromOffset(12, 15)
pergamino.Position = UDim2.new(0, 0, 0.5, -7)
pergamino.BackgroundColor3 = Color3.fromRGB(232, 216, 184)
pergamino.BorderSizePixel = 0
pergamino.Parent = cabeceraMision
local cpe = Instance.new("UICorner")
cpe.CornerRadius = UDim.new(0, 2)
cpe.Parent = pergamino
for k = 0, 2 do
	local raya = Instance.new("Frame")
	raya.Size = UDim2.fromOffset(8, 1)
	raya.Position = UDim2.fromOffset(2, 4 + k * 3)
	raya.BackgroundColor3 = Color3.fromRGB(120, 92, 60)
	raya.BorderSizePixel = 0
	raya.Parent = pergamino
end

local lblMisionTag = crearTexto(cabeceraMision, "MISIONES ACTIVAS", FUENTE_BOLD, C_ORO, UDim2.new(1, -54, 0, 13), UDim2.new(0, 18, 0.5, -6))
lblMisionTag.Name = "Titulo"

local btnPlegar = Instance.new("TextButton")
btnPlegar.Name = "Plegar"
btnPlegar.AnchorPoint = Vector2.new(1, 0.5)
btnPlegar.Position = UDim2.new(1, 0, 0.5, 0)
btnPlegar.Size = UDim2.fromOffset(26, 18)
btnPlegar.BackgroundColor3 = C_TARJETA
btnPlegar.BackgroundTransparency = 0.2
btnPlegar.FontFace = FUENTE_BOLD
btnPlegar.Text = "–"
btnPlegar.TextColor3 = C_ORO
btnPlegar.TextSize = 14
btnPlegar.Parent = cabeceraMision
local cpl = Instance.new("UICorner")
cpl.CornerRadius = UDim.new(0, 5)
cpl.Parent = btnPlegar
local spl = Instance.new("UIStroke")
spl.Color = C_BORDE
spl.Thickness = 1.2
spl.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
spl.Parent = btnPlegar

local contenedorMisiones = Instance.new("Frame")
contenedorMisiones.Name = "Misiones"
contenedorMisiones.Size = UDim2.new(1, 0, 0, 0)
contenedorMisiones.AutomaticSize = Enum.AutomaticSize.Y
contenedorMisiones.BackgroundTransparency = 1
contenedorMisiones.LayoutOrder = 2
contenedorMisiones.Parent = panelMision

local layoutContenedor = Instance.new("UIListLayout")
layoutContenedor.Padding = UDim.new(0, 5)
layoutContenedor.SortOrder = Enum.SortOrder.LayoutOrder
layoutContenedor.Parent = contenedorMisiones

-- Una mision = titulo a la izquierda, progreso a la derecha y una barra fina debajo.
local function crearFilaMision(orden: number, titulo: string, texto: string, fraccion: number, color: Color3)
	-- Filas mas bajas y letra mas pequena en telefono (alturaFila 28 en vez de 34)
	local alto = medidasPanel.alturaFila
	local compacta = alto < 34
	local fila = Instance.new("Frame")
	fila.Name = "Mision"
	fila.LayoutOrder = orden
	fila.Size = UDim2.new(1, 0, 0, alto)
	fila.BackgroundColor3 = C_TARJETA
	fila.BackgroundTransparency = 0.45
	fila.BorderSizePixel = 0
	fila.Parent = contenedorMisiones
	local cfila = Instance.new("UICorner")
	cfila.CornerRadius = UDim.new(0, 6)
	cfila.Parent = fila
	local padFila = Instance.new("UIPadding")
	padFila.PaddingLeft = UDim.new(0, 7)
	padFila.PaddingRight = UDim.new(0, 7)
	padFila.PaddingTop = UDim.new(0, 5)
	padFila.Parent = fila

	local nombre = Instance.new("TextLabel")
	nombre.Size = UDim2.new(1, -74, 0, 15)
	nombre.BackgroundTransparency = 1
	nombre.FontFace = FUENTE_BOLD
	nombre.Text = titulo
	nombre.TextColor3 = color
	nombre.TextSize = if compacta then 11 else 12
	nombre.TextXAlignment = Enum.TextXAlignment.Left
	nombre.TextTruncate = Enum.TextTruncate.AtEnd
	nombre.Parent = fila

	local cuenta = Instance.new("TextLabel")
	cuenta.Size = UDim2.fromOffset(70, 15)
	cuenta.Position = UDim2.new(1, -70, 0, 0)
	cuenta.BackgroundTransparency = 1
	cuenta.FontFace = FUENTE_MED
	cuenta.Text = texto
	cuenta.TextColor3 = color
	cuenta.TextSize = if compacta then 10 else 11
	cuenta.TextXAlignment = Enum.TextXAlignment.Right
	cuenta.Parent = fila

	local bg = Instance.new("Frame")
	bg.Position = UDim2.fromOffset(0, alto - 15)
	bg.Size = UDim2.new(1, 0, 0, 5)
	bg.BackgroundColor3 = Color3.fromRGB(6, 4, 3)
	bg.BorderSizePixel = 0
	bg.Parent = fila
	local cbg = Instance.new("UICorner")
	cbg.CornerRadius = UDim.new(1, 0)
	cbg.Parent = bg

	local relleno = Instance.new("Frame")
	relleno.Size = UDim2.fromScale(math.clamp(fraccion, 0, 1), 1)
	relleno.BackgroundColor3 = color
	relleno.BorderSizePixel = 0
	relleno.Parent = bg
	local crel = Instance.new("UICorner")
	crel.CornerRadius = UDim.new(1, 0)
	crel.Parent = relleno
end

local function limpiarMisiones()
	for _, child in ipairs(contenedorMisiones:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

local plegado = player:GetAttribute("PanelMisionesPlegado") == true
local ultimaLista: { { [string]: any } } = {}

local function tituloMisiones(lista: { { [string]: any } }): string
	if #lista == 0 then
		return "SIN MISIONES"
	end
	local listas = 0
	for _, m in ipairs(lista) do
		if m.lista == true then
			listas += 1
		end
	end
	local base = if #lista == 1 then "MISION ACTIVA" else string.format("MISIONES ACTIVAS (%d)", #lista)
	if plegado and listas > 0 then
		return string.format("%s · %d PARA ENTREGAR", base, listas)
	end
	return base
end

local function mostrarMisiones(lista: { { [string]: any } })
	ultimaLista = lista
	limpiarMisiones()
	lblMisionTag.Text = tituloMisiones(lista)
	btnPlegar.Text = if plegado then "+" else "–"
	contenedorMisiones.Visible = not plegado
	if plegado then
		return
	end
	if #lista == 0 then
		crearFilaMision(1, "Sin contratos de caza", "Ve al Cazador", 0, C_SUB)
		return
	end

	local visibles = math.min(#lista, medidasPanel.maxMisiones)
	for i = 1, visibles do
		local m = lista[i]
		local progreso = tonumber(m.progreso) or 0
		local meta = math.max(1, tonumber(m.meta) or 1)
		local listaParaEntregar = m.lista == true
		local color = if listaParaEntregar then C_ORO else C_TEXTO
		-- Mision de historia (Jinete y Mago Alfredo): muestra su paso ("Paso 2/3") en vez de un contador de bajas
		local historia = m.tipo == "historia"
		local cuenta = if listaParaEntregar
			then "¡ENTREGAR!"
			elseif historia and type(m.textoCuenta) == "string" then m.textoCuenta
			else string.format("%d / %d", progreso, meta)
		local fraccion = if historia and type(m.paso) == "number" then math.clamp((m.paso - 1 + progreso / meta) / 3, 0, 1) else progreso / meta
		crearFilaMision(i, tostring(m.titulo or ""), cuenta, fraccion, color)
	end
	if #lista > visibles then
		local resto = #lista - visibles
		local extra = Instance.new("TextLabel")
		extra.Name = "Mision"
		extra.LayoutOrder = visibles + 1
		extra.Size = UDim2.new(1, 0, 0, 12)
		extra.BackgroundTransparency = 1
		extra.FontFace = FUENTE_MED
		extra.Text = string.format("y %d %s más", resto, if resto == 1 then "misión" else "misiones")
		extra.TextColor3 = C_SUB
		extra.TextSize = 11
		extra.TextXAlignment = Enum.TextXAlignment.Center
		extra.Parent = contenedorMisiones
	end
end

btnPlegar.Activated:Connect(function()
	plegado = not plegado
	player:SetAttribute("PanelMisionesPlegado", plegado)
	mostrarMisiones(ultimaLista)
end)

-- Ventanas que ocupan el centro-arriba de la pantalla: mientras alguna esta abierta el panel se esconde.
local VENTANAS_QUE_TAPAN: { [string]: boolean } = {
	MenuNPCs = true,
	TiendaAlquimista = true,
	TiendaPicapedrero = true,
	ForjaHierro = true,
	AlmacenPaco = true, -- (2026-12-06) almacen personal de Paco
}
local function refrescarVisibilidadMisiones()
	local tapado = false
	for nombre in pairs(VENTANAS_QUE_TAPAN) do
		local g = playerGui:FindFirstChild(nombre)
		if g and g:IsA("ScreenGui") and g.Enabled then
			tapado = true
			break
		end
	end
	panelMision.Visible = not tapado
end
local function vigilarVentana(hijo: Instance)
	if VENTANAS_QUE_TAPAN[hijo.Name] and hijo:IsA("ScreenGui") then
		hijo:GetPropertyChangedSignal("Enabled"):Connect(refrescarVisibilidadMisiones)
		refrescarVisibilidadMisiones()
	end
end
for _, hijo in ipairs(playerGui:GetChildren()) do
	vigilarVentana(hijo)
end
playerGui.ChildAdded:Connect(vigilarVentana)

--------------------------------------------------------------------------------
-- Avisos y Banner de Subida de Nivel
--------------------------------------------------------------------------------

local lblAviso = Instance.new("TextLabel")
lblAviso.Name = "AvisoFlotante"
lblAviso.AnchorPoint = Vector2.new(0.5, 0)
lblAviso.Position = UDim2.new(0.5, 0, 0.27, 0) -- bajo el panel de misiones, que puede crecer
lblAviso.Size = UDim2.fromOffset(400, 22)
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
bannerNivel.Size = UDim2.fromOffset(440, 58)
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

local function actualizarStats()
	local nivel = vNivel.Value
	local metaXP = Progresion.xpParaSubir(nivel) -- misma curva que EstadisticasJugador
	lblNivelNum.Text = tostring(nivel)
	lblNivelTitulo.Text = "NIVEL " .. tostring(nivel)
	lblXPTexto.Text = string.format("XP %d / %d", vXP.Value, metaXP)
	lblOro.Text = tostring(vOro.Value)
	lblFuerza.Text = tostring(vFuerza.Value)
	-- Defensa del Perfil + armadura equipada (atributo DefensaArmadura de SistemaInventario)
	local extra = player:GetAttribute("DefensaArmadura")
	local armadura = if type(extra) == "number" then extra else 0
	lblDefensa.Text = if armadura > 0 then string.format("%d +%d", vDefensa.Value, armadura) else tostring(vDefensa.Value)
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
	if UserInputService.TouchEnabled then
		return -- en tactil la linea de controles esta oculta (el boton del escudo muestra su estado)
	end
	if bloqueando then
		lblControles.Text = "ESCUDO ACTIVO (BLOQUEANDO)"
		lblControles.TextColor3 = C_ORO
	else
		lblControles.Text = TEXTO_CONTROLES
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

local function mostrarAviso(original: string)
	if original == "" then
		return
	end
	-- En tactil sin atajos de teclado ("mochila [B]" -> "mochila"): los avisos del servidor los escriben asi
	local txt = MedievalUI.sinTeclas(original)
	lblAviso.Text = txt
	lblAviso.TextTransparency = 0
	task.delay(2.5, function()
		if lblAviso.Text == txt then
			TweenService:Create(lblAviso, TweenInfo.new(0.45), { TextTransparency = 1 }):Play()
		end
	end)
end

-- Disposicion segun la pantalla (PC / tablet / telefono). Se repite al girar el movil o cambiar de dispositivo.
local function aplicarDisposicion()
	local c = ControladorInputs.columnaHUD()
	escalaStats.Scale = c.escala
	panelStats.Position = UDim2.fromOffset(c.x, c.yPanel)
	panelStats.Size = UDim2.fromOffset(216, c.altoPanel)
	lblControles.Visible = not c.compacta
	-- (2026-12-09) Buffs activos bajo la barra de pociones (BarraPociones ocupa yPocion)
	filaBuffs.Position = UDim2.fromOffset(c.x, c.yBuffs)
	escalaBuffs.Scale = c.escala
	-- Panel de misiones bajo la barra de accesos (Inventario usa las mismas medidas)
	medidasPanel = ControladorInputs.barraSuperior()
	panelMision.Position = UDim2.new(1, -medidasPanel.margen, medidasPanel.yEscala, medidasPanel.alto + 8)
	panelMision.Size = UDim2.fromOffset(medidasPanel.anchoPanel, 0)
	mostrarMisiones(ultimaLista)
end

actualizarStats()
actualizarEstamina()
actualizarEstadoEscudo()
actualizarBuffs()
mostrarMisiones({})
aplicarDisposicion()
ControladorInputs.alCambiarPantalla(function()
	aplicarDisposicion()
end)

vNivel.Changed:Connect(actualizarStats)
vOro.Changed:Connect(actualizarStats)
vFuerza.Changed:Connect(actualizarStats)
vXP.Changed:Connect(actualizarStats)
vDefensa.Changed:Connect(actualizarStats)
player:GetAttributeChangedSignal("DefensaArmadura"):Connect(actualizarStats)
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
	-- El servidor manda la lista completa de misiones en curso (varios contratos de caza a la vez).
	local lista: { { [string]: any } } = {}
	if type(datos.misiones) == "table" then
		for _, m in ipairs(datos.misiones) do
			if type(m) == "table" then
				table.insert(lista, m)
			end
		end
	elseif datos.mision then
		--- Compatibilidad con un payload antiguo de una sola mision
		table.insert(lista, {
			mision = datos.mision,
			titulo = datos.titulo,
			progreso = datos.progreso,
			meta = datos.meta,
		})
	end
	mostrarMisiones(lista)

	if type(datos.mensaje) == "string" and datos.mensaje ~= "" then
		mostrarAviso(datos.mensaje)
	end
end)

Aviso.OnClientEvent:Connect(mostrarAviso)

--------------------------------------------------------------------------------
-- Pociones: feedback visual/sonoro de la CURACION. Beber (huecos, Q / R, toques) es cosa de BarraPociones;
-- los buffs muestran su propio efecto alli y su cuenta atras en la fila de buffs de este HUD.
--------------------------------------------------------------------------------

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
	if datos.tipo ~= nil and datos.tipo ~= "Curacion" then
		return
	end
	local curado = if type(datos.curado) == "number" then datos.curado else 0

	destelloCuracion.BackgroundTransparency = 0.78
	TweenService:Create(destelloCuracion, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()

	local flotante = crearTexto(panelStats, string.format("+%d HP", curado), FUENTE_BOLD, Color3.fromRGB(110, 255, 160), UDim2.fromOffset(75, 15), UDim2.fromOffset(120, 78), Enum.TextXAlignment.Right)
	flotante.TextStrokeTransparency = 0.35
	TweenService:Create(flotante, TweenInfo.new(1.1, Enum.EasingStyle.Quad), {
		Position = UDim2.fromOffset(120, 62),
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
	bannerNivel.Size = UDim2.fromOffset(320, 42)
	TweenService:Create(bannerNivel, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(440, 58),
	}):Play()
	task.delay(2.6, function()
		TweenService:Create(bannerNivel, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
	end)
end)