#!/bin/sh
# Builds the simulated driver: build.sh <file.so>
exec c++ -std=c++17 -O2 -shared -fPIC -Wall -Wno-unused-parameter -o "$1" "$(dirname "$0")/driver.cpp" -lpthread
