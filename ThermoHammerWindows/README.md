# ThermoHammer for Windows

WPF on .NET 10 for x64 and ARM64 PCs: the stress test, the thermal X-Ray, the leaderboard and the benchmark (CPU, MEM, GPU,
UX, AI) of the phone apps, with the same scoring and the same server.

## Build (on a Mac or on Windows)

```
cd ThermoHammerWindows
native/build.sh            # benchcore.dll (CPU, MEM, QR) for x64 and arm64 → runtimes/win-<arch>/native/
dotnet publish -c Release -r win-x64   # or win-arm64
```

`native/build.sh` cross-compiles with llvm-mingw (fetched once into `native/.toolchain`). The app project copies the DLL it finds
in `runtimes/`. Assets come from the phones' own files: `ThermoHammerAndroid/.../assets` (scenes, web pages, media, AI labels)
and `Assets/` (the editing photos as JPEG, the ONNX models).

The ONNX models are made from the phones' `.tflite` files by `BenchmarkScene/build_onnx_models.py`.

Unit tests for the logic with no Windows calls in it (the benchmark's scoring and signed payload, share links and texts, CSV export,
the stress curve, FIND MY LOST SPEED, the benchmark's update impact, the DLL's export list): `dotnet test Tests` — plain .NET, so they
run on a Mac too.

## Microsoft Store

`msix/build.sh` makes the x64 and ARM64 MSIX packages the Store takes (see `msix/README.md`: Partner Center identity, the unsigned-package
note, trying a package on a PC). The version is `<Version>` in `ThermoHammer.csproj`, kept equal to the phones' (2.2.0).

## What runs where

| Section | How |
| --- | --- |
| CPU, MEM, QR | BenchCore (C++, `benchcore.dll`) — the same code as the phones |
| GPU 1–2 | Direct3D 11, HLSL ports of the Metal shaders (`Engine/Gpu`), compiled when the test starts |
| GPU 3 (ray tracing) | Direct3D 12 + DXR 1.1 ray queries (`Engine/Gpu/Rt`, the same `NeonCity.hlsl` compiled by DXC with `NC_RT=1`); a PC without DXR 1.1 (or without bindless tier 3) scores 0 there and the GPU score counts 2/3. **Written but never run on real DXR hardware** (Wine has no DXIL/DXR) |
| UX web tests | the phones' pages in WebView2 (`UI/UxStage.cs`), laid out 1280×720 at a device pixel ratio of 1.5 |
| UX photo editing | Direct3D 11 (`Engine/Ux/PhotoEditScene.cs`) |
| UX video, export | Media Foundation: DXVA decoders, hardware encoders through the sink writer, a D3D11 video processor between them |
| AI | ONNX Runtime from Windows ML (self-contained): CPU (int8), DirectML on the GPU (float16), and the NPU (int8) through the vendor's provider (Qualcomm QNN, Intel OpenVINO, AMD Vitis AI) that Windows ML downloads on Windows 11 24H2+ (`Engine/Ai/AiNpu.cs`: only on a PC that has an NPU, only the NPU providers, the first run may download one). **The NPU row has never run on real NPU hardware**; where it can't run it says why and scores 0 |

The benchmark runs full screen on the window's monitor: the browser tests render a fixed 1920×1080 physical pixels on the phones, and the
stage is as big as the window, so a small window would render fewer pixels and score higher. A section that crashed the app twice in the same build
is skipped with that reason (`Engine/Ux/CrashGuard.cs`); video export falls back to software decoding when no hardware decoder takes the clip.

## Checks without a window

The checks run on a Mac under CrossOver's Wine (real Direct3D 11 on the Mac's GPU):

```
ThermoHammer.exe --gpuTest lake|neon --seconds 8 --png frame.png
ThermoHammer.exe --uxTest qr|photo|video --seconds 6 --png frame.png
ThermoHammer.exe --aiTest cpu|gpu|npu --png prefix
ThermoHammer.exe --headlessBenchmark --only gpu,ux,ai
```

Their numbers land in `%LOCALAPPDATA%\ThermoHammer\{gpu,ux,ai}-test.txt` and `headless-benchmark.txt`.
`THERMOHAMMER_SHADER_DEBUG=1` compiles shaders without optimisation and logs them (Wine's HLSL compiler is slow);
`THERMOHAMMER_MF_SOFTWARE=1` keeps Media Foundation off Direct3D (Wine). Wine has no WebView2, DirectML or hardware
codecs: those parts need a real PC.

With a window: `--autoBenchmark [--only gpu,ux,...] [--stay]`, `--autoStress`, `--screenshot <png> --after 8,40,75 [--tab leaderboard]`
(`--screenshot` renders the WPF tree, so WebView2 and other native surfaces come out black: for those, capture the desktop).
`--screenshot <folder> --pictures all` (or names, `--pictures home,result-below,rankings`) draws the app's screens with made-up runs, one
`<name>.png` each, and quits (`UI/PictureMode.cs`). It prints a `FAULT` line for every text under 4.5:1 (3:1 from 24 up) against the pixels
behind it and for every text its place cuts off. Nothing is measured, saved or sent.

The look: light ground, white cards, ink buttons, green for "good" and "go", orange only for heat; Geist throughout. The tokens are in
`UI/Forge.cs` and `UI/Design.cs` (`D`), the shadows in `UI/Soft.cs`. The live test stage, Present and the shared picture stay dark and take
their colours from `Stage` and `RampStage` in `UI/Forge.cs`, never from `D`.
`ThermoHammer.exe thermohammer://challenge/<run id>` is what Windows runs for a challenge link (the packaged app registers the scheme):
with the app already open, the link goes to that window (`SingleInstance.cs`) and the second process quits.
