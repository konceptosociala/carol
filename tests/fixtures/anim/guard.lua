-- Test sprite: 16x16 frames, 5 rows of 4
return {
    name = "Guard",
    frame = 16,
    speed = 144,
    hitbox = { x = 4, y = 10, w = 8, h = 6 },
    animations = {
        walk_up = { row = 0, frames = 4, fps = 6 },
        walk_left = { row = 1, frames = 4, fps = 6 },
        walk_down = { row = 2, frames = 4, fps = 6 },
        walk_right = { row = 3, frames = 4, fps = 6 },
        fall = { row = 4, frames = 4 },
    },
}
