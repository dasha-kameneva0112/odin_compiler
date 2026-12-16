package main

main :: proc() {
    y := '1'
	x := cast(int) y
    if x == 1 {
        y = '2'
    }

    if (x == 1) { // то же самое
        y = '3'
    }
}