_[English version](../18-BUILDING.md)_

# Compilar, ejecutar y depurar

[Manual](README.md) · anterior: [El Amstrad CPC](17-CPC.md) · siguiente: [Todas las directivas](19-REFERENCE.md)

*Compilar* un juego es convertir sus ficheros `.gdata`, sus imágenes y su código C en un fichero que
un ZX o un CPC puede cargar. Se hace con un solo comando, `make build`. Este capítulo explica ese
comando y los demás, los tipos de fichero que puedes generar (`BIN_TARGET`), cómo ejecutar el juego en
un emulador, y cómo averiguar qué está mal cuando no funciona.

Para instalar lo que necesitas, ver [la introducción](01-INTRODUCTION.md) y la lista de
[REQUIREMENTS.md](../../REQUIREMENTS.md) (en inglés).

## En pocas palabras

En el directorio de tu juego:

```
make build        make the game: game-zx48.tap, for example
make run          start it in an emulator
make mem          see how much memory it takes
```

## Dos sitios desde los que compilar

Puedes escribir `make` en dos directorios, y los comandos no son todos iguales:

- **El directorio de tu juego.** Tiene tu `game_data/` y tu `game_src/`, una copia de RAGE1 en
  `rage1/`, y un `Makefile` de dos líneas, que no hace falta que toques:

  ```
  RAGE1DIR ?= rage1
  include $(RAGE1DIR)/Makefile.game
  ```

- **El directorio de RAGE1.** Tiene los juegos de demostración en `games/`, y más comandos, para mirar
  por dentro.

Si todavía no tienes ningún juego, crea uno desde el directorio de RAGE1. Obtienes un juego pequeño
que funciona, con todos sus ficheros:

```
make new-game target=../mygame
```

El directorio no puede existir, o tiene que estar vacío (un `.git` dentro no molesta). Si es un
repositorio git, RAGE1 se añade a él como un submódulo: una copia en una versión fija, que tu juego
recuerda. Si no, es una simple copia.

## Comandos en el directorio del juego

| Comando | Qué hace |
|---|---|
| `make` o `make info` | dice los directorios del juego y de RAGE1, y la versión de RAGE1 |
| `make build` | compila el juego para la máquina de su `PLATFORM` |
| `make build PLATFORM=cpc464` | lo compila para otra máquina, si el juego tiene un overlay para ella ([El Amstrad CPC](17-CPC.md)) |
| `make build-debug` | lo compila con las comprobaciones para depurar: ver [`RAGE1_DEBUG`](#comprobaciones-en-un-build-de-depuración-rage1_debug) |
| `make run` | arranca el último build en un emulador: JNext para el ZX, Caprice32 para el CPC |
| `make run-fuse` | lo mismo en FUSE (solo ZX) |
| `make run-jnext` | lo mismo en JNext (solo ZX) |
| `make mem` | la memoria que ocupa el último build ([Memoria](16-MEMORY.md)) |

`make build` deja ahí el juego, con el nombre de la máquina (`game-zx128.tap`...), y lo que escribe el
build en `build.log`. Los mensajes de error no están en ese fichero: solo salen en el terminal. El
trabajo en sí se hace dentro de `rage1/`: tus ficheros no cambian.

Puedes añadir tus propios comandos en un fichero `Makefile.custom`, al lado del `Makefile`. Se lee si
está ahí:

```
backup:
	tar czf backup.tar.gz game_data game_src
```

(La segunda línea empieza por un tabulador.)

### Otra copia de RAGE1

Si tienes varios juegos y un solo RAGE1, o quieres probar otra versión, di dónde está:

```
make RAGE1DIR=../rage1 build
```

Los directorios del juego y de RAGE1 no pueden tener espacios en sus nombres.

## Comandos en el directorio de RAGE1

`make help` los muestra todos. (`make` a secas no: empieza a compilar, y se para con un error.) Estos
son los que vas a usar:

| Comando | Qué hace |
|---|---|
| `make build-minimal` | compila el juego de demostración `games/minimal`. Hay uno para cada juego: `build-default`, `build-blobs`, `build-tutorial`... |
| `make build-tutorial-zx128`, `make build-minimal_jsp-cpc464`, `make build-minimal_jsp-cpc6128` | un juego de demostración para otra máquina, si tiene el overlay |
| `make build target_game=games/minimal` | lo mismo que `build-minimal`. El directorio puede ser cualquiera, también el de tu juego |
| `make build target_game=games/minimal_jsp PLATFORM=cpc464` | lo mismo, para otra máquina |
| `make build` | compila `games/default` |
| `make run`, `make run-fuse`, `make run-jnext` | arrancan el último build |
| `make debug` | arranca el último build en FUSE, con su depurador: ver [Depurar](#depurar) |
| `make mem` | la memoria que ocupa el último build |
| `make mem_obj` | el tamaño de cada fichero compilado, para encontrar lo que es grande |
| `make mem_main`, `make mem_bank` | las partes ("sections") del programa, y las del código del motor que está en un banco |
| `make new-game target=<dir>` | un juego nuevo |
| `make clean` | quita lo que han generado los builds |
| `make all-test-builds` | compila los juegos de demostración del ZX, uno detrás de otro, para ver que no se ha roto nada. Tarda mucho |
| `make all-test-builds-zx`, `make all-test-builds-cpc` | los del ZX, o los del CPC, varios a la vez |

Para ver un juego de demostración, por ejemplo:

```
make build-damage_mode
make run
```

Los que se usan poco:

- `make build-zx48`, `build-zx128`, `build-cpc464` y `build-cpc6128`, con `target_game=<dir>`, fuerzan
  la máquina sin mirar si el juego tiene un overlay para ella. `build48` y `build128` son los nombres
  antiguos de los dos primeros.
- `MAX_PARALLEL_JOBS=<n>` dice cuántos juegos compilan a la vez `all-test-builds-zx` y
  `all-test-builds-cpc` (4 si no lo dices), y `BUILD_JOBS=<n>` cuántos ficheros de cada juego (4).

### Varios builds a la vez

Un build usa el directorio de RAGE1 para trabajar, así que ahí no puedes hacer dos a la vez.
`RAGE1_OUT_DIR` le da a un build un directorio propio:

```
make build target_game=games/minimal RAGE1_OUT_DIR=/tmp/minimal-build
```

RAGE1 se copia ahí, y ahí se quedan todos los resultados. También funciona en el directorio de un
juego. **Dale un directorio nuevo o vacío**, o uno que ya hayas usado para esto: un build empieza
borrando los resultados del anterior. Cualquier otro directorio se rechaza.

## BIN_TARGET: los tipos de fichero

`BIN_TARGET`, en la configuración del juego, dice qué ficheros genera un build, uno o más:

```
	PLATFORM	zx128
	BIN_TARGET	tap,nex
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| la lista | sí | uno o más de los formatos de la máquina, separados por comas |

| `PLATFORM` | Formato | Fichero | Qué es |
|---|---|---|---|
| `zx48` | `tap` (por defecto) | `game-zx48.tap` | una cinta, para cualquier ZX y cualquier emulador |
| | `nex` | `game-zx48.nex` | un programa para el ZX Spectrum Next |
| `zx128` | `tap` (por defecto) | `game-zx128.tap` | una cinta, para un ZX con 128K |
| | `p3dsk` | `game-zx128-p3dsk.dsk` | un disco para el Spectrum +3, con ficheros |
| | `vtdsk` | `game-zx128-vtdsk.dsk` | un disco para el Spectrum +3, sin ficheros, que se lee por pistas |
| | `nex` | `game-zx128.nex` | un programa para el ZX Spectrum Next |
| `cpc464` | `cdt` (por defecto) | `game-cpc464.cdt` | una cinta |
| | `dsk` | `game-cpc464.dsk` | un disco |
| `cpc6128` | `dsk` (por defecto) | `game-cpc6128.dsk` | un disco |
| | `cdt` | `game-cpc6128.cdt` | una cinta |

- Sin `BIN_TARGET` solo obtienes el que dice "por defecto".
- Da igual escribirlos en mayúsculas o en minúsculas, y un formato escrito dos veces cuenta una.
- Si hay varias líneas `BIN_TARGET`, cuenta la última, entera. No se suman.
- Un formato de otra máquina, o una lista vacía, es un error. Así que un juego para varias máquinas le
  da a cada una su `BIN_TARGET` en su overlay:

  ```
  // cpc464/game_data/patches/game_config/cpc464.gdata
  PATCH_GAME_CONFIG
  	BIN_TARGET	dsk,cdt
  END_GAME_CONFIG
  ```

- El primer formato de la lista es el que arranca `make run`.
- Si quitas un formato de la lista, su fichero viejo se queda en el directorio. Bórralo a mano, para
  no darle a alguien un juego viejo.

Todos los ficheros tienen el mismo juego. Los ficheros de disco del +3 y los del Next están probados en
emuladores, no en las máquinas reales.

### ¿Cuál?

| Quieres | Usa |
|---|---|
| que el juego de ZX funcione en todas partes | `tap` |
| que cargue rápido en un Spectrum +3, y un disco que se pueda copiar fichero a fichero | `p3dsk` |
| lo mismo, pero el juego no cabe en `p3dsk` | `vtdsk` |
| arrancarlo desde el navegador de ficheros de un ZX Spectrum Next | `nex` |
| un CPC 464 sin unidad de disco | `cdt` |
| cualquier CPC con unidad de disco | `dsk` |

### `p3dsk`

Un disco normal para el Spectrum +3. `CAT` lista sus ficheros, y se pueden copiar a otro disco. Para
arrancar el juego, elige "Loader" en el menú del +3. Tiene `DISK` (un pequeño programa en BASIC),
`SCREEN` (la pantalla de carga, si la hay), `LOADER`, los bancos (`BANK1`...), `MAIN` (el programa) y
los SUBs (`SUB0`...). Si falta un fichero o no se puede leer, ves `DISC ERROR:` y su nombre.

En el disco siempre hay sitio para un juego de 128K. El límite es la memoria, porque la máquina
necesita una parte para leer los ficheros. Si el juego no cabe, el build se para y dice cuántos bytes
sobran. Entonces: escribe `COMPRESS=1` en un SUB grande que se cargue por debajo de `0x8000`, pon menos
datos en el banco 7, haz el programa más pequeño, o usa `vtdsk`.

Con este formato el build tarda unos segundos más.

### `vtdsk`

Un disco para el Spectrum +3 que arranca de la misma forma, pero sin ficheros: el juego es un trozo
detrás de otro. Su cargador no necesita la memoria del sistema del +3. El build comprueba sus límites:

- **39 pistas** de 4.608 bytes para el juego. Cada parte del juego ocupa pistas enteras (un banco
  lleno ocupa 4). Si hacen falta más, el build dice lo que ocupa cada parte.
- **Los SUBs**: ninguno puede cargarse ni ejecutarse donde está el cargador, de `0x8000` a más o menos
  `0x8600`. Un SUB solo tiene 94 bytes de pila.
- **Un hueco libre de unos 1.280 bytes** desde `0x5B00` hacia arriba, para una parte del programa
  mientras se carga el resto.

Si el disco no se puede leer, la carga se para con el borde rojo o magenta. No lo vuelve a intentar.

### `nex`

Un fichero para el ZX Spectrum Next. El Next se comporta como un 48K o un 128K, a su velocidad, 3,5
MHz. El juego puede ir un poco más rápido que en el original, porque el Next no tiene las esperas de la
memoria lenta. La pantalla de carga y `WAIT_ANY_KEY` funcionan como en la cinta.

### Con SUBs

Un SUB es un trozo de código que se ejecuta una vez, mientras carga el juego ([Memoria](16-MEMORY.md)).
Con `vtdsk` y `nex` no puede leer las variables del BASIC del ZX: no están ahí.

[BIN-TARGETS.md](../../design/BIN-TARGETS.md) (en inglés) tiene todos los detalles de estos ficheros, y
cómo funcionan por dentro. [El Amstrad CPC](17-CPC.md) dice cómo arrancar un disco o una cinta en un
CPC.

## Qué deja un build

En el directorio del juego: los ficheros de su `BIN_TARGET`, y `build.log`.

En el directorio de RAGE1 (`rage1/`, dentro de tu juego):

| Fichero | Para qué sirve |
|---|---|
| `game-<platform>...` | los mismos ficheros |
| `main.map` | la dirección en memoria de cada función y de cada variable |
| `build/generated/features.h` | las partes del motor que usa tu juego, y la paleta en un CPC |
| `build/generated/game_data.c` | tus ficheros `.gdata`, convertidos en C |
| `build/generated/packing.txt` | cómo se han empaquetado las celdas de los BTiles |
| `build/game_data/`, `build/game_src/` | los ficheros que se han compilado: los tuyos, con los del overlay encima. Mira aquí si un overlay no hace lo que esperas |
| `*.c.lis`, al lado de cada fichero `.c` | el código ensamblador de cada línea de C |

El siguiente build los borra. No cambies nunca un fichero de `build/`: cambia el tuyo.

## Ejecutar el juego

`make run` arranca el último build, de cualquier juego, en el emulador de su máquina.

### JNext (ZX)

[JNext](https://www.jnext.es) tiene que estar en tu `PATH`. `make run` elige la máquina: 48K, 128K, +3
para un disco, o Next para un `nex`.

```
make run
make run BIN_TARGETS=nex
make run JNEXT="jnext --speed 200 --joy1-source keys"
```

- `BIN_TARGETS=<target>`: arranca ese fichero, y no el primero de la lista.
- `JNEXT=<command>`: otro JNext, o uno con opciones. `--speed` es la velocidad (100 es la normal), y
  `--joy1-source keys` convierte las teclas del cursor y el espacio en un joystick Kempston.
  `jnext --help` lista las demás.
- `JNEXT_SD_CARD=<file>`: la imagen de la tarjeta SD del Next. Sin ella, JNext usa la suya.

### FUSE (ZX)

`make run-fuse` lo arranca en FUSE. Carga cintas y discos, pero no un `nex`. `FUSE_RUN_OPTS` le da
otras opciones. Sustituyen a la normal, la que elige la máquina:

```
make run-fuse FUSE_RUN_OPTS="--machine 48 --graphics-filter 2x"
```

### Caprice32 (CPC)

`make run` arranca Caprice32 como un CPC 464 o un CPC 6128, y teclea el comando que carga el juego. Una
cinta tarda minutos, como en la máquina real: pulsa F9 para que el emulador vaya tan rápido como
pueda, y otra vez F9 cuando empiece el juego.

No busca el emulador en tu `PATH`, sino en el directorio `~/src/cpc/caprice32`, que tiene que tener el
programa `cap32` y su fichero `cap32.cfg`. Si los tuyos están en otro sitio, dilo:

```
make run CAP32=/usr/local/bin/cap32 CAP32DIR=/etc
```

`CAP32` es el programa, y `CAP32DIR` el directorio de `cap32.cfg`.

## Depurar

Qué hacer cuando el juego compila pero no hace lo que debería. Empieza por las primeras formas: no
exigen saber nada de la máquina.

### Textos en la pantalla: DEBUG_AREA y debug_out()

`DEBUG_AREA` ([La configuración del juego](04-GAME-CONFIG.md)) es una parte de la pantalla para tus
mensajes:

```
	DEBUG_AREA	TOP=0 LEFT=1 BOTTOM=0 RIGHT=15
```

Después escribe en ella desde tu código. Esto es de `games/damage_mode`, que muestra la salud del
héroe:

```c
#include "rage1/debug.h"
#include "rage1/game_state.h"

void my_hero_display_health( void ) {
    debug_out( "\nH:" ); debug_out( i8toa( game_state.hero.health.health_amount ) );
}
```

| Función | Qué hace |
|---|---|
| `debug_out( text )` | escribe el texto detrás del anterior. Si empieza por `\n`, primero borra la zona y va a su principio |
| `i8toa( n )` | el texto de un número de 0 a 255, con 3 dígitos |
| `itohex( n )` | el texto de un número de 0 a 65535, con 4 dígitos hexadecimales |
| `debug_flush()` | muestra enseguida lo que se ha escrito. El bucle del juego lo hace en cada vuelta; lo necesitas en una función que tarda mucho |
| `debug_waitkey()` | espera una tecla |

- `i8toa()` e `itohex()` escriben en el mismo sitio. Muestra el primer texto antes de pedir el
  segundo.
- Cuando ya no necesites los mensajes, quita las llamadas y después la `DEBUG_AREA`. Con llamadas y sin
  la zona, el juego no compila.

### Comprobaciones en un build de depuración: RAGE1_DEBUG

`DEBUG_ASSERT` comprueba algo que tiene que ser verdad siempre. Si es falso, el juego se para ahí, y su
borde parpadea en negro y amarillo:

```c
DEBUG_ASSERT( game_state.hero.health.health_amount < 200, PANIC_GENERIC );
```

El segundo argumento es un número de 8 bits que dice qué comprobación era: `PANIC_GENERIC` (`0x40`) o
uno tuyo. Búscalo con el depurador del emulador: en la dirección `0xFFFF` en el ZX, o en la variable
`debug_panic_code` en el CPC. El motor también tiene comprobaciones: `PANIC_SPRITE_IS_NULL` (`0x41`)
dice que no quedan sprites.

Las comprobaciones solo están en un build de depuración. En uno normal no están, y no ocupan memoria:

```
make build-debug                  in the directory of the game
make build RAGE1_DEBUG=1          in that of RAGE1
```

Un build de depuración necesita una `DEBUG_AREA` en la configuración del juego.

`debug_panic( code )` para el juego de la misma forma, en cualquier build. También necesita la
`DEBUG_AREA`.

### Pararse en una función: make debug

(Solo ZX.) `make debug`, en el directorio de RAGE1, arranca el último build en FUSE con *puntos de
ruptura* (*breakpoints*): lugares donde el juego se para y se abre el depurador. Están en el fichero
`debug_script.cfg` del directorio de RAGE1:

```
# stop at the start of the program
br {_main}
# and 12 bytes after
br {_main+0x0c}
# at an address
br $8184
```

- `br` es un comando del depurador de FUSE. Puedes escribir cualquiera de sus comandos.
- `{_name}` se convierte en la dirección de una función o de una variable, que se saca de `main.map`.
  El nombre es el de C con un `_` delante. Puedes sumar o restar un número: `{_main+12}`,
  `{_main+0x0c}` o `{_main-$2f}`.
- `#` empieza un comentario.
- Para pararte en medio de una función, abre el fichero `.c.lis` que está al lado de su fuente. Los
  números de la izquierda son los bytes desde el principio del fichero: réstales el del principio de tu
  función.
- Si el nombre no está en el juego, sale un mensaje (`Use of uninitialized value`) y la dirección está
  mal.

`make debug` no está en el `Makefile` de un juego. Usa `make -C rage1 debug`, que lee
`rage1/debug_script.cfg`. O escribe el tuyo en `Makefile.custom`, para tener el script con tu juego:

```
debug:
	fuse --machine 48 game-zx48.tap --debugger-command "$$(rage1/tools/r1sym.pl -m rage1/main.map < debug_script.cfg)"
```

JNext también tiene un depurador, que puede leer `main.map`: ver `jnext --help`.

### El fichero de mapa

`main.map` tiene una línea por cada función y cada variable, con su dirección. Úsalo cuando el emulador
dice una dirección y quieres saber qué hay ahí. `rage1/tools/map.sh rage1/main.map` lo muestra en el
orden de las direcciones, sin los nombres que no importan.

### Si algo no está en la pantalla

| Mira | Para saber |
|---|---|
| `build/game_data/` | si se ha leído tu fichero, y si un overlay ha ocupado su lugar |
| `build/generated/game_data.c` | qué ha entendido el build. Busca el nombre de tu pantalla o de tu enemigo |
| `build/generated/features.h` | si el motor tiene la parte que necesitas |
| `make mem` | si el juego está cerca del final de la memoria |

## La configuración del motor propia del juego: rage1-config.yml

`etc/rage1-config.yml`, en RAGE1, tiene las direcciones y los bancos que usa el motor. La mayoría de
los juegos no lo tocan nunca. Si el tuyo necesita otro valor, no cambies ese fichero: escribe un
`rage1-config.yml` en el directorio de tu juego, al lado de `game_data/`, solo con lo que cambia. Este
le da a un juego de ZX de 128K más sitio para sus datasets ([Memoria](16-MEMORY.md)):

```
interrupts:
  zx128:
    iv_table_addr: 0x8C00
    isr_vector_byte: 0x8D
    isr_vector_address: 0x8D8D
    base_code_address: 0x8D90
```

- El resto se toma del fichero del motor. Un valor o una lista tuyos sustituyen a los del motor.
- Basta un fichero para todas las máquinas, porque los valores están separados para cada una: `zx128`,
  `cpc-flat` (el CPC 464) y `cpc-banked` (el CPC 6128). Un overlay no puede tener uno.
- Lo que puedes cambiar: los cuatro valores de arriba, los bancos para datasets y codesets (`banking`)
  y las direcciones de la memoria del CPC (`memory_map`). Los comentarios del fichero del motor
  explican cada uno. `banked_functions` es del propio motor, y no se puede cambiar.
- El build se para si un nombre no existe en el fichero del motor, si un valor está vacío, no es un
  número o es de otro tipo, o si los cuatro valores de arriba no concuerdan entre sí. Los demás valores
  no se comprueban, así que cámbialos con cuidado.

[MEMORY-MAP.md](../../design/MEMORY-MAP.md) dice qué valores de `interrupts` son buenos, y por qué.

## Pasar un juego a un RAGE1 más nuevo

Tu juego recuerda la versión de RAGE1 que usa, y nunca la cambia por sí mismo. Para cambiarla:

1. Lee `CHANGELOG.md`, en RAGE1, desde tu versión hasta la nueva. Dice lo que tienes que cambiar en tus
   ficheros.
2. En el directorio del juego, trae la versión nueva. `<tag>` es su nombre; `git -C rage1 tag` las
   lista, después del primer comando:

   ```
   git -C rage1 fetch --tags
   git -C rage1 checkout <tag>
   git -C rage1 submodule update --init --recursive
   ```

3. Compila y prueba el juego: `make build`, `make run`.
4. Si todo va bien, guarda el cambio en tu juego:

   ```
   git add rage1
   git commit -m "Build with RAGE1 <tag>"
   ```

Para volver atrás, haz lo mismo con el `<tag>` antiguo.

Dos cambios que se encuentran los juegos antiguos:

- Después de la 0.7.5, los nombres de los ficheros llevan la máquina: `game.tap` es ahora
  `game-zx48.tap`. Cambia tus scripts y tu `.gitignore`, y borra los ficheros viejos. Un juego de CPC
  que quiere el disco y la cinta tiene que decir `BIN_TARGET dsk,cdt`.
- Desde la 0.7.7, `ACTIVE` y `CAN_CHANGE_STATE` van juntos, los dos o ninguno, y `CPC_COLOR_MAP` es una
  línea de la configuración del juego, no un bloque.

Si el juego es de la 0.6.0 o anterior, su `Makefile` es largo, y hay que cambiarlo por las dos líneas
[de arriba](#dos-sitios-desde-los-que-compilar). Sigue los pasos de "Migrating a game created with an
older RAGE1" en [USAGE-OVERVIEW.md](../../design/USAGE-OVERVIEW.md).

Cuando copies tu juego a otro ordenador con git, trae RAGE1 con él:

```
git clone --recursive <address of your game>
```

### La versión de z88dk

z88dk es el compilador de C. Cada RAGE1 está probado con una versión de él, la que dice
`etc/z88dk-version`. Si la tuya es otra, `make build` en un juego muestra un aviso y sigue. Lo más
probable es que el juego funcione, pero puede ser más grande o más pequeño, o no caber.

## Las herramientas

Están en el directorio `tools/` de RAGE1 (`rage1/tools/` desde tu juego). El build ejecuta algunas de
ellas por ti.

**Para crear tus datos**

| Herramienta | Qué hace |
|---|---|
| `mapgen.pl` | crea las pantallas a partir de un PNG con el mapa entero: ver [MAPGEN](15-MAPGEN.md) |
| `btilegen.pl <png>...` | crea BTiles a partir de un PNG con muchos tiles y del fichero `.tiledef` que está a su lado, que dice dónde está cada uno ([BTILEGEN.md](../../design/BTILEGEN.md)) |
| `tileset-mirror.sh -h\|-v <png>` | refleja un PNG de tiles y su `.tiledef` |
| `tileset-rotate.sh -r\|-l <png>` | los gira a la derecha o a la izquierda |
| `itemgen.pl` | crea los parches que ponen objetos en las pantallas, y que los quitan cuando el héroe llega a un lugar, a partir de una lista con una línea por cada objeto. Lo explica el principio del fichero |
| `inverse.pl <file>` | enciende los píxeles que están apagados en las líneas `PIXELS` y `MASK`, y al revés. El resultado sale en el terminal |
| `vmirror.pl <file>` | refleja esas líneas: la izquierda pasa a ser la derecha |
| `png2scr.pl <png>` | convierte un PNG de 256x192 en una pantalla de ZX (`.scr`) |
| `png2cpcscr.pl` | lo mismo para un CPC. No lo necesitas para `LOADING_SCREEN`: lo hace el build |
| `ZX-Spectrum.gpl`, `ZXBlue7.gpl`, `ZXYellow7.gpl` | paletas para GIMP |

**Para mirar un build**

| Herramienta | Qué hace |
|---|---|
| `memmap.pl -m <map>` | las secciones de un programa, sus direcciones y sus tamaños. `-s` lista todos sus nombres. `make mem` es más fácil de leer |
| `map.sh <map>` | los nombres de un fichero de mapa, en el orden de las direcciones |
| `r1size.sh` | el tamaño de cada fichero compilado (`make mem_obj`) |
| `r1sym.pl -m <map>` | cambia `{_name}` por su dirección en el texto que recibe |
| `dsinfo.sh` | lo que tiene cada dataset, en bytes (`zx128`) |
| `dsopt.pl [-p] [-n <screens>] <report>` | propone cómo repartir las pantallas entre los datasets, `<screens>` en cada uno (5 si no lo dices), para que repitan menos BTiles. Lee el informe que escribe MAPGEN con `--generate-btile-report <file>`. Con `-p` escribe los parches |
| `tapdump.pl <tap>` | los bloques de una cinta |

**Las que usa el build**

| Herramienta | Qué hace |
|---|---|
| `datagen.pl` | lee los ficheros `.gdata` y escribe el código C. Todos los mensajes sobre tus datos son suyos |
| `detect-platform.sh` | encuentra la máquina del juego |
| `merge-config.pl` | junta tu `rage1-config.yml` y el del motor |
| `banktool.pl` | pone los datasets y los codesets en los bancos |
| `loadertool.pl` | escribe el cargador |
| `plus3disc.pl`, `dsk-interleave.pl` | escriben los discos del +3 y ponen en orden los del CPC |

Los demás ficheros del directorio son para quienes trabajan en el motor.
[TOOLS.md](../../design/TOOLS.md) tiene más sobre algunas de estas.

## Errores frecuentes

Cuando falla un build, busca el **primer** error: los demás vienen a menudo de él. Está en el terminal,
no en `build.log`. Si nombra un fichero `.gdata` y una línea, mira ahí primero.

| Mensaje o síntoma | Por qué | Qué hacer |
|---|---|---|
| `A config file must be specified...` después de `make` | `make` a secas, en el directorio de RAGE1 | `make help`, o `make build-minimal` |
| `does not declare a PLATFORM` | no hay ningún `PLATFORM` en `game_data/game_config/` | escríbelo en la configuración del juego |
| `unknown platform '...' (accepted: zx48, zx128, cpc464, cpc6128)` | un nombre que no es uno de ellos, como `cpc` o `48` | usa uno de los cuatro |
| `does not declare an overlay for platform '...'` | pides una máquina para la que el juego no tiene nada | crea `<platform>/game_data/` en el juego, aunque esté vacío |
| `no JSP sources in external/jsp ...: run 'git submodule update --init'` | se copió RAGE1 sin sus submódulos | `git -C rage1 submodule update --init --recursive` |
| `external/jsp is at commit ..., but this RAGE1 records JSP ...` | has cambiado la versión de RAGE1, pero no sus submódulos | el mismo comando |
| `WARNING: z88dk commit ... is installed, but this RAGE1 version expects ...` | otra versión del compilador | el build sigue. Si falla, instala la versión que dice |
| `2cdt: command not found` | no está instalado el programa que hace las cintas del CPC | instálalo, o escribe solo `dsk` en `BIN_TARGET` |
| `'...' is not a target of platform ...` | un `BIN_TARGET` de otra máquina | ver la [tabla](#bin_target-los-tipos-de-fichero) |
| `the main binary ends at $..., ... bytes into ...` | el programa no cabe en la memoria | [Memoria](16-MEMORY.md) |
| `dataset_0.bin size (...) is greater than ... bytes` | demasiadas pantallas, o demasiados BTiles distintos, en un dataset | mueve pantallas a otro dataset, o prueba `SCREEN_STORE CELLMAP` |
| `these symbols must be below $C000` | el programa es tan grande que una parte está donde van los bancos | haz el programa más pequeño, o lleva funciones a un codeset |
| `undefined symbol: __malloc_heap` | tu código llama a `malloc()`, y con JSP no lo hay | usa un array fijo |
| `undefined symbol: _...` | llamas a una función que no existe, o a una parte del motor que el juego no tiene | mira el nombre, sin su primer `_`. Ver también `features.h` |
| `undefined symbol: _debug_panic` en un build de depuración | no hay `DEBUG_AREA` | añádela |
| `__DEBUG_AREA_should_be_defined_when_usng_debug_out__` | hay un `debug_out()`, y ninguna `DEBUG_AREA` | añade la zona, o quita la llamada |
| `LOADING_SCREEN must be exactly 6912 bytes long` | el fichero de `SCR=` no es una pantalla de ZX | vuelve a hacerlo, o usa `PNG=` |
| `there is no build to run: run 'make build' first` | has ejecutado `make run` antes del primer build, o después de `make clean` | `make build` |
| `FUSE cannot load what the last build makes` | el juego solo genera un `nex` | añade `tap` a `BIN_TARGET`, o `make run` |
| `Existing game directory ... found, won't overwrite!` | el directorio para `make new-game` tiene ficheros | elige otro |
| `RAGE1_OUT_DIR ... is not empty and was not made by RAGE1_OUT_DIR` | el directorio tiene otros ficheros | da uno nuevo |
| El juego que arranca no es el último | `make run` en el directorio de RAGE1 arranca el último juego que se compiló ahí. O el fichero es uno viejo, que ya no está en `BIN_TARGET` | vuelve a compilar, y borra los ficheros viejos |
| No se ve un cambio en una imagen o en un fichero `.gdata` | al fichero lo sustituye uno del overlay | mira en `rage1/build/game_data/` |

## Ver también

- Juegos de demostración: todos se compilan con `make build-<name>`. `games/default` y
  `games/damage_mode` tienen una `DEBUG_AREA`, y `games/minimal_jsp` y `games/default_jsp` tienen
  overlays para los dos CPC.
- [De qué está hecho un juego](02-GAME-LAYOUT.md), [Memoria](16-MEMORY.md) y
  [El Amstrad CPC](17-CPC.md).
- [BIN-TARGETS.md](../../design/BIN-TARGETS.md), [USAGE-OVERVIEW.md](../../design/USAGE-OVERVIEW.md),
  [FUSE-DEBUG.md](../../design/FUSE-DEBUG.md) y [TOOLS.md](../../design/TOOLS.md).
