_[English version](../TUT130-BUILD128.md)_

# Compilar para 128K

Nuestro juego está terminado y cabe en el Spectrum 48K, así que ¿para qué
molestarse con el 128K?  Por dos motivos: memoria y sonido.  El Spectrum
128K tiene 128 KB de RAM en ocho bancos de 16 KB, y RAGE1 usa los bancos
extra para las pantallas del juego, para código del juego y para música,
así que un juego de 128K puede ser mucho más grande que uno de 48K.  Y el
128K tiene un chip de sonido de verdad, el AY, que usaremos para la música
en el [siguiente capítulo](TUT140-MUSIC128.md).

La buena noticia es que RAGE1 gestiona los bancos de memoria por nosotros:
solo tenemos que decir qué pantallas van juntas, y compilar el juego para el
128K.

## Un juego, dos máquinas

En el [capítulo 2](TUT020-SKELETON.md) pusimos `PLATFORM zx48` en
`game_data/game_config/Game.gdata`, y dije que lo cambiaríamos aquí.  Hay
dos formas de hacerlo:

- Si solo quieres un juego de 128K, cambia la línea a `PLATFORM zx128`,
  dale a cada pantalla la línea `DATASET` que veremos más abajo, y compila
  el juego como siempre.
- Si quieres conservar el juego de 48K, deja `PLATFORM zx48` como está, y
  pon lo que necesita la versión de 128K en un directorio aparte, `zx128/`.
  Así `make build` sigue compilando el juego de 48K, y
  `make build PLATFORM=zx128` compila el de 128K.

Yo quiero los dos, así que elijo la segunda forma (y nos vendrá bien otra
vez en el [capítulo 17](TUT170-CPC.md), cuando portemos el juego al Amstrad
CPC).  El directorio `zx128` del juego tiene la misma estructura que el
propio juego: `zx128/game_data` y `zx128/game_src`.  Al compilar para el
128K, el build copia sus ficheros encima de los `game_data` y `game_src`
del juego: un fichero con un nombre nuevo se añade, y un fichero con la
misma ruta sustituye al del juego.  `make build PLATFORM=zx128` en un juego
`zx48` necesita el directorio `zx128/game_data`, o se para enseguida: el
juego "does not declare an overlay for platform 'zx128'".  Los detalles
están en [Ficheros para una sola
máquina](../../manual/es/03-GDATA-FILES.md#ficheros-para-una-sola-máquina-overlays), en el
manual.

## Cada pantalla necesita un dataset

En el 128K, RAGE1 mantiene las pantallas del juego fuera de la memoria
principal: las pantallas se agrupan en _datasets_, y cada dataset se
comprime y se guarda en uno de los bancos de memoria extra.  Cuando Marcos
entra en una pantalla de otro dataset, el motor descomprime ese dataset en
un buffer de la memoria principal, donde se queda mientras Marcos se mueve
por sus pantallas.  La memoria principal solo necesita sitio para un
dataset cada vez, así que el juego puede tener muchas más pantallas.

En el 48K todas las pantallas están en la memoria principal, así que
nuestras pantallas no dicen nada de datasets.  En el 128K, cada pantalla
necesita una línea `DATASET` con el número de su dataset.  Podríamos
añadir la línea a cada pantalla en `game_data/map/`, pero entonces el build
de 48K también la tendría.  En su lugar, la añadimos solo para el 128K con
un _parche_: un fichero que cambia cosas que ya están definidas.
`PATCH_SCREEN` añade líneas a una pantalla, y su fichero va en un
directorio `patches/map`:

```
mkdir -p zx128/game_data/patches/map
```

Ahí creé el fichero `zx128/game_data/patches/map/datasets.gdata`, con todas
las pantallas en el dataset 0 para empezar:

```
// the 128K stage: every screen in dataset 0
PATCH_SCREEN NAME=Bedroom
	DATASET		0
END_SCREEN

PATCH_SCREEN NAME=Hallway
	DATASET		0
END_SCREEN

PATCH_SCREEN NAME=LivingRoom
	DATASET		0
END_SCREEN

PATCH_SCREEN NAME=Garden
	DATASET		0
END_SCREEN
```

En el manual, `DATASET` se describe en
[Pantallas](../../manual/es/07-SCREENS.md#dataset), y los parches en [Los ficheros
GDATA](../../manual/es/03-GDATA-FILES.md#parches-cambiar-lo-que-ya-está-definido).  Nuestras cuatro pantallas son pequeñas y caben en un dataset;
en el [capítulo 15](TUT150-DATASETS.md) las repartimos en dos, y vemos por
qué y cuándo merece la pena hacerlo.

Si te olvidas de una pantalla, el build te avisa.  Esto es lo que me salió
cuando me dejé la de `Garden`:

```
SCREEN: build/game_data/map/Garden.gdata, line 2: screen 'Garden' has no numeric DATASET ('home'): on zx128 and cpc6128 every SCREEN needs DATASET <n>, the 'home' default only applies on zx48 and cpc464
*** 1 errors were found in configuration
```

## Compilar y ejecutar

Ahora compilamos para el 128K:

```
make build PLATFORM=zx128
```

El build tarda algo más que el de 48K, y su salida tiene algunas partes
nuevas.  Estas son las líneas más interesantes:

```
Game Configuration : TidyUp
Build Configuration: 128K
...
Compiling DATASET build/generated/datasets/dataset_0.bin ...
-- dataset_0.bin uncompressed size: 3660 bytes
Compressing DATASET build/generated/datasets/dataset_0.bin ...
-- dataset_0.zx0 compressed size: 1708 bytes
Compiling CODESET build/generated/codesets/codeset_0.bin ...
...
Bank layout:
  Bank 1: DS-0(1708b) - TOTAL: 1708 bytes
  Bank 3: TOTAL: 0 bytes
  Bank 4: RAGE1_RESERVED(4912b) - TOTAL: 4912 bytes
  Bank 6: CS-0(20b) - TOTAL: 20 bytes
  Bank 7: TOTAL: 0 bytes
...
Build completed SUCCESSFULLY
```

Nuestro dataset 0 se comprime a menos de la mitad de su tamaño, y va al
banco 1 (`DS-0`).  El banco 4 contiene el código en banco del propio RAGE1,
y el banco 6 un codeset (`CS-0`), que explico más abajo.  Para qué sirve
cada banco está en "Distribution of memory banks in 128K mode" en
[MEMORY-MAP.md](../../design/MEMORY-MAP.md).

El resultado es ahora `game-zx128.tap`, para el 128K.  `make run` sabe
para qué máquina fue el último build, y arranca JNext como un Spectrum 128K
(`jnext --machine 128k game-zx128.tap`, si lo ejecutas a mano):

```
make run
```

![Tidy Up! en el Spectrum 128K](../img/130-zx128.png)

El juego se ve igual que antes, como debe ser: la diferencia está dentro.

Hay otra cosa que ha cambiado sin que hagamos nada.  La función que cuenta
las partidas jugadas, del [capítulo 11](TUT110-FUNCTIONS.md), está en
`game_src/codeset_0/` y se declara con `CODESET=0` en `Game.gdata`.  En el
48K eso no significaba nada; en el 128K, la función va ahora a un banco de
memoria propio, un _codeset_.  El [capítulo 16](TUT160-CODESETS.md) explica
los codesets.

Si estás compilando el juego del tutorial del repositorio de RAGE1, el
comando es, en el directorio de RAGE1:

```
make build target_game=games/tutorial PLATFORM=zx128
```

Su directorio `zx128/` tiene el estado final de los capítulos 13 a 16, con
la música del siguiente capítulo y los dos datasets del capítulo 15.
