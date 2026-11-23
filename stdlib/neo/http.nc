/* Pure-NeoC HTTP/1.1 client, server, and parser (include <neo::http>) */

include <neo::net>

enum HttpError : Error {
    InvalidUrl,
    InvalidResponse,
    InvalidRequest,
    NetFailed,
}

struct HttpUrl {
    str scheme
    str host
    u16 port
    str path
}

struct HttpResponse {
    i32 status
    str reason
    map<str, str> headers
    str body
}

struct HttpRequest {
    str method
    str path
    str version
    map<str, str> headers
    str body
}

/// Frees response headers and body and resets `status` to 0.
void HttpResponse.free() {
    self.headers.free()
    self.body.free()
    self.status = 0
}

/// Frees request headers and body and clears `method`.
void HttpRequest.free() {
    self.headers.free()
    self.body.free()
    self.method = ""
}

static bool http_eq_ci(const str a, const str b) {
    if (a.len != b.len) return false
    for (usize i = 0; i < a.len; ++i) {
        if (tolower((i32)a[i]) != tolower((i32)b[i])) return false
    }
    return true
}

static str http_trim(const str s) {
    usize lo = 0
    usize hi = s.len
    while (lo < hi && (s[lo] == ' ' || s[lo] == '\t' || s[lo] == '\r')) {
        lo += 1
    }
    while (hi > lo &&
           (s[hi - 1] == ' ' || s[hi - 1] == '\t' || s[hi - 1] == '\r')) {
        hi -= 1
    }
    return s[lo..<hi]
}

static usize http_find_sub(const str hay, const str needle, usize start) {
    if (needle.len == 0) return start
    if (hay.len < needle.len || start > hay.len - needle.len) return hay.len
    for (usize i = start; i <= hay.len - needle.len; ++i) {
        if (memcmp(hay.ptr + i, needle.ptr, needle.len) == 0) return i
    }
    return hay.len
}

static i32 http_parse_int(const str s) {
    i32 v = 0
    for (usize i = 0; i < s.len; ++i) {
        if (s[i] < '0' || s[i] > '9') break
        v = v * 10 + (i32)(s[i] - '0')
    }
    return v
}

static usize http_parse_hex(const str s) {
    usize v = 0
    for (usize i = 0; i < s.len; ++i) {
        const u8 c = s[i]
        if (c >= '0' && c <= '9') v = v * 16 + (usize)(c - '0')
        else if (c >= 'a' && c <= 'f') v = v * 16 + (usize)(c - 'a' + 10)
        else if (c >= 'A' && c <= 'F') v = v * 16 + (usize)(c - 'A' + 10)
        else break
    }
    return v
}

static str http_decode_chunked(const str raw) {
    str out = ""
    usize pos = 0
    while (pos < raw.len) {
        const usize nl = http_find_sub(raw, "\r\n", pos)
        if (nl >= raw.len) break
        const usize sz = http_parse_hex(http_trim(raw[pos..<nl]))
        pos = nl + 2
        if (sz == 0) break
        if (pos + sz > raw.len) break
        for (usize i = 0; i < sz; ++i) out.push_char(raw[pos + i])
        pos += sz
        if (pos + 2 <= raw.len && raw[pos] == '\r' && raw[pos + 1] == '\n') {
            pos += 2
        }
    }
    return out
}

/// Parses `scheme://host[:port][/path]` (defaults port to 443 for https, 80).
/// Fails with `HttpError.InvalidUrl` on malformed input or port.
HttpUrl! http_parse_url(const str raw) {
    const usize sc_end = http_find_sub(raw, "://", 0)
    if (sc_end >= raw.len || sc_end == 0) fail HttpError.InvalidUrl
    const str scheme = raw[0..<sc_end]
    const usize auth_start = sc_end + 3
    usize path_start = http_find_sub(raw, "/", auth_start)
    str auth = raw[auth_start..<path_start]
    str path = (path_start < raw.len) ? raw[path_start..<raw.len] : "/"
    if (auth.len == 0) fail HttpError.InvalidUrl
    u16 port = http_eq_ci(scheme, "https") ? 443 : 80
    usize colon = auth.len
    for (usize i = 0; i < auth.len; ++i) {
        if (auth[i] == ':') { colon = i; break }
    }
    str host = auth[0..<colon]
    if (colon < auth.len) {
        const i32 pv = http_parse_int(auth[(colon + 1)..<auth.len])
        if (pv <= 0 || pv > 65535) fail HttpError.InvalidUrl
        port = (u16)pv
    }
    return HttpUrl{ .scheme = scheme, .host = host, .port = port, .path = path }
}

static void http_parse_headers(const str block, usize start,
                               map<str, str> *hdrs, bool *is_chunked) {
    usize pos = start
    *is_chunked = false
    while (pos < block.len) {
        const usize nl = http_find_sub(block, "\r\n", pos)
        const str line = block[pos..<nl]
        pos = (nl < block.len) ? nl + 2 : block.len
        if (line.len == 0) continue
        usize col = line.len
        for (usize i = 0; i < line.len; ++i) {
            if (line[i] == ':') { col = i; break }
        }
        if (col >= line.len) continue
        const str k = http_trim(line[0..<col])
        const str v = http_trim(line[(col + 1)..<line.len])
        if (http_eq_ci(k, "transfer-encoding") &&
            http_eq_ci(v, "chunked")) {
            *is_chunked = true
        }
        (*hdrs)[k] = v
    }
}

/// Parses an HTTP/1.1 response (supports chunked transfer); call `free()`.
/// Fails with `HttpError.InvalidResponse` on malformed status/headers.
HttpResponse! http_parse_response(const str raw) {
    const usize hdr_end = http_find_sub(raw, "\r\n\r\n", 0)
    if (hdr_end >= raw.len) fail HttpError.InvalidResponse
    const usize line_end = http_find_sub(raw, "\r\n", 0)
    const str status_line = raw[0..<line_end]
    const usize sp1 = http_find_sub(status_line, " ", 0)
    if (sp1 >= status_line.len) fail HttpError.InvalidResponse
    const usize sp2 = http_find_sub(status_line, " ", sp1 + 1)
    const str code_s = status_line[(sp1 + 1)..<sp2]
    const i32 status = http_parse_int(code_s)
    if (status < 100 || status > 599) fail HttpError.InvalidResponse
    str reason = ""
    if (sp2 + 1 < status_line.len) {
        reason = status_line[(sp2 + 1)..<status_line.len]
    }
    HttpResponse res = HttpResponse{ .status = status, .reason = reason }
    bool chunked = false
    if (line_end + 2 < hdr_end) {
        http_parse_headers(raw[0..<hdr_end], line_end + 2,
                           &res.headers, &chunked)
    }
    const str body_raw = raw[(hdr_end + 4)..<raw.len]
    if (chunked) {
        res.body = http_decode_chunked(body_raw)
    } else {
        res.body.push_str(body_raw)
    }
    return res
}

/// Parses an HTTP/1.1 request (supports chunked transfer); call `free()`.
/// Fails with `HttpError.InvalidRequest` on malformed line/headers.
HttpRequest! http_parse_request(const str raw) {
    const usize hdr_end = http_find_sub(raw, "\r\n\r\n", 0)
    if (hdr_end >= raw.len) fail HttpError.InvalidRequest
    const usize line_end = http_find_sub(raw, "\r\n", 0)
    const str req_line = raw[0..<line_end]
    const usize sp1 = http_find_sub(req_line, " ", 0)
    if (sp1 >= req_line.len) fail HttpError.InvalidRequest
    const usize sp2 = http_find_sub(req_line, " ", sp1 + 1)
    if (sp2 >= req_line.len) fail HttpError.InvalidRequest
    HttpRequest rq = HttpRequest{
        .method = req_line[0..<sp1],
        .path = req_line[(sp1 + 1)..<sp2],
        .version = req_line[(sp2 + 1)..<req_line.len],
    }
    bool chunked = false
    if (line_end + 2 < hdr_end) {
        http_parse_headers(raw[0..<hdr_end], line_end + 2,
                           &rq.headers, &chunked)
    }
    const str body_raw = raw[(hdr_end + 4)..<raw.len]
    if (chunked) {
        rq.body = http_decode_chunked(body_raw)
    } else {
        rq.body.push_str(body_raw)
    }
    return rq
}

/// Builds a raw HTTP/1.1 request string with `Connection: close`.
str http_build_request(const str method, const str host, const str path,
                       const str body = "", const str content_type = "") {
    str out = "${method} ${path} HTTP/1.1\r\nHost: ${host}\r\n"
    out.push_str("Connection: close\r\n")
    if (content_type.len > 0) {
        out.push_str("Content-Type: ${content_type}\r\n")
    }
    if (body.len > 0) {
        out.push_str("Content-Length: ${body.len}\r\n")
    }
    out.push_str("\r\n")
    out.push_str(body)
    return out
}

/// Builds a raw HTTP/1.1 response string with `Content-Length`.
str http_build_response(i32 status, const str reason,
                        const str content_type, const str body) {
    str out = "HTTP/1.1 ${status} ${reason}\r\n"
    if (content_type.len > 0) {
        out.push_str("Content-Type: ${content_type}\r\n")
    }
    out.push_str("Content-Length: ${body.len}\r\n")
    out.push_str("Connection: close\r\n\r\n")
    out.push_str(body)
    return out
}

/// Sends a plaintext HTTP/1.1 request to `url` and parses the response.
/// Note: TLS/HTTPS is not built in. Call `free()` on the returned response.
HttpResponse! http_request(const str method, const str url,
                           const str body = "",
                           const str content_type = "") {
    const HttpUrl u = http_parse_url(url)?
    TcpStream conn = tcp_connect(u.host, u.port) catch fail HttpError.NetFailed
    defer conn.close()
    str req = http_build_request(method, u.host, u.path, body, content_type)
    conn.write_all(req) catch fail HttpError.NetFailed
    str raw = conn.read_all() catch fail HttpError.NetFailed
    return http_parse_response(raw)?
}

/// Performs an HTTP/1.1 GET request to `url`; call `free()` on the result.
HttpResponse! http_get(const str url) {
    return http_request("GET", url)?
}

/// Performs an HTTP/1.1 POST request with `body` and `content_type`.
HttpResponse! http_post(const str url, const str body,
                        const str content_type = "text/plain") {
    return http_request("POST", url, body, content_type)?
}

/// Reads until `\r\n\r\n` from `conn` and parses an HTTP/1.1 request.
HttpRequest! http_read_request(TcpStream *conn) {
    str raw = ""
    u8[4096] buf
    for (;;) {
        const usize n = conn->read(buf[0..<4096]) catch fail HttpError.NetFailed
        if (n == 0) break
        for (usize i = 0; i < n; ++i) raw.push_char(buf[i])
        if (http_find_sub(raw, "\r\n\r\n", 0) < raw.len) break
    }
    return http_parse_request(raw)?
}

/// Serializes and writes an HTTP/1.1 response to `conn`.
void! http_write_response(TcpStream *conn, i32 status, const str reason,
                          const str content_type, const str body) {
    str res = http_build_response(status, reason, content_type, body)
    conn->write_all(res) catch fail HttpError.NetFailed
}

test "http url parser builder and chunked" {
    const HttpUrl u1 = http_parse_url("http://example.com:8080/hi?x=1") catch {
        assert(false); return
    }
    assert(u1.scheme == "http" && u1.host == "example.com")
    assert(u1.port == 8080 && u1.path == "/hi?x=1")

    const HttpUrl u2 = http_parse_url("https://neoc.dev") catch {
        assert(false); return
    }
    assert(u2.port == 443 && u2.path == "/")

    str req_s = http_build_request("POST", "neoc.dev", "/api", "abc",
                                   "text/plain")
    HttpRequest rq = http_parse_request(req_s) catch {
        assert(false); return
    }
    defer rq.free()
    assert(rq.method == "POST" && rq.path == "/api" && rq.body == "abc")

    str res_s = http_build_response(200, "OK", "text/plain", "hello")
    HttpResponse rs = http_parse_response(res_s) catch {
        assert(false); return
    }
    defer rs.free()
    assert(rs.status == 200 && rs.reason == "OK" && rs.body == "hello")

    const str chunked = (
        "HTTP/1.1 200 OK\r\n"
        "Transfer-Encoding: chunked\r\n\r\n"
        "5\r\nhello\r\n6\r\n world\r\n0\r\n\r\n"
    )
    HttpResponse cr = http_parse_response(chunked) catch {
        assert(false); return
    }
    defer cr.free()
    assert(cr.status == 200 && cr.body == "hello world")
}
