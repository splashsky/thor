package main

Scalar :: distinct i8
Matrix :: (matrix[(8), (8)](Scalar))

main :: proc() {
	id := typeid_of((Matrix))
	assert(type_info_of((id)).size == 64)
	assert(id == typeid_of((matrix[(8), (8)](Scalar))))
}
