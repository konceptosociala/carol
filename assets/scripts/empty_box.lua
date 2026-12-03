-- The box in Yellow Town (interactive object `empty_box`).

if flag("box_searched") then
    say("Just an empty box now.")
    return
end

say("This is an empty box.", "What does it do here?")

if choice({ "Search it", "Leave it" }) == 1 then
    say("Wait... there's something at the bottom!")
    give_item("test_item")
    set_flag("box_searched")
end
