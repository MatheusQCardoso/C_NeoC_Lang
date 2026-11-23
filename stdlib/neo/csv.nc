/* Pure-NeoC RFC 4180 CSV parser and formatter (include <neo::csv>) */

enum CsvError : Error {
    UnterminatedQuote,
    OutOfMemory,
}

struct CsvRow {
    str *fields
    usize len
    usize cap
}

struct CsvTable {
    CsvRow *rows
    usize len
    usize cap
}

static str csv_clone_str(const str src) {
    str out = ""
    for (usize i = 0; i < src.len; ++i) out.push_char(src[i])
    return out
}

/// Creates an empty CSV row; release with `free()`.
CsvRow csv_row_new() {
    return CsvRow{ .fields = nil, .len = 0, .cap = 0 }
}

/// Appends a cloned copy of `field` to the row, growing capacity on demand.
void! CsvRow.push(const str field) {
    if (self.len == self.cap) {
        const usize ncap = (self.cap > 0) ? self.cap * 2 : 8
        str *nf = calloc<str>(ncap)?
        if (self.len > 0 && self.fields != nil) {
            memcpy(nf, self.fields, self.len * sizeof(str))
        }
        if (self.fields != nil) free(self.fields)
        self.fields = nf
        self.cap = ncap
    }
    self.fields[self.len] = csv_clone_str(field)
    self.len += 1
}

/// Returns a borrowed view of field `idx`, or `""` if out of bounds.
str CsvRow.get(usize idx) {
    if (idx >= self.len) return ""
    return self.fields[idx][0..<self.fields[idx].len]
}

/// Frees all owned field strings and the row's backing array.
void CsvRow.free() {
    for (usize i = 0; i < self.len; ++i) {
        self.fields[i].free()
    }
    if (self.fields != nil) free(self.fields)
    self.fields = nil
    self.len = 0
    self.cap = 0
}

/// Creates an empty CSV table; release with `free()`.
CsvTable csv_table_new() {
    return CsvTable{ .rows = nil, .len = 0, .cap = 0 }
}

/// Appends `row` to the table, taking ownership of its fields.
void! CsvTable.push(CsvRow row) {
    if (self.len == self.cap) {
        const usize ncap = (self.cap > 0) ? self.cap * 2 : 8
        CsvRow *nr = malloc<CsvRow>(ncap)?
        if (self.len > 0 && self.rows != nil) {
            memcpy(nr, self.rows, self.len * sizeof(CsvRow))
        }
        if (self.rows != nil) free(self.rows)
        self.rows = nr
        self.cap = ncap
    }
    self.rows[self.len] = row
    self.len += 1
}

/// Returns a pointer to row `idx`, or `nil` if out of bounds.
CsvRow* CsvTable.get(usize idx) {
    if (idx >= self.len) return nil
    return &self.rows[idx]
}

/// Frees every row in the table and the table's backing array.
void CsvTable.free() {
    for (usize i = 0; i < self.len; ++i) {
        self.rows[i].free()
    }
    if (self.rows != nil) free(self.rows)
    self.rows = nil
    self.len = 0
    self.cap = 0
}

static bool csv_parse_field(
    const str text,
    usize *pos,
    u8 delim,
    bool stop_nl,
    str *out,
    bool *hit_nl
) {
    out->clear()
    *hit_nl = false
    usize i = *pos
    if (i < text.len && text[i] == '"') {
        i += 1
        bool closed = false
        while (i < text.len) {
            const u8 c = text[i]
            if (c == '"') {
                if (i + 1 < text.len && text[i + 1] == '"') {
                    out->push_char('"')
                    i += 2
                } else {
                    i += 1
                    closed = true
                    break
                }
            } else {
                out->push_char(c)
                i += 1
            }
        }
        if (!closed) {
            *pos = i
            return false
        }
        while (i < text.len && text[i] != delim) {
            if (stop_nl && (text[i] == '\n' || text[i] == '\r')) break
            i += 1
        }
    } else {
        while (i < text.len && text[i] != delim) {
            if (stop_nl && (text[i] == '\n' || text[i] == '\r')) break
            out->push_char(text[i])
            i += 1
        }
    }
    if (i < text.len && text[i] == delim) {
        i += 1
    } else if (stop_nl && i < text.len &&
               (text[i] == '\r' || text[i] == '\n')) {
        if (text[i] == '\r' && i + 1 < text.len && text[i + 1] == '\n') {
            i += 2
        } else {
            i += 1
        }
        *hit_nl = true
    }
    *pos = i
    return true
}

/// Parses a single RFC 4180 CSV row using `delim`; release with `free()`.
/// Fails with `UnterminatedQuote` or `OutOfMemory`.
CsvRow! csv_parse_row(const str line, u8 delim = ',') {
    CsvRow row = csv_row_new()
    if (line.len == 0) return row
    usize pos = 0
    while (true) {
        str field = ""
        bool hit_nl = false
        if (!csv_parse_field(line, &pos, delim, false, &field, &hit_nl)) {
            row.free()
            fail CsvError.UnterminatedQuote
        }
        row.push(field) catch {
            row.free()
            fail CsvError.OutOfMemory
        }
        if (pos >= line.len) {
            if (line[line.len - 1] == delim) {
                row.push("") catch {
                    row.free()
                    fail CsvError.OutOfMemory
                }
            }
            break
        }
    }
    return row
}

/// Parses an RFC 4180 CSV document (quoted/multiline); call `free()`.
/// Fails with `UnterminatedQuote` or `OutOfMemory`.
CsvTable! csv_parse(const str text, u8 delim = ',') {
    CsvTable tbl = csv_table_new()
    usize pos = 0
    while (pos < text.len) {
        CsvRow row = csv_row_new()
        while (true) {
            str field = ""
            bool hit_nl = false
            const usize start_pos = pos
            if (!csv_parse_field(text, &pos, delim, true, &field, &hit_nl)) {
                row.free()
                tbl.free()
                fail CsvError.UnterminatedQuote
            }
            row.push(field) catch {
                row.free()
                tbl.free()
                fail CsvError.OutOfMemory
            }
            if (hit_nl) break
            if (pos >= text.len) {
                if (pos > start_pos && text[pos - 1] == delim) {
                    row.push("") catch {
                        row.free()
                        tbl.free()
                        fail CsvError.OutOfMemory
                    }
                }
                break
            }
        }
        tbl.push(row) catch {
            row.free()
            tbl.free()
            fail CsvError.OutOfMemory
        }
    }
    return tbl
}

static bool csv_needs_quote(const str s, u8 delim) {
    for (usize i = 0; i < s.len; ++i) {
        const u8 c = s[i]
        if (c == delim || c == '"' || c == '\n' || c == '\r') return true
    }
    return false
}

/// Formats `fields` as one RFC 4180 CSV row, quoting and escaping as needed.
str csv_format_row(const str[] fields, u8 delim = ',') {
    str out = ""
    for (usize i = 0; i < fields.len; ++i) {
        if (i > 0) out.push_char(delim)
        const str f = fields[i]
        if (csv_needs_quote(f, delim)) {
            out.push_char('"')
            for (usize j = 0; j < f.len; ++j) {
                if (f[j] == '"') out.push_str("\"\"")
                else out.push_char(f[j])
            }
            out.push_char('"')
        } else {
            out.push_str(f)
        }
    }
    return out
}

test "csv parse quoted multiline and format" {
    const str doc = (
        "name,note,age\r\n"
        "\"Alice\",\"hi, \"\"world\"\"\",30\r\n"
        "\"Bob\",\"line1\nline2\",25\n"
    )
    CsvTable t = csv_parse(doc) catch { assert(false) }
    defer t.free()
    assert(t.len == 3)
    assert(t.get(0)->get(0) == "name")
    assert(t.get(1)->get(1) == "hi, \"world\"")
    assert(t.get(1)->get(2) == "30")
    assert(t.get(2)->get(1) == "line1\nline2")

    CsvRow r = csv_parse_row("a,,\"c,d\",") catch { assert(false) }
    defer r.free()
    assert(r.len == 4)
    assert(r.get(1) == "")
    assert(r.get(2) == "c,d")
    assert(r.get(3) == "")

    const str[3] cols = { "x", "y, \"z\"", "w" }
    str line = csv_format_row(cols[0..<3])
    assert(line == "x,\"y, \"\"z\"\"\",w")

    bool bad = false
    CsvTable bad_t = csv_parse("\"unclosed") catch {
        bad = true
        csv_table_new()
    }
    bad_t.free()
    assert(bad)
}
