package p

Bytes :: distinct []u8
Text :: distinct string
f :: proc(a: (Bytes), b: ([]u16), n: int) -> (Text, string16, string16, cstring16) {
	return (Text((a[:(n)]))), (string16((b))), (string16((a))), (cstring16((a)))
}
