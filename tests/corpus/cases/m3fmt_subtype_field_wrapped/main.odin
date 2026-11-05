package main

Base :: (struct { value: (int) })
Derived :: (struct #raw_union {
	#subtype base, other: (Base),
	using impl: ^(struct { extra: (int) }),
})

accept :: proc(p: ^(Base)) {}
test :: proc(p: ^(Derived)) {
	accept((p))
	_ = (p).extra
	_ = ((p).base).value
}
