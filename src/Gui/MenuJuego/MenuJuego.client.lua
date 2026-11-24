--!strict
-- Menu principal, tienda (Mercader/Cazador), pase de batalla y opciones.
-- Todo se construye una sola vez por sesion: sin conexiones duplicadas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = script.Parent :: ScreenGui

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AbrirTienda = Remotes:WaitForChild("AbrirTienda") :: RemoteEvent
local CatalogoTienda = Remotes:WaitForChild("CatalogoTienda") :: RemoteEvent
local Comprar = Remotes:WaitForChild("Comprar") :: RemoteEvent
local PedirCatalogo = Remotes:WaitForChild("PedirCatalogo") :: RemoteEvent
local PedirPase = Remotes:WaitForChild("PedirPase") :: RemoteEvent
local ReclamarPase = Remotes:WaitForChild("ReclamarPase") :: RemoteEvent
local EstadoPase = Remotes:WaitForChild("EstadoPase") :: RemoteEvent

local FUENTE = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local FUENTE_SUAVE = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)

local FONDO = Color3.fromRGB(22, 20, 26)
local DORADO = Color3.fromRGB(255, 206, 92)
local TEXTO = Color3.fromRGB(236, 232, 222)
local GRIS = Color3.fromRGB(150, 146, 160)

local function redondear(inst: Instance, radio: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radio)
	c.Parent = inst
end

local function borde(inst: Instance, grosor: number, color: Color3?, transparencia: number?)
	local s = Instance.new("UIStroke")
	s.Thickness = grosor
	s.Color = color or Color3.new(0, 0, 0)
	s.Transparency = transparencia or 0.15
	s.Parent = inst
end

local function panelPadre(nombre: string, padre: Instance): Frame
	local f = Instance.new("Frame")
	f.Name = nombre
	f.BackgroundColor3 = FONDO
	f.BackgroundTransparency = 0.08
	f.BorderSizePixel = 0
	f.Parent = padre
	redondear(f, 12)
	borde(f, 2)
	return f
end

local function texto(padre: Instance, contenido: string, posicion: UDim2, tamano: UDim2, color: Color3, fuente: Font, alineado: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = contenido
	l.FontFace = fuente
	l.TextColor3 = color
	l.TextScaled = true
	l.TextXAlignment = alineado or Enum.TextXAlignment.Left
	l.Position = posicion
	l.Size = tamano
	l.Parent = padre
	return l
end

local function boton(padre: Instance, contenido: string, posicion: UDim2, tamano: UDim2, color: Color3, accion: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.Text = contenido
	b.FontFace = FUENTE
	b.TextColor3 = Color3.fromRGB(28, 22, 12)
	b.TextScaled = true
	b.AutoButtonColor = true
	b.Position = posicion
	b.Size = tamano
	b.Parent = padre
	redondear(b, 8)
	borde(b, 2)
	b.Activated:Connect(accion)
	return b
end

--------------------------------------------------------------------------------
-- Boton MENU
--------------------------------------------------------------------------------

local botonMenu = Instance.new("TextButton")
botonMenu.Name = "BotonMenu"
botonMenu.AnchorPoint = Vector2.new(1, 0)
botonMenu.Position = UDim2.new(1, -18, 0, 18)
botonMenu.Size = UDim2.fromOffset(104, 36)
botonMenu.BackgroundColor3 = FONDO
botonMenu.BackgroundTransparency = 0.08
botonMenu.Text = "MENÃš"
botonMenu.FontFace = FUENTE
botonMenu.TextColor3 = DORADO
botonMenu.TextScaled = true
botonMenu.BorderSizePixel = 0
botonMenu.ZIndex = 20
botonMenu.Parent = gui
redondear(botonMenu, 10)
borde(botonMenu, 2)

--------------------------------------------------------------------------------
-- Ventana
--------------------------------------------------------------------------------

local ventana = panelPadre("Ventana", gui)
ventana.AnchorPoint = Vector2.new(0.5, 0.5)
ventana.Position = UDim2.fromScale(0.5, 0.5)
ventana.Size = UDim2.new(1, -40, 1, -120)
ventana.ZIndex = 30
ventana.Visible = false
local limite = Instance.new("UISizeConstraint")
limite.MaxSize = Vector2.new(520, 420)
limite.Parent = ventana

local titulo = texto(ventana, "MENÃš", UDim2.fromOffset(18, 10), UDim2.new(1, -110, 0, 30), DORADO, FUENTE)

local botonCerrar = boton(ventana, "X", UDim2.new(1, -46, 0, 12), UDim2.fromOffset(34, 30), Color3.fromRGB(214, 96, 84), function() end)
botonCerrar.TextColor3 = Color3.fromRGB(255, 240, 235)

local contenido = Instance.new("Frame")
contenido.Name = "Contenido"
contenido.BackgroundTransparency = 1
contenido.Position = UDim2.fromOffset(16, 50)
contenido.Size = UDim2.new(1, -32, 1, -66)
contenido.Parent = ventana

local function seccion(nombre: string): Frame
	local f = Instance.new("Frame")
	f.Name = nombre
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromScale(1, 1)
	f.Visible = false
	f.Parent = contenido
	return f
end

local secTienda = seccion("Tienda")
local secPase = seccion("Pase")
local secOpciones = seccion("Opciones")
local secMenu = seccion("Principal")

--------------------------------------------------------------------------------
-- Seccion principal
--------------------------------------------------------------------------------

local filaBotones = Instance.new("Frame")
filaBotones.BackgroundTransparency = 1
filaBotones.Size = UDim2.new(1, 0, 0, 56)
filaBotones.Position = UDim2.fromOffset(0, 6)
filaBotones.Parent = secMenu

local botonTienda = boton(filaBotones, "TIENDA", UDim2.fromOffset(0, 0), UDim2.new(0.32, -6, 1, 0), DORADO, function() end)
local botonPase = boton(filaBotones, "PASE", UDim2.new(0.34, 0, 0, 0), UDim2.new(0.32, -6, 1, 0), Color3.fromRGB(150, 200, 255), function() end)
local botonOpciones = boton(filaBotones, "OPCIONES", UDim2.new(0.68, 0, 0, 0), UDim2.new(0.32, 0, 1, 0), Color3.fromRGB(198, 184, 240), function() end)

local ayudaMenu = texto(secMenu, "Habla con el Mercader o con el Cazador para comerciar.\nClic derecho = atacar. E = interactuar.", UDim2.fromOffset(4, 80), UDim2.new(1, -8, 0, 60), GRIS, FUENTE_SUAVE)
ayudaMenu.TextWrapped = true
ayudaMenu.TextYAlignment = Enum.TextYAlignment.Top

local resumen = texto(secMenu, "", UDim2.fromOffset(4, 150), UDim2.new(1, -8, 0, 90), TEXTO, FUENTE_SUAVE)
resumen.TextWrapped = true
resumen.TextYAlignment = Enum.TextYAlignment.Top

local function refrescarResumen()
	local est = player:FindFirstChild("leaderstats")
	local perfil = player:FindFirstChild("Perfil")
	if not est or not perfil then
		return
	end
	resumen.Text = string.format(
		"Nivel %d Â· Oro %d Â· Fuerza %d\nEstamina %d Â· Defensa %d Â· Afilado %d\nSavia %d Â· Cuarzo %d Â· Tela %d\nMisiÃ³n Mercader: %d Â· MisiÃ³n Cazador: %d",
		est.Nivel.Value, est.Oro.Value, est.Fuerza.Value,
		perfil.Estamina.Value, perfil.Defensa.Value, perfil.Afilado.Value,
		perfil.Savia.Value, perfil.Cuarzo.Value, perfil.Tela.Value,
		perfil.MisionMercader.Value, perfil.MisionCazador.Value
	)
end

--------------------------------------------------------------------------------
-- Seccion tienda
--------------------------------------------------------------------------------

local cabeceraTienda = Instance.new("Frame")
cabeceraTienda.BackgroundTransparency = 1
cabeceraTienda.Size = UDim2.new(1, 0, 0, 40)
cabeceraTienda.Parent = secTienda

local botonTabMercader = boton(cabeceraTienda, "MERCADER", UDim2.fromOffset(0, 0), UDim2.new(0.32, 0, 1, 0), DORADO, function() end)
local botonTabCazador = boton(cabeceraTienda, "CAZADOR", UDim2.new(0.34, 0, 0, 0), UDim2.new(0.32, 0, 1, 0), Color3.fromRGB(198, 184, 240), function() end)
local lblOroTienda = texto(cabeceraTienda, "ORO 0", UDim2.new(0.68, 0, 0, 0), UDim2.new(0.32, 0, 1, 0), DORADO, FUENTE, Enum.TextXAlignment.Right)

local listaTienda = Instance.new("ScrollingFrame")
listaTienda.Name = "Lista"
listaTienda.BackgroundTransparency = 1
listaTienda.BorderSizePixel = 0
listaTienda.Position = UDim2.fromOffset(0, 48)
listaTienda.Size = UDim2.new(1, 0, 1, -48)
listaTienda.CanvasSize = UDim2.new()
listaTienda.AutomaticCanvasSize = Enum.AutomaticSize.Y
listaTienda.ScrollBarThickness = 6
listaTienda.ScrollBarImageColor3 = DORADO
listaTienda.Parent = secTienda

local tiendaActual = "Mercader"
local TAB_APAGADA = Color3.fromRGB(74, 70, 86)
local TAB_TEXTO_APAGADO = Color3.fromRGB(230, 226, 236)

local function marcarTab()
	local mercader = tiendaActual == "Mercader"
	botonTabMercader.BackgroundColor3 = if mercader then DORADO else TAB_APAGADA
	botonTabCazador.BackgroundColor3 = if mercader then TAB_APAGADA else Color3.fromRGB(198, 184, 240)
	botonTabMercader.TextColor3 = if mercader then Color3.fromRGB(28, 22, 12) else TAB_TEXTO_APAGADO
	botonTabCazador.TextColor3 = if mercader then TAB_TEXTO_APAGADO else Color3.fromRGB(28, 22, 12)
end

local function limpiar(inst: Instance)
	for _, c in ipairs(inst:GetChildren()) do
		if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then
			c:Destroy()
		end
	end
end

local function renderCatalogo(datos)
	if type(datos) ~= "table" then
		return
	end
	tiendaActual = datos.npc or tiendaActual
	marcarTab()
	lblOroTienda.Text = "ORO " .. tostring(datos.oro or 0)
	limpiar(listaTienda)
	local alto = 0
	for _, item in ipairs(datos.items or {}) do
		local tarjeta = Instance.new("Frame")
		tarjeta.BackgroundColor3 = Color3.fromRGB(34, 31, 40)
		tarjeta.BorderSizePixel = 0
		tarjeta.Position = UDim2.fromOffset(0, alto)
		tarjeta.Size = UDim2.new(1, -8, 0, 76)
		tarjeta.Parent = listaTienda
		redondear(tarjeta, 10)
		borde(tarjeta, 2, Color3.fromRGB(70, 66, 82), 0.4)

		texto(tarjeta, item.nombre, UDim2.fromOffset(14, 8), UDim2.new(0.5, 0, 0, 24), TEXTO, FUENTE)
		texto(tarjeta, item.detalle, UDim2.fromOffset(14, 34), UDim2.new(0.62, 0, 0, 20), GRIS, FUENTE_SUAVE)

		local partes = {string.format("%d Oro", item.costoOro)}
		for _, m in ipairs(item.materiales or {}) do
			table.insert(partes, string.format("%s %d/%d", m.nombre, m.tiene, m.requerido))
		end
		local colorCoste = if item.puede then DORADO else Color3.fromRGB(214, 120, 110)
		texto(tarjeta, table.concat(partes, " Â· "), UDim2.fromOffset(14, 52), UDim2.new(0.62, 0, 0, 18), colorCoste, FUENTE_SUAVE)

		local comprar = boton(tarjeta, if item.puede then "COMPRAR" else "FALTA", UDim2.new(1, -128, 0.5, -17), UDim2.fromOffset(112, 34), if item.puede then DORADO else Color3.fromRGB(96, 92, 104), function() end)
		if not item.puede then
			comprar.TextColor3 = Color3.fromRGB(230, 226, 236)
			comprar.Active = false
		else
			comprar.Activated:Connect(function()
				Comprar:FireServer(tiendaActual, item.id)
			end)
		end
		alto += 84
	end
	listaTienda.CanvasSize = UDim2.fromOffset(0, alto)
end

--------------------------------------------------------------------------------
-- Seccion pase
--------------------------------------------------------------------------------

local listaPase = Instance.new("ScrollingFrame")
listaPase.Name = "ListaPase"
listaPase.BackgroundTransparency = 1
listaPase.BorderSizePixel = 0
listaPase.Size = UDim2.fromScale(1, 1)
listaPase.CanvasSize = UDim2.new()
listaPase.AutomaticCanvasSize = Enum.AutomaticSize.Y
listaPase.ScrollBarThickness = 6
listaPase.ScrollBarImageColor3 = DORADO
listaPase.Parent = secPase

local function renderPase(datos)
	if type(datos) ~= "table" or type(datos.tiers) ~= "table" then
		return
	end
	limpiar(listaPase)
	local alto = 0
	local cabecera = texto(listaPase, string.format("NIVEL %d Â· pase %d/10", datos.nivel or 1, datos.reclamado or 0), UDim2.fromOffset(0, 0), UDim2.new(1, -8, 0, 26), DORADO, FUENTE)
	cabecera.Name = "CabeceraPase"
	alto = 34
	for _, tier in ipairs(datos.tiers) do
		local fila = Instance.new("Frame")
		fila.BackgroundColor3 = Color3.fromRGB(34, 31, 40)
		fila.BorderSizePixel = 0
		fila.Position = UDim2.fromOffset(0, alto)
		fila.Size = UDim2.new(1, -8, 0, 56)
		fila.Parent = listaPase
		redondear(fila, 10)
		borde(fila, 2, Color3.fromRGB(70, 66, 82), 0.4)

		texto(fila, string.format("Pase %d", tier.tier), UDim2.fromOffset(14, 6), UDim2.new(0.4, 0, 0, 22), TEXTO, FUENTE)
		texto(fila, string.format("Nivel %d Â· +%d Oro Â· +%d XP", tier.requisito, tier.oro, tier.xp), UDim2.fromOffset(14, 30), UDim2.new(0.66, 0, 0, 18), GRIS, FUENTE_SUAVE)

		local colorEstado = if tier.estado == "disponible" then DORADO elseif tier.estado == "reclamado" then Color3.fromRGB(120, 200, 140) else Color3.fromRGB(96, 92, 104)
		local etiquetaEstado = texto(fila, if tier.estado == "disponible" then "RECLAMAR" elseif tier.estado == "reclamado" then "RECLAMADO" else "BLOQUEADO", UDim2.new(1, -134, 0, 0), UDim2.fromOffset(120, 56), colorEstado, FUENTE, Enum.TextXAlignment.Right)
		etiquetaEstado.Name = "Estado"

		if tier.estado == "disponible" then
			local b = Instance.new("TextButton")
			b.BackgroundTransparency = 1
			b.Text = ""
			b.Size = UDim2.new(1, 0, 1, 0)
			b.Parent = fila
			b.Activated:Connect(function()
				ReclamarPase:FireServer()
			end)
		end
		alto += 64
	end
	listaPase.CanvasSize = UDim2.fromOffset(0, alto + 8)
end

--------------------------------------------------------------------------------
-- Seccion opciones
--------------------------------------------------------------------------------

local mostrarHUD = true

local function filaOpcion(nombre: string, textoBoton: string, alPulsar: () -> ()): TextButton
	local f = Instance.new("Frame")
	f.BackgroundColor3 = Color3.fromRGB(34, 31, 40)
	f.BorderSizePixel = 0
	f.Size = UDim2.new(1, -8, 0, 48)
	f.Parent = secOpciones
	redondear(f, 10)
	borde(f, 2, Color3.fromRGB(70, 66, 82), 0.4)
	texto(f, nombre, UDim2.fromOffset(14, 0), UDim2.new(0.6, 0, 1, 0), TEXTO, FUENTE_SUAVE)
	local b = boton(f, textoBoton, UDim2.new(1, -124, 0.5, -15), UDim2.fromOffset(108, 30), DORADO, alPulsar)
	return b
end

local layoutOpciones = Instance.new("UIListLayout")
layoutOpciones.Padding = UDim.new(0, 8)
layoutOpciones.Parent = secOpciones

-- Los botones se declaran antes de asignarlos: dentro del callback el local
-- debe existir ya, si no la referencia apunta a un global nil.
local botonHUD: TextButton
local botonSombras: TextButton
local botonLuces: TextButton

botonHUD = filaOpcion("Mostrar HUD", "SÃ", function()
	mostrarHUD = not mostrarHUD
	botonHUD.Text = if mostrarHUD then "SÃ" else "NO"
	local hud = playerGui:FindFirstChild("HUDMisionNivel")
	if hud and hud:IsA("ScreenGui") then
		hud.Enabled = mostrarHUD
	end
end)

botonSombras = filaOpcion("Sombras", "SÃ", function()
	Lighting.GlobalShadows = not Lighting.GlobalShadows
	botonSombras.Text = if Lighting.GlobalShadows then "SÃ" else "NO"
end)

botonLuces = filaOpcion("Luces de antorchas", "SÃ", function()
	local activas = botonLuces:GetAttribute("Activas")
	local nuevas = activas ~= true
	botonLuces:SetAttribute("Activas", nuevas)
	botonLuces.Text = if nuevas then "SÃ" else "NO"
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("PointLight") then
			d.Enabled = nuevas
		end
	end
end)
-- Las luces empiezan encendidas: el primer clic debe apagarlas.
botonLuces:SetAttribute("Activas", true)

--------------------------------------------------------------------------------
-- Navegacion
--------------------------------------------------------------------------------

-- Boton de atras en la barra de titulo (solo en las secciones)
local botonAtras = boton(ventana, "ATRÃS", UDim2.new(1, -136, 0, 12), UDim2.fromOffset(80, 30), Color3.fromRGB(198, 184, 240), function() end)

local function mostrar(nombreSeccion: string)
	titulo.Text = if nombreSeccion == "Tienda" then "TIENDA"
		elseif nombreSeccion == "Pase" then "PASE DE BATALLA"
		elseif nombreSeccion == "Opciones" then "OPCIONES"
		else "MENÃš"
	secMenu.Visible = nombreSeccion == "Principal"
	secTienda.Visible = nombreSeccion == "Tienda"
	secPase.Visible = nombreSeccion == "Pase"
	secOpciones.Visible = nombreSeccion == "Opciones"
	botonAtras.Visible = nombreSeccion ~= "Principal"
	if nombreSeccion == "Principal" then
		refrescarResumen()
	end
	if nombreSeccion == "Pase" then
		PedirPase:FireServer()
	end
	if nombreSeccion == "Tienda" then
		marcarTab()
		PedirCatalogo:FireServer(tiendaActual)
	end
	ventana.Visible = true
end

local function cerrar()
	ventana.Visible = false
end

-- La seccion de tienda vuelve al menu con el boton ATRÃS de la barra de titulo.
botonAtras.Activated:Connect(function() mostrar("Principal") end)

botonCerrar.Activated:Connect(cerrar)
botonMenu.Activated:Connect(function()
	if ventana.Visible then
		cerrar()
	else
		mostrar("Principal")
	end
end)

botonTienda.Activated:Connect(function() mostrar("Tienda") end)
botonPase.Activated:Connect(function() mostrar("Pase") end)
botonOpciones.Activated:Connect(function() mostrar("Opciones") end)
botonTabMercader.Activated:Connect(function()
	tiendaActual = "Mercader"
	marcarTab()
	PedirCatalogo:FireServer("Mercader")
end)
botonTabCazador.Activated:Connect(function()
	tiendaActual = "Cazador"
	marcarTab()
	PedirCatalogo:FireServer("Cazador")
end)

-- La seccion de tienda vuelve al menu con el boton ATRÃS de la barra de titulo.

--------------------------------------------------------------------------------
-- Remotes
--------------------------------------------------------------------------------

AbrirTienda.OnClientEvent:Connect(function(npcId: string)
	tiendaActual = if npcId == "Cazador" then "Cazador" else "Mercader"
	mostrar("Tienda")
end)

-- Solo se redibuja la lista: volver a llamar a mostrar() reenviaria PedirCatalogo
-- y crearia un bucle de render que destruye los botones bajo el cursor.
CatalogoTienda.OnClientEvent:Connect(renderCatalogo)

EstadoPase.OnClientEvent:Connect(renderPase)

--------------------------------------------------------------------------------
-- Atajos y cierre
--------------------------------------------------------------------------------

UserInputService.InputBegan:Connect(function(entrada, procesado)
	if procesado then
		return
	end
	if entrada.KeyCode == Enum.KeyCode.Escape and ventana.Visible then
		cerrar()
	elseif entrada.KeyCode == Enum.KeyCode.M then
		if ventana.Visible then cerrar() else mostrar("Principal") end
	end
end)

local est = player:WaitForChild("leaderstats")
local perfil = player:WaitForChild("Perfil")
for _, v in ipairs({est.Nivel, est.Oro, est.Fuerza, perfil.Estamina, perfil.Defensa, perfil.Afilado, perfil.Savia, perfil.Cuarzo, perfil.Tela, perfil.MisionMercader, perfil.MisionCazador}) do
	if v:IsA("IntValue") then
		v.Changed:Connect(function()
			if secMenu.Visible and ventana.Visible then
				refrescarResumen()
			end
		end)
	end
end
