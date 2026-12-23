--!strict
-- Inventario (StarterGui.Inventario.Inventario)
--   1. Barra superior derecha del HUD (Mochila [B], Menú [Tab] y reserva para el Mapa [M]).
--   2. Mochila de 30 ranuras (6 x 5) con vista 3D y tooltip. Los objetos se organizan a mano:
--        * Arrastrar y soltar (ratón o dedo) con un fantasma semitransparente.
--        * Clic/toque en un objeto y después clic/toque en el destino (respaldo táctil/accesible).
--      Destinos: cualquier ranura de la mochila, los cinco huecos de la Hotbar o la Papelera. Si el
--      destino está ocupado se intercambian. Los huecos 1 y 2 son el ARMA PRINCIPAL y el ESCUDO: se
--      pueden cambiar por otro arma/escudo (el que había vuelve a la ranura de origen), pero nunca se
--      quedan vacíos ni se eliminan.
--   3. Papelera con confirmación ("¿Eliminar X permanentemente?").
--   4. Exclusión mutua con el Menú Principal (ControladorInputs).
--   5. Columna de ARMADURA a la izquierda (2026-11-28): Casco (A1), Coraza (A2) y Pernera (A3), cada una
--      con su silueta dibujada con Frames cuando está vacía. Solo admiten una Tool con el atributo
--      TipoArmadura de su tipo (el servidor lo valida igual). Las piezas de cuarzo del Picapedrero
--      (Casco A1, Coraza A2, Perneras A3) solo protegen (y se ven en el personaje) puestas en su ranura;
--      el detalle muestra su Defensa.
--   6. Ranura MASCOTA (AM1, 2026-12-04): hueco aparte bajo la armadura, con su propio marco rosado y la
--      silueta de una cara de conejo con un corazón. Solo admite un invocador de mascota (Tool con
--      TipoObjeto = "Mascota", ReplicatedStorage.Mascotas, estilo Terraria): mientras está ahí la mascota
--      acompaña al jugador. No es armadura y no tiene nada que ver con la montura (el caballo va con [V]).
--   7. Al arrastrar, el destino se resalta en verde si el objeto cabe ahí y en rojo si no (mismas reglas que
--      el servidor).
--   8. Móvil (2026-12-04): la barra de accesos de arriba a la derecha usa ControladorInputs.barraSuperior()
--      (más pequeña en teléfono) y se recoloca al cambiar el tamaño de la ventana.
-- La ventana es más compacta que la original (máx. 760 x 434 px frente a 900 x 562) con la misma
-- distribución: armadura | rejilla 6 x 5 | detalle + papelera.
-- El servidor (SistemaInventario) es la autoridad: publica la distribución en los atributos de
-- Player.InventarioDatos (M1..M30, H3..H5, A1..A3, AM1) y valida cada movimiento y eliminación.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local ControladorInputs = require(ReplicatedStorage:WaitForChild("ControladorInputs"))
local Mascotas = require(ReplicatedStorage:WaitForChild("Mascotas"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local MoverObjetoInventario = Remotes:WaitForChild("MoverObjetoInventario") :: RemoteEvent
local EliminarObjetoInventario = Remotes:WaitForChild("EliminarObjetoInventario") :: RemoteEvent

MedievalUI.prepararScreenGui(gui, 20)
ControladorInputs.iniciar()

local esTactil = MedievalUI.esTactil()
local Paleta = MedievalUI.Paleta

local COLUMNAS = 6
local FILAS = 5
local RANURAS = COLUMNAS * FILAS
local UMBRAL_ARRASTRE = 8 -- px que hay que mover el puntero para que una pulsación sea arrastre
local PULSACION_LARGA = 0.45 -- s manteniendo pulsado (táctil) para ver el tooltip
-- Huecos 1 (arma principal) y 2 (escudo): se pueden intercambiar, pero no vaciar ni eliminar
local function esFijo(id: string): boolean
	return id == "H1" or id == "H2"
end
local AVISO_FIJOS = "El arma principal y el escudo no se eliminan: cámbialos por otros"

-- Ranuras de armadura (mismos ids y tipos que SistemaInventario)
type DefArmadura = { id: string, tipo: string, titulo: string, articulo: string }
local ARMADURA: { DefArmadura } = {
	{ id = "A1", tipo = "Casco", titulo = "CASCO", articulo = "un" },
	{ id = "A2", tipo = "Coraza", titulo = "CORAZA", articulo = "una" },
	{ id = "A3", tipo = "Pernera", titulo = "PERNERA", articulo = "una" },
}
local ARMADURA_POR_ID: { [string]: DefArmadura } = {}
for _, def in ipairs(ARMADURA) do
	ARMADURA_POR_ID[def.id] = def
end

-- Ranura de MASCOTA (mismo id que SistemaInventario). No es armadura: solo invocadores de mascota.
local RANURA_MASCOTA = "AM1"
local DEF_MASCOTA: DefArmadura = { id = RANURA_MASCOTA, tipo = "Mascota", titulo = "MASCOTA", articulo = "una" }
local AVISO_SOLO_MASCOTA = "Esa ranura es solo para una mascota (un objeto que la invoque)"
local AVISO_MASCOTA_SU_RANURA = "La mascota se pone en su ranura (la del conejo y el corazón)"
local COLOR_MASCOTA = Color3.fromRGB(232, 150, 168) -- rosado: marco y corazón de la ranura de mascota

-- ============================================================================
-- NOTIFICACIÓN FLOTANTE
-- ============================================================================
local avisoToast = MedievalUI.panelMadera(gui, "AvisoFlotante", UDim2.fromScale(0.5, 0.14), UDim2.fromScale(0.3, 0.055), Vector2.new(0.5, 0))
avisoToast.Visible = false
avisoToast.ZIndex = 95
MedievalUI.limitarTamano(avisoToast, Vector2.new(220, 38), Vector2.new(420, 56))

local lblAviso = MedievalUI.etiqueta(avisoToast, "TextoAviso", "", UDim2.fromScale(0.05, 0.12), UDim2.fromScale(0.9, 0.76), Paleta.OroBrillante, MedievalUI.Fuentes.Negrita)
lblAviso.ZIndex = 96

local tokenAviso = 0
local function mostrarAviso(mensaje: string)
	tokenAviso += 1
	local miToken = tokenAviso
	lblAviso.Text = MedievalUI.sinTeclas(mensaje)
	avisoToast.Visible = true
	task.delay(2.2, function()
		if miToken == tokenAviso then
			avisoToast.Visible = false
		end
	end)
end

-- ============================================================================
-- BARRA SUPERIOR DERECHA DEL HUD (BOTONES ACCESIBLES EN PC Y MÓVIL)
-- ============================================================================
-- (2026-12-02) Tres accesos de tamano fijo en una sola linea: Mapa [M], Mochila [B] y Menu [Tab].
-- (2026-12-04) Las medidas salen de ControladorInputs.barraSuperior(): en telefono es mas pequena (64 x 34 px
-- por boton) para dejar la pantalla libre; se recoloca al girar el movil o cambiar de dispositivo.
local barraHUD = Instance.new("Frame")
barraHUD.Name = "BarraAccesosHUD"
barraHUD.AnchorPoint = Vector2.new(1, 0)
barraHUD.BackgroundTransparency = 1
barraHUD.Parent = gui

local hudLayout = Instance.new("UIListLayout")
hudLayout.FillDirection = Enum.FillDirection.Horizontal
hudLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
hudLayout.VerticalAlignment = Enum.VerticalAlignment.Center
hudLayout.Padding = UDim.new(0, 6)
hudLayout.SortOrder = Enum.SortOrder.LayoutOrder
hudLayout.Parent = barraHUD

type BotonHUD = { boton: TextButton, nombre: TextLabel, tecla: TextLabel }
local botonesHUD: { BotonHUD } = {}

-- Medidas y teclas segun la pantalla. En tactil no se ve la tecla ([M], [B], [Tab]) y el nombre se centra.
-- Se repite al cambiar de pantalla o de tipo de entrada (el Emulador de Studio activa el tactil a mitad).
local function ajustarBarraHUD()
	local m = ControladorInputs.barraSuperior()
	local tactil = ControladorInputs.esTactil()
	-- Ancho = el del panel de misiones en PC (cuelga justo debajo)
	barraHUD.Position = UDim2.new(1, -m.margen, m.yEscala, 0)
	barraHUD.Size = UDim2.fromOffset(m.anchoBoton * 3 + m.separacion * 2, m.alto)
	hudLayout.Padding = UDim.new(0, m.separacion)
	for _, b in ipairs(botonesHUD) do
		b.boton.Size = UDim2.fromOffset(m.anchoBoton, m.alto)
		b.nombre.TextSize = m.textoBoton
		b.tecla.Visible = not tactil
		b.nombre.Position = UDim2.new(0, if tactil then 4 else 9, 0, 0)
		b.nombre.Size = UDim2.new(1, if tactil then -8 else -40, 1, 0)
		b.nombre.TextXAlignment = if tactil then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
	end
end

local function crearBotonHUD(orden: number, icono: string, teclaPC: string, callback: () -> ()): TextButton
	local btn = MedievalUI.botonMedieval(barraHUD, "BtnHUD_" .. orden, "", UDim2.new(), UDim2.fromOffset(96, 30))
	btn.LayoutOrder = orden
	btn.TextScaled = false
	-- El tamano lo fija ajustarBarraHUD (en tablet ya es de 44 px; en telefono, compacto)
	local minimo = btn:FindFirstChildOfClass("UISizeConstraint")
	if minimo then
		minimo:Destroy()
	end
	local corner = btn:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = UDim.new(0, 7)
	end
	MedievalUI.degradado(btn, Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 150))
	local nombre = MedievalUI.etiqueta(btn, "Nombre", icono, UDim2.new(0, if esTactil then 4 else 9, 0, 0), UDim2.new(1, if esTactil then -8 else -40, 1, 0), Paleta.TextoClaro, MedievalUI.Fuentes.Negrita, if esTactil then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left)
	nombre.TextScaled = false
	nombre.TextSize = if esTactil then 15 else 13
	MedievalUI.textoLegible(nombre)
	-- Tecla (solo se ve sin pantalla tactil: ajustarBarraHUD)
	local tecla = MedievalUI.etiqueta(btn, "Tecla", teclaPC, UDim2.new(1, -6, 0.5, 0), UDim2.fromOffset(if #teclaPC > 1 then 28 else 18, 18), Paleta.OroBrillante, MedievalUI.Fuentes.Negrita)
	tecla.AnchorPoint = Vector2.new(1, 0.5)
	tecla.TextScaled = false
	tecla.TextSize = 11
	tecla.BackgroundTransparency = 0.3
	tecla.BackgroundColor3 = Paleta.Sombra
	MedievalUI.redondear(tecla, 0.3)
	table.insert(botonesHUD, { boton = btn, nombre = nombre, tecla = tecla })
	MedievalUI.efectoHover(btn)
	btn.Activated:Connect(callback)
	return btn
end

crearBotonHUD(1, "Mapa", "M", function()
	ControladorInputs.alternarVentana("Mapa")
end)
crearBotonHUD(2, "Mochila", "B", function()
	ControladorInputs.alternarVentana("Inventario")
end)
crearBotonHUD(3, "Menú", "Tab", function()
	ControladorInputs.alternarVentana("MenuJuego")
end)
ajustarBarraHUD()
ControladorInputs.alCambiarPantalla(function()
	ajustarBarraHUD()
end)

-- ============================================================================
-- DATOS DEL SERVIDOR (Player.InventarioDatos)
-- ============================================================================
local datos: Folder? = nil

-- Copia local de la distribución; se actualiza al instante al mover (optimista) y se corrige con
-- los atributos que publica el servidor.
local ranurasLocales: { [string]: string } = {}

local function itemEn(id: string): string?
	return ranurasLocales[id]
end

local function sincronizarDesdeServidor()
	local carpeta = datos
	if not carpeta then
		return
	end
	table.clear(ranurasLocales)
	for id, valor in pairs(carpeta:GetAttributes()) do
		if type(valor) == "string" and valor ~= "" then
			ranurasLocales[id] = valor
		end
	end
end

-- ============================================================================
-- VENTANA PRINCIPAL
-- ============================================================================
local fondo = Instance.new("Frame")
fondo.Name = "FondoInventario"
fondo.Size = UDim2.fromScale(1, 1)
fondo.BackgroundColor3 = Paleta.Sombra
fondo.BackgroundTransparency = 0.45
fondo.Visible = false
fondo.ZIndex = 30
fondo.Parent = gui

-- Ventana compacta: ~56% del ancho de pantalla (antes 68%) y como mucho 760 x 434 px (antes 900 x 562).
-- La proporcion pasa de 1.6 a 1.75 para dejar sitio a la columna de armadura sin encoger la rejilla
-- mas de lo necesario.
-- (2026-12-02) Centrada algo mas abajo (0.54 en vez de 0.45): encima queda a la vista el panel de misiones
-- activas (PanelMisionesHUD, que se dibuja por encima de la Mochila) y debajo sigue libre la Hotbar.
local ventana = MedievalUI.panelMadera(fondo, "VentanaInventario", UDim2.fromScale(0.5, 0.54), UDim2.fromScale(0.56, 0.6), Vector2.new(0.5, 0.5))
ventana.ZIndex = 31
MedievalUI.aspecto(ventana, 1.75)
MedievalUI.limitarTamano(ventana, Vector2.new(364, 208), Vector2.new(760, 434))

local cabecera = Instance.new("Frame")
cabecera.Name = "Cabecera"
cabecera.Size = UDim2.fromScale(1, 0.12)
cabecera.BorderSizePixel = 0
cabecera.ZIndex = 32
cabecera.Parent = ventana
MedievalUI.fondoMadera(cabecera, Color3.fromRGB(88, 64, 44), Color3.fromRGB(48, 35, 25))
MedievalUI.redondear(cabecera, 0.12)

-- Filete dorado bajo la cabecera
local fileteCabecera = Instance.new("Frame")
fileteCabecera.Name = "FileteOro"
fileteCabecera.AnchorPoint = Vector2.new(0.5, 0)
fileteCabecera.Position = UDim2.fromScale(0.5, 0.122)
fileteCabecera.Size = UDim2.new(0.96, 0, 0, 2)
fileteCabecera.BackgroundColor3 = Paleta.Oro
fileteCabecera.BorderSizePixel = 0
fileteCabecera.ZIndex = 33
fileteCabecera.Parent = ventana
MedievalUI.degradado(fileteCabecera, Paleta.OroApagado, Paleta.OroBrillante, 0).Transparency =
	NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.85), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 0.85) })

local titulo = MedievalUI.etiqueta(cabecera, "Titulo", "MOCHILA DEL AVENTURERO", UDim2.fromScale(0.03, 0.15), UDim2.fromScale(0.55, 0.7), Paleta.OroBrillante, MedievalUI.Fuentes.Titulo, Enum.TextXAlignment.Left)
titulo.ZIndex = 33

local lblContador = MedievalUI.etiqueta(cabecera, "Contador", "0 / 30", UDim2.fromScale(0.6, 0.22), UDim2.fromScale(0.25, 0.56), Paleta.TextoSecundario, MedievalUI.Fuentes.Cuerpo, Enum.TextXAlignment.Right)
lblContador.ZIndex = 33

local btnCerrar = MedievalUI.botonMedieval(cabecera, "BtnCerrar", "X", UDim2.fromScale(0.985, 0.5), UDim2.fromScale(0.08, 0.78), Paleta.RojoCerrar)
btnCerrar.AnchorPoint = Vector2.new(1, 0.5)
btnCerrar.ZIndex = 33
MedievalUI.aspecto(btnCerrar, 1).DominantAxis = Enum.DominantAxis.Height
if not esTactil then
	-- El minimo tactil de 44 px hacia que la X desbordara la cabecera en ventanas pequenas
	local minimo = btnCerrar:FindFirstChildOfClass("UISizeConstraint")
	if minimo then
		minimo:Destroy()
	end
end
btnCerrar.Activated:Connect(function()
	ControladorInputs.cerrarTodasLasVentanas()
end)

-- Distribucion horizontal (fracciones del ancho de la ventana):
--   armadura 0.015-0.13 | rejilla 0.14-0.70 | detalle 0.715-0.985
-- Rejilla de 30 ranuras (6 x 5) con celdas cuadradas
local zonaRejilla = Instance.new("Frame")
zonaRejilla.Name = "ZonaRejilla"
zonaRejilla.Position = UDim2.fromScale(0.14, 0.15)
zonaRejilla.Size = UDim2.fromScale(0.56, 0.81)
zonaRejilla.BackgroundTransparency = 1
zonaRejilla.ZIndex = 32
zonaRejilla.Parent = ventana

local rejilla = Instance.new("Frame")
rejilla.Name = "Rejilla"
rejilla.AnchorPoint = Vector2.new(0.5, 0.5)
rejilla.Position = UDim2.fromScale(0.5, 0.5)
rejilla.Size = UDim2.fromScale(1, 1)
rejilla.BackgroundColor3 = Paleta.MaderaMedia
rejilla.BackgroundTransparency = 0.5
rejilla.BorderSizePixel = 0
rejilla.ZIndex = 32
rejilla.Parent = zonaRejilla
MedievalUI.redondear(rejilla, 0.03)
MedievalUI.aspecto(rejilla, COLUMNAS / FILAS)

local relleno = Instance.new("UIPadding")
relleno.PaddingTop = UDim.new(0.02, 0)
relleno.PaddingBottom = UDim.new(0.02, 0)
relleno.PaddingLeft = UDim.new(0.0167, 0)
relleno.PaddingRight = UDim.new(0.0167, 0)
relleno.Parent = rejilla

local ESPACIO_X = 0.012
local ESPACIO_Y = ESPACIO_X * COLUMNAS / FILAS
local gridLayout = Instance.new("UIGridLayout")
gridLayout.CellPadding = UDim2.fromScale(ESPACIO_X, ESPACIO_Y)
gridLayout.CellSize = UDim2.fromScale((1 - ESPACIO_X * (COLUMNAS - 1)) / COLUMNAS, (1 - ESPACIO_Y * (FILAS - 1)) / FILAS)
gridLayout.FillDirection = Enum.FillDirection.Horizontal
gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
gridLayout.VerticalAlignment = Enum.VerticalAlignment.Center
gridLayout.Parent = rejilla
MedievalUI.aspecto(gridLayout, 1) -- celdas siempre cuadradas

type RanuraMochila = {
	id: string,
	boton: TextButton,
	borde: UIStroke,
	vista: ViewportFrame,
	lblNombre: TextLabel,
	lblCantidad: TextLabel,
	clave: string,
}

local ranurasMochila: { RanuraMochila } = {}
local ranuraPorId: { [string]: RanuraMochila } = {}

for i = 1, RANURAS do
	local boton = Instance.new("TextButton")
	boton.Name = "Ranura_" .. i
	boton.LayoutOrder = i
	boton.Text = ""
	boton.AutoButtonColor = false
	boton.BackgroundColor3 = Paleta.MaderaOscura
	boton.BackgroundTransparency = 0.05
	boton.BorderSizePixel = 0
	boton.ZIndex = 33
	boton.Parent = rejilla
	MedievalUI.redondear(boton, 0.14)
	-- Hueco "hundido": mas claro arriba y oscuro abajo (multiplica el color que pone pintarTodo)
	MedievalUI.degradado(boton, Color3.fromRGB(255, 250, 244), Color3.fromRGB(150, 146, 142))
	local borde = MedievalUI.borde(boton, Paleta.OroApagado, 1.4)

	local numero = MedievalUI.etiqueta(boton, "Numero", tostring(i), UDim2.fromScale(0.07, 0.04), UDim2.fromScale(0.34, 0.2), Paleta.OroApagado, MedievalUI.Fuentes.Cuerpo, Enum.TextXAlignment.Left)
	numero.TextTransparency = 0.45
	numero.ZIndex = 35

	local vista = Instance.new("ViewportFrame")
	vista.Name = "Vista3D"
	vista.BackgroundTransparency = 1
	vista.Position = UDim2.fromScale(0.1, 0.1)
	vista.Size = UDim2.fromScale(0.8, 0.66)
	vista.Ambient = Color3.fromRGB(190, 185, 180)
	vista.LightColor = Color3.fromRGB(255, 244, 224)
	vista.LightDirection = Vector3.new(-1, -1, -1)
	vista.ZIndex = 34
	vista.Active = false
	vista.Parent = boton

	local lblNombre = MedievalUI.etiqueta(boton, "Nombre", "", UDim2.fromScale(0.05, 0.76), UDim2.fromScale(0.9, 0.2), Paleta.TextoClaro, MedievalUI.Fuentes.Cuerpo)
	lblNombre.ZIndex = 35

	-- Cantidad de los materiales apilables (Carbon, Cuarzo): "x12" en la esquina superior derecha
	local lblCantidad = MedievalUI.etiqueta(boton, "Cantidad", "", UDim2.fromScale(0.5, 0.04), UDim2.fromScale(0.44, 0.22), Paleta.OroBrillante, MedievalUI.Fuentes.Negrita, Enum.TextXAlignment.Right)
	lblCantidad.ZIndex = 36

	local r: RanuraMochila = { id = "M" .. i, boton = boton, borde = borde, vista = vista, lblNombre = lblNombre, lblCantidad = lblCantidad, clave = "" }
	ranurasMochila[i] = r
	ranuraPorId[r.id] = r
end

-- ============================================================================
-- COLUMNA DE ARMADURA (izquierda): Casco, Coraza y Pernera
-- ============================================================================
local columnaArmadura = Instance.new("Frame")
columnaArmadura.Name = "ColumnaArmadura"
columnaArmadura.Position = UDim2.fromScale(0.015, 0.15)
columnaArmadura.Size = UDim2.fromScale(0.115, 0.81)
columnaArmadura.BackgroundColor3 = Paleta.MaderaMedia
columnaArmadura.BackgroundTransparency = 0.5
columnaArmadura.BorderSizePixel = 0
columnaArmadura.ZIndex = 32
columnaArmadura.Parent = ventana
MedievalUI.redondear(columnaArmadura, 0.08)
MedievalUI.borde(columnaArmadura, Paleta.OroApagado, 1.2)

local lblArmadura = MedievalUI.etiqueta(columnaArmadura, "Titulo", "ARMADURA", UDim2.fromScale(0.06, 0.015), UDim2.fromScale(0.88, 0.06), Paleta.Oro, MedievalUI.Fuentes.Negrita)
lblArmadura.ZIndex = 33

-- Silueta (plantilla) de cada pieza, dibujada con Frames: no depende de imagenes externas.
-- Coordenadas en fracciones del icono cuadrado.
type Trazo = { pos: Vector2, tam: Vector2, radio: number, oscuro: boolean?, color: Color3?, giro: number? }
local SILUETAS: { [string]: { Trazo } } = {
	-- Mascota: cara de conejo (orejas, cabeza, ojos y hocico) con un corazón abajo a la derecha
	Mascota = {
		{ pos = Vector2.new(0.17, 0.0), tam = Vector2.new(0.14, 0.42), radio = 0.5 }, -- oreja izq.
		{ pos = Vector2.new(0.41, 0.0), tam = Vector2.new(0.14, 0.42), radio = 0.5 }, -- oreja der.
		{ pos = Vector2.new(0.205, 0.07), tam = Vector2.new(0.06, 0.26), radio = 0.5, color = COLOR_MASCOTA }, -- interior
		{ pos = Vector2.new(0.445, 0.07), tam = Vector2.new(0.06, 0.26), radio = 0.5, color = COLOR_MASCOTA },
		{ pos = Vector2.new(0.06, 0.3), tam = Vector2.new(0.6, 0.52), radio = 0.5 }, -- cabeza
		{ pos = Vector2.new(0.2, 0.47), tam = Vector2.new(0.08, 0.09), radio = 0.5, oscuro = true }, -- ojos
		{ pos = Vector2.new(0.44, 0.47), tam = Vector2.new(0.08, 0.09), radio = 0.5, oscuro = true },
		{ pos = Vector2.new(0.33, 0.6), tam = Vector2.new(0.06, 0.05), radio = 0.5, oscuro = true }, -- hocico
		{ pos = Vector2.new(0.58, 0.58), tam = Vector2.new(0.22, 0.22), radio = 0.5, color = COLOR_MASCOTA }, -- corazón
		{ pos = Vector2.new(0.74, 0.58), tam = Vector2.new(0.22, 0.22), radio = 0.5, color = COLOR_MASCOTA },
		{ pos = Vector2.new(0.645, 0.645), tam = Vector2.new(0.25, 0.25), radio = 0.12, color = COLOR_MASCOTA, giro = 45 },
	},
	Casco = {
		{ pos = Vector2.new(0.44, 0.02), tam = Vector2.new(0.12, 0.16), radio = 0.3 }, -- cresta
		{ pos = Vector2.new(0.18, 0.1), tam = Vector2.new(0.64, 0.52), radio = 0.5 }, -- cupula
		{ pos = Vector2.new(0.18, 0.36), tam = Vector2.new(0.64, 0.46), radio = 0.14 }, -- carrilleras
		{ pos = Vector2.new(0.12, 0.74), tam = Vector2.new(0.76, 0.1), radio = 0.4 }, -- gola
		{ pos = Vector2.new(0.25, 0.44), tam = Vector2.new(0.5, 0.08), radio = 0.4, oscuro = true }, -- visera
		{ pos = Vector2.new(0.46, 0.4), tam = Vector2.new(0.08, 0.32), radio = 0.3 }, -- nasal
		{ pos = Vector2.new(0.3, 0.6), tam = Vector2.new(0.1, 0.12), radio = 0.3, oscuro = true }, -- respiraderos
		{ pos = Vector2.new(0.6, 0.6), tam = Vector2.new(0.1, 0.12), radio = 0.3, oscuro = true },
	},
	Coraza = {
		{ pos = Vector2.new(0.04, 0.1), tam = Vector2.new(0.3, 0.2), radio = 0.5 }, -- hombrera izq.
		{ pos = Vector2.new(0.66, 0.1), tam = Vector2.new(0.3, 0.2), radio = 0.5 }, -- hombrera der.
		{ pos = Vector2.new(0.2, 0.14), tam = Vector2.new(0.6, 0.6), radio = 0.22 }, -- peto
		{ pos = Vector2.new(0.37, 0.12), tam = Vector2.new(0.26, 0.1), radio = 0.5, oscuro = true }, -- cuello
		{ pos = Vector2.new(0.485, 0.24), tam = Vector2.new(0.03, 0.42), radio = 0.3, oscuro = true }, -- arista
		{ pos = Vector2.new(0.22, 0.7), tam = Vector2.new(0.56, 0.08), radio = 0.3, oscuro = true }, -- cinturon
		{ pos = Vector2.new(0.26, 0.78), tam = Vector2.new(0.22, 0.16), radio = 0.2 }, -- faldones
		{ pos = Vector2.new(0.52, 0.78), tam = Vector2.new(0.22, 0.16), radio = 0.2 },
	},
	Pernera = {
		{ pos = Vector2.new(0.2, 0.04), tam = Vector2.new(0.6, 0.12), radio = 0.3 }, -- cinturon
		{ pos = Vector2.new(0.22, 0.14), tam = Vector2.new(0.25, 0.72), radio = 0.25 }, -- pierna izq.
		{ pos = Vector2.new(0.53, 0.14), tam = Vector2.new(0.25, 0.72), radio = 0.25 }, -- pierna der.
		{ pos = Vector2.new(0.2, 0.42), tam = Vector2.new(0.29, 0.12), radio = 0.5, oscuro = true }, -- rodilleras
		{ pos = Vector2.new(0.51, 0.42), tam = Vector2.new(0.29, 0.12), radio = 0.5, oscuro = true },
		{ pos = Vector2.new(0.14, 0.82), tam = Vector2.new(0.33, 0.12), radio = 0.4 }, -- escarpes
		{ pos = Vector2.new(0.53, 0.82), tam = Vector2.new(0.33, 0.12), radio = 0.4 },
		{ pos = Vector2.new(0.47, 0.06), tam = Vector2.new(0.06, 0.1), radio = 0.3, oscuro = true }, -- hebilla
	},
}

local function crearSilueta(padre: GuiObject, tipo: string): Frame
	local silueta = Instance.new("Frame")
	silueta.Name = "Silueta" .. tipo
	silueta.AnchorPoint = Vector2.new(0.5, 0.5)
	silueta.Position = UDim2.fromScale(0.5, 0.5)
	silueta.Size = UDim2.fromScale(0.72, 0.72)
	silueta.BackgroundTransparency = 1
	silueta.ZIndex = 34
	silueta.Parent = padre
	MedievalUI.aspecto(silueta, 1)
	for i, t in ipairs(SILUETAS[tipo] or {}) do
		local f = Instance.new("Frame")
		f.Name = "Trazo" .. i
		f.Position = UDim2.fromScale(t.pos.X, t.pos.Y)
		f.Size = UDim2.fromScale(t.tam.X, t.tam.Y)
		f.Rotation = t.giro or 0
		f.BorderSizePixel = 0
		f.BackgroundColor3 = t.color or (if t.oscuro then Paleta.MaderaOscura else Paleta.OroApagado)
		f.BackgroundTransparency = if t.oscuro then 0.1 elseif t.color then 0.25 else 0.45
		f.ZIndex = if t.oscuro or t.color then 36 else 35
		f.Parent = silueta
		MedievalUI.redondear(f, t.radio)
	end
	return silueta
end

type RanuraArmadura = {
	id: string,
	def: DefArmadura,
	boton: TextButton,
	borde: UIStroke,
	vista: ViewportFrame,
	silueta: Frame,
	clave: string,
}

local ranurasArmadura: { RanuraArmadura } = {}
local armaduraPorId: { [string]: RanuraArmadura } = {}

-- (2026-12-04) Las tres piezas se compactan (0.205 de alto cada una) para dejar debajo, separada por un
-- filete, la ranura de MASCOTA con su propio marco.
local ENTRADAS: { { def: DefArmadura, y: number, alto: number } } = {
	{ def = ARMADURA[1], y = 0.075, alto = 0.2 },
	{ def = ARMADURA[2], y = 0.28, alto = 0.2 },
	{ def = ARMADURA[3], y = 0.485, alto = 0.2 },
	{ def = DEF_MASCOTA, y = 0.745, alto = 0.22 },
}

-- Filete y marco propio de la ranura de mascota
local fileteMascota = Instance.new("Frame")
fileteMascota.Name = "FileteMascota"
fileteMascota.AnchorPoint = Vector2.new(0.5, 0)
fileteMascota.Position = UDim2.fromScale(0.5, 0.703)
fileteMascota.Size = UDim2.new(0.8, 0, 0, 2)
fileteMascota.BackgroundColor3 = COLOR_MASCOTA
fileteMascota.BackgroundTransparency = 0.35
fileteMascota.BorderSizePixel = 0
fileteMascota.ZIndex = 33
fileteMascota.Parent = columnaArmadura

local marcoMascota = Instance.new("Frame")
marcoMascota.Name = "MarcoMascota"
marcoMascota.AnchorPoint = Vector2.new(0.5, 0)
marcoMascota.Position = UDim2.fromScale(0.5, 0.722)
marcoMascota.Size = UDim2.fromScale(0.94, 0.265)
marcoMascota.BackgroundColor3 = Color3.fromRGB(70, 40, 46)
marcoMascota.BackgroundTransparency = 0.55
marcoMascota.BorderSizePixel = 0
marcoMascota.ZIndex = 32
marcoMascota.Parent = columnaArmadura
MedievalUI.redondear(marcoMascota, 0.14)
MedievalUI.borde(marcoMascota, COLOR_MASCOTA, 1.2).Transparency = 0.3

for _, e in ipairs(ENTRADAS) do
	local def = e.def
	local esMascota = def.id == RANURA_MASCOTA
	local entrada = Instance.new("Frame")
	entrada.Name = "Entrada_" .. def.tipo
	entrada.AnchorPoint = Vector2.new(0.5, 0)
	entrada.Position = UDim2.fromScale(0.5, e.y)
	entrada.Size = UDim2.fromScale(1, e.alto)
	entrada.BackgroundTransparency = 1
	entrada.ZIndex = 33
	entrada.Parent = columnaArmadura

	local boton = Instance.new("TextButton")
	boton.Name = "Ranura_" .. def.id
	boton.AnchorPoint = Vector2.new(0.5, 0)
	boton.Position = UDim2.fromScale(0.5, 0)
	boton.Size = UDim2.fromScale(0.78, 0.76)
	boton.Text = ""
	boton.AutoButtonColor = false
	boton.BackgroundColor3 = Paleta.MaderaOscura
	boton.BackgroundTransparency = 0.05
	boton.BorderSizePixel = 0
	boton.ZIndex = 33
	boton.Parent = entrada
	MedievalUI.aspecto(boton, 1)
	MedievalUI.redondear(boton, if esMascota then 0.5 else 0.14) -- la de mascota, redonda: se distingue
	local borde = MedievalUI.borde(boton, if esMascota then COLOR_MASCOTA else Paleta.OroApagado, 1.4)

	local silueta = crearSilueta(boton, def.tipo)

	local vista = Instance.new("ViewportFrame")
	vista.Name = "Vista3D"
	vista.BackgroundTransparency = 1
	vista.Position = UDim2.fromScale(0.08, 0.08)
	vista.Size = UDim2.fromScale(0.84, 0.84)
	vista.Ambient = Color3.fromRGB(190, 185, 180)
	vista.LightColor = Color3.fromRGB(255, 244, 224)
	vista.LightDirection = Vector3.new(-1, -1, -1)
	vista.ZIndex = 37
	vista.Active = false
	vista.Parent = boton

	local lbl = MedievalUI.etiqueta(entrada, "Tipo", def.titulo, UDim2.fromScale(0, 0.78), UDim2.fromScale(1, 0.2), if esMascota then COLOR_MASCOTA else Paleta.TextoSecundario, MedievalUI.Fuentes.Negrita)
	lbl.ZIndex = 33

	local r: RanuraArmadura = { id = def.id, def = def, boton = boton, borde = borde, vista = vista, silueta = silueta, clave = "" }
	table.insert(ranurasArmadura, r)
	armaduraPorId[def.id] = r
end

-- TipoArmadura de la Tool de un objeto (nil si no es una pieza de armadura)
local function tipoArmaduraDe(item: string?): string?
	if not item or MedievalUI.esMaterial(item) then
		return nil
	end
	local tool = MedievalUI.buscarTool(player, item)
	local tipo = tool and tool:GetAttribute("TipoArmadura")
	return if type(tipo) == "string" then tipo else nil
end

-- ¿Es un invocador de mascota? (Tool con TipoObjeto = "Mascota" o definicion de ReplicatedStorage.Mascotas)
local function esInvocador(item: string?): boolean
	if not item or MedievalUI.esMaterial(item) then
		return false
	end
	return MedievalUI.esInvocadorMascota(item, MedievalUI.buscarTool(player, item))
end

-- Arma principal (Espada, Maza...) y escudo, igual que SistemaInventario (por nombre o atributo de la Tool)
local function esArmaPrincipal(nombre: string?): boolean
	if not nombre or MedievalUI.esMaterial(nombre) then
		return false
	end
	-- (2026-12-05) El Baculo de Amatista es arma principal aunque su Tool aun no haya llegado
	-- (2026-12-09) Igual el Hacha Vikinga y el Arco Esqueleto (SistemaInventario.ARMAS_POR_NOMBRE)
	if nombre == "Espada" or nombre == "BaculoAmatista" or nombre == "HachaVikinga" or nombre == "ArcoEsqueleto" or nombre == "GuadanaEspectral" then
		return true
	end
	local tool = MedievalUI.buscarTool(player, nombre)
	local tipo = tool and tool:GetAttribute("TipoArma")
	return type(tipo) == "string" and tipo ~= ""
end

local function esEscudo(nombre: string?): boolean
	if not nombre or MedievalUI.esMaterial(nombre) then
		return false
	end
	if nombre == "Escudo" then
		return true
	end
	local tool = MedievalUI.buscarTool(player, nombre)
	return tool ~= nil and tool:GetAttribute("TipoObjeto") == "Escudo"
end

-- ¿Puede `nombre` (o nada) quedar en la ranura `id`? Mismas reglas que SistemaInventario.admiteEn.
-- Devuelve el motivo si no.
local function admisible(id: string, nombre: string?): (boolean, string?)
	-- Huecos 1 y 2: arma principal y escudo. Siempre con algo dentro (también al intercambiar).
	if id == "H1" then
		if not nombre then
			return false, "El hueco 1 lleva siempre un arma principal: cambia una por otra"
		end
		if not esArmaPrincipal(nombre) then
			return false, "El hueco 1 es solo para un arma principal (Espada, Maza...)"
		end
		return true, nil
	elseif id == "H2" then
		if not nombre then
			return false, "El hueco 2 lleva siempre un escudo: cambia uno por otro"
		end
		if not esEscudo(nombre) then
			return false, "El hueco 2 es solo para un escudo"
		end
		return true, nil
	end
	if not nombre then
		return true, nil
	end
	local enBarra = string.sub(id, 1, 1) == "H"
	-- (2026-12-04, noche) H3-H5 son para herramientas: armas y escudos solo a su hueco 1/2 o a la mochila.
	if enBarra and (esArmaPrincipal(nombre) or esEscudo(nombre)) then
		return false, "El arma principal va en el hueco 1 y el escudo en el 2 (o en la mochila)"
	end
	if MedievalUI.esMaterial(nombre) and enBarra then
		return false, "Los materiales se guardan en la mochila: no se pueden poner en la barra"
	end
	local invocador = esInvocador(nombre)
	if id == RANURA_MASCOTA then
		return invocador, if invocador then nil else AVISO_SOLO_MASCOTA
	elseif invocador then
		if enBarra or ARMADURA_POR_ID[id] then
			return false, AVISO_MASCOTA_SU_RANURA
		end
		return true, nil
	end
	local def = ARMADURA_POR_ID[id]
	local tipo = tipoArmaduraDe(nombre)
	if def and tipo ~= def.tipo then
		return false, string.format("Esa ranura es solo para %s %s", def.articulo, def.tipo)
	elseif tipo and enBarra then
		return false, "La armadura se equipa en sus ranuras (Casco, Coraza, Pernera), no en la barra"
	end
	return true, nil
end

-- Mover / intercambiar `origen` -> `destino`: valido en los dos sentidos
local function movimientoValido(origen: string, destino: string): (boolean, string?)
	local ok1, motivo1 = admisible(destino, ranurasLocales[origen])
	if not ok1 then
		return false, motivo1
	end
	return admisible(origen, ranurasLocales[destino])
end

-- Defensa que aporta una pieza de armadura puesta en su ranura (atributo Defensa de la Tool, que ponen
-- SistemaPicapedrero: Coraza de Cuarzo 5 > Casco 3 > Perneras 2, y SistemaForjaHierro: Coraza de Hierro 8 >
-- Casco 5 > Perneras 3)
local function defensaDe(item: string?): number
	if not item then
		return 0
	end
	local tool = MedievalUI.buscarTool(player, item)
	local d = tool and tool:GetAttribute("Defensa")
	return if type(d) == "number" then d else 0
end

-- Panel lateral: detalle del objeto seleccionado y Papelera
local panelLateral = Instance.new("Frame")
panelLateral.Name = "PanelDetalle"
panelLateral.Position = UDim2.fromScale(0.715, 0.15)
panelLateral.Size = UDim2.fromScale(0.27, 0.81)
panelLateral.BackgroundColor3 = Paleta.MaderaMedia
panelLateral.BackgroundTransparency = 0.25
panelLateral.BorderSizePixel = 0
panelLateral.ZIndex = 32
panelLateral.Parent = ventana
MedievalUI.redondear(panelLateral, 0.06)
MedievalUI.borde(panelLateral, Paleta.OroApagado, 1.2)

local marcoDetalle = Instance.new("Frame")
marcoDetalle.Name = "MarcoVista"
marcoDetalle.AnchorPoint = Vector2.new(0.5, 0)
marcoDetalle.Position = UDim2.fromScale(0.5, 0.04)
marcoDetalle.Size = UDim2.fromScale(0.8, 0.36)
marcoDetalle.BackgroundColor3 = Paleta.MaderaOscura
marcoDetalle.BorderSizePixel = 0
marcoDetalle.ZIndex = 33
marcoDetalle.Parent = panelLateral
MedievalUI.aspecto(marcoDetalle, 1)
MedievalUI.redondear(marcoDetalle, 0.12)
MedievalUI.borde(marcoDetalle, Paleta.OroApagado, 1.2)

local vistaDetalle = Instance.new("ViewportFrame")
vistaDetalle.Name = "VistaDetalle"
vistaDetalle.BackgroundTransparency = 1
vistaDetalle.Position = UDim2.fromScale(0.08, 0.08)
vistaDetalle.Size = UDim2.fromScale(0.84, 0.84)
vistaDetalle.Ambient = Color3.fromRGB(190, 185, 180)
vistaDetalle.LightColor = Color3.fromRGB(255, 244, 224)
vistaDetalle.LightDirection = Vector3.new(-1, -1, -1)
vistaDetalle.ZIndex = 34
vistaDetalle.Parent = marcoDetalle

local lblDetalleNombre = MedievalUI.etiqueta(panelLateral, "NombreDetalle", "", UDim2.fromScale(0.06, 0.42), UDim2.fromScale(0.88, 0.1), Paleta.OroBrillante, MedievalUI.Fuentes.Negrita)
lblDetalleNombre.ZIndex = 33

-- Ayuda segun la entrada ACTUAL (el Emulador de Studio activa el tactil a mitad de partida)
local function textoAyuda(): string
	return if MedievalUI.esTactil()
		then "Arrastra un objeto o tócalo y luego toca su destino.\nMantén pulsado para ver su nombre."
		else "Arrastra un objeto o haz clic en él y luego en su destino.\nHuecos 1 y 2: arma y escudo. Huecos 3, 4 y 5: barra rápida."
end
local lblDetalleAyuda = MedievalUI.etiqueta(panelLateral, "AyudaDetalle", textoAyuda(), UDim2.fromScale(0.06, 0.53), UDim2.fromScale(0.88, 0.2), Paleta.TextoSecundario, MedievalUI.Fuentes.Cuerpo)
lblDetalleAyuda.ZIndex = 33
lblDetalleAyuda.TextWrapped = true

-- Papelera (esquina inferior derecha de la ventana)
local papelera = Instance.new("TextButton")
papelera.Name = "Papelera"
papelera.AnchorPoint = Vector2.new(0.5, 1)
papelera.Position = UDim2.fromScale(0.5, 0.97)
papelera.Size = UDim2.fromScale(0.86, 0.2)
papelera.Text = ""
papelera.AutoButtonColor = false
papelera.BackgroundColor3 = Color3.fromRGB(70, 28, 24)
papelera.BorderSizePixel = 0
papelera.ZIndex = 33
papelera.Parent = panelLateral
MedievalUI.redondear(papelera, 0.18)
local bordePapelera = MedievalUI.borde(papelera, Paleta.RojoCerrar, 1.6)

-- Icono de cubo dibujado con Frames (no depende de fuentes ni imágenes)
local icono = Instance.new("Frame")
icono.Name = "Icono"
icono.AnchorPoint = Vector2.new(0, 0.5)
icono.Position = UDim2.fromScale(0.08, 0.5)
icono.Size = UDim2.fromScale(0.26, 0.72)
icono.BackgroundTransparency = 1
icono.ZIndex = 34
icono.Parent = papelera
MedievalUI.aspecto(icono, 0.8)
local function trazo(nombre: string, pos: UDim2, tam: UDim2)
	local f = Instance.new("Frame")
	f.Name = nombre
	f.Position = pos
	f.Size = tam
	f.BackgroundColor3 = Paleta.TextoClaro
	f.BorderSizePixel = 0
	f.ZIndex = 35
	f.Parent = icono
	MedievalUI.redondear(f, 0.3)
end
trazo("Asa", UDim2.fromScale(0.36, 0), UDim2.fromScale(0.28, 0.1))
trazo("Tapa", UDim2.fromScale(0.02, 0.1), UDim2.fromScale(0.96, 0.12))
trazo("Cubo", UDim2.fromScale(0.12, 0.28), UDim2.fromScale(0.76, 0.72))
for k = 0, 2 do
	local raya = Instance.new("Frame")
	raya.Name = "Raya" .. k
	raya.Position = UDim2.fromScale(0.27 + k * 0.19, 0.4)
	raya.Size = UDim2.fromScale(0.08, 0.5)
	raya.BackgroundColor3 = Color3.fromRGB(70, 28, 24)
	raya.BorderSizePixel = 0
	raya.ZIndex = 36
	raya.Parent = icono
end

local lblPapelera = MedievalUI.etiqueta(papelera, "Texto", "PAPELERA", UDim2.fromScale(0.36, 0.2), UDim2.fromScale(0.6, 0.6), Paleta.TextoClaro, MedievalUI.Fuentes.Negrita, Enum.TextXAlignment.Left)
lblPapelera.ZIndex = 34

-- ============================================================================
-- CAPA SUPERIOR: FANTASMA, RESALTES Y TOOLTIP (por encima de la Hotbar)
-- ============================================================================
local capa = Instance.new("ScreenGui")
capa.Name = "CapaArrastreInventario"
-- Sin IgnoreGuiInset: sus offsets coinciden con AbsolutePosition y con InputObject.Position
capa.IgnoreGuiInset = false
capa.ResetOnSpawn = false
capa.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
capa.DisplayOrder = 40
capa.Parent = playerGui

local function marco(nombre: string, color: Color3, grosor: number): Frame
	local f = Instance.new("Frame")
	f.Name = nombre
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 0.82
	f.BorderSizePixel = 0
	f.Visible = false
	f.Active = false
	f.ZIndex = 5
	f.Parent = capa
	MedievalUI.redondear(f, 0.16)
	MedievalUI.borde(f, color, grosor)
	return f
end
local resalteSeleccion = marco("ResalteSeleccion", Paleta.OroBrillante, 3)
local resalteDestino = marco("ResalteDestino", Paleta.VerdeActivo, 3)

local fantasma = Instance.new("Frame")
fantasma.Name = "Fantasma"
fantasma.AnchorPoint = Vector2.new(0.5, 0.5)
fantasma.BackgroundColor3 = Paleta.MaderaOscura
fantasma.BackgroundTransparency = 0.45
fantasma.BorderSizePixel = 0
fantasma.Visible = false
fantasma.Active = false
fantasma.ZIndex = 10
fantasma.Parent = capa
MedievalUI.redondear(fantasma, 0.16)
MedievalUI.borde(fantasma, Paleta.OroBrillante, 2)

local vistaFantasma = Instance.new("ViewportFrame")
vistaFantasma.Name = "Vista3D"
vistaFantasma.BackgroundTransparency = 1
vistaFantasma.Size = UDim2.fromScale(1, 1)
vistaFantasma.ImageTransparency = 0.3
vistaFantasma.Ambient = Color3.fromRGB(190, 185, 180)
vistaFantasma.LightColor = Color3.fromRGB(255, 244, 224)
vistaFantasma.LightDirection = Vector3.new(-1, -1, -1)
vistaFantasma.ZIndex = 11
vistaFantasma.Parent = fantasma

local lblFantasma = MedievalUI.etiqueta(fantasma, "Nombre", "", UDim2.fromScale(0.05, 0.72), UDim2.fromScale(0.9, 0.24), Paleta.TextoClaro, MedievalUI.Fuentes.Negrita)
lblFantasma.ZIndex = 12

local tooltip = MedievalUI.panelMadera(capa, "TooltipInventario", UDim2.new(), UDim2.fromOffset(190, 48), Vector2.new(0.5, 1))
tooltip.Visible = false
tooltip.Active = false
tooltip.ZIndex = 20
local lblTooltip = MedievalUI.etiqueta(tooltip, "Nombre", "", UDim2.fromScale(0.06, 0.08), UDim2.fromScale(0.88, 0.5), Paleta.OroBrillante, MedievalUI.Fuentes.Negrita)
lblTooltip.ZIndex = 21
local lblTooltipSub = MedievalUI.etiqueta(tooltip, "Ayuda", "", UDim2.fromScale(0.06, 0.56), UDim2.fromScale(0.88, 0.34), Paleta.TextoSecundario, MedievalUI.Fuentes.Cuerpo)
lblTooltipSub.ZIndex = 21

-- ============================================================================
-- VENTANA DE CONFIRMACIÓN (Papelera)
-- ============================================================================
local velo = Instance.new("Frame")
velo.Name = "ConfirmarEliminar"
velo.Size = UDim2.fromScale(1, 1)
velo.BackgroundColor3 = Paleta.Sombra
velo.BackgroundTransparency = 0.35
velo.Visible = false
velo.Active = true -- bloquea los clics a lo que hay debajo
velo.ZIndex = 80
velo.Parent = gui

local dialogo = MedievalUI.panelMadera(velo, "Dialogo", UDim2.fromScale(0.5, 0.45), UDim2.fromScale(0.36, 0.24), Vector2.new(0.5, 0.5))
dialogo.ZIndex = 81
MedievalUI.aspecto(dialogo, 2.2)
MedievalUI.limitarTamano(dialogo, Vector2.new(280, 127), Vector2.new(520, 236))

local lblPregunta = MedievalUI.etiqueta(dialogo, "Pregunta", "", UDim2.fromScale(0.06, 0.1), UDim2.fromScale(0.88, 0.42), Paleta.TextoClaro, MedievalUI.Fuentes.Negrita)
lblPregunta.ZIndex = 82
lblPregunta.TextWrapped = true

local btnConfirmar = MedievalUI.botonMedieval(dialogo, "Confirmar", "Confirmar", UDim2.fromScale(0.07, 0.6), UDim2.fromScale(0.4, 0.3), Paleta.RojoCerrar)
btnConfirmar.ZIndex = 82
local btnCancelar = MedievalUI.botonMedieval(dialogo, "Cancelar", "Cancelar", UDim2.fromScale(0.53, 0.6), UDim2.fromScale(0.4, 0.3), Paleta.MaderaClara)
btnCancelar.ZIndex = 82

-- ============================================================================
-- ESTADO DE INTERACCIÓN
-- ============================================================================
type Objetivo = { tipo: string, id: string, gui: GuiObject }
-- tipo: "M" (mochila), "H" (hueco de la Hotbar) o "Papelera"

type Pulsacion = {
	origen: Objetivo?,
	inicio: Vector2,
	input: InputObject,
	arrastrando: boolean,
	larga: boolean,
	avisado: boolean,
}

local seleccion: string? = nil
local pulsacion: Pulsacion? = nil
local pendienteEliminar: string? = nil
local pintarTodo: () -> ()

local function buscarTool(nombre: string): Tool?
	return MedievalUI.buscarTool(player, nombre)
end

local function nombreDe(id: string): string
	local item = itemEn(id)
	if not item then
		return ""
	end
	local nombre = MedievalUI.nombreObjeto(item, buscarTool(item))
	if MedievalUI.esMaterial(item) then
		return string.format("%s x%d", nombre, MedievalUI.cantidadMaterial(player, item))
	end
	return nombre
end

local function botonHotbar(indice: number): GuiObject?
	local hotbar = playerGui:FindFirstChild("Hotbar")
	local barra = hotbar and hotbar:FindFirstChild("BarraHotbar")
	local boton = barra and barra:FindFirstChild("Hueco_" .. indice)
	return if boton and boton:IsA("GuiObject") then boton else nil
end

local function guiDe(id: string): GuiObject?
	local tipo = string.sub(id, 1, 1)
	local n = tonumber(string.sub(id, 2))
	if tipo == "M" then
		local r = ranuraPorId[id]
		return r and r.boton
	elseif tipo == "A" then
		local a = armaduraPorId[id]
		return a and a.boton
	elseif tipo == "H" and n then
		return botonHotbar(n)
	end
	return nil
end

local function dentroDe(g: GuiObject, p: Vector2): boolean
	if not g.Visible then
		return false
	end
	local a, s = g.AbsolutePosition, g.AbsoluteSize
	return p.X >= a.X and p.X <= a.X + s.X and p.Y >= a.Y and p.Y <= a.Y + s.Y
end

-- Posición del puntero en el mismo sistema que AbsolutePosition. AbsolutePosition siempre se mide sin
-- la barra superior de Roblox (aunque la ScreenGui tenga IgnoreGuiInset), igual que InputObject.Position;
-- GetMouseLocation() sí la incluye, por eso se le resta el inset.
local function puntero(input: InputObject?): Vector2
	if input then
		return Vector2.new(input.Position.X, input.Position.Y)
	end
	local inset = GuiService:GetGuiInset()
	return UserInputService:GetMouseLocation() - inset
end

local function objetivoEn(p: Vector2): Objetivo?
	if dentroDe(papelera, p) then
		return { tipo = "Papelera", id = "Papelera", gui = papelera :: GuiObject }
	end
	for _, r in ipairs(ranurasMochila) do
		if dentroDe(r.boton, p) then
			return { tipo = "M", id = r.id, gui = r.boton :: GuiObject }
		end
	end
	for _, a in ipairs(ranurasArmadura) do
		if dentroDe(a.boton, p) then
			return { tipo = "A", id = a.id, gui = a.boton :: GuiObject }
		end
	end
	for i = 1, 5 do
		local b = botonHotbar(i)
		if b and dentroDe(b, p) then
			return { tipo = "H", id = "H" .. i, gui = b }
		end
	end
	return nil
end

local function colocarSobre(f: Frame, g: GuiObject?)
	if not g then
		f.Visible = false
		return
	end
	local margen = 3
	f.Position = UDim2.fromOffset(g.AbsolutePosition.X - margen, g.AbsolutePosition.Y - margen)
	f.Size = UDim2.fromOffset(g.AbsoluteSize.X + margen * 2, g.AbsoluteSize.Y + margen * 2)
	f.Visible = true
end

-- Tooltip (en las ranuras de armadura vacias muestra que pieza admiten)
local function mostrarTooltip(id: string, p: Vector2)
	local defArmadura = ARMADURA_POR_ID[id]
	local esRanuraMascota = id == RANURA_MASCOTA
	local nombre = nombreDe(id)
	if nombre == "" and esRanuraMascota then
		nombre = "Mascota (vacío)"
	elseif nombre == "" and defArmadura then
		nombre = defArmadura.tipo .. " (vacío)"
	end
	if nombre == "" then
		tooltip.Visible = false
		return
	end
	lblTooltip.Text = nombre
	local prefijo = string.sub(id, 1, 1)
	local item = itemEn(id)
	local mascota = if item then Mascotas.definicion(item) else nil
	lblTooltipSub.Text = if esRanuraMascota and mascota
		then "Te acompaña: " .. mascota.nombreCriatura
		elseif esRanuraMascota then "Pon aquí un objeto de mascota"
		elseif mascota then "Mascota: " .. mascota.nombreCriatura
		elseif defArmadura then "Ranura de armadura · " .. defArmadura.tipo
		elseif prefijo == "H" then "Hueco " .. string.sub(id, 2) .. " de la barra"
		else "Mochila · ranura " .. string.sub(id, 2)
	local ancho = math.clamp(#nombre * 10 + 40, 150, 280)
	tooltip.Size = UDim2.fromOffset(ancho, 48)
	local pantalla = capa.AbsoluteSize
	local x = math.clamp(p.X, ancho / 2 + 4, pantalla.X - ancho / 2 - 4)
	local y = math.max(p.Y - 16, 52)
	tooltip.Position = UDim2.fromOffset(x, y)
	tooltip.Visible = true
end

local function ocultarTooltip()
	tooltip.Visible = false
end

-- Detalle lateral
local claveDetalle = ""
local function pintarDetalle(id: string?)
	local item = id and itemEn(id)
	local clave = if item then item .. "_" .. tostring(buscarTool(item) ~= nil) else ""
	if clave ~= claveDetalle then
		claveDetalle = clave
		if item then
			MedievalUI.vistaObjeto(vistaDetalle, item, buscarTool(item), 1.05)
		else
			vistaDetalle:ClearAllChildren()
		end
	end
	if id and item and MedievalUI.esMaterial(item) then
		lblDetalleNombre.Text = nombreDe(id)
		-- Hierro y Lingote de Hierro tienen su propia ayuda (horno / yunque de la Herreria)
		lblDetalleAyuda.Text = MedievalUI.descripcionObjeto(item)
			or "Material apilable: +1 por cada golpe de Pico en su veta.\nVéndelo al Mercader. No se puede equipar."
	elseif id and item and esInvocador(item) then
		-- Objeto de mascota: en su ranura acompaña al jugador; en la mochila, no
		lblDetalleNombre.Text = MedievalUI.nombreObjeto(item, buscarTool(item))
		local def = Mascotas.definicion(item)
		local criatura = if def then def.nombreCriatura else "tu mascota"
		lblDetalleAyuda.Text = if id == RANURA_MASCOTA
			then string.format("%s te acompaña.\nArrástralo a la mochila para que se vaya.", criatura)
			else string.format("Invoca a %s.\nPonlo en la ranura MASCOTA (conejo y corazón).", criatura)
	elseif id and item then
		lblDetalleNombre.Text = MedievalUI.nombreObjeto(item, buscarTool(item))
		local tipoArmadura = tipoArmaduraDe(item)
		local defensa = defensaDe(item)
		local extra = MedievalUI.descripcionObjeto(item)
		lblDetalleAyuda.Text = if ARMADURA_POR_ID[id]
			then string.format("Armadura equipada (%s): +%d Defensa.\nArrástrala a la mochila para quitártela.", ARMADURA_POR_ID[id].tipo, defensa)
			elseif tipoArmadura then string.format("Pieza de armadura (%s, +%d Defensa).\nArrástrala a su ranura de la izquierda.", tipoArmadura, defensa)
			elseif id == "H1" then (if extra then extra .. "\n" else "") .. "Arma principal en la barra (hueco 1).\nCámbiala por otra arma principal: la anterior vuelve a su ranura."
			elseif id == "H2" then (if extra then extra .. "\n" else "") .. "Escudo en la barra (hueco 2).\nCámbialo por otro escudo: el anterior vuelve a su ranura."
			elseif string.sub(id, 1, 1) == "H" then (if extra then extra .. "\n" else "") .. "En el hueco " .. string.sub(id, 2) .. " de la barra.\nArrástralo a la mochila para guardarlo."
			else (if extra then extra .. "\n" else "") .. "Guardado en la mochila (no se puede usar).\nMuévelo a un hueco de la barra para equiparlo."
	else
		lblDetalleNombre.Text = ""
		lblDetalleAyuda.Text = textoAyuda()
	end
	-- En tactil sin atajos de teclado ("horno [E]" -> "horno")
	lblDetalleAyuda.Text = MedievalUI.sinTeclas(lblDetalleAyuda.Text)
end

local function seleccionar(id: string?)
	seleccion = id
	pintarTodo()
end

-- ============================================================================
-- ACCIONES (optimistas en local, validadas por el servidor)
-- ============================================================================
local function mover(origen: string, destino: string)
	if origen == destino then
		return
	end
	local item = itemEn(origen)
	if not item then
		return
	end
	local otro = ranurasLocales[destino]
	-- Materiales (nunca a la barra), armadura (solo su ranura) y mascota (solo la suya): igual que el servidor
	local valido, motivo = movimientoValido(origen, destino)
	if not valido then
		mostrarAviso(motivo or "Movimiento no valido")
		return
	end
	ranurasLocales[origen] = otro
	ranurasLocales[destino] = item
	MoverObjetoInventario:FireServer(origen, destino)
	seleccion = nil
	pintarTodo()
end

local function pedirConfirmacion(id: string)
	local item = itemEn(id)
	-- La Espada puede estar guardada en la mochila, pero no se borra (es el arma por defecto).
	if esFijo(id) or item == "Espada" or item == "Escudo" then
		mostrarAviso(AVISO_FIJOS)
		return
	end
	-- (2026-12-05) El Baculo de Amatista no se elimina (el servidor tambien lo impide)
	if item == "BaculoAmatista" then
		mostrarAviso("El Báculo de Amatista no se puede eliminar")
		return
	end
	-- (2026-12-07) El Libro de los Muertos es objeto de mision (el servidor tambien lo impide)
	if item == "LibroDeLosMuertos" then
		mostrarAviso("El Libro de los Muertos no se puede eliminar")
		return
	end
	-- (2026-12-22) Seta misteriosa: objeto de la mision del Demoledor (el servidor tambien lo impide)
	if item == "SetaMisteriosa" then
		mostrarAviso("La Seta misteriosa es un objeto de misión: no se puede eliminar")
		return
	end
	if not item then
		return
	end
	pendienteEliminar = id
	lblPregunta.Text = string.format("¿Eliminar %s permanentemente?", nombreDe(id))
	velo.Visible = true
	ocultarTooltip()
end

local function cerrarConfirmacion()
	pendienteEliminar = nil
	velo.Visible = false
end

btnConfirmar.Activated:Connect(function()
	local id = pendienteEliminar
	cerrarConfirmacion()
	if id and itemEn(id) then
		ranurasLocales[id] = nil
		EliminarObjetoInventario:FireServer(id)
		seleccion = nil
		pintarTodo()
	end
end)
btnCancelar.Activated:Connect(cerrarConfirmacion)

-- Clic/toque sin arrastre: seleccionar, mover al destino o usar la papelera.
local function alHacerClic(obj: Objetivo?)
	if not obj then
		return
	end
	if obj.tipo == "Papelera" then
		if seleccion then
			pedirConfirmacion(seleccion)
		else
			mostrarAviso("Selecciona un objeto o arrástralo a la papelera")
		end
		return
	end
	if not seleccion then
		if itemEn(obj.id) then
			seleccionar(obj.id)
		end
	elseif seleccion == obj.id then
		seleccionar(nil)
	else
		mover(seleccion :: string, obj.id)
	end
end

-- Soltar al terminar un arrastre
local function alSoltar(origen: Objetivo, destino: Objetivo?)
	if not destino or destino.id == origen.id then
		return
	end
	if destino.tipo == "Papelera" then
		pedirConfirmacion(origen.id)
	else
		mover(origen.id, destino.id)
	end
end

local function empezarArrastre(pul: Pulsacion)
	local origen = pul.origen
	if not origen then
		return
	end
	local item = itemEn(origen.id)
	if not item then
		return
	end
	pul.arrastrando = true
	ocultarTooltip()
	local tam = origen.gui.AbsoluteSize
	fantasma.Size = UDim2.fromOffset(tam.X * 0.95, tam.Y * 0.95)
	lblFantasma.Text = MedievalUI.nombreObjeto(item, buscarTool(item))
	MedievalUI.vistaObjeto(vistaFantasma, item, buscarTool(item))
	fantasma.Visible = true
	-- La ranura de origen se atenúa mientras su objeto "viaja"
	local r = ranuraPorId[origen.id] or armaduraPorId[origen.id]
	if r then
		r.vista.ImageTransparency = 0.7
	end
end

local function terminarPulsacion()
	local pul = pulsacion
	pulsacion = nil
	fantasma.Visible = false
	resalteDestino.Visible = false
	vistaFantasma:ClearAllChildren()
	if pul and pul.origen then
		local r = ranuraPorId[pul.origen.id] or armaduraPorId[pul.origen.id]
		if r then
			r.vista.ImageTransparency = 0
		end
	end
end

-- ============================================================================
-- PINTADO
-- ============================================================================
pintarTodo = function()
	local ocupadas = 0
	for _, r in ipairs(ranurasMochila) do
		local item = itemEn(r.id)
		local tool = item and buscarTool(item)
		if item then
			ocupadas += 1
		end
		local clave = if item then item .. "_" .. tostring(tool ~= nil) else ""
		if clave ~= r.clave then
			r.clave = clave
			if item then
				MedievalUI.vistaObjeto(r.vista, item, tool)
			else
				r.vista:ClearAllChildren()
			end
		end
		r.lblNombre.Text = if item then MedievalUI.nombreObjeto(item, tool) else ""
		r.lblCantidad.Text = if item and MedievalUI.esMaterial(item) then "x" .. tostring(MedievalUI.cantidadMaterial(player, item)) else ""
		local sel = seleccion == r.id
		r.borde.Color = if sel then Paleta.OroBrillante elseif item then Paleta.Oro else Paleta.OroApagado
		r.borde.Thickness = if sel then 2.6 else 1.4
		r.boton.BackgroundColor3 = if sel then Paleta.MaderaClara else Paleta.MaderaOscura
	end
	-- Armadura: vista 3D si hay pieza; si no, la silueta de plantilla
	for _, a in ipairs(ranurasArmadura) do
		local item = itemEn(a.id)
		local tool = item and buscarTool(item)
		if item then
			ocupadas += 1
		end
		local clave = if item then item .. "_" .. tostring(tool ~= nil) else ""
		if clave ~= a.clave then
			a.clave = clave
			if item then
				MedievalUI.vistaObjeto(a.vista, item, tool)
			else
				a.vista:ClearAllChildren()
			end
		end
		a.silueta.Visible = item == nil
		local sel = seleccion == a.id
		local colorVacio = if a.id == RANURA_MASCOTA then COLOR_MASCOTA else Paleta.OroApagado
		a.borde.Color = if sel then Paleta.OroBrillante elseif item then Paleta.Oro else colorVacio
		a.borde.Thickness = if sel then 2.6 else 1.4
		a.boton.BackgroundColor3 = if sel then Paleta.MaderaClara else Paleta.MaderaOscura
	end
	for _, id in ipairs({ "H3", "H4", "H5" }) do
		if itemEn(id) then
			ocupadas += 1
		end
	end
	lblContador.Text = string.format("Objetos: %d", ocupadas)
	if seleccion and not itemEn(seleccion) then
		seleccion = nil
	end
	pintarDetalle(seleccion)
	bordePapelera.Color = if seleccion then Paleta.OroBrillante else Paleta.RojoCerrar
end

-- ============================================================================
-- ENTRADA GLOBAL (ratón y táctil) MIENTRAS LA MOCHILA ESTÁ ABIERTA
-- ============================================================================
local function esPrimaria(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

UserInputService.InputBegan:Connect(function(input: InputObject)
	if not fondo.Visible or velo.Visible or pulsacion or not esPrimaria(input) then
		return
	end
	local p = puntero(input)
	local obj = objetivoEn(p)
	if not obj then
		return
	end
	local pul: Pulsacion = { origen = obj, inicio = p, input = input, arrastrando = false, larga = false, avisado = false }
	pulsacion = pul
	if input.UserInputType == Enum.UserInputType.Touch and obj.tipo ~= "Papelera" and itemEn(obj.id) then
		task.delay(PULSACION_LARGA, function()
			if pulsacion == pul and not pul.arrastrando then
				pul.larga = true
				mostrarTooltip(obj.id, puntero(input))
			end
		end)
	end
end)

UserInputService.InputChanged:Connect(function(input: InputObject)
	if not fondo.Visible or velo.Visible then
		return
	end
	local esRaton = input.UserInputType == Enum.UserInputType.MouseMovement
	local esToque = input.UserInputType == Enum.UserInputType.Touch
	if not esRaton and not esToque then
		return
	end
	local pul = pulsacion
	if pul and (esRaton or input == pul.input) then
		local p = puntero(input)
		local origen = pul.origen
		if not pul.arrastrando and origen and (p - pul.inicio).Magnitude > UMBRAL_ARRASTRE then
			if origen.tipo ~= "Papelera" and itemEn(origen.id) then
				empezarArrastre(pul)
			end
		end
		if pul.arrastrando then
			fantasma.Position = UDim2.fromOffset(p.X, p.Y)
			local destino = objetivoEn(p)
			if destino and destino.id ~= (origen and origen.id) then
				-- Verde si el objeto cabe ahi (y el que hay cabe en el origen); rojo si no o si es la papelera
				local valido = destino.tipo ~= "Papelera"
					and origen ~= nil
					and (movimientoValido(origen.id, destino.id))
				local color = if valido then Paleta.VerdeActivo else Paleta.RojoCerrar
				resalteDestino.BackgroundColor3 = color
				local trazo = resalteDestino:FindFirstChildOfClass("UIStroke")
				if trazo then
					trazo.Color = color
				end
				colocarSobre(resalteDestino, destino.gui)
			else
				resalteDestino.Visible = false
			end
		end
		return
	end
	-- Ratón sin pulsar: tooltip al pasar por encima de un objeto
	if esRaton then
		local p = puntero(input)
		local obj = objetivoEn(p)
		if obj and obj.tipo ~= "Papelera" and (itemEn(obj.id) or obj.tipo == "A") then
			mostrarTooltip(obj.id, p)
		else
			ocultarTooltip()
		end
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	local pul = pulsacion
	if not pul or not esPrimaria(input) then
		return
	end
	if input.UserInputType == Enum.UserInputType.Touch and input ~= pul.input then
		return
	end
	local p = puntero(input)
	if pul.arrastrando and pul.origen then
		local origen = pul.origen
		terminarPulsacion()
		alSoltar(origen, objetivoEn(p))
		return
	end
	terminarPulsacion()
	if pul.larga then
		ocultarTooltip()
	elseif not pul.avisado then
		alHacerClic(pul.origen)
	end
end)

-- Resalte de la selección (incluye los huecos de la Hotbar, que están en otra ScreenGui)
RunService.RenderStepped:Connect(function()
	if not fondo.Visible then
		return
	end
	local g = if seleccion then guiDe(seleccion) else nil
	colocarSobre(resalteSeleccion, g)
end)

-- ============================================================================
-- SINCRONIZACIÓN CON EL SERVIDOR Y CON LA MOCHILA DE ROBLOX
-- ============================================================================
task.spawn(function()
	local carpeta = player:WaitForChild("InventarioDatos", 60)
	if not carpeta or not carpeta:IsA("Folder") then
		warn("[Inventario] No llego Player.InventarioDatos (SistemaInventario)")
		return
	end
	datos = carpeta
	sincronizarDesdeServidor()
	pintarTodo()
	carpeta.AttributeChanged:Connect(function()
		sincronizarDesdeServidor()
		if fondo.Visible then
			pintarTodo()
		end
	end)
end)

-- Las vistas 3D necesitan la Tool: se repinta cuando entran o salen Tools
local function vigilar(contenedor: Instance)
	local function cambio(hijo: Instance)
		if hijo:IsA("Tool") and fondo.Visible then
			task.defer(pintarTodo)
		end
	end
	contenedor.ChildAdded:Connect(cambio)
	contenedor.ChildRemoved:Connect(cambio)
end
player.ChildAdded:Connect(function(hijo)
	if hijo:IsA("Backpack") then
		vigilar(hijo)
	end
end)
local mochilaActual = player:FindFirstChildOfClass("Backpack")
if mochilaActual then
	vigilar(mochilaActual)
end
player.CharacterAdded:Connect(vigilar)
if player.Character then
	vigilar(player.Character)
end

-- Materiales apilables: la cantidad ("xN") se repinta cuando cambia su contador del Perfil
task.spawn(function()
	local perfil = player:WaitForChild("Perfil", 60)
	if not perfil then
		return
	end
	local function vigilarMaterial(hijo: Instance)
		if hijo:IsA("IntValue") and MedievalUI.esMaterial(hijo.Name) then
			hijo.Changed:Connect(function()
				if fondo.Visible then
					pintarTodo()
				end
			end)
		end
	end
	for _, hijo in ipairs(perfil:GetChildren()) do
		vigilarMaterial(hijo)
	end
	perfil.ChildAdded:Connect(vigilarMaterial)
end)

-- ============================================================================
-- VINCULACIÓN CON CONTROLADOR DE INPUTS ([B] Y [M])
-- ============================================================================
ControladorInputs.registrarVentana("Inventario", function(abierta: boolean)
	fondo.Visible = abierta
	if abierta then
		sincronizarDesdeServidor()
		pintarTodo()
	else
		terminarPulsacion()
		cerrarConfirmacion()
		ocultarTooltip()
		seleccion = nil
		resalteSeleccion.Visible = false
	end
end)

ControladorInputs.vincularAccion("AlternarInventario", { Enum.KeyCode.B }, function()
	ControladorInputs.alternarVentana("Inventario")
end)

-- La tecla [M] (ventana "Mapa") la vincula ahora StarterGui.MapaMundo.MapaMundo.
