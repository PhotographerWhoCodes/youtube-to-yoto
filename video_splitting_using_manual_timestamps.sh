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

# 2. Read Timestamps (MacOS Compatible Way)
echo "📖 Reading timestamps from $TIME_FILE..."
USER_TIMESTAMPS=()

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
    # This keeps only digits and colons (e.g. "2:04")
    clean_line=$(echo "$clean_line" | sed 's/.*] //')

    # 4. Add to array if not empty
    # Use grep to verify it looks like a timestamp (has a digit)
    if [[ -n "$clean_line" ]] && echo "$clean_line" | grep -q "[0-9]"; then
        USER_TIMESTAMPS+=("$clean_line")
    fi
done < "$TIME_FILE"

# Debug: Print what we found to ensure it's working
echo "   Found ${#USER_TIMESTAMPS[@]} timestamps."

# 3. Create Cut List
ALL_POINTS=("0" "${USER_TIMESTAMPS[@]}" "end")
LEN=${#ALL_POINTS[@]}

# 4. Process Cuts
OUT_DIR="output_clips/${SAFE_TITLE}"
mkdir -p "$OUT_DIR"
echo "✂️  Splitting into: $OUT_DIR"

for (( i=0; i<$LEN-1; i++ )); do
    START="${ALL_POINTS[$i]}"
    END="${ALL_POINTS[$i+1]}"
    
    FNAME="$(printf "%03d" $((i+1)))_Part.mp3"
    
    # Start -> End logic
    if [ "$END" == "end" ]; then
        echo "   Clip $((i+1)): $START -> END"
        ffmpeg -hide_banner -loglevel error -i "$TEMP_AUDIO" -ss "$START" -c copy "$OUT_DIR/$FNAME"
    else
        echo "   Clip $((i+1)): $START -> $END"
        ffmpeg -hide_banner -loglevel error -i "$TEMP_AUDIO" -ss "$START" -to "$END" -c copy "$OUT_DIR/$FNAME"
    fi
done

echo "✅ Done! Check the '$OUT_DIR' folder."
