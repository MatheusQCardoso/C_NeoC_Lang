/* Pure-NeoC portable TCP & UDP networking (include <neo::net>) */

#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif

#ifdef _WIN32
#include <winsock2.h>
#include <ws2tcpip.h>
#else
#include <arpa/inet.h>
#include <netdb.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/types.h>
#include <unistd.h>
#endif

enum NetError : Error {
    SocketFailed,
    ResolveFailed,
    ConnectFailed,
    BindFailed,
    ListenFailed,
    AcceptFailed,
    IoFailed,
    Closed,
}

static void net_init_once() {
#ifdef _WIN32
    static bool inited = false
    if (!inited) {
        WSADATA wsa
        WSAStartup(0x0202, &wsa)
        inited = true
    }
#endif
}

static void net_close_fd(i32 fd) {
    if (fd < 0) return
#ifdef _WIN32
    closesocket((SOCKET)fd)
#else
    close(fd)
#endif
}

struct TcpStream {
    i32 fd
}

struct TcpListener {
    i32 fd
    u16 port
}

struct UdpSocket {
    i32 fd
    u16 port
}

static i32! net_resolve_connect(const char *host, const char *port_s) {
    struct addrinfo hints
    memset(&hints, 0, sizeof(hints))
    hints.ai_family = AF_UNSPEC
    hints.ai_socktype = SOCK_STREAM
    struct addrinfo *res = nil
    if (getaddrinfo(host, port_s, &hints, &res) != 0 || res == nil) {
        fail NetError.ResolveFailed
    }
    i32 fd = -1
    for (struct addrinfo *p = res; p != nil; p = p->ai_next) {
        i32 s = (i32)socket(p->ai_family, p->ai_socktype, p->ai_protocol)
        if (s < 0) continue
        if (connect(s, p->ai_addr, (socklen_t)p->ai_addrlen) == 0) {
            fd = s
            break
        }
        net_close_fd(s)
    }
    freeaddrinfo(res)
    if (fd < 0) fail NetError.ConnectFailed
    return fd
}

/// Opens a TCP connection to `host:port`; release with `close()`.
TcpStream! tcp_connect(const str host, u16 port) {
    net_init_once()
    u8[256] hbuf
    const char *ch = to_cstr(hbuf, host) catch fail NetError.ResolveFailed
    char pbuf[16]
    snprintf(pbuf, 16, "%u", (u32)port)
    const i32 fd = net_resolve_connect(ch, pbuf)?
    return TcpStream{ .fd = fd }
}

/// Sends all bytes of `data` over the stream; fails with `Closed`/`IoFailed`.
void! TcpStream.write_all(const str data) {
    guard (self.fd >= 0) else { fail NetError.Closed }
    usize off = 0
    while (off < data.len) {
        const isize n = (isize)send(self.fd,
                                    (const char *)(data.ptr + off),
                                    data.len - off, 0)
        if (n <= 0) fail NetError.IoFailed
        off += (usize)n
    }
}

/// Reads up to `buf.len` bytes into `buf`; returns 0 on graceful EOF.
usize! TcpStream.read(u8[] buf) {
    guard (self.fd >= 0) else { fail NetError.Closed }
    if (buf.len == 0) return 0
    const isize n = (isize)recv(self.fd, (char *)buf.ptr, buf.len, 0)
    if (n < 0) fail NetError.IoFailed
    return (usize)n
}

/// Reads bytes until peer closes the connection and returns them as a `str`.
str! TcpStream.read_all() {
    guard (self.fd >= 0) else { fail NetError.Closed }
    str out = ""
    u8[4096] chunk
    for (;;) {
        const isize n = (isize)recv(self.fd, (char *)chunk, 4096, 0)
        if (n < 0) fail NetError.IoFailed
        if (n == 0) break
        for (isize i = 0; i < n; ++i) out.push_char(chunk[i])
    }
    return out
}

/// Sets both receive and send socket timeouts to `ms` milliseconds.
void! TcpStream.set_timeout_ms(u32 ms) {
    guard (self.fd >= 0) else { fail NetError.Closed }
#ifdef _WIN32
    DWORD tv = (DWORD)ms
    if (setsockopt(self.fd, SOL_SOCKET, SO_RCVTIMEO,
                   (const char *)&tv, (socklen_t)sizeof(tv)) != 0) {
        fail NetError.IoFailed
    }
    if (setsockopt(self.fd, SOL_SOCKET, SO_SNDTIMEO,
                   (const char *)&tv, (socklen_t)sizeof(tv)) != 0) {
        fail NetError.IoFailed
    }
#else
    struct timeval tv
    tv.tv_sec = (time_t)(ms / 1000)
    tv.tv_usec = (i32)((ms % 1000) * 1000)
    if (setsockopt(self.fd, SOL_SOCKET, SO_RCVTIMEO,
                   &tv, (socklen_t)sizeof(tv)) != 0) {
        fail NetError.IoFailed
    }
    if (setsockopt(self.fd, SOL_SOCKET, SO_SNDTIMEO,
                   &tv, (socklen_t)sizeof(tv)) != 0) {
        fail NetError.IoFailed
    }
#endif
}

/// Closes the TCP stream socket and sets `fd` to `-1`.
void TcpStream.close() {
    net_close_fd(self.fd)
    self.fd = -1
}

static bool net_make_ipv4(const str host, u16 port, struct sockaddr_in *sa) {
    memset(sa, 0, sizeof(struct sockaddr_in))
    sa->sin_family = AF_INET
    sa->sin_port = htons(port)
    if (host.len == 0 || host == "0.0.0.0") {
        sa->sin_addr.s_addr = htonl(INADDR_ANY)
        return true
    }
    u8[64] hbuf
    const char *ch = to_cstr(hbuf, host) catch return false
    return inet_pton(AF_INET, ch, &sa->sin_addr) == 1
}

/// Binds and listens on IPv4 `host:port` (port 0 picks ephemeral port).
TcpListener! tcp_listen(const str host, u16 port) {
    net_init_once()
    struct sockaddr_in sa
    if (!net_make_ipv4(host, port, &sa)) fail NetError.ResolveFailed
    const i32 fd = (i32)socket(AF_INET, SOCK_STREAM, 0)
    if (fd < 0) fail NetError.SocketFailed
    i32 opt = 1
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR,
               (const char *)&opt, (socklen_t)sizeof(opt))
    if (bind(fd, (struct sockaddr *)&sa, (socklen_t)sizeof(sa)) != 0) {
        net_close_fd(fd)
        fail NetError.BindFailed
    }
    if (listen(fd, 64) != 0) {
        net_close_fd(fd)
        fail NetError.ListenFailed
    }
    struct sockaddr_in bound
    socklen_t blen = (socklen_t)sizeof(bound)
    u16 real_port = port
    if (getsockname(fd, (struct sockaddr *)&bound, &blen) == 0) {
        real_port = ntohs(bound.sin_port)
    }
    return TcpListener{ .fd = fd, .port = real_port }
}

/// Accepts an incoming TCP connection; release the stream with `close()`.
TcpStream! TcpListener.accept() {
    guard (self.fd >= 0) else { fail NetError.Closed }
    const i32 cfd = (i32)accept(self.fd, nil, nil)
    if (cfd < 0) fail NetError.AcceptFailed
    return TcpStream{ .fd = cfd }
}

/// Closes the listening socket and sets `fd` to `-1`.
void TcpListener.close() {
    net_close_fd(self.fd)
    self.fd = -1
}

/// Binds a UDP socket on IPv4 `host:port` (port 0 picks ephemeral port).
UdpSocket! udp_bind(const str host, u16 port) {
    net_init_once()
    struct sockaddr_in sa
    if (!net_make_ipv4(host, port, &sa)) fail NetError.ResolveFailed
    const i32 fd = (i32)socket(AF_INET, SOCK_DGRAM, 0)
    if (fd < 0) fail NetError.SocketFailed
    if (bind(fd, (struct sockaddr *)&sa, (socklen_t)sizeof(sa)) != 0) {
        net_close_fd(fd)
        fail NetError.BindFailed
    }
    struct sockaddr_in bound
    socklen_t blen = (socklen_t)sizeof(bound)
    u16 real_port = port
    if (getsockname(fd, (struct sockaddr *)&bound, &blen) == 0) {
        real_port = ntohs(bound.sin_port)
    }
    return UdpSocket{ .fd = fd, .port = real_port }
}

/// Sends datagram `data` to IPv4 `host:port`; returns bytes sent.
usize! UdpSocket.send_to(const str host, u16 port, const str data) {
    guard (self.fd >= 0) else { fail NetError.Closed }
    struct sockaddr_in dst
    if (!net_make_ipv4(host, port, &dst)) fail NetError.ResolveFailed
    const isize n = (isize)sendto(
        self.fd, (const char *)data.ptr, data.len, 0,
        (struct sockaddr *)&dst, (socklen_t)sizeof(dst))
    if (n < 0) fail NetError.IoFailed
    return (usize)n
}

/// Receives a datagram into `buf`; returns number of bytes received.
usize! UdpSocket.recv(u8[] buf) {
    guard (self.fd >= 0) else { fail NetError.Closed }
    const isize n = (isize)recvfrom(
        self.fd, (char *)buf.ptr, buf.len, 0, nil, nil)
    if (n < 0) fail NetError.IoFailed
    return (usize)n
}

/// Closes the UDP socket and sets `fd` to `-1`.
void UdpSocket.close() {
    net_close_fd(self.fd)
    self.fd = -1
}

test "net tcp and udp loopback" {
    TcpListener ln = tcp_listen("127.0.0.1", 0) catch return
    defer ln.close()
    assert(ln.port > 0)

    UdpSocket s1 = udp_bind("127.0.0.1", 0) catch return
    defer s1.close()
    UdpSocket s2 = udp_bind("127.0.0.1", 0) catch return
    defer s2.close()
    const usize sent = s1.send_to("127.0.0.1", s2.port, "ping") catch return
    assert(sent == 4)
    u8[16] buf
    const usize got = s2.recv(buf[0..<16]) catch return
    assert(got == 4 && buf[0] == 'p' && buf[3] == 'g')
}
