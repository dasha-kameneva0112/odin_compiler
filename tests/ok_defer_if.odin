package main

main :: proc() {
	defer if x { a() } b()
	defer if x { c() }
	else { d() }
}