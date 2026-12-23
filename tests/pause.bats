#!/usr/bin/env bats
# macarchy-pause, and the commands that must not start a paused service.

setup() {
  load helpers
  common_setup
}

pause() { run "$REPO/home/.config/macarchy/bin/macarchy-pause" "$@"; }

@test "pause stops all four and names the way back" {
  pause
  [ "$status" -eq 0 ]
  for want in "yabai --stop-service" "skhd --stop-service" "brew services stop sketchybar" "brew services stop borders"; do
    grep -qx -- "$want" "$STUB_LOG"
  done
  [[ ${lines[${#lines[@]} - 1]} == *"macarchy-pause --resume"* ]]
}

@test "--wm leaves the bar and borders alone" {
  pause --wm
  [ "$status" -eq 0 ]
  grep -qx "yabai --stop-service" "$STUB_LOG"
  grep -qx "skhd --stop-service" "$STUB_LOG"
  run ! grep -qE "^(brew|pkill)" "$STUB_LOG"
}

@test "--resume starts only installed components" {
  write_config "themes wm borders"
  pause --resume
  [ "$status" -eq 0 ]
  grep -qx "yabai --start-service" "$STUB_LOG"
  grep -qx "skhd --start-service" "$STUB_LOG"
  grep -qx "brew services start borders" "$STUB_LOG"
  run ! grep -qE "sketchybar|pkill" "$STUB_LOG"
}

@test "a failed stop is reported and the rest still stop" {
  stub yabai "exit 1"
  stub pgrep '[ "${@: -1}" = yabai ]'
  pause
  [ "$status" -eq 1 ]
  [[ $output == *"yabai"*"FAILED: yabai --stop-service"* ]]
  grep -qx "skhd --stop-service" "$STUB_LOG"
}

@test "pausing twice is fine: stopping a stopped service is not a failure" {
  stub yabai "exit 1"
  pause
  [ "$status" -eq 0 ]
}

@test "the theme hook does not start borders when none is running" {
  ACCENT=ffffff MUTED=000000 run "$REPO/home/.config/theme/hooks/borders"
  [ "$status" -eq 0 ]
  run ! grep -q "^borders" "$STUB_LOG"
  stub pgrep "exit 0"
  ACCENT=ffffff MUTED=000000 run "$REPO/home/.config/theme/hooks/borders"
  grep -q "^borders active_color=0xffffffff" "$STUB_LOG"
}

@test "update reloads changed services only when they are running" {
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  up="$BATS_TEST_TMPDIR/up" co="$BATS_TEST_TMPDIR/co"
  mkdir "$up"
  (cd "$REPO" && git ls-files -co --exclude-standard -z | xargs -0 tar cf -) | (cd "$up" && tar xf -)
  git -C "$up" init -q
  git -C "$up" add -A
  git -C "$up" commit -qm one
  git clone -q "$up" "$co"
  write_config "themes wm bar borders"
  change() {
    for f in yabai/yabairc skhd/skhdrc borders/bordersrc sketchybar/sketchybarrc; do echo "# $1" >>"$up/home/.config/$f"; done
    git -C "$up" commit -qam "$1"
    : >"$STUB_LOG"
    run "$co/home/.config/macarchy/bin/macarchy-update"
    [ "$status" -eq 0 ]
  }
  change two
  run ! grep -qE "restart|reload" "$STUB_LOG"
  stub pgrep "exit 0"
  change three
  for want in "yabai --restart-service" "brew services restart borders" "skhd --reload" "sketchybar --reload"; do
    grep -qx -- "$want" "$STUB_LOG"
  done
}
