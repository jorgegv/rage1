_[English version](../TUT070-MAP.md)_

# Diseñar el mapa y moverse entre pantallas

Tenemos un dormitorio amueblado con una puerta, pero la puerta no lleva a
ninguna parte.  En este capítulo construimos el resto de la casa: el
pasillo, el salón y el jardín, y hacemos que las puertas lleven a Marcos de
una pantalla a la siguiente.

## El mapa en RAGE1

En RAGE1 no hay una cuadrícula de mapa: el mapa es simplemente el conjunto
de pantallas del juego, y las pantallas las conectamos nosotros, puerta a
puerta.  Cada puerta necesita dos cosas:

- una **hotzone** en la pantalla: un rectángulo que hace algo cuando el
  héroe entra en él.  Una hotzone no se dibuja: es solo una zona de la
  pantalla;
- una **regla** que dice qué pasa entonces: aquí, llevar al héroe a otra
  pantalla.

Así que el mapa puede tener la forma que queramos, siempre que conectemos
bien todas las puertas.  (Hay otra forma, que veremos al final de este
capítulo: dibujar todo el mapa como una sola imagen y dejar que una
herramienta, mapgen, haga las pantallas y conecte las puertas por
nosotros.)  Este es nuestro mapa, del [capítulo 3](TUT030-STORY.md):

```
+---------------+---------------+
|   Bedroom     |   Hallway     |
|   (start)     |   ball        |
|   toy places  |   ghost       |
|               >               |
+---------------+-------v-------+
|   Garden      |   LivingRoom  |
|   shovel      <   truck       |
|   2 bees      |   ghost       |
|   trees       |               |
+---------------+---------------+
```

El dormitorio y el jardín tienen una puerta cada uno; el pasillo y el salón
tienen dos.  Las flechas muestran el paso por cada puerta de una pantalla a
la siguiente, y hay una puerta de vuelta en el otro lado.

## Las otras tres pantallas

Las tres pantallas nuevas se construyen como el dormitorio de los capítulos
anteriores: un título, paredes dibujadas con líneas `SCREEN_DATA`, el suelo
y algunos obstáculos.  El juego del tutorial las tiene en
`games/tutorial/game_data/map/`, pero también tienen los juguetes y los
enemigos, que todavía no hemos definido.  Así que cópialas, y después borra
de cada una sus líneas `ITEM` y `ENEMY` (las volveremos a añadir en los
capítulos [8](TUT080-ENEMIES.md) y [9](TUT090-INVENTORY.md)):

```
cp rage1/games/tutorial/game_data/map/Hallway.gdata game_data/map/
cp rage1/games/tutorial/game_data/map/LivingRoom.gdata game_data/map/
cp rage1/games/tutorial/game_data/map/Garden.gdata game_data/map/
```

Este es el pasillo, `game_data/map/Hallway.gdata`, una vez borradas sus
líneas `ITEM` y `ENEMY`:

```
// the hallway: the ball, and a ghost floating up and down
BEGIN_SCREEN
	NAME		Hallway
	TITLE		"THE HALLWAY"
	HERO		STARTUP_XPOS=56 STARTUP_YPOS=88

	// door west, to Bedroom; door south, to LivingRoom
	HOTZONE		NAME=DoorWest	X=8 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
	HOTZONE		NAME=DoorSouth	X=104 Y=160 PIX_WIDTH=64 PIX_HEIGHT=8

	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20

	DEFINE		NAME=Wall	DIGRAPH=WW	BTILE=Wall	TYPE=OBSTACLE
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                    WWWWWWWWWWWW                    WWWW"
	SCREEN_DATA	"WWWW                    WWWWWWWWWWWW                    WWWW"
	SCREEN_DATA	"                            WWWW                        WWWW"
	SCREEN_DATA	"                            WWWW                        WWWW"
	SCREEN_DATA	"                            WWWW                        WWWW"
	SCREEN_DATA	"                            WWWW                        WWWW"
	SCREEN_DATA	"WWWW                    WWWWWWWWWWWW                    WWWW"
	SCREEN_DATA	"WWWW                    WWWWWWWWWWWW                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWW                WWWWWWWWWWWWWWWWWWWW"
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWW                WWWWWWWWWWWWWWWWWWWW"
END_SCREEN
```

Tiene una puerta en la pared izquierda, al dormitorio, y otra más ancha en
la pared de abajo, al salón; las paredes del centro son una columna, un
obstáculo que hay que rodear.  Cuando Marcos entra en el pasillo, aparece
donde le pone la puerta (ver más abajo), no en la posición de la línea
`HERO`: esa es donde vuelve a aparecer si pierde una vida en esta pantalla,
así que todas las pantallas necesitan una (ver el [capítulo
8](TUT080-ENEMIES.md)).

El salón es el mismo tipo de pantalla, con una puerta arriba y otra a la
izquierda.  El jardín no tiene motas en el suelo; en su lugar, tiene tres
árboles, el BTile `Tree` que definimos en el [capítulo
anterior](TUT060-BTILES.md):

```
	OBSTACLE	NAME=Tree1	BTILE=Tree	ROW=4 COL=12
	OBSTACLE	NAME=Tree2	BTILE=Tree	ROW=14 COL=18
	OBSTACLE	NAME=Tree3	BTILE=Tree	ROW=13 COL=8
```

## Las puertas: hotzones

Cada puerta del pasillo tiene una línea `HOTZONE`.  Una hotzone tiene un
`NAME` en su pantalla (las reglas se refieren a ella con este nombre), una
posición y un tamaño.  Sin nada más, está siempre activa.  La posición
y el tamaño se pueden dar en celdas (`ROW`, `COL`, `WIDTH`, `HEIGHT`) o,
como aquí, en píxeles (`X`, `Y`, `PIX_WIDTH`, `PIX_HEIGHT`), sobre toda la
pantalla del Spectrum, como la posición inicial del héroe.

El héroe no puede salir de la zona de juego, así que cada hotzone es una
tira estrecha en el borde de la zona de juego, en el hueco de la pared.
Para la puerta de la izquierda del pasillo, el hueco está en las filas 9 a
12 de la pantalla (las líneas `SCREEN_DATA` 9 a 12, ya que la zona de juego
empieza en la fila 1), es decir, en los píxeles 72 a 103.  Así que la
hotzone empieza en `X=8` (la columna 1, la primera columna de la zona de
juego), `Y=72`, y mide 8 píxeles de ancho y 32 de alto.  La puerta de abajo
es igual, en la última fila de la zona de juego: la fila 20, `Y=160`.

El dormitorio también necesita una hotzone para su puerta.  Añádela a
`game_data/map/Bedroom.gdata`, antes de la línea `BACKGROUND`:

```
	// door east, to Hallway
	HOTZONE		NAME=DoorEast	X=240 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
```

Está en la columna 30, la última de la zona de juego: `X=240`.

## Las puertas: reglas

Ahora, las reglas.  Las reglas son el lenguaje de scripting de RAGE1: cada
regla dice **cuándo** se comprueba, qué **comprueba**, y qué **hace** si se
cumplen todas sus condiciones.  Van en ficheros `.gdata` en un directorio
nuevo, `game_data/flow/`, y yo pongo las reglas de cada pantalla en un
fichero con su nombre.  Crea el directorio:

```
mkdir game_data/flow
```

y la regla de la puerta del dormitorio, en `game_data/flow/Bedroom.gdata`:

```
// doors
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorEast
	DO	WARP_TO_SCREEN DEST_SCREEN=Hallway DEST_HERO_X=24
END_RULE
```

- `SCREEN`: la pantalla donde se usa la regla.  El motor solo comprueba
  las reglas de la pantalla donde está el héroe.
- `WHEN`: cuándo se comprueba la regla.  `GAME_LOOP` es en cada iteración
  del bucle del juego, muchas veces por segundo.  Cuidado con estas reglas:
  cuantas más haya, más lento va el juego.  Las puertas son su uso típico.
- `CHECK`: la condición: `HERO_OVER_HOTZONE DoorEast` se cumple cuando
  cualquier parte de Marcos está encima de la hotzone `DoorEast` de esta
  pantalla.  Una regla puede tener varias líneas `CHECK`, y entonces todas
  tienen que cumplirse.
- `DO`: la acción: `WARP_TO_SCREEN` lleva al héroe a la pantalla
  `DEST_SCREEN`.  `DEST_HERO_X` y `DEST_HERO_Y` son su nueva posición; si
  no se da una de ellas, esa coordenada se queda como estaba.  Una regla
  puede tener varias líneas `DO`.

Así que cuando Marcos entra por la puerta del dormitorio, aparece en el
pasillo en `X=24`, justo al otro lado de su puerta izquierda, a la misma
altura.  Ten cuidado de no poner al héroe encima de una hotzone de la
pantalla de destino: lo mandaría a otro sitio enseguida.  Aquí, `X=24` deja
una celda entre Marcos y la hotzone `DoorWest` del pasillo, que termina en
el píxel 15.

Las demás pantallas tienen el mismo tipo de reglas.
`game_data/flow/Hallway.gdata`:

```
// doors
BEGIN_RULE
	SCREEN	Hallway
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorWest
	DO	WARP_TO_SCREEN DEST_SCREEN=Bedroom DEST_HERO_X=208
END_RULE

BEGIN_RULE
	SCREEN	Hallway
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorSouth
	DO	WARP_TO_SCREEN DEST_SCREEN=LivingRoom DEST_HERO_Y=24
END_RULE
```

`game_data/flow/LivingRoom.gdata`:

```
// doors
BEGIN_RULE
	SCREEN	LivingRoom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorNorth
	DO	WARP_TO_SCREEN DEST_SCREEN=Hallway DEST_HERO_Y=128
END_RULE

BEGIN_RULE
	SCREEN	LivingRoom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorWest
	DO	WARP_TO_SCREEN DEST_SCREEN=Garden DEST_HERO_X=208
END_RULE
```

y `game_data/flow/Garden.gdata`:

```
// doors
BEGIN_RULE
	SCREEN	Garden
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorEast
	DO	WARP_TO_SCREEN DEST_SCREEN=LivingRoom DEST_HERO_X=24
END_RULE
```

Yendo hacia el oeste, el héroe aparece en `X=208`, cerca de la pared
derecha (mide 16 píxeles de ancho); yendo hacia el sur, en `Y=24`, debajo
de la pared de arriba, y yendo hacia el norte en `Y=128`, encima de la
pared de abajo (mide 24 píxeles de alto).

Estas son nuestras primeras reglas; habrá muchas más en los siguientes
capítulos.  Las reglas, sus condiciones y sus acciones están en
[Reglas](../../manual/es/11-RULES.md), en el manual, con [la receta para las
puertas](../../manual/es/11-RULES.md#ir-de-una-pantalla-a-la-siguiente-y-volver).

## Explorar la casa

Compila y ejecuta el juego una vez más:

```
make build
make run
```

Marcos ya puede recorrer toda la casa: por la puerta de la derecha del
dormitorio al pasillo, abajo al salón, a la izquierda al jardín, y vuelta.
Las puertas de los lados miden 32 píxeles de alto, y Marcos 24: tiene que
estar bien delante de una puerta para cruzarla, o la pared le para.  Este
es el pasillo, justo después de entrar desde el dormitorio:

![El pasillo](../img/070-hallway.png)

## La otra forma: generar el mapa con mapgen

Hemos construido nuestras cuatro pantallas a mano: las paredes con líneas
`SCREEN_DATA`, los muebles con líneas `OBSTACLE`, y para cada puerta dos
hotzones, una a cada lado, y una regla para cada hotzone, con sus
coordenadas calculadas una a una.  Para cuatro pantallas está bien, y es la
mejor forma de aprender qué hace cada línea.  Pero un juego con veinte o
cincuenta pantallas necesita cientos de estas líneas, y todas tienen que
cuadrar: si mueves una puerta, sus dos hotzones y sus dos reglas tienen que
moverse con ella.

RAGE1 tiene una herramienta para esto: **mapgen** (`tools/mapgen.pl`).
Dibujamos todo el mapa como una sola imagen PNG, con todas las pantallas
una al lado de otra, y mapgen escribe por nosotros los ficheros `.gdata` de
las pantallas:

- los BTiles de cada pantalla, que encuentra en la imagen;
- una hotzone a cada lado de cada puerta entre dos pantallas vecinas;
- las reglas que llevan al héroe por cada puerta a la pantalla de al lado.

mapgen escribe ficheros `.gdata` normales, como los nuestros, así que las
dos formas hacen el mismo tipo de juego.  Mi consejo: con 3 o 4 pantallas,
defínelas a mano, como hemos hecho; con más, usa mapgen.  Nuestro juego se
queda con sus pantallas hechas a mano, pero tiene todos los ficheros
necesarios para hacer la misma casa con mapgen, así que vamos a probarlo.
El manual explica mapgen en [Dibujar el mapa con
MAPGEN](../../manual/es/15-MAPGEN.md).

### Los BTiles: ficheros TILEDEF

mapgen reconoce los BTiles del mapa por sus gráficos, así que necesita los
ficheros PNG de los BTiles, y para cada uno un fichero TILEDEF: un fichero
con el mismo nombre y la extensión `.tiledef`, en el mismo directorio, que
enumera sus BTiles, uno por línea.  Estos son los nuestros,
`game_data/png/house.tiledef`:

```
# the BTiles of house.png, for mapgen (doc/design/MAPGEN.md):
# name, row, column, width and height (in cells, from 0), and type
Wall	0 0 2 2 obstacle
Tree	0 6 2 3 obstacle
```

y `game_data/png/tiles.tiledef`:

```
# the BTiles of tiles.png, for mapgen (doc/design/MAPGEN.md):
# name, row, column, width and height (in cells, from 0), and type
Table		0 12 4 3 obstacle
ChairRight	0 16 2 2 obstacle
ChairLeft	0 18 2 2 obstacle
Bed		4 0 5 3 obstacle
```

Cada línea tiene el nombre de un BTile, su posición en el fichero PNG (fila
y columna) y su tamaño (ancho y alto), todo en celdas y contando desde 0, y
su tipo (`obstacle`, `decoration`, `item`...).  Así, `Bed 4 0 5 3
obstacle` son las 5 x 3 celdas desde la fila 4, columna 0 de `tiles.png`:
el mismo rectángulo que la línea `PNG_DATA` de nuestro BTile `Bed`
(`XPOS=0 YPOS=32 WIDTH=40 HEIGHT=24`), contado en celdas.  Las líneas que
empiezan por `#` son comentarios.

mapgen solo busca BTiles enteros cuando tienen 6 celdas o más (aquí, la
cama, la mesa y el árbol).  Los más pequeños, como nuestro ladrillo de 2 x
2 y las sillas, los coloca celda a celda, como obstáculos de 1 x 1 celdas
recortados del fichero PNG.  Eso solo vale para los BTiles `obstacle`: los
de los demás tipos (`decoration`, `item`, `crumb` y `harmful`) mapgen los
busca enteros sea cual sea su tamaño, para que conserven su tipo.

### El mapa

El mapa es un fichero PNG con todas las pantallas, cada una exactamente
del tamaño de la zona de juego (30 x 20 celdas: 240 x 160 píxeles), una al
lado de otra como en el juego.  Nuestra casa son 2 x 2 pantallas, así que
su mapa, `game_data/png/map.png`, mide 480 x 320 píxeles:

![map.png](../../../games/tutorial/game_data/png/map.png)

Se dibuja copiando y pegando los BTiles desde sus ficheros PNG, en un
editor de imágenes con una cuadrícula de 8 x 8 píxeles: cada BTile tiene
que pegarse sobre la cuadrícula, y no se puede dibujar nada más, o mapgen
no lo reconocerá.  El espacio vacío es negro.  Con muchas pantallas, el
editor de mapas gratuito [Tiled](https://www.mapeditor.org/) lo hace mucho
más fácil: el manual explica [cómo dibujar el mapa con
él](../../manual/es/15-MAPGEN.md#dibujar-el-mapa-con-tiled).

Las puertas son simplemente huecos en las paredes: con la opción
`--auto-hotzones`, mapgen busca huecos negros que crucen el borde entre dos
pantallas, y hace una puerta de cada uno.  (La otra forma es dibujar cada
puerta en el mapa como un rectángulo verde, `00FF00`, que cruce el borde:
ver [el manual](../../manual/es/15-MAPGEN.md#puertas-que-dibujas-tú).)

El mapa no tiene suelo: las motas del suelo las reparte al azar una línea
`BACKGROUND`, que mapgen no puede sacar de una imagen, y en el mapa además
taparían los huecos de las puertas.  El suelo lo añadiremos después.

### Las pantallas: el fichero MAPDEF

Los nombres, los títulos y las posiciones iniciales del héroe de las
pantallas van en un fichero MAPDEF, con el nombre del mapa y la extensión
`.mapdef`: `game_data/png/map.mapdef`:

```
# the screens of map.png, for mapgen (doc/design/MAPGEN.md): row and column of the
# screen in the map (from 0), and its settings (an _ in the title is a space)
0 0 name=Bedroom title=MARCOS'S_BEDROOM hero.startup_xpos=120 hero.startup_ypos=88
0 1 name=Hallway title=THE_HALLWAY hero.startup_xpos=56 hero.startup_ypos=88
1 0 name=Garden title=THE_GARDEN hero.startup_xpos=120 hero.startup_ypos=88
1 1 name=LivingRoom title=THE_LIVING_ROOM hero.startup_xpos=120 hero.startup_ypos=88
```

Cada línea da la fila y la columna de una pantalla en el mapa, contando
desde 0, y después sus valores: `name`, `title` (con `_` en lugar de los
espacios, ya que los espacios separan los valores), y `hero.startup_xpos` y
`hero.startup_ypos`, que se convierten en su línea `HERO`.  Una pantalla
que no está en el fichero recibe un nombre hecho con su fila y su columna,
como `AutoScreen_001_000`.

### Ejecutar mapgen

Copia los cuatro ficheros a tu juego:

```
cp rage1/games/tutorial/game_data/png/house.tiledef game_data/png/
cp rage1/games/tutorial/game_data/png/tiles.tiledef game_data/png/
cp rage1/games/tutorial/game_data/png/map.png game_data/png/
cp rage1/games/tutorial/game_data/png/map.mapdef game_data/png/
```

y ejecuta mapgen en el directorio del juego (es un solo comando):

```
rage1/tools/mapgen.pl --screen-cols 30 --screen-rows 20 \
	--game-area-top 1 --game-area-left 1 \
	--hero-sprite-width 16 --hero-sprite-height 24 \
	--auto-hotzones --generate-check-map \
	--game-data-dir mapgen_data \
	game_data/png/house.png game_data/png/tiles.png game_data/png/map.png
```

- `--screen-cols` y `--screen-rows`: el tamaño de una pantalla, en celdas:
  nuestra zona de juego.
- `--game-area-top` y `--game-area-left`: la celda de arriba a la izquierda
  de la zona de juego, porque las posiciones de los ficheros `.gdata` son
  sobre toda la pantalla del Spectrum, como en los nuestros.
- `--hero-sprite-width` y `--hero-sprite-height`: el tamaño de Marcos, en
  píxeles, para que mapgen lo ponga, al otro lado de una puerta, justo
  fuera de su hotzone.
- `--auto-hotzones`: buscar las puertas, como hemos visto.
- `--generate-check-map`: dibujar un mapa de comprobación, que veremos más
  abajo.
- `--game-data-dir`: dónde escribir los ficheros, en los directorios `map`,
  `flow`, `btiles` y `check` que hay dentro.  Aquí es un directorio nuevo,
  `mapgen_data`, porque mapgen sobrescribiría nuestros propios
  `map/Bedroom.gdata` y `flow/Bedroom.gdata`, y los demás.
- Después, los ficheros PNG: los que tienen fichero TILEDEF son de BTiles,
  y el que no lo tiene es el mapa.

mapgen cuenta lo que encuentra y lo que escribe:

```
...
Warning: color #000000 (BLACK)  detected but ignored
...
-- Screen (0,0): matched 2 BTILEs, 184 tiny 1x1 BTILEs
-- Screen (0,1): matched 0 BTILEs, 192 tiny 1x1 BTILEs
-- Screen (1,0): matched 3 BTILEs, 176 tiny 1x1 BTILEs
-- Screen (1,1): matched 0 BTILEs, 172 tiny 1x1 BTILEs
Adding automatic HOTZONEs...
Scanning HOTZONEs...
-- Identified 3 global HOTZONEs
-- 3 HOTZONEs were split between screens
-- 6 HOTZONEs were identified
Generating Check-Map file...
-- Check-Map file mapgen_data/check/map-check-map.png was created
Generating Screen GDATA files...
-- File mapgen_data/map/Bedroom.gdata for screen 'Bedroom' was created
-- File mapgen_data/map/Garden.gdata for screen 'Garden' was created
-- File mapgen_data/map/Hallway.gdata for screen 'Hallway' was created
-- File mapgen_data/map/LivingRoom.gdata for screen 'LivingRoom' was created
Generating BTile GDATA files...
-- File mapgen_data/btiles/auto_house_r0_cell_r000c000.gdata for BTILE 'house_r0_cell_r000c000' was created
-- File mapgen_data/btiles/auto_house_r0_Tree.gdata for BTILE 'house_r0_Tree' was created
...
-- File mapgen_data/btiles/auto_tiles_r0_Bed.gdata for BTILE 'tiles_r0_Bed' was created
Generating Flow GDATA files...
-- File mapgen_data/flow/Bedroom.gdata: for screen 'Bedroom' was created
-- File mapgen_data/flow/Garden.gdata: for screen 'Garden' was created
-- File mapgen_data/flow/Hallway.gdata: for screen 'Hallway' was created
-- File mapgen_data/flow/LivingRoom.gdata: for screen 'LivingRoom' was created
MAPGEN Execution successful!
```

(Los `...` son líneas que aquí se omiten.)  El aviso, que sale 8 veces, no
hace ningún daño: viene de la burbuja de `house.png`, una celda con tres
colores, que es un sprite y no un BTile; mapgen lee igualmente todas las
celdas de los ficheros PNG.  Las 3 puertas de la casa hacen 6 hotzones, una
a cada lado de cada puerta.

### Lo que hace mapgen

Este es el principio y el final de `mapgen_data/map/Hallway.gdata`:

```
BEGIN_SCREEN
	NAME	Hallway
	HERO	STARTUP_XPOS=56 STARTUP_YPOS=88
	TITLE	"THE HALLWAY"
	OBSTACLE	NAME=GeneratedBTile_0	BTILE=house_r0_cell_r000c000	ROW=1 COL=1 ACTIVE=1 CAN_CHANGE_STATE=0
	OBSTACLE	NAME=GeneratedBTile_1	BTILE=house_r0_cell_r000c000	ROW=1 COL=2 ACTIVE=1 CAN_CHANGE_STATE=0
	...
	OBSTACLE	NAME=GeneratedBTile_191	BTILE=house_r0_cell_r000c000	ROW=20 COL=30 ACTIVE=1 CAN_CHANGE_STATE=0
	HOTZONE	NAME=GeneratedHotzone_0	X=8 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
	HOTZONE	NAME=GeneratedHotzone_1	X=104 Y=160 PIX_WIDTH=64 PIX_HEIGHT=8
END_SCREEN
```

Las paredes son 192 líneas `OBSTACLE`, una por celda, todas con el BTile
`house_r0_cell_r000c000`: la primera celda de `house.png`, que es la
primera celda del ladrillo (los nombres de los BTiles generados empiezan
con el nombre de su fichero PNG).  Y las dos hotzones son exactamente
nuestras `DoorWest` y `DoorSouth`, con la misma posición y el mismo tamaño,
que antes en este capítulo calculamos a mano.

`mapgen_data/flow/Hallway.gdata` tiene las reglas de las dos puertas:

```
// Hotzone 'GeneratedHotzone_0' screen-warp rule
BEGIN_RULE
	SCREEN	Hallway
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE GeneratedHotzone_0
	DO	WARP_TO_SCREEN DEST_SCREEN=Bedroom DEST_HERO_X=224
END_RULE

// Hotzone 'GeneratedHotzone_1' screen-warp rule
BEGIN_RULE
	SCREEN	Hallway
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE GeneratedHotzone_1
	DO	WARP_TO_SCREEN DEST_SCREEN=LivingRoom DEST_HERO_Y=16
END_RULE
```

Son nuestras reglas, pero mapgen calcula dónde aparece Marcos: yendo hacia
el oeste, en `X=224`, para que su lado derecho (224 + 16 = 240) toque la
hotzone de la puerta del dormitorio, que empieza en `X=240`; yendo hacia el
sur, en `Y=16`, justo debajo de la hotzone de la puerta del salón (de 8 a
15).  Nosotros elegimos 208 y 24, una celda más adentro; las dos funcionan.

Y este es el mapa de comprobación, `mapgen_data/check/map-check-map.png`:
los BTiles que mapgen ha reconocido salen rodeados en rojo, y las hotzones
en verde.  Cada puerta son dos hotzones, una a cada lado del borde:

![El mapa de comprobación](../img/070-mapgen-check-map.png)

Es la forma más rápida de comprobar que cada puerta tiene sus hotzones.  En
cuanto a los BTiles, mapgen tiene que reconocer todas las celdas del mapa:
si una celda no está en ningún fichero PNG de BTiles (por ejemplo, un píxel
perdido, o un BTile pegado fuera de la cuadrícula), se para y dice dónde
está, p. ej.:

```
** Error: The following main map cells (row,col) could not be identified as BTILEs:
  Cell (7,7) (pixel x=56,y=56) matches no BTILE
```

### Usar los ficheros generados

En un juego hecho con mapgen, los ficheros van directamente al juego, con
`--game-data-dir game_data`, y cada vez que el mapa cambia volvemos a
ejecutar mapgen, que los vuelve a escribir.  Así que los ficheros generados
no se editan nunca a mano: lo que el mapa no tiene va en otros ficheros.

- Los BTiles: mapgen escribe los suyos (`btiles/auto_*.gdata`), así que
  nuestros BTiles hechos a mano que sustituye sobran y hay que quitarlos:
  `Bed`, `Table`, `ChairRight` y `ChairLeft` (todo `Furniture.gdata`),
  `Tree` (todo `Garden.gdata`) y `Wall` (en `House.gdata`, que se queda
  con `Floor`).
- Las reglas: mapgen solo escribe los ficheros de flow con el nombre de las
  pantallas, como `flow/Hallway.gdata`, así que nuestras propias reglas van
  en otros ficheros de flow.
- Lo que añadimos a las pantallas, como el suelo: un bloque `PATCH_SCREEN`
  añade líneas a una pantalla que está definida en otro fichero (lo
  volveremos a usar en el [capítulo 13](TUT130-BUILD128.md)).  Sus ficheros
  van en el directorio `game_data/patches/map/`.  Para el suelo, un fichero
  `game_data/patches/map/Floor.gdata` con:

  ```
  // the floor speckles of the rooms, which the map does not have
  PATCH_SCREEN NAME=Bedroom
  	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20
  END_SCREEN

  PATCH_SCREEN NAME=Hallway
  	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20
  END_SCREEN

  PATCH_SCREEN NAME=LivingRoom
  	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20
  END_SCREEN
  ```

  Los enemigos y los objetos de los siguientes capítulos irían también en
  parches (ver [`PATCH_SCREEN`](../../manual/es/03-GDATA-FILES.md#patch_screen) en el
  manual).

He compilado una copia de nuestro juego de esta forma: las pantallas y las
reglas de las puertas hechas por mapgen, más este parche del suelo.  Marcos
cruza todas las puertas, en los dos sentidos, como en nuestro juego; aquí
acaba de volver al salón desde el jardín:

![El salón de la casa generada](../img/070-mapgen-livingroom.png)

El precio es la memoria.  Las paredes generadas son un `OBSTACLE` por
celda, donde las nuestras son uno por ladrillo de 2 x 2 celdas, y esa copia
del juego necesitaba 3286 bytes más que el nuestro (`make mem`, del
[capítulo 2](TUT020-SKELETON.md)).  La opción `--coalesce-tiny-btiles` junta
esas celdas de 1 x 1 en BTiles más grandes: con ella, el dormitorio tiene
15 líneas `OBSTACLE` en lugar de 186, y la copia necesitaba 1477 bytes más
que el nuestro.

RAGE1 también tiene un juego de prueba hecho con mapgen, `games/mapgen`,
con un mapa de 3 x 2 pantallas: `make build-mapgen`, en el directorio de
RAGE1, ejecuta mapgen sobre él y lo compila.

La casa está lista, pero es demasiado tranquila.  En el siguiente capítulo
traemos a los fantasmas y a las abejas.
