package main

C :: distinct cstring
W :: distinct cstring16
S :: distinct string
T :: distinct string16

check :: proc(s: cstring, t: cstring16, c: C, w: W) {
	_ = (string)((s))
	_ = (string16)((t))
	_ = cast((string))(c)
	_ = cast((string16))(w)
	_ = (S)((c))
	_ = (T)((w))
}
