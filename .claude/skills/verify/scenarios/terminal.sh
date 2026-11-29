# Drives the terminals: a chat out of sight takes the width of the one on
# screen, and the project shell gets the wheel on the alternate screen, the
# primary selection on a middle click, what a program puts on the clipboard,
# and F2, which a chat's terminal still renames with.
# Covers: resizing the CLIs of chats out of sight, alternate scroll, middle
# click paste, OSC 52 clipboard writes, F2 in the shell and in a chat.

project="$AHV_WORK/project"
seed_project "$project"

# keys.sh N FILE: the next N bytes typed, as od shows them, into FILE.
cat >"$AHV_WORK/keys.sh" <<'EOF'
stty raw -echo
head -c "$1" | od -An -c | tr -d ' \n' >"$2.part"
stty sane
mv "$2.part" "$2"
EOF
# alt.sh FILE: keys.sh 3 FILE on the alternate screen.
cat >"$AHV_WORK/alt.sh" <<EOF
printf '\033[?1049h'
sh $AHV_WORK/keys.sh 3 "\$1"
printf '\033[?1049l'
EOF
# copy.sh c|p TEXT: puts TEXT on the clipboard or the primary selection
# with OSC 52.
cat >"$AHV_WORK/copy.sh" <<'EOF'
printf '\033]52;%s;%s\007' "$1" "$(printf %s "$2" | base64)"
EOF

cols_of() { grep -E "^size claude pid=$1 " "$CLI_LOG" | tail -1 | sed -nE 's/.* cols=([0-9]+).*/\1/p'; }
sized() { [ -n "$(cols_of "$1")" ]; }
claudes() { [ "$(cli_count claude)" -ge "$1" ]; }

app_start
key ctrl+1

# Two Claude chats; the second one shows.
key ctrl+shift+n
key Return
wait_until 15 "claude to start" claudes 1
first=$(field pid "$(cli_started claude)")
key ctrl+shift+n
key Return
wait_until 15 "a second claude to start" claudes 2
second=$(field pid "$(cli_started claude)")
wait_until 10 "the shown chat's width" sized "$second"
wide=$(cols_of "$second")
shot two-chats

# A narrower window narrows the chat out of sight too.
xdotool windowstate --remove MAXIMIZED_VERT "$WIN"
xdotool windowstate --remove MAXIMIZED_HORZ "$WIN"
xdotool windowsize "$WIN" 900 700
narrower() { [ "$(cols_of "$second")" -lt "$wide" ]; }
wait_until 10 "the shown chat to narrow" narrower
same_width() { [ "$(cols_of "$first")" = "$(cols_of "$second")" ]; }
wait_until 10 "the chat out of sight to take the shown one's width" same_width
log "widths: $wide, then $(cols_of "$second") for both"
shot narrowed
xdotool windowstate --add MAXIMIZED_VERT "$WIN"
xdotool windowstate --add MAXIMIZED_HORZ "$WIN"
sleep 1

# The project shell.
key ctrl+grave
type_text "touch $AHV_WORK/shell-up"
key Return
wait_until 10 "the shell" test -f "$AHV_WORK/shell-up"
shot shell

# F2 reaches the program in the shell instead of renaming the chat.
type_text "sh $AHV_WORK/keys.sh 3 $AHV_WORK/f2"
key Return
sleep 0.5
key F2
wait_until 5 "F2 to reach the shell" test -f "$AHV_WORK/f2"
assert_eq "$(cat "$AHV_WORK/f2")" "033OQ" "what F2 sent"

# What a program puts on the clipboard pastes back.
type_text "sh $AHV_WORK/copy.sh c osc-copied"
key Return
type_text "echo "
key ctrl+shift+v
type_text " >$AHV_WORK/osc"
key Return
wait_until 5 "the clipboard to paste back" grep -qx osc-copied "$AHV_WORK/osc"

# The wheel on the alternate screen sends arrow keys.
type_text "sh $AHV_WORK/alt.sh $AHV_WORK/wheel"
key Return
sleep 0.5
shot alternate
xdotool mousemove 700 720
sleep 0.3
xdotool click --repeat 3 --delay 100 5
wait_until 5 "the wheel to reach the program" test -f "$AHV_WORK/wheel"
assert_eq "$(cat "$AHV_WORK/wheel")" "033[B" "what the wheel sent"

# A middle click pastes the primary selection.
type_text "sh $AHV_WORK/copy.sh p mid-pasted"
key Return
type_text "sh $AHV_WORK/keys.sh 10 $AHV_WORK/middle"
key Return
sleep 0.5
xdotool mousemove 700 720
sleep 0.3
xdotool click 2
wait_until 5 "the middle click to paste" test -f "$AHV_WORK/middle"
assert_eq "$(cat "$AHV_WORK/middle")" "mid-pasted" "what the middle click pasted"
shot pasted

# An update a program holds the screen for (synchronized output) shows whole
# once it ends, and one it never ends shows after a second. A shot can't
# catch the hold itself, which the terminal's tests check.
cat >"$AHV_WORK/sync.sh" <<EOF
printf '\033[?2026h\033[2J\033[Hheld update, '
touch $AHV_WORK/sync-held
sleep 0.5
printf 'drawn whole\033[?2026l\r\n'
touch $AHV_WORK/sync-whole
EOF
type_text "sh $AHV_WORK/sync.sh"
key Return
wait_until 5 "the update to start" test -f "$AHV_WORK/sync-held"
wait_until 5 "the update to end" test -f "$AHV_WORK/sync-whole"
shot sync-whole
type_text "printf '\\033[?2026hnever ended'; touch $AHV_WORK/sync-never; sleep 3"
key Return
wait_until 5 "the endless update to start" test -f "$AHV_WORK/sync-never"
# Past the terminal's one second hold.
sleep 1.5
shot sync-never-shown

# F2 still renames from the chat's terminal.
click 700 200
key F2
shot rename
type_text "Renamed with F2"
key Return
renamed() { [ "$(sql "SELECT COUNT(*) FROM chats WHERE title = 'Renamed with F2'")" = 1 ]; }
wait_until 5 "F2 to rename the chat" renamed
grep -q "^input claude .*OQ" "$CLI_LOG" && fail "F2 reached the chat's CLI"
shot renamed

if grep -q panicked "$AHV_OUT/app.log"; then
	fail "the app panicked"
fi
app_stop
assert_clis_gone
