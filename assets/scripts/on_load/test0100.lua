-- Test map: Carol trips the first time she comes here.

if flag("tripped") then
    return
end
set_flag("tripped")

wait(0.5)
fall("player")
flash("white")
hurt(10)
say("Ouch! Who leaves stones lying around like that?")
getup("player")
