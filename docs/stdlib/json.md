# `neo::json`

```nc
include <neo::json>
```

RFC 8259 recursive-descent JSON parser and compact serializer supporting escapes, `\uXXXX` sequences (including UTF-16 surrogate pairs encoded as UTF-8), nesting-depth limits (`256`), and strict trailing-comma/trailing-token rejection.

## Types & Errors

```nc
enum JsonError : Error {
    UnexpectedEof,
    UnexpectedChar,
    InvalidEscape,
    InvalidNumber,
    MaxDepth,
    OutOfMemory,
}

enum JsonKind : u8 { Null, Bool, Number, String, Array, Object }

struct JsonValue {
    JsonKind kind
    bool b
    f64 n
    str s
    str *keys
    JsonValue **items
    usize len
    usize cap
}
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `JsonValue*! json_null()` | Allocates a JSON `null` node. Call `json_free()`. |
| `JsonValue*! json_bool(bool b)` | Allocates a JSON boolean node. Call `json_free()`. |
| `JsonValue*! json_num(f64 n)` | Allocates a JSON number node. Call `json_free()`. |
| `JsonValue*! json_str(const str s)` | Allocates a JSON string node owning a copy of `s`. Call `json_free()`. |
| `JsonValue*! json_arr()` | Allocates an empty JSON array node. Call `json_free()`. |
| `JsonValue*! json_obj()` | Allocates an empty JSON object node. Call `json_free()`. |
| `void JsonValue.free()` | Recursively frees child nodes and owned buffers (does not free `self`). |
| `void json_free(JsonValue *v)` | Recursively frees a heap-allocated `JsonValue` tree (safe on `nil`). |
| `void! JsonValue.push(JsonValue *item)` | Appends `item` to an array node, taking ownership. |
| `void! JsonValue.set(const str key, JsonValue *val)` | Sets `key` to `val` on an object node (clones `key`, frees any overwritten value). |
| `JsonValue* JsonValue.get(const str key)` | Looks up `key` on an object node; returns `nil` if missing or not an object. |
| `JsonValue* JsonValue.at(usize idx)` | Returns array element `idx`, or `nil` if out of bounds or not an array. |
| `str JsonValue.as_str()` | Returns a borrowed view of the string value, or `""` if not `.String`. |
| `f64 JsonValue.as_num()` | Returns the numeric value, or `0.0` if not `.Number`. |
| `bool JsonValue.as_bool()` | Returns the boolean value, or `false` if not `.Bool`. |
| `JsonValue*! json_parse(const str input)` | Parses RFC 8259 JSON text into a tree. Call `json_free()` on the root. |
| `str JsonValue.stringify()` | Serializes the tree to compact RFC 8259 JSON text. |

## Example

```nc
include <neo::json>

i32 main(void) {
    JsonValue *root = json_parse("{\"name\":\"NeoC\",\"ver\":1}") catch return 1
    defer json_free(root)
    println("${root->get("name")->as_str()}")
    return 0
}
```
