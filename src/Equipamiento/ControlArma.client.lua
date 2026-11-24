--!strict
-- Control de la Espada en cliente: Click Izquierdo + animacion procedural de ataque.
-- La animacion mueve los Motor6D del personaje local (hombro/codo derecho y cintura) a traves de
-- AnimacionJugador, sincronizada con el cooldown del servidor (SistemaCombate.ENFRIAMIENTO_ATAQUE = 0.45).
-- El golpe se envia al servidor justo en el instante del tajo, no al pulsar el boton.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local herramienta = script.Parent :: Tool
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AtacarEnemigo = Remotes:WaitForChild("AtacarEnemigo") :: RemoteEvent
local AnimacionJugador = require(ReplicatedStorage:WaitForChild("AnimacionJugador"))

local COOLDOWN_ATAQUE = 0.47 -- un poco mayor que el del servidor (0.45) para no perder golpes por latencia
local DURACION = 0.44 -- duracion total de la animacion (menor que el cooldown)
local FRACCION_IMPACTO = 0.46 -- momento del tajo en el que se avisa al servidor

-- Fases (fraccion de DURACION): preparacion, tajo, remate, retorno
local FIN_PREPARACION = 0.28
local FIN_TAJO = 0.52
local FIN_REMATE = 0.68

type Pose = { th: number, ph: number, ze: number, co: number, yaw: number, pit: number }

local function pose(th: number, ph: number, ze: number, co: number, yaw: number, pit: number): Pose
	return { th = th, ph = ph, ze = ze, co = co, yaw = yaw, pit = pit }
end

local REPOSO = pose(0, 0, 0, 0, 0, 0)

-- th: elevacion del hombro (+ sube), ph: barrido horizontal (+ hacia la izquierda), ze: giro, co: flexion del codo
-- yaw/pit: giro e inclinacion de la cintura
local VARIANTES: { { Pose } } = {
	{ -- tajo diagonal: de arriba-derecha a abajo-izquierda
		REPOSO,
		pose(1.05, -0.55, 0, 0.55, -0.38, -0.05),
		pose(-0.7, 0.8, 0.1, -0.35, 0.42, 0.12),
		pose(-0.85, 0.95, 0.12, -0.4, 0.5, 0.15),
	},
	{ -- reves horizontal: de izquierda a derecha
		REPOSO,
		pose(0.35, 0.95, 0, 0.4, 0.45, 0),
		pose(0.05, -0.95, 0, -0.1, -0.5, 0.06),
		pose(0, -1.1, 0, -0.15, -0.58, 0.08),
	},
}

local function suave(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function salida(t: number): number
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) ^ 3
end

local function entrada(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * t
end

local function mezclar(a: Pose, b: Pose, t: number): Pose
	return {
		th = a.th + (b.th - a.th) * t,
		ph = a.ph + (b.ph - a.ph) * t,
		ze = a.ze + (b.ze - a.ze) * t,
		co = a.co + (b.co - a.co) * t,
		yaw = a.yaw + (b.yaw - a.yaw) * t,
		pit = a.pit + (b.pit - a.pit) * t,
	}
end

local function poseEn(variante: { Pose }, u: number): Pose
	if u < FIN_PREPARACION then
		return mezclar(variante[1], variante[2], salida(u / FIN_PREPARACION))
	elseif u < FIN_TAJO then
		return mezclar(variante[2], variante[3], entrada((u - FIN_PREPARACION) / (FIN_TAJO - FIN_PREPARACION)))
	elseif u < FIN_REMATE then
		return mezclar(variante[3], variante[4], salida((u - FIN_TAJO) / (FIN_REMATE - FIN_TAJO)))
	end
	return mezclar(variante[4], variante[1], suave((u - FIN_REMATE) / (1 - FIN_REMATE)))
end

local equipada = false
local ultimo = 0
local siguiente = 1
local animacion: RBXScriptConnection? = nil
local token = 0

local function personaje(): Model?
	return player.Character
end

local function aplicarPose(char: Model, p: Pose)
	local rig = AnimacionJugador.obtener(char)
	if not rig then
		return
	end
	local giro = if rig.r15 then 1 else 0.6
	local hombro = CFrame.Angles(0, p.ph, 0) * CFrame.Angles(p.th, 0, 0) * CFrame.Angles(0, 0, p.ze)
	AnimacionJugador.establecer(char, "espada", "HombroDer", hombro)
	AnimacionJugador.establecer(char, "espada", "CodoDer", CFrame.Angles(p.co, 0, 0))
	AnimacionJugador.establecer(char, "espada", "Cintura", CFrame.Angles(p.pit * giro, p.yaw * giro, 0))
end

local function detenerAnimacion()
	token += 1
	if animacion then
		animacion:Disconnect()
		animacion = nil
	end
	local char = personaje()
	if char then
		AnimacionJugador.limpiarFuente(char, "espada")
	end
end

local function reproducirAtaque()
	local char = personaje()
	if not char then
		return
	end
	local variante = VARIANTES[siguiente]
	siguiente = if siguiente == 1 then 2 else 1

	if animacion then
		animacion:Disconnect()
	end
	token += 1
	local miToken = token
	local inicio = os.clock()
	animacion = RunService.RenderStepped:Connect(function()
		local u = (os.clock() - inicio) / DURACION
		if miToken ~= token or not equipada or not char.Parent then
			return
		end
		if u >= 1 then
			AnimacionJugador.limpiarFuente(char, "espada")
			if animacion then
				animacion:Disconnect()
				animacion = nil
			end
			return
		end
		aplicarPose(char, poseEn(variante, u))
	end)

	-- Aviso al servidor en el momento del tajo (la mira se lee en ese instante)
	task.delay(DURACION * FRACCION_IMPACTO, function()
		if miToken == token and equipada and herramienta.Parent then
			AtacarEnemigo:FireServer(mouse.Target)
		end
	end)
end

herramienta.Equipped:Connect(function()
	equipada = true
end)

herramienta.Unequipped:Connect(function()
	equipada = false
	detenerAnimacion()
end)

herramienta.AncestryChanged:Connect(function()
	if not herramienta:IsDescendantOf(game) then
		detenerAnimacion()
	end
end)

UserInputService.InputBegan:Connect(function(entradaUsuario: InputObject, procesado: boolean)
	if procesado or not equipada then
		return
	end
	if entradaUsuario.UserInputType == Enum.UserInputType.MouseButton1 then
		local ahora = os.clock()
		if ahora - ultimo < COOLDOWN_ATAQUE then
			return
		end
		ultimo = ahora
		herramienta:Activate()
		reproducirAtaque()
	end
end)
