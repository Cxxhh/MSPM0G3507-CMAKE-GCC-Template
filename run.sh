#!/bin/sh
set -eu
cd "$(dirname "$0")"
cmake -S . -B build/seekfree -G Ninja -DCMAKE_BUILD_TYPE=Debug
cmake --build build/seekfree
