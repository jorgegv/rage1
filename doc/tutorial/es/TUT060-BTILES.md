_[English version](../TUT060-BTILES.md)_

# Crear los decorados

Nuestro dormitorio tiene un título, pero nada más.  En este capítulo
dibujamos las paredes de la casa, los muebles y los árboles del jardín, y
amueblamos el dormitorio con ellos.

## BTiles

Todo lo que hay en una pantalla y no se mueve es un **BTile** (un "big
tile", un tile grande): un gráfico hecho de una o más celdas de carácter
(de 8 x 8 píxeles cada una), como el icono de vida del [capítulo
4](TUT040-HERO.md).  Un BTile se define una vez, y después se coloca en
tantas pantallas y tantas veces como queramos: nuestra casa tiene un solo
BTile de pared, que forma todas las paredes de las cuatro pantallas.

En una pantalla, un BTile se puede colocar como:

- un **obstáculo**: el héroe no puede atravesarlo, tiene que rodearlo (las
  paredes, los muebles, los árboles);
- un **decorado**: solo un dibujo, el héroe pasa por encima (usaremos
  algunos en el [capítulo 10](TUT100-RULES.md));
- el **fondo**: un BTile repetido sobre una parte de la pantalla, detrás de
  todo lo demás (el suelo).

## Dibujar BTiles en un fichero PNG

Como con el héroe, los gráficos de los BTiles salen de ficheros PNG.  Los
muebles y los juguetes están en `tiles.png`:

![tiles.png](../../../games/tutorial/game_data/png/tiles.png)

y el ladrillo de la pared, las motas del suelo, el icono de vida y el árbol
están en `house.png` (el último, sobre rojo, es la pompa que disparará
Marcos):

![house.png](../../../games/tutorial/game_data/png/house.png)

A diferencia de los sprites, los BTiles toman sus colores del fichero PNG.
El Spectrum da a cada celda de carácter dos colores, la tinta y el papel, y
RAGE1 los toma del PNG: en cada celda de 8 x 8, los dos colores usados
pasan a ser su tinta y su papel (se prefiere el negro como papel).  Así que
las reglas para dibujar un BTile son:

- usa solo los 15 colores del Spectrum: el negro (`000000`), los 7 colores
  normales, con cada componente RGB a `00` o `C0` (el rojo es `C00000`, el
  blanco `C0C0C0`), y los 7 brillantes, con cada componente a `00` o `FF`
  (el rojo brillante es `FF0000`).  Cualquier otro color se toma como el
  color del Spectrum más cercano.  Una celda tiene brillo si uno de sus dos
  colores lo tiene;
- usa como mucho dos colores en cada celda de 8 x 8 del BTile, contadas
  desde su esquina superior izquierda.  Si datagen encuentra más, te avisa,
  y los colores que sobran se pierden.

Una paleta del ZX Spectrum cargada en tu editor de imágenes (GIMP puede
cargar una) lo hace mucho más fácil.

### La otra forma: dibujar con caracteres

Los BTiles (y los sprites) también se pueden dibujar con caracteres,
directamente en los ficheros `.gdata`: `##` para un píxel de tinta y `..`
para un píxel de papel, en líneas `PIXELS`, y los colores de cada celda en
líneas `ATTR`.  El juego de la plantilla lo hace así, y también Famargon
con su pared.  Este es el principio de la pared de Famargon, el mismo
ladrillo de 2 x 2 celdas que el nuestro:

```
BEGIN_BTILE
	NAME	Wall2x2
	ROWS	2
	COLS	2

	PIXELS	................................
	PIXELS	########..##############..######
	PIXELS	########..##############..######
	PIXELS	########..##############..######
	PIXELS	................................
	...
	ATTR	INK_RED | PAPER_WHITE
	...
END_BTILE
```

Necesita 16 líneas `PIXELS` y 4 líneas `ATTR` para este ladrillo pequeño, y
no ves lo que estás dibujando.  Puede valer para un gráfico diminuto, pero
es mucho más engorroso que dibujarlo en un editor de imágenes, así que el
juego del tutorial usa ficheros PNG para todo.  La sintaxis está en
[DATAGEN.md](../../design/DATAGEN.md), sección "BTILE data".

## Definir los BTiles

Yo pongo los BTiles en unos pocos ficheros en `game_data/btiles/`,
agrupados según lo que son.  Como con el héroe, cópialos del juego del
tutorial:

```
cp rage1/games/tutorial/game_data/btiles/House.gdata game_data/btiles/
cp rage1/games/tutorial/game_data/btiles/Furniture.gdata game_data/btiles/
cp rage1/games/tutorial/game_data/btiles/Garden.gdata game_data/btiles/
```

`House.gdata` tiene la pared y el suelo:

```
// the house: a 2x2 brick wall, and the floor speckles that BACKGROUND
// scatters over the rooms
BEGIN_BTILE
	NAME	Wall
	ROWS	2
	COLS	2
	PNG_DATA	FILE=game_data/png/house.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16
END_BTILE

BEGIN_BTILE
	NAME	Floor
	ROWS	2
	COLS	2
	PNG_DATA	FILE=game_data/png/house.png XPOS=16 YPOS=0 WIDTH=16 HEIGHT=16
END_BTILE
```

`ROWS` y `COLS` son el tamaño del BTile en celdas, y `PNG_DATA` toma sus
píxeles y colores de un rectángulo del fichero PNG, como para los frames
del héroe: `XPOS` e `YPOS` son su esquina superior izquierda, y `WIDTH` y
`HEIGHT` su tamaño en píxeles (`COLS` x 8 y `ROWS` x 8).  Aquí no hay
`FGCOLOR`: los colores salen del PNG.

`Furniture.gdata` tiene la cama (5 x 3 celdas), la mesa (4 x 3) y dos
sillas (2 x 2), una mirando hacia cada lado; por ejemplo:

```
BEGIN_BTILE
	NAME	Bed
	ROWS	3
	COLS	5
	PNG_DATA	FILE=game_data/png/tiles.png XPOS=0 YPOS=32 WIDTH=40 HEIGHT=24
END_BTILE
```

y `Garden.gdata` tiene el árbol, de 2 x 3 celdas de `house.png`, que
plantaremos en el jardín en el siguiente capítulo.

## Amueblar el dormitorio

Ahora colocamos los BTiles en el dormitorio.  En
`game_data/map/Bedroom.gdata`, cambia el decorado de prueba (la línea
`DECORATION NAME=Test`) por estas líneas:

```
	// furniture
	OBSTACLE	NAME=Bed	BTILE=Bed	ROW=4 COL=4
	OBSTACLE	NAME=ChairRight	BTILE=ChairRight	ROW=15 COL=6
	OBSTACLE	NAME=Table	BTILE=Table	ROW=15 COL=8
	OBSTACLE	NAME=ChairLeft	BTILE=ChairLeft	ROW=15 COL=12
```

Cada línea `OBSTACLE` coloca un BTile (`BTILE`) en la pantalla, con su
esquina superior izquierda en la celda `ROW`, `COL`.  Son celdas de toda la
pantalla del Spectrum, como las zonas de la pantalla del [capítulo
anterior](TUT050-SCREENS.md): la zona de juego empieza en la fila 1 y la
columna 1.  Cada obstáculo tiene su propio `NAME` en la pantalla, que usan
las reglas para referirse a él (lo veremos en el capítulo 10).  Una línea
`DECORATION` tiene los mismos argumentos.

Después, el suelo.  Se dibuja con una línea `BACKGROUND`:

```
	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20
```

Rellena un rectángulo de la pantalla, aquí toda la zona de juego (30 x 20
celdas desde la fila 1 y la columna 1), con el BTile `Floor`.  Pero un
suelo cubierto entero de motas quedaría demasiado recargado:
`PROBABILITY` es la probabilidad de que se dibuje cada BTile `Floor`, de 0
(nunca) a 255 (siempre).  Con 20, solo se dibujan algunos, aquí y allá.  El
fondo se dibuja primero, y los demás BTiles encima.

Y por último, las paredes.  Podríamos colocar cada ladrillo de la pared con
una línea `OBSTACLE`, pero necesitaríamos docenas.  En su lugar, podemos
dibujar toda la zona de juego con caracteres: cada celda de la zona de
juego son dos caracteres en una línea `SCREEN_DATA`, y una línea `DEFINE`
dice qué BTile representa cada pareja de caracteres (un "dígrafo"):

```
	DEFINE		NAME=Wall	DIGRAPH=WW	BTILE=Wall	TYPE=OBSTACLE
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                        "
	SCREEN_DATA	"WWWW                                                        "
	SCREEN_DATA	"WWWW                                                        "
	SCREEN_DATA	"WWWW                                                        "
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
```

Tiene que haber una línea `SCREEN_DATA` por cada fila de la zona de juego
(20), cada una con dos caracteres por cada columna (60), y dos espacios son
una celda vacía.  A diferencia de los `ROW` y `COL` de los obstáculos, las
líneas `SCREEN_DATA` cubren solo la zona de juego: su primera línea es la
fila 1 de la pantalla, y su primera columna es la columna 1.  Como nuestro
BTile de pared es de 2 x 2 celdas, cada ladrillo es un cuadrado de cuatro
`WW`: dos en una línea y dos en la siguiente; un ladrillo dibujado a medias
para el build con un error.  Las paredes tienen dos celdas de grosor
alrededor de toda la habitación, y el hueco de la pared derecha (de 4 filas
de alto) es la puerta al pasillo, que abriremos en el siguiente capítulo.

Yo pongo las líneas `DEFINE` y `SCREEN_DATA` al final de la pantalla,
después de todas las demás líneas, para que el bloque largo de paredes no
tape el resto.

Todas las formas de colocar BTiles en una pantalla están en
[DATAGEN.md](../../design/DATAGEN.md), sección "SCREEN data".

## El dormitorio amueblado

Este es ahora nuestro `game_data/map/Bedroom.gdata`, sin las líneas
`SCREEN_DATA` que acabamos de ver:

```
// Marcos's bedroom: the start screen
BEGIN_SCREEN
	NAME		Bedroom
	TITLE		"MARCOS'S BEDROOM"
	HERO		STARTUP_XPOS=120 STARTUP_YPOS=88

	// furniture
	OBSTACLE	NAME=Bed	BTILE=Bed	ROW=4 COL=4
	OBSTACLE	NAME=ChairRight	BTILE=ChairRight	ROW=15 COL=6
	OBSTACLE	NAME=Table	BTILE=Table	ROW=15 COL=8
	OBSTACLE	NAME=ChairLeft	BTILE=ChairLeft	ROW=15 COL=12

	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20

	DEFINE		NAME=Wall	DIGRAPH=WW	BTILE=Wall	TYPE=OBSTACLE
	SCREEN_DATA	...
END_SCREEN
```

Compila el juego y ejecútalo:

```
make build
make run
```

![El dormitorio amueblado](../img/060-bedroom.png)

Marcos ya está en una habitación de verdad: no puede atravesar las paredes,
la cama, la mesa ni las sillas.  La única salida es la puerta de la
derecha, pero todavía no lleva a ninguna parte.  Eso es para el siguiente
capítulo.
