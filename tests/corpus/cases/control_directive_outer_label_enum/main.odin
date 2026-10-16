package main
E::enum{a,b}
main::proc(){#partial outer: switch E.a {case .a:break outer}}
