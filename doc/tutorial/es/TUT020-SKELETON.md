_[English version](../TUT020-SKELETON.md)_

# Crear el esqueleto del juego

## Procedimiento general de diseño

El procedimiento que seguí con Famargon, y el que seguiremos en este
tutorial, es el siguiente:

1.  Piensa una idea o un argumento para la aventura: inventa una historia
    general, piensa en los personajes principales, los objetivos, los
    posibles enemigos, los objetos, etc.  No hace falta que seas muy
    preciso, solo algo para empezar.

2.  Haz un boceto de los gráficos del héroe, los objetos y los enemigos
    (en papel)

3.  Dibuja unas pocas (2 o 3) de las pantallas iniciales (en papel) y
    conéctalas en un mapa

4.  Dibuja tus gráficos con algún programa de gráficos (p. ej.  GIMP,
    Photoshop), expórtalos en un formato que RAGE1 pueda cargar (PNG), y
    defínelos en los ficheros de datos de RAGE1

5.  Crea los ficheros de datos de las pantallas del mapa del juego: añade
    tiles, enemigos, reglas, etc.

6.  Prueba el juego y sigue añadiendo elementos (pantallas del mapa, tiles,
    enemigos, reglas, objetos) para dar forma a la historia de tu juego

7.  Repite hasta que estés contento con tu juego

Pero antes de todo eso, necesitamos un juego con el que empezar.  No hace
falta que crees sus ficheros a mano: RAGE1 puede crear un juego mínimo pero
totalmente funcional que compila a la primera, y tú construyes tu juego
sobre él, añadiendo funcionalidades y elementos paso a paso.

## Crear el juego

Creamos el juego desde el directorio de RAGE1 que clonamos en el [capítulo
1](TUT010-REQUIREMENTS.md).  Mi juego se llamará `mygame`, y estará al lado
del directorio `rage1` (el nombre del tuyo lo eliges tú :-) ).

**Usuarios de Docker:** `make new-game` necesita `rsync`, que la imagen
`rage1-z88dk` no incluye.  Instálalo primero en el contenedor con
`dnf install -y rsync` (el contenedor lo olvida cuando sales, así que
tendrás que volver a hacerlo la próxima vez que crees un juego).  Si no,
el comando falla con `rsync: command not found`.

Ahora teclea:

```
cd rage1
git init ../mygame
make new-game target=../mygame
```

`git init` crea el directorio del juego como un repositorio GIT vacío, para
que puedas llevar el control de tus cambios desde el principio (este paso
es opcional, pero recomendable).  `make new-game` crea el juego:

```
Creating game directory ../mygame...
Syncing library and game template files... Done!
Adding RAGE1 as the submodule 'rage1' of ../mygame...
```

`make new-game` copia un juego de plantilla (el juego `minimal` del
[capítulo 1](TUT010-REQUIREMENTS.md)) en el nuevo directorio, le escribe un
`Makefile` y añade su propia copia de RAGE1 como el directorio `rage1`:
como el directorio de nuestro juego es un repositorio GIT, RAGE1 se añade
como submódulo de git, de forma que los propios commits del juego fijan la
versión de RAGE1 con la que se compila.  Ya puedes guardar esta primera
versión de tu juego:

```
cd ../mygame
git add .
git commit -m "New game from the RAGE1 template"
```

(Si GIT te pregunta quién eres, te muestra los dos comandos `git config`
que tienes que teclear antes.)

Consulta [USAGE-OVERVIEW.md](../../USAGE-OVERVIEW.md) (sección "New game
creation") para todos los detalles, p. ej. cómo crear el juego en un
directorio que no es un repositorio GIT, cómo compilarlo con otro checkout
de RAGE1, o cómo pasarlo a una versión más nueva de RAGE1.

## Estructura de directorios

Este es el aspecto del directorio de nuestro nuevo juego:

```
mygame
├── Makefile
├── game_data
│   ├── btiles
│   ├── game_config
│   ├── heroes
│   ├── map
│   └── sprites
├── game_src
│   ├── README.md
│   └── menu.c
└── rage1
```

- `Makefile`: solo dos líneas que incluyen el `Makefile.game` de RAGE1,
  donde están todas las reglas de build.  Si alguna vez necesitas reglas
  propias, ponlas en un fichero llamado `Makefile.custom` en el directorio
  del juego, y se incluyen automáticamente.

- `game_data`: los ficheros de datos del juego (ficheros `.gdata`), que
  describen todo lo que hay en el juego.  Están repartidos en varios
  directorios para tenerlos ordenados:
  - `game_config`: la configuración general del juego (`Game.gdata`)
  - `btiles`: los tiles de fondo (BTiles) que decoran las pantallas
  - `sprites`: los sprites del héroe, los enemigos y los disparos
  - `heroes`: el héroe
  - `map`: las pantallas del mapa del juego

  A medida que el juego crezca añadiremos más, p. ej. `flow` para las
  reglas del juego (capítulo 10).  El build lee los ficheros `.gdata` de
  estos directorios; su sintaxis se describe en
  [DATAGEN.md](../../DATAGEN.md).

- `game_src`: el código propio de tu juego (C o ensamblador).  La plantilla
  solo tiene una función de menú en `menu.c`, que selecciona el teclado como
  control y arranca el juego directamente.

- `rage1`: el motor RAGE1, el submódulo GIT.  No hace falta que cambies nada
  en él.

Los gráficos de la plantilla están dibujados con caracteres ASCII dentro de
los ficheros `.gdata`.  Esto vale para gráficos diminutos, pero es mucho más
engorroso que dibujarlos en un editor de imágenes: a partir del capítulo 4
los sustituiremos por ficheros PNG.

## Elegir la librería de sprites

Como expliqué en la [introducción](TUT000-INTRO.md), este tutorial usa la
librería de sprites JSP, mientras que un juego de ZX que no dice nada usa
SP1.  Así que vamos a cambiarlo ahora mismo: abre
`game_data/game_config/Game.gdata` en tu editor de texto, y añade una línea
`GFX_BACKEND JSP` después de la línea `PLATFORM`, para que empiece así:

```
BEGIN_GAME_CONFIG
	NAME		MinimalGame
	PLATFORM	zx48
	GFX_BACKEND	JSP
	SCREEN		INITIAL=Screen01
	...
```

La línea `PLATFORM zx48` dice que nuestro juego se compila para el Spectrum
48K.  La cambiaremos en el capítulo 13, cuando pasemos el juego al Spectrum
128K.

## Compilar y ejecutar el juego

Compilar el juego es fácil: en el directorio del juego, teclea:

```
make build
```

El build se ejecuta en el directorio `rage1` del juego.  Muestra los
directorios del juego y de RAGE1 y la versión de RAGE1, y después el avance
del build.  Al cabo de un par de minutos, tu juego estará compilado en un
fichero TAP llamado `game.tap` en el directorio del juego, que luego puedes
distribuir o usar como quieras; toda la salida del build se guarda también
en `build.log`.

Una vez creado el fichero `game.tap`, ejecútalo en JNext desde el directorio
del juego:

```
make run
```

Usuarios de Docker: en su lugar, teclea `jnext --machine 48k game.tap` en
el directorio del juego, fuera del contenedor, ya que la imagen no lleva
emulador.  Si prefieres FUSE, `make run-fuse` carga el juego en él.
Deberías ver la misma pantalla que la del juego `minimal` del [capítulo
1](TUT010-REQUIREMENTS.md), ahora dibujada por JSP.

También hay un comando `make mem`, que muestra cuánta memoria usa tu juego;
te vendrá bien cuando el juego crezca.

`make run` también funciona después de un build para el Amstrad CPC:
entonces arranca el emulador Caprice32 (pon en `CAP32DIR` el directorio
donde está instalado).  Lo veremos en el capítulo 17.

¡Enhorabuena, ya tienes un juego que funciona!  Ahora podemos empezar a
hacerlo nuestro.
