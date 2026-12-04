--!strict
-- ForjaHierro (StarterGui.ForjaHierro.ForjaHierro): forja de armadura de hierro en el YUNQUE de la Herreria.
-- Se abre cuando el servidor dispara AbrirForjaHierro (ProximityPrompt "ForjarHierro" del yunque, tecla E) y se
-- refresca con la respuesta de cada forja. Mismo patron que TiendaPicapedrero (armadura de cuarzo): ventana
-- vertical con tres filas (Casco 15, Coraza 25, Perneras 10 Lingotes de Hierro), vista 3D de la pieza, Defensa,
-- ranura de armadura y estado:
--   * "FORJAR (N Lingotes)"   si no la tienes y te llegan los lingotes;
--   * "FALTAN LINGOTES (N)"   si no te llegan;
--   * "YA LA TIENES"          bloqueado mientras la pieza este en tu inventario/ranura/mochila;
--   * "BLOQUEADA"             si aun no tienes la pieza de cuarzo equivalente (progresion: Picapedrero).
-- Cabecera con Lingotes, Hierro y Carbon en vivo (los lingotes se funden en el horno: 1 Hierro + 1 Carbon).
-- El servidor (SistemaForjaHierro) valida todo: distancia, posesion y lingotes. Aqui solo se evita el doble
-- envio (el boton queda bloqueado hasta la respuesta) y se refleja al momento el material y la posesion.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))
local ArmaduraHierro = require(ReplicatedStorage:WaitForChild("ArmaduraHierro"))
local AbrirForjaHierro = Remotes:WaitForChild("AbrirForjaHierro") :: RemoteEvent
local ForjarHierro = Remotes:WaitForChild("ForjarHierro") :: RemoteEvent

local Paleta = MedievalUI.Paleta
local ACERO = Color3.fromRGB(178, 184, 196)
local ALCANCE_CIERRE = ArmaduraHierro.ALCANCE_YUNQUE + 4
local ESPERA_MAXIMA = 3
local TIPO_RANURA: { [string]: string } = { Casco = "A1", Coraza = "A2", Pernera = "A3" }

MedievalUI.prepararScreenGui(gui, 25)
gui.Enabled = false

-- ============================================================================
-- VENTANA
-- ============================================================================
local fondo = Instance.new("Frame")
fondo.Name = "Fondo"
fondo.Size = UDim2.fromScale(1, 1)
fondo.BackgroundColor3 = Paleta.Sombra
fondo.BackgroundTransparency = 0.45
fondo.BorderSizePixel = 0
fondo.Parent = gui

local panel = MedievalUI.panelMadera(fondo, "PanelYunque", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.5, 0.86), Vector2.new(0.5, 0.5))
local proporcion = MedievalUI.aspecto(panel, 0.68)
proporcion.DominantAxis = Enum.DominantAxis.Height
MedievalUI.limitarTamano(panel, Vector2.new(250, 360), Vector2.new(470, 690))

local lblTitulo = MedievalUI.etiqueta(panel, "Titulo", "HERRERÍA - YUNQUE", UDim2.fromScale(0.05, 0.02), UDim2.fromScale(0.76, 0.06), Paleta.OroBrillante, MedievalUI.Fuentes.Titulo, Enum.TextXAlignment.Left)
local lblSubtitulo = MedievalUI.etiqueta(panel, "Subtitulo", "", UDim2.fromScale(0.05, 0.085), UDim2.fromScale(0.9, 0.035), Paleta.TextoSecundario, MedievalUI.Fuentes.Cuerpo, Enum.TextXAlignment.Left)

local btnCerrar = MedievalUI.botonMedieval(panel, "Cerrar", "X", UDim2.fromScale(0.85, 0.018), UDim2.fromScale(0.11, 0.075), Paleta.RojoCerrar)
MedievalUI.aspecto(btnCerrar, 1)

-- Contador de Lingotes (y de Hierro/Carbon para fundir mas)
local marcoLingotes = Instance.new("Frame")
marcoLingotes.Name = "Lingotes"
marcoLingotes.Position = UDim2.fromScale(0.05, 0.13)
marcoLingotes.Size = UDim2.fromScale(0.9, 0.055)
marcoLingotes.BackgroundColor3 = Paleta.MaderaMedia
marcoLingotes.BorderSizePixel = 0
marcoLingotes.Parent = panel
MedievalUI.redondear(marcoLingotes, 0.3)
MedievalUI.borde(marcoLingotes, ACERO, 1.4)

local iconoLingote = Instance.new("ViewportFrame")
iconoLingote.Name = "Icono"
iconoLingote.BackgroundTransparency = 1
iconoLingote.Position = UDim2.fromScale(0.02, 0)
iconoLingote.Size = UDim2.fromScale(0.12, 1)
iconoLingote.Ambient = Color3.fromRGB(190, 190, 196)
iconoLingote.LightColor = Color3.fromRGB(255, 248, 236)
iconoLingote.Parent = marcoLingotes
MedievalUI.aspecto(iconoLingote, 1)
MedievalUI.encuadrarVista(iconoLingote, MedievalUI.modeloMaterial("LingoteHierro"), CFrame.Angles(math.rad(-15), math.rad(30), 0), 1.0)

local lblLingotes = MedievalUI.etiqueta(marcoLingotes, "Cantidad", "Lingotes: 0", UDim2.fromScale(0.16, 0.12), UDim2.fromScale(0.8, 0.76), ACERO, MedievalUI.Fuentes.Negrita, Enum.TextXAlignment.Left)

local fila = Instance.new("ScrollingFrame")
fila.Name = "Piezas"
fila.Position = UDim2.fromScale(0.04, 0.2)
fila.Size = UDim2.fromScale(0.92, 0.72)
fila.BackgroundTransparency = 1
fila.BorderSizePixel = 0
fila.CanvasSize = UDim2.fromScale(0, 0)
fila.AutomaticCanvasSize = Enum.AutomaticSize.Y
fila.ScrollingDirection = Enum.ScrollingDirection.Y
fila.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
fila.ScrollBarThickness = 5
fila.ScrollBarImageColor3 = Paleta.OroApagado
fila.Parent = panel

local relleno = Instance.new("UIPadding")
relleno.PaddingTop = UDim.new(0, 3)
relleno.PaddingBottom = UDim.new(0, 3)
relleno.PaddingRight = UDim.new(0, 7)
relleno.Parent = fila

local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Vertical
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 8)
layout.Parent = fila

local lblMensaje = MedievalUI.etiqueta(panel, "Mensaje", "", UDim2.fromScale(0.05, 0.93), UDim2.fromScale(0.9, 0.05), Paleta.TextoSecundario, MedievalUI.Fuentes.Cuerpo)

-- ============================================================================
-- TARJETAS
-- ============================================================================
type Tarjeta = {
	id: string,
	coste: number,
	defensa: number,
	tipo: string,
	boton: TextButton,
	borde: UIStroke,
	lblEstado: TextLabel,
	vista: ViewportFrame,
}

local tarjetas: { [string]: Tarjeta } = {}
local comprado: { [string]: boolean } = {}
local bloqueo: { [string]: string } = {} -- pieza de cuarzo que falta ("" = desbloqueada)
local lingotesActual = 0
local hierroActual = 0
local carbonActual = 0
local posicionYunque: Vector3? = nil
local esperando = false
local tokenEspera = 0
local pintar: () -> ()

local function pintarVista(vista: ViewportFrame, id: string, tipo: string)
	local propia = MedievalUI.buscarTool(player, id)
	if propia then
		MedievalUI.vistaTool(vista, propia, 1.12)
		return
	end
	local temp = Instance.new("Tool")
	temp.Name = id
	ModelosEquipo.aplicarArmaduraHierro(temp, tipo)
	MedievalUI.vistaTool(vista, temp, 1.12)
	temp:Destroy()
end

local function crearTarjeta(id: string, orden: number): Tarjeta?
	local def = ArmaduraHierro.definicion(id)
	if not def then
		return nil
	end
	local marco = Instance.new("Frame")
	marco.Name = "Tarjeta_" .. id
	marco.LayoutOrder = orden
	marco.Size = UDim2.new(1, 0, 0, 132)
	marco.BackgroundColor3 = Paleta.MaderaMedia
	marco.BorderSizePixel = 0
	marco.Parent = fila
	MedievalUI.redondear(marco, 0.06)
	local borde = MedievalUI.borde(marco, Paleta.OroApagado, 1.6)

	local fondoVista = Instance.new("Frame")
	fondoVista.Name = "MarcoVista"
	fondoVista.AnchorPoint = Vector2.new(0, 0.5)
	fondoVista.Position = UDim2.fromScale(0.03, 0.5)
	fondoVista.Size = UDim2.fromScale(0.3, 0.86)
	MedievalUI.aspecto(fondoVista, 1)
	fondoVista.BackgroundColor3 = Paleta.MaderaOscura
	fondoVista.BorderSizePixel = 0
	fondoVista.Parent = marco
	MedievalUI.redondear(fondoVista, 0.08)
	MedievalUI.borde(fondoVista, ACERO, 1.2)

	local vista = Instance.new("ViewportFrame")
	vista.Name = "Vista3D"
	vista.Size = UDim2.fromScale(1, 1)
	vista.BackgroundTransparency = 1
	vista.Ambient = Color3.fromRGB(186, 186, 194)
	vista.LightColor = Color3.fromRGB(255, 246, 236)
	vista.LightDirection = Vector3.new(-1, -1, -1)
	vista.Parent = fondoVista
	pintarVista(vista, id, def.tipo)

	local izq = Enum.TextXAlignment.Left
	MedievalUI.etiqueta(marco, "Nombre", def.visible, UDim2.fromScale(0.36, 0.06), UDim2.fromScale(0.61, 0.17), Paleta.TextoClaro, MedievalUI.Fuentes.Titulo, izq)
	MedievalUI.etiqueta(
		marco,
		"Defensa",
		string.format("+%d Defensa · %s (%s)", def.defensa, def.tipo, def.ranura),
		UDim2.fromScale(0.36, 0.24),
		UDim2.fromScale(0.61, 0.11),
		Color3.fromRGB(116, 184, 255),
		MedievalUI.Fuentes.Negrita,
		izq
	)
	local lblDesc = MedievalUI.etiqueta(marco, "Descripcion", def.descripcion, UDim2.fromScale(0.36, 0.36), UDim2.fromScale(0.61, 0.2), Paleta.TextoSecundario, MedievalUI.Fuentes.Cuerpo, izq)
	lblDesc.TextWrapped = true
	lblDesc.TextYAlignment = Enum.TextYAlignment.Top
	local lblEstado = MedievalUI.etiqueta(marco, "Estado", "", UDim2.fromScale(0.36, 0.57), UDim2.fromScale(0.61, 0.1), Paleta.TextoSecundario, MedievalUI.Fuentes.Cuerpo, izq)

	local boton = MedievalUI.botonMedieval(marco, "Forjar", "", UDim2.fromScale(0.36, 0.71), UDim2.fromScale(0.6, 0.23), Paleta.VerdeActivo)

	local t: Tarjeta = {
		id = id,
		coste = def.coste,
		defensa = def.defensa,
		tipo = def.tipo,
		boton = boton,
		borde = borde,
		lblEstado = lblEstado,
		vista = vista,
	}

	boton.Activated:Connect(function()
		if esperando or comprado[id] or (bloqueo[id] or "") ~= "" or lingotesActual < t.coste then
			return
		end
		esperando = true
		tokenEspera += 1
		local miToken = tokenEspera
		boton.Text = "FORJANDO..."
		boton.BackgroundColor3 = Paleta.MaderaClara
		ForjarHierro:FireServer(id)
		task.delay(ESPERA_MAXIMA, function()
			if esperando and miToken == tokenEspera then
				esperando = false
				lblMensaje.Text = "El yunque no responde; vuelve a intentarlo"
				lblMensaje.TextColor3 = Paleta.OroBrillante
				pintar()
			end
		end)
	end)
	return t
end

for i, id in ipairs(ArmaduraHierro.ORDEN) do
	local t = crearTarjeta(id, i)
	if t then
		tarjetas[id] = t
	end
end

-- ============================================================================
-- ESTADO
-- ============================================================================
local function ranuraDe(id: string): string?
	local carpeta = player:FindFirstChild("InventarioDatos")
	if not carpeta then
		return nil
	end
	for ranura, valor in pairs(carpeta:GetAttributes()) do
		if valor == id then
			return ranura
		end
	end
	return nil
end

local function poseeLocal(id: string): boolean
	return MedievalUI.buscarTool(player, id) ~= nil or ranuraDe(id) ~= nil
end

pintar = function()
	lblLingotes.Text = string.format("Lingotes: %d   ·   Hierro: %d   ·   Carbón: %d", lingotesActual, hierroActual, carbonActual)
	for id, t in pairs(tarjetas) do
		local tiene = comprado[id] == true
		local equipada = ranuraDe(id) == TIPO_RANURA[t.tipo]
		local falta = bloqueo[id] or ""
		if not tiene and falta ~= "" then
			-- Progresion: sin la pieza de cuarzo equivalente no se puede forjar
			t.boton.Text = "BLOQUEADA"
			t.boton.BackgroundColor3 = Paleta.MaderaClara
			t.boton.AutoButtonColor = false
			t.borde.Color = Paleta.OroApagado
			t.lblEstado.Text = string.format("Necesitas %s (Picapedrero)", falta)
			t.lblEstado.TextColor3 = Paleta.OroBrillante
		elseif tiene then
			t.boton.Text = "YA LA TIENES"
			t.boton.BackgroundColor3 = Paleta.MaderaClara
			t.boton.AutoButtonColor = false
			t.borde.Color = ACERO
			t.lblEstado.Text = MedievalUI.sinTeclas(if equipada then "Equipada en su ranura" else "En tu mochila [B]: arrástrala a su ranura")
			t.lblEstado.TextColor3 = if equipada then Paleta.VerdeActivo else Paleta.OroBrillante
		elseif lingotesActual >= t.coste then
			t.boton.Text = string.format("FORJAR (%d Lingotes)", t.coste)
			t.boton.BackgroundColor3 = Paleta.VerdeActivo
			t.boton.AutoButtonColor = true
			t.borde.Color = Paleta.Oro
			t.lblEstado.Text = string.format("Cuesta %d Lingotes de Hierro", t.coste)
			t.lblEstado.TextColor3 = Paleta.TextoSecundario
		else
			t.boton.Text = string.format("FALTAN LINGOTES (%d)", t.coste - lingotesActual)
			t.boton.BackgroundColor3 = Paleta.RojoCerrar
			t.boton.AutoButtonColor = false
			t.borde.Color = Paleta.OroApagado
			t.lblEstado.Text = MedievalUI.sinTeclas(string.format("Cuesta %d Lingotes · funde Hierro + Carbón en el horno [E]", t.coste))
			t.lblEstado.TextColor3 = Paleta.TextoSecundario
		end
		t.boton.Active = not tiene and falta == "" and lingotesActual >= t.coste
	end
end

local function repintarConPosesion()
	if not gui.Enabled then
		return
	end
	for id, t in pairs(tarjetas) do
		comprado[id] = poseeLocal(id)
		pintarVista(t.vista, id, t.tipo)
	end
	pintar()
end

local function mostrar(datos: any)
	if type(datos) ~= "table" then
		return
	end
	esperando = false
	tokenEspera += 1
	lblTitulo.Text = tostring(datos.titulo or "HERRERÍA - YUNQUE")
	lblSubtitulo.Text = tostring(datos.subtitulo or "")
	lingotesActual = tonumber(datos.lingotes) or 0
	hierroActual = tonumber(datos.hierro) or 0
	carbonActual = tonumber(datos.carbon) or 0
	if typeof(datos.posicion) == "Vector3" then
		posicionYunque = datos.posicion
	end
	if type(datos.articulos) == "table" then
		for _, art in ipairs(datos.articulos) do
			if type(art) == "table" and type(art.id) == "string" and tarjetas[art.id] then
				comprado[art.id] = art.comprado == true
				bloqueo[art.id] = if art.bloqueada == true and type(art.requisito) == "string" then art.requisito else ""
			end
		end
	end
	if type(datos.mensaje) == "string" and datos.mensaje ~= "" then
		lblMensaje.Text = datos.mensaje
		lblMensaje.TextColor3 = if datos.exito then Paleta.VerdeActivo else Paleta.OroBrillante
	else
		lblMensaje.Text = "Cada pieza se forja una sola vez mientras la tengas"
		lblMensaje.TextColor3 = Paleta.TextoSecundario
	end
	for id, t in pairs(tarjetas) do
		pintarVista(t.vista, id, t.tipo)
	end
	pintar()
	gui.Enabled = true
end

AbrirForjaHierro.OnClientEvent:Connect(mostrar)

btnCerrar.Activated:Connect(function()
	gui.Enabled = false
end)

UserInputService.InputBegan:Connect(function(input: InputObject, procesado: boolean)
	if gui.Enabled and not procesado and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then
		gui.Enabled = false
	end
end)

-- Material en vivo (fundir en el horno o picar cambia los contadores y los botones al momento)
task.spawn(function()
	local perfil = player:WaitForChild("Perfil", 60)
	if not perfil then
		return
	end
	local function vigilar(nombre: string, fijar: (number) -> ())
		local valor = perfil:WaitForChild(nombre, 30)
		if valor and valor:IsA("IntValue") then
			fijar(valor.Value)
			valor.Changed:Connect(function()
				fijar(valor.Value)
				if gui.Enabled and not esperando then
					pintar()
				end
			end)
		end
	end
	task.spawn(vigilar, ArmaduraHierro.MATERIAL, function(v: number)
		lingotesActual = v
	end)
	task.spawn(vigilar, "Hierro", function(v: number)
		hierroActual = v
	end)
	task.spawn(vigilar, "Carbon", function(v: number)
		carbonActual = v
	end)
end)

-- Posesion en vivo: si la pieza se borra o se pierde con el yunque abierto, vuelve a poder forjarse
task.spawn(function()
	local carpeta = player:WaitForChild("InventarioDatos", 60)
	if carpeta then
		carpeta.AttributeChanged:Connect(function()
			if not esperando then
				repintarConPosesion()
			end
		end)
	end
end)

-- Cierre automatico al alejarse del yunque o al morir
local acumulado = 0
RunService.Heartbeat:Connect(function(dt: number)
	if not gui.Enabled then
		return
	end
	acumulado += dt
	if acumulado < 0.25 then
		return
	end
	acumulado = 0
	local char = player.Character
	local raiz = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not raiz or not raiz:IsA("BasePart") or not hum or hum.Health <= 0 then
		gui.Enabled = false
	elseif posicionYunque and (raiz.Position - posicionYunque).Magnitude > ALCANCE_CIERRE then
		gui.Enabled = false
	end
end)
