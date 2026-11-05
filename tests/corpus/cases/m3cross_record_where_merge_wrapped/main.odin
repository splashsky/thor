package main

Box :: (struct(T: typeid) where (false) {value: T})
a :: (Box)((int))
b :: (Box)((i32))
c :: (Box)((int))
main :: proc() {}
