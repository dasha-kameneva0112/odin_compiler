package main

import "core:fmt"

y :: proc() {}
z :: proc() {}
a :: proc() {}
b :: proc() {}
d :: proc() {}
c :: proc() {}

main :: proc() {
    ab := [3
	]int{1, 2, 3}
    bb := [3
	]int{1, 2, 3}
    dc := [3
	]int{1, 2, 3}
    x := true
    
	for e in ab do if (e == 1) { 
		fmt.print("WHAT ?!? "); 
	} 
	fmt.print("HELLO!");
    
	for a in bb do for c in dc do if x { y(); } z()
	for i := 0; i < 3; i += 1 do if x { y() } z()
	for e in ab do if x { y() }
	else { z() }
	defer { a() } b()
	defer if x { c() } d()
}