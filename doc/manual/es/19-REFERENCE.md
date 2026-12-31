_[English version](../19-REFERENCE.md)_

# Todas las directivas

[Manual](README.md) · anterior: [Compilar, ejecutar y depurar](18-BUILDING.md)

Todas las directivas de los ficheros GDATA, bloque a bloque, con una línea para cada una. Usa este
capítulo para buscar un nombre o un argumento; el que se enlaza en cada sección lo explica entero,
con ejemplos.

Cómo leer las tablas:

- Un argumento en **negrita** es obligatorio. Los demás se pueden omitir.
- "=n" después de un argumento es su valor por defecto: el que toma cuando no lo pones.
- "(solo CPC)": un build de ZX acepta la línea y no la tiene en cuenta, salvo que la tabla diga otra
  cosa.
- Una posición "en celdas" cuenta celdas de 8x8 píxeles desde la esquina superior izquierda de la
  pantalla; una posición "en píxeles" cuenta píxeles desde la misma esquina. Un tiempo "en frames"
  cuenta 1/50 de segundo.

Contenido: [bloques](#bloques) · [GAME_CONFIG](#game_config) · [BTILE](#btile) · [SPRITE](#sprite) ·
[SCREEN](#screen) · [HERO](#hero) · [RULE](#rule) · [condiciones](#condiciones-check) ·
[acciones](#acciones-do) · [flags y eventos](#flags-y-eventos) · [colores](#colores)

## Bloques

Un fichero GDATA está hecho de bloques. Todas las directivas van dentro de uno. Ver
[Los ficheros GDATA](03-GDATA-FILES.md).

| Bloque | Qué define |
|---|---|
| `BEGIN_GAME_CONFIG` ... `END_GAME_CONFIG` | La configuración del juego. Una en cada juego |
| `BEGIN_BTILE` ... `END_BTILE` | Un BTile |
| `BEGIN_SPRITE` ... `END_SPRITE` | Un sprite |
| `BEGIN_SCREEN` ... `END_SCREEN` | Una pantalla del mapa |
| `BEGIN_HERO` ... `END_HERO` | El héroe. Uno en cada juego |
| `BEGIN_RULE` ... `END_RULE` | Una regla |
| `PATCH_GAME_CONFIG` ... `END_GAME_CONFIG` | Cambios y añadidos a la configuración |
| `PATCH_BTILE NAME=<name>` ... `END_BTILE` | Cambios a un BTile que ya está definido |
| `PATCH_SPRITE NAME=<name>` ... `END_SPRITE` | Cambios a un sprite que ya está definido |
| `PATCH_SCREEN NAME=<name>` ... `END_SCREEN` | Cambios y añadidos a una pantalla que ya está definida |
| `PATCH_HERO NAME=<name>` ... `END_HERO` | Cambios al héroe |

## GAME_CONFIG

### General

Ver [La configuración del juego](04-GAME-CONFIG.md).

| Directiva | Argumentos o valor | Qué hace |
|---|---|---|
| `NAME` | nombre | El nombre del juego. Solo una nota para ti: el build no lo usa |
| `PLATFORM` | **`zx48`**, **`zx128`**, **`cpc464`** o **`cpc6128`** | La máquina para la que es el juego |
| `ZX_TARGET` | `48` o `128` | La forma antigua de escribir `PLATFORM zx48` y `PLATFORM zx128` |
| `GFX_BACKEND` | `SP1` o `JSP` | La librería de sprites. Por defecto `SP1` en el ZX y `JSP` en el CPC, donde es la única |
| `SPRITE_ENGINE` | `SP1` o `JSP` | El nombre antiguo de `GFX_BACKEND` |
| `SCREEN` | **`INITIAL`** | La pantalla donde empieza el juego |
| `GAME_AREA` | **`TOP`** **`LEFT`** **`BOTTOM`** **`RIGHT`** | Donde ocurre la acción, en celdas. La necesitan todos los juegos |
| `LIVES_AREA` | **`TOP`** **`LEFT`** **`BOTTOM`** **`RIGHT`** | Donde se dibujan las vidas |
| `INVENTORY_AREA` | **`TOP`** **`LEFT`** **`BOTTOM`** **`RIGHT`** | Donde se dibujan los objetos que lleva el héroe |
| `TITLE_AREA` | **`TOP`** **`LEFT`** **`BOTTOM`** **`RIGHT`** | Donde se escribe el título de la pantalla |
| `DEBUG_AREA` | **`TOP`** **`LEFT`** **`BOTTOM`** **`RIGHT`** | Donde `debug_out()` imprime los textos de tu código. La necesita un build de depuración |
| `LOADING_SCREEN` | **`PNG`** o **`SCR`** (uno de ellos), `WAIT_ANY_KEY`=0, `CPC_MODE`=1 | La imagen que se muestra mientras carga el juego |
| `CUSTOM_CHARSET` | **`FILE`** `RANGE`=32-127 | Una fuente propia, y los caracteres que tiene |
| `ENEMY_FRAME_ON_MOVE` | `0` o `1`, =0 | `1` dibuja el nuevo frame de un enemigo junto con su siguiente movimiento, que es más rápido. Ver [Enemigos](09-ENEMIES.md) |
| `BIN_TARGET` | lista, separada por comas | Los ficheros que se generan: `tap`, `nex` (zx48), `tap`, `p3dsk`, `vtdsk`, `nex` (zx128), `cdt`, `dsk` (CPC). Por defecto `tap` en el ZX, `cdt` en cpc464 y `dsk` en cpc6128. Ver [Compilar](18-BUILDING.md) |
| `HERO` | cualquiera | Se acepta y no se usa. El héroe se define en su propio bloque, `BEGIN_HERO` |

### Color

Ver [Color](14-COLOUR.md).

| Directiva | Argumentos o valor | Qué hace |
|---|---|---|
| `DEFAULT_BG_ATTR` | **atributo** | El color de las celdas vacías, por ejemplo `INK_WHITE \| PAPER_BLACK` |
| `COLOR` | **`MODE`** (`FULL` o `MONO`), `GAMEAREA_ATTR`, `RUNTIME_MONO`=0 | `FULL`: cada cosa tiene sus colores (es lo que hay por defecto). `MONO`: toda la zona de juego tiene el color de `GAMEAREA_ATTR`, que entonces es obligatorio. `RUNTIME_MONO=1`, con `FULL`: el juego puede cambiar entre los dos mientras funciona |

### Tu código y tus datos

Ver [Tu propio código](12-GAME-FUNCTIONS.md); para `CRUMB_TYPE`, [Objetos y crumbs](10-ITEMS.md); para
`CODESET` y `SINGLE_USE_BLOB`, [Memoria](16-MEMORY.md).

| Directiva | Argumentos | Qué hace |
|---|---|---|
| `GAME_FUNCTION` | **`TYPE`** **`NAME`** `FILE` `CODESET`=home | Una función C tuya a la que llama el motor. `FILE` se acepta y no se usa |
| `CRUMB_TYPE` | **`NAME`** **`BTILE`** `REQUIRED_ITEMS` `ACTION_FUNCTION` `FILE` `CODESET`=home | Un tipo de crumb: su gráfico, los objetos que hacen falta para cogerlo, y la función a la que se llama cuando se coge |
| `CUSTOM_STATE_DATA` | **`SIZE`** | Guarda `SIZE` bytes para ti en `game_state.custom_data` |
| `BINARY_DATA` | **`FILE`** **`SYMBOL`** `OFFSET`=0 `SIZE` `CODESET`=home `COMPRESS`=0 | Mete un fichero, o una parte de él, en el programa, como el array de C `SYMBOL` |
| `SINGLE_USE_BLOB` | **`NAME`** **`LOAD_ADDRESS`** `ORG_ADDRESS` `RUN_ADDRESS` `COMPRESS`=0 | Un programa que se ejecuta una vez, cuando ha terminado de cargar el juego |

Los tipos de `GAME_FUNCTION`:

| `TYPE` | Cuándo se ejecuta |
|---|---|
| `MENU` | Antes de cada partida: el menú, donde el jugador elige los controles |
| `INTRO` | Después del menú, antes de la partida |
| `GAME_END` | El jugador ha ganado |
| `GAME_OVER` | El héroe ha perdido todas las vidas |
| `USER_INIT` | Una vez, cuando arranca el programa |
| `USER_GAME_INIT` | Cada vez que empieza una partida nueva |
| `USER_GAME_LOOP` | En cada vuelta del bucle del juego: haz que sea corta |
| `USER_CELLS_LOADED` | Cuando se va a dibujar una pantalla, para cambiar sus celdas. Solo con `SCREEN_STORE CELLMAP`, en zx128 y cpc6128, y no en un codeset |
| `CUSTOM` | Nunca por sí sola: la llamas tú desde tu código |

### Sonido y música

Ver [Sonido y música](13-SOUND.md).

| Directiva | Argumentos | Qué hace |
|---|---|---|
| `SOUND` | `<event>`=`<effect>`, uno o más | El sonido de un evento: `ENEMY_KILLED`, `BULLET_SHOT`, `HERO_DIED`, `ITEM_GRABBED`, `CONTROLLER_SELECTED`, `GAME_WON`, `GAME_OVER`. El efecto es un nombre `BEEPFX_*` |
| `CPC_SOUND_MAP` | `<event>`=`<effect>`, uno o más | (solo CPC) Otro efecto para el evento: `SHOT`, `HIT`, `BOOM`, `JUMP`, `ITEM`, `BEEP`, `NOPE`, `ALARM` |
| `TRACKER` | **`TYPE`** (`arkos2` o `vortex2`), `IN_GAME_SONG` `FX_CHANNEL` `FX_VOLUME`=16 | Activa la música. `IN_GAME_SONG` es la canción que empieza con la partida. `FX_CHANNEL` (de 0 a 2) y `FX_VOLUME` (de 0 a 16) son para los efectos de sonido de `arkos2` |
| `TRACKER_SONG` | **`NAME`** **`FILE`** `ADDRESS` | Una canción. `ADDRESS` (`vortex2`, en zx128 y cpc6128) hace que se guarde comprimida, y dice dónde descomprimirla |
| `TRACKER_FXTABLE` | **`FILE`** | La tabla de efectos de sonido, para `arkos2`. `FX_CHANNEL` la necesita |

### Memoria

Ver [Memoria](16-MEMORY.md).

| Directiva | Argumentos o valor | Qué hace |
|---|---|---|
| `SCREEN_STORE` | `BTILE` o `CELLMAP`, =BTILE | Cómo se guarda el decorado: la lista de sus BTiles, o un mapa comprimido de sus celdas |
| `SHARED_BTILE_CELLS` | **`ENABLED`** (0 o 1), `SIZE`=2048 | (zx128 y cpc6128) Guarda una sola vez las celdas que usan varios datasets, hasta `SIZE` bytes (de 1 a 16384) |

### Amstrad CPC

Un build de ZX las comprueba, pero no las usa. Ver [El Amstrad CPC](17-CPC.md).

| Directiva | Argumentos o valor | Qué hace |
|---|---|---|
| `CPC_MODE` | `1`, `1_MONO`, `1_IMASK`, `2`, `0` o `0_IMASK`, =1 | El modo de vídeo |
| `CPC_PALETTE` | 4 colores, o 16 en el modo 0, separados por comas | El color del CPC (de 0 a 26) de cada pluma |
| `CPC_COLOR_MAP` | `<COLOR>`=n, uno o más | El color del CPC (de 0 a 26) que sustituye a un color del ZX |
| `CPC_SCREEN_POSITION` | `TOP`=0 `LEFT`=0 | La celda de la pantalla del CPC donde va la fila 0, columna 0 del juego |
| `CPC_ROM_FONT` | `0` o `1`, =1 | `0` deja la fuente del CPC fuera del programa, para ahorrar memoria |
| `CPC_FAST_SPRITES` | `0` o `1`, =0 | `1` dibuja los sprites de una forma más rápida que usa más memoria. Solo con `CPC_MODE 1_MONO` |
| `CPC_SPRITE_SECOND_PEN` | `0` o `1`, =0 | `1` da a los sprites un color más. Solo con `CPC_MODE 1_MONO` y una `CPC_PALETTE` |

## BTILE

Ver [BTiles](05-BTILES.md).

| Directiva | Argumentos o valor | Qué hace |
|---|---|---|
| `NAME` | **nombre** | El nombre del BTile |
| `DATASET` | número o `home` | El dataset donde ponerlo, además de los de las pantallas que lo usan. Ver [Memoria](16-MEMORY.md) |
| `ROWS` | **número** | Su alto, en celdas |
| `COLS` | **número** | Su ancho, en celdas |
| `FRAMES` | número, =1 | Cuántos frames tiene |
| `PIXELS` | `##` y `..` | Una línea de píxeles: `##` es un píxel encendido, `..` un píxel apagado |
| `ATTR` | atributo | El color de una celda. Una línea para cada celda, de izquierda a derecha y de arriba abajo |
| `PNG_DATA` | **`FILE`** **`XPOS`** **`YPOS`** **`WIDTH`** **`HEIGHT`** `PNG_HMIRROR`=0 `PNG_VMIRROR`=0 `PNG_ROTATE`=0 | Toma los píxeles y los colores de una imagen PNG, en lugar de `PIXELS` y `ATTR` |
| `CPC_PNG_DATA` | **`FILE`** **`XPOS`** **`YPOS`** **`WIDTH`** **`HEIGHT`** | (solo CPC) Toma el gráfico del CPC de una imagen PNG, en varios colores |
| `SEQUENCE` | **`NAME`** **`FRAMES`** | Una animación: un nombre y la lista de sus frames, como `FRAMES=0,1,2,1` |

## SPRITE

Ver [Sprites](06-SPRITES.md).

| Directiva | Argumentos o valor | Qué hace |
|---|---|---|
| `NAME` | **nombre** | El nombre del sprite |
| `ROWS` | **número** | Su alto, en celdas |
| `COLS` | **número** | Su ancho, en celdas |
| `FRAMES` | **número** | Cuántos frames tiene |
| `PIXELS` | `##` y `..` | Una línea de píxeles |
| `MASK` | `##` y `..` | Una línea de la máscara: `##` deja ver el fondo, `..` lo tapa |
| `ATTR` | atributo | Se acepta y no se usa: el color de un sprite es el `COLOR` del héroe, de la bala o del enemigo |
| `PNG_DATA` | **`FILE`** **`XPOS`** **`YPOS`** **`WIDTH`** **`HEIGHT`** **`FGCOLOR`** `HMIRROR`=0 `VMIRROR`=0 | Toma los píxeles de una imagen PNG: los que son del color `FGCOLOR` |
| `PNG_MASK` | **`FILE`** **`XPOS`** **`YPOS`** **`WIDTH`** **`HEIGHT`** **`MASKCOLOR`** `HMIRROR`=0 `VMIRROR`=0 | Toma la máscara de una imagen PNG: los píxeles del color `MASKCOLOR` |
| `CPC_PNG_DATA` | **`FILE`** **`XPOS`** **`YPOS`** **`WIDTH`** **`HEIGHT`** **`MASKCOLOR`** | (solo CPC) Toma el gráfico del CPC y su máscara de una imagen PNG, en varios colores |
| `SEQUENCE` | **`NAME`** **`FRAMES`** | Una animación. `Main`, con todos los frames, existe siempre |
| `REAL_PIXEL_WIDTH` | número | El ancho del dibujo de una bala, en píxeles, para que se dibuje más rápido. Solo con `SP1` |
| `REAL_PIXEL_HEIGHT` | número | Lo mismo, para el alto |

## SCREEN

Ver [Pantallas](07-SCREENS.md), [Enemigos](09-ENEMIES.md) y [Objetos y crumbs](10-ITEMS.md).

| Directiva | Argumentos o valor | Qué hace |
|---|---|---|
| `NAME` | **nombre** | El nombre de la pantalla |
| `DATASET` | número | El dataset de la pantalla. Obligatorio en zx128 y cpc6128 |
| `TITLE` | `"text"` | El título, que se escribe en la `TITLE_AREA` |
| `HERO` | **`STARTUP_XPOS`** **`STARTUP_YPOS`** | Dónde empieza el héroe si la partida comienza aquí, y adónde vuelve después de perder una vida aquí, en píxeles. La necesitan todas las pantallas |
| `OBSTACLE` | **`NAME`** **`BTILE`** **`ROW`** **`COL`** `ACTIVE` `CAN_CHANGE_STATE` `SEQUENCE` `SEQUENCE_DELAY` `ANIMATION_DELAY` | Un BTile que detiene al héroe |
| `DECORATION` | los mismos | Un BTile por encima del que puede pasar el héroe |
| `HARMFUL` | los mismos | Un BTile que hace daño al héroe |
| `HOTZONE` | **`NAME`** **`ROW`** **`COL`** **`WIDTH`** **`HEIGHT`** `ACTIVE` `CAN_CHANGE_STATE` | Una zona, en celdas, para que la comprueben las reglas. No se ve |
| `HOTZONE` | **`NAME`** **`X`** **`Y`** **`PIX_WIDTH`** **`PIX_HEIGHT`** `ACTIVE` `CAN_CHANGE_STATE` | Lo mismo, en píxeles |
| `ITEM` | **`NAME`** **`BTILE`** **`ROW`** **`COL`** | Un objeto que el héroe coge y lleva consigo. Como mucho 16 en un juego |
| `CRUMB` | **`NAME`** **`TYPE`** **`ROW`** **`COL`** | Una cosa que el héroe coge y que se cuenta, de un `CRUMB_TYPE` |
| `ENEMY` | ver más abajo | Un enemigo |
| `BACKGROUND` | **`BTILE`** **`ROW`** **`COL`** **`WIDTH`** **`HEIGHT`** `PROBABILITY`=255 | Rellena un rectángulo con un BTile. Con menos de 255, solo algunos de sus sitios, al azar |
| `SCREEN_DATA` | `"characters"` | Una fila de la zona de juego dibujada con texto, dos caracteres por cada celda |
| `DEFINE` | **`NAME`** **`DIGRAPH`** **`BTILE`** **`TYPE`** | Qué significa una pareja de caracteres de `SCREEN_DATA` |

`ACTIVE` (0 o 1) y `CAN_CHANGE_STATE` (0 o 1) van juntos: escribe los dos o ninguno. Sin ellos la cosa
está siempre ahí. Con `CAN_CHANGE_STATE=1` las reglas pueden activarla y desactivarla, y `ACTIVE` dice
cómo empieza.

`SEQUENCE`, `SEQUENCE_DELAY` y `ANIMATION_DELAY` también van juntos: animan el BTile.

Los argumentos de `ENEMY`:

| Argumento | Qué es |
|---|---|
| **`NAME`** | El nombre del enemigo |
| **`SPRITE`** | Su sprite |
| **`COLOR`** | Su color, un nombre `INK_*` |
| **`MOVEMENT`** | `LINEAR`, el único tipo de movimiento |
| **`XMIN`** **`YMIN`** **`XMAX`** **`YMAX`** | El rectángulo donde se mueve, en píxeles |
| **`INITX`** **`INITY`** | Dónde empieza, en píxeles |
| **`DX`** **`DY`** | Cuántos píxeles se mueve cada vez. Un número negativo es hacia la izquierda, o hacia arriba |
| **`SPEED_DELAY`** | Frames entre dos movimientos |
| **`ANIMATION_DELAY`** | Frames entre dos frames de su animación |
| `ACTIVE`=1 | `0`: no está ahí hasta que lo activa una regla. Un enemigo no tiene `CAN_CHANGE_STATE` |
| `BOUNCE`=0 | `1`: los obstáculos le hacen dar la vuelta. `0`: los atraviesa |
| `INITIAL_SEQUENCE`=Main | La animación con la que empieza |
| `SEQUENCE_A`=Main `SEQUENCE_B`=Main | Las animaciones para ir hacia la derecha (o abajo) y hacia la izquierda (o arriba) |
| `CHANGE_SEQUENCE_HORIZ`=0 | `1`: cambia entre A y B cuando se da la vuelta en horizontal |
| `CHANGE_SEQUENCE_VERT`=0 | `1`: cambia entre A y B cuando se da la vuelta en vertical. No uses los dos en un mismo enemigo |
| `SEQUENCE_DELAY`=1 | Frames que espera antes de que la animación vuelva a empezar (0 significa 256) |

## HERO

Ver [El héroe](08-HERO.md).

| Directiva | Argumentos o valor | Qué hace |
|---|---|---|
| `NAME` | **nombre** | El nombre del héroe |
| `SPRITE` | **nombre** | Su sprite |
| `COLOR` | `INK_*` | Su color |
| `SEQUENCE_UP` `SEQUENCE_DOWN` `SEQUENCE_LEFT` `SEQUENCE_RIGHT` | **nombre** | La animación del sprite para cada dirección. Las cuatro son obligatorias |
| `STEADY_FRAMES` | `UP`=0 `DOWN`=0 `LEFT`=0 `RIGHT`=0 | El frame que se muestra cuando está quieto, para cada dirección |
| `ANIMATION_DELAY` | **número** | Frames entre dos frames de su animación |
| `HSTEP` `VSTEP` | **número** | Píxeles que se mueve cada vez, en horizontal y en vertical. Se aceptan decimales |
| `LIVES` | **`NUM_LIVES`** **`BTILE`** `MAX_LIVES`=255 | Las vidas al principio, el BTile que dibuja una, y las más que puede tener |
| `DAMAGE_MODE` | `HEALTH_MAX`=1 `ENEMY_DAMAGE`=1 `IMMUNITY_PERIOD`=0 `HEALTH_DISPLAY_FUNCTION` | La salud de cada vida, lo que le quita un toque, los frames que está a salvo después de un toque, y la función que dibuja la salud |
| `BULLET` | ver más abajo | Permite disparar al héroe |

Los argumentos de `BULLET`:

| Argumento | Qué es |
|---|---|
| **`SPRITE`** | El sprite de la bala, de 1x1 celdas |
| **`DX`** **`DY`** | Píxeles que se mueve cada vez |
| **`DELAY`** | Frames entre dos movimientos |
| **`MAX_BULLETS`** | Cuántas balas puede haber como mucho en la pantalla a la vez |
| **`RELOAD_DELAY`** | Frames entre dos disparos |
| `SPRITE_FRAME_UP`=0 `SPRITE_FRAME_DOWN`=0 `SPRITE_FRAME_LEFT`=0 `SPRITE_FRAME_RIGHT`=0 | El frame del sprite para cada dirección |
| `INITIALLY_ENABLED`=1 | `0`, siempre con un `WEAPON_ITEM`: el héroe no puede disparar hasta que coge ese objeto |
| `WEAPON_ITEM` | El objeto que es el arma, con `INITIALLY_ENABLED=0` |
| `AUTOFIRE`=0 | `1`: sigue disparando mientras se mantiene pulsada la tecla de fuego |
| `COLOR` | El color de las balas, un nombre `INK_*` |

## RULE

Ver [Reglas](11-RULES.md).

| Directiva | Valor | Qué hace |
|---|---|---|
| `SCREEN` | **nombre**, o **`__EVENTS__`** | La pantalla de la regla. `__EVENTS__`: la regla es para los eventos de todo el juego |
| `WHEN` | **`ENTER_SCREEN`**, **`EXIT_SCREEN`** o **`GAME_LOOP`** | Cuándo comprobarla. No se usa con `__EVENTS__` |
| `CHECK` | una condición | Una condición. Tienen que cumplirse todas las de una regla. Si no hay ninguna, la regla se ejecuta siempre |
| `DO` | una acción | Qué hacer. Al menos una; se ejecutan en orden |

### Condiciones (CHECK)

| Condición | Valor | Se cumple cuando |
|---|---|---|
| `GAME_FLAG_IS_SET`, `GAME_FLAG_IS_RESET` | flag | El [flag del juego](#flags-y-eventos) está activado, o desactivado |
| `LOOP_FLAG_IS_SET`, `LOOP_FLAG_IS_RESET` | flag | El [flag del bucle](#flags-y-eventos) está activado, o desactivado |
| `USER_FLAG_IS_SET`, `USER_FLAG_IS_RESET` | flag | El flag tuyo está activado, o desactivado |
| `SCREEN_FLAG_IS_SET`, `SCREEN_FLAG_IS_RESET` | flag | El flag de esta pantalla está activado, o desactivado |
| `HERO_OVER_HOTZONE` | hotzone | El héroe está encima de la hotzone, y la hotzone está activa |
| `ITEM_IS_OWNED`, `ITEM_IS_NOT_OWNED` | `INVENTORY_ITEM_<NAME>` | El héroe lleva el objeto, o no lo lleva |
| `LIVES_EQUAL`, `LIVES_MORE_THAN`, `LIVES_LESS_THAN` | número | El héroe tiene ese número de vidas, más, o menos |
| `ENEMIES_ALIVE_EQUAL`, `ENEMIES_ALIVE_MORE_THAN`, `ENEMIES_ALIVE_LESS_THAN` | número | Lo mismo, para los enemigos vivos |
| `ENEMIES_KILLED_EQUAL`, `ENEMIES_KILLED_MORE_THAN`, `ENEMIES_KILLED_LESS_THAN` | número | Lo mismo, para los enemigos matados |
| `FLOW_VAR_EQUAL`, `FLOW_VAR_MORE_THAN`, `FLOW_VAR_LESS_THAN` | **`VAR_ID`** **`VALUE`** | La variable `VAR_ID` es igual a `VALUE`, mayor, o menor |
| `GAME_TIME_EQUAL`, `GAME_TIME_MORE_THAN`, `GAME_TIME_LESS_THAN` | segundos | Ha pasado ese tiempo en esta partida, más, o menos |
| `GAME_EVENT_HAPPENED` | evento | Ha ocurrido el [evento](#flags-y-eventos). Solo para `SCREEN __EVENTS__`: en las reglas de una pantalla no se cumple nunca |
| `CALL_CUSTOM_FUNCTION` | **`NAME`** `PARAM`=0 | La función tuya devuelve algo distinto de 0 |

### Acciones (DO)

| Acción | Valor | Qué hace |
|---|---|---|
| `SET_USER_FLAG`, `RESET_USER_FLAG` | flag | Activa, o desactiva, un flag tuyo |
| `SET_SCREEN_FLAG`, `RESET_SCREEN_FLAG` | **`SCREEN`** **`FLAG`** | Activa, o desactiva, un flag de una pantalla. Puede ser otra pantalla |
| `FLOW_VAR_STORE` | **`VAR_ID`** **`VALUE`** | Da un valor a una variable (de 0 a 255) |
| `FLOW_VAR_INC`, `FLOW_VAR_DEC` | **`VAR_ID`** | Suma 1 a una variable, o le resta 1 |
| `FLOW_VAR_ADD`, `FLOW_VAR_SUB` | **`VAR_ID`** **`VALUE`** | Suma `VALUE` a una variable, o se lo resta |
| `WARP_TO_SCREEN` | **`DEST_SCREEN`** `DEST_HERO_X` `DEST_HERO_Y` | Va a otra pantalla. Una coordenada (en píxeles) que no se pone no cambia |
| `END_OF_GAME` | | El jugador gana y la partida termina |
| `INC_LIVES` | número | Da vidas al héroe, hasta `MAX_LIVES` |
| `ADD_TO_INVENTORY`, `REMOVE_FROM_INVENTORY` | `INVENTORY_ITEM_<NAME>` | Da un objeto al héroe, o se lo quita |
| `ENABLE_HOTZONE`, `DISABLE_HOTZONE` | hotzone | Activa, o desactiva, una hotzone de esta pantalla. Necesita `CAN_CHANGE_STATE=1` |
| `ENABLE_BTILE`, `DISABLE_BTILE` | nombre | Muestra, o quita, un obstáculo, un decorado o un elemento dañino de esta pantalla. Necesita `CAN_CHANGE_STATE=1` |
| `ENABLE_ENEMY`, `DISABLE_ENEMY` | enemigo | Muestra, o quita, un enemigo de esta pantalla |
| `HERO_ENABLE_WEAPON`, `HERO_DISABLE_WEAPON` | | Permite, o no, que el héroe dispare |
| `PLAY_SOUND` | `SOUND_<EVENT>` | Toca el sonido de un evento de `SOUND` |
| `TRACKER_SELECT_SONG` | `TRACKER_SONG_<NAME>` | Cambia la canción |
| `TRACKER_MUSIC_START`, `TRACKER_MUSIC_STOP` | | Arranca la música, o la detiene |
| `TRACKER_PLAY_FX` | número, desde 1 | Toca un efecto de la `TRACKER_FXTABLE` |
| `CPC_SET_INK` | **`PEN`** (de 0 a 15, o `BORDER`), **`FW`** (de 0 a 26, o el nombre de un color) | (solo CPC) Cambia el color de una pluma |
| `CALL_CUSTOM_FUNCTION` | **`NAME`** `PARAM`=0 | Llama a una función tuya con ese número |

### Flags y eventos

| Flag del juego | Está activado cuando |
|---|---|
| `F_GAME_START` | Va a empezar una partida |
| `F_GAME_OVER` | El héroe ha perdido todas las vidas |
| `F_GAME_END` | El jugador ha ganado |
| `F_GAME_GOT_ALL_ITEMS` | El héroe ha tenido todos los objetos del juego a la vez |
| `F_GAME_ALL_ENEMIES_KILLED` | No hay ningún enemigo vivo en el juego (uno que está desactivado no cuenta como vivo) |

| Flag del bucle | En esta vuelta del bucle del juego |
|---|---|
| `F_LOOP_REDRAW_HERO` | Hay que volver a dibujar al héroe |
| `F_LOOP_WARP_TO_SCREEN` | El juego va a otra pantalla |
| `F_LOOP_ITEM_GRABBED` | El motor no lo activa nunca: usa el evento `E_ITEM_WAS_GRABBED` |
| `F_LOOP_PLAY_BEEPER_FX` | Hay un sonido de `PLAY_SOUND` esperando a que se toque |
| `F_LOOP_PLAY_TRACKER_FX` | Hay un efecto de `TRACKER_PLAY_FX` esperando a que se toque |

| Evento | Qué ha pasado |
|---|---|
| `E_HERO_WAS_HIT` | Algo le ha hecho daño al héroe, y todavía le queda salud. Solo con `DAMAGE_MODE` |
| `E_HERO_DIED` | El héroe ha perdido una vida, o la última |
| `E_ENEMY_WAS_HIT` | Una bala ha matado a un enemigo |
| `E_BULLET_WAS_SHOT` | El héroe ha disparado |
| `E_ITEM_WAS_GRABBED` | El héroe ha cogido un objeto |
| `E_CRUMB_WAS_GRABBED` | El héroe ha cogido un crumb |

## Colores

Ver [Color](14-COLOUR.md). Los colores son `BLACK`, `BLUE`, `RED`, `MAGENTA`, `GREEN`, `CYAN`, `YELLOW`
y `WHITE`.

| Nombre | Qué es | Dónde |
|---|---|---|
| `INK_<COLOR>` | El color de los píxeles encendidos | atributos, `COLOR` del héroe, de las balas y de los enemigos |
| `PAPER_<COLOR>` | El color de los píxeles apagados | atributos |
| `BRIGHT` | La versión brillante de los dos | atributos |
| `FLASH` | La celda parpadea | atributos |
| `FG_<COLOR>`, `BG_<COLOR>` | Otros nombres de `INK_` y `PAPER_` | `DEFAULT_BG_ATTR` y `GAMEAREA_ATTR` |
| `FG_BRIGHT_<COLOR>`, `BG_BRIGHT_<COLOR>` | Lo mismo, con `BRIGHT` | `DEFAULT_BG_ATTR` y `GAMEAREA_ATTR` |
| `<COLOR>`, `BRIGHT_<COLOR>` | El color del ZX que se cambia | `CPC_COLOR_MAP`, y el `FW` de `CPC_SET_INK` |

Un atributo son varios de ellos unidos con `|`: `INK_YELLOW | PAPER_BLUE | BRIGHT`.
