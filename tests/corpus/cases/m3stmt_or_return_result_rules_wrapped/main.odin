package main
unnamed :: proc(b: bool) -> (int, bool) { (b) or_return; return 0, true }
void :: proc(b: bool) { (b) or_return }
deferred :: proc(b: bool) -> bool { defer (b) or_return; return true }
main :: proc() {}
