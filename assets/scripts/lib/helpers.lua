-- Shared helpers. Every file in scripts/lib is loaded once at startup,
-- so the global functions defined here are available to all scripts.

-- Walks two characters to their targets at the same time and waits for both.
function move_together(a, ax, ay, b, bx, by)
    parallel(
        function() move(a, ax, ay) end,
        function() move(b, bx, by) end
    )
end

-- Makes two characters look at each other.
function face_each_other(a, b)
    face(a, b)
    face(b, a)
end
