#!/bin/sh
# Builds the simulated driver: build.sh <file.so>
[ "$(uname)" != Darwin ] || set -- "$1" -framework CoreFoundation
file=$1; shift
exec c++ -std=c++17 -O2 -shared -fPIC -Wall -Wno-unused-parameter -o "$file" "$(dirname "$0")/driver.cpp" -lpthread "$@"
