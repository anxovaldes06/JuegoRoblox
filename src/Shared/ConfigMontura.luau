--!strict
-- ConfigMontura (ReplicatedStorage.ConfigMontura): configuracion compartida (servidor y cliente) de la
-- MONTURA del jugador: su caballo, que se invoca y se guarda con la tecla [V] (o el boton tactil Montura).
-- (No confundir con las MASCOTAS: ver ReplicatedStorage.Mascotas y la ranura AM1 de la mochila.)
--
--   * El jugador compra su caballo en el establo, al Caballero Jinete (SistemaMontura):
--     Perfil.TieneMontura = 1 y atributo TieneMontura (bool) del Player.
--   * SistemaMontura (servidor) valida, invoca el caballo junto al jugador, lo sienta y lo guarda;
--     ControlMontura (cliente) lo conduce: el caballo es del jugador en la red (SetNetworkOwner).
--   * El caballo es una copia de ServerStorage.PlantillaCaballo (el del establo) a la escala ALTURA_CABALLO.
--
-- Escala: ALTURA_CABALLO es el alto (studs) de la malla del caballo con la cabeza alzada. Un avatar R15 mide
-- ~5.5 studs; con 7.4 la silla queda a ~5.1 studs y la cabeza a 7.4 (proporcion real caballo/jinete ~1.35).
-- La usan ModeloJinete (caballo del establo, PlantillaCaballo y CaballoMontura del NPC) y SistemaMontura.

local ConfigMontura = {
	ALTURA_CABALLO = 7.4, -- alto de la malla del caballo (studs)
	ETIQUETA = "MonturaJugador", -- CollectionService: AnimacionCaballos anima sus patas
	-- (2026-12-05) 1000 Oro; el establo solo abre tras la mision del Jinete y el Mago (Perfil.MisionJineteMago = 4)
	-- (2026-12-09) Rebalanceo: 900 Oro (el Oro por baja de los enemigos Nv 6-7 baja ~30%; sigue costando ~4 bajas
	-- de Trol / Guardian mas lo ahorrado durante la mision)
	PRECIO_CABALLO = 900, -- Oro (Caballero Jinete)
	ENFRIAMIENTO = 1.75, -- s entre invocar y guardar (antispam)
	ALCANCE_JINETE = 18, -- studs al Caballero Jinete para usar su menu (igual que el resto de NPC)

	-- Velocidades (studs/s). El jugador a pie anda a 16: a caballo se va casi al doble al trote (WASD /
	-- joystick a fondo) y a casi el triple al galope (Shift, L3 o joystick a fondo TIEMPO_GALOPE s).
	VEL_PASO = 14,
	VEL_TROTE = 30,
	VEL_GALOPE = 44,
	TIEMPO_GALOPE = 1.1, -- s con el mando/joystick a tope antes de pasar solo a galope (movil / mando)
	ACELERACION = 32, -- studs/s^2
	FRENADO = 40,
	GIRO = 2.8, -- rad/s al paso
	GIRO_GALOPE = 1.6, -- rad/s a galope
	MARGEN_VELOCIDAD = 1.6, -- antitrampas del servidor: tolerancia sobre VEL_GALOPE
	-- (2026-12-05) Salto del caballo: Espacio / boton de saltar (ya NO baja del caballo; para bajar, V).
	-- Con la gravedad por defecto (196.2) 56 studs/s levantan el caballo ~8 studs (antes 42: ~4.5).
	VEL_SALTO = 56, -- studs/s hacia arriba al despegar
	ENFRIAMIENTO_SALTO = 0.5, -- s tras caer antes de poder volver a saltar
	AGACHE_SALTO = 0.7, -- studs que baja el cuerpo al tomar impulso y al amortiguar la caida
	TIEMPO_AGACHE = 0.14, -- s agachandose antes de despegar
	TIEMPO_AMORTIGUAR = 0.3, -- s que dura la amortiguacion al caer

	-- Atributos del Player (los publica el servidor)
	ATRIBUTO_MONTADO = "Montado", -- true mientras va a caballo (AnimacionJugadores pone la pose de jinete)
	ATRIBUTO_TIENE = "TieneMontura", -- true si ya compro su caballo
	ATRIBUTO_LISTA_EN = "MonturaListaEn", -- GetServerTimeNow() en que se puede volver a pulsar V
}

return ConfigMontura
