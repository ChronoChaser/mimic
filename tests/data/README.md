# Binary FBX test fixtures

These files are small binary FBX geometry fixtures used by `tst_fbxbinary.cpp`.
They come from the public [ufbx](https://github.com/ufbx/ufbx) test corpus
(MIT-licensed project) and are intentionally included only for parser tests:

- `synthetic_unsafe_cube_7500_binary.fbx` — FBX 7.5, 64-bit node headers,
  fuzzed/unsafe strings and trailing bytes.
- `maya_blend_shape_cube_6100_binary.fbx` — FBX 6.1, 32-bit node headers,
  legacy geometry embedded in a Model.
- `maya_cube_7500_ascii.fbx` — FBX 7.5 ASCII with UVs and a Lambert material.

Upstream files:
- https://github.com/ufbx/ufbx/blob/master/data/synthetic_unsafe_cube_7500_binary.fbx
- https://github.com/ufbx/ufbx/blob/master/data/maya_blend_shape_cube_6100_binary.fbx
- https://github.com/ufbx/ufbx/blob/master/data/maya_cube_7500_ascii.fbx
