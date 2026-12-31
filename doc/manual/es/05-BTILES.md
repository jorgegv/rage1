_[English version](../05-BTILES.md)_

# BTiles: los gráficos de los decorados

[Manual](README.md) · anterior: [La configuración del juego](04-GAME-CONFIG.md) ·
siguiente: [Sprites](06-SPRITES.md)

Un BTile ("big tile", tile grande) es un gráfico que se queda donde lo pones: un ladrillo, un árbol,
una puerta, una llave en el suelo. Lo dibujas una vez, le das un nombre, y después lo colocas con
ese nombre todas las veces que quieras. Este capítulo explica cómo dibujar BTiles, con texto o desde
una imagen PNG, y cómo animarlos. Cómo colocarlos está en [Pantallas](07-SCREENS.md) y en
[Objetos y crumbs](10-ITEMS.md).

![La primera pantalla de games/default: los árboles, la hierba, la escalera, las píldoras y el borde son BTiles](../img/zx-default-start.png)

## En pocas palabras

Una **celda** es un cuadrado de 8x8 píxeles. La pantalla del ZX es una cuadrícula de 32x24 celdas, y
cada celda solo puede mostrar dos colores: la **tinta** (el dibujo) y el **papel** (el fondo). Un
BTile es un rectángulo de celdas, así que tienes que decir cuántas filas y columnas de celdas tiene,
qué píxeles son tinta, y los dos colores de cada celda:

```
BEGIN_BTILE
	NAME	Star
	ROWS	1
	COLS	1

	PIXELS	......####......
	PIXELS	......####......
	PIXELS	################
	PIXELS	..############..
	PIXELS	....########....
	PIXELS	..############..
	PIXELS	..####....####..
	PIXELS	####........####

	ATTR	INK_YELLOW | PAPER_BLACK | BRIGHT
END_BTILE
```

O lo dibujas en un editor de imágenes, y dices dónde está en el fichero PNG:

```
BEGIN_BTILE
	NAME	Table
	ROWS	3
	COLS	4
	PNG_DATA	FILE=game_data/png/tiles.png XPOS=96 YPOS=0 WIDTH=32 HEIGHT=24
END_BTILE
```

Después, una pantalla puede colocarlo, por ejemplo como obstáculo:

```
	OBSTACLE	NAME=Table1	BTILE=Table	ROW=8 COL=10
```

Los BTiles van en ficheros de `game_data/btiles/`, uno o varios en cada fichero.

## Para qué puedes usar un BTile

| Uso | Directiva | Capítulo |
|---|---|---|
| Algo que el héroe no puede atravesar | `OBSTACLE` | [Pantallas](07-SCREENS.md) |
| Algo que está solo para verlo | `DECORATION` | [Pantallas](07-SCREENS.md) |
| Algo que hace daño al héroe | `HARMFUL` | [Pantallas](07-SCREENS.md) |
| Un motivo que rellena una zona | `BACKGROUND` | [Pantallas](07-SCREENS.md) |
| Algo que se recoge | `ITEM`, `CRUMB_TYPE` | [Objetos y crumbs](10-ITEMS.md) |
| El icono que se dibuja por cada vida | `LIVES` | [El héroe](08-HERO.md) |
| Cualquier cosa que dibuje tu propio código | | [Tu propio código](12-GAME-FUNCTIONS.md) |

Lo que hace el BTile en el juego se decide donde lo colocas, no aquí. El mismo BTile puede ser un
obstáculo en una pantalla y un decorado en otra.

## Todas las directivas

| Directiva | ¿Obligatoria? | Qué es |
|---|---|---|
| [`NAME`](#name-rows-y-cols) | sí | El nombre del BTile |
| [`ROWS`, `COLS`](#name-rows-y-cols) | sí | Su tamaño, en celdas |
| [`PIXELS`](#dibujar-con-texto-pixels-y-attr) | sí, o un PNG | Una línea de píxeles |
| [`ATTR`](#dibujar-con-texto-pixels-y-attr) | sí, o un PNG | Los colores de una celda |
| [`PNG_DATA`](#dibujar-en-un-png-png_data) | no | Toma los píxeles y los colores de una imagen PNG |
| [`FRAMES`](#btiles-animados-frames-y-sequence) | no | Cuántos dibujos tiene; por defecto, 1 |
| [`SEQUENCE`](#btiles-animados-frames-y-sequence) | no | Un orden en el que mostrar los frames |
| [`DATASET`](#dataset-btiles-que-solo-usa-tu-código) | no | Un sitio más en memoria para el BTile |
| [`CPC_PNG_DATA`](#gráficos-para-el-cpc-cpc_png_data-solo-cpc) | no | Otro dibujo para el CPC, con más colores |

## NAME, ROWS y COLS

```
	NAME	Tree01
	ROWS	3
	COLS	2
```

| Directiva | ¿Obligatoria? | Qué es |
|---|---|---|
| `NAME` | sí | Letras, dígitos y `_`, sin espacios. Dos BTiles no pueden tener el mismo nombre |
| `ROWS` | sí | Alto en celdas (de 8 píxeles cada una) |
| `COLS` | sí | Ancho en celdas |

El árbol de `games/default` es de 3 filas por 2 columnas, es decir, 16x24 píxeles. Así está hecho,
con los colores de cada una de sus seis celdas:

![El árbol ampliado: 3 filas y 2 columnas de celdas, cada una con sus dos colores](../img/05-btile.png)

## Dibujar con texto: PIXELS y ATTR

### PIXELS

Cada línea `PIXELS` es una línea de píxeles, de arriba abajo. **Cada píxel son dos caracteres**, para
que el dibujo conserve su forma en el editor de texto:

- `##` es un píxel de tinta
- `..` es un píxel de papel

Una línea tiene todo el ancho del BTile: 16 caracteres por cada columna. Tiene que haber 8 líneas por
cada fila. Así que un BTile de 3 filas y 2 columnas tiene 24 líneas de 32 caracteres.

Solo se aceptan los caracteres `#` y `.`. Si los dos caracteres de un píxel son distintos, el píxel
es de tinta.

### ATTR

Los dos colores de una celda son su **atributo**. Escribe una línea `ATTR` por cada celda: la primera
fila de izquierda a derecha, después la segunda fila, y así sucesivamente. El árbol necesita seis
líneas:

```
	ATTR	INK_GREEN | PAPER_BLACK
	ATTR	INK_GREEN | PAPER_BLACK | BRIGHT
	ATTR	INK_GREEN | PAPER_BLACK
	ATTR	INK_GREEN | PAPER_BLACK | BRIGHT
	ATTR	INK_RED | PAPER_BLACK
	ATTR	INK_RED | PAPER_BLACK | BRIGHT
```

| Parte | Qué es |
|---|---|
| `INK_x` | El color de los píxeles de tinta |
| `PAPER_x` | El color de los píxeles de papel |
| `BRIGHT` | La versión más brillante de los dos colores. No lo pongas para los normales |
| `FLASH` | La tinta y el papel se intercambian todo el rato, ellos solos. No lo pongas para una celda fija |

Donde `x` es `BLACK`, `BLUE`, `RED`, `MAGENTA`, `GREEN`, `CYAN`, `YELLOW` o `WHITE`. Une las partes
con `|`. `BRIGHT` se aplica a los dos colores de la celda: no puedes tener una tinta brillante sobre
un papel normal.

En un juego de un solo color (`COLOR MODE=MONO`), los atributos de los BTiles no se usan. Ver
[Color](14-COLOUR.md).

## Dibujar en un PNG: PNG_DATA

`PNG_DATA` toma un rectángulo de una imagen PNG, y saca de él tanto los píxeles como los colores. No
escribes ni `PIXELS` ni `ATTR`. Una sola imagen puede contener todos los BTiles del juego, y también
los sprites. Esta es la imagen de `games/mapgen` (el `tiles.png` de `games/tutorial` es igual, pero
sin los ladrillos ni la píldora), ampliada, con el número de cada columna y fila de celdas
(multiplícalo por 8 para saber el píxel):

![Un PNG con juguetes, muebles y ladrillos, todos en la misma imagen](../img/05-tiles.png)

```
BEGIN_BTILE
	NAME	Bed
	ROWS	3
	COLS	5
	PNG_DATA	FILE=game_data/png/tiles.png XPOS=0 YPOS=32 WIDTH=40 HEIGHT=24
END_BTILE
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `FILE` | sí | El fichero PNG, desde el directorio del juego: `game_data/png/<name>.png` |
| `XPOS`, `YPOS` | sí | El píxel superior izquierdo del rectángulo. El primer píxel de la imagen es el 0,0 |
| `WIDTH` | sí | Ancho del rectángulo en píxeles. Tiene que ser `COLS` x 8 |
| `HEIGHT` | sí | Alto en píxeles. Tiene que ser `ROWS` x 8, o `ROWS` x 8 x `FRAMES` si está [animado](#btiles-animados-frames-y-sequence) |
| `PNG_HMIRROR` | no | `1`: refleja la imagen, de izquierda a derecha |
| `PNG_VMIRROR` | no | `1`: refleja la imagen, de arriba abajo |
| `PNG_ROTATE` | no | De `0` a `3`: gira la imagen ese número de cuartos de vuelta a la izquierda (en sentido contrario a las agujas del reloj). Por defecto, 0 |

El rectángulo puede empezar en cualquier píxel, pero es bueno dibujar los BTiles sobre una cuadrícula
de 8x8 píxeles: verás cada celda como la ve el juego, y además `XPOS` e `YPOS` serán múltiplos de 8.

### Qué colores usar

El PNG debería usar solo los 15 colores del ZX:

| Color | Normal | Con `BRIGHT` |
|---|---|---|
| Negro | `000000` | `000000` |
| Azul | `0000C0` | `0000FF` |
| Rojo | `C00000` | `FF0000` |
| Magenta | `C000C0` | `FF00FF` |
| Verde | `00C000` | `00FF00` |
| Cian | `00C0C0` | `00FFFF` |
| Amarillo | `C0C000` | `FFFF00` |
| Blanco | `C0C0C0` | `FFFFFF` |

`tools/ZX-Spectrum.gpl` es una paleta con estos colores para GIMP y otros editores de imágenes.
Cualquier otro color se toma como el más cercano de la tabla (un blanco normal dibujado como
`D7D7D7`, como hacen muchos programas, funciona). Un píxel transparente cuenta como negro. Uno que
solo es transparente en parte cuenta con su propio color, como si fuera sólido.

### Cómo se eligen la tinta y el papel

datagen, la herramienta que lee los ficheros GDATA, mira los colores de cada celda de 8x8 píxeles:

| La celda tiene | Papel | Tinta |
|---|---|---|
| Negro y otro color | negro | el otro color |
| Dos colores, ninguno de ellos negro | el color con menos píxeles | el color con más píxeles |
| Un color | negro | ese color, en todos los píxeles |
| Solo negro | negro | negro |
| Tres colores o más | como arriba, con los dos que cuentan | esos píxeles, **y todos los píxeles de los demás colores** |

La celda tiene `BRIGHT` si cualquiera de sus dos colores es brillante. Así que no mezcles un color
normal y uno brillante en una celda: los dos serán brillantes.

Con tres colores o más recibes un aviso como este, y esa celda se ve mal. Busca una celda donde se
toquen dos cosas de distintos colores:

```
Warning: color #FFFF00 (YELLOW)  detected but ignored
```

### Tus propios colores para un PNG

Puedes escribir líneas `ATTR` junto con `PNG_DATA`. Los píxeles salen de la imagen, y los colores de
tus líneas. Este es un ejemplo de `games/default`:

```
BEGIN_BTILE
	NAME	PNGTest
	ROWS	2
	COLS	3
	PNG_DATA	FILE=game_data/png/btile.png XPOS=8 YPOS=8 WIDTH=24 HEIGHT=16
	ATTR	INK_RED | PAPER_WHITE | BRIGHT
	ATTR	INK_RED | PAPER_WHITE | BRIGHT
	ATTR	INK_RED | PAPER_WHITE | BRIGHT
	ATTR	INK_BLUE | PAPER_WHITE | BRIGHT
	ATTR	INK_BLUE | PAPER_WHITE | BRIGHT
	ATTR	INK_BLUE | PAPER_WHITE | BRIGHT
END_BTILE
```

### BTiles reflejados y girados

De un dibujo puedes sacar varios BTiles. Esta es la cama, con cada una de las transformaciones:

![La cama tal como es, reflejada en los dos sentidos, y girada uno, dos y tres cuartos de vuelta](../img/05-transform.png)

**Primero se transforma la imagen entera, y después se recorta el rectángulo.** Así que `XPOS`,
`YPOS`, `WIDTH` y `HEIGHT` son los del dibujo en la imagen transformada, no en el fichero. Puedes
transformar la imagen en tu editor de imágenes y leer ahí la posición, o calcularla:

| Transformación | `XPOS` | `YPOS` | `WIDTH`, `HEIGHT` |
|---|---|---|---|
| `PNG_HMIRROR=1` | ancho de la imagen - `XPOS` - `WIDTH` | el mismo | los mismos |
| `PNG_VMIRROR=1` | el mismo | alto de la imagen - `YPOS` - `HEIGHT` | los mismos |
| `PNG_ROTATE=1` | `YPOS` | ancho de la imagen - `XPOS` - `WIDTH` | intercambiados (y también `ROWS` y `COLS`) |
| `PNG_ROTATE=2` | ancho de la imagen - `XPOS` - `WIDTH` | alto de la imagen - `YPOS` - `HEIGHT` | los mismos |
| `PNG_ROTATE=3` | alto de la imagen - `YPOS` - `HEIGHT` | `XPOS` | intercambiados (y también `ROWS` y `COLS`) |

(Los nombres de la tabla son los valores que el dibujo tiene en el fichero.) Por ejemplo, `tiles.png`
tiene 192 píxeles de ancho, y la cama está en `XPOS=0`. En la imagen reflejada está en
192 - 0 - 40 = 152:

```
BEGIN_BTILE
	NAME	BedMirrored
	ROWS	3
	COLS	5
	PNG_DATA	FILE=game_data/png/tiles.png XPOS=152 YPOS=32 WIDTH=40 HEIGHT=24 PNG_HMIRROR=1
END_BTILE
```

Si pones varias de ellas, la imagen primero se gira, después se refleja de izquierda a derecha, y
después de arriba abajo.

> En un sprite los argumentos tienen otros nombres (`HMIRROR`, `VMIRROR`) y funcionan de otra manera.
> Los de uno son un error en el otro.

## BTiles animados: FRAMES y SEQUENCE

Un fuego, un reloj o una cascada necesitan varios dibujos, llamados **frames**. Pon cuántos son en
`FRAMES`, y después las líneas `PIXELS` y `ATTR` de todos ellos, un frame detrás de otro. Este es el
fuego de `games/default`, con dos frames de una celda:

![Los dos frames del fuego](../img/05-frames.png)

```
BEGIN_BTILE
	NAME	AnimatedFire
	ROWS	1
	COLS	1
	FRAMES	2

	// 8 PIXELS lines for frame 0, and 8 more for frame 1 (not shown here)

	ATTR	INK_RED | PAPER_BLACK | BRIGHT
	ATTR	INK_RED | PAPER_BLACK

	SEQUENCE	NAME=FireSeq FRAMES=1,0
END_BTILE
```

| Directiva | ¿Obligatoria? | Qué es |
|---|---|---|
| `FRAMES` | no | Número de frames, de 1 a 255. Por defecto, 1 |

Una **secuencia** es una lista de frames, en el orden en que se muestran. Cuando termina, vuelve a
empezar.

| Argumento de `SEQUENCE` | ¿Obligatorio? | Qué es |
|---|---|---|
| `NAME` | sí | Letras, dígitos y `_`. Un BTile puede tener varias secuencias, cada una con su nombre |
| `FRAMES` | sí | Números de frame separados por comas, **sin espacios**. El primer frame es el 0 |

Puedes repetir frames en una secuencia, por ejemplo `FRAMES=0,1,2,1`.

En un BTile siempre tienes que escribir tú la secuencia; no hay ninguna por defecto (los sprites sí
tienen una). Los frames de la lista tienen que existir: con `FRAMES 2` son el 0 y el 1.

Para ver el BTile en movimiento, nombra la secuencia donde lo colocas, y pon las dos velocidades:

```
	OBSTACLE	NAME=Fire	BTILE=AnimatedFire ROW=18 COL=2 SEQUENCE=FireSeq ANIMATION_DELAY=5 SEQUENCE_DELAY=2
```

Los tres argumentos van juntos, y se explican en [Pantallas](07-SCREENS.md). Sin ellos, el BTile
muestra su frame 0. Los objetos, los crumbs, el icono de vida y el `BACKGROUND` muestran siempre el
frame 0.

### Frames desde un PNG

Dibuja los frames **uno debajo de otro**, y tómalos todos con un solo `PNG_DATA`: su alto es
`ROWS` x 8 x `FRAMES`. Para dos frames de 8x8 píxeles:

```
BEGIN_BTILE
	NAME	Flame
	ROWS	1
	COLS	1
	FRAMES	2
	PNG_DATA	FILE=game_data/png/flame.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=16
	SEQUENCE	NAME=Burn	FRAMES=0,1
END_BTILE
```

En un BTile solo cuenta una línea `PNG_DATA`: si hay más, la última sustituye a las otras. (En un
sprite es al revés, cada línea añade un frame.)

## DATASET: BTiles que solo usa tu código

Un **dataset** es un grupo de pantallas con todo lo que necesitan, que un juego de 128K trae a la
memoria cuando el héroe entra en una de ellas. La parte del juego que está siempre en memoria se
llama `home`. En un juego de 48K todo está en `home`. [Memoria](16-MEMORY.md) lo explica todo.

Normalmente no escribes esta directiva. datagen pone cada BTile en los datasets de las pantallas que
lo usan, y los BTiles de los objetos, los crumbs y las vidas en `home`.

La necesitas cuando **ninguna pantalla usa el BTile**, sino solo tu propio código; por ejemplo, un
logo en el menú. Si un BTile no se usa en ninguna pantalla, objeto, crumb ni icono de vida, datagen
lo deja fuera del juego. Escribe `DATASET home` para conservarlo:

```
BEGIN_BTILE
	NAME	Logo
	DATASET	home
	ROWS	2
	COLS	2
	PNG_DATA	FILE=game_data/png/house.png XPOS=32 YPOS=0 WIDTH=16 HEIGHT=16
END_BTILE
```

| Valor | Qué hace |
|---|---|
| `home` | El BTile está siempre en memoria, y tu código puede dibujarlo en cualquier momento |
| un número de dataset | El BTile se pone también en ese dataset, además de en los que lo necesitan |

En tu código C, un BTile que está en `home` se llama `BTILE_` y su nombre en mayúsculas: aquí,
`BTILE_LOGO`. Ver [Tu propio código](12-GAME-FUNCTIONS.md). Escribe `DATASET home` también en los
juegos de 48K: es lo que conserva el BTile en el juego.

## Gráficos para el CPC: CPC_PNG_DATA (solo CPC)

El CPC puede usar los BTiles que dibujaste para el ZX. Pero también puede mostrar más colores en cada
celda, hasta 4 en su modo de vídeo 1 y hasta 16 en el modo 0. `CPC_PNG_DATA` le da a un BTile otro
dibujo, solo para el CPC:

```
PATCH_BTILE	NAME=Live
	CPC_PNG_DATA	FILE=game_data/png/cpc_art.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8
END_BTILE
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `FILE` | sí | El fichero PNG, como en `PNG_DATA` |
| `XPOS`, `YPOS` | sí | El píxel superior izquierdo del rectángulo |
| `WIDTH`, `HEIGHT` | sí | Su tamaño en píxeles. El BTile entero necesita `COLS` x 8 por `ROWS` x 8 x `FRAMES` |

No hay más argumentos: estos gráficos no se pueden reflejar ni girar. Si escribes varias líneas
`CPC_PNG_DATA`, sus rectángulos se ponen uno debajo de otro, en orden, así que los frames pueden estar
en cualquier parte de la imagen.

Depende del modo de vídeo del juego, `CPC_MODE`:

| `CPC_MODE` | `CPC_PNG_DATA` | `PIXELS` y `ATTR`, o `PNG_DATA` |
|---|---|---|
| `1`, `1_IMASK` | opcional; sustituye al dibujo del ZX | necesario si no hay `CPC_PNG_DATA` |
| `0`, `0_IMASK` | necesario | no se usa |
| `1_MONO`, `2` | no se usa | necesario |
| (un juego de ZX) | no se usa | necesario |

- Dibuja con los colores del CPC: cada uno de los tres componentes (rojo, verde, azul) es `00`, `80` o
  `FF`. Cualquier otro color se toma como el más cercano, con un aviso. Un píxel transparente cuenta
  como negro.
- Cada color tiene que estar en la paleta del juego, `CPC_PALETTE`. Si no está, el build se para:
  datagen nunca pone un color parecido en su lugar.
- Sin `CPC_PALETTE`, datagen elige la paleta: los colores de `DEFAULT_BG_ATTR`, y los 2 más usados
  del resto (14 en el modo 0). Si tus gráficos necesitan otros, escribe una `CPC_PALETTE`.
- Si un juego es para las dos máquinas, pon el `CPC_PNG_DATA` en un `PATCH_BTILE` en el directorio del
  CPC, por ejemplo `cpc464/game_data/patches/btiles/`, como arriba. El ZX no lo ve nunca.

[El Amstrad CPC](17-CPC.md) explica los modos de vídeo, la paleta y esos directorios.

## Cambiar un BTile con un parche

`PATCH_BTILE NAME=<name>` ... `END_BTILE` cambia algunas directivas de un BTile que ya está definido,
por ejemplo para darle otros colores en una versión del juego. Ver
[Los ficheros GDATA](03-GDATA-FILES.md).

## Límites de tamaño y memoria

- Un BTile tiene que caber en la zona de juego, la parte de la pantalla donde ocurre el juego
  (ver [Pantallas](07-SCREENS.md)).
- Solo se pueden animar los primeros 256 BTiles que colocas en una pantalla.

La memoria es lo más escaso en estas máquinas. Esto es lo que ocupa un BTile en el ZX:

| Qué | Bytes |
|---|---|
| Los píxeles de cada celda **distinta** | 8 |
| Cada celda de cada frame | 3 |
| Cada vez que lo colocas en una pantalla | 6 |

Los píxeles de dos celdas iguales se guardan una sola vez, aunque estén en BTiles distintos o tengan
colores distintos. Así que:

- Construye las cosas grandes con celdas que se repiten: una pared de 8x4 celdas hecha con el mismo
  ladrillo ocupa los píxeles de un ladrillo.
- Dibuja sobre la cuadrícula de 8x8. El mismo ladrillo, movido un píxel, es otra celda.
- Un BTile de 4x2 celdas colocado una vez ocupa menos que ocho BTiles de 1x1 colocados uno a uno.
- En el CPC, una celda ocupa 16 bytes en el modo 1 y 32 en el modo 0.
- En un juego de 128K, una celda que usan varios datasets se guarda en cada uno de ellos.
  `SHARED_BTILE_CELLS` la guarda una sola vez: ver [Memoria](16-MEMORY.md).

## Errores frecuentes

En estos mensajes, `T` representa el nombre de tu BTile.

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `Btile has no NAME`, `Btile 'T' has no ROWS`, `... no COLS`, `... no PIXELS` | Falta una directiva obligatoria | Añádela |
| `Btile 'T' has no ATTR or PNG_ATTRS` | Hay `PIXELS` pero no colores | Añade una línea `ATTR` por cada celda |
| `Btile 'T' should have 24 PIXELS elements` | El número de líneas `PIXELS` está mal | Escribe `ROWS` x 8 líneas por cada frame |
| `Btile 'T' should have 6 ATTR elements` | El número de líneas `ATTR` está mal | Escribe `ROWS` x `COLS` líneas por cada frame |
| `Btile 'T' should have 6 elements in PNG_ATTR` | `WIDTH` y `HEIGHT` no son el tamaño del BTile | `WIDTH` es `COLS` x 8, `HEIGHT` es `ROWS` x 8 x `FRAMES` |
| `Btile 'T': PIXELS lines should be of length 16 (COLS x 16), not 14` | Una línea `PIXELS` es demasiado larga o demasiado corta | Escribe `COLS` x 16 caracteres |
| `Syntax error: <file>, line 5: 'PIXELS ##xx............' not recognized (BTILE section)` | Un carácter que no es `#` ni `.` | Corrige esa línea |
| `BTILE: <file>, line 2: duplicate BTILE name 'Live'` | Dos BTiles con el mismo nombre | Cambia uno de ellos |
| `BTILE: <file>, line 1: BEGIN_BTILE without END_BTILE` | Falta `END_BTILE` | Añádelo |
| `PNG_DATA: ... could not load PNG file build/game_data/png/nope.png` | `FILE` está mal | Escribe la ruta desde el directorio del juego, empezando por `game_data/` |
| `PNG_DATA: ... PNG file ... is 72x24, the region 16x16 at 400,0 does not fit` | El rectángulo está fuera de la imagen, o una parte de él | Comprueba la posición. Si la imagen está reflejada o girada, ver [más arriba](#btiles-reflejados-y-girados) |
| `PNG_DATA: ... PNG_ROTATE must be a number from 0 to 3, not '4'` | `PNG_ROTATE` está mal | Usa de 0 a 3 |
| `Warning: color #... detected but ignored` | Una celda con tres colores o más | Deja dos colores en cada celda |
| `OBSTACLE: ... Animated BTILES must define SEQUENCE, ANIMATION_DELAY and SEQUENCE_DELAY` | Falta uno de los tres donde lo colocas | Pon los tres, o ninguno |
| `PATCH_BTILE: <file>, line 1: 'Nope' is not the name of an existing BTILE` | Parcheas un BTile que no existe | Comprueba el nombre |
| `ATTR: ... the value must be a number, or names joined by '\|': ...` | Un color que no existe (`INK_ORANGE`), o un nombre que empieza por `FG_` o `BG_` | Usa los ocho nombres de [`ATTR`](#attr) |
| `DATASET: ... the value must be a number or 'home', not 'HOME'` | Mayúsculas | `home` en minúsculas, o un número |
| El compilador de C no conoce `BTILE_LOGO` | Ninguna pantalla usa el BTile | Añade `DATASET home` |
| `PNG_DATA: ... unknown argument HMIRROR` | Es el nombre que usan los sprites | En un BTile es `PNG_HMIRROR` |
| Cuando un sprite pasa por encima del BTile, cambia de color el fondo, no el dibujo | En una celda sin negro, el color con más píxeles es la tinta, y aquí es el fondo | Usa el negro como fondo |
| `SEQUENCE: ... 'S': there is no frame 2: with FRAMES 2 they are 0..1` | Una secuencia nombra un frame que no existe | Los frames van de 0 a `FRAMES` - 1 |

Y para el CPC:

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `BTile 'T': CPC_PNG_DATA game_data/png/x.png: colour ff8000 (firmware colour 15) is not in the palette (firmware colours 0,20,6,24)` | El gráfico usa un color que no está en la paleta | Cambia el gráfico, o añade el color a `CPC_PALETTE` |
| `CPC_PNG_DATA: ... colour c00000 is not a CPC colour (each component 00, 80 or FF), taken as firmware colour 6` | Un aviso: un color que el CPC no tiene | Usa colores del CPC en el PNG |
| `BTile 'T': CPC_PNG_DATA gives 4x8 pixels, it needs 8x8 (COLS*8 x ROWS*8*FRAMES)` | Los rectángulos no cubren el BTile | Corrige `WIDTH` y `HEIGHT`, o añade las líneas que faltan |
| `CPC_PNG_DATA: ... PNG file ... is 8x8, the region 8x8 at 4,0 does not fit` | El rectángulo se sale en parte de la imagen | Corrige la posición o el tamaño |
| `CPC_PNG_DATA: ... unknown argument PNG_ROTATE` | No tiene transformaciones | Dibújalo ya girado |
| `BTile 'T': CPC_MODE 0 draws CPC art only, and it has none: give it CPC_PNG_DATA` | El modo 0 no puede usar el dibujo del ZX | Dale un `CPC_PNG_DATA` |
| `Btile 'T' has no PIXELS and ATTR: a ZX game draws the ZX art, its CPC_PNG_DATA is drawn only on a CPC in CPC_MODE 1, 1_IMASK, 0 and 0_IMASK` | El BTile solo tiene gráficos de CPC, y este juego necesita los otros | Añade `PIXELS` y `ATTR`, o `PNG_DATA` |

## Ver también

- `games/default`: BTiles dibujados con texto (`Tree01`, `Rock01`), desde un PNG (`PNGTest`,
  `Stairs`), y animados (`AnimatedFire`, `AnimatedClock`)
- `games/tutorial`: todos sus BTiles salen de imágenes PNG; y la página
  [Crear los decorados](../../tutorial/es/TUT060-BTILES.md) del tutorial
- `games/minimal_jsp_cpc_mode0`, `games/minimal_jsp_cpc_mode1`: `CPC_PNG_DATA`
- [Dibujar el mapa con MAPGEN](15-MAPGEN.md): BTiles y pantallas a partir de dos imágenes, sin
  escribirlos a mano
- [Compartir celdas de BTiles](../../design/SHARED-BTILE-CELLS.md), el documento de diseño (en inglés)
