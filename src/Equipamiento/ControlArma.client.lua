--!strict
-- Control de la Espada en cliente: Click Izquierdo (o R2 en mando) + animacion de ataque.
--
-- La animacion la reproduce AnimacionCombate sobre el personaje local al instante (sin esperar al
-- servidor) y se avisa a SistemaCombate con el remote AnimacionCombate("Tajo", variante): el servidor
-- la valida y la publica en el atributo AnimTajo del Player, y AnimacionJugadores la reproduce en el
-- resto de clientes. El golpe (AtacarEnemigo) se envia justo en el instante del tajo, no al pulsar.
-- Con el escudo alzado (atributo Bloqueando) no se puede atacar.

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

local COOLDOWN_ATAQUE = 0.47 -- un poco mayor que el del servidor (0.45) para no perder golpes por latencia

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
	siguiente = siguiente % AnimacionCombate.NUM_VARIANTES + 1

	token += 1
	local miToken = token
	AnimacionCombate.tajo(char, variante, true)
	AnimacionCombateRemote:FireServer("Tajo", variante)

	-- Aviso al servidor en el momento del tajo (la mira se lee en ese instante)
	task.delay(AnimacionCombate.DURACION_TAJO * AnimacionCombate.FRACCION_IMPACTO, function()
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
