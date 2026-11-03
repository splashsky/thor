package main
@(deprecated="use replacement") old :: proc() {}
first :: proc() { old(); _ = missing_one }
last :: proc() { _ = missing_two; old() }
