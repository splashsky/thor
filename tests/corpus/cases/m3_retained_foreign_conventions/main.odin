package main

foreign import libc "system:c"

@(default_calling_convention="contextless")
foreign libc {
	f :: proc(callback: proc()) ---
	g :: proc "c"(callback: proc "odin"()) ---
	p: ^proc()
}

#assert(type_of(f) == proc "contextless"(proc "c"()))
#assert(type_of(g) == proc "c"(proc()))
#assert(type_of(p) == ^proc "c"())
#assert(proc "system"() == proc "std"())
#assert(proc "fast"() == proc "fastcall"())

main :: proc() {}
