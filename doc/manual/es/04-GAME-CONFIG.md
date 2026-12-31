_[English version](../04-GAME-CONFIG.md)_

# La configuración del juego

[Manual](README.md) · anterior: [Los ficheros GDATA](03-GDATA-FILES.md) · siguiente: [BTiles](05-BTILES.md)

El bloque `GAME_CONFIG` tiene los parámetros de todo el juego: la máquina para la que es, la primera
pantalla, cómo se divide la pantalla, la fuente, la pantalla de carga. Cada juego tiene uno,
normalmente en `game_data/game_config/Game.gdata`.

- [En pocas palabras](#en-pocas-palabras)
- [Todas las directivas](#todas-las-directivas)
- [El nombre del juego: `NAME`](#el-nombre-del-juego-name)
- [La máquina: `PLATFORM`](#la-máquina-platform)
- [La librería de sprites: `GFX_BACKEND`](#la-librería-de-sprites-gfx_backend)
- [La primera pantalla: `SCREEN`](#la-primera-pantalla-screen)
- [Las zonas de la pantalla](#las-zonas-de-la-pantalla)
- [El color de las celdas vacías: `DEFAULT_BG_ATTR`](#el-color-de-las-celdas-vacías-default_bg_attr)
- [La fuente: `CUSTOM_CHARSET`](#la-fuente-custom_charset)
- [La pantalla de carga: `LOADING_SCREEN`](#la-pantalla-de-carga-loading_screen)
- [Enemigos más rápidos: `ENEMY_FRAME_ON_MOVE`](#enemigos-más-rápidos-enemy_frame_on_move)
- [Memoria para tu propio código: `CUSTOM_STATE_DATA`](#memoria-para-tu-propio-código-custom_state_data)
- [Otros parámetros para otra máquina: `PATCH_GAME_CONFIG`](#otros-parámetros-para-otra-máquina-patch_game_config)
- [Errores frecuentes](#errores-frecuentes)
- [Ver también](#ver-también)

## En pocas palabras

Este es un `GAME_CONFIG` completo, suficiente para un juego pequeño:

```
BEGIN_GAME_CONFIG
	NAME		MyGame
	PLATFORM	zx48
	GFX_BACKEND	JSP
	SCREEN		INITIAL=Screen01
	DEFAULT_BG_ATTR	INK_CYAN | PAPER_BLACK
	GAME_FUNCTION	TYPE=MENU NAME=my_menu_screen
	GAME_AREA	TOP=1 LEFT=1 BOTTOM=21 RIGHT=30
	LIVES_AREA	TOP=23 LEFT=1 BOTTOM=23 RIGHT=10
END_GAME_CONFIG
```

Es un juego para el ZX Spectrum 48K que empieza en la pantalla `Screen01`. Se juega en las filas 1 a
21 de la pantalla, las vidas se muestran en la última fila, y lo que no tiene nada dibujado encima es
cian sobre negro.
El menú es `my_menu_screen()`, una función C del juego ([Tu propio código](12-GAME-FUNCTIONS.md)).

Escribe siempre estas cuatro: `PLATFORM`, `SCREEN`, `DEFAULT_BG_ATTR` y `GAME_AREA`. Las demás son
opcionales, o solo las necesitan los juegos que las usan.

El orden de las líneas no importa. Si una directiva se escribe dos veces, cuenta la última, salvo en
las que añaden una cosa con cada línea: `GAME_FUNCTION`, `CRUMB_TYPE`, `SOUND`, `CPC_SOUND_MAP`,
`TRACKER_SONG`, `BINARY_DATA`, `SINGLE_USE_BLOB` y `CPC_COLOR_MAP`. Una segunda línea `TRACKER` se une
a la primera.

## Todas las directivas

Las directivas con "este" se explican más abajo. Las otras tienen su propio capítulo.

| Directiva | Para qué sirve | Capítulo |
|---|---|---|
| `NAME` | el nombre del juego | este |
| `PLATFORM` | la máquina: `zx48`, `zx128`, `cpc464` o `cpc6128` | este |
| `ZX_TARGET` | la forma antigua de escribir `PLATFORM` | este |
| `GFX_BACKEND` | la librería que dibuja los sprites: `SP1` o `JSP` | este |
| `SPRITE_ENGINE` | el nombre antiguo de `GFX_BACKEND` | este |
| `SCREEN` | la primera pantalla del juego | este |
| `GAME_AREA` | dónde se juega | este |
| `LIVES_AREA` | dónde se muestran las vidas | este |
| `INVENTORY_AREA` | dónde se muestran los objetos que tiene el héroe | este |
| `TITLE_AREA` | dónde se muestra el título de cada pantalla | este |
| `DEBUG_AREA` | dónde se muestran tus mensajes de prueba | este |
| `DEFAULT_BG_ATTR` | el color de lo que no tiene nada dibujado encima, y del texto | este |
| `CUSTOM_CHARSET` | una fuente propia | este |
| `LOADING_SCREEN` | la imagen que se muestra mientras carga el juego | este |
| `ENEMY_FRAME_ON_MOVE` | dibuja los enemigos menos veces | este |
| `CUSTOM_STATE_DATA` | bytes para tu propio código | este |
| `COLOR` | decorados con un solo color o con muchos | [Color](14-COLOUR.md) |
| `GAME_FUNCTION` | tus funciones: menú, intro, final... | [Tu propio código](12-GAME-FUNCTIONS.md) |
| `CRUMB_TYPE` | un tipo de cosa que se recoge | [Objetos y crumbs](10-ITEMS.md) |
| `SOUND` | el efecto de sonido de cada evento | [Sonido y música](13-SOUND.md) |
| `CPC_SOUND_MAP` | (solo CPC) lo mismo, para el CPC | [Sonido y música](13-SOUND.md) |
| `TRACKER` | la música, y sus parámetros | [Sonido y música](13-SOUND.md) |
| `TRACKER_SONG` | una canción | [Sonido y música](13-SOUND.md) |
| `TRACKER_FXTABLE` | los efectos de sonido del reproductor de música | [Sonido y música](13-SOUND.md) |
| `SCREEN_STORE` | cómo se guardan los decorados de las pantallas | [Memoria](16-MEMORY.md) |
| `SHARED_BTILE_CELLS` | guarda una sola vez los gráficos que usan varios datasets | [Memoria](16-MEMORY.md) |
| `BINARY_DATA` | pone un fichero tuyo en el programa | [Memoria](16-MEMORY.md) |
| `SINGLE_USE_BLOB` | un programa que se ejecuta una vez, cuando el juego ha cargado | [Memoria](16-MEMORY.md) |
| `BIN_TARGET` | los ficheros que se generan: cinta, disco... | [Compilar, ejecutar y depurar](18-BUILDING.md) |
| `CPC_MODE` | (solo CPC) el modo de vídeo | [El Amstrad CPC](17-CPC.md) |
| `CPC_PALETTE` | (solo CPC) los colores del juego | [El Amstrad CPC](17-CPC.md) |
| `CPC_COLOR_MAP` | (solo CPC) el color del CPC para cada color del ZX | [El Amstrad CPC](17-CPC.md) |
| `CPC_SCREEN_POSITION` | (solo CPC) dónde está el juego en la pantalla del CPC | [El Amstrad CPC](17-CPC.md) |
| `CPC_ROM_FONT` | (solo CPC) deja fuera la fuente de la máquina | [El Amstrad CPC](17-CPC.md) |
| `CPC_FAST_SPRITES` | (solo CPC) una forma más rápida de dibujar los sprites | [El Amstrad CPC](17-CPC.md) |
| `CPC_SPRITE_SECOND_PEN` | (solo CPC) un color más en los sprites | [El Amstrad CPC](17-CPC.md) |

Un build para el ZX ignora las directivas `CPC_`, así que pueden estar en la configuración de un juego
para las dos máquinas. Pero las lee, y un valor incorrecto también puede pararlo.

## El nombre del juego: `NAME`

```
	NAME	TestGame
```

Una palabra, de letras, dígitos y `_`, sin espacios. Está ahí para ti: el jugador no la ve, y los
ficheros que genera el build no la llevan. Puedes no ponerla.

## La máquina: `PLATFORM`

`PLATFORM` dice para qué máquina se compila el juego.

```
	PLATFORM	zx128
```

| Valor | Máquina | Bancos de memoria |
|---|---|---|
| `zx48` | ZX Spectrum 48K | no |
| `zx128` | ZX Spectrum 128K | sí: RAGE1 pone en ellos los datos del juego |
| `cpc464` | Amstrad CPC 464, 64K. El mismo juego funciona también en un CPC 6128 | no |
| `cpc6128` | Amstrad CPC 6128 | sí |

Un banco es un trozo de 16K de memoria que la máquina pone en su sitio solo cuando hace falta.
[Memoria](16-MEMORY.md) explica qué poner en ellos.

`make build` compila el juego para la máquina de la primera línea `PLATFORM` que hay en
`game_data/game_config/`. Para compilar el mismo juego para otra:

```
make build PLATFORM=cpc464
```

Para eso, el juego necesita un *overlay* para la otra máquina: un directorio con su nombre, con un
directorio `game_data` dentro (puede estar vacío) y, si hace falta, un `game_src`. Por ejemplo,
`games/minimal` es un juego `zx48`, y su `cpc464/game_data/` tiene lo que es distinto en el CPC 464.
Lo que hay en el overlay ocupa el lugar de los ficheros del juego que tienen el mismo nombre.
[El Amstrad CPC](17-CPC.md) muestra cómo hacer un juego para las dos máquinas.

Un juego para el CPC dibuja sus sprites con JSP ([más abajo](#la-librería-de-sprites-gfx_backend)),
y tiene los parámetros que empiezan por `CPC_`.

### La forma antigua: `ZX_TARGET`

`ZX_TARGET 48` es lo mismo que `PLATFORM zx48`, y `ZX_TARGET 128` lo mismo que `PLATFORM zx128`. Los
juegos más antiguos la tienen, y funciona como siempre. En un juego nuevo escribe `PLATFORM`; un juego
que también se compila para el CPC tiene que tener `PLATFORM`.

## La librería de sprites: `GFX_BACKEND`

La *librería de sprites* es la parte del programa que dibuja los gráficos: los sprites (lo que se
mueve) y los decorados que hay detrás. RAGE1 puede usar dos.

```
	GFX_BACKEND	JSP
```

| Valor | Máquinas | |
|---|---|---|
| `SP1` | solo ZX | la que tiene un juego de ZX si no dice nada |
| `JSP` | ZX y CPC | la que tiene un juego de CPC si no dice nada, y la única que hay ahí |

Da igual escribirlo en mayúsculas o en minúsculas. `SPRITE_ENGINE` es el nombre antiguo de la
directiva, y hace lo mismo.

**Cuál elegir.** Para un juego nuevo, `JSP`:

- Deja más memoria para tu juego. Este es el sitio que hay para el programa:

  | | `SP1` | `JSP` |
  |---|---|---|
  | `zx48` | 28.928 bytes | 34.560 bytes |
  | `zx128`, sin los bancos | 20.585 bytes | 26.300 bytes |

  JSP tiene más código propio, así que una parte de la diferencia se va en él.
- Es más rápida.
- El juego se puede compilar también para el CPC.

Elige `SP1` para seguir con un juego que ya la usa, o si tu propio código llama a las funciones de
SP1. Los ficheros `.gdata` del juego son los mismos con las dos, y el juego se ve igual.

Un juego de ZX que dice `GFX_BACKEND SP1` y se compila también para el CPC tiene que decir
`GFX_BACKEND JSP` en [el parche](#otros-parámetros-para-otra-máquina-patch_game_config) del CPC.

### Cuántos sprites

Con las dos librerías hay sitio para todos los sprites que crea el motor: el héroe, todas sus balas
(`MAX_BULLETS`) y los enemigos de la pantalla que tiene más. El build los cuenta. Con JSP pueden ser
255 como máximo.

Solo si tu propio código crea más sprites, con JSP, hay que saber esto:

- No hay sitio para ellos, y la función que crea un sprite no devuelve ninguno. Un build de depuración
  se para ahí con el error `PANIC_SPRITE_IS_NULL`. Un build normal no lo comprueba: puedes ver basura
  en la pantalla, o el juego puede colgarse.
- Un juego con JSP no tiene heap (la memoria que da `malloc()`). Si tu código llama a `malloc()`, el
  build se para con `undefined symbol: __malloc_heap`.

## La primera pantalla: `SCREEN`

```
	SCREEN	INITIAL=Screen02
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `INITIAL` | sí | el `NAME` de la pantalla donde empieza cada partida |

El sitio del héroe en ella está en la propia pantalla: ver [Pantallas](07-SCREENS.md).

Sin esta línea, o con `INITIAL` mal escrito, el build no se para: el juego empieza en la primera
pantalla que ha leído.

## Las zonas de la pantalla

La pantalla del ZX tiene 24 filas y 32 columnas de *celdas*, cuadrados de 8x8 píxeles. Las filas van
de 0 a 23, de arriba abajo, y las columnas de 0 a 31, de izquierda a derecha. Una *zona* es un
rectángulo de celdas donde el motor dibuja un tipo de cosas. Estas son las de `games/default`:

![Las cinco zonas de la pantalla, dibujadas sobre una pantalla del juego](../img/screen-areas.png)

```
	GAME_AREA	TOP=1 LEFT=1 BOTTOM=21 RIGHT=30
	LIVES_AREA	TOP=23 LEFT=1 BOTTOM=23 RIGHT=10
	TITLE_AREA	TOP=23 LEFT=11 BOTTOM=23 RIGHT=20
	INVENTORY_AREA	TOP=23 LEFT=21 BOTTOM=23 RIGHT=30
	DEBUG_AREA	TOP=0 LEFT=1 BOTTOM=0 RIGHT=15
```

Las cinco tienen los mismos argumentos, y todos son obligatorios:

| Argumento | Qué es |
|---|---|
| `TOP` | la primera fila |
| `LEFT` | la primera columna |
| `BOTTOM` | la última fila |
| `RIGHT` | la última columna |

La última fila y la última columna son parte de la zona: `TOP=23 BOTTOM=23` tiene una fila de alto, y
`LEFT=1 RIGHT=30` tiene 30 columnas de ancho. El tamaño puede ser cualquiera: no tiene que ser
múltiplo de nada.

### ¿Cuáles necesitas?

| Zona | ¿Obligatoria? | Qué hace el motor con ella |
|---|---|---|
| `GAME_AREA` | siempre | dibuja en ella las pantallas del mapa, y el héroe, los enemigos y las balas |
| `LIVES_AREA` | no | dibuja un BTile (un gráfico hecho de celdas, ver [BTiles](05-BTILES.md)) por cada vida, de izquierda a derecha. Sin la zona, las vidas no se muestran |
| `INVENTORY_AREA` | si alguna pantalla tiene un `ITEM` | dibuja los objetos que tiene el héroe, uno detrás de otro de izquierda a derecha |
| `TITLE_AREA` | si alguna pantalla tiene un `TITLE` | escribe el título de la pantalla, desde la esquina superior izquierda |
| `DEBUG_AREA` | si tu código llama a `debug_out()` | escribe tus mensajes |

### `GAME_AREA`

- **El héroe y sus balas no pueden salir de ella.** La parte de un BTile que se sale se corta. Solo
  un `BACKGROUND` no se corta: su rectángulo tiene que estar dentro de la zona.
- **Se borra cada vez que el héroe entra en una pantalla**, y se dibuja otra vez.
- **El tamaño del mapa depende de ella.** Si dibujas tus pantallas con letras (`SCREEN_DATA`), cada
  pantalla tiene que tener tantas líneas como filas tiene la zona, y dos letras en cada línea por cada
  columna. En el ejemplo, 21 líneas de 60 letras. Si cambias la zona más tarde, hay que cambiar todas
  las pantallas. [MAPGEN](15-MAPGEN.md) también necesita saber dónde está la zona.
- **Las posiciones de los ficheros `.gdata` no empiezan en ella.** `ROW=0 COL=0` es la esquina de toda
  la pantalla, no la de la zona: con `TOP=1 LEFT=1`, la primera celda de la zona es `ROW=1 COL=1`.

Lo que queda alrededor es tuyo. En la imagen, el marco azul lo dibuja una sola vez el código propio
del juego, y como está fuera de todas las zonas se queda ahí durante toda la partida.

### `LIVES_AREA`

Tiene que tener sitio para el BTile de las vidas (el de `LIVES` en el [héroe](08-HERO.md)) tantas
veces como vidas pueda haber. Si no caben, las que no caben no se dibujan, y la que cabe en parte se
corta. El héroe las tiene igualmente.

### `INVENTORY_AREA`

Hazla tan alta como el objeto más alto, y tan ancha como todos los objetos que el héroe pueda tener a
la vez. Lo que no cabe se corta. Ver [Objetos y crumbs](10-ITEMS.md).

### `TITLE_AREA`

Hazla tan larga como el título más largo. Cada carácter ocupa una celda. Se borra en cada pantalla
nueva, así que una pantalla sin `TITLE` la deja vacía.

### `DEBUG_AREA`

Es para ti, mientras haces el juego: `debug_out()` escribe un texto en ella, siempre en blanco sobre
negro. [Compilar, ejecutar y depurar](18-BUILDING.md) explica cómo se usa.

```c
#include "rage1/debug.h"

debug_out( "\nLIVES " );	// \n clears the area first
debug_out( i8toa( game_state.hero.health.num_lives ) );
```

Quita la zona del juego terminado: el código que escribe se va con ella. Las llamadas a `debug_out()`
también tienen que irse, o el build se para con un símbolo sin definir que empieza por
`__DEBUG_AREA_should_be_defined`.

### Qué cabe

Toda la zona tiene que estar en la pantalla:

| | Filas (`TOP`, `BOTTOM`) | Columnas (`LEFT`, `RIGHT`) |
|---|---|---|
| ZX | 0 a 23 | 0 a 31 |
| CPC, `CPC_MODE 1`, `1_IMASK` y `1_MONO` | 0 a 24 | 0 a 39 |
| CPC, `CPC_MODE 2` | 0 a 24 | 0 a 79 |
| CPC, `CPC_MODE 0` y `0_IMASK` | 0 a 24 | 0 a 19 |

En el CPC las filas y columnas cuentan desde la celda que da `CPC_SCREEN_POSITION`, así que con ella
hay menos: con `TOP=1 LEFT=4` en modo 1, filas 0 a 23 y columnas 0 a 35. Si no la usas, toda zona que
cabe en el ZX cabe en el CPC, salvo en modo 0, que solo tiene 20 columnas. Ver
[El Amstrad CPC](17-CPC.md).

Si una zona no cabe, el build se para. Pero **nadie comprueba que las zonas estén separadas**, ni que
`TOP` esté por encima de `BOTTOM`: dos zonas en las mismas celdas se borran la una a la otra durante
el juego.

## El color de las celdas vacías: `DEFAULT_BG_ATTR`

En el ZX cada celda tiene un *atributo*: el color de su dibujo (*tinta*), el color de su fondo
(*papel*), y si los dos tienen brillo. `DEFAULT_BG_ATTR` es el atributo de las celdas donde no hay
nada dibujado.

```
	DEFAULT_BG_ATTR	INK_CYAN | PAPER_BLACK
```

Es una lista de estas palabras, con `|` entre ellas:

| Palabra | Qué es |
|---|---|
| `INK_<COLOR>` o `FG_<COLOR>` | la tinta |
| `PAPER_<COLOR>` o `BG_<COLOR>` | el papel |
| `BRIGHT` | la versión brillante de los dos colores |
| `FLASH` | la tinta y el papel se intercambian todo el rato |
| `FG_BRIGHT_<COLOR>` | la tinta, y `BRIGHT` |
| `BG_BRIGHT_<COLOR>` | el papel, y `BRIGHT` |

`<COLOR>` es `BLACK`, `BLUE`, `RED`, `MAGENTA`, `GREEN`, `CYAN`, `YELLOW` o `WHITE`. Las palabras que
empiezan por `FG_` y `BG_` son otros nombres para lo mismo, y puedes mezclarlas con las otras:
`FG_WHITE | BG_BLACK | BRIGHT` es `INK_WHITE | PAPER_BLACK | BRIGHT`.

Este atributo se usa para:

- las celdas vacías de la zona de juego, y el sitio de un BTile que quita una regla o el héroe;
- las zonas de las vidas, el inventario y el título cuando se borran, y el texto del título;
- el héroe y las balas, cuando están sobre una celda vacía y no tienen un `COLOR` propio;
- todo lo que tu propio código dibuje con `DEFAULT_BG_ATTR`, que es también el nombre del valor en C.
  Los menús suelen usarlo.

Un BTile tiene sus propios colores. [Color](14-COLOUR.md) explica todo esto por completo. En el CPC,
donde no hay atributos, los dos colores son los del texto y, en los modos de dos colores, los de toda
la pantalla: ver [El Amstrad CPC](17-CPC.md).

## La fuente: `CUSTOM_CHARSET`

Un juego escribe con la fuente de la máquina. `CUSTOM_CHARSET` pone otra en su lugar, entera o en
parte.

```
	CUSTOM_CHARSET	FILE=game_data/png/cinema.ch8 RANGE=32-90
```

![El título "ExitScreen": las mayúsculas son de la fuente del juego, y las minúsculas, de la fuente de la máquina](../img/04-charset.png)

Este es el título de una pantalla de `games/default`, que tiene esa línea. Las mayúsculas están en su
propia fuente. Las minúsculas están fuera del `RANGE`, así que son las de la máquina.

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `FILE` | sí | el fichero de la fuente, desde el directorio del juego |
| `RANGE` | no | el primer y el último carácter que se sustituyen, por sus códigos, con un guion entre ellos: `32-90`. Sin él, `32-127`, todos |

**El fichero** es un `.ch8`, un formato común que escriben muchos editores de fuentes para el
Spectrum. Tiene 8 bytes por cada carácter, uno por cada línea de píxeles, y empieza en el carácter 32
(el espacio). Para los caracteres 32 a 127 mide 768 bytes.

**El rango** ahorra memoria: en el juego solo entran sus caracteres. Cada uno ocupa 8 bytes, o en el
CPC 16 en `CPC_MODE 1` y 32 en `CPC_MODE 0`. Estos son los habituales:

| `RANGE` | Qué tiene | Bytes (a 8 cada uno) |
|---|---|---|
| `48-57` | los dígitos | 80 |
| `65-90` | las letras mayúsculas | 208 |
| `32-90` | el espacio, los signos, los dígitos y las mayúsculas | 472 |
| `32-127` | todos | 768 |

El primer número tiene que ser 32 o más, y el último 255 o menos. Para los caracteres por encima de
127, que puedes usar para dibujos pequeños en tus textos, el fichero tiene que ser más largo: 8 bytes
por cada carácter desde el 32 hasta el último.

## La pantalla de carga: `LOADING_SCREEN`

Una imagen que está en la pantalla mientras carga el resto del juego.

```
	LOADING_SCREEN	PNG=game_data/png/loading_screen.png WAIT_ANY_KEY=1
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `PNG` | este o `SCR` | la imagen, en formato PNG |
| `SCR` | este o `PNG` | (solo ZX) la imagen, un fichero `.scr` |
| `WAIT_ANY_KEY` | no | `1`: cuando el juego ha cargado, la imagen se queda hasta que el jugador pulsa una tecla. `0`, o sin él: el juego empieza enseguida |
| `CPC_MODE` | no | (solo CPC) el modo de vídeo de la imagen: `0`, `1` o `2`. Sin él, `1` |

Da `PNG` o `SCR`, no los dos. La ruta empieza en el directorio del juego: `game_data/...`

### En el ZX

- **`PNG`**: una imagen de exactamente 256x192 píxeles. Cada color se convierte en el más cercano del
  ZX. Como la pantalla solo puede tener dos colores en cada celda de 8x8 píxeles, si una celda de la
  imagen tiene más, se usan los dos con más píxeles y el build avisa: `Warning: color #FFFF00 ...
  detected but ignored`.
- **`SCR`**: una copia de la memoria de la pantalla, de exactamente 6912 bytes. La escriben los
  programas de dibujo para el Spectrum. Se usa tal como está.

### En el CPC

![Una pantalla de carga del CPC en modo 1](../img/cpc-loading-mode1.png)

La imagen tiene que ser un `PNG`, del tamaño de la pantalla en su modo:

| `CPC_MODE` | Tamaño en píxeles | Colores, como máximo |
|---|---|---|
| `0` | 160x200 | 16 |
| `1` | 320x200 | 4 |
| `2` | 640x200 | 2 |

- Este `CPC_MODE` es solo para la imagen. El juego tiene el suyo, en la directiva
  [del mismo nombre](17-CPC.md).
- Cada color se lee como el más cercano de los 27 del CPC. Con otro tamaño, o con más colores, el
  build se para.
- El color que ocupa más píxeles es también el del borde.
- Un `SCR` es una imagen de ZX. El build avisa y la deja fuera, y `WAIT_ANY_KEY` con ella, así que un
  juego para las dos máquinas tiene otra línea `LOADING_SCREEN` en el overlay del CPC.
- Con `WAIT_ANY_KEY=1` un botón del joystick también es una tecla. El juego empieza cuando se suelta.
- En el CPC 464, un juego con un `SINGLE_USE_BLOB` no puede tener pantalla de carga. En el CPC 6128 sí
  puede.

## Enemigos más rápidos: `ENEMY_FRAME_ON_MOVE`

Con `1`, un enemigo que se mueve muestra el nuevo frame de su animación en su siguiente movimiento, y
no antes. Los enemigos se dibujan menos veces, así que el juego es más rápido. Es para todas las
máquinas.

```
	ENEMY_FRAME_ON_MOVE	1
```

El valor es `1` o `0`. `0` es lo mismo que no tener la línea.

Una animación es una serie de dibujos, los *frames*, que se muestran uno detrás de otro. Un
[enemigo](09-ENEMIES.md) tiene dos esperas, que no dependen la una de la otra: `ANIMATION_DELAY`, para
cuándo cambia su frame, y `SPEED_DELAY`, para cuándo se mueve. Los dos cuentan vueltas del *bucle del
juego*, el trabajo que el motor repite todo el rato.

Con `0`, cada uno de los dos hace que el enemigo se dibuje otra vez. Si llegan en vueltas distintas, el
enemigo se dibuja dos veces: con el frame nuevo en el sitio viejo, y después en el sitio nuevo. Con
`1`, el frame nuevo espera, y se dibuja con el siguiente movimiento. Por ejemplo, con `SPEED_DELAY=3`:

| Bucle del juego | Con `0` | Con `1` |
|---|---|---|
| 1: el frame cambia | se dibuja | no se dibuja, el frame nuevo espera |
| 2: no cambia nada | no se dibuja | no se dibuja |
| 3: el enemigo se mueve | se dibuja | se dibuja, en el sitio nuevo con el frame nuevo |

**Cuándo usarlo.** Cuando el juego va lento en las pantallas con varios enemigos, y los enemigos están
animados y no se mueven en todas las vueltas. Antes de activarlo, ten en cuenta que:

- Un frame se ve hasta `SPEED_DELAY` - 1 vueltas tarde. Los frames cambian en el mismo momento que con
  `0`: solo espera el dibujo.
- **Ningún enemigo debería tener un `SPEED_DELAY` más largo que su `ANIMATION_DELAY`.** Con un
  `SPEED_DELAY` más largo, pueden cambiar varios frames entre dos movimientos, y solo se ve el último.
- Un enemigo con `SPEED_DELAY=1` se mueve en todas las vueltas, así que no gana nada.
- Si un enemigo se da la vuelta y cambia de secuencia (`CHANGE_SEQUENCE_HORIZ`, `CHANGE_SEQUENCE_VERT`)
  en el movimiento que mostraría un frame que espera, ese frame no se ve nunca: en su lugar empieza la
  secuencia nueva.
- A los enemigos que están quietos (`DX=0 DY=0`) no les afecta: cada frame nuevo se dibuja enseguida.

## Memoria para tu propio código: `CUSTOM_STATE_DATA`

Reserva algunos bytes para las funciones C que escribes, en un sitio que todas pueden ver. Es la forma
de pasar datos entre el código del programa principal y el código de un *codeset*, un grupo de
funciones que está en un banco de memoria.

```
	CUSTOM_STATE_DATA	SIZE=8
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `SIZE` | sí | cuántos bytes |

En tu código son un array, `game_state.custom_data[]`, y el tamaño es `CUSTOM_STATE_DATA_SIZE`. Valen
0 cuando arranca el programa. El motor nunca los toca, así que conservan sus valores de una partida a
la siguiente.

```c
game_state.custom_data[ 0 ]++;		// one more game played
```

[Tu propio código](12-GAME-FUNCTIONS.md) explica cómo se usan, también desde un codeset.

## Otros parámetros para otra máquina: `PATCH_GAME_CONFIG`

Un bloque `PATCH_GAME_CONFIG` ... `END_GAME_CONFIG` cambia algunos parámetros del `GAME_CONFIG` que ya
se ha leído, y deja los demás: así da el overlay de una máquina los suyos.
[Los ficheros GDATA](03-GDATA-FILES.md) lo explica.

## Errores frecuentes

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `Syntax error: ... 'NAME My Game' not recognized (GAME_CONFIG section)` | el nombre tiene un espacio, o una directiva está mal escrita o en minúsculas | una sola palabra, y las directivas en mayúsculas |
| `GAME_CONFIG: ... a GAME_CONFIG is already defined, there can be only one` | dos bloques `BEGIN_GAME_CONFIG` | júntalos, o convierte el segundo en un `PATCH_GAME_CONFIG` |
| `game '...' does not declare a PLATFORM (or legacy ZX_TARGET) directive in its game_config/*.gdata` | no hay una línea `PLATFORM` en `game_data/game_config/` | añádela |
| `PLATFORM must be one of: zx48, zx128, cpc464, cpc6128` | el valor es otro | escribe uno de esos |
| `PLATFORM can't be in a PATCH_GAME_CONFIG` | la máquina no se puede cambiar en un parche | quita la línea del parche, y compila con `make build PLATFORM=<platform>` |
| `game '...' does not declare an overlay for platform 'cpc464'` | `make build PLATFORM=cpc464`, y el juego no tiene `cpc464/game_data/` | crea el directorio. Puede estar vacío, pero un `cpc464/game_src/` por sí solo no basta |
| `the CPC sprite engine is JSP, not SP1` | un build para CPC de un juego con `GFX_BACKEND SP1` | `GFX_BACKEND JSP` en el `PATCH_GAME_CONFIG` del overlay del CPC |
| `SPRITE_ENGINE JSP: the game needs 260 sprites ...` | más de 255 sprites, entre los enemigos de una pantalla, el héroe y las balas | menos enemigos en esa pantalla, o un `MAX_BULLETS` más pequeño |
| `Game Config: SCREEN: undefined INITIAL screen 'Nowhere'` | ninguna pantalla tiene ese `NAME` | escríbelo como en su `BEGIN_SCREEN`, con las mismas mayúsculas |
| el juego empieza en otra pantalla, sin ningún error | no hay línea `SCREEN`, o hay algo como `INITAL=`: un argumento que no existe no es un error | revisa cómo está escrito el argumento |
| `BOTTOM=24 does not fit on the ZX screen, BOTTOM must be 0..23` | las filas y las columnas empiezan en 0 | la última fila es la 23, y la última columna la 31 |
| `BOTTOM=(not given) does not fit ...` | falta un argumento en la zona, o está mal escrito | escribe los cuatro |
| `Screen '...': there must be exactly 21 SCREEN_DATA lines` | la pantalla y `GAME_AREA` no tienen el mismo tamaño | cambia una de las dos. Ver [Pantallas](07-SCREENS.md) |
| `using INVENTORY feature, but no INVENTORY_AREA defined` | una pantalla tiene un `ITEM` | añade la zona |
| `using SCREEN_TITLES feature, but no TITLE_AREA defined` | una pantalla tiene un `TITLE` | añade la zona |
| errores del compilador de C que nombran `DEFAULT_BG_ATTR` | falta la línea, o un color no existe (`FG_ORANGE`): las palabras no se comprueban antes | escríbela con las palabras de la tabla |
| `CUSTOM_CHARSET: ... invalid RANGE '20-90', it must be MIN-MAX with 32 <= MIN <= MAX <= 255` | el rango empieza antes del 32, o está al revés | corrígelo |
| `CUSTOM_CHARSET: error reading 1352 bytes from ...` | el rango va más allá del final del fichero | un rango más corto, o un fichero más largo |
| `LOADING_SCREEN: ... exactly one of PNG or SCR options (but not both) must be specified` | están los dos, o ninguno | deja uno |
| `PNG image must be exactly 256x192 pixels` | la pantalla de carga tiene otro tamaño | cambia el tamaño de la imagen |
| `LOADING_SCREEN must be exactly 6912 bytes long` | el fichero `SCR` no es una pantalla de ZX entera | guárdalo otra vez, o usa un `PNG` |
| `a CPC loading screen must be 320x200 pixels (mode 1)` | el tamaño no es el de su `CPC_MODE` | cambia la imagen, o indica `CPC_MODE=` |
| `ENEMY_FRAME_ON_MOVE must be 0 or 1` | el valor es otro | `1` o `0` |
| `CUSTOM_STATE_DATA: ... missing SIZE argument` | falta `SIZE=` | añádelo |

## Ver también

- `games/minimal`: una configuración pequeña. `games/default`: casi todas las directivas de este
  capítulo.
- `games/tutorial`: `GFX_BACKEND JSP`, zonas, títulos y `CUSTOM_STATE_DATA`.
- `games/loadscreen_cpc`, `games/loadscreen_mode0_cpc`, `games/loadscreen_mode2_cpc` y
  `games/loadscreen_wait_cpc`: pantallas de carga en el CPC.
- [Color](14-COLOUR.md), [Memoria](16-MEMORY.md) y [El Amstrad CPC](17-CPC.md).
- [Todas las directivas](19-REFERENCE.md), en tablas.
- [MEMORY-MAP.md](../../design/MEMORY-MAP.md) (en inglés): qué hay en cada parte de la memoria, con SP1
  y con JSP.
