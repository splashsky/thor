package main

main :: proc() {
	{
		_ = type_info_of(missing)
		_ = typeid_of(missing)
	}
}
