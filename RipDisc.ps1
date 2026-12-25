# ==========================================
# ROWE DISC RIPPER (v1.6 - Windows Edition)
# ==========================================
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$Version = "v1.6"
$Edition = "Windows Edition"
$SessionRips = 0

$MovieLib = "R:\Movies and TV\Movies\"
$TvLib    = "R:\Movies and TV\TV Shows\"
$TempMain = "C:\Temp"
$TempAlt  = "D:\Temp"

# Box-drawing & UI characters (CP437 + UTF-8 safe)
$TL = [char]0x250C  # top-left
$TR = [char]0x2510  # top-right
$BL = [char]0x2514  # bottom-left
$BR = [char]0x2518  # bottom-right
$H  = [char]0x2500  # horizontal
$V  = [char]0x2502  # vertical
$BLK_FULL  = [char]0x2588  # full block
$BLK_LIGHT = [char]0x2591  # light shade
$ARR = ">"

$Line60 = ([string]$H) * 60

$Taglines = @(
    "Pop a disc in and let's build the library!",
    "Rescuing your shelves from plastic cases, one disc at a time.",
    "MakeMKV + HandBrakeCLI locked & loaded.",
    "Optical laser warmed up and ready to spin!",
    "Movie night starts right here."
)

# ==========================================
# SYSTEM & UI HELPER FUNCTIONS
# ==========================================
function Get-Tagline {
    return ($Taglines | Get-Random)
}

function Get-FreeSpaceText {
    param([string]$Path)
    try {
        $driveLetter = $Path.Substring(0, 1)
        $drive = Get-PSDrive -Name $driveLetter -ErrorAction Stop
        if ($null -ne $drive.Free) {
            $gb = [math]::Round($drive.Free / 1GB, 1)
            return "$gb GB free"
        }
    } catch { }
    return "n/a"
}

function Get-OpticalStatus {
    try {
        $cd = Get-CimInstance -ClassName Win32_CDROMDrive -ErrorAction Stop | Select-Object -First 1
        if ($null -eq $cd) {
            return @{ Ready = $false; Text = "No optical drive detected"; Color = "DarkGray" }
        }
        if ($cd.MediaLoaded -and $cd.VolumeName) {
            return @{ Ready = $true; Text = "Disc Ready: $($cd.VolumeName)"; Color = "Green" }
        } elseif ($cd.MediaLoaded) {
            return @{ Ready = $true; Text = "Disc Loaded ($($cd.Drive))"; Color = "Green" }
        } else {
            return @{ Ready = $false; Text = "Drive Ready ($($cd.Drive) - insert disc)"; Color = "Yellow" }
        }
    } catch {
        return @{ Ready = $false; Text = "Drive status unavailable"; Color = "DarkGray" }
    }
}

function Show-Rule {
    param([ConsoleColor]$Color = "DarkGray")
    Write-Host ($Line60) -ForegroundColor $Color
}

function Show-Logo {
    $tagline = Get-Tagline
    Write-Host "       @@@@@  " -ForegroundColor Cyan -NoNewline
    Write-Host "///////" -ForegroundColor Blue
    Write-Host "      @@@@@  " -ForegroundColor Cyan -NoNewline
    Write-Host "/////////" -ForegroundColor Blue
    Write-Host "     @@@@@  " -ForegroundColor Cyan -NoNewline
    Write-Host "/////////      " -ForegroundColor Magenta -NoNewline
    Write-Host "ROWE MEDIA SERVER  " -ForegroundColor White -NoNewline
    Write-Host " $Version " -ForegroundColor Black -BackgroundColor Cyan
    Write-Host "    @@@@@  " -ForegroundColor Blue -NoNewline
    Write-Host "///////         " -ForegroundColor Magenta -NoNewline
    Write-Host "* Disc Ripper " -ForegroundColor Magenta -NoNewline
    Write-Host "- $Edition" -ForegroundColor DarkGray
    Write-Host "   @@@@@  " -ForegroundColor Blue -NoNewline
    Write-Host "////             " -ForegroundColor Magenta -NoNewline
    Write-Host $tagline -ForegroundColor Yellow
    Write-Host "  @@@@@  " -ForegroundColor Magenta -NoNewline
    Write-Host "///////" -ForegroundColor Yellow
    Write-Host " @@@@@  " -ForegroundColor Magenta -NoNewline
    Write-Host "///////////" -ForegroundColor Yellow
}

function Show-Splash {
    Clear-Host
    Write-Host ""
    Write-Host "$TL$Line60$TR" -ForegroundColor Cyan
    Write-Host "$V                                                            $V" -ForegroundColor Cyan
    Write-Host "$V         " -ForegroundColor Cyan -NoNewline
    Write-Host "     @@@@@  " -ForegroundColor Cyan -NoNewline
    Write-Host "///////                                " -ForegroundColor Blue -NoNewline
    Write-Host "$V" -ForegroundColor Cyan
    Write-Host "$V         " -ForegroundColor Cyan -NoNewline
    Write-Host "    @@@@@  " -ForegroundColor Cyan -NoNewline
    Write-Host "/////////                               " -ForegroundColor Blue -NoNewline
    Write-Host "$V" -ForegroundColor Cyan
    Write-Host "$V         " -ForegroundColor Blue -NoNewline
    Write-Host "   @@@@@  " -ForegroundColor Cyan -NoNewline
    Write-Host "/////////    " -ForegroundColor Magenta -NoNewline
    Write-Host "ROWE MEDIA SERVER           " -ForegroundColor White -NoNewline
    Write-Host "$V" -ForegroundColor Blue
    Write-Host "$V         " -ForegroundColor Blue -NoNewline
    Write-Host "  @@@@@  " -ForegroundColor Blue -NoNewline
    Write-Host "///////       " -ForegroundColor Magenta -NoNewline
    Write-Host "* Disc Ripper $Version           " -ForegroundColor Magenta -NoNewline
    Write-Host "$V" -ForegroundColor Blue
    Write-Host "$V         " -ForegroundColor Magenta -NoNewline
    Write-Host " @@@@@  " -ForegroundColor Blue -NoNewline
    Write-Host "////           " -ForegroundColor Magenta -NoNewline
    Write-Host "$Edition             " -ForegroundColor DarkGray -NoNewline
    Write-Host "$V" -ForegroundColor Magenta
    Write-Host "$V         " -ForegroundColor Magenta -NoNewline
    Write-Host "@@@@@  " -ForegroundColor Magenta -NoNewline
    Write-Host "///////                                     " -ForegroundColor Yellow -NoNewline
    Write-Host "$V" -ForegroundColor Magenta
    Write-Host "$V         " -ForegroundColor Yellow -NoNewline
    Write-Host "@@@@@ " -ForegroundColor Magenta -NoNewline
    Write-Host "///////////                                  " -ForegroundColor Yellow -NoNewline
    Write-Host "$V" -ForegroundColor Yellow
    Write-Host "$V                                                            $V" -ForegroundColor Yellow
    Write-Host "$V           " -ForegroundColor Yellow -NoNewline
    Write-Host "* Spinning up the optical deck... *              " -ForegroundColor Cyan -NoNewline
    Write-Host "$V" -ForegroundColor Yellow
    Write-Host "$BL$Line60$BR" -ForegroundColor Yellow
    Write-Host ""
    Start-Sleep -Milliseconds 1300
    Clear-Host
}

function Show-Step {
    param([int]$Step, [int]$Total, [string]$Label)
    $barWidth = 20
    $filled = [math]::Floor(($Step * $barWidth) / $Total)
    $empty  = $barWidth - $filled
    $fillStr  = ([string]$BLK_FULL) * $filled
    $emptyStr = ([string]$BLK_LIGHT) * $empty

    Write-Host ""
    Write-Host "[" -ForegroundColor Cyan -NoNewline
    Write-Host $fillStr -ForegroundColor Green -NoNewline
    Write-Host $emptyStr -ForegroundColor DarkGray -NoNewline
    Write-Host "] " -ForegroundColor Cyan -NoNewline
    Write-Host "Step $Step/$Total " -ForegroundColor Yellow -NoNewline
    Write-Host "- $Label" -ForegroundColor White
    Show-Rule
}

function Show-Ok   { param([string]$Msg) Write-Host "  [OK] " -ForegroundColor Green  -NoNewline; Write-Host $Msg }
function Show-Info { param([string]$Msg) Write-Host "  [i]  " -ForegroundColor Cyan   -NoNewline; Write-Host $Msg }
function Show-Warn { param([string]$Msg) Write-Host "  [!]  " -ForegroundColor Yellow -NoNewline; Write-Host $Msg -ForegroundColor Yellow }
function Show-Err  { param([string]$Msg) Write-Host "  [X]  " -ForegroundColor Red    -NoNewline; Write-Host $Msg -ForegroundColor Red }

function Show-ModeHeader {
    param([string]$BadgeText, [ConsoleColor]$BadgeBg, [ConsoleColor]$BadgeFg, [string]$Title, [string]$Subtitle, [ConsoleColor]$Color)
    Clear-Host
    Write-Host ""
    Write-Host "$TL$Line60" -ForegroundColor $Color
    Write-Host "$V  " -ForegroundColor $Color -NoNewline
    Write-Host " $BadgeText " -ForegroundColor $BadgeFg -BackgroundColor $BadgeBg -NoNewline
    Write-Host "  $Title" -ForegroundColor White
    Write-Host "$V  " -ForegroundColor $Color -NoNewline
    Write-Host $Subtitle -ForegroundColor DarkGray
    Write-Host "$BL$Line60" -ForegroundColor $Color
    Write-Host ""
}

function Show-HomeScreen {
    param([int]$UseAltDrive)
    Clear-Host
    Write-Host ""
    Show-Logo
    Write-Host ""

    $activeTemp = if ($UseAltDrive -eq 0) { $TempMain } else { $TempAlt }
    $freeSpace  = Get-FreeSpaceText -Path $activeTemp
    $discInfo   = Get-OpticalStatus
    $movieMark  = if (Test-Path $MovieLib) { "[OK]" } else { "[--]" }
    $movieCol   = if (Test-Path $MovieLib) { "Green" } else { "Red" }
    $tvMark     = if (Test-Path $TvLib)    { "[OK]" } else { "[--]" }
    $tvCol      = if (Test-Path $TvLib)    { "Green" } else { "Red" }

    $dashTop = "$TL$H * DASHBOARD " + (([string]$H) * 46)
    Write-Host $dashTop -ForegroundColor Magenta

    Write-Host "$V  Optical   : " -ForegroundColor DarkGray -NoNewline
    Write-Host $discInfo.Text -ForegroundColor $discInfo.Color

    Write-Host "$V  Temp Dir  : " -ForegroundColor DarkGray -NoNewline
    if ($UseAltDrive -eq 0) {
        Write-Host " PRIMARY " -ForegroundColor Black -BackgroundColor Green -NoNewline
    } else {
        Write-Host " ALTERNATE " -ForegroundColor Black -BackgroundColor Yellow -NoNewline
    }
    Write-Host " $activeTemp " -ForegroundColor Cyan -NoNewline
    Write-Host "($freeSpace)" -ForegroundColor Yellow

    Write-Host "$V  Movies    : " -ForegroundColor DarkGray -NoNewline
    Write-Host "$movieMark " -ForegroundColor $movieCol -NoNewline
    Write-Host $MovieLib -ForegroundColor Gray

    Write-Host "$V  TV Shows  : " -ForegroundColor DarkGray -NoNewline
    Write-Host "$tvMark " -ForegroundColor $tvCol -NoNewline
    Write-Host $TvLib -ForegroundColor Gray

    if ($SessionRips -gt 0) {
        Write-Host "$V  Session   : " -ForegroundColor DarkGray -NoNewline
        Write-Host "* $SessionRips disc(s) ripped this session" -ForegroundColor Green
    }

    Write-Host "$BL$Line60" -ForegroundColor Magenta
    Write-Host ""

    $menuTop = "$TL$H * WHAT WOULD YOU LIKE TO DO? " + (([string]$H) * 29) + "$TR"
    Write-Host $menuTop -ForegroundColor Cyan
    Write-Host "$V                                                            $V" -ForegroundColor Cyan

    Write-Host "$V   " -ForegroundColor Cyan -NoNewline
    Write-Host "[1 / m]" -ForegroundColor Green -NoNewline
    Write-Host "  Movie Mode      " -ForegroundColor White -NoNewline
    Write-Host "Rip feature, tag & file by year " -ForegroundColor DarkGray -NoNewline
    Write-Host "$V" -ForegroundColor Cyan

    Write-Host "$V   " -ForegroundColor Blue -NoNewline
    Write-Host "[2 / t]" -ForegroundColor Cyan -NoNewline
    Write-Host "  TV Show Mode    " -ForegroundColor White -NoNewline
    Write-Host "Rip all tracks to Season folder " -ForegroundColor DarkGray -NoNewline
    Write-Host "$V" -ForegroundColor Blue

    Write-Host "$V   " -ForegroundColor Magenta -NoNewline
    Write-Host "[3 / d]" -ForegroundColor Yellow -NoNewline
    Write-Host "  Temp Drive      " -ForegroundColor White -NoNewline
    Write-Host "Switch C:\Temp <-> D:\Temp      " -ForegroundColor DarkGray -NoNewline
    Write-Host "$V" -ForegroundColor Magenta

    Write-Host "$V   " -ForegroundColor Magenta -NoNewline
    Write-Host "[4 / e]" -ForegroundColor Magenta -NoNewline
    Write-Host "  Eject Disc      " -ForegroundColor White -NoNewline
    Write-Host "Pop open the optical drive tray " -ForegroundColor DarkGray -NoNewline
    Write-Host "$V" -ForegroundColor Magenta

    Write-Host "$V   " -ForegroundColor Red -NoNewline
    Write-Host "[q]    " -ForegroundColor Red -NoNewline
    Write-Host "  Quit            " -ForegroundColor White -NoNewline
    Write-Host "Exit Rowe Disc Ripper           " -ForegroundColor DarkGray -NoNewline
    Write-Host "$V" -ForegroundColor Red

    Write-Host "$V                                                            $V" -ForegroundColor Cyan
    Write-Host "$BL$Line60$BR" -ForegroundColor Cyan
    Write-Host ""
}

function Eject-Disc {
    try {
        $d = New-Object -ComObject IMAPI2.MsftDiscMaster2
        $dr = New-Object -ComObject IMAPI2.MsftDiscRecorder2
        $dr.InitializeDiscRecorder($d)
        $dr.EjectMedia()
        Show-Ok "Disc tray ejected!"
    } catch {
        Show-Warn "Could not eject disc automatically."
    }
}

# ==========================================
# STARTUP & DEPENDENCY CHECKS
# ==========================================
Show-Splash

$finished = 0
$dDrive = 0

# Check if MakeMKV is installed
$makeMKVPath = "C:\Program Files (x86)\MakeMKV\makemkvcon.exe"
if (-not (Test-Path $makeMKVPath)) {
    Show-Err "MakeMKV is not installed or the path is incorrect."
    Show-Warn "Please download MakeMKV from: https://www.makemkv.com/download/"
    Read-Host "Press Enter to exit"
    Exit
}
Set-Alias makemkv $makeMKVPath

# Check if HandBrakeCLI is installed
$handBrakePath = "C:\Program Files\Handbrake\HandBrakeCLI.exe"
if (-not (Test-Path $handBrakePath)) {
    Show-Err "HandBrakeCLI is not installed or the path is incorrect."
    Show-Warn "Please download HandBrakeCLI from: https://handbrake.fr/downloads2.php"
    Read-Host "Press Enter to exit"
    Exit
}
Set-Alias handbrake $handBrakePath

# ==========================================
# MAIN LOOP
# ==========================================
while ($finished -ne 1) {
    Show-HomeScreen -UseAltDrive $dDrive
    Write-Host "  $ARR " -ForegroundColor Magenta -NoNewline
    $choice = (Read-Host -Prompt "Choose an option [1-4 / m,t,d,e,q]").ToLower()

    if ($choice -eq "m" -or $choice -eq "1") {
        # MOVIE MODE
        $inMode = $true
        while ($inMode) {
            Show-ModeHeader -BadgeText "MOVIE MODE" -BadgeBg Green -BadgeFg Black `
                -Title "Single Feature Rip" `
                -Subtitle "For movies only. Type 'back' at title to return home." `
                -Color Green

            Write-Host "  $ARR " -ForegroundColor Green -NoNewline
            $movie = Read-Host -Prompt "Movie title"
            if ([string]::IsNullOrWhiteSpace($movie) -or $movie.ToLower() -eq "back") {
                $inMode = $false
                continue
            }

            Write-Host "  $ARR " -ForegroundColor Green -NoNewline
            $year = Read-Host -Prompt "Release year"
            if ($year.ToLower() -eq "back") {
                $inMode = $false
                continue
            }

            Write-Host "  $ARR " -ForegroundColor Green -NoNewline
            $qualityInput = (Read-Host -Prompt "Disc type (b = Blu-Ray 1080p, d = DVD 480p)").ToLower()

            if ($qualityInput -eq "b") {
                $quality = "- 1080p"
                $qualityLabel = "Blu-Ray (1080p)"
                $qualityColor = "Cyan"
            } elseif ($qualityInput -eq "d") {
                $quality = "- 480p"
                $qualityLabel = "DVD (480p)"
                $qualityColor = "Yellow"
            } else {
                Write-Host ""
                Show-Err "Invalid disc type entered. Please use 'b' or 'd'."
                Start-Sleep -Milliseconds 1400
                continue
            }

            $title = "$movie $year $quality"

            if ($dDrive -ne 1) {
                $dir = $TempMain
            } else {
                $dir = $TempAlt
            }
            if (-not (Test-Path $dir)) {
                New-Item -ItemType Directory -Path $dir | Out-Null
            }
            $tempFree = Get-FreeSpaceText -Path $dir

            $baseName = $title
            $outFileName = ($baseName.ToLower().Replace("_", " ")) + ".mkv"
            $outFile = Join-Path -Path $dir -ChildPath $outFileName
            $yearDir = Join-Path -Path $MovieLib -ChildPath $year

            Write-Host ""
            $jobTop = "$TL$H * READY TO RIP " + (([string]$H) * 43)
            Write-Host $jobTop -ForegroundColor Green
            Write-Host "$V  Output    : " -ForegroundColor DarkGray -NoNewline; Write-Host $outFileName -ForegroundColor White
            Write-Host "$V  Format    : " -ForegroundColor DarkGray -NoNewline; Write-Host $qualityLabel -ForegroundColor $qualityColor
            Write-Host "$V  Library   : " -ForegroundColor DarkGray -NoNewline; Write-Host $yearDir -ForegroundColor Cyan
            Write-Host "$V  Temp Dir  : " -ForegroundColor DarkGray -NoNewline; Write-Host "$dir ($tempFree)" -ForegroundColor Yellow
            Write-Host "$BL$Line60" -ForegroundColor Green
            Write-Host ""

            Write-Host "  $ARR " -ForegroundColor Yellow -NoNewline
            $confirm = (Read-Host -Prompt "Press [Enter] to start, or type [c] to edit / [h] for home").ToLower()
            if ($confirm -eq "c") {
                continue
            } elseif ($confirm -eq "h") {
                $inMode = $false
                continue
            }

            $start = Get-Date

            Show-Step -Step 1 -Total 5 -Label "Extracting tracks with MakeMKV"
            makemkv mkv disc:0 all "$dir"
            $mkvTime = [math]::Round(((Get-Date) - $start).TotalMinutes, 2)
            Show-Ok "MakeMKV completed in $mkvTime min"

            Show-Step -Step 2 -Total 5 -Label "Selecting main feature & removing extras"
            $file = Get-ChildItem $dir -Filter *.mkv | Sort-Object Length -Descending | Select-Object -First 1
            Show-Info "Main feature: $($file.Name)"
            Get-ChildItem $dir | Where-Object { $_.Name -cne $file.Name } | Remove-Item
            Show-Ok "Unnecessary tracks removed"

            Show-Step -Step 3 -Total 5 -Label "Ejecting disc"
            Eject-Disc

            Show-Step -Step 4 -Total 5 -Label "Transcoding with HandBrakeCLI"
            $startHandBrake = Get-Date
            handbrake -i $file.FullName -o $outFile --all-subtitles --audio 1,1,2,3,4,5,6,7,8,9,10,11
            $hbTime = [math]::Round(((Get-Date) - $startHandBrake).TotalMinutes, 2)
            Show-Ok "HandBrake completed in $hbTime min"

            Show-Step -Step 5 -Total 5 -Label "Moving movie to library & cleaning up"
            if (-not (Test-Path $yearDir)) {
                New-Item -ItemType Directory -Path $yearDir | Out-Null
            }

            $moveSuccess = $false
            try {
                Move-Item "$outFile" "$yearDir" -ErrorAction Stop
                $moveSuccess = $true
                $SessionRips++
                Show-Ok "Moved to $yearDir\$outFileName"
            } catch {
                Show-Err "Failed to move the movie to the library. Temporary directory will not be cleaned up."
            }

            if ($moveSuccess) {
                Get-ChildItem $dir | Remove-Item
                Show-Ok "Temporary files cleaned up"
            } else {
                Show-Warn "Skipping cleanup to preserve temporary files."
            }

            $totalTime = [math]::Round(((Get-Date) - $start).TotalMinutes, 2)
            Write-Host ""
            $doneTop = "$TL$H * MOVIE COMPLETE - POPCORN READY! " + (([string]$H) * 24)
            Write-Host $doneTop -ForegroundColor Green
            Write-Host "$V  Movie     : " -ForegroundColor Green -NoNewline; Write-Host $outFileName -ForegroundColor White
            Write-Host "$V  MakeMKV   : " -ForegroundColor Green -NoNewline; Write-Host "$mkvTime min" -ForegroundColor Yellow
            Write-Host "$V  HandBrake : " -ForegroundColor Green -NoNewline; Write-Host "$hbTime min" -ForegroundColor Yellow
            Write-Host "$V  Total     : " -ForegroundColor Green -NoNewline; Write-Host "$totalTime min" -ForegroundColor Cyan
            Write-Host "$BL$Line60" -ForegroundColor Green
            Write-Host ""

            Write-Host "  $ARR " -ForegroundColor Magenta -NoNewline
            $retry = (Read-Host -Prompt "[r] Rip another movie  [h] Home menu  [Enter] Exit").ToLower()
            if ($retry -eq "r") {
                continue
            } elseif ($retry -eq "h") {
                $inMode = $false
            } else {
                $inMode = $false
                $finished = 1
            }
        }

    } elseif ($choice -eq "t" -or $choice -eq "2") {
        # TV SHOW MODE
        $inMode = $true
        while ($inMode) {
            Show-ModeHeader -BadgeText "TV SHOW MODE" -BadgeBg Blue -BadgeFg White `
                -Title "Multi-Track Episode Rip" `
                -Subtitle "For TV shows & mini-series. Type 'back' at name to return home." `
                -Color Cyan

            Write-Host "  $ARR " -ForegroundColor Cyan -NoNewline
            $showName = Read-Host -Prompt "TV Show name"
            if ([string]::IsNullOrWhiteSpace($showName) -or $showName.ToLower() -eq "back") {
                $inMode = $false
                continue
            }

            Write-Host "  $ARR " -ForegroundColor Cyan -NoNewline
            $seasonNumberInput = Read-Host -Prompt "Season number (digit)"
            if ($seasonNumberInput.ToLower() -eq "back") {
                $inMode = $false
                continue
            }
            $seasonNumber = "Season $seasonNumberInput"

            Write-Host "  $ARR " -ForegroundColor Cyan -NoNewline
            $diskNumber = Read-Host -Prompt "Disc number"

            $seasonFolder = Join-Path -Path (Join-Path -Path $TvLib -ChildPath $showName) -ChildPath $seasonNumber

            if ($dDrive -ne 1) {
                $tempDir = $TempMain
            } else {
                $tempDir = $TempAlt
            }
            if (-not (Test-Path $tempDir)) {
                New-Item -ItemType Directory -Path $tempDir | Out-Null
            }
            $tempFree = Get-FreeSpaceText -Path $tempDir

            Write-Host ""
            $jobTop = "$TL$H * READY TO RIP " + (([string]$H) * 43)
            Write-Host $jobTop -ForegroundColor Cyan
            Write-Host "$V  Show      : " -ForegroundColor DarkGray -NoNewline; Write-Host "$showName - $seasonNumber (Disk $diskNumber)" -ForegroundColor White
            Write-Host "$V  Library   : " -ForegroundColor DarkGray -NoNewline; Write-Host $seasonFolder -ForegroundColor Cyan
            Write-Host "$V  Temp Dir  : " -ForegroundColor DarkGray -NoNewline; Write-Host "$tempDir ($tempFree)" -ForegroundColor Yellow
            Write-Host "$BL$Line60" -ForegroundColor Cyan
            Write-Host ""

            Write-Host "  $ARR " -ForegroundColor Yellow -NoNewline
            $confirm = (Read-Host -Prompt "Press [Enter] to start, or type [c] to edit / [h] for home").ToLower()
            if ($confirm -eq "c") {
                continue
            } elseif ($confirm -eq "h") {
                $inMode = $false
                continue
            }

            if (-not (Test-Path $seasonFolder)) {
                New-Item -ItemType Directory -Path $seasonFolder | Out-Null
            }

            $start = Get-Date

            Show-Step -Step 1 -Total 4 -Label "Extracting all tracks with MakeMKV"
            makemkv mkv disc:0 all "$tempDir"
            $mkvTime = [math]::Round(((Get-Date) - $start).TotalMinutes, 2)
            Show-Ok "MakeMKV completed in $mkvTime min"

            Show-Step -Step 2 -Total 4 -Label "Ejecting disc"
            Eject-Disc

            Show-Step -Step 3 -Total 4 -Label "Transcoding tracks with HandBrakeCLI"
            $fileNumber = 1
            foreach ($file in Get-ChildItem $tempDir -Filter *.mkv) {
                $baseName = "$showName Disk$diskNumber File$fileNumber"
                $outFile = Join-Path -Path $tempDir -ChildPath "$baseName.mkv"

                Write-Host ""
                Show-Info "Encoding File ${fileNumber}: $baseName.mkv"
                $startHandBrake = Get-Date
                handbrake -i $file.FullName -o $outFile --all-subtitles --audio 1,1,2,3,4,5,6,7,8,9,10,11
                $hbTime = [math]::Round(((Get-Date) - $startHandBrake).TotalMinutes, 2)
                Show-Ok "File $fileNumber encoded in $hbTime min"

                Move-Item $outFile -Destination $seasonFolder
                Show-Ok "Moved to $seasonFolder\$baseName.mkv"

                $fileNumber++
            }

            Show-Step -Step 4 -Total 4 -Label "Cleaning up temporary files"
            Get-ChildItem $tempDir | Remove-Item
            Show-Ok "Temporary files cleaned up"

            $totalTime = [math]::Round(((Get-Date) - $start).TotalMinutes, 2)
            $filesProcessed = $fileNumber - 1
            $SessionRips++
            Write-Host ""
            $doneTop = "$TL$H * TV DISC COMPLETE - BINGE-READY! " + (([string]$H) * 24)
            Write-Host $doneTop -ForegroundColor Cyan
            Write-Host "$V  Show      : " -ForegroundColor Cyan -NoNewline; Write-Host "$showName - $seasonNumber (Disk $diskNumber)" -ForegroundColor White
            Write-Host "$V  Tracks    : " -ForegroundColor Cyan -NoNewline; Write-Host "$filesProcessed file(s) moved" -ForegroundColor Green
            Write-Host "$V  MakeMKV   : " -ForegroundColor Cyan -NoNewline; Write-Host "$mkvTime min" -ForegroundColor Yellow
            Write-Host "$V  Total     : " -ForegroundColor Cyan -NoNewline; Write-Host "$totalTime min" -ForegroundColor Cyan
            Write-Host "$BL$Line60" -ForegroundColor Cyan
            Write-Host ""

            Write-Host "  $ARR " -ForegroundColor Magenta -NoNewline
            $retry = (Read-Host -Prompt "[r] Rip another disc  [h] Home menu  [Enter] Exit").ToLower()
            if ($retry -eq "r") {
                continue
            } elseif ($retry -eq "h") {
                $inMode = $false
            } else {
                $inMode = $false
                $finished = 1
            }
        }

    } elseif ($choice -eq "d" -or $choice -eq "3") {
        Write-Host ""
        if ($dDrive -eq 0) {
            Show-Warn "Switched to Alternate Temp Drive: $TempAlt"
            Show-Info "Press 'd' or '3' again to switch back to primary ($TempMain)."
            $dDrive = 1
        } else {
            Show-Ok "Switched back to Primary Temp Drive: $TempMain"
            $dDrive = 0
        }
        Start-Sleep -Milliseconds 1300

    } elseif ($choice -eq "e" -or $choice -eq "4") {
        Write-Host ""
        Eject-Disc
        Start-Sleep -Milliseconds 1200

    } elseif ($choice -eq "q") {
        Write-Host ""
        Write-Host "  * " -ForegroundColor Magenta -NoNewline
        Write-Host "See you next movie night! " -ForegroundColor White -NoNewline
        Write-Host "*" -ForegroundColor Yellow
        Write-Host ""
        $finished = 1

    } else {
        Write-Host ""
        Show-Err "Invalid choice. Enter 1-4, or m / t / d / e / q."
        Start-Sleep -Milliseconds 1300
    }
}
