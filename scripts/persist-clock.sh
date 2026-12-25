#!/bin/bash
# Console without an RTC: make sure the clock never boots BEHIND what the games
# have already recorded. That is the condition that breaks games with an
# in-cartridge clock (Pokemon Gold/Silver/Crystal etc).
CLOCK=/var/lib/systemd/timesync/clock

max=$(stat -c %Y "$CLOCK" 2>/dev/null || echo 0)
floor=$max

# 1) mtime of the RetroArch saves (ext4, reliable timestamps)
for d in /home/ark/.config/retroarch/saves /home/ark/.config/retroarch/states \
         /home/ark/.config/retroarch32/saves /home/ark/.config/retroarch32/states; do
    [ -d "$d" ] || continue
    t=$(find "$d" -type f -printf '%T@\n' 2>/dev/null | cut -d. -f1 | sort -n | tail -1)
    [ -n "$t" ] && [ "$t" -gt "$max" ] && max=$t
done

# 2) timestamp stored INSIDE the .rtc files. The ROMs partition is exFAT, whose
#    mtime is not reliable, so read the unix time written in the file itself.
#    Take the largest 32-bit value in a plausible range (2015-2035); this works
#    for both the 8-byte and the 48-byte formats.
while IFS= read -r -d '' f; do
    t=$(od -An -t u4 -v -w4 "$f" 2>/dev/null | awk \
        '{for(i=1;i<=NF;i++) if($i>=1420070400 && $i<=2051222400 && $i>m) m=$i} END{print m+0}')
    [ "$t" -gt "$max" ] && max=$t
done < <(find /roms/gb /roms/gbc /roms/gba /roms2/gb /roms2/gbc /roms2/gba \
              -iname '*.rtc' -print0 2>/dev/null)

# only add the safety margin if something was ahead of the saved floor
[ "$max" -gt "$floor" ] && max=$((max + 60))

now=$(date +%s)
if [ "$max" -gt "$now" ]; then
    date -s "@$max" >/dev/null 2>&1
    logger -t persist-clock "clock moved forward to $(date '+%F %T') (saves were ahead)"
fi
mkdir -p "$(dirname "$CLOCK")"
touch "$CLOCK"
