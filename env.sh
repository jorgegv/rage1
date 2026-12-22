#!/bin/bash

# z88dk: $Z88DK if set, else the z88dk directory next to this RAGE1 checkout
# (#478: not next to the current directory, so this works from anywhere)
_rage1_z88dk="${Z88DK:-$( cd "$( dirname "${BASH_SOURCE[0]}" )/.." && pwd )/z88dk}"
if [ -f "$_rage1_z88dk/set_environment.sh" ]; then
    # set_environment.sh takes the z88dk directory from the current one
    cd "$_rage1_z88dk" && . ./set_environment.sh && cd - >/dev/null
else
    echo "env.sh: no z88dk at $_rage1_z88dk; set Z88DK to the z88dk directory" >&2
fi
unset _rage1_z88dk

# everyone has their own addictions :-)
export EDITOR=joe
