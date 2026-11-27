"""通过 mGBA 的 GDB stub 读取 GBA 内存（用于动态取证）。

用法：
  python -B -m tools.gba_gdb --port 2345 --seconds 6 --out local/analysis/vram.bin 0x06000000 0x18000

前置：另开一个终端运行
  local/emu/mGBA-0.10.5-win64/mgba-sdl.exe -g 2345 <rom>

协议：GDB Remote Serial Protocol，只实现 handshake / continue / interrupt / read memory。
"""

from __future__ import annotations

import argparse
import socket
import time
from pathlib import Path

ACK = b"+"


class Rsp:
    def __init__(self, host: str, port: int, timeout: float = 10.0) -> None:
        self.sock = socket.create_connection((host, port), timeout=timeout)
        self.sock.settimeout(timeout)
        self.buf = b""
        self._handshake()

    def _recv_packet(self) -> bytes:
        while True:
            while self.buf and self.buf[0:1] != b"$":
                self.buf = self.buf[1:]
            if not self.buf:
                chunk = self.sock.recv(65536)
                if not chunk:
                    raise ConnectionError("连接被关闭")
                self.buf += chunk
                continue
            end = self.buf.find(b"#")
            if end < 0 or len(self.buf) < end + 3:
                chunk = self.sock.recv(65536)
                if not chunk:
                    raise ConnectionError("连接被关闭")
                self.buf += chunk
                continue
            payload = self.buf[1:end]
            self.buf = self.buf[end + 3 :]
            self.sock.sendall(ACK)
            return payload

    def send(self, payload: bytes) -> bytes:
        checksum = sum(payload) & 0xFF
        self.sock.sendall(b"$" + payload + b"#" + f"{checksum:02x}".encode())
        while True:
            resp = self._recv_packet()
            return resp

    def _handshake(self) -> None:
        self.sock.sendall(b"+")
        self.send(b"qSupported:multiprocess+")
        self.send(b"?")

    def interrupt(self) -> None:
        self.sock.sendall(b"\x03")
        self._recv_packet()

    def read(self, addr: int, length: int, chunk: int = 0x1000) -> bytes:
        out = bytearray()
        while length > 0:
            n = min(chunk, length)
            resp = self.send(f"m{addr:x},{n:x}".encode())
            if resp.startswith(b"E"):
                raise RuntimeError(f"读取失败 {addr:#x}: {resp!r}")
            out += bytes.fromhex(resp.decode())
            addr += n
            length -= n
        return bytes(out)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=2345)
    ap.add_argument("--seconds", type=float, default=6.0)
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("addr", type=lambda s: int(s, 0))
    ap.add_argument("length", type=lambda s: int(s, 0))
    args = ap.parse_args()

    rsp = Rsp(args.host, args.port)
    print("已连接，继续运行", args.seconds, "秒")
    rsp.send(b"c")
    time.sleep(args.seconds)
    rsp.interrupt()
    data = rsp.read(args.addr, args.length)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_bytes(data)
    print(f"读取 {len(data)} 字节 -> {args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
