package p
#assert((#load(("data.dat"), (string))) == ("A\x00B\n"))
f :: proc() { _ = (#load(("data.dat"))) }
