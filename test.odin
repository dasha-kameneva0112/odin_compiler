package main

noop :: proc(x : int, y : int) {}

main :: proc() {
    if true {
        noop(3, 4)
        noop(4,5)
    } else if true {
        noop(5,6)
    } else if false { 
        noop(6,5)
    } else if true { 
        noop(4,5)
    }
}