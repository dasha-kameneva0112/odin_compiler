package main

main :: proc() {
	x := 1
	if x == 1 {
		x = 2
	}
	if (x == 1) {
		x = 3
	}
	for x < 3 {
		x += 1
	}
	for (x < 3) {
		x += 1
	}
	for i in (0..<3) {
		f(i)
	}
	for i := 0; (i < 3); i += 1 {
		f(i)
	}
	for {
		f()
	}
}