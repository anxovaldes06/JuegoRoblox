--!strict
-- Menu unificado para los NPC Mercader, Herrero, Cazador y Caballero Jinete (establo: caballo y mascotas,
-- SistemaMontura; iconos "caballo" y "mascota").
-- El servidor manda TODAS las secciones de golpe ({ id, nombre, opciones }) y aqui se dibujan como pestanas:
--   * Mercader: COMPRAR (pociones / elixir) y VENDER (materiales de recoleccion)
--   * Herrero:  ARMAS (espada, escudo, maza) y ARMADURAS (refuerzo por ranura)
--   * Cazador:  contratos agrupados por nivel de la presa, con el retrato 3D del enemigo
-- Cada opcion trae `vista = { tipo, id }` para el icono 3D: material dibujado, Tool del jugador, equipo
-- construido con ModelosEquipo, armadura generica (MedievalUI.modeloArmaduraGenerica) o retrato de enemigo
-- publicado por RetratosEnemigos en ReplicatedStorage.
-- Diseno (2026-12-02): cabecera con sello del NPC y lema, pestanas con contador, tarjetas con franja de
-- color, marco del icono con degradado, chip de precio y etiqueta de estado.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui
gui.Enabled = false
-- Por encima de la barra de accesos del HUD (Inventario, 20) para que su velo la cubra; el panel de misiones
-- (25) se esconde solo mientras este menu esta abierto.
gui.DisplayOrder = 22
gui.IgnoreGuiInset = true

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AbrirMenuNPC = Remotes:WaitForChild("AbrirMenuNPC") :: RemoteEvent
local AccionMenuNPC = Remotes:WaitForChild("AccionMenuNPC") :: RemoteEvent

local Paleta = MedievalUI.Paleta
local Fuentes = MedievalUI.Fuentes

local LEMAS: { [string]: string } = {
	Mercader = "Pociones, elixires y compra de materiales",
	Herrero = "Forja y mejora de armas y armaduras",
	Cazador = "Contratos de caza por nivel de la presa",
	Jinete = "Tu caballo de guerra [V] y mascotas que te acompañan",
	ComercianteClandestino = "Pociones de mejora de dudosa procedencia... pero funcionan",
}

local COLOR_VERDE = Color3.fromRGB(56, 140, 78)
local COLOR_AMBAR = Color3.fromRGB(198, 140, 34)
local COLOR_VENTA = Color3.fromRGB(150, 108, 40)
local COLOR_BLOQUEADO = Color3.fromRGB(70, 66, 64)
local COLOR_ROJIZO = Color3.fromRGB(196, 116, 98)

local function texto(padre: Instance, nombre: string, contenido: string, fuente: Font, tam: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = nombre
	l.BackgroundTransparency = 1
	l.FontFace = fuente
	l.Text = contenido
	l.TextColor3 = color
	l.TextSize = tam
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.TextStrokeColor3 = MedievalUI.Paleta.Sombra
	l.TextStrokeTransparency = 0.7
	l.Parent = padre
	return l
end

-- ============================================================================
-- Estructura de la ventana
-- ============================================================================
local fondo = Instance.new("Frame")
fondo.Name = "FondoOscuro"
fondo.Size = UDim2.fromScale(1, 1)
fondo.BackgroundColor3 = Paleta.Sombra
fondo.BackgroundTransparency = 0.38
fondo.BorderSizePixel = 0
fondo.Parent = gui

-- Tamano adaptable: 92% x 84% de la pantalla, como mucho 800 x 540 px (en pantallas pequenas ya no se sale)
local panel = Instance.new("Frame")
panel.Name = "PanelPrincipal"
panel.Size = UDim2.fromScale(0.92, 0.84)
panel.Position = UDim2.fromScale(0.5, 0.52)
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.BorderSizePixel = 0
panel.Parent = fondo
MedievalUI.fondoMadera(panel, Color3.fromRGB(44, 32, 23), Color3.fromRGB(22, 16, 12))
MedievalUI.redondear(panel, 0.025)
MedievalUI.borde(panel, Paleta.Oro, 2.2)
MedievalUI.limitarTamano(panel, Vector2.new(340, 300), Vector2.new(800, 540))

-- Cabecera: sello del NPC, titulo, lema y boton de cerrar
local cabecera = Instance.new("Frame")
cabecera.Name = "Cabecera"
cabecera.Size = UDim2.new(1, 0, 0, 64)
cabecera.BorderSizePixel = 0
cabecera.Parent = panel
MedievalUI.fondoMadera(cabecera, Color3.fromRGB(86, 62, 42), Color3.fromRGB(50, 36, 26))
MedievalUI.redondear(cabecera, 0.12)

local filete = Instance.new("Frame")
filete.Name = "FileteOro"
filete.Size = UDim2.new(1, -24, 0, 2)
filete.Position = UDim2.new(0, 12, 0, 64)
filete.BackgroundColor3 = Paleta.Oro
filete.BorderSizePixel = 0
filete.Parent = panel
MedievalUI.degradado(filete, Paleta.OroApagado, Paleta.OroBrillante, 0).Transparency =
	NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 0.8) })

local sello = Instance.new("TextLabel")
sello.Name = "SelloNPC"
sello.Size = UDim2.fromOffset(44, 44)
sello.Position = UDim2.fromOffset(14, 10)
sello.BackgroundColor3 = Paleta.Oro
sello.FontFace = Fuentes.Titulo
sello.Text = "M"
sello.TextColor3 = Paleta.MaderaOscura
sello.TextSize = 24
sello.Parent = cabecera
MedievalUI.redondear(sello, 0.5)
MedievalUI.borde(sello, Paleta.OroBrillante, 2)
MedievalUI.degradado(sello, Paleta.OroBrillante, Paleta.OroApagado)

local tituloLbl = texto(cabecera, "Titulo", "MENU", Fuentes.Titulo, 22, Paleta.OroBrillante)
tituloLbl.Size = UDim2.new(1, -140, 0, 28)
tituloLbl.Position = UDim2.fromOffset(70, 8)

local lemaLbl = texto(cabecera, "Lema", "", Fuentes.Cuerpo, 12, Paleta.TextoSecundario)
lemaLbl.Size = UDim2.new(1, -140, 0, 18)
lemaLbl.Position = UDim2.fromOffset(71, 37)

local btnCerrar = Instance.new("TextButton")
btnCerrar.Name = "Cerrar"
btnCerrar.Size = UDim2.fromOffset(36, 36)
btnCerrar.Position = UDim2.new(1, -50, 0.5, -18)
btnCerrar.BackgroundColor3 = Paleta.RojoCerrar
btnCerrar.FontFace = Fuentes.Negrita
btnCerrar.Text = "X"
btnCerrar.TextColor3 = Paleta.TextoClaro
btnCerrar.TextSize = 16
btnCerrar.Parent = cabecera
MedievalUI.redondear(btnCerrar, 0.5)
MedievalUI.efectoHover(btnCerrar, MedievalUI.borde(btnCerrar, Color3.fromRGB(230, 120, 110), 1.5))

-- Resumen (oro, pociones, niveles...) en una cinta con moneda
local cinta = Instance.new("Frame")
cinta.Name = "CintaResumen"
cinta.Size = UDim2.new(1, -32, 0, 28)
cinta.Position = UDim2.fromOffset(16, 76)
cinta.BackgroundColor3 = Paleta.Sombra
cinta.BackgroundTransparency = 0.45
cinta.BorderSizePixel = 0
cinta.Parent = panel
MedievalUI.redondear(cinta, 0.5)
MedievalUI.borde(cinta, Paleta.OroApagado, 1).Transparency = 0.4

local moneda = Instance.new("Frame")
moneda.Name = "Moneda"
moneda.Size = UDim2.fromOffset(16, 16)
moneda.Position = UDim2.new(0, 10, 0.5, -8)
moneda.BackgroundColor3 = Paleta.Oro
moneda.BorderSizePixel = 0
moneda.Parent = cinta
MedievalUI.redondear(moneda, 0.5)
MedievalUI.borde(moneda, Color3.fromRGB(150, 104, 30), 1.5)

local resumenLbl = texto(cinta, "Resumen", "", Fuentes.Cuerpo, 13, Paleta.TextoClaro)
resumenLbl.Size = UDim2.new(1, -44, 1, 0)
resumenLbl.Position = UDim2.fromOffset(34, 0)

-- Pestanas de seccion (COMPRAR / VENDER, ARMAS / ARMADURAS, tramos de nivel del Cazador)
local pestanas = Instance.new("Frame")
pestanas.Name = "Pestanas"
pestanas.Size = UDim2.new(1, -32, 0, 34)
pestanas.Position = UDim2.fromOffset(16, 114)
pestanas.BackgroundTransparency = 1
pestanas.Parent = panel

local layoutPestanas = Instance.new("UIListLayout")
layoutPestanas.FillDirection = Enum.FillDirection.Horizontal
layoutPestanas.Padding = UDim.new(0, 8)
layoutPestanas.SortOrder = Enum.SortOrder.LayoutOrder
layoutPestanas.VerticalAlignment = Enum.VerticalAlignment.Center
layoutPestanas.Parent = pestanas

local marcoLista = Instance.new("Frame")
marcoLista.Name = "MarcoLista"
marcoLista.Size = UDim2.new(1, -32, 1, -172)
marcoLista.Position = UDim2.fromOffset(16, 156)
marcoLista.BackgroundColor3 = Paleta.Sombra
marcoLista.BackgroundTransparency = 0.6
marcoLista.BorderSizePixel = 0
marcoLista.Parent = panel
MedievalUI.redondear(marcoLista, 0.03)

local lista = Instance.new("ScrollingFrame")
lista.Name = "Lista"
lista.Size = UDim2.new(1, -12, 1, -12)
lista.Position = UDim2.fromOffset(6, 6)
lista.BackgroundTransparency = 1
lista.BorderSizePixel = 0
lista.ScrollBarThickness = 6
lista.ScrollBarImageColor3 = Paleta.Oro
lista.AutomaticCanvasSize = Enum.AutomaticSize.Y
lista.CanvasSize = UDim2.new(0, 0, 0, 0)
lista.Parent = marcoLista

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 8)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = lista

-- ============================================================================
-- Iconos 3D
-- ============================================================================
local Retratos: Instance? = nil
task.spawn(function()
	Retratos = ReplicatedStorage:WaitForChild("RetratosEnemigos", 20)
end)

local function buscarRetrato(clave: string): Model?
	local carpeta = Retratos
	local m = carpeta and carpeta:FindFirstChild(clave)
	return if m and m:IsA("Model") then m else nil
end

-- Modelo 3D de una pieza de equipo cuando el jugador aun no la tiene (p. ej. la armadura de hierro pendiente
-- de forjar o la maza bloqueada): se construye con los mismos constructores que usa el juego.
local function modeloEquipo(def: { [string]: any }): Model?
	local id = tostring(def.id)
	local tipo = tostring(def.tipo or "")
	local falso = Instance.new("Tool")
	falso.Name = id
	local modelo: Model? = nil

	if tipo == "armadura" then
		local pieza = if string.find(id, "Casco", 1, true)
			then "Casco"
			elseif string.find(id, "Coraza", 1, true) then "Coraza"
			elseif string.find(id, "Pernera", 1, true) then "Pernera"
			else ""
		if pieza ~= "" then
			if tostring(def.estilo or "") == "Hierro" then
				ModelosEquipo.aplicarArmaduraHierro(falso, pieza)
			else
				ModelosEquipo.aplicarArmaduraCuarzo(falso, pieza)
			end
			modelo = MedievalUI.modeloDeTool(falso)
		end
	elseif id == "Espada" then
		ModelosEquipo.aplicarEspada(falso, math.max(1, tonumber(def.nivel) or 1))
		modelo = MedievalUI.modeloDeTool(falso)
	elseif id == "MazaConPinchos" then
		-- (2026-12-10) Herrero: el icono muestra el aspecto del nivel de la mejora (def.nivel), como la Espada
		ModelosEquipo.aplicarMaza(falso, math.max(1, tonumber(def.nivel) or 1))
		modelo = MedievalUI.modeloDeTool(falso)
	elseif id == "BaculoAmatista" then
		-- (2026-12-05) Tienda del Mago Alfredo: el baculo aunque el jugador aun no lo tenga (sin nivel: Nv.1)
		ModelosEquipo.aplicarBaculoAmatista(falso, math.max(1, tonumber(def.nivel) or 1))
		modelo = MedievalUI.modeloDeTool(falso)
	elseif id == "HachaVikinga" then
		ModelosEquipo.aplicarHachaVikinga(falso, math.max(1, tonumber(def.nivel) or 1))
		modelo = MedievalUI.modeloDeTool(falso)
	elseif id == "GuadanaEspectral" then
		ModelosEquipo.aplicarGuadanaEspectral(falso, math.max(1, tonumber(def.nivel) or 1))
		modelo = MedievalUI.modeloDeTool(falso)
	elseif id == "ArcoEsqueleto" then
		ModelosEquipo.aplicarArcoEsqueleto(falso, math.max(1, tonumber(def.nivel) or 1))
		modelo = MedievalUI.modeloDeTool(falso)
	end

	falso:Destroy()
	return modelo
end

-- Pinta el icono 3D de una opcion. Devuelve false si no habia nada que pintar (se deja un sello con la inicial).
local function pintarVista(vp: ViewportFrame, def: any): boolean
	local tipo = if type(def) == "table" then def.tipo else nil
	local id = if type(def) == "table" then def.id else nil
	if type(id) ~= "string" then
		return false
	end

	if tipo == "material" then
		-- Frascos casi de frente (se ve la etiqueta); el resto de materiales en 3/4
		local giro = if string.sub(id, 1, 6) == "Pocion" or id == "ElixirEstamina"
			then CFrame.Angles(math.rad(-8), math.rad(-16), 0)
			else CFrame.Angles(math.rad(-14), math.rad(32), 0)
		MedievalUI.encuadrarVista(vp, MedievalUI.modeloMaterial(id), giro, 1.08)
		return true
	elseif tipo == "armaduraGenerica" then
		MedievalUI.encuadrarVista(vp, MedievalUI.modeloArmaduraGenerica(id), CFrame.Angles(math.rad(10), math.rad(-26), 0), 1.05)
		return true
	elseif tipo == "escudo" then
		-- Siempre el escudo forjado del nivel que se compra, de frente (su cara mira a -Z: media vuelta)
		local escudo = ModelosEquipo.construirEscudo(math.max(1, tonumber(def.nivel) or 1), 1)
		local resplandor = escudo:FindFirstChildOfClass("Highlight")
		if resplandor then
			resplandor:Destroy()
		end
		MedievalUI.encuadrarVista(vp, escudo, CFrame.Angles(math.rad(-6), math.pi + math.rad(22), math.rad(-8)), 1.02)
		return true
	elseif tipo == "enemigo" then
		local modelo = buscarRetrato(id)
		if modelo then
			-- Los personajes miran hacia -Z y la camara esta en +Z: media vuelta y un poco de 3/4
			MedievalUI.encuadrarVista(vp, modelo:Clone(), CFrame.Angles(0, math.pi + math.rad(22), 0), 1.06)
			return true
		end
		return false
	elseif tipo == "mascota" then
		-- Invocador de mascota del establo (ReplicatedStorage.Mascotas)
		MedievalUI.encuadrarVista(vp, MedievalUI.modeloInvocadorMascota(id), MedievalUI.giroVista(id), 1.08)
		return true
	elseif tipo == "caballo" then
		-- El caballo del establo (el menu se abre a su lado, asi que ya ha llegado por streaming): copia
		-- sin etiquetas, de perfil (su malla lleva el largo en X)
		local establo = workspace:FindFirstChild("Caballo")
		if establo and establo:IsA("Model") then
			local copia = establo:Clone()
			for _, d in ipairs(copia:GetDescendants()) do
				if d:IsA("BaseScript") or d:IsA("AnimationController") then
					d:Destroy()
				end
			end
			local malla = copia:FindFirstChildWhichIsA("MeshPart", true)
			if malla then
				copia.PrimaryPart = malla
			end
			MedievalUI.encuadrarVista(vp, copia, CFrame.Angles(0, math.rad(-20), 0), 1.0)
			return true
		end
		return false
	end

	-- Armas y armaduras: la Tool del jugador (misma vista que el inventario). Si no la tiene, se construye.
	local tool = MedievalUI.buscarTool(player, id)
	if tool and MedievalUI.vistaTool(vp, tool, 1.2) then
		return true
	end
	local modelo = modeloEquipo(def)
	if modelo then
		MedievalUI.encuadrarVista(vp, modelo, MedievalUI.giroVista(id), 1.15)
		return true
	end
	return false
end

local function selloDeFondo(marco: Frame, contenido: string)
	local s = Instance.new("TextLabel")
	s.Name = "Sello"
	s.Size = UDim2.fromOffset(46, 46)
	s.Position = UDim2.fromScale(0.5, 0.5)
	s.AnchorPoint = Vector2.new(0.5, 0.5)
	s.BackgroundColor3 = Paleta.OroApagado
	s.FontFace = Fuentes.Titulo
	s.Text = string.upper(string.sub(contenido, 1, 1))
	s.TextColor3 = Paleta.MaderaOscura
	s.TextSize = 24
	s.ZIndex = 3
	s.Parent = marco
	MedievalUI.redondear(s, 0.5)
	MedievalUI.borde(s, Paleta.Oro, 1.5)
end

-- ============================================================================
-- Tarjetas
-- ============================================================================
local tipoActual = ""
local seccionesActuales: { { [string]: any } } = {}
local seccionActiva = 1

local function limpiar(contenedor: Instance)
	for _, child in ipairs(contenedor:GetChildren()) do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

local function crearBoton(padre: Instance, contenido: string, color: Color3, pos: UDim2, tam: UDim2, activo: boolean): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = tam
	btn.Position = pos
	btn.BackgroundColor3 = color
	btn.AutoButtonColor = activo
	btn.Active = activo
	btn.FontFace = Fuentes.Negrita
	btn.Text = contenido
	btn.TextColor3 = if activo then Paleta.TextoClaro else Color3.fromRGB(168, 160, 150)
	btn.TextSize = 13
	btn.TextWrapped = true
	btn.Parent = padre
	MedievalUI.redondear(btn, 0.22)
	MedievalUI.degradado(btn, Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190))
	local borde = MedievalUI.borde(btn, if activo then Paleta.OroApagado else Color3.fromRGB(90, 86, 82), 1.4)
	if activo then
		MedievalUI.efectoHover(btn, borde)
	end
	return btn
end

local function colorBoton(item: { [string]: any }): Color3
	local boton = string.upper(tostring(item.textoBoton or ""))
	if boton == "ENTREGAR" then
		return COLOR_AMBAR
	elseif string.find(boton, "VENDER", 1, true) then
		return COLOR_VENTA
	end
	return COLOR_VERDE
end

-- Color de la etiqueta de estado segun su texto
local function colorEstado(estado: string, habilitado: boolean): Color3
	local e = string.upper(estado)
	if string.find(e, "ENTREGAR", 1, true) or string.find(e, "LISTA", 1, true) then
		return COLOR_AMBAR
	elseif string.find(e, "CURSO", 1, true) then
		return Color3.fromRGB(70, 128, 186)
	elseif habilitado then
		return COLOR_VERDE
	end
	return Color3.fromRGB(128, 62, 52)
end

local function crearTarjeta(orden: number, item: { [string]: any })
	local habilitado = item.habilitado ~= false
	local alto = 100

	local card = Instance.new("Frame")
	card.Name = "Item_" .. tostring(item.id or orden)
	card.LayoutOrder = orden
	card.Size = UDim2.new(1, -10, 0, alto)
	card.BorderSizePixel = 0
	card.Parent = lista
	MedievalUI.fondoMadera(card, Color3.fromRGB(64, 47, 34), Color3.fromRGB(42, 31, 23))
	MedievalUI.redondear(card, 0.08)
	local bordeCard = MedievalUI.borde(card, if habilitado then Paleta.OroApagado else Color3.fromRGB(70, 60, 52), 1.2)
	bordeCard.Transparency = 0.2
	if not habilitado then
		card.BackgroundTransparency = 0.3
	end

	-- Franja de color a la izquierda (verde = disponible, ambar = entregar, gris = bloqueado)
	local franja = Instance.new("Frame")
	franja.Name = "Franja"
	franja.Size = UDim2.new(0, 4, 1, -20)
	franja.Position = UDim2.fromOffset(5, 10)
	franja.BackgroundColor3 = colorEstado(tostring(item.estado or ""), habilitado)
	franja.BorderSizePixel = 0
	franja.Parent = card
	MedievalUI.redondear(franja, 0.5)

	-- Marco del icono con degradado y la vista 3D encima
	local marco = Instance.new("Frame")
	marco.Name = "MarcoIcono"
	marco.Size = UDim2.fromOffset(80, 80)
	marco.Position = UDim2.fromOffset(16, 10)
	marco.BorderSizePixel = 0
	marco.Parent = card
	MedievalUI.fondoMadera(marco, Color3.fromRGB(104, 80, 58), Color3.fromRGB(36, 26, 20))
	MedievalUI.redondear(marco, 0.14)
	MedievalUI.borde(marco, Paleta.Oro, 1.4).Transparency = 0.15

	local vista = Instance.new("ViewportFrame")
	vista.Name = "Icono"
	vista.Size = UDim2.new(1, -6, 1, -6)
	vista.Position = UDim2.fromOffset(3, 3)
	vista.BackgroundTransparency = 1
	vista.Ambient = Color3.fromRGB(176, 170, 160)
	vista.LightColor = Color3.fromRGB(255, 240, 212)
	vista.LightDirection = Vector3.new(-0.5, -1, -0.7)
	vista.ImageTransparency = if habilitado then 0 else 0.35
	vista.ZIndex = 2
	vista.Parent = marco

	if not pintarVista(vista, item.vista) then
		selloDeFondo(marco, tostring(item.nombre or item.id or "?"))
	end

	local secundario = item.botonSecundario
	local tieneSecundario = type(secundario) == "table" and type(secundario.id) == "string"
	local anchoBoton = if tieneSecundario then 96 else 132
	local reservaDerecha = if tieneSecundario then 196 else 150
	local anchoTexto = UDim2.new(1, -(108 + reservaDerecha), 0, 0)

	local nombreLbl = texto(card, "Nombre", tostring(item.nombre or "Opcion"), Fuentes.Negrita, 16, if habilitado then Paleta.TextoClaro else Paleta.TextoSecundario)
	nombreLbl.Size = anchoTexto + UDim2.fromOffset(0, 22)
	nombreLbl.Position = UDim2.fromOffset(108, 9)

	local descLbl = texto(card, "Descripcion", tostring(item.descripcion or ""), Fuentes.Cuerpo, 12, Paleta.TextoSecundario)
	descLbl.Size = anchoTexto + UDim2.fromOffset(0, 30)
	descLbl.Position = UDim2.fromOffset(108, 31)
	descLbl.TextWrapped = true
	descLbl.TextYAlignment = Enum.TextYAlignment.Top

	local detalleLbl = texto(card, "Detalle", tostring(item.detalleTexto or ""), Fuentes.Negrita, 12, Paleta.Oro)
	detalleLbl.Size = anchoTexto + UDim2.fromOffset(0, 16)
	detalleLbl.Position = UDim2.fromOffset(108, 60)

	-- Estado como etiqueta (DISPONIBLE / EN CURSO / ORO INSUFICIENTE...)
	local estadoTexto = tostring(item.estado or "")
	if estadoTexto ~= "" then
		local etiqueta = Instance.new("TextLabel")
		etiqueta.Name = "Estado"
		etiqueta.AutomaticSize = Enum.AutomaticSize.X
		etiqueta.Size = UDim2.fromOffset(0, 16)
		etiqueta.Position = UDim2.fromOffset(108, 78)
		etiqueta.BackgroundColor3 = colorEstado(estadoTexto, habilitado)
		etiqueta.BackgroundTransparency = 0.25
		etiqueta.FontFace = Fuentes.Negrita
		etiqueta.Text = estadoTexto
		etiqueta.TextColor3 = if habilitado then Paleta.TextoClaro else Color3.fromRGB(240, 210, 200)
		etiqueta.TextSize = 10
		etiqueta.Parent = card
		MedievalUI.redondear(etiqueta, 0.5)
		local relleno = Instance.new("UIPadding")
		relleno.PaddingLeft = UDim.new(0, 8)
		relleno.PaddingRight = UDim.new(0, 8)
		relleno.Parent = etiqueta
	end

	-- Chip de precio encima del boton
	local coste = tostring(item.costeTexto or "")
	if coste ~= "" then
		local chip = Instance.new("Frame")
		chip.Name = "Precio"
		chip.AnchorPoint = Vector2.new(1, 0)
		chip.Size = UDim2.fromOffset(reservaDerecha - 22, 22)
		chip.Position = UDim2.new(1, -12, 0, 10)
		chip.BackgroundColor3 = Paleta.Sombra
		chip.BackgroundTransparency = 0.4
		chip.BorderSizePixel = 0
		chip.Parent = card
		MedievalUI.redondear(chip, 0.5)
		-- Simbolo de la moneda: moneda de oro por defecto; gema morada si se paga con Amatista (item.moneda)
		local m = Instance.new("Frame")
		m.Name = "Moneda"
		m.Size = UDim2.fromOffset(12, 12)
		m.Position = UDim2.new(0, 8, 0.5, -6)
		m.BorderSizePixel = 0
		m.Parent = chip
		if item.moneda == "Amatista" then
			m.Size = UDim2.fromOffset(10, 10)
			m.Position = UDim2.new(0, 9, 0.5, -5)
			m.Rotation = 45
			m.BackgroundColor3 = Color3.fromRGB(176, 92, 255)
			MedievalUI.redondear(m, 0.15)
			local brillo = Instance.new("UIStroke")
			brillo.Color = Color3.fromRGB(230, 200, 255)
			brillo.Thickness = 1
			brillo.Parent = m
		else
			m.BackgroundColor3 = Paleta.Oro
			MedievalUI.redondear(m, 0.5)
		end
		local l = texto(chip, "Texto", coste, Fuentes.Negrita, 12, if habilitado then Paleta.OroBrillante else COLOR_ROJIZO)
		l.Size = UDim2.new(1, -28, 1, 0)
		l.Position = UDim2.fromOffset(24, 0)
	end

	local yBoton = if coste ~= "" then 40 else 29
	local x0 = -12 - anchoBoton - (if tieneSecundario then 82 else 0)
	local btn = crearBoton(
		card,
		tostring(item.textoBoton or "ELEGIR"),
		if habilitado then colorBoton(item) else COLOR_BLOQUEADO,
		UDim2.new(1, x0, 0, yBoton),
		UDim2.fromOffset(anchoBoton, 44),
		habilitado
	)
	if habilitado then
		btn.Activated:Connect(function()
			AccionMenuNPC:FireServer(tipoActual, item.id)
		end)
	end

	if tieneSecundario then
		-- El secundario puede tener su propio `habilitado` (p. ej. ABANDONAR con la mision en curso)
		local hab2 = if type(secundario.habilitado) == "boolean" then secundario.habilitado else habilitado
		local esAbandonar = string.find(string.upper(tostring(secundario.texto or "")), "ABANDONAR", 1, true) ~= nil
		local btn2 = crearBoton(
			card,
			tostring(secundario.texto or "TODO"),
			if not hab2 then COLOR_BLOQUEADO elseif esAbandonar then Paleta.RojoCerrar else Color3.fromRGB(126, 82, 36),
			UDim2.new(1, -12 - 76, 0, yBoton),
			UDim2.fromOffset(76, 44),
			hab2
		)
		btn2.TextSize = 11
		if hab2 then
			btn2.Activated:Connect(function()
				AccionMenuNPC:FireServer(tipoActual, secundario.id)
			end)
		end
	end
end

local function mostrarSeccion(indice: number)
	seccionActiva = indice
	limpiar(lista)
	local seccion = seccionesActuales[indice]
	if not seccion then
		return
	end
	for i, item in ipairs(seccion.opciones or {}) do
		crearTarjeta(i, item)
	end
end

local function crearPestanas()
	limpiar(pestanas)
	-- (2026-12-23) Si no caben todas (el Cazador puede tener 6), se estrechan en proporcion y el texto se ajusta
	local anchos: { number }, total = {}, 0
	for i, seccion in ipairs(seccionesActuales) do
		anchos[i] = math.max(110, 10 * #tostring(seccion.nombre or ("SECCION " .. i)) + 52)
		total += anchos[i]
	end
	local libre = pestanas.AbsoluteSize.X - 8 * (#seccionesActuales - 1)
	local factor = if libre > 100 then math.min(1, libre / math.max(1, total)) else 1
	for i, seccion in ipairs(seccionesActuales) do
		local activa = i == seccionActiva
		local nombre = tostring(seccion.nombre or ("SECCION " .. i))
		local cuenta = if type(seccion.opciones) == "table" then #seccion.opciones else 0

		local btn = Instance.new("TextButton")
		btn.Name = "Pestana_" .. i
		btn.Size = UDim2.fromOffset(math.floor(anchos[i] * factor), 32)
		btn.LayoutOrder = i
		btn.BackgroundColor3 = if activa then Paleta.Oro else Paleta.MaderaClara
		btn.AutoButtonColor = not activa
		btn.Text = ""
		btn.Parent = pestanas
		MedievalUI.redondear(btn, 0.3)
		if activa then
			MedievalUI.degradado(btn, Color3.new(1, 1, 1), Color3.fromRGB(200, 170, 120))
		end
		local borde = MedievalUI.borde(btn, if activa then Paleta.OroBrillante else Paleta.OroApagado, 1.3)

		local l = texto(btn, "Texto", nombre, Fuentes.Negrita, 13, if activa then Paleta.MaderaOscura else Paleta.TextoSecundario)
		l.Size = UDim2.new(1, -40, 1, 0)
		l.Position = UDim2.fromOffset(12, 0)
		if factor < 1 then
			l.Size = UDim2.new(1, -38, 0, 16)
			l.Position = UDim2.new(0, 8, 0.5, -8)
			l.TextScaled = true
			local tope = Instance.new("UITextSizeConstraint")
			tope.MaxTextSize = 13
			tope.Parent = l
		end

		local insignia = Instance.new("TextLabel")
		insignia.Name = "Cuenta"
		insignia.Size = UDim2.fromOffset(22, 18)
		insignia.Position = UDim2.new(1, -30, 0.5, -9)
		insignia.BackgroundColor3 = if activa then Paleta.MaderaOscura else Paleta.Sombra
		insignia.BackgroundTransparency = 0.2
		insignia.FontFace = Fuentes.Negrita
		insignia.Text = tostring(cuenta)
		insignia.TextColor3 = if activa then Paleta.OroBrillante else Paleta.TextoSecundario
		insignia.TextSize = 11
		insignia.Parent = btn
		MedievalUI.redondear(insignia, 0.5)

		if not activa then
			MedievalUI.efectoHover(btn, borde)
		end
		btn.Activated:Connect(function()
			if seccionActiva ~= i then
				seccionActiva = i
				crearPestanas()
				mostrarSeccion(i)
				lista.CanvasPosition = Vector2.zero
			end
		end)
	end
end

-- Solo las pestanas que tienen algo que ofrecer
local function normalizarSecciones(datos: { [string]: any }): { { [string]: any } }
	local secciones: { { [string]: any } } = {}
	if type(datos.secciones) == "table" then
		for _, seccion in ipairs(datos.secciones) do
			if type(seccion) == "table" and type(seccion.opciones) == "table" and #seccion.opciones > 0 then
				table.insert(secciones, seccion)
			end
		end
	end
	if #secciones == 0 and type(datos.opciones) == "table" then
		table.insert(secciones, { id = "todo", nombre = "OPCIONES", opciones = datos.opciones })
	end
	return secciones
end

btnCerrar.Activated:Connect(function()
	gui.Enabled = false
end)

-- En tactil se quitan los atajos de teclado de todos los textos del menu ("horno [E]", "Escudo [F]"...);
-- los ids y tipos no se tocan.
local CAMPOS_ID: { [string]: boolean } = { id = true, tipo = true }
local function limpiarTeclas(t: any)
	for k, v in pairs(t) do
		if type(v) == "string" and not CAMPOS_ID[k] then
			t[k] = MedievalUI.sinTeclas(v)
		elseif type(v) == "table" then
			limpiarTeclas(v)
		end
	end
end

AbrirMenuNPC.OnClientEvent:Connect(function(datos: any)
	if type(datos) ~= "table" then
		return
	end
	limpiarTeclas(datos)
	local tipoNuevo = tostring(datos.tipo or "")
	local mismoNPC = gui.Enabled and tipoNuevo == tipoActual
	tipoActual = tipoNuevo
	tituloLbl.Text = string.upper(tostring(datos.titulo or "MENU"))
	lemaLbl.Text = MedievalUI.sinTeclas(LEMAS[tipoActual] or "")
	sello.Text = string.upper(string.sub(if tipoActual ~= "" then tipoActual else "?", 1, 1))
	resumenLbl.Text = tostring(datos.resumen or "")

	seccionesActuales = normalizarSecciones(datos)
	-- Al reenviar el menu tras una accion se mantiene la pestana (y el desplazamiento) del jugador
	if not mismoNPC or seccionActiva > #seccionesActuales or seccionActiva < 1 then
		seccionActiva = 1
	end
	local desplazamiento = lista.CanvasPosition

	crearPestanas()
	mostrarSeccion(seccionActiva)
	lista.CanvasPosition = if mismoNPC then desplazamiento else Vector2.zero
	gui.Enabled = true
end)
