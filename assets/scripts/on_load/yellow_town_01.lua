-- Yellow Town 01: Julia's letter, shown on the first visit only.

if flag("intro_seen") then
    return
end
set_flag("intro_seen")

set_bg("black")
wait(1.5)
say("Hi, my dear Julia.", "I haven't seen you in a while... since when I moved away from Yellow Town.")
say("No news from you, are you all right there?")

-- Swap the solid background for a fade, then reveal the town
fade_out("black", 0)
set_bg(nil)
fade_in(1.0)
