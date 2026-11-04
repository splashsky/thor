package main

E :: enum i8 {Negative = -2, Zero = 0, Positive = 3}
S :: bit_set[E]
values :: S{.Negative, .Positive}
empty :: S{}

#assert(.Negative in values)
#assert((.Positive) in (values))
#assert(E.Negative in values)
#assert((E.Negative) in (values))
#assert(E.Zero not_in values)
#assert(.Negative not_in empty)

F :: enum u8 {Low = 3, High = 5}
T :: bit_set[F; u16]
backed :: T{.Low}
#assert(.Low in backed)
#assert((.High) not_in (backed))
U :: bit_set[F]
compact :: U{.High}
#assert(.High in compact)
#assert(.Low not_in compact)

Wide :: enum u8 {Low = 0, High = 100}
Wide_Set :: bit_set[Wide]
wide :: Wide_Set{.High}
#assert(.High in wide)
#assert(!(Wide(99) in wide))

main :: proc() {}
