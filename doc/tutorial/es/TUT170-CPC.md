_[English version](../TUT170-CPC.md)_

# Portar el juego al Amstrad CPC

Nuestro juego está terminado en el ZX Spectrum, tanto en el 48K como en el
128K.  En este último capítulo lo llevamos a otra máquina: el Amstrad CPC.
Aquí es donde elegir JSP en el [capítulo 2](TUT020-SKELETON.md) da sus
frutos: JSP funciona en las dos máquinas, y el motor RAGE1 también, así que
los mismos ficheros de datos del juego, los mismos gráficos PNG y el mismo
código C compilan para el CPC.  Lo que tenemos que añadir son solo unas
pocas líneas de parámetros del CPC.

Aun así, el CPC es una máquina distinta, y antes de portar el juego merece
la pena saber en qué se diferencia, y cómo trata RAGE1 cada diferencia.

## El Amstrad CPC para un autor de Spectrum

**La pantalla.**  La pantalla del Spectrum es de 256x192 píxeles, 32x24
celdas de carácter, y sus colores salen de los atributos: cada celda de 8x8
tiene un color de tinta y uno de papel.  El CPC no tiene atributos: cada
píxel tiene su propio color, sacado de una pequeña paleta de _pens_
(tintas).  El CPC tiene tres modos de vídeo:

- Modo 0: 160x200 píxeles (20x25 celdas), 16 pens
- Modo 1: 320x200 píxeles (40x25 celdas), 4 pens
- Modo 2: 640x200 píxeles (80x25 celdas), 2 pens

**La paleta.**  Cada pen puede ser cualquiera de los 27 colores del CPC
(los _colores del firmware_, numerados de 0 a 26), pero los pens son
compartidos por toda la pantalla: en modo 1 toda la pantalla tiene solo 4
colores, pero son 4 que eliges tú.  En el Spectrum es al revés: 15 colores
fijos, pero 2 cualesquiera de ellos en cada celda.

**El sonido.**  El CPC no tiene beeper: tiene un chip de sonido AY, el
mismo que el Spectrum 128K.

**Discos y cintas.**  El CPC 464 tiene unidad de cinta, y el CPC 6128 una
unidad de disco (y es habitual un 464 con una unidad de disco añadida).
RAGE1 genera las dos cosas: una imagen de disco y una imagen de cinta.

**Los modelos.**  El CPC 464 tiene 64K de RAM y no tiene bancos de memoria,
como un Spectrum 48K; el CPC 6128 tiene 128K, en bancos, como un Spectrum
128K.  RAGE1 compila para los dos: `PLATFORM cpc464` y `PLATFORM cpc6128`.
Un build de CPC 464 también funciona en un CPC 6128.

**El firmware.**  El firmware de la ROM del CPC (su "sistema operativo") es
dueño de parte de la RAM, y de las interrupciones.  Un juego RAGE1 se queda
con toda la máquina al arrancar: apaga el firmware, ejecuta su propia
rutina de interrupción, y usa esa RAM para las tablas de JSP.  Así que un
juego no puede llamar al firmware; no te hará falta, ya que el motor lo
hace todo.

Cómo distribuye RAGE1 la memoria del CPC está en
[CPC-MEMORY-MAP.md](../../design/CPC-MEMORY-MAP.md), y todo lo que hay que saber
para hacer un juego de CPC está en [El Amstrad CPC](../../manual/es/17-CPC.md), en el
manual.  Solo necesitamos una pequeña parte.

## Elegir el modelo de CPC y el modo

Porté el juego al **CPC 464**.  Nuestro juego es un juego de 48K con una
etapa de 128K por encima: el CPC 464, sin bancos, acepta el juego de 48K
tal como está, mientras que un build de CPC 6128, con bancos, volvería a
necesitar los datasets del capítulo 15.  Y el build de CPC 464 también
funciona en un CPC 6128, así que todo el mundo puede jugarlo.

Como modo de vídeo elegí el **modo 1**: 320 píxeles de ancho, así que los
256 píxeles de nuestra pantalla de Spectrum caben con sitio de sobra, y los
gráficos se ven igual que en el Spectrum; y 4 colores, suficientes para
conservar los colores principales del juego.  El modo 1 es también el modo
por defecto de RAGE1 en el CPC (el parámetro `CPC_MODE 1`).  RAGE1 también
puede usar los otros modos, ver "Otros modos de vídeo" más abajo.

## El subárbol cpc464

En el [capítulo 13](TUT130-BUILD128.md) añadimos al juego un subdirectorio
`zx128`, con los ficheros que solo necesita el build de 128K.  El port al
CPC funciona igual: un subdirectorio `cpc464`, cuyos `game_data` y
`game_src` se copian encima de los del juego cuando compilamos para el CPC
464.  El directorio del juego queda ahora así:

```
mygame
├── game_data
├── game_src
├── zx128
│   └── game_data
└── cpc464
    └── game_data
        └── patches
            └── game_config
                └── cpc464.gdata
```

Sin un directorio `cpc464/game_data`, el juego no se puede compilar para el
CPC 464: `make build PLATFORM=cpc464` se para con un error que te dice que
lo añadas.

No queremos cambiar nada del juego para el CPC, solo añadir algunos
parámetros a la configuración del juego.  Así que, como hizo la etapa de
128K, el subárbol no sustituye a `Game.gdata`: lo parchea, con un bloque
`PATCH_GAME_CONFIG`, que añade sus parámetros a los de `Game.gdata`.  Esta
es mi primera versión de
`cpc464/game_data/patches/game_config/cpc464.gdata`:

```
PATCH_GAME_CONFIG
	BIN_TARGET		dsk,cdt
	CPC_MODE		1
	CPC_SCREEN_POSITION	LEFT=4
END_GAME_CONFIG
```

- `BIN_TARGET dsk,cdt`: los ficheros a generar, un disco y una cinta.  Sin
  él, un build para CPC 464 genera solo la cinta, que tarda minutos en
  cargar.

- `CPC_MODE 1`: modo 1, con 4 colores.  Es el valor por defecto, pero me
  gusta verlo escrito.

- `CPC_SCREEN_POSITION LEFT=4`: dónde va la pantalla del Spectrum en la
  pantalla del CPC.  Todas nuestras zonas de la pantalla (`GAME_AREA`,
  `TITLE_AREA` y las demás, [capítulo 5](TUT050-SCREENS.md)) están en
  celdas del Spectrum, 32 columnas de ancho, y la pantalla del modo 1 tiene
  40: con `LEFT=4` quedan 4 columnas vacías a cada lado, así que el juego
  queda centrado.  Sin esto, el juego quedaría en la esquina superior
  izquierda de la pantalla.

Como están en el subárbol `cpc464`, estos parámetros solo los ve el build
de CPC 464.  En el manual, consulta [Compilar, ejecutar y
depurar](../../manual/es/18-BUILDING.md) para `BIN_TARGET`, [El Amstrad
CPC](../../manual/es/17-CPC.md) para `CPC_MODE`, `CPC_SCREEN_POSITION` y `CPC_PALETTE`,
y [Los ficheros GDATA](../../manual/es/03-GDATA-FILES.md#patch_game_config) para
`PATCH_GAME_CONFIG`.

## Compilar para el CPC

Compilamos para el CPC igual que hicimos para el 128K, nombrando la
plataforma, en el directorio del juego:

```
make build PLATFORM=cpc464
```

El build termina con estas líneas:

```
Checking the link map against the cpc-flat memory map (code from 0x0100)...
  OK: program $0100-$932C, image to $8854, 7558 bytes free (load_limit $A6FC; bss up to $B0B3; stack $0100 down, 192 bytes kept)
Build completed SUCCESSFULLY (cpc-flat)
```

y copia dos ficheros al directorio del juego:

- `game-cpc464.dsk`: una imagen de disco.  El juego es el fichero `GAME` del
  disco.
- `game-cpc464.cdt`: una imagen de cinta del mismo juego.

`make mem` dice cuánta memoria usa el juego en el CPC 464, como hacía en el
Spectrum: ver "Reading `make mem` and the section check" en
[CPC-MEMORY-MAP.md](../../design/CPC-MEMORY-MAP.md).

Si estás trabajando en el repositorio de RAGE1 en vez de en tu propia copia
del juego, el comando es `make build target_game=games/tutorial
PLATFORM=cpc464`.

## Ejecutar el juego en Caprice32

El emulador de CPC que uso es
[Caprice32](https://github.com/ColinPitrat/caprice32).  Después de un build
para CPC, `make run` lo arranca con `game-cpc464.dsk`, como un CPC 464 con
unidad de disco, y teclea `RUN"GAME.` por ti, así que el juego arranca enseguida.

`make run` necesita saber dónde está Caprice32.  Ejecuta `$(CAP32DIR)/cap32`
con el fichero de configuración `$(CAP32DIR)/cap32.cfg`, y `CAP32DIR` es
`~/src/cpc/caprice32` salvo que digas otra cosa.  Ahí es donde lo tengo yo:
compilo Caprice32 desde sus fuentes, y el programa y su fichero de
configuración están los dos en su directorio.  Si el tuyo está en otro
sitio, indica el directorio:

```
make run CAP32DIR=$HOME/caprice32
```

Si instalaste Caprice32 con su propio `make install`, o con un paquete de
tu distribución de Linux, el programa y el fichero de configuración están
en sitios distintos.  `make install` pone el programa en
`/usr/local/bin/cap32` y la configuración en `/etc/cap32.cfg` (un paquete
puede poner el programa en otro sitio: `which cap32` te dice dónde).
Entonces indica los dos: `CAP32` es el programa, y `CAP32DIR` el
directorio de `cap32.cfg`:

```
make run CAP32=/usr/local/bin/cap32 CAP32DIR=/etc
```

También puedes ponerlos una vez en tu entorno, p. ej. con `export
CAP32=/usr/local/bin/cap32 CAP32DIR=/etc` en el fichero de arranque de tu
shell, y entonces basta con `make run`.

Si usas la imagen Docker, dentro no hay emulador: ejecuta Caprice32 en tu
propio ordenador, en el directorio de tu juego:

```
cap32 -a 'run"GAME.' game-cpc464.dsk
```

`-a` teclea el comando por ti cuando arranca el CPC (si Caprice32 no
encuentra sus ROMs, dale también su fichero de configuración: `-c
<path>/cap32.cfg`).  Sin `-a`, teclea `RUN"GAME` y Return en el prompt del
CPC.  Tal como viene, Caprice32 es un CPC 6128, y nuestro juego también
funciona en él.  La línea de comandos completa que usa `make run`, como un
CPC 464, está en [USAGE-OVERVIEW.md](../../design/USAGE-OVERVIEW.md), sección
"Running in Caprice32".

En Windows y macOS, puede que JNext y Caprice32 no estén en tu `PATH`
después de instalarlos: añade sus directorios, o teclea la ruta completa
del programa.

Primero sale el menú, después la intro, y después de ellos el juego:

![El menú en el CPC](../img/170-cpc-menu.png)

![El juego en el CPC, con la paleta de datagen](../img/170-cpc-auto-palette.png)

¡Funciona!  El mismo juego, con los mismos gráficos... pero algo falla con
los colores: las vidas de Marcos, amarillo brillante en el Spectrum, son de
color blanco (se ve gris).

## La paleta

Para entender qué ha pasado, tenemos que ver cómo colorea RAGE1 nuestros
gráficos de Spectrum en modo 1.  Nuestros BTiles se dibujan a partir de
ficheros PNG, pero siguen siendo gráficos de Spectrum: cada celda de 8x8
tiene un color de tinta y uno de papel.  En modo 1, RAGE1 dibuja los
píxeles de tinta de cada celda con el pen de su color de tinta, y los
píxeles de papel con el pen de su color de papel.  Cada sprite se dibuja
con un pen.  Pero solo hay 4 pens, y nuestro juego usa más de 4 colores,
así que algunos colores tienen que compartir pen.

¿Qué 4 colores?  Cuando el juego no lo dice, los elige datagen: los pens 0
y 1 son el papel y la tinta de `DEFAULT_BG_ATTR` (negro y blanco, en
nuestro juego), y los pens 2 y 3 son los otros dos colores que más celdas
de 8x8 usan en los BTiles y los sprites.  datagen escribe la paleta que ha
elegido en un comentario en `build/generated/features.h`, en el directorio
de RAGE1:

```
// CPC_MODE 1 palette: firmware colours 0,13,3,26
```

Los colores del firmware 0 y 13 son el negro y el blanco, de
`DEFAULT_BG_ATTR`; el 3 es el rojo, el color de las paredes, y el 26 es el
blanco brillante, el color de los muebles.  datagen cuenta las celdas de
cada BTile una vez por cada vez que está colocado en las pantallas: nuestra
pared es un BTile pequeño de 2x2, solo 4 celdas, pero está colocado por
toda la casa, así que el rojo consigue un pen.  ¿Y el amarillo de las
vidas?  El icono de las vidas no está colocado en ninguna pantalla (el
motor lo dibuja en la zona de las vidas), así que sus 4 celdas cuentan una
sola vez, y el amarillo perdió frente a los colores de las paredes y los
muebles.

Un color que no está en la paleta se dibuja con el pen cuyo color es el más
parecido.  Para nuestro amarillo brillante es el blanco, así que las vidas
se dibujan en blanco.

La solución es elegir la paleta nosotros mismos, con `CPC_PALETTE`: los
colores del firmware de los pens 0 a 3.  Quiero negro para el fondo, rojo
para las paredes, blanco para la mayoría de los gráficos, y amarillo
brillante para las vidas:

```
// the CPC stage: the Amstrad CPC 464 build, in mode 1 (4 colours), with the
// 32 columns of the ZX screen in the middle of the 40 of the CPC.
// The palette: without CPC_PALETTE datagen picks black, white (looks
// grey), red and bright white (the colours of most cells of the graphics
// on the screens), and the bright yellow lives come out white; so the
// palette is given here: firmware colours 0 (black), 3 (red), 13 (white)
// and 24 (bright yellow)
PATCH_GAME_CONFIG
	BIN_TARGET		dsk,cdt
	CPC_MODE		1
	CPC_SCREEN_POSITION	LEFT=4
	CPC_PALETTE		0,3,13,24
END_GAME_CONFIG
```

Este es el `cpc464/game_data/patches/game_config/cpc464.gdata` final del
juego.  El color del firmware 3 es el rojo, el 13 el blanco y el 24 el
amarillo brillante (el color del CPC en el que se convierte cada color del
Spectrum está en la tabla de `CPC_COLOR_MAP` en [el
manual](../../manual/es/17-CPC.md#cpc_color_map-a-qué-color-del-cpc-va-cada-color-del-zx)).  El pen 0 es el fondo, el color de las
celdas donde no se dibuja nada, así que es el negro de nuestro
`DEFAULT_BG_ATTR`.  Volvemos a compilar y ejecutar:

![El juego en el CPC, con su propia paleta](../img/170-cpc-bedroom.png)

Ahora las vidas vuelven a ser amarillas.  Pero nada es gratis: con solo 4
pens, el blanco brillante ha desaparecido, y los muebles se dibujan en
blanco, el color más parecido.  Elegir la paleta de un juego en modo 1
siempre es elegir a qué colores renunciar (el modo 0, más abajo, tiene 16
colores, a cambio de un precio).

## Qué ha cambiado, y qué no

Ese es todo el port: un fichero.  Todo lo demás es el juego que
construimos para el Spectrum:

- **Los gráficos** son los mismos ficheros PNG.  Para gráficos con más de
  dos colores en una celda, o dibujados para el CPC, un BTile o un sprite
  también puede tener sus propios gráficos de CPC, `CPC_PNG_DATA` (ver
  [el manual](../../manual/es/17-CPC.md#gráficos-para-el-cpc-cpc_png_data)).

- **El texto** se dibuja con la tinta y el papel de `DEFAULT_BG_ATTR` en
  modo 1, sea cual sea el color con el que lo imprime el juego: el menú,
  que en el Spectrum es amarillo, blanco y cian, en el CPC sale todo de un
  solo color.

- **El código C** del capítulo 11 compila para el CPC tal como está,
  porque solo usa funciones del motor: p. ej. `input_wait_key()` de
  `rage1/input.h` en vez de las funciones propias de z88dk para el
  Spectrum.  Si tu juego tiene código propio, lee [Código para las dos
  máquinas](../../manual/es/17-CPC.md#código-para-las-dos-máquinas) en el manual.

- **Los efectos de sonido** del capítulo 12 son efectos de beeper, y el CPC
  no tiene beeper: RAGE1 toca un efecto del AY parecido para cada uno, sin
  ningún cambio en el juego (`CPC_SOUND_MAP` te deja elegirlos).  Por eso
  también nuestras reglas y funciones de juego tocan los sonidos por su
  nombre de evento (`PLAY_SOUND SOUND_ITEM_GRABBED` en una regla,
  `audio_sfx_play( SOUND_GAME_WON )` en C): un efecto de beeper nombrado
  directamente no compila para el CPC.

- **El codeset** del capítulo 16: el CPC 464 no tiene bancos, así que el
  contador de partidas jugadas va en el programa principal, como en el
  48K.

- **Las teclas** son las mismas: Q, A, O, P y Espacio.

## El CPC 6128

El CPC 6128 tiene 128K en bancos, como el Spectrum 128K, y RAGE1 los usa de
la misma forma: datasets, codesets y música en los bancos (ver
[CPC-MEMORY-MAP.md](../../design/CPC-MEMORY-MAP.md), mapa de memoria S).  Un build
de CPC 6128 de nuestro juego necesitaría un subárbol `cpc6128` con los
parámetros del CPC, como `cpc464`, y otra vez los datasets de la etapa de
128K (el `zx128/game_data/patches/map/datasets.gdata` del [capítulo
15](TUT150-DATASETS.md)), ya que un build solo usa el subárbol de su propia
plataforma.  El juego no necesita la memoria extra, así que lo dejé en el
CPC 464.

## Otros modos de vídeo

El modo 1 con 4 colores no es la única forma de dibujar el juego en el CPC.
`CPC_MODE` tiene otros valores:

- `1_MONO`: modo 1 con solo 2 colores, los de `DEFAULT_BG_ATTR`; los
  gráficos ocupan la mitad de memoria.
- `1_IMASK`: como `1`, pero los sprites ocupan la mitad de memoria.
- `2`: modo 2, 2 colores, y los gráficos del Spectrum dibujados a la mitad
  de ancho.
- `0`: modo 0, 16 colores, pero solo 20 columnas: el juego necesita su
  propio mapa y sus propios gráficos de CPC.

Se comparan uno al lado del otro, con su memoria, en
[el manual](../../manual/es/17-CPC.md#cpc_mode-el-modo-de-vídeo).

## El final

Y eso es todo: nuestro juego funciona en tres máquinas, a partir de los
mismos ficheros.  Espero que este tutorial te ayude a construir tu propio
juego con RAGE1.  Si es así, ¡me encantaría que me lo contaras!
