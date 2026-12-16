package main

import "core:fmt"

main :: proc() {
	for i in 0..<3 do if i == 1 {
		fmt.println("one")
	}
	fmt.println("done")
}