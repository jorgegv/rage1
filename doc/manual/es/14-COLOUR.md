_[English version](../14-COLOUR.md)_

# Color

[Manual](README.md) · anterior: [Sonido y música](13-SOUND.md) · siguiente: [Dibujar el mapa con MAPGEN](15-MAPGEN.md)

Este capítulo explica cómo muestra los colores un ZX Spectrum, de dónde sale el color de cada cosa de un
juego, cómo hacer un juego de un solo color, y cómo dejar que el jugador elija los colores en el menú. Los
colores del Amstrad CPC funcionan de otra manera: aquí está solo lo que necesita un juego para las dos
máquinas, y lo demás está en [El Amstrad CPC](17-CPC.md).

- [En pocas palabras](#en-pocas-palabras)
- [Cómo muestra los colores el ZX](#cómo-muestra-los-colores-el-zx)
- [Cómo muestra los colores el CPC](#cómo-muestra-los-colores-el-cpc)
- [De dónde sale cada color](#de-dónde-sale-cada-color)
- [Muchos colores o uno solo: `COLOR`](#muchos-colores-o-uno-solo-color)
- [Los dos en el mismo juego: `RUNTIME_MONO`](#los-dos-en-el-mismo-juego-runtime_mono)
- [Temas de color](#temas-de-color)
- [Cambiar los gráficos de una pantalla](#cambiar-los-gráficos-de-una-pantalla)
- [Cosas con las que hay que tener cuidado](#cosas-con-las-que-hay-que-tener-cuidado)
- [Lo que cuesta](#lo-que-cuesta)
- [Errores frecuentes](#errores-frecuentes)
- [Ver también](#ver-también)

## En pocas palabras

| Quieres | Escribe |
|---|---|
| un decorado con los colores de sus gráficos | nada: es lo que tiene un juego |
| todo el decorado de un solo color, y más memoria libre | `COLOR MODE=MONO GAMEAREA_ATTR=INK_WHITE\|PAPER_BLACK` en `GAME_CONFIG` |
| que el jugador elija entre los dos | `COLOR MODE=FULL RUNTIME_MONO=1`, y una línea de C en el menú |
| otro color para un enemigo | `COLOR=INK_RED` en su línea `ENEMY` |
| otros colores para las celdas vacías y los títulos | `DEFAULT_BG_ATTR` en `GAME_CONFIG` |

## Cómo muestra los colores el ZX

La pantalla es una cuadrícula de 32x24 *celdas* de 8x8 píxeles. Cada celda tiene un *atributo*, con:

- la **tinta**: el color de los píxeles que se dibujan;
- el **papel**: el color de los demás;
- el **brillo**: si está activado, la tinta y el papel se muestran en su versión brillante. Es uno solo
  para los dos;
- el **flash**: si está activado, la tinta y el papel se intercambian todo el rato.

Hay 8 colores: negro, azul, rojo, magenta, verde, cian, amarillo y blanco. En los ficheros `.gdata` un
atributo se escribe con `|` entre sus partes:

```
	INK_YELLOW | PAPER_BLUE | BRIGHT
```

Así que **una celda nunca tiene más de dos colores**. Esa es la regla que decide cómo se dibujan los
gráficos de un juego de ZX: pon el cambio de un color a otro en el borde de una celda.

También decide lo que pasa cuando algo se mueve. Un sprite va de píxel en píxel, pero los colores solo van
de celda en celda, así que un sprite da su tinta a todas las celdas que toca, también a lo que hay detrás
de él. Es el *colour clash* (choque de colores), y lo tienen todos los juegos de ZX:

![Dos enemigos, uno al lado del otro. Una parte del rojo es cian, hasta el borde de la celda](../img/14-colour-clash.png)

Las líneas grises son los bordes de las celdas. El lado izquierdo del fantasma rojo está en una celda que
ha tomado la tinta del fantasma cian, así que es cian. Para que se note menos:

- dibuja los sprites sobre un fondo vacío, o sobre un decorado de su mismo color;
- usa un solo papel en todo el juego, normalmente el negro: un sprite no cambia el papel;
- o haz un [juego de un solo color](#muchos-colores-o-uno-solo-color), donde solo los sprites tienen el
  suyo.

## Cómo muestra los colores el CPC

El CPC no tiene atributos. Cada píxel tiene una *pluma* (*pen*), un número, y la *paleta* dice la *tinta*
(*ink*) de cada pluma: uno de 27 colores. Hay 2, 4 o 16 plumas, según el modo de vídeo, y si se cambia la
tinta de una pluma cambia al momento todo lo que está dibujado con ella. Cuando un juego con gráficos de ZX
se compila para el CPC, la tinta y el papel de cada celda se convierten en plumas, de forma que los colores
sean lo más parecidos posible. En los modos de dos colores, todo el decorado tiene los de
`DEFAULT_BG_ATTR`. [El Amstrad CPC](17-CPC.md) explica los modos, las paletas, y cómo tener gráficos
propios para el CPC.

## De dónde sale cada color

![Una pantalla del juego por defecto, con muchos colores](../img/zx-default-exit.png)

En el ZX:

| Qué | Su color está en | Capítulo |
|---|---|---|
| El decorado, los objetos, los crumbs, las vidas | las líneas `ATTR` del BTile, un atributo por cada celda, o los colores de su imagen PNG | [BTiles](05-BTILES.md) |
| Las celdas vacías, y el sitio de un BTile que se ha quitado | `DEFAULT_BG_ATTR` | [La configuración del juego](04-GAME-CONFIG.md) |
| Los enemigos | `COLOR=INK_...` en la línea `ENEMY`. Es obligatorio | [Enemigos](09-ENEMIES.md) |
| El héroe | `COLOR INK_...` en el `HERO`. Sin él, el héroe tiene los colores de las celdas donde está | [El héroe](08-HERO.md) |
| Las balas | `COLOR=INK_...` en la línea `BULLET`. Sin él, como el héroe | [El héroe](08-HERO.md) |
| Los títulos de las pantallas | `DEFAULT_BG_ATTR` | [La configuración del juego](04-GAME-CONFIG.md) |
| El texto que imprime tu código | el atributo con el que lo imprimes | [Tu propio código](12-GAME-FUNCTIONS.md) |
| Los mensajes de `debug_out()` | siempre blanco sobre negro | [Compilar, ejecutar y depurar](18-BUILDING.md) |
| El borde de la pantalla | negro | |

**Un sprite solo tiene tinta.** Su `COLOR` es uno de los 8 colores `INK_`, sin `BRIGHT` ni papel. El
papel, el brillo y el flash son los de cada celda donde está el sprite. Así que el mismo enemigo brilla más
cuando pasa por encima de un BTile brillante.

**Un sprite sin `COLOR`** muestra cómo funciona esto. Este es el héroe del mismo juego, que no lo tiene:

![El héroe, con la cabeza y el cuerpo de color cian y las piernas blancas](../img/14-hero-no-color.png)

La cabeza y la bala están sobre celdas vacías, así que son de color cian, la tinta de `DEFAULT_BG_ATTR` en
ese juego. Las piernas están sobre un trozo del fondo, un BTile con puntos blancos, así que son blancas.
Con `COLOR INK_WHITE` el héroe sería blanco en todos los sitios.

## Muchos colores o uno solo: `COLOR`

`COLOR`, en `GAME_CONFIG`, dice si cada celda del decorado tiene su propio atributo, o si hay uno para
todas.

```
	COLOR	MODE=MONO GAMEAREA_ATTR=INK_WHITE|PAPER_BLACK
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `MODE` | sí | `FULL`: cada celda tiene su propio atributo. `MONO`: todas tienen el mismo |
| `GAMEAREA_ATTR` | con `MODE=MONO` | el atributo para todas. **Sin espacios**: `INK_WHITE\|PAPER_BLACK` |
| `RUNTIME_MONO` | no | solo con `MODE=FULL`: `1` permite que el juego cambie de un aspecto al otro mientras funciona, como explica [la sección siguiente](#los-dos-en-el-mismo-juego-runtime_mono). `0` es lo mismo que no ponerlo |

Sin una línea `COLOR`, un juego es `MODE=FULL`.

`GAMEAREA_ATTR` acepta las mismas palabras que `DEFAULT_BG_ATTR`, también las que empiezan por `FG_` y
`BG_`: `GAMEAREA_ATTR=FG_WHITE|BG_BLACK`. Están en
[La configuración del juego](04-GAME-CONFIG.md).

Esta es la pantalla de arriba en `games/monochrome`, que es `games/default` con esa línea:

![La misma pantalla en un solo color: el decorado es blanco sobre negro, y los enemigos tienen sus colores](../img/zx-monochrome-exit.png)

| | `MODE=FULL` | `MODE=MONO` |
|---|---|---|
| El decorado, los objetos, las vidas | cada celda con sus propios colores | todo en `GAMEAREA_ATTR` |
| Los enemigos, y el héroe si tiene `COLOR` | en su tinta | igual |
| Las celdas vacías y los títulos | `DEFAULT_BG_ATTR` | igual: en la imagen el título es cian |
| Memoria | un byte para el atributo de cada celda de cada BTile | nada |

Notas sobre `MODE=MONO`:

- Las líneas `ATTR` de los BTiles tienen que estar de todas formas, pero no se guardan. Una imagen PNG se
  lee como siempre, y sus colores no se usan.
- **Los dibujos que solo se veían por su color desaparecen.** En la imagen, mira el cartel de la salida y
  la caja que dice "HOLA! MUNDO": lo que era un papel de otro color es ahora negro o blanco. Dibuja los
  gráficos para un solo color.
- Usa un `DEFAULT_BG_ATTR` con el mismo papel que `GAMEAREA_ATTR`, o las celdas vacías tendrán otro fondo.

### Cambiar el color único durante la partida

En un juego `MODE=MONO` el atributo está en una variable, `game_state.default_mono_attr`, y tu código
puede cambiarlo. El motor pone en ella `GAMEAREA_ATTR` cuando empieza cada partida, así que escríbela
después de eso, en la función de `GAME_FUNCTION TYPE=USER_GAME_INIT`:

```c
void my_user_game_init( void ) {
    game_state.default_mono_attr = INK_GREEN | PAPER_BLACK;
    hero_update_lives_display();	// the lives are already drawn: draw them again
}
```

El inventario es la excepción: en un juego `MODE=MONO` está siempre en `GAMEAREA_ATTR`.

## Los dos en el mismo juego: `RUNTIME_MONO`

`MODE` queda fijado cuando se compila el juego. `RUNTIME_MONO=1` es para un juego que quiere los dos
aspectos, por ejemplo para que el jugador elija uno en el menú:

```
	COLOR	MODE=FULL RUNTIME_MONO=1
```

| Parámetro | Atributos de los BTiles | El decorado en la pantalla |
|---|---|---|
| `MODE=MONO GAMEAREA_ATTR=...` | no se guardan: menos memoria | todo en un solo atributo |
| `MODE=FULL` | se guardan | cada celda en el suyo |
| `MODE=FULL RUNTIME_MONO=1` | se guardan | uno u otro, según diga el juego |

El juego lo dice con la variable `game_state.default_mono_attr`:

```c
#include "rage1/platform.h"
#include "rage1/game_state.h"

game_state.default_mono_attr = INK_GREEN | PAPER_BLACK;	// all the scenery in green
game_state.default_mono_attr = 0;				// each cell in its own colours
```

Estos son los dos aspectos de `games/colour_themes`, en el ZX:

![Todo el decorado blanco sobre negro](../img/14-theme-classic.png)
![Cada celda en sus propios colores](../img/14-theme-colour.png)

**Al principio** la variable es 0, así que un juego que no la escribe se ve como sin `RUNTIME_MONO`. El
motor no la cambia nunca, así que se conserva de una partida a la siguiente.

**Cuándo se ve.** La variable se lee cuando se dibuja algo. Si el juego la escribe en el menú, la primera
pantalla ya la tiene en cuenta. Para cambiarla en mitad de una partida, vuelve a dibujar después:

```c
#include "rage1/hero.h"
#include "rage1/inventory.h"
#include "rage1/map.h"

game_state.default_mono_attr = attr;
map_draw_screen( game_state.current_screen_ptr );
hero_update_lives_display();	// if the game has a LIVES_AREA
inventory_show();		// if the game has an inventory
```

Si la pantalla tiene un `BACKGROUND` con `PROBABILITY`, sus tiles se ponen al azar cada vez que se dibuja,
así que también cambia el motivo, como cuando el héroe sale de la pantalla y vuelve.

**Qué toma el atributo, y qué no:**

| Lo toma | No lo toma |
|---|---|
| los obstáculos, los decorados, los BTiles dañinos y los fondos, con animación o sin ella | las celdas vacías: `DEFAULT_BG_ATTR` |
| los objetos y los crumbs, en el mapa | el sitio donde había un BTile, cuando se ha quitado: `DEFAULT_BG_ATTR` |
| el inventario y las vidas, en sus zonas | el texto: el atributo con el que se imprime |
| lo que dibuja tu código con `btile_draw()` | lo que dibuja tu código de otra manera |

**Los sprites.** Uno con `COLOR`, como todos los enemigos, conserva su tinta; su papel es el de las celdas
donde está. El héroe y las balas sin `COLOR` toman el atributo entero de esas celdas: sobre el decorado
siguen a la variable, y sobre las celdas vacías tienen `DEFAULT_BG_ATTR`. Por eso el héroe es de color cian
en las dos imágenes.

**Negro sobre negro.** `INK_BLACK | PAPER_BLACK` es el valor 0, que significa "cada celda el suyo", así que
no puede ser el atributo para todas. `INK_BLACK | PAPER_BLACK | BRIGHT` se ve igual y no es 0.

**Para dibujar una cosa siempre en sus propios colores**, por ejemplo un panel, pon la variable a 0 por un
momento:

```c
uint8_t attr = game_state.default_mono_attr;

game_state.default_mono_attr = 0;
btile_draw( row, col, btile, TT_DECORATION, &panel_area );
game_state.default_mono_attr = attr;
```

Ocupa de 6 a 14 bytes más del programa que un juego que es solo `MODE=FULL`. Con `MODE=MONO` es un error.
En el CPC se acepta y no hace nada: allí no hay atributos, y los colores se cambian con
[las tintas](#los-temas-en-el-cpc-las-tintas).

## Temas de color

Un *tema de color* es un conjunto de colores que elige el jugador, normalmente con una línea del menú:

![El menú de colour_themes, con la línea "C: Theme - Classic"](../img/14-theme-menu.png)

RAGE1 no tiene una lista de temas ni un menú para ellos. Tiene las herramientas, y tu código elige con
ellas:

| Herramienta | Máquinas | Qué hace |
|---|---|---|
| `RUNTIME_MONO`, de la sección anterior | ZX 48 y 128 | un atributo para todo el decorado, o cada celda el suyo |
| [Las tintas](#los-temas-en-el-cpc-las-tintas) | CPC 464 y 6128 | da otros colores a las plumas |
| [Una función que cambia los gráficos](#cambiar-los-gráficos-de-una-pantalla) | ZX 128 y CPC 6128 | cambia los píxeles de una pantalla antes de que se dibuje |

`games/colour_themes` es un juego pequeño con las tres, para las dos máquinas. Los trozos de código que
siguen salen de él. Para compilarlo:

```
make build-colour_themes                # ZX 48:     Classic, Colour
make build-colour_themes-cpc6128        # CPC 6128:  Colourful, Film, Dark
```

### El menú

El menú es la función que nombra `GAME_FUNCTION TYPE=MENU` (ver
[Tu propio código](12-GAME-FUNCTIONS.md)). Este funciona en las dos máquinas, porque no sabe qué es un
tema: solo los cuenta, escribe sus nombres y llama a `set_theme()`.

```c
static gfx_print_ctx_t menu_ctx = GFX_PRINT_CTX_INIT( full_screen, DEFAULT_BG_ATTR );

void my_menu_screen( void ) {
    uint16_t key;

    gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
    // print control codes: 0x16, row, column
    gfx_print_string( &menu_ctx, "\x16\x08\x09" "COLOUR THEMES" );
    gfx_print_string( &menu_ctx, "\x16\x0b\x07" "1: Play" );
    do {
        // at each start of the menu too: the colours may have changed in the game
        set_theme();
        gfx_print_string( &menu_ctx, "\x16\x0c\x07" "C: Theme - " );
        gfx_print_string( &menu_ctx, theme_names[ theme ] );
        gfx_update();
        input_wait_nokey();
        key = input_capture_scancode();
        if ( key == INPUT_KEY_C && ++theme == num_themes )
            theme = 0;
    } while ( key != INPUT_KEY_1 );
    game_state.controller.type = CTRL_TYPE_KEYBOARD;
    gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
}
```

- `theme` es una variable global del juego, 0 cuando arranca el programa. El motor no la conoce, así que
  la elección se conserva de una partida a la siguiente.
- `input_wait_nokey()` espera hasta que se suelta la tecla. Sin ella, una sola pulsación de C pasaría por
  varios temas.
- En el ZX, un fichero de `game_src` tiene que incluir `rage1/input_capture_scancode.h`. La lista de los
  includes está en `games/colour_themes/game_src/menu.c`.

El fichero `themes.h` tiene lo que necesita el menú:

```c
#include <stdint.h>

extern uint8_t theme;			// the one chosen, from 0
extern const uint8_t num_themes;
extern char * const theme_names[];	// all with the same length

// sets the colours of the theme
void set_theme( void );
```

Los nombres tienen que tener la misma longitud, con espacios al final, para que uno corto tape a uno largo.

### Los temas en el ZX

Con `COLOR MODE=FULL RUNTIME_MONO=1`, un tema es un valor. Este es `game_src/themes.c`:

```c
#include "rage1/platform.h"
#include "rage1/game_state.h"

#include "themes.h"

uint8_t theme;
const uint8_t num_themes = 2;
char * const theme_names[] = { "Classic", "Colour " };

void set_theme( void ) {
    // one attribute for all, or 0: each cell has its own
    game_state.default_mono_attr = theme ? 0 : ( INK_WHITE | PAPER_BLACK );
}
```

Puede haber todos los temas de un solo color que quieras. Pon sus atributos en una tabla:

```c
static const uint8_t theme_attrs[] = {
    0,				// Colour
    INK_WHITE | PAPER_BLACK,	// Classic
    INK_GREEN | PAPER_BLACK,	// Green screen
};

game_state.default_mono_attr = theme_attrs[ theme ];
```

Pero solo uno con muchos colores: el de las líneas `ATTR`, o las imágenes, de los BTiles.

### Los temas en el CPC: las tintas

En el CPC un tema son las tintas de las plumas. Cuando cambia la tinta de una pluma, todo lo que está
dibujado con ella cambia al momento, sin tener que volver a dibujar nada. Funciona en el CPC 464 y en el
6128.

![El tema Colourful en el CPC](../img/cpc-theme-classic.png)

```c
// the inks of pens 0 to 3, by their gate array numbers
static const uint8_t theme_inks[][ 4 ] = {
    { 0x14, 0x0B, 0x13, 0x0C },	// Colourful: black, bright white, bright cyan, bright red
    { 0x14, 0x0B, 0x1B, 0x06 },	// Film: black, bright white, pastel cyan, cyan
};

// of the engine, in no header
extern void cpct_setPALColour( uint8_t pen, uint8_t hw_ink ) __z88dk_callee;

void set_theme( void ) {
    uint8_t pen;
    for ( pen = 0; pen < 4; pen++ )
        cpct_setPALColour( pen, theme_inks[ theme ][ pen ] );
}
```

Cada tema tiene tantas tintas como plumas tiene el `CPC_MODE`: 2, 4 o 16. La pluma 16 es el borde.

`cpct_setPALColour()` quiere los números que da a los colores el *gate array*, el chip que genera la
imagen. No son los números del *firmware*, que son los que lleva `CPC_PALETTE`:

| Firmware | Gate array | Color | | Firmware | Gate array | Color |
|---|---|---|---|---|---|---|
| 0 | `0x14` | negro | | 14 | `0x1F` | azul pastel |
| 1 | `0x04` | azul | | 15 | `0x0E` | naranja |
| 2 | `0x15` | azul brillante | | 16 | `0x07` | rosa |
| 3 | `0x1C` | rojo | | 17 | `0x0F` | magenta pastel |
| 4 | `0x18` | magenta | | 18 | `0x12` | verde brillante |
| 5 | `0x1D` | malva | | 19 | `0x02` | verde mar |
| 6 | `0x0C` | rojo brillante | | 20 | `0x13` | cian brillante |
| 7 | `0x05` | púrpura | | 21 | `0x1A` | lima |
| 8 | `0x0D` | magenta brillante | | 22 | `0x19` | verde pastel |
| 9 | `0x16` | verde | | 23 | `0x1B` | cian pastel |
| 10 | `0x06` | cian | | 24 | `0x0A` | amarillo brillante |
| 11 | `0x17` | azul cielo | | 25 | `0x03` | amarillo pastel |
| 12 | `0x1E` | amarillo | | 26 | `0x0B` | blanco brillante |
| 13 | `0x00` | blanco | | | | |

**Cambia todo lo que está dibujado con una pluma**, también los sprites, el texto y el panel. Si dos cosas
tienen que distinguirse en un tema, dibújalas con plumas distintas. Si no puede ser, tienen que cambiar los
gráficos: ver [la sección siguiente](#cambiar-los-gráficos-de-una-pantalla).

**Con la acción de regla `CPC_SET_INK`** (ver [Reglas](11-RULES.md)), si el juego la tiene:

- Cuando termina una partida, el motor vuelve a poner las tintas de `CPC_PALETTE`. El menú de arriba llama
  a `set_theme()` cuando empieza, y eso basta para el menú y para la partida siguiente. Si las funciones
  `GAME_END` y `GAME_OVER` también tienen que estar en los colores del tema, llama a `set_theme()` al
  principio de ellas.
- Los colores de la regla son los mismos en todos los temas. Si tienen que depender del tema, usa una regla
  con `CALL_CUSTOM_FUNCTION`, y pon ahí las tintas a partir de una tabla del tema.

Un juego sin `CPC_SET_INK` conserva las tintas que ha puesto hasta que pone otras.

### Un solo juego para las dos máquinas

Cada máquina tiene su propio `themes.c`, y todo lo demás es igual:

```
colour_themes/
    game_data/game_config/Game.gdata              COLOR MODE=FULL RUNTIME_MONO=1
    game_src/menu.c                               the menu
    game_src/themes.h
    game_src/themes.c                             the themes of the ZX
    cpc6128/game_src/themes.c                     the themes of the CPC, in place of the other
    cpc6128/game_data/patches/game_config/cpc6128.gdata    the settings of the CPC
```

Para el CPC 464 sería `cpc464/game_src/themes.c`, solo con las tintas, y un overlay `cpc464/game_data/`. La
línea `COLOR MODE=FULL RUNTIME_MONO=1` puede quedarse para todas las máquinas.

## Cambiar los gráficos de una pantalla

Esta sección es para un tema que no se puede hacer solo con las tintas, en el CPC 6128, o para un cambio
en los dibujos en el ZX 128. Tienes que escribir algo de C. La mayoría de los juegos no lo necesitan.

![El tema Dark: lo que era rojo es azul, menos el cuadro y las vidas](../img/cpc-theme-dark.png)

En este tema lo que estaba en la pluma roja pasa a la pluma de las paredes, pero el cuadro sigue siendo
rojo. Los dos tienen la misma pluma, así que no es un cambio de tintas: una función del juego cambia los
píxeles.

### La función

Con `SCREEN_STORE CELLMAP` (ver [Memoria](16-MEMORY.md)), cada vez que se va a dibujar una pantalla sus
celdas se copian de un banco a la memoria baja. Una función tuya puede cambiar esa copia antes de que se
dibuje. La vez siguiente, las celdas vuelven a estar como en los gráficos.

```
	SCREEN_STORE	CELLMAP
	GAME_FUNCTION	TYPE=USER_CELLS_LOADED NAME=my_cells_loaded
```

Solo se puede usar en `zx128` y `cpc6128`, así que en un juego para más máquinas pon las dos líneas en los
parches de esas dos. No puede estar en un `CODESET`.

La función no recibe ni devuelve nada. Dispone de estas tres, de `rage1/cell_map.h`, que solo se pueden
llamar desde ella:

| Función | Qué da |
|---|---|
| `uint8_t *cell_map_loaded_cells( void )` | la primera celda. Las demás van detrás, `CELL_MAP_CELL_SIZE` bytes cada una |
| `uint16_t cell_map_num_loaded_cells( void )` | cuántas hay, de 0 a 256. No cabe en un `uint8_t` |
| `uint8_t *cell_map_loaded_cell_at( uint8_t row, uint8_t col )` | la celda que se dibuja en ese sitio de la zona de juego, o 0 si no hay ninguna. La fila y la columna cuentan desde la esquina de la zona: resta `GAME_AREA_TOP` y `GAME_AREA_LEFT` a las de los ficheros `.gdata` |

`game_state.current_screen` ya es la pantalla que se va a dibujar.

Esta quita la pluma 3 de toda la pantalla en `CPC_MODE 1`. Lo que estaba en la pluma 3 pasa a la pluma 2:

```c
#include "features.h"

#include "rage1/cell_map.h"
#include "rage1/game_state.h"

#include "game_data.h"

#include "themes.h"

#define THEME_DARK	2

void my_cells_loaded( void ) {
    uint8_t *cell = cell_map_loaded_cells();
    uint16_t i = cell_map_num_loaded_cells() * CELL_MAP_CELL_SIZE;

    if ( theme != THEME_DARK )
        return;
    for ( ; i; i--, cell++ )
        *cell &= ~( *cell << 4 );
}
```

De qué está hecha una celda:

| | Bytes de una celda | Cada byte |
|---|---|---|
| ZX 128 | 8 | 8 píxeles, un bit cada uno |
| CPC, `CPC_MODE 1_MONO` y `2` | 8 | 8 píxeles, un bit cada uno |
| CPC, `CPC_MODE 1` y `1_IMASK` | 16 | 4 píxeles de 4 plumas: el bit bajo de sus plumas en la mitad alta, y el bit alto en la mitad baja |
| CPC, `CPC_MODE 0` y `0_IMASK` | 32 | 2 píxeles de 16 plumas |

**En el ZX una celda no tiene color**: los atributos no están en ella. Ahí la función solo puede cambiar el
dibujo, por ejemplo para invertirlo. En `CPC_MODE 0` hay 16 plumas, y es más fácil dar a cada cosa la suya
y cambiar solo las tintas. Las expresiones para los otros cambios de plumas en `CPC_MODE 1` están en
[COLOUR-THEMES.md](../../design/COLOUR-THEMES.md#what-a-cell-is-made-of) (en inglés).

### Lo que no ve la función

En estas celdas solo están los obstáculos sencillos, los que no cambian nunca. No están los decorados, los
BTiles dañinos ni los animados, los obstáculos con estado (`CAN_CHANGE_STATE=1`), el fondo, los objetos,
los crumbs, las vidas ni los sprites. En la imagen de arriba la puerta ha cambiado, porque la función del
juego cambia también su BTile; las vidas no, y son rojas.

Dos cosas más que hay que saber:

- **Las celdas iguales están una sola vez.** Si un cartel tiene que conservar sus colores y tiene una celda
  que también está en una pared, las dos cambian o se quedan juntas. Dibuja esa celda del cartel un poco
  distinta: basta con un píxel.
- **Cambiar un BTile es más difícil**, porque no es una copia: se queda cambiado mientras su dataset está
  en memoria.

[COLOUR-THEMES.md](../../design/COLOUR-THEMES.md) explica cómo dejar algo fuera, cómo cambiar los BTiles, y
los límites de cada cosa. `cpc6128/game_src/themes.c`, en `games/colour_themes`, hace las dos.

## Cosas con las que hay que tener cuidado

- **Aparecen dibujos ocultos.** Con un solo atributo, un dibujo con la tinta de su papel, que era invisible
  en sus propios colores, se ve. Y dos cosas que solo se distinguían por el color, como una llave roja y
  una verde, ahora son iguales. Juega la partida entera en cada tema.
- **Las celdas vacías no siguen al tema.** `DEFAULT_BG_ATTR` es fijo. Si los temas tienen papeles
  distintos, las celdas vacías estarán en otro. Usa el papel de `DEFAULT_BG_ATTR` en todos ellos, o rellena
  el fondo con BTiles.
- **El panel.** Las vidas y el inventario son BTiles, así que en el ZX siguen al tema. Lo que tu código
  imprime o dibuja una sola vez no cambia hasta que se vuelve a dibujar.
- **El día y la noche.** Un juego que cambia los colores durante la partida tiene que partir de los del
  tema, y volver a ellos, no a unos fijos. En el ZX, guarda `default_mono_attr` antes del cambio, y vuelve
  a dibujar. En el CPC, ten una tabla de tintas de cada tema para la noche.
- **En la función `USER_CELLS_LOADED`** no llames a `gfx_update()`: la pantalla está a medio hacer, y se
  vería. Y no llames a las tres funciones de `rage1/cell_map.h` desde ningún otro sitio: darían cualquier
  cosa.

## Lo que cuesta

| | Bytes del programa |
|---|---|
| `MODE=MONO` | menos que `MODE=FULL`: un byte menos por cada celda de cada BTile |
| `RUNTIME_MONO=1`, en el ZX | 6 o 7; 13 o 14 con `SCREEN_STORE CELLMAP` |
| `RUNTIME_MONO=1`, en el CPC | 1 |
| `USER_CELLS_LOADED` | 96 en el ZX 128, 105 en el CPC 6128, y tu función |
| las tintas en el CPC | una tabla de 2, 4 o 16 bytes por cada tema |

Si un juego que era `MODE=MONO` pasa a `MODE=FULL RUNTIME_MONO=1`, ahora guarda los atributos de sus
BTiles, y con `CELLMAP` también uno por cada celda de la zona de juego de cada pantalla, antes de
comprimir. Mídelo con `make mem`.

`RUNTIME_MONO` no hace más lento el juego mientras se mueve. Una pantalla tarda hasta 7 milésimas de
segundo más en dibujarse cuando entra el héroe. La función `USER_CELLS_LOADED` añade lo que escribas en
ella: más o menos una décima de segundo para una pantalla entera, si está en C y llama a otra función por
cada celda.

## Errores frecuentes

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| un sprite pinta lo que tiene cerca | colour clash: una celda tiene una sola tinta | ver [más arriba](#cómo-muestra-los-colores-el-zx) |
| `Warning: color #FFFF00 ... detected but ignored` | una imagen tiene más de dos colores en una celda de 8x8 píxeles | usa dos en cada celda |
| el héroe cambia de color al andar | no tiene `COLOR`, y toma el de cada celda | dale uno |
| `COLOR: ... missing MODE argument` | `COLOR` sin `MODE=` | añádelo |
| `COLOR: ... MODE must be one of MONO, FULL, not 'GREY'` | otro valor | escribe uno de los dos |
| `COLOR: ... when MODE=MONO, GAMEAREA_ATTR parameter is mandatory` | no está | añádelo |
| `COLOR: ... '\|' is not ARGUMENT=value (there can't be blanks around '=' nor inside a value, ...` | `GAMEAREA_ATTR` se ha escrito con espacios | `INK_WHITE\|PAPER_BLACK\|BRIGHT`, sin espacios |
| `COLOR: ... RUNTIME_MONO must be 0 or 1, not '2'` | otro valor | escribe uno de los dos |
| `COLOR: ... RUNTIME_MONO=1 is for MODE=FULL: a game with MODE=MONO already draws all with one attribute, game_state.default_mono_attr` | los dos juntos | quita `RUNTIME_MONO=1` y [cambia la variable](#cambiar-el-color-único-durante-la-partida), o usa `MODE=FULL` para tener también los colores de cada celda |
| `default_mono_attr` no es un miembro de `game_state` (un error del compilador de C) | el juego es `MODE=FULL` sin `RUNTIME_MONO=1` | añádelo |
| el color que se escribe en el menú no se conserva, en un juego `MODE=MONO` | el motor vuelve a poner `GAMEAREA_ATTR` cuando empieza la partida | escríbelo en `USER_GAME_INIT` |
| el color nuevo solo se ve en la pantalla siguiente | lo que ya está dibujado no cambia solo | vuelve a dibujar: ver [más arriba](#los-dos-en-el-mismo-juego-runtime_mono) |
| `GAME_FUNCTION: ... TYPE=USER_CELLS_LOADED needs SCREEN_STORE CELLMAP` | sin eso no hay celdas que cambiar | añade la línea |
| `GAME_FUNCTION: ... TYPE=USER_CELLS_LOADED can only be used on zx128 and cpc6128: ...` | en las otras dos las celdas no se copian | pon la línea en los parches de las máquinas que pueden tenerla |
| `GAME_FUNCTION: ... TYPE=USER_CELLS_LOADED can't be in a CODESET, ...` | desde ahí no se puede llegar a las funciones a las que llama | quita `CODESET=` |
| `GAME_FUNCTION: TYPE=USER_CELLS_LOADED: no screen has a plain OBSTACLE, so there are no cells to load` | todos los BTiles son decorados, o tienen estado | quita la función |
| `undefined symbol: _cell_map_loaded_cells` | la función no está en una línea `GAME_FUNCTION TYPE=USER_CELLS_LOADED` | añádela |

## Ver también

- `games/colour_themes`: temas en el ZX y en el CPC 6128. `games/monochrome`: `MODE=MONO`.
- [El Amstrad CPC](17-CPC.md): modos de vídeo, paletas, y `CPC_COLOR_MAP`.
- [La configuración del juego](04-GAME-CONFIG.md): `DEFAULT_BG_ATTR`, y las palabras para los colores.
- [Reglas](11-RULES.md): `CPC_SET_INK`, para cambiar un color con una regla.
- [COLOUR-THEMES.md](../../design/COLOUR-THEMES.md): más sobre los temas, y todas las medidas.
