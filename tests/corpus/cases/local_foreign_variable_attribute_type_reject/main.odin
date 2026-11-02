package main
main :: proc() { foreign { @(link_name = "x") x: Missing } }
