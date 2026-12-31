_[English version](../12-GAME-FUNCTIONS.md)_

# Tu propio código

[Manual](README.md) · anterior: [Reglas](11-RULES.md) · siguiente: [Sonido y música](13-SOUND.md)

Un juego se puede hacer con ficheros GDATA y muy poco código: a la mayoría de los juegos les basta con
un menú. Cuando las [reglas](11-RULES.md) no son suficientes, puedes escribir funciones en C y decirle
al motor cuándo tiene que ejecutarlas. Este capítulo explica dónde va ese código, en qué momentos puede
ejecutarlo el motor, y cómo imprimir texto, leer teclas, dibujar y esperar. Supone que sabes algo de C.

![El menú del juego del tutorial, hecho con una función del juego](../../tutorial/img/110-menu.png)

## En pocas palabras

1. Escribe una función en un fichero `.c` de `game_src/`:

   ```c
   #include "features.h"

   #include "rage1/gfx.h"
   #include "rage1/screen.h"
   #include "rage1/input.h"

   #include "game_data.h"

   gfx_print_ctx_t print_ctx = GFX_PRINT_CTX_INIT( full_screen, DEFAULT_BG_ATTR );

   void my_menu_screen( void ) {
      gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
      gfx_print_set_pos( &print_ctx, 10, 5 );
      gfx_print_string( &print_ctx, "PRESS ANY KEY TO START" );
      gfx_update();
      input_wait_nokey();
      input_wait_key();
   }
   ```

2. Dile al motor para qué es, en el `GAME_CONFIG`:

   ```
   GAME_FUNCTION	TYPE=MENU	NAME=my_menu_screen
   ```

3. Compila el juego. Se compilan todos los ficheros `.c` y `.asm` de `game_src/`; no tienes que
   ponerlos en ninguna lista.

## Los ficheros de tu código

* Tu código va en el directorio `game_src/` del juego, al lado de `game_data/`. Usa todos los ficheros
  `.c` que quieras, con los nombres que quieras. También valen los ficheros `.asm`, para ensamblador.
* En las máquinas de 128K, algunas funciones pueden ir en directorios `game_src/codeset_0/`,
  `codeset_1/`... para ahorrar memoria principal. Ver [Funciones en otro banco de
  memoria](#funciones-en-otro-banco-de-memoria).

Empieza cada fichero `.c` con estas líneas, en este orden:

| Línea | Para qué |
|---|---|
| `#include "features.h"` | Lo que usa el juego, y su máquina. Tiene que ser el primero de RAGE1, porque los demás lo miran |
| `#include "rage1/<name>.h"` | Las partes del motor que usas (ver [la tabla](#las-partes-del-motor-que-puedes-usar)) |
| `#include "game_data.h"` | Los nombres que ha creado `datagen`, la herramienta que lee tus ficheros GDATA, a partir de ellos |

`game_data.h` te da, entre otras cosas:

| Nombre | Qué es |
|---|---|
| `DEFAULT_BG_ATTR` | Los colores del fondo, del `GAME_CONFIG` |
| `BTILE_<NAME>` | Cada BTile, para dibujarlo (el nombre en mayúsculas: `BTILE_TABLE`) |
| `INVENTORY_ITEM_<NAME>` | Cada objeto |
| `SOUND_<EVENT>` | Cada sonido de tus líneas `SOUND` |
| `TRACKER_SONG_<NAME>`, `TRACKER_IN_GAME_SONG` | Las canciones |
| `game_area`, `lives_area`, `inventory_area`, `title_area`, `debug_area` | Rectángulos con las zonas de la pantalla que has definido. `inventory_area` solo está si el juego tiene objetos, y `title_area` si alguna pantalla tiene título |
| `GAME_AREA_TOP`, `GAME_AREA_LEFT`, `GAME_AREA_BOTTOM`, `GAME_AREA_RIGHT`... | Lo mismo, como números. Hay los mismos cuatro para cada zona |
| `MAP_NUM_SCREENS`, `MAP_INITIAL_SCREEN` | Cuántas pantallas hay, y el número de la primera |
| `GAME_NUM_TOTAL_ENEMIES` | Cuántos enemigos tiene todo el juego |

Después de un build puedes leerlo, en `build/generated/game_data.h`.

## GAME_FUNCTION: decirle al motor que ejecute una función

`GAME_FUNCTION` va en el `GAME_CONFIG`, una línea para cada función:

```
	GAME_FUNCTION	TYPE=MENU		NAME=my_menu_screen
	GAME_FUNCTION	TYPE=INTRO		NAME=my_intro_screen
	GAME_FUNCTION	TYPE=GAME_END		NAME=my_game_end_screen
	GAME_FUNCTION	TYPE=GAME_OVER		NAME=my_game_over_screen
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `TYPE` | sí | Cuándo la ejecuta el motor: uno de los de la tabla de abajo |
| `NAME` | sí | El nombre de la función C |
| `CODESET` | no | `home` (por defecto), o el número de un codeset. Ver [Funciones en otro banco de memoria](#funciones-en-otro-banco-de-memoria) |

Todas se escriben igual: no reciben nada y no devuelven nada.

```c
void my_function( void ) {
   ...
}
```

| `TYPE` | Cuándo se ejecuta |
|---|---|
| `USER_INIT` | Una vez, cuando ha terminado de cargar el programa |
| `MENU` | Al principio, y otra vez después de cada partida |
| `INTRO` | Después del menú, antes de la partida |
| `USER_GAME_INIT` | Al empezar cada partida, justo antes de la primera vuelta del bucle del juego |
| `USER_GAME_LOOP` | En cada vuelta del bucle del juego |
| `GAME_END` | Cuando se gana la partida (la acción `END_OF_GAME` de una regla) |
| `GAME_OVER` | Cuando el héroe ha perdido su última vida |
| `USER_CELLS_LOADED` | (solo `zx128` y `cpc6128`) Cada vez que se dibuja una pantalla: ver [Cambiar las celdas de una pantalla](#cambiar-las-celdas-de-una-pantalla) |
| `CUSTOM` | Nunca: la llamas tú desde tu código. Ver [Funciones en otro banco de memoria](#funciones-en-otro-banco-de-memoria) |

Ninguna es obligatoria. Pon una función para cada tipo; si pones dos, cuenta la última. `CUSTOM` es la
excepción: usa todas las que quieras.

Esta es la vida del programa:

```
USER_INIT
repeat for ever:
    MENU
    INTRO
    lives, inventory, flags... go back to the start; the IN_GAME_SONG starts, if there is one
    USER_GAME_INIT
    game loop, with USER_GAME_LOOP in each turn
    the music stops
    GAME_END or GAME_OVER
```

### Un menú

El menú tiene dos trabajos: esperar a que el jugador quiera empezar, y decir con qué juega. El teclado
(Q, A, O, P y la barra espaciadora) se elige solo cuando arranca el programa, así que un juego que solo
usa el teclado no necesita más que la función de [En pocas palabras](#en-pocas-palabras). Este es un
menú en el que se puede elegir. Necesita también `rage1/controller.h` y `rage1/game_state.h`:

```c
void my_menu_screen( void ) {
   uint16_t key;

   gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
   gfx_print_set_pos( &print_ctx, 10, 9 );
   gfx_print_string( &print_ctx, "1: KEYBOARD" );
   gfx_print_set_pos( &print_ctx, 11, 9 );
   gfx_print_string( &print_ctx, "2: KEMPSTON" );
   gfx_update();
   do {
      input_wait_nokey();
      key = input_capture_scancode();
      if ( key == INPUT_KEY_1 ) game_state.controller.type = CTRL_TYPE_KEYBOARD;
      if ( key == INPUT_KEY_2 ) game_state.controller.type = CTRL_TYPE_KEMPSTON;
   } while ( key != INPUT_KEY_1 && key != INPUT_KEY_2 );
}
```

`input_capture_scancode()` espera a que se pulse una tecla y te dice cuál ha sido. En el ZX necesita una
línea en **un** fichero de tu `game_src/` (vale un fichero que solo tenga esta línea), y no puede estar
en ningún otro:

```c
#include "rage1/input_capture_scancode.h"
```

Lo que puede usar el jugador:

| Valor de `game_state.controller.type` | ZX | CPC |
|---|---|---|
| `CTRL_TYPE_KEYBOARD` | sí | sí |
| `CTRL_TYPE_KEMPSTON` | sí | no |
| `CTRL_TYPE_SINCLAIR1` | sí | no |
| `CTRL_TYPE_JOY1`, `CTRL_TYPE_JOY2` | no | sí, los dos joysticks de la máquina |

Un valor que no tiene la máquina no compila. `games/default` tiene un menú para las dos máquinas: la
parte que es distinta está en `menu_controllers.h`, con una versión en `game_src/` y otra en
`cpc464/game_src/`.

### Dejar que el jugador elija las teclas

Pide una tecla, y guárdala en `game_state.controller.keys`: `up`, `down`, `left`, `right` y `fire`.

```c
gfx_print_set_pos( &print_ctx, 19, 6 );
gfx_print_string( &print_ctx, "KEY UP:   " );
gfx_update();
input_wait_nokey();
game_state.controller.keys.up = input_capture_scancode();
```

y lo mismo para las otras cuatro. El `input_wait_nokey()` de antes de cada una espera a que el jugador
suelte la última tecla: sin él, se toma la misma tecla cinco veces. La tecla Y es la pausa del juego,
así que no dejes que el jugador la elija.

### Intro, final del juego y fin de partida

Son funciones que muestran una pantalla y esperan una tecla:

```c
void my_game_over_screen( void ) {
   gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
   gfx_print_string( &print_ctx, "\x10\x02\x16\x09\x0b" "GAME OVER" );
   gfx_update();
   audio_sfx_play( SOUND_GAME_OVER );
   input_wait_nokey();
   input_wait_key();
}
```

* Si el menú o la intro llenan toda la pantalla, bórrala al final. El motor dibuja la zona de juego,
  las vidas, el inventario y el título, y nada más: el resto de la pantalla se queda como lo dejaste.
  Ese es también el sitio para dibujar un marco alrededor del juego.
* En `GAME_END` y `GAME_OVER` la última pantalla de la partida sigue ahí, así que puedes poner un
  recuadro en el centro y dejar el resto.

### USER_INIT y USER_GAME_INIT: prepararlo todo

Usa `USER_INIT` para lo que se hace una sola vez, y `USER_GAME_INIT` para poner tus propias variables
como tienen que estar cuando empieza una partida. No dibujes en la zona de juego en `USER_GAME_INIT`: la
primera pantalla se dibuja después, encima.

### USER_GAME_LOOP: algo en cada vuelta

Se ejecuta hasta 50 veces por segundo, después de las reglas de eventos y antes de que se dibuje. Haz
que sea muy corta, o todo el juego irá más lento. Cuando solo la necesitas de vez en cuando, sal
enseguida:

```c
void my_game_loop( void ) {
   // go on only in frames 0 and 32 of each second
   if ( current_time.frame & 31 )
      return;
   gfx_set_border( rand() & 7 );
}
```

`current_time` está en `rage1/interrupts.h`. Para algo en una sola pantalla, o para cuando pasa algo,
una regla que llama a una función es mejor que `USER_GAME_LOOP`.

## Funciones llamadas desde las reglas

Una regla puede llamar a una función tuya para comprobar algo, o para hacer algo:

```
	CHECK	CALL_CUSTOM_FUNCTION NAME=toys_carried PARAM=3
```

```
	DO	CALL_CUSTOM_FUNCTION NAME=show_message PARAM=2
```

No necesitas una línea `GAME_FUNCTION` para ellas.

| En la regla | La función en C |
|---|---|
| `CHECK`, con `PARAM` o sin él | `uint8_t toys_carried( uint8_t param )`: devuelve 0 para falso, cualquier otro número para verdadero |
| `DO`, con `PARAM` o sin él | `void show_message( uint8_t param )` |

Esta es del juego del tutorial. Cuenta los objetos que tiene el héroe:

```c
uint8_t toys_carried( uint8_t param ) {
   uint16_t items = game_state.inventory.owned_items;
   uint8_t n = 0;
   while ( items ) {
      n += items & 1;
      items >>= 1;
   }
   return ( n >= param );
}
```

* `PARAM` es un número de 0 a 255 (0 si no lo pones). Con él, una función hace varios
  trabajos: `show_message` muestra el mensaje 1 o el mensaje 2.
* `game_data.h` declara estas funciones. Si la tuya no es como en la tabla, el compilador se queja,
  también cuando no usa `param`.
* La misma función no puede estar en un `CHECK` y en un `DO`.
* Tienen que estar en `game_src/`, no en un codeset.

Hay otras dos clases de funciones que puede llamar el motor: la acción de un [crumb](10-ITEMS.md), y la
que dibuja la salud del [héroe](08-HERO.md).

## Imprimir texto

Para imprimir necesitas un *contexto*: guarda el rectángulo donde va el texto, la posición y los
colores.

```c
#include "rage1/gfx.h"
#include "rage1/screen.h"

gfx_print_ctx_t print_ctx = GFX_PRINT_CTX_INIT( full_screen, DEFAULT_BG_ATTR );
```

`full_screen` es un rectángulo con toda la pantalla. Las zonas de tu juego también son rectángulos
(`game_area`, `lives_area`...), y puedes hacer los tuyos: fila, columna, ancho y alto, en *celdas* (una
celda es un cuadrado de 8x8 píxeles, el tamaño de una letra).

```c
gfx_rect_t message_box = { 22, 10, 12, 2 };
gfx_print_ctx_t message_ctx = GFX_PRINT_CTX_INIT( message_box, DEFAULT_BG_ATTR );
```

Después, dentro de una función:

```c
gfx_print_set_pos( &message_ctx, 0, 0 );
gfx_print_string( &message_ctx, "HELLO" );
gfx_update();
```

* La posición es la fila y la columna **dentro del rectángulo**: 0, 0 es su esquina superior izquierda.
* Da una posición antes de imprimir por primera vez, y otra vez después de `gfx_print_set_clip()`.
* Lo que no cabe en el rectángulo no se ve. El texto no sigue en la línea siguiente, y la pantalla no
  se desplaza.
* **No se ve nada hasta que llamas a `gfx_update()`.** Es así para todo lo que dibujas. Durante la
  partida lo llama el motor en cada vuelta, así que una función llamada por una regla no tiene que
  hacerlo.
* Para borrar, limpia el rectángulo:

  ```c
  gfx_clear_rect( &message_box, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
  ```

### Posición y color dentro del texto

Algunos códigos dentro del texto cambian la posición y los colores, para que no tengas que escribir una
línea de código para cada cosa:

| En el texto | Qué hace |
|---|---|
| `\x16` fila columna | Va a esa fila y esa columna del rectángulo |
| `\x10` n | Color de la tinta, de 0 a 7: negro, azul, rojo, magenta, verde, cian, amarillo, blanco |
| `\x13` n | Brillo: 1 activado, 0 desactivado |
| `\r` | Va al principio de la fila siguiente |

Cada número se escribe con `\x` y dos dígitos hexadecimales: la fila 11 es `\x0b`.

```c
gfx_print_string( &print_ctx, "\x10\x06\x16\x05\x0b" "TIDY UP!" );
```

Esto es: tinta 6 (amarillo), fila 5, columna 11, y el texto. No uses otros códigos por debajo de 32.

* **Cierra las comillas después de los códigos** y vuelve a abrirlas para el texto, como arriba. En
  `"\x0bBALL"` el lenguaje C toma la B y la A como más dígitos del número.
* El color se queda en el contexto para los textos siguientes, hasta que lo cambias.
* En el CPC, `\x10` y `\x13` no hacen nada: todo el texto tiene los colores de `DEFAULT_BG_ATTR`. No
  hacen ningún daño, así que el mismo texto vale para las dos máquinas.

Para hacer un color en C, usa `INK_...`, `PAPER_...` y `BRIGHT` (`INK_YELLOW | PAPER_BLACK | BRIGHT`),
como en los ficheros GDATA. Están en `rage1/platform.h`.

### Imprimir un número

Primero conviértelo en letras. Para un número de 0 a 255:

```c
void print_number( uint8_t n ) {
   static char number[ 4 ];
   number[ 0 ] = '0' + n / 100;
   number[ 1 ] = '0' + ( n / 10 ) % 10;
   number[ 2 ] = '0' + n % 10;
   number[ 3 ] = 0;
   gfx_print_string( &print_ctx, number );
}
```

## Teclas y esperas

Están en `rage1/input.h` y son iguales en las dos máquinas.

| Función | Qué hace |
|---|---|
| `input_wait_key()` | Espera hasta que se pulsa una tecla |
| `input_wait_nokey()` | Espera hasta que no hay ninguna tecla pulsada |
| `input_capture_scancode()` | Espera a que se pulse una tecla y la devuelve |
| `input_key_pressed( INPUT_KEY_M )` | Verdadero si esa tecla está pulsada ahora |
| `input_pause( 500 )` | Espera esas milésimas de segundo (500 es medio segundo), o menos si se pulsa una tecla |

Las teclas son de `INPUT_KEY_0` a `INPUT_KEY_9`, de `INPUT_KEY_A` a `INPUT_KEY_Z`, `INPUT_KEY_SPACE` e
`INPUT_KEY_ENTER`.

* Para esperar una tecla nueva, llama a `input_wait_nokey()` y después a `input_wait_key()`. Si no, la
  tecla que el jugador tiene pulsada todavía desde la pantalla anterior acaba la espera en el acto.
* En el CPC, `input_key_pressed()` mira la última lectura del teclado. El bucle del juego hace una en
  cada vuelta. En un bucle tuyo (en el menú, por ejemplo) llama antes a `input_scan()`; en el ZX no hace
  nada.
* `input_pause( 0 )` no es lo mismo en las dos máquinas: no lo uses.

Lo que está haciendo el jugador ahora mismo, con teclas o con un joystick, está en
`game_state.controller.state`:

```c
if ( game_state.controller.state & INPUT_STATE_FIRE )
   show_message( 1 );
```

`INPUT_STATE_UP`, `INPUT_STATE_DOWN`, `INPUT_STATE_LEFT`, `INPUT_STATE_RIGHT` e `INPUT_STATE_FIRE`.

## Dibujar un BTile

```c
#include "rage1/btile.h"

btile_draw( 14, 10, BTILE_TABLE, TT_DECORATION, &full_screen );
gfx_update();
```

| Argumento | Qué es |
|---|---|
| 1, 2 | Fila y columna de la pantalla, en celdas |
| 3 | `BTILE_` y el nombre del BTile en mayúsculas |
| 4 | Qué es para el héroe: `TT_DECORATION` (nada) o `TT_OBSTACLE` (no puede pasar por encima) |
| 5 | El rectángulo donde se dibuja: lo que cae fuera no se dibuja |

`btile_remove( 14, 10, BTILE_TABLE )` lo borra.

* Cuando el héroe va a otra pantalla, la zona de juego se dibuja desde el principio, y lo que has
  dibujado ahí se pierde. Para cosas del decorado que aparecen y desaparecen es mejor usar las reglas
  (`ENABLE_BTILE`): el motor las recuerda.
* En las máquinas de 128K solo tienen un nombre `BTILE_...` los BTiles que están siempre en memoria: los
  de los objetos, los crumbs y las vidas, y los que pones en el dataset `home` ([BTiles](05-BTILES.md)).

## Tocar un sonido

```c
#include "rage1/audio.h"

audio_sfx_play( SOUND_GAME_WON );
```

[Sonido y música](13-SOUND.md) explica los nombres, y también la música.

## Las partes del motor que puedes usar

Todo lo que el juego sabe de sí mismo está en `game_state` (en `rage1/game_state.h`). Puedes leerlo
todo. Escribe solo donde la tabla dice cómo.

| Qué | Dónde |
|---|---|
| Número de la pantalla actual | `game_state.current_screen` (se numeran desde 0, en el orden en que se leen) |
| Posición del héroe, en píxeles | `game_state.hero.position.x.part.integer`, `game_state.hero.position.y.part.integer` |
| Mover al héroe | `hero_set_position_x( &game_state.hero, 120 )`, `hero_set_position_y( &game_state.hero, 88 )` (`rage1/hero.h`) |
| Vidas | `game_state.hero.health.num_lives`. Si las cambias, llama a `hero_update_lives_display()` (`rage1/hero.h`; el juego necesita una `LIVES_AREA`) |
| ¿Puede disparar el héroe? | `SET_HERO_FLAG( game_state.hero, F_HERO_CAN_SHOOT )`, `RESET_HERO_FLAG( ... )` |
| ¿Tiene el héroe un objeto? | `INVENTORY_HAS_ITEM( &game_state.inventory, INVENTORY_ITEM_BALL )` |
| Dar un objeto | `inventory_add_item( &game_state.inventory, INVENTORY_ITEM_BALL )`, y después `inventory_show()` (`rage1/inventory.h`) |
| Quitar un objeto | `REMOVE_FROM_INVENTORY( &game_state.inventory, INVENTORY_ITEM_BALL )`, y después `inventory_show()` |
| Enemigos | `game_state.enemies_alive`, `game_state.enemies_killed`: solo para leer |
| Flags del juego | `GET_GAME_FLAG( F_GAME_GOT_ALL_ITEMS )` |
| Ganar o perder la partida | `SET_GAME_FLAG( F_GAME_END )`, `SET_GAME_FLAG( F_GAME_OVER )` |
| Tus flags de usuario | `GET_USER_FLAG( 0x01 )`, `SET_USER_FLAG( 0x01 )`, `RESET_USER_FLAG( 0x01 )` |
| Eventos de esta vuelta | `GET_GAME_EVENT( E_ENEMY_WAS_HIT )`, en `USER_GAME_LOOP` |
| Variables de flujo | `all_flow_vars[ 0 ]` (`rage1/game_state.h`), si alguna regla las usa |
| Segundos desde que empezó la partida | `game_state.game_time`, si alguna regla usa una condición `GAME_TIME_...` |
| Reloj del programa | `current_time.sec`, `current_time.frame` (de 0 a 49) (`rage1/interrupts.h`) |
| Un número al azar | `rand()` (`<stdlib.h>`): una serie nueva en cada partida |
| Color del borde | `gfx_set_border( GFX_BLUE )` (de 0 a 7: de `GFX_BLACK` a `GFX_WHITE`) |
| Tamaño de la pantalla en celdas | `GFX_SCREEN_COLS`, `GFX_SCREEN_ROWS` |

Un ejemplo, una acción para una regla que da vidas:

```c
void give_lives( uint8_t param ) {
   game_state.hero.health.num_lives += param;
   hero_update_lives_display();
}
```

Para ir a otra pantalla desde tu código, pídelo como hacen las reglas. El cambio se hace cuando se han
ejecutado las reglas `GAME_LOOP` de la pantalla, en esta vuelta o en la siguiente:

```c
game_state.warp_next_screen.num_screen = 2;
game_state.warp_next_screen.hero_x = 120;
game_state.warp_next_screen.hero_y = 88;
SET_LOOP_FLAG( F_LOOP_WARP_TO_SCREEN );
```

## CUSTOM_STATE_DATA: tus propios datos

Puedes guardar tus datos en variables tuyas, como en cualquier programa en C. `CUSTOM_STATE_DATA`, en
el `GAME_CONFIG`, te da unos bytes más, dentro de `game_state`:

```
	CUSTOM_STATE_DATA	SIZE=1
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `SIZE` | sí | Cuántos bytes |

```c
void count_game( void ) {
   game_state.custom_data[ 0 ]++;
}
```

* Son bytes, de `custom_data[ 0 ]` a `custom_data[ CUSTOM_STATE_DATA_SIZE - 1 ]`.
* Son 0 cuando ha terminado de cargar el programa, y **el motor no los cambia nunca**, ni siquiera
  cuando empieza otra partida. Así que sirven para un récord, o para el número de partidas jugadas. Si
  tienen que empezar de nuevo en cada partida, hazlo en `USER_GAME_INIT`.
* Sirven para pasar datos entre las funciones de un codeset y el resto del programa, que no pueden ver
  las variables del otro.

## Funciones en otro banco de memoria

En `zx128` y `cpc6128` puedes sacar funciones de la memoria principal. Pon el fichero en
`game_src/codeset_0/`, y dilo en la línea de la función:

```
	GAME_FUNCTION	TYPE=USER_GAME_INIT	NAME=count_game		CODESET=0
```

* En `zx128` hay un codeset, el 0. En `cpc6128` hay tres: 0, 1 y 2.
* En `zx48` y `cpc464` no hay bancos: la función va en el programa principal, y los mismos ficheros
  valen para todas las máquinas.
* Una función de un codeset **no puede dibujar ni imprimir**, y no puede llamar a las funciones del
  motor ni a las del programa principal. Llega a los datos del juego de otra manera: este es el fichero
  entero del juego del tutorial.

  ```c
  #include "features.h"

  #include "rage1/codeset.h"
  #include "rage1/game_state.h"

  extern struct codeset_assets_s all_codeset_assets;

  void count_game( void ) {
     all_codeset_assets.game_state->custom_data[ 0 ]++;
  }
  ```

* Así que los menús, las intros y las pantallas finales no pueden ir en un codeset. Un cálculo largo,
  sí.
* `TYPE=CUSTOM` es para una función de un codeset que quieres llamar tú mismo, desde el programa
  principal. No recibe ni devuelve nada. Si es `void my_sums( void )`:

  ```c
  #include "game_data.h"

  void do_my_sums( uint8_t param ) {
     CALL_CODESET_FUNCTION_MY_SUMS();
  }
  ```

  `do_my_sums` está en `game_src/`, así que puede llamarla una regla: así es como llega una regla a una
  función de un codeset.

[Memoria](16-MEMORY.md) dice cuándo merece la pena, y [CODESET-TIPS.md](../../design/CODESET-TIPS.md)
(en inglés) tiene más consejos.

## Cambiar las celdas de una pantalla

`TYPE=USER_CELLS_LOADED` es para un caso especial: se ejecuta cada vez que se dibuja una pantalla,
cuando sus celdas de fondo están en memoria y antes de que se vean, para que puedas cambiarlas. Un
juego puede, por ejemplo, dibujar una habitación con otros colores en el CPC.

* Solo en `zx128` y `cpc6128`, y solo con `SCREEN_STORE CELLMAP` ([Memoria](16-MEMORY.md)).
* La función no puede estar en un codeset.
* Las funciones para encontrar las celdas están en `rage1/cell_map.h`.

Ver [Color](14-COLOUR.md) y [COLOUR-THEMES.md](../../design/COLOUR-THEMES.md); el juego de demostración
es `games/colour_themes`.

## Un solo código para el ZX y el CPC

Lo que hay en este capítulo funciona en las dos máquinas, salvo que se diga otra cosa. Tres reglas:

* Usa las funciones del motor, no las de la máquina: `gfx_set_border()`, `input_wait_key()`,
  `audio_sfx_play()`. Incluye `rage1/platform.h`, no las cabeceras del ZX (`<arch/zx.h>`).
* Si un trozo es distinto, mira qué máquina es:

  ```c
  #if defined( BUILD_FEATURE_PLATFORM_CPC464 ) || defined( BUILD_FEATURE_PLATFORM_CPC6128 )
     // for the CPC
  #else
     // for the ZX
  #endif
  ```

  También hay `BUILD_FEATURE_PLATFORM_ZX48` y `BUILD_FEATURE_PLATFORM_ZX128`.
* Si es distinto un fichero entero, pon la otra versión en el directorio de la máquina, con el mismo
  nombre: `cpc464/game_src/menu_controllers.h` sustituye a `game_src/menu_controllers.h`.

[El Amstrad CPC](17-CPC.md) explica lo demás. Recuerda que el CPC tiene 20, 40 u 80 columnas, según su
modo de vídeo.

## Código rápido para una máquina lenta

El procesador Z80 de estas máquinas hace una cosa cada vez, con números de 8 bits, y despacio. Lo que
más ayuda:

* Usa `uint8_t` para todo lo que quepa de 0 a 255, y números sin signo.
* En funciones largas, haz `static` las variables locales. Dales su valor en una línea aparte, no donde
  las declaras: `static uint8_t i; i = 0;`.
* Pasa pocos argumentos a una función. Si solo tiene uno, añade `__z88dk_fastcall` después de los
  paréntesis.
* Cuenta hacia atrás: `while ( i-- ) { ... }`.
* No multipliques ni dividas dentro de un bucle, y no uses `float`.
* No pidas memoria con `malloc()`. Usa variables de tamaño fijo.

[OPTIMIZATIONS.md](../../design/OPTIMIZATIONS.md) explica por qué, con más casos.

## Errores frecuentes

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `GAME_FUNCTION: <file>, line N: Invalid game function type: x` | El `TYPE` no existe | Usa uno de los de la tabla |
| `GAME_FUNCTION: ... TYPE=CRUMB_ACTION is not a game function type...` | La función de un crumb se declara de otra manera | Usa `ACTION_FUNCTION` en su `CRUMB_TYPE`: [Objetos y crumbs](10-ITEMS.md) |
| `CODESET: <file>, line N: invalid CODESET '1', it must be 'home' or in range 0..0` | La máquina no tiene ese codeset | Usa un número que tenga |
| `GAME_FUNCTION: TYPE=USER_CELLS_LOADED can only be used on zx128 and cpc6128...` | Las otras máquinas dibujan las celdas de otra manera | Pon la línea en el directorio de esas máquinas |
| `Syntax error: ... 'CUSTOM_STATE_DATA' not recognized (GAME_CONFIG section)` | Falta el `SIZE` | `CUSTOM_STATE_DATA SIZE=<bytes>` |
| `GAME_FUNCTION: ... unknown argument FILE`, o `PARAM` | Los juegos y ejemplos antiguos pueden tenerlos, pero nunca se usaron. El build compila todos los ficheros de `game_src/`, y `PARAM` es para el `CALL_CUSTOM_FUNCTION` de una [regla](#funciones-llamadas-desde-las-reglas) | Quítalos |
| `CALL_CUSTOM_FUNCTION: function 'x' is used in a CHECK and in a DO...` | La de un `CHECK` devuelve un valor, y la de un `DO` no | Escribe dos funciones |
| `undefined symbol: _my_menu_screen` cuando se enlaza el programa | No hay ninguna función con el `NAME` de la línea, o su fichero no está en `game_src/` | Comprueba el nombre y el sitio |
| `undefined symbol: _input_capture_scancode` (ZX) | Ningún fichero incluye `rage1/input_capture_scancode.h` | Añade la línea a un fichero |
| Has impreso algo y no hay nada en la pantalla | No hay un `gfx_update()`, o no hay una posición antes del primer texto | Añádelos |
| Salen letras raras, o falta el principio de un texto | El lenguaje C ha tomado letras como dígitos de un código `\x` | Cierra las comillas después de los códigos |
| La pantalla que va después del menú pasa en el acto | La tecla del menú sigue pulsada | `input_wait_nokey()` antes de `input_wait_key()` |
| Las teclas que ha elegido el jugador son todas la misma | Lo mismo | Lo mismo |
| Desaparece un mensaje de la zona de juego | La pantalla se ha vuelto a dibujar | Usa para los mensajes una zona que esté fuera de la zona de juego |
| El juego va lento desde que escribiste una función | `USER_GAME_LOOP`, o una regla `GAME_LOOP`, hace demasiado | Hazlo con menos frecuencia, o en trozos más pequeños |

## Ver también

* `games/minimal`: el menú más corto. `games/default`: un menú con joysticks, teclas a elegir y música,
  y recuadros con texto
* `games/tutorial`: menú, intro, los dos finales, funciones para las reglas, y una en un codeset
* `games/colour_themes`: un menú que cambia los colores del juego
* `games/damage_mode`: una función que dibuja la salud del héroe
* [Reglas](11-RULES.md), [Sonido y música](13-SOUND.md), [Memoria](16-MEMORY.md), [El Amstrad
  CPC](17-CPC.md)
* [CODESET-TIPS.md](../../design/CODESET-TIPS.md), [OPTIMIZATIONS.md](../../design/OPTIMIZATIONS.md)
