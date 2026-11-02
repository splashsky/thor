package main
main :: proc() { foreign { @(link_name = "native_x") x: int }; _ = x }
