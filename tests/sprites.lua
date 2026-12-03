-- Sprite lookup by character name and anim/<name>.lua configs.
-- tests/run.sh copies tests/fixtures into the override folder.

local function check(cond, msg)
    if not cond then error(msg, 2) end
end

local function main()
    local t = 0
    while dialog_open() or input_locked() do
        if dialog_open() then press("confirm") end
        wait(0.1)
        t = t + 0.1
        if t > 15 then error("intro did not finish") end
    end
    wait(1)

    local x, y = tile_of("player")

    npc_spawn("guard_2", x + 2, y, nil, "left")
    local name, sprite, speed = character_info("guard_2")
    check(name == "Guard", "name is " .. tostring(name))
    check(sprite == "anim/guard.png", "sprite is " .. tostring(sprite))
    check(speed == 144, "speed is " .. tostring(speed))

    npc_spawn("stranger", x - 2, y)
    name, sprite = character_info("stranger")
    check(name == "stranger", "name is " .. tostring(name))
    check(sprite == "anim/carol.png", "fallback sprite is " .. tostring(sprite))

    move("guard_2", x + 2, y + 2)
    check(tile_of("guard_2") == x + 2, "guard did not move")
    screenshot(TEST_OUT .. "sprites.png")
    wait(0.1)
end

local ok, err = pcall(main)
print(ok and "TEST PASSED" or ("TEST FAILED: " .. tostring(err)))
quit()
