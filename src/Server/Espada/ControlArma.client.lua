local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local herramienta = script.Parent
local AtacarArma = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("AtacarArma")

local equipada = false
local ultimo = 0

herramienta.Equipped:Connect(function()
	equipada = true
end)
herramienta.Unequipped:Connect(function()
	equipada = false
end)

UserInputService.InputBegan:Connect(function(entrada, procesado)
	if procesado or not equipada then
		return
	end
	if entrada.UserInputType == Enum.UserInputType.MouseButton2 then
		local ahora = os.clock()
		if ahora - ultimo < 0.12 then
			return
		end
		ultimo = ahora
		AtacarArma:FireServer()
	end
end)
