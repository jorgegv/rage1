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
bien todas las puertas.  Este es nuestro mapa, del [capítulo
3](TUT030-STORY.md):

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
	HERO		STARTUP_XPOS=120 STARTUP_YPOS=88

	// door west, to Bedroom; door south, to LivingRoom
	HOTZONE		NAME=DoorWest	X=8 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32 ACTIVE=1
	HOTZONE		NAME=DoorSouth	X=104 Y=160 PIX_WIDTH=64 PIX_HEIGHT=8 ACTIVE=1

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
posición y un tamaño, y `ACTIVE=1`: está activa desde el principio de la
partida.  La posición y el tamaño se pueden dar en celdas (`ROW`, `COL`,
`WIDTH`, `HEIGHT`) o, como aquí, en píxeles (`X`, `Y`, `PIX_WIDTH`,
`PIX_HEIGHT`), sobre toda la pantalla del Spectrum, como la posición
inicial del héroe.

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
	HOTZONE		NAME=DoorEast	X=240 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32 ACTIVE=1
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
[DATAGEN.md](../../DATAGEN.md), sección "FLOWGEN", y la receta para las
puertas en [RECIPES.md](../../RECIPES.md), sección "Jumping from one screen
to another".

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

La casa está lista, pero es demasiado tranquila.  En el siguiente capítulo
traemos a los fantasmas y a las abejas.
