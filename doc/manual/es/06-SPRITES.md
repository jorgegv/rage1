_[English version](../06-SPRITES.md)_

# Sprites: los gráficos que se mueven

[Manual](README.md) · anterior: [BTiles](05-BTILES.md) · siguiente: [Pantallas](07-SCREENS.md)

Un sprite es un gráfico que se mueve sobre el decorado sin borrarlo: el héroe, un enemigo, una bala.
Lo dibujas, con texto o en una imagen PNG, dices qué partes son transparentes, y le das varios
dibujos si quieres que esté animado. Este capítulo explica cómo dibujar sprites. Cómo se mueven está
en [El héroe](08-HERO.md) y en [Enemigos](09-ENEMIES.md).

![El jardín de games/tutorial: Marcos, en la esquina, y las dos abejas son sprites](../img/zx-tutorial-garden.png)

## En pocas palabras

Este es el fantasma de `games/tutorial`. Tiene 2 filas y 2 columnas de **celdas** (cuadrados de 8x8
píxeles), es decir, 16x16 píxeles, y 2 dibujos, llamados **frames**:

```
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

En la imagen, los píxeles negros son el fantasma y los rojos son transparentes. Hay dos líneas por
cada frame: `PNG_DATA` toma el dibujo y `PNG_MASK` la parte transparente.

Los sprites van en ficheros de `game_data/sprites/`, uno o varios en cada fichero.

## Quién usa un sprite

| Quién | Dónde se nombra el sprite | Tamaño |
|---|---|---|
| El héroe | `SPRITE` del [héroe](08-HERO.md) | cualquiera |
| Un enemigo | `SPRITE=` de la línea `ENEMY` en una [pantalla](09-ENEMIES.md) | cualquiera |
| Las balas del héroe | `SPRITE=` de `BULLET`, en el [héroe](08-HERO.md) | siempre 1 fila por 1 columna |

Varios enemigos pueden usar el mismo sprite, cada uno con su propio color. Un sprite que no usa nadie
se queda fuera del juego, así que no ocupa memoria. No tienes que decir dónde se guarda un sprite en
un juego de 128K: datagen, la herramienta que lee los ficheros GDATA, lo pone donde hace falta.

## Todas las directivas

| Directiva | ¿Obligatoria? | Qué es |
|---|---|---|
| [`NAME`](#name-rows-cols-y-frames) | sí | El nombre del sprite |
| [`ROWS`, `COLS`](#name-rows-cols-y-frames) | sí | Su tamaño, en celdas |
| [`FRAMES`](#name-rows-cols-y-frames) | sí | Cuántos frames tiene |
| [`PIXELS`](#dibujar-con-texto-pixels-y-mask) | sí, o un PNG | Una línea de píxeles |
| [`MASK`](#dibujar-con-texto-pixels-y-mask) | sí, o un PNG | Una línea de la máscara |
| [`PNG_DATA`](#dibujar-en-un-png-png_data-y-png_mask) | no | Toma los píxeles de una imagen PNG |
| [`PNG_MASK`](#dibujar-en-un-png-png_data-y-png_mask) | no | Toma la máscara de una imagen PNG |
| [`SEQUENCE`](#animación-frames-y-sequence) | no | Un orden en el que mostrar los frames |
| [`CPC_PNG_DATA`](#gráficos-para-el-cpc-cpc_png_data-solo-cpc) | no | Otro dibujo para el CPC, con más colores |
| [`REAL_PIXEL_WIDTH`, `REAL_PIXEL_HEIGHT`](#real_pixel_width-y-real_pixel_height-balas-en-el-zx) | no | El tamaño real de una bala |

## NAME, ROWS, COLS y FRAMES

```
	NAME	Marcos
	ROWS	3
	COLS	2
	FRAMES	28
```

| Directiva | ¿Obligatoria? | Qué es |
|---|---|---|
| `NAME` | sí | Letras, dígitos y `_`, sin espacios |
| `ROWS` | sí | Alto en celdas (de 8 píxeles cada una) |
| `COLS` | sí | Ancho en celdas |
| `FRAMES` | sí | Número de frames, de 1 a 255. Escribe `FRAMES 1` si no está animado |

Si quieres, dibuja hasta los bordes de este rectángulo. Cuando un sprite está entre dos celdas
necesita una fila y una columna más en la pantalla, pero RAGE1 las añade solo. No tienes que dejar
nada vacío.

El rectángulo es también el tamaño que usa el juego para el movimiento: un héroe de 3 filas por 2
columnas tiene 16 píxeles de ancho y 24 de alto cuando intenta pasar por una puerta, aunque su dibujo
sea más delgado.

## La máscara

Un sprite es un rectángulo, pero un fantasma no. La **máscara** dice qué píxeles del rectángulo son
transparentes. Los píxeles que no están ni en el dibujo ni en la máscara son **sólidos**: tapan el
fondo.

![Un fantasma: el dibujo, sus píxeles, su máscara, el resultado sobre una pared de ladrillo, y el resultado sin máscara](../img/06-mask.png)

En el último dibujo no hay nada transparente, y el fantasma lleva una caja blanca alrededor. En el
anterior se ve la pared por las esquinas, pero no por los ojos, que no están en la máscara. (Los
ladrillos de detrás del fantasma son azules por [las reglas de color](#el-color-de-un-sprite) del
ZX.)

Estas son las cuatro combinaciones para cada píxel:

| En el dibujo (`PIXELS`) | En la máscara (`MASK`) | Se ve |
|---|---|---|
| sí | no | el sprite, en su color |
| no | no | el color del papel (el fondo) de la celda: tapa lo que hay detrás |
| no | sí | lo que hay detrás del sprite |
| sí | sí | el sprite, en su color. No lo hagas si tu juego es también para el CPC, ver más abajo |

Un sprite queda mejor con un contorno de píxeles sólidos, de un píxel de ancho, a su alrededor: se
distingue bien sobre cualquier fondo.

## Dibujar con texto: PIXELS y MASK

Cada línea es una línea de píxeles, de arriba abajo, y **cada píxel son dos caracteres**:

| | En `PIXELS` | En `MASK` |
|---|---|---|
| `##` | un píxel del dibujo | un píxel transparente |
| `..` | nada | no transparente |

Esta es una bala de `games/default`, una bola de 5x5 píxeles en un sprite de una celda:

```
BEGIN_SPRITE
	NAME	Bullet01
	ROWS	1
	COLS	1
	FRAMES	1

	PIXELS	..######........
	PIXELS	##....####......
	PIXELS	##..######......
	PIXELS	##########......
	PIXELS	..######........
	PIXELS	................
	PIXELS	................
	PIXELS	................

	MASK	##......########
	MASK	..........######
	MASK	..........######
	MASK	..........######
	MASK	##......########
	MASK	################
	MASK	################
	MASK	################
END_SPRITE
```

- Una línea tiene 16 caracteres por cada columna del sprite.
- Hay `ROWS` x 8 líneas de `PIXELS` por cada frame, y las mismas de `MASK`.
- Con varios frames, escribe las líneas del frame 0, después las del frame 1, y así sucesivamente.
  Puedes escribir juntos los `PIXELS` y los `MASK` de un frame, y después los del siguiente, como en
  `games/default/game_data/sprites/Ghost01.gdata`.

## Dibujar en un PNG: PNG_DATA y PNG_MASK

Dibuja todos tus sprites en una o varias imágenes PNG, y usa un color para el dibujo, otro para la
parte transparente, y cualquier otro para la parte sólida. Una elección habitual es blanco para el
dibujo, negro para el contorno, y rojo para la máscara. Esta es la imagen de Marcos, el héroe de
`games/tutorial`, ampliada, con el número de cada frame:

![Los 28 frames de Marcos, en blanco, negro y rojo](../img/06-frames.png)

Y así se sacan de ella el frame 0 y el frame 1:

```
	PNG_DATA	FILE=game_data/png/marcos-sprites.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=24 FGCOLOR=FFFFFF
	PNG_MASK	FILE=game_data/png/marcos-sprites.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=24 MASKCOLOR=FF0000
	PNG_DATA	FILE=game_data/png/marcos-sprites.png XPOS=16 YPOS=0 WIDTH=16 HEIGHT=24 FGCOLOR=FFFFFF
	PNG_MASK	FILE=game_data/png/marcos-sprites.png XPOS=16 YPOS=0 WIDTH=16 HEIGHT=24 MASKCOLOR=FF0000
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `FILE` | sí | El fichero PNG, desde el directorio del juego: `game_data/png/<name>.png` |
| `XPOS`, `YPOS` | sí | El píxel superior izquierdo del rectángulo. El primer píxel de la imagen es el 0,0 |
| `WIDTH` | sí | Ancho del rectángulo en píxeles: `COLS` x 8 |
| `HEIGHT` | sí | Alto en píxeles: `ROWS` x 8 para un frame |
| `FGCOLOR` | sí, en `PNG_DATA` | El color del dibujo, `RRGGBB` en hexadecimal |
| `MASKCOLOR` | sí, en `PNG_MASK` | El color de la parte transparente, `RRGGBB` en hexadecimal |
| `HMIRROR` | no | `1`: refleja el frame, de izquierda a derecha |
| `VMIRROR` | no | `1`: refleja el rectángulo, de arriba abajo. Si tiene varios frames, también se invierte su orden |

- **Cada línea añade un frame**, en el orden en que las escribes. Los frames pueden estar en cualquier
  parte de la imagen, e incluso en imágenes distintas.
- También puedes dibujar los frames uno debajo de otro, y tomarlos todos con un solo `PNG_DATA` y un
  solo `PNG_MASK`. Entonces `HEIGHT` es `ROWS` x 8 x el número de frames.
- `FGCOLOR` y `MASKCOLOR` tienen que ser colores del ZX: `000000`, o con componentes que sean solo
  `00` y `C0` (colores normales), o solo `00` y `FF` (brillantes). Cada píxel de la imagen se toma
  como el más cercano de ellos antes de compararlo. La [tabla](05-BTILES.md) del capítulo de los
  BTiles los tiene todos.
- Estos colores solo separan las partes del dibujo. No son el color del sprite en el juego.
- Los píxeles transparentes del PNG no cuentan como transparentes. Píntalos con el color de la
  máscara.

### Frames reflejados

Si tu personaje anda hacia la izquierda igual que hacia la derecha, dibújalo una sola vez. Las abejas
de `games/tutorial` tienen 4 frames que vuelan hacia la izquierda. Los mismos 4, reflejados, vuelan
hacia la derecha:

```
	// frame 0: flying left
	PNG_DATA	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 FGCOLOR=FFFFFF
	PNG_MASK	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 MASKCOLOR=FF0000

	// frame 4: the same, flying right
	PNG_DATA	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 FGCOLOR=FFFFFF HMIRROR=1
	PNG_MASK	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 MASKCOLOR=FF0000 HMIRROR=1
```

`XPOS` e `YPOS` son los mismos que sin reflejar: solo se refleja el rectángulo. Escribe el reflejo en
las dos líneas, `PNG_DATA` y `PNG_MASK`. Un frame reflejado te ahorra dibujar, pero no memoria: ocupa
lo mismo que cualquier otro.

> En un BTile los argumentos tienen otros nombres (`PNG_HMIRROR`, `PNG_VMIRROR`, `PNG_ROTATE`). En un
> sprite son un error, y no se puede girar.

## El color de un sprite

En el ZX los colores son de las celdas de la pantalla, dos para cada celda: la **tinta** y el
**papel**. Un sprite no tiene colores propios: cuando entra en una celda, puede cambiar la tinta de
esa celda. Así que el color no se pone aquí, sino donde se usa el sprite, con `COLOR` del
[héroe](08-HERO.md), de `BULLET`, o de cada [enemigo](09-ENEMIES.md):

```
	ENEMY	NAME=Bee1	SPRITE=Bee	COLOR=INK_YELLOW \
		MOVEMENT=LINEAR XMIN=24 YMIN=40 XMAX=216 YMAX=40 INITX=120 INITY=40 DX=2 DY=0 \
		SPEED_DELAY=1 ANIMATION_DELAY=4 BOUNCE=0
```

Solo cambia la tinta; el papel y el brillo de la celda se quedan como estaban. Y cambia en **todas las
celdas** que toca el rectángulo del sprite, también donde el sprite es transparente. Este es Marcos,
cuyo color es el blanco, junto a una pared de ladrillos rojos y blancos:

![Marcos en una esquina: los ladrillos de las celdas de su alrededor se han vuelto blancos](../img/06-clash.png)

Pasa en todos los juegos del ZX. Para que se note menos, deja el suelo despejado donde se mueven las
cosas, usa un papel negro, o dale al sprite la tinta del decorado. Un héroe sin `COLOR` toma la tinta
que tiene cada celda. Más en [Color](14-COLOUR.md).

Las líneas `ATTR` son solo para los BTiles: en un sprite son un error.

## Animación: FRAMES y SEQUENCE

Una **secuencia** es una lista de frames, en el orden en que se muestran. Cuando termina, vuelve a
empezar.

```
	SEQUENCE	NAME=FlyLeft	FRAMES=0,1,2,3
	SEQUENCE	NAME=FlyRight	FRAMES=4,5,6,7
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `NAME` | sí | Letras, dígitos y `_`. No puede ser `Main` |
| `FRAMES` | sí | Números de frame separados por comas, **sin espacios**. El primer frame es el 0 |

Puedes repetir frames (`FRAMES=0,1,2,1`), o usar el mismo frame en varias secuencias. Los frames
tienen que existir: con `FRAMES 8` van del 0 al 7.

Todos los sprites tienen una secuencia llamada `Main` sin escribirla: todos sus frames, del primero al
último. El nombre está reservado, así que no puedes definirla. Si ese orden es todo lo que necesitas,
no escribas ningún `SEQUENCE`.

Cada uno de los que usan un sprite tiene su propia forma de nombrar las secuencias:

| Quién | Cómo elige el frame |
|---|---|
| El héroe | Una secuencia para cada dirección (`SEQUENCE_UP`, `SEQUENCE_DOWN`, `SEQUENCE_LEFT`, `SEQUENCE_RIGHT`), y un frame para estar parado en cada una (`STEADY_FRAMES`) |
| Un enemigo | `Main`, o la de `INITIAL_SEQUENCE`. Puede cambiar entre dos, `SEQUENCE_A` y `SEQUENCE_B`, cuando se da la vuelta |
| Una bala | No está animada. Tiene un frame para cada dirección: `SPRITE_FRAME_UP`, `SPRITE_FRAME_DOWN`, `SPRITE_FRAME_LEFT`, `SPRITE_FRAME_RIGHT`; sin ellos, el frame 0 |

Marcos tiene cuatro secuencias de seis frames, y los frames 24 a 27 para estar parado:

```
	SEQUENCE	NAME=WalkRight	FRAMES=0,1,2,3,4,5
	SEQUENCE	NAME=WalkLeft	FRAMES=6,7,8,9,10,11
	SEQUENCE	NAME=WalkUp	FRAMES=12,13,14,15,16,17
	SEQUENCE	NAME=WalkDown	FRAMES=18,19,20,21,22,23
```

Y la definición de su héroe los usa así:

```
	SEQUENCE_UP	WalkUp
	SEQUENCE_DOWN	WalkDown
	SEQUENCE_LEFT	WalkLeft
	SEQUENCE_RIGHT	WalkRight
	STEADY_FRAMES	LEFT=27 RIGHT=26 UP=24 DOWN=25
```

La velocidad de la animación también está ahí, en `ANIMATION_DELAY`. Ver [El héroe](08-HERO.md) y
[Enemigos](09-ENEMIES.md).

## Gráficos para el CPC: CPC_PNG_DATA (solo CPC)

El CPC puede usar los sprites que dibujaste para el ZX, en un color. `CPC_PNG_DATA` le da a un sprite
otro dibujo, solo para el CPC, con hasta 4 colores en su modo de vídeo 1 y hasta 16 en el modo 0:

```
PATCH_SPRITE	NAME=Bullet01
	CPC_PNG_DATA	FILE=game_data/png/bullet.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8 MASKCOLOR=FF00FF
END_SPRITE
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `FILE` | sí | El fichero PNG, como en `PNG_DATA` |
| `XPOS`, `YPOS` | sí | El píxel superior izquierdo del rectángulo |
| `WIDTH`, `HEIGHT` | sí | Su tamaño en píxeles. El sprite entero necesita `COLS` x 8 por `ROWS` x 8 x `FRAMES` |
| `MASKCOLOR` | sí | El color de los píxeles transparentes, `RRGGBB` en hexadecimal. El mismo en todas las líneas del sprite |

No hay más argumentos: estos frames no se pueden reflejar. Si hay varias líneas, se ponen una debajo
de otra, en orden, así que puedes escribir una línea por cada frame. Una línea da tanto el dibujo como
la máscara.

Depende del modo de vídeo del juego, `CPC_MODE`:

| `CPC_MODE` | `CPC_PNG_DATA` | `PIXELS` y `MASK`, o `PNG_DATA` y `PNG_MASK` |
|---|---|---|
| `1`, `1_IMASK` | opcional; sustituye al dibujo del ZX | necesarios si no hay `CPC_PNG_DATA` |
| `0`, `0_IMASK` | necesario | no se usan |
| `1_MONO`, `2` | no se usa | necesarios |
| (un juego de ZX) | no se usa | necesarios |

- Los colores tienen que ser colores del CPC (componentes `00`, `80` o `FF`) y estar en la paleta del
  juego, como en los [BTiles](05-BTILES.md).
- Los píxeles transparentes del PNG cuentan como negros, no como transparentes. Píntalos con el
  `MASKCOLOR`.
- En los modos `1_IMASK` y `0_IMASK`, la pluma 0 (el primer color de la paleta) es siempre
  transparente en un sprite. Si tu dibujo la usa, recibes un aviso, y el fondo se ve a través de ella.
- En los modos `1` y `1_IMASK`, un sprite sin `CPC_PNG_DATA` no puede tener un píxel a la vez en
  `PIXELS` y en `MASK`: datagen se para, y te dice qué píxel es.

[El Amstrad CPC](17-CPC.md) explica los modos de vídeo y la paleta, y cómo guardar el `PATCH_SPRITE`
en un directorio que solo lee el build del CPC.

## REAL_PIXEL_WIDTH y REAL_PIXEL_HEIGHT: balas en el ZX

Una bala ocupa una celda entera, pero su dibujo suele ser más pequeño. Si dices su tamaño real, el ZX
dibuja la bala en menos celdas la mayor parte del tiempo, y el juego va más rápido:

```
	REAL_PIXEL_WIDTH	5
	REAL_PIXEL_HEIGHT	5
```

| Directiva | ¿Obligatoria? | Qué es |
|---|---|---|
| `REAL_PIXEL_WIDTH` | no | Ancho del dibujo en píxeles, desde el borde izquierdo. Por defecto, todo el ancho |
| `REAL_PIXEL_HEIGHT` | no | Alto del dibujo en píxeles, desde el borde de arriba. Por defecto, todo el alto |

- Dibuja la bala pegada a la esquina superior izquierda de su celda, como `Bullet01` más arriba. Lo
  que pase del tamaño real puede salir cortado.
- Solo se usan para el sprite de las balas del héroe, y solo con la librería de sprites SP1, la
  habitual en el ZX. Con JSP, la que usa el CPC, no hacen nada. La librería se elige con
  `GFX_BACKEND`: ver [La configuración del juego](04-GAME-CONFIG.md).
- No cambian a qué le da la bala.

## Cambiar un sprite con un parche

`PATCH_SPRITE NAME=<name>` ... `END_SPRITE` cambia algunas directivas de un sprite que ya está
definido. Ver [Los ficheros GDATA](03-GDATA-FILES.md).

## Límites de tamaño y memoria

- El sprite de una bala tiene que tener 1 fila y 1 columna.
- Un sprite puede tener como mucho 31 columnas, y tiene que caber en la zona de juego, la parte de la
  pantalla donde ocurre el juego. En la práctica, 2x2 y 3x2 son tamaños habituales. Cuanto más grande
  es el sprite, más lento va el juego.

Los sprites ocupan mucha más memoria que los BTiles, porque también se guarda la máscara, y los frames
no comparten nada entre ellos. En el ZX, cada frame ocupa 16 x (`ROWS` + 1) x `COLS` bytes:

| Tamaño | Un frame | 8 frames |
|---|---|---|
| 1x1 | 32 bytes | 256 bytes |
| 2x2 | 96 bytes | 768 bytes |
| 3x2 (filas x columnas) | 128 bytes | 1024 bytes |

- En el CPC un frame ocupa lo mismo en los modos `1_MONO` y `2`, el doble en el modo `1`, y el
  cuádruple en el modo `0`. En `1_IMASK` y `0_IMASK` ocupa la mitad de lo que ocupa en `1` y `0`.
- Un frame usado dos veces en una secuencia se guarda una sola vez. Para andar en cuatro pasos,
  `FRAMES=0,1,2,1` solo necesita tres frames.
- Ver [Memoria](16-MEMORY.md) si tu juego no cabe.

## Errores frecuentes

En estos mensajes, `T` representa el nombre de tu sprite.

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `Sprite 'T' has no ROWS`, `... no COLS`, `... no FRAMES` | Falta una directiva obligatoria | Añádela. `FRAMES` es obligatoria también cuando es 1 |
| `Sprite 'T' has no PIXELS`, `Sprite 'T' has no MASK` | Falta la mitad del dibujo | Añade `PIXELS` y `MASK`, o `PNG_DATA` y `PNG_MASK` |
| `Sprite 'T' should have 16 PIXELS elements`, `Sprite 'T' should have 8 MASK elements` | El número de líneas está mal: falta un frame, o `HEIGHT` está mal | Pon `ROWS` x 8 líneas por cada uno de los `FRAMES`, o un `PNG_DATA` y un `PNG_MASK` por cada uno |
| `Sprite 'T': PIXELS lines should be of length 32 (COLS x 16), not 30` (o `MASK`) | Una línea es demasiado larga o demasiado corta, o `WIDTH` está mal | Escribe `COLS` x 16 caracteres, o `WIDTH` = `COLS` x 8 |
| `SEQUENCE: ... 'FlyRight': there is no frame 8: with FRAMES 8 they are 0..7` | Una secuencia nombra un frame que no existe | Los frames van de 0 a `FRAMES` - 1 |
| `Sprite 'T': SEQUENCE name 'Main' is reserved and should not be used` | Has definido `Main` | Dale otro nombre, o quítala si tiene todos los frames en orden |
| `SPRITE: <file>, line 2: duplicate SPRITE name 'T'` | Dos sprites con el mismo nombre | Cambia uno de ellos |
| `Syntax error: ... 'DATASET home' not recognized (SPRITE section)`, `... 'ATTR INK_RED' not recognized ...` | Un sprite no tiene `DATASET` ni `ATTR` | Quita la línea |
| `Syntax error: ... 'TYPE MASK' not recognized (SPRITE section)` | No existe la directiva `TYPE` (algunos ejemplos antiguos la tienen en un comentario) | Quita la línea |
| `ENEMY: ... ENEMY Bee1: sequence specified with SEQUENCE_A is not defined: sprite 'Bee' has no sequence 'Fly'` | El enemigo nombra una secuencia que su sprite no tiene | Comprueba el nombre, también las mayúsculas |
| `PNG_DATA: ... missing FGCOLOR argument`, `PNG_MASK: ... missing MASKCOLOR argument` | Falta el color, o está en la otra línea | `FGCOLOR` es para `PNG_DATA`, `MASKCOLOR` para `PNG_MASK` |
| `PNG_DATA: ... could not load PNG file build/game_data/png/nope.png` | `FILE` está mal | Escribe la ruta desde el directorio del juego, empezando por `game_data/` |
| `PNG_DATA: ... PNG file ... is 256x128, the region 16x16 at 4800,0 does not fit` | El rectángulo está fuera de la imagen, o una parte de él | Corrige esa línea |
| `PNG_DATA: ... FGCOLOR must be a colour of the ZX, RRGGBB in hexadecimal: ..., not 'D7D7D7'` (o `MASKCOLOR`) | No es un color del ZX | Usa el más cercano del ZX |
| `PATCH_SPRITE: ... is not the name of an existing SPRITE` | Parcheas un sprite que no existe | Comprueba el nombre |
| El sprite no se ve, o es una caja sólida | `FGCOLOR` o `MASKCOLOR` no es el color de la imagen | Mira el color en el editor de imágenes, y usa el más cercano del ZX |
| Hay una caja alrededor del sprite | Los píxeles transparentes no están en la máscara | Píntalos con el color de `MASKCOLOR` |
| El dibujo mira a la izquierda y el hueco de la máscara a la derecha | `HMIRROR=1` está solo en una de las dos líneas | Escríbelo en las dos |
| `PNG_DATA: ... unknown argument PNG_HMIRROR` | Es el nombre que usan los BTiles | En un sprite es `HMIRROR` |
| La bala sale cortada por la derecha o por abajo | `REAL_PIXEL_WIDTH` o `REAL_PIXEL_HEIGHT` es demasiado pequeño, o el dibujo no está en la esquina superior izquierda | Corrígelos, o quítalos |

Y para el CPC:

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `Sprite 'Bullet01': frame 0, row 0, column 1: pixel set in both PIXELS and MASK, which CPC_MODE 1 cannot draw (...): clear it in one of them` | Un píxel está en el dibujo y en la máscara | Quítalo de `MASK`. En el ZX se ve igual |
| `Sprite 'Bullet01': frame 0: 32 opaque pixels in pen 0, which CPC_MODE 1_IMASK draws transparent (the first at row 0, column 4)` | Un aviso: píxeles sólidos en el primer color de la paleta | Usa otro color, u otro orden en `CPC_PALETTE` |
| `CPC_PNG_DATA: ... missing MASKCOLOR argument` | Siempre es obligatorio en un sprite | Añádelo |
| `CPC_PNG_DATA: ... MASKCOLOR must be a colour RRGGBB in hexadecimal, not 'RED'` | No son seis dígitos hexadecimales | Corrígelo |
| `... MASKCOLOR must be the same in all the CPC_PNG_DATA lines of a sprite` | Dos líneas tienen colores distintos | Usa un solo color |

Los errores sobre el tamaño, la paleta y los colores de los gráficos son los mismos que los de los
[BTiles](05-BTILES.md).

## Ver también

- `games/default`: sprites con texto (`Ghost01`, `Bullet01`) y desde un PNG (`GhostPNG`, `Bullet02`,
  un cuchillo con un frame para cada dirección)
- `games/tutorial`: el héroe con cuatro formas de andar (`Marcos`), frames reflejados (`Bee`), y la
  página [Diseñar el héroe](../../tutorial/es/TUT040-HERO.md) del tutorial
- `games/minimal_jsp_cpc_mode0`, `games/minimal_jsp_cpc_mode1`: `CPC_PNG_DATA`
- [El héroe](08-HERO.md), [Enemigos](09-ENEMIES.md), [Color](14-COLOUR.md)
