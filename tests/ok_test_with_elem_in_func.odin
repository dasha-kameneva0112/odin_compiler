package main

bar :: proc(a: int) {}
baz :: proc(a: f32) {}

foo :: proc {
    bar,

    baz,
}

main :: proc() {
    foo2 :: proc {
        bar,

        baz,
    }
}