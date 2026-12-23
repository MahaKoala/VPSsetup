---
name: motion-stack-picker
description: Choose an open-source animation stack across five tracks and twenty-five libraries. Use when the user asks which motion, video, canvas, 3D, or game library to pick. Reference guidance only; do not vendor those libraries.
license: repo
---

# Motion stack picker

Help the operator choose a motion stack. This skill is reference guidance. Do not download, vendor, or install the libraries below unless the user asks for a project change and names the library.

## How to choose

1. Name the output: a rendered video, a web UI transition, a 2D canvas scene, a 3D scene, or a game loop.
2. Name the host: browser, Node, Python, a game engine, or a DCC tool.
3. Prefer the smallest library that matches that output and host.
4. Keep one primary library. Add a second only when the first cannot cover a required output.
5. If the work needs Google Stitch, say that runtime use needs the Stitch MCP server and an API key. This guide does not configure that server.

## Track 01 — Code-to-video

Use when the deliverable is a video, GIF, or timeline render.

| Library | Prefer when |
|---|---|
| Manim | Math, diagrams, or narrated explainers rendered from Python |
| Motion Canvas | Scripted 2D motion graphics in TypeScript |
| Remotion | React compositions rendered to video |
| Lottie Web | Play an existing Lottie/Bodymovin JSON in a page |
| gifenc | Encode frames to GIF in JavaScript |

## Track 02 — Web/UI motion

Use when the deliverable is interface motion, scroll, or layout animation.

| Library | Prefer when |
|---|---|
| Anime.js | Lightweight DOM, SVG, or JS timeline animation |
| Motion | Modern JS/React animation with a small API |
| react-spring | Physics-based React animation |
| Lenis | Smooth scrolling |
| Ola | Simple value interpolation |

## Track 03 — 2D canvas

Use when the deliverable is a 2D canvas, scene graph, or drawing surface.

| Library | Prefer when |
|---|---|
| PixiJS | Fast 2D WebGL/WebGPU rendering |
| Fabric.js | Interactive canvas objects and editors |
| p5.js | Creative coding sketches |
| Konva | 2D canvas scene graph, often with React |
| Two.js | Renderer-agnostic 2D drawing |

## Track 04 — 3D web and engines

Use when the deliverable is a 3D scene, product view, or engine project.

| Library | Prefer when |
|---|---|
| Godot | Open-source game engine projects |
| Three.js | Browser 3D with a direct scene API |
| React Three Fiber | Three.js scenes declared in React |
| Babylon.js | Full-featured browser 3D engine |
| Blender | Authoring, modeling, and offline 3D production |

## Track 05 — Games, 3D HTML, particles

Use when the deliverable is a game loop, HTML game, tween, or particle system.

| Library | Prefer when |
|---|---|
| Phaser | 2D browser games |
| TweenJS | Tween timelines, often with canvas libraries |
| Proton | Particle systems |
| Shifty | Framework-agnostic tweening |
| Lume | 3D HTML/CSS scenes |

## Answer shape

- State the chosen track and library first.
- Give one sentence on why it fits the output and host.
- Name one fallback from the same track.
- List the libraries you rejected only when the user asked for a comparison.
