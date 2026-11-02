package main
main :: proc() { foreign { @(link_name = "x") x, y: int }; _ = x; _ = y }
