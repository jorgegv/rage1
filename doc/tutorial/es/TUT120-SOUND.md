_[English version](../TUT120-SOUND.md)_

# Añadir efectos de sonido

Nuestro juego está completo: Marcos puede encontrar sus juguetes, llevarlos
a su dormitorio y ganar la partida, o perder sus vidas con los fantasmas y
las abejas.  Pero es un juego casi mudo, y es una pena.  Por el camino ya
nos hemos encontrado algunas líneas de sonido, sin explicarlas: las líneas
`SOUND` que tiene `Game.gdata` desde la plantilla, un `PLAY_SOUND` en las
reglas que dejan los juguetes ([capítulo 10](TUT100-RULES.md)), y
`audio_sfx_play()` en el menú y en las pantallas de final ([capítulo
11](TUT110-FUNCTIONS.md)).  En este capítulo vemos qué hacen, y le damos al
juego un sonido para cada uno de sus eventos.

## Efectos de beeper

El ZX Spectrum 48K no tiene chip de sonido: solo tiene el beeper, un
pequeño altavoz que mueve directamente la CPU.  RAGE1 usa los efectos de
beeper de la librería BeepFX de z88dk, un conjunto de efectos ya hechos con
nombres como `BEEPFX_SHOT_2`, `BEEPFX_JUMP_2` o `BEEPFX_NOPE`.  La lista
completa, casi 60, está en la cabecera de z88dk
`include/_DEVELOPMENT/common/sound/bit.h`, en tu directorio de z88dk; sus
nombres dan una buena idea de cómo suenan, pero la mejor forma de elegir es
probarlos en el juego.

Como el sonido lo hace la propia CPU, el juego se para mientras suena un
efecto.  Los efectos cortos pasan desapercibidos; los largos son una pausa
en el juego, así que mantenlos cortos.

## Un sonido para cada evento del juego

RAGE1 conoce unos cuantos eventos del juego que suelen tener un sonido:
disparar, eliminar un enemigo, morir, coger un objeto, elegir el control en
el menú, ganar la partida y perderla.  Las líneas `SOUND` de
`game_data/game_config/Game.gdata` dan un efecto de beeper a cada uno de
ellos.  Venían con la plantilla del [capítulo 2](TUT020-SKELETON.md), y me
quedé con su elección:

```
	// sound effects for the game events
	SOUND		ENEMY_KILLED=BEEPFX_HIT_3
	SOUND		BULLET_SHOT=BEEPFX_SHOT_2
	SOUND		HERO_DIED=BEEPFX_NOPE
	SOUND		ITEM_GRABBED=BEEPFX_JUMP_2
	SOUND		CONTROLLER_SELECTED=BEEPFX_ITEM_3
	SOUND		GAME_WON=BEEPFX_SELECT_7
	SOUND		GAME_OVER=BEEPFX_JET_BURST
```

(Ver `SOUND` en [Sonido y música](../../manual/es/13-SOUND.md), en el manual, para
la lista de eventos.)

Para cada línea `SOUND`, el build define un nombre `SOUND_<EVENT>` para el
efecto, que usamos en el resto del juego: `SOUND_BULLET_SHOT` es
`BEEPFX_SHOT_2`, `SOUND_HERO_DIED` es `BEEPFX_NOPE`, y así con todos.  Si
tienes curiosidad, después de un build puedes verlos en
`build/generated/game_data.h`, en el directorio `rage1` del juego, donde se
ejecuta el build.

## Tocar los sonidos

Las líneas `SOUND` solo les dan nombre a los sonidos: no los tocan.  RAGE1
deja que el juego decida cuándo suena cada sonido, para que puedas tocar
algo distinto, o nada.  Por eso nuestro juego está casi mudo: todavía no
hay nada que toque los sonidos de los eventos.  Hay tres sitios donde tocar
un sonido: las reglas de eventos, el código C y las reglas normales.

### En la partida: reglas de eventos

Mientras se juega, el motor lanza un evento cada vez que pasa algo:
`E_BULLET_WAS_SHOT` cuando Marcos dispara, `E_ENEMY_WAS_HIT` cuando una
pompa elimina a un fantasma o a una abeja, `E_HERO_DIED` cuando Marcos
pierde una vida, y `E_ITEM_WAS_GRABBED` cuando recoge un juguete.
Reaccionamos a ellos con reglas de eventos, para la pantalla especial
`__EVENTS__`, como la llamada del padre del [capítulo
11](TUT110-FUNCTIONS.md).  Estas son las reglas nuevas de este capítulo, y
las puse en `game_data/flow/Events.gdata`, después de esa:

```
// sounds for the game events: the engine does not play the SOUND events of
// Game.gdata by itself, these rules do (see doc/design/GAME-EVENTS.md)
BEGIN_RULE
	SCREEN	__EVENTS__
	CHECK	GAME_EVENT_HAPPENED E_BULLET_WAS_SHOT
	DO	PLAY_SOUND SOUND_BULLET_SHOT
END_RULE

BEGIN_RULE
	SCREEN	__EVENTS__
	CHECK	GAME_EVENT_HAPPENED E_ENEMY_WAS_HIT
	DO	PLAY_SOUND SOUND_ENEMY_KILLED
END_RULE

BEGIN_RULE
	SCREEN	__EVENTS__
	CHECK	GAME_EVENT_HAPPENED E_HERO_DIED
	DO	PLAY_SOUND SOUND_HERO_DIED
END_RULE

BEGIN_RULE
	SCREEN	__EVENTS__
	CHECK	GAME_EVENT_HAPPENED E_ITEM_WAS_GRABBED
	DO	PLAY_SOUND SOUND_ITEM_GRABBED
END_RULE
```

Como vimos en el capítulo 11, las reglas de eventos son un poco distintas
de las demás:

- Su pantalla es `__EVENTS__`, que no es una pantalla de verdad: las
  reglas son para todo el juego.
- No necesitan `WHEN`: solo se comprueban cuando ha ocurrido un evento,
  así que el resto del tiempo no cuestan nada.

La llamada del padre es para cualquier evento; cada una de estas reglas
es para uno: el `CHECK GAME_EVENT_HAPPENED` dice para qué evento es la
regla, y `PLAY_SOUND` toca el sonido.

El motor también tiene un evento `E_HERO_WAS_HIT`, pero solo para héroes
que tienen barra de energía (`DAMAGE_MODE`); Marcos pierde una vida al
primer toque, así que `E_HERO_DIED` es el que le corresponde.  La lista
completa de eventos y los detalles están en
[Eventos](../../manual/es/11-RULES.md#eventos), en el manual.

### En el menú y en las pantallas de final: código C

Los otros tres sonidos son del menú y de las pantallas de final y de game
over, que son nuestras propias funciones C del [capítulo
11](TUT110-FUNCTIONS.md).  Ya los tocan, con la función del motor
`audio_sfx_play()`, y por eso `game_src/game_functions.c` incluye
`rage1/audio.h`:

```
#include "rage1/audio.h"
```

El menú toca su sonido cuando el jugador pulsa una tecla para empezar:

```
   gfx_print_string( &print_ctx, "\x10\x05\x16\x13\x05" "PRESS ANY KEY TO START" );
   wait_for_key();
   audio_sfx_play( SOUND_CONTROLLER_SELECTED );
```

y las pantallas de final y de game over tocan el suyo en cuanto su texto
está en la pantalla (`gfx_update()` se asegura de que se ha dibujado antes
del sonido, que en el Spectrum para todo mientras suena), p. ej. la de
final:

```
   print_games_played();
   gfx_update();
   audio_sfx_play( SOUND_GAME_WON );
   wait_for_key();
```

## Un sonido desde una regla

Las reglas pueden tocar un sonido en cualquier momento, no solo para los
eventos: la acción `PLAY_SOUND` puede ir en cualquier regla.  Cuando Marcos
deja un juguete en su sitio en el dormitorio, quiero el mismo sonido que
cuando lo recoge, así que las tres reglas del [capítulo
10](TUT100-RULES.md) que dejan los juguetes tienen una línea
`PLAY_SOUND SOUND_ITEM_GRABBED`.  Esta es la de la pelota, en
`game_data/flow/Bedroom.gdata`:

```
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE BallPlace
	CHECK	ITEM_IS_OWNED INVENTORY_ITEM_BALL
	DO	DISABLE_BTILE BallPlace
	DO	ENABLE_BTILE BallInPlace
	DO	REMOVE_FROM_INVENTORY INVENTORY_ITEM_BALL
	DO	PLAY_SOUND SOUND_ITEM_GRABBED
	DO	FLOW_VAR_INC VAR_ID=0
END_RULE
```

## Por qué `SOUND_ITEM_GRABBED` y no `BEEPFX_JUMP_2`

`PLAY_SOUND` también acepta directamente el nombre de un efecto:
`PLAY_SOUND BEEPFX_DROP_1` funciona en el Spectrum.  Entonces, ¿por qué
todas nuestras reglas y funciones usan los nombres `SOUND_<EVENT>`, incluso
para un sonido que no es un evento, como dejar un juguete?

Porque en el [capítulo 17](TUT170-CPC.md) portamos el juego al Amstrad
CPC, que no tiene beeper.  Allí los efectos `BEEPFX_*` no existen, y un
juego que nombra alguno no compila: el build para CPC de una regla con
`PLAY_SOUND BEEPFX_DROP_1` se para con un error como este:

```
build/generated/game_data.c:1300: error 20: Undefined identifier 'BEEPFX_DROP_1'
```

Los nombres `SOUND_<EVENT>`, en cambio, existen en todas las máquinas: en
el CPC el build convierte cada evento `SOUND` en un efecto del chip de
sonido del CPC, elegido según el tipo de efecto de beeper que nombra (un
`BEEPFX_SHOT_*` pasa a ser un disparo, un `BEEPFX_JUMP_*` un salto, y así
con todos).  Así que si usamos solo nombres `SOUND_<EVENT>`, los sonidos
del juego se vienen con él al CPC sin ningún cambio.

## Compilar y escuchar

Compila y ejecuta el juego como siempre:

```
make build
make run
```

Ahora el juego pita cuando Marcos dispara una pompa, cuando una pompa le da
a un fantasma o a una abeja, cuando Marcos recoge o deja un juguete, y
cuando pierde una vida; y el menú y las pantallas de final y de game over
tienen sus propios sonidos.

En el siguiente capítulo pasamos el juego al Spectrum 128K, que tiene un
chip de sonido de verdad, y en el [capítulo 14](TUT140-MUSIC128.md) lo
usamos para la música.
