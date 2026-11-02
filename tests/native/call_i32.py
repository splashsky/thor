"""Call a no-argument C ABI i32 function in a test DLL."""

import ctypes
import sys

if len(sys.argv) != 3:
    raise SystemExit(2)
library = ctypes.CDLL(sys.argv[1])
function = getattr(library, sys.argv[2])
function.argtypes = []
function.restype = ctypes.c_int32
sys.stdout.buffer.write((str(function()) + "\n").encode("ascii"))
