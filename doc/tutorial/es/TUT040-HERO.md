_[English version](../TUT040-HERO.md)_

# Diseñar el héroe

El héroe es el personaje que el jugador mueve por el juego.  En RAGE1 el
héroe está formado por dos partes, cada una en su propio fichero:

- un **sprite**, en `game_data/sprites/`: los gráficos, es decir, los
  frames de animación y las secuencias de animación, y
- el **héroe** en sí, en `game_data/heroes/`: qué sprite usa, cómo se
  mueve, cuántas vidas tiene y qué dispara.

Nuestro héroe es Marcos.  En este capítulo cambiamos el héroe de la
plantilla por él, dibujado a partir de un fichero PNG, y le damos sus
vidas.

## Sprites y JSP

Un sprite es un gráfico que se mueve sobre el fondo sin destruirlo.
Nuestro juego dibuja sus sprites con la librería JSP (la elegimos en el
[capítulo 2](TUT020-SKELETON.md) con `GFX_BACKEND JSP`); un juego de ZX
puede usar SP1 en su lugar, pero nada de este capítulo cambia con la
librería: los ficheros de los sprites son los mismos para las dos.  Mira
la [introducción](TUT000-INTRO.md) para ver las diferencias entre ellas.

Un sprite tiene un tamaño en celdas de carácter (de 8 x 8 píxeles cada
una), y uno o más **frames**: los dibujos que el motor muestra uno detrás
de otro para animarlo.  Cada frame tiene dos partes:

- los **píxeles**: los puntos del dibujo, que se pintan en el color del
  sprite, y
- la **máscara**: los puntos del rectángulo del sprite que son
  transparentes, por donde se ve el fondo.

Los puntos que no son ni píxeles ni máscara se quedan vacíos, en el color
del papel, sobre el fondo: forman el contorno del sprite, para que se vea
sobre cualquier fondo.

## Copiar los gráficos

Todos los gráficos del juego del tutorial son ficheros PNG en
`games/tutorial/game_data/png/` en el directorio de RAGE1.  Nuestro juego
tiene su propia copia de RAGE1 en su directorio `rage1` (ver el [capítulo
2](TUT020-SKELETON.md)), así que podemos copiarlos desde ahí a un nuevo
directorio `game_data/png` de nuestro juego.  En el directorio del juego,
teclea:

```
mkdir game_data/png
cp rage1/games/tutorial/game_data/png/*.png game_data/png/
```

Usaremos los cinco ficheros en este capítulo y en los siguientes.  El héroe
sale de `marcos-sprites.png`, que contiene todos los frames de Marcos:

![Los frames de Marcos](../../../games/tutorial/game_data/png/marcos-sprites.png)

Cada frame es de 16 x 24 píxeles.  El dibujo está en blanco y la máscara en
rojo, y el negro es el contorno.  La fila de arriba tiene los 6 frames de
Marcos andando hacia la derecha y los 6 de él andando hacia arriba; la fila
de abajo tiene los 6 frames andando hacia la izquierda (de derecha a
izquierda) y los 6 andando hacia abajo.  Los dos últimos frames de cada
fila son los frames de parado, que veremos más abajo.

Puedes dibujar tus propios gráficos con cualquier editor de imágenes que
guarde ficheros PNG (GIMP, por ejemplo).  Dibujarlos con pocos colores
facilita las cosas: aquí, blanco para los píxeles y rojo para la máscara.

## El sprite

Nuestro sprite es `game_data/sprites/Marcos.gdata`.  Es largo, porque tiene
28 frames, así que cópialo del juego del tutorial en vez de teclearlo:

```
cp rage1/games/tutorial/game_data/sprites/Marcos.gdata game_data/sprites/
```

y borra el sprite del héroe de la plantilla, que ya no necesitamos:

```
rm game_data/sprites/Hero.gdata
```

Este es el principio del fichero:

```
// Marcos, the hero: 16x24 pixels (2 columns, 3 rows of cells)
// graphics: white pixels are drawn, red pixels are the mask (transparent)
BEGIN_SPRITE
	NAME	Marcos
	ROWS	3
	COLS	2
	FRAMES	28

	// WalkRight: frames 0-5
	PNG_DATA	FILE=game_data/png/marcos-sprites.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=24 FGCOLOR=FFFFFF
	PNG_MASK	FILE=game_data/png/marcos-sprites.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=24 MASKCOLOR=FF0000
	PNG_DATA	FILE=game_data/png/marcos-sprites.png XPOS=16 YPOS=0 WIDTH=16 HEIGHT=24 FGCOLOR=FFFFFF
	PNG_MASK	FILE=game_data/png/marcos-sprites.png XPOS=16 YPOS=0 WIDTH=16 HEIGHT=24 MASKCOLOR=FF0000
	...
```

- `NAME`: el nombre del sprite.  El héroe se refiere al sprite con este
  nombre.
- `ROWS` y `COLS`: el tamaño del sprite en celdas de carácter: 3 filas y 2
  columnas son 24 x 16 píxeles.
- `FRAMES`: el número de frames.
- Cada frame es una línea `PNG_DATA` y una línea `PNG_MASK`.  Las dos
  toman el mismo rectángulo del fichero PNG: `XPOS` e `YPOS` son las
  coordenadas en píxeles de su esquina superior izquierda, y `WIDTH` y
  `HEIGHT` su tamaño.  `PNG_DATA` toma como píxeles los puntos del color
  `FGCOLOR` (`FFFFFF`, blanco, como valor RGB en hexadecimal), y
  `PNG_MASK` toma como máscara los puntos del color `MASKCOLOR` (`FF0000`,
  rojo).  Los frames se numeran desde 0 en el orden de las líneas.

El nombre de fichero de `FILE` es relativo al directorio del juego:
nuestros ficheros PNG están en `game_data/png/`.  Como ves, no hace falta un
fichero PNG para cada frame, ni para cada sprite: puedes poner todos tus
gráficos en un solo PNG y sacar cada frame de su propio rectángulo.

Al final del fichero vienen las secuencias de animación:

```
	SEQUENCE	NAME=WalkRight	FRAMES=0,1,2,3,4,5
	SEQUENCE	NAME=WalkLeft	FRAMES=6,7,8,9,10,11
	SEQUENCE	NAME=WalkUp	FRAMES=12,13,14,15,16,17
	SEQUENCE	NAME=WalkDown	FRAMES=18,19,20,21,22,23
END_SPRITE
```

Una secuencia es una lista de frames, que el motor muestra en bucle
mientras la secuencia está en marcha.  Marcos tiene una para cada
dirección.  Los frames 24 a 27, los frames de parado, no están en ninguna
secuencia: el héroe los usa cuando se para.

La sintaxis completa de los sprites está en
[DATAGEN.md](../../DATAGEN.md), sección "SPRITE data".

## El héroe

Ahora, el héroe.  Cambia el fichero del héroe de la plantilla,
`game_data/heroes/Hero01.gdata`, por uno nuevo,
`game_data/heroes/Marcos.gdata`:

```
rm game_data/heroes/Hero01.gdata
```

```
BEGIN_HERO
	NAME		Marcos
	SPRITE		Marcos
	COLOR		INK_WHITE
	SEQUENCE_UP	WalkUp
	SEQUENCE_DOWN	WalkDown
	SEQUENCE_LEFT	WalkLeft
	SEQUENCE_RIGHT	WalkRight
	STEADY_FRAMES	LEFT=27 RIGHT=26 UP=24 DOWN=25
	ANIMATION_DELAY	3
	HSTEP		2
	VSTEP		2
	LIVES		NUM_LIVES=3 BTILE=Life
	BULLET		SPRITE=Bullet01 DX=3 DY=3 DELAY=0 MAX_BULLETS=4 RELOAD_DELAY=3
END_HERO
```

- `SPRITE`: el sprite que acabamos de definir.
- `COLOR`: el color del héroe, blanco, la tinta de la pantalla.  Sin él,
  Marcos tomaría la tinta de cada celda por la que pasa, y en una celda
  dibujada en negro sobre negro (el suelo tiene algunas, como veremos en el
  capítulo 6) desaparecería tras un cuadrado negro.
- `SEQUENCE_UP`, `SEQUENCE_DOWN`, `SEQUENCE_LEFT`, `SEQUENCE_RIGHT`: la
  secuencia de animación para cada dirección en la que anda el héroe.
- `STEADY_FRAMES`: el frame que se muestra cuando el héroe se para,
  después de andar en cada dirección: sigue mirando hacia donde iba.
- `ANIMATION_DELAY`: el tiempo entre dos frames de la animación, en frames
  de pantalla (1/50 de segundo).
- `HSTEP`, `VSTEP`: cuántos píxeles se mueve el héroe en cada paso, en
  horizontal y en vertical: su velocidad.
- `LIVES`: Marcos empieza con 3 vidas, y cada vida se muestra en la zona
  de vidas de la pantalla con el BTile `Life` (ver más abajo).
- `BULLET`: lo que dispara el héroe.  De momento es la línea de la
  plantilla, con el sprite de disparo de la plantilla, `Bullet01`; Marcos
  recibe sus pompas de jabón en el [capítulo 8](TUT080-ENEMIES.md).

Todos los parámetros del héroe están en [DATAGEN.md](../../DATAGEN.md),
sección "HERO data".

## Las vidas

Las vidas se dibujan con un **BTile**, un gráfico estático hecho de celdas
de carácter.  Veremos los BTiles en detalle en el [capítulo
6](TUT060-BTILES.md); de momento solo necesitamos uno, el icono de vida,
que está en `house.png` (una cara sonriente, el tercer cuadrado de 16 x
16).  Copia su fichero, y borra el BTile de vida de la plantilla:

```
cp rage1/games/tutorial/game_data/btiles/Life.gdata game_data/btiles/
rm game_data/btiles/Live.gdata
```

Este es `game_data/btiles/Life.gdata`:

```
// the life icon, drawn once per life in the LIVES_AREA
BEGIN_BTILE
	NAME	Life
	ROWS	2
	COLS	2
	PNG_DATA	FILE=game_data/png/house.png XPOS=32 YPOS=0 WIDTH=16 HEIGHT=16
END_BTILE
```

La pantalla de la plantilla usa el antiguo BTile de vida como decorado,
para enseñar cómo poner un BTile en una pantalla.  Su BTile ya no existe,
así que en `game_data/map/Screen01.gdata` cambia `BTILE=Live` por
`BTILE=Life` en esta línea:

```
        DECORATION      NAME=Test    BTILE=Life ROW=16 COL=18 ACTIVE=1 CAN_CHANGE_STATE=0
```

(No podemos borrar la línea sin más: cada pantalla tiene que tener al menos
un BTile, y si no, datagen, la herramienta de RAGE1 que lee los ficheros
`.gdata` durante el build, para el build con "Screen 'Screen01' has no
Btiles".)

Nuestro icono mide 2 celdas de alto, y la zona de vidas de la plantilla
solo tiene una línea de alto, en la parte de abajo de la pantalla.  Así que
en `game_data/game_config/Game.gdata` cambia la línea `LIVES_AREA` para que
tenga dos líneas de alto y 8 columnas de ancho (sitio para 4 iconos):

```
	LIVES_AREA	TOP=22 LEFT=1 BOTTOM=23 RIGHT=8
```

Veremos las zonas de la pantalla en el siguiente capítulo.

## Vamos a verlo

Compila el juego y ejecútalo:

```
make build
make run
```

Marcos ya es el héroe, con sus tres vidas abajo a la izquierda de la
pantalla (y una cuarta cara sonriente en la zona de juego: el decorado de
prueba).  Muévelo con Q, A, O y P: se gira hacia cada dirección, y se queda
mirando hacia ella cuando se para.

![Marcos en la pantalla de la plantilla](../img/040-hero.png)

La pantalla todavía es la pantalla vacía de la plantilla.  En el siguiente
capítulo empezamos a construir la casa.
