package main

foreign import probe "system:probe.lib"
foreign probe {
	external :: proc "system" (p: (rawptr) = (nil)) -> (int) ---
}

use_defaults :: proc(p: (rawptr) = (nil), s: (cstring) = (nil), a: (any) = (nil), d: ([dynamic](int)) = (nil)) {}
main :: proc() { (use_defaults)() }
