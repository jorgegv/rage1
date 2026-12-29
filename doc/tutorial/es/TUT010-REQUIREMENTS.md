_[English version](../TUT010-REQUIREMENTS.md)_

# Comprobar que los requisitos de RAGE1 están instalados y funcionan

Como primer paso tenemos que asegurarnos de que nuestra toolchain para
compilar juegos RAGE1 está bien instalada y funciona.

RAGE1 compila tu juego con [Z88DK](https://github.com/z88dk/z88dk/wiki)
(el compilador de C, el ensamblador y las librerías para máquinas Z80) y
algunas herramientas más: unos cuantos scripts en Perl, `bas2tap` para el
cargador BASIC del ZX Spectrum y `2cdt` para las cintas del Amstrad CPC.
Para ejecutar tu juego también necesitas un emulador: para el ZX Spectrum
te recomiendo [JNext](https://www.jnext.es), mi propio emulador, y para el
Amstrad CPC, [Caprice32](https://github.com/ColinPitrat/caprice32).

JNext emula el ZX Spectrum 48K, 128K, +3, Pentagon y Next.  La forma
recomendada de instalarlo es un paquete de su [última
release](https://github.com/jorgegv/jnext/releases/latest): hay paquetes
para varias distribuciones de Linux (y un Flatpak para cualquier otra), para
Windows y para macOS; el README de JNext explica cuál elegir.  La primera
vez que lo ejecutas, JNext se ofrece a descargar su imagen de tarjeta SD,
que contiene las ROMs: acepta.  FUSE también funciona bien, si lo
prefieres: RAGE1 ejecuta tu juego en JNext con `make run`, y en FUSE con
`make run-fuse`.

Hay dos formas de conseguir la toolchain:

- **La imagen Docker de RAGE1:** todo lo necesario para compilar juegos
  RAGE1, listo para usar con Docker.  Es la forma más fácil.

- **Una instalación nativa:** instalas Z88DK y las demás herramientas en tu
  propio ordenador Linux (o en WSL2 en Windows).

Elige una de las dos, y después comprueba que todo funciona con las pruebas
del final de este capítulo.

## Opción A: la imagen Docker de RAGE1

La imagen Docker de RAGE1 es un sistema Linux con Z88DK y todas las demás
herramientas de build ya instaladas y configuradas; se genera a partir del
fichero [`docker/Dockerfile`](../../../docker/Dockerfile) del repositorio de
RAGE1.  Tiene las mismas versiones que RAGE1: la imagen para la versión
`<version>` de RAGE1 es `zxjogv/rage1-z88dk:<version>-build`, p. ej.
`zxjogv/rage1-z88dk:0.7.0-build` para RAGE1 0.7.0 a 0.7.5 (ver
[`docker/README.md`](../../../docker/README.md)).  Usa la que corresponda a
la versión de RAGE1 con la que vas a trabajar.

<!-- Comprobar antes de la release 0.7.0: la etiqueta zxjogv/rage1-z88dk:0.7.0-build está publicada en Docker Hub (#271). -->

Primero instala Docker (ver [Get Docker](https://docs.docker.com/get-docker/)).
Después crea un directorio para tu trabajo con RAGE1 (yo al mío lo llamo
`rage1-games`), entra en él y arranca un contenedor con él:

```
mkdir rage1-games
cd rage1-games
docker run -v ${PWD}:/src/ -it zxjogv/rage1-z88dk:0.7.0-build /bin/bash
```

Esto abre una shell dentro del contenedor, en su directorio `/src`, que es
tu directorio `rage1-games`: todo lo que crees ahí está también en tu propio
directorio `rage1-games`, y se queda ahí cuando sales del contenedor
(teclea `exit`).  A partir de ahora, todos los comandos de build del
tutorial se teclean en esta shell.

La imagen no lleva emuladores: tus juegos los ejecutas en JNext (o en
Caprice32 para el CPC) instalado en tu propio ordenador, desde tu
directorio `rage1-games`.

**Usuarios de Linux:** la imagen se ejecuta con el usuario `rage1`, uid 1000
y gid 1000, no como `root`.  Los ficheros que crea en tu directorio
`rage1-games` pertenecen al uid 1000 en tu ordenador, que es tu propio
usuario cuando tu uid es 1000 (el primer usuario de la mayoría de los
sistemas Linux; `id -u` te dice el tuyo), y ese directorio tiene que poder
escribirlo el uid 1000.  Con Podman sin root, añade `--userns=keep-id`, para
que el uid 1000 dentro del contenedor sea tu propio usuario:

```
podman run --userns=keep-id -v ${PWD}:/src/:z -it docker.io/zxjogv/rage1-z88dk:0.7.0-build /bin/bash
```

(el `:z` hace falta en sistemas con SELinux, como Fedora).  En Linux la
instalación nativa que viene a continuación también es fácil.

## Opción B: instalación nativa

### Instalar Z88DK

RAGE1 necesita Z88DK 2.5, compilado con soporte de SDCC (el compilador de C
que usa RAGE1).  Sigue las instrucciones normales de instalación de Z88DK,
que puedes encontrar [en este
enlace](https://github.com/z88dk/z88dk/wiki/installation).

En Linux recomiendo compilarlo desde el código fuente: solo hay que instalar
los requisitos que se indican ahí, clonar el repositorio y lanzar los
siguientes comandos (la imagen Docker lo compila de la misma forma):

```
git clone --recursive --branch v2.5 https://github.com/z88dk/z88dk.git
cd z88dk
export BUILD_SDCC=1
export BUILD_SDCC_HTTP=1
chmod 755 build.sh
./build.sh
```

Cuando termine la compilación, ejecuta este comando dentro del directorio
`z88dk` para preparar el entorno para usar Z88DK (sí, eso es un punto al
principio de la línea).  Tienes que hacerlo en cada terminal nueva en la
que compiles juegos RAGE1:

```
. ./set_environment.sh
```

Una vez instalado Z88DK, lanza el comando `zcc` sin argumentos.  Debería
quejarse con un error parecido a este:

```
zcc - Frontend for the z88dk Cross-C Compiler - v26997-37960a1a59-<date>

Usage: zcc +[target] {options} {files}

Options:
(...) (lots of options and lines)
```

El campo que va después de `Compiler -` tiene tres partes: un número de
build (`v26997`), el commit de Z88DK (`37960a1a59` para Z88DK 2.5) y una
fecha.  El commit es lo que identifica tu versión de Z88DK; el número de
build no.
Cada versión de RAGE1 indica los commits de Z88DK con los que está probada
en su fichero [`etc/z88dk-version`](../../../etc/z88dk-version), y el build
de un juego te avisa si el tuyo no es uno de ellos.

En este punto, Z88DK está instalado y se puede usar.

### Instalar las demás herramientas

Las demás herramientas y módulos de Perl que necesita RAGE1 están en
[REQUIREMENTS.md](../../REQUIREMENTS.md), con los comandos para instalarlos
en varias distribuciones de Linux.  `bas2tap` y `2cdt` no suelen venir
empaquetados: compílalos desde sus fuentes (los enlaces están en
REQUIREMENTS.md) y cópialos a un directorio de tu `PATH` (la imagen Docker
los copia al directorio `bin` de Z88DK).

También necesitas `rsync`, que `make new-game` usa para crear tu juego (ver
el [capítulo 2](TUT020-SKELETON.md)).

## Comprobar que puedes compilar para ZX

Una vez instalado tu entorno Z88DK, vamos a intentar compilar un programa
de prueba sencillo para asegurarnos de que todos los compiladores y
librerías necesarios también están en su sitio (deberían estarlo, pero
nunca se sabe...)

Abre un editor de texto (GEdit, Vim, Emacs, Notepad...), y copia y pega el
siguiente código:

```c
#include <stdio.h>

void main( void ) {
    puts( "Hello world!" );
}
```

Guárdalo con el nombre `test.c`, y después compílalo con el siguiente
comando.  Debería compilar y enlazar sin errores:

```bash
zcc +zx -vn -compiler=sdcc -clib=sdcc_iy test.c -o test -create-app
```

Después de esto, debería haberse generado un fichero `test.tap` en la misma
carpeta que el fichero `test.c`.  Ejecútalo en JNext como un Spectrum 48K:

```
jnext --machine 48k test.tap
```

(o `fuse test.tap` en FUSE) y deberías ver en la pantalla del Spectrum un
texto como este:

![TEST](../img/010-test.png)

La línea de comandos anterior incluye el compilador y la librería de C
concretos que usa RAGE1 para el ZX Spectrum:

- `+zx` le dice al compilador que genere código para el ZX Spectrum

- `-compiler=sdcc` selecciona el compilador de C SDCC (Z88DK trae dos
  compiladores, SCCZ80 y SDCC; SDCC es algo mejor y genera código más
  optimizado)

- `-clib=sdcc_iy` selecciona la librería de C que se usa con el compilador

- `-create-app` le dice al compilador que genere un fichero `.tap` cuando la
  compilación termine bien, listo para ejecutarse en cualquier emulador de
  Spectrum.

Si todo funciona bien, podemos estar razonablemente seguros de que todo lo
relacionado con Z88DK está en su sitio.

## Comprobar que puedes compilar un juego RAGE1

La última prueba compila un juego RAGE1 de verdad: `minimal`, el más pequeño
de los juegos de prueba que vienen con RAGE1.  Descarga RAGE1 de GitHub (en
el contenedor Docker, o en el directorio que quieras si tienes una
instalación nativa), y compila el juego desde el directorio de RAGE1:

```
git clone --recursive https://github.com/jorgegv/rage1.git
cd rage1
make build target_game=games/minimal
```

El build tarda un par de minutos, y debería terminar con estas líneas:

```
Building final TAP game-zx48.tap...
Checking all compiler sections in MMAP.INC...
Build completed SUCCESSFULLY
```

El juego es el fichero `game-zx48.tap` del directorio `rage1`.  Con una
instalación nativa, lo ejecutas en JNext con:

```
make run
```

(`make run-fuse` lo ejecuta en FUSE).  Con la imagen Docker, ejecuta
`jnext --machine 48k game-zx48.tap` en tu propio directorio `rage1-games/rage1`,
fuera del contenedor.

El juego arranca directamente, sin menú: un muñequito que mueves con las
teclas Q, A, O y P (Espacio dispara), un corazón dibujado en la pantalla y
tus vidas en la parte de abajo:

![El juego minimal](../img/010-minimal.png)

Si has llegado hasta aquí, tu entorno de RAGE1 está listo, y puedes pasar
al siguiente capítulo del tutorial.
