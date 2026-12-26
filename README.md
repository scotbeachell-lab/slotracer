# Slot car racer

Two-lane slot car racing for the Amiga 1200 (AGA, PAL), one or two players.
`slotracer` is the finished program.

1 or 2 starts a game with that many players. Hold Space or the port 2
fire button for the throttle; player two uses Enter or port 1. Go too fast
into a bend and the car leaves the slot. Esc goes back.

    vasmm68k_mot -m68020 -Fhunkexe -nosym -o slotracer slotracer.s

`data/` is made by `mkdata.py SCOTS.jpg LUNAR.jpg data` (Python 3, Pillow and
numpy) from the two logo pictures, which are not included.
