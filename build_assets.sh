#!/usr/bin/env bash
# build_assets.sh — prepare web-optimized media for the portfolio site from the
# motion-retargeting repo outputs. Idempotent: skips clip outputs that already
# exist; the reel is always refreshed because the reel is rebuilt in place.
#   videos : 1600px wide, crf 24, faststart, no audio  -> assets/video/
#   posters: representative JPEG frame per clip        -> assets/poster/
#   plots  : per-clip tracking-error PNG, copied       -> assets/plots/
#
# Both stages are handled: <clip>.mp4 (Stage 1 IK) and <clip>_gmr.mp4 (Stage 2),
# plus the Stage 3 physics-tracking assets from projects/g1-physics-tracking,
# the two sim-demo captures, and three clean Figure-style hero loops derived
# from those assets (title/footer cards cut so the first frame is footage).
set -euo pipefail

SRC="$(cd "$HOME/ben_robotics/projects/humanoid-motion-retargeting/output" 2>/dev/null && pwd || true)"
SRC2="$(cd "$HOME/ben_robotics/projects/g1-physics-tracking/output" && pwd)"
MM_SRC="$HOME/ben_robotics/experiments/place-v1-ui-demo-v12-20261129/demo_v12_ui.mp4"
SITE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
A="$SITE/assets"
mkdir -p "$A/video" "$A/poster" "$A/plots"

encode() { # encode <input mp4> <asset basename> <poster fraction>
  local in="$1" base="$2" ss="$3" dur
  [ -s "$in" ] || { echo "MISSING $in" >&2; exit 1; }
  if [ ! -s "$A/video/$base.mp4" ]; then
    ffmpeg -y -v error -nostdin -i "$in" -vf "scale=1600:-2" \
      -c:v libx264 -preset medium -crf 24 -an -movflags +faststart \
      "$A/video/$base.mp4"
    echo "video: $base ($(du -h "$A/video/$base.mp4" | cut -f1))"
  fi
  if [ ! -s "$A/poster/$base.jpg" ]; then
    dur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$in")
    ffmpeg -y -v error -nostdin -ss "$(python3 -c "print(round(float('$dur')*float('$ss'),2))")" \
      -i "$in" -frames:v 1 -q:v 4 "$A/poster/$base.jpg"
    echo "poster: $base"
  fi
}

# The original motion-retargeting output tree is no longer present on this
# workstation. Keep its checked-in web assets, and rebuild that section only
# when the source tree is restored.
if [ -n "$SRC" ]; then
  # clip | poster fraction (same frame of the motion used for both stages)
  while read -r clip ss; do
    [ -z "$clip" ] && continue
    encode "$SRC/$clip/${clip}_retargeted.mp4" "$clip" "$ss"
    encode "$SRC/gmr/$clip/${clip}_gmr.mp4" "${clip}_gmr" "$ss"
    [ -s "$SRC/$clip/${clip}_tracking_error.png" ] && \
      cp -f "$SRC/$clip/${clip}_tracking_error.png" "$A/plots/$clip.png"
  done <<'CLIPS'
walk 0.5
walk_multi 0.62
dance 0.5
box 0.45
kick 0.86
jump 0.42
CLIPS

  # reel — always refresh (the split reel replaced the stage-1-only one)
  cp -f "$SRC/demo_reel.mp4" "$A/video/reel.mp4"
  ffmpeg -y -v error -nostdin -ss 10 -i "$SRC/demo_reel.mp4" -frames:v 1 -q:v 4 "$A/poster/reel.jpg"
  echo "reel: refreshed ($(du -h "$A/video/reel.mp4" | cut -f1)) + poster"
else
  echo "SKIP legacy motion-retargeting sources: $HOME/ben_robotics/projects/humanoid-motion-retargeting/output"
fi

# --- Stage 3: physics tracking (projects/g1-physics-tracking) ----------------
# Two-pane renders get a caption burned into each pane (top-left) so the
# viewer always knows which side is which. Labels live HERE, not in the repo
# outputs — the raw artifacts stay unannotated.
FONT=/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf

# encode_sbs <in> <base> <poster-frac> <left-label> <right-label>
encode_sbs() { # 1600x450 two-pane video -> caption per pane + encode + poster
  local in="$1" base="$2" ss="$3" lt="$4" rt="$5"
  [ -s "$in" ] || { echo "MISSING $in" >&2; exit 1; }
  if [ ! -s "$A/video/$base.mp4" ]; then
    ffmpeg -y -v error -nostdin -i "$in" -vf "scale=1600:-2,\
drawtext=fontfile=$FONT:text='$lt':fontsize=26:fontcolor=white:box=1:boxcolor=0x1c1b19@0.62:boxborderw=10:x=24:y=20,\
drawtext=fontfile=$FONT:text='$rt':fontsize=26:fontcolor=white:box=1:boxcolor=0x1c1b19@0.62:boxborderw=10:x=824:y=20" \
      -c:v libx264 -preset medium -crf 24 -an -movflags +faststart \
      "$A/video/$base.mp4"
    echo "video: $base ($(du -h "$A/video/$base.mp4" | cut -f1))"
  fi
  if [ ! -s "$A/poster/$base.jpg" ]; then
    ffmpeg -y -v error -nostdin -ss "$ss" -i "$A/video/$base.mp4" \
      -frames:v 1 -q:v 4 "$A/poster/$base.jpg"
    echo "poster: $base"
  fi
}

# track_box_full : the FULL 46.6 s / 1399-frame box run, never falls (hero clip)
# track_box      : 20 s cut (t=13-33 s, deepest squat), left = Stage 1 IK ref
# track_box_gmr  : same clip + window, left = Stage 2 GMR ref instead
# track_walk     : 15 s walking incl. real footsteps (450/688 frames)
# track_terminal : real terminal capture of the live fresh-BVH retargeting
# bball_gmr      : the fresh CMU 13_29 basketball clip retargeted by the live run,
#                  rendered human | G1
while read -r in base ss; do
  [ -z "$in" ] && continue
  case "$base" in
    track_box_full|track_box|track_walk)
      encode_sbs "$SRC2/$in" "$base" "$ss" \
        "IK retargeted reference" "IK → MuJoCo physics · torque PD" ;;
    track_box_gmr)
      encode_sbs "$SRC2/$in" "$base" "$ss" \
        "GMR retargeted reference" "GMR → MuJoCo physics · torque PD" ;;
    bball_gmr)
      encode_sbs "$SRC2/$in" "$base" "$ss" \
        "CMU human (BVH)" "Unitree G1 · retargeted" ;;
    *) encode "$SRC2/$in" "$base" "$ss" ;;
  esac
done <<'PHYSICS'
box_full_sbs.mp4        track_box_full 0.45
box_20s_sbs.mp4         track_box      0.55
box_gmr_20s_sbs.mp4     track_box_gmr  0.55
walk_15s_sbs.mp4        track_walk     0.50
terminal_live.mp4       track_terminal 0.62
basketball_live_gmr.mp4 bball_gmr      0.30
PHYSICS

# --- Imitation-learning 3-pane (projects/g1-il-tracking) ---------------------
# The raw render is 2560x496 (three 853x480 panes + its own 16 px caption
# strip): crop the strip off, scale to 1600x300, burn the site's pane labels.
IL="$(cd "$HOME/ben_robotics/projects/g1-il-tracking/output" && pwd)"
encode_tri() { # <in> <base> <poster-ss>
  local in="$1" base="$2" ss="$3"
  [ -s "$in" ] || { echo "MISSING $in" >&2; return 0; }
  if [ ! -s "$A/video/$base.mp4" ]; then
    ffmpeg -y -v error -nostdin -i "$in" -vf "crop=2560:480:0:0,\
scale=1600:300:flags=lanczos,\
drawtext=fontfile=$FONT:text='GMR reference':fontsize=18:fontcolor=white:box=1:boxcolor=0x1c1b19@0.62:boxborderw=8:x=16:y=16,\
drawtext=fontfile=$FONT:text='teacher · 500 Hz PD':fontsize=18:fontcolor=white:box=1:boxcolor=0x1c1b19@0.62:boxborderw=8:x=549:y=16,\
drawtext=fontfile=$FONT:text='neural policy @ 50 Hz, dq=0':fontsize=18:fontcolor=white:box=1:boxcolor=0x1c1b19@0.62:boxborderw=8:x=1082:y=16" \
      -c:v libx264 -preset medium -crf 24 -an -movflags +faststart \
      "$A/video/$base.mp4"
    echo "video: $base ($(du -h "$A/video/$base.mp4" | cut -f1))"
  fi
  if [ ! -s "$A/poster/$base.jpg" ]; then
    ffmpeg -y -v error -nostdin -ss "$ss" -i "$A/video/$base.mp4" \
      -frames:v 1 -q:v 3 "$A/poster/$base.jpg"
    echo "poster: $base"
  fi
}
encode_tri "$IL/box_gmr_3pane.mp4" track_il_box 20

# Hero for the imitation-learning project: one robot pane, 16:9.
# Default vf = old three-pane capture; the box_gmr 30k call below overrides it.
encode_hero_il() { # <in> [vf] [poster-t]
  local in="$1" out="$A/video/hero_il30k.mp4"
  local vf="${2:-crop=853:480:1706:0,scale=1280:720:flags=lanczos}"
  local pt="${3:-20}"
  [ -s "$in" ] || { echo "MISSING $in" >&2; return 0; }
  if [ ! -s "$out" ]; then
    ffmpeg -y -v error -nostdin -i "$in" -vf "$vf" \
      -c:v libx264 -preset medium -crf 24 -an -movflags +faststart "$out"
    echo "video: hero_il30k ($(du -h "$out" | cut -f1))"
  fi
  if [ ! -s "$A/poster/hero_il30k.jpg" ]; then
    ffmpeg -y -v error -nostdin -ss "$pt" -i "$out" -frames:v 1 -q:v 3 \
      "$A/poster/hero_il30k.jpg"
    echo "poster: hero_il30k"
  fi
}

# --- GMR-reference 30k RL policy demos (reference | policy, one frame) ------
# Source: g1-il-tracking/output/videos/*_sbs.mp4 — 1920x1080, 50 fps, 10 s,
# with labels burned into the top strip. Downscale only; never crop.
VIDEOS="$(cd "$HOME/ben_robotics/projects/g1-il-tracking/output/videos" 2>/dev/null && pwd || true)"
if [ -n "$VIDEOS" ]; then
  while read -r base ss; do
    [ -z "$base" ] && continue
    if [ ! -s "$A/video/$base.mp4" ]; then
      ffmpeg -y -v error -nostdin -i "$VIDEOS/$base.mp4" -vf "scale=1600:-2" \
        -c:v libx264 -preset medium -crf 24 -an -movflags +faststart \
        "$A/video/$base.mp4"
      echo "video: $base ($(du -h "$A/video/$base.mp4" | cut -f1))"
    fi
    if [ ! -s "$A/poster/$base.jpg" ]; then
      ffmpeg -y -v error -nostdin -ss "$ss" -i "$A/video/$base.mp4" \
        -frames:v 1 -q:v 4 "$A/poster/$base.jpg"
      echo "poster: $base"
    fi
  done <<'SBSDEMOS'
g1_boxgmr30k_sbs 5
g1_walkgmr30k_onnx_sbs 5
SBSDEMOS
fi

# IL hero: box_gmr 30k policy pane only. The source pane is taller than 16:9,
# so scale to 720p height and pad the sides instead of cutting off the feet.
encode_hero_il "$A/video/g1_boxgmr30k_sbs.mp4" \
  "crop=800:900:800:0,scale=640:720:flags=lanczos,pad=1280:720:320:0:black" 5

# --- Sim-demo captures (experiments/captures-2026-11-15) ---------------------
# Produced clips already carry title/verdict cards + 1.5x speed, so these are
# straight transcodes; never upscale (native width kept), crf 24, faststart.
#   ur5e_pick_place : MoveIt 2 UR5e pick-and-place, Gazebo GUI, VERDICT: PASS
#   nav2_waypoints  : TurtleBot3 Nav2 5-waypoint mission, RViz, 5/5 reached
CAPS="$(cd "$HOME/ben_robotics/experiments/captures-2026-11-15" && pwd)"
while read -r in base ss; do
  [ -z "$in" ] && continue
  if [ ! -s "$A/video/$base.mp4" ]; then
    ffmpeg -y -v error -nostdin -i "$CAPS/$in" -vf "scale='min(1600\,iw)':-2" \
      -c:v libx264 -preset medium -crf 24 -an -movflags +faststart \
      "$A/video/$base.mp4"
    echo "video: $base ($(du -h "$A/video/$base.mp4" | cut -f1))"
  fi
  if [ ! -s "$A/poster/$base.jpg" ]; then
    ffmpeg -y -v error -nostdin -ss "$ss" -i "$CAPS/$in" -frames:v 1 -q:v 4 "$A/poster/$base.jpg"
    echo "poster: $base"
  fi
done <<'SIMDEMOS'
ur5e_moveit_pick_place_sim.mp4 ur5e_pick_place 0.45
turtlebot3_nav2_waypoints_sim.mp4 nav2_waypoints 0.50
SIMDEMOS

# --- Mobile manipulation: UI-operated simulated pick + place ----------------
# The source is a 1920x1080 desktop recording. Two windows matter: the MuJoCo
# 3D view and the browser page. mm_pair puts them side by side and drops the
# rest (dock, clock, window tabs, address bar, the console's breadcrumb row).
# The window layout is fixed across the recording (checked at 10, 70 and 130
# s). Native width, 408 + 918 px, so nothing is upscaled.
#   mm_pair <start s> <dur s> <height px> <filters after the pair> <out mp4>
mm_pair() {
  [ -s "$MM_SRC" ] || { echo "MISSING $MM_SRC" >&2; return 0; }
  [ -s "$5" ] && return 0
  ffmpeg -y -v error -nostdin -ss "$1" -t "$2" -i "$MM_SRC" -filter_complex "\
[0:v]crop=408:$3:338:168[l];[0:v]crop=918:$3:976:168[r];[l][r]hstack=inputs=2$4" \
    -c:v libx264 -preset medium -crf 24 -an -movflags +faststart "$5"
  echo "video: $(basename "$5") ($(du -h "$5" | cut -f1))"
}
# The full recording, 143.5 s, labelled top left: in full screen a viewer no
# longer sees the caption under the video, and the player's own controls cover
# the bottom of the clip whenever it is paused.
mm_pair 0 143.5 890 ",drawtext=fontfile=$FONT:text='MuJoCo · simulated':fontsize=22:fontcolor=white:box=1:boxcolor=0x1c1b19@0.62:boxborderw=8:x=16:y=16" \
  "$A/video/mobile_manipulation_demo.mp4"
[ -s "$A/poster/mobile_manipulation_demo.jpg" ] || \
  ffmpeg -y -v error -nostdin -ss 47.4 -i "$A/video/mobile_manipulation_demo.mp4" \
    -frames:v 1 -q:v 4 "$A/poster/mobile_manipulation_demo.jpg"
# Hero: the arm reaches and takes the object at 27 to 32 s of the recording.
# A stage hero shows its clip from the top of the screen, under the fixed nav
# (98 px), and the hub card's kicker line reaches the clip's bottom left. So
# the hero takes black above and below and no label (2026-12-05: the label sat
# under the nav, then on the kicker). Height 560 keeps the sidebar, the graph
# and the arm. On a 900 px tall screen the clip is 558 px tall: the footage
# runs from 87 to 486 px, the hub kicker sits at 540 px.
mm_pair 25 12 560 ",pad=1326:780:0:120:black" "$A/video/mobile_manipulation_hero.mp4"
[ -s "$A/poster/mobile_manipulation_hero.jpg" ] || \
  ffmpeg -y -v error -nostdin -ss 4 -i "$A/video/mobile_manipulation_hero.mp4" \
    -frames:v 1 -q:v 3 "$A/poster/mobile_manipulation_hero.jpg"

# --- SIU jump: offscreen renders of the reference and the policy --------------
# Both renders open with a title band (clip name, run name, seed, timer) in
# their top 128 of 960 px. Crop the band: it is method detail, and under the
# site's fixed nav it could not be read. The reference is 800x480, so the same
# fraction applies and the two videos on the page keep one height. On
# 2026-12-05 both checked-in assets were recut with this crop.
#   siu_cut <master mp4> <base>    re-encodes when the master is newer
SIU_DIR="$HOME/ben_robotics/experiments/mini-pi-plus-siu-runup-2026-11-26"
SIU_BAND="crop=iw:ih-2*trunc(ih*0.13334/2):0:ih-2*trunc(ih*0.13334/2)"
siu_cut() {
  local src="$1" base="$2"
  [ -s "$src" ] || { echo "SKIP $base: master not found" >&2; return 0; }
  if [ ! -s "$A/video/$base.mp4" ] || [ "$src" -nt "$A/video/$base.mp4" ]; then
    ffmpeg -y -v error -nostdin -i "$src" \
      -vf "scale='min(1600\,iw)':-2,$SIU_BAND,setsar=1" \
      -c:v libx264 -preset medium -crf 24 -an -movflags +faststart \
      "$A/video/$base.mp4"
    echo "video: $base ($(du -h "$A/video/$base.mp4" | cut -f1))"
  fi
  if [ ! -s "$A/poster/$base.jpg" ] || \
     [ "$A/video/$base.mp4" -nt "$A/poster/$base.jpg" ]; then
    ffmpeg -y -v error -nostdin -ss 3.4 -i "$A/video/$base.mp4" \
      -frames:v 1 -q:v 3 "$A/poster/$base.jpg"
    echo "poster: $base"
  fi
}
siu_cut "$SIU_DIR/runup_siu_final_hd.mp4" siu_policy
siu_cut "$SIU_DIR/runup_siu_preview.mp4" siu_reference

# --- Figure-style hero loops (clean, title-card-free) ------------------------
# Short muted loops for the opening hero and the project hero sections. Each is
# cut from an asset already produced above (or from the P0.8 showcase capture)
# so the burned-in title / footer cards never appear on screen.
hero() { # hero <in> <base> <start> <dur> <poster-t> [vf] [crf]
  local in="$1" base="$2" ss="$3" dur="$4" pt="$5" vf="${6:-}" crf="${7:-24}"
  [ -s "$in" ] || { echo "MISSING hero source $in" >&2; return 0; }
  if [ ! -s "$A/video/$base.mp4" ]; then
    if [ -n "$vf" ]; then
      ffmpeg -y -v error -nostdin -ss "$ss" -t "$dur" -i "$in" -vf "$vf" \
        -c:v libx264 -preset medium -crf "$crf" -an -movflags +faststart \
        "$A/video/$base.mp4"
    else
      ffmpeg -y -v error -nostdin -ss "$ss" -t "$dur" -i "$in" \
        -c:v libx264 -preset medium -crf "$crf" -an -movflags +faststart \
        "$A/video/$base.mp4"
    fi
    echo "hero video: $base ($(du -h "$A/video/$base.mp4" | cut -f1))"
  fi
  if [ ! -s "$A/poster/$base.jpg" ]; then
    ffmpeg -y -v error -nostdin -ss "$pt" -i "$A/video/$base.mp4" \
      -frames:v 1 -q:v 3 "$A/poster/$base.jpg"
    echo "hero poster: $base"
  fi
}

P08="$(cd "$HOME/ben_robotics/model-validation/turtlebot3-p02/video" 2>/dev/null && pwd || true)"
if [ -n "$P08" ] && [ -s "$P08/p08_slam_showcase.mp4" ] && \
   [ ! -s "$A/video/p08_slam_showcase.mp4" ]; then
  cp -f "$P08/p08_slam_showcase.mp4" "$A/video/p08_slam_showcase.mp4"
fi
# P0.8 showcase carries a title card and a persistent footer caption: crop the
# middle 560 px band and pad it back to 1280x720 so only the cloud shows.
hero "$A/video/p08_slam_showcase.mp4" hero_cloud 10 16 5 \
  "crop=1280:560:0:88,pad=1280:720:0:88:black" 27
# Longer clean cut for the mobile-robot detail page (same crop, no title cards).
hero "$A/video/p08_slam_showcase.mp4" cloud_full 10 25 8 \
  "crop=1280:560:0:88,pad=1280:720:0:88:black" 24
# Split IK-vs-GMR reel: skip the 4 s title card, keep the comparison footage.
hero "$A/video/reel.mp4" hero_retarget 4 40 6
# UR5e capstone: skip the 4 s title card, keep the sense-plan-grasp-place run.
hero "$A/video/ur5e_pick_place.mp4" hero_arm 4 60 20

# --- Width cap: nothing wider than 1600 px ------------------------------------
# Downscales what is wider and leaves the rest alone, so it runs every time.
# It covers the reel (copied from its source above) and the hand-made heroes
# that have no recipe here: hero_boxgmr30k, hero_ba, hero_anchor.
# 2026-12-05: reel, hero_retarget and hero_boxgmr30k were 1920 px.
for f in "$A"/video/*.mp4; do
  w="$(ffprobe -v error -select_streams v:0 -show_entries stream=width -of csv=p=0 "$f" || true)"
  [ -n "$w" ] && [ "$w" -gt 1600 ] || continue
  ffmpeg -y -v error -nostdin -i "$f" -vf "scale=1600:-2" -c:v libx264 -preset medium \
    -crf 24 -an -movflags +faststart "${f%.mp4}.tmp.mp4"
  mv -f "${f%.mp4}.tmp.mp4" "$f"
  echo "capped to 1600 px: video/$(basename "$f") (was $w)"
done
for f in "$A"/poster/*.jpg; do
  w="$(ffprobe -v error -select_streams v:0 -show_entries stream=width -of csv=p=0 "$f" || true)"
  [ -n "$w" ] && [ "$w" -gt 1600 ] || continue
  ffmpeg -y -v error -nostdin -i "$f" -vf "scale=1600:-2" -q:v 3 "${f%.jpg}.tmp.jpg"
  mv -f "${f%.jpg}.tmp.jpg" "$f"
  echo "capped to 1600 px: poster/$(basename "$f") (was $w)"
done

echo "--- totals ---"
du -sh "$A/video" "$A/poster" "$A/plots"
