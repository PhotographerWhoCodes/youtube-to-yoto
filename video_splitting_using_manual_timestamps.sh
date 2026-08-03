#!/bin/bash

URL="$1"
TIME_FILE="$2"

# If only one argument is given, treat it as the TIME_FILE and try to
# pull the URL from a "// <url>" comment line inside that file instead.
if [ -z "$TIME_FILE" ] && [ -n "$URL" ] && [ -f "$URL" ]; then
    TIME_FILE="$URL"
    URL=""
fi

if [ -z "$TIME_FILE" ]; then
    echo "Usage: ./video_splitting_using_manual_timestamps.sh [YOUTUBE_URL] <TIMES_TXT_FILE>"
    echo "   (YOUTUBE_URL is optional if the file has a '// <url>' comment line)"
    exit 1
fi

if [ ! -f "$TIME_FILE" ]; then
    echo "❌ Error: File '$TIME_FILE' not found!"
    exit 1
fi

# 0. If no URL was passed on the command line, try to extract it from a
#    "// <url>" comment line in the timestamp file (commonly the first line).
if [ -z "$URL" ]; then
    URL=$(grep -m 1 '^[[:space:]]*//' "$TIME_FILE" | sed -E 's#^[[:space:]]*//[[:space:]]*##' | tr -d '\r')
    if [ -n "$URL" ]; then
        echo "🔗 Using URL from comment in timestamp file: $URL"
    fi
fi

if [ -z "$URL" ]; then
    echo "❌ Error: No YouTube URL given and none found as a '// <url>' comment in '$TIME_FILE'."
    exit 1
fi

# 1. Download Audio
echo "⬇️  Downloading audio..."
VID_ID=$(yt-dlp --print id "$URL")
TEMP_AUDIO="${VID_ID}.mp3"
SAFE_TITLE=$(yt-dlp --print title "$URL" | sed 's/[^a-zA-Z0-9]/_/g' | cut -c 1-50)

if [ ! -f "$TEMP_AUDIO" ]; then
    yt-dlp --force-ipv4 -x --audio-format mp3 -o "$TEMP_AUDIO" "$URL"
fi

# 2. Read Timestamps + optional titles (MacOS Compatible Way)
# Each line can be either:
#   2:04                                   (timestamp only)
#   3:44 Two (Everything's Better with Two) (timestamp + track title)
echo "📖 Reading timestamps from $TIME_FILE..."
USER_TIMESTAMPS=()
USER_TITLES=()

# We use a while loop instead of 'mapfile' to support Bash 3.2 (Mac default)
while IFS= read -r line || [ -n "$line" ]; do
    # 1. Remove carriage returns (Windows fix)
    clean_line=$(echo "$line" | tr -d '\r')

    # 2. Skip comment lines like "// https://youtube.com/..."
    #    (leading whitespace before // is also tolerated)
    if echo "$clean_line" | grep -qE '^[[:space:]]*//'; then
        continue
    fi

    # 3. Remove any accidentally pasted source tags like ""
    clean_line=$(echo "$clean_line" | sed 's/.*] //')

    # 4. Trim leading/trailing whitespace
    clean_line=$(echo "$clean_line" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')

    # 5. A valid line starts with a timestamp like 3:44 or 1:04:50
    if [[ "$clean_line" =~ ^([0-9]+(:[0-9]{2}){1,2})[[:space:]]*(.*)$ ]]; then
        ts="${BASH_REMATCH[1]}"
        title="${BASH_REMATCH[3]}"
        USER_TIMESTAMPS+=("$ts")
        USER_TITLES+=("$title")
    fi
done < "$TIME_FILE"

# Debug: Print what we found to ensure it's working
echo "   Found ${#USER_TIMESTAMPS[@]} timestamps."

# Sanitize a track title into something safe to use in a filename
sanitize_filename() {
    local s="$1"
    s="${s//\//-}"                                 # slashes aren't allowed in filenames
    s=$(echo "$s" | tr -d '\\:*?"<>|')              # strip other filesystem-unsafe chars
    s=$(echo "$s" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
    echo "$s"
}

# Convert a H:MM:SS / M:SS timestamp into total seconds
to_seconds() {
    local t="$1" total=0 part
    IFS=':' read -ra parts <<< "$t"
    for part in "${parts[@]}"; do
        total=$((total * 60 + 10#$part))
    done
    echo "$total"
}

# 3. Build the final list of (start, end, title) segments.
#    If the first timestamp isn't 0:00, insert a leading untitled
#    intro segment (e.g. skips a countdown before the first song).
SEG_STARTS=()
SEG_ENDS=()
SEG_TITLES=()
N=${#USER_TIMESTAMPS[@]}

if [ "$N" -gt 0 ] && [ "$(to_seconds "${USER_TIMESTAMPS[0]}")" -gt 0 ]; then
    SEG_STARTS+=("0")
    SEG_ENDS+=("${USER_TIMESTAMPS[0]}")
    SEG_TITLES+=("")
fi

for (( i=0; i<N; i++ )); do
    SEG_STARTS+=("${USER_TIMESTAMPS[$i]}")
    SEG_TITLES+=("${USER_TITLES[$i]}")
    if (( i + 1 < N )); then
        SEG_ENDS+=("${USER_TIMESTAMPS[$i+1]}")
    else
        SEG_ENDS+=("end")
    fi
done

TOTAL=${#SEG_STARTS[@]}
if [ "$TOTAL" -gt 99 ]; then
    PAD=3
else
    PAD=2
fi

# 4. Process Cuts
OUT_DIR="output_clips/${SAFE_TITLE}"
mkdir -p "$OUT_DIR"
echo "✂️  Splitting into: $OUT_DIR"

for (( i=0; i<TOTAL; i++ )); do
    START="${SEG_STARTS[$i]}"
    END="${SEG_ENDS[$i]}"
    TITLE="${SEG_TITLES[$i]}"
    NUM=$(printf "%0${PAD}d" $((i+1)))

    if [ -n "$TITLE" ]; then
        FNAME="${NUM} - $(sanitize_filename "$TITLE").mp3"
    else
        FNAME="${NUM}.mp3"
    fi

    # Start -> End logic
    if [ "$END" == "end" ]; then
        echo "   Clip $((i+1)): $START -> END -> $FNAME"
        ffmpeg -hide_banner -loglevel error -i "$TEMP_AUDIO" -ss "$START" -c copy "$OUT_DIR/$FNAME"
    else
        echo "   Clip $((i+1)): $START -> $END -> $FNAME"
        ffmpeg -hide_banner -loglevel error -i "$TEMP_AUDIO" -ss "$START" -to "$END" -c copy "$OUT_DIR/$FNAME"
    fi
done

echo "✅ Done! Check the '$OUT_DIR' folder."
