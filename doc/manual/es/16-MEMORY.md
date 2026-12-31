_[English version](../16-MEMORY.md)_

# Memoria

[Manual](README.md) · anterior: [Dibujar el mapa con MAPGEN](15-MAPGEN.md) · siguiente: [El Amstrad CPC](17-CPC.md)

Un juego tiene que caber en la memoria de la máquina, y con suficientes pantallas no cabrá. Este
capítulo dice qué hacer entonces, dónde va cada parte de tu juego, y qué directivas la mueven o la
hacen más pequeña. Si tu juego compila y le queda sitio, todavía no necesitas nada de esto.

## En pocas palabras

- `make mem`, después de un build que ha ido bien, dice qué ocupa la memoria y cuánta queda libre.
- En las máquinas con 128K, las pantallas van en **datasets**: escribe `DATASET <n>` en cada
  pantalla, y pon juntas las que usan los mismos gráficos.
- Si los gráficos no caben, prueba `SCREEN_STORE CELLMAP`. Es una sola línea.
- Si el código no cabe, lleva tus propias funciones a un **codeset**.

Secciones: [Mi juego no cabe](#mi-juego-no-cabe) ·
[Qué hay en la memoria](#qué-hay-en-la-memoria) · [Leer `make mem`](#leer-make-mem) ·
[Datasets](#datasets) · [Codesets](#codesets) · [BINARY_DATA](#binary_data-ficheros-dentro-del-juego) ·
[SCREEN_STORE](#screen_store-cómo-se-guardan-las-pantallas) ·
[SHARED_BTILE_CELLS](#shared_btile_cells-celdas-que-usan-varios-datasets) ·
[SINGLE_USE_BLOB](#single_use_blob-código-que-se-ejecuta-una-vez) ·
[Cambiar el reparto de la memoria](#cambiar-el-reparto-de-la-memoria) ·
[Hacer un juego más pequeño](#hacer-un-juego-más-pequeño)

## Mi juego no cabe

El build se para con un error, y casi todos los mensajes dicen cuántos bytes sobran. Busca aquí el
tuyo. `N`, `X`, `Y` y `$....` representan los números.

**Un dataset es demasiado grande**

| Mensaje | Qué hacer |
|---|---|
| `dataset_N.bin size (X bytes) is greater than Y bytes: N bytes too many: move screens to another dataset or try SCREEN_STORE CELLMAP` | Ese dataset es demasiado grande para el buffer donde se descomprime. Dale a algunas de sus pantallas otro número en `DATASET`. Si no basta, prueba [`SCREEN_STORE CELLMAP`](#screen_store-cómo-se-guardan-las-pantallas) |
| `dataset_N.bin (Xb) > DATASET_MAXSIZE (Yb): N bytes too many: ...` | Lo mismo, en el CPC 6128 |
| `... (the cell maps take N of the buffer): move screens to another dataset or try SCREEN_STORE BTILE` | Lo mismo, en un juego con `CELLMAP`. Ahí mover pantallas cuesta muy poco. Mira también la pantalla con más celdas distintas: es la que decide esos `N` bytes |
| `... (the shared BTile cells take N of the buffer: their SIZE can be lower)` | Lo mismo. Baja el `SIZE` de [`SHARED_BTILE_CELLS`](#shared_btile_cells-celdas-que-usan-varios-datasets), o mueve pantallas |
| `the shared BTile cells (N bytes) go through the dataset buffer, which has N bytes: lower the SIZE of SHARED_BTILE_CELLS` | Baja ese `SIZE` |

**Los bancos de memoria están llenos**

| Mensaje | Qué hacer |
|---|---|
| `There is no dataset layout possible with the available memory banks: the datasets have N bytes packed, N more than what is free (N)` | Todos los datasets juntos son demasiado grandes. Pon juntas las pantallas que comparten gráficos, prueba `SCREEN_STORE CELLMAP`, o `SHARED_BTILE_CELLS` |
| `...: the largest dataset has N bytes packed, N more than the largest free space (N)` | Divide ese dataset en dos |
| `...: the datasets have N bytes packed and there are N free, but no order of them fits in the pieces: make the datasets smaller` | Hay sitio, pero en trozos demasiado pequeños. Divide los datasets más grandes |
| `...: there are no datasets, as no screen has a DATASET` | Escribe `DATASET <n>` en las pantallas |
| `the cell maps (N bytes of cells and N of their table) do not fit in what is left of the banks (N bytes): N bytes too many` | Repite más celdas en tus gráficos, o prueba `SCREEN_STORE BTILE` |
| `codeset_N.bin size is greater than 16384 bytes`, `codeset_N.bin > 16384b`, o `codeset codeset_N.bin is too big (N)` | Un [codeset](#codesets) es un banco como máximo. Saca algo de él, o usa otro codeset (CPC 6128) |
| `banked_code.bin size is greater than 16384 bytes` | El banco del código de RAGE1 está lleno, y lo que tú pones ahí es la música. Ver las canciones comprimidas en [Sonido y música](13-SOUND.md) |

**El programa es demasiado grande**

| Mensaje | Qué hacer |
|---|---|
| `the main binary ends at $...., N bytes into SP1 data at $....: reduce the program size` (también `into JSP data`, `into the stack` o `into the IM 2 vector table`) | ZX: el programa es demasiado largo. En el ZX 48 las pantallas son parte de él. Ver [Hacer un juego más pequeño](#hacer-un-juego-más-pequeño) |
| `... or lower the SIZE of SHARED_BTILE_CELLS`, o `N bytes into the shared BTile cells` | ZX 128: el bloque de celdas compartidas le quita memoria al programa. Baja su `SIZE` |
| `... or try SCREEN_STORE CELLMAP` | ZX 48: la otra forma de guardar las pantallas puede ocupar menos. Mídelo |
| `... or try SCREEN_STORE BTILE` | Tu juego usa `CELLMAP`, y su propio código ocupa algo de memoria del programa. Prueba sin él |
| `these symbols must be below $C000, and the highest starts N bytes over it: reduce the program size` | ZX 128: la parte del programa que tiene que estar siempre a la vista es demasiado larga. Lleva funciones y `BINARY_DATA` a un codeset, y saca de `home` los BTiles que no hace falta que estén ahí |
| `the loaded image ends at $...., past load_limit $A6FC: N bytes too many` | CPC 464: el código y los datos son demasiado largos para cargarlos. Las pantallas son parte de ellos |
| `the program ends at $...., inside JSP's tables, which start at $....: N bytes too many` | CPC 464: el código, los datos y las variables son demasiado largos. En `CPC_MODE 2` esas tablas son el doble de grandes |
| `the program ends at $....., past 0xFFFF, N bytes over` | CPC 6128: lo mismo. Lleva funciones a un codeset |
| `..., the boot stage and the packed program, ends at $...., past crt_org_code $8000` | CPC 6128: el programa comprimido no cabe mientras se carga. Los remedios son los mismos |

**Otros límites**

| Mensaje | Qué hacer |
|---|---|
| `Screen '...': the grid of its cell map has N different cells, and the most is 256` | `CELLMAP` en una máquina con bancos. Repite más celdas en esa pantalla, o usa `SCREEN_STORE BTILE` |
| `the ASM loader does not fit below the main binary` | ZX: demasiados [SUBs](#single_use_blob-código-que-se-ejecuta-una-vez). En el ZX 48 el máximo es 9 |

Si cambias un `rage1-config.yml`, sus mensajes están en
[Cambiar el reparto de la memoria](#cambiar-el-reparto-de-la-memoria).

## Qué hay en la memoria

La memoria es una fila de bytes, cada uno con un número, su **dirección**. El procesador de estas
máquinas, el Z80, solo puede nombrar 65.536 direcciones (64K), de `0x0000` a `0xFFFF`. Aquí las
direcciones se escriben en hexadecimal, con `0x` o `$` delante.

Una máquina de 128K tiene el doble de memoria, pero el procesador sigue viendo 64K. Por eso la
memoria se corta en trozos de 16K, los **bancos**, y una parte de los 64K funciona como una
**ventana**: el programa elige qué banco se ve por ella. Piensa en una mesa con cajones, y solo uno
abierto cada vez. Lo que hay en los demás no se pierde, pero no puedes leerlo hasta que los abres.

Esto tiene dos consecuencias para ti:

- Lo que se necesita todo el tiempo tiene que estar en la memoria que siempre está a la vista. RAGE1
  llama a ese lugar **home**.
- Lo que se necesita de vez en cuando puede esperar en un banco: las pantallas (**datasets**) y el
  código que se llama pocas veces (**codesets**). RAGE1 abre y cierra los cajones por ti.

| `PLATFORM` | Memoria | Dónde están las pantallas |
|---|---|---|
| `zx48` | 48K, sin bancos | en el programa |
| `zx128` | 128K, con bancos | comprimidas en los bancos, con un dataset descomprimido cada vez |
| `cpc464` | 64K, sin bancos | en el programa |
| `cpc6128` | 128K, con bancos | comprimidas en los bancos, con un dataset descomprimido cada vez |

Los mapas de abajo tienen los tamaños que hay si no cambias nada. Los exactos están en
[MEMORY-MAP.md](../../design/MEMORY-MAP.md) y [CPC-MEMORY-MAP.md](../../design/CPC-MEMORY-MAP.md)
(en inglés).

### ZX 48

```
0x0000  +--------------------------------------+
        | ROM of the machine                   |
0x4000  +--------------------------------------+
        | the picture                          |   6,912 bytes
0x5B00  +--------------------------------------+
        | used while the game loads            |
0x5F00  +--------------------------------------+
        | YOUR GAME: code, graphics, screens,  |  28,928 bytes with SP1
        | music, rules, variables              |  34,560 bytes with JSP
        +--------------------------------------+
        | interrupts and stack                 |
        +--------------------------------------+
        | tables of the sprite library         |  11,795 bytes SP1, 6,080 JSP
0xFFFF  +--------------------------------------+
```

SP1 y JSP son las dos librerías de sprites. Se elige una con `GFX_BACKEND`, en
[La configuración del juego](04-GAME-CONFIG.md). La **pila** (*stack*) es una zona pequeña donde el
procesador apunta a dónde tiene que volver después de cada función.

### ZX 128

```
0x0000  +--------------------------------------+
        | ROM of the machine                   |
0x4000  +--------------------------------------+
        | the picture                          |   6,912 bytes
0x5B00  +--------------------------------------+
        | dataset buffer: the dataset that is  |   9,472 bytes; with SP1, less what
        | in use, unpacked                     |   the sprites take
0x8000  +--------------------------------------+
        | interrupts and stack                 |     388 bytes
0x8184  +--------------------------------------+
        | THE PROGRAM: code, home graphics,    |  20,585 bytes with SP1
        | rules of the game, variables         |  26,300 bytes with JSP
0xC000  |- - - - - - the window starts - - - - |        banks seen here:
        | the end of the program, and the      |  <---  1, 3, 7: datasets
        | tables of the sprite library         |        6: codeset 0, then datasets
0xFFFF  +--------------------------------------+        4: RAGE1's code and music,
                                                            then datasets
```

La ventana está sobre los últimos 16K. Mientras hay otro banco en ella, el final del programa queda
oculto. Por eso el build pide que algunos símbolos estén "below `$C000`" (por debajo de `$C000`).

### CPC 464

```
0x0040  +--------------------------------------+
        | stack                                |     192 bytes
0x0100  +--------------------------------------+
        | YOUR GAME: code, graphics, screens,  |  up to 42,492 bytes loaded
        | music, rules, variables              |  (40,806 in CPC_MODE 2)
0xB0B3  +--------------------------------------+  this address depends on CPC_MODE
        | tables of the sprite library         |   3,917 bytes in modes 1 and 1_MONO
0xC000  +--------------------------------------+
        | the picture                          |  16,384 bytes
0xFFFF  +--------------------------------------+
```

El código y los datos solo se pueden cargar por debajo de `0xA6FC`, el `load_limit` de los mensajes.
Desde ahí hasta las tablas solo hay sitio para variables.

### CPC 6128

```
0x0040  +--------------------------------------+
        | stack                                |     192 bytes
0x0100  +--------------------------------------+
        | dataset buffer                       |  12,211 bytes in modes 1 and 1_MONO
0x30B3  +--------------------------------------+  this address depends on CPC_MODE
        | tables of the sprite library         |   3,917 bytes in modes 1 and 1_MONO
0x4000  +--------------------------------------+        banks seen here:
        | the picture, and also the window     |  <---  5, 6, 7: datasets and codesets
        | of the banks                         |        4: RAGE1's code and music,
        |                                      |           then datasets
0x8000  +--------------------------------------+
        | THE PROGRAM: code, home graphics,    |  32,768 bytes
        | rules of the game, variables         |
0xFFFF  +--------------------------------------+
```

La ventana le oculta al programa la memoria de la imagen, pero no al monitor: no ves nada raro, pero
el código de un codeset no puede escribir en la pantalla.

El buffer de datasets cambia con `CPC_MODE`, porque las tablas también cambian: 11.955 bytes en
`1_IMASK`, 14.285 en `0`, 14.029 en `0_IMASK` y 8.038 en `2`.

## Leer `make mem`

Ejecútalo después de un build que ha terminado bien, en el mismo directorio:

```
make build target_game=games/default
make mem
```

Habla del último build. Esto es `games/default` para el ZX 128:

```
BANKS 5,2,0 [Screen + RAGE1 Heap + Lowmem]

  SECTION       START  END     SIZE
  screen        $4000  $5aff   6912
  databuf       $5b00  $7903   7684
  heap          $7904  $7fff   1788
  intstk        $8000  $8183    388
  startup       $8184  $8489    774
  data          $848a  $8dd7   2381
  bss           $8dd7  $9166    911
  code          $9166  $c90c  14246
  sp1data       $d1ed  $ffff  11795

  TOTAL                       46881
  FREE                         2271

BANK 1 [codeset/dataset]

  DATASET              SIZE   CSIZE
  dataset_0            1565     986
  dataset_1             676     443
  dataset_2            1354     811

  Max. allowed dataset size: 7684

  TOTAL                        2240
  FREE                        14144
```

(Sigue con el banco 4, el código de RAGE1, y el banco 6, el codeset.)

| Fila | Qué es |
|---|---|
| `databuf` | el buffer donde se descomprime un dataset |
| `heap` | memoria para los sprites de SP1. JSP no la tiene |
| `intstk` | las interrupciones y la pila |
| `startup`, `code` | el código: el de RAGE1, el de las librerías y el tuyo |
| `data` | lo que tiene un valor desde el principio: gráficos de home, tablas, reglas, textos |
| `bss` | las variables, que empiezan a cero |
| `sp1data`, `jspdata` | las tablas de la librería de sprites |
| `cellmap` | solo con `SCREEN_STORE CELLMAP`: las celdas de la pantalla actual |
| `sharedcells` | solo con `SHARED_BTILE_CELLS`: el bloque compartido |

Cómo leerlo:

1. **El `FREE` del primer bloque** es lo que todavía puede crecer el programa: aquí, 2.271 bytes. En
   el ZX 48 es el único `FREE` que hay.
2. **El `SIZE` de un dataset** es lo que ocupa descomprimido. No puede ser mayor que `Max. allowed
   dataset size`. Aquí el más grande tiene 1.565 bytes de 7.684, así que le caben muchas más
   pantallas.
3. **`CSIZE`** es lo que ocupa el dataset comprimido, en el banco. El `FREE` de cada banco dice
   cuánto más cabe. En el ZX 128 un banco vacío no sale en el informe: cuenta 16.384 bytes para él.

En el CPC 464, `PROGRAM (loaded image)` es lo que se carga y `FREE` lo que queda. En el CPC 6128 hay
un bloque para el programa, uno para la memoria baja, con una línea `Largest dataset: N bytes; max.
allowed: N bytes`, y uno para cada banco, también los vacíos. Ahí el `SIZE` de un dataset es el
comprimido, y el otro está a su derecha.

Otros dos comandos ayudan a encontrar lo que es grande:

| Comando | Qué da |
|---|---|
| `./tools/dsinfo.sh` | después de un build para el ZX 128, qué ocupa la memoria dentro de cada dataset |
| `make mem_obj` | el tamaño de cada fichero compilado |

## Datasets

Un **dataset** es un grupo de pantallas, con todo lo que necesitan: sus BTiles, los sprites de sus
enemigos, y sus reglas. Los datasets se guardan comprimidos en los bancos. Cuando el héroe entra en
una pantalla, RAGE1 descomprime su dataset en el buffer, si no está ya ahí.

Los grupos los haces tú. `DATASET` es una línea del `SCREEN`, con un número desde 0:

```
BEGIN_SCREEN
	NAME	Cave01
	DATASET	0
	...
END_SCREEN
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `DATASET <n>` en un `SCREEN` | sí en el `zx128` y el `cpc6128` | el número del dataset. El valor por defecto, `home`, solo vale para las máquinas sin bancos |

En el `zx48` y el `cpc464` no hay datasets: todas las pantallas están en el programa, y los números
se ignoran. Así que puedes escribirlos siempre, y compilar el mismo juego para todas las máquinas.
Para dar los números solo en una plataforma, usa un parche, por ejemplo en
`zx128/game_data/patches/map/datasets.gdata`, como hace `games/tutorial`:

```
PATCH_SCREEN NAME=Bedroom
	DATASET	0
END_SCREEN
```

Si dibujas tu mapa con MAPGEN, el número puede estar en su fichero de pantallas: ver
[Dibujar el mapa con MAPGEN](15-MAPGEN.md).

### Qué hay en home

Algunas cosas se necesitan en cualquier pantalla, así que están en el programa y no en un dataset:
los sprites del héroe y de las balas, los BTiles de los objetos, de los crumbs y de las vidas, y las
reglas de los eventos del juego. Para eso no tienes que hacer nada.

Sí tienes que decirlo para un BTile que dibuja **tu propio código**, como el borde de un menú, porque
el build no puede verlo. Escribe `DATASET home` en el BTile:

```
BEGIN_BTILE
	NAME	BorderCorner
	DATASET	home
	...
END_BTILE
```

| `DATASET` en un `BTILE` | Qué hace |
|---|---|
| sin línea (lo normal) | el BTile va en los datasets de las pantallas que lo usan |
| `DATASET home` | va también en home, así que se puede dibujar en cualquier momento. `home` en minúsculas |
| `DATASET <n>` | va también en el dataset `n`: para una función que solo lo dibuja en pantallas de `n` |

Mira `Borders.gdata` en `games/default/game_data/btiles`. Cada BTile que está en home le quita
memoria al programa, que es lo primero que se acaba: pon ahí solo los que lo necesitan.

### Cómo repartir las pantallas

Un dataset tiene dos tamaños, y cada uno tiene su límite:

| Límite | ZX 128 | CPC 6128 |
|---|---|---|
| cada dataset, **descomprimido**, tiene que caber en el buffer | 9.472 bytes con JSP; menos con SP1 (`databuf` en `make mem`) | de 8.038 a 14.285 bytes, según `CPC_MODE` |
| todos ellos, **comprimidos**, tienen que caber en los bancos | los bancos 1, 3, 7 y lo que queda libre en el 6 y el 4: unos 69.000 bytes como máximo | los bancos 5, 6 y 7, menos los codesets, y lo que queda libre en el 4: unos 60.000 bytes como máximo, sin música |

Un BTile se guarda una sola vez en un dataset, aunque lo usen 10 de sus pantallas. Pero si lo usan
dos datasets, se guarda en los dos. De aquí salen todos los consejos:

- **Pon juntas las pantallas que usan los mismos BTiles.** Es lo que más cuenta.
- **Repite BTiles.** Una pantalla nueva hecha con las piezas de las otras ocupa muy poco.
- **Si el juego tiene fases, dale a cada una su propio conjunto de gráficos**, y dibuja sus pantallas
  solo con él. Una fase, un dataset (o dos).
- **No los hagas tan grandes como el buffer.** Deja sitio para el próximo enemigo o la próxima regla.
  Muchos datasets medianos caben en los bancos mejor que unos pocos grandes.
- **Tampoco hagas uno para cada pantalla.** Lo que comparten se guarda entonces muchas veces, y cada
  puerta descomprime otro dataset. Ir a una pantalla del mismo dataset no descomprime nada.

Los números no tienen que seguir el orden del mapa. Lo que el jugador ha cambiado en una pantalla,
como los objetos que ha cogido, se guarda en el programa, así que no se pierde nada cuando un dataset
se va.

### Agruparlas con una herramienta

`tools/dsopt.pl` hace los grupos por ti: pone juntas las pantallas que comparten más BTiles. Lee el
informe que escribe MAPGEN con `--generate-btile-report <file>`. En el directorio de RAGE1:

```
./tools/dsopt.pl -p -n 5 btile-report.txt
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `-n <screens>` | no | el máximo de pantallas de cada dataset. 5 por defecto |
| `-p` | no | escribe las líneas `PATCH_SCREEN`, para guardarlas en un fichero `.gdata` de `patches/`. Sin él obtienes una lista para leer |
| los ficheros | sí | uno o más informes de MAPGEN |

Cuenta BTiles, no bytes: después de usarlo, compila y mira `make mem`.

## Codesets

Un **codeset** es un grupo de funciones tuyas, en C o en ensamblador, que se guarda en un banco y no
en el programa. RAGE1 abre el banco, llama a la función y lo vuelve a cerrar. Usa uno cuando el
programa está lleno, para código que no se ejecuta todo el tiempo: contar los puntos al final,
preparar una partida nueva, la lógica de un puzle.

Para poner una función en el codeset 0:

1. Escríbela en un fichero de `game_src/codeset_0/`. Todos los ficheros de ese directorio van en él.
2. Declárala con `CODESET=0` en el `GAME_CONFIG`.

```
GAME_FUNCTION	TYPE=USER_GAME_INIT NAME=count_game CODESET=0
```

Este es `game_src/codeset_0/stats.c` de `games/tutorial`, que cuenta las partidas jugadas:

```c
#include "features.h"
#include "rage1/codeset.h"
#include "rage1/game_state.h"

extern struct codeset_assets_s all_codeset_assets;

void count_game( void ) {
    all_codeset_assets.game_state->custom_data[ 0 ]++;
}
```

| `CODESET` | Qué significa |
|---|---|
| sin argumento, o `CODESET=home` | la función está en el programa |
| `CODESET=<n>` | está en el codeset `n`. `zx128`: solo 0. `cpc6128`: 0, 1 o 2 |

Admiten `CODESET` las directivas `GAME_FUNCTION`, `CRUMB_TYPE` con una función de acción, y
`BINARY_DATA`. Usa los números en orden, desde 0, sin huecos: si hay uno, el build se para. Todos los
tipos de funciones están en [Tu propio código](12-GAME-FUNCTIONS.md).

Para llamar tú mismo a una desde el programa, declárala con `TYPE=CUSTOM`. El build crea una macro
con su nombre en mayúsculas, y el fichero que la usa necesita este `#include`:

```
GAME_FUNCTION	TYPE=CUSTOM NAME=add_score CODESET=0
```

```c
#include "game_data.h"

void bonus( void ) {
    CALL_CODESET_FUNCTION_ADD_SCORE();
}
```

En el `zx48` y el `cpc464` no hay codesets: el build pone esos ficheros en el programa y la misma
llamada funciona. Si hay dos ficheros con el mismo nombre en `game_src` y en `game_src/codeset_0`,
ese build se para.

### Qué puede y qué no puede hacer un codeset

Las funciones no tienen argumentos y no devuelven nada (`void f( void )`). Solo la de un crumb recibe
uno, igual que en el programa: ver [Objetos y crumbs](10-ITEMS.md). Trabajan a través de
`all_codeset_assets`, que rellena RAGE1:

| Campo | Qué tiene |
|---|---|
| `game_state` | el estado de la partida: la pantalla actual, los flags, tus `custom_data` |
| `home_assets` | los gráficos y las tablas de home |
| `banked_assets` | los del dataset que está en el buffer |

Para pasar valores, usa `custom_data`: bytes tuyos, que pides con `CUSTOM_STATE_DATA SIZE=<bytes>` en
el `GAME_CONFIG`. Aquí el programa deja los puntos en el byte 0, y el codeset los suma en el byte 1:

```c
// game_src/codeset_0/score.c
void add_score( void ) {
    struct game_state_s *gs = all_codeset_assets.game_state;

    gs->custom_data[ 1 ] += gs->custom_data[ 0 ];
}
```

Un codeset es un pequeño programa aparte, así que hay cosas que **no puede** hacer:

- Llamar por su nombre a una función, o usar una variable, del programa (tuya o de RAGE1). El build
  se para con `undefined symbol: _name`. Solo lo ven los builds para 128K.
- Dibujar: nada de funciones de la librería de sprites, ni de las que escriben texto o dibujan
  BTiles.
- `malloc()`.
- Compartir con el programa el estado de una función de librería. `rand()` en un codeset tiene su
  propia semilla.
- Escribir en la pantalla, en el CPC 6128: el banco está encima de ella.
- Tener una función de `TYPE=USER_CELLS_LOADED`.
- Pasar de 16.384 bytes, entre código y datos.

Los menús y las intros dibujan, así que se quedan en el programa. Una intro también puede ser un
[SUB](#single_use_blob-código-que-se-ejecuta-una-vez). Los detalles están en
[CODESET-DESIGN.md](../../design/CODESET-DESIGN.md).

## BINARY_DATA: ficheros dentro del juego

`BINARY_DATA` pone un fichero, o un trozo de él, en el juego, como un array de bytes que tu código
puede usar: una imagen, una tabla, los datos de un nivel. Puedes escribir todas las líneas que
necesites, en el `GAME_CONFIG`.

```
BINARY_DATA	FILE=game_data/png/loading_screen.scr SYMBOL=picture COMPRESS=1 CODESET=0
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `FILE` | sí | el fichero, con su ruta desde el directorio del juego: empieza por `game_data/` |
| `SYMBOL` | sí | el nombre del array en C |
| `OFFSET` | no | el primer byte que se toma, desde 0. Solo junto con `SIZE` |
| `SIZE` | no | cuántos bytes se toman. Solo junto con `OFFSET` |
| `COMPRESS` | no | `1` guarda los datos comprimidos con ZX0, y tu código los descomprime. `0`, tal como están. `0` por defecto |
| `CODESET` | no | el codeset donde van los datos, o `home`, el valor por defecto |

Notas:

- `OFFSET` y `SIZE` van juntos. Con solo uno de ellos se toma el fichero entero, y nada te avisa.
- Escríbelos en decimal: `OFFSET=6144`. Un número con `0x` se toma como 0.
- Los datos que están en un codeset solo los pueden usar las funciones de **ese** codeset.
- Los datos que están en `home` le quitan memoria al programa, y en el ZX 128 tienen que estar por
  debajo de `0xC000`.

Para tomar los 32 colores de la primera fila de una imagen de ZX, que los tiene a partir del byte
6.144:

```
BINARY_DATA	FILE=game_data/png/loading_screen.scr OFFSET=6144 SIZE=32 SYMBOL=level_table
```

### Usar los datos desde C

Para los datos que están en home, incluye `game_data.h`, que declara el array:

```c
#include "game_data.h"

uint8_t first_value( void ) {
    return level_table[ 0 ];
}
```

En un codeset, decláralo tú. Si los datos están comprimidos, `dzx0_standard()` los descomprime donde
tú digas. Esta función, en `game_src/codeset_0/`, muestra la imagen del primer ejemplo en el ZX, cuya
pantalla está en `0x4000`:

```c
#include <stdint.h>
#include <compress/zx0.h>

extern uint8_t picture[];

void show_picture( void ) {
    dzx0_standard( picture, (void *) 0x4000 );
}
```

Declárala con `GAME_FUNCTION TYPE=CUSTOM NAME=show_picture CODESET=0`, y en tu menú escribe
`CALL_CODESET_FUNCTION_SHOW_PICTURE();`, con la línea `#include` como en
[el ejemplo de arriba](#codesets). La librería de sprites no sabe que la pantalla ha cambiado:
bórrala con `gfx_clear_rect()` antes de volver a dibujar con RAGE1.

Los 6.912 bytes de una imagen de ZX suelen ocupar de 2.000 a 5.000 comprimidos. Asegúrate de que en
el sitio donde descomprimes cabe todo: nada lo comprueba. `games/blobs` tiene un ejemplo que
funciona.

## SCREEN_STORE: cómo se guardan las pantallas

Una pantalla se dibuja con BTiles. Hay dos formas de guardar el resultado, y se elige una en el
`GAME_CONFIG`:

```
SCREEN_STORE	CELLMAP
```

| Valor | Qué guarda |
|---|---|
| `BTILE` (por defecto) | cada BTile una vez en cada dataset, y para cada pantalla la lista de lo que hay colocado y dónde |
| `CELLMAP` | cada celda distinta una vez **en todo el juego**, y para cada pantalla una cuadrícula comprimida que dice qué celda hay en cada lugar |

Una **celda** es un cuadrado de 8x8 píxeles. Una pared hecha con un solo ladrillo, repetido, es corta
de decir con `BTILE`. Una pantalla que es un solo dibujo grande es más corta con `CELLMAP`.

No cambia nada más: los mismos BTiles, pantallas y reglas, la misma imagen y la misma velocidad.
Puedes pasar de una a otra en cualquier momento, y usar una distinta en cada máquina, con un parche
como `cpc6128/game_data/patches/game_config/screen_store.gdata`:

```
PATCH_GAME_CONFIG
	SCREEN_STORE	CELLMAP
END_GAME_CONFIG
```

### Cuál elegir

| Tu juego | Empieza con |
|---|---|
| cabe, y le queda sitio | la que tiene: no hay nada que ganar |
| es para el ZX 48 o el CPC 464, con pocas pantallas | `BTILE` |
| tiene pantallas hechas con pocas piezas, repetidas muchas veces | `BTILE` |
| tiene la mayor parte del decorado animada, o las reglas la cambian | `BTILE` |
| tiene más de 256 celdas distintas en una pantalla, en el ZX 128 o el CPC 6128 | `BTILE` |
| tiene muchas pantallas, llenas de piezas distintas | `CELLMAP` |
| tiene pantallas recortadas de un dibujo, o un BTile grande para cada pantalla | `CELLMAP` |
| está dibujado con muchos BTiles de 1x1 o 1x3 celdas, como los de MAPGEN | `CELLMAP` |
| tiene datasets que comparten muchos BTiles, y ninguna buena forma de agrupar las pantallas | `CELLMAP` |

`CELLMAP` tiene un coste fijo, así que con pocas pantallas puede ser peor:

| | Le quita al programa | Y además |
|---|---|---|
| ZX 48 | unos 1.700 bytes | |
| CPC 464 | unos 950 bytes | |
| ZX 128, CPC 6128 | unos 550 bytes | las celdas de la pantalla más llena, del buffer de datasets |

Estas son cifras reales, en bytes:

| Juego | Qué | `BTILE` | `CELLMAP` |
|---|---|---|---|
| un juego de 56 pantallas llenas, ZX 128 | comprimido, en los bancos (menos es mejor) | 52.166 | 34.054 |
| `games/mapgen`, 7 pantallas, ZX 128 | comprimido, en los bancos (menos es mejor) | 1.688 | 1.249 |
| `games/mapgen`, 7 pantallas, ZX 48 | libre (más es mejor) | 6.220 | 7.250 |
| `games/default_jsp`, 3 pantallas, ZX 48 | libre (más es mejor) | 1.874 | 196 |

### Medir las dos

Cerca del límite, no adivines: compila con las dos y compara.

```
make build target_game=games/mygame
make mem > with-btile.txt
```

Añade `SCREEN_STORE CELLMAP`, haz lo mismo con otro nombre de fichero, y mira:

- en una máquina sin bancos, `FREE`. Gana el mayor;
- en una máquina con bancos, la suma de lo que se usa en ellos (el `CSIZE` de los datasets, y `cells`
  con `CELLMAP`): gana la menor. Después, el `FREE` del programa, que es algo menor con `CELLMAP`, y
  el dataset más grande frente al máximo permitido.

### Dibujar pantallas que se comprimen bien

Con las dos formas:

- **Repite celdas.** Un píxel de diferencia es una celda nueva, 8 bytes o más.
- **Dibuja sobre la cuadrícula de 8x8.** El mismo árbol 4 píxeles más a la derecha no tiene ninguna
  celda en común con el primero. Activa la cuadrícula de 8x8 en tu programa de dibujo.
- **Deja vacío lo que está vacío.** La celda vacía se guarda una sola vez.

Con `BTILE`:

- Usa pocas piezas, muchas veces. Cada vez que colocas una ocupa solo 6 bytes.
- Evita los BTiles tan grandes como la pantalla, y las paredes hechas con BTiles de una celda.
- Una pieza reflejada es otra pieza, con sus propias celdas.

Con `CELLMAP`:

- Da igual cómo cortes el dibujo. Lo que importa es cuántas celdas distintas tiene el juego.
- En el ZX 128 y el CPC 6128 una celda reflejada o boca abajo no cuesta casi nada (en `CPC_MODE 0`,
  solo boca abajo).
- En la cuadrícula solo entran los `OBSTACLE` que están siempre ahí y no se mueven. Los
  `DECORATION`, los `HARMFUL`, los objetos, los crumbs, los BTiles animados y los que tienen
  `CAN_CHANGE_STATE=1` o se usan en una regla se guardan como con `BTILE`. Úsalos solo donde hagan
  falta.
- Muchos datasets pequeños son mejores que unos pocos grandes.

### Límites de CELLMAP

- 256 celdas distintas en una pantalla, en el ZX 128 y el CPC 6128.
- `ENABLE_BTILE` y `DISABLE_BTILE` no pueden estar en las reglas de los eventos del juego, solo en las
  de las pantallas.
- En el ZX con color, los atributos de los BTiles tienen que escribirse como `INK_x | PAPER_x |
  BRIGHT` o como un número.
- Si tu código C lee la lista de BTiles de una pantalla, solo encuentra en ella los que no están en
  la cuadrícula.

[SCREEN-STORE.md](../../design/SCREEN-STORE.md) tiene las imágenes, todas las cifras, y qué probar, en
orden, cuando un juego no cabe.

## SHARED_BTILE_CELLS: celdas que usan varios datasets

Con `SCREEN_STORE BTILE`, una celda que está en cinco datasets se guarda cinco veces. Esta línea
guarda las más repetidas una sola vez, en un bloque que está siempre en la memoria:

```
SHARED_BTILE_CELLS	ENABLED=1 SIZE=2048
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `ENABLED` | sí | `1` crea el bloque, `0` no |
| `SIZE` | no | el máximo de bytes del bloque, de 1 a 16384, en decimal o con `0x` o `$`. 2048 por defecto |

Va en el `GAME_CONFIG`, y es para el ZX 128 y el CPC 6128: los demás la ignoran. Si hay varias
líneas, cuenta la última, entera.

Ganas memoria en los bancos, y pagas con memoria que está siempre ocupada:

| | El bloque sale de |
|---|---|
| ZX 128 | el programa |
| CPC 6128 | el buffer de datasets, así que el dataset más grande tiene que ser más pequeño |

**Elegir `SIZE`.** Empieza con 2048 y busca esta línea en el build:

```
shared BTile cells: $E040-$E10B (204 bytes of 2048)
```

Si el bloque no está lleno, como aquí, baja `SIZE` a lo que usa: en el ZX 128 el build reserva el
`SIZE` entero. Si está lleno, puede ayudar subirlo, mientras haya sitio. Una celda ocupa 8 bytes en
el ZX y en los `CPC_MODE` `1_MONO` y `2`, 16 en `1` y `1_IMASK`, y 32 en `0` y `0_IMASK`.

**Ver lo que ganas.** Ejecuta `make mem` con ella y sin ella, y compara lo que ocupan los datasets
comprimidos en los bancos. En un juego de 56 pantallas para el CPC 6128 pasó de 48.224 a 42.020
bytes, con un bloque de 2.047.

**Cuándo no compensa:** los bancos tienen sitio; solo hay un dataset; los datasets tienen poco en
común; lo que está lleno es el programa (ZX 128) o el buffer (CPC 6128); o el juego usa `SCREEN_STORE
CELLMAP`, que ya guarda cada celda una sola vez. Hay más en
[SHARED-BTILE-CELLS.md](../../design/SHARED-BTILE-CELLS.md).

## SINGLE_USE_BLOB: código que se ejecuta una vez

Algunas zonas grandes de la memoria, como las tablas de la librería de sprites, están vacías hasta
que empieza el juego. Un **SUB** (*Single Use Blob*) es un programa pequeño que se carga ahí con el
juego, se ejecuta una vez antes de él, y después se borra porque su sitio se usa para otra cosa. Es
bueno para una intro, los créditos o una demo corta: no le quita nada a la memoria del juego.

![El SUB de games/sub_bufs_cpc en el CPC 464](../img/16-sub-cpc464.png)

Esta es la línea de `games/sub_bufs_48`, para el ZX 48:

```
SINGLE_USE_BLOB	NAME=sp1buf LOAD_ADDRESS=0xD1ED
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `NAME` | sí | su nombre: letras, dígitos y `_`. Cada SUB tiene uno distinto |
| `LOAD_ADDRESS` | sí | dónde se carga |
| `ORG_ADDRESS` | no | dónde tiene que estar para ejecutarse. Por defecto: `LOAD_ADDRESS` |
| `RUN_ADDRESS` | no | dónde empieza a ejecutarse. Por defecto: `ORG_ADDRESS` |
| `COMPRESS` | no | `1` lo guarda comprimido con ZX0, y se descomprime en `ORG_ADDRESS`, que tiene que ser distinta de `LOAD_ADDRESS`. `0` por defecto. Solo para `zx128` y `cpc6128` |

Las direcciones pueden estar en decimal, o en hexadecimal con `0x` o `$`.

- Escribe estas líneas en el propio fichero `game_config/Game.gdata`. El build solo las busca ahí: no
  en otros ficheros, ni en un parche.
- Primero se cargan todos los SUBs, y después se ejecutan en el orden de las líneas.
- Si `ORG_ADDRESS` no es `LOAD_ADDRESS`, y no está comprimido, el SUB se intercambia con lo que hay
  en `ORG_ADDRESS`, se ejecuta, y se vuelve a intercambiar. No se pierde nada.

### Escribir uno

El SUB es un programa completo, que no usa nada de RAGE1 ni de tu juego. Está en
`game_src/sub_<name>/`, así que en `game_src/sub_sp1buf/` para la línea de arriba, con su propio
`Makefile`. Copia el directorio de un juego de demostración y cámbialo. Tiene tres ficheros:

- `main.asm`, el comienzo. Tiene que ser el primero del binario:

```asm
	org __ORG

extern _main

	di
	call _main
	ret
```

- `main.c`, tu programa, con un `void main( void )` que vuelve cuando termina.
- `Makefile`, que tiene que tener un objetivo `sub_bin` que genera el fichero `sub.bin`. `ORG` tiene
  que ser la `ORG_ADDRESS` de la línea:

```make
ORG = 0xD1ED

sub_bin:
	zcc +zx -zorg=$(ORG) -Ca -D__ORG=$(ORG) -m --c-code-in-asm --no-crt -o sub.bin main.asm main.c
```

En el ZX un SUB se ejecuta con las interrupciones desactivadas. No puede activarlas: la ROM
escribiría sus variables encima de lo que se ha cargado. Usa poca pila: hay entre 80 y 250 bytes. Así
que nada de arrays locales grandes: hazlos `static`.

`make sub_tap` en el directorio del SUB genera un `.tap` solo con él, para probarlo.

### Dónde puede ir

| Plataforma | Lugares | Notas |
|---|---|---|
| `zx48` | las tablas de la librería de sprites: `0xD1ED`-`0xFFFF` con SP1, `0xE840`-`0xFFFF` con JSP | `LOAD_ADDRESS` tiene que ser `0xC000` o mayor |
| `zx128` | las mismas, y el buffer de datasets, `0x5B00`-`0x7FFF` | la memoria del buffer de datasets es algo más lenta. Una melodía para el beeper suena mal ahí: cárgala ahí y ejecútala más arriba, con `ORG_ADDRESS` |
| `cpc464` | `0x1400`-`0xA67B` | se ejecuta donde se carga: sin `ORG_ADDRESS` ni `COMPRESS` |
| `cpc6128` | se carga desde el final del fichero `GAME` hasta `0xA6FB`, o en `0xC000`-`0xFFFF`; se ejecuta en `0x0200` o más arriba | |

El build comprueba que los SUBs no estén unos encima de otros, ni encima del programa o del cargador,
y dice cuál lo está.

`games/sub_bufs_128` tiene las tres formas de ejecutar uno en el ZX 128:

```
SINGLE_USE_BLOB	NAME=dsbuf1 LOAD_ADDRESS=0x5B00
SINGLE_USE_BLOB	NAME=dsbuf2 LOAD_ADDRESS=0x6000 ORG_ADDRESS=0xD200
SINGLE_USE_BLOB	NAME=dsbuf3 LOAD_ADDRESS=0x6500 ORG_ADDRESS=0xD200 COMPRESS=1
```

El primero se ejecuta donde está. El segundo se intercambia con `0xD200` para ejecutarse ahí. El
tercero se descomprime en `0xD200`.

### En el CPC

Los SUBs de un juego de CPC son otros programas, en otras direcciones, así que van en el overlay de
la máquina: un `cpc6128/game_data/game_config/Game.gdata` completo, y el código en
`cpc6128/game_src/sub_<name>/`. Es lo que hace `games/sub_bufs_128`:

```
SINGLE_USE_BLOB	NAME=lowmem LOAD_ADDRESS=0x9000 ORG_ADDRESS=0x1400
SINGLE_USE_BLOB	NAME=codebuf LOAD_ADDRESS=0xA000 ORG_ADDRESS=0x8000 COMPRESS=1
SINGLE_USE_BLOB	NAME=window LOAD_ADDRESS=0x6000
```

![Los tres SUBs de games/sub_bufs_128 en el CPC 6128, uno detrás de otro](../img/16-subs-cpc6128.png)

| | CPC 464 | CPC 6128 |
|---|---|---|
| El firmware (las rutinas de la ROM de la máquina) | se puede llamar. Deja las interrupciones activadas | está apagado: escribe tus propias rutinas, y deja las interrupciones desactivadas |
| `COMPRESS=1`, `ORG_ADDRESS` | no | sí |
| Con una `LOADING_SCREEN` | no: el build se para | sí |

En el CPC 464 deja como estaban la pila y los registros alternativos del Z80. El ejemplo es
`games/sub_bufs_cpc`, en ensamblador. El resto está en
[SINGLE-USE-BLOBS.md](../../design/SINGLE-USE-BLOBS.md).

## Cambiar el reparto de la memoria

En el ZX 128 puedes mover la frontera entre el buffer de datasets y el programa. Muévela hacia arriba
si un dataset no cabe en el buffer y al programa le queda sitio; lo que gana uno, lo pierde el otro.
Prueba antes las demás cosas de este capítulo.

Escribe un fichero `rage1-config.yml` en el directorio del juego, al lado de `game_data/`, **solo**
con los valores que cambian:

```yaml
interrupts:
  zx128:
    iv_table_addr: 0x8C00
    isr_vector_byte: 0x8D
    isr_vector_address: 0x8D8D
    base_code_address: 0x8D90
```

Esto les da 12.544 bytes a los datasets (con SP1, también para los sprites) y le deja 17.501 al
programa con SP1. Los cuatro valores van juntos:

| Valor | Qué es | Regla |
|---|---|---|
| `iv_table_addr` | la tabla de interrupciones: el final del buffer | un múltiplo de 256, no menor que `0x8000` |
| `isr_vector_byte` | el byte de la dirección siguiente | el byte alto de la tabla, más 1 o más |
| `isr_vector_address` | a dónde salta la interrupción | ese byte, dos veces: `0x8D` da `0x8D8D` |
| `base_code_address` | dónde empieza el programa | `isr_vector_address` más 3 |

La pila está entre la tabla e `isr_vector_address`: deja 128 bytes o más. Si los valores no
concuerdan, el build se para y da los correctos.

El mismo fichero puede decir qué bancos son para datasets y cuáles para codesets, por ejemplo para
tener dos codesets en el ZX 128. Vale para todas las plataformas del juego. Ver
[MEMORY-MAP.md](../../design/MEMORY-MAP.md) y
[MEMORY-BUILD-TIPS.md](../../design/MEMORY-BUILD-TIPS.md).

## Hacer un juego más pequeño

De lo más útil a lo menos. Haz una cosa cada vez, y mira `make mem` después de cada una.

1. **Compílalo para una máquina con bancos**, `zx128` o `cpc6128`. Un juego para el ZX 48 tiene unos
   29.000 bytes para todo, con SP1; el ZX 128 tiene más de 60.000 solo para pantallas comprimidas.
2. **Prueba el otro `SCREEN_STORE`.** Una línea y un build.
3. **Reagrupa los datasets**, de forma que cada gráfico esté en los menos posibles.
4. **Repite gráficos**, y dibújalos sobre la cuadrícula de 8x8. Busca piezas que sean casi iguales y
   conviértelas en una.
5. **En el ZX, usa JSP en vez de SP1** (`GFX_BACKEND JSP`). Sus tablas le dejan unos 5.600 bytes más
   al programa, aunque su código es más grande. Ver
   [La configuración del juego](04-GAME-CONFIG.md).
6. **Usa `SHARED_BTILE_CELLS`** si los bancos están llenos y los datasets tienen mucho en común.
7. **Lleva tu código a un codeset**, y los `BINARY_DATA` grandes con él, si lo que está lleno es el
   programa.
8. **Saca BTiles de `home`**: deja `DATASET home` solo en los que dibuja tu código.
9. **Usa menos frames** en los sprites, o el mismo sprite para varios enemigos.
10. **Usa un solo color**, `COLOR MODE=MONO`: los colores de las celdas no se guardan. Ver
    [Color](14-COLOUR.md).
11. **Quita lo que no usas.** RAGE1 solo compila lo que usan los datos del juego: un juego sin balas
    no tiene código para las balas.
12. **Acorta la fuente** con `CUSTOM_CHARSET` y su `RANGE`: solo las letras que escribes.
13. **Comprime la música**, o usa canciones más cortas. Ver [Sonido y música](13-SOUND.md).
14. **Pon la intro en un [SUB](#single_use_blob-código-que-se-ejecuta-una-vez)**, y comprime tus
    `BINARY_DATA` con `COMPRESS=1`.
15. **Compila sin `RAGE1_DEBUG=1`**: añade código al juego.

En el CPC, además (ver [El Amstrad CPC](17-CPC.md)):

- `CPC_MODE 1_IMASK` o `0_IMASK` usan la mitad de bytes para los sprites, y `1_MONO` la mitad de bytes
  para las celdas del modo `1`.
- `CPC_FAST_SPRITES 1` ocupa entre unos 1.600 y 2.300 bytes. No lo uses si los necesitas.
- `CPC_ROM_FONT 0`, si tu juego tiene su propia fuente, devuelve de 760 a 3.040 bytes, según el modo.

Si lo que es grande es tu propio código C, [OPTIMIZATIONS.md](../../design/OPTIMIZATIONS.md) dice cómo
escribirlo para que ocupe menos al compilarlo.

## Errores frecuentes

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `screen 'X' has no numeric DATASET ('home'): on 128K every SCREEN needs DATASET <n>` | una pantalla sin `DATASET`, en el `zx128`. En el `cpc6128` también hace falta, pero el build no avisa | escribe `DATASET <n>` en ella |
| `has DATASET 'HOME': DATASET must be a number or 'home'` | mayúsculas | `home` en minúsculas, o un número |
| Un BTile que dibuja tu código sale como basura en algunas pantallas | solo está en el dataset de sus pantallas | escribe `DATASET home` en ese BTile, en minúsculas: ahí `HOME` no da error y no hace nada |
| `invalid CODESET '1', it must be 'home' or in range 0..0` | el ZX 128 solo tiene el codeset 0 | usa `CODESET=0` |
| `undefined symbol: _name`, solo para las máquinas de 128K | una función de un codeset usa algo del programa | pásalo en `custom_data`, o deja la función en el programa |
| `CODESET: codeset 2 is used but codeset 1 is not...` | los números de los codesets tienen un hueco | úsalos en orden, desde 0 |
| `symbol '...' linked into a bank: ... must not be used from a CODESET or banked code` | un codeset usa la librería de sprites | dibuja desde el programa |
| `BINARY_DATA` toma el fichero entero, o los bytes que no son | solo hay uno de `OFFSET` y `SIZE`, o un número con `0x` | escribe los dos, en decimal |
| `Error: could not read N bytes from ..., offset N` | `OFFSET` más `SIZE` pasa del final del fichero | corrígelos |
| `SCREEN_STORE must be BTILE or CELLMAP` | otra palabra | corrígela |
| `SCREEN_STORE CELLMAP: a rule of the game events has ENABLE_BTILE or DISABLE_BTILE` | con `CELLMAP` son solo para las reglas de las pantallas | pon la regla en sus pantallas, o usa `BTILE` |
| `SHARED_BTILE_CELLS: ... SIZE must be a number of bytes from 1 to 16384` | `SIZE=0`, o `SIZE=2K` | escribe los bytes; para desactivarlo, `ENABLED=0` |
| `LOAD_ADDRESS lower than 0xC000 can only be used in 128K mode games` | un SUB en el buffer de datasets, en el ZX 48 | cárgalo en `0xC000` o más arriba |
| `LOAD_ADDRESS and ORG_ADDRESS can't be the same if COMPRESS=1` | no se puede descomprimir encima de sí mismo | dale otra `ORG_ADDRESS` |
| `SUB 'a' LOAD_ADDRESS overlaps with SUB 'b'` | dos SUBs en el mismo sitio | mueve uno |
| El SUB no está en el juego, y no hay ningún error | su línea está en un parche o en otro fichero | escríbela en `game_config/Game.gdata` |
| El SUB cuelga la máquina | su `ORG` no es su `ORG_ADDRESS`, activa las interrupciones (ZX), o usa demasiada pila | ver [Escribir uno](#escribir-uno) |
| El CPC se para con el borde rojo | la pila está llena | usa menos variables locales, sobre todo arrays: hazlos `static` |
| `'memory_map.cpc-banked.shared_btile_cells_size' is not in this file any more` | un `rage1-config.yml` antiguo | quita esa línea, y escribe `SHARED_BTILE_CELLS` en el `GAME_CONFIG` |

## Ver también

- Juegos de demostración: `games/default` (datasets, BTiles en home), `games/tutorial` (un parche
  para los datasets, un codeset), `games/blobs` (`BINARY_DATA`), `games/sub_bufs_48`,
  `games/sub_bufs_128` y `games/sub_bufs_cpc` (SUBs).
- Capítulos: [BTiles](05-BTILES.md), [Pantallas](07-SCREENS.md),
  [Tu propio código](12-GAME-FUNCTIONS.md), [Compilar, ejecutar y depurar](18-BUILDING.md).
- Documentos de diseño: [MEMORY-MAP.md](../../design/MEMORY-MAP.md),
  [CPC-MEMORY-MAP.md](../../design/CPC-MEMORY-MAP.md),
  [SCREEN-STORE.md](../../design/SCREEN-STORE.md),
  [SHARED-BTILE-CELLS.md](../../design/SHARED-BTILE-CELLS.md),
  [DATASET-TIPS.md](../../design/DATASET-TIPS.md), [CODESET-TIPS.md](../../design/CODESET-TIPS.md),
  [CODESET-DESIGN.md](../../design/CODESET-DESIGN.md),
  [SINGLE-USE-BLOBS.md](../../design/SINGLE-USE-BLOBS.md).
