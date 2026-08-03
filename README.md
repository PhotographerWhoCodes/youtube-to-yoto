# YouTube → MP3 Playlist Splitter

Split long YouTube videos (e.g. Ms Rachel's music videos) into individual song-length mp3 files, so you can load them onto something like a [Yoto Card](https://yotoplay.com/).

## TL;DR
If you don’t want to read this file & just want to get some Ms Rachel song mp3 downloaded, simple 3 steps:
1. Download everything in this folder
2. Right click the folder on your Mac that contains the downloaded files, “New Terminal at Folder"
3. install yt-dlp and ffmpeg
```bash
# macOS example
brew install yt-dlp ffmpeg
```
4. Run this
```bash
chmod +x video_splitting_using_manual_timestamps.sh
./video_splitting_using_manual_timestamps.sh "https://www.youtube.com/watch?v=b051ktudQDQ" ABC_Song.txt
```


## Two scripts, two workflows
Dependencies: [`yt-dlp`](https://github.com/yt-dlp/yt-dlp) and `ffmpeg`. Make sure both are installed and on your PATH.

```bash
# macOS example
brew install yt-dlp ffmpeg
```

### 1. `playlist_strict_chapters.sh` — Automatic mode (relies on YouTube chapters)

If a video already has **YouTube chapters** defined (the segmented progress bar / description markers), this script can batch-process an entire playlist automatically:

- Loops through every video in the playlist
- Checks whether the video has chapters; skips it entirely if not (so nothing gets cut incorrectly)
- If chapters exist, downloads the audio and splits it at each chapter boundary
- Prints a summary report at the end listing which videos were skipped due to missing chapters

```bash
chmod +x playlist_strict_chapters.sh
./playlist_strict_chapters.sh "https://www.youtube.com/playlist?list=XXXXXXXX"
```

**Limitation**: this only works if YouTube chapters are present. Many videos (including a lot of Ms Rachel content) don't have chapters set, and those get skipped — that's what the manual script below is for.

### 2. `video_splitting_using_manual_timestamps.sh` — Manual mode (most reliable, recommended) ⭐

When a video has no official chapters, you watch it yourself, note down the start time of each song/segment, and put those times into a txt file. The script cuts the audio at exactly the points you specify. **This is the most reliable method**, since it doesn't depend on YouTube metadata at all — it just follows your timestamps.

```bash
chmod +x video_splitting_using_manual_timestamps.sh
./video_splitting_using_manual_timestamps.sh "https://www.youtube.com/watch?v=VIDEO_ID" timestamps.txt
```

⭐ For example, with the timestamp file ABC_Song.txt, you can do
```bash
chmod +x video_splitting_using_manual_timestamps.sh
./video_splitting_using_manual_timestamps.sh "https://www.youtube.com/watch?v=b051ktudQDQ" ABC_Song.txt
```

#### Timestamp file format

One timestamp per line (`m:ss` or `h:mm:ss`), listing the **start time** of each song/segment in order from the beginning of the video. The script pairs these points up sequentially: if the first timestamp isn't `0:00`, an untitled intro clip is added to cover `0:00` up to it, and the last clip runs to the end of the video.

**Optional song titles**: put a title after the timestamp on the same line, and the script will name the output file after it (e.g. `01 - One (One Wonderful World).mp3`) instead of a generic numbered name:

```
// https://www.youtube.com/watch?v=xC2kCGTdNNI
0:00 One (One Wonderful World)
3:44 Two (Everything's Better with Two)
7:15 Three
...
```

> 📁 `EVERY Numberblocks Song EVER.txt` in this repo is a real example with titles — feel free to use it as a format reference.

If a line has no title (just a bare timestamp), the output file falls back to a plain zero-padded number, e.g. `01.mp3`. Titles are sanitized for filesystem-safety: `/` becomes `-`, and characters like `\ : * ? " < > |` are stripped out.

**New feature**: you can add a `//` comment line (commonly as the first line) with the video URL, so it's easy to tell at a glance which video a timestamp file corresponds to. The script automatically detects and skips any line starting with `//`, so it won't be mistaken for a timestamp:

```
// https://www.youtube.com/watch?v=b051ktudQDQ&t=3229s
2:04
4:05
4:58
7:03
8:54
...
```

With this comment line in place, **the URL argument on the command line becomes optional** — if you don't pass a URL, the script will automatically read it from the `//` comment line in the file:

```bash
# Either of these works:

# Option A: pass the URL explicitly (takes priority if both are given)
./video_splitting_using_manual_timestamps.sh "https://www.youtube.com/watch?v=b051ktudQDQ" timestamps.txt

# Option B: URL lives in the file's comment line, just pass the file
./video_splitting_using_manual_timestamps.sh timestamps.txt
```

> 📁 `ABC_Song.txt` in this repo is a real example, corresponding to the video
> `https://www.youtube.com/watch?v=b051ktudQDQ` — feel free to use it as a format reference.

## Output

Both scripts save the resulting mp3 clips into:

```
output_clips/<video_title>/001_xxx.mp3
output_clips/<video_title>/002_xxx.mp3
...
```

`playlist_strict_chapters.sh` always uses zero-padded numeric names (`001`, `002`, ...).

`video_splitting_using_manual_timestamps.sh` names files `01 - Song Title.mp3` when the timestamp file includes titles (see above), or falls back to plain `01.mp3` numbering when it doesn't. Numbers are zero-padded to 2 digits (3 digits once there are more than 99 clips) so playback order is preserved when loading them onto a Yoto or similar device.

## FAQ

- **Download errors / unstable connection**: both scripts pass `--force-ipv4` to yt-dlp. If downloads are still flaky, check your network or proxy settings.
- **`HTTP Error 403: Forbidden` / `n challenge solving failed` warnings, then a wall of `ffmpeg ... No such file or directory` errors**: this means the audio download itself failed (YouTube rejected it), and the script then tried to split a file that was never created. It usually means your `yt-dlp` is out of date — YouTube periodically changes its anti-bot challenge, and yt-dlp needs frequent updates to keep up. Update it with whichever method matches how you installed it:
  - Installed via Homebrew: `brew upgrade yt-dlp`
  - Installed via pip: `pip3 install --upgrade yt-dlp` (on macOS with a Homebrew-managed Python you may need `pip3 install --upgrade yt-dlp --break-system-packages`)
  
  Run `brew list --versions yt-dlp` first to check whether it's brew-managed before deciding which command to use. After updating, re-run the script.
- **Timestamp file was edited in Windows/Excel**: the script strips `\r` characters automatically, so you don't need to clean that up by hand.
- **Timestamps copied from a transcript/caption tool with a prefix like `[00:02:04]`**: the script strips everything before `] ` automatically via `sed`, keeping only the plain timestamp.
