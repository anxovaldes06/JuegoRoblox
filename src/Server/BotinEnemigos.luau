--!strict
-- BotinEnemigos (ModuleScript en ServerScriptService, 2026-12-05): BOTIN ESPECIAL de los enemigos de las Minas de
-- Amatista. SistemaCombate llama a BotinEnemigos.alDerrotar(player, modelo, tipo) cuando un enemigo muere, con
-- el jugador que le dio el ultimo golpe (la XP y el Oro van aparte).
--
--   * Guardian de Amatista -> 10 %: NUCLEO DE AMATISTA (objeto especial de MISION). Es un material apilable del
--     inventario (Perfil.NucleoAmatista, se guarda con el Perfil): se puede tener mas de uno.
--   * Espiritu Amatista    -> 10 %: INVOCADOR AMATISTA RELUCIENTE (Tool unica, invoca al Slime Amatista). Lo
--     entrega SistemaMascotas (ServerStorage.EventosMascotas.EntregarMascotaBotin). Si ya lo tiene, se avisa.
--
-- Al soltarse, el objeto cae girando desde el enemigo hasta el suelo con un destello (solo decorativo: ya esta
-- en el inventario). Probabilidad forzable en pruebas con el atributo ProbabilidadBotin (0..1) de este modulo.
--
-- (2026-12-09) ESQUELETOS VIKINGOS del Cementerio (15 % INDEPENDIENTE por objeto, para quien dio el ultimo golpe):
--   * Esqueleto Guerrero -> CASCO VIKINGO (Tool de armadura TipoArmadura = "Casco", ranura A1, Defensa 6; lo viste
--                           SistemaPicapedrero) y HACHA VIKINGA (arma principal TipoArma = "Hacha": H1 o mochila).
--   * Esqueleto Arquero  -> ARCO ESQUELETO (arma principal TipoArma = "Arco", se sujeta con la mano izquierda;
--                           dispara flechas reales del servidor, remote DispararArco de SistemaCombate).
--   Son OBJETOS UNICOS (ObjetosUnicos, marcas Perfil.TieneCascoVikingo / TieneHachaVikinga / TieneArcoEsqueleto;
--   -1 = guardado en el almacen de Paco): no se duplican si ya los tiene, se reentregan al reaparecer y se pueden
--   guardar en el almacen (plantillas registradas). Las Tools se crean en memoria aqui (las armas llevan una copia
--   del LocalScript ControlArma de ServerStorage.Espada).
--   Este modulo tambien suelda el Arco a la mano izquierda al equiparlo (ModelosEquipo.agarrarArco).
--   API de servidor (pruebas / entregas): ServerStorage.EventosBotin.EntregarObjetoUnico (BindableFunction)
--     :Invoke(player: Player, id: "CascoVikingo" | "HachaVikinga" | "ArcoEsqueleto") -> (ok: boolean, motivo: string)
--
-- (2026-12-23) RECOMPENSAS DE LA PARCA (las entrega JefeCementerio con entregarUnico a cada participante; no hay tirada):
--   GuadanaEspectral (arma principal TipoArma = "Guadana") y VestidoParca (TipoArmadura = "Coraza", ranura A2).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ModelosAmatista = require(ReplicatedStorage:WaitForChild("ModelosAmatista"))
local Mascotas = require(ReplicatedStorage:WaitForChild("Mascotas"))
local ModelosEquipo = require(ReplicatedStorage:WaitForChild("ModelosEquipo"))
local ObjetosUnicos = require(ServerScriptService:WaitForChild("ObjetosUnicos"))

local BotinEnemigos = {}

BotinEnemigos.PROBABILIDAD = 0.10
-- (2026-12-23) Mientras el Mago Alfredo te pide el Nucleo (MisionJineteMago = 2) sale mas y el sexto Guardian lo suelta
-- seguro: con un 10% a secas uno de cada cinco jugadores seguia sin el tras quince Guardianes.
BotinEnemigos.PROBABILIDAD_NUCLEO_MISION = 0.30
BotinEnemigos.GUARDIANES_ASEGURADO = 6
BotinEnemigos.PROBABILIDAD_VIKINGA = 0.15 -- por objeto, independiente
BotinEnemigos.DEFENSA_CASCO_VIKINGO = 6 -- (Casco de Cuarzo 3, Casco de Hierro 5)
BotinEnemigos.NUCLEO = "NucleoAmatista" -- IntValue del Perfil
BotinEnemigos.INVOCADOR = "AmatistaReluciente" -- Tool (Mascotas)

export type Botin = {
	tipoEnemigo: string,
	clase: "material" | "mascota" | "unico",
	id: string,
	nombre: string,
}

-- Tabla de botin por tipo de enemigo (ConfigEnemigos.tipoDeModelo)
BotinEnemigos.TABLA = {
	GuardianAmatista = { tipoEnemigo = "GuardianAmatista", clase = "material", id = "NucleoAmatista", nombre = "Núcleo de Amatista" },
	EspirituAmatista = { tipoEnemigo = "EspirituAmatista", clase = "mascota", id = "AmatistaReluciente", nombre = "Amatista Reluciente" },
} :: { [string]: Botin }

-- (2026-12-09) Objetos unicos que suelta cada esqueleto vikingo (cada uno con su propia tirada)
BotinEnemigos.UNICOS_POR_ENEMIGO = {
	EsqueletoGuerrero = { "CascoVikingo", "HachaVikinga" },
	EsqueletoArquero = { "ArcoEsqueleto" },
} :: { [string]: { string } }

-- Probabilidad de un botin: la forzada con el atributo ProbabilidadBotin (pruebas) o la base del objeto
local function probabilidad(base: number?): number
	local forzada = script:GetAttribute("ProbabilidadBotin")
	if type(forzada) == "number" then
		return math.clamp(forzada, 0, 1)
	end
	return base or BotinEnemigos.PROBABILIDAD
end

local function aviso(player: Player, texto: string)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local r = remotes and remotes:FindFirstChild("Aviso")
	if r and r:IsA("RemoteEvent") then
		r:FireClient(player, texto)
	end
end

local function raizDe(modelo: Model): BasePart?
	local hrp = modelo:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	return modelo.PrimaryPart or modelo:FindFirstChildWhichIsA("BasePart")
end

-- Objeto que cae girando desde `origen` hasta el suelo, brilla un momento y desaparece (solo visual).
local function caer(modelo: Model, origen: Vector3, colorA: Color3?, colorB: Color3?)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Workspace.Terrain }
	local golpe = Workspace:Raycast(origen + Vector3.new(0, 2, 0), Vector3.new(0, -60, 0), params)
	local _, tam = modelo:GetBoundingBox()
	local ySuelo = (if golpe then golpe.Position.Y else origen.Y - 3) + tam.Y / 2
	local suelo = CFrame.new(origen.X, ySuelo, origen.Z)
	local inicio = CFrame.new(origen + Vector3.new(0, 1.5, 0))
	modelo:PivotTo(inicio)
	modelo.Name = "BotinCayendo"
	-- destello que acompana al objeto
	local brillo = Instance.new("Part")
	brillo.Name = "DestelloBotin"
	brillo.Anchored, brillo.CanCollide, brillo.CanQuery, brillo.CanTouch = true, false, false, false
	brillo.Transparency = 1
	brillo.Size = Vector3.new(0.2, 0.2, 0.2)
	brillo.CFrame = inicio
	brillo.Parent = modelo
	local e = Instance.new("ParticleEmitter")
	e.Rate = 26
	e.Lifetime = NumberRange.new(0.5, 0.9)
	e.Speed = NumberRange.new(2, 5)
	e.SpreadAngle = Vector2.new(180, 180)
	e.LightEmission = 1
	e.Color = ColorSequence.new(colorA or ModelosAmatista.COLORES.Lila, colorB or ModelosAmatista.COLORES.Brillo)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
	e.Parent = brillo
	local luz = Instance.new("PointLight")
	luz.Color = colorB or ModelosAmatista.COLORES.Brillo
	luz.Brightness = 2
	luz.Range = 12
	luz.Parent = brillo
	modelo.Parent = Workspace
	local t0 = os.clock()
	task.spawn(function()
		while modelo.Parent and os.clock() - t0 < 0.7 do
			local t = (os.clock() - t0) / 0.7
			local cf = inicio:Lerp(suelo, t * t) * CFrame.Angles(0, t * 9, 0)
			modelo:PivotTo(cf)
			RunService.Heartbeat:Wait()
		end
		local t1 = os.clock()
		while modelo.Parent and os.clock() - t1 < 2.8 do
			-- flota un poco sobre el suelo girando despacio
			local u = os.clock() - t1
			modelo:PivotTo(suelo * CFrame.new(0, 0.3 + 0.2 * math.sin(u * 4), 0) * CFrame.Angles(0, u * 2, 0))
			RunService.Heartbeat:Wait()
		end
		modelo:Destroy()
	end)
end

local function sumarNucleo(player: Player): number?
	local perfil = player:FindFirstChild("Perfil")
	if not perfil then
		return nil
	end
	local v = perfil:FindFirstChild(BotinEnemigos.NUCLEO)
	if not v or not v:IsA("IntValue") then
		local nuevo = Instance.new("IntValue")
		nuevo.Name = BotinEnemigos.NUCLEO
		nuevo.Value = 0
		nuevo.Parent = perfil
		v = nuevo
	end
	local valor = v :: IntValue
	valor.Value += 1
	return valor.Value
end

local function entregarInvocador(player: Player): (boolean, boolean)
	local eventos = ServerStorage:FindFirstChild("EventosMascotas")
	local f = eventos and eventos:FindFirstChild("EntregarMascotaBotin")
	if not f or not f:IsA("BindableFunction") then
		warn("[BotinEnemigos] Falta ServerStorage.EventosMascotas.EntregarMascotaBotin (SistemaMascotas)")
		return false, false
	end
	local ok, entregado, yaLoTenia = pcall(function()
		return (f :: BindableFunction):Invoke(player, BotinEnemigos.INVOCADOR)
	end)
	if not ok then
		warn("[BotinEnemigos] entrega del invocador: " .. tostring(entregado))
		return false, false
	end
	return entregado == true, yaLoTenia == true
end

--------------------------------------------------------------------------------
-- (2026-12-09) Botin de los esqueletos vikingos: plantillas (en memoria), entrega y reentrega
--------------------------------------------------------------------------------

local plantillaEspada = ServerStorage:FindFirstChild("Espada")
local controlArma = plantillaEspada and plantillaEspada:FindFirstChild("ControlArma")
if not controlArma then
	warn("[BotinEnemigos] ServerStorage.Espada no tiene ControlArma: el Hacha Vikinga y el Arco Esqueleto no podran atacar")
end

local PLANTILLAS: { [string]: Tool } = {}
do
	local casco = Instance.new("Tool")
	casco.Name = "CascoVikingo"
	casco.ToolTip = "Casco Vikingo"
	ModelosEquipo.aplicarCascoVikingo(casco) -- VisualArmadura, RequiresHandle = false, TipoArmadura = "Casco"
	casco:SetAttribute("TipoArmadura", "Casco")
	casco:SetAttribute("Defensa", BotinEnemigos.DEFENSA_CASCO_VIKINGO)
	casco:SetAttribute("Material", "Vikingo")
	PLANTILLAS.CascoVikingo = casco

	local hacha = Instance.new("Tool")
	hacha.Name = "HachaVikinga"
	ModelosEquipo.aplicarHachaVikinga(hacha) -- Handle, VisualHacha, TipoArma = "Hacha"
	hacha:SetAttribute("Ranura", 1)
	PLANTILLAS.HachaVikinga = hacha

	local arco = Instance.new("Tool")
	arco.Name = "ArcoEsqueleto"
	ModelosEquipo.aplicarArcoEsqueleto(arco) -- sin Handle, VisualArco, TipoArma = "Arco", ManoArco = "Derecha"
	arco:SetAttribute("Ranura", 1)
	PLANTILLAS.ArcoEsqueleto = arco

	local recompensas = require(ReplicatedStorage:WaitForChild("DatosPrimerJefe")).RECOMPENSAS
	local guadana = Instance.new("Tool")
	guadana.Name = "GuadanaEspectral"
	ModelosEquipo.aplicarGuadanaEspectral(guadana)
	guadana:SetAttribute("Ranura", 1)
	PLANTILLAS.GuadanaEspectral = guadana

	local vestido = Instance.new("Tool")
	vestido.Name = "VestidoParca"
	ModelosEquipo.aplicarVestidoParca(vestido)
	vestido:SetAttribute("Defensa", recompensas.vestido.defensa)
	vestido:SetAttribute("Material", recompensas.vestido.estilo)
	PLANTILLAS.VestidoParca = vestido

	for _, t in ipairs({ hacha, arco, guadana }) do
		if controlArma then
			controlArma:Clone().Parent = t
		end
	end
	for _, t in pairs(PLANTILLAS) do
		t.CanBeDropped = false
		ObjetosUnicos.registrarPlantilla(t) -- almacen de Paco
	end
end
BotinEnemigos.PLANTILLAS = PLANTILLAS

local NOMBRES_UNICOS: { [string]: string } = {
	CascoVikingo = "Casco Vikingo",
	HachaVikinga = "Hacha Vikinga",
	ArcoEsqueleto = "Arco Esqueleto",
	GuadanaEspectral = "Guadaña Espectral",
	VestidoParca = "Vestido de la Parca",
}
local DONDE_VA: { [string]: string } = {
	CascoVikingo = "Ya está en tu ranura de Casco (o en la mochila) [B]",
	HachaVikinga = "Arma principal: ponla en el hueco 1 desde la mochila [B]",
	ArcoEsqueleto = "Arma principal: ponlo en el hueco 1 desde la mochila [B]",
	GuadanaEspectral = "Arma principal: ponla en el hueco 1 desde la mochila [B]. Lanza espectral con [G]",
	VestidoParca = "Ponlo en la ranura de Coraza desde la mochila [B]",
}
local VISUAL_DE: { [string]: string } = {
	CascoVikingo = "VisualArmadura",
	HachaVikinga = "VisualHacha",
	ArcoEsqueleto = "VisualArco",
	GuadanaEspectral = "VisualGuadana",
	VestidoParca = "VisualArmadura",
}

-- Copia decorativa (anclada, sin colision, sin efectos) del modelo de una plantilla, para verla caer
local function visualSuelto(id: string): Model?
	local plantilla = PLANTILLAS[id]
	local visual = plantilla and plantilla:FindFirstChild(VISUAL_DE[id] or "")
	if not visual or not visual:IsA("Model") then
		return nil
	end
	local copia = visual:Clone() :: Model
	for _, d in ipairs(copia:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		elseif d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("Light") or d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("BaseScript") then
			d:Destroy()
		end
	end
	return copia
end

-- Entrega el objeto unico `id` a `player` (marca del Perfil a 1 y Tool en la mochila). No duplica: si ya lo tiene
-- (en la mochila, puesto o guardado en el almacen de Paco) no hace nada. Devuelve (entregado, motivo).
local function entregarUnico(player: Player, id: string): (boolean, string)
	local plantilla = PLANTILLAS[id]
	if not plantilla then
		return false, "objeto desconocido"
	end
	if not player.Parent or player:GetAttribute("DatosCargados") ~= true then
		return false, "datos del jugador sin cargar"
	end
	if ObjetosUnicos.sincronizar(player, id) then
		return false, if ObjetosUnicos.enAlmacen(player, id) then "ya lo tiene (guardado en el almacén de Paco)" else "ya lo tiene"
	end
	local marca = ObjetosUnicos.marcaDe(player, id)
	if not marca then
		return false, "sin Perfil"
	end
	marca.Value = 1
	local tool = ObjetosUnicos.entregar(player, plantilla)
	if not tool then
		marca.Value = 0
		return false, "no se pudo entregar (sin Backpack o entrega en curso)"
	end
	return true, "entregado"
end
BotinEnemigos.entregarUnico = entregarUnico

-- Botin de un esqueleto: tirada ya superada. Avisa, deja caer el objeto y lo entrega.
local function soltarUnico(player: Player, modelo: Model, tipo: string, id: string): Botin?
	local nombre = NOMBRES_UNICOS[id] or id
	local enemigo = if tipo == "EsqueletoArquero" then "El Esqueleto Arquero" else "El Esqueleto Guerrero"
	local entregado, motivo = entregarUnico(player, id)
	if not entregado then
		if string.sub(motivo, 1, 9) == "ya lo tie" then
			aviso(player, string.format("%s dejó otro %s, pero ya tienes el tuyo", enemigo, nombre))
		end
		return nil
	end
	local raiz = raizDe(modelo)
	local origen = if raiz then raiz.Position else modelo:GetPivot().Position
	local visual = visualSuelto(id)
	if visual then
		caer(visual, origen, Color3.fromRGB(255, 226, 150), Color3.fromRGB(230, 216, 180))
	end
	aviso(player, string.format("¡%s ha soltado: %s! %s", enemigo, nombre, DONDE_VA[id] or "Mochila [B]"))
	return { tipoEnemigo = tipo, clase = "unico", id = id, nombre = nombre }
end

-- Reentrega al reaparecer (solo lo que la marca dice que tiene; nunca lo guardado en el almacen)
local function reponer(player: Player)
	if player:GetAttribute("DatosCargados") ~= true then
		return
	end
	for id, plantilla in pairs(PLANTILLAS) do
		local marca = ObjetosUnicos.marcaDe(player, id)
		if marca and marca.Value >= 1 then
			ObjetosUnicos.entregar(player, plantilla)
		end
		ObjetosUnicos.quitarDuplicados(player, id)
	end
end

-- Arco: al equiparlo se suelda a la mano derecha (2026-12-10; lo replica el servidor para todos los clientes)
local function vigilarArco(character: Model)
	local function revisar(hijo: Instance)
		if hijo:IsA("Tool") and hijo:GetAttribute("TipoArma") == "Arco" then
			task.defer(function()
				if hijo.Parent == character then
					ModelosEquipo.agarrarArco(hijo, character)
				end
			end)
		end
	end
	character.ChildAdded:Connect(revisar)
	for _, hijo in ipairs(character:GetChildren()) do
		revisar(hijo)
	end
end

local function alEntrar(player: Player)
	for _ = 1, 100 do
		if player:GetAttribute("DatosCargados") == true or not player.Parent then
			break
		end
		task.wait(0.1)
	end
	local function alAparecer(character: Model)
		vigilarArco(character)
		-- Durante la gracia de reaparicion la Backpack puede sustituirse: se repone cada 0.5 s
		local fin = os.clock() + ObjetosUnicos.GRACIA_REAPARICION
		while os.clock() < fin do
			if player.Character ~= character or not character.Parent or not player.Parent then
				return
			end
			pcall(reponer, player)
			task.wait(0.5)
		end
	end
	player.CharacterAdded:Connect(function(character)
		task.spawn(alAparecer, character)
	end)
	player.CharacterAppearanceLoaded:Connect(function()
		task.defer(reponer, player)
	end)
	player.ChildAdded:Connect(function(hijo)
		if hijo:IsA("Backpack") then
			task.defer(reponer, player)
		end
	end)
	if player.Character then
		task.spawn(alAparecer, player.Character)
	end
end
Players.PlayerAdded:Connect(alEntrar)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(alEntrar, p)
end

-- API de servidor: ServerStorage.EventosBotin.EntregarObjetoUnico(player, id) -> (ok, motivo)
do
	local carpeta = ServerStorage:FindFirstChild("EventosBotin")
	if not carpeta then
		local f = Instance.new("Folder")
		f.Name = "EventosBotin"
		f.Parent = ServerStorage
		carpeta = f
	end
	local existente = (carpeta :: Instance):FindFirstChild("EntregarObjetoUnico")
	local funcion: BindableFunction
	if existente and existente:IsA("BindableFunction") then
		funcion = existente
	else
		funcion = Instance.new("BindableFunction")
		funcion.Name = "EntregarObjetoUnico"
		funcion.Parent = carpeta
	end
	funcion.OnInvoke = function(player: any, id: any): (boolean, string)
		if typeof(player) ~= "Instance" or not player:IsA("Player") then
			return false, "player no válido"
		end
		if type(id) ~= "string" or not PLANTILLAS[id] then
			return false, "id no válido (CascoVikingo, HachaVikinga, ArcoEsqueleto, GuadanaEspectral o VestidoParca)"
		end
		local ok, entregado, motivo = pcall(entregarUnico, player, id)
		if not ok then
			return false, "error: " .. tostring(entregado)
		end
		if entregado then
			aviso(player, string.format("Has recibido: %s. %s", NOMBRES_UNICOS[id] or id, DONDE_VA[id] or "Mochila [B]"))
		end
		return entregado == true, tostring(motivo)
	end
end

local guardianesSinNucleo: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any
local function probabilidadNucleo(player: Player): number?
	local perfil = player:FindFirstChild("Perfil")
	local mision = perfil and perfil:FindFirstChild("MisionJineteMago")
	local nucleos = perfil and perfil:FindFirstChild(BotinEnemigos.NUCLEO)
	if not (mision and mision:IsA("IntValue") and mision.Value == 2 and nucleos and nucleos:IsA("IntValue") and nucleos.Value == 0) then
		guardianesSinNucleo[player] = nil
		return nil
	end
	local n = (guardianesSinNucleo[player] or 0) + 1
	guardianesSinNucleo[player] = n
	return if n >= BotinEnemigos.GUARDIANES_ASEGURADO then 1 else BotinEnemigos.PROBABILIDAD_NUCLEO_MISION
end

-- Llamado por SistemaCombate al morir un enemigo. Devuelve el botin soltado (o nil).
function BotinEnemigos.alDerrotar(player: Player, modelo: Model, tipo: string?): Botin?
	if not tipo or not player.Parent or player:GetAttribute("DatosCargados") ~= true then
		return nil
	end
	-- (2026-12-09) Esqueletos vikingos: una tirada independiente por objeto
	local soltado: Botin? = nil
	local unicos = BotinEnemigos.UNICOS_POR_ENEMIGO[tipo]
	if unicos then
		for _, id in ipairs(unicos) do
			if math.random() < probabilidad(BotinEnemigos.PROBABILIDAD_VIKINGA) then
				local ok, b = pcall(soltarUnico, player, modelo, tipo, id)
				if not ok then
					warn("[BotinEnemigos] botin " .. id .. ": " .. tostring(b))
				elseif b then
					soltado = soltado or b
				end
			end
		end
	end
	local botin = BotinEnemigos.TABLA[tipo]
	if not botin then
		return soltado
	end
	local base: number? = nil
	if botin.id == BotinEnemigos.NUCLEO then
		base = probabilidadNucleo(player)
	end
	if math.random() >= probabilidad(base) then
		return nil
	end
	local raiz = raizDe(modelo)
	local origen = if raiz then raiz.Position else modelo:GetPivot().Position

	if botin.clase == "material" then
		local total = sumarNucleo(player)
		if not total then
			return nil
		end
		caer(ModelosAmatista.construirNucleo(), origen)
		aviso(player, string.format("¡El Guardián de Amatista ha soltado un %s! (objeto de misión, llevas %d) Mochila [B]", botin.nombre, total))
		return botin
	end

	local entregado, yaLoTenia = entregarInvocador(player)
	if yaLoTenia then
		aviso(player, "El Espíritu Amatista dejó otra Amatista Reluciente, pero ya tienes la tuya")
		return nil
	end
	if not entregado then
		return nil
	end
	caer(Mascotas.construirIcono(BotinEnemigos.INVOCADOR), origen)
	aviso(player, "¡El Espíritu Amatista ha soltado la Amatista Reluciente! Ponla en la ranura MASCOTA de tu mochila [B] y el Slime Amatista te seguirá")
	return botin
end

return BotinEnemigos
