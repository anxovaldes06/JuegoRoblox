--!strict
--[[
ParcelasUtil (2026-12-02): limpieza e integracion de las parcelas de Workspace.MapaMedieval.Parcelas.
Lo usan las herramientas de Edit (IntegrarEstructuras, ColocarCasaAlquimista, ...) y es idempotente:
se puede ejecutar en cada construccion sin duplicar ni romper nada.

Reglas:
  * Ninguna parcela lleva cartel propio. Se eliminan SIEMPRE CartelParcela, LetreroParcela y
    PosteCartel que cuelguen de una parcela, aunque ya este construida; los carteles del mundo
    (herrero, mercader, muelle, minas, tablon...) no viven dentro de parcelas y no se tocan.
    Las parcelas siguen identificandose por su atributo Numero.
  * Parcela ocupada (Libre = false o Estructura): se retira la base sobrante (Suelo,
    BordilloFondo/Lado/Frente y Mojon) que asomaria bajo el edificio y estorbaria en el acceso.
    El terreno queda a la vista, al mismo nivel que la hierba que rodea el solar: la casa se integra
    con la calle sin losa propia ni bordillos. No se cambia la altura del terreno.
  * Nunca se toca nada que cuelgue de un Model con Indestructible = true (ProteccionEstructuras).
  * No mueve ni asienta edificios: de eso se encargan IntegrarEstructuras / ColocarCasaAlquimista.
    El edificio ya debe estar apoyado en el terreno (los flujos de colocacion lo hacen asi) antes de
    retirar la losa; si seguia encima de ella, quedaria 0.15 studs en el aire.
]]

local Workspace = game:GetService("Workspace")

local ParcelasUtil = {}

ParcelasUtil.PATRON_PARCELA = "^Parcela_%d+$"

-- Piezas que forman la "base" de una parcela vacia (se retiran cuando hay un edificio encima).
ParcelasUtil.NOMBRES_BASE = {
	Suelo = true,
	BordilloFondo = true,
	BordilloLado = true,
	BordilloFrente = true,
	Mojon = true,
} :: { [string]: boolean }

-- Carteles/posts que solo existen para rotular la parcela.
ParcelasUtil.NOMBRES_CARTEL = {
	CartelParcela = true,
	PosteCartel = true,
	LetreroParcela = true,
	TituloParcela = true,
} :: { [string]: boolean }

export type InformeIntegracion = {
	parcela: string,
	baseRetirada: number,
	cartelesRetirados: number,
	yaIntegrada: boolean,
}

function ParcelasUtil.esParcela(inst: Instance): boolean
	return inst:IsA("Model") and string.match(inst.Name, ParcelasUtil.PATRON_PARCELA) ~= nil
end

-- Lista ordenada de parcelas (Parcela_01, Parcela_02...) para que los informes sean estables.
function ParcelasUtil.parcelas(): { Model }
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	local carpeta = mapa and mapa:FindFirstChild("Parcelas")
	local lista: { Model } = {}
	if not carpeta then
		return lista
	end
	for _, hijo in ipairs(carpeta:GetChildren()) do
		if ParcelasUtil.esParcela(hijo) then
			table.insert(lista, hijo :: Model)
		end
	end
	table.sort(lista, function(a, b)
		return a.Name < b.Name
	end)
	return lista
end

-- Cualquier pieza que cuelgue de un modelo blindado (ProteccionEstructuras) es intocable.
local function protegida(inst: Instance): boolean
	local actual: Instance? = inst
	while actual and actual ~= Workspace do
		if actual:IsA("Model") and actual:GetAttribute("Indestructible") == true then
			return true
		end
		actual = actual.Parent
	end
	return false
end

local function esCartel(inst: Instance): boolean
	if ParcelasUtil.NOMBRES_CARTEL[inst.Name] then
		return true
	end
	return inst:IsA("SurfaceGui") and string.find(string.lower(inst.Name), "parcela", 1, true) ~= nil
end

-- Marco (posicion + giro) y tamano del solar. Tras integrar la parcela ya no tiene "Suelo", asi que
-- se guardan en atributos para poder seguir localizando el solar (y para no perder su huella).
function ParcelasUtil.marcoDe(parcela: Model): (CFrame, Vector3)
	local suelo = parcela:FindFirstChild("Suelo")
	if suelo and suelo:IsA("BasePart") then
		return suelo.CFrame, suelo.Size
	end
	local marco = parcela:GetAttribute("Marco")
	local tamano = parcela:GetAttribute("Tamano")
	local cf: CFrame = if typeof(marco) == "CFrame" then marco else CFrame.new(parcela:GetPivot().Position)
	local tam: Vector3 = if typeof(tamano) == "Vector3" then tamano else Vector3.zero
	return cf, tam
end

local function borrar(inst: Instance): string?
	if not inst.Parent or protegida(inst) then
		return nil
	end
	local ruta = inst:GetFullName()
	inst:Destroy()
	return ruta
end

-- Quita los carteles de TODAS las parcelas (tambien de las ya construidas) y los CartelParcela /
-- LetreroParcela sueltos que hayan quedado fuera de la carpeta Parcelas. Devuelve las rutas borradas.
-- PosteCartel solo se borra DENTRO de una parcela: el mundo usa ese mismo nombre para sus carteles.
function ParcelasUtil.quitarCarteles(): { string }
	local borrados: { string } = {}

	for _, parcela in ipairs(ParcelasUtil.parcelas()) do
		local candidatos: { Instance } = {}
		for _, d in ipairs(parcela:GetDescendants()) do
			if esCartel(d) then
				table.insert(candidatos, d)
			end
		end
		for _, d in ipairs(candidatos) do
			local ruta = borrar(d)
			if ruta then
				table.insert(borrados, ruta)
			end
		end
	end

	-- Restos reparentados fuera de Parcelas: solo los nombres inequivocos de parcela.
	local mapa = Workspace:FindFirstChild("MapaMedieval")
	if mapa then
		local candidatos: { Instance } = {}
		for _, d in ipairs(mapa:GetDescendants()) do
			if d.Name == "CartelParcela" or d.Name == "LetreroParcela" or d.Name == "TituloParcela" then
				table.insert(candidatos, d)
			end
		end
		for _, d in ipairs(candidatos) do
			local ruta = borrar(d)
			if ruta then
				table.insert(borrados, ruta)
			end
		end
	end

	return borrados
end

-- Una parcela esta ocupada si el flujo de construccion lo anoto (Libre = false / Estructura).
function ParcelasUtil.estaOcupada(parcela: Model): boolean
	return parcela:GetAttribute("Libre") == false or parcela:GetAttribute("Estructura") ~= nil
end

-- Parcela cuyo solar contiene el punto (x, z). `margen` permite encontrarla aunque el edificio
-- sobresalga un poco de la losa.
function ParcelasUtil.parcelaEn(x: number, z: number, margen: number?): Model?
	local extra = margen or 0
	for _, parcela in ipairs(ParcelasUtil.parcelas()) do
		local cf, tam = ParcelasUtil.marcoDe(parcela)
		if tam.X > 0 and tam.Z > 0 then
			local rel = cf:PointToObjectSpace(Vector3.new(x, cf.Position.Y, z))
			if math.abs(rel.X) <= tam.X / 2 + extra and math.abs(rel.Z) <= tam.Z / 2 + extra then
				return parcela
			end
		end
	end
	return nil
end

-- Parcela que ocupa un edificio: por el centro de su caja envolvente y, si no hay losa, por cercania
-- al marco guardado en la parcela (24 studs como maximo). El respaldo solo acepta una parcela que ya
-- tenga anotado este edificio en `Estructura`: asi una choza en la hierba no se apropiada de un solar.
function ParcelasUtil.parcelaDe(edificio: Model): Model?
	local p = edificio:GetBoundingBox().Position
	local parcela = ParcelasUtil.parcelaEn(p.X, p.Z, 6)
	if parcela then
		return parcela
	end
	local mejor: Model? = nil
	local mejorDist = 24
	for _, otra in ipairs(ParcelasUtil.parcelas()) do
		if otra:GetAttribute("Estructura") == edificio.Name then
			local cf = ParcelasUtil.marcoDe(otra)
			local d = (cf.Position - p).Magnitude
			if d < mejorDist then
				mejor = otra
				mejorDist = d
			end
		end
	end
	return mejor
end

-- Integra una parcela ocupada: retira carteles y base sobrante, conserva el marco y deja constancia
-- de que ya esta integrada. `edificio` no se mueve: solo sirve para dar contexto en el informe.
function ParcelasUtil.integrar(parcela: Model): InformeIntegracion
	local informe: InformeIntegracion = {
		parcela = parcela.Name,
		baseRetirada = 0,
		cartelesRetirados = 0,
		yaIntegrada = parcela:GetAttribute("Integrada") == true,
	}

	local cf, tam = ParcelasUtil.marcoDe(parcela)
	if tam.X > 0 and tam.Z > 0 then
		parcela:SetAttribute("Marco", cf)
		parcela:SetAttribute("Tamano", tam)
	end

	-- 1. Carteles de la parcela (por si se integro una parcela recien construida sin limpieza global)
	for _, d in ipairs(parcela:GetDescendants()) do
		if esCartel(d) and borrar(d) then
			informe.cartelesRetirados += 1
		end
	end

	-- 2. Base sobrante: losa, bordillos y mojones (nunca piezas protegidas)
	local bases: { Instance } = {}
	for _, d in ipairs(parcela:GetDescendants()) do
		if d:IsA("BasePart") and ParcelasUtil.NOMBRES_BASE[d.Name] == true then
			table.insert(bases, d)
		end
	end
	for _, d in ipairs(bases) do
		if borrar(d) then
			informe.baseRetirada += 1
		end
	end

	-- 3. Estado: ocupada, integrada y sin superficie propia (el suelo es el terreno del mapa).
	parcela:SetAttribute("Libre", false)
	parcela:SetAttribute("Integrada", true)
	parcela:SetAttribute("Superficie", "Terreno")
	return informe
end

-- Pasada completa e idempotente para el final de una construccion/integracion:
--   1) quita todos los carteles de parcela (tambien en parcelas ya construidas)
--   2) integra las parcelas ocupadas que aun conserven su base
function ParcelasUtil.limpiarTodo(): { carteles: { string }, integradas: { InformeIntegracion } }
	local carteles = ParcelasUtil.quitarCarteles()
	local integradas: { InformeIntegracion } = {}
	for _, parcela in ipairs(ParcelasUtil.parcelas()) do
		if ParcelasUtil.estaOcupada(parcela) and parcela:GetAttribute("Integrada") ~= true then
			table.insert(integradas, ParcelasUtil.integrar(parcela))
		end
	end
	return { carteles = carteles, integradas = integradas }
end

return ParcelasUtil
