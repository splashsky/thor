package main

Wide :: (distinct (cstring16))
wide :: ((cstring16(("A\u03a9\U0001f642"))))
text :: ((string16(("A\u03a9\U0001f642"))))
bytes :: ((cstring(("a\x00b"))))
invalid :: ((cstring16(("\xff"))))
empty :: ((cast((cstring16))((""))))
named :: ((Wide(("wide"))))
#assert((len((wide))) == (4))
#assert((len((text))) == (4))
#assert((len((bytes))) == (3))
#assert((len((invalid))) == (0))
#assert((len((empty))) == (0))
#assert((type_of((named))) == (Wide))
main :: proc() {}
