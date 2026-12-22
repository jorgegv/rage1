_[English version](../TUT150-DATASETS.md)_

# Usar bancos de memoria extra para los datos del juego

En el [capítulo 13](TUT130-BUILD128.md) compilamos nuestro juego para el
Spectrum 128K, y el build nos pidió algo nuevo: un `DATASET` para cada
pantalla.  Les dimos a las cuatro pantallas el mismo, el dataset 0, sin
hacer demasiadas preguntas.  En este capítulo vemos qué es un dataset,
dónde vive en la memoria del 128K, y por qué el juego final reparte sus
pantallas en dos datasets.

## Dónde van los datos del juego

En el Spectrum 48K todo está en un mismo sitio: el programa principal, de
`0x5F00` hacia arriba, contiene el código del motor, nuestro propio código
y todos los datos del juego (pantallas, BTiles, sprites, reglas...).
Cuantas más pantallas tiene nuestro juego, menos sitio queda.

El Spectrum 128K tiene 80 KB más de RAM, en cinco bancos extra de 16 KB,
pero el Z80 no puede verla toda a la vez: solo un banco cada vez, paginado
en `0xC000-0xFFFF`.  Y RAGE1 necesita ese rango de direcciones para sí
mismo: el final del programa principal y los datos de la librería de
sprites (las tablas de JSP, en `0xE840-0xFFFF`) están ahí.  Así que los
bancos extra no pueden contener datos que el juego use directamente: lo que
pongamos ahí hay que copiarlo a la memoria normal antes de poder usarlo.

Eso es un **dataset**: un grupo de pantallas, con todo lo que necesitan,
que el build compila, comprime y guarda en uno de los bancos extra.
Durante la partida, RAGE1 mantiene un dataset descomprimido en un buffer en
memoria baja, de `0x5B00` hacia arriba: el buffer de impresora del
Spectrum y, desde `0x5C00`, las variables del sistema y la zona de programa
de BASIC, que un juego RAGE1, como nunca vuelve a BASIC, puede quedarse
para él.  Cuando Marcos entra en una pantalla de otro dataset, el motor
pagina su banco, descomprime el dataset en el buffer, y vuelve a paginar el
banco 0.  Entrar en una pantalla del dataset que ya está descomprimido no
cuesta nada.

Los mapas de memoria completos, con todas las direcciones, están en
[MEMORY-MAP.md](../../MEMORY-MAP.md); el diseño de los datasets está en
[BANKING-DESIGN.md](../../BANKING-DESIGN.md).

## Qué va en un dataset

`datagen`, la herramienta de RAGE1 que convierte nuestros ficheros `.gdata`
en código C, pone en cada dataset:

- sus pantallas, con todo lo que hay colocado en ellas: los BTiles (también
  el del fondo), los enemigos, los objetos, las hotzones y las flow rules
  de la pantalla;
- los BTiles y los sprites que usan esas pantallas.

Algunas cosas se necesitan en todas partes, así que siempre se quedan en el
programa principal (el dataset *home*): el sprite del héroe y el de su
disparo, los BTiles de los objetos de inventario y de las vidas, las reglas
de los eventos del juego, y cualquier BTile con `DATASET home` en su
definición (ver `BTILE` en [DATAGEN.md](../../DATAGEN.md)), p. ej. para una
pantalla de menú que dibuje BTiles.

Un BTile o un sprite que usan pantallas de dos datasets se guarda en los
dos.  Y nuestros juguetes están en dos sitios: en el dataset home, porque
son objetos de inventario, y en el dataset 0, porque el dormitorio los
muestra en su sitio en el suelo (los contornos punteados) cuando Marcos los
trae de vuelta.

Lo que pasa en una pantalla no se pierde cuando su dataset se vuelve a
descomprimir: qué juguetes ha cogido Marcos, qué sitios del suelo del
dormitorio están ocupados, qué enemigos ha eliminado... el motor guarda ese estado en el
programa principal, no en el dataset.

## Repartir las pantallas

Este es el `zx128/game_data/patches/map/datasets.gdata` final:

```
// the 128K stage: on 128K every screen goes in a numbered dataset, which is
// kept compressed in a memory bank and unpacked when Marcos enters one of
// its screens
PATCH_SCREEN NAME=Bedroom
	DATASET		0
END_SCREEN

PATCH_SCREEN NAME=Hallway
	DATASET		0
END_SCREEN

PATCH_SCREEN NAME=LivingRoom
	DATASET		1
END_SCREEN

PATCH_SCREEN NAME=Garden
	DATASET		1
END_SCREEN
```

Aparte del comentario de arriba, el único cambio respecto al capítulo 13 es
el `1` de `LivingRoom` y `Garden`.
Agrupé las pantallas según anda Marcos: el dormitorio y el pasillo, en la
parte de arriba del mapa, en el dataset 0; el salón y el jardín, en la
parte de abajo, en el dataset 1.  Así el dataset solo cambia cuando Marcos
cruza la puerta entre el pasillo y el salón.

¿Para qué molestarse, si las cuatro pantallas cabían en el dataset 0?
Porque el buffer tiene un límite, y un juego de verdad lo alcanza pronto.
Vamos a ver los números.

## Comprobar los tamaños

Volvamos a compilar el juego para el 128K:

```
make build PLATFORM=zx128
```

Entre los mensajes del build ahora hay dos datasets, cada uno compilado,
medido y comprimido:

```
Compiling DATASET build/generated/datasets/dataset_0.bin ...
Compiling DATASET build/generated/datasets/dataset_1.bin ...
-- dataset_0.bin uncompressed size: 1948 bytes
Compressing DATASET build/generated/datasets/dataset_0.bin ...
-- dataset_0.zx0 compressed size: 1118 bytes
-- dataset_1.bin uncompressed size: 2025 bytes
Compressing DATASET build/generated/datasets/dataset_1.bin ...
-- dataset_1.zx0 compressed size: 873 bytes
```

y, un poco más adelante, dónde ha ido a parar todo:

```
Bank layout:
  Bank 1: DS-0(1118b) - DS-1(873b) - TOTAL: 1991 bytes
  Bank 3: TOTAL: 0 bytes
  Bank 4: RAGE1_RESERVED(10093b) - TOTAL: 10093 bytes
  Bank 6: CS-0(20b) - TOTAL: 20 bytes
  Bank 7: TOTAL: 0 bytes
```

Los dos datasets comprimidos caben en el banco 1, con sitio de sobra.  El
banco 4 es de RAGE1 (las partes del motor que se ejecutan desde un banco, y
la música del [capítulo 14](TUT140-MUSIC128.md)), y el banco 6 contiene un
codeset, que veremos en el [capítulo 16](TUT160-CODESETS.md).

`make mem` muestra la imagen completa:

```
    MEMORY AND BANK USAGE REPORT

BANKS 5,2,0 [Screen + RAGE1 Heap + Lowmem]

  SECTION       START  END     SIZE
  screen        $4000  $5aff   6912
  databuf       $5b00  $7af5   8182
  heap          $7af6  $7fff   1290
  intstk        $8000  $8183    388
  startup       $8184  $8566    995
  data          $8567  $96b5   4430
  bss           $96b5  $9ad4   1055
  code          $9ad4  $ccc5  12785
  smc           $ccc6  $cf7a    692
  jspdata       $e840  $ffff   6080

  TOTAL                       42811
  FREE                         6341

BANK 4 [RAGE1 code/dataset]

  SECTION                      SIZE
  rage1_code                  10093

  TOTAL                       10093
  FREE                         6291

BANK 1 [codeset/dataset]

  DATASET              SIZE   CSIZE
  dataset_0            1948    1118
  dataset_1            2025     873

  Max. allowed dataset size: 8182

  TOTAL                        1991
  FREE                        14393

BANK 6 [codeset/dataset]

  SECTION                      SIZE
  codeset_0                      20

  TOTAL                          20
  FREE                        16364
```

Compara el programa principal con el build de 48K del mismo juego: su
sección `data` (los datos inicializados, donde `datagen` pone los datos del
juego) ocupa aquí 4.430 bytes, y 7.873 bytes en el 48K, donde también
contiene las pantallas.  En el 128K se han ido al banco 1.

La línea en la que hay que fijarse es `databuf`: el buffer donde se
descomprimen los datasets, de `0x5B00` hacia arriba, y su tamaño es también
el `Max. allowed dataset size`.  Encima está el heap, que el motor necesita
para los sprites de la pantalla: el héroe, sus disparos y los enemigos de
la pantalla actual.  `datagen` lo dimensiona a partir del mayor número de
enemigos que tiene alguna pantalla, más el héroe y sus disparos, y el
buffer se queda con el resto de la memoria por debajo de `0x8000`.  Todos
los datasets, *sin comprimir*, tienen que caber en el buffer: si alguno no
cabe, el build se para con

```
** ERROR: dataset_N.bin size (<size> bytes) is greater than <max> bytes
```

Ahora compara con un único dataset.  El capítulo 13 mostraba uno, de 3660
bytes (1708 comprimidos), pero eso era antes de la música: desde el
[capítulo 14](TUT140-MUSIC128.md) el jardín también tiene una regla que
toca un efecto de sonido, y esa regla va en el dataset del jardín.  Así
que, para comparar lo mismo con lo mismo, volví a compilar el juego
terminado con las cuatro pantallas en el dataset 0.  El build dijo:

```
-- dataset_0.bin uncompressed size: 3673 bytes
Compressing DATASET build/generated/datasets/dataset_0.bin ...
-- dataset_0.zx0 compressed size: 1718 bytes
```

Destacan dos cosas:

- Los dos datasets juntos (1948 + 2025 = 3973 bytes, 1991 comprimidos) son
  *más grandes* que el único (3673 bytes, 1718 comprimidos).  Es el precio
  de repartir: las paredes, el suelo y el fantasma los usan pantallas de
  los dos datasets, así que cada dataset tiene su propia copia.

- Pero cada uno de ellos es mucho más pequeño que el único, y el buffer
  solo tiene que contener uno cada vez.  Esa es la clave: el buffer tiene
  sitio para 8.182 bytes, así que con pantallas como las nuestras (unos 900
  bytes cada una) un único dataset se llenaría con unas ocho pantallas.
  Con datasets, el límite ya no es el buffer sino los bancos, que guardan
  los datasets comprimidos: 16 KB cada uno, en los bancos 1, 3 y 7, y
  después lo que quede libre en los bancos 6 y 4.

## Elegir los datasets

Entonces, ¿cómo elegimos qué pantallas van juntas?  Unas cuantas reglas
prácticas:

- **Agrupa las pantallas que el héroe visita juntas.**  Moverse entre dos
  pantallas del mismo dataset es gratis; entrar en una pantalla de otro
  dataset supone descomprimirlo, lo que lleva un momento.  Un dataset por
  zona del mapa (la casa, el jardín, las cuevas...) funciona bien, y las
  puertas entre zonas son los únicos sitios donde cambia el dataset.

- **Agrupa las pantallas que comparten BTiles y sprites.**  Cada dataset
  tiene su propia copia de lo que usan sus pantallas, así que las pantallas
  que comparten gráficos desperdician menos espacio cuando están juntas.

- **Mantén todos los datasets por debajo del límite** que muestra
  `make mem`, con algo de margen para las pantallas que todavía no has
  dibujado.

[DATASET-TIPS.md](../../DATASET-TIPS.md) tiene más consejos, y RAGE1
también tiene una herramienta, `tools/dsopt.pl`, que agrupa las pantallas
según los BTiles que comparten.

Nuestro juego ahora cambia de dataset cuando Marcos baja del pasillo al
salón.  Este es el jardín, del dataset 1, en el 128K (Marcos ha recogido la
pelota y el camión por el camino):

![El jardín, en el dataset 1, en el Spectrum 128K](../img/150-garden128.png)

En el Spectrum 48K y en el CPC 464 nada de esto se aplica: no hay bancos de
memoria, todas las pantallas están en el programa principal, y las líneas
`DATASET` (que solo están en el subárbol `zx128/` de nuestro juego) ni
siquiera se leen.  El CPC 6128 sí tiene bancos de memoria, y RAGE1 también
usa datasets allí (ver [CPC-MEMORY-MAP.md](../../CPC-MEMORY-MAP.md)).
