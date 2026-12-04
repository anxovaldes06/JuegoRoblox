--!strict
-- Comercio (ReplicatedStorage.Comercio): precio de venta de los materiales de recoleccion en el Mercader y
-- metadatos para la interfaz (nombre visible y descripcion). Es la unica fuente de verdad de los precios de
-- VENTA: SistemaEconomia los aplica y el MenuNPCs solo los muestra.
-- Lo que el Mercader NO compra: herramientas (Pico, Linterna, Pipa, Flauta), armas y armaduras (esas se
-- funden/forjan en la Herreria) ni objetos unicos (maza).
--
-- Balance (2026-12-01): precio x1.2 respecto a la primera tienda y el LingoteHierro paga la fundicion
-- (40 + 25 = 65 de material) con un margen de 20 de oro por lingote.

export type MaterialVenta = {
	id: string, -- nombre del IntValue en Player.Perfil
	nombre: string, -- nombre visible
	precio: number, -- oro por unidad
	descripcion: string,
	orden: number,
}

local Comercio = {}

Comercio.VENTA = {
	{ id = "Tela", nombre = "Telaraña", precio = 35, orden = 1, descripcion = "Capullos de la Zona de Tela." },
	{ id = "Savia", nombre = "Savia", precio = 30, orden = 2, descripcion = "Resina de los árboles del bosque." },
	{ id = "Cuarzo", nombre = "Cuarzo", precio = 45, orden = 3, descripcion = "Cristal de las vetas de cuarzo." },
	{ id = "Carbon", nombre = "Carbón", precio = 25, orden = 4, descripcion = "Combustible del horno de la Herrería." },
	{ id = "Hierro", nombre = "Mena de Hierro", precio = 40, orden = 5, descripcion = "Se funde con Carbón en el horno [E]." },
	{ id = "LingoteHierro", nombre = "Lingote de Hierro", precio = 85, orden = 6, descripcion = "1 Hierro + 1 Carbón en el horno [E]." },
	-- (2026-12-05) Amatista de las Minas de Amatista (detras de la Mina de Hierro, zona de enemigos Nv 7)
	{ id = "Amatista", nombre = "Amatista", precio = 70, orden = 7, descripcion = "Cristal púrpura de las Minas de Amatista." },
} :: { MaterialVenta }

local POR_ID: { [string]: MaterialVenta } = {}
for _, m in ipairs(Comercio.VENTA) do
	POR_ID[m.id] = m
end
Comercio.POR_ID = POR_ID

function Comercio.materialVenta(id: string): MaterialVenta?
	return POR_ID[id]
end

function Comercio.precioVenta(id: string): number?
	local m = POR_ID[id]
	return if m then m.precio else nil
end

return Comercio
