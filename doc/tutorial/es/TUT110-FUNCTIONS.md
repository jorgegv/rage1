_[English version](../TUT110-FUNCTIONS.md)_

# Implementar funciones especiales del juego

Hasta ahora hemos construido todo el juego con ficheros de datos: gráficos,
pantallas, enemigos, objetos y reglas.  Así es como debe ser con RAGE1:
cuanto menos código, mejor.  Pero algunas cosas se escriben mejor en C: el
menú y las demás pantallas alrededor de la partida, y esos trozos de lógica
del juego que las reglas no pueden expresar.  En este capítulo escribimos
nuestro primer código en C.  No te preocupes si nunca has escrito C: las
funciones son cortas, y puedes copiarlas del juego del tutorial y
cambiarlas.

Hay dos formas de que nuestro código entre en el juego:

- **Funciones de juego** (game functions): el motor las llama en momentos
  fijos del juego, p. ej. para mostrar el menú, o cuando se acaba la
  partida.  Las declaramos en `Game.gdata`.

- **Funciones personalizadas** (custom functions): nuestras propias
  condiciones y acciones, a las que llaman las flow rules.  Las declaran
  las reglas.

Todo nuestro código va en el directorio `game_src` del juego: el build
compila todos los ficheros `.c` (C) y `.asm` (ensamblador) que haya en él,
se llamen como se llamen.

## Copiar los ficheros

El código de este capítulo, y las reglas que lo usan, están en el juego del
tutorial.  Cópialos, y borra el `menu.c` de la plantilla (su función de
menú está ahora en `game_functions.c`, ver más abajo).  En el directorio
del juego, teclea:

```
cp rage1/games/tutorial/game_data/game_config/Game.gdata game_data/game_config/
cp rage1/games/tutorial/game_src/game_functions.c game_src/
cp rage1/games/tutorial/game_src/custom_functions.c game_src/
mkdir game_src/codeset_0
cp rage1/games/tutorial/game_src/codeset_0/stats.c game_src/codeset_0/
cp rage1/games/tutorial/game_data/flow/Bedroom.gdata game_data/flow/
rm game_src/menu.c
```

El nuevo `Game.gdata` es el nuestro con las nuevas líneas `GAME_FUNCTION`
y `CUSTOM_STATE_DATA`, y algunos comentarios.  El fichero de flow del
dormitorio es el nuestro con la regla que le borramos en el [capítulo
10](TUT100-RULES.md) al final.  Y una regla más va en un fichero nuevo,
que escribimos más abajo.  Vamos a verlo todo, paso a paso.

## La vida de un juego

Esto es lo que hace un juego RAGE1 desde que termina de cargar, y dónde
llama a cada función de juego (los nombres `TYPE` se explican más abajo):

```
USER_INIT                       once, when the game has just loaded
repeat forever:
    MENU                        the main menu
    INTRO                       the introduction, before the game starts
    USER_GAME_INIT              once at the start of each game
    the game loop, until the game is won or lost:
        ...move the hero and the enemies, check the rules...
        USER_GAME_LOOP          once in every game loop
    GAME_END (won) or GAME_OVER (lost)
```

Todas son opcionales: si el juego no declara una función de algún tipo, el
motor simplemente no hace nada en ese punto.

## El menú, la intro y las pantallas de final

Las funciones de juego se declaran con líneas `GAME_FUNCTION` en
`game_data/game_config/Game.gdata`.  Estas son las de nuestro juego:

```
	// game functions: the menu, intro, game end and game over screens are
	// in game_src/game_functions.c; count_game is in game_src/codeset_0/
	// (CODESET=0: a memory bank on 128K, the main program on 48K)
	GAME_FUNCTION	TYPE=MENU		NAME=my_menu_screen
	GAME_FUNCTION	TYPE=INTRO		NAME=my_intro_screen
	GAME_FUNCTION	TYPE=GAME_END		NAME=my_game_end_screen
	GAME_FUNCTION	TYPE=GAME_OVER		NAME=my_game_over_screen
	GAME_FUNCTION	TYPE=USER_GAME_INIT	NAME=count_game		CODESET=0
```

`TYPE` es el momento en que se llama a la función, y `NAME` es el nombre de
la función en C.  Una función de juego no recibe argumentos ni devuelve
nada: `void my_function( void )`.  Trabaja con la variable global
`game_state`, donde el motor guarda el estado del juego.  La sección
"GAME_CONFIG data" de [DATAGEN.md](../../design/DATAGEN.md) describe todos los
tipos.

¿Te acuerdas del fichero `menu.c` que creó `make new-game` en el [capítulo
2](TUT020-SKELETON.md), con una función `my_menu_screen` y su línea
`GAME_FUNCTION TYPE=MENU`?  Yo quería todas las pantallas del juego en el
mismo fichero, así que moví esa función a un fichero nuevo,
`game_src/game_functions.c`, y borré `menu.c` (una función no puede estar
en dos ficheros).  Este es el principio de ese fichero, y el menú:

```c
#include "features.h"

#include "rage1/gfx.h"
#include "rage1/screen.h"
#include "rage1/game_state.h"
#include "rage1/controller.h"
#include "rage1/input.h"
#include "rage1/audio.h"

#include "game_data.h"

// prints on the whole screen
gfx_print_ctx_t print_ctx = GFX_PRINT_CTX_INIT( full_screen, DEFAULT_BG_ATTR );

void clear_screen( void ) {
   gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
}

// waits until no key is pressed, and then for a key
void wait_for_key( void ) {
   gfx_update();
   input_wait_nokey();
   input_wait_key();
}

void my_menu_screen( void ) {
   clear_screen();
   gfx_print_string( &print_ctx, "\x10\x06\x16\x05\x0b" "TIDY UP!" );
   gfx_print_string( &print_ctx, "\x10\x07\x16\x09\x05" "A RAGE1 TUTORIAL GAME" );
   gfx_print_string( &print_ctx, "\x16\x0d\x07" "Q A O P: MOVE" );
   gfx_print_string( &print_ctx, "\x16\x0e\x07" "SPACE:   SHOOT" );
   gfx_print_string( &print_ctx, "\x10\x05\x16\x13\x05" "PRESS ANY KEY TO START" );
   wait_for_key();
   audio_sfx_play( SOUND_CONTROLLER_SELECTED );
   // play with the keyboard
   game_state.controller.type = CTRL_TYPE_KEYBOARD;
}
```

Algunas notas sobre él:

- `features.h` tiene que ser el primer `#include` de todos los ficheros C
  del juego, antes de las cabeceras de RAGE1 (`rage1/...`): les dice qué
  partes del motor usa nuestro juego.  `game_data.h` lo genera el build a
  partir de nuestros ficheros `.gdata`: declara todo lo que definen (aquí,
  `DEFAULT_BG_ATTR`, los colores de `Game.gdata`).

- La pantalla se dibuja con las funciones de `rage1/gfx.h`, que son las
  mismas con JSP y con SP1, en el Spectrum y en el CPC.  La cabecera
  (`engine/include/rage1/gfx.h` en RAGE1) las describe todas, y también las
  pocas diferencias entre las librerías de sprites.  `gfx_print_string`
  imprime una cadena, y algunos códigos de control dentro de ella mueven el
  cursor y cambian el color: `"\x16\x05\x0b"` va a la fila 5, columna 11
  (los números están en hexadecimal, 0x05 y 0x0b), y `"\x10\x06"`
  selecciona el color de tinta 6 (amarillo).  Las filas y las columnas se
  cuentan desde 0.

- `gfx_update()` se asegura de que todo lo que hemos dibujado está en la
  pantalla; después `input_wait_nokey()` e `input_wait_key()` esperan a
  que se suelten todas las teclas, y luego a que se pulse una.

- `audio_sfx_play()` (de `rage1/audio.h`) toca un efecto de sonido cuando
  se pulsa la tecla; veremos los sonidos en el [capítulo
  12](TUT120-SOUND.md).

- El menú tiene que elegir el control antes de terminar: nuestro juego se
  juega con el teclado (`CTRL_TYPE_KEYBOARD`).  El menú del juego de
  prueba de RAGE1 `games/default` deja que el jugador elija un joystick, o
  que redefina las teclas: échale un vistazo cuando lo necesites.

La intro y las pantallas de final y de game over son iguales: borran la
pantalla, imprimen algo de texto y esperan a que se pulse una tecla (las
pantallas de final y de game over también tocan un sonido).  Este es el
menú:

![El menú de Tidy Up!](../img/110-menu.png)

## Contar las partidas jugadas

Como pequeño extra, nuestras pantallas de final y de game over muestran
cuántas partidas se han jugado.  El contador tiene que estar en algún
sitio, y RAGE1 nos deja añadir nuestros propios bytes al estado del juego
con `CUSTOM_STATE_DATA`, en `Game.gdata`:

```
	// one byte of game_state.custom_data: the number of games played
	CUSTOM_STATE_DATA	SIZE=1
```

Ahora `game_state.custom_data[ 0 ]` es nuestro.  Empieza en 0 cuando el
juego carga, y el motor nunca lo toca.  La función que cuenta las partidas
es de tipo `USER_GAME_INIT`, así que se ejecuta al principio de cada
partida.  Es `count_game`, en `game_src/codeset_0/stats.c`:

```c
#include "features.h"

#include "rage1/codeset.h"
#include "rage1/game_state.h"

extern struct codeset_assets_s all_codeset_assets;

void count_game( void ) {
    all_codeset_assets.game_state->custom_data[ 0 ]++;
}
```

Te preguntarás por qué está en un directorio `codeset_0`, por qué su línea
`GAME_FUNCTION` tiene `CODESET=0`, y por qué llega al estado del juego de
una forma tan rara, en vez de simplemente `game_state.custom_data[ 0 ]++`.
Es una preparación para el Spectrum 128K: allí, esta función vivirá en un
banco de memoria extra, un *codeset*, que veremos en el [capítulo
16](TUT160-CODESETS.md).  En el Spectrum 48K no hay bancos de memoria, y el
build simplemente la pone en el programa principal con todo lo demás, así
que de momento puedes olvidarte de todo eso.

Las pantallas de final y de game over imprimen el contador con una pequeña
función, `print_games_played`, en `game_src/game_functions.c`.

## Nuestras propias condiciones y acciones

Las reglas del [capítulo 10](TUT100-RULES.md) pueden hacer mucho, pero
tarde o temprano un juego necesita una condición o una acción que RAGE1 no
tiene.  Entonces la escribimos en C, y las reglas la llaman con
`CALL_CUSTOM_FUNCTION`.

Nuestro juego tiene una de cada, en `game_src/custom_functions.c`.  La
condición, `toys_carried`, responde a la pregunta "¿lleva Marcos al menos N
juguetes?":

```c
// check: does Marcos carry at least <param> toys?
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

Cuenta los bits del inventario (un bit por objeto, como vimos en el
[capítulo 9](TUT090-INVENTORY.md)), y compara la cuenta con su parámetro.
Una función de condición recibe un byte, el `PARAM` de la regla, y devuelve
1 si la condición se cumple y 0 si no.

La acción, `show_message`, imprime un mensaje de dos líneas en el espacio
libre entre las vidas y el inventario, en la parte de abajo de la
pantalla:

```c
// the message box: rows 22-23, columns 10-21, between the lives and the
// inventory
gfx_rect_t message_box = { 22, 10, 12, 2 };
gfx_print_ctx_t message_ctx = GFX_PRINT_CTX_INIT( message_box, DEFAULT_BG_ATTR );

// the two lines of each message, 12 characters at most (13 with the 0
// that ends a string)
char messages[][ 2 ][ 13 ] = {
   { "DAD: IT'S", "LATE! HURRY!" },
   { "ALL AT ONCE!", "EXTRA LIFE" },
};

// action: show message <param> (1 or 2) in the message box
void show_message( uint8_t param ) {
   gfx_clear_rect( &message_box, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
   // rows and columns count from the top left corner of the box
   gfx_print_set_pos( &message_ctx, 0, 0 );
   gfx_print_string( &message_ctx, messages[ param - 1 ][ 0 ] );
   gfx_print_set_pos( &message_ctx, 1, 0 );
   gfx_print_string( &message_ctx, messages[ param - 1 ][ 1 ] );
   gfx_update();
}
```

Una función de acción también recibe el `PARAM` de la regla, y no devuelve
nada.  Aquí el parámetro elige el mensaje.

Ahora una regla puede usarlas.  Esta está en
`game_data/flow/Bedroom.gdata`: le da a Marcos un bonus cuando entra en su
dormitorio con los tres juguetes a la vez:

```
// a bonus: Marcos comes into his bedroom carrying the three toys at once
// (a custom check), gets an extra life and a message (a custom action);
// user flag 0x02: only once per game
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	ENTER_SCREEN
	CHECK	CALL_CUSTOM_FUNCTION NAME=toys_carried PARAM=3
	CHECK	USER_FLAG_IS_RESET 0x02
	DO	SET_USER_FLAG 0x02
	DO	INC_LIVES 1
	DO	CALL_CUSTOM_FUNCTION NAME=show_message PARAM=2
END_RULE
```

`CALL_CUSTOM_FUNCTION` es la misma palabra como `CHECK` y como `DO`: como
condición llama a `toys_carried` con el parámetro 3, y como acción llama a
`show_message` con el parámetro 2 ("ALL AT ONCE! EXTRA LIFE").

Los **flags de usuario** hacen que el bonus ocurra solo una vez por
partida.  Son 8 interruptores de encendido/apagado para nuestro propio uso,
que se indican con los valores 0x01, 0x02, 0x04 y así hasta 0x80, y están
todos apagados al empezar una partida.  La regla comprueba que el flag 0x02
está apagado (`USER_FLAG_IS_RESET`), y lo enciende (`SET_USER_FLAG`), así
que la próxima vez que Marcos entre en el dormitorio con los tres
juguetes, la regla no hace nada.  Sin el flag, Marcos podría conseguir una
vida extra cada vez que saliera del dormitorio y volviera a entrar.

Fíjate en lo que *no* hemos escrito: no hay ninguna línea `GAME_FUNCTION`
para `toys_carried` ni para `show_message`.  El build las encuentra en las
reglas, y las declara por nosotros en `game_data.h`, así:

```c
uint8_t toys_carried( uint8_t param );
void show_message( uint8_t param );
```

Así que nuestras funciones tienen que tener exactamente estas formas:
`uint8_t name( uint8_t param )` para una condición, y
`void name( uint8_t param )` para una acción (una acción a la que las
reglas llaman sin `PARAM` se declara `void name( void )`).  Dos cosas más
que hay que tener en cuenta:

- Tienen que estar en el propio `game_src`, no en un directorio
  `codeset_N`: las reglas las llaman a través de una tabla que siempre está
  en memoria.

- `GAME_FUNCTION TYPE=CUSTOM` es otra cosa, para funciones a las que llama
  nuestro código C (sobre todo para ponerlas en un codeset, ver el
  [capítulo 16](TUT160-CODESETS.md)).  Las funciones a las que llaman las
  reglas no lo necesitan.

La sección "Rule design" de [DATAGEN.md](../../design/DATAGEN.md) incluye
`CALL_CUSTOM_FUNCTION` junto con las demás condiciones y acciones.

## Cosas que pasan con el tiempo

Nuestra segunda regla personalizada depende del tiempo: pasado el primer
minuto de partida, el padre de Marcos le llama para que se dé prisa.
RAGE1 no tiene temporizadores que podamos programar para llamar a una
función unos segundos después.  Lo que tiene es el **tiempo de juego**: los
segundos desde que empezó la partida, que las reglas pueden comprobar con
`GAME_TIME_EQUAL`, `GAME_TIME_MORE_THAN` y `GAME_TIME_LESS_THAN`.  Así que
un evento temporizado es una regla que comprueba el tiempo de juego.

Pero ¿a qué pantalla pertenece la regla?  La llamada del padre puede
ocurrir en cualquiera de ellas, y las reglas de una pantalla solo se
comprueban mientras Marcos está en ella: necesitaríamos la misma regla en
el fichero de flow de cada una de las cuatro pantallas.  En su lugar, usé
el otro tipo de regla que vimos al final del [capítulo
10](TUT100-RULES.md): una regla de eventos, para la pantalla especial
`__EVENTS__`.  Las reglas de eventos no pertenecen a ninguna pantalla: se
comprueban, sea cual sea la pantalla, cada vez que pasa algo en el juego
(Marcos dispara, una pompa elimina a un enemigo, Marcos recoge un juguete
o pierde una vida), y no el resto del tiempo.  Así que basta con una
regla.  Va en un fichero nuevo, `game_data/flow/Events.gdata`:

```
// the first game event after the first minute of the game (Marcos shoots,
// a bubble kills an enemy, Marcos picks up a toy or loses a life): his
// father calls him (user flag 0x01: only once)
BEGIN_RULE
	SCREEN	__EVENTS__
	CHECK	GAME_TIME_MORE_THAN 60
	CHECK	USER_FLAG_IS_RESET 0x01
	DO	SET_USER_FLAG 0x01
	DO	CALL_CUSTOM_FUNCTION NAME=show_message PARAM=1
END_RULE
```

Algunas decisiones que tomé aquí:

- Una regla de eventos no necesita `WHEN`.  Esta no comprueba qué evento
  ha ocurrido, así que vale cualquiera: el mensaje no llega exactamente en
  el segundo 60, sino en el primer evento después, lo que es suficiente
  para nuestra historia, y no cuesta casi nada.  En el [capítulo
  12](TUT120-SOUND.md) añadiremos más reglas a este fichero, cada una para
  un evento.

- Otra vez, un flag de usuario (esta vez el 0x01) hace que ocurra solo una
  vez.

- Usé `GAME_TIME_MORE_THAN` y no `GAME_TIME_EQUAL`: una regla de eventos
  solo vería el segundo 60 si pasara algo justo en ese segundo.  Y una
  regla `GAME_LOOP` que comprobara
  `GAME_TIME_EQUAL 60` se cumpliría durante un segundo entero, es decir,
  durante docenas de bucles del juego seguidos: necesitaría el flag de
  todas formas.

## Código que se ejecuta en cada bucle del juego

Hay una forma más de ejecutar nuestro código: una función
`USER_GAME_LOOP`, a la que el motor llama una vez en cada iteración del
bucle del juego.  Con ella, la llamada del padre podría llegar justo al
acabar el primer minuto, y no en el siguiente evento:

```
	GAME_FUNCTION	TYPE=USER_GAME_LOOP	NAME=hurry_up
```

```c
void hurry_up( void ) {
   if ( ( game_state.game_time > 60 ) && ! GET_USER_FLAG( 0x01 ) ) {
      SET_USER_FLAG( 0x01 );
      show_message( 1 );
   }
}
```

(`GET_USER_FLAG` y `SET_USER_FLAG` están en `rage1/game_state.h`, y
`game_state.game_time` es el tiempo de juego, en segundos.)  Pero no lo
hice: esta función se ejecuta en cada bucle del juego, todo el rato,
también cuando no hay nada que hacer.  El bucle del juego tiene que ser
rápido, o el juego se ralentiza: la documentación de DATAGEN avisa de que
esta función "can hurt performance badly" (puede perjudicar mucho al
rendimiento).  Nuestra regla solo se comprueba cuando pasa algo.

`USER_GAME_LOOP` es la herramienta adecuada para algo que de verdad hay que
hacer todo el rato, p. ej. una animación o un efecto que cambia en cada
frame; hazla tan corta como puedas.

## A jugar

Vuelve a compilar y ejecutar el juego.  Ahora tiene menú e intro, y cuando
se gana o se pierde la partida, su pantalla de final.  Si Marcos consigue
llevar los tres juguetes a su dormitorio de una vez, se lleva el bonus:

![El dormitorio: Marcos ha traído los tres juguetes a la vez](../img/110-bonus.png)

Y cuando el último juguete está en su sitio:

![La pantalla de final, con las partidas jugadas](../img/110-game-end.png)

¡El juego está completo!  Incluso ya hace algunos sonidos: el menú, un
juguete que se deja en su sitio y las pantallas de final tocan efectos de
sonido.  En el siguiente capítulo veremos cómo funcionan los efectos de
sonido, y añadiremos los sonidos de los eventos del juego: un disparo, un
enemigo alcanzado, Marcos perdiendo una vida, un juguete recogido.
