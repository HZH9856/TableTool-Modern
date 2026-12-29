<img src="Docs/AppIcon.png" width="100" height="100" align="right" alt="Table Tool icon">

# Table Tool Modern

[简体中文](README.md) · [Sample table](Examples/coffee.csv) · [MIT license](LICENSE)

Table Tool Modern is a native CSV and TSV editor for Apple silicon Macs. It uses Swift 6 and AppKit. Edit a value, filter thousands of rows, or convert a file while keeping identifiers like `0001` and prices like `68.00` as written.

This independent edition builds on [Table Tool](https://github.com/jakob/TableTool) and [Tabletool Swift](https://github.com/aoyamashou/Tabletool-Swift). Its separate bundle identifier lets it coexist with the original app.

## Build and run

Use an Apple silicon Mac with Xcode Command Line Tools, a Swift 6 compiler, and a macOS SDK with macOS 15 APIs or newer. The deployment target is macOS 14. Version 2.0.0 was tested on macOS 27.3.1 with SDK 27.3 and Swift 6.4.4. Earlier macOS versions remain unverified.

```sh
git clone https://github.com/HZH9856/TableTool-Modern.git
cd TableTool-Modern
./build.sh
open ".build/Table Tool Modern.app"
```

The script builds and verifies `.build/Table Tool Modern.app`. Once you have the source and the command line tools, the build runs offline. You can drag the app into Applications. Local builds use ad hoc signing and have no Apple Developer ID signature or notarization.

### Try the sample

Open [Examples/coffee.csv](Examples/coffee.csv) with ⌘O. Its five fictional inventory records include leading zeros, commas, escaped quotes, an empty field and a line break inside a cell. Press ⌘F and search for `上海` to see two matching records.

**Save writes the entire table.** To keep only those two matches in a new file, press ⇧⌘E and select “Export only matching rows.” The copy includes the header when the first row is set as a header.

## Shortcuts

| Task | Shortcut or gesture |
| --- | --- |
| Open a document or new tab | ⌘O or ⌘T, or drop a file into the grid |
| Edit a cell | Double-click or press Return, then Tab to advance |
| Edit multiline text | ⌘Return |
| Select and reorder rows or columns | Click a row number or column heading, then drag |
| Filter, next match, clear | ⌘F, ⌘G, Esc |
| Toggle the format inspector | ⌥⌘I |
| Save, Save As, export a copy | ⌘S, ⇧⌘S, ⇧⌘E |
| Set language, appearance, text size or autosave | ⌘, |

## File handling

- The app detects comma, semicolon, tab and pipe delimiters. It offers 19 encoding choices including UTF-8, GBK, GB18030 and UTF-16. Check the inspector before editing if the encoding or header looks wrong.
- Press ⌘S to save by default. Changes to in-place autosave and language take effect after relaunch. Save edits before reinterpreting the input format.
- Saving preserves original quoting, byte order marks, line endings and short rows where possible. After edits, mixed record endings use the first detected style. Reordered columns may require padding short records.
- The Excel preset writes comma-separated UTF-8 with a BOM and CRLF line endings. The app does not evaluate formulas or open `.xlsx` workbooks.
- The sandbox allows access to user-selected files. Data stays on the Mac. The app requests no network entitlements.

## Development

```sh
./test.sh
./benchmark.sh 100000
```

The command-line runner executes 94 tests. The benchmark creates 100,000 records in memory, checks the matching rows and compares the serialized output byte for byte. Run the tests before submitting changes and use fictional records for bug reports.

- [App](App) contains the AppKit windows, document lifecycle, grid, filter and export sheet.
- [CSVCore](CSVCore) handles parsing, encoding, detection and serialization. See the [API contract](CSVCore/CONTRACT.md).
- [Tests](Tests) and [CSVCore/Tests](CSVCore/Tests) hold regression tests and fixtures.

## Credits and license

Released under the [MIT license](LICENSE). [Table Tool v1.2.1](https://github.com/jakob/TableTool/tree/6b32fc1f6f0b16c685e45cda0ee3c1d463d236fd) contributed the artwork, document workflow, sandbox configuration and some test fixtures. [Tabletool Swift](https://github.com/aoyamashou/Tabletool-Swift/tree/5e85946f66049017ea840bb25c4fdd4c50c4361e) contributed the Swift port, CSVCore, tests and translations. See [NOTICE](Resources/NOTICE.txt) for attribution.
