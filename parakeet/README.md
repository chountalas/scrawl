# Scrawl Parakeet

This Mac helper takes a 16 kHz mono WAV and writes a Scrawl v1 transcript to standard output.
It runs Parakeet TDT v2 locally using FluidAudio and keeps word times on the recording's clock.
If token alignment is incomplete, it returns all the text and marks timing as estimated.

Build from the repository root with `swift build --package-path parakeet -c release --disable-automatic-resolution`.
The model must already be installed under `~/Library/Application Support/` in
`scrawl/Models/parakeet-tdt-0.6b-v2` or `FluidAudio/Models/parakeet-tdt-0.6b-v2`.
The helper never downloads weights.

Run `parakeet/.build/release/scrawl-parakeet audio.wav` to inspect the JSON. You can also
use the absolute path to the executable as the sole entry in Scrawl's `transcribeCommand`
array with `"transcriber": "command"`. Scrawl passes the WAV path as the last argument.
