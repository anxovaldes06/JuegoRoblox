--!strict
-- AlmacenPaco (StarterGui.AlmacenPaco, 2026-12-06): ventana del ALMACEN PERSONAL que custodia Paco (SistemaAlmacen).
-- Solo pide acciones; el servidor valida todo y responde con el estado completo (ActualizarAlmacenPaco).
--
--   * Izquierda "TU MOCHILA": herramientas unicas y materiales que se pueden guardar (vista 3D y xN).
--   * Derecha "ALMACEN PERSONAL DE PACO": pestanas Pag. 1..5 (con las ranuras ocupadas de cada pagina), flechas
--     < > y una cuadricula de 6 x 5 = 30 ranuras por pagina (150 en total) con vista 3D, xN y descripcion.
--   * Clic en la mochila: guardar. Clic en una ranura: recoger. En los materiales se elige 1 / Mitad / Todo.
--   * Arrastrar y soltar: entre ranuras (mover o intercambiar), sobre una pestana (al primer hueco de esa pagina),
--     de la mochila a una ranura o pestana (guardar alli) y de una ranura a la mochila (recoger).
--   * Se cierra con la X / [Esc], si el jugador se aleja mas de 20 studs de Paco o si muere. Mientras esta abierta
--     el panel de misiones se oculta (HUDMisionNivel la tiene en VENTANAS_QUE_TAPAN).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local MedievalUI = require(ReplicatedStorage:WaitForChild("MedievalUI"))
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))
local ArmaduraCuarzo = require(ReplicatedStorage:WaitForChild("ArmaduraCuarzo"))
local ArmaduraHierro = require(ReplicatedStorage:WaitForChild("ArmaduraHierro"))
local Mascotas = require(ReplicatedStorage:WaitForChild("Mascotas"))
local Paleta = MedievalUI.Paleta
local Fuentes = MedievalUI.Fuentes

local player = Players.LocalPlayer
local gui = script.Parent :: ScreenGui
gui.Enabled = false
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 24

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AbrirAlmacenPaco = Remotes:WaitForChild("AbrirAlmacenPaco") :: RemoteEvent
local AccionAlmacenPaco = Remotes:WaitForChild("AccionAlmacenPaco") :: RemoteEvent
local ActualizarAlmacenPaco = Remotes:WaitForChild("ActualizarAlmacenPaco") :: RemoteEvent

local DISTANCIA_CIERRE = 20
local COLUMNAS, FILAS = 6, 5
local UMBRAL_ARRASTRE = 8 -- px

--------------------------------------------------------------------------------
-- Modelos 3D de los objetos (aunque el jugador no tenga la Tool: esta guardada en el almacen)
--------------------------------------------------------------------------------

local cacheModelos: { [string]: Model | false } = {}

local function construirModelo(nombre: string): Model?
	if MedievalUI.esMaterial(nombre) then
		return MedievalUI.modeloMaterial(nombre)
	end
	if Mascotas.es(nombre) then
		return Mascotas.construirIcono(nombre)
	end
	local falso = Instance.new("Tool")
	falso.Name = nombre
	local ok = pcall(function()
		if nombre == "Pico" then
			ModelosEquipo.aplicarPico(falso)
		elseif nombre == "VaritaBurbujas" then
			ModelosEquipo.aplicarVarita(falso)
		elseif nombre == "FlautaDePan" then
			ModelosEquipo.aplicarFlautaPan(falso)
		elseif nombre == "Linterna" then
			ModelosEquipo.aplicarLinterna(falso)
		elseif nombre == "MazaConPinchos" then
			ModelosEquipo.aplicarMaza(falso)
		elseif nombre == "BaculoAmatista" then
			ModelosEquipo.aplicarBaculoAmatista(falso)
		elseif nombre == "LibroDeLosMuertos" then
			ModelosEquipo.aplicarLibroDeLosMuertos(falso)
		elseif nombre == "CascoVikingo" then
			ModelosEquipo.aplicarCascoVikingo(falso)
		elseif nombre == "HachaVikinga" then
			ModelosEquipo.aplicarHachaVikinga(falso)
		elseif nombre == "ArcoEsqueleto" then
			ModelosEquipo.aplicarArcoEsqueleto(falso)
		elseif nombre == "GuadanaEspectral" then
			ModelosEquipo.aplicarGuadanaEspectral(falso)
		elseif nombre == "VestidoParca" then
			ModelosEquipo.aplicarVestidoParca(falso)
		else
			local c = ArmaduraCuarzo.definicion(nombre)
			local h = ArmaduraHierro.definicion(nombre)
			if c then
				ModelosEquipo.aplicarArmaduraCuarzo(falso, c.tipo)
			elseif h then
				ModelosEquipo.aplicarArmaduraHierro(falso, h.tipo)
			end
		end
	end)
	local modelo = if ok then MedievalUI.modeloDeTool(falso) else nil
	falso:Destroy()
	return modelo
end

local function pintarObjeto(vista: ViewportFrame, nombre: string?)
	vista:ClearAllChildren()
	if not nombre then
		return
	end
	local cache = cacheModelos[nombre]
	if cache == nil then
		local m = construirModelo(nombre)
		cache = if m then m else false
		cacheModelos[nombre] = cache
	end
	if not cache then
		return
	end
	local giro = if MedievalUI.esMaterial(nombre) then CFrame.Angles(math.rad(-15), math.rad(30), 0) else MedievalUI.giroVista(nombre)
	MedievalUI.encuadrarVista(vista, (cache :: Model):Clone(), giro, 1.12)
end

--------------------------------------------------------------------------------
-- Construccion de la ventana
--------------------------------------------------------------------------------

local velo = Instance.new("Frame")
velo.Name = "Velo"
velo.Size = UDim2.fromScale(1, 1)
velo.BackgroundColor3 = Color3.new(0, 0, 0)
velo.BackgroundTransparency = 0.5
velo.BorderSizePixel = 0
velo.Active = true
velo.Parent = gui

local panel = MedievalUI.panelMadera(gui, "Almacen", UDim2.fromScale(0.5, 0.52), UDim2.fromScale(0.94, 0.86), Vector2.new(0.5, 0.5))
MedievalUI.limitarTamano(panel, nil, Vector2.new(1120, 660))
local escala = Instance.new("UIScale")
escala.Parent = panel

local function texto(padre: Instance, nombre: string, t: string, fuente: Font, tam: number, color: Color3, pos: UDim2, tamano: UDim2, alin: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = nombre
	l.BackgroundTransparency = 1
	l.Text = t
	l.FontFace = fuente
	l.TextSize = tam
	l.TextColor3 = color
	l.TextXAlignment = alin or Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.TextStrokeColor3 = Paleta.Sombra
	l.TextStrokeTransparency = 0.75
	l.Position = pos
	l.Size = tamano
	l.Parent = padre
	return l
end

-- Cabecera
local lblTitulo = texto(panel, "Titulo", "ALMACÉN PERSONAL DE PACO", Fuentes.Titulo, 24, Paleta.OroBrillante, UDim2.fromOffset(18, 10), UDim2.new(0.6, 0, 0, 30))
local lblContador = texto(panel, "Contador", "0 / 150", Fuentes.Negrita, 15, Paleta.TextoSecundario, UDim2.new(0.6, 0, 0, 14), UDim2.new(0.4, -70, 0, 24), Enum.TextXAlignment.Right)
local btnCerrar = MedievalUI.botonMedieval(panel, "Cerrar", "X", UDim2.new(1, -12, 0, 10), UDim2.fromOffset(40, 40), Paleta.RojoCerrar)
btnCerrar.AnchorPoint = Vector2.new(1, 0)
local _ = lblTitulo

-- Columna izquierda: mochila
local izquierda = Instance.new("Frame")
izquierda.Name = "Mochila"
izquierda.Position = UDim2.fromOffset(14, 56)
izquierda.Size = UDim2.new(0.3, -20, 1, -110)
izquierda.BorderSizePixel = 0
izquierda.Parent = panel
MedievalUI.fondoMadera(izquierda, Color3.fromRGB(40, 29, 21), Paleta.MaderaOscura)
MedievalUI.redondear(izquierda, 0.03)
MedievalUI.borde(izquierda, Paleta.OroApagado, 1.4)
texto(izquierda, "Cabecera", "TU MOCHILA", Fuentes.Negrita, 15, Paleta.Oro, UDim2.fromOffset(12, 6), UDim2.new(1, -24, 0, 24))
local lblHuecos = texto(izquierda, "Huecos", "", Fuentes.Cuerpo, 12, Paleta.TextoSecundario, UDim2.fromOffset(12, 28), UDim2.new(1, -24, 0, 16))

local listaMochila = Instance.new("ScrollingFrame")
listaMochila.Name = "Lista"
listaMochila.Position = UDim2.fromOffset(8, 50)
listaMochila.Size = UDim2.new(1, -16, 1, -58)
listaMochila.BackgroundTransparency = 1
listaMochila.BorderSizePixel = 0
listaMochila.ScrollBarThickness = 6
listaMochila.ScrollBarImageColor3 = Paleta.OroApagado
listaMochila.AutomaticCanvasSize = Enum.AutomaticSize.Y
listaMochila.CanvasSize = UDim2.new()
listaMochila.Parent = izquierda
do
	local l = Instance.new("UIListLayout")
	l.Padding = UDim.new(0, 6)
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Parent = listaMochila
end

-- Columna derecha: pestanas y cuadricula
local derecha = Instance.new("Frame")
derecha.Name = "AlmacenPaginas"
derecha.Position = UDim2.new(0.3, 4, 0, 56)
derecha.Size = UDim2.new(0.7, -18, 1, -110)
derecha.BackgroundTransparency = 1
derecha.Parent = panel

local barraPaginas = Instance.new("Frame")
barraPaginas.Name = "Paginas"
barraPaginas.Size = UDim2.new(1, 0, 0, 44)
barraPaginas.BackgroundTransparency = 1
barraPaginas.Parent = derecha
do
	local l = Instance.new("UIListLayout")
	l.FillDirection = Enum.FillDirection.Horizontal
	l.HorizontalAlignment = Enum.HorizontalAlignment.Center
	l.VerticalAlignment = Enum.VerticalAlignment.Center
	l.Padding = UDim.new(0, 6)
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Parent = barraPaginas
end

local cuadricula = Instance.new("Frame")
cuadricula.Name = "Cuadricula"
cuadricula.Position = UDim2.fromOffset(0, 50)
cuadricula.Size = UDim2.new(1, 0, 1, -50)
cuadricula.BorderSizePixel = 0
cuadricula.Parent = derecha
MedievalUI.fondoMadera(cuadricula, Color3.fromRGB(40, 29, 21), Paleta.MaderaOscura)
MedievalUI.redondear(cuadricula, 0.02)
MedievalUI.borde(cuadricula, Paleta.OroApagado, 1.4)
do
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = cuadricula
	local g = Instance.new("UIGridLayout")
	g.CellSize = UDim2.new(1 / COLUMNAS, -7, 1 / FILAS, -7)
	g.CellPadding = UDim2.fromOffset(7, 7)
	g.SortOrder = Enum.SortOrder.LayoutOrder
	g.FillDirectionMaxCells = COLUMNAS
	g.Parent = cuadricula
end

-- Pie: mensaje y ayuda
local lblMensaje = texto(panel, "Mensaje", "", Fuentes.Negrita, 14, Paleta.TextoClaro, UDim2.new(0, 18, 1, -48), UDim2.new(1, -36, 0, 20))
local lblAyuda = texto(
	panel,
	"Ayuda",
	"Clic: guardar / recoger  ·  Arrastra: mover entre ranuras o a otra página  ·  [Esc] cerrar",
	Fuentes.Cuerpo,
	12,
	Paleta.TextoSecundario,
	UDim2.new(0, 18, 1, -26),
	UDim2.new(1, -36, 0, 18)
)

-- Selector de cantidad (materiales)
local selector = Instance.new("Frame")
selector.Name = "Cantidad"
selector.AnchorPoint = Vector2.new(0.5, 0.5)
selector.Position = UDim2.fromScale(0.5, 0.5)
selector.Size = UDim2.fromOffset(360, 150)
selector.BorderSizePixel = 0
selector.Visible = false
selector.ZIndex = 20
selector.Parent = panel
MedievalUI.fondoMadera(selector, Color3.fromRGB(70, 50, 34), Paleta.MaderaOscura)
MedievalUI.redondear(selector, 0.08)
MedievalUI.borde(selector, Paleta.Oro, 2)
local lblSelector = texto(selector, "Titulo", "", Fuentes.Negrita, 16, Paleta.TextoClaro, UDim2.fromOffset(14, 10), UDim2.new(1, -28, 0, 26), Enum.TextXAlignment.Center)
lblSelector.ZIndex = 21
local filaSelector = Instance.new("Frame")
filaSelector.BackgroundTransparency = 1
filaSelector.Position = UDim2.fromOffset(10, 48)
filaSelector.Size = UDim2.new(1, -20, 0, 44)
filaSelector.ZIndex = 21
filaSelector.Parent = selector
do
	local l = Instance.new("UIListLayout")
	l.FillDirection = Enum.FillDirection.Horizontal
	l.HorizontalAlignment = Enum.HorizontalAlignment.Center
	l.Padding = UDim.new(0, 8)
	l.Parent = filaSelector
end
local btnCancelarSelector = MedievalUI.botonMedieval(selector, "Cancelar", "Cancelar", UDim2.new(0.5, 0, 1, -10), UDim2.fromOffset(120, 36), Paleta.MaderaClara)
btnCancelarSelector.AnchorPoint = Vector2.new(0.5, 1)
btnCancelarSelector.ZIndex = 22

-- Descripcion al pasar por encima
local tooltip = Instance.new("Frame")
tooltip.Name = "Descripcion"
tooltip.Size = UDim2.fromOffset(260, 0)
tooltip.AutomaticSize = Enum.AutomaticSize.Y
tooltip.BorderSizePixel = 0
tooltip.Visible = false
tooltip.ZIndex = 30
tooltip.Parent = gui
MedievalUI.fondoMadera(tooltip, Color3.fromRGB(60, 43, 30), Paleta.MaderaOscura)
MedievalUI.redondear(tooltip, 0.06)
MedievalUI.borde(tooltip, Paleta.Oro, 1.4)
do
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = tooltip
end
local lblTooltip = Instance.new("TextLabel")
lblTooltip.BackgroundTransparency = 1
lblTooltip.Size = UDim2.new(1, 0, 0, 0)
lblTooltip.AutomaticSize = Enum.AutomaticSize.Y
lblTooltip.FontFace = Fuentes.Cuerpo
lblTooltip.TextSize = 13
lblTooltip.TextColor3 = Paleta.TextoClaro
lblTooltip.TextWrapped = true
lblTooltip.RichText = true
lblTooltip.TextXAlignment = Enum.TextXAlignment.Left
lblTooltip.ZIndex = 31
lblTooltip.Parent = tooltip

-- Fantasma que sigue al puntero durante el arrastre
local fantasma = Instance.new("ViewportFrame")
fantasma.Name = "Arrastre"
fantasma.Size = UDim2.fromOffset(64, 64)
fantasma.AnchorPoint = Vector2.new(0.5, 0.5)
fantasma.BackgroundColor3 = Paleta.MaderaClara
fantasma.BackgroundTransparency = 0.3
fantasma.Visible = false
fantasma.ZIndex = 40
fantasma.Ambient = Color3.fromRGB(176, 170, 160)
fantasma.LightColor = Color3.fromRGB(255, 240, 212)
fantasma.Parent = gui
MedievalUI.redondear(fantasma, 0.2)

--------------------------------------------------------------------------------
-- Estado local (lo que envio el servidor)
--------------------------------------------------------------------------------

type Ranura = { tipo: string, id: string, n: number?, nombre: string }
local estado: { [string]: any } = { paginas = 5, porPagina = 30, total = 150, ocupadas = 0, ranuras = {}, mochila = {}, huecosMochila = 0 }
local pagina = 1
local abierto = false

local function idRanura(p: number, s: number): string
	return string.format("P%d_S%d", p, s)
end

local function ocupadasEnPagina(p: number): number
	local n = 0
	for s = 1, (estado.porPagina or 30) do
		if estado.ranuras[idRanura(p, s)] then
			n += 1
		end
	end
	return n
end

local function mostrarMensaje(t: string?, exito: boolean?)
	if not t or t == "" then
		return
	end
	lblMensaje.Text = MedievalUI.sinTeclas(t)
	lblMensaje.TextColor3 = if exito == false then Color3.fromRGB(255, 150, 130) elseif exito then Color3.fromRGB(150, 230, 150) else Paleta.TextoClaro
	lblMensaje.TextTransparency = 0
	local copia = lblMensaje.Text
	task.delay(3.5, function()
		if lblMensaje.Text == copia then
			TweenService:Create(lblMensaje, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
		end
	end)
end

local function enviar(accion: string, datos: { [string]: any }?)
	AccionAlmacenPaco:FireServer(accion, datos or {})
end

--------------------------------------------------------------------------------
-- Selector de cantidad
--------------------------------------------------------------------------------

local alElegirCantidad: ((number) -> ())? = nil

local function cerrarSelector()
	selector.Visible = false
	alElegirCantidad = nil
end

local function pedirCantidad(titulo: string, maximo: number, accion: (number) -> ())
	if maximo <= 1 then
		accion(1)
		return
	end
	for _, h in ipairs(filaSelector:GetChildren()) do
		if h:IsA("GuiButton") then
			h:Destroy()
		end
	end
	lblSelector.Text = titulo
	alElegirCantidad = accion
	local opciones = { { "1", 1 }, { string.format("Mitad (%d)", math.max(1, math.floor(maximo / 2))), math.max(1, math.floor(maximo / 2)) }, { string.format("Todo (%d)", maximo), maximo } }
	for i, op in ipairs(opciones) do
		local b = MedievalUI.botonMedieval(filaSelector, "Op" .. i, op[1] :: string, UDim2.new(), UDim2.fromOffset(104, 40), if i == 3 then Color3.fromRGB(126, 82, 36) else Paleta.MaderaMedia)
		b.ZIndex = 22
		b.LayoutOrder = i
		local cantidad = op[2] :: number
		b.Activated:Connect(function()
			local f = alElegirCantidad
			cerrarSelector()
			if f then
				f(cantidad)
			end
		end)
	end
	selector.Visible = true
end

btnCancelarSelector.Activated:Connect(cerrarSelector)

--------------------------------------------------------------------------------
-- Acciones de alto nivel
--------------------------------------------------------------------------------

local function guardarObjeto(obj: { [string]: any }, destino: string?, paginaDestino: number?)
	if obj.tipo == "mat" then
		pedirCantidad(string.format("¿Cuánto %s guardas?", obj.nombre), obj.n or 1, function(n)
			enviar("guardar", { tipo = "mat", id = obj.id, cantidad = n, destino = destino, pagina = paginaDestino or pagina })
		end)
	else
		enviar("guardar", { tipo = "tool", id = obj.id, destino = destino, pagina = paginaDestino or pagina })
	end
end

local function recogerRanura(id: string)
	local r: Ranura? = estado.ranuras[id]
	if not r then
		return
	end
	if r.tipo == "mat" then
		pedirCantidad(string.format("¿Cuánto %s recoges?", r.nombre), r.n or 1, function(n)
			enviar("retirar", { ranura = id, cantidad = n })
		end)
	else
		enviar("retirar", { ranura = id })
	end
end

--------------------------------------------------------------------------------
-- Descripcion (tooltip)
--------------------------------------------------------------------------------

local function puntero(): Vector2
	return UserInputService:GetMouseLocation()
end

local function mostrarDescripcion(titulo: string, cuerpo: string)
	lblTooltip.Text = string.format('<font color="#FFDA73"><b>%s</b></font>\n%s', titulo, MedievalUI.sinTeclas(cuerpo))
	tooltip.Visible = true
end

local function ocultarDescripcion()
	tooltip.Visible = false
end

local function descripcionDe(id: string, n: number?): string
	local d = MedievalUI.descripcionObjeto(id) or ""
	if n then
		d = string.format("Cantidad: %d\n%s", n, d)
	end
	return d
end

--------------------------------------------------------------------------------
-- Arrastrar y soltar
--------------------------------------------------------------------------------

type Arrastre = { origen: string, objeto: { [string]: any }?, ranura: string?, inicio: Vector2, activo: boolean }
local arrastre: Arrastre? = nil
local celdas: { [string]: GuiObject } = {} -- ranuras visibles (id -> celda)
local pestanas: { [number]: GuiObject } = {}

local function dentro(g: GuiObject, p: Vector2): boolean
	local a, t = g.AbsolutePosition, g.AbsoluteSize
	return g.Visible and p.X >= a.X and p.X <= a.X + t.X and p.Y >= a.Y and p.Y <= a.Y + t.Y
end

-- Posicion de una entrada en el espacio de AbsolutePosition (para saber sobre que ranura/pestana se suelta).
-- Medido en Play (2026-12-07): con IgnoreGuiInset el Velo (0,0) tiene AbsolutePosition (0, -58), es decir,
-- AbsolutePosition se mide DEBAJO de la barra superior, mientras GetMouseLocation cuenta desde el borde de la
-- pantalla: sin restar el inset el objeto caia una fila mas abajo. El toque (InputObject.Position) ya viene sin inset.
local function posicionEntrada(entrada: InputObject): Vector2
	if entrada.UserInputType == Enum.UserInputType.Touch then
		return Vector2.new(entrada.Position.X, entrada.Position.Y)
	end
	return puntero() - GuiService:GetGuiInset()
end

-- Offset para DIBUJAR en esta ScreenGui (IgnoreGuiInset: su origen es el borde de la pantalla)
local function offsetDibujo(p: Vector2): UDim2
	local arriba = GuiService:GetGuiInset()
	return UDim2.fromOffset(p.X + arriba.X, p.Y + arriba.Y)
end

local function empezarPulsacion(origen: string, entrada: InputObject, objeto: { [string]: any }?, ranura: string?)
	arrastre = { origen = origen, objeto = objeto, ranura = ranura, inicio = posicionEntrada(entrada), activo = false }
end

local function soltarEn(p: Vector2)
	local a = arrastre
	arrastre = nil
	fantasma.Visible = false
	if not a then
		return
	end
	if not a.activo then
		-- Fue un clic
		if a.origen == "mochila" and a.objeto then
			guardarObjeto(a.objeto, nil, nil)
		elseif a.origen == "ranura" and a.ranura then
			recogerRanura(a.ranura)
		end
		return
	end
	-- Destino: una ranura, una pestana o la mochila
	for id, celda in pairs(celdas) do
		if dentro(celda, p) then
			if a.origen == "ranura" and a.ranura then
				if a.ranura ~= id then
					enviar("mover", { desde = a.ranura, hasta = id })
				end
			elseif a.objeto then
				guardarObjeto(a.objeto, id, nil)
			end
			return
		end
	end
	for num, pest in pairs(pestanas) do
		if dentro(pest, p) then
			if a.origen == "ranura" and a.ranura then
				enviar("mover", { desde = a.ranura, hasta = "P" .. num })
			elseif a.objeto then
				guardarObjeto(a.objeto, nil, num)
			end
			return
		end
	end
	if a.origen == "ranura" and a.ranura and dentro(izquierda, p) then
		recogerRanura(a.ranura)
	end
end

UserInputService.InputChanged:Connect(function(entrada: InputObject)
	local a = arrastre
	if not a or not abierto then
		return
	end
	if entrada.UserInputType ~= Enum.UserInputType.MouseMovement and entrada.UserInputType ~= Enum.UserInputType.Touch then
		return
	end
	local p = posicionEntrada(entrada)
	if not a.activo and (p - a.inicio).Magnitude >= UMBRAL_ARRASTRE then
		a.activo = true
		ocultarDescripcion()
		local nombre = if a.origen == "ranura" and a.ranura and estado.ranuras[a.ranura] then estado.ranuras[a.ranura].id elseif a.objeto then a.objeto.id else nil
		pintarObjeto(fantasma, nombre)
		fantasma.Visible = true
	end
	if a.activo then
		fantasma.Position = offsetDibujo(p)
	end
end)

UserInputService.InputEnded:Connect(function(entrada: InputObject)
	if not arrastre then
		return
	end
	if entrada.UserInputType == Enum.UserInputType.MouseButton1 or entrada.UserInputType == Enum.UserInputType.Touch then
		soltarEn(posicionEntrada(entrada))
	end
end)

--------------------------------------------------------------------------------
-- Pintado
--------------------------------------------------------------------------------

local function nuevaVista(padre: Instance, tam: UDim2, pos: UDim2): ViewportFrame
	local v = Instance.new("ViewportFrame")
	v.Size = tam
	v.Position = pos
	v.BackgroundTransparency = 1
	v.Ambient = Color3.fromRGB(176, 170, 160)
	v.LightColor = Color3.fromRGB(255, 240, 212)
	v.LightDirection = Vector3.new(-0.5, -1, -0.7)
	v.Parent = padre
	return v
end

local function pintarMochila()
	for _, h in ipairs(listaMochila:GetChildren()) do
		if h:IsA("GuiObject") then
			h:Destroy()
		end
	end
	lblHuecos.Text = string.format("Huecos libres en la mochila: %d", estado.huecosMochila or 0)
	local lista = estado.mochila or {}
	if #lista == 0 then
		local vacio = texto(listaMochila, "Vacio", "No llevas nada que se pueda guardar.", Fuentes.Cuerpo, 13, Paleta.TextoSecundario, UDim2.new(), UDim2.new(1, 0, 0, 40), Enum.TextXAlignment.Center)
		vacio.TextWrapped = true
		return
	end
	for i, obj in ipairs(lista) do
		local fila = Instance.new("TextButton")
		fila.Name = "Objeto_" .. tostring(obj.id)
		fila.LayoutOrder = i
		fila.Size = UDim2.new(1, -6, 0, 56)
		fila.AutoButtonColor = false
		fila.Text = ""
		fila.BorderSizePixel = 0
		fila.Parent = listaMochila
		MedievalUI.fondoMadera(fila, Color3.fromRGB(72, 52, 36), Color3.fromRGB(48, 34, 24))
		MedievalUI.redondear(fila, 0.14)
		local borde = MedievalUI.borde(fila, Paleta.OroApagado, 1.2)
		MedievalUI.efectoHover(fila, borde)
		local vista = nuevaVista(fila, UDim2.fromOffset(48, 48), UDim2.fromOffset(4, 4))
		pintarObjeto(vista, obj.id)
		texto(fila, "Nombre", tostring(obj.nombre), Fuentes.Negrita, 14, Paleta.TextoClaro, UDim2.fromOffset(58, 8), UDim2.new(1, -64, 0, 20))
		local detalle = if obj.tipo == "mat" then string.format("x%d · material", obj.n or 0) else (if obj.ranura then "en " .. tostring(obj.ranura) else "herramienta")
		texto(fila, "Detalle", detalle, Fuentes.Cuerpo, 12, Paleta.TextoSecundario, UDim2.fromOffset(58, 30), UDim2.new(1, -64, 0, 18))
		fila.InputBegan:Connect(function(entrada: InputObject)
			if entrada.UserInputType == Enum.UserInputType.MouseButton1 or entrada.UserInputType == Enum.UserInputType.Touch then
				empezarPulsacion("mochila", entrada, obj, nil)
			end
		end)
		fila.MouseEnter:Connect(function()
			if not arrastre then
				mostrarDescripcion(tostring(obj.nombre), descripcionDe(obj.id, obj.n) .. "\nClic: guardar · Arrastra a una ranura o página")
			end
		end)
		fila.MouseLeave:Connect(ocultarDescripcion)
	end
end

local pintarTodo: () -> ()

local function pintarPestanas()
	for _, h in ipairs(barraPaginas:GetChildren()) do
		if h:IsA("GuiObject") then
			h:Destroy()
		end
	end
	table.clear(pestanas)
	local total = estado.paginas or 5
	local izq = MedievalUI.botonMedieval(barraPaginas, "Anterior", "<", UDim2.new(), UDim2.fromOffset(40, 38), Paleta.MaderaMedia)
	izq.LayoutOrder = 0
	izq.Activated:Connect(function()
		pagina = if pagina <= 1 then total else pagina - 1
		pintarTodo()
	end)
	for p = 1, total do
		local activa = p == pagina
		local b = MedievalUI.botonMedieval(barraPaginas, "Pagina" .. p, "", UDim2.new(), UDim2.fromOffset(104, 38), if activa then Paleta.Oro else Paleta.MaderaMedia)
		b.LayoutOrder = p
		b.Text = ""
		texto(b, "Num", "Pág. " .. p, Fuentes.Negrita, 14, if activa then Paleta.MaderaOscura else Paleta.TextoClaro, UDim2.fromOffset(8, 2), UDim2.new(1, -16, 0, 20), Enum.TextXAlignment.Center)
		texto(b, "Uso", string.format("%d / %d", ocupadasEnPagina(p), estado.porPagina or 30), Fuentes.Cuerpo, 11, if activa then Paleta.MaderaOscura else Paleta.TextoSecundario, UDim2.fromOffset(8, 20), UDim2.new(1, -16, 0, 14), Enum.TextXAlignment.Center)
		b.Activated:Connect(function()
			pagina = p
			pintarTodo()
		end)
		pestanas[p] = b
	end
	local der = MedievalUI.botonMedieval(barraPaginas, "Siguiente", ">", UDim2.new(), UDim2.fromOffset(40, 38), Paleta.MaderaMedia)
	der.LayoutOrder = total + 1
	der.Activated:Connect(function()
		pagina = if pagina >= total then 1 else pagina + 1
		pintarTodo()
	end)
end

local function pintarCuadricula()
	for _, h in ipairs(cuadricula:GetChildren()) do
		if h:IsA("GuiObject") then
			h:Destroy()
		end
	end
	table.clear(celdas)
	for s = 1, (estado.porPagina or 30) do
		local id = idRanura(pagina, s)
		local r: Ranura? = estado.ranuras[id]
		local celda = Instance.new("TextButton")
		celda.Name = id
		celda.LayoutOrder = s
		celda.AutoButtonColor = false
		celda.Text = ""
		celda.BorderSizePixel = 0
		celda.Parent = cuadricula
		MedievalUI.fondoMadera(celda, if r then Color3.fromRGB(78, 56, 38) else Color3.fromRGB(34, 25, 18), if r then Color3.fromRGB(50, 36, 25) else Color3.fromRGB(22, 16, 12))
		MedievalUI.redondear(celda, 0.1)
		local borde = MedievalUI.borde(celda, if r then Paleta.OroApagado else Color3.fromRGB(70, 56, 40), 1.2)
		MedievalUI.efectoHover(celda, borde)
		celdas[id] = celda
		if r then
			local vista = nuevaVista(celda, UDim2.new(1, -10, 1, -10), UDim2.fromOffset(5, 5))
			pintarObjeto(vista, r.id)
			if r.tipo == "mat" then
				local badge = texto(celda, "Cantidad", "x" .. tostring(r.n or 0), Fuentes.Negrita, 13, Paleta.OroBrillante, UDim2.new(1, -56, 1, -22), UDim2.fromOffset(50, 18), Enum.TextXAlignment.Right)
				badge.TextStrokeTransparency = 0.2
			end
			celda.MouseEnter:Connect(function()
				if not arrastre then
					mostrarDescripcion(r.nombre, descripcionDe(r.id, r.n) .. "\nClic: recoger · Arrastra: mover / otra página")
				end
			end)
			celda.MouseLeave:Connect(ocultarDescripcion)
			celda.InputBegan:Connect(function(entrada: InputObject)
				if entrada.UserInputType == Enum.UserInputType.MouseButton1 or entrada.UserInputType == Enum.UserInputType.Touch then
					empezarPulsacion("ranura", entrada, nil, id)
				end
			end)
		end
	end
end

pintarTodo = function()
	lblContador.Text = string.format("Ocupado: %d / %d", estado.ocupadas or 0, estado.total or 150)
	pintarPestanas()
	pintarCuadricula()
	pintarMochila()
end

--------------------------------------------------------------------------------
-- Abrir / cerrar
--------------------------------------------------------------------------------

local conexionVigilancia: RBXScriptConnection? = nil
local origen: Vector3? = nil

local function raiz(): BasePart?
	local r = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

local function puntoPaco(): Vector3?
	local paco = Workspace:FindFirstChild("NPC_Paco")
	local torso = paco and paco:FindFirstChild("Torso")
	return if torso and torso:IsA("BasePart") then torso.Position else origen
end

local function cerrar()
	if not abierto then
		return
	end
	abierto = false
	gui.Enabled = false
	arrastre = nil
	fantasma.Visible = false
	ocultarDescripcion()
	cerrarSelector()
	if conexionVigilancia then
		conexionVigilancia:Disconnect()
		conexionVigilancia = nil
	end
	enviar("cerrar", nil)
end

btnCerrar.Activated:Connect(cerrar)

UserInputService.InputBegan:Connect(function(entrada: InputObject, procesado: boolean)
	if not abierto then
		return
	end
	if entrada.KeyCode == Enum.KeyCode.Escape or entrada.KeyCode == Enum.KeyCode.ButtonB then
		if selector.Visible then
			cerrarSelector()
		else
			cerrar()
		end
	end
	local _ = procesado
end)

local function aplicarEstado(datos: any)
	if type(datos) ~= "table" then
		return
	end
	estado = datos
	if type(estado.ranuras) ~= "table" then
		estado.ranuras = {}
	end
	if type(estado.mochila) ~= "table" then
		estado.mochila = {}
	end
	pagina = math.clamp(pagina, 1, estado.paginas or 5)
	if abierto then
		pintarTodo()
	end
	mostrarMensaje(datos.mensaje, datos.exito)
end

AbrirAlmacenPaco.OnClientEvent:Connect(function(datos: any)
	abierto = true
	pagina = 1
	local r = raiz()
	origen = if r then r.Position else nil
	lblMensaje.Text = ""
	lblAyuda.Text = MedievalUI.sinTeclas("Clic: guardar / recoger  ·  Arrastra: mover entre ranuras o a otra página  ·  [Esc] cerrar")
	escala.Scale = if Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize.Y < 520 then 0.78 else 1
	aplicarEstado(datos)
	pintarTodo()
	gui.Enabled = true
	if conexionVigilancia then
		conexionVigilancia:Disconnect()
	end
	conexionVigilancia = RunService.Heartbeat:Connect(function()
		-- Descripcion junto al puntero
		if tooltip.Visible then
			local p = puntero() -- (GetMouseLocation ya cuenta desde el borde de la pantalla, como esta ScreenGui)
			tooltip.Position = UDim2.fromOffset(p.X + 18, p.Y + 12)
		end
		-- Se cierra si se aleja de Paco o muere
		local rz = raiz()
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local paco = puntoPaco()
		if not rz or not hum or hum.Health <= 0 or (paco and (rz.Position - paco).Magnitude > DISTANCIA_CIERRE) then
			cerrar()
		end
	end)
end)

ActualizarAlmacenPaco.OnClientEvent:Connect(aplicarEstado)
