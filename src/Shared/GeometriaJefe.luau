--!strict
-- GeometriaJefe (2026-12-23): formas de los ataques de La Parca que se mueven. El servidor las usa para danar y el cliente
-- para dibujar, asi lo que se ve es exactamente lo que golpea. Los tiempos van en segundos desde el inicio del efecto.

local DatosPrimerJefe = require(game:GetService("ReplicatedStorage"):WaitForChild("DatosPrimerJefe"))

local G = {}

local TORMENTA = DatosPrimerJefe.ATAQUES.Tormenta
local EJECUCION = DatosPrimerJefe.ATAQUES.Ejecucion
local BARRIDO = DatosPrimerJefe.ATAQUES.Barrido

-- Guadanas de la Tormenta: se reparten entre los anillos; los pares giran al reves
function G.tormenta(centro: Vector3, t: number): { Vector3 }
	local lista: { Vector3 } = {}
	local anillos = TORMENTA.radios
	local porAnillo = math.floor(TORMENTA.guadanas / #anillos)
	for a, radio in ipairs(anillos) do
		local sentido = if a % 2 == 1 then 1 else -1
		-- nacen junto al jefe y se abren en 0.5 s
		local r = radio * math.min(1, t / 0.5)
		for i = 1, porAnillo do
			local ang = 2 * math.pi * (i / porAnillo + sentido * TORMENTA.girosPorSegundo * t) + a * 0.7
			table.insert(lista, centro + Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r))
		end
	end
	return lista
end

-- Radio de la onda expansiva de la Ejecucion
function G.radioOnda(t: number): number
	return t * EJECUCION.velocidadOnda
end

G.DURACION_ONDA = EJECUCION.radioOnda / EJECUCION.velocidadOnda

function G.distanciaBarrido(t: number): number
	return t * BARRIDO.velocidad
end

-- Hoz de la guadana del jugador: sale rapida, frena y se queda girando en el sitio antes de deshacerse
function G.recorridoHoz(t: number, alcance: number, duracion: number): number
	return alcance * (1 - (1 - math.clamp(t / duracion, 0, 1)) ^ 2.4)
end

G.DURACION_BARRIDO = BARRIDO.alcance / BARRIDO.velocidad

return G
