# Whisperwood A44.50.4 — wildlife renderer qualification
Date: 2026-12-04. Branch: feature/kindria-v27-1-validation.
Source checkpoint: 665f00bebfeb533e6d620277c966df2fa10c1d63.
- A44.50.3 (331b3fef697540617a6073fc475b77c309c73280): smoke and integration passed; camera 1,923/1,923; Godot 4.6 render test 41,488 checks, 154 failures (77 position, 77 phase). Both engine versions failed the headless readback test.
- A44.50.4 (a3c3a2c7be4387e9e6f7c3682cf1217e9e00687d): render-quality regression now uses Xvfb and software OpenGL compatibility renderer instead of dummy headless storage; camera and other tests remain headless.
- A44.50.4 (665f00bebfeb533e6d620277c966df2fa10c1d63): require graphical backend and distinct expected pre-swap values; use exactly representable phase fractions. No production wildlife changes.
- CI pending: https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/47347531370 ; integration https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/47347531342 ; smoke https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/47347531338 .
- Next: inspect both renderer logs and repair actual failures if any, then firefly budget and shader activity. Android build also has an unresolved invalid Kenney ZIP download. No physical GPU measurements, screenshots, APK, or artistic approval produced here. Keep adaptive mode opt-in and preserve gameplay.
