package main

import "core:fmt"

Entity :: struct {
    x, y: f32,
}

Player :: struct {
    using entity: Entity,
    name: string,
}

Dir :: enum {
    North,
    South,
}

show :: proc(using e: Entity) {
    fmt.println(x, y)
}

main :: proc() {
    // 1. using в поле структуры
    p: Player
    p.x = 1
    p.entity.y = 2
    p.name = "hero"
    fmt.println(p.x, p.y, p.name)

    // 2. using в параметре процедуры
    show(p.entity)

    // 3. using enum в блоке
    d: Dir
    {
        using Dir
        d = South
    }
    fmt.println(d)

    // 4. using для локальной переменной
    e := Entity{x = 5, y = 6}
    using e
    x += 1
    fmt.println(x, y)
}