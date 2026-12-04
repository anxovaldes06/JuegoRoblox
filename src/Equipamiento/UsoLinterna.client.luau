--!strict
-- UsoLinterna (LocalScript dentro de ServerStorage.Linterna): al equiparla posa el brazo derecho
-- (AnimacionesExtra.sostenerLinterna), hace parpadear la vela y balancea el farol con el movimiento.
-- El clic avisa al servidor (RemoteEvent UsarLinterna) para encender/apagar la luz; el servidor valida
-- que este equipada y replica el estado a todos los clientes. Al guardarla, el brazo vuelve al reposo.
-- Acciones enviadas: "equipar", "desequipar" y "alternar" (clic).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AnimacionesExtra = require(ReplicatedStorage:WaitForChild("AnimacionesExtra"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local UsarLinterna = Remotes:WaitForChild("UsarLinterna") :: RemoteEvent

local tool = script.Parent :: Tool
local player = Players.LocalPlayer

local equipada = false
local connRender: RBXScriptConnection? = nil
local ultimoClick = 0
local COOLDOWN_CLICK = 0.35

local anguloX = 0
local anguloZ = 0
local baseC0: CFrame? = nil

local function obtenerPivote(): Motor6D?
	local handle = tool:FindFirstChild("Handle")
	if not handle then
		return nil
	end
	return handle:FindFirstChild("PivoteLinterna") :: Motor6D?
end

local function obtenerLuz(): PointLight?
	local visual = tool:FindFirstChild("VisualLinterna")
	local llama = visual and visual:FindFirstChild("LlamaLinterna")
	return (llama and llama:FindFirstChild("LuzLinterna")) :: PointLight?
end

local function detenerEfecto()
	equipada = false
	if connRender then
		connRender:Disconnect()
		connRender = nil
	end
	local pivote = obtenerPivote()
	if pivote and baseC0 then
		pivote.C0 = baseC0
	end
	local char = player.Character
	if char then
		AnimacionesExtra.sostenerLinterna(char, false)
	end
end

tool.Equipped:Connect(function()
	local char = player.Character
	if not char then
		return
	end
	equipada = true
	AnimacionesExtra.sostenerLinterna(char, true)

	local pivote = obtenerPivote()
	if pivote then
		if not baseC0 then
			baseC0 = pivote.C0
		end
	end

	-- Notificar al servidor que esta equipada (replica pose y mantiene estado de luz)
	UsarLinterna:FireServer("equipar")

	if connRender then
		connRender:Disconnect()
	end
	connRender = RunService.RenderStepped:Connect(function(dt: number)
		if not equipada then
			return
		end

		local t = os.clock()

		-- 1) Parpadeo organico de la vela
		local luz = obtenerLuz()
		if luz and tool:GetAttribute("Encendida") ~= false then
			local parpadeo = math.sin(t * 11.5) * 0.14 + math.sin(t * 23.3) * 0.08
			luz.Brightness = 1.8 + parpadeo * 0.75
			luz.Range = 22.5 + parpadeo * 3
		end

		-- 2) Balanceo pendular suave al caminar
		local piv = obtenerPivote()
		local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if piv and baseC0 and hrp then
			local velLocal = hrp.CFrame:VectorToObjectSpace(hrp.AssemblyLinearVelocity)
			-- A caballo (trote 30, galope 44 studs/s) la velocidad saturaba el vaiven y el farol iba siempre
			-- inclinado al maximo: se usa una ganancia menor y un leve rebote al ritmo del paso del caballo.
			local hum = char:FindFirstChildOfClass("Humanoid")
			local montado = hum ~= nil and hum.SeatPart ~= nil
			local ganancia = if montado then 0.005 else 0.018
			local rebote = if montado then math.sin(t * 9) * math.clamp(velLocal.Magnitude / 44, 0, 1) * 0.05 else 0
			local objetivoX = math.clamp(velLocal.Z * ganancia, -0.35, 0.35) + math.sin(t * 2.2) * 0.025 + rebote
			local objetivoZ = math.clamp(-velLocal.X * ganancia, -0.30, 0.30) + math.cos(t * 1.9) * 0.02

			local alpha = math.clamp(dt * 8, 0, 1)
			anguloX += (objetivoX - anguloX) * alpha
			anguloZ += (objetivoZ - anguloZ) * alpha

			piv.C0 = baseC0 * CFrame.Angles(anguloX, 0, anguloZ)
		end
	end)
end)

tool.Unequipped:Connect(function()
	detenerEfecto()
	UsarLinterna:FireServer("desequipar")
end)

tool.Activated:Connect(function()
	local ahora = os.clock()
	if ahora - ultimoClick < COOLDOWN_CLICK then
		return
	end
	ultimoClick = ahora
	UsarLinterna:FireServer("alternar")
end)

tool.AncestryChanged:Connect(function(_, parent)
	if not parent then
		detenerEfecto()
	end
end)
