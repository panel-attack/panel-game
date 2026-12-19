# Sets interpreter to the first Lua the checks in tools/lint run on, empty when none is installed; sourced by those checks
interpreter=
for candidate in luajit lua lua5.1 lua5.4 lua5.3 lua5.2; do
  if command -v "$candidate" > /dev/null 2>&1; then
    interpreter=$candidate
    break
  fi
done
