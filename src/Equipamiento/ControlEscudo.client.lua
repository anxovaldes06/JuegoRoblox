--!strict
-- Control de Escudo en Cliente: Click Derecho, visual inmediato y HUD

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local EscudoEstado = Remotes:WaitForChild("EscudoEstado") :: RemoteEvent
local EscudoFeedback = Remotes:WaitForChild("EscudoFeedback") :: RemoteEvent

local bloqueandoLocal = false

local prev = playerGui:FindFirstChild("HudEscudoGui")
if prev then
	prev:Destroy()
end

local gui = Instance.new("ScreenGui")
gui.Name = "HudEscudoGui"
gui.ResetOnSpawn = false
gui.Parent = playerGui

local marco = Instance.new("Frame")
marco.Size = UDim2.fromOffset(190, 34)
marco.Position = UDim2.new(0.5, -95, 1, -112)
marco.BackgroundColor3 = Color3.fromRGB(24, 28, 38)
marco.BackgroundTransparency = 0.2
marco.BorderSizePixel = 0
marco.Parent = gui

local cMarco = Instance.new("UICorner")
cMarco.CornerRadius = UDim.new(0, 8)
cMarco.Parent = marco

local textoEstado = Instance.new("TextLabel")
textoEstado.Size = UDim2.fromScale(1, 1)
textoEstado.BackgroundTransparency = 1
textoEstado.Font = Enum.Font.GothamBold
textoEstado.Text = "ESCUDO: LISTO (Click Der.)"
textoEstado.TextColor3 = Color3.fromRGB(190, 220, 255)
textoEstado.TextSize = 12
textoEstado.Parent = marco

local function actualizarVisualPersonaje(activo: boolean)
	local char = player.Character
	if not char then
		return
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		return
	end

	local visual = char:FindFirstChild("EscudoVisualCliente")
	if activo then
		if not visual then
			local p = Instance.new("Part")
			p.Name = "EscudoVisualCliente"
			p.Size = Vector3.new(2.8, 3.4, 0.25)
			p.Material = Enum.Material.ForceField
			p.Color = Color3.fromRGB(85, 175, 255)
			p.Transparency = 0.35
			p.CanCollide = false
			p.Massless = true
			p.CFrame = hrp.CFrame * CFrame.new(0, 0.2, -2.1)
			p.Parent = char

			local weld = Instance.new("WeldConstraint")
			weld.Part0 = hrp
			weld.Part1 = p
			weld.Parent = p
		end
	elseif visual then
		visual:Destroy()
	end
end

UserInputService.InputBegan:Connect(function(input: InputObject, procesado: boolean)
	if procesado then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton2 and not bloqueandoLocal then
		bloqueandoLocal = true
		actualizarVisualPersonaje(true)
		textoEstado.Text = "ESCUDO: BLOQUEANDO"
		textoEstado.TextColor3 = Color3.fromRGB(110, 220, 255)
		EscudoEstado:FireServer(true)
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton2 and bloqueandoLocal then
		bloqueandoLocal = false
		actualizarVisualPersonaje(false)
		textoEstado.Text = "ESCUDO: LISTO (Click Der.)"
		textoEstado.TextColor3 = Color3.fromRGB(190, 220, 255)
		EscudoEstado:FireServer(false)
	end
end)

EscudoFeedback.OnClientEvent:Connect(function(datos: any)
	if type(datos) ~= "table" then
		return
	end
	bloqueandoLocal = datos.bloqueando == true
	actualizarVisualPersonaje(bloqueandoLocal)

	if datos.evento == "guardia_rota" then
		textoEstado.Text = "ESCUDO: GUARDIA ROTA"
		textoEstado.TextColor3 = Color3.fromRGB(255, 95, 95)
	elseif datos.evento == "bloqueo_exitoso" then
		textoEstado.Text = "ESCUDO: GOLPE BLOQUEADO"
		textoEstado.TextColor3 = Color3.fromRGB(120, 255, 145)
	elseif datos.enCooldown then
		textoEstado.Text = "ESCUDO: ENFRIANDO"
		textoEstado.TextColor3 = Color3.fromRGB(255, 185, 95)
	elseif bloqueandoLocal then
		textoEstado.Text = "ESCUDO: BLOQUEANDO"
		textoEstado.TextColor3 = Color3.fromRGB(110, 220, 255)
	else
		textoEstado.Text = "ESCUDO: LISTO (Click Der.)"
		textoEstado.TextColor3 = Color3.fromRGB(190, 220, 255)
	end
end)