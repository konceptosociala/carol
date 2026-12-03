-- Talking to Julia (NPC `julia`, runs because the file has her name).

if not flag("met_julia") then
    say_as("julia", "Carol! Is that really you?")

    local answer = choice_as("julia", "Did you get my letter?", { "Yes, I did", "What letter?" })
    if answer == 1 then
        say_as("julia", "I'm so glad!")
    else
        say_as("julia", "Oh... the post here is terrible.")
    end

    say_as("julia", "Come, let me show you something.")
    move_together("julia", 14, 13, "player", 12, 13)
    face_each_other("julia", "player")
    say_as("julia", "See this box? Someone left it here years ago.", "Nobody knows what's inside.")

    set_flag("met_julia")
    return
end

if has_item("test_item") then
    say_as("julia", "You found something in the box? Can I see?")

    if choice({ "Give it to Julia", "Keep it" }) == 1 then
        take_item("test_item")
        set_var("gifts_for_julia", get_var("gifts_for_julia") + 1)
        say_as("julia", "Thank you, Carol!")
    else
        say_as("julia", "Fine, fine. Keep your secrets.")
    end
elseif get_var("gifts_for_julia") > 0 then
    say_as("julia", "I'll keep your gift safe, I promise.")
else
    say_as("julia", "Have you looked into the box yet?")
end
