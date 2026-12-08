#!/usr/bin/env bash
# Prepare Foxhold SFX assets: split multi-variant WAVs on silence, trim leading/trailing
# silence with a short lead-in and fade-out, normalize loudness (RMS + peak cap), and
# convert uniformly to 44.1 kHz / 16-bit PCM WAV (preserving mono/stereo channels).
#
# Never modifies assets/Foxhold_SFX/. Writes output to assets/sfx/.
# Idempotent: clears assets/sfx/ before generating files.

set -euo pipefail

# --- Tuning parameters ---
TARGET_RMS_DB="-16.0"
MAX_PEAK_DB="-1.0"
SILENCE_NOISE_DB="-55"
SILENCE_MIN_DUR="0.15"
LEAD_IN_SEC="0.010"
FADE_OUT_SEC="0.015"
MIN_SEGMENT_SEC="0.040"
OUT_SAMPLE_RATE="44100"
OUT_CODEC="pcm_s16le"

# Resolve project root from script location (tools/sfx/prepare_sfx.sh -> repo root)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
SRC_ROOT="$PROJECT_ROOT/assets/Foxhold_SFX"
DST_ROOT="$PROJECT_ROOT/assets/sfx"

if [[ ! -d "$SRC_ROOT" ]]; then
	echo "ERROR: Source directory not found: $SRC_ROOT" >&2
	exit 1
fi

# Ordered list of category folders to process
CATEGORIES=(
	"01_UI"
	"02_Kampf"
	"03_Foxlings"
	"04_Gegner"
	"05_Boss"
	"06_Muenzen"
	"07_Karten"
	"08_Bauen"
	"09_Herz"
	"10_Wellen"
)

# Relative folder -> lowercase SFX ID mapping
declare -A FOLDER_TO_ID=(
	["01_UI/01_button_bestaetigen"]="ui02"
	["01_UI/02_aktion_verweigern"]="ui05"
	["02_Kampf/01_klick_treffer"]="kp02"
	["02_Kampf/02_kritische_treffer"]="kp03"
	["02_Kampf/03_klickladung_leer"]="kp05"
	["03_Foxlings/01_foxling_erscheint"]="fx01"
	["03_Foxlings/02_knight_schwerthieb"]="fx02"
	["03_Foxlings/03_archer_thrower_schuss"]="fx04"
	["04_Gegner/01_gegner_stirbt"]="ge02"
	["04_Gegner/02_gegner_greift_mauer_an"]="ge03"
	["05_Boss/01_war_chief_erscheint"]="bo02"
	["05_Boss/02_war_chief_warcry"]="bo03"
	["05_Boss/03_war_chief_stirbt"]="bo04"
	["06_Muenzen/01_muenze_einsammeln_pitch_combo"]="mz02"
	["07_Karten/01_karte_gewaehlt_normal"]="ka03"
	["08_Bauen/01_haus_bauen"]="ba01"
	["08_Bauen/02_mauer_bauen"]="ba04"
	["08_Bauen/03_mauer_zerstoert_durch_gegner"]="ba07"
	["09_Herz/01_herz_getroffen"]="he01"
	["09_Herz/02_herz_zerstoert_game_over"]="he04"
	["10_Wellen/01_welle_startet"]="we01"
	["10_Wellen/02_welle_geschafft"]="we02"
)

# Keep existing .import files so Godot preserves UIDs across reimports;
# only remove old WAVs before regenerating.
mkdir -p "$DST_ROOT"
find "$DST_ROOT" -type f -iname '*.wav' -delete

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

# Measure mean_volume and max_volume via ffmpeg volumedetect -> outputs "mean max"
measure_volume() {
	local file="$1"
	local out mean max
	out="$(ffmpeg -nostdin -hide_banner -i "$file" -af volumedetect -f null - 2>&1)"
	mean="$(awk '/mean_volume:/ { for (i=1; i<=NF; i++) if ($i=="mean_volume:") { print $(i+1); exit } }' <<< "$out")"
	max="$(awk '/max_volume:/ { for (i=1; i<=NF; i++) if ($i=="max_volume:") { print $(i+1); exit } }' <<< "$out")"
	echo "${mean:-0} ${max:-0}"
}

# Detect non-silence segments -> outputs lines of "start end"
detect_segments() {
	local file="$1"
	local duration="$2"
	local out
	out="$(ffmpeg -nostdin -hide_banner -i "$file" -af "silencedetect=noise=${SILENCE_NOISE_DB}dB:d=${SILENCE_MIN_DUR}" -f null - 2>&1)"

	awk -v dur="$duration" -v min_seg="$MIN_SEGMENT_SEC" '
		BEGIN {
			cursor = 0.0
			saw_silence = 0
		}
		/silence_start:/ {
			for (i = 1; i <= NF; i++) {
				if ($i == "silence_start:") {
					s = $(i + 1) + 0.0
					if (s < 0.0) s = 0.0
					if (s - cursor >= min_seg) {
						printf "%.6f %.6f\n", cursor, s
					}
					cursor = -1.0
					saw_silence = 1
					break
				}
			}
		}
		/silence_end:/ {
			for (i = 1; i <= NF; i++) {
				if ($i == "silence_end:") {
					e = $(i + 1) + 0.0
					cursor = e
					saw_silence = 1
					break
				}
			}
		}
		END {
			if (!saw_silence) {
				if (dur >= min_seg) {
					printf "0.000000 %.6f\n", dur
				}
			} else if (cursor >= 0.0 && (dur - cursor) >= min_seg) {
				printf "%.6f %.6f\n", cursor, dur
			}
		}
	' <<< "$out"
}

TOTAL_FILES=0
ROWS=()

for category in "${CATEGORIES[@]}"; do
	cat_dir="$SRC_ROOT/$category"
	[[ -d "$cat_dir" ]] || continue

	while IFS= read -r -d '' sub_dir; do
		rel_dir="${sub_dir#$SRC_ROOT/}"
		id="${FOLDER_TO_ID[$rel_dir]:-}"
		if [[ -z "$id" ]]; then
			echo "WARNING: No ID mapping for folder '$rel_dir', skipping." >&2
			continue
		fi

		mapfile -d '' -t wav_files < <(find "$sub_dir" -maxdepth 1 -type f \( -iname '*.wav' \) -print0 | LC_ALL=C sort -z)
		if [[ ${#wav_files[@]} -eq 0 ]]; then
			continue
		fi

		out_dir="$DST_ROOT/$rel_dir"
		mkdir -p "$out_dir"
		variant_idx=0

		for src_file in "${wav_files[@]}"; do
			src_base="$(basename "$src_file")"
			duration="$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$src_file")"

			mapfile -t segments < <(detect_segments "$src_file" "$duration")
			if [[ ${#segments[@]} -eq 0 ]]; then
				echo "WARNING: No non-silence segments found in $rel_dir/$src_base" >&2
				continue
			fi

			for seg in "${segments[@]}"; do
				read -r seg_start seg_end <<< "$seg"
				variant_idx=$((variant_idx + 1))
				out_name="$(printf "%s_%02d.wav" "$id" "$variant_idx")"
				out_path="$out_dir/$out_name"
				tmp_cut="$TMP_DIR/cut.wav"

				read -r trim_start trim_end fade_start fade_dur <<< "$(awk -v s="$seg_start" -v e="$seg_end" -v dur="$duration" -v lead="$LEAD_IN_SEC" -v fade="$FADE_OUT_SEC" '
					BEGIN {
						ts = s - lead
						if (ts < 0.0) ts = 0.0
						te = e
						if (te > dur) te = dur
						len = te - ts
						fd = (len < fade) ? len : fade
						fs = len - fd
						if (fs < 0.0) fs = 0.0
						printf "%.6f %.6f %.6f %.6f\n", ts, te, fs, fd
					}
				')"

				ffmpeg -nostdin -hide_banner -loglevel error -y \
					-i "$src_file" \
					-af "atrim=start=${trim_start}:end=${trim_end},asetpts=PTS-STARTPTS,afade=t=out:st=${fade_start}:d=${fade_dur}" \
					-ar "$OUT_SAMPLE_RATE" -c:a "$OUT_CODEC" \
					"$tmp_cut"

				read -r mean_before max_before <<< "$(measure_volume "$tmp_cut")"
				gain_db="$(awk -v target="$TARGET_RMS_DB" -v peak="$MAX_PEAK_DB" -v m="$mean_before" -v p="$max_before" '
					BEGIN {
						g_rms = target - m
						g_peak = peak - p
						g = (g_rms < g_peak) ? g_rms : g_peak
						printf "%.2f\n", g
					}
				')"

				ffmpeg -nostdin -hide_banner -loglevel error -y \
					-i "$tmp_cut" \
					-af "volume=${gain_db}dB" \
					-ar "$OUT_SAMPLE_RATE" -c:a "$OUT_CODEC" \
					"$out_path"

				read -r mean_after max_after <<< "$(measure_volume "$out_path")"
				out_dur="$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$out_path")"
				out_dur_fmt="$(awk -v d="$out_dur" 'BEGIN { printf "%.3fs", d }')"

				ROWS+=("$(printf "%-44s | %-38s | %7s | %6.1f / %5.1f dB | %6.1f / %5.1f dB" \
					"$src_base" "$rel_dir/$out_name" "$out_dur_fmt" "$mean_before" "$max_before" "$mean_after" "$max_after")")
				TOTAL_FILES=$((TOTAL_FILES + 1))
			done
		done
	done < <(find "$cat_dir" -mindepth 1 -maxdepth 1 -type d -print0 | LC_ALL=C sort -z)
done

# Remove orphaned .import files whose WAV no longer exists
while IFS= read -r -d '' imp_file; do
	wav_file="${imp_file%.import}"
	if [[ ! -f "$wav_file" ]]; then
		rm -f "$imp_file"
	fi
done < <(find "$DST_ROOT" -type f -name '*.import' -print0)
find "$DST_ROOT" -type d -empty -delete

printf "%-44s | %-38s | %7s | %-17s | %-17s\n" \
	"Source" "Output" "Dur" "Before (RMS/Peak)" "After (RMS/Peak)"
printf "%s\n" "---------------------------------------------+----------------------------------------+---------+-------------------+------------------"
for row in "${ROWS[@]}"; do
	echo "$row"
done
echo ""
echo "Prepared $TOTAL_FILES WAV files in $DST_ROOT"
