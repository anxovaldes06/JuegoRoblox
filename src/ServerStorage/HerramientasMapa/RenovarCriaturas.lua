--!strict
--[[
RenovarCriaturas (2026-11-28): sustituye EN SU SITIO los Lobos, Goblins, Aranas y nodos de Tela ya
colocados por los modelos nuevos de HerramientasMapa.ModelosCriaturas y anade las estacas y taparrabos
del campamento goblin, sin reconstruir el mapa (ejecutar en modo Edit).

USO: pega este archivo en la Command Bar y pulsa Enter, o ejecuta:
  loadstring(game.ServerStorage.HerramientasMapa.RenovarCriaturas.Source)()
Se puede deshacer con Ctrl+Z.

  * Enemigos: cualquier Model "Lobo", "Goblin", "Bandido", "Arana", "TrolCaverna", "GuardianAmatista" o "EspirituAmatista"
    (2026-12-23) con Humanoid dentro de Workspace.MapaMedieval y Workspace.EnemigosMision. El nuevo se apoya en el Terrain bajo su HumanoidRootPart, con el mismo
    giro (respeta el atributo GiroFrontal de los modelos viejos) y en la misma carpeta.
  * Nodos de Tela: los Model "NodoTela_N" de MapaMedieval.ZonaTela.NodosTela (mismo nombre, sitio y giro).
    Los arboles con tela (ArbolConTela_N) no se tocan.
  * Campamento goblin: (re)crea MapaMedieval.ZonaGoblins.EstacasYTaparrabos (tendedero de taparrabos,
    estacas defensivas, estacas trofeo y pila de estacas), comprobando que cada elemento no choque con
    nada; los que no caben se saltan.
  * Guardias del Duende Rey (2026-12-23): los 5 duendes de Workspace["Mushroom Forest"].DuendesEsporas, en su mismo sitio y
    con su nombre (ModeloDuendeEspora.estatico; en Play MisionMineroService los cambia por los vivos).
  * Lo ya renovado (atributo ModeloVersion al dia) se salta: ejecutarlo dos veces no duplica nada.
  * Si reconstruyes el mapa, el constructor ya usa estos modelos (no hace falta volver a ejecutarlo).
Se carga ModelosCriaturas con loadstring (y no con require) para usar siempre la version actual del modulo.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")

local herramientas = ServerStorage:FindFirstChild("HerramientasMapa")
local modulo = herramientas and herramientas:FindFirstChild("ModelosCriaturas")
if not modulo or not modulo:IsA("ModuleScript") then
	error("[RenovarCriaturas] Falta ServerStorage.HerramientasMapa.ModelosCriaturas")
end
local cargar, err = loadstring(modulo.Source, "=ModelosCriaturas")
if not cargar then
	error("[RenovarCriaturas] error de compilacion en ModelosCriaturas: " .. tostring(err))
end
local ModelosCriaturas = (cargar :: any)()

local mapa = workspace:FindFirstChild("MapaMedieval")
if not mapa then
	error("[RenovarCriaturas] No existe Workspace.MapaMedieval (construye antes el mapa)")
end

local VERSION = ModelosCriaturas.VERSION

-- Suelo (Terrain) bajo un punto; si no hay, la base del HumanoidRootPart
local function suelo(pos: Vector3, respaldo: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local r = workspace:Raycast(pos + Vector3.new(0, 30, 0), Vector3.new(0, -80, 0), params)
	return if r then r.Position.Y else respaldo
end

-- CFrame del suelo con el giro "visual" del modelo (su -Z = la cara)
local function cfSueloDe(modelo: Model): CFrame?
	local raiz = modelo.PrimaryPart or modelo:FindFirstChild("HumanoidRootPart")
	if not raiz or not raiz:IsA("BasePart") then
		return nil
	end
	local giro = modelo:GetAttribute("GiroFrontal")
	local cf = raiz.CFrame * CFrame.Angles(0, if type(giro) == "number" then math.rad(giro) else 0, 0)
	local mirar = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	if mirar.Magnitude < 1e-3 then
		mirar = Vector3.new(0, 0, -1)
	end
	local y = suelo(raiz.Position, raiz.Position.Y - raiz.Size.Y / 2)
	local p = Vector3.new(raiz.Position.X, y, raiz.Position.Z)
	return CFrame.lookAt(p, p + mirar.Unit)
end

-- Otro modulo de HerramientasMapa en su version actual (el clon no usa la cache de require)
local function cargarModulo(nombre: string): any
	local m = (herramientas :: Instance):FindFirstChild(nombre)
	assert(m and m:IsA("ModuleScript"), "falta HerramientasMapa." .. nombre)
	return (require :: any)(m:Clone())
end

local CONSTRUCTORES: { [string]: (padre: Instance, cf: CFrame, semilla: number?) -> Model } = {
	Lobo = ModelosCriaturas.lobo,
	Goblin = ModelosCriaturas.goblin,
	Bandido = ModelosCriaturas.bandido,
	Arana = ModelosCriaturas.arana,
	TrolCaverna = ModelosCriaturas.trol,
	GuardianAmatista = ModelosCriaturas.guardian,
	EspirituAmatista = function(padre: Instance, cf: CFrame, _semilla: number?): Model
		local m = (cargarModulo("ModeloEspirituAmatista").crear(padre, nil, cf))
		return m
	end,
}

local CollectionService = game:GetService("CollectionService")

-- El modelo nuevo conserva los atributos (p. ej. MultiplicadorDano de EnemigosMision) y etiquetas del
-- viejo, salvo los que describen su rig o su estado en Play (el modelo nuevo tiene otra geometria).
local NO_HEREDAR: { [string]: boolean } = {
	RigProcedural = true,
	AlturaCaderaIA = true,
	GiroFrontal = true,
	PrototipoId = true,
	IAControlada = true,
	EstadoIA = true,
	AtaqueSeq = true,
	Muerto = true,
	Rodando = true,
	AturdidoHasta = true,
	UltimoAtacante = true,
	ModeloVersion = true,
}
local function heredar(viejo: Model, nuevo: Model)
	for clave, valor in pairs(viejo:GetAttributes()) do
		if not NO_HEREDAR[clave] and nuevo:GetAttribute(clave) == nil then
			nuevo:SetAttribute(clave, valor)
		end
	end
	for _, etiqueta in ipairs(CollectionService:GetTags(viejo)) do
		CollectionService:AddTag(nuevo, etiqueta)
	end
end

local grabacion = ChangeHistoryService:TryBeginRecording("RenovarCriaturas")
local cuenta: { [string]: number } = { Lobo = 0, Goblin = 0, Bandido = 0, Arana = 0, TrolCaverna = 0, GuardianAmatista = 0, EspirituAmatista = 0, NodoTela = 0, Duende = 0, saltados = 0 }

local ok, resultado = pcall(function()
	-- 1) Enemigos
	local raices: { Instance } = { mapa }
	local mision = workspace:FindFirstChild("EnemigosMision")
	if mision then
		table.insert(raices, mision)
	end
	local viejos: { Model } = {}
	for _, raiz in ipairs(raices) do
		for _, d in ipairs(raiz:GetDescendants()) do
			if d:IsA("Model") and CONSTRUCTORES[d.Name] and d:FindFirstChildOfClass("Humanoid") then
				table.insert(viejos, d)
			end
		end
	end
	for i, viejo in ipairs(viejos) do
		if viejo:GetAttribute("ModeloVersion") == (ModelosCriaturas.VERSIONES[viejo.Name] or VERSION) then
			cuenta.saltados += 1
			continue
		end
		local cf = cfSueloDe(viejo)
		local padre = viejo.Parent
		if cf and padre then
			local nuevo = CONSTRUCTORES[viejo.Name](padre, cf, i * 7919)
			nuevo.Name = viejo.Name
			heredar(viejo, nuevo)
			viejo:Destroy()
			cuenta[nuevo.Name] += 1
		end
	end

	-- 2) Nodos de Tela
	local zonaTela = mapa:FindFirstChild("ZonaTela")
	local nodos = zonaTela and zonaTela:FindFirstChild("NodosTela")
	if nodos then
		for i, viejo in ipairs(nodos:GetChildren()) do
			if viejo:IsA("Model") and string.find(viejo.Name, "NodoTela", 1, true) then
				if viejo:GetAttribute("ModeloVersion") == VERSION then
					cuenta.saltados += 1
					continue
				end
				local pivote = viejo.PrimaryPart and viejo.PrimaryPart.CFrame or viejo:GetPivot()
				local mirar = Vector3.new(pivote.LookVector.X, 0, pivote.LookVector.Z)
				if mirar.Magnitude < 1e-3 then
					mirar = Vector3.new(0, 0, -1)
				end
				local pos = pivote.Position
				local y = suelo(pos, 0)
				local base = Vector3.new(pos.X, y, pos.Z)
				local nombre = viejo.Name
				viejo:Destroy()
				ModelosCriaturas.nodoTela(nodos, nombre, CFrame.lookAt(base, base + mirar.Unit), nil, i * 104729)
				cuenta.NodoTela += 1
			end
		end
	end

	-- 3) Estacas y taparrabos del campamento goblin (centro = el caldero de la hoguera)
	local zonaGoblins = mapa:FindFirstChild("ZonaGoblins")
	local colocados = 0
	if zonaGoblins then
		local caldero = zonaGoblins:FindFirstChild("Caldero", true)
		local centro = if caldero and caldero:IsA("BasePart") then caldero.Position else Vector3.new(-525, 0, 525)
		local centroSuelo = Vector3.new(centro.X, suelo(centro, 0), centro.Z)
		local anguloPuerta = math.atan2(-centro.Z, -centro.X) -- la puerta mira al centro del mapa
		local _, n = ModelosCriaturas.decorarCampamentoGoblin(zonaGoblins, centroSuelo, anguloPuerta, 20261128)
		colocados = n
	end

	-- 4) Guardias del Duende Rey
	local bosque = workspace:FindFirstChild("Mushroom Forest")
	local guardias = bosque and bosque:FindFirstChild("DuendesEsporas")
	if guardias then
		local Duendes = cargarModulo("ModeloDuendeEspora")
		for id, nombre in ipairs(Duendes.PLANTILLAS) do
			local viejo = guardias:FindFirstChild(nombre)
			if not viejo or not viejo:IsA("Model") then
				continue
			elseif viejo:GetAttribute("ModeloVersion") == ModelosCriaturas.VERSIONES.DuendeEspora then
				cuenta.saltados += 1
				continue
			end
			local nuevo = Duendes.estatico(guardias, id, viejo:GetPivot())
			heredar(viejo, nuevo)
			viejo:Destroy()
			cuenta.Duende += 1
		end
		local rey = guardias:FindFirstChild("DuendeRey")
		if rey and rey:IsA("Model") and rey:GetAttribute("ModeloVersion") ~= ModelosCriaturas.VERSIONES.DuendeRey then
			local nuevo = Duendes.rey(guardias, rey:GetPivot())
			heredar(rey, nuevo)
			rey:Destroy()
			cuenta.Duende += 1
		end
	end
	return colocados
end)

if grabacion then
	ChangeHistoryService:FinishRecording(grabacion, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
end
if not ok then
	error("[RenovarCriaturas] " .. tostring(resultado))
end
print(string.format(
	"[RenovarCriaturas] %d lobos, %d goblins, %d bandidos, %d aranas, %d troles, %d guardianes, %d espiritus, %d duendes de esporas y %d nodos de tela renovados (%d ya estaban); %d elementos de estacas/taparrabos en el campamento goblin",
	cuenta.Lobo,
	cuenta.Goblin,
	cuenta.Bandido,
	cuenta.Arana,
	cuenta.TrolCaverna,
	cuenta.GuardianAmatista,
	cuenta.EspirituAmatista,
	cuenta.Duende,
	cuenta.NodoTela,
	cuenta.saltados,
	resultado :: number
))
