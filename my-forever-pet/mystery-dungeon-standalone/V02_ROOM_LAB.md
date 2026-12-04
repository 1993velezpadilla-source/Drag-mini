# Mystery Dungeon Standalone V0.2
Independent straight-wall assembly preview, not production activation.

Topology CI: 1,024 procedural floors; 1,029,030 assertions; zero failures.
Source: the user's recovered Tripo wall kit (14 GLBs, 3 shared textures).
Local socket calibration: PCA orientation in XZ, preserve handedness; fit bounding box
to length 1.4, height 1.0, depth .55. Normalize the bottom at Y=0. Face inward.
Local fixture: 28 walkable cells, 26 boundary segments, zero geometry AABB overlap
with walkable tile interiors. Three actual GLBs. The source GLBs remain unchanged.

The assembled local room project and calibration JSON are currently delivered as
a ZIP; the binary asset archive is not yet checked into this branch.
The local software raster preview is not a Godot screenshot.
Known blockers: concave/convex and diagonal-touch sockets remain uncalibrated;
straight pieces can have silhouette gaps even when their AABBs meet. No APK,
no device FPS claim. The module planner never changes the collision grid.
