# `neo::net`

```nc
include <neo::net>
```

Portable POSIX and Win32 (`Winsock2`) TCP and UDP sockets. Bind with port `0` to request an ephemeral port (available via `.port`).

## Types & Errors

```nc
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

struct TcpStream   { i32 fd }
struct TcpListener { i32 fd; u16 port }
struct UdpSocket   { i32 fd; u16 port }
```

## Functions & Methods

### TCP

| Signature | Description |
| --- | --- |
| `TcpStream! tcp_connect(const str host, u16 port)` | Resolves and connects via TCP to `host:port`. Call `close()`. |
| `void! TcpStream.write_all(const str data)` | Sends all bytes of `data`; fails with `Closed` or `IoFailed`. |
| `usize! TcpStream.read(u8[] buf)` | Reads up to `buf.len` bytes; returns `0` on graceful EOF. |
| `str! TcpStream.read_all()` | Reads until peer closes the connection. |
| `void! TcpStream.set_timeout_ms(u32 ms)` | Sets receive and send socket timeouts in milliseconds. |
| `void TcpStream.close()` | Closes the socket and sets `fd = -1`. |
| `TcpListener! tcp_listen(const str host, u16 port)` | Binds and listens on IPv4 `host:port`. Call `close()`. |
| `TcpStream! TcpListener.accept()` | Accepts an incoming connection. Call `close()` on the returned stream. |
| `void TcpListener.close()` | Closes the listener socket and sets `fd = -1`. |

### UDP

| Signature | Description |
| --- | --- |
| `UdpSocket! udp_bind(const str host, u16 port)` | Binds a UDP socket on IPv4 `host:port`. Call `close()`. |
| `usize! UdpSocket.send_to(const str host, u16 port, const str data)` | Sends a datagram to IPv4 `host:port`; returns bytes sent. |
| `usize! UdpSocket.recv(u8[] buf)` | Receives a datagram into `buf`; returns bytes received. |
| `void UdpSocket.close()` | Closes the UDP socket and sets `fd = -1`. |

## Example

```nc
include <neo::net>

i32 main(void) {
    TcpListener ln = tcp_listen("127.0.0.1", 0) catch return 1
    defer ln.close()
    println("listening on port ${ln.port}")
    return 0
}
```
