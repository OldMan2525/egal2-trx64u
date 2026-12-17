# Instructions for Claude sessions

## Large-core video / 60 Hz menu and host 0.3.3 traps (all of OldMan2525's cores)
Before touching this core's video, its "Video system" setting or the layer 2 idle raster, and before moving it to a new host or SDK,
read `notes/large-core-60hz-menu-recipe.md` in `OldMan2525/rix-multicore-management` (attach that repo if it is not in the session).
It has the fix for "app menu at 50 Hz, cut top and bottom, on the A/V port" and the known host 0.3.3 traps (Core program = Flash hang,
sdk-0.6.3 hang, fresh-clone repacks). Every handoff you write for this core must list that file under "Read first". Put new findings
about it into that file, not only into this repo.
