# Face check (web)

`face_check.js` is Batasari's own code. Everything else here is MediaPipe,
served from this folder rather than a CDN, so no code from another site runs
inside the app:

| File | From | SHA-256 |
|---|---|---|
| `vision_bundle.mjs` | npm `@mediapipe/tasks-vision@0.10.35` | `55d7ab62…bc0fe` |
| `vision_wasm_internal.js` | same, `wasm/` | `e7fd9858…74f8c` |
| `vision_wasm_internal.wasm` | same, `wasm/` | `6a5c6458…646bc` |
| `face_landmarker.task` | https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task | `64184e22…4ff2bb9ff` |

MediaPipe and its models are licensed under the Apache License, Version 2.0
(https://www.apache.org/licenses/LICENSE-2.0). Copyright 2023 The MediaPipe
Authors. These files are unchanged.

**Why 0.10.35:** from 1.0.0 on, MediaPipe Tasks for the web sends usage
metrics to Google (`odml.pa.googleapis.com`) and asks apps to get their users'
consent for it. 0.10.35 sends nothing: the face check stays entirely on the
device. Before moving to a newer version, check its `vision_bundle.mjs` for
outbound URLs.

Only the SIMD build is included (every current browser has WebAssembly SIMD);
`face_check.js` reports `supported() == false` without it, and the app asks for
a newer browser or the Android app.
