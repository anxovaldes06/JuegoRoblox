--!strict
-- MedievalUI (ReplicatedStorage.MedievalUI)
-- Utilidades de construcción de interfaz con estética medieval (madera oscura y bordes dorados).
-- Utiliza exclusivamente Scale + UIAspectRatioConstraint + UISizeConstraint para adaptarse a PC, Tablet y Móvil.

local UserInputService = game:GetService("UserInputService")

local MedievalUI = {}

MedievalUI.Paleta = {
	MaderaOscura = Color3.fromRGB(28, 20, 15),
	MaderaMedia = Color3.fromRGB(46, 33, 24),
	MaderaClara = Color3.fromRGB(68, 49, 35),
	Pergamino = Color3.fromRGB(232, 216, 184),
	Oro = Color3.fromRGB(224, 178, 72),
	OroBrillante = Color3.fromRGB(255, 218, 115),
	OroApagado = Color3.fromRGB(145, 114, 54),
	TextoClaro = Color3.fromRGB(246, 239, 224),
	TextoSecundario = Color3.fromRGB(198, 184, 158),
	VerdeActivo = Color3.fromRGB(76, 168, 92),
	RojoCerrar = Color3.fromRGB(168, 52, 48),
	Sombra = Color3.fromRGB(10, 7, 5),
}

MedievalUI.Fuentes = {
	Titulo = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold),
	Cuerpo = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.SemiBold),
	Negrita = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy),
}

function MedievalUI.esTactil(): boolean
	return UserInputService.TouchEnabled
end

function MedievalUI.prepararScreenGui(gui: ScreenGui, orden: number)
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = orden
end

function MedievalUI.redondear(inst: Instance, escalaRadio: number?): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(escalaRadio or 0.14, 0)
	corner.Parent = inst
	return corner
end

function MedievalUI.borde(inst: Instance, color: Color3?, grosor: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color or MedievalUI.Paleta.Oro
	stroke.Thickness = grosor or 2
	stroke.Parent = inst
	return stroke
end

function MedievalUI.limitarTamano(inst: Instance, minPx: Vector2?, maxPx: Vector2?): UISizeConstraint
	local constraint = Instance.new("UISizeConstraint")
	if minPx then
		constraint.MinSize = minPx
	end
	if maxPx then
		constraint.MaxSize = maxPx
	end
	constraint.Parent = inst
	return constraint
end

function MedievalUI.aspecto(inst: Instance, ratio: number): UIAspectRatioConstraint
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = ratio
	aspect.Parent = inst
	return aspect
end

function MedievalUI.panelMadera(padre: Instance, nombre: string, pos: UDim2, tam: UDim2, ancla: Vector2?): Frame
	local frame = Instance.new("Frame")
	frame.Name = nombre
	frame.Position = pos
	frame.Size = tam
	frame.AnchorPoint = ancla or Vector2.new(0, 0)
	frame.BackgroundColor3 = MedievalUI.Paleta.MaderaOscura
	frame.BackgroundTransparency = 0.06
	frame.BorderSizePixel = 0
	frame.Parent = padre

	MedievalUI.redondear(frame, 0.04)
	MedievalUI.borde(frame, MedievalUI.Paleta.Oro, 2.2)
	return frame
end

function MedievalUI.etiqueta(
	padre: Instance,
	nombre: string,
	texto: string,
	pos: UDim2,
	tam: UDim2,
	color: Color3?,
	fuente: Font?,
	alineacion: Enum.TextXAlignment?
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = nombre
	lbl.BackgroundTransparency = 1
	lbl.Position = pos
	lbl.Size = tam
	lbl.Text = texto
	lbl.TextColor3 = color or MedievalUI.Paleta.TextoClaro
	lbl.FontFace = fuente or MedievalUI.Fuentes.Cuerpo
	lbl.TextScaled = true
	lbl.TextXAlignment = alineacion or Enum.TextXAlignment.Center
	lbl.Parent = padre
	return lbl
end

function MedievalUI.botonMedieval(
	padre: Instance,
	nombre: string,
	texto: string,
	pos: UDim2,
	tam: UDim2,
	colorFondo: Color3?
): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = nombre
	btn.Position = pos
	btn.Size = tam
	btn.BackgroundColor3 = colorFondo or MedievalUI.Paleta.MaderaMedia
	btn.AutoButtonColor = true
	btn.BorderSizePixel = 0
	btn.Text = texto
	btn.TextColor3 = MedievalUI.Paleta.TextoClaro
	btn.FontFace = MedievalUI.Fuentes.Negrita
	btn.TextScaled = true
	btn.Parent = padre

	MedievalUI.redondear(btn, 0.16)
	MedievalUI.borde(btn, MedievalUI.Paleta.OroApagado, 1.8)
	-- Garantiza área táctil cómoda en móviles (>= 44x44 px)
	MedievalUI.limitarTamano(btn, Vector2.new(44, 44), nil)
	return btn
end

return MedievalUI