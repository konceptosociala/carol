-- Smoke test: plays through the demo content of a new game.
-- Run: tests/run.sh smoke   (see tests/README.md)

local SHOTS = TEST_OUT

local function check(cond, msg)
    if not cond then error(msg, 2) end
end

-- Waits until `fn()` is true, failing after `timeout` seconds.
local function wait_until(fn, timeout, what)
    local t = 0
    while not fn() do
        wait(0.05)
        t = t + 0.05
        if t > (timeout or 10) then error("timeout: " .. (what or "condition"), 2) end
    end
end

-- Presses confirm until no dialog is open (choices take the selected option).
local function skip_dialogs()
    while dialog_open() do
        press("confirm")
        wait(0.1)
    end
end

local function main()
    -- 1. Intro letter on a black background
    wait_until(dialog_open, 5, "intro letter")
    wait(1.5)
    screenshot(SHOTS .. "01_letter.png")
    skip_dialogs()
    wait_until(function() return not input_locked() end, 10, "intro end")
    wait(0.3)
    screenshot(SHOTS .. "02_town.png")

    -- 2. Talk to Julia: choice + walking together (parallel)
    teleport("player", 15, 8, "right")
    wait(0.1)
    press("confirm")
    wait_until(dialog_open, 2, "Julia's greeting")
    wait(0.8)
    screenshot(SHOTS .. "03_julia.png")
    press("confirm")              -- next: the question with options
    wait(1.2)
    screenshot(SHOTS .. "04_choice.png")
    press("down")                 -- "What letter?"
    wait(0.1)
    press("confirm")
    wait(0.1)
    skip_dialogs()                -- "Oh... the post" and "Come, let me show you"
    wait(0.4)
    screenshot(SHOTS .. "05_walking.png")
    wait_until(dialog_open, 10, "Julia at the box")
    skip_dialogs()
    wait_until(function() return not input_locked() end, 5, "Julia's script end")

    check(flag("met_julia"), "met_julia flag not set")
    local jx, jy = tile_of("julia")
    local px, py = tile_of("player")
    check(jx == 14 and jy == 13, ("julia at %d,%d"):format(jx, jy))
    check(px == 12 and py == 13, ("player at %d,%d"):format(px, py))

    -- 3. Search the box (interactive object) and get an item
    teleport("player", 13, 13, "down")
    wait(0.1)
    press("confirm")
    wait_until(dialog_open, 2, "box text")
    skip_dialogs()
    wait_until(function() return not input_locked() end, 5, "box script end")
    check(has_item("test_item"), "test_item not received")
    wait(0.2)
    screenshot(SHOTS .. "06_got_item.png")

    press("inventory")
    wait(0.2)
    screenshot(SHOTS .. "07_inventory.png")
    press("cancel")
    wait(0.1)

    -- 4. Save, then walk into the east trigger to change the map
    save_game()
    teleport("player", 27, 8)
    move("player", 29, 8)
    wait_until(function() return map_name() == "test0100" end, 5, "map change")
    wait(0.9)
    screenshot(SHOTS .. "08_fall.png")
    wait_until(dialog_open, 5, "trip dialog")
    skip_dialogs()
    wait_until(function() return not input_locked() end, 5, "trip end")
    check(health() == 90, "health is " .. health())
    screenshot(SHOTS .. "09_test_map.png")
end

local ok, err = pcall(main)
print(ok and "TEST PASSED" or ("TEST FAILED: " .. tostring(err)))
quit()
