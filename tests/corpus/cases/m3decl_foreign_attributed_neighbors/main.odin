package p

foreign import lib "system:c"
foreign lib {
	@(link_name="first") first :: proc() ---
	@(private) blocked :: proc() ---
	later: int
}

@(private="file")
@(default_calling_convention="system")
foreign lib {
	@(link_name="local") local :: proc() ---
}

use_bindings :: proc() {
	_ = first
	_ = later
	_ = local
}
