package p
TEXT: string : (#load(("data.dat")))
#assert((TEXT) == ("A\x00B\n"))
f :: proc() { _ = (#load(("data.dat"), ([]u16))) }
