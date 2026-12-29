#!/bin/bash
# Run all of the port's tests and this edition's regression suite using only Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"
source Tools/core.sh
dir="$build/test"
mkdir -p "$dir" "$build/Fixtures"
# Mirror the relative fixture layout so #filePath works even when the
# checkout path contains spaces, an ampersand or other punctuation.
cp -R CSVCore/Tests/Fixtures/. "$build/Fixtures/"
for lang in en ja zh-Hans; do
  mkdir -p "$dir/$lang.lproj"
  cp "$core/Resources/$lang.lproj/Localizable.strings" "$dir/$lang.lproj/"
done
run="$dir/Runner.swift"
echo 'import Foundation
@main struct Runner {
 static func main() throws {' > "$run"
sources=()
shopt -s nullglob
for test in CSVCore/Tests/CSVCoreTests/*.swift Tests/*Tests.swift; do
   name=$(basename "$test")
   sed 's/^import XCTest$/import Foundation/' "$test" > "$dir/$name"
   sources+=("$dir/$name")
   awk '/^final class /{className=$3; sub(/:$/,"",className)}
        /^    func test[A-Za-z0-9_]+\(\)/{fn=$2;sub(/\(\)/,"",fn); print "runTest(\""className"."fn"\", "className"()."fn")"}' "$test" >> "$run"
done
echo 'print("\(casesRun) tests · \(failures) assertion failures")
 if failures > 0 || casesRun < 94 { exit(1) }
 }
}' >> "$run"
"${swift[@]}" -O -I "$build" Tools/Assertions.swift App/GridModel.swift App/CSVFileSafety.swift App/L10n.swift "${sources[@]}" "$run" "$build/CSVCore.o" -o "$dir/check"
"$dir/check"
