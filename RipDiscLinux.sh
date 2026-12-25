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
# TERMINAL COLORS & VIBRANT PALETTE
# ==========================================
BOLD='\033[1m'
DIM='\033[2m'
ITALIC='\033[3m'
NC='\033[0m'

# Standard & Bright ANSI
RED='\033[0;31m'
BRED='\033[1;31m'
GREEN='\033[0;32m'
BGREEN='\033[1;32m'
YELLOW='\033[0;33m'
BYELLOW='\033[1;33m'
BLUE='\033[0;34m'
BBLUE='\033[1;34m'
MAGENTA='\033[0;35m'
BMAGENTA='\033[1;35m'
CYAN='\033[0;36m'
BCYAN='\033[1;36m'
WHITE='\033[1;37m'
GRAY='\033[0;90m'

# 256-Color Vibrant Accents
C_NEON_CYAN='\033[1;38;5;51m'
C_SKY='\033[1;38;5;39m'
C_INDIGO='\033[1;38;5;99m'
C_PINK='\033[1;38;5;213m'
C_CORAL='\033[1;38;5;203m'
C_GOLD='\033[1;38;5;220m'
C_MINT='\033[1;38;5;48m'
C_LAVENDER='\033[0;38;5;183m'
C_SLATE='\033[0;38;5;245m'

# Pill Badges (Background + Bold Foreground)
BADGE_PRIMARY='\033[1;30;48;5;48m'
BADGE_ALT='\033[1;30;48;5;220m'
BADGE_MOVIE='\033[1;30;48;5;48m'
BADGE_TV='\033[1;37;48;5;33m'
BADGE_PRESET='\033[1;37;48;5;129m'
BADGE_VER='\033[1;30;48;5;51m'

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
        echo "${C_SLATE}No optical drive detected${NC}"
        return
    fi
    local label
    label=$(lsblk -no LABEL "$dev" 2>/dev/null | head -n 1 | xargs)
    if [ -n "$label" ]; then
        echo "${C_MINT}● Disc Ready:${NC} ${WHITE}${label}${NC}"
    else
        echo "${C_GOLD}○ Drive Ready${NC} ${C_SLATE}(${dev} — insert disc)${NC}"
    fi
}

check_path_badge() {
    local path="$1"
    if [ -d "$path" ]; then
        echo "${C_MINT}✓${NC}"
    else
        echo "${C_CORAL}✗${NC}"
    fi
}

hr() {
    local color="${1:-$C_SLATE}"
    echo -e "${color}──────────────────────────────────────────────────────────────${NC}"
}

print_logo() {
    echo -e "  ${C_NEON_CYAN}     @@@@@  ${C_SKY}///////${NC}"
    echo -e "  ${C_NEON_CYAN}    @@@@@  ${C_SKY}/////////${NC}"
    echo -e "  ${C_NEON_CYAN}   @@@@@  ${C_INDIGO}/////////${NC}      ${WHITE}ROWE MEDIA SERVER${NC}  ${BADGE_VER} ${VERSION} ${NC}"
    echo -e "  ${C_SKY}  @@@@@  ${C_INDIGO}///////${NC}         ${C_PINK}✦ Disc Ripper${NC} ${C_SLATE}• ${EDITION}${NC}"
    echo -e "  ${C_SKY} @@@@@  ${C_PINK}////${NC}             ${C_LAVENDER}${ITALIC}$(get_tagline)${NC}"
    echo -e "  ${C_INDIGO}@@@@@  ${C_PINK}///////${NC}"
    echo -e "  ${C_PINK}@@@@@ ${C_GOLD}///////////${NC}"
}

print_splash() {
    clear
    echo ""
    echo -e "${C_NEON_CYAN}╭────────────────────────────────────────────────────────────╮${NC}"
    echo -e "${C_NEON_CYAN}│${NC}                                                            ${C_NEON_CYAN}│${NC}"
    echo -e "${C_NEON_CYAN}│${NC}         ${C_NEON_CYAN}     @@@@@  ${C_SKY}///////${NC}                                ${C_NEON_CYAN}│${NC}"
    echo -e "${C_SKY}│${NC}         ${C_NEON_CYAN}    @@@@@  ${C_SKY}/////////${NC}                               ${C_SKY}│${NC}"
    echo -e "${C_SKY}│${NC}         ${C_NEON_CYAN}   @@@@@  ${C_INDIGO}/////////${NC}    ${WHITE}ROWE MEDIA SERVER${NC}           ${C_SKY}│${NC}"
    echo -e "${C_INDIGO}│${NC}         ${C_SKY}  @@@@@  ${C_INDIGO}///////${NC}       ${C_PINK}✦ Disc Ripper ${VERSION}${NC}           ${C_INDIGO}│${NC}"
    echo -e "${C_INDIGO}│${NC}         ${C_SKY} @@@@@  ${C_PINK}////${NC}           ${C_LAVENDER}${EDITION}${NC}               ${C_INDIGO}│${NC}"
    echo -e "${C_PINK}│${NC}         ${C_INDIGO}@@@@@  ${C_PINK}///////${NC}                                     ${C_PINK}│${NC}"
    echo -e "${C_PINK}│${NC}         ${C_PINK}@@@@@ ${C_GOLD}///////////${NC}                                  ${C_PINK}│${NC}"
    echo -e "${C_PINK}│${NC}                                                            ${C_PINK}│${NC}"
    echo -e "${C_GOLD}│${NC}           ${C_GOLD}✦${NC} ${C_LAVENDER}Spinning up the optical deck...${NC} ${C_GOLD}✦${NC}              ${C_GOLD}│${NC}"
    echo -e "${C_GOLD}╰────────────────────────────────────────────────────────────╯${NC}"
    echo ""
    sleep 1.3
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
    echo -e "${C_NEON_CYAN}[${C_MINT}${bar_fill}${C_SLATE}${bar_empty}${C_NEON_CYAN}]${NC} ${C_GOLD}Step ${step}/${total}${NC} ${C_SLATE}•${NC} ${WHITE}${label}${NC}"
    hr "$C_SLATE"
}

print_ok()   { echo -e "  ${C_MINT}✓${NC} $1"; }
print_info() { echo -e "  ${C_SKY}ℹ${NC} $1"; }
print_warn() { echo -e "  ${C_GOLD}⚠${NC} ${YELLOW}$1${NC}"; }
print_err()  { echo -e "  ${C_CORAL}✗${NC} ${BRED}$1${NC}"; }

print_mode_header() {
    local badge="$1"
    local title="$2"
    local subtitle="$3"
    local color="$4"
    clear
    echo ""
    echo -e "${color}╭────────────────────────────────────────────────────────────${NC}"
    echo -e "${color}│${NC}  ${badge}  ${WHITE}${title}${NC}"
    echo -e "${color}│${NC}  ${C_SLATE}${subtitle}${NC}"
    echo -e "${color}╰────────────────────────────────────────────────────────────${NC}"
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
    echo -e "${C_INDIGO}╭─ ✦ DASHBOARD ──────────────────────────────────────────────${NC}"
    echo -e "${C_INDIGO}│${NC}  ${C_LAVENDER}Optical   :${NC} ${disc_info}"
    echo -e "${C_INDIGO}│${NC}  ${C_LAVENDER}Temp Dir  :${NC} ${temp_badge} ${C_NEON_CYAN}${active_temp}${NC} ${C_SLATE}(${C_GOLD}${free_space}${C_SLATE})${NC}"
    echo -e "${C_INDIGO}│${NC}  ${C_LAVENDER}Movies    :${NC} ${movie_ok} ${C_SLATE}${MOVIE_LIB}${NC}"
    echo -e "${C_INDIGO}│${NC}  ${C_LAVENDER}TV Shows  :${NC} ${tv_ok} ${C_SLATE}${TV_LIB}${NC}"
    if [ -n "$PRESET_TYPE" ]; then
        local preset_label="DVD (480p)"
        [ "$PRESET_TYPE" == "b" ] && preset_label="Blu-Ray (1080p)"
        echo -e "${C_INDIGO}│${NC}  ${C_LAVENDER}Preset    :${NC} ${BADGE_PRESET} ${preset_label} ${NC}"
    fi
    if [ "$SESSION_RIPS" -gt 0 ]; then
        echo -e "${C_INDIGO}│${NC}  ${C_LAVENDER}Session   :${NC} ${C_MINT}★ ${SESSION_RIPS} disc(s) ripped this session${NC}"
    fi
    echo -e "${C_INDIGO}╰────────────────────────────────────────────────────────────${NC}"
    echo ""
    echo -e "${C_NEON_CYAN}╭─ ✦ WHAT WOULD YOU LIKE TO DO? ─────────────────────────────╮${NC}"
    echo -e "${C_NEON_CYAN}│${NC}                                                            ${C_NEON_CYAN}│${NC}"
    echo -e "${C_NEON_CYAN}│${NC}   ${C_MINT}[1 / m]${NC}  ${WHITE}Movie Mode      ${NC}${C_SLATE}Rip feature, tag & file by year ${NC}${C_NEON_CYAN}│${NC}"
    echo -e "${C_SKY}│${NC}   ${C_SKY}[2 / t]${NC}  ${WHITE}TV Show Mode    ${NC}${C_SLATE}Rip all tracks to Season folder ${NC}${C_SKY}│${NC}"
    echo -e "${C_INDIGO}│${NC}   ${C_GOLD}[3 / d]${NC}  ${WHITE}Temp Drive      ${NC}${C_SLATE}Switch Primary ↔ Alternate dir  ${NC}${C_INDIGO}│${NC}"
    echo -e "${C_PINK}│${NC}   ${C_PINK}[4 / e]${NC}  ${WHITE}Eject Disc      ${NC}${C_SLATE}Pop open the optical drive tray ${NC}${C_PINK}│${NC}"
    echo -e "${C_CORAL}│${NC}   ${C_CORAL}[q]    ${NC}  ${WHITE}Quit            ${NC}${C_SLATE}Exit Rowe Disc Ripper           ${NC}${C_CORAL}│${NC}"
    echo -e "${C_CORAL}│${NC}                                                            ${C_CORAL}│${NC}"
    echo -e "${C_NEON_CYAN}╰────────────────────────────────────────────────────────────╯${NC}"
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
    echo -ne "  ${C_PINK}❯${NC} ${WHITE}Choose an option${NC} ${C_SLATE}[1-4 / m,t,d,e,q]:${NC} "
    read -r choice
    choice=$(echo "$choice" | tr '[:upper:]' '[:lower:]')

    if [ "$choice" == "m" ] || [ "$choice" == "1" ]; then
        # MOVIE MODE
        in_mode=1
        while [ "$in_mode" -eq 1 ]; do
            print_mode_header "${BADGE_MOVIE} MOVIE MODE ${NC}" "Single Feature Rip" "For movies only. Type 'back' at title to return home." "$C_MINT"

            echo -ne "  ${C_MINT}❯${NC} ${WHITE}Movie title:${NC} "
            read -r movie
            if [ "$(echo "$movie" | tr '[:upper:]' '[:lower:]')" == "back" ] || [ -z "$movie" ]; then
                in_mode=0
                continue
            fi

            echo -ne "  ${C_MINT}❯${NC} ${WHITE}Release year:${NC} "
            read -r year
            if [ "$(echo "$year" | tr '[:upper:]' '[:lower:]')" == "back" ]; then
                in_mode=0
                continue
            fi

            if [ -n "$PRESET_TYPE" ]; then
                quality_input="$PRESET_TYPE"
            else
                echo -ne "  ${C_MINT}❯${NC} ${WHITE}Disc type${NC} ${C_SLATE}(${C_SKY}b${C_SLATE} = Blu-Ray 1080p, ${C_GOLD}d${C_SLATE} = DVD 480p):${NC} "
                read -r quality_input
            fi
            quality_input=$(echo "$quality_input" | tr '[:upper:]' '[:lower:]')

            if [ "$quality_input" == "b" ]; then
                quality="- 1080p"
                quality_badge="${C_SKY}Blu-Ray (1080p)${NC}"
            elif [ "$quality_input" == "d" ]; then
                quality="- 480p"
                quality_badge="${C_GOLD}DVD (480p)${NC}"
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
            echo -e "${C_MINT}╭─ ✦ READY TO RIP ───────────────────────────────────────────${NC}"
            echo -e "${C_MINT}│${NC}  ${C_LAVENDER}Output    :${NC} ${WHITE}${file_name_formatted}.mkv${NC}"
            echo -e "${C_MINT}│${NC}  ${C_LAVENDER}Format    :${NC} ${quality_badge}"
            echo -e "${C_MINT}│${NC}  ${C_LAVENDER}Library   :${NC} ${C_NEON_CYAN}${yearDir}${NC}"
            echo -e "${C_MINT}│${NC}  ${C_LAVENDER}Temp Dir  :${NC} ${C_SLATE}${dir} (${C_GOLD}${temp_free}${C_SLATE})${NC}"
            echo -e "${C_MINT}╰────────────────────────────────────────────────────────────${NC}"
            echo ""
            echo -ne "  ${C_GOLD}❯${NC} ${WHITE}Press [Enter] to start${NC} ${C_SLATE}or type [c] to edit / [h] for home:${NC} "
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
            print_ok "MakeMKV completed in ${C_GOLD}${makemkv_time} min${NC}"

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
            print_ok "HandBrake completed in ${C_GOLD}${hb_time} min${NC}"

            print_step 5 5 "Moving movie to library & cleaning up"
            mkdir -p "$yearDir"

            if mv "$outFile" "$yearDir/"; then
                moveSuccess=true
                SESSION_RIPS=$((SESSION_RIPS + 1))
                print_ok "Moved to ${C_NEON_CYAN}${yearDir}/${file_name_formatted}.mkv${NC}"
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
            echo -e "${C_MINT}╭─ ★ MOVIE COMPLETE — POPCORN READY! ────────────────────────${NC}"
            echo -e "${C_MINT}│${NC}  ${C_LAVENDER}Movie     :${NC} ${WHITE}${file_name_formatted}.mkv${NC}"
            echo -e "${C_MINT}│${NC}  ${C_LAVENDER}MakeMKV   :${NC} ${C_GOLD}${makemkv_time} min${NC}"
            echo -e "${C_MINT}│${NC}  ${C_LAVENDER}HandBrake :${NC} ${C_GOLD}${hb_time} min${NC}"
            echo -e "${C_MINT}│${NC}  ${C_LAVENDER}Total     :${NC} ${C_NEON_CYAN}${total_time} min${NC}"
            echo -e "${C_MINT}╰────────────────────────────────────────────────────────────${NC}"
            echo ""

            echo -ne "  ${C_PINK}❯${NC} ${C_MINT}[r]${NC} Rip another movie  ${C_SKY}[h]${NC} Home menu  ${C_SLATE}[Enter] Exit:${NC} "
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
            print_mode_header "${BADGE_TV} TV SHOW MODE ${NC}" "Multi-Track Episode Rip" "For TV shows & mini-series. Type 'back' at name to return home." "$C_SKY"

            echo -ne "  ${C_SKY}❯${NC} ${WHITE}TV Show name:${NC} "
            read -r showName
            if [ "$(echo "$showName" | tr '[:upper:]' '[:lower:]')" == "back" ] || [ -z "$showName" ]; then
                in_mode=0
                continue
            fi

            echo -ne "  ${C_SKY}❯${NC} ${WHITE}Season number${NC} ${C_SLATE}(digit):${NC} "
            read -r seasonNumberInput
            if [ "$(echo "$seasonNumberInput" | tr '[:upper:]' '[:lower:]')" == "back" ]; then
                in_mode=0
                continue
            fi
            seasonNumber="Season $seasonNumberInput"

            echo -ne "  ${C_SKY}❯${NC} ${WHITE}Disc number:${NC} "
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
            echo -e "${C_SKY}╭─ ✦ READY TO RIP ───────────────────────────────────────────${NC}"
            echo -e "${C_SKY}│${NC}  ${C_LAVENDER}Show      :${NC} ${WHITE}${showName} — ${seasonNumber} (Disk ${diskNumber})${NC}"
            echo -e "${C_SKY}│${NC}  ${C_LAVENDER}Library   :${NC} ${C_NEON_CYAN}${seasonFolder}${NC}"
            echo -e "${C_SKY}│${NC}  ${C_LAVENDER}Temp Dir  :${NC} ${C_SLATE}${tempDir} (${C_GOLD}${temp_free}${C_SLATE})${NC}"
            echo -e "${C_SKY}╰────────────────────────────────────────────────────────────${NC}"
            echo ""
            echo -ne "  ${C_GOLD}❯${NC} ${WHITE}Press [Enter] to start${NC} ${C_SLATE}or type [c] to edit / [h] for home:${NC} "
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
            print_ok "MakeMKV completed in ${C_GOLD}${makemkv_time} min${NC}"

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
                print_ok "File ${fileNumber} encoded in ${C_GOLD}${hb_time} min${NC}"

                mv "$outFile" "$seasonFolder/"
                print_ok "Moved to ${C_NEON_CYAN}${seasonFolder}/${baseName}.mkv${NC}"
                fileNumber=$((fileNumber + 1))
            done

            print_step 4 4 "Cleaning up temporary files"
            rm -f "$tempDir"/*
            print_ok "Temporary files cleaned up"

            total_time=$(calc_time "$start_time")
            files_processed=$((fileNumber - 1))
            SESSION_RIPS=$((SESSION_RIPS + 1))
            echo ""
            echo -e "${C_SKY}╭─ ★ TV DISC COMPLETE — BINGE-READY! ────────────────────────${NC}"
            echo -e "${C_SKY}│${NC}  ${C_LAVENDER}Show      :${NC} ${WHITE}${showName} — ${seasonNumber} (Disk ${diskNumber})${NC}"
            echo -e "${C_SKY}│${NC}  ${C_LAVENDER}Tracks    :${NC} ${C_MINT}${files_processed} file(s) moved${NC}"
            echo -e "${C_SKY}│${NC}  ${C_LAVENDER}MakeMKV   :${NC} ${C_GOLD}${makemkv_time} min${NC}"
            echo -e "${C_SKY}│${NC}  ${C_LAVENDER}Total     :${NC} ${C_NEON_CYAN}${total_time} min${NC}"
            echo -e "${C_SKY}╰────────────────────────────────────────────────────────────${NC}"
            echo ""

            echo -ne "  ${C_PINK}❯${NC} ${C_SKY}[r]${NC} Rip another disc  ${C_MINT}[h]${NC} Home menu  ${C_SLATE}[Enter] Exit:${NC} "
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
        echo -e "  ${C_PINK}✦${NC} ${WHITE}See you next movie night!${NC} ${C_GOLD}✦${NC}"
        echo ""
        finished=1

    else
        echo ""
        print_err "Invalid choice. Enter 1-4, or m / t / d / e / q."
        sleep 1.3
    fi
done
