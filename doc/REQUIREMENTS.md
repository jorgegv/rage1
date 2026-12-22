# Linux Requirements

* [Z88DK version 2.5](https://github.com/z88dk/z88dk/wiki)
* [bas2tap](https://github.com/speccyorg/bas2tap)
* [2cdt](https://github.com/cpcitor/2cdt)
* Perl 5
* Perl modules:
  * `Data::Compare`
  * `List::MoreUtils`
  * `File::Copy`
  * `GD`
  * `YAML`
  * `Algorithm::FastPermute`
  * `Digest::SHA1`
* M4
* [JNext (ZX Spectrum Emulator)](https://www.jnext.es): `make run` on the ZX
* Fuse (ZX Spectrum Emulator): optional, `make run-fuse` and `make debug`
* [Caprice32 (Amstrad CPC Emulator)](https://github.com/ColinPitrat/caprice32): `make run` on the CPC
  * `make run` does not look for it in your PATH: it runs `$(CAP32DIR)/cap32` with
    `$(CAP32DIR)/cap32.cfg` (default `CAP32DIR=$HOME/src/cpc/caprice32`); set
    `CAP32` to run another binary. See [chapter 17 of the tutorial](tutorial/TUT170-CPC.md).
* make
* git
* rsync (`make new-game`)

With the exception of Z88DK, all the other modules and requirements are available in standard repos for most distributions

## Specific instructions for Fedora

Enter the following command for installing the required packages:

```
sudo dnf install -y perl perl-Data-Compare perl-List-MoreUtils perl-File-Copy perl-GD perl-YAML m4 make perl-Algorithm-FastPermute rsync
```

## Specific instructions for Ubuntu, Debian and Linux Mint

Enter the following command for installing the required packages:

```
sudo apt install -y perl libdata-compare-perl liblist-moreutils-perl libgd-perl libyaml-perl m4 make rsync
```

# Windows Requirements

* [Z88DK](https://github.com/z88dk/z88dk/wiki)
* [CYGWIN GNU Distribution for Windows](https://cygwin.com/install.html).
* On CYGWIN installation, select at least the following packages in addition to the default packages:
  * m4
  * make
  * perl
  * perl-Data-Compare
  * perl-List-MoreUtils
  * perl-File-Copy
  * perl-GD
  * perl-YAML
* [JNext (ZX Spectrum Emulator)](https://www.jnext.es): `make run` on the ZX
* [Fuse (ZX Spectrum Emulator)](https://sourceforge.net/projects/fuse-emulator/files/fuse/): optional, `make run-fuse` and `make debug`
* [Caprice32 (Amstrad CPC Emulator)](https://github.com/ColinPitrat/caprice32): `make run` on the CPC
  * `make run` does not look for it in your PATH: it runs `$(CAP32DIR)/cap32` with
    `$(CAP32DIR)/cap32.cfg` (default `CAP32DIR=$HOME/src/cpc/caprice32`); set
    `CAP32` to run another binary. See [chapter 17 of the tutorial](tutorial/TUT170-CPC.md).

Alternatively, you can just launch a WSL2 session with Ubuntu 22.04, and
follow the Linux installation instructions above.
