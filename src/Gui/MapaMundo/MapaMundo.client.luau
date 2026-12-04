--!strict
-- MapaMundo (StarterGui.MapaMundo.MapaMundo) — 2026-12-02
-- Ventana del mapa con la tecla [M] (o el boton "Mapa" de la barra de accesos del HUD).
-- El mapa del reino aun no esta dibujado: se muestra el pergamino EN BLANCO con su marco, una rejilla de
-- cartografo, la rosa de los vientos, la leyenda (zonas "por cartografiar") y la posicion del jugador.
-- Cuando exista la cartografia bastara con pintar dentro de `lienzo` (Frame en escala 0..1 por eje).
-- Comparte la exclusion mutua de ventanas con la Mochila y el Menu (ControladorInputs, ventana "Mapa").

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local ControladorInputs = require(ReplicatedStorage:WaitForChild("ControladorInputs"))

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui

MedievalUI.prepararScreenGui(gui, 19)
ControladorInputs.iniciar()

local Paleta = MedievalUI.Paleta
local Fuentes = MedievalUI.Fuentes

local TINTA = Color3.fromRGB(92, 64, 40)
local TINTA_SUAVE = Color3.fromRGB(150, 120, 84)
local PAPEL_CLARO = Color3.fromRGB(240, 226, 192)
local PAPEL_OSCURO = Color3.fromRGB(210, 188, 146)

-- Zonas conocidas del reino (solo leyenda; se iran pintando cuando se cartografie el mapa)
local LEYENDA: { { nombre: string, color: Color3 } } = {
	{ nombre = "Pueblo y plaza", color = Color3.fromRGB(196, 150, 70) },
	{ nombre = "Bosque de arañas", color = Color3.fromRGB(120, 130, 140) },
	{ nombre = "Bosque de lobos", color = Color3.fromRGB(70, 120, 66) },
	{ nombre = "Mina de cuarzo y carbón", color = Color3.fromRGB(150, 120, 170) },
	{ nombre = "Minas de Hierro", color = Color3.fromRGB(150, 84, 60) },
	{ nombre = "Cavernas del Trol", color = Color3.fromRGB(96, 74, 120) },
}

local function etiqueta(padre: Instance, nombre: string, contenido: string, fuente: Font, tam: number, color: Color3, zindex: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = nombre
	l.BackgroundTransparency = 1
	l.FontFace = fuente
	l.Text = contenido
	l.TextColor3 = color
	l.TextSize = tam
	l.ZIndex = zindex
	l.Parent = padre
	return l
end

-- ============================================================================
-- VENTANA
-- ============================================================================
local fondo = Instance.new("Frame")
fondo.Name = "FondoMapa"
fondo.Size = UDim2.fromScale(1, 1)
fondo.BackgroundColor3 = Paleta.Sombra
fondo.BackgroundTransparency = 0.4
fondo.BorderSizePixel = 0
fondo.Visible = false
fondo.Active = true
fondo.ZIndex = 30
fondo.Parent = gui

local ventana = MedievalUI.panelMadera(fondo, "VentanaMapa", UDim2.fromScale(0.5, 0.54), UDim2.fromScale(0.62, 0.66), Vector2.new(0.5, 0.5))
ventana.ZIndex = 31
MedievalUI.aspecto(ventana, 1.6)
MedievalUI.limitarTamano(ventana, Vector2.new(380, 238), Vector2.new(860, 538))

-- Cabecera
local cabecera = Instance.new("Frame")
cabecera.Name = "Cabecera"
cabecera.Size = UDim2.fromScale(1, 0.11)
cabecera.BorderSizePixel = 0
cabecera.ZIndex = 32
cabecera.Parent = ventana
MedievalUI.fondoMadera(cabecera, Color3.fromRGB(88, 64, 44), Color3.fromRGB(48, 35, 25))
MedievalUI.redondear(cabecera, 0.12)

local titulo = MedievalUI.etiqueta(cabecera, "Titulo", "MAPA DEL REINO", UDim2.fromScale(0.025, 0.15), UDim2.fromScale(0.5, 0.7), Paleta.OroBrillante, Fuentes.Titulo, Enum.TextXAlignment.Left)
titulo.ZIndex = 33

local ayuda = MedievalUI.etiqueta(cabecera, "Ayuda", "[M] o [Esc] para cerrar", UDim2.fromScale(0.5, 0.28), UDim2.fromScale(0.38, 0.44), Paleta.TextoSecundario, Fuentes.Cuerpo, Enum.TextXAlignment.Right)
ayuda.ZIndex = 33

local btnCerrar = MedievalUI.botonMedieval(cabecera, "BtnCerrar", "X", UDim2.fromScale(0.988, 0.5), UDim2.fromScale(0.06, 0.78), Paleta.RojoCerrar)
btnCerrar.AnchorPoint = Vector2.new(1, 0.5)
btnCerrar.ZIndex = 33
MedievalUI.aspecto(btnCerrar, 1).DominantAxis = Enum.DominantAxis.Height
if not MedievalUI.esTactil() then
	local minimo = btnCerrar:FindFirstChildOfClass("UISizeConstraint")
	if minimo then
		minimo:Destroy()
	end
end
btnCerrar.Activated:Connect(function()
	ControladorInputs.cerrarTodasLasVentanas()
end)

-- ============================================================================
-- PERGAMINO (izquierda) — en blanco por ahora
-- ============================================================================
local marcoPergamino = Instance.new("Frame")
marcoPergamino.Name = "MarcoPergamino"
marcoPergamino.Position = UDim2.fromScale(0.02, 0.145)
marcoPergamino.Size = UDim2.fromScale(0.7, 0.825)
marcoPergamino.BackgroundColor3 = Color3.fromRGB(70, 48, 30)
marcoPergamino.BorderSizePixel = 0
marcoPergamino.ZIndex = 32
marcoPergamino.Parent = ventana
MedievalUI.redondear(marcoPergamino, 0.03)
MedievalUI.borde(marcoPergamino, Paleta.Oro, 1.6)

local pergamino = Instance.new("Frame")
pergamino.Name = "Pergamino"
pergamino.Position = UDim2.fromOffset(6, 6)
pergamino.Size = UDim2.new(1, -12, 1, -12)
pergamino.BorderSizePixel = 0
pergamino.ClipsDescendants = true
pergamino.ZIndex = 33
pergamino.Parent = marcoPergamino
MedievalUI.redondear(pergamino, 0.025)
pergamino.BackgroundColor3 = Color3.new(1, 1, 1)
-- Papel envejecido: centro claro y bordes tostados (degradado radial simulado con dos degradados)
MedievalUI.degradado(pergamino, PAPEL_CLARO, PAPEL_OSCURO, 90)
local bordeQuemado = Instance.new("UIStroke")
bordeQuemado.Color = Color3.fromRGB(150, 112, 70)
bordeQuemado.Thickness = 3
bordeQuemado.Transparency = 0.3
bordeQuemado.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
bordeQuemado.Parent = pergamino

-- Lienzo donde ira la cartografia (coordenadas en escala 0..1)
local lienzo = Instance.new("Frame")
lienzo.Name = "Lienzo"
lienzo.Size = UDim2.fromScale(1, 1)
lienzo.BackgroundTransparency = 1
lienzo.ZIndex = 34
lienzo.Parent = pergamino

-- Rejilla de cartografo (lineas de tinta muy tenues)
local DIVISIONES = 8
for i = 1, DIVISIONES - 1 do
	local v = Instance.new("Frame")
	v.Name = "LineaV" .. i
	v.Position = UDim2.fromScale(i / DIVISIONES, 0)
	v.Size = UDim2.new(0, 1, 1, 0)
	v.BackgroundColor3 = TINTA_SUAVE
	v.BackgroundTransparency = 0.72
	v.BorderSizePixel = 0
	v.ZIndex = 34
	v.Parent = lienzo
	local h = Instance.new("Frame")
	h.Name = "LineaH" .. i
	h.Position = UDim2.fromScale(0, i / DIVISIONES)
	h.Size = UDim2.new(1, 0, 0, 1)
	h.BackgroundColor3 = TINTA_SUAVE
	h.BackgroundTransparency = 0.72
	h.BorderSizePixel = 0
	h.ZIndex = 34
	h.Parent = lienzo
end

-- Cartela central: el mapa aun esta en blanco
local cartela = Instance.new("Frame")
cartela.Name = "Cartela"
cartela.AnchorPoint = Vector2.new(0.5, 0.5)
cartela.Position = UDim2.fromScale(0.5, 0.5)
cartela.Size = UDim2.fromScale(0.62, 0.24)
cartela.BackgroundColor3 = PAPEL_CLARO
cartela.BackgroundTransparency = 0.15
cartela.BorderSizePixel = 0
cartela.ZIndex = 36
cartela.Parent = lienzo
MedievalUI.redondear(cartela, 0.12)
MedievalUI.borde(cartela, TINTA, 1.5).Transparency = 0.3

local lblCartela = etiqueta(cartela, "Titulo", "Tierras sin cartografiar", Fuentes.Titulo, 20, TINTA, 37)
lblCartela.Position = UDim2.fromScale(0.05, 0.1)
lblCartela.Size = UDim2.fromScale(0.9, 0.42)
lblCartela.TextScaled = true
local lblCartelaSub = etiqueta(cartela, "Subtitulo", "El cartógrafo aún está dibujando el mapa del reino.", Fuentes.Cuerpo, 13, TINTA_SUAVE, 37)
lblCartelaSub.Position = UDim2.fromScale(0.05, 0.56)
lblCartelaSub.Size = UDim2.fromScale(0.9, 0.32)
lblCartelaSub.TextScaled = true

-- Rosa de los vientos (esquina superior derecha del pergamino)
local rosa = Instance.new("Frame")
rosa.Name = "RosaVientos"
rosa.AnchorPoint = Vector2.new(1, 0)
rosa.Position = UDim2.fromScale(0.97, 0.04)
rosa.Size = UDim2.fromScale(0.17, 0.17)
rosa.BackgroundTransparency = 1
rosa.ZIndex = 35
rosa.Parent = lienzo
MedievalUI.aspecto(rosa, 1)

local aro = Instance.new("Frame")
aro.Name = "Aro"
aro.AnchorPoint = Vector2.new(0.5, 0.5)
aro.Position = UDim2.fromScale(0.5, 0.5)
aro.Size = UDim2.fromScale(0.62, 0.62)
aro.BackgroundTransparency = 1
aro.ZIndex = 35
aro.Parent = rosa
MedievalUI.redondear(aro, 0.5)
MedievalUI.borde(aro, TINTA, 1.5).Transparency = 0.2

for k = 0, 3 do
	-- Puntas: rombos alargados (N/S tinta oscura, E/O mas clara)
	local punta = Instance.new("Frame")
	punta.Name = "Punta" .. k
	punta.AnchorPoint = Vector2.new(0.5, 0.5)
	punta.Position = UDim2.fromScale(0.5, 0.5)
	punta.Size = if k % 2 == 0 then UDim2.fromScale(0.16, 0.92) else UDim2.fromScale(0.92, 0.16)
	punta.BackgroundColor3 = if k % 2 == 0 then TINTA else TINTA_SUAVE
	punta.BorderSizePixel = 0
	punta.ZIndex = 36
	punta.Parent = rosa
	MedievalUI.redondear(punta, 0.5)
end
local diagonal = Instance.new("Frame")
diagonal.Name = "Diagonal"
diagonal.AnchorPoint = Vector2.new(0.5, 0.5)
diagonal.Position = UDim2.fromScale(0.5, 0.5)
diagonal.Size = UDim2.fromScale(0.3, 0.3)
diagonal.Rotation = 45
diagonal.BackgroundColor3 = Color3.fromRGB(176, 60, 48)
diagonal.BorderSizePixel = 0
diagonal.ZIndex = 37
diagonal.Parent = rosa
local PUNTOS_CARDINALES: { { letra: string, pos: Vector2 } } = {
	{ letra = "N", pos = Vector2.new(0.5, -0.08) },
	{ letra = "S", pos = Vector2.new(0.5, 1.08) },
	{ letra = "E", pos = Vector2.new(1.08, 0.5) },
	{ letra = "O", pos = Vector2.new(-0.08, 0.5) },
}
for _, def in ipairs(PUNTOS_CARDINALES) do
	local letra = etiqueta(rosa, "Letra" .. def.letra, def.letra, Fuentes.Titulo, 14, TINTA, 37)
	letra.AnchorPoint = Vector2.new(0.5, 0.5)
	letra.Position = UDim2.fromScale(def.pos.X, def.pos.Y)
	letra.Size = UDim2.fromScale(0.3, 0.3)
	letra.TextScaled = true
end

-- Escala grafica (esquina inferior izquierda)
local escala = Instance.new("Frame")
escala.Name = "Escala"
escala.Position = UDim2.fromScale(0.04, 0.9)
escala.Size = UDim2.fromScale(0.22, 0.012)
escala.BackgroundColor3 = TINTA
escala.BorderSizePixel = 0
escala.ZIndex = 35
escala.Parent = lienzo
for k = 0, 1 do
	local tramo = Instance.new("Frame")
	tramo.Position = UDim2.fromScale(k * 0.5 + 0.25, 0)
	tramo.Size = UDim2.fromScale(0.25, 1)
	tramo.BackgroundColor3 = PAPEL_CLARO
	tramo.BorderSizePixel = 0
	tramo.ZIndex = 36
	tramo.Parent = escala
end
local lblEscala = etiqueta(lienzo, "TextoEscala", "100 pasos", Fuentes.Cuerpo, 11, TINTA, 35)
lblEscala.Position = UDim2.fromScale(0.04, 0.92)
lblEscala.Size = UDim2.fromScale(0.22, 0.05)
lblEscala.TextXAlignment = Enum.TextXAlignment.Left

-- ============================================================================
-- PANEL LATERAL (derecha): leyenda y posicion
-- ============================================================================
local lateral = Instance.new("Frame")
lateral.Name = "Lateral"
lateral.Position = UDim2.fromScale(0.735, 0.145)
lateral.Size = UDim2.fromScale(0.245, 0.825)
lateral.BackgroundColor3 = Paleta.MaderaMedia
lateral.BackgroundTransparency = 0.25
lateral.BorderSizePixel = 0
lateral.ZIndex = 32
lateral.Parent = ventana
MedievalUI.redondear(lateral, 0.05)
MedievalUI.borde(lateral, Paleta.OroApagado, 1.2)

local relleno = Instance.new("UIPadding")
relleno.PaddingLeft = UDim.new(0.07, 0)
relleno.PaddingRight = UDim.new(0.07, 0)
relleno.PaddingTop = UDim.new(0.035, 0)
relleno.PaddingBottom = UDim.new(0.035, 0)
relleno.Parent = lateral

local lista = Instance.new("UIListLayout")
lista.Padding = UDim.new(0.018, 0)
lista.SortOrder = Enum.SortOrder.LayoutOrder
lista.Parent = lateral

local function filaTexto(orden: number, contenido: string, fuente: Font, color: Color3, alto: number): TextLabel
	local l = MedievalUI.etiqueta(lateral, "Fila" .. orden, contenido, UDim2.new(), UDim2.fromScale(1, alto), color, fuente, Enum.TextXAlignment.Left)
	l.LayoutOrder = orden
	l.ZIndex = 33
	-- Nunca por debajo de 12 px: el panel lateral es estrecho y sin minimo las filas largas
	-- ("Zonas por cartografiar", coordenadas) se encogian hasta no leerse.
	MedievalUI.textoLegible(l, 12, 24)
	return l
end

filaTexto(1, "LEYENDA", Fuentes.Negrita, Paleta.Oro, 0.065)
for i, zona in ipairs(LEYENDA) do
	local fila = Instance.new("Frame")
	fila.Name = "Zona" .. i
	fila.LayoutOrder = 1 + i
	fila.Size = UDim2.fromScale(1, 0.072)
	fila.BackgroundTransparency = 1
	fila.ZIndex = 33
	fila.Parent = lateral
	local muestra = Instance.new("Frame")
	muestra.AnchorPoint = Vector2.new(0, 0.5)
	muestra.Position = UDim2.fromScale(0, 0.5)
	muestra.Size = UDim2.fromScale(0.1, 0.6)
	muestra.BackgroundColor3 = zona.color
	muestra.BackgroundTransparency = 0.35
	muestra.BorderSizePixel = 0
	muestra.ZIndex = 34
	muestra.Parent = fila
	MedievalUI.aspecto(muestra, 1)
	MedievalUI.redondear(muestra, 0.3)
	local lbl = MedievalUI.etiqueta(fila, "Nombre", zona.nombre, UDim2.fromScale(0.16, 0.08), UDim2.fromScale(0.84, 0.84), Paleta.TextoSecundario, Fuentes.Cuerpo, Enum.TextXAlignment.Left)
	lbl.ZIndex = 34
	MedievalUI.textoLegible(lbl, 12, 22)
end
local pendiente = filaTexto(2 + #LEYENDA, "Zonas por cartografiar", Fuentes.Cuerpo, Color3.fromRGB(176, 140, 110), 0.05)
pendiente.TextTransparency = 0.2

local separador = Instance.new("Frame")
separador.Name = "Separador"
separador.LayoutOrder = 3 + #LEYENDA
separador.Size = UDim2.new(1, 0, 0, 1)
separador.BackgroundColor3 = Paleta.OroApagado
separador.BorderSizePixel = 0
separador.ZIndex = 33
separador.Parent = lateral

filaTexto(4 + #LEYENDA, "TU POSICIÓN", Fuentes.Negrita, Paleta.Oro, 0.06)
local lblPosicion = filaTexto(5 + #LEYENDA, "—", Fuentes.Negrita, Paleta.TextoClaro, 0.07)
local lblRumbo = filaTexto(6 + #LEYENDA, "", Fuentes.Cuerpo, Paleta.TextoSecundario, 0.055)

-- ============================================================================
-- ACTUALIZACION EN VIVO (solo con el mapa abierto)
-- ============================================================================
local RUMBOS = { "Norte", "Noreste", "Este", "Sureste", "Sur", "Suroeste", "Oeste", "Noroeste" }

local function rumbo(mirada: Vector3): string
	-- -Z es el Norte (igual que la rosa del pergamino), +X el Este
	local angulo = math.deg(math.atan2(mirada.X, -mirada.Z)) % 360
	return RUMBOS[(math.floor((angulo + 22.5) / 45) % 8) + 1]
end

local conexion: RBXScriptConnection? = nil
local acumulado = 0

local function actualizar(dt: number)
	acumulado += dt
	if acumulado < 0.2 then
		return
	end
	acumulado = 0
	local personaje = player.Character
	local raiz = personaje and personaje:FindFirstChild("HumanoidRootPart")
	if raiz and raiz:IsA("BasePart") then
		local p = raiz.Position
		lblPosicion.Text = string.format("X %d   Z %d", math.floor(p.X + 0.5), math.floor(p.Z + 0.5))
		lblRumbo.Text = "Mirando al " .. rumbo(raiz.CFrame.LookVector)
	else
		lblPosicion.Text = "—"
		lblRumbo.Text = ""
	end
end

ControladorInputs.registrarVentana("Mapa", function(abierta: boolean)
	fondo.Visible = abierta
	if abierta then
		-- En tactil no hay teclas: la ayuda cambia segun la entrada actual
		ayuda.Text = if MedievalUI.esTactil() then "Toca la X para cerrar" else "[M] o [Esc] para cerrar"
		acumulado = 1
		actualizar(0)
		if not conexion then
			conexion = RunService.Heartbeat:Connect(actualizar)
		end
	elseif conexion then
		conexion:Disconnect()
		conexion = nil
	end
end)

ControladorInputs.vincularAccion("AlternarMapa", { Enum.KeyCode.M }, function()
	ControladorInputs.alternarVentana("Mapa")
end)
