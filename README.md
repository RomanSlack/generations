<p align="center">
  <a href="assets/readme/film.mp4"><img src="assets/readme/hero.gif" width="100%" alt="A glowing orange starburst over a black and white mountain charges up, then detonates and turns the whole sky orange"></a>
</p>

<h1 align="center">GÉNÉRATIONS</h1>

<p align="center">
  <b>A mountain at war, cut to 154 BPM.</b><br>
  Every frame is math. No footage, no 3D models, no AI video.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Rust-0b0b0a?style=for-the-badge&logo=rust&logoColor=faf9f5" alt="Rust">
  <img src="https://img.shields.io/badge/wgpu_%2B_WGSL-0b0b0a?style=for-the-badge&logo=webgpu&logoColor=faf9f5" alt="wgpu and WGSL">
  <img src="https://img.shields.io/badge/1080p-60_FPS-d97757?style=for-the-badge&labelColor=0b0b0a" alt="1080p at 60 fps">
  <img src="https://img.shields.io/badge/25s_film-renders_in_10s-d97757?style=for-the-badge&labelColor=0b0b0a" alt="25 second film renders in 10 seconds">
</p>

<p align="center">
  <a href="assets/readme/film.mp4"><b>▶ Watch the film with sound</b></a>
  &nbsp;·&nbsp; <a href="#the-film">Storyboard</a>
  &nbsp;·&nbsp; <a href="#run-it">Run it</a>
  &nbsp;·&nbsp; <a href="#make-your-own">Make your own</a>
  &nbsp;·&nbsp; <a href="PROMPTS.md">The prompts</a>
</p>

> [!WARNING]
> The film contains intense flashing, including a full-screen whiteout. The clips on this page flash too.

## The film

<table>
  <tr>
    <td width="50%" valign="top"><img src="assets/readme/01-artillery.gif" width="100%" alt="Artillery flashes light up the mountain"><br><b>01 · Artillery</b><br>Total darkness. Each beat is a shell that shows you the mountain.</td>
    <td width="50%" valign="top"><img src="assets/readme/02-recon.gif" width="100%" alt="Topographic map with orange strikes"><br><b>02 · Recon</b><br>The same mountain as a live contour map. Strikes land on the beat.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="assets/readme/03-barrage.gif" width="100%" alt="Explosions, tracers and searchlights"><br><b>03 · Barrage</b><br>A new camera every beat, with tracers, smoke and searchlights.</td>
    <td width="50%" valign="top"><img src="assets/readme/04-flashbang.gif" width="100%" alt="A flashbang tumbles toward the lens"><br><b>04 · Flashbang</b><br>The pulse cuts out. Something is tumbling toward you.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="assets/readme/05-shellshock.gif" width="100%" alt="The starburst burned into blurred double vision"><br><b>05 · Shell shock</b><br>Double vision, falling ash, and the starburst burned into your eye.</td>
    <td width="50%" valign="top"><img src="assets/readme/06-detonation.gif" width="100%" alt="The starburst detonates and the sky turns orange"><br><b>06 · Detonation</b><br>The sky stays black and white for 24 seconds. Then the drop.</td>
  </tr>
</table>

<img src="assets/readme/timeline.svg" width="100%" alt="Waveform of the 25 seconds with every shot and hit marked">

## How it works

<img src="assets/readme/pipeline.svg" width="100%" alt="Song, audio analysis, GPU shaders, hardware encoder, all driven by timeline.json">

- **It hears the song.** Bass, mids, highs and hit strength are measured for every frame and handed to every shader.
- **It thinks in beats.** Shots start and end on beat numbers, so a cut can't drift off the music.
- **The mountain is one function.** Terrain, shadows, smoke, the grenade and the 3D starburst are all ray marched live.
- **The camera takes the hits.** Each beat kicks it and it rings out before the next one. The silences stay calm on purpose.

## Run it

You need Rust, `ffmpeg`, and an NVIDIA GPU with Vulkan (it encodes with NVENC). Built and tested on Linux.

```sh
# 1. bring the music (not included in this repo)
mkdir -p audio && ffmpeg -i your-copy.mp3 audio/generations.wav

# 2. render the film
./render.sh
```

| I want to... | Command |
|---|---|
| Work on one moment | `./render.sh --from 11 --to 13` |
| Get a fast draft | `./render.sh --size 960x540` |
| Go vertical | `./render.sh --size 1080x1920` |
| Name the output | `./render.sh --out out/final.mp4` |
| Render the color study | `./render.sh timelines/colors.json` |

## Make your own

A film is a list of shots. Edit the JSON or a shader and render again. Nothing to recompile.

```jsonc
{
  "from": 48, "to": 60,                      // beats, not seconds
  "shader": "war",                           // shaders/war.wgsl
  "colors": ["#0b0b0a", "#faf9f5", "#d97757", "#faf9f5", "#d97757"],
  "params": [7, 0, 0, 0],                    // shot 7: the climb
  "fx": [0.45, 0.01, 0, 0.18],               // trails, trail zoom, color split, glow
  "images": ["assets/claude_sdf.png"]        // up to 4 per shot
}
```

<table>
  <tr>
    <td width="50%"><img src="assets/readme/colors.gif" width="100%" alt="Neon color study with bars, starburst and liquid"></td>
    <td width="50%" valign="top">
      <b>Same engine, different world.</b><br><br>
      <code>timelines/colors.json</code> is the first study: neon rings, bars, acid liquid and a checker tunnel on the same 25 seconds.<br><br>
      A new look is one file with one function:<br>
      <code>fn scene(uv: vec2f) -> vec3f</code>
    </td>
  </tr>
</table>

## What's inside

| Folder | What it does |
|---|---|
| [`engine/`](engine) | The renderer, a single Rust file |
| [`shaders/`](shaders) | The looks. [`war.wgsl`](shaders/war.wgsl) is the film |
| [`timelines/`](timelines) | The edits, in beats |
| [`scripts/`](scripts) | Beat grid finder, logo baker, shake checker |
| [`assets/`](assets) | Logo files and everything on this page |
| [`PROMPTS.md`](PROMPTS.md) | The seven messages that made all of this |

---

<p align="center">
  <sub>Music: <i>Générations</i> by Sköne. All rights belong to the artist.</sub><br>
  <sub>Unofficial fan work, not affiliated with or endorsed by Anthropic. The Claude logo belongs to Anthropic.</sub><br>
  <sub>Render time measured on an RTX 4070 SUPER.</sub>
</p>
