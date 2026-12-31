_[English version](../TUT050-SCREENS.md)_

# Diseñar las pantallas

Nuestro héroe se pasea por una pantalla, pero todavía es la pantalla vacía
de la plantilla.  En este capítulo repartimos la pantalla del Spectrum como
decidimos en el [capítulo 3](TUT030-STORY.md), y creamos la primera
pantalla del juego: el dormitorio de Marcos.

## Las zonas de la pantalla

La pantalla del Spectrum es de 32 x 24 celdas de carácter, y RAGE1 la
divide en **zonas**, cada una para un uso distinto.  Se definen en
`game_data/game_config/Game.gdata`, con las posiciones de sus celdas
superior izquierda e inferior derecha (filas de 0 a 23 y columnas de 0 a
31):

- `GAME_AREA`: donde ocurre el juego.  Las pantallas del mapa se dibujan
  aquí, y el héroe y los enemigos no pueden salir de ella.
- `TITLE_AREA`: donde se imprime el título de cada pantalla.
- `LIVES_AREA`: donde se muestran las vidas, un BTile por vida.
- `INVENTORY_AREA`: donde se muestran los objetos que lleva el héroe (la
  usaremos en el [capítulo 9](TUT090-INVENTORY.md)).

La plantilla también tiene una `DEBUG_AREA`, un sitio para imprimir
mensajes de depuración durante el desarrollo.  Nuestro juego no la
necesita: el título va en esa línea.

La distribución de nuestra pantalla, del capítulo 3, era esta:

```
row 0       name of the screen
rows 1-20   game area: 30 x 20 cells, from column 1
rows 22-23  lives (left) and inventory (right)
```

Así que abre `game_data/game_config/Game.gdata` y cambia las cuatro líneas
de zonas de la plantilla (`GAME_AREA`, `LIVES_AREA`, `INVENTORY_AREA` y
`DEBUG_AREA`) por estas:

```
	GAME_AREA	TOP=1 LEFT=1 BOTTOM=20 RIGHT=30
	TITLE_AREA	TOP=0 LEFT=1 BOTTOM=0 RIGHT=30
	LIVES_AREA	TOP=22 LEFT=1 BOTTOM=23 RIGHT=8
	INVENTORY_AREA	TOP=22 LEFT=23 BOTTOM=23 RIGHT=30
```

La zona de juego tiene 30 columnas de ancho (de la 1 a la 30) y 20 filas de
alto (de la 1 a la 20).  Recuerda estos números: los necesitaremos cuando
dibujemos las pantallas en el siguiente capítulo.  La zona de vidas es la
que pusimos en el [capítulo anterior](TUT040-HERO.md), y la zona de
inventario, abajo a la derecha, tiene el mismo tamaño.  Cada zona tiene que
caber en la pantalla: si no, datagen para el build.

## Los colores

En el mismo fichero, la línea `DEFAULT_BG_ATTR` da los colores de la
pantalla: la tinta y el papel que usa el motor para borrar la zona de juego
y para imprimir los títulos.  La plantilla usa tinta cian sobre papel
negro; nuestra casa está dibujada en blanco sobre negro, así que cámbiala
por:

```
	DEFAULT_BG_ATTR	INK_WHITE | PAPER_BLACK
```

Los colores se indican con las constantes del ZX Spectrum de z88dk:
`INK_BLACK` a `INK_WHITE`, `PAPER_BLACK` a `PAPER_WHITE`, y `BRIGHT`,
unidas con `|`.

## La primera pantalla

Cada pantalla del mapa es un elemento `SCREEN`, y a mí me gusta poner cada
una en su propio fichero en `game_data/map/`.  La plantilla tiene una sola
pantalla, `Screen01`, en `game_data/map/Screen01.gdata`.  La cambiamos por
nuestro dormitorio:

```
rm game_data/map/Screen01.gdata
```

y creamos `game_data/map/Bedroom.gdata` con esto:

```
// Marcos's bedroom: the start screen
BEGIN_SCREEN
	NAME		Bedroom
	TITLE		"MARCOS'S BEDROOM"
	HERO		STARTUP_XPOS=120 STARTUP_YPOS=88
	DECORATION	NAME=Test	BTILE=Life	ROW=16 COL=18
END_SCREEN
```

- `NAME`: el nombre de la pantalla, que usamos para referirnos a ella
  desde otros sitios.
- `TITLE`: el texto que se imprime en la `TITLE_AREA` cuando el héroe está
  en esta pantalla, entre comillas dobles.
- `HERO`: dónde aparece el héroe al principio de la partida, si esta es la
  primera pantalla, y dónde vuelve a aparecer cuando pierde una vida en
  esta pantalla (lo veremos en el [capítulo 8](TUT080-ENEMIES.md)).
  `STARTUP_XPOS` y `STARTUP_YPOS` son coordenadas en píxeles de toda la
  pantalla del Spectrum (no de la zona de juego), de 0 a 255 y de 0 a 191:
  aquí, Marcos empieza cerca del centro de la zona de juego.
- `DECORATION`: el decorado de prueba de la pantalla de la plantilla, que
  de momento conservamos, porque cada pantalla tiene que tener al menos un
  BTile (si no, datagen para el build).  Lo cambiaremos por los muebles en
  el siguiente capítulo.

La pantalla de la plantilla también tenía una línea `DATASET 0`.  Los
datasets son grupos de pantallas para los bancos de memoria del Spectrum
128K; un juego de 48K no los necesita, así que nuestra pantalla no tiene
línea `DATASET`.  Los veremos en el [capítulo 13](TUT130-BUILD128.md).

Por último, el juego tiene que saber en qué pantalla empezar: en
`Game.gdata`, lo dice la línea `SCREEN`.  Cámbiala de la pantalla de la
plantilla a la nuestra:

```
	SCREEN		INITIAL=Bedroom
```

El elemento `SCREEN` tiene muchos más parámetros, que los siguientes
capítulos irán añadiendo a nuestro dormitorio: ver
[Pantallas](../../manual/es/07-SCREENS.md), en el manual, para todos ellos, y [La
configuración del juego](../../manual/es/04-GAME-CONFIG.md) para las zonas y los
colores.

## El resultado

Nuestro `game_data/game_config/Game.gdata` ahora queda así:

```
BEGIN_GAME_CONFIG
	NAME		TidyUp
	PLATFORM	zx48
	GFX_BACKEND	JSP
	SCREEN		INITIAL=Bedroom
	DEFAULT_BG_ATTR	INK_WHITE | PAPER_BLACK
	SOUND		ENEMY_KILLED=BEEPFX_HIT_3
	SOUND		BULLET_SHOT=BEEPFX_SHOT_2
	SOUND		HERO_DIED=BEEPFX_NOPE
	SOUND		ITEM_GRABBED=BEEPFX_JUMP_2
	SOUND		CONTROLLER_SELECTED=BEEPFX_ITEM_3
	SOUND		GAME_WON=BEEPFX_SELECT_7
	SOUND		GAME_OVER=BEEPFX_JET_BURST
	GAME_FUNCTION	TYPE=MENU NAME=my_menu_screen FILE=menu.c
	GAME_AREA	TOP=1 LEFT=1 BOTTOM=20 RIGHT=30
	TITLE_AREA	TOP=0 LEFT=1 BOTTOM=0 RIGHT=30
	LIVES_AREA	TOP=22 LEFT=1 BOTTOM=23 RIGHT=8
	INVENTORY_AREA	TOP=22 LEFT=23 BOTTOM=23 RIGHT=30
END_GAME_CONFIG
```

(las líneas `SOUND` y `GAME_FUNCTION` son las de la plantilla: llegaremos
a ellas en capítulos posteriores).  Vuelve a compilar y ejecutar el juego:

```
make build
make run
```

El título del dormitorio está arriba de la pantalla, y Marcos puede andar
por toda la zona de juego, pero no salir de ella:

![El dormitorio vacío](../img/050-bedroom-empty.png)

Es un dormitorio muy vacío.  Vamos a amueblarlo.
