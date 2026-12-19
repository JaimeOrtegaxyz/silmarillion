#!/bin/zsh
set -eu
cd "${0:A:h}/.."
mkdir -p build
clang -O1 -g -Wall -Wextra -Werror -fsanitize=address,undefined -fno-sanitize-recover=all -ISources Tests/engine.c Sources/Engine.c -o build/dsp-stress
build/dsp-stress
