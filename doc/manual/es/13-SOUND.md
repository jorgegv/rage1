_[English version](../13-SOUND.md)_

# Sonido y música

[Manual](README.md) · anterior: [Tu propio código](12-GAME-FUNCTIONS.md) · siguiente: [Color](14-COLOUR.md)

Un juego puede tener efectos de sonido en todas las máquinas, y música en las que tienen un chip de
sonido. Este capítulo explica cómo elegir los efectos, cómo tocarlos cuando pasa algo, y cómo añadir
canciones hechas con un programa de música.

## En pocas palabras

Primero da un sonido a cada cosa que suena, en el `GAME_CONFIG`:

```
	SOUND		BULLET_SHOT=BEEPFX_SHOT_2
	SOUND		ITEM_GRABBED=BEEPFX_JUMP_2
```

Después tócalo con una regla, en un fichero de `game_data/flow/`:

```
BEGIN_RULE
	SCREEN	__EVENTS__
	CHECK	GAME_EVENT_HAPPENED E_BULLET_WAS_SHOT
	DO	PLAY_SOUND SOUND_BULLET_SHOT
END_RULE
```

La línea `SOUND` por sí sola no suena: **el motor nunca toca nada por su cuenta.** Tú decides cuándo,
con una regla o con tu código.

## Qué puede hacer cada máquina

| | `zx48` | `zx128` | `cpc464`, `cpc6128` |
|---|---|---|---|
| Efectos con `SOUND` | Sí, con el *beeper* | Sí, con el beeper | Sí, con el chip AY |
| El juego mientras suena un efecto | Se para | Se para | Sigue |
| Música (`TRACKER`) | Solo si el jugador tiene conectada una interfaz AY | Sí, con el chip AY | Sí, con el chip AY |
| Efectos del reproductor de música | Como la música | Sí, con `arkos2` | Sí, con `arkos2` |

El *beeper* es el pequeño altavoz del Spectrum: el sonido lo tiene que hacer el propio procesador, así
que no puede hacer nada más a la vez. El *AY* es un chip de sonido con tres *canales* (tres voces), 0, 1
y 2, que también se llaman A, B y C. Funciona solo, así que el juego sigue.

## SOUND: los efectos

`SOUND` va en el `GAME_CONFIG`. Dice qué efecto se oye para un evento. Puedes escribir varios en una
línea:

```
	SOUND		ENEMY_KILLED=BEEPFX_HIT_3
	SOUND		HERO_DIED=BEEPFX_NOPE GAME_OVER=BEEPFX_JET_BURST
```

| Parte | ¿Obligatoria? | Qué es |
|---|---|---|
| Antes del `=` | sí | Un nombre para el evento |
| Después del `=` | sí | Uno de los efectos `BEEPFX_...` de la tabla siguiente |

Estos son los nombres que usan todos los juegos:

| Nombre | Para |
|---|---|
| `ENEMY_KILLED` | El héroe mata a un enemigo |
| `BULLET_SHOT` | El héroe dispara |
| `HERO_DIED` | El héroe pierde una vida |
| `ITEM_GRABBED` | El héroe recoge un objeto |
| `CONTROLLER_SELECTED` | El jugador ha elegido algo en el menú |
| `GAME_WON` | Se gana la partida |
| `GAME_OVER` | Se pierde la partida |

También puedes inventarte los tuyos, con letras, dígitos y `_`: `SOUND DOOR_OPEN=BEEPFX_SWITCH_1`.

Para tocar un evento, pon `SOUND_` delante de su nombre: `SOUND_ENEMY_KILLED`, `SOUND_DOOR_OPEN`. Ese
nombre solo existe si hay una línea `SOUND` para él. Si el mismo evento está en dos líneas, cuenta la
última.

### Los efectos que puedes elegir

Vienen con z88dk, el compilador de RAGE1:

| Tipo | Nombres después de `BEEPFX_` |
|---|---|
| Disparos y golpes | `SHOT_1`, `SHOT_2`, de `HIT_1` a `HIT_4`, `CLANG`, `DROP_1`, `DROP_2`, `ROBOBLIP` |
| Explosiones y ruido | de `BOOM_1` a `BOOM_8`, `JET_BURST`, `POWER_OFF`, `WATER_TAP` |
| Saltos y comida | `JUMP_1`, `JUMP_2`, `GULP`, `EAT` |
| Premios | de `ITEM_1` a `ITEM_6`, `PICK`, `GRAB_1`, `GRAB_2`, `SCORE`, `YEAH`, `UH_HUH` |
| Malas noticias | `NOPE`, `AWW` |
| Alarmas | `ALARM_1`, `ALARM_2`, `ALARM_3` |
| Menús | de `SELECT_1` a `SELECT_7`, `SWITCH_1`, `SWITCH_2` |
| Otros | de `FAT_BEEP_1` a `FAT_BEEP_3`, de `HARSH_BEEP_1` a `HARSH_BEEP_3`, `OLD_COMPUTER` |

Para cosas que pasan a menudo, como los disparos, elige uno corto: en el ZX el juego se para mientras
suena. La mejor forma de elegir es poner uno en `CONTROLLER_SELECTED`, compilar y escuchar.

No escribas un número en lugar del nombre (`BULLET_SHOT=2`). No hay ningún error, pero lo que oyes es
basura.

### Tocarlos

| Desde | Cómo |
|---|---|
| Una regla | `DO PLAY_SOUND SOUND_ITEM_GRABBED` |
| Tu código | `audio_sfx_play( SOUND_ITEM_GRABBED );`, con `#include "rage1/audio.h"` |

* Una regla toca el sonido al final de la vuelta del bucle del juego. Si varias reglas piden un sonido
  en la misma vuelta, solo oyes el último.
* `audio_sfx_play()` lo toca en el acto.
* En el ZX, una regla también puede nombrar un efecto directamente: `DO PLAY_SOUND BEEPFX_BOOM_1`. No
  funciona en el CPC: el build se para con `Undefined identifier 'BEEPFX_BOOM_1'`. Con los nombres
  `SOUND_...` el juego vale para los dos.

Estas son las reglas que necesitan la mayoría de los juegos. Cópialas a un fichero de `game_data/flow/`:

```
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

Los sonidos del menú y del final de la partida los tocan tus funciones ([Tu propio
código](12-GAME-FUNCTIONS.md)), y [Reglas](11-RULES.md) tiene la lista de todos los eventos.

## CPC_SOUND_MAP: los efectos en el CPC

(Solo CPC) El CPC no tiene beeper, así que RAGE1 tiene ocho efectos propios para su chip AY:

| Efecto | Cómo suena |
|---|---|
| `SHOT` | Un tono que baja, con ruido |
| `HIT` | Un ruido corto |
| `BOOM` | Un ruido largo y grave |
| `JUMP` | Un tono que sube |
| `ITEM` | Un tono corto y agudo que sube |
| `BEEP` | Un pitido corto |
| `NOPE` | Un tono grave que baja |
| `ALARM` | Un tono largo que baja despacio |

No tienes que hacer nada: cada `SOUND` de tu juego se convierte en el que más se le parece.

| `BEEPFX_...` | Efecto en el CPC |
|---|---|
| `SHOT_*`, `ROBOBLIP` | `SHOT` |
| `HIT_*`, `CLANG`, `DROP_*` | `HIT` |
| `BOOM_*`, `JET_BURST`, `POWER_OFF`, `WATER_TAP` | `BOOM` |
| `JUMP_*`, `GULP`, `EAT` | `JUMP` |
| `ITEM_*`, `PICK`, `GRAB_*`, `SCORE`, `YEAH`, `UH_HUH` | `ITEM` |
| `NOPE`, `AWW` | `NOPE` |
| `ALARM_*` | `ALARM` |
| Todos los demás | `BEEP` |

Si quieres otro para algún evento, dilo con `CPC_SOUND_MAP`, uno o más en cada línea:

```
	CPC_SOUND_MAP	GAME_OVER=NOPE BULLET_SHOT=SHOT
```

| Parte | ¿Obligatoria? | Qué es |
|---|---|---|
| Antes del `=` | sí | Un evento que tiene una línea `SOUND` |
| Después del `=` | sí | Uno de los ocho efectos |

El ZX no usa esta línea, pero también la comprueba, así que puedes ponerla en el `GAME_CONFIG` común.
Si el juego es para las dos máquinas, un buen sitio es un parche en el directorio del CPC, por ejemplo
`cpc464/game_data/patches/game_config/sound.gdata`:

```
PATCH_GAME_CONFIG
	CPC_SOUND_MAP	GAME_OVER=NOPE
END_GAME_CONFIG
```

* Los efectos suenan en el canal 2 (C). Uno nuevo corta el que está sonando.
* Si hay música, el efecto le quita el canal 2 mientras dura.

## Música

Las canciones se hacen en un PC con un *tracker*: un programa para escribir música para el chip AY.
RAGE1 puede tocar las canciones de dos de ellos:

| `TYPE` | Programa | Ficheros de las canciones | Efectos |
|---|---|---|---|
| `arkos2` | [Arkos Tracker 2](https://www.julien-nevo.com/arkostracker/) | `.aks`, o `.asm` exportado de él | sí |
| `vortex2` | Vortex Tracker II | `.pt3` | no |

Elige Arkos 2 si quieres efectos junto con la música, o Vortex si ya tienes canciones en PT3. Un juego
usa uno de los dos, no ambos.

El juego más pequeño con música tiene estas dos líneas en el `GAME_CONFIG`:

```
	TRACKER		TYPE=arkos2 IN_GAME_SONG=game_song
	TRACKER_SONG	NAME=game_song FILE=game_data/music/song.asm
```

La canción empieza sola cuando empieza la partida, y se para cuando termina.

La música ocupa memoria. En `zx128` y `cpc6128` el reproductor y las canciones están en un banco para
ellos, así que la memoria principal del juego está a salvo. En `zx48` y `cpc464` están en la memoria
principal: `make mem` muestra cuánta queda. En un Spectrum 48K la música solo se oye con una interfaz AY
que use los mismos puertos que el 128K (0xFFFD y 0xBFFD). Ver [Memoria](16-MEMORY.md).

Si haces el juego para el 48K y para el 128K, pon estas líneas en un parche en el directorio `zx128/`,
como hace el juego del tutorial (`zx128/game_data/patches/game_config/zx128.gdata`): entonces solo esa
versión tiene música.

### TRACKER

Activa la música. Una línea en el juego.

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `TYPE` | sí | `arkos2` o `vortex2`, en minúsculas |
| `IN_GAME_SONG` | no | El `NAME` de la canción que empieza con cada partida |
| `FX_CHANNEL` | no | 0, 1 o 2: el canal para los efectos del reproductor de música. Sin él no hay ninguno. Solo con `arkos2` |
| `FX_VOLUME` | no | El volumen de esos efectos, de 0 (nada) a 16 (por defecto, el más alto). Solo con `arkos2` y `FX_CHANNEL` |

Sin `IN_GAME_SONG` no empieza ninguna música con la partida. Tus
[reglas](#cambiar-la-canción-y-tocar-efectos-desde-las-reglas) o tu [código](#música-desde-tu-código)
eligen una canción y la arrancan cuando quieras. Una canción que tu menú deja sonando sigue durante la
partida (no en un juego con [canciones comprimidas](#canciones-comprimidas), que la detiene). Cuando
termina la partida, la música se para en cualquier caso. Los efectos del reproductor de música
(`TRACKER_PLAY_FX`, `audio_sfx_tracker_play()`) solo se oyen mientras suena música: sin `IN_GAME_SONG`
no hay ninguno hasta que arrancas una canción.

### TRACKER_SONG

Una línea para cada canción.

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `NAME` | sí | Un nombre para la canción: letras, dígitos y `_`, y que no empiece por un dígito |
| `FILE` | sí | El fichero, desde el directorio del juego: `game_data/music/song.asm` |
| `ADDRESS` | no | Solo para `vortex2` en `zx128` y `cpc6128`: la canción se guarda comprimida. Ver [Canciones comprimidas](#canciones-comprimidas) |

```
	TRACKER_SONG	NAME=game_song FILE=game_data/music/music1.asm
	TRACKER_SONG	NAME=menu_song FILE=game_data/music/music2.asm
```

### TRACKER_FXTABLE

Los efectos del reproductor de música, todos ellos en un fichero (solo con `arkos2`). Suenan sin parar
el juego, en el canal que dices en `FX_CHANNEL`.

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `FILE` | sí | El fichero con los efectos, `.aks` o `.asm` |

```
	TRACKER		TYPE=arkos2 IN_GAME_SONG=game_song FX_CHANNEL=1 FX_VOLUME=16
	TRACKER_SONG	NAME=game_song FILE=game_data/music/song.asm
	TRACKER_FXTABLE	FILE=game_data/music/soundfx.asm
```

`FX_CHANNEL` y `TRACKER_FXTABLE` van juntos: usa los dos o ninguno. Con `FX_CHANNEL` solo, el build se
para. Los efectos tienen números, desde el 1, en el orden que tienen en Arkos Tracker. Mientras suena un
efecto, la música pierde ese canal, así que escribe tus canciones con la voz menos importante en él. En
el CPC, no uses el canal 2 para ellos si el juego tiene además efectos `SOUND`: esos van siempre en el
canal 2.

### Cambiar la canción y tocar efectos desde las reglas

| Acción | Qué hace |
|---|---|
| `TRACKER_SELECT_SONG <song>` | Detiene la música y pone otra canción: `TRACKER_SONG_` y su `NAME` en mayúsculas. `TRACKER_IN_GAME_SONG` es la de la partida |
| `TRACKER_MUSIC_START` | Arranca la música |
| `TRACKER_MUSIC_STOP` | Detiene la música. `TRACKER_MUSIC_START` sigue desde el mismo sitio |
| `TRACKER_PLAY_FX <n>` | Toca el efecto número `n`, desde el 1 |

Otra canción en una pantalla, con un efecto cuando entra el héroe:

```
BEGIN_RULE
	SCREEN	Garden
	WHEN	ENTER_SCREEN
	DO	TRACKER_SELECT_SONG TRACKER_SONG_MENU_SONG
	DO	TRACKER_MUSIC_START
	DO	TRACKER_PLAY_FX 1
END_RULE

BEGIN_RULE
	SCREEN	Garden
	WHEN	EXIT_SCREEN
	DO	TRACKER_SELECT_SONG TRACKER_IN_GAME_SONG
	DO	TRACKER_MUSIC_START
END_RULE
```

* También puedes escribir el `NAME` solo, como hacen algunos juegos: `TRACKER_SELECT_SONG menu_song`.
* Después de `TRACKER_SELECT_SONG` necesitas `TRACKER_MUSIC_START`: sin él hay silencio.
* Elegir una canción también detiene los efectos, así que elígela primero y toca el efecto después.
* Con `vortex2`, o sin `FX_CHANNEL`, `TRACKER_PLAY_FX` no hace nada. Un número que no está en la tabla
  tampoco hace nada.
* Cuando empieza una partida nueva, el motor vuelve a poner la canción de `IN_GAME_SONG`, desde el
  principio. Sin `IN_GAME_SONG`, una regla que elige la canción que estaba sonando la sigue desde donde
  se paró. Para empezar desde el principio, llama a `audio_music_rewind()` en tu función
  `USER_GAME_INIT`, pero no en un juego con [canciones comprimidas](#canciones-comprimidas): si la
  última canción era una de ellas, se descomprime ahí otra vez, quizá encima de los gráficos de la
  primera pantalla. Una canción comprimida siempre empieza desde el principio cuando la eliges.

### Música desde tu código

Con `#include "rage1/audio.h"`:

| Función | Qué hace |
|---|---|
| `audio_music_select_song( TRACKER_SONG_MENU_SONG )` | Elige una canción: `TRACKER_SONG_` y su nombre en mayúsculas. Si es la que ya está elegida, no cambia nada, salvo con una [canción comprimida](#canciones-comprimidas), que vuelve a empezar |
| `audio_music_rewind()` | Vuelve al principio de la canción |
| `audio_music_start()` | Arranca, o sigue |
| `audio_music_stop()` | Se detiene |
| `audio_sfx_tracker_play( 1 )` | Toca en el acto un efecto del reproductor de música (solo en un juego con `FX_CHANNEL`) |

El menú, la intro y las pantallas finales no tienen música si no la arrancas tú. Un menú con una
canción:

```c
audio_music_select_song( TRACKER_SONG_MENU_SONG );
audio_music_rewind();
audio_music_start();
// ... the menu ...
audio_music_stop();
```

Si tu código es también para una versión sin música, pon estas líneas entre
`#ifdef BUILD_FEATURE_TRACKER` y `#endif`.

### Hacer las canciones

**Con Arkos Tracker 2.** Hay dos formas:

* Usa los ficheros `.aks` tal como los guardas. RAGE1 los convierte en cada build, así que tiene que
  saber dónde está el programa. Escribe su directorio, el que tiene dentro `tools/SongToAkg`, en el
  [`rage1-config.yml`](18-BUILDING.md#la-configuración-del-motor-propia-del-juego-rage1-configyml) de
  tu juego:

  ```
  tools:
    arkos:
      dir: '/home/me/Arkos Tracker 2'
  ```

* Conviértelos una vez y usa los ficheros `.asm`. Así el juego se puede compilar en un ordenador sin
  Arkos Tracker. En el directorio `tools` del programa:

  ```
  tools/SongToAkg -sppostlbl : song.aks song.asm
  tools/SongToSoundEffects -sppostlbl : soundfx.aks soundfx.asm
  ```

  Después añade tres líneas al principio de cada fichero. En una canción, `game_song` es el `NAME` de
  su `TRACKER_SONG`:

  ```
  section data_compiler
  public _tracker_song_game_song
  _tracker_song_game_song:
  ```

  En el fichero de los efectos, siempre estas:

  ```
  section data_compiler
  public _all_sound_effects
  _all_sound_effects:
  ```

**Con Vortex Tracker II.** Guarda la canción como `.pt3`. No necesita nada más.

El capítulo del tutorial sobre la música, [Añadir música en
128K](../../tutorial/es/TUT140-MUSIC128.md), hace todo esto paso a paso.

### La misma canción en el ZX y en el CPC

El AY del CPC va a otra velocidad (1 MHz, y 1,77 MHz en el ZX). Los reproductores lo saben, y las notas
son las mismas en las dos máquinas. Hay dos pequeñas diferencias:

* Con `arkos2`, los deslizamientos y el vibrato son unas 1,77 veces más amplios en el CPC.
  `tools/ay-music-check.sh <song.asm>` compara una canción en las dos máquinas.
* Con `vortex2` se convierte todo, y las notas muy agudas pueden quedar un poco desafinadas (unas
  centésimas de semitono).

## Canciones comprimidas

Esto es para juegos con muchas canciones, en `zx128` y `cpc6128`, con `vortex2`. Una canción con un
`ADDRESS` se guarda comprimida, así que ocupa menos sitio en su banco, y se descomprime en esa dirección
cuando la eliges.

```
	TRACKER		TYPE=vortex2 IN_GAME_SONG=game_song
	TRACKER_SONG	NAME=game_song FILE=game_data/music/music1.pt3
	TRACKER_SONG	NAME=menu_song FILE=game_data/music/music2.pt3 ADDRESS=0x6800
```

`ADDRESS` es un número de 0 a 65535: `0x6800`, `$6800` o `26624`. No se puede usar en la primera
`TRACKER_SONG` del juego, ni en la de `IN_GAME_SONG`, porque esas dos las elige el motor por su cuenta.

La canción va a la misma memoria donde el motor descomprime los *datasets*: los gráficos y el mapa de
las pantallas actuales (ver [Memoria](16-MEMORY.md)). Esa memoria va desde `0x5B00` en `zx128`, con el
tamaño `BUILD_MAX_DATASET_SIZE` que puedes leer en `build/generated/game_data.h`, y desde `0x0100` hasta
las tablas de la librería gráfica en `cpc6128`. Si la canción no cabe en ella, el build se para. El
build **no** comprueba que la canción y los datasets no estén en el mismo sitio, porque depende de
cuándo suena la canción:

| Dónde está la canción | Cuándo puede sonar |
|---|---|
| Por encima del dataset más grande (el build muestra el tamaño de cada uno) | En cualquier momento |
| En el sitio de los datasets | Solo cuando el juego no los usa: en el menú, o en una pantalla final |

Con una canción en el sitio de los datasets:

* Cuando la eliges, se pierden los gráficos de la pantalla actual. Lo que hay en la pantalla sigue
  estando bien, pero no vuelvas a dibujar ningún BTile ni sprite de ella.
* En una función `GAME_END` o `GAME_OVER`, llama una vez a `gfx_update()` **antes** de elegir la
  canción: todavía hay que borrar al héroe y a los enemigos.
* Cuando empieza una partida nueva, el motor detiene la música y vuelve a cargar los datasets. No tienes
  que hacer nada.
* Para seguir con la misma partida, primero detén la música o cambia de canción, y después recupera
  la pantalla:

  ```c
  dataset_activate_force( game_state.active_dataset );
  map_draw_screen( game_state.current_screen_ptr );
  ```

  Están en `rage1/dataset.h` y `rage1/map.h`. Hazlo solo en una pantalla sin enemigos: se perderían. Si
  hay enemigos, pon la canción por encima del dataset más grande.

Y con cualquier canción comprimida:

* Dos de ellas pueden tener la misma dirección: solo está ahí la que has elegido.
* Nada más puede escribir en esa memoria mientras suena la canción, ni entre `audio_music_stop()` y el
  `audio_music_start()` que sigue con ella, o el reproductor tocará basura, y puede colgar el juego.
  Cuando el héroe va a una pantalla de otro dataset, se escribe en esa memoria: detén antes la música.
* Si se ha escrito en esa memoria, vuelve a elegir la canción, o llama a `audio_music_rewind()`. Las dos
  cosas la descomprimen otra vez, y empieza desde el principio.
* Con `SCREEN_STORE CELLMAP`, los últimos bytes de esa memoria (`CELL_MAP_LOW_SIZE`, en
  `build/generated/game_data.h`) son para la pantalla actual. La canción tiene que terminar antes de
  ellos. El build no lo comprueba.
* Descomprimir tarda unos frames, en silencio: 3 frames (6 centésimas de segundo) para una canción de
  2.835 bytes. No llames a `audio_music_rewind()` después de elegir la canción: la descomprimiría dos
  veces.

## Lo que no se puede juntar

* `arkos2` y `vortex2` en el mismo juego.
* `vortex2` y los efectos del reproductor de música (`FX_CHANNEL`, `FX_VOLUME`, `TRACKER_FXTABLE`). Los
  efectos `SOUND` sí funcionan con él.
* `arkos2` y las canciones comprimidas.
* En el CPC, los nombres `BEEPFX_...` en una regla o en tu código, y la función `bit_beepfx()` de
  z88dk.

## Errores frecuentes

| Qué ves u oyes | Por qué | Qué hacer |
|---|---|---|
| El juego está mudo, con líneas `SOUND` | Nada los toca | Escribe las reglas de [Tocarlos](#tocarlos) |
| `RULE: ... DO PLAY_SOUND: unknown sound 'SOUND_X': use ... or a number`; en tu código, `Undefined identifier 'SOUND_X'` (o `undefined symbol: SOUND_X`) | No hay una línea `SOUND` para el evento `X` | Añádela |
| En el CPC, `RULE: ... unknown sound 'BEEPFX_X'`; en tu código, `Undefined identifier 'BEEPFX_X'` | Un efecto del ZX | Usa un nombre `SOUND_...` |
| `Undefined identifier 'BEEPFX_X'` en el ZX | No hay ningún efecto con ese nombre | Usa uno de [la lista](#los-efectos-que-puedes-elegir) |
| `Game Config: CPC_SOUND_MAP: event X has no SOUND` | El evento no tiene una línea `SOUND` | Añádela, o comprueba el nombre |
| `Game Config: CPC_SOUND_MAP: X=Y: unknown effect, valid effects are SHOT HIT BOOM JUMP ITEM BEEP NOPE ALARM` | El efecto no es uno de los ocho | Usa uno de ellos |
| `TRACKER: ... missing TYPE argument`, `TYPE must be one of arkos2,vortex2, not 'ARKOS2'` | Falta `TYPE`, o está en mayúsculas | Escríbelo como en el mensaje |
| `TRACKER: ... IN_GAME_SONG: unknown song 'nope'` | Ninguna `TRACKER_SONG` tiene ese nombre | Comprueba los nombres |
| `TRACKER: ... no music songs defined (TRACKER_SONG directive)` | Hay un `TRACKER` y ninguna `TRACKER_SONG` | Añade la canción |
| `RULE: ... DO TRACKER_SELECT_SONG: it needs a TRACKER in the GAME_CONFIG` | Una regla elige una canción, y el juego no tiene música | Añade el `TRACKER` y la canción, o quita la regla |
| `RULE: ... DO TRACKER_SELECT_SONG: unknown song 'menu_song': use ... or a number` | Una regla nombra una canción que no existe. Si es `TRACKER_IN_GAME_SONG`, no hay `IN_GAME_SONG` | Comprueba el nombre, o añade `IN_GAME_SONG` |
| `Undefined identifier 'TRACKER_IN_GAME_SONG'` | Tu código lo usa, y no hay `IN_GAME_SONG` | Añádelo, o escribe el nombre de una canción |
| `TRACKER: ... FX_CHANNEL needs the sound effects (TRACKER_FXTABLE directive)` | No hay un fichero con los efectos | Añade la `TRACKER_FXTABLE`, o quita `FX_CHANNEL` |
| `TRACKER: <file>, line N: FX_CHANNEL must be a number from 0 to 2, not '3'` | Un canal que no existe | Usa uno de los tres |
| `TRACKER: <file>, line N: FX_VOLUME must be a number from 0 to 16, not '17'` | Un volumen fuera de los límites | 16 es el más alto |
| `TRACKER: ... tracker type vortex2 does not support Sound FX` | `FX_CHANNEL` con `vortex2` | Quítalo, o usa `arkos2` |
| `Arkos songs can only be in AKS or ASM format` | El fichero es de otro tipo | Usa `.aks` o `.asm` |
| `Could not rename ... song.asm to ...` | El fichero no existe, o su ruta está mal | La ruta empieza por `game_data/` |
| `TRACKER_SONG: ... file ... has no label '_tracker_song_a': ...` | La etiqueta `_tracker_song_` y el `NAME` de la canción no está en el `.asm` | Corrige las tres líneas del principio |
| `TRACKER_SONG: 'x': the first song can't have an ADDRESS...` | El motor elige la primera canción cuando arranca el programa | Escribe otra canción antes de ella |
| Se elige una canción y hay silencio | Falta `TRACKER_MUSIC_START` | Añádelo después de `TRACKER_SELECT_SONG` |
| No se oye el efecto cuando cambia la canción | Elegir una canción detiene los efectos | Toca el efecto después |
| Hay música en el 128K y no en el 48K | El 48K no tiene chip AY | Necesita una interfaz. Usa efectos `SOUND` en él |

## Ver también

* `games/default`: dos canciones, efectos del reproductor de música y efectos con `SOUND`
* `games/vortex2`: lo mismo con canciones de Vortex
* `games/minimal_audio_cpc` y `games/minimal_vortex2_cpc`: los juegos más cortos con música, en el CPC
* `games/tutorial`: música solo en la versión para el 128K
* Los capítulos del tutorial [Añadir efectos de sonido](../../tutorial/es/TUT120-SOUND.md) y [Añadir
  música en 128K](../../tutorial/es/TUT140-MUSIC128.md)
* [Reglas](11-RULES.md), [Tu propio código](12-GAME-FUNCTIONS.md), [Memoria](16-MEMORY.md)
