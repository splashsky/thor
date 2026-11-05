package p
B :: (bit_field (u8) {x: (u8) | (3)})
f :: (proc "contextless" (b: (^(B))) {((b).x) = (8)})
