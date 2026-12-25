#!/bin/bash

# ==========================================
# CONFIGURATION PATHS (Adjust these as needed)
# ==========================================
MOVIE_LIB="/mnt/rowe/Movies and TV/Movies"
TV_LIB="/mnt/rowe/Movies and TV/TV Shows"

# Temp directories (Mimicking your C: and D: drive temp folders)
TEMP_DIR_MAIN="$HOME/tmp"
TEMP_DIR_ALT="/mnt/data/Temp"
# ==========================================

# ==========================================
# MONOCHROME THEME + COLOR POPS
# ==========================================
BOLD='\033[1m'
DIM='\033[2m'
ITALIC='\033[3m'
NC='\033[0m'

# Monochrome base
WHITE='\033[1;37m'
LIGHT='\033[0;37m'
GRAY='\033[0;90m'

# Selective color pops
POP_GREEN='\033[1;32m'
POP_CYAN='\033[1;36m'
POP_YELLOW='\033[1;33m'
POP_RED='\033[1;31m'

# Subtle pill badges
BADGE_VER='\033[1;30;47m'       # Black on white
BADGE_PRIMARY='\033[1;30;42m'   # Black on green
BADGE_ALT='\033[1;30;43m'       # Black on yellow
BADGE_MOVIE='\033[1;30;42m'     # Black on green
BADGE_TV='\033[1;30;46m'        # Black on cyan
BADGE_PRESET='\033[1;30;47m'    # Black on white

VERSION="v1.6"
EDITION="Linux Edition"
SESSION_RIPS=0

TAGLINES=(
    "Pop a disc in and let's build the library!"
    "Rescuing your shelves from plastic cases, one disc at a time."
    "MakeMKV + HandBrakeCLI locked & loaded."
    "Optical laser warmed up and ready to spin!"
    "Movie night starts right here."
)

# ==========================================
# SYSTEM & UI HELPER FUNCTIONS
# ==========================================
get_tagline() {
    local idx=$((RANDOM % ${#TAGLINES[@]}))
    echo "${TAGLINES[$idx]}"
}

get_free_space() {
    local target="$1"
    if [ -d "$target" ]; then
        df -h "$target" 2>/dev/null | awk 'NR==2 {print $4 " free"}'
    else
        local parent
        parent=$(dirname "$target")
        if [ -d "$parent" ]; then
            df -h "$parent" 2>/dev/null | awk 'NR==2 {print $4 " free"}'
        else
            echo "n/a"
        fi
    fi
}

get_disc_status() {
    local dev=""
    for d in /dev/sr0 /dev/cdrom /dev/dvd; do
        if [ -e "$d" ]; then
            dev="$d"
            break
        fi
    done
    if [ -z "$dev" ]; then
        echo "${GRAY}No optical drive detected${NC}"
        return
    fi
    local label
    label=$(lsblk -no LABEL "$dev" 2>/dev/null | head -n 1 | xargs)
    if [ -n "$label" ]; then
        echo "${POP_GREEN}●${NC} ${WHITE}${label}${NC}"
    else
        echo "${POP_YELLOW}○${NC} ${LIGHT}Drive ready${NC} ${GRAY}(${dev} — insert disc)${NC}"
    fi
}

check_path_badge() {
    local path="$1"
    if [ -d "$path" ]; then
        echo "${POP_GREEN}✓${NC}"
    else
        echo "${POP_RED}✗${NC}"
    fi
}

hr() {
    echo -e "${GRAY}──────────────────────────────────────────────────────────────${NC}"
}

print_logo() {
    echo -e "  ${WHITE}     @@@@@  ${GRAY}///////${NC}"
    echo -e "  ${WHITE}    @@@@@  ${GRAY}/////////${NC}"
    echo -e "  ${WHITE}   @@@@@  ${GRAY}/////////${NC}      ${WHITE}ROWE MEDIA SERVER${NC}  ${BADGE_VER} ${VERSION} ${NC}"
    echo -e "  ${WHITE}  @@@@@  ${GRAY}///////${NC}         ${LIGHT}Disc Ripper${NC} ${GRAY}• ${EDITION}${NC}"
    echo -e "  ${WHITE} @@@@@  ${GRAY}////${NC}             ${GRAY}${ITALIC}$(get_tagline)${NC}"
    echo -e "  ${WHITE}@@@@@  ${GRAY}///////${NC}"
    echo -e "  ${WHITE}@@@@@ ${GRAY}///////////${NC}"
}

print_splash() {
    clear
    echo ""
    echo -e "${GRAY}╭────────────────────────────────────────────────────────────╮${NC}"
    echo -e "${GRAY}│${NC}                                                            ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}         ${WHITE}     @@@@@  ${GRAY}///////${NC}                                ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}         ${WHITE}    @@@@@  ${GRAY}/////////${NC}                               ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}         ${WHITE}   @@@@@  ${GRAY}/////////${NC}    ${WHITE}ROWE MEDIA SERVER${NC}           ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}         ${WHITE}  @@@@@  ${GRAY}///////${NC}       ${LIGHT}Disc Ripper ${VERSION}${NC}             ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}         ${WHITE} @@@@@  ${GRAY}////${NC}           ${GRAY}${EDITION}${NC}               ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}         ${WHITE}@@@@@  ${GRAY}///////${NC}                                     ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}         ${WHITE}@@@@@ ${GRAY}///////////${NC}                                  ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}                                                            ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}           ${POP_CYAN}✦${NC} ${GRAY}Spinning up the optical deck...${NC} ${POP_CYAN}✦${NC}              ${GRAY}│${NC}"
    echo -e "${GRAY}╰────────────────────────────────────────────────────────────╯${NC}"
    echo ""
    sleep 1.2
    clear
}

print_step() {
    local step="$1"
    local total="$2"
    local label="$3"
    local bar_width=20
    local filled=$(( step * bar_width / total ))
    local empty=$(( bar_width - filled ))
    local bar_fill=""
    local bar_empty=""
    for ((i=0; i<filled; i++)); do bar_fill+="█"; done
    for ((i=0; i<empty; i++)); do bar_empty+="░"; done

    echo ""
    echo -e "${GRAY}[${POP_GREEN}${bar_fill}${GRAY}${bar_empty}]${NC} ${WHITE}${step}/${total}${NC} ${GRAY}•${NC} ${WHITE}${label}${NC}"
    hr
}

print_ok()   { echo -e "  ${POP_GREEN}✓${NC} ${LIGHT}$1${NC}"; }
print_info() { echo -e "  ${POP_CYAN}ℹ${NC} ${LIGHT}$1${NC}"; }
print_warn() { echo -e "  ${POP_YELLOW}⚠${NC} ${LIGHT}$1${NC}"; }
print_err()  { echo -e "  ${POP_RED}✗${NC} ${LIGHT}$1${NC}"; }

print_mode_header() {
    local badge="$1"
    local title="$2"
    local subtitle="$3"
    clear
    echo ""
    echo -e "${GRAY}╭────────────────────────────────────────────────────────────${NC}"
    echo -e "${GRAY}│${NC}  ${badge}  ${WHITE}${title}${NC}"
    echo -e "${GRAY}│${NC}  ${GRAY}${subtitle}${NC}"
    echo -e "${GRAY}╰────────────────────────────────────────────────────────────${NC}"
    echo ""
}

print_home_screen() {
    local active_temp temp_badge free_space movie_ok tv_ok disc_info
    if [ "$dDrive" -eq 0 ]; then
        active_temp="$TEMP_DIR_MAIN"
        temp_badge="${BADGE_PRIMARY} PRIMARY ${NC}"
    else
        active_temp="$TEMP_DIR_ALT"
        temp_badge="${BADGE_ALT} ALTERNATE ${NC}"
    fi

    free_space=$(get_free_space "$active_temp")
    movie_ok=$(check_path_badge "$MOVIE_LIB")
    tv_ok=$(check_path_badge "$TV_LIB")
    disc_info=$(get_disc_status)

    clear
    echo ""
    print_logo
    echo ""
    echo -e "${GRAY}╭─ DASHBOARD ────────────────────────────────────────────────${NC}"
    echo -e "${GRAY}│${NC}  ${GRAY}Optical   :${NC} ${disc_info}"
    echo -e "${GRAY}│${NC}  ${GRAY}Temp Dir  :${NC} ${temp_badge} ${LIGHT}${active_temp}${NC} ${GRAY}(${free_space})${NC}"
    echo -e "${GRAY}│${NC}  ${GRAY}Movies    :${NC} ${movie_ok} ${GRAY}${MOVIE_LIB}${NC}"
    echo -e "${GRAY}│${NC}  ${GRAY}TV Shows  :${NC} ${tv_ok} ${GRAY}${TV_LIB}${NC}"
    if [ -n "$PRESET_TYPE" ]; then
        local preset_label="DVD (480p)"
        [ "$PRESET_TYPE" == "b" ] && preset_label="Blu-Ray (1080p)"
        echo -e "${GRAY}│${NC}  ${GRAY}Preset    :${NC} ${BADGE_PRESET} ${preset_label} ${NC}"
    fi
    if [ "$SESSION_RIPS" -gt 0 ]; then
        echo -e "${GRAY}│${NC}  ${GRAY}Session   :${NC} ${POP_GREEN}★${NC} ${WHITE}${SESSION_RIPS}${NC} ${GRAY}disc(s) ripped this session${NC}"
    fi
    echo -e "${GRAY}╰────────────────────────────────────────────────────────────${NC}"
    echo ""
    echo -e "${GRAY}╭─ SELECT MODE ──────────────────────────────────────────────╮${NC}"
    echo -e "${GRAY}│${NC}                                                            ${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}   ${POP_GREEN}[1 / m]${NC}  ${WHITE}Movie Mode      ${NC}${GRAY}Rip feature, tag & file by year ${NC}${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}   ${POP_CYAN}[2 / t]${NC}  ${WHITE}TV Show Mode    ${NC}${GRAY}Rip all tracks to Season folder ${NC}${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}   ${POP_YELLOW}[3 / d]${NC}  ${WHITE}Temp Drive      ${NC}${GRAY}Switch Primary ↔ Alternate dir  ${NC}${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}   ${WHITE}[4 / e]${NC}  ${WHITE}Eject Disc      ${NC}${GRAY}Pop open the optical drive tray ${NC}${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}   ${POP_RED}[q]    ${NC}  ${WHITE}Quit            ${NC}${GRAY}Exit Rowe Disc Ripper           ${NC}${GRAY}│${NC}"
    echo -e "${GRAY}│${NC}                                                            ${GRAY}│${NC}"
    echo -e "${GRAY}╰────────────────────────────────────────────────────────────╯${NC}"
    echo ""
}

eject_disc() {
    if eject /dev/cdrom 2>/dev/null || eject 2>/dev/null; then
        print_ok "Disc tray ejected!"
    else
        print_warn "Could not eject disc automatically."
    fi
}

# Helper function to calculate minutes elapsed
calc_time() {
    local start=$1
    local end
    end=$(date +%s)
    local diff=$((end - start))
    awk "BEGIN {printf \"%.2f\", $diff/60}"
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
        *) print_err "Unknown parameter passed: $1"; exit 1 ;;
    esac
done

if [ "$SKIP_INTRO" -eq 0 ]; then
    print_splash
fi

finished=0
dDrive=0

# ==========================================
# DEPENDENCY CHECKS
# ==========================================
if command -v makemkvcon &> /dev/null; then
    MAKEMKV_CMD="makemkvcon"
elif command -v makemkv.makemkvcon &> /dev/null; then
    MAKEMKV_CMD="makemkv.makemkvcon"
else
    print_err "MakeMKV is not installed or not in PATH."
    print_warn "If you installed via snap, ensure /snap/bin is in your system PATH."
    read -rp "Press Enter to exit..."
    exit 1
fi

if ! command -v HandBrakeCLI &> /dev/null; then
    print_err "HandBrakeCLI is not installed or not in PATH."
    print_warn "Please install HandBrakeCLI for Linux (e.g., sudo apt install handbrake-cli)."
    read -rp "Press Enter to exit..."
    exit 1
fi

# ==========================================
# MAIN LOOP
# ==========================================
while [ "$finished" -ne 1 ]; do
    print_home_screen
    echo -ne "  ${POP_CYAN}❯${NC} ${WHITE}Choose an option${NC} ${GRAY}[1-4 / m,t,d,e,q]:${NC} "
    read -r choice
    choice=$(echo "$choice" | tr '[:upper:]' '[:lower:]')

    if [ "$choice" == "m" ] || [ "$choice" == "1" ]; then
        # MOVIE MODE
        in_mode=1
        while [ "$in_mode" -eq 1 ]; do
            print_mode_header "${BADGE_MOVIE} MOVIE MODE ${NC}" "Single Feature Rip" "For movies only. Type 'back' at title to return home."

            echo -ne "  ${POP_GREEN}❯${NC} ${WHITE}Movie title:${NC} "
            read -r movie
            if [ "$(echo "$movie" | tr '[:upper:]' '[:lower:]')" == "back" ] || [ -z "$movie" ]; then
                in_mode=0
                continue
            fi

            echo -ne "  ${POP_GREEN}❯${NC} ${WHITE}Release year:${NC} "
            read -r year
            if [ "$(echo "$year" | tr '[:upper:]' '[:lower:]')" == "back" ]; then
                in_mode=0
                continue
            fi

            if [ -n "$PRESET_TYPE" ]; then
                quality_input="$PRESET_TYPE"
            else
                echo -ne "  ${POP_GREEN}❯${NC} ${WHITE}Disc type${NC} ${GRAY}(b = Blu-Ray 1080p, d = DVD 480p):${NC} "
                read -r quality_input
            fi
            quality_input=$(echo "$quality_input" | tr '[:upper:]' '[:lower:]')

            if [ "$quality_input" == "b" ]; then
                quality="- 1080p"
                quality_badge="${POP_CYAN}Blu-Ray (1080p)${NC}"
            elif [ "$quality_input" == "d" ]; then
                quality="- 480p"
                quality_badge="${POP_YELLOW}DVD (480p)${NC}"
            else
                echo ""
                print_err "Invalid disc type entered. Please use 'b' or 'd'."
                sleep 1.4
                continue
            fi

            title="$movie $year $quality"

            if [ "$dDrive" -ne 1 ]; then
                dir="$TEMP_DIR_MAIN"
            else
                dir="$TEMP_DIR_ALT"
            fi

            mkdir -p "$dir"
            temp_free=$(get_free_space "$dir")

            baseName="$title"
            file_name_formatted=$(echo "$baseName" | tr '[:upper:]' '[:lower:]' | tr '_' ' ')
            outFile="$dir/${file_name_formatted}.mkv"
            yearDir="$MOVIE_LIB/$year"

            echo ""
            echo -e "${GRAY}╭─ READY TO RIP ─────────────────────────────────────────────${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}Output    :${NC} ${WHITE}${file_name_formatted}.mkv${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}Format    :${NC} ${quality_badge}"
            echo -e "${GRAY}│${NC}  ${GRAY}Library   :${NC} ${LIGHT}${yearDir}${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}Temp Dir  :${NC} ${GRAY}${dir} (${temp_free})${NC}"
            echo -e "${GRAY}╰────────────────────────────────────────────────────────────${NC}"
            echo ""
            echo -ne "  ${POP_GREEN}❯${NC} ${WHITE}Press [Enter] to start${NC} ${GRAY}or type [c] to edit / [h] for home:${NC} "
            read -r confirm
            confirm=$(echo "$confirm" | tr '[:upper:]' '[:lower:]')
            if [ "$confirm" == "c" ]; then
                continue
            elif [ "$confirm" == "h" ]; then
                in_mode=0
                continue
            fi

            start_time=$(date +%s)

            print_step 1 5 "Extracting tracks with MakeMKV"
            $MAKEMKV_CMD mkv disc:0 all "$dir"
            makemkv_time=$(calc_time "$start_time")
            print_ok "MakeMKV completed in ${POP_YELLOW}${makemkv_time} min${NC}"

            print_step 2 5 "Selecting main feature & removing extras"
            file=$(ls -S "$dir"/*.mkv 2>/dev/null | head -n 1)
            print_info "Main feature: ${WHITE}$(basename "$file")${NC}"
            find "$dir" -type f -name "*.mkv" ! -path "$file" -delete
            print_ok "Unnecessary tracks removed"

            print_step 3 5 "Ejecting disc"
            eject_disc

            print_step 4 5 "Transcoding with HandBrakeCLI"
            start_handbrake=$(date +%s)
            HandBrakeCLI -i "$file" -o "$outFile" --all-subtitles --audio 1,1,2,3,4,5,6,7,8,9,10,11
            hb_time=$(calc_time "$start_handbrake")
            print_ok "HandBrake completed in ${POP_YELLOW}${hb_time} min${NC}"

            print_step 5 5 "Moving movie to library & cleaning up"
            mkdir -p "$yearDir"

            if mv "$outFile" "$yearDir/"; then
                moveSuccess=true
                SESSION_RIPS=$((SESSION_RIPS + 1))
                print_ok "Moved to ${WHITE}${yearDir}/${file_name_formatted}.mkv${NC}"
            else
                moveSuccess=false
                print_err "Failed to move the movie to the library. Temporary directory will not be cleaned up."
            fi

            if [ "$moveSuccess" = true ]; then
                rm -f "$dir"/*
                print_ok "Temporary files cleaned up"
            else
                print_warn "Skipping cleanup to preserve temporary files."
            fi

            total_time=$(calc_time "$start_time")
            echo ""
            echo -e "${GRAY}╭─ ${POP_GREEN}✓${GRAY} MOVIE COMPLETE — POPCORN READY! ────────────────────────${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}Movie     :${NC} ${WHITE}${file_name_formatted}.mkv${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}MakeMKV   :${NC} ${LIGHT}${makemkv_time} min${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}HandBrake :${NC} ${LIGHT}${hb_time} min${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}Total     :${NC} ${POP_GREEN}${total_time} min${NC}"
            echo -e "${GRAY}╰────────────────────────────────────────────────────────────${NC}"
            echo ""

            echo -ne "  ${POP_CYAN}❯${NC} ${WHITE}[r]${NC} ${LIGHT}Rip another movie${NC}  ${WHITE}[h]${NC} ${LIGHT}Home menu${NC}  ${GRAY}[Enter] Exit:${NC} "
            read -r retry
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
            print_mode_header "${BADGE_TV} TV SHOW MODE ${NC}" "Multi-Track Episode Rip" "For TV shows & mini-series. Type 'back' at name to return home."

            echo -ne "  ${POP_CYAN}❯${NC} ${WHITE}TV Show name:${NC} "
            read -r showName
            if [ "$(echo "$showName" | tr '[:upper:]' '[:lower:]')" == "back" ] || [ -z "$showName" ]; then
                in_mode=0
                continue
            fi

            echo -ne "  ${POP_CYAN}❯${NC} ${WHITE}Season number${NC} ${GRAY}(digit):${NC} "
            read -r seasonNumberInput
            if [ "$(echo "$seasonNumberInput" | tr '[:upper:]' '[:lower:]')" == "back" ]; then
                in_mode=0
                continue
            fi
            seasonNumber="Season $seasonNumberInput"

            echo -ne "  ${POP_CYAN}❯${NC} ${WHITE}Disc number:${NC} "
            read -r diskNumber

            seasonFolder="$TV_LIB/$showName/$seasonNumber"

            if [ "$dDrive" -ne 1 ]; then
                tempDir="$TEMP_DIR_MAIN"
            else
                tempDir="$TEMP_DIR_ALT"
            fi

            mkdir -p "$tempDir"
            temp_free=$(get_free_space "$tempDir")

            echo ""
            echo -e "${GRAY}╭─ READY TO RIP ─────────────────────────────────────────────${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}Show      :${NC} ${WHITE}${showName} — ${seasonNumber} (Disk ${diskNumber})${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}Library   :${NC} ${LIGHT}${seasonFolder}${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}Temp Dir  :${NC} ${GRAY}${tempDir} (${temp_free})${NC}"
            echo -e "${GRAY}╰────────────────────────────────────────────────────────────${NC}"
            echo ""
            echo -ne "  ${POP_CYAN}❯${NC} ${WHITE}Press [Enter] to start${NC} ${GRAY}or type [c] to edit / [h] for home:${NC} "
            read -r confirm
            confirm=$(echo "$confirm" | tr '[:upper:]' '[:lower:]')
            if [ "$confirm" == "c" ]; then
                continue
            elif [ "$confirm" == "h" ]; then
                in_mode=0
                continue
            fi

            mkdir -p "$seasonFolder"
            start_time=$(date +%s)

            print_step 1 4 "Extracting all tracks with MakeMKV"
            $MAKEMKV_CMD mkv disc:0 all "$tempDir"
            makemkv_time=$(calc_time "$start_time")
            print_ok "MakeMKV completed in ${POP_YELLOW}${makemkv_time} min${NC}"

            print_step 2 4 "Ejecting disc"
            eject_disc

            print_step 3 4 "Transcoding tracks with HandBrakeCLI"
            fileNumber=1
            for file in "$tempDir"/*.mkv; do
                [ -e "$file" ] || continue

                baseName="$showName Disk$diskNumber File$fileNumber"
                outFile="$tempDir/$baseName.mkv"

                echo ""
                print_info "Encoding File ${fileNumber}: ${WHITE}${baseName}.mkv${NC}"
                start_handbrake=$(date +%s)
                HandBrakeCLI -i "$file" -o "$outFile" --all-subtitles --audio 1,1,2,3,4,5,6,7,8,9,10,11
                hb_time=$(calc_time "$start_handbrake")
                print_ok "File ${fileNumber} encoded in ${POP_YELLOW}${hb_time} min${NC}"

                mv "$outFile" "$seasonFolder/"
                print_ok "Moved to ${WHITE}${seasonFolder}/${baseName}.mkv${NC}"
                fileNumber=$((fileNumber + 1))
            done

            print_step 4 4 "Cleaning up temporary files"
            rm -f "$tempDir"/*
            print_ok "Temporary files cleaned up"

            total_time=$(calc_time "$start_time")
            files_processed=$((fileNumber - 1))
            SESSION_RIPS=$((SESSION_RIPS + 1))
            echo ""
            echo -e "${GRAY}╭─ ${POP_CYAN}✓${GRAY} TV DISC COMPLETE — BINGE-READY! ────────────────────────${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}Show      :${NC} ${WHITE}${showName} — ${seasonNumber} (Disk ${diskNumber})${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}Tracks    :${NC} ${POP_GREEN}${files_processed} file(s) moved${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}MakeMKV   :${NC} ${LIGHT}${makemkv_time} min${NC}"
            echo -e "${GRAY}│${NC}  ${GRAY}Total     :${NC} ${POP_CYAN}${total_time} min${NC}"
            echo -e "${GRAY}╰────────────────────────────────────────────────────────────${NC}"
            echo ""

            echo -ne "  ${POP_CYAN}❯${NC} ${WHITE}[r]${NC} ${LIGHT}Rip another disc${NC}  ${WHITE}[h]${NC} ${LIGHT}Home menu${NC}  ${GRAY}[Enter] Exit:${NC} "
            read -r retry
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
        echo ""
        if [ "$dDrive" -eq 0 ]; then
            print_warn "Switched to Alternate Temp Drive: ${WHITE}${TEMP_DIR_ALT}${NC}"
            print_info "Press 'd' or '3' again to switch back to primary (${TEMP_DIR_MAIN})."
            dDrive=1
        else
            print_ok "Switched back to Primary Temp Drive: ${WHITE}${TEMP_DIR_MAIN}${NC}"
            dDrive=0
        fi
        sleep 1.3

    elif [ "$choice" == "e" ] || [ "$choice" == "4" ]; then
        echo ""
        eject_disc
        sleep 1.2

    elif [ "$choice" == "q" ]; then
        echo ""
        echo -e "  ${POP_CYAN}✦${NC} ${WHITE}See you next movie night!${NC}"
        echo ""
        finished=1

    else
        echo ""
        print_err "Invalid choice. Enter 1-4, or m / t / d / e / q."
        sleep 1.3
    fi
done
