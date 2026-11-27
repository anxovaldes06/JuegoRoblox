--!strict
-- CicloDiaNoche (ServerScriptService):
-- Crea nubes 3D en Terrain, atmosfera dinamica y ciclo asimetrico dia/noche
-- con transiciones suaves de amanecer, dia, atardecer y noche con luna, estrellas y nubes.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

--------------------------------------------------------------------------------
-- Configuracion de tiempos (en segundos reales)
--------------------------------------------------------------------------------

-- Recomendado: 600s (10 min) de dia y 300s (5 min) de noche.
-- Consejo: para probarlo rapido, cambialos temporalmente a 20 y 10.
local DURACION_DIA_SEGUNDOS = 600
local DURACION_NOCHE_SEGUNDOS = 300

local HORA_INICIAL = 9.5 -- Empieza a media mañana (0 a 24)
local INTERVALO_ACTUALIZACION = 0.05 -- 20 veces por segundo (suave y ligero en red)

--------------------------------------------------------------------------------
-- Configuracion automatica de Cielo (Sky), Atmosfera y Nubes 3D
--------------------------------------------------------------------------------

Lighting.GlobalShadows = true
Lighting.GeographicLatitude = 38 -- Arco natural del sol y la luna
Lighting.EnvironmentDiffuseScale = 0.75
Lighting.EnvironmentSpecularScale = 0.65

local cielo = Lighting:FindFirstChildOfClass("Sky") or Instance.new("Sky")
cielo.Name = "CieloMedieval"
cielo.CelestialBodiesShown = true -- Muestra sol de dia, luna y estrellas de noche
cielo.StarCount = 4500 -- Cielo estrellado abundante (maximo en Roblox: 5000)
cielo.SunAngularSize = 17
cielo.MoonAngularSize = 15 -- Luna ligeramente mas grande y epica
cielo.Parent = Lighting

local atmosfera = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
atmosfera.Name = "AtmosferaMedieval"
atmosfera.Offset = 0.15
atmosfera.Parent = Lighting

local terreno = workspace:WaitForChild("Terrain")
local nubes = terreno:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
nubes.Name = "NubesMedievales"
nubes.Enabled = true
nubes.Density = 0.65
nubes.Parent = terreno

--------------------------------------------------------------------------------
-- Paleta de iluminacion por franja horaria
--------------------------------------------------------------------------------

type EstadoCielo = {
	hora: number,
	brightness: number,
	ambient: Color3,
	outdoorAmbient: Color3,
	colorShiftTop: Color3,
	atmColor: Color3,
	atmDecay: Color3,
	atmDensity: number,
	atmHaze: number,
	atmGlare: number,
	cloudColor: Color3,
	cloudCover: number,
}

local ESTADOS: { EstadoCielo } = {
	{ -- Medianoche (noche cerrada con luna, estrellas y nubes tenues)
		hora = 0.0,
		brightness = 0.75,
		ambient = Color3.fromRGB(34, 42, 66),
		outdoorAmbient = Color3.fromRGB(54, 68, 102),
		colorShiftTop = Color3.fromRGB(115, 145, 210),
		atmColor = Color3.fromRGB(28, 38, 66),
		atmDecay = Color3.fromRGB(14, 18, 34),
		atmDensity = 0.34,
		atmHaze = 1.6,
		atmGlare = 0,
		cloudColor = Color3.fromRGB(92, 110, 148),
		cloudCover = 0.54,
	},
	{ -- Final de la madrugada
		hora = 5.0,
		brightness = 0.78,
		ambient = Color3.fromRGB(38, 46, 70),
		outdoorAmbient = Color3.fromRGB(60, 72, 106),
		colorShiftTop = Color3.fromRGB(125, 150, 210),
		atmColor = Color3.fromRGB(36, 46, 78),
		atmDecay = Color3.fromRGB(18, 22, 40),
		atmDensity = 0.34,
		atmHaze = 1.7,
		atmGlare = 0.05,
		cloudColor = Color3.fromRGB(108, 122, 158),
		cloudCover = 0.54,
	},
	{ -- Amanecer dorado
		hora = 6.3,
		brightness = 1.9,
		ambient = Color3.fromRGB(85, 68, 72),
		outdoorAmbient = Color3.fromRGB(148, 110, 96),
		colorShiftTop = Color3.fromRGB(255, 185, 130),
		atmColor = Color3.fromRGB(255, 188, 146),
		atmDecay = Color3.fromRGB(132, 78, 88),
		atmDensity = 0.35,
		atmHaze = 2.1,
		atmGlare = 0.35,
		cloudColor = Color3.fromRGB(255, 202, 168),
		cloudCover = 0.56,
	},
	{ -- Dia pleno (mañana)
		hora = 8.5,
		brightness = 2.8,
		ambient = Color3.fromRGB(78, 84, 96),
		outdoorAmbient = Color3.fromRGB(128, 136, 152),
		colorShiftTop = Color3.fromRGB(255, 248, 232),
		atmColor = Color3.fromRGB(186, 212, 245),
		atmDecay = Color3.fromRGB(106, 136, 178),
		atmDensity = 0.27,
		atmHaze = 1.1,
		atmGlare = 0.12,
		cloudColor = Color3.fromRGB(252, 250, 245),
		cloudCover = 0.58,
	},
	{ -- Dia pleno (tarde)
		hora = 16.2,
		brightness = 2.75,
		ambient = Color3.fromRGB(82, 84, 94),
		outdoorAmbient = Color3.fromRGB(134, 136, 148),
		colorShiftTop = Color3.fromRGB(255, 242, 220),
		atmColor = Color3.fromRGB(192, 210, 238),
		atmDecay = Color3.fromRGB(114, 134, 170),
		atmDensity = 0.28,
		atmHaze = 1.2,
		atmGlare = 0.16,
		cloudColor = Color3.fromRGB(255, 246, 234),
		cloudCover = 0.60,
	},
	{ -- Atardecer calido
		hora = 18.1,
		brightness = 1.75,
		ambient = Color3.fromRGB(92, 62, 58),
		outdoorAmbient = Color3.fromRGB(165, 102, 74),
		colorShiftTop = Color3.fromRGB(255, 152, 92),
		atmColor = Color3.fromRGB(255, 148, 98),
		atmDecay = Color3.fromRGB(122, 56, 62),
		atmDensity = 0.37,
		atmHaze = 2.4,
		atmGlare = 0.45,
		cloudColor = Color3.fromRGB(255, 168, 118),
		cloudCover = 0.62,
	},
	{ -- Anochecer / crepusculo azul
		hora = 19.5,
		brightness = 0.95,
		ambient = Color3.fromRGB(48, 52, 78),
		outdoorAmbient = Color3.fromRGB(72, 78, 115),
		colorShiftTop = Color3.fromRGB(130, 145, 205),
		atmColor = Color3.fromRGB(58, 66, 112),
		atmDecay = Color3.fromRGB(26, 28, 54),
		atmDensity = 0.35,
		atmHaze = 1.8,
		atmGlare = 0.05,
		cloudColor = Color3.fromRGB(122, 130, 170),
		cloudCover = 0.56,
	},
	{ -- Noche cerrada
		hora = 21.0,
		brightness = 0.75,
		ambient = Color3.fromRGB(34, 42, 66),
		outdoorAmbient = Color3.fromRGB(54, 68, 102),
		colorShiftTop = Color3.fromRGB(115, 145, 210),
		atmColor = Color3.fromRGB(28, 38, 66),
		atmDecay = Color3.fromRGB(14, 18, 34),
		atmDensity = 0.34,
		atmHaze = 1.6,
		atmGlare = 0,
		cloudColor = Color3.fromRGB(92, 110, 148),
		cloudCover = 0.54,
	},
	{ -- Cierre continuo a las 24:00 (identico a 0.0)
		hora = 24.0,
		brightness = 0.75,
		ambient = Color3.fromRGB(34, 42, 66),
		outdoorAmbient = Color3.fromRGB(54, 68, 102),
		colorShiftTop = Color3.fromRGB(115, 145, 210),
		atmColor = Color3.fromRGB(28, 38, 66),
		atmDecay = Color3.fromRGB(14, 18, 34),
		atmDensity = 0.34,
		atmHaze = 1.6,
		atmGlare = 0,
		cloudColor = Color3.fromRGB(92, 110, 148),
		cloudCover = 0.54,
	},
}

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function aplicarIluminacion(hora: number)
	local anterior = ESTADOS[1]
	local siguiente = ESTADOS[#ESTADOS]

	for i = 1, #ESTADOS - 1 do
		if hora >= ESTADOS[i].hora and hora <= ESTADOS[i + 1].hora then
			anterior = ESTADOS[i]
			siguiente = ESTADOS[i + 1]
			break
		end
	end

	local rango = math.max(0.0001, siguiente.hora - anterior.hora)
	local alpha = math.clamp((hora - anterior.hora) / rango, 0, 1)

	Lighting.ClockTime = hora
	Lighting.Brightness = lerp(anterior.brightness, siguiente.brightness, alpha)
	Lighting.Ambient = anterior.ambient:Lerp(siguiente.ambient, alpha)
	Lighting.OutdoorAmbient = anterior.outdoorAmbient:Lerp(siguiente.outdoorAmbient, alpha)
	Lighting.ColorShift_Top = anterior.colorShiftTop:Lerp(siguiente.colorShiftTop, alpha)

	atmosfera.Color = anterior.atmColor:Lerp(siguiente.atmColor, alpha)
	atmosfera.Decay = anterior.atmDecay:Lerp(siguiente.atmDecay, alpha)
	atmosfera.Density = lerp(anterior.atmDensity, siguiente.atmDensity, alpha)
	atmosfera.Haze = lerp(anterior.atmHaze, siguiente.atmHaze, alpha)
	atmosfera.Glare = lerp(anterior.atmGlare, siguiente.atmGlare, alpha)

	nubes.Color = anterior.cloudColor:Lerp(siguiente.cloudColor, alpha)
	nubes.Cover = lerp(anterior.cloudCover, siguiente.cloudCover, alpha)

	-- Atributo util por si luego quieres encender antorchas o sonidos nocturnos
	Lighting:SetAttribute("EsDeNoche", hora >= 18.5 or hora < 5.8)
end

--------------------------------------------------------------------------------
-- Bucle principal del ciclo
--------------------------------------------------------------------------------

local horaActual = HORA_INICIAL % 24
local acumulado = 0

aplicarIluminacion(horaActual)

RunService.Heartbeat:Connect(function(dt: number)
	local esTramoDia = horaActual >= 6 and horaActual < 18
	local duracionTramo = if esTramoDia then DURACION_DIA_SEGUNDOS else DURACION_NOCHE_SEGUNDOS
	local horasPorSegundo = 12 / duracionTramo

	horaActual = (horaActual + horasPorSegundo * dt) % 24
	acumulado += dt

	if acumulado >= INTERVALO_ACTUALIZACION then
		acumulado = 0
		aplicarIluminacion(horaActual)
	end
end)