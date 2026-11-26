# `neo::csv`

```nc
include <neo::csv>
```

RFC 4180 CSV parser and formatter supporting custom delimiters, quoted fields, escaped `""` quotes, `\r\n`/`\n` line endings, and multiline quoted fields.

## Types & Errors

```nc
enum CsvError : Error {
    UnterminatedQuote,
    OutOfMemory,
}

struct CsvRow { str *fields; usize len; usize cap }
struct CsvTable { CsvRow *rows; usize len; usize cap }
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `CsvRow csv_row_new()` | Creates an empty CSV row. Release with `free()`. |
| `void! CsvRow.push(const str field)` | Appends a cloned copy of `field`, growing capacity on demand. |
| `str CsvRow.get(usize idx)` | Returns a borrowed view of field `idx`, or `""` if out of bounds. |
| `void CsvRow.free()` | Frees all owned field strings and the backing array. |
| `CsvTable csv_table_new()` | Creates an empty CSV table. Release with `free()`. |
| `void! CsvTable.push(CsvRow row)` | Appends `row`, taking ownership of its fields. |
| `CsvRow* CsvTable.get(usize idx)` | Returns a pointer to row `idx`, or `nil` if out of bounds. |
| `void CsvTable.free()` | Frees every row and the table's backing array. |
| `CsvRow! csv_parse_row(const str line, u8 delim = ',')` | Parses a single RFC 4180 CSV row. Fails with `UnterminatedQuote` or `OutOfMemory`. Call `free()`. |
| `CsvTable! csv_parse(const str text, u8 delim = ',')` | Parses a full RFC 4180 CSV document (including quoted multiline fields). Fails with `UnterminatedQuote` or `OutOfMemory`. Call `free()`. |
| `str csv_format_row(const str[] fields, u8 delim = ',')` | Formats `fields` as one CSV row, quoting and escaping `"` as `""` when needed. |

## Example

```nc
include <neo::csv>

i32 main(void) {
    CsvTable t = csv_parse("name,note\r\n\"Alice\",\"hi, \"\"NeoC\"\"\"\n") catch return 1
    defer t.free()
    println("${t.get(1)->get(0)}: ${t.get(1)->get(1)}")
    return 0
}
```
