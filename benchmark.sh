#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source Tools/core.sh
"${swift[@]}" -I "$build" -O -whole-module-optimization App/GridModel.swift Tools/Benchmark.swift "$build/CSVCore.o" -o "$build/benchmark"
"$build/benchmark" "${1:-100000}"
