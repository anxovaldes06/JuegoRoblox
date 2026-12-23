--!strict
-- TablonClasificacion: dibuja en el tablon de la plaza (MapaMedieval.TablonPlaza.PizarraClasificacion)
-- a los jugadores de mas nivel.
--
-- Fuentes:
--   * OrderedDataStore "ClasificacionNivel_v1" (clave = UserId, valor = Nivel * 100000 + XP): los mejores
--     de siempre, aunque no esten conectados. Se escribe al subir de nivel, cada 2 minutos y al salir.
--   * Jugadores conectados: siempre se mezclan con sus valores en vivo (y se marcan "en linea"), asi que
--     el tablon funciona aunque el DataStore no este disponible (por ejemplo, en Studio sin acceso a APIs).
-- La SurfaceGui se crea aqui (servidor) y se replica a todos los clientes.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local Workspace = game:GetService("Workspace")

local TOP = 8
local MULTIPLICADOR_NIVEL = 100000
local INTERVALO_REFRESCO = 15 -- redibujar
local INTERVALO_LECTURA = 60 -- leer el DataStore
local INTERVALO_GUARDADO = 120 -- guardar a los conectados
local ESPERA_MINIMA_GUARDADO = 30 -- entre dos escrituras del mismo jugador

type Entrada = { userId: number, nivel: number, xp: number, enLinea: boolean }

local almacen: OrderedDataStore? = nil
do
	local ok, resultado = pcall(function()
		return DataStoreService:GetOrderedDataStore("ClasificacionNivel_v1")
	end)
	if ok then
		almacen = resultado
	end
end

local avisoMostrado = false
local function avisarFallo(contexto: string, err: any)
	if not avisoMostrado then
		avisoMostrado = true
		warn("[TablonClasificacion] DataStore no disponible (" .. contexto .. "): " .. tostring(err) .. ". Se muestran solo los jugadores conectados.")
	end
end

--------------------------------------------------------------------------------
-- Datos
--------------------------------------------------------------------------------

local function nivelYXp(player: Player): (number, number)
	local stats = player:FindFirstChild("leaderstats")
	local nivel = stats and stats:FindFirstChild("Nivel")
	local xp = stats and stats:FindFirstChild("XP")
	return (if nivel and nivel:IsA("IntValue") then nivel.Value else 0), (if xp and xp:IsA("IntValue") then xp.Value else 0)
end

local guardados: { [number]: { valor: number, t: number } } = {}

local function guardar(player: Player, forzar: boolean?)
	local ds = almacen
	if not ds then
		return
	end
	local nivel, xp = nivelYXp(player)
	if nivel <= 0 then
		return
	end
	local valor = nivel * MULTIPLICADOR_NIVEL + math.clamp(xp, 0, MULTIPLICADOR_NIVEL - 1)
	local previo = guardados[player.UserId]
	if previo and previo.valor == valor then
		return
	end
	if previo and not forzar and os.clock() - previo.t < ESPERA_MINIMA_GUARDADO then
		return
	end
	guardados[player.UserId] = { valor = valor, t = os.clock() }
	local clave = tostring(player.UserId)
	task.spawn(function()
		local ok, err = pcall(function()
			ds:SetAsync(clave, valor)
		end)
		if not ok then
			avisarFallo("guardar", err)
		end
	end)
end

local historicos: { Entrada } = {}

local function leerHistoricos()
	local ds = almacen
	if not ds then
		return
	end
	local ok, paginas = pcall(function()
		return ds:GetSortedAsync(false, TOP)
	end)
	if not ok or not paginas then
		avisarFallo("leer", paginas)
		return
	end
	local lista: { Entrada } = {}
	for _, e in ipairs((paginas :: DataStorePages):GetCurrentPage()) do
		local id = tonumber(e.key)
		local valor = tonumber(e.value)
		if id and valor then
			table.insert(lista, {
				userId = id,
				nivel = math.floor(valor / MULTIPLICADOR_NIVEL),
				xp = valor % MULTIPLICADOR_NIVEL,
				enLinea = false,
			})
		end
	end
	historicos = lista
end

local nombres: { [number]: string } = {}
local function nombreDe(userId: number): string
	local enLinea = Players:GetPlayerByUserId(userId)
	if enLinea then
		nombres[userId] = enLinea.DisplayName
		return enLinea.DisplayName
	end
	local cache = nombres[userId]
	if cache then
		return cache
	end
	local ok, nombre = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local resultado = if ok and type(nombre) == "string" then nombre else ("Heroe " .. tostring(userId))
	nombres[userId] = resultado
	return resultado
end

local function clasificacion(): { Entrada }
	local porId: { [number]: Entrada } = {}
	for _, e in ipairs(historicos) do
		porId[e.userId] = { userId = e.userId, nivel = e.nivel, xp = e.xp, enLinea = false }
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local nivel, xp = nivelYXp(p)
		if nivel > 0 then
			porId[p.UserId] = { userId = p.UserId, nivel = nivel, xp = xp, enLinea = true }
		end
	end
	local lista: { Entrada } = {}
	for _, e in pairs(porId) do
		table.insert(lista, e)
	end
	table.sort(lista, function(a, b)
		if a.nivel ~= b.nivel then
			return a.nivel > b.nivel
		end
		if a.xp ~= b.xp then
			return a.xp > b.xp
		end
		return a.userId < b.userId
	end)
	while #lista > TOP do
		table.remove(lista)
	end
	return lista
end

--------------------------------------------------------------------------------
-- Interfaz sobre la pizarra
--------------------------------------------------------------------------------

local C_PERGAMINO = Color3.fromRGB(234, 216, 172)
local C_TINTA = Color3.fromRGB(58, 34, 16)
local C_TINTA_SUAVE = Color3.fromRGB(120, 88, 56)
local MEDALLAS = { Color3.fromRGB(232, 184, 56), Color3.fromRGB(190, 196, 206), Color3.fromRGB(196, 120, 64) }

type Fila = { marco: Frame, medalla: Frame, puesto: TextLabel, retrato: ImageLabel, nombre: TextLabel, nivel: TextLabel, enLinea: Frame }
local filas: { Fila } = {}
local textoVacio: TextLabel? = nil
local superficie: SurfaceGui? = nil

local function texto(padre: Instance, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.TextColor3 = C_TINTA
	l.Font = Enum.Font.SourceSansBold
	l.TextScaled = true
	l.TextTruncate = Enum.TextTruncate.AtEnd
	-- Nunca por debajo de 12 px ni por encima de 64: los nombres largos se recortan con puntos
	-- suspensivos en vez de encogerse hasta no poder leerse.
	local tope = Instance.new("UITextSizeConstraint")
	tope.MinTextSize = 12
	tope.MaxTextSize = 64
	tope.Parent = l
	for k, v in pairs(props) do
		(l :: any)[k] = v
	end
	l.Parent = padre
	return l
end

local function redondear(inst: Instance, radio: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radio
	c.Parent = inst
end

local function construirInterfaz(pizarra: BasePart)
	local previa = pizarra:FindFirstChild("ClasificacionGui")
	if previa then
		previa:Destroy()
	end
	table.clear(filas)

	local sg = Instance.new("SurfaceGui")
	sg.Name = "ClasificacionGui"
	sg.Face = Enum.NormalId.Back -- la cara +Z de la pizarra mira al centro de la plaza
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	-- Si EscalarEntorno agrando el tablon, se reduce la densidad para que el contenido ocupe lo mismo
	local tablon = pizarra:FindFirstAncestor("TablonPlaza")
	local escala = if tablon then tablon:GetAttribute("EscaladoEntorno") else nil
	sg.PixelsPerStud = 60 / (if type(escala) == "number" and escala > 0 then escala else 1)
	sg.LightInfluence = 0.35
	sg.MaxDistance = 140
	sg.Parent = pizarra
	superficie = sg

	local pergamino = Instance.new("Frame")
	pergamino.Name = "Pergamino"
	pergamino.AnchorPoint = Vector2.new(0.5, 0.5)
	pergamino.Position = UDim2.fromScale(0.5, 0.5)
	pergamino.Size = UDim2.fromScale(0.95, 0.94)
	pergamino.BackgroundColor3 = C_PERGAMINO
	pergamino.BorderSizePixel = 0
	pergamino.Parent = sg
	redondear(pergamino, UDim.new(0, 10))
	local borde = Instance.new("UIStroke")
	borde.Color = Color3.fromRGB(150, 106, 58)
	borde.Thickness = 4
	borde.Parent = pergamino

	texto(pergamino, {
		Name = "Titulo",
		Text = "HEROES DEL REINO",
		Font = Enum.Font.Fantasy,
		Position = UDim2.fromScale(0.05, 0.02),
		Size = UDim2.fromScale(0.9, 0.13),
	})
	texto(pergamino, {
		Name = "Subtitulo",
		Text = "Los guerreros de mayor nivel",
		Font = Enum.Font.SourceSansItalic,
		TextColor3 = C_TINTA_SUAVE,
		Position = UDim2.fromScale(0.1, 0.15),
		Size = UDim2.fromScale(0.8, 0.065),
	})
	local separador = Instance.new("Frame")
	separador.BackgroundColor3 = Color3.fromRGB(150, 106, 58)
	separador.BorderSizePixel = 0
	separador.Position = UDim2.fromScale(0.06, 0.225)
	separador.Size = UDim2.new(0.88, 0, 0, 3)
	separador.Parent = pergamino

	local alto = 0.085
	for i = 1, TOP do
		local y = 0.245 + (i - 1) * (alto + 0.006)
		local marco = Instance.new("Frame")
		marco.Name = "Fila" .. i
		marco.Position = UDim2.fromScale(0.05, y)
		marco.Size = UDim2.fromScale(0.9, alto)
		marco.BackgroundColor3 = Color3.fromRGB(214, 192, 144)
		marco.BackgroundTransparency = if i % 2 == 0 then 0.4 else 0.75
		marco.BorderSizePixel = 0
		marco.Parent = pergamino
		redondear(marco, UDim.new(0, 6))

		local medalla = Instance.new("Frame")
		medalla.Name = "Medalla"
		medalla.AnchorPoint = Vector2.new(0, 0.5)
		medalla.Position = UDim2.new(0.01, 0, 0.5, 0)
		medalla.Size = UDim2.fromScale(0.06, 0.9)
		medalla.BackgroundColor3 = MEDALLAS[i] or Color3.fromRGB(176, 150, 110)
		medalla.BorderSizePixel = 0
		medalla.Parent = marco
		local aspecto = Instance.new("UIAspectRatioConstraint")
		aspecto.Parent = medalla
		redondear(medalla, UDim.new(1, 0))
		local puesto = texto(medalla, { Name = "Puesto", Text = tostring(i), Size = UDim2.fromScale(1, 1), TextColor3 = Color3.fromRGB(40, 24, 10) })

		local retrato = Instance.new("ImageLabel")
		retrato.Name = "Retrato"
		retrato.AnchorPoint = Vector2.new(0, 0.5)
		retrato.Position = UDim2.new(0.09, 0, 0.5, 0)
		retrato.Size = UDim2.fromScale(0.07, 0.95)
		retrato.BackgroundColor3 = Color3.fromRGB(196, 172, 128)
		retrato.BorderSizePixel = 0
		retrato.Parent = marco
		local aspecto2 = Instance.new("UIAspectRatioConstraint")
		aspecto2.Parent = retrato
		redondear(retrato, UDim.new(1, 0))

		local nombre = texto(marco, {
			Name = "Nombre",
			Position = UDim2.fromScale(0.18, 0.08),
			Size = UDim2.fromScale(0.52, 0.84),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		local enLinea = Instance.new("Frame")
		enLinea.Name = "EnLinea"
		enLinea.AnchorPoint = Vector2.new(0, 0.5)
		enLinea.Position = UDim2.new(0.72, 0, 0.5, 0)
		enLinea.Size = UDim2.fromScale(0.025, 0.4)
		enLinea.BackgroundColor3 = Color3.fromRGB(70, 170, 70)
		enLinea.BorderSizePixel = 0
		enLinea.Parent = marco
		local aspecto3 = Instance.new("UIAspectRatioConstraint")
		aspecto3.Parent = enLinea
		redondear(enLinea, UDim.new(1, 0))
		local nivel = texto(marco, {
			Name = "Nivel",
			Position = UDim2.fromScale(0.76, 0.08),
			Size = UDim2.fromScale(0.23, 0.84),
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = Color3.fromRGB(120, 40, 20),
		})
		table.insert(filas, { marco = marco, medalla = medalla, puesto = puesto, retrato = retrato, nombre = nombre, nivel = nivel, enLinea = enLinea })
	end

	textoVacio = texto(pergamino, {
		Name = "SinHeroes",
		Text = "Aún no hay héroes... ¡sé el primero!",
		Font = Enum.Font.SourceSansItalic,
		TextColor3 = C_TINTA_SUAVE,
		Position = UDim2.fromScale(0.1, 0.5),
		Size = UDim2.fromScale(0.8, 0.08),
		Visible = false,
	})
	texto(pergamino, {
		Name = "Pie",
		Text = "Punto verde: en linea  -  Se actualiza cada minuto",
		Font = Enum.Font.SourceSans,
		TextColor3 = C_TINTA_SUAVE,
		Position = UDim2.fromScale(0.1, 0.93),
		Size = UDim2.fromScale(0.8, 0.05),
	})
end

local function redibujar()
	local sg = superficie
	if not sg or not sg.Parent then
		return
	end
	local lista = clasificacion()
	for i, fila in ipairs(filas) do
		local e = lista[i]
		fila.marco.Visible = e ~= nil
		if e then
			fila.nombre.Text = nombreDe(e.userId)
			fila.nivel.Text = string.format("Nv. %d", e.nivel)
			fila.retrato.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48", e.userId)
			fila.enLinea.Visible = e.enLinea
		end
	end
	local vacio = textoVacio
	if vacio then
		vacio.Visible = #lista == 0
	end
end

--------------------------------------------------------------------------------
-- Enlace con el mapa (puede reconstruirse) y con los jugadores
--------------------------------------------------------------------------------

local function buscarPizarra(): BasePart?
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	local tablon = mapa and mapa:FindFirstChild("TablonPlaza")
	local pizarra = tablon and tablon:FindFirstChild("PizarraClasificacion")
	if pizarra and pizarra:IsA("BasePart") then
		return pizarra
	end
	return nil
end

local function asegurarInterfaz()
	local sg = superficie
	if sg and sg.Parent then
		return
	end
	local pizarra = buscarPizarra()
	if pizarra then
		construirInterfaz(pizarra)
		redibujar()
	end
end

local function alEntrar(player: Player)
	task.spawn(function()
		local stats = player:WaitForChild("leaderstats", 20)
		local nivel = stats and stats:WaitForChild("Nivel", 10)
		if nivel and nivel:IsA("IntValue") then
			nivel.Changed:Connect(function()
				guardar(player, true)
				redibujar()
			end)
		end
		redibujar()
	end)
end

Players.PlayerAdded:Connect(alEntrar)
for _, p in ipairs(Players:GetPlayers()) do
	alEntrar(p)
end
Players.PlayerRemoving:Connect(function(player)
	guardar(player, true)
	task.defer(redibujar)
end)

game:BindToClose(function()
	for _, p in ipairs(Players:GetPlayers()) do
		guardar(p, true)
	end
	task.wait(2)
end)

task.spawn(function()
	local ultimaLectura = -math.huge
	local ultimoGuardado = os.clock()
	while true do
		asegurarInterfaz()
		local ahora = os.clock()
		if ahora - ultimaLectura >= INTERVALO_LECTURA then
			ultimaLectura = ahora
			leerHistoricos()
		end
		if ahora - ultimoGuardado >= INTERVALO_GUARDADO then
			ultimoGuardado = ahora
			for _, p in ipairs(Players:GetPlayers()) do
				guardar(p, false)
			end
		end
		redibujar()
		task.wait(INTERVALO_REFRESCO)
	end
end)
