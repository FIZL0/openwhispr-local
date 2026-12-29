# Taps on the full keyboard's letters where they are on the test iPhone, in pixels: they are drawn, not views.
key_at() {
  local rows=(qwertyuiop asdfghjkl zxcvbnm) x0=(68 126 242) y=(1790 1950 2109) r p
  if [ "$1" = ' ' ]; then echo 590 2268; return; fi
  for r in 0 1 2; do
    p=${rows[r]%%"$1"*}
    [ "$p" = "${rows[r]}" ] || { echo $((x0[r] + ${#p} * 1159 / 10)) "${y[r]}"; return; }
  done
}
type_keys() { local i; for ((i = 0; i < ${#1}; i++)); do ui tap $(key_at "${1:i:1}") >/dev/null; done; }
