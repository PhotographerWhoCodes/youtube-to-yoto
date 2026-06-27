#!/bin/bash

# Configuration
URL="$1"

if [ -z "$URL" ]; then
    echo "Usage: ./playlist_strict_chapters.sh <YOUTUBE_URL_OR_PLAYLIST>"
    exit 1
fi

echo "🔍 Scanning for videos..."

# 1. Get List of Video IDs
# We use --flat-playlist to get IDs quickly without downloading anything yet
VIDEO_IDS=$(yt-dlp --flat-playlist --force-ipv4 --print id "$URL")

# Convert to array
ID_LIST=($VIDEO_IDS)
TOTAL_VIDS=${#ID_LIST[@]}
SKIPPED_VIDEOS=() # Array to store failures for the final report

echo "📋 Found $TOTAL_VIDS video(s)."

# 2. Loop through each video individually
count=0
for VID_ID in "${ID_LIST[@]}"; do
    ((count++))
    VIDEO_URL="https://www.youtube.com/watch?v=$VID_ID"
    
    # Get Title
    RAW_TITLE=$(yt-dlp --print title "$VIDEO_URL")
    # Clean title for filesystem safety
    SAFE_TITLE=$(echo "$RAW_TITLE" | sed 's/[^a-zA-Z0-9]/_/g' | cut -c 1-50)
    
    echo "==================================================="
    echo "▶️  Processing ($count/$TOTAL_VIDS): $RAW_TITLE"
    echo "==================================================="

    TEMP_AUDIO="${VID_ID}.mp3"
    META_FILE="${VID_ID}_meta.json"
    CUT_LIST="${VID_ID}_cuts.txt"

    # A. Fetch Metadata to File (Safer than pipes, fixes JSON crashes)
    # We redirect 2>/dev/null to hide the 'WARNING' messages that broke your previous run
    yt-dlp --force-ipv4 --dump-json "$VIDEO_URL" > "$META_FILE" 2>/dev/null

    # B. Check for Chapters using Python
    # Returns "true" if chapters exist, "false" if not
    HAS_CHAPTERS=$(python3 -c "
import sys, json
try:
    with open('$META_FILE', 'r') as f:
        data = json.load(f)
    chapters = data.get('chapters')
    if chapters and len(chapters) > 0:
        print('true')
    else:
        print('false')
except:
    print('false')
")

    # C. Logic Switch: If no chapters, SKIP IT completely
    if [ "$HAS_CHAPTERS" == "false" ]; then
        echo "⚠️  No chapters found. Skipping (no folder created)."
        SKIPPED_VIDEOS+=("$RAW_TITLE | $VIDEO_URL")
        rm -f "$META_FILE"
        continue
    fi

    # =========================================================
    # D. Chapters Found! Proceed with Download & Split
    # =========================================================
    
    # 1. Download Audio
    if [ ! -f "$TEMP_AUDIO" ]; then
        echo "⬇️  Downloading audio..."
        yt-dlp --force-ipv4 -x --audio-format mp3 -o "$TEMP_AUDIO" "$VIDEO_URL"
    fi

    # 2. Generate Cut List (Strict Mode - No Merging)
    echo "✅ Chapters found. Generating cut list..."
    python3 -c "
import sys, json
with open('$META_FILE', 'r') as f:
    data = json.load(f)
    
chapters = data.get('chapters', [])

# Strictly iterate chapters 1-by-1
for c in chapters:
    start = c['start_time']
    end = c['end_time']
    title = c['title']
    # Output format: START|END|TITLE
    print(f\"{start}|{end}|{title}\")
" > "$CUT_LIST"

    # 3. Create Output Directory
    OUT_DIR="output_clips/${SAFE_TITLE}"
    mkdir -p "$OUT_DIR"
    echo "✂️  Splitting into: $OUT_DIR"

    # 4. Execute Cuts
    part_num=1
    while IFS='|' read -r START END TITLE; do
        # Clean segment title
        SAFE_SEG=$(echo "$TITLE" | sed 's/[^a-zA-Z0-9]/_/g' | cut -c 1-40)
        FNAME="$(printf "%03d" $part_num)_${SAFE_SEG}.mp3"
        
        ffmpeg -hide_banner -loglevel error -i "$TEMP_AUDIO" -ss "$START" -to "$END" -c copy "$OUT_DIR/$FNAME"
        ((part_num++))
    done < "$CUT_LIST"

    # Cleanup
    rm -f "$TEMP_AUDIO" "$META_FILE" "$CUT_LIST"
    echo "✅ Video Done."

done

# 3. Final Report
echo ""
echo "###################################################"
echo "🎉 JOB COMPLETE"
echo "###################################################"

if [ ${#SKIPPED_VIDEOS[@]} -eq 0 ]; then
    echo "Success! All videos had chapters and were processed."
else
    echo "⚠️  The following videos had NO chapters and were skipped:"
    echo "   (Please use your manual script for these)"
    echo ""
    for item in "${SKIPPED_VIDEOS[@]}"; do
        echo "• $item"
    done
fi