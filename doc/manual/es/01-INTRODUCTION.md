_[English version](../01-INTRODUCTION.md)_

# Introducción

[Manual](README.md) · siguiente: [De qué está hecho un juego](02-GAME-LAYOUT.md)

RAGE1, el Retro Adventure Game Engine, hace juegos para el ZX Spectrum y el Amstrad CPC. Tú
describes el juego en ficheros de texto e imágenes PNG, y RAGE1 los convierte en un programa en una
cinta o en un disco. Este capítulo dice qué puede hacer RAGE1, qué tienes que instalar y cómo
compilar tu primer juego.

## Qué es RAGE1

RAGE1 es un *motor de juegos*: la parte de un juego que es igual en muchos juegos, ya escrita. Dibuja
las pantallas, mueve al héroe y a los enemigos, detecta cuándo se tocan, cuenta las vidas, lleva el
inventario, toca el sonido y lleva al héroe de una pantalla a la siguiente.

Tú le das el resto:

- los gráficos, como imágenes PNG o dibujados con caracteres en un fichero de texto
- las pantallas, y lo que hay en cada una
- las reglas de tu juego: "si el héroe tiene la llave y está en la puerta, ábrela"
- el menú, la introducción y el final del juego, con un poco de código C

La mayor parte de un juego RAGE1 son datos, no código. Los datos están en ficheros cuyo nombre
termina en `.gdata`. Este manual trata sobre todo de lo que puedes escribir en ellos.

## Para qué juegos sirve

RAGE1 es para juegos de aventuras de *pantallas fijas* (flip screens): el héroe camina por una
pantalla fija cada vez, y en una salida aparece la pantalla siguiente. El héroe se mueve en ocho
direcciones, coge cosas, esquiva a los enemigos o les dispara, y hace lo que piden las reglas del
juego.

| ZX Spectrum | Amstrad CPC |
|:---:|:---:|
| ![La pantalla del puente del juego por defecto en el ZX](../img/zx-default-bridge.png) | ![La pantalla inicial del juego por defecto en el CPC](../img/cpc-default-start.png) |
| `games/default` | `games/default` |
| ![El jardín del juego del tutorial en el ZX](../img/zx-tutorial-garden.png) | ![El dormitorio del juego del tutorial en el CPC](../img/cpc-tutorial.png) |
| `games/tutorial` | `games/tutorial` |
| ![Un laberinto hecho con MAPGEN en el ZX](../img/zx-mapgen-2.png) | ![Un juego con los 16 colores del modo 0 en el CPC](../img/cpc-mode0.png) |
| `games/mapgen` | `games/minimal_jsp_cpc_mode0` |

No tiene scroll ni gravedad: un juego con una pantalla que se desplaza, o uno de plataformas con
saltos, necesita código que el motor no tiene.

## Las máquinas

RAGE1 hace juegos para cuatro máquinas. Un juego dice para cuál es con la línea `PLATFORM` de su
configuración, y el mismo juego se puede compilar para varias de ellas.

| `PLATFORM` | Máquina | Memoria | Qué genera un build, si no pides otra cosa |
|---|---|---|---|
| `zx48` | ZX Spectrum 48K | 48K | una cinta, `game-zx48.tap` |
| `zx128` | ZX Spectrum 128K, +2, +3 | 128K | una cinta, `game-zx128.tap` |
| `cpc464` | Amstrad CPC 464 (también funciona en un 664 y un 6128) | 64K | una cinta, `game-cpc464.cdt` |
| `cpc6128` | Amstrad CPC 6128 | 128K | un disco, `game-cpc6128.dsk` |

Empieza con `zx48`: es la más pequeña y la que tiene menos cosas que aprender. Necesitas `zx128` o
`cpc6128` cuando el juego no cabe. En el Spectrum también necesitas `zx128` para la música, porque un
48K solo tiene su beeper; los dos CPC pueden tocarla. Los demás tipos de fichero (discos para el +3,
programas para el ZX Spectrum Next, discos para el CPC 464...) están en [Compilar, ejecutar y
depurar](18-BUILDING.md); lo que cambia en el CPC está en [El Amstrad CPC](17-CPC.md).

RAGE1 dibuja con una de dos librerías. Un juego de ZX puede usar cualquiera de ellas, con la línea
`GFX_BACKEND` de su configuración:

- **SP1** es la que se usa por defecto en el ZX. Solo funciona ahí.
- **JSP** ocupa menos memoria y funciona en las dos máquinas. El CPC siempre la usa.

Si empiezas un juego nuevo, elige `GFX_BACKEND JSP`: te queda más memoria libre, y puedes llevar el
juego al CPC. Ver [La configuración del juego](04-GAME-CONFIG.md).

## Qué necesitas

| Herramienta | Para qué |
|---|---|
| [z88dk](https://github.com/z88dk/z88dk/wiki) 2.5, con SDCC | el compilador de C y el ensamblador |
| Perl 5 y algunos módulos, `m4`, `make`, `git`, `rsync` | las herramientas de RAGE1 |
| [bas2tap](https://github.com/speccyorg/bas2tap) | las cintas del ZX |
| [2cdt](https://github.com/cpcitor/2cdt) | los builds para el CPC |
| [JNext](https://www.jnext.es) | para ejecutar el juego en el ZX (Fuse también vale) |
| [Caprice32](https://github.com/ColinPitrat/caprice32) | para ejecutar el juego en el CPC |

Se trabaja en Linux, o en Windows con Cygwin o WSL2. La lista completa, con el comando que instala
los paquetes en cada sistema, está en [REQUIREMENTS](../../REQUIREMENTS.md) (en inglés).

También hay una imagen Docker que lleva dentro todas las herramientas del build, pero ningún
emulador: ver [su README](../../../docker/README.md). El [primer capítulo del
tutorial](../../tutorial/es/TUT010-REQUIREMENTS.md) explica las dos formas de instalar, paso a paso,
con una prueba al final.

También necesitas un editor de texto y, para los gráficos, un editor de imágenes que pueda guardar
ficheros PNG, como GIMP. Si dibujas el mapa del juego como una imagen,
[Tiled](https://www.mapeditor.org/), un editor de mapas gratuito, lo hace mucho más fácil: ver [Dibujar el
mapa con MAPGEN](15-MAPGEN.md#dibujar-el-mapa-con-tiled).

## Tu primer build

Descarga RAGE1 con git. `--recursive` es necesario: trae también la librería JSP.

```
git clone --recursive https://github.com/jorgegv/rage1.git
cd rage1
```

En Linux, dile al terminal dónde está z88dk. `env.sh` busca un directorio llamado `z88dk` al lado del
de RAGE1; si el tuyo está en otro sitio, define antes `Z88DK`. Hazlo una vez en cada terminal nuevo:

```
export Z88DK=$HOME/z88dk        # only if it is not beside rage1
source env.sh
```

Ahora compila uno de los juegos de demostración, y ejecútalo:

```
make build target_game=games/minimal
make run
```

El build tarda un minuto o dos, y termina con estas líneas:

```
Building final TAP game-zx48.tap...
Checking all compiler sections in MMAP.INC...
Build completed SUCCESSFULLY
```

El juego es el fichero `game-zx48.tap`. `make run` lo abre en el emulador:

![El juego mínimo: el héroe, un corazón y tres vidas](../img/zx-minimal.png)

Mueve al héroe con las teclas Q (arriba), A (abajo), O (izquierda) y P (derecha), y dispara con la
barra espaciadora. La tecla Y para el juego, y otra vez Y lo reanuda.

`make build` sin `target_game` compila el juego de demostración más grande, `games/default`, para el
ZX Spectrum 128K. Para compilar un juego para otra de sus máquinas, añade `PLATFORM`:

```
make build target_game=games/default PLATFORM=cpc6128
make run
```

Esto solo funciona con las máquinas para las que el juego está preparado: la tabla de los [juegos de
demostración](#los-juegos-de-demostración) dice cuáles son.

## Tu propio juego

Tu juego no va dentro del directorio de RAGE1. Tiene el suyo, y RAGE1 es una parte de él. Desde el
directorio de RAGE1:

```
git init ../mygame
make new-game target=../mygame
```

El directorio tiene que ser nuevo, o estar vacío salvo por su `.git`. `make new-game` copia allí el
juego de demostración `games/minimal`, y esto es lo que obtienes:

```
mygame/
    Makefile        two lines, that use the build of RAGE1
    game_data/      the .gdata files: the game
    game_src/       your C code: here, a menu that starts the game at once
    rage1/          RAGE1, as a git submodule
```

- Un *submódulo de git* es una copia de otro proyecto dentro del tuyo, fijada en una versión. Tu
  juego se compila siempre con el RAGE1 que hay en `rage1/`, que no cambia hasta que tú lo cambies:
  un RAGE1 más nuevo nunca estropea un juego que ya has terminado.
- `git init` no es obligatorio. Sin él, `rage1/` es una simple copia (un clon) y no un submódulo.
- No tienes que cambiar nada dentro de `rage1/`.

A partir de ahora trabajas en el directorio de tu juego:

```
cd ../mygame
make build
make run
```

`make build` deja allí el juego (`game-zx48.tap`). `make mem` dice cuánta memoria usa.

Si descargas tu juego de su propio repositorio git en otro ordenador, usa `git clone --recursive`,
para que RAGE1 venga con él. Cómo cambiar a un RAGE1 más nuevo, y las demás opciones del build, están
en [Compilar, ejecutar y depurar](18-BUILDING.md).

¿Qué cambiar primero? Abre los ficheros de `game_data/` en tu editor y míralos junto a [De qué está
hecho un juego](02-GAME-LAYOUT.md), que los recorre todos.

## Los juegos de demostración

Los juegos del directorio `games/` de RAGE1 son pequeños, y la mayoría existe para mostrar, o para
probar, una sola cosa. Cuando un capítulo de este manual explica algo, nombra el juego que lo usa:
abre sus ficheros y copia de ellos.

Estos son los que conviene mirar primero:

| Juego | Máquinas | Qué muestra |
|---|---|---|
| `minimal` | zx48, cpc464 | El juego más pequeño: una pantalla, un héroe, un disparo. `make new-game` lo copia |
| `tutorial` | zx48, zx128, cpc464 | El juego que se hace en el tutorial: 4 pantallas, MAPGEN, objetos, reglas, y música en el 128K |
| `default` | zx128, cpc6128 | Un poco de todo: enemigos, objetos, crumbs, BTiles animados, música, una pantalla de carga, una fuente, datasets, un codeset |
| `default_jsp` | zx128, cpc464, cpc6128 | El mismo juego con JSP, también en los 4 colores del CPC |
| `mapgen` | zx48, cpc464 | Pantallas que hace MAPGEN a partir de una sola imagen PNG del mapa |

Y estos muestran un tema cada uno:

| Juego | Máquinas | Qué muestra |
|---|---|---|
| `crumbs` | zx128, cpc6128 | Crumbs: cosas que el héroe coge y que se cuentan |
| `damage_mode` | zx128, cpc6128 | Un héroe con salud, y a salvo durante un momento después de un golpe |
| `get_weapon` | zx128, cpc6128 | Un héroe que no puede disparar hasta que encuentra el arma |
| `blobs` | zx128, cpc6128 | Datos binarios tuyos dentro del programa (`BINARY_DATA`) |
| `monochrome` | zx128, cpc6128 | Una zona de juego de un solo color |
| `colour_themes` | zx48, cpc6128 | Colores que el jugador elige en el menú |
| `vortex2` | zx128, cpc6128 | Música hecha con Vortex Tracker II |
| `minimal_jsp` | zx48, cpc464, cpc6128 | `minimal` con JSP |
| `overlay_shadow` | zx128 | Un fichero del juego sustituido para una máquina |
| `sub_bufs_48`, `sub_bufs_128`, `sub_bufs_cpc` | zx48; zx128, cpc6128; cpc464, cpc6128 | Código que se ejecuta una sola vez, mientras carga el juego (SUBs) |
| `minimal_jsp_cpc_mode1`, `..._mode2`, `..._mode0`, `..._mode0_imask` | cpc464, cpc6128 | Los modos de vídeo del CPC |
| `palette_cpc`, `palette_mono_cpc` | cpc464, cpc6128 | Colores que cambian durante el juego |
| `loadscreen_cpc`, `loadscreen_wait_cpc`, `loadscreen_mode0_cpc`, `loadscreen_mode2_cpc` | cpc464, cpc6128 | Pantallas de carga en el CPC |
| `minimal_audio_cpc`, `minimal_vortex2_cpc` | cpc464 | Música en el CPC, hecha con Arkos Tracker 2 y con Vortex Tracker II |
| `cpc-banked-test` | cpc6128 | Datasets y codesets en el CPC 6128 |

La primera máquina de cada fila es la que toma `make build`; para las otras, añade `PLATFORM=...`.
`00cpc-compile-test` y `00cpc-banked-compile-test` no son juegos: solo comprueban que el motor
compila.

## Este manual y el tutorial

El [tutorial](../../tutorial/es/README.md) hace un solo juego, desde un directorio vacío hasta un
programa terminado para tres máquinas. Explica cada cosa cuando ese juego la necesita, y solo hasta
donde la necesita.

Este manual va por temas. Cada capítulo toma una parte de un juego y dice todo lo que puedes escribir
sobre ella, con ejemplos cortos que no dependen unos de otros. Si nunca has hecho un juego con RAGE1,
haz primero el tutorial, o lee aquí los capítulos 1 a 3 y ve después al tema que necesites.

Los documentos de [doc/design](../../design/) (en inglés) son para quien quiera saber cómo funciona
el motor por dentro.

## Palabras que se usan en este manual

| Palabra | Significado |
|---|---|
| **atributo** | Los dos colores de una celda de la pantalla del ZX (*tinta* y *papel*), y si tienen brillo o parpadean |
| **banco** | Un trozo de 16K de la memoria extra de una máquina de 128K. El programa solo ve uno cada vez |
| **BTile** | Abreviatura de "big tile" (tile grande): un gráfico de una o más celdas que no se mueve, como un árbol, una pared o una llave |
| **build** | Hacer la cinta o el disco a partir de los ficheros del juego, con `make build`. También se dice *compilar* |
| **celda** | Un cuadrado de 8x8 píxeles de la pantalla. La pantalla del ZX tiene 32 columnas y 24 filas de ellas |
| **codeset** | Un grupo de funciones tuyas que vive en un banco. Solo en máquinas de 128K |
| **crumb** | "Miga": una cosa pequeña que el héroe recoge al tocarla, y que se cuenta: una moneda, una píldora |
| **DATAGEN** | La herramienta de RAGE1 que lee los ficheros `.gdata`. Sus errores son los que ves cuando un build se para enseguida |
| **dataset** | Un grupo de pantallas, con sus gráficos y sus reglas, que está comprimido en un banco y se descomprime cuando el héroe entra en una de sus pantallas |
| **directiva** | Una línea de un fichero `.gdata`: una palabra como `NAME` u `OBSTACLE`, y sus valores |
| **flag** | Un valor que solo es "sí" o "no", y que las reglas ponen y comprueban: "la puerta está abierta" |
| **frame** | Un dibujo de una animación. También, el tiempo que tarda la pantalla en dibujarse una vez: 1/50 de segundo |
| **GDATA** | Los ficheros de texto que describen el juego, y la forma de escribirlos |
| **hotzone** | Un rectángulo invisible de una pantalla. Las reglas comprueban si el héroe está en ella: así se hacen las salidas |
| **máscara** | La parte de un sprite que dice cuáles de sus píxeles dejan ver el fondo |
| **objeto** | Una cosa que el héroe coge y lleva en el inventario |
| **overlay** | Los ficheros que un juego cambia o añade para una sola máquina |
| **pantalla** | Una de las habitaciones o lugares del juego |
| **parche** | Un bloque de un fichero `.gdata` que cambia algo que ha definido otro fichero |
| **plataforma** | La máquina para la que se compila un juego: `zx48`, `zx128`, `cpc464` o `cpc6128` |
| **pluma** (*pen*) | En el CPC, uno de los pocos colores (2, 4 o 16) que puede tener a la vez toda la pantalla |
| **regla** | "Si se cumplen estas condiciones, haz estas acciones": la lógica del juego |
| **secuencia** | Los frames de una animación, en el orden en que se muestran |
| **sprite** | Un gráfico que se mueve: el héroe, un enemigo, una bala |
| **SUB** | Un "single use binary" (binario de un solo uso): código que se ejecuta una vez, cuando carga el juego, y deja libre su memoria |
| **zona de juego** | La parte de la pantalla donde ocurre el juego, y dentro de la cual se mueve el héroe |

## Errores frecuentes

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `zcc: command not found` | El terminal no sabe dónde está z88dk | `source env.sh` en este terminal |
| `env.sh: no z88dk at ...; set Z88DK to the z88dk directory` | z88dk no está al lado de RAGE1 | `export Z88DK=<directorio>`, y otra vez `source env.sh` |
| `** Error: detect-platform.sh: '.../game_data/game_config' not found` | `target_game` no es el directorio de un juego | Mira la ruta: tiene que ser el directorio que contiene `game_data` |
| `** Error: game '...' does not declare an overlay for platform '...'` | Has pedido una máquina para la que el juego no está preparado | Elige una de las tablas de arriba, o [añade un overlay](03-GDATA-FILES.md#ficheros-para-una-sola-máquina-overlays) |
| `Existing game directory ... found, won't overwrite!` | `make new-game` quiere un directorio nuevo o vacío | Dale otro |
| `** Error: there is no build to run: run 'make build' first` | `make run` ejecuta el último build, y no hay ninguno | `make build` |
| `make run` en el CPC no encuentra `cap32` | Busca Caprice32 en `~/src/cpc/caprice32` | `make run CAP32DIR=<su directorio>` |

## Ver también

- [De qué está hecho un juego](02-GAME-LAYOUT.md), el siguiente capítulo
- [El tutorial](../../tutorial/es/README.md)
- [REQUIREMENTS](../../REQUIREMENTS.md): qué hay que instalar
- [Compilar, ejecutar y depurar](18-BUILDING.md)
