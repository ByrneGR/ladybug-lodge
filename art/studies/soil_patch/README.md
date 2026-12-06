# Soil patch study

The patch every planted plant stands in read as a dark puddle: it was drawn in the jar's darkest cutaway-soil browns (`wood0`–`wood3`), beside paths lit bright orange, and the grown mushroom's foot shadow (2.4 steps) covers all of it. `build_plants.py`'s `soil_patch` now draws it as fresh turned earth:

- in the browns of the sunlit paths, a little darker (`SOIL_RAMP`, `wood4`–`wood9`);
- shaded in bands by how much its mound faces the sun (`SOIL_LIGHT`, mostly top to front), darker down its front;
- outlined only along its lower edge: its back meets the moss, and `SoilDrape` already leaves some edge pixels out as if the moss grew over;
- with a few round clods and sparse grains (lit up top, dark in front), never touching, seeded.

Drawn moss tufts over the rim were tried and dropped: at this size they read as a hairy fringe and cut the lower edge into teeth.

A lighter dry patch also makes watering show: wet soil is two steps darker (`SoilPatch.wet`), which hardly showed on the old near-black patch.

`preview.py <old patch dir>` lights the patch on the center bed with the grown mushroom and its foot shadow, before and after (`out/compare_bed.png`, `out/compare_patch.png`); `out/sim.png` is the iPhone 17 simulator.
