#!/bin/bash

# ==========================================
# CONFIGURATION PATHS (Adjust these as needed)
# ==========================================
MOVIE_LIB="/mnt/rowe/Movies and TV/Movies"
TV_LIB="/mnt/rowe/Movies and TV/TV Shows"

TEMP_DIR_MAIN="$HOME/tmp"
TEMP_DIR_ALT="/mnt/data/Temp"
# ==========================================

# Minimal monochrome palette + subtle color pops
WHITE='\033[1;37m'
GRAY='\033[0;90m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
NC='\033[0m'

VERSION="v1.6"

# ==========================================
# HELPERS
# ==========================================
get_free_space() {
    local target="$1"
    if [ -d "$target" ]; then
        df -h "$target" 2>/dev/null | awk 'NR==2 {print $4 " free"}'
    else
        local parent
        parent=$(dirname "$target")
        [ -d "$parent" ] && df -h "$parent" 2>/dev/null | awk 'NR==2 {print $4 " free"}' || echo "n/a"
    fi
}

is_disc_ready() {
    local dev=""
    for d in /dev/sr0 /dev/cdrom /dev/dvd; do
        [ -e "$d" ] && dev="$d" && break
    done
    [ -z "$dev" ] && return 1

    local label
    label=$(lsblk -no LABEL "$dev" 2>/dev/null | head -n 1 | xargs)
    [ -n "$label" ] && return 0

    local real_name sectors
    real_name=$(basename "$(readlink -f "$dev")")
    if [ -r "/sys/block/$real_name/size" ]; then
        sectors=$(cat "/sys/block/$real_name/size" 2>/dev/null)
        [ -n "$sectors" ] && [ "$sectors" -gt 2048 ] 2>/dev/null && return 0
    fi
    return 1
}

get_disc_status() {
    local dev=""
    for d in /dev/sr0 /dev/cdrom /dev/dvd; do
        [ -e "$d" ] && dev="$d" && break
    done
    if [ -z "$dev" ]; then
        echo "${GRAY}No drive${NC}"
        return
    fi
    local label
    label=$(lsblk -no LABEL "$dev" 2>/dev/null | head -n 1 | xargs)
    if [ -n "$label" ]; then
        echo "${GREEN}●${NC} ${label}"
    elif is_disc_ready; then
        echo "${GREEN}●${NC} Disc detected"
    else
        echo "${YELLOW}○${NC} ${GRAY}No disc${NC}"
    fi
}

eject_disc() {
    if eject /dev/cdrom 2>/dev/null || eject 2>/dev/null; then
        echo -e "  ${GREEN}✓${NC} Disc ejected"
    else
        echo -e "  ${YELLOW}!${NC} Could not eject disc"
    fi
}

calc_time() {
    local start=$1
    local end
    end=$(date +%s)
    local diff=$((end - start))
    awk "BEGIN {printf \"%.2f\", $diff/60}"
}

detect_next_episode() {
    local season_dir="$1"
    local season_num="$2"
    local highest=0
    if [ -d "$season_dir" ]; then
        local f ep
        for f in "$season_dir"/*; do
            [ -f "$f" ] || continue
            ep=$(basename "$f" | grep -ioE "S0*${season_num}E[0-9]+" | grep -ioE "[0-9]+$" | head -n 1)
            if [ -n "$ep" ]; then
                ep=$((10#$ep))
                [ "$ep" -gt "$highest" ] && highest=$ep
            fi
        done
    fi
    echo $((highest + 1))
}

probe_duration_min() {
    local filepath="$1"
    if command -v ffprobe &> /dev/null; then
        local secs
        secs=$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$filepath" 2>/dev/null)
        if [ -n "$secs" ]; then
            awk "BEGIN {printf \"%.1f\", $secs/60}"
            return 0
        fi
    fi
    echo ""
    return 1
}

print_splash() {
    clear
    echo ""
    echo -e "${GRAY}╭────────────────────────────────────────────────────╮${NC}"
    echo -e "${GRAY}│${NC}                                                    ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}      ${WHITE}     @@@@@  ${GRAY}///////${NC}                           ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}      ${WHITE}    @@@@@  ${GRAY}/////////${NC}                          ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}      ${WHITE}   @@@@@  ${GRAY}/////////${NC}    ${WHITE}Rowe Media Server${NC}      ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}      ${WHITE}  @@@@@  ${GRAY}///////${NC}       ${GRAY}Disc Ripper ${VERSION}${NC}       ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}      ${WHITE} @@@@@  ${GRAY}////${NC}                                  ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}      ${WHITE}@@@@@  ${GRAY}///////${NC}                                ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}      ${WHITE}@@@@@ ${GRAY}///////////${NC}                             ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}                                                    ${GRAY}│${NC}"
    echo -e "${GRAY}╰────────────────────────────────────────────────────╯${NC}"
    echo ""
    sleep 1.1
    clear
}

print_home() {
    local active_temp temp_tag free_space
    if [ "$dDrive" -eq 0 ]; then
        active_temp="$TEMP_DIR_MAIN"
        temp_tag=""
    else
        active_temp="$TEMP_DIR_ALT"
        temp_tag=" ${YELLOW}[alt]${NC}"
    fi
    free_space=$(get_free_space "$active_temp")

    clear
    echo ""
    echo -e "${GRAY}╭─ ${WHITE}Rowe Disc Ripper ${GRAY}${VERSION} ────────────────────────────${NC}"
    echo -e "${GRAY}│${NC}  ${GRAY}Disc :${NC} $(get_disc_status)"
    echo -e "${GRAY}│${NC}  ${GRAY}Temp :${NC} ${active_temp}${temp_tag} ${GRAY}(${free_space})${NC}"
    if [ -n "$PRESET_TYPE" ]; then
        local preset_label="DVD (480p)"
        [ "$PRESET_TYPE" == "b" ] && preset_label="Blu-Ray (1080p)"
        echo -e "${GRAY}│${NC}  ${GRAY}Type :${NC} ${preset_label}"
    fi
    echo -e "${GRAY}╰────────────────────────────────────────────────────${NC}"
    echo ""
    echo -e "${GRAY}╭─ Menu ─────────────────────────────────────────────╮${NC}"
    echo -e "${GRAY}│${NC}  ${GREEN}[m]${NC} Movie                                         ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}  ${CYAN}[t]${NC} TV Show                                       ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}  ${YELLOW}[d]${NC} Toggle Temp Drive                             ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}  ${WHITE}[e]${NC} Eject Disc                                    ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}  ${RED}[q]${NC} Quit                                          ${GRAY}│${NC}"
    echo -e "${GRAY}╰────────────────────────────────────────────────────╯${NC}"
    echo ""
}

print_mode_box() {
    local title="$1"
    local color="$2"
    clear
    echo ""
    echo -e "${GRAY}╭────────────────────────────────────────────────────${NC}"
    echo -e "${GRAY}│${NC}  ${color}${title}${NC}  ${GRAY}(blank to go back)${NC}"
    echo -e "${GRAY}╰────────────────────────────────────────────────────${NC}"
    echo ""
}

print_step() {
    echo ""
    echo -e "  ${CYAN}[$1/$2]${NC} ${WHITE}$3${NC}"
}

# ==========================================
# COMMAND LINE ARGUMENT PARSING
# ==========================================
SKIP_INTRO=0
PRESET_TYPE=""

while [[ "$#" -gt 0 ]]; do
    case $1 in
        --skip-into|--skip-intro) SKIP_INTRO=1; shift ;;
        --type) PRESET_TYPE="$2"; shift 2 ;;
        *) echo -e "${RED}Unknown parameter: $1${NC}"; exit 1 ;;
    esac
done

[ "$SKIP_INTRO" -eq 0 ] && print_splash

finished=0
dDrive=0
last_show=""
last_season=""
last_filter="1"

# ==========================================
# DEPENDENCY CHECKS
# ==========================================
if command -v makemkvcon &> /dev/null; then
    MAKEMKV_CMD="makemkvcon"
elif command -v makemkv.makemkvcon &> /dev/null; then
    MAKEMKV_CMD="makemkv.makemkvcon"
else
    echo -e "${RED}Error:${NC} MakeMKV is not installed or not in PATH."
    read -rp "Press Enter to exit..."
    exit 1
fi

if ! command -v HandBrakeCLI &> /dev/null; then
    echo -e "${RED}Error:${NC} HandBrakeCLI is not installed or not in PATH."
    read -rp "Press Enter to exit..."
    exit 1
fi

# ==========================================
# MAIN LOOP
# ==========================================
while [ "$finished" -ne 1 ]; do
    print_home
    read -rp "  > " choice
    choice=$(echo "$choice" | tr '[:upper:]' '[:lower:]')

    if [ "$choice" == "m" ] || [ "$choice" == "1" ]; then
        # MOVIE MODE
        in_mode=1
        while [ "$in_mode" -eq 1 ]; do
            print_mode_box "Movie Mode" "$GREEN"

            read -rp "  Title : " movie
            if [ -z "$movie" ] || [ "$(echo "$movie" | tr '[:upper:]' '[:lower:]')" == "back" ]; then
                in_mode=0
                continue
            fi

            read -rp "  Year  : " year
            [ "$(echo "$year" | tr '[:upper:]' '[:lower:]')" == "back" ] && { in_mode=0; continue; }

            if [ -n "$PRESET_TYPE" ]; then
                quality_input="$PRESET_TYPE"
            else
                read -rp "  Format (b = Blu-Ray, d = DVD) : " quality_input
            fi
            quality_input=$(echo "$quality_input" | tr '[:upper:]' '[:lower:]')

            if [ "$quality_input" == "b" ]; then
                quality="- 1080p"
            elif [ "$quality_input" == "d" ]; then
                quality="- 480p"
            else
                echo -e "\n  ${RED}Invalid format. Use 'b' or 'd'.${NC}"
                sleep 1.2
                continue
            fi

            title="$movie $year $quality"
            if [ "$dDrive" -ne 1 ]; then dir="$TEMP_DIR_MAIN"; else dir="$TEMP_DIR_ALT"; fi
            mkdir -p "$dir"

            file_name_formatted=$(echo "$title" | tr '[:upper:]' '[:lower:]' | tr '_' ' ')
            outFile="$dir/${file_name_formatted}.mkv"
            yearDir="$MOVIE_LIB/$year"

            echo ""
            echo -e "${GRAY}╭─ Ready ────────────────────────────────────────────${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}Disc   :${NC} $(get_disc_status)"
            echo -e "${GRAY}│${NC}  ${GRAY}Output :${NC} ${WHITE}${file_name_formatted}.mkv${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}Dest   :${NC} ${GRAY}${yearDir}${NC}"
            echo -e "${GRAY}╰────────────────────────────────────────────────────${NC}"
            echo ""

            local_action=""
            while true; do
                if is_disc_ready; then
                    read -rp "  Press Enter to start (c = edit, h = home): " confirm
                else
                    echo -e "  ${YELLOW}No disc recognized — insert a disc first.${NC}"
                    read -rp "  Press Enter to re-check (c = edit, h = home): " confirm
                fi
                confirm=$(echo "$confirm" | tr '[:upper:]' '[:lower:]')
                if [ "$confirm" == "c" ] || [ "$confirm" == "h" ]; then
                    local_action="$confirm"
                    break
                fi
                is_disc_ready && break
            done
            [ "$local_action" == "c" ] && continue
            [ "$local_action" == "h" ] && { in_mode=0; continue; }

            start_time=$(date +%s)

            print_step 1 5 "Extracting tracks with MakeMKV"
            $MAKEMKV_CMD mkv disc:0 all "$dir"
            makemkv_time=$(calc_time "$start_time")
            echo -e "  ${GREEN}✓${NC} MakeMKV done (${makemkv_time} min)"

            print_step 2 5 "Selecting main feature"
            file=$(ls -S "$dir"/*.mkv 2>/dev/null | head -n 1)
            echo -e "  ${GRAY}Keeping $(basename "$file")${NC}"
            find "$dir" -type f -name "*.mkv" ! -path "$file" -delete

            print_step 3 5 "Ejecting disc"
            eject_disc

            print_step 4 5 "Transcoding with HandBrakeCLI"
            start_handbrake=$(date +%s)
            HandBrakeCLI -i "$file" -o "$outFile" --all-subtitles --audio 1,1,2,3,4,5,6,7,8,9,10,11
            hb_time=$(calc_time "$start_handbrake")
            echo -e "  ${GREEN}✓${NC} HandBrake done (${hb_time} min)"

            print_step 5 5 "Moving to library & cleaning up"
            mkdir -p "$yearDir"
            if mv "$outFile" "$yearDir/"; then
                rm -f "$dir"/*
                echo -e "  ${GREEN}✓${NC} Moved to ${yearDir}/${file_name_formatted}.mkv"
            else
                echo -e "  ${RED}✗${NC} Move failed — temp files kept in ${dir}"
            fi

            total_time=$(calc_time "$start_time")
            echo ""
            echo -e "${GRAY}╭─ ${GREEN}✓ Complete${GRAY} ───────────────────────────────────────${NC}"
            echo -e "${GRAY}│${NC}  ${WHITE}${file_name_formatted}.mkv${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}MakeMKV ${makemkv_time}m • HandBrake ${hb_time}m • Total ${total_time}m${NC}"
            echo -e "${GRAY}╰────────────────────────────────────────────────────${NC}"
            echo ""
            read -rp "  [r] Another movie  [h] Home  [Enter] Exit: " retry
            retry=$(echo "$retry" | tr '[:upper:]' '[:lower:]')
            if [ "$retry" == "r" ]; then
                continue
            elif [ "$retry" == "h" ]; then
                in_mode=0
            else
                in_mode=0
                finished=1
            fi
        done

    elif [ "$choice" == "t" ] || [ "$choice" == "2" ]; then
        # TV SHOW MODE
        in_mode=1
        while [ "$in_mode" -eq 1 ]; do
            print_mode_box "TV Show Mode" "$CYAN"

            if [ -n "$last_show" ]; then
                read -rp "  Show   [$last_show] : " showName
                [ -z "$showName" ] && showName="$last_show"
            else
                read -rp "  Show   : " showName
            fi
            if [ -z "$showName" ] || [ "$(echo "$showName" | tr '[:upper:]' '[:lower:]')" == "back" ]; then
                in_mode=0
                continue
            fi

            if [ -n "$last_season" ]; then
                read -rp "  Season [$last_season] : " seasonNumberInput
                [ -z "$seasonNumberInput" ] && seasonNumberInput="$last_season"
            else
                read -rp "  Season : " seasonNumberInput
            fi
            [ -z "$seasonNumberInput" ] || [ "$(echo "$seasonNumberInput" | tr '[:upper:]' '[:lower:]')" == "back" ] && { in_mode=0; continue; }

            seasonNumber="Season $seasonNumberInput"
            seasonFolder="$TV_LIB/$showName/$seasonNumber"

            auto_ep=$(detect_next_episode "$seasonFolder" "$seasonNumberInput")
            read -rp "  Start Ep [$auto_ep] : " startEpInput
            [ "$(echo "$startEpInput" | tr '[:upper:]' '[:lower:]')" == "back" ] && { in_mode=0; continue; }
            startEp="${startEpInput:-$auto_ep}"

            read -rp "  Filter (1=Half-hr 15-35m, 2=Hour 35-65m, 3=All) [$last_filter] : " filterInput
            filterChoice="${filterInput:-$last_filter}"
            case "$filterChoice" in
                1) min_min=15; max_min=35; filter_label="Half-hour (15-35m)" ;;
                2) min_min=35; max_min=65; filter_label="Hour-long (35-65m)" ;;
                3) min_min=0;  max_min=0;  filter_label="All tracks" ;;
                *) echo -e "\n  ${RED}Invalid filter. Use 1, 2, or 3.${NC}"; sleep 1.2; continue ;;
            esac

            last_show="$showName"
            last_season="$seasonNumberInput"
            last_filter="$filterChoice"

            if [ "$dDrive" -ne 1 ]; then tempDir="$TEMP_DIR_MAIN"; else tempDir="$TEMP_DIR_ALT"; fi
            mkdir -p "$tempDir"

            season_pad=$(printf "%02d" "$((10#$seasonNumberInput))")
            ep_pad=$(printf "%02d" "$((10#$startEp))")

            echo ""
            echo -e "${GRAY}╭─ Ready ────────────────────────────────────────────${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}Disc   :${NC} $(get_disc_status)"
            echo -e "${GRAY}│${NC}  ${GRAY}Output :${NC} ${WHITE}${showName} - S${season_pad}E${ep_pad}.mkv ...${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}Filter :${NC} ${filter_label}"
            echo -e "${GRAY}│${NC}  ${GRAY}Dest   :${NC} ${GRAY}${seasonFolder}${NC}"
            echo -e "${GRAY}╰────────────────────────────────────────────────────${NC}"
            echo ""

            local_action=""
            while true; do
                if is_disc_ready; then
                    read -rp "  Press Enter to start (c = edit, h = home): " confirm
                else
                    echo -e "  ${YELLOW}No disc recognized — insert a disc first.${NC}"
                    read -rp "  Press Enter to re-check (c = edit, h = home): " confirm
                fi
                confirm=$(echo "$confirm" | tr '[:upper:]' '[:lower:]')
                if [ "$confirm" == "c" ] || [ "$confirm" == "h" ]; then
                    local_action="$confirm"
                    break
                fi
                is_disc_ready && break
            done
            [ "$local_action" == "c" ] && continue
            [ "$local_action" == "h" ] && { in_mode=0; continue; }

            mkdir -p "$seasonFolder"
            start_time=$(date +%s)

            print_step 1 4 "Extracting tracks with MakeMKV"
            $MAKEMKV_CMD mkv disc:0 all "$tempDir"
            makemkv_time=$(calc_time "$start_time")
            echo -e "  ${GREEN}✓${NC} MakeMKV done (${makemkv_time} min)"

            print_step 2 4 "Ejecting disc"
            eject_disc

            print_step 3 4 "Filtering & transcoding episodes"
            ep_num=$((10#$startEp))
            files_processed=0
            skipped_count=0
            for file in "$tempDir"/*.mkv; do
                [ -e "$file" ] || continue

                dur_min=$(probe_duration_min "$file")
                if [ "$min_min" -gt 0 ] && [ -n "$dur_min" ]; then
                    in_range=$(awk "BEGIN {print ($dur_min >= $min_min && $dur_min <= $max_min) ? 1 : 0}")
                    if [ "$in_range" -ne 1 ]; then
                        echo -e "  ${GRAY}Skipping $(basename "$file") (${dur_min}m)${NC}"
                        skipped_count=$((skipped_count + 1))
                        continue
                    fi
                fi

                cur_ep_pad=$(printf "%02d" "$ep_num")
                outName="${showName} - S${season_pad}E${cur_ep_pad}.mkv"
                outFile="$tempDir/$outName"

                dur_note=""
                [ -n "$dur_min" ] && dur_note=" (${dur_min}m)"
                echo -e "  ${GRAY}Encoding ${outName}${dur_note}...${NC}"
                start_handbrake=$(date +%s)
                HandBrakeCLI -i "$file" -o "$outFile" --all-subtitles --audio 1,1,2,3,4,5,6,7,8,9,10,11
                hb_time=$(calc_time "$start_handbrake")
                mv "$outFile" "$seasonFolder/"
                echo -e "  ${GREEN}✓${NC} ${outName} done (${hb_time} min)"
                ep_num=$((ep_num + 1))
                files_processed=$((files_processed + 1))
            done

            print_step 4 4 "Cleaning up temporary files"
            if [ "$files_processed" -gt 0 ]; then
                rm -f "$tempDir"/*
            else
                echo -e "  ${YELLOW}!${NC} No tracks matched filter — temp files kept in ${tempDir}"
            fi

            total_time=$(calc_time "$start_time")
            end_ep_pad=$(printf "%02d" $((ep_num - 1)))
            if [ "$files_processed" -gt 1 ]; then
                ep_summary="S${season_pad}E${ep_pad}–E${end_ep_pad}"
            elif [ "$files_processed" -eq 1 ]; then
                ep_summary="S${season_pad}E${ep_pad}"
            else
                ep_summary="0 episodes"
            fi
            echo ""
            echo -e "${GRAY}╭─ ${CYAN}✓ Complete${GRAY} ───────────────────────────────────────${NC}"
            echo -e "${GRAY}│${NC}  ${WHITE}${showName} — ${ep_summary}${NC} ${GRAY}(${skipped_count} skipped)${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}${files_processed} files • MakeMKV ${makemkv_time}m • Total ${total_time}m${NC}"
            echo -e "${GRAY}╰────────────────────────────────────────────────────${NC}"
            echo ""
            read -rp "  [r] Next disc  [h] Home  [Enter] Exit: " retry
            retry=$(echo "$retry" | tr '[:upper:]' '[:lower:]')
            if [ "$retry" == "r" ]; then
                continue
            elif [ "$retry" == "h" ]; then
                in_mode=0
            else
                in_mode=0
                finished=1
            fi
        done

    elif [ "$choice" == "d" ] || [ "$choice" == "3" ]; then
        if [ "$dDrive" -eq 0 ]; then
            dDrive=1
            echo -e "\n  ${YELLOW}Temp drive -> ${TEMP_DIR_ALT}${NC}"
        else
            dDrive=0
            echo -e "\n  ${GREEN}Temp drive -> ${TEMP_DIR_MAIN}${NC}"
        fi
        sleep 0.9

    elif [ "$choice" == "e" ] || [ "$choice" == "4" ]; then
        echo ""
        eject_disc
        sleep 1

    elif [ "$choice" == "q" ]; then
        finished=1

    else
        echo -e "\n  ${RED}Invalid choice.${NC}"
        sleep 0.9
    fi
done
