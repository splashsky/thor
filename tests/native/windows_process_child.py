"""Write binary streams and describe the explicit process environment."""

import ctypes
import json
import os
from pathlib import Path
import sys


marker = Path(sys.argv[1])
marker.write_bytes(b"started")
if len(sys.argv) > 3 and sys.argv[2] == "__close_stdout__":
    sys.stdout.close()
    sys.stderr.buffer.write(b"ERR\0" + b"B" * 180000)
    raise SystemExit(23)
if len(sys.argv) > 3 and sys.argv[2] == "__close_stderr__":
    sys.stderr.close()
    sys.stdout.buffer.write(b"OUT\0" + b"A" * 180000)
    raise SystemExit(23)
if len(sys.argv) > 3 and sys.argv[2] == "__zero_writes__":
    kernel = ctypes.WinDLL("kernel32")
    kernel.GetStdHandle.argtypes = [ctypes.c_uint32]
    kernel.GetStdHandle.restype = ctypes.c_void_p
    kernel.WriteFile.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint32, ctypes.POINTER(ctypes.c_uint32), ctypes.c_void_p]
    kernel.WriteFile.restype = ctypes.c_int
    for selector in (0xfffffff5, 0xfffffff4):
        written = ctypes.c_uint32()
        if not kernel.WriteFile(kernel.GetStdHandle(selector), None, 0, ctypes.byref(written), None) or written.value != 0:
            raise RuntimeError("zero-byte pipe write failed")
handle = int(sys.argv[-1])
kernel = ctypes.WinDLL("kernel32")
kernel.GetFileType.argtypes = [ctypes.c_void_p]
kernel.GetFileType.restype = ctypes.c_uint32
kernel.ReadFile.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint32, ctypes.POINTER(ctypes.c_uint32), ctypes.c_void_p]
kernel.ReadFile.restype = ctypes.c_int
buffer = ctypes.create_string_buffer(32)
count = ctypes.c_uint32()
leaked = kernel.GetFileType(handle) == 1 and kernel.ReadFile(handle, buffer, len(buffer), ctypes.byref(count), None) and buffer.raw[:count.value] == b"private parent handle"
payload = {"arguments": sys.argv[2:-1], "cwd": os.getcwd(), "probe": os.environ.get("PROBE_VALUE"), "hidden": os.environ.get("PARENT_ONLY_SECRET"), "stdin": sys.stdin.buffer.read().hex(), "leaked": bool(leaked)}
encoded = json.dumps(payload, ensure_ascii=True, separators=(",", ":")).encode("ascii")
sys.stdout.buffer.write(b"OUT\0" + encoded + b"\n" + b"A" * 180000)
sys.stderr.buffer.write(b"ERR\0" + b"B" * 180000)
raise SystemExit(23)
