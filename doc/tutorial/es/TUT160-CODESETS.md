_[English version](../TUT160-CODESETS.md)_

# Usar bancos de memoria extra para el código del juego

En el [capítulo 15](TUT150-DATASETS.md) llevamos las pantallas a los
bancos de memoria extra del Spectrum 128K.  Pero los datos no son lo único
que llena la memoria: nuestro propio código C también ocupa lo suyo, y en
un juego grande puede sumar varios KB.  RAGE1 también puede poner código en
un banco extra: eso es un **codeset**.  En este capítulo vemos el de
nuestro juego, y las reglas que tiene que seguir el código de un codeset.

## Cómo funciona un codeset

Un codeset es un grupo de funciones nuestras que el build compila aparte,
en un binario que vive al principio de un banco de memoria.  El codeset 0
va en el banco 6 (los bancos para codesets están en
`etc/rage1-config.yml`, `codeset_valid_banks`).

A diferencia de un dataset, un codeset no se copia a ningún sitio: su
código se ejecuta directamente desde su banco.  Cuando el juego llama a una
de sus funciones, RAGE1 pagina el banco en `0xC000`, llama a la función
allí, y vuelve a paginar el banco 0 cuando termina.  Es rápido, pero tiene
un precio que veremos en un momento: mientras se ejecuta la función, todo
lo que el banco 0 tiene por encima de `0xC000` queda fuera de la vista.

El diseño está en [CODESET-DESIGN.md](../../design/CODESET-DESIGN.md), y los
pasos prácticos en [CODESET-TIPS.md](../../design/CODESET-TIPS.md).

## El contador de partidas jugadas

Nuestro juego tiene una función en un codeset, el contador de partidas
jugadas del [capítulo 11](TUT110-FUNCTIONS.md).  Entonces la escribimos de
una forma rara y prometimos una explicación: aquí está.

Una función de un codeset necesita dos cosas.  Primero, su fichero fuente
tiene que estar en el directorio `game_src/codeset_N` de su codeset; todos
los ficheros de ese directorio van al codeset.  El nuestro es
`game_src/codeset_0/stats.c`:

```c
// count_game: counts the games played, in game_state.custom_data[ 0 ]
// (CUSTOM_STATE_DATA SIZE=1).  It runs at the start of each game
// (USER_GAME_INIT).  It is in CODESET 0: on 128K it runs from a memory
// bank, where it cannot call home functions nor draw; it reaches the
// game state through all_codeset_assets.  The game end and game over
// screens, in home memory, print the count.

#include "features.h"

#include "rage1/codeset.h"
#include "rage1/game_state.h"

extern struct codeset_assets_s all_codeset_assets;

void count_game( void ) {
    all_codeset_assets.game_state->custom_data[ 0 ]++;
}
```

Segundo, su línea `GAME_FUNCTION` en `game_data/game_config/Game.gdata`
tiene que decir a qué codeset va, con `CODESET=0`:

```
	GAME_FUNCTION	TYPE=USER_GAME_INIT	NAME=count_game		CODESET=0
```

Nada más: no hay que añadir nada al subárbol `zx128/`.  `datagen` escribe
el código que llama a la función: cuando empieza una partida nueva, el
motor llama a `count_game` a través del codeset, con el banco 6 paginado.

## Lo que no puede hacer una función de un codeset

Recuerda que mientras se ejecuta `count_game`, el banco 6 está en
`0xC000-0xFFFF` en lugar del banco 0.  Ahí el banco 0 tiene el final del
programa principal y los datos de la librería de sprites, así que una
función de un codeset vive con estas reglas (la lista completa, con los
motivos, está en [CODESET-DESIGN.md](../../design/CODESET-DESIGN.md)):

- **No puede dibujar.**  La librería de sprites (JSP) no se enlaza en el
  codeset, y sus tablas quedan fuera de la vista.  Por eso el contador
  solo cuenta, y las pantallas de final y de game over, en el programa
  principal, lo imprimen.

- **No puede llamar por su nombre a funciones del programa principal.**  El
  codeset se enlaza aparte, antes que el programa principal, así que el
  enlazador no sabe dónde están.

- **Llega a los datos del juego a través de `all_codeset_assets`.**  Es una
  estructura al principio del codeset, que el motor rellena al arrancar con
  punteros al estado del juego y a las tablas de recursos (las del programa
  principal y las del dataset del buffer).  Por eso el contador escribe
  `all_codeset_assets.game_state->custom_data[ 0 ]` en vez de
  `game_state.custom_data[ 0 ]`.

Así que una función de un codeset y el resto del juego se comunican a
través del estado del juego.  `CUSTOM_STATE_DATA SIZE=1` en `Game.gdata`
nos dio un byte de él, `custom_data[ 0 ]`: el codeset lo escribe, y
`print_games_played`, en `game_src/game_functions.c`, lo lee:

```c
// prints "GAMES PLAYED: n" (n from 1 to 255, counted by count_game)
void print_games_played( void ) {
   static char number[ 4 ];
   uint8_t n = game_state.custom_data[ 0 ];
   ...
```

Vamos a ver qué pasa si nos saltamos la segunda regla.  Hice una copia del
juego en la que `count_game` también imprime el contador él mismo,
llamando a `print_games_played()`:

```c
void print_games_played( void );

void count_game( void ) {
    all_codeset_assets.game_state->custom_data[ 0 ]++;
    print_games_played();
}
```

El build de 48K funciona, pero el de 128K se para al compilar el codeset:

```
Compiling CODESET build/generated/codesets/codeset_0.bin ...
build/generated/codesets/codeset_0.src/stats.c:693: error: undefined symbol: _print_games_played
  ^---- _print_games_played
```

(El número de línea es el del fichero preprocesado, no el del nuestro.)  El
build de 48K no puede detectar esto, como veremos a continuación, así que
si tu juego va a funcionar en el 128K, compílalo para el 128K a menudo.

## En el Spectrum 48K y en el CPC 464

El Spectrum 48K y el CPC 464 no tienen bancos de memoria, así que tampoco
tienen codesets.  Cuando compilamos para ellos, `datagen` mueve los
ficheros de `game_src/codeset_0` a `game_src`, y se compilan en el programa
principal con el resto de nuestro código, como muestra la salida del build
de 48K:

```
Compiling build/game_src/stats.c ...
```

Entonces las funciones se llaman directamente, y `all_codeset_assets` sigue
ahí: `datagen` la crea en el programa principal, apuntando al mismo estado
del juego.  Así que el mismo `stats.c` funciona en las tres máquinas sin un
solo cambio, y el build de 48K no tiene problema en llamar desde él a una
función del programa principal, porque allí *está* en el programa
principal.  Solo el build de 128K obliga a cumplir las reglas.

El CPC 6128 tiene bancos de memoria, y RAGE1 sí usa codesets allí, con
otras direcciones (la ventana de los bancos está en `0x4000`, que también
es la pantalla): ver "CODESETs on the CPC 6128" en
[CODESET-DESIGN.md](../../design/CODESET-DESIGN.md).  Nuestro juego se compila
para el CPC 464, como veremos en el [capítulo 17](TUT170-CPC.md).

## Comprobar el banco

El build de 128K (`make build PLATFORM=zx128`) compila el codeset aparte:

```
Compiling CODESET build/generated/codesets/codeset_0.bin ...
```

y lo pone en el banco 6:

```
Bank layout:
  ...
  Bank 6: CS-0(20b) - TOTAL: 20 bytes
```

`make mem` también lo muestra, al final de su informe:

```
BANK 6 [codeset/dataset]

  SECTION                      SIZE
  codeset_0                      20

  TOTAL                          20
  FREE                        16364
```

Veinte bytes: la tabla de las funciones del codeset, la estructura
`all_codeset_assets` y nuestro diminuto `count_game`.  No es un gran ahorro
para nuestro juego, pero el sitio está ahí: casi 16 KB para código que, si
no, ocuparía memoria principal.

Y funciona: esta es la pantalla de game over del juego de 128K después de
la primera partida, con la cuenta que `count_game` lleva desde el banco 6:

![La pantalla de game over en el 128K, con las partidas jugadas](../img/160-gameover128.png)

## Cuándo usar un codeset

Cada llamada a una función de un codeset pagina su banco y lo despagina, y
la función no puede dibujar ni llamar por su nombre al programa principal.
Así que los mejores candidatos son funciones que:

- se ejecutan de vez en cuando, no en cada bucle del juego (una función
  `USER_GAME_LOOP` en un codeset paginaría y despaginaría su banco en cada
  bucle del juego);
- trabajan con el estado del juego y dejan el dibujo al programa
  principal, a través del estado del juego, como hace nuestro contador;
- son lo bastante grandes como para que merezca la pena.

El motor ayuda con el resto: además de en las líneas `GAME_FUNCTION`, el
parámetro `CODESET` también funciona para las funciones de acción de
`CRUMB_TYPE` y para `BINARY_DATA` (ver [Memoria](../../manual/es/16-MEMORY.md#codesets) en el manual).  Y
si tu propio código C necesita llamar a una función de un codeset,
declárala con `GAME_FUNCTION TYPE=CUSTOM` y su `CODESET`, y llámala con la
macro que `datagen` crea para ella, `CALL_CODESET_FUNCTION_<NAME>()` (con
el nombre de la función en mayúsculas): en el 128K llama a la función a
través de su banco, y en el 48K y el CPC 464 es una llamada normal a
función.

Esto es todo para el Spectrum 128K.  En el siguiente capítulo llevamos
nuestro juego a otra máquina: el Amstrad CPC.
