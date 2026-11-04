package test
A :: #config(123, missing)
B :: #config((123), missing)
C :: #config(context, missing)
D :: #config((typeid), missing)
E :: #config(name.field, missing)
F :: #config((name.field), missing)
main :: proc() {}
