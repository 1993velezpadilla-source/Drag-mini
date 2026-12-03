# REA Remote Native Host — shared workstation contract

This is the common remote audio-host layer for REA, not a plugin-specific implementation.

## Qualification gates

- Windows x64: build JUCE host, validate public reference bundles, explicitly select a processing class, render at 44.1/48 kHz and 128/512 frames.
- Independently inspect resulting WAVs, MIDI-triggered output, RMS and SHA-256.
- Test external stereo WAV probes separately, including rejection of wrong sample rate and source overwrite.
- Do not mark commercial plugins validated merely because the public reference passes.

## Shared interface

`rea-native-host <plugin-path> <effect|instrument> <44100|48000> <128|512> <output.wav> [input.wav]`

Set environment variable `REA_PLUGIN_CLASS` to the exact class name when a bundle has multiple classes. The program prints the discovered names and UIDs. Ambiguity is an error. The optional external input is currently stereo WAV only (up to 120 seconds), with no implicit sample-rate conversion. Instruments currently receive a fixed test note, not arbitrary MIDI files.

## Compatibility scope

VST3 Windows x64 is the active qualification target. AU macOS is configured but untested. VST2, CLAP, LV2, AUv3 and AAX remain separate adapter work. ARA, arbitrary MIDI, multibus/sidechain routing, parameter automation and GUI interaction are not qualified by this host.

## Sharing with APEX chats

- Base REA Portable and Audio Universal v0.8.1 are in Library / REA Portable.
- Source of remote host and CI: this branch, tools/rea-remote and .github/workflows/rea-native-host.yml.
- Download the CI executable artifact only for the exact commit and OS that produced it; check its manifest before use.
- Feed authorized plugin captures into the existing REA audio analysis commands. Do not treat synthetic signals or SDK reference results as measurements of UAD or FabFilter.

## Commercial references

No commercial binaries, presets, credentials or license tokens belong in this public repository or its CI artifacts. Only public SDK references run on public CI. A commercial plugin requires an authorized, compatible execution environment; the repository does not establish that license or environment. No license bypass.

## Known failure

The original Windows render was rejected because both reference bundles contain multiple processing classes. The corrected workflow selects AGain VST3 and Note Expression Synth explicitly. Render qualification must be confirmed by actual logs and artifacts.

## Verified milestone — Windows reference rendering

Commit bd9c965826d00e21396fad48fb1e37245cdd60c3, run https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46970578151, job 143783756418: success. Actual JUCE native host rendered AGain VST3 and Note Expression Synth (four configurations each: 44100/48000 Hz, 128/512 frames). Both SDK validator runs reported 94/94. Independent WAV/MIDI audit reported 8/8. Reference artifact ID 15655476391, digest sha256:1adf808ac8cf55966cae728115c0ab86503642e7979661122faaef9b10ac293b. The earlier ambiguity failure is resolved for these two explicit class names. External input WAV, packaged executable and commercial plugin authorization are separate gates; no universal format certification is implied.

## Current APEX priority — Windows only

Windows x64 VST3 is the primary research path; legacy Windows VST2/DLL only when a supplied reference requires it. Suspend AU/macOS, AAX and ARA expansion; retain validated LV2 and CLAP fixtures as optional secondary work. Windows qualification run 46973362720 passed 4 parameter sweep captures, real automation, external WAV guards and the independent 8/8 reference audit. This does not qualify any commercial plugin.

For a supplied authorized compressor, use REA audio-probes at 44100 and 48000 Hz, stereo; first acquire exact discovered class and parameter inventory from an authorized installed instance. Use the Native Host and fresh instances with baseline, level-ladder, recovery-1s, recovery-10s and harmonic probes. Record control readback and verify latency independently. Use REA audio-measure, audio-dynamics and audio-response to analyze dry/wet pairs. Do not substitute dry identity checks or synthetic gain fixtures for measured compressor behavior. Do not publish commercial modules or credentials in the public repository. A compatible licensed Windows execution environment is still required for commercial references.

## Commercial Windows preflight result

Run 46976343848 (commit 42143431ac1e5230978337fa7fa5d8aed24d0cc5) completed successfully as a preflight, not a plugin render. Windows x64, NT 10.0.20348.0; zero Silver candidates in checked VST3 install directories. Commercial execution not attempted; authorization not verified. Status: blocked_missing_installed_reference. Do not repeat this preflight on an unchanged stock hosted image as a substitute for acquiring a licensed Windows environment. The source file in the user's private Library is not a runner-installed, licensed plugin. The GitHub connector currently exposes text file writes and artifact downloads, but no private binary staging/runner registration or secret provisioning operation. Keep the commercial module and activation material out of the public repository. Resume native captures only after an authorized private execution route is available.
