#!/bin/sh
# ./render.sh [timelines/war.json] [--from SEC] [--to SEC] [--size 1080x1920] [--out out/film.mp4]
cd "$(dirname "$0")" && mkdir -p out && cargo build -q --release --manifest-path engine/Cargo.toml && exec engine/target/release/vj "$@"
