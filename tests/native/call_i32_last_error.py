"""Exercise a no-argument call's observable Windows last-error side effect."""

import ctypes
import sys


if len(sys.argv) != 3:
    raise SystemExit(2)
library = ctypes.CDLL(sys.argv[1])
function = getattr(library, sys.argv[2])
function.argtypes = []
function.restype = ctypes.c_int32
kernel = ctypes.WinDLL("kernel32")
kernel.SetLastError.argtypes = [ctypes.c_uint32]
kernel.SetLastError.restype = None
kernel.GetLastError.argtypes = []
kernel.GetLastError.restype = ctypes.c_uint32
kernel.SetLastError(10)
first = function()
second = function()
last = kernel.GetLastError()
sys.stdout.buffer.write(f"{first},{second},{last}\n".encode("ascii"))
