_[English version](../17-CPC.md)_

# El Amstrad CPC

[Manual](README.md) · anterior: [Memoria](16-MEMORY.md) · siguiente: [Compilar, ejecutar y depurar](18-BUILDING.md)

RAGE1 hace juegos para el ZX Spectrum (el "ZX" de este manual) y para el Amstrad CPC 464 y el CPC
6128 (el "CPC"). Las pantallas, los sprites, los enemigos, los objetos y las reglas de un juego se
escriben igual para los dos. Este capítulo explica lo que es distinto en el CPC: cómo muestra los
colores, los parámetros que empiezan por `CPC_`, y cómo se puede compilar un mismo juego para las dos
máquinas.

| El juego de demostración en el ZX | El mismo juego en el CPC |
|---|---|
| ![games/default en el ZX, en muchos colores](../img/zx-default-start.png) | ![La misma pantalla en el CPC, en los cuatro colores de su paleta](../img/cpc-default-start.png) |

## En pocas palabras

Tienes un juego para el ZX y lo quieres también en un CPC. Crea un fichero, en un directorio con el
nombre de la máquina, al lado de `game_data/`:

```
mygame/
    game_data/                                         your game, as it is
    game_src/
    cpc464/game_data/patches/game_config/cpc464.gdata  what changes on the CPC 464
```

con esto dentro:

```
PATCH_GAME_CONFIG
	BIN_TARGET	dsk,cdt
	GFX_BACKEND	JSP
	CPC_MODE	1
	CPC_SCREEN_POSITION	LEFT=4
END_GAME_CONFIG
```

y compílalo con el nombre de la máquina:

```
make build PLATFORM=cpc464
```

Obtienes un disco, `game-cpc464.dsk`, y una cinta, `game-cpc464.cdt`. `make build` a secas sigue
haciendo el juego de ZX. El resto del capítulo explica cada línea, y qué puedes hacer para que el
juego se vea bien.

## Qué cambia si conoces el ZX

**Celdas.** En las dos máquinas el motor trabaja con celdas: cuadrados de 8x8 píxeles. Una pantalla
de ZX tiene 32x24 celdas. Una de CPC tiene más o menos, según su modo.

**Modos.** El CPC tiene tres modos de vídeo. Más colores significa menos píxeles, y más anchos:

| Modo | Píxeles | Celdas (columnas x filas) | Colores a la vez | Forma de un píxel |
|---|---|---|---|---|
| 0 | 160x200 | 20x25 | 16 | el doble de ancho que de alto |
| 1 | 320x200 | 40x25 | 4 | cuadrado, como en el ZX |
| 2 | 640x200 | 80x25 | 2 | la mitad de ancho que de alto |

**Plumas y tintas, no atributos.** En el ZX, cada celda tiene un *atributo*: su propio color de tinta
y su propio color de papel. El CPC no tiene atributos. Cada *píxel* tiene un número, su *pluma*
(*pen*), de 0 a 3 en el modo 1, y cada pluma tiene un color, su *tinta* (*ink*), que es el mismo en
toda la pantalla. La lista de las tintas de todas las plumas es la *paleta*.

Así que en el CPC:

- una celda puede tener más de dos colores;
- pero toda la pantalla tiene solo 4 colores en el modo 1, mientras que una pantalla de ZX puede
  mostrar 15;
- si cambias la tinta de una pluma, todo lo que está dibujado con esa pluma cambia a la vez.

**27 colores.** El CPC tiene 27 colores para elegir. Están numerados de 0 a 26, de oscuro a claro.
Estos son los números que usan el sistema del propio CPC (su *firmware*) y su BASIC:

![Los 27 colores del CPC con sus números](../img/17-cpc-colours.png)

| Nº | Nombre | RGB | Nº | Nombre | RGB | Nº | Nombre | RGB |
|---|---|---|---|---|---|---|---|---|
| 0 | Negro | `000000` | 9 | Verde | `008000` | 18 | Verde brillante | `00FF00` |
| 1 | Azul | `000080` | 10 | Cian | `008080` | 19 | Verde mar | `00FF80` |
| 2 | Azul brillante | `0000FF` | 11 | Azul cielo | `0080FF` | 20 | Cian brillante | `00FFFF` |
| 3 | Rojo | `800000` | 12 | Amarillo | `808000` | 21 | Verde lima | `80FF00` |
| 4 | Magenta | `800080` | 13 | Blanco (gris) | `808080` | 22 | Verde pastel | `80FF80` |
| 5 | Malva | `8000FF` | 14 | Azul pastel | `8080FF` | 23 | Cian pastel | `80FFFF` |
| 6 | Rojo brillante | `FF0000` | 15 | Naranja | `FF8000` | 24 | Amarillo brillante | `FFFF00` |
| 7 | Púrpura | `FF0080` | 16 | Rosa | `FF8080` | 25 | Amarillo pastel | `FFFF80` |
| 8 | Magenta brillante | `FF00FF` | 17 | Magenta pastel | `FF80FF` | 26 | Blanco brillante | `FFFFFF` |

En GDATA escribes los números. En una imagen PNG para el CPC usas los valores RGB.

## Un solo juego para el ZX y el CPC: overlays

Un *overlay* es un directorio con lo que un juego tiene distinto en una máquina. Su nombre es el de la
máquina tal como lo escribe `PLATFORM`: `cpc464` o `cpc6128` (también `zx48` y `zx128`). Puede tener
un `game_data/` y un `game_src/`:

```
mygame/
    game_data/                     for all the machines
    game_src/                      for all the machines
    cpc464/game_data/              only for the CPC 464
    cpc464/game_src/
    cpc6128/game_data/             only for the CPC 6128
    cpc6128/game_src/
```

`make build PLATFORM=cpc464` copia los ficheros de `cpc464/` encima de los tuyos, en un directorio de
trabajo (tus ficheros no cambian). Un fichero con la misma ruta y el mismo nombre sustituye al común,
y uno nuevo se añade. Así que hay dos formas de cambiar algo:

- **Ponerle un parche.** `PATCH_GAME_CONFIG`, `PATCH_BTILE`, `PATCH_SPRITE`, `PATCH_HERO`... cambian
  algunas líneas de una cosa y conservan el resto. Es la mejor forma para unos pocos parámetros, como
  en el ejemplo de arriba. Ver [Los ficheros GDATA](03-GDATA-FILES.md).
- **Sustituir el fichero.** `games/default_jsp/cpc464/game_data/game_config/Game.gdata` es un
  `Game.gdata` entero para el CPC, y sustituye al que hay en `game_data/game_config/`.

Algunas normas:

- El juego tiene que decir una máquina ZX en su propio `PLATFORM`, en el `game_data/` común. El CPC se
  elige en la línea de comandos. Un juego que dice `PLATFORM cpc464` ahí es solo para el CPC.
- No hay un overlay para "cualquier CPC". Si quieres el juego en el CPC 464 y en el CPC 6128, crea los
  dos directorios, con una copia de los ficheros que son iguales.
- El overlay necesita su directorio `game_data/`, aunque esté vacío. Un overlay que solo tiene un
  `game_src/` no basta.

### Un juego solo para el CPC

No necesitas ningún overlay. Dilo en la configuración del juego:

```
BEGIN_GAME_CONFIG
	NAME		MinimalGame
	PLATFORM	cpc464
	CPC_MODE	1
	CPC_SCREEN_POSITION	LEFT=4
	SCREEN		INITIAL=Screen01
	...
END_GAME_CONFIG
```

`games/palette_cpc` es uno de ellos. `ZX_TARGET`, el nombre antiguo de `PLATFORM`, no vale para un
CPC. Un juego para el CPC 464 puede tener un overlay `cpc6128/`, como lo tiene este.

### GFX_BACKEND

`GFX_BACKEND` es la librería que dibuja los sprites: `SP1` o `JSP`. SP1 es solo para el ZX. En el
CPC siempre es JSP, que ahí es el valor por defecto. En el ZX el valor por defecto es SP1. Solo
necesitas la línea `GFX_BACKEND JSP` en el overlay si la configuración común de tu juego dice
`GFX_BACKEND SP1`. No pasa nada si la escribes siempre. Hay más en
[La configuración del juego](04-GAME-CONFIG.md).

## CPC_MODE: el modo de vídeo

`CPC_MODE` elige el modo de la pantalla, y cómo se guardan los gráficos en la memoria. Es el
parámetro que más cambia el aspecto de tu juego.

```
	CPC_MODE	1
```

Hay seis valores. Si no lo escribes, es `1`. Un build para el ZX comprueba que el valor sea correcto y
después lo ignora, así que puedes escribirlo en la configuración común o en el overlay.

| `CPC_MODE` | Colores | Elígelo cuando |
|---|---|---|
| `1_MONO` | 2, o 4 con una `CPC_PALETTE` | quieres el juego que menos memoria ocupa, y te basta un color para los decorados |
| `1` | 4 | quieres tus gráficos de ZX en color, o gráficos dibujados para el CPC |
| `1_IMASK` | 4 | lo mismo, pero los sprites ocupan demasiada memoria |
| `2` | 2 | quieres 80 columnas y píxeles muy finos |
| `0` | 16 | quieres muchos colores, y vas a dibujar todos los gráficos para el CPC |
| `0_IMASK` | 16 | lo mismo, pero los sprites ocupan demasiada memoria |

Este es casi el mismo juego en cada uno:

| `1_MONO` | `1_MONO` con una `CPC_PALETTE` |
|---|---|
| ![Un juego en 1_MONO: todo está en un solo color](../img/cpc-mode1-mono.png) | ![1_MONO con una paleta: los decorados están en un color y cada sprite en el suyo](../img/cpc-mode1-mono-palette.png) |

| `1` (`1_IMASK` se ve igual) | `2` |
|---|---|
| ![Un juego en modo 1, con cuatro colores](../img/cpc-mode1.png) | ![Un juego en modo 2: los mismos gráficos, la mitad de anchos](../img/cpc-mode2.png) |

| `0` (`0_IMASK` se ve igual) |
|---|
| ![Un juego en modo 0, con dieciséis colores y píxeles anchos](../img/cpc-mode0.png) |

Y el héroe de esas pantallas, ampliado:

![El héroe en 1_MONO, en 1_MONO con una paleta, y en los modos 1, 2 y 0](../img/17-cpc-modes.png)

### Los seis modos, uno al lado del otro

| | `1_MONO` | `1` | `1_IMASK` | `2` | `0` | `0_IMASK` |
|---|---|---|---|---|---|---|
| Pantalla | 320x200 | 320x200 | 320x200 | 640x200 | 160x200 | 160x200 |
| Celdas | 40x25 | 40x25 | 40x25 | 80x25 | 20x25 | 20x25 |
| Plumas | 2, o 4 con `CPC_PALETTE` | 4 | 4 | 2 | 16 | 16 |
| Gráficos que dibuja | los del ZX | los del ZX, en color, o `CPC_PNG_DATA` | como `1` | los del ZX | solo `CPC_PNG_DATA` | solo `CPC_PNG_DATA` |
| Bytes por cada celda de un BTile o de la fuente | 8 | 16 | 16 | 8 | 32 | 32 |
| Bytes por cada celda de un frame de un sprite | 16 | 32 | 16 | 16 | 64 | 32 |
| `CPC_PALETTE` | 4 colores, o ninguno | 4 colores, o automática | 4 colores, o automática | un error | 16 colores, o automática | 16 colores, o automática |
| `CPC_SCREEN_POSITION` | `TOP` 0-1, `LEFT` 0-8 | `TOP` 0-1, `LEFT` 0-8 | `TOP` 0-1, `LEFT` 0-8 | `TOP` 0-1, `LEFT` 0-48 | `TOP` 0-1, `LEFT` 0 | `TOP` 0-1, `LEFT` 0 |
| Juego de demostración | `minimal_jsp`, `palette_mono_cpc` | `minimal_jsp_cpc_mode1`, `palette_cpc` | `default_jsp` | `minimal_jsp_cpc_mode2` | `minimal_jsp_cpc_mode0` | `minimal_jsp_cpc_mode0_imask` |

Un sprite ocupa más que un BTile porque, además de su gráfico, tiene una *máscara*: qué píxeles dejan
ver el fondo. Los modos `_IMASK` ("implicit mask", máscara implícita) no la guardan.

### `1_MONO`

Los mismos gráficos que en el ZX, en dos colores para toda la pantalla: el papel (pluma 0) y la tinta
(pluma 1) de `DEFAULT_BG_ATTR`, con su `BRIGHT` si lo tiene. Los colores de los BTiles y de los
sprites no se usan.

Con una `CPC_PALETTE` tienes 4 colores. Los BTiles y el texto siguen en la pluma 1 sobre la pluma 0,
pero cada sprite se dibuja, entero, con la pluma 1, 2 o 3, según diga su `COLOR` (el `COLOR` del
enemigo, del héroe o de sus balas). Esto es de `games/palette_mono_cpc`:

```
	CPC_MODE	1_MONO
	// pens 0-3: black, bright cyan, bright white, bright red
	CPC_PALETTE	0,20,26,6
	// the colours of COLOR in those pens
	CPC_COLOR_MAP	CYAN=20 WHITE=26 RED=6
```

- Un sprite sin `COLOR` está en la pluma 1.
- El `COLOR` se convierte en un color del CPC (ver
  [`CPC_COLOR_MAP`](#cpc_color_map-a-qué-color-del-cpc-va-cada-color-del-zx)), y el sprite toma la
  pluma con el color más parecido. Nunca es la pluma 0, porque no se vería. No hay ningún aviso si el
  más parecido se parece poco.
- Un color del ZX sin `BRIGHT` se convierte en uno de los colores oscuros del CPC. Por eso el ejemplo
  dice `WHITE=26`: sin eso, `WHITE` es el 13, un gris, y podría tomar otra pluma.
- Con `CPC_PALETTE` los sprites que se mueven tardan de un 8 a un 10 % más en dibujarse, todos,
  también los que están en la pluma 1. En cambio, el programa ocupa unos 2 KB menos.

Hay otros dos parámetros que son solo para este modo:
[`CPC_FAST_SPRITES`](#cpc_fast_sprites-sprites-más-rápidos) y
[`CPC_SPRITE_SECOND_PEN`](#cpc_sprite_second_pen-tres-colores-en-un-sprite).

### `1`

El modo por defecto. Los mismos gráficos que en el ZX, en 4 colores:

- **BTiles**: en cada celda, los píxeles de tinta toman la pluma de la tinta de la celda, y los de
  papel la de su papel. En un juego de un solo color (`COLOR MODE=MONO`), las de `GAMEAREA_ATTR`.
- **Sprites**: cada uno se dibuja con una sola pluma, en todas las pantallas. Es el color que tienen
  la mayoría de los enemigos que usan el sprite. El `COLOR` del héroe y el de las balas cuentan como
  un enemigo más cada uno. Si nadie le da un color al sprite, es la tinta de `DEFAULT_BG_ATTR`. Los
  píxeles que tapan el fondo sin estar dibujados (el contorno negro) están en la pluma 0.
- **Texto**: siempre en la tinta de `DEFAULT_BG_ATTR` sobre su papel, sea cual sea el color con el que
  lo escribe el juego.

Un color del ZX se convierte en un color del CPC, y después en la pluma con el color más parecido. Si
la tinta y el papel de una celda son distintos en el ZX pero caen en la misma pluma, la tinta toma la
siguiente pluma más parecida, para que el dibujo se siga viendo.

También puedes dibujar tus propios gráficos para este modo, con hasta 4 colores en cualquier celda:
ver [Gráficos para el CPC](#gráficos-para-el-cpc-cpc_png_data).

En este modo es un error que un píxel de un sprite esté encendido en el gráfico y en la máscara a la vez.

### `1_IMASK`

Es el modo `1` con sprites que ocupan la mitad de memoria. El precio: la pluma 0 es transparente en
los sprites. Un contorno negro alrededor del héroe, en un juego con el negro en la pluma 0, no se
dibuja: ahí ves el fondo.

Si dibujas un sprite con `CPC_PNG_DATA` y tiene píxeles del color de la pluma 0, el build te avisa:

```
Sprite 'Hero': frame 7: 8 opaque pixels in pen 0, which CPC_MODE 1_IMASK draws transparent (the first at row 7, column 6)
```

(Las filas y las columnas cuentan desde 0.) Repetir el color en otra pluma no sirve: los gráficos
siempre toman la primera pluma que tiene su color. Dibuja esos píxeles en otro color oscuro de la
paleta, o dale a la pluma 0 un color que no usen los sprites. No hay aviso para los sprites que usan
sus gráficos de ZX: su contorno siempre está en la pluma 0.

El modo usa 256 bytes más de memoria para una tabla, así que compensa cuando tienes unos cuantos
sprites.

### `2`

Los gráficos del ZX en dos colores, como en `1_MONO`, pero con píxeles la mitad de anchos. Así que un
cuadrado del ZX es aquí un rectángulo alto, y las 32 columnas de una pantalla de ZX ocupan solo 32 de
las 80 del CPC. `CPC_SCREEN_POSITION LEFT=24` las pone en el centro.

Para que los gráficos se vean bien, dibújalos para este modo, con el doble de píxeles a lo ancho.
RAGE1 no los estira. Un juego solo para el CPC puede usar las 80 columnas, también en un mapa dibujado
para [MAPGEN](15-MAPGEN.md#el-tamaño-de-las-pantallas).

- `CPC_COLOR_MAP` y `CPC_PNG_DATA` se ignoran.
- `CPC_PALETTE` es un error: los dos colores son los de `DEFAULT_BG_ATTR`.
- Es el modo que menos memoria le deja al juego.

### `0`

16 colores, con píxeles anchos. RAGE1 no puede convertir a esto los gráficos del ZX, así que **todos
los BTiles y todos los sprites necesitan su `CPC_PNG_DATA`**. El build se para en el primero que no lo
tiene. Si el juego es solo para este modo puedes no poner `PIXELS`, `MASK` ni `ATTR`.

La pantalla tiene solo 20 columnas, así que un mapa para el ZX no cabe. El juego necesita un mapa
propio, con pantallas de 20 columnas como máximo, y todas sus zonas y posiciones dentro de ellas. Si
compartes el juego con el ZX, pon en el overlay una configuración del juego entera y los ficheros de
`map/`, con los mismos nombres que los comunes, para que los sustituyan. Si dibujas el mapa para MAPGEN,
puede [escribirlos ahí](15-MAPGEN.md#el-tamaño-de-las-pantallas), pero sus BTiles no tienen `CPC_PNG_DATA`: lo
[añades con un parche](15-MAPGEN.md#los-colores-en-el-cpc).

El texto está en los colores de `DEFAULT_BG_ATTR`.

### `0_IMASK`

Es el modo `0` con sprites que ocupan la mitad de memoria, y la pluma 0 es transparente en ellos, como
en `1_IMASK`.

### Memoria

La librería que dibuja tiene unas tablas en la memoria, y su tamaño depende del modo:

| `CPC_MODE` | Tablas | CPC 464: el programa, tal como se carga, acaba como mucho en | CPC 464: sus variables acaban como mucho en | CPC 6128: el dataset más grande |
|---|---|---|---|---|
| `1_MONO`, `1` | 3.917 bytes | `0xA6FB` | `0xB0B2` | 12.211 bytes |
| `1_IMASK` | 4.173 bytes | `0xA6FB` | `0xAFB2` | 11.955 bytes |
| `2` | 8.090 bytes | `0xA065` | `0xA065` | 8.038 bytes |
| `0` | 1.843 bytes | `0xA6FB` | `0xB8CC` | 14.285 bytes |
| `0_IMASK` | 2.099 bytes | `0xA6FB` | `0xB7CC` | 14.029 bytes |

Un *dataset* es un grupo de pantallas con sus gráficos ([Memoria](16-MEMORY.md)). La tabla parece
buena para el modo `0`, pero sus gráficos son cuatro veces más grandes que los de `1_MONO`: eso cuenta
mucho más. `make mem` muestra lo que ocupa tu juego.

## CPC_PALETTE: los colores de las plumas

`CPC_PALETTE` dice el color de cada pluma: 4 números en los modos `1`, `1_IMASK` y `1_MONO`, 16 en `0`
y `0_IMASK`. El primero es el de la pluma 0.

```
	// pens 0-3: black, bright cyan, bright red, bright white
	CPC_PALETTE	0,20,6,26
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| la lista | sí | 4 o 16 colores del CPC, de 0 a 26, separados por comas |

- **La pluma 0 es el fondo**: las celdas vacías, y los píxeles de los sprites que están "apagados".
- Puedes repetir un color. Lo que dibujas toma la primera pluma que lo tiene. Si todas las plumas
  tienen el mismo, sale un aviso.
- En `CPC_MODE 2` es un error. En el ZX se ignora.

Los colores son los mismos en todo el juego, salvo que una regla los cambie con
[`CPC_SET_INK`](#cpc_set_ink-cambiar-un-color-durante-el-juego).

### Sin CPC_PALETTE: la paleta automática

No pongas la línea, y RAGE1 elige los colores por ti (no hay ninguna palabra para "automática"):

- la pluma 0 es el papel de `DEFAULT_BG_ATTR`, y la pluma 1 su tinta;
- las otras son los colores que tus BTiles y sprites usan en más celdas. Si sobra una pluma, repite el
  color de la pluma 0.

Después de un build, busca la paleta en `build/generated/features.h`:

```
// CPC_MODE 1 palette: firmware colours 0,10,6,0
```

Es un buen comienzo: copia los números en una `CPC_PALETTE` y cambia lo que no te guste. Si no escribes
ninguna paleta, un BTile nuevo puede cambiar los colores de todo el juego.

En `1_MONO` no se elige nada: sin `CPC_PALETTE` el juego tiene 2 colores.

<details>
<summary>Cómo se cuentan las celdas</summary>

Cuentan la tinta y el papel de cada celda de un BTile, o los colores de su `CPC_PNG_DATA`. Un BTile
cuenta una vez por cada vez que está en una pantalla: como `BTILE` o `SCREEN_DATA`, como `ITEM` o
`CRUMB`, y en las posiciones de un `BACKGROUND`, multiplicadas por la probabilidad que da a cada una
su `PROBABILITY`. Si no está en ninguna pantalla, cuenta una vez. Un sprite cuenta una vez por cada
frame. Si dos colores se usan lo mismo, va primero el del número más bajo.
</details>

## CPC_COLOR_MAP: a qué color del CPC va cada color del ZX

Tus BTiles, tus enemigos y `DEFAULT_BG_ATTR` tienen colores del ZX. `CPC_COLOR_MAP` dice en qué color
del CPC se convierte cada uno:

```
	CPC_COLOR_MAP	RED=6 BRIGHT_RED=15
	CPC_COLOR_MAP	WHITE=26
```

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `<COLOR>=<n>` | uno o más | `<COLOR>`: `BLACK`, `BLUE`, `RED`, `MAGENTA`, `GREEN`, `CYAN`, `YELLOW` o `WHITE`, solo o con `BRIGHT_` delante. `<n>`: el color del CPC, de 0 a 26 |

Puedes escribir varias líneas, también en un overlay. Si un color está en más de una, cuenta la
última. Los colores que no escribes toman estos:

| Color del ZX | Color del CPC | Con `BRIGHT` | Color del CPC |
|---|---|---|---|
| `BLACK` | 0 Negro | `BRIGHT_BLACK` | 0 Negro |
| `BLUE` | 1 Azul | `BRIGHT_BLUE` | 2 Azul brillante |
| `RED` | 3 Rojo | `BRIGHT_RED` | 6 Rojo brillante |
| `MAGENTA` | 4 Magenta | `BRIGHT_MAGENTA` | 8 Magenta brillante |
| `GREEN` | 9 Verde | `BRIGHT_GREEN` | 18 Verde brillante |
| `CYAN` | 10 Cian | `BRIGHT_CYAN` | 20 Cian brillante |
| `YELLOW` | 12 Amarillo | `BRIGHT_YELLOW` | 24 Amarillo brillante |
| `WHITE` | 13 Blanco (gris) | `BRIGHT_WHITE` | 26 Blanco brillante |

Los colores sin `BRIGHT` son más oscuros en el CPC que en el ZX. Si tu juego se ve oscuro, llévalos a
los brillantes: `CPC_COLOR_MAP WHITE=26 CYAN=20 RED=6`.

**La paleta y el mapa trabajan juntos.** Un color del ZX se convierte en un color del CPC con el mapa,
y el color del CPC va a la pluma de la paleta que tiene el más parecido. Así que, para dibujar un
color del ZX con una pluma determinada, llévalo al color de esa pluma. Esto es de `games/default_jsp`,
para el CPC. Dice la pluma de todos los colores menos el negro: lo que era rojo, magenta o amarillo se
dibuja con la pluma 3, rojo brillante:

```
	CPC_PALETTE	0,20,18,6
	CPC_COLOR_MAP	BLUE=20 BRIGHT_BLUE=20 CYAN=20 BRIGHT_CYAN=20 WHITE=20 BRIGHT_WHITE=20
	CPC_COLOR_MAP	GREEN=18 BRIGHT_GREEN=18
	CPC_COLOR_MAP	RED=6 BRIGHT_RED=6 MAGENTA=6 BRIGHT_MAGENTA=6 YELLOW=6 BRIGHT_YELLOW=6
```

Dónde se usa:

- `1` y `1_IMASK`: todos los gráficos del ZX y el texto;
- `1_MONO`: solo el color de los sprites, con una `CPC_PALETTE`;
- `0` y `0_IMASK`: solo el texto, porque los gráficos tienen sus propios colores del CPC;
- `2`: se ignora. En el ZX: se comprueba, y se ignora.

## CPC_SCREEN_POSITION: dónde está el juego en la pantalla

Una pantalla de CPC en modo 1 tiene 40x25 celdas, y un juego hecho para el ZX usa 32x24.
`CPC_SCREEN_POSITION` dice dónde ponerlas. Sin él, están en la esquina superior izquierda. `LEFT=4`
las pone en el centro:

```
	CPC_SCREEN_POSITION	LEFT=4
```

![Las 40x25 celdas de la pantalla del CPC, y las 32x24 del juego cuatro columnas a la derecha](../img/17-screen-position.png)

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `TOP` | no | la fila de la pantalla del CPC donde está la fila 0 del juego: 0 (por defecto) o 1 |
| `LEFT` | no | la columna de la pantalla del CPC donde está la columna 0 del juego. 0 por defecto. En los modos `1`, `1_MONO` y `1_IMASK`, de 0 a 8 (4 para el centro). En `2`, de 0 a 48 (24 para el centro). En `0` y `0_IMASK`, solo 0 |

- **Todas las posiciones del juego cuentan desde ahí**: zonas, BTiles, sprites, hotzones... No cambias
  ninguna.
- Las celdas que quedan por encima y a la izquierda del juego se quedan vacías.
- Las que quedan a la derecha y por debajo se pueden usar. Un juego para el CPC puede tener una zona
  de hasta `40 - LEFT` columnas de ancho (`80 - LEFT` en el modo 2, 20 en el modo 0) y hasta
  `25 - TOP` filas de alto. Las pantallas de un mapa dibujado para
  [MAPGEN](15-MAPGEN.md#el-tamaño-de-las-pantallas) también pueden ser así de grandes.
- El build comprueba que `GAME_AREA`, `LIVES_AREA`, `INVENTORY_AREA`, `DEBUG_AREA` y `TITLE_AREA`
  estén dentro de esos límites. Una zona que cabe en el ZX cabe aquí, pero no en el modo 0.
- Un build para el ZX lo ignora.

## CPC_ROM_FONT: las letras

El ZX usa las letras de su ROM, y el CPC también. Cuando arranca el juego, copia los caracteres 33 a
127 de la ROM del CPC a la memoria. `CPC_ROM_FONT 0` deja fuera la copia:

```
	CPC_ROM_FONT	0
```

| Valor | Qué hace |
|---|---|
| `1` (por defecto) | el juego tiene las letras del CPC |
| `0` | el juego solo tiene los caracteres de su `CUSTOM_CHARSET` ([La configuración del juego](04-GAME-CONFIG.md)). Los demás se dibujan como espacios |

Esto es lo que ahorras con `0`, además del poco código que hace la copia:

| `CPC_MODE` | Bytes |
|---|---|
| `1_MONO`, `2` | 760 |
| `1`, `1_IMASK` | 1.520 |
| `0`, `0_IMASK` | 3.040 |

Úsalo si el juego tiene su propia fuente con todos los caracteres que necesita, o si no escribe texto,
o lo dibuja con BTiles. Un `TITLE` de una pantalla con un carácter que falta es un error. Pero RAGE1
no conoce los textos que escribe tu propio código (`gfx_print_string()`, `gfx_tile_put()`,
`debug_out()`): míralos en la pantalla. Un build para el ZX comprueba el valor y lo ignora.

## CPC_FAST_SPRITES: sprites más rápidos

(Solo en `CPC_MODE 1_MONO`.) Con `1`, los sprites que se mueven se dibujan en más o menos un tercio
menos de tiempo, en los frames en que no cambia nada más en la pantalla. La imagen es la misma, y no
cambias nada en los datos ni en el código del juego. El valor por defecto es `0`.

```
	CPC_MODE	1_MONO
	CPC_FAST_SPRITES	1
```

**Con `0`**, la pantalla se dibuja por celdas de 8x8 píxeles. Un sprite que se mueve marca todas las
celdas de su lugar anterior y del nuevo. Después, cada celda marcada se vuelve a componer, con el
fondo y los sprites encima, y se copia a la pantalla. Esto es correcto en todos los casos, pero hace
el trabajo de una celda entera también donde el sprite solo está en una o dos de sus líneas.

**Con `1`**, un sprite que se ha movido no marca celdas. Se dibuja sobre el fondo directamente en la
pantalla, de una vez, y solo las líneas de píxeles de su lugar anterior y del nuevo. Los sprites que
se tocan (sus lugares anteriores y nuevos comparten columnas de celdas y líneas de píxeles) se juntan
primero en un buffer pequeño, y después se dibujan también de una vez: con dos, eso tarda más o menos
un quinto menos.

Esta forma no se puede usar siempre. El motor lo vuelve a decidir en cada frame, y un sprite que no se
puede dibujar así se dibuja por celdas, como con `0`. La imagen nunca está mal: solo que ese frame
tarda más.

| En este frame | Cómo se dibujan los sprites con `1` |
|---|---|
| se mueven el héroe y un enemigo, separados | los dos de la forma rápida |
| el héroe se mueve y toca a un enemigo | los dos juntos, de la forma rápida |
| otra cosa cambia una celda, **en cualquier parte de la pantalla**: un tile, un BTile animado, un contador, un texto, un sprite que aparece o desaparece (una bala, un enemigo eliminado) | **todos** por celdas |
| un sprite está sobre una celda que se dibuja por delante de los sprites (RAGE1 no crea ninguna, solo el código de un juego que llama a JSP) | ese por celdas |
| una parte de un sprite está fuera de su zona | ese por celdas |
| los lugares anterior y nuevo de un sprite ocupan más de 8 celdas a lo ancho, o se ha movido 16 píxeles o más | ese por celdas |

Si un sprite que hay que dibujar por celdas toca a otro, todos los sprites que tocan a otro se dibujan
por celdas en ese frame. Pasa lo mismo si dos de esos están uno encima de otro sin tocarse (en una
columna de tres, el primero y el último), o si juntos ocupan más de 64 líneas de alto en una misma
columna de celdas.

- **Cuándo usarlo:** cuando lo que hace lento al juego es dibujar los sprites, y el resto de la
  pantalla no cambia en la mayoría de los frames. Por ejemplo, una habitación con un enemigo o dos y
  el héroe caminando. En un juego de 56 pantallas para el CPC 6128, con el héroe caminando y música,
  una vuelta del bucle del juego pasó de 35,0-47,8 ms a 25,8-41,1 ms en cuatro habitaciones de 2 y 3
  enemigos. Mide el tuyo.
- **Cuándo no usarlo:** en un juego que cambia un tile, un contador o un texto en la mayoría de los
  frames. Pagas la memoria y el redibujado completo más lento a cambio de casi nada. También sirve de
  poco en un juego que es lento por otro motivo.
- **Memoria:** unos 1,6 KB del programa, o 2,3 KB con sprites de colores (una `CPC_PALETTE`), con el
  buffer incluido, y 3 bytes por cada sprite.
- **Redibujado completo:** dibujar la pantalla entera, como cuando el héroe entra en una, tarda un
  21 % más, unos 43 ms más. El código que dibuja las celdas se hace más corto, para pagar el resto.

Un `1` en otro `CPC_MODE` es un error. Un build para el ZX comprueba el valor y lo ignora.

Tu propio código solo puede notar la diferencia si usa el interior de la librería JSP: sus celdas
marcadas ("dirty") y su tabla `jsp_frame_sprites` ya no dicen qué se ha movido. Lo explica el documento
`external/jsp/doc/CPC-USAGE.md`, en el directorio de RAGE1 ("Lone MONO sprites", en inglés).

## CPC_SPRITE_SECOND_PEN: tres colores en un sprite

(Solo en `CPC_MODE 1_MONO` con una `CPC_PALETTE`.) En ese modo un sprite tiene un color, la pluma de su
`COLOR`, y el negro (la pluma 0). Con `CPC_SPRITE_SECOND_PEN 1` sus píxeles también pueden estar en
una segunda pluma, **la misma para todos los sprites del juego**. El valor por defecto es `0`.

```
	CPC_MODE	1_MONO
	CPC_PALETTE	0,13,26,6
	CPC_COLOR_MAP	WHITE=26 RED=6
	CPC_SPRITE_SECOND_PEN	1
```

La máscara y el gráfico del sprite dicen el color de cada píxel:

| Máscara | Gráfico | El píxel es |
|---|---|---|
| encendido | apagado | transparente |
| apagado | apagado | de la pluma 0 |
| apagado | encendido | de la pluma del `COLOR` del sprite |
| encendido | encendido | de la segunda pluma |

Si sacas el gráfico y la máscara del mismo PNG, ningún píxel es del último tipo. Dibuja dos PNG:

- uno para el gráfico, con los píxeles de las dos plumas en el `FGCOLOR`. Úsalo en `PNG_DATA`;
- uno para la máscara, con los píxeles transparentes y los de la segunda pluma en el `MASKCOLOR`.
  Úsalo en `PNG_MASK`.

[Sprites](06-SPRITES.md) explica esas dos líneas.

La segunda pluma es al principio la pluma 1, la de los BTiles. Tu código puede cambiarla (con
`#include "rage1/gfx.h"`):

```c
jsp_mono_second_pen = 2;	// 0 to 3
```

Un sprite muestra el cambio la próxima vez que se dibuja. Para verlo enseguida en todos, mueve cada
sprite de la pantalla al lugar donde está, y llama a `gfx_update()`.

- Ocupa unos 0,1 KB del programa, y los sprites tardan de un 1 a un 5 % más en dibujarse.
- Si tus sprites ya tienen píxeles encendidos en la máscara y en el gráfico, cambian de color: sin este
  parámetro se dibujan con la pluma del sprite.
- En otro `CPC_MODE`, o sin una `CPC_PALETTE`, `1` es un error. Un build para el ZX comprueba el valor
  y lo ignora.

## Gráficos para el CPC: CPC_PNG_DATA

En los modos `1` y `1_IMASK` tus gráficos del ZX se dibujan en color, pero siguen siendo gráficos de
dos colores en cada celda, y cada sprite tiene un color. Con `CPC_PNG_DATA` le das a un BTile o a un
sprite otro dibujo para el CPC, donde cada píxel puede ser de cualquiera de los colores de la paleta.
En los modos `0` y `0_IMASK` tienes que dárselo a todos.

La línea va en el BTile o en el sprite. Este es el héroe de `games/minimal_jsp_cpc_mode1`:

```
	CPC_PNG_DATA	FILE=game_data/png/hero.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=128 MASKCOLOR=ff00ff
```

Cómo se hace:

1. **Elige primero la paleta** y escríbela en `CPC_PALETTE`.
2. **Dibuja el PNG con los valores RGB** de la tabla [de arriba](#qué-cambia-si-conoces-el-zx), solo
   con los colores de la paleta. El rojo, el verde y el azul son cada uno `00`, `80` o `FF`. Otro
   valor se convierte en el más cercano, con un aviso. Un color que no está en la paleta es un error.
3. **El tamaño es el del BTile o el del sprite**: 8 píxeles por cada una de sus `COLS`, y 8 por cada
   una de sus `ROWS`, multiplicado por sus `FRAMES` (un frame debajo de otro). También en el modo 0:
   una celda tiene 8x8 píxeles, pero son anchos.
4. **En un sprite, pinta lo que es transparente** de un color que no esté en el sprite, y dilo en
   `MASKCOLOR`. Los píxeles transparentes del propio PNG cuentan como negros, también en un BTile.

Puedes escribir varias líneas en un mismo BTile o sprite: sus trozos se ponen uno debajo de otro. Los
argumentos, uno a uno, están en [BTiles](05-BTILES.md) y en [Sprites](06-SPRITES.md).

Si el juego es también para el ZX, pon la línea en el overlay con un parche, y el PNG en el directorio
`png/` del overlay:

```
// cpc464/game_data/patches/btiles/cpc_art.gdata
PATCH_BTILE NAME=Live
	CPC_PNG_DATA	FILE=game_data/png/live_cpc.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8
END_BTILE
```

La ruta de `FILE` empieza por `game_data/`, también en un overlay: los ficheros ya están juntos cuando
el build los lee. Para un sprite es igual, con `PATCH_SPRITE` y `END_SPRITE`, y `MASKCOLOR`.

Los modos `1_MONO` y `2`, y el ZX, no dibujan `CPC_PNG_DATA`. Así que conserva también los gráficos
del ZX (`PNG_DATA` o `PIXELS`), salvo que el juego no se compile nunca para ellos.

## CPC_SET_INK: cambiar un color durante el juego

(Solo CPC.) `CPC_SET_INK` es una acción de una regla ([Reglas](11-RULES.md)) que cambia el color de
una pluma. Todo lo que está dibujado con esa pluma, en toda la pantalla, cambia a la vez, y no se
pierde tiempo en volver a dibujar nada. Úsala para una tormenta, una habitación sin luz, o una alarma.

Esta regla, de `games/palette_cpc`, cambia tres colores a los dos segundos:

```
BEGIN_RULE
	SCREEN	Screen01
	WHEN	GAME_LOOP
	CHECK	GAME_TIME_MORE_THAN 2
	DO	CPC_SET_INK PEN=0 FW=1
	DO	CPC_SET_INK PEN=2 FW=BRIGHT_GREEN
	DO	CPC_SET_INK PEN=BORDER FW=BRIGHT_RED
END_RULE
```

| Antes | Después |
|---|---|
| ![El juego con su paleta](../img/cpc-set-ink-before.png) | ![El fondo es azul, el héroe verde y el borde rojo](../img/cpc-set-ink.png) |

| Argumento | ¿Obligatorio? | Qué es |
|---|---|---|
| `PEN` | sí | la pluma, o `BORDER` para el borde de la pantalla. Las plumas son 0-1 en los modos `1_MONO` y `2`; 0-3 en `1`, `1_IMASK` y `1_MONO` con una `CPC_PALETTE`; 0-15 en `0` y `0_IMASK` |
| `FW` | sí | el color nuevo: un color del CPC, de 0 a 26, o el nombre de un color del ZX, como `RED` o `BRIGHT_GREEN`. Un nombre se convierte en un color del CPC como en `CPC_COLOR_MAP` |

- El color se queda, también en las demás pantallas, hasta que otra regla lo cambia o termina la
  partida. Para volver al primer color, escribe otra regla.
- Cuando termina la partida, el motor vuelve a poner la paleta del juego y el borde negro, antes de la
  pantalla de "game over" o la del final. Así que el menú y la siguiente partida tienen los colores
  correctos.
- En el ZX no hace nada. Puedes dejar la regla en los ficheros comunes de `flow/`.

## La pantalla de carga

`LOADING_SCREEN` ([La configuración del juego](04-GAME-CONFIG.md)) funciona en el CPC con una imagen
de su propio tamaño, no con la del ZX:

```
	LOADING_SCREEN	PNG=game_data/png/loading_screen.png CPC_MODE=0 WAIT_ANY_KEY=1
```

| `CPC_MODE` en la línea | Tamaño del PNG | Colores como máximo | Juego de demostración |
|---|---|---|---|
| `0` | 160x200 | 16 | `loadscreen_mode0_cpc` |
| `1` (por defecto) | 320x200 | 4 | `loadscreen_cpc` |
| `2` | 640x200 | 2 | `loadscreen_mode2_cpc` |

| Modo 0 | Modo 1 | Modo 2 |
|---|---|---|
| ![Una pantalla de carga en modo 0](../img/cpc-loading-mode0.png) | ![Una pantalla de carga en modo 1](../img/cpc-loading-mode1.png) | ![Una pantalla de carga en modo 2](../img/cpc-loading-mode2.png) |

- Este `CPC_MODE` es solo para la pantalla de carga. Puede ser distinto del modo del juego.
- La imagen puede tener cualquiera de los 27 colores: no usa la paleta del juego. El color con más
  píxeles es también el del borde. Un píxel transparente cuenta como negro.
- `WAIT_ANY_KEY=1` espera a que se pulse una tecla, o un joystick, cuando todo está cargado.
- `SCR=` es un fichero de una pantalla de ZX. Un build para el CPC ignora esa línea, con un aviso,
  también su `WAIT_ANY_KEY`, y el juego no tiene pantalla de carga.
- Si el juego de ZX tiene una pantalla de carga de 256x192, pon otra `LOADING_SCREEN` en el overlay, o
  un PNG con el mismo nombre.
- Un juego de CPC 464 con SUBs ([Memoria](16-MEMORY.md)) no puede tener pantalla de carga.

## Teclas y joysticks

Las teclas son las mismas que en el ZX: `Q`, `A`, `O`, `P` y espacio, e `Y` para la pausa. El juego
empieza con el teclado, y tu menú puede elegir un joystick. Los nombres de los joysticks son
distintos:

| En el código del menú | ZX | CPC |
|---|---|---|
| `CTRL_TYPE_KEYBOARD` | sí | sí |
| `CTRL_TYPE_KEMPSTON`, `CTRL_TYPE_SINCLAIR1` | sí | no |
| `CTRL_TYPE_JOY1`, `CTRL_TYPE_JOY2` | no | sí |

Un nombre que no existe en la máquina no compila. Ponlos en un pequeño fichero `.h`, y otro con el
mismo nombre en el overlay, como hace `games/default_jsp` con `game_src/menu_controllers.h` y
`cpc464/game_src/menu_controllers.h`:

```c
#define MENU_OPTION_2_TYPE	CTRL_TYPE_JOY1
#define MENU_OPTION_3_TYPE	CTRL_TYPE_JOY2
```

El segundo joystick del CPC usa los mismos cables que las teclas `6`, `5`, `R`, `T` y `G`: la máquina
no puede distinguir uno de otras. En los joysticks con dos botones, solo se lee el primero.

## Sonido

El CPC no tiene beeper: los efectos y la música los toca su chip de sonido, el AY, como explica
[Sonido y música](13-SOUND.md).

## Código para las dos máquinas

El código C de tu juego ([Tu propio código](12-GAME-FUNCTIONS.md)) compila para las dos máquinas si
solo usa lo que da RAGE1:

| En vez de | Usa | De |
|---|---|---|
| `#include <arch/spectrum.h>` | `#include "rage1/platform.h"` (tiene `INK_*`, `PAPER_*` y `BRIGHT`) | |
| `zx_border( colour )` | `gfx_set_border( colour )` | `rage1/gfx.h` |
| `in_wait_key()`, `in_wait_nokey()`, `in_pause( ms )` | `input_wait_key()`, `input_wait_nokey()`, `input_pause( ms )` | `rage1/input.h` |
| `in_inkey()` | `input_capture_scancode()`: espera una tecla y la devuelve. Compárala con `INPUT_KEY_0` a `INPUT_KEY_9`, `INPUT_KEY_A` a `INPUT_KEY_Z`, `INPUT_KEY_SPACE` o `INPUT_KEY_ENTER` (la tecla Return grande en el CPC) | `rage1/input.h` |
| `bit_beepfx( ... )` | `audio_sfx_play( SOUND_<EVENT> )` | [Sonido](13-SOUND.md) |

- Para `input_capture_scancode()`, uno de los ficheros `.c` del juego tiene que tener esta línea. En
  el CPC no añade nada:

  ```c
  #include "rage1/input_capture_scancode.h"
  ```

- Si tu menú deja que el jugador elija las teclas, llama a `input_wait_nokey()` después de cada
  `input_capture_scancode()`. Sin eso, una sola pulsación puede contar como varias teclas.
- En el CPC 6128 `SOUND_<EVENT>` es un número, no la dirección del sonido. Pásaselo a
  `audio_sfx_play()` y no hagas nada más con él.
- No uses números con decimales (`float`), ni `malloc()`, ni las rutinas del firmware del CPC: el
  juego usa la memoria del firmware.

Donde el código tenga que ser distinto, pregunta por la máquina:

```c
#include "features.h"
#include "rage1/gfx.h"

void my_colours( void ) {
#ifdef BUILD_FEATURE_PLATFORM_CPC464
    gfx_set_border( INK_BLACK );
#else
    gfx_set_border( INK_BLUE );
#endif
}
```

Los nombres son `BUILD_FEATURE_PLATFORM_ZX48`, `BUILD_FEATURE_PLATFORM_ZX128`,
`BUILD_FEATURE_PLATFORM_CPC464` y `BUILD_FEATURE_PLATFORM_CPC6128`. También hay uno para el modo del
juego, como `BUILD_FEATURE_CPC_MODE_1_MONO` o `BUILD_FEATURE_CPC_MODE_1`.

## Qué no hay en el CPC

| En el ZX | En el CPC |
|---|---|
| cada celda tiene su propia tinta y su propio papel | 2, 4 o 16 colores para toda la pantalla |
| `FLASH` | nada parpadea. Cambia una tinta con `CPC_SET_INK` |
| `GFX_BACKEND SP1` | solo JSP |
| `COLOR` con `RUNTIME_MONO=1` ([Color](14-COLOUR.md)) | no hace nada: cambia las tintas |
| `LOADING_SCREEN SCR=` | solo `PNG=` |
| el beeper | el chip AY |
| joysticks Kempston y Sinclair | los dos joysticks del CPC |
| `BIN_TARGET` con `tap`, `nex`, `p3dsk`, `vtdsk` | `cdt` y `dsk` |

## ¿CPC 464 o CPC 6128?

| | `cpc464` | `cpc6128` |
|---|---|---|
| Funciona en | CPC 464, 664 y 6128 | solo CPC 6128 |
| Memoria | 64K | 128K, en bancos |
| A qué build de ZX se parece | `zx48` | `zx128` |
| Datasets | el juego tiene solo uno, siempre en la memoria | en los bancos, y se traen cuando hacen falta |
| Codesets | el código va en el programa | en los bancos. Sus funciones no pueden dibujar |
| Música y efectos | en el programa | en un banco |
| `SHARED_BTILE_CELLS` | se ignora, como en `zx48` | sí |
| Una función `USER_CELLS_LOADED` ([Color](14-COLOUR.md)) | un error, como en `zx48` | sí |
| SUBs | sí, sin `COMPRESS`, y se cargan donde se ejecutan | sí |
| Sin `BIN_TARGET` obtienes | una cinta, `cdt` | un disco, `dsk` |

[Memoria](16-MEMORY.md) explica las palabras de esta tabla. En pocas palabras: si el juego cabe en
`cpc464`, ese build funciona en todos los CPC. Si es un juego de 128K en el ZX, el suyo es `cpc6128`.

`games/minimal_jsp` y `games/default_jsp` tienen los dos overlays.

## Arrancar el juego en un CPC

- **Desde un disco:** `RUN"GAME`
- **Desde una cinta:** `RUN"`, y después PLAY en el casete y cualquier tecla. En un CPC 664 o 6128,
  escribe antes `|TAPE`.

`make run` lo hace por ti en un emulador: ver [Compilar, ejecutar y depurar](18-BUILDING.md). Una
cinta carga tan despacio como en 1985, unos 5 segundos por cada K.

Si copias los ficheros a otro disco, cópialos todos. Además de `GAME`, un juego de CPC 6128 tiene un
fichero por cada banco (`GAME.B4`...). Un juego con pantalla de carga tiene `SCREEN` y `MAIN`, y uno
con SUBs tiene `MAIN` y `SUB0.BIN`, `SUB1.BIN`...

## Errores frecuentes

| Qué ves | Por qué | Qué hacer |
|---|---|---|
| `the CPC sprite engine is JSP, not SP1: remove the SP1 setting ...` | la configuración común del juego dice `GFX_BACKEND SP1` | escribe `GFX_BACKEND JSP` en el overlay |
| `game '...' does not declare an overlay for platform 'cpc464'` | no hay un directorio `cpc464/game_data/` en el juego | créalo, aunque esté vacío |
| `the game declares PLATFORM cpc464, not a ZX platform` | compilas para el ZX un juego cuyo propio `PLATFORM` es un CPC | di una máquina ZX en la configuración común, y usa overlays para el CPC |
| `'nex' is not a target of platform cpc464, whose targets are: cdt, dsk` | se usa para el CPC el `BIN_TARGET` del ZX | escribe otro `BIN_TARGET` en el overlay |
| `LEFT must be 0..8` | el juego no cabe tan a la derecha | ver los límites de [`CPC_SCREEN_POSITION`](#cpc_screen_position-dónde-está-el-juego-en-la-pantalla) |
| `RIGHT=30 does not fit on the CPC screen: ... RIGHT must be 0..19` | el modo 0 tiene 20 columnas | dale al juego otras zonas y otro mapa para ese modo |
| `CPC_MODE 0 needs 16 colours, CPC_PALETTE gives 4` | la paleta es de otro modo | escribe 16 números |
| `CPC_PALETTE must be 4 CPC firmware colours 0..26 ...` | un nombre, `AUTO`, o un número de colores que no es 4 ni 16 | escribe números. Para la paleta automática, quita la línea |
| `CPC_MODE 2 takes its 2 colours from DEFAULT_BG_ATTR ...` | el modo 2 no tiene `CPC_PALETTE` | quítala |
| `CPC_MODE 0 draws CPC art only, and it has none: give it CPC_PNG_DATA` | el modo 0 no puede dibujar gráficos del ZX | dibújalos, o usa el modo `1` |
| `colour ff00ff (firmware colour 8) is not in the palette ...` | el PNG tiene un color que el juego no tiene | cambia el PNG o la `CPC_PALETTE`. En un sprite, mira si falta `MASKCOLOR` |
| `CPC_PNG_DATA gives 16x8 pixels, it needs 8x8 (COLS*8 x ROWS*8*FRAMES)` | el trozo de la imagen no es del tamaño del BTile | corrige `WIDTH` y `HEIGHT`, o `COLS` y `ROWS` |
| `it needs CPC_MODE 1_MONO, and the game is in CPC_MODE 1` | `CPC_FAST_SPRITES 1` en otro modo | quítalo, o usa `1_MONO` |
| `it needs CPC_MODE 1_MONO and a CPC_PALETTE` | lo mismo, con `CPC_SPRITE_SECOND_PEN` | quítalo, o añade lo que falta |
| `PEN=5, but CPC_MODE 1_MONO has pens 0..3 (and BORDER)` | un `CPC_SET_INK` con una pluma que el modo no tiene | usa una pluma del modo |
| El juego se ve oscuro | los colores del ZX sin `BRIGHT` son oscuros en el CPC | cámbialos con `CPC_COLOR_MAP` |
| Dos cosas que tenían colores distintos son iguales en el CPC | sus colores van a la misma pluma | lleva uno de ellos al color de otra pluma |
| El héroe tiene agujeros, y se ve el fondo por ellos | la pluma 0 es transparente en los modos `_IMASK` | dibuja esos píxeles en el color de otra pluma, o usa el modo sin `_IMASK` |
| El juego está a la izquierda de la pantalla | no hay `CPC_SCREEN_POSITION` | `CPC_SCREEN_POSITION LEFT=4` |
| Un texto no está, o tiene huecos | `CPC_ROM_FONT 0`, y los caracteres no están en `CUSTOM_CHARSET` | añádelos, o quita la línea |

## Ver también

- Juegos de demostración: `games/minimal_jsp` y `games/default_jsp` (un juego de ZX con overlays para
  los dos CPC), `games/minimal_jsp_cpc_mode1`, `games/minimal_jsp_cpc_mode2`,
  `games/minimal_jsp_cpc_mode0` y `games/minimal_jsp_cpc_mode0_imask` (un modo cada uno),
  `games/palette_cpc` y `games/palette_mono_cpc` (paletas y `CPC_SET_INK`), `games/loadscreen_cpc`
  (pantalla de carga).
- [La configuración del juego](04-GAME-CONFIG.md), [Color](14-COLOUR.md), [Memoria](16-MEMORY.md) y
  [Compilar, ejecutar y depurar](18-BUILDING.md).
- [CPC-MEMORY-MAP.md](../../design/CPC-MEMORY-MAP.md) (en inglés): la memoria de las dos máquinas, en
  detalle.
- [CPC-LOADERS.md](../../design/CPC-LOADERS.md) (en inglés): cómo se carga un juego desde disco y
  desde cinta.
