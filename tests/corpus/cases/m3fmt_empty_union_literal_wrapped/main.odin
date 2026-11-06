package main

Tagged :: (union {(int), (string)})
Shared :: (union #shared_nil {^(int), ^(string)})
NonNil :: (union #no_nil {(int), (string)})
Empty :: (union {})
A :: (Tagged{})
B :: (Shared{})
C :: (NonNil{})
D :: (Empty{})
value := (Shared{})
main :: proc() {}
