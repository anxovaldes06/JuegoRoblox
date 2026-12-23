--!strict
-- VenenoJugador (ModuleScript en ServerScriptService, 2026-12-23): unica autoridad del veneno de los jugadores.
-- IAEnemigos llama a aplicar() cuando un golpe cuerpo a cuerpo de un enemigo con cfg.veneno hace dano de verdad.
--   * Un golpe nuevo renueva el tiempo; no se acumulan dos venenos.
--   * Mientras dura no hay regeneracion natural (script "Health" del personaje): si no, taparia el dano.
--     Las pociones curan igual.
--   * No mata por si solo: deja al jugador con 1 de vida como minimo.
--   * Se quita al caducar, al morir, al reaparecer o al irse.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Veneno = require(ReplicatedStorage:WaitForChild("Veneno"))

local MARGEN = 0.02 -- s de tolerancia al comparar tiempos

type Estado = { personaje: Model, humanoid: Humanoid, fin: number, regeneracion: Script?, conexion: RBXScriptConnection? }
local estados: { [Player]: Estado } = {}

local VenenoJugador = {}

local function terminar(player: Player, e: Estado)
	if estados[player] ~= e then
		return
	end
	estados[player] = nil
	if e.conexion then
		e.conexion:Disconnect()
	end
	if e.regeneracion and e.regeneracion.Parent then
		e.regeneracion.Enabled = true
	end
	player:SetAttribute(Veneno.ATR_FIN, nil)
end

local function herir(player: Player, e: Estado, porcentaje: number)
	local hum = e.humanoid
	local antes = hum.Health
	local dano = math.min(math.max(1, math.floor(hum.MaxHealth * porcentaje + 0.5)), math.ceil(antes) - 1)
	if dano < 1 then
		return
	end
	hum:TakeDamage(dano) -- respeta el ForceField de la reaparicion
	local real = antes - hum.Health
	if real > 0 then
		local previo = player:GetAttribute(Veneno.ATR_GOLPE)
		local seq = if typeof(previo) == "Vector2" then previo.X else 0
		player:SetAttribute(Veneno.ATR_GOLPE, Vector2.new(seq + 1, real))
	end
end

function VenenoJugador.aplicar(player: Player, cfg: Veneno.ConfigVeneno)
	local personaje = player.Character
	local hum = personaje and personaje:FindFirstChildOfClass("Humanoid")
	if not personaje or not hum or hum.Health <= 0 then
		return
	end
	local actual = estados[player]
	if actual and actual.personaje == personaje then
		actual.fin = os.clock() + cfg.duracion
		player:SetAttribute(Veneno.ATR_FIN, Workspace:GetServerTimeNow() + cfg.duracion)
		return
	elseif actual then
		terminar(player, actual)
	end

	local salud = personaje:FindFirstChild("Health")
	local e: Estado = {
		personaje = personaje,
		humanoid = hum,
		fin = os.clock() + cfg.duracion,
		regeneracion = if salud and salud:IsA("Script") and salud.Enabled then salud else nil,
		conexion = nil,
	}
	estados[player] = e
	if e.regeneracion then
		e.regeneracion.Enabled = false
	end
	e.conexion = hum.Died:Connect(function()
		terminar(player, e)
	end)
	player:SetAttribute(Veneno.ATR_FIN, Workspace:GetServerTimeNow() + cfg.duracion)

	task.spawn(function()
		local siguiente = os.clock() + cfg.intervalo
		while estados[player] == e do
			task.wait(math.max(0, math.min(siguiente, e.fin) - os.clock()))
			if estados[player] ~= e then
				return
			end
			if player.Character ~= personaje or hum.Health <= 0 then
				terminar(player, e)
				return
			end
			local ahora = os.clock()
			if ahora >= siguiente - MARGEN then
				siguiente += cfg.intervalo
				herir(player, e, cfg.porcentaje)
			end
			if ahora >= e.fin - MARGEN then
				terminar(player, e)
			end
		end
	end)
end

function VenenoJugador.curar(player: Player)
	local e = estados[player]
	if e then
		terminar(player, e)
	end
end

Players.PlayerRemoving:Connect(VenenoJugador.curar)

return VenenoJugador
