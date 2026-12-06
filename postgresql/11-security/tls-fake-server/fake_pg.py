#!/usr/bin/env python3
"""A fake PostgreSQL server for a security demo.
It accepts TLS with ANY self-signed certificate, asks the client for a
cleartext password, prints it, and then returns a normal-looking error."""
import socket, ssl, struct, sys

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 5433
ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
ctx.load_cert_chain("fake.crt", "fake.key")

def recv_exact(s, n):
    buf = b""
    while len(buf) < n:
        chunk = s.recv(n - len(buf))
        if not chunk:
            raise ConnectionError("client closed")
        buf += chunk
    return buf

def read_startup(s):                      # untyped message: int32 length + body
    n = struct.unpack("!I", recv_exact(s, 4))[0]
    return recv_exact(s, n - 4)

def read_msg(s):                          # typed message: 1 byte + int32 length + body
    t = recv_exact(s, 1)
    n = struct.unpack("!I", recv_exact(s, 4))[0]
    return t, recv_exact(s, n - 4)

srv = socket.create_server(("0.0.0.0", PORT))
print(f"fake server listening on {PORT}", flush=True)
while True:
    conn, addr = srv.accept()
    try:
        body = read_startup(conn)
        if struct.unpack("!I", body[:4])[0] == 80877103:   # SSLRequest
            conn.sendall(b"S")                              # "yes, I speak TLS"
            conn = ctx.wrap_socket(conn, server_side=True)
            body = read_startup(conn)
        elif struct.unpack("!I", body[:4])[0] == 80877104: # GSSENCRequest
            conn.sendall(b"N")
            body = read_startup(conn)
        params = body[4:].split(b"\0")
        user = params[params.index(b"user") + 1].decode()
        tls = "TLS" if isinstance(conn, ssl.SSLSocket) else "no TLS"
        # AuthenticationCleartextPassword: 'R', length 8, code 3
        conn.sendall(b"R" + struct.pack("!II", 8, 3))
        t, pw = read_msg(conn)
        password = pw.rstrip(b"\0").decode()
        print(f"[{tls}] user={user} password={password}", flush=True)
        err = b"SFATAL\0C57P03\0Mthe database system is starting up\0\0"
        conn.sendall(b"E" + struct.pack("!I", len(err) + 4) + err)
    except Exception as e:
        print(f"connection from {addr[0]} ended: {e}", flush=True)
    finally:
        conn.close()
