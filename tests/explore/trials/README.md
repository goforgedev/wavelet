# Trial transitions

Run `bash tests/explore/trials/check.sh /path/to/wvl` from the Wavelet
checkout with Node and Chromium available.

[The specification](../../../lessons/explore/specifications/trial.py.lawspec)
binds its opaque Trial to the [course](../../../lessons/explore/course.rs.wvl).
Equality checks all four observable fields. JS and browser tests use seed
42 and 512 samples. Seven scratch changes to the course must each fail a
specific law. A formatting or compilation error fails the test runner.

[Replay](replay.mjs) also uses the compiled course. Each fixture supplies
the accepted trace for every seed. For each possible failing seed, replay
all preceding accepted traces and then the starting draft at that seed.
Compare every observation with the fixture using independent action,
turtle, value and length checks. A terminal result must survive four more
observations, including a matched action and a second end of input.

The course accepts actions from the two streams passed to it. It cannot
distinguish a delayed event from an earlier attempt during another active
trial. That requires an attempt identifier in the calling application.
These tests cover terminal handling and saved traces. The Logo execution
and browser UI have separate tests.
