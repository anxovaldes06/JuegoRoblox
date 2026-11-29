--!strict
-- TiendaPicapedrero (StarterGui.TiendaPicapedrero.TiendaPicapedrero): forja de armadura de cuarzo.
-- Se abre cuando el servidor dispara AbrirTiendaPicapedrero (ProximityPrompt HablarPicapedrero, tecla E) y
-- se refresca con la respuesta de cada intercambio. Tres tarjetas (Casco 30, Coraza 60, Perneras 20 Cuarzo)
-- con vista 3D de la pieza, Defensa, ranura de armadura y estado:
--   * "FORJAR (N Cuarzo)"   si no la tienes y te llega el Cuarzo;
--   * "FALTA CUARZO (N)"    si no te llega;
--   * "YA LA TIENES"        bloqueado mientras la pieza este en tu inventario/ranura/mochila de Roblox.
-- El servidor (SistemaPicapedrero) valida todo: distancia, posesion y Cuarzo. Aqui solo se evita el doble
-- envio (el boton queda bloqueado hasta la respuesta) y se refleja al momento el Cuarzo y la posesion.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))
local ArmaduraCuarzo = require(ReplicatedStorage:WaitForChild("ArmaduraCuarzo"))
local AbrirTiendaPicapedrero = Remotes:WaitForChild("AbrirTiendaPicapedrero") :: RemoteEvent
local ComprarPicapedrero = Remotes:WaitForChild("ComprarPicapedrero") :: RemoteEvent

local Paleta = MedievalUI.Paleta
local LILA = Color3.fromRGB(222, 190, 240)
local ALCANCE_CIERRE = ArmaduraCuarzo.ALCANCE_TIENDA + 4
local ESPERA_MAXIMA = 3
local NOMBRE_NPC = "NPC_Picapedrero"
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

local panel = MedievalUI.panelMadera(fondo, "PanelForja", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.62, 0.64), Vector2.new(0.5, 0.5))
MedievalUI.aspecto(panel, 1.6)
MedievalUI.limitarTamano(panel, Vector2.new(380, 238), Vector2.new(780, 488))

local lblTitulo = MedievalUI.etiqueta(panel, "Titulo", "PICAPEDRERO", UDim2.fromScale(0.04, 0.035), UDim2.fromScale(0.72, 0.09), Paleta.OroBrillante, MedievalUI.Fuentes.Titulo, Enum.TextXAlignment.Left)
local lblSubtitulo = MedievalUI.etiqueta(panel, "Subtitulo", "", UDim2.fromScale(0.04, 0.125), UDim2.fromScale(0.6, 0.055), Paleta.TextoSecundario, MedievalUI.Fuentes.Cuerpo, Enum.TextXAlignment.Left)

local btnCerrar = MedievalUI.botonMedieval(panel, "Cerrar", "X", UDim2.fromScale(0.895, 0.035), UDim2.fromScale(0.07, 0.1), Paleta.RojoCerrar)
MedievalUI.aspecto(btnCerrar, 1)

-- Contador de Cuarzo con un cristalito
local marcoCuarzo = Instance.new("Frame")
marcoCuarzo.Name = "Cuarzo"
marcoCuarzo.Position = UDim2.fromScale(0.62, 0.115)
marcoCuarzo.Size = UDim2.fromScale(0.34, 0.075)
marcoCuarzo.BackgroundColor3 = Paleta.MaderaMedia
marcoCuarzo.BorderSizePixel = 0
marcoCuarzo.Parent = panel
MedievalUI.redondear(marcoCuarzo, 0.3)
MedievalUI.borde(marcoCuarzo, LILA, 1.4)

local iconoCuarzo = Instance.new("ViewportFrame")
iconoCuarzo.Name = "Icono"
iconoCuarzo.BackgroundTransparency = 1
iconoCuarzo.Position = UDim2.fromScale(0.02, 0)
iconoCuarzo.Size = UDim2.fromScale(0.2, 1)
iconoCuarzo.Ambient = Color3.fromRGB(200, 190, 210)
iconoCuarzo.LightColor = Color3.fromRGB(255, 244, 255)
iconoCuarzo.Parent = marcoCuarzo
MedievalUI.aspecto(iconoCuarzo, 1)
MedievalUI.encuadrarVista(iconoCuarzo, MedievalUI.modeloMaterial("Cuarzo"), CFrame.Angles(math.rad(-15), math.rad(30), 0), 1.0)

local lblCuarzo = MedievalUI.etiqueta(marcoCuarzo, "Cantidad", "Cuarzo: 0", UDim2.fromScale(0.24, 0.1), UDim2.fromScale(0.72, 0.8), LILA, MedievalUI.Fuentes.Negrita, Enum.TextXAlignment.Left)

local fila = Instance.new("Frame")
fila.Name = "Piezas"
fila.Position = UDim2.fromScale(0.03, 0.215)
fila.Size = UDim2.fromScale(0.94, 0.665)
fila.BackgroundTransparency = 1
fila.Parent = panel

local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.VerticalAlignment = Enum.VerticalAlignment.Center
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0.02, 0)
layout.Parent = fila

local lblMensaje = MedievalUI.etiqueta(panel, "Mensaje", "", UDim2.fromScale(0.04, 0.9), UDim2.fromScale(0.92, 0.07), Paleta.TextoSecundario, MedievalUI.Fuentes.Cuerpo)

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
local comprado: { [string]: boolean } = {} -- ultimo estado conocido (servidor y despues posesion local)
local cuarzoActual = 0
local esperando = false
local tokenEspera = 0
local pintar: () -> () -- se define en ESTADO (la usa el respaldo del boton)

local function pintarVista(vista: ViewportFrame, id: string, tipo: string)
	local propia = MedievalUI.buscarTool(player, id)
	if propia then
		MedievalUI.vistaTool(vista, propia, 1.12)
		return
	end
	local temp = Instance.new("Tool")
	temp.Name = id
	ModelosEquipo.aplicarArmaduraCuarzo(temp, tipo)
	MedievalUI.vistaTool(vista, temp, 1.12)
	temp:Destroy()
end

local function crearTarjeta(id: string, orden: number): Tarjeta?
	local def = ArmaduraCuarzo.definicion(id)
	if not def then
		return nil
	end
	local marco = Instance.new("Frame")
	marco.Name = "Tarjeta_" .. id
	marco.LayoutOrder = orden
	marco.Size = UDim2.fromScale(0.315, 1)
	marco.BackgroundColor3 = Paleta.MaderaMedia
	marco.BorderSizePixel = 0
	marco.Parent = fila
	MedievalUI.redondear(marco, 0.06)
	local borde = MedievalUI.borde(marco, Paleta.OroApagado, 1.6)

	local fondoVista = Instance.new("Frame")
	fondoVista.Name = "MarcoVista"
	fondoVista.Position = UDim2.fromScale(0.07, 0.04)
	fondoVista.Size = UDim2.fromScale(0.86, 0.43)
	fondoVista.BackgroundColor3 = Paleta.MaderaOscura
	fondoVista.BorderSizePixel = 0
	fondoVista.Parent = marco
	MedievalUI.redondear(fondoVista, 0.08)
	MedievalUI.borde(fondoVista, LILA, 1.2)

	local vista = Instance.new("ViewportFrame")
	vista.Name = "Vista3D"
	vista.Size = UDim2.fromScale(1, 1)
	vista.BackgroundTransparency = 1
	vista.Ambient = Color3.fromRGB(190, 182, 200)
	vista.LightColor = Color3.fromRGB(255, 246, 236)
	vista.LightDirection = Vector3.new(-1, -1, -1)
	vista.Parent = fondoVista
	pintarVista(vista, id, def.tipo)

	MedievalUI.etiqueta(marco, "Nombre", def.visible, UDim2.fromScale(0.05, 0.49), UDim2.fromScale(0.9, 0.09), Paleta.TextoClaro, MedievalUI.Fuentes.Titulo)
	MedievalUI.etiqueta(
		marco,
		"Defensa",
		string.format("+%d Defensa · %s (%s)", def.defensa, def.tipo, def.ranura),
		UDim2.fromScale(0.05, 0.585),
		UDim2.fromScale(0.9, 0.065),
		Color3.fromRGB(116, 184, 255),
		MedievalUI.Fuentes.Negrita
	)
	local lblDesc = MedievalUI.etiqueta(marco, "Descripcion", def.descripcion, UDim2.fromScale(0.06, 0.66), UDim2.fromScale(0.88, 0.13), Paleta.TextoSecundario, MedievalUI.Fuentes.Cuerpo)
	lblDesc.TextWrapped = true
	lblDesc.TextYAlignment = Enum.TextYAlignment.Top
	local lblEstado = MedievalUI.etiqueta(marco, "Estado", "", UDim2.fromScale(0.05, 0.795), UDim2.fromScale(0.9, 0.055), Paleta.TextoSecundario, MedievalUI.Fuentes.Cuerpo)

	local boton = MedievalUI.botonMedieval(marco, "Forjar", "", UDim2.fromScale(0.07, 0.86), UDim2.fromScale(0.86, 0.11), Paleta.VerdeActivo)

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

	-- GuiButton.Active = false no impide el clic: se comprueba el estado al pulsar
	boton.Activated:Connect(function()
		if esperando or comprado[id] or cuarzoActual < t.coste then
			return
		end
		esperando = true
		tokenEspera += 1
		local miToken = tokenEspera
		boton.Text = "FORJANDO..."
		boton.BackgroundColor3 = Paleta.MaderaClara
		ComprarPicapedrero:FireServer(id)
		task.delay(ESPERA_MAXIMA, function()
			if esperando and miToken == tokenEspera then
				esperando = false
				lblMensaje.Text = "Sin respuesta del Picapedrero; vuelve a intentarlo"
				lblMensaje.TextColor3 = Paleta.OroBrillante
				pintar() -- devuelve los botones a su estado real
			end
		end)
	end)
	return t
end

for i, id in ipairs(ArmaduraCuarzo.ORDEN) do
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

-- La tiene ahora mismo: Tool en el personaje o en la Backpack, o apuntada en el inventario (A1..A3, M, H)
local function poseeLocal(id: string): boolean
	return MedievalUI.buscarTool(player, id) ~= nil or ranuraDe(id) ~= nil
end

pintar = function()
	lblCuarzo.Text = string.format("Cuarzo: %d", cuarzoActual)
	for id, t in pairs(tarjetas) do
		local tiene = comprado[id] == true
		local equipada = ranuraDe(id) == TIPO_RANURA[t.tipo]
		if tiene then
			t.boton.Text = "YA LA TIENES"
			t.boton.BackgroundColor3 = Paleta.MaderaClara
			t.boton.AutoButtonColor = false
			t.borde.Color = LILA
			t.lblEstado.Text = if equipada then "Equipada en su ranura" else "En tu mochila [B]: arrástrala a su ranura"
			t.lblEstado.TextColor3 = if equipada then Paleta.VerdeActivo else Paleta.OroBrillante
		elseif cuarzoActual >= t.coste then
			t.boton.Text = string.format("FORJAR (%d Cuarzo)", t.coste)
			t.boton.BackgroundColor3 = Paleta.VerdeActivo
			t.boton.AutoButtonColor = true
			t.borde.Color = Paleta.Oro
			t.lblEstado.Text = string.format("Cuesta %d Cuarzo", t.coste)
			t.lblEstado.TextColor3 = Paleta.TextoSecundario
		else
			t.boton.Text = string.format("FALTA CUARZO (%d)", t.coste - cuarzoActual)
			t.boton.BackgroundColor3 = Paleta.RojoCerrar
			t.boton.AutoButtonColor = false
			t.borde.Color = Paleta.OroApagado
			t.lblEstado.Text = string.format("Cuesta %d Cuarzo", t.coste)
			t.lblEstado.TextColor3 = Paleta.TextoSecundario
		end
		t.boton.Active = not tiene and cuarzoActual >= t.coste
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
	lblTitulo.Text = tostring(datos.titulo or "PICAPEDRERO")
	lblSubtitulo.Text = tostring(datos.subtitulo or "")
	cuarzoActual = tonumber(datos.cuarzo) or 0
	if type(datos.articulos) == "table" then
		for _, art in ipairs(datos.articulos) do
			if type(art) == "table" and type(art.id) == "string" and tarjetas[art.id] then
				comprado[art.id] = art.comprado == true
			end
		end
	end
	if type(datos.mensaje) == "string" and datos.mensaje ~= "" then
		lblMensaje.Text = datos.mensaje
		lblMensaje.TextColor3 = if datos.exito then Paleta.VerdeActivo else Paleta.OroBrillante
	else
		lblMensaje.Text = "Elige una pieza: cada una se forja una sola vez mientras la tengas"
		lblMensaje.TextColor3 = Paleta.TextoSecundario
	end
	for id, t in pairs(tarjetas) do
		pintarVista(t.vista, id, t.tipo)
	end
	pintar()
	gui.Enabled = true
end

AbrirTiendaPicapedrero.OnClientEvent:Connect(mostrar)

btnCerrar.Activated:Connect(function()
	gui.Enabled = false
end)

UserInputService.InputBegan:Connect(function(input: InputObject, procesado: boolean)
	if gui.Enabled and not procesado and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then
		gui.Enabled = false
	end
end)

-- Cuarzo en vivo (minar con el Pico o venderlo cambia los botones al momento)
task.spawn(function()
	local perfil = player:WaitForChild("Perfil", 60)
	local valor = perfil and perfil:WaitForChild(ArmaduraCuarzo.MATERIAL, 30)
	if valor and valor:IsA("IntValue") then
		valor.Changed:Connect(function()
			cuarzoActual = valor.Value
			if gui.Enabled and not esperando then
				pintar()
			end
		end)
	end
end)

-- Posesion en vivo: si la pieza se borra o se pierde con la tienda abierta, vuelve a poder forjarse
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

-- Cierre automatico al alejarse del NPC o al morir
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
	local npc = Workspace:FindFirstChild(NOMBRE_NPC)
	if not raiz or not raiz:IsA("BasePart") or not hum or hum.Health <= 0 then
		gui.Enabled = false
	elseif npc and npc:IsA("Model") and (raiz.Position - npc:GetPivot().Position).Magnitude > ALCANCE_CIERRE then
		gui.Enabled = false
	end
end)
