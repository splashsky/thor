package typed_constants

signed: i8 : 127
unsigned: u8 : 255
folded: i16 : 1 + 2
rounded: f32 : 16777216.0 + 1.0

#assert(type_of(signed) == i8)
#assert(type_of(unsigned) == u8)
#assert(folded == 3)
#assert(rounded == 16777216.0)
