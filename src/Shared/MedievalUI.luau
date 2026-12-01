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

-- ============================================================================
-- OBJETOS: NOMBRE VISIBLE Y VISTA 3D (compartido por Hotbar e Inventario)
-- ============================================================================
local NOMBRES_OBJETOS: { [string]: string } = {
	PipaDeFumar = "Pipa de Fumar",
	Pico = "Pico de Minero",
	Linterna = "Linterna Antigua",
	FlautaDePan = "Flauta de Pan",
	Espada = "Espada",
	Escudo = "Escudo",
	Carbon = "Carbón",
	Cuarzo = "Cuarzo",
	CascoCuarzo = "Casco de Cuarzo",
	CorazaCuarzo = "Coraza de Cuarzo",
	PernerasCuarzo = "Perneras de Cuarzo",
	Hierro = "Mena de Hierro",
	LingoteHierro = "Lingote de Hierro",
	CascoHierro = "Casco de Hierro",
	CorazaHierro = "Coraza de Hierro",
	PernerasHierro = "Perneras de Hierro",
	MazaConPinchos = "Maza con pinchos",
}

-- Descripcion corta de los objetos que no son armadura (detalle de la mochila).
local DESCRIPCIONES: { [string]: string } = {
	Hierro = "Mena de hierro de las Minas de Hierro. Fúndela con Carbón en el horno de la Herrería [E].",
	LingoteHierro = "Lingote de hierro fundido. Con él se forja la armadura de hierro en el yunque de la Herrería [E].",
	MazaConPinchos = "Botín del Trol de las Cavernas. Golpe seco y pesado: más daño que la espada, pero más lenta.",
}

function MedievalUI.descripcionObjeto(id: string): string?
	return DESCRIPCIONES[id]
end

-- Materiales apilables del inventario (no son Tools): la cantidad es el IntValue Perfil.<nombre>.
MedievalUI.MATERIALES = { Carbon = true, Cuarzo = true, Hierro = true, LingoteHierro = true } :: { [string]: boolean }

function MedievalUI.esMaterial(nombre: string?): boolean
	return nombre ~= nil and MedievalUI.MATERIALES[nombre] == true
end

function MedievalUI.cantidadMaterial(jugador: Player, nombre: string): number
	local perfil = jugador:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

-- Modelo pequeno (solo piezas) para la vista 3D de un material.
function MedievalUI.modeloMaterial(nombre: string): Model
	local modelo = Instance.new("Model")
	local function pieza(tam: Vector3, cf: CFrame, mat: Enum.Material, color: Color3, forma: Enum.PartType?)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.Size = tam
		p.CFrame = cf
		p.Material = mat
		p.Color = color
		if forma then
			p.Shape = forma
		end
		p.Parent = modelo
	end
	if nombre == "Carbon" then
		local negro = Color3.fromRGB(30, 28, 30)
		pieza(Vector3.new(1.3, 0.9, 1.1), CFrame.Angles(0.3, 0.4, 0.2), Enum.Material.Slate, negro)
		pieza(Vector3.new(0.9, 0.7, 0.8), CFrame.new(0.9, -0.2, 0.3) * CFrame.Angles(0.6, 1.1, 0.4), Enum.Material.Slate, Color3.fromRGB(40, 38, 42))
		pieza(Vector3.new(0.8, 0.6, 0.7), CFrame.new(-0.8, -0.25, -0.2) * CFrame.Angles(1.0, 0.2, 0.7), Enum.Material.Slate, negro)
		pieza(Vector3.new(0.5, 0.12, 0.08), CFrame.new(0.1, 0.2, -0.56) * CFrame.Angles(0, 0, 0.5), Enum.Material.Neon, Color3.fromRGB(255, 110, 30))
	elseif nombre == "Hierro" then
		-- Mena: roca parda con nodulos de hematites rojiza y destellos metalicos
		local roca = Color3.fromRGB(96, 86, 80)
		local oxido = Color3.fromRGB(132, 72, 50)
		pieza(Vector3.new(1.4, 1.0, 1.2), CFrame.Angles(0.25, 0.5, 0.15), Enum.Material.Slate, roca)
		pieza(Vector3.new(0.8, 0.65, 0.7), CFrame.new(0.55, 0.35, -0.3) * CFrame.Angles(0.7, 0.3, 0.4), Enum.Material.Rock, oxido)
		pieza(Vector3.new(0.6, 0.5, 0.55), CFrame.new(-0.6, 0.25, -0.35) * CFrame.Angles(0.2, 1.0, 0.6), Enum.Material.Rock, oxido)
		pieza(Vector3.new(0.3, 0.3, 0.3), CFrame.new(0.1, 0.55, -0.45) * CFrame.Angles(0.8, 0.8, 0), Enum.Material.Metal, Color3.fromRGB(176, 178, 186))
		pieza(Vector3.new(0.22, 0.22, 0.22), CFrame.new(-0.25, 0.1, -0.62) * CFrame.Angles(0.3, 0.6, 0.9), Enum.Material.Metal, Color3.fromRGB(150, 152, 160))
	elseif nombre == "LingoteHierro" then
		-- Dos lingotes trapezoidales apilados en cruz
		local acero = Color3.fromRGB(150, 154, 162)
		for i, cf in ipairs({ CFrame.new(0, -0.25, 0), CFrame.new(0, 0.3, 0) * CFrame.Angles(0, math.rad(80), 0) }) do
			pieza(Vector3.new(2.0, 0.45, 0.8), cf, Enum.Material.Metal, if i == 1 then acero else Color3.fromRGB(128, 132, 140))
			pieza(Vector3.new(1.7, 0.12, 0.6), cf * CFrame.new(0, 0.27, 0), Enum.Material.Metal, Color3.fromRGB(176, 180, 188))
		end
	else
		local lila = Color3.fromRGB(238, 206, 248)
		pieza(Vector3.new(0.55, 2.0, 0.55), CFrame.Angles(0, 0, 0.15), Enum.Material.Glass, lila)
		pieza(Vector3.new(0.45, 1.4, 0.45), CFrame.new(0.55, -0.3, 0.1) * CFrame.Angles(0.1, 0, -0.45), Enum.Material.Neon, Color3.fromRGB(250, 230, 255))
		pieza(Vector3.new(0.4, 1.2, 0.4), CFrame.new(-0.5, -0.35, -0.1) * CFrame.Angles(-0.1, 0, 0.5), Enum.Material.Glass, lila)
		pieza(Vector3.new(1.6, 0.4, 1.2), CFrame.new(0, -1.0, 0), Enum.Material.Rock, Color3.fromRGB(120, 120, 124))
	end
	return modelo
end

-- Nombre legible de un objeto: tabla propia, luego el ToolTip de la Tool y por ultimo su Name.
function MedievalUI.nombreObjeto(id: string, tool: Tool?): string
	local fijo = NOMBRES_OBJETOS[id]
	if fijo then
		return fijo
	end
	if tool and tool.ToolTip ~= "" then
		return tool.ToolTip
	end
	return id
end

-- Orientacion con la que se presenta cada objeto en su ViewportFrame.
function MedievalUI.giroVista(nombre: string): CFrame
	if nombre == "Espada" then
		return CFrame.Angles(0, 0, math.rad(-45))
	elseif nombre == "PipaDeFumar" then
		return CFrame.Angles(math.rad(-90), math.rad(-90), math.rad(-45))
	elseif nombre == "Pico" then
		return CFrame.Angles(math.rad(12), math.rad(30), math.rad(-42))
	elseif nombre == "Linterna" then
		-- Vista 3/4 derecha (sin inclinacion) para que el farol se vea recto en su ranura del inventario
		return CFrame.Angles(0, math.rad(28), 0)
	elseif nombre == "FlautaDePan" then
		return CFrame.Angles(math.rad(-8), math.rad(18), math.rad(-16))
	elseif nombre == "CascoCuarzo" or nombre == "CorazaCuarzo" or nombre == "PernerasCuarzo"
		or nombre == "CascoHierro" or nombre == "CorazaHierro" or nombre == "PernerasHierro" then
		-- Armadura (cuarzo o hierro): su frente es -Z (como el personaje) y la camara mira desde +Z, asi que se
		-- gira media vuelta mas un poco (vista 3/4) y se inclina hacia la camara para ver tambien la parte de arriba.
		local giro = if nombre == "PernerasCuarzo" or nombre == "PernerasHierro" then 20 else 28
		return CFrame.Angles(math.rad(12), math.pi + math.rad(giro), 0)
	elseif nombre == "MazaConPinchos" then
		return CFrame.Angles(math.rad(-10), math.rad(25), math.rad(-38))
	end
	return CFrame.Angles(math.rad(-12), math.rad(35), 0)
end

-- Copia visual de una Tool (sin scripts, particulas, estelas ni luces) lista para un ViewportFrame.
function MedievalUI.modeloDeTool(tool: Tool): Model?
	local visual = tool:FindFirstChild("VisualEspada")
		or tool:FindFirstChild("VisualPipa")
		or tool:FindFirstChild("VisualPico")
		or tool:FindFirstChild("VisualLinterna")
		or tool:FindFirstChild("VisualFlautaPan")
		or tool:FindFirstChild("VisualArmadura")
		or tool:FindFirstChild("VisualMaza")
		or tool:FindFirstChild("Handle")
	if not visual then
		return nil
	end
	local modelo = Instance.new("Model")
	local copia = visual:Clone()
	for _, d in ipairs(copia:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Light") then
			d:Destroy()
		end
	end
	copia.Parent = modelo
	-- Armadura de cuarzo: el Model trae su pivote centrado y sin giro (ModelosEquipo.aplicarArmaduraCuarzo)
	if copia:IsA("Model") and copia.Name == "VisualArmadura" then
		modelo.WorldPivot = copia.WorldPivot
	end

	-- Linterna: un Model sin PrimaryPart hereda el pivote de su primera pieza (un tramo girado del asa,
	-- con su "arriba" en -X), y giroVista la dejaba tumbada de lado. Se usa el Handle como referencia:
	-- su +Y es la vertical del farol. Ademas el cuerpo cuelga de un Motor6D que se balancea al andar;
	-- si la Tool se guardo a mitad del vaiven, se devuelven a la vertical las piezas soldadas al ancla.
	local handle = tool:FindFirstChild("Handle")
	if copia.Name == "VisualLinterna" and handle and handle:IsA("BasePart") then
		local giroHandle = handle.CFrame.Rotation
		local ancla = copia:FindFirstChild("AnclaCuerpo")
		if ancla and ancla:IsA("BasePart") then
			local delta = (CFrame.new(ancla.Position) * giroHandle) * ancla.CFrame:Inverse()
			for _, pieza in ipairs(copia:GetDescendants()) do
				if pieza:IsA("BasePart") then
					local w = pieza:FindFirstChildOfClass("WeldConstraint")
					if pieza == ancla or (w and w.Part0 == ancla) then
						pieza.CFrame = delta * pieza.CFrame
					end
				end
			end
		end
		modelo.WorldPivot = CFrame.new(handle.Position) * giroHandle
	end
	return modelo
end

-- Coloca `modelo` en `vista` con el giro indicado y encuadra la camara para que quepa entero.
function MedievalUI.encuadrarVista(vista: ViewportFrame, modelo: Model, giro: CFrame, margen: number?)
	vista:ClearAllChildren()
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	cam.Parent = vista
	vista.CurrentCamera = cam
	modelo:PivotTo(giro)
	modelo.Parent = vista
	local cf, tam = modelo:GetBoundingBox()
	local radio = tam.Magnitude / 2
	local distancia = radio / math.tan(math.rad(cam.FieldOfView / 2)) * (margen or 1.1)
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, 0, distancia), cf.Position)
end

-- Muestra una Tool en un ViewportFrame (o lo vacia si no tiene parte visual). Devuelve si pinto algo.
function MedievalUI.vistaTool(vista: ViewportFrame, tool: Tool?, margen: number?): boolean
	if not tool then
		vista:ClearAllChildren()
		return false
	end
	local modelo = MedievalUI.modeloDeTool(tool)
	if not modelo then
		vista:ClearAllChildren()
		return false
	end
	MedievalUI.encuadrarVista(vista, modelo, MedievalUI.giroVista(tool.Name), margen)
	return true
end

-- Vista 3D de cualquier objeto del inventario: material apilable (modelo propio) o Tool.
function MedievalUI.vistaObjeto(vista: ViewportFrame, nombre: string, tool: Tool?, margen: number?): boolean
	if MedievalUI.esMaterial(nombre) then
		MedievalUI.encuadrarVista(vista, MedievalUI.modeloMaterial(nombre), CFrame.Angles(math.rad(-15), math.rad(30), 0), margen)
		return true
	end
	return MedievalUI.vistaTool(vista, tool, margen)
end

-- Busca una Tool por nombre en el personaje y en la Backpack del jugador.
-- (Sin literal { Character, Backpack }: con el personaje a nil ipairs se pararia antes de la mochila.)
function MedievalUI.buscarTool(jugador: Player, nombre: string): Tool?
	local character = jugador.Character
	local t = character and character:FindFirstChild(nombre)
	if t and t:IsA("Tool") then
		return t
	end
	local mochila = jugador:FindFirstChildOfClass("Backpack")
	local m = mochila and mochila:FindFirstChild(nombre)
	if m and m:IsA("Tool") then
		return m
	end
	return nil
end

return MedievalUI