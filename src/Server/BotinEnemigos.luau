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

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ModelosAmatista = require(ReplicatedStorage:WaitForChild("ModelosAmatista"))
local Mascotas = require(ReplicatedStorage:WaitForChild("Mascotas"))

local BotinEnemigos = {}

BotinEnemigos.PROBABILIDAD = 0.10
BotinEnemigos.NUCLEO = "NucleoAmatista" -- IntValue del Perfil
BotinEnemigos.INVOCADOR = "AmatistaReluciente" -- Tool (Mascotas)

export type Botin = {
	tipoEnemigo: string,
	clase: "material" | "mascota",
	id: string,
	nombre: string,
}

-- Tabla de botin por tipo de enemigo (ConfigEnemigos.tipoDeModelo)
BotinEnemigos.TABLA = {
	GuardianAmatista = { tipoEnemigo = "GuardianAmatista", clase = "material", id = "NucleoAmatista", nombre = "Núcleo de Amatista" },
	EspirituAmatista = { tipoEnemigo = "EspirituAmatista", clase = "mascota", id = "AmatistaReluciente", nombre = "Amatista Reluciente" },
} :: { [string]: Botin }

local function probabilidad(): number
	local forzada = script:GetAttribute("ProbabilidadBotin")
	if type(forzada) == "number" then
		return math.clamp(forzada, 0, 1)
	end
	return BotinEnemigos.PROBABILIDAD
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
local function caer(modelo: Model, origen: Vector3)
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
	e.Color = ColorSequence.new(ModelosAmatista.COLORES.Lila, ModelosAmatista.COLORES.Brillo)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
	e.Parent = brillo
	local luz = Instance.new("PointLight")
	luz.Color = ModelosAmatista.COLORES.Brillo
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

-- Llamado por SistemaCombate al morir un enemigo. Devuelve el botin soltado (o nil).
function BotinEnemigos.alDerrotar(player: Player, modelo: Model, tipo: string?): Botin?
	local botin = if tipo then BotinEnemigos.TABLA[tipo] else nil
	if not botin or not player.Parent then
		return nil
	end
	if player:GetAttribute("DatosCargados") ~= true then
		return nil
	end
	if math.random() >= probabilidad() then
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
