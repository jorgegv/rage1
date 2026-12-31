_[English version](../TUT080-ENEMIES.md)_

# Añadir algunos enemigos

Nuestra casa ya tiene cuatro habitaciones, y Marcos puede recorrerla
entera, pero es una casa muy tranquila.  ¡Demasiado tranquila para una
aventura!  Como dice la historia, por la noche flotan fantasmas por el
pasillo y el salón, y las abejas zumban por el jardín.  En este capítulo
los añadimos, y además le damos a Marcos su pistola de pompas de jabón,
para que pueda defenderse.

Un enemigo en RAGE1 tiene dos partes:

- Un **sprite**: sus gráficos, con sus frames y secuencias de animación.
  Se define una sola vez, en `game_data/sprites`, como hicimos con Marcos
  en el [capítulo 4](TUT040-HERO.md).

- Una **línea `ENEMY`** en cada pantalla donde aparece el enemigo, en
  `game_data/map`: dónde está, cómo se mueve y a qué velocidad, su color y
  qué secuencias de animación usa.

Así que un mismo sprite lo pueden usar muchos enemigos: nuestros dos
fantasmas comparten el sprite `Ghost`, y nuestras dos abejas comparten el
sprite `Bee`.

## Copiar los sprites

Este capítulo necesita tres sprites nuevos: el fantasma, la abeja y la
pompa de jabón de Marcos.  El fichero de la abeja es largo, así que, como
con Marcos en el [capítulo 4](TUT040-HERO.md), copia los tres del juego del
tutorial.  En el directorio del juego, teclea:

```
cp rage1/games/tutorial/game_data/sprites/Ghost.gdata game_data/sprites/
cp rage1/games/tutorial/game_data/sprites/Bee.gdata game_data/sprites/
cp rage1/games/tutorial/game_data/sprites/Bubble.gdata game_data/sprites/
```

Vamos a ver qué hay en ellos.

## El sprite del fantasma

El fantasma viene del `sprite.png` de Famargon, que copié a
`game_data/png/` como todos los demás gráficos.  Tiene 2 frames de 16x16
píxeles, dibujados en negro, con la máscara en rojo.  Este es
`game_data/sprites/Ghost.gdata`:

```
// the ghost: 16x16 pixels, 2 frames
// graphics: black pixels are drawn (in the enemy's COLOR), red pixels are the mask
BEGIN_SPRITE
	NAME	Ghost
	ROWS	2
	COLS	2
	FRAMES	2

	PNG_DATA	FILE=game_data/png/sprite.png XPOS=8 YPOS=8 WIDTH=16 HEIGHT=16 FGCOLOR=000000
	PNG_MASK	FILE=game_data/png/sprite.png XPOS=8 YPOS=8 WIDTH=16 HEIGHT=16 MASKCOLOR=FF0000

	PNG_DATA	FILE=game_data/png/sprite.png XPOS=24 YPOS=8 WIDTH=16 HEIGHT=16 FGCOLOR=000000
	PNG_MASK	FILE=game_data/png/sprite.png XPOS=24 YPOS=8 WIDTH=16 HEIGHT=16 MASKCOLOR=FF0000
END_SPRITE
```

Funciona igual que el sprite de Marcos: `ROWS` y `COLS` dan su tamaño en
celdas de carácter (2x2 celdas son 16x16 píxeles), `FRAMES` dice cuántos
frames tiene, y cada frame es una línea `PNG_DATA` (se dibujan los píxeles
del color `FGCOLOR`) y una línea `PNG_MASK` (los píxeles del color
`MASKCOLOR` son la máscara).  Fíjate en que aquí el color que se dibuja es
el negro (`FGCOLOR=000000`), mientras que Marcos se dibuja en blanco: tú
eliges el color que te venga bien según tu fichero PNG.  El color que tiene
el enemigo en la pantalla no es el del PNG: lo da el `COLOR` del enemigo
(ver más abajo).

El fantasma no tiene líneas `SEQUENCE`: un sprite siempre tiene una
secuencia llamada `Main`, con todos sus frames en orden, y el fantasma no
necesita nada más: solo se bambolea entre sus dos frames.

Como con el héroe, también podrías dibujar el sprite con líneas `PIXELS` y
`MASK`, una línea de texto por cada fila de píxeles (ver el ejemplo en la
sección "SPRITE data" de [DATAGEN.md](../../design/DATAGEN.md)).  Funciona, pero es
mucho más engorroso que dibujar en un editor de imágenes y exportar un
fichero PNG, y hace que los ficheros `.gdata` sean muy largos.  Yo siempre
uso ficheros PNG.

## El sprite de la abeja

La abeja es algo más interesante.  Viene del `sprites-enemigos.png` de
Famargon, que tiene 4 frames de una abeja volando hacia la izquierda.  Pero
nuestras abejas también vuelan hacia la derecha, y no quería dibujar otra
vez los mismos frames, en espejo.  RAGE1 puede hacerlo por mí: el argumento
`HMIRROR=1` de `PNG_DATA` y `PNG_MASK` da la vuelta al gráfico en
horizontal.  Este es `game_data/sprites/Bee.gdata` (he quitado los frames 1
a 3 y 5 a 7, que son las mismas líneas con otros valores de `XPOS`):

```
// the bee: 16x16 pixels, 4 frames flying left; the same frames mirrored
// (HMIRROR=1) fly right
BEGIN_SPRITE
	NAME	Bee
	ROWS	2
	COLS	2
	FRAMES	8

	// frames 0-3: flying left
	PNG_DATA	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 FGCOLOR=FFFFFF
	PNG_MASK	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 MASKCOLOR=FF0000
	...

	// frames 4-7: flying right, mirrored
	PNG_DATA	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 FGCOLOR=FFFFFF HMIRROR=1
	PNG_MASK	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 MASKCOLOR=FF0000 HMIRROR=1
	...

	SEQUENCE	NAME=FlyLeft	FRAMES=0,1,2,3
	SEQUENCE	NAME=FlyRight	FRAMES=4,5,6,7
END_SPRITE
```

Así que el sprite tiene 8 frames y dos secuencias de animación, `FlyLeft` y
`FlyRight`, que usaremos cuando pongamos las abejas en el jardín.

## Colocar los fantasmas

Ahora ponemos un fantasma en el pasillo.  Un enemigo se coloca con una
línea `ENEMY` en el fichero `.gdata` de la pantalla.  Añade esta a
`game_data/map/Hallway.gdata`, después de la línea `HERO`:

```
	ENEMY		NAME=HallGhost	SPRITE=Ghost	COLOR=INK_WHITE	MOVEMENT=LINEAR XMIN=184 YMIN=24 XMAX=184 YMAX=136 INITX=184 INITY=40 DX=0 DY=1 SPEED_DELAY=1 ANIMATION_DELAY=25 BOUNCE=1
```

Es una línea larga, así que vamos a verla por partes:

- `NAME=HallGhost`: cada enemigo tiene su propio nombre.  No tiene por qué
  ser el nombre del sprite.
- `SPRITE=Ghost`: el sprite que acabamos de definir.
- `COLOR=INK_WHITE`: el color del enemigo en el Spectrum, uno de los
  colores `INK_*`.
- `MOVEMENT=LINEAR`: el enemigo se mueve en línea recta, `DX` píxeles en
  horizontal y `DY` píxeles en vertical en cada paso.  Nuestro fantasma
  baja 1 píxel en cada paso (`DX=0 DY=1`).
- `XMIN`, `YMIN`, `XMAX`, `YMAX`: el rectángulo donde se mueve el enemigo,
  en píxeles de la pantalla (las mismas coordenadas que la posición del
  héroe y las hotzones del [capítulo 7](TUT070-MAP.md)).  Cuando el enemigo
  llega a un borde del rectángulo, se da la vuelta.  Nuestro fantasma tiene
  `XMIN=XMAX=184`, así que sube y baja por una línea vertical, de Y=24 a
  Y=136.
- `INITX`, `INITY`: dónde está el enemigo cuando Marcos entra en la
  pantalla.
- `SPEED_DELAY`: cuántos frames (de 1/50 s cada uno) espera el enemigo
  entre dos pasos.  1 es lo más rápido.
- `ANIMATION_DELAY`: cuántos frames se muestra cada frame de la animación.
  25 quiere decir que el fantasma cambia de frame dos veces por segundo: un
  bamboleo lento, de fantasma.
- `BOUNCE=1`: el enemigo también se da la vuelta cuando choca con un
  obstáculo (las paredes, los muebles).  Con `BOUNCE=0` atraviesa los
  obstáculos.

El fantasma del salón es igual, pero flota de izquierda a derecha
(`DX=1 DY=0`, `YMIN=YMAX=120`), y es de color cian.  Añádelo a
`game_data/map/LivingRoom.gdata`, después de la línea `HERO`:

```
	ENEMY		NAME=RoomGhost	SPRITE=Ghost	COLOR=INK_CYAN	MOVEMENT=LINEAR XMIN=24 YMIN=120 XMAX=216 YMAX=120 INITX=180 INITY=120 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=25 BOUNCE=1
```

Todos los argumentos de `ENEMY` se describen en la sección "SCREEN data"
de [DATAGEN.md](../../design/DATAGEN.md).

## Colocar las abejas

Las abejas del jardín vuelan de izquierda a derecha, y tienen que mirar
hacia donde vuelan: `FlyRight` cuando van hacia la derecha y `FlyLeft`
cuando van hacia la izquierda.  RAGE1 nos cambia la secuencia cuando el
enemigo se da la vuelta.  Añade estas líneas a
`game_data/map/Garden.gdata`, después de los árboles:

```
	// the bees fly over the trees (BOUNCE=0), and turn round at the ends
	// of their way: FlyRight while X grows, FlyLeft while it falls
	ENEMY		NAME=Bee1	SPRITE=Bee	COLOR=INK_YELLOW	MOVEMENT=LINEAR XMIN=24 YMIN=40 XMAX=216 YMAX=40 INITX=120 INITY=40 DX=2 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=4 BOUNCE=0 SEQUENCE_A=FlyRight SEQUENCE_B=FlyLeft INITIAL_SEQUENCE=FlyRight CHANGE_SEQUENCE_HORIZ=1
	ENEMY		NAME=Bee2	SPRITE=Bee	COLOR=INK_YELLOW	MOVEMENT=LINEAR XMIN=24 YMIN=128 XMAX=216 YMAX=128 INITX=60 INITY=128 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=4 BOUNCE=0 SEQUENCE_A=FlyRight SEQUENCE_B=FlyLeft INITIAL_SEQUENCE=FlyRight CHANGE_SEQUENCE_HORIZ=1
```

Los argumentos nuevos son:

- `SEQUENCE_A`, `SEQUENCE_B`: las dos secuencias de animación del enemigo.
- `CHANGE_SEQUENCE_HORIZ=1`: cuando el enemigo se da la vuelta en
  horizontal, cambia entre las dos: la secuencia A mientras X crece
  (volando hacia la derecha), la secuencia B mientras X decrece (volando
  hacia la izquierda).  También existe `CHANGE_SEQUENCE_VERT`, para
  enemigos que suben y bajan.
- `INITIAL_SEQUENCE`: la secuencia al principio.  Nuestras abejas empiezan
  volando hacia la derecha (`DX` es positivo), así que es `FlyRight`.

Las abejas tienen `BOUNCE=0`: pasan volando por encima de los árboles en
vez de darse la vuelta al llegar a uno, como hacen las abejas.  Y son más
rápidas que los fantasmas: la primera se mueve 2 píxeles en cada paso, y
las dos baten las alas cada 4 frames.

## Qué pasa cuando un enemigo toca a Marcos

No hace falta nada más: el motor mueve los enemigos, los anima y comprueba
si alguno toca a Marcos.  Cuando pasa, Marcos pierde una de las vidas que
le dimos en el [capítulo 4](TUT040-HERO.md) (`LIVES NUM_LIVES=3`), y él y
los enemigos de la pantalla vuelven a sus posiciones de inicio: los
enemigos a su `INITX` e `INITY`, y Marcos al `STARTUP_XPOS` y
`STARTUP_YPOS` de la línea `HERO` de la pantalla.  Por eso todas las
pantallas de nuestro juego tienen una línea `HERO`, y no solo la primera.
Cuando pierde su última vida, se acaba la partida.

Los enemigos también vuelven a sus posiciones de inicio cada vez que
Marcos entra en su pantalla.

## La pistola de pompas de Marcos

Marcos no está indefenso: tiene una pistola de juguete que dispara pompas
de jabón.  La pompa es un sprite como los demás, de 8x8 píxeles, con un
solo frame, recortado de `house.png`.  Este es
`game_data/sprites/Bubble.gdata`:

```
// the soap bubble that Marcos shoots: 8x8 pixels, 1 frame
BEGIN_SPRITE
	NAME	Bubble
	ROWS	1
	COLS	1
	FRAMES	1

	PNG_DATA	FILE=game_data/png/house.png XPOS=64 YPOS=0 WIDTH=8 HEIGHT=8 FGCOLOR=FFFFFF
	PNG_MASK	FILE=game_data/png/house.png XPOS=64 YPOS=0 WIDTH=8 HEIGHT=8 MASKCOLOR=FF0000
END_SPRITE
```

El sprite de un disparo tiene que ser de 1x1 celda.  Para darle la pistola
a Marcos, cambia la línea `BULLET` de la plantilla en la definición de su
héroe (la que tiene `SPRITE=Bullet01`, del [capítulo 4](TUT040-HERO.md)),
en `game_data/heroes/Marcos.gdata`, por esta:

```
	BULLET		SPRITE=Bubble DX=3 DY=3 DELAY=0 MAX_BULLETS=2 RELOAD_DELAY=10 COLOR=INK_WHITE
```

- `SPRITE=Bubble`: el sprite del disparo.
- `DX`, `DY`: cuántos píxeles se mueve la pompa en cada paso, en horizontal
  y en vertical.
- `DELAY`: los frames entre dos pasos de la pompa (0: se mueve en cada
  frame).
- `MAX_BULLETS=2`: como mucho dos pompas en la pantalla a la vez.
- `RELOAD_DELAY=10`: Marcos tiene que esperar al menos 10 frames entre dos
  disparos.
- `COLOR=INK_WHITE`: las pompas son blancas, como Marcos (su `COLOR`, del
  [capítulo 4](TUT040-HERO.md)), sobre cualquier celda.

Ya nada usa el sprite de disparo de la plantilla.  Puedes dejarlo, pero yo
prefiero borrarlo:

```
rm game_data/sprites/Bullet01.gdata
```

Marcos dispara con ESPACIO, hacia donde mira.  Una pompa vuela hasta que
choca con un enemigo, con un obstáculo o con el borde de la zona de juego.
Un enemigo al que le da una pompa desaparece para el resto de la partida,
aunque Marcos salga de la pantalla y vuelva.  La línea `BULLET` tiene más
opciones (un frame distinto para cada dirección, un arma que hay que
encontrar primero, autodisparo): ver la sección "HERO data" de
[DATAGEN.md](../../design/DATAGEN.md).

## A jugar

Compila el juego y ejecútalo, desde el directorio de tu juego:

```
make build
make run
```

(El juego de este tutorial está en el directorio de RAGE1, así que allí es
`make build target_game=games/tutorial`, y después `make run`.)

Ve al pasillo a saludar al fantasma, y después baja al salón y al jardín.
Este es el jardín, con las dos abejas y una pompa en camino:

![El jardín, con las dos abejas y una pompa de jabón](../img/080-garden.png)

Ahora la casa es un sitio peligroso.  ¡Pero todavía no hay nada que hacer
en ella!  En el siguiente capítulo repartiremos los juguetes de Marcos por
la casa.
