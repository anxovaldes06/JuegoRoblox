--!strict
-- Control de las armas cuerpo a cuerpo en cliente (Espada y Maza con pinchos): Click Izquierdo (o R2 en
-- mando) + animacion de ataque.
--
-- Este LocalScript vive en la Tool ServerStorage.Espada; SistemaCombate clona una copia dentro de la Tool
-- MazaConPinchos (botin del Trol de las Cavernas), asi que se identifica el arma por el atributo
-- TipoArma = "Maza" de la Tool (ModelosEquipo.aplicarMaza).
--
--   * Espada: 4 tajos alternos (AnimacionCombate.tajo), enfriamiento 0.47 s, remote AnimacionCombate("Tajo").
--   * Maza:   2 mazazos alternos (AnimacionCombate.mazazo: carga lenta, descarga rapida y golpe seco con
--             sacudida de camara), enfriamiento 1.12 s, remote AnimacionCombate("Mazazo"). Mas dano y mas
--             lenta (lo decide SistemaCombate).
--
-- La animacion se reproduce sobre el personaje local al instante (sin esperar al servidor) y se avisa a
-- SistemaCombate: el servidor la valida y la publica en el atributo AnimTajo / AnimMazazo del Player, y
-- AnimacionJugadores la reproduce en el resto de clientes. El golpe (AtacarEnemigo) se envia justo en el
-- instante del impacto, no al pulsar. Con el escudo alzado (atributo Bloqueando) no se puede atacar.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local herramienta = script.Parent :: Tool
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AtacarEnemigo = Remotes:WaitForChild("AtacarEnemigo") :: RemoteEvent
local AnimacionCombateRemote = Remotes:WaitForChild("AnimacionCombate") :: RemoteEvent
local AnimacionCombate = require(ReplicatedStorage:WaitForChild("AnimacionCombate"))

local esMaza = herramienta:GetAttribute("TipoArma") == "Maza" or herramienta.Name == "MazaConPinchos"

-- Un poco mayores que los del servidor (espada 0.45, maza 1.05) para no perder golpes por latencia
local COOLDOWN_ATAQUE = if esMaza then 1.12 else 0.47
local NUM_VARIANTES = if esMaza then AnimacionCombate.NUM_VARIANTES_MAZA else AnimacionCombate.NUM_VARIANTES
local DURACION = if esMaza then AnimacionCombate.DURACION_MAZAZO else AnimacionCombate.DURACION_TAJO
local IMPACTO = if esMaza then AnimacionCombate.FRACCION_IMPACTO_MAZA else AnimacionCombate.FRACCION_IMPACTO

local equipada = false
local ultimo = 0
local siguiente = 1
local token = 0

local function personaje(): Model?
	return player.Character
end

local function detenerAnimacion()
	token += 1
	local char = personaje()
	if char then
		AnimacionCombate.detenerTajo(char)
	end
end

local function atacar()
	local char = personaje()
	if not char then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	if player:GetAttribute("Bloqueando") == true then
		return
	end

	local variante = siguiente
	siguiente = siguiente % NUM_VARIANTES + 1

	token += 1
	local miToken = token
	if esMaza then
		AnimacionCombate.mazazo(char, variante, true, true)
		AnimacionCombateRemote:FireServer("Mazazo", variante)
	else
		AnimacionCombate.tajo(char, variante, true)
		AnimacionCombateRemote:FireServer("Tajo", variante)
	end

	-- Aviso al servidor en el momento del impacto (la mira se lee en ese instante)
	task.delay(DURACION * IMPACTO, function()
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

local function esEntradaAtaque(entradaUsuario: InputObject): boolean
	return entradaUsuario.UserInputType == Enum.UserInputType.MouseButton1
		or entradaUsuario.KeyCode == Enum.KeyCode.ButtonR2
end

UserInputService.InputBegan:Connect(function(entradaUsuario: InputObject, procesado: boolean)
	if procesado or not equipada or not esEntradaAtaque(entradaUsuario) then
		return
	end
	local ahora = os.clock()
	if ahora - ultimo < COOLDOWN_ATAQUE then
		return
	end
	ultimo = ahora
	herramienta:Activate()
	atacar()
end)
