--!strict
-- BarraPociones (StarterGui.BarraPociones, 2026-12-09): barra de 4 HUECOS CONFIGURABLES de pociones bajo el
-- boton de Atributos (columna izquierda del HUD; sustituye al antiguo boton unico de pocion [R] del HUD).
--
-- Cada hueco lleva la pocion que elija el jugador (Curacion, Reduccion de Estamina, Aumento de Fuerza o
-- Aumento de Defensa; ReplicatedStorage.Pociones) con su icono 3D, su cantidad y el velo de enfriamiento.
-- La configuracion la guarda el SERVIDOR en el Perfil (HuecoPocion1..4 y HuecoPocionActivo, DataStore):
--   ConfigurarPociones("asignar", hueco, tipo | "")   ConfigurarPociones("activo", hueco)
-- y beber se pide con UsarPocion(hueco): el servidor lo valida todo (SistemaEconomia).
--
-- PC:      clic en un hueco = lo activa y abre el selector para elegir su pocion.
--          [Q] = siguiente hueco con pocion (resaltado dorado + aviso con nombre y cantidad).
--          [R] = bebe la pocion del hueco activo.
-- Tactil:  tocar un hueco = activarlo; tocar el hueco YA activo = beberla; mantener pulsado = selector.
--          Sin atajos de teclado en pantalla (MedievalUI.sinTeclas / deteccion en vivo de TouchEnabled).
--          Va en la columna izquierda: no se solapa con el JumpButton ni con los botones en arco.
-- Las acciones de teclado no se disparan con un menu abierto (ControladorInputs.vincularAccionJuego).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ControladorInputs = require(ReplicatedStorage:WaitForChild("ControladorInputs"))
local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local Pociones = require(ReplicatedStorage:WaitForChild("Pociones"))

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local UsarPocion = Remotes:WaitForChild("UsarPocion") :: RemoteEvent
local ConfigurarPociones = Remotes:WaitForChild("ConfigurarPociones") :: RemoteEvent

local perfil = player:WaitForChild("Perfil") :: Folder

local Paleta = MedievalUI.Paleta
local Fuentes = MedievalUI.Fuentes

local HUECOS = Pociones.HUECOS
local TIEMPO_MANTENER = 0.45 -- s de pulsacion larga (tactil) para abrir el selector

--------------------------------------------------------------------------------
-- Estado
--------------------------------------------------------------------------------

local huecoActivo = Pociones.huecoActivo(player)
local enfriamientoHasta: { [string]: number } = {} -- tipo -> os.clock() en que vuelve a estar lista
local enfriamientoTotal: { [string]: number } = {}
local selectorAbiertoPara: number? = nil
local ultimoBeber = 0
local envioActivoPendiente = false

local function tipoDe(hueco: number): string?
	return Pociones.tipoDeHueco(player, hueco)
end

--------------------------------------------------------------------------------
-- Interfaz
--------------------------------------------------------------------------------

local function texto(padre: Instance, nombre: string, contenido: string, fuente: Font, tam: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = nombre
	l.BackgroundTransparency = 1
	l.FontFace = fuente
	l.Text = contenido
	l.TextColor3 = color
	l.TextSize = tam
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextStrokeColor3 = Paleta.Sombra
	l.TextStrokeTransparency = 0.55
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Parent = padre
	return l
end

local barra = Instance.new("Frame")
barra.Name = "Barra"
barra.BackgroundColor3 = Color3.new(1, 1, 1)
barra.BackgroundTransparency = 0.08
barra.BorderSizePixel = 0
barra.Parent = gui
MedievalUI.degradado(barra, Color3.fromRGB(56, 41, 30), Color3.fromRGB(22, 16, 12))
local esquinaBarra = Instance.new("UICorner")
esquinaBarra.CornerRadius = UDim.new(0, 11)
esquinaBarra.Parent = barra
local bordeBarra = MedievalUI.borde(barra, Color3.fromRGB(150, 116, 56), 1.6)
bordeBarra.Transparency = 0.1
local escala = Instance.new("UIScale")
escala.Parent = barra

local titulo = texto(barra, "Titulo", "POCIONES", Fuentes.Negrita, 10, Paleta.TextoSecundario)
titulo.Position = UDim2.fromOffset(10, 3)
titulo.Size = UDim2.fromOffset(70, 12)

local ayuda = texto(barra, "Ayuda", "", Fuentes.Cuerpo, 9, Paleta.Oro)
ayuda.TextXAlignment = Enum.TextXAlignment.Right
ayuda.AnchorPoint = Vector2.new(1, 0)
ayuda.Position = UDim2.new(1, -9, 0, 3)
ayuda.Size = UDim2.fromOffset(150, 12)

type HuecoUI = {
	indice: number,
	boton: TextButton,
	borde: UIStroke,
	vista: ViewportFrame,
	numero: TextLabel,
	cantidad: TextLabel,
	vacio: TextLabel,
	velo: Frame,
	marcaActivo: Frame,
	escalaHueco: UIScale,
	icono: string?, -- icono pintado (para no repintar el ViewportFrame cada vez)
}

local huecos: { HuecoUI } = {}

for i = 1, HUECOS do
	local b = Instance.new("TextButton")
	b.Name = "Hueco_" .. i
	b.Text = ""
	b.AutoButtonColor = false
	b.BackgroundColor3 = Color3.fromRGB(16, 11, 8)
	b.BorderSizePixel = 0
	b.ClipsDescendants = false
	b.Active = true -- el toque no gira la camara
	b.Parent = barra
	local esquina = Instance.new("UICorner")
	esquina.CornerRadius = UDim.new(0, 8)
	esquina.Parent = b
	local borde = Instance.new("UIStroke")
	borde.Thickness = 1.4
	borde.Color = Paleta.OroApagado
	borde.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	borde.Parent = b
	local escalaHueco = Instance.new("UIScale")
	escalaHueco.Parent = b

	local vista = Instance.new("ViewportFrame")
	vista.Name = "Icono"
	vista.Size = UDim2.new(1, -6, 1, -6)
	vista.Position = UDim2.fromOffset(3, 3)
	vista.BackgroundTransparency = 1
	vista.Ambient = Color3.fromRGB(176, 170, 160)
	vista.LightColor = Color3.fromRGB(255, 240, 212)
	vista.LightDirection = Vector3.new(-0.5, -1, -0.7)
	vista.ZIndex = 2
	vista.Parent = b

	local vacio = texto(b, "Vacio", "+", Fuentes.Negrita, 20, Paleta.OroApagado)
	vacio.Size = UDim2.fromScale(1, 1)
	vacio.TextXAlignment = Enum.TextXAlignment.Center
	vacio.ZIndex = 2

	local velo = Instance.new("Frame")
	velo.Name = "Velo"
	velo.AnchorPoint = Vector2.new(0, 1)
	velo.Position = UDim2.fromScale(0, 1)
	velo.Size = UDim2.fromScale(1, 0)
	velo.BackgroundColor3 = Color3.fromRGB(6, 8, 14)
	velo.BackgroundTransparency = 0.38
	velo.BorderSizePixel = 0
	velo.ZIndex = 3
	velo.Parent = b
	local esquinaVelo = Instance.new("UICorner")
	esquinaVelo.CornerRadius = UDim.new(0, 8)
	esquinaVelo.Parent = velo

	local numero = texto(b, "Numero", tostring(i), Fuentes.Negrita, 10, Paleta.OroBrillante)
	numero.Position = UDim2.fromOffset(4, 1)
	numero.Size = UDim2.fromOffset(12, 12)
	numero.ZIndex = 4

	local cantidad = texto(b, "Cantidad", "", Fuentes.Negrita, 11, Paleta.TextoClaro)
	cantidad.TextXAlignment = Enum.TextXAlignment.Right
	cantidad.AnchorPoint = Vector2.new(1, 1)
	cantidad.Position = UDim2.new(1, -3, 1, -1)
	cantidad.Size = UDim2.fromOffset(30, 13)
	cantidad.TextStrokeTransparency = 0.2
	cantidad.ZIndex = 4

	-- Marca del hueco activo: pestana dorada bajo el hueco
	local marca = Instance.new("Frame")
	marca.Name = "MarcaActivo"
	marca.AnchorPoint = Vector2.new(0.5, 0)
	marca.Position = UDim2.new(0.5, 0, 1, 2)
	marca.Size = UDim2.new(0.6, 0, 0, 3)
	marca.BackgroundColor3 = Paleta.OroBrillante
	marca.BorderSizePixel = 0
	marca.Visible = false
	marca.ZIndex = 4
	marca.Parent = b
	MedievalUI.redondear(marca, 0.5)

	huecos[i] = {
		indice = i,
		boton = b,
		borde = borde,
		vista = vista,
		numero = numero,
		cantidad = cantidad,
		vacio = vacio,
		velo = velo,
		marcaActivo = marca,
		escalaHueco = escalaHueco,
		icono = nil,
	}
end

-- Aviso corto encima de la barra ("Hueco 2 · Fuerza x3")
local rotulo = texto(gui, "RotuloHueco", "", Fuentes.Negrita, 13, Paleta.OroBrillante)
rotulo.TextXAlignment = Enum.TextXAlignment.Left
rotulo.TextStrokeTransparency = 0.2
rotulo.TextTransparency = 1
rotulo.TextStrokeTransparency = 1
rotulo.Size = UDim2.fromOffset(260, 16)

--------------------------------------------------------------------------------
-- Selector de pocion de un hueco
--------------------------------------------------------------------------------

local selector = Instance.new("Frame")
selector.Name = "Selector"
selector.Visible = false
selector.BorderSizePixel = 0
selector.ZIndex = 10
selector.Parent = gui
MedievalUI.fondoMadera(selector, Color3.fromRGB(60, 44, 31), Color3.fromRGB(24, 17, 12))
MedievalUI.redondear(selector, 0.06)
MedievalUI.borde(selector, Paleta.Oro, 1.8)

local tituloSelector = texto(selector, "Titulo", "HUECO 1", Fuentes.Titulo, 15, Paleta.OroBrillante)
tituloSelector.Position = UDim2.fromOffset(12, 6)
tituloSelector.Size = UDim2.new(1, -60, 0, 22)
tituloSelector.ZIndex = 11

local cerrarSelector = Instance.new("TextButton")
cerrarSelector.Name = "Cerrar"
cerrarSelector.AnchorPoint = Vector2.new(1, 0)
cerrarSelector.Position = UDim2.new(1, -8, 0, 6)
cerrarSelector.Size = UDim2.fromOffset(26, 26)
cerrarSelector.BackgroundColor3 = Paleta.RojoCerrar
cerrarSelector.FontFace = Fuentes.Negrita
cerrarSelector.Text = "X"
cerrarSelector.TextColor3 = Paleta.TextoClaro
cerrarSelector.TextSize = 13
cerrarSelector.ZIndex = 11
cerrarSelector.Parent = selector
MedievalUI.redondear(cerrarSelector, 0.5)

local listaSelector = Instance.new("Frame")
listaSelector.Name = "Lista"
listaSelector.BackgroundTransparency = 1
listaSelector.Position = UDim2.fromOffset(8, 36)
listaSelector.Size = UDim2.new(1, -16, 1, -44)
listaSelector.ZIndex = 11
listaSelector.Parent = selector
local layoutSelector = Instance.new("UIListLayout")
layoutSelector.Padding = UDim.new(0, 5)
layoutSelector.SortOrder = Enum.SortOrder.LayoutOrder
layoutSelector.Parent = listaSelector

local function filaSelector(orden: number, tipo: string?, alto: number, actual: boolean)
	local fila = Instance.new("TextButton")
	fila.Name = "Fila_" .. (tipo or "Vaciar")
	fila.LayoutOrder = orden
	fila.Size = UDim2.new(1, 0, 0, alto)
	fila.Text = ""
	fila.AutoButtonColor = true
	fila.BackgroundColor3 = if actual then Color3.fromRGB(96, 74, 40) else Color3.fromRGB(40, 29, 21)
	fila.BorderSizePixel = 0
	fila.ZIndex = 12
	fila.Parent = listaSelector
	MedievalUI.redondear(fila, 0.18)
	local borde = MedievalUI.borde(fila, if actual then Paleta.OroBrillante else Paleta.OroApagado, 1.2)
	MedievalUI.efectoHover(fila, borde)

	if tipo then
		local def = Pociones.DEF[tipo]
		local vista = Instance.new("ViewportFrame")
		vista.Size = UDim2.fromOffset(alto - 6, alto - 6)
		vista.Position = UDim2.fromOffset(3, 3)
		vista.BackgroundTransparency = 1
		vista.Ambient = Color3.fromRGB(176, 170, 160)
		vista.LightColor = Color3.fromRGB(255, 240, 212)
		vista.LightDirection = Vector3.new(-0.5, -1, -0.7)
		vista.ZIndex = 13
		vista.Parent = fila
		MedievalUI.encuadrarVista(vista, MedievalUI.modeloMaterial(def.icono), CFrame.Angles(math.rad(-8), math.rad(-16), 0), 1.05)
		local n = Pociones.cantidad(player, tipo)
		local nombre = texto(fila, "Nombre", def.nombre, Fuentes.Negrita, 12, if n > 0 then Paleta.TextoClaro else Paleta.TextoSecundario)
		nombre.Position = UDim2.fromOffset(alto + 2, 3)
		nombre.Size = UDim2.new(1, -(alto + 44), 0, 16)
		nombre.ZIndex = 13
		local efecto = texto(fila, "Efecto", def.efectoTexto, Fuentes.Cuerpo, 10, def.color)
		efecto.Position = UDim2.fromOffset(alto + 2, 19)
		efecto.Size = UDim2.new(1, -(alto + 44), 0, 14)
		efecto.ZIndex = 13
		local cuenta = texto(fila, "Cantidad", "x" .. n, Fuentes.Negrita, 13, if n > 0 then Paleta.OroBrillante else Color3.fromRGB(196, 116, 98))
		cuenta.TextXAlignment = Enum.TextXAlignment.Right
		cuenta.AnchorPoint = Vector2.new(1, 0.5)
		cuenta.Position = UDim2.new(1, -8, 0.5, 0)
		cuenta.Size = UDim2.fromOffset(36, 16)
		cuenta.ZIndex = 13
	else
		local l = texto(fila, "Vaciar", "Vaciar hueco", Fuentes.Negrita, 12, Paleta.TextoSecundario)
		l.TextXAlignment = Enum.TextXAlignment.Center
		l.Size = UDim2.fromScale(1, 1)
		l.ZIndex = 13
	end

	fila.Activated:Connect(function()
		local hueco = selectorAbiertoPara
		if not hueco then
			return
		end
		ConfigurarPociones:FireServer("asignar", hueco, tipo or "")
		selector.Visible = false
		selectorAbiertoPara = nil
	end)
end

local function cerrarElSelector()
	selector.Visible = false
	selectorAbiertoPara = nil
end
cerrarSelector.Activated:Connect(cerrarElSelector)

local function abrirSelector(hueco: number)
	selectorAbiertoPara = hueco
	for _, hijo in ipairs(listaSelector:GetChildren()) do
		if not hijo:IsA("UIListLayout") then
			hijo:Destroy()
		end
	end
	local tactil = UserInputService.TouchEnabled
	local alto = if tactil then 44 else 38
	local actual = tipoDe(hueco)
	tituloSelector.Text = string.format("HUECO %d · ELIGE POCIÓN", hueco)
	for i, tipo in ipairs(Pociones.ORDEN) do
		filaSelector(i, tipo, alto, actual == tipo)
	end
	filaSelector(#Pociones.ORDEN + 1, nil, if tactil then 36 else 28, false)
	local ancho = 268
	local altoTotal = 44 + #Pociones.ORDEN * (alto + 5) + (if tactil then 36 else 28) + 6
	selector.Size = UDim2.fromOffset(ancho, altoTotal)
	-- A la derecha de la barra si cabe; si no, debajo
	local pantalla = ControladorInputs.tamanoPantalla()
	local x = barra.AbsolutePosition.X + barra.AbsoluteSize.X + 8
	local y = barra.AbsolutePosition.Y
	if x + ancho > pantalla.X - 8 then
		x = barra.AbsolutePosition.X
		y = barra.AbsolutePosition.Y + barra.AbsoluteSize.Y + 8
	end
	y = math.clamp(y, 4, math.max(4, pantalla.Y - altoTotal - 60))
	selector.Position = UDim2.fromOffset(x, y)
	selector.Visible = true
end

--------------------------------------------------------------------------------
-- Pintado
--------------------------------------------------------------------------------

local function mostrarRotulo(contenido: string, color: Color3?)
	rotulo.Text = contenido
	rotulo.TextColor3 = color or Paleta.OroBrillante
	rotulo.TextTransparency = 0
	rotulo.TextStrokeTransparency = 0.2
	local marca = contenido
	task.delay(1.4, function()
		if rotulo.Text == marca then
			TweenService:Create(rotulo, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

local function pintarHueco(h: HuecoUI)
	local tipo = tipoDe(h.indice)
	local def = tipo and Pociones.DEF[tipo]
	local activo = h.indice == huecoActivo
	if def then
		if h.icono ~= def.icono then
			h.icono = def.icono
			MedievalUI.encuadrarVista(h.vista, MedievalUI.modeloMaterial(def.icono), CFrame.Angles(math.rad(-8), math.rad(-16), 0), 1.02)
		end
		local n = Pociones.cantidad(player, def.id)
		h.cantidad.Text = "x" .. n
		h.cantidad.TextColor3 = if n > 0 then Paleta.TextoClaro else Color3.fromRGB(196, 116, 98)
		h.vista.ImageTransparency = if n > 0 then 0 else 0.55
		h.vacio.Visible = false
	else
		if h.icono ~= nil then
			h.icono = nil
			h.vista:ClearAllChildren()
		end
		h.cantidad.Text = ""
		h.vacio.Visible = true
	end
	h.borde.Color = if activo then Paleta.OroBrillante elseif def then def.color:Lerp(Paleta.OroApagado, 0.55) else Paleta.OroApagado
	h.borde.Thickness = if activo then 2.4 else 1.4
	h.boton.BackgroundColor3 = if activo then Color3.fromRGB(58, 42, 24) else Color3.fromRGB(16, 11, 8)
	h.marcaActivo.Visible = activo
	h.numero.TextColor3 = if activo then Paleta.OroBrillante else Paleta.TextoSecundario
end

local function pintarTodo()
	for _, h in ipairs(huecos) do
		pintarHueco(h)
	end
	if selector.Visible and selectorAbiertoPara then
		abrirSelector(selectorAbiertoPara) -- cantidades al dia
	end
end

-- Disposicion: PC (escala del HUD) / tactil (huecos de 46 px sin escalar, minimo comodo para el dedo)
local function aplicarDisposicion()
	local c = ControladorInputs.columnaHUD()
	local tactil = UserInputService.TouchEnabled
	local lado = if tactil then 46 else 44
	local hueco = if tactil then 5 else 6
	local margen = if tactil then 6 else 11
	local ancho = margen * 2 + lado * HUECOS + hueco * (HUECOS - 1)
	barra.Size = UDim2.fromOffset(ancho, if tactil then 68 else 64)
	barra.Position = UDim2.fromOffset(c.x, c.yPocion)
	escala.Scale = c.escalaPociones
	for i, h in ipairs(huecos) do
		h.boton.Size = UDim2.fromOffset(lado, lado)
		h.boton.Position = UDim2.fromOffset(margen + (i - 1) * (lado + hueco), 16)
	end
	ayuda.Text = if tactil then "toca: usar · mantén: asignar" else "[Q] cambiar · [R] beber · clic: asignar"
	-- El aviso corto va a la derecha de la barra (debajo esta la fila de buffs del HUD)
	rotulo.Position = UDim2.fromOffset(c.x + math.floor(ancho * c.escalaPociones + 0.5) + 8, c.yPocion + math.floor(c.altoPociones / 2) - 8)
end

--------------------------------------------------------------------------------
-- Acciones
--------------------------------------------------------------------------------

local function enviarActivo()
	if envioActivoPendiente then
		return
	end
	envioActivoPendiente = true
	task.delay(0.35, function()
		envioActivoPendiente = false
		ConfigurarPociones:FireServer("activo", huecoActivo)
	end)
end

local function pulso(h: HuecoUI)
	h.escalaHueco.Scale = 1.14
	TweenService:Create(h.escalaHueco, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

local function describirHueco(i: number): string
	local tipo = tipoDe(i)
	if not tipo then
		return string.format("Hueco %d · vacío", i)
	end
	local def = Pociones.DEF[tipo]
	return string.format("Hueco %d · %s x%d", i, def.corto, Pociones.cantidad(player, tipo))
end

local function seleccionar(i: number, anunciar: boolean)
	if i < 1 or i > HUECOS then
		return
	end
	huecoActivo = i
	pintarTodo()
	pulso(huecos[i])
	if anunciar then
		mostrarRotulo(describirHueco(i))
	end
	enviarActivo()
end

-- [Q]: siguiente hueco con pocion asignada (si no hay ninguno, el siguiente sin mas)
local function ciclar()
	for paso = 1, HUECOS do
		local i = (huecoActivo - 1 + paso) % HUECOS + 1
		if tipoDe(i) then
			seleccionar(i, true)
			return
		end
	end
	seleccionar(huecoActivo % HUECOS + 1, true)
end

local function beber()
	local ahora = os.clock()
	if ahora - ultimoBeber < 0.25 then
		return
	end
	ultimoBeber = ahora
	local tipo = tipoDe(huecoActivo)
	if not tipo then
		mostrarRotulo(MedievalUI.sinTeclas("Hueco vacío: haz clic en él para asignarle una poción"), Color3.fromRGB(230, 140, 120))
		return
	end
	local resto = (enfriamientoHasta[tipo] or 0) - ahora
	if resto > 0 then
		mostrarRotulo(string.format("%s en enfriamiento (%.1fs)", Pociones.DEF[tipo].corto, resto), Color3.fromRGB(230, 140, 120))
		return
	end
	if Pociones.cantidad(player, tipo) <= 0 then
		mostrarRotulo(string.format("No te quedan: %s", Pociones.DEF[tipo].corto), Color3.fromRGB(230, 140, 120))
		return
	end
	pulso(huecos[huecoActivo])
	UsarPocion:FireServer(huecoActivo) -- el servidor valida y responde por UsarPocion
end

ControladorInputs.vincularAccionJuego("CambiarHuecoPocion", { Enum.KeyCode.Q }, ciclar)
ControladorInputs.vincularAccionJuego("BeberPocion", { Enum.KeyCode.R }, beber)

-- Raton: clic = activar + selector. Tactil: toque corto = activar (o beber si ya era el activo), largo = selector.
for _, h in ipairs(huecos) do
	local i = h.indice
	h.boton.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			if ControladorInputs.hayMenuAbierto() then
				return
			end
			if selectorAbiertoPara == i and selector.Visible then
				cerrarElSelector()
			else
				seleccionar(i, false)
				abrirSelector(i)
			end
		elseif input.UserInputType == Enum.UserInputType.Touch then
			if ControladorInputs.hayMenuAbierto() then
				return
			end
			local inicio = os.clock()
			local largo = false
			local abierto = false
			local conexion: RBXScriptConnection
			local vigia: RBXScriptConnection
			vigia = RunService.Heartbeat:Connect(function()
				if not abierto and os.clock() - inicio >= TIEMPO_MANTENER then
					abierto = true
					largo = true
					vigia:Disconnect()
					seleccionar(i, false)
					abrirSelector(i)
				end
			end)
			conexion = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
				if input.UserInputState == Enum.UserInputState.End or input.UserInputState == Enum.UserInputState.Cancel then
					conexion:Disconnect()
					if vigia.Connected then
						vigia:Disconnect()
					end
					if largo or input.UserInputState == Enum.UserInputState.Cancel then
						return
					end
					cerrarElSelector()
					if huecoActivo == i then
						beber()
					else
						seleccionar(i, true)
					end
				end
			end)
		end
	end)
end

-- Cerrar el selector al hacer clic / tocar fuera de el y de la barra
UserInputService.InputBegan:Connect(function(input: InputObject)
	if not selector.Visible then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
		if input.KeyCode == Enum.KeyCode.Escape then
			cerrarElSelector()
		end
		return
	end
	local p = Vector2.new(input.Position.X, input.Position.Y)
	local function dentro(g: GuiObject): boolean
		local a, t = g.AbsolutePosition, g.AbsoluteSize
		return p.X >= a.X and p.X <= a.X + t.X and p.Y >= a.Y and p.Y <= a.Y + t.Y
	end
	if not dentro(selector) and not dentro(barra) then
		cerrarElSelector()
	end
end)

--------------------------------------------------------------------------------
-- Respuesta del servidor: enfriamiento, sonido y particulas
--------------------------------------------------------------------------------

local function sonido(velocidad: number, volumen: number)
	local s = Instance.new("Sound")
	s.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	s.Volume = volumen
	s.PlaybackSpeed = velocidad
	s.Parent = gui
	s:Play()
	Debris:AddItem(s, 2)
end

local function particulas(color: Color3)
	local char = player.Character
	local raiz = char and char:FindFirstChild("HumanoidRootPart")
	if not raiz or not raiz:IsA("BasePart") then
		return
	end
	local e = Instance.new("ParticleEmitter")
	e.Name = "PocionLocal"
	e.Rate = 0
	e.Lifetime = NumberRange.new(0.7, 1.2)
	e.Speed = NumberRange.new(4, 8)
	e.SpreadAngle = Vector2.new(80, 80)
	e.EmissionDirection = Enum.NormalId.Top
	e.Acceleration = Vector3.new(0, 3, 0)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) })
	e.Color = ColorSequence.new(color, color:Lerp(Color3.new(1, 1, 1), 0.5))
	e.LightEmission = 0.8
	e.Transparency = NumberSequence.new(0.1, 1)
	e.Parent = raiz
	e:Emit(24)
	Debris:AddItem(e, 2)
end

UsarPocion.OnClientEvent:Connect(function(datos: any)
	if type(datos) ~= "table" then
		return
	end
	local tipo = if type(datos.tipo) == "string" then datos.tipo else "Curacion"
	local def = Pociones.DEF[tipo]
	if not def then
		return
	end
	local total = if type(datos.enfriamiento) == "number" then datos.enfriamiento else def.enfriamiento
	enfriamientoHasta[tipo] = os.clock() + total
	enfriamientoTotal[tipo] = total
	for _, h in ipairs(huecos) do
		if tipoDe(h.indice) == tipo then
			pulso(h)
		end
	end
	if tipo ~= "Curacion" then
		-- La curacion ya tiene su destello, sonido y particulas en el HUD
		sonido(1.1, 0.5)
		task.delay(0.1, sonido, 0.8, 0.4)
		particulas(def.color)
		mostrarRotulo(string.format("%s · %s", def.corto, def.efectoTexto), def.color:Lerp(Color3.new(1, 1, 1), 0.3))
	end
end)

-- Velo de enfriamiento de cada hueco
RunService.Heartbeat:Connect(function()
	local ahora = os.clock()
	for _, h in ipairs(huecos) do
		local tipo = tipoDe(h.indice)
		local resto = if tipo then (enfriamientoHasta[tipo] or 0) - ahora else 0
		local total = if tipo then enfriamientoTotal[tipo] or 1 else 1
		h.velo.Size = UDim2.fromScale(1, if resto > 0 then math.clamp(resto / total, 0, 1) else 0)
	end
	-- Sin barra mientras hay un menu de pantalla completa abierto o el jugador esta muerto
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	barra.Visible = hum == nil or hum.Health > 0
	if not barra.Visible and selector.Visible then
		cerrarElSelector()
	end
end)

--------------------------------------------------------------------------------
-- Datos del Perfil
--------------------------------------------------------------------------------

local function vigilar(nombre: string, alCambiar: () -> ())
	task.spawn(function()
		local v = perfil:WaitForChild(nombre, 30)
		if v and v:IsA("IntValue") then
			v.Changed:Connect(alCambiar)
			alCambiar()
		end
	end)
end

for _, campo in ipairs(Pociones.CAMPOS_HUECO) do
	vigilar(campo, pintarTodo)
end
for _, tipo in ipairs(Pociones.ORDEN) do
	vigilar(Pociones.DEF[tipo].campo, pintarTodo)
end
vigilar(Pociones.CAMPO_ACTIVO, function()
	-- El servidor confirma (o restaura al cargar) el hueco activo
	if not envioActivoPendiente then
		huecoActivo = Pociones.huecoActivo(player)
		pintarTodo()
	end
end)

aplicarDisposicion()
pintarTodo()
ControladorInputs.alCambiarPantalla(function()
	aplicarDisposicion()
	pintarTodo()
end)
