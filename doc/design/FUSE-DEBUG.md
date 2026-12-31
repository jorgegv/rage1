# Debugging with Fuse

`make debug` starts the last build in FUSE, with the debug window active and
the debugger commands of a script. It is for ZX builds only: FUSE is not a CPC
emulator.

The script is a file called `debug_script.cfg`:

- In a game (`make debug` in its directory), the one in the game's directory,
  beside its `Makefile`. A game without one uses RAGE1's. `make new-game` does
  not create it.
- In RAGE1 (`make debug` in its directory), the one of RAGE1. It must be good for
  any ZX game, so it has only a breakpoint at the start of the program, and
  others commented out.

Comments can be introduced starting with a # and up to end of line. Blank
lines can also be inserted and will be ignored.

You can also use symbolic addresses (public symbols extracted from main.map file)
if you quote them between curly braces; they will be translated to the
corresponding addresses before passing them to the debugger (`tools/r1sym.pl`).
If a symbol is not in `main.map`, `make debug` stops with an error that names it
and its line, and FUSE does not start: for example,
`_memory_call_banked_function` is only in the 128K games. Like this:

Example `debug_script.cfg`:

```
# an address
br $8184

# symbolic program start
br {_main}
br {_init_program}
```

The expressions in brackets may be just simple symbols, or may have the
syntax `{symbol+offset}` or `{symbol-offset}`. `offset` can be specified as
a decimal number, or in hex by prefixing it with `0x` or `$`. Examples:

```
br {_main+12}		# set breakpoint at _main+12 bytes
br {_main+0x0c}		# same
br {_main-$2f}		# set breakpoint at _main-0x2f bytes

```

This feature allows you to set break points in the middle of functions. 
Just open the `.c.lis` file which will be generated during compilation, and
there you will find the generated ASM annotated with your C source and the
byte offsets at the left.  You can use those offsets to calculate the offset
you want from the beginning of the function you want to set the breakpoint
into.
