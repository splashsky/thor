"""Call a no-argument C ABI void function while preserving Windows last error."""

import ctypes
import sys

if len(sys.argv) != 3:
    raise SystemExit(2)
library = ctypes.CDLL(sys.argv[1], use_last_error=True)
function = getattr(library, sys.argv[2])
function.argtypes = []
function.restype = None
ctypes.set_last_error(0x5A17)
function()
sys.stdout.buffer.write((str(ctypes.get_last_error()) + "\n").encode("ascii"))
