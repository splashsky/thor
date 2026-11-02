"""Validate the Windows unwind entry for a generated no-argument call."""

import ctypes
import os
import sys


class RuntimeFunction(ctypes.Structure):
    _fields_ = [("begin", ctypes.c_uint32), ("end", ctypes.c_uint32), ("unwind", ctypes.c_uint32)]


def main() -> int:
    if os.name != "nt" or ctypes.sizeof(ctypes.c_void_p) != 8 or len(sys.argv) != 3:
        return 2
    dll = ctypes.WinDLL(sys.argv[1])
    address = ctypes.cast(getattr(dll, sys.argv[2]), ctypes.c_void_p).value
    ntdll = ctypes.WinDLL("ntdll")
    lookup = ntdll.RtlLookupFunctionEntry
    lookup.argtypes = [ctypes.c_uint64, ctypes.POINTER(ctypes.c_uint64), ctypes.c_void_p]
    lookup.restype = ctypes.POINTER(RuntimeFunction)
    image = ctypes.c_uint64()
    entry = lookup(address + 5, ctypes.byref(image), None)
    if not entry or image.value + entry.contents.begin != address or entry.contents.end - entry.contents.begin != 14:
        raise RuntimeError("The generated function has no matching runtime function entry")
    data = ctypes.string_at(image.value + entry.contents.unwind, 8)
    if data != b"\x01\x04\x01\x00\x04\x42\x00\x00":
        raise RuntimeError(f"Unexpected unwind codes: {data.hex()}")

    # Construct a suspended in-body context with a controlled stack. The real
    # Windows unwinder must undo the 40-byte allocation and recover the return.
    context_buffer = ctypes.create_string_buffer(1232 + 15)
    context_address = (ctypes.addressof(context_buffer) + 15) & ~15
    capture = ntdll.RtlCaptureContext
    capture.argtypes = [ctypes.c_void_p]
    capture.restype = None
    unwind = ntdll.RtlVirtualUnwind
    unwind.argtypes = [ctypes.c_uint32, ctypes.c_uint64, ctypes.c_uint64, ctypes.POINTER(RuntimeFunction), ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p), ctypes.POINTER(ctypes.c_uint64), ctypes.c_void_p]
    unwind.restype = ctypes.c_void_p
    for offset, allocated in ((0, False), (4, True), (5, True), (9, True), (13, False)):
        capture(context_address)
        stack = (ctypes.c_uint64 * 8)()
        sentinel = 0x12345678
        stack[5 if allocated else 0] = sentinel
        stack_address = ctypes.addressof(stack)
        ctypes.c_uint64.from_address(context_address + 152).value = stack_address
        ctypes.c_uint64.from_address(context_address + 248).value = address + offset
        handler = ctypes.c_void_p()
        establisher = ctypes.c_uint64()
        unwind(0, image.value, address + offset, entry, context_address, ctypes.byref(handler), ctypes.byref(establisher), None)
        expected_stack = stack_address + (48 if allocated else 8)
        if ctypes.c_uint64.from_address(context_address + 152).value != expected_stack or ctypes.c_uint64.from_address(context_address + 248).value != sentinel:
            raise RuntimeError(f"RtlVirtualUnwind did not recover the caller at code offset {offset}")
    sys.stdout.buffer.write(b"win64 unwind restored caller\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
