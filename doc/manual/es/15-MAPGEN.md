_[English version](../15-MAPGEN.md)_

# Dibujar el mapa con MAPGEN

[Manual](README.md) · anterior: [Color](14-COLOUR.md) · siguiente: [Memoria](16-MEMORY.md)

Puedes escribir las pantallas de tu juego a mano, con una línea para cada pared, como en
[Pantallas](07-SCREENS.md). O puedes dibujar todo el mapa como una sola imagen en un editor de imágenes, y
dejar que una herramienta, MAPGEN, escriba las pantallas por ti: las paredes, los objetos, las puertas, y
las reglas que llevan al héroe de una pantalla a la siguiente. Este capítulo explica cómo preparar las
imágenes, cómo ejecutar la herramienta, y cómo añadir lo demás a mano.

![El mapa de games/mapgen: seis pantallas en una sola imagen](../img/15-map.png)

(Las líneas azules y los nombres no están en la imagen. Muestran dónde está cada pantalla.)

## En pocas palabras

Necesitas dos imágenes PNG, y un fichero de texto para cada una:

| Fichero | Qué es |
|---|---|
| `test-tiles.png` | El **tileset**: los gráficos con los que construyes el mapa |
| `test-tiles.tiledef` | Una lista de los gráficos del tileset: nombre, posición y tamaño |
| `map.png` | El **mapa**: todas las pantallas, una al lado de otra, dibujadas con esos gráficos |
| `map.mapdef` | Una lista de las pantallas: nombre, título, y dónde empieza el héroe |

Pon los cuatro en `game_data/png/`. Después, en el directorio de tu juego:

```
rage1/tools/mapgen.pl --screen-cols 24 --screen-rows 16 \
	--game-area-top 1 --game-area-left 1 \
	--hero-sprite-width 16 --hero-sprite-height 16 \
	--auto-hotzones --generate-check-map \
	--game-data-dir game_data \
	game_data/png/test-tiles.png game_data/png/map.png
```

MAPGEN escribe los BTiles, las pantallas y las reglas en `game_data`, como ficheros GDATA normales, y tú
compilas el juego como siempre. Esta es la segunda pantalla del mapa de arriba, en el juego:

![La pantalla Corridor de games/mapgen, en marcha](../img/zx-mapgen-3.png)

Los ficheros de los ejemplos son los de `games/mapgen`, donde el mapa tiene un nombre más largo.

## Paso 1: el tileset

Dibuja tu decorado en un PNG, sobre una cuadrícula de **celdas** de 8x8 píxeles. Un **BTile** es un gráfico
hecho de una o más celdas (ver [BTiles](05-BTILES.md)). Este es `test-tiles.png` ampliado, con los números
de sus columnas y filas de celdas:

![El tileset con su cuadrícula de celdas](../img/05-tiles.png)

- Usa los 15 colores del ZX, y no más de dos en cada celda. Las reglas están en [BTiles](05-BTILES.md).
  Para el CPC puedes [dibujar con sus colores](#los-colores-en-el-cpc).
- Pinta el fondo de negro puro.
- Puedes tener varios tilesets, cada uno con su `.tiledef`.

### El fichero .tiledef

Tiene el mismo nombre que el PNG, con `.tiledef` en lugar de `.png`, y está en el mismo directorio. Cada
línea es un BTile:

```
# name          row col width height type
candy           0 0 2 2 item
candy_holder    0 2 2 2 decoration
desk            0 12 4 3 obstacle
bed             4 0 5 3 obstacle
wall_1x1        4 5 1 1 obstacle
wall_4x2        4 5 4 2 obstacle
redpill         4 9 1 1 crumb type=RedPill
```

| Campo | ¿Obligatorio? | Qué es |
|---|---|---|
| nombre | sí | Letras, dígitos y `_`. No se puede repetir en el fichero |
| fila, columna | sí | La celda superior izquierda. La primera celda de la imagen es 0 0 |
| ancho, alto | sí | El tamaño en celdas. **Primero va el ancho** |
| tipo | no | Qué es en el mapa: ver más abajo. Por defecto, `obstacle` |
| `type=<name>` | para un crumb | El nombre de su `CRUMB_TYPE` en la configuración del juego |

Los tipos son:

| Tipo | Qué escribe MAPGEN en la pantalla | Más información |
|---|---|---|
| `obstacle` | `OBSTACLE` | [Pantallas](07-SCREENS.md) |
| `decoration` | `DECORATION` | [Pantallas](07-SCREENS.md) |
| `harmful` | `HARMFUL` | [Pantallas](07-SCREENS.md) |
| `item` | `ITEM` | [Objetos y crumbs](10-ITEMS.md) |
| `crumb` | `CRUMB` | [Objetos y crumbs](10-ITEMS.md) |

Los campos se separan con espacios o tabuladores. Las líneas vacías se ignoran, y también todo lo que va
detrás de un `#`.

Dos BTiles pueden compartir celdas, como `wall_1x1` y `wall_4x2` arriba. MAPGEN prueba primero los más
grandes, y un BTile grande ocupa menos memoria que muchos pequeños.

## Paso 2: el mapa

Dibuja todas las pantallas en un solo PNG, una al lado de otra, como en la primera imagen de este capítulo.
Copia los gráficos del tileset y pégalos **sobre la cuadrícula de 8x8 píxeles**. El ancho del mapa tiene
que ser un múltiplo del ancho de una pantalla, y el alto un múltiplo de su alto. Con pantallas de 24x16
celdas, es decir, 192x128 píxeles, un mapa de 3x2 pantallas tiene 576x256 píxeles.

- El espacio vacío es negro puro (`000000`), o transparente, que MAPGEN lee como negro.
- En el mapa no puede haber nada más: ni texto, ni píxeles retocados, ni enemigos. Cada celda que no es
  negra tiene que ser igual a una celda del tileset, también en sus colores.
- Puedes reflejar o girar un gráfico cuando lo pegas. MAPGEN lo reconoce, y escribe el BTile que hace
  falta. Con `--cpc-colors` [tiene que estar en un tileset](#los-colores-en-el-cpc).
- Un gráfico tiene que estar entero dentro de una pantalla. Si lo corta el borde entre dos pantallas, sus
  celdas se colocan como obstáculos, sea cual sea su tipo.
- Una pantalla toda negra no es una pantalla del juego: no se escribe nada para ella. Una que solo tiene
  hotzones dibujadas tampoco lo es.

> Un **obstáculo** de menos de 6 celdas (una silla de 2x2, por ejemplo) no se busca entero. Se coloca como
> BTiles separados de una celda. En el juego se ve igual. Los demás tipos se buscan enteros sea cual sea su
> tamaño. Y como cualquier celda del tileset se puede reconocer por sí sola, una celda sin línea en el
> `.tiledef` también es un obstáculo.

### Dibujar el mapa con Tiled

[Tiled](https://www.mapeditor.org/) es un editor de mapas gratuito, y hace este paso mucho más fácil que un
editor de imágenes: eliges gráficos de tus tilesets y pintas con ellos, siempre sobre la cuadrícula. MAPGEN
no lee los ficheros propios de Tiled: el mapa se exporta como una imagen PNG. Los nombres de abajo son los
de Tiled 1.12, en inglés.

1. **Crea el mapa**: *File > New > New Map...*, con orientación `Orthogonal`, tamaño `Fixed` y tiles de
   8 px x 8 px. El tamaño del mapa va en celdas y cuenta todas sus pantallas: 3x2 pantallas de 24x16
   celdas son 72x32 tiles.
2. **Añade cada tileset**: *File > New > New Tileset...*, de tipo `Based on Tileset Image`. La imagen es el
   mismo PNG que le das a MAPGEN. Los tiles son de 8 px x 8 px, `Margin` y `Spacing` valen 0, y `Use
   transparent color` está desactivado.
3. **Dibuja** en una capa de tiles. En la vista *Tilesets*, arrastra el ratón por todas las celdas de un
   gráfico, y colócalo con el *Stamp Brush* (`B`). `X` e `Y` lo reflejan, y `Z` lo gira: MAPGEN lo
   reconoce, pero [no con `--cpc-colors`](#los-colores-en-el-cpc). Deja sin tiles el espacio
   vacío: en la imagen es transparente, y MAPGEN lo lee como negro.
4. **Exporta la imagen**: *File > Export As Image...*, a `game_data/png/map.png`, con `Use current zoom
   level` y `Draw tile grid` desactivados. La imagen tiene que tener el tamaño exacto del mapa: 72x32 tiles
   son 576x256 píxeles. Una capa que está oculta en Tiled, por ejemplo una con las puertas, no sale en la
   imagen, y nada te avisa: muestra todas las capas antes de exportar.
5. **Ejecuta MAPGEN** con esa imagen, como en el [paso 4](#paso-4-ejecutar-mapgen).

Para ver dónde acaba cada pantalla, ve a *Edit > Preferences*, `Interface`, y pon en `Major grid` el tamaño
de una pantalla, aquí 24 por 16 tiles. Esas líneas de la cuadrícula se ven más marcadas. No salen en la
imagen.

**Las hotzones que dibujas tú** (ver [más abajo](#puertas-que-dibujas-tú)) también pueden ser tiles. Haz un
PNG de 8x8 píxeles, todo del color de las hotzones (`00FF00`), y añádelo a Tiled como un tileset más. Pinta
con él las puertas en una capa propia, encima de las demás. **No le des ese PNG a MAPGEN**, ni pongas esa
celda en tus tilesets, o se tomará por un BTile. Los rectángulos de las capas de objetos de Tiled no
sirven para esto: no están rellenos de un color liso.

**Desde la línea de comandos**, `tmxrasterizer`, una herramienta que viene con Tiled, hace la misma imagen
sin abrir el editor:

```
QT_QPA_PLATFORM=offscreen tmxrasterizer --no-smoothing map.tmx game_data/png/map.png
```

`map.tmx` es el mapa tal como lo guarda Tiled. `QT_QPA_PLATFORM=offscreen` es para un ordenador sin
pantalla, como un servidor. Las capas ocultas tampoco salen aquí. Puedes poner el comando
[en el Makefile](#ejecutarlo-desde-el-makefile).

### El fichero .mapdef

Da un nombre y otros datos a cada pantalla. Tiene el mismo nombre que el mapa, con `.mapdef` en lugar de
`.png`. Cada línea es una pantalla:

```
# row col values
0 0 name=StartScreen title=The_Start hero.startup_xpos=28 hero.startup_ypos=28
0 1 name=Corridor title=The_Corridor hero.startup_xpos=28 hero.startup_ypos=28
1 0 hero.startup_xpos=58 hero.startup_ypos=58
```

| Campo | ¿Obligatorio? | Qué es |
|---|---|---|
| fila, columna | sí | La posición de la pantalla en el mapa, en pantallas. La primera es 0 0 |
| `name=` | no | El nombre de la pantalla. Sin él, `AutoScreen_<row>_<column>`: `AutoScreen_001_000` |
| `title=` | no | El título que muestra el juego. Escribe `_` por cada espacio |
| `hero.startup_xpos=`, `hero.startup_ypos=` | **sí** | Dónde empieza el héroe en esa pantalla, en píxeles. El build se para si una pantalla no los tiene |
| `dataset=` | en juegos de 128K | El número del dataset, el grupo de pantallas en memoria: ver [Memoria](16-MEMORY.md) |
| `<key>=<value>` | no | Cualquier otra pareja se escribe en la pantalla como una línea `KEY value` |
| `<line>.<key>=<value>` | no | Las parejas con la misma palabra antes del punto se escriben en una sola línea: `LINE KEY=value KEY=value` |

- Un valor no puede tener espacios dentro, ni los hay alrededor del `=`. MAPGEN se para si encuentra una
  palabra sin `=`.
- No uses dos veces el mismo nombre de pantalla: MAPGEN se para si dos pantallas tienen el mismo.
- Las líneas vacías se ignoran, y también todo lo que va detrás de un `#`.

El fichero es opcional para MAPGEN, pero el juego necesita la posición del héroe, así que en la práctica lo
escribes siempre, con una línea para cada pantalla que no esté vacía.

## Paso 3: las puertas

Una **hotzone** es un rectángulo invisible que hace algo cuando el héroe está encima (ver
[Pantallas](07-SCREENS.md)). Una puerta entre dos pantallas son dos hotzones, una a cada lado, y dos
[reglas](11-RULES.md) que llevan al héroe al otro lado. MAPGEN lo hace todo, de una de estas dos formas.

### Puertas automáticas: --auto-hotzones

Con `--auto-hotzones`, una puerta es un **hueco en la pared entre dos pantallas**: una parte del borde sin
obstáculos a ninguno de los dos lados. No dibujas nada.
Este es el hueco entre `StartScreen` y `Corridor`, ampliado:

![El hueco entre dos pantallas, con una hotzone a cada lado del borde, y los dos sitios donde aparece el héroe](../img/15-door.png)

- En verde, las dos hotzones, de 8 píxeles de ancho, una a cada lado del borde (la línea azul).
- En amarillo, dónde aparece el héroe cuando va hacia la derecha. Está justo fuera de la otra hotzone, así
  que no vuelve enseguida. En magenta, dónde aparece cuando va hacia la izquierda.
- Conserva su altura: ir a la izquierda o a la derecha solo cambia su X, e ir hacia arriba o hacia abajo
  solo su Y.

Lo que cierra un hueco es un **obstáculo**. El suelo puede tener decoraciones, objetos o crumbs: la puerta se
hace igual. Un tile de suelo tiene que ser `decoration` en su `.tiledef`: las celdas que no están ahí son
obstáculos.

MAPGEN solo hace una puerta **donde cabe el héroe**:

- El hueco tiene que ser tan grande como el héroe, o más.
- Al otro lado, el sitio donde aparece tiene que estar libre: el ancho de la hotzone más el tamaño del héroe,
  24 píxeles desde el borde para un héroe de 16. No pongas ahí obstáculos, ni BTiles `harmful`. Si solo está
  libre una parte, la puerta está solo en esa parte.
- **La mejor puerta tiene el mismo hueco en las paredes de las dos pantallas.** Si solo una de ellas tiene
  pared, el héroe puede llegar al borde por un lado del hueco. Entonces MAPGEN hace más corta la hotzone, para
  que solo pase por donde cabe. Para eso, el hueco tiene que ser de 3 celdas o más para un héroe de 2 (en
  píxeles, el doble del héroe menos 9).

Cuando no puede hacerlo bien, MAPGEN da un [aviso](#errores-frecuentes) con el sitio. Cada sentido de
una puerta se mira por separado: si puede ir pero no volver, el aviso es sobre la vuelta.

No hay puerta automática donde has [dibujado una hotzone](#puertas-que-dibujas-tú) junto al borde. Si no quieres
una puerta, cierra la pared con un obstáculo.

### Puertas que dibujas tú

También puedes dibujar una hotzone en el mapa: un rectángulo relleno de verde brillante (`00FF00`), o del
color que indiques en `--hotzone-color`. Esto funciona con `--auto-hotzones` y sin él.

![Un mapa con un rectángulo verde en cada borde entre dos pantallas](../img/demo-map-3x2-screens-24x16-with-switch-zones.png)

| Lo dibujas | Obtienes |
|---|---|
| Cruzando el borde de dos pantallas | Una puerta: una hotzone a cada lado, y las dos reglas |
| Dentro de una pantalla | Una hotzone sin reglas. Las reglas las escribes tú: una trampa, un interruptor, una escalera a otro piso... |
| Encima de más de dos pantallas | Un error |

- Puede empezar en cualquier píxel, no solo en la cuadrícula. Su tamaño mínimo es de 4x4 píxeles, y el
  máximo, una pantalla. MAPGEN se para si encuentra una más pequeña.
- Deja separadas las hotzones que dibujas. Dos que se tocan pueden salir como una sola, o con
  otros tamaños, y una demasiado pequeña que toca otra más grande se ignora sin ningún mensaje.
- El resto de las celdas que toca tiene que ser negro.
- El rectángulo verde del centro de la segunda pantalla es una hotzone dentro de una sola pantalla.
- Una puerta necesita 5 píxeles o más a cada lado del borde: sobre una más estrecha, el héroe no está encima. Y
  lo lleva al otro lado también si hay una pared en medio, o un obstáculo donde aparece. MAPGEN te avisa de las dos cosas, pero
  escribe la puerta como la dibujaste.
- Una hotzone en una pantalla sin BTiles, o que cruza el borde con una así, se deja fuera. MAPGEN te dice
  cuál es.
- Tus gráficos pueden tener verde brillante: los píxeles de un BTile nunca son parte de una hotzone. Pero si
  un tileset tiene celdas solo de verde brillante y negro, una celda de una hotzone puede ser igual a una de
  ellas, y MAPGEN la toma por ese BTile, no por la hotzone. En ese caso, elige otro color para las
  hotzones con `--hotzone-color`, uno que no uses en ningún gráfico. MAPGEN te avisa si la celda es toda
  verde, pero no si tiene algo de negro.

## Paso 4: ejecutar MAPGEN

**Ejecútalo desde el directorio de tu juego**, y escribe los nombres de las imágenes desde ahí, empezando
por `game_data/`. MAPGEN escribe esos nombres tal cual en los BTiles, y el build los busca desde el
directorio del juego.

Dale el mapa y todos los tilesets, en cualquier orden. La imagen que no tiene `.tiledef` es el mapa.

### Opciones obligatorias

| Opción | Qué es |
|---|---|
| `--screen-cols <n>` | Ancho de cada pantalla del mapa, en celdas, de 1 a 80: ver [más abajo](#el-tamaño-de-las-pantallas) |
| `--screen-rows <n>` | Alto de cada pantalla del mapa, en celdas, de 1 a 25 |
| `--game-area-top <n>` | Primera fila de la zona de juego, de 0 a 24: lo mismo que el `TOP` de `GAME_AREA` |
| `--game-area-left <n>` | Primera columna de la zona de juego, de 0 a 79: lo mismo que el `LEFT` de `GAME_AREA` |
| `--hero-sprite-width <n>` | Ancho del sprite del héroe, en píxeles: sus `COLS` x 8 |
| `--hero-sprite-height <n>` | Alto del sprite del héroe, en píxeles: sus `ROWS` x 8 |
| `--game-data-dir <dir>` | Dónde escribir los ficheros, normalmente `game_data` |

La zona de juego es la parte de la pantalla donde ocurre el juego. Se define en la
[configuración del juego](04-GAME-CONFIG.md). Las pantallas del mapa tienen que caber en ella. Si cambias
la zona de juego o el tamaño del héroe, vuelve a ejecutar MAPGEN.

### El tamaño de las pantallas

Una pantalla del mapa puede ser tan grande como la pantalla de la máquina:

| Máquina | Columnas x filas, como máximo |
|---|---|
| ZX | 32x24 |
| CPC, modos `1`, `1_MONO` y `1_IMASK` | 40x25 |
| CPC, modo `2` | 80x25 |
| CPC, modos `0` y `0_IMASK` | 20x25 |

- Con `CPC_SCREEN_POSITION`, el CPC tiene menos: resta `LEFT` de las columnas y `TOP` de las filas
  (ver [El Amstrad CPC](17-CPC.md#cpc_screen_position-dónde-está-el-juego-en-la-pantalla)).
- MAPGEN no sabe cuál es la máquina, así que siempre acepta hasta 80x25. Es el build el que comprueba
  los tamaños. `GAME_AREA` tiene que caber en la pantalla de la máquina. Si las pantallas del mapa son
  más grandes que esa pantalla, el build se para. Si solo son más grandes que `GAME_AREA`, sigue, con
  un aviso para cada cosa que no tiene nada dentro de ella: **mira los avisos**, porque esas cosas no
  se verán. Lo que solo se sale en parte se recorta, y no hay ningún aviso.
- **Un juego para el ZX y el CPC** puede tener un solo mapa para los dos, con pantallas que quepan en
  el más pequeño: hasta 32x24, o hasta 20 columnas si el juego de CPC está en modo 0.
- O puede tener un mapa para cada máquina. Ejecuta MAPGEN otra vez con el mapa del CPC, sus tamaños y
  `--game-data-dir cpc464/game_data`: los ficheros van al
  [overlay](17-CPC.md#un-solo-juego-para-el-zx-y-el-cpc-overlays) del CPC 464. Da a las pantallas los mismos nombres en los dos
  ficheros `.mapdef`, para que las del CPC sustituyan a las otras.

### Los colores en el CPC

Un mapa y sus tilesets se pueden dibujar de dos formas para el CPC:

| Dibujas con | Opción | Modos | En cada celda |
|---|---|---|---|
| Los 15 colores del ZX | ninguna | `1`, `1_IMASK`, `1_MONO`, `2` | 2 colores |
| Los 27 colores del CPC | `--cpc-colors` | `0`, `0_IMASK`, `1`, `1_IMASK` | cualquier color de la paleta |

**Con los colores del ZX**, el mismo mapa sirve para el ZX y el CPC. MAPGEN escribe los gráficos del ZX
(`PNG_DATA`), y en los modos `1` y `1_IMASK` eliges los colores con
[`CPC_COLOR_MAP`](17-CPC.md#cpc_color_map-a-qué-color-del-cpc-va-cada-color-del-zx). MAPGEN convierte cualquier otro
color en el más parecido del ZX, y entonces puede tomar dos tiles por el mismo. Los modos `0` y `0_IMASK` no
dibujan estos gráficos.

**Con `--cpc-colors`**, MAPGEN escribe gráficos del CPC,
[`CPC_PNG_DATA`](17-CPC.md#gráficos-para-el-cpc-cpc_png_data):

- **Elige primero la paleta**, y dibuja el mapa y todos los tilesets solo con sus colores. Sus valores RGB están en
  [la tabla de los colores del CPC](17-CPC.md#qué-cambia-si-conoces-el-zx): cada uno de rojo, verde y azul es `00`, `80` o `FF`.
  MAPGEN toma cualquier otro valor como el más parecido, con un aviso. No mira la paleta: la compilación se para si
  un color no está en ella.
- El espacio vacío del mapa es negro, como siempre. El juego lo muestra con el color de la pluma 0.
- **Cada gráfico tiene que estar en un tileset tal como está en el mapa.** MAPGEN no los gira ni los refleja,
  porque `CPC_PNG_DATA` no puede hacerlo. Para usarlos girados o reflejados, haz otro tileset con ellos, y dáselo
  también a MAPGEN. Estas herramientas lo escriben, con su `.tiledef`, en el directorio donde las ejecutas:

```
cd game_data/png
../../rage1/tools/tileset-rotate.sh -r tiles.png	# a la derecha, en tiles_rr.png (-l: a la izquierda)
../../rage1/tools/tileset-mirror.sh -h tiles.png	# izquierda y derecha, en tiles_mh.png (-v: arriba y abajo)
```

- Un gráfico que no está en ningún tileset es un error. Uno que solo tiene verde brillante y negro puede parecer una
  hotzone. Si tienes gráficos así, elige otro color para las hotzones con `--hotzone-color`, uno que no uses en
  ningún gráfico.
- `--coalesce-tiny-btiles` no se puede usar con ella, porque sus BTiles no están en ningún tileset. [Para ahorrar
  memoria](#para-ahorrar-memoria), pon BTiles más grandes en el `.tiledef`, o usa `--auto-tileset-btiles`.
- `--hotzone-color` y `--auto-hotzone-bgcolor` también son de los 27 colores.
- El ZX y los modos `1_MONO` y `2` no dibujan los gráficos del CPC. Si el juego es también para ellos, necesita dos
  mapas: ver [más arriba](#el-tamaño-de-las-pantallas).

### Las opcionales

| Opción | Por defecto | Qué hace |
|---|---|---|
| `--auto-hotzones` | no | Hace puertas en los huecos entre pantallas |
| `--auto-hotzone-bgcolor <RRGGBB>` | cualquiera | Hace puertas solo en los huecos que son todos de este color |
| `--auto-hotzone-width <n>` | 8 | Ancho de las hotzones automáticas, en píxeles, a cada lado del borde: 5 o más |
| `--hotzone-color <RRGGBB>` | `00FF00` | El color de las hotzones que dibujas tú |
| `--cpc-colors` | no | El mapa y los tilesets tienen los colores del CPC: ver [más arriba](#los-colores-en-el-cpc) |
| `--generate-check-map` | no | Dibuja una imagen con todo lo que se ha reconocido: ver [más abajo](#paso-5-mira-el-mapa-de-comprobación) |
| `--coalesce-tiny-btiles` | no | Une los BTiles vecinos de una celda en otros más grandes, para ahorrar memoria: ver [más abajo](#para-ahorrar-memoria) |
| `--auto-tileset-btiles` | no | Busca también partes de los BTiles del tileset: ver [más abajo](#para-ahorrar-memoria) |
| `--generate-btile-report <file>` | no | Escribe un fichero de texto con los BTiles que usa cada pantalla, y cuántas veces |
| `--use-tileset-cache` | no | Lee de un fichero los tilesets ya preparados, para ir más rápido: ver [más abajo](#para-ir-más-rápido-con-tilesets-grandes) |
| `--update-tileset-cache` | no | Escribe ese fichero |
| `--tileset-cache-file <file>` | `mapgen-tileset-cache.gz` | El nombre de ese fichero |

Los colores tienen que ser de los 15 del ZX (su tabla está en [BTiles](05-BTILES.md)), o de los 27 del CPC con
`--cpc-colors`. Da igual escribirlos
en mayúsculas o en minúsculas: `00FF00` o `00ff00`.

## Paso 5: mira el mapa de comprobación

Con `--generate-check-map` obtienes `game_data/check/<map>-check-map.png`, el mapa tal como lo ha entendido
MAPGEN:

![El mapa de comprobación de games/mapgen](../img/15-check-map.png)

| Contorno | Qué es |
|---|---|
| Blanco | Una pantalla |
| Rojo | Un BTile: obstáculo, decorado o elemento dañino |
| Azul | Un objeto |
| Amarillo | Un crumb |
| Verde | Una hotzone |

Compáralo con tu mapa. Busca una puerta que falta, una puerta que no querías (un hueco en una pared), y
cosas grandes que están cortadas en muchos cuadrados pequeños, que ocupan más memoria.

## Qué escribe MAPGEN

| Fichero, en `--game-data-dir` | Qué hay en él |
|---|---|
| `btiles/auto_<name>.gdata` | Un BTile. Solo los que usa el mapa |
| `map/<screen>.gdata` | Una pantalla |
| `flow/<screen>.gdata` | Las reglas de las puertas de esa pantalla |
| `check/<map>-check-map.png` | El mapa de comprobación |

Una pantalla es así (faltan algunas líneas):

```
BEGIN_SCREEN
	NAME	Corridor
	DATASET	0
	HERO	STARTUP_XPOS=28 STARTUP_YPOS=28
	TITLE	"The Corridor"
	OBSTACLE	NAME=GeneratedBTile_39	BTILE=test_tiles_r0_wall_4x2	ROW=8 COL=1 ACTIVE=1 CAN_CHANGE_STATE=0
	CRUMB	NAME=GeneratedBTile_45	TYPE=RedPill ROW=10 COL=17
	HOTZONE	NAME=GeneratedHotzone_0	X=8 Y=24 PIX_WIDTH=8 PIX_HEIGHT=32
END_SCREEN
```

Y la regla de una puerta:

```
BEGIN_RULE
	SCREEN	StartScreen
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE GeneratedHotzone_0
	DO	WARP_TO_SCREEN DEST_SCREEN=Corridor DEST_HERO_X=16
END_RULE
```

- El nombre de los BTiles sale del fichero y de la línea del `.tiledef`: `test_tiles_r0_bed` es el `bed` de
  `test-tiles.png`. Uno reflejado o girado tiene otro código en medio, por ejemplo `r0mv` o `r1`. El nombre
  de una celda suelta sale de su posición: `test_tiles_r0_cell_r004c005`.
- `GAME_CONFIG` tiene que tener un `CRUMB_TYPE` por cada tipo de crumb. Si falta alguno, MAPGEN te dice la
  línea que tienes que añadir:

```
	CRUMB_TYPE	NAME=RedPill BTILE=test_tiles_r0_redpill
```

- Un objeto toma el nombre de su BTile, y todos los objetos de un juego tienen que tener nombres distintos.
  Así que el mismo objeto solo puede estar una vez en todo el mapa.

## Añadir cosas a mano

Los enemigos, los fondos y la mayoría de las reglas no están en el mapa. **No los escribas en los ficheros
generados: MAPGEN los vuelve a escribir cada vez.** Ponlos en ficheros tuyos:

**Las cosas de una pantalla**, en un parche. `PATCH_SCREEN` añade líneas a una pantalla que ya está
definida. Por ejemplo, en `game_data/patches/map/StartScreen.gdata`:

```
PATCH_SCREEN NAME=StartScreen
	ENEMY	NAME=Ghost1	SPRITE=Ghost COLOR=INK_MAGENTA \
		MOVEMENT=LINEAR XMIN=24 YMIN=88 XMAX=160 YMAX=88 INITX=60 INITY=88 DX=1 DY=0 \
		SPEED_DELAY=1 ANIMATION_DELAY=10 BOUNCE=1
	BACKGROUND	BTILE=Floor ROW=3 COL=3 WIDTH=18 HEIGHT=12 PROBABILITY=40
END_SCREEN
```

Un parche puede tener cualquier línea de una pantalla: `ENEMY`, `BACKGROUND`, `HOTZONE`, `OBSTACLE`... Hay
más en [Los ficheros GDATA](03-GDATA-FILES.md). La posición del héroe no se puede añadir así: tiene que
estar en el `.mapdef`.

**Las reglas**, en cualquier fichero de `game_data/flow/` que no tenga el nombre de una pantalla, por
ejemplo `game_data/flow/MyRules.gdata`. Una regla que nombra algo de un parche, como una hotzone que has
añadido en `game_data/patches/map/`, tiene que ir en `game_data/patches/flow/`: los ficheros de `flow/` se
leen antes que los parches.

**BTiles y pantallas enteras** tuyos, en ficheros con otros nombres en `game_data/btiles/` y
`game_data/map/`. El juego puede tener pantallas de los dos tipos.

MAPGEN nunca borra un fichero. Si cambias el nombre de una pantalla o la quitas del mapa, borra tú sus
ficheros antiguos de `map/` y `flow/`, o la pantalla antigua seguirá en el juego. Lo mismo vale para los
ficheros `btiles/auto_*` que ya no se usan, aunque esos no molestan.

## Ejecutarlo desde el Makefile

Si tu juego se creó con `make new-game`, escribe un fichero `Makefile.custom` en su directorio. El
`Makefile` del juego lo lee:

```
# writes the screens from the map image
map:
	$(RAGE1DIR)/tools/mapgen.pl --screen-cols 24 --screen-rows 16 \
		--game-area-top 1 --game-area-left 1 \
		--hero-sprite-width 16 --hero-sprite-height 16 \
		--auto-hotzones --generate-check-map \
		--game-data-dir game_data \
		game_data/png/test-tiles.png game_data/png/map.png
.PHONY: map
```

Después, `make map` escribe las pantallas y `make build` compila el juego. Las líneas que van debajo de
`map:` tienen que empezar con un tabulador. Si quieres que cada `make build` ejecute antes MAPGEN, añade
esta línea:

```
build: map
```

Si dibujas el mapa [con Tiled](#dibujar-el-mapa-con-tiled), estas líneas vuelven a hacer la imagen cuando
cambia `map.tmx` o el tileset, antes de que se ejecute MAPGEN:

```
map: game_data/png/map.png
game_data/png/map.png: map.tmx game_data/png/test-tiles.png
	QT_QPA_PLATFORM=offscreen tmxrasterizer --no-smoothing map.tmx $@
```

## Para ahorrar memoria

Cada BTile que se coloca en una pantalla ocupa memoria, y un mapa dibujado a mano tiene muchas piezas de
una sola celda. Hay dos opciones que ayudan:

- `--coalesce-tiny-btiles` toma los obstáculos de una celda que quedan, y une los que forman un rectángulo
  de 6 celdas o más en un BTile nuevo, llamado `synth_<map>_<number>`. En `games/mapgen`, las pantallas
  pasan de tener entre 60 y 120 BTiles cada una, más o menos, a tener entre 20 y 50. Es la primera que
  conviene probar.
- `--auto-tileset-btiles` busca también cualquier parte de 6 celdas o más de cada BTile del `.tiledef`.
  Encuentra piezas grandes que no pusiste en la lista, pero MAPGEN va más lento.

El juego se ve igual con ellas. `--generate-btile-report` muestra lo que usa cada pantalla. Y siempre puedes
añadir BTiles más grandes al `.tiledef`: una pared de 4x2 en lugar de 1x1.

## Para ir más rápido con tilesets grandes

Antes de mirar el mapa, MAPGEN prepara todos los BTiles, en todas sus posiciones. Si esto tarda mucho,
guarda el resultado en un fichero:

```
rage1/tools/mapgen.pl --use-tileset-cache --update-tileset-cache (the other options and files)
```

La primera vez, el fichero no existe: ves un aviso, MAPGEN hace todo el trabajo, y lo escribe. Las
siguientes veces lo lee. **No se da cuenta de que has cambiado o añadido un tileset o un
`.tiledef`: borra el fichero cuando lo hagas.** Un fichero hecho con `--cpc-colors` no se usa sin
esa opción, ni al revés: ves un aviso.

## BTILEGEN: solo los BTiles

Si quieres colocar tus BTiles a mano, pero no escribir sus definiciones, hay una herramienta más pequeña,
`btilegen.pl`. Lee los mismos tilesets y ficheros `.tiledef`, e imprime un BTile por cada línea:

```
rage1/tools/btilegen.pl game_data/png/test-tiles.png > game_data/btiles/tiles.gdata
```

Este es el resultado para la línea `bed 4 0 5 3 obstacle`:

```
BEGIN_BTILE
	NAME	bed
	ROWS	3
	COLS	5
	PNG_DATA	FILE=game_data/png/test-tiles.png XPOS=0 YPOS=32 WIDTH=40 HEIGHT=24
END_BTILE
```

- Puedes darle varios ficheros PNG. Cada uno necesita su `.tiledef`.
- Ejecútalo también desde el directorio del juego, por la misma razón.
- Ignora los tipos: tú decides qué es cada BTile cuando lo colocas.
- Para [gráficos del CPC](#los-colores-en-el-cpc), añade `--cpc-colors`: escribe `CPC_PNG_DATA` en lugar de `PNG_DATA`.
- No lo necesitas para MAPGEN, que escribe sus propios BTiles.

## Errores frecuentes

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| La lista de opciones (`Usage: ...`) | Falta una opción obligatoria o está mal escrita, o hay menos de dos imágenes | Comprueba las opciones |
| `--screen-cols must be in 1-80 range` (u otra opción) | Un valor fuera de su rango | Corrígelo |
| `** Error: all PNG files except the main map must have associated .tiledef files`, y una lista | Un tileset sin `.tiledef`, o con otro nombre | Dale uno con el mismo nombre, en el mismo directorio |
| `** Error: there is no main map: all PNG files have an associated .tiledef file` | No has dado ningún mapa | Añade el mapa. No debe tener un `.tiledef` |
| `--hotzone-color must be one of the 15 ZX colors` (o `--auto-hotzone-bgcolor`) | El color no es uno de los del ZX, o no está escrito como `RRGGBB` | Tómalo de la tabla de [BTiles](05-BTILES.md) |
| `--hotzone-color must be one of the 27 CPC colors` (o `--auto-hotzone-bgcolor`) | Lo mismo, con `--cpc-colors` | Cada una de sus partes es `00`, `80` o `FF` |
| `--coalesce-tiny-btiles can not be used with --cpc-colors` | Sus BTiles no están en ningún tileset | Quítala: ver [Los colores en el CPC](#los-colores-en-el-cpc) |
| `** WARNING: game_data/png/map.png: color 7F7F10 is not a CPC color` | Con `--cpc-colors`, un color que el CPC no tiene | Nada, si el color que dice es el correcto. Si no, cámbialo en la imagen |
| `** Error: dimensions of PNG map file ... are not a multiple of 8` | El tamaño del mapa está mal | Haz que sea un número exacto de celdas |
| `** Error: cell columns of PNG map file ... (72) must be a multiple of screen width (30 columns)` (o filas) | Está mal `--screen-cols` o `--screen-rows`, o lo está el mapa | Corrige el que esté mal |
| `--auto-hotzone-width must be 5 or more: the hero is not over a narrower HOTZONE` (o `112 or less: the hero must fit in the screen next to the HOTZONE`) | Las hotzones automáticas serían demasiado estrechas, o demasiado anchas para la pantalla | Usa 8, que es el valor por defecto |
| `** Error: The following main map cells (row,col) could not be identified as BTILEs:` y `Cell (2,23) (pixel x=184,y=16) matches no BTILE` | Un gráfico está fuera de la cuadrícula, tiene otros colores, o no está en el tileset; o una hotzone tiene otro color | Ve a ese píxel del mapa en tu editor. Si hay muchos, probablemente todo el gráfico está movido unos píxeles. Con `--cpc-colors`, un gráfico girado o reflejado tiene que estar [así](#los-colores-en-el-cpc) en un tileset |
| `** Error: The areas of the HOTZONE color at the following main map cells (row,col) are too small for a HOTZONE` y `Cell (4,5) (pixel x=42,y=33)` | Una hotzone es más pequeña de 4x4 píxeles o no está rellena, o hay píxeles sueltos de su color; o una parte de ella es [igual a una celda de un tileset](#puertas-que-dibujas-tú) | Ve a ese píxel del mapa en tu editor, y hazla más grande o bórrala, o usa otro `--hotzone-color` |
| `** WARNING: BTILE tiles_r0_cell_r000c004, first found at cell (3,3) (pixel x=24,y=24), has cells filled with the HOTZONE color` | Un gráfico tiene celdas todas del color de las hotzones. Si dibujaste ahí una hotzone, toda ella o una parte se ha [tomado por ese BTile](#puertas-que-dibujas-tú) | Usa otro `--hotzone-color`. Si es un gráfico y no una hotzone, no hay que hacer nada |
| `** WARNING: Hotzone (56,16)-(71,31) left out: no BTILEs in screen (0,1)` | Has dibujado una hotzone en una pantalla vacía, o cruzando el borde con una. Los números son píxeles del mapa, y la fila y la columna de la pantalla | Dibuja algo en esa pantalla, o borra la hotzone |
| `** WARNING: No automatic HOTZONE from screen (0,0) to (0,1), at pixels y=8..87 of the map: an obstacle or harmful BTILE is less than 24 pixels away from the border, and the hero needs that space` | Hay un hueco, pero no hay sitio libre para el héroe, así que no hay puerta en ese sentido | Aparta el obstáculo del borde, o cierra el hueco |
| `** WARNING: The hero can go through a wall or land on an obstacle or harmful BTILE when he goes from screen (0,0) to (0,1), at pixels y=40..55 of the map` | El hueco es demasiado estrecho, y solo una de las pantallas tiene pared, así que el héroe puede pasar por un lado del hueco. O una hotzone que has dibujado lo lleva a través de una pared o a un obstáculo | Haz el hueco del tamaño que dice el mensaje, o pon la misma pared en las dos pantallas. Si la has dibujado tú, mueve la hotzone o el obstáculo |
| `** WARNING: Hotzone (124,40)-(127,55) has only 4 pixels at a side of the border` | Has dibujado una puerta demasiado estrecha por un lado, y el héroe no puede pasar en ese sentido | Dibújala con 8 píxeles a cada lado |
| `** Error: Hotzone (..)-(..) covers more than 2 screens` | Un rectángulo en una esquina de cuatro pantallas | Dibuja uno para cada borde |
| `** Error: screen(0,7): column 7 is outside of the map (max allowed: 2)` | Una línea del `.mapdef` tiene una posición equivocada | Corrígela. Son pantallas, no celdas, y empiezan en 0 |
| `...mapdef:2: row must be an integer value` (o column) | Una línea del `.mapdef` no empieza con la fila y la columna | Corrígela |
| `...mapdef:2: 'Hall': metadata syntax error, both key and value are needed` | Una palabra sin `=` en el `.mapdef`, muchas veces por un espacio en un valor | Escribe `<key>=<value>`, y `_` por cada espacio de un título |
| `...mapdef: screens (0,0) and (0,1) have the same name 'Hall'` | Dos líneas del `.mapdef` tienen el mismo `name=` | Cambia uno |
| `...tiledef:1: height must be an integer value`, `'wall' is not a valid BTILE type`, `BTILE name 'a' is duplicated (previous: line 1)`, `metadata syntax error, both key and value are needed` | Una línea incorrecta en el `.tiledef` | Corrígela |
| `TILEDEF: Definition '...' is not compatible with PNG file ...` | El BTile está en parte fuera de la imagen | Comprueba la fila, la columna y el tamaño. El ancho va antes que el alto |
| `ATTENTION!  Some CRUMB_TYPE configuration is missing` | En la configuración no está ese crumb | Copia la línea que muestra en `GAME_CONFIG` |
| `There are no files .../game_config/*.gdata, will not check CRUMB_TYPE definitions!` | Un aviso: `--game-data-dir` no es el del juego | Corrige el directorio, o comprueba tú los crumbs |

Cuando compilas el juego:

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `build/games/mygame/game_data/png/test-tiles.png not found` | Has ejecutado MAPGEN desde otro directorio | Ejecútalo desde el directorio del juego |
| `Screen 'Stairs' has no Hero` | La pantalla no tiene `hero.startup_xpos` y `hero.startup_ypos` | Añádelos en el `.mapdef` |
| `duplicate ITEM name` | El mismo objeto está dos veces en el mapa | Deja uno. Para cosas que se repiten, usa un crumb |
| Una pantalla a la que cambiaste el nombre sigue en el juego | MAPGEN no borra los ficheros antiguos | Bórralos |
| Los cambios que hiciste en una pantalla han desaparecido | Los escribiste en un fichero generado | Usa un `PATCH_SCREEN` |
| El héroe aparece dentro de una pared cuando cambia de pantalla | Hay una pared justo detrás de la puerta, donde aparece él, y MAPGEN dio un aviso sobre ello | Mira los [avisos](#errores-frecuentes), y deja libre el tamaño del héroe al lado de cada hotzone |
| `OBSTACLE: ... COL=32 is out of the screen, COL must be 0..31`, o `HOTZONE: ... is out of the screen`, en los ficheros que ha escrito MAPGEN | Las pantallas del mapa son más grandes que la pantalla de la máquina | Hazlas del mismo tamaño que `GAME_AREA`: ver [El tamaño de las pantallas](#el-tamaño-de-las-pantallas) |
| `Warning: OBSTACLE: ... nothing of it is in the GAME_AREA`, en los ficheros que ha escrito MAPGEN | Las pantallas del mapa son más grandes que `GAME_AREA`: lo demás no se verá | Hazlas del mismo tamaño: ver [El tamaño de las pantallas](#el-tamaño-de-las-pantallas) |
| Todo está a unas celdas de su sitio | `--game-area-top` o `--game-area-left` no es el de `GAME_AREA` | Corrígelo, y vuelve a ejecutar MAPGEN |
| Un tileset ha cambiado y el mapa no | Un fichero antiguo de `--use-tileset-cache` | Bórralo |

## Ver también

- `games/mapgen`: el mapa de este capítulo. Desde el directorio de RAGE1, `make build-mapgen` ejecuta
  BTILEGEN y MAPGEN, y lo compila
- `games/tutorial`: las imágenes de su casa, y la página
  [Diseñar el mapa y moverse entre pantallas](../../tutorial/es/TUT070-MAP.md) del tutorial, que lo hace a
  mano y con MAPGEN
- [BTiles](05-BTILES.md), [Pantallas](07-SCREENS.md), [Reglas](11-RULES.md)
- Documentos de diseño (en inglés): [MAPGEN](../../design/MAPGEN.md),
  [Diseño de MAPGEN](../../design/MAPGEN-DESIGN.md), [BTILEGEN](../../design/BTILEGEN.md)
