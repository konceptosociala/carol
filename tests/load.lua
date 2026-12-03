-- Load test: run after smoke.lua with CAROL_TEST_LOAD=1.
-- Checks the state saved before leaving Yellow Town.

local SHOTS = TEST_OUT

local function check(cond, msg)
    if not cond then error(msg, 2) end
end

local function main()
    wait(0.3)
    check(map_name() == "yellow_town_01", "map is " .. map_name())
    check(not input_locked(), "intro must not replay after loading")
    check(flag("met_julia") and flag("box_searched"), "flags not restored")
    check(has_item("test_item"), "inventory not restored")
    check(health() == 100, "health is " .. health())
    local jx, jy = tile_of("julia")
    check(jx == 14 and jy == 13, ("julia at %d,%d"):format(jx, jy))
    screenshot(SHOTS .. "10_loaded.png")

    -- Julia remembers: she now asks about the item
    teleport("player", 13, 13, "right")
    wait(0.1)
    press("confirm")
    local t = 0
    while not dialog_open() do wait(0.05); t = t + 0.05; check(t < 2, "Julia did not answer") end
    wait(1.0)
    screenshot(SHOTS .. "11_julia_again.png")
    while dialog_open() do press("confirm"); wait(0.1) end
    check(not has_item("test_item"), "item was not given to Julia")
    check(get_var("gifts_for_julia") == 1, "gift counter is " .. get_var("gifts_for_julia"))
end

local ok, err = pcall(main)
print(ok and "TEST PASSED" or ("TEST FAILED: " .. tostring(err)))
quit()
