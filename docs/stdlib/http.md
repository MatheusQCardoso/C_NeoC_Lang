# `neo::http`

```nc
include <neo::http>
```

Plaintext HTTP/1.1 URL/request/response parser (including chunked transfer decoding), message builders, client helpers, and server helpers built on `neo::net`. TLS/HTTPS is not built in.

## Types & Errors

```nc
enum HttpError : Error {
    InvalidUrl,
    InvalidResponse,
    InvalidRequest,
    NetFailed,
}

struct HttpUrl { str scheme; str host; u16 port; str path }
struct HttpResponse { i32 status; str reason; map<str, str> headers; str body }
struct HttpRequest { str method; str path; str version; map<str, str> headers; str body }
```

## Functions & Methods

| Signature | Description |
| --- | --- |
| `void HttpResponse.free()` | Frees response headers and body, resetting `status` to `0`. |
| `void HttpRequest.free()` | Frees request headers and body, clearing `method`. |
| `HttpUrl! http_parse_url(const str raw)` | Parses `scheme://host[:port][/path]` (defaults port to `443` for `https`, `80` otherwise). Fails with `InvalidUrl`. |
| `HttpResponse! http_parse_response(const str raw)` | Parses a raw HTTP/1.1 response (decodes chunked bodies). Fails with `InvalidResponse`. Call `free()`. |
| `HttpRequest! http_parse_request(const str raw)` | Parses a raw HTTP/1.1 request (decodes chunked bodies). Fails with `InvalidRequest`. Call `free()`. |
| `str http_build_request(const str method, const str host, const str path, const str body = "", const str content_type = "")` | Formats a raw HTTP/1.1 request string with `Connection: close`. |
| `str http_build_response(i32 status, const str reason, const str content_type, const str body)` | Formats a raw HTTP/1.1 response string with `Content-Length`. |
| `HttpResponse! http_request(const str method, const str url, const str body = "", const str content_type = "")` | Connects via TCP, sends an HTTP/1.1 request, and parses the response. Call `free()`. |
| `HttpResponse! http_get(const str url)` | Sends an HTTP/1.1 `GET` request. Call `free()`. |
| `HttpResponse! http_post(const str url, const str body, const str content_type = "text/plain")` | Sends an HTTP/1.1 `POST` request. Call `free()`. |
| `HttpRequest! http_read_request(TcpStream *conn)` | Reads until `\r\n\r\n` from `conn` and parses the request. Call `free()`. |
| `void! http_write_response(TcpStream *conn, i32 status, const str reason, const str content_type, const str body)` | Builds and writes an HTTP/1.1 response to `conn`. |

## Example

```nc
include <neo::http>

i32 main(void) {
    HttpResponse res = http_get("http://example.com/") catch return 1
    defer res.free()
    println("HTTP ${res.status} (${res.body.len} bytes)")
    return 0
}
```
